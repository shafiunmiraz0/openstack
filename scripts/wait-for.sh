#!/bin/sh
# wait-for HOST PORT
set -eu
host="${1:?host required}"
port="${2:?port required}"
while ! nc -z "$host" "$port" 2>/dev/null; do
    sleep 1
done
