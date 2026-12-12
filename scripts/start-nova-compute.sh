#!/bin/sh
# A "compute node": libvirt + nova-compute inside a privileged container.
# KVM is used when /dev/kvm is exposed, otherwise it falls back to qemu.
set -eu
/opt/lab/render-configs.sh
/opt/lab/wait-for.sh db 3306
/opt/lab/wait-for.sh rabbitmq 5672

mkdir -p /var/lib/nova/instances /var/lib/nova/tmp /var/log/nova /var/run/libvirt

if [ -e /dev/kvm ]; then
    sed -i 's/^virt_type = qemu/virt_type = kvm/' /etc/nova/nova.conf
    sed -i 's/^cpu_mode = none/cpu_mode = host-passthrough/' /etc/nova/nova.conf

    # The host's /dev/kvm keeps the host's kvm group id, while the image's
    # libvirt-qemu user belongs to the image's kvm group. QEMU therefore
    # cannot open /dev/kvm as libvirt-qemu and libvirt spins forever probing
    # capabilities. This is a throwaway privileged lab container, so run the
    # emulator as root (which can open the device) instead of re-chowning the
    # host's /dev/kvm.
    sed -i 's/^#\?user = .*/user = "root"/; s/^#\?group = .*/group = "root"/' \
        /etc/libvirt/qemu.conf
fi

libvirtd -d 2>/dev/null || virtqemud -d 2>/dev/null || true
sleep 2

exec nova-compute
