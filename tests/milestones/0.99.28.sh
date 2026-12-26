#!/bin/sh
set -eu
d=$(mktemp -d) || exit 2
trap 'rm -rf "$d"' EXIT
cd "$d" || exit 2
cat >main.arn <<'ARN' || exit 2
DO IT LEARN IT WELL REPLY(PATH: string, _: int) bytes
    TALK TO THE HAND PATH
    TAKE IT BACK bytes.encode("ok")

DO IT LEARN IT WELL SERVE() int
    STAY HERE S, OPEN = ioTcpListen(0)
    WHAT IF THIS IS A DREAM OPEN != NO CHANCE
        TAKE IT BACK -1
    STAY HERE PORT, QUERY = ioTcpPort(S)
    WHAT IF THIS IS A DREAM QUERY != NO CHANCE
        TAKE IT BACK -2
    STAY HERE WRITE = ioStdout(bytes.encode("{PORT}\n"))
    WHAT IF THIS IS A DREAM WRITE != NO CHANCE
        TAKE IT BACK -3
    STAY HERE N, ERR = ioHttpServe(S, 1, 2, 3000, REPLY)
    WHAT IF THIS IS A DREAM ERR != NO CHANCE
        TAKE IT BACK -4
    TAKE IT BACK N

IT'S SHOWTIME
    TALK TO THE HAND SERVE()
ARN
"$1" fmt main.arn --check || exit 2
"$1" build main.arn -o main || exit 2
python3 - <<'PY' || exit 2
import select, socket, subprocess
with subprocess.Popen(["./main"], stdout=subprocess.PIPE) as p:
    assert select.select([p.stdout], [], [], 5)[0]
    addr = ("127.0.0.1", int(p.stdout.readline()))
    def exchange(data):
        with socket.create_connection(addr, 5) as s:
            s.sendall(data)
            with s.makefile("rb") as stream:
                return stream.read()
    response = exchange(b"GET /private HTTP/1.1\r\n\r\n")
    assert exchange(b"GET /ok HTTP/1.1\r\nHost: a\r\n\r\n") == (
        b"HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Length: 2\r\n\r\nok")
    assert p.wait(timeout=5) == 0 and p.stdout.read() == b"/ok\n1\n"
    if not response:
        open("silent", "w").close()
    else:
        assert response == b"HTTP/1.1 400 Bad Request\r\nConnection: close\r\nContent-Length: 0\r\n\r\n"
PY
if [ -f silent ]; then
    echo 'RED: ioHttpServe silently closed a request missing Host instead of sending 400'
    exit 1
fi
