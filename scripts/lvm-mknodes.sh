#!/bin/sh
# Recreate LVM device nodes and /dev/<vg>/<lv> symlinks normally made by udev.
# Safe to run repeatedly; used at cinder-volume start and after lvcreate.
set -e

VG="cinder-volumes"
VG_ESC=$(printf '%s' "$VG" | sed 's/-/--/g')

dmsetup mknodes 2>/dev/null || true
mkdir -p "/dev/$VG"

for dm in /dev/mapper/"$VG_ESC"-*; do
    [ -e "$dm" ] || continue
    base=${dm##*/}
    lv=${base#"$VG_ESC"-}
    lv=$(printf '%s' "$lv" | sed 's/--/-/g')
    [ -e "/dev/$VG/$lv" ] || ln -s "$dm" "/dev/$VG/$lv"
done
