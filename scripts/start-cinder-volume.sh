#!/bin/sh
# cinder-volume backed by a loop-device LVM volume group.
set -eu
/opt/lab/render-configs.sh
/opt/lab/wait-for.sh db 3306
/opt/lab/wait-for.sh rabbitmq 5672

mkdir -p /var/lib/cinder
IMG=/var/lib/cinder/cinder-volumes.img
if [ ! -f "$IMG" ]; then
    truncate -s 8G "$IMG"
fi

if ! vgdisplay cinder-volumes >/dev/null 2>&1; then
    LOOP=$(losetup -j "$IMG" | cut -d: -f1 | head -n1)
    if [ -z "$LOOP" ]; then
        LOOP=$(losetup -f --show "$IMG")
    fi
    pvcreate -y "$LOOP" || true
    vgcreate cinder-volumes "$LOOP" || true
fi

tgtd 2>/dev/null || true

exec cinder-volume
