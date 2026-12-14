#!/bin/sh
# BIND9 for Designate's bind9 backend. Renders named.conf.lab and runs named in
# the foreground; dynamic zones are added by the designate-worker over rndc.
set -eu
/opt/lab/render-configs.sh
install -d -o bind -g bind /var/cache/bind /var/lib/bind /run/named
exec /usr/sbin/named -f -u bind -c /etc/bind/named.conf.lab
