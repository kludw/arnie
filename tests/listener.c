#define _POSIX_C_SOURCE 200809L
#include <assert.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <unistd.h>
#include <sys/wait.h>
#include <time.h>

static int failed, fault, remaining, attempts, polls, accepted, clients[3], sockets[2];
static int reset, pressure, held[32], count, stopping, calls;
static const char request[] = "GET / HTTP/1.1\r\nHost: a\r\n\r\n";

static void submit(int client) {
    assert(write(client,request,sizeof request-1) == sizeof request-1);
}

static int observePoll(struct pollfd *fds, nfds_t n, int ms) {
    assert(++polls < 100);
    return poll(fds,n,ms);
}

static int observeAccept(int fd, struct sockaddr *addr, socklen_t *len) {
    assert(++attempts <= 8);
    if (pressure && attempts == 2) {
        // Fill only this child's descriptor table while the first response is pending.
        int copy;
        while ((copy = dup(fd)) >= 0) {
            assert(count < 32);
            held[count++] = copy;
        }
        assert(errno == EMFILE);
        int result = accept(fd,addr,len);
        assert(result == -1 && errno == EMFILE);
        return result;
    }
    if (stopping && attempts == 2) {
        submit(clients[0]);
        errno = ENFILE;
        return -1;
    }
    if (remaining > 0) {
        --remaining;
        errno = fault;
        return -1;
    }
    int result = accept(fd,addr,len);
    assert(result >= 0 && accepted < 2);
    sockets[accepted++] = result;
    if (reset) remaining = 3;
    return result;
}

#define poll observePoll
#define accept observeAccept
#define main generatedMain
#include "generated.c"
#undef main

static String *reply(String *path, int64_t id) {
    ++calls;
    if (stopping) assert(!ioHttpStop(id).r1.present);
    return &ioEmpty;
}

static void run(int error, int failures, int expected, int ms, OptIoError issue) {
    attempts = polls = calls = accepted = count = 0;
    fault = error;
    remaining = failures;
    IoHandle s = ioTcpListen(0);
    assert(!s.r1.present);
    IoHandle port = ioTcpPort(s.r0);
    assert(!port.r1.present);
    int limit = reset || pressure || stopping ? 2 : 1;
    // Darwin may reset the connection that triggered EMFILE. Queue a successor too.
    for (int i=0; i<limit+(pressure != 0); i++) {
        IoHandle c = ioTcpConnect(port.r0,1000);
        assert(!c.r1.present);
        clients[i] = tcpFd(c.r0,0);
        if ((!stopping && pressure != 2) || i) submit(clients[i]);
    }
    pid_t writer = 0;
    if (pressure == 2) {
        writer = fork();
        assert(writer >= 0);
        if (!writer) {
            struct timespec delay = {0,120000000};
            assert(!nanosleep(&delay,NULL));
            submit(clients[0]);
            _exit(0);
        }
    }
    int64_t start = tcpNow();
    IoHandle done = ioHttpServe(s.r0,2,limit,ms,(HttpHandler){.plain=reply});
    int64_t elapsed = tcpNow()-start;
    fprintf(stderr,"fault=%d pressure=%d stop=%d attempts=%d completed=%lld elapsed=%lld ns\n",
            error,pressure,stopping,attempts,(long long)done.r0,(long long)elapsed);
    if (attempts != expected || done.r1.present != issue.present ||
        (issue.present && !equalIoError(done.r1.value,issue.value))) {
        failed = 1;
        fprintf(stderr,"expected %d attempts and error presence %d\n",expected,issue.present);
    }
    assert(done.r0 == accepted && calls == accepted);
    if (expected == 4 && attempts == 4) assert(elapsed >= 70000000);
    if (pressure && attempts == expected) assert(accepted == 2 && elapsed >= 10000000);
    if (writer) {
        int status;
        assert(waitpid(writer,&status,0) == writer && WIFEXITED(status) && !WEXITSTATUS(status));
        assert(elapsed >= 100000000);
    }
    if (stopping) assert(accepted == 1);
    for (int i=0; i<accepted; i++)
        assert(fcntl(sockets[i],F_GETFD) == -1 && errno == EBADF);
    while (count) assert(!close(held[--count]));
    assert(!ioTcpPort(s.r0).r1.present && !ioClose(s.r0).present);
    ioCleanup(0);
    assert(!streams);
}

int main(void) {
    struct rlimit files;
    assert(!getrlimit(RLIMIT_NOFILE,&files));
    files.rlim_cur = 32;
    assert(!setrlimit(RLIMIT_NOFILE,&files));
    run(0,0,1,1000,(OptIoError){0});
    pressure = 1;
    run(0,0,3,1000,(OptIoError){0});
    pressure = 2;
    run(0,0,3,1000,(OptIoError){0});
    pressure = 0;
    stopping = 1;
    run(0,0,2,1000,(OptIoError){0});
    stopping = 0;
    run(EBADF,1,1,1000,ioOpenError);
    run(ENOBUFS,3,4,1000,(OptIoError){0});
    run(ENOMEM,4,4,1000,ioOpenError);
    run(ECONNABORTED,4,4,1000,ioOpenError);
    run(EMFILE,4,4,1000,ioOpenError);
    run(ENFILE,4,1,1,ioTimeoutError);
    run(EINTR,4,4,1000,ioOpenError);
    run(EAGAIN,4,4,1000,ioOpenError);
    reset = 1;
    run(EMFILE,3,8,1000,(OptIoError){0});
    return failed;
}
