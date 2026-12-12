#!/bin/sh
# Neutron agents need a physical-ish interface; a dummy one keeps the lab
# network isolated from the Docker network.
set -eu
/opt/lab/render-configs.sh
/opt/lab/wait-for.sh rabbitmq 5672

if ! ip link show dummy0 >/dev/null 2>&1; then
    ip link add dummy0 type dummy
    ip link set dummy0 up
fi

exec "$@"
