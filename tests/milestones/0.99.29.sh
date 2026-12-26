#!/bin/sh
set -eu
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT
cd "$tmp" || exit 2
cat >main.arn <<'ARN' || exit 2
DO IT LEARN IT WELL REPLY(PATH: string, _: int) bytes
    TALK TO THE HAND PATH
    TAKE IT BACK bytes.encode("ok")

IT'S SHOWTIME
    STAY HERE REQUEST = bytes.encode("GET / HTTP/1.1\r\nHost: a\r\n\r\n")
    STAY HERE _, ERR = ioHttpTestLimited(REQUEST, NEGATIVE, 0, 1, REPLY)
    WHAT IF THIS IS A DREAM ERR != NO CHANCE
        TALK TO THE HAND ERR == IoError.Argument
    WHAT IF THIS IS A DREAM ERR == NO CHANCE
        TALK TO THE HAND NEGATIVE
ARN
status=0
"$1" run main.arn >out 2>err || status=$?
if [ "$status" = 1 ] && [ ! -s out ] &&
    grep -Fxq 'main.arn:7:24: E004: expected SCREAMING_SNAKE_CASE, try IO_HTTP_TEST_LIMITED' err; then
    echo 'RED: cannot reject a two-byte HTTP response under an explicit one-byte limit'
    exit 1
fi
[ "$status" = 0 ] && [ ! -s err ] || { cat err >&2; exit 2; }
printf '/\nAFFIRMATIVE\n' | cmp - out || exit 2
