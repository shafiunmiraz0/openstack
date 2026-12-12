#!/bin/sh
# Wait for the shared Swift rings, then exec the requested server.
set -eu
/opt/lab/render-configs.sh
/opt/lab/wait-for.sh memcached 11211

for ring in account container object; do
    while [ ! -f "/etc/swift/${ring}.ring.gz" ]; do
        sleep 1
    done
done

exec "$@"
