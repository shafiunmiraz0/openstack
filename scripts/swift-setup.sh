#!/bin/sh
# One-shot Swift ring builder. Safe to rerun; existing rings are kept.
set -eu
/opt/lab/render-configs.sh

mkdir -p /srv/node/d1 /etc/swift
if [ ! -f /etc/swift/mime.types ] && [ -f /opt/lab/mime.types ]; then
    cp /opt/lab/mime.types /etc/swift/mime.types
fi
chown -R swift:swift /srv/node /etc/swift

cd /etc/swift

if [ ! -f account.ring.gz ]; then
    swift-ring-builder account.builder create 10 1 1
    swift-ring-builder account.builder add \
        --region 1 --zone 1 --ip "${SWIFT_ACCOUNT_IP:-172.28.0.201}" \
        --port 6202 --device d1 --weight 100
    swift-ring-builder account.builder rebalance
fi

if [ ! -f container.ring.gz ]; then
    swift-ring-builder container.builder create 10 1 1
    swift-ring-builder container.builder add \
        --region 1 --zone 1 --ip "${SWIFT_CONTAINER_IP:-172.28.0.202}" \
        --port 6201 --device d1 --weight 100
    swift-ring-builder container.builder rebalance
fi

if [ ! -f object.ring.gz ]; then
    swift-ring-builder object.builder create 10 1 1
    swift-ring-builder object.builder add \
        --region 1 --zone 1 --ip "${SWIFT_OBJECT_IP:-172.28.0.203}" \
        --port 6200 --device d1 --weight 100
    swift-ring-builder object.builder rebalance
fi

chown -R swift:swift /etc/swift /srv/node
echo "swift rings ready"
