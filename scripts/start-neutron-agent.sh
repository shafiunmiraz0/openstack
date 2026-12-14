#!/bin/sh
# Neutron agents need a physical-ish interface; a dummy one keeps the lab
# network isolated from the Docker network.
set -eu

# Agents that share a compute container's netns cannot also set Compose's
# `hostname` (Docker rejects hostname + container network mode). Set the UTS
# hostname here so Neutron registers the agent under compute1/compute2, which
# is what the DHCP scheduler and L2 host-access filter look for.
if [ -n "${AGENT_HOST:-}" ]; then
    hostname "$AGENT_HOST" 2>/dev/null \
        || echo "$AGENT_HOST" > /proc/sys/kernel/hostname
fi

/opt/lab/render-configs.sh
/opt/lab/wait-for.sh rabbitmq 5672

if ! ip link show dummy0 >/dev/null 2>&1; then
    ip link add dummy0 type dummy
    ip link set dummy0 up
fi

exec "$@"
