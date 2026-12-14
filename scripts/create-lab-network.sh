#!/bin/sh
# Create the lab provider network and subnet. Idempotent: safe to re-run.
#
# This runs after `neutron-server` is healthy because bootstrap cannot call the
# Network API (neutron-server itself depends on bootstrap finishing).
#
# Inside the lab image:
#   docker compose exec neutron-server /opt/lab/create-lab-network.sh
#
# The network is deliberately a single flat provider network. The lab's ML2
# config only defines physnet1 -> dummy0, so a tenant VXLAN network would need
# extra packaging/agents and would not add anything to this wiring demo.
set -eu

OS_CLI="${OS_CLI:-/opt/lab/os-cli.sh}"
NET_NAME="${NET_NAME:-lab-net}"
SUBNET_NAME="${SUBNET_NAME:-lab-subnet}"
CIDR="${CIDR:-192.168.100.0/24}"
GATEWAY="${GATEWAY:-192.168.100.1}"
POOL_START="${POOL_START:-192.168.100.100}"
POOL_END="${POOL_END:-192.168.100.200}"
PHYS_NET="${PHYS_NET:-physnet1}"

/opt/lab/wait-for.sh neutron-server 9696

# The DHCP scheduler binds agents when the subnet is created. Wait briefly for
# at least one DHCP agent to register so a fresh stack does not create a
# network with no DHCP host (the first port create would normally retry).
i=0
while [ "$i" -lt 30 ]; do
    alive=$("$OS_CLI" network agent list --agent-type "DHCP agent" \
        -f value -c Alive 2>/dev/null | grep -ci 'true' || true)
    alive=${alive:-0}
    [ "$alive" -ge 1 ] && break
    i=$((i + 1))
    sleep 2
done
if [ "$i" -ge 30 ]; then
    echo "WARN: no DHCP agent registered yet; DHCP will bind on first port create" >&2
fi

net_id=$("$OS_CLI" network show "$NET_NAME" -f value -c id 2>/dev/null || true)
if [ -z "$net_id" ]; then
    echo "== creating network $NET_NAME (flat/$PHYS_NET)"
    net_id=$("$OS_CLI" network create \
        --share \
        --description "Lab provider network on $PHYS_NET (dummy0)" \
        --provider-network-type flat \
        --provider-physical-network "$PHYS_NET" \
        -f value -c id "$NET_NAME")
else
    echo "== network $NET_NAME already exists: $net_id"
fi

subnet_id=$("$OS_CLI" subnet show "$SUBNET_NAME" -f value -c id 2>/dev/null || true)
if [ -z "$subnet_id" ]; then
    echo "== creating subnet $SUBNET_NAME ($CIDR)"
    "$OS_CLI" subnet create \
        --network "$net_id" \
        --subnet-range "$CIDR" \
        --gateway "$GATEWAY" \
        --allocation-pool "start=$POOL_START,end=$POOL_END" \
        --dns-nameserver 1.1.1.1 \
        --dns-nameserver 8.8.8.8 \
        --dhcp \
        "$SUBNET_NAME" >/dev/null
else
    echo "== subnet $SUBNET_NAME already exists: $subnet_id"
fi

echo "== network"
"$OS_CLI" network show "$NET_NAME" -f value -c id -c name -c status
echo "== subnet"
"$OS_CLI" subnet show "$SUBNET_NAME" -f value -c id -c name -c cidr -c gateway_ip
