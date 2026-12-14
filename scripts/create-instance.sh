#!/bin/sh
# Boot one instance on the lab network and wait for it to become ACTIVE.
#
# Usage:
#   docker compose exec nova-api /opt/lab/create-instance.sh [name] [image] [flavor]
#
# Defaults match the lab docs: name=lab-vm-1, image=rocky10, flavor=m1.medium.
# The image must be `active` in Glance (upload it first, see README).
set -eu

OS_CLI="${OS_CLI:-/opt/lab/os-cli.sh}"
NAME="${1:-lab-vm-1}"
IMAGE="${2:-${IMAGE:-rocky10}}"
FLAVOR="${3:-${FLAVOR:-m1.medium}}"
NET="${NET:-lab-net}"

/opt/lab/wait-for.sh nova-api 8774
/opt/lab/wait-for.sh neutron-server 9696

image_id=$("$OS_CLI" image show "$IMAGE" -f value -c id)
image_status=$("$OS_CLI" image show "$IMAGE" -f value -c status)
if [ "$image_status" != "active" ]; then
    echo "ERROR: image $IMAGE is $image_status, expected active" >&2
    exit 1
fi

flavor_id=$("$OS_CLI" flavor show "$FLAVOR" -f value -c id)
net_id=$("$OS_CLI" network show "$NET" -f value -c id)

existing=$("$OS_CLI" server show "$NAME" -f value -c id 2>/dev/null || true)
if [ -n "$existing" ]; then
    echo "== server $NAME already exists: $existing"
    "$OS_CLI" server show "$NAME" -f value -c id -c name -c status -c addresses
    exit 0
fi

echo "== booting $NAME (image=$IMAGE, flavor=$FLAVOR, network=$NET)"
server_id=$("$OS_CLI" server create \
    --image "$image_id" \
    --flavor "$flavor_id" \
    --nic "net-id=$net_id" \
    -f value -c id \
    "$NAME")

echo "== waiting for $NAME ($server_id) to become ACTIVE"
i=0
while [ "$i" -lt 120 ]; do
    status=$("$OS_CLI" server show "$server_id" -f value -c status)
    echo "   $status"
    case "$status" in
        ACTIVE) break ;;
        ERROR)
            echo "ERROR: server entered ERROR state" >&2
            "$OS_CLI" server show "$server_id" >&2 || true
            exit 1
            ;;
    esac
    i=$((i + 1))
    sleep 5
done

if [ "$status" != "ACTIVE" ]; then
    echo "ERROR: timed out waiting for $NAME (last status: $status)" >&2
    exit 1
fi

echo "== instance"
"$OS_CLI" server show "$NAME" -f value -c id -c name -c status -c addresses
echo
echo "Console log (first 20 lines):"
"$OS_CLI" console log show "$NAME" 2>/dev/null | head -n 20 || true
