#!/bin/sh
set -eu
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT
cd "$tmp" || exit 2
cat >main.arn <<'ARN' || exit 2
DO IT LEARN IT WELL REPLY(PATH: string, ID: int) bytes
    STAY HERE _, _ = ioHttpCancelled(ID)
    TAKE IT BACK bytes.encode(PATH)

IT'S SHOWTIME
    STAY HERE _, _ = ioHttpServe(1, 1, 1, 1000, REPLY)
ARN
"$1" emit-c main.arn >generated.c || exit 2
cat >probe.c <<'C' || exit 2
#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <sys/socket.h>
#include <assert.h>
#include <unistd.h>
static int inject, attempts;
static int attempt(int fd, struct sockaddr *a, socklen_t *n) {
    if (++attempts == 1 && inject) {
        errno = ECONNABORTED;
        return -1;
    }
    return accept(fd,a,n);
}
#define accept attempt
#define main generatedMain
#include "generated.c"
#undef main
static String *reply(String *path, int64_t id) { return &ioEmpty; }
int main(int argc, char **argv) {
    alarm(5);
    IoHandle s = ioTcpListen(0);
    assert(!s.r1.present);
    IoHandle port = ioTcpPort(s.r0);
    assert(!port.r1.present);
    IoHandle client = ioTcpConnect(port.r0,1000);
    assert(!client.r1.present);
    String get = {.bytes="GET / HTTP/1.1\r\nHost: a\r\n\r\n"};
    get.length = strlen(get.bytes);
    IoHandle sent = ioTcpWrite(client.r0,&get,1000);
    assert(!sent.r1.present && sent.r0 == get.length);
    inject = argc > 1;
    IoHandle result = ioHttpServe(s.r0,1,1,1000,(HttpHandler){.plain=reply});
    ioCleanup(0);
    if (inject && attempts == 1 && result.r0 == 0 && result.r1.present &&
        equalIoError(result.r1.value,ioOpenError.value)) return 10;
    return result.r1.present || result.r0 != 1 || attempts != 1+inject;
}
C
cc -std=c17 probe.c -o probe || exit 2
./probe || exit 2
status=0
./probe abort || status=$?
if [ "$status" = 10 ]; then
    echo 'RED: ioHttpServe returned Open after one ECONNABORTED with a queued request'
    exit 1
fi
[ "$status" = 0 ] || exit 2
