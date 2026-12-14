#!/bin/sh
# Render every ${VAR} template into the real /etc path for this container.
set -eu

T=/opt/lab/templates

render() {
    src="$1"
    dst="$2"
    mkdir -p "$(dirname "$dst")"
    envsubst < "$src" > "$dst"
}

render "$T/keystone.conf.tmpl"          /etc/keystone/keystone.conf
render "$T/glance-api.conf.tmpl"       /etc/glance/glance-api.conf
render "$T/placement.conf.tmpl"        /etc/placement/placement.conf
render "$T/nova.conf.tmpl"             /etc/nova/nova.conf
render "$T/neutron.conf.tmpl"          /etc/neutron/neutron.conf
render "$T/ml2_conf.ini.tmpl"          /etc/neutron/plugins/ml2/ml2_conf.ini
render "$T/linuxbridge_agent.ini.tmpl" /etc/neutron/plugins/ml2/linuxbridge_agent.ini
render "$T/dhcp_agent.ini.tmpl"        /etc/neutron/dhcp_agent.ini
render "$T/l3_agent.ini.tmpl"          /etc/neutron/l3_agent.ini
render "$T/metadata_agent.ini.tmpl"    /etc/neutron/metadata_agent.ini
render "$T/cinder.conf.tmpl"           /etc/cinder/cinder.conf
render "$T/swift.conf.tmpl"            /etc/swift/swift.conf
render "$T/proxy-server.conf.tmpl"     /etc/swift/proxy-server.conf
render "$T/account-server.conf.tmpl"   /etc/swift/account-server.conf
render "$T/container-server.conf.tmpl" /etc/swift/container-server.conf
render "$T/object-server.conf.tmpl"    /etc/swift/object-server.conf
render "$T/heat.conf.tmpl"             /etc/heat/heat.conf
render "$T/barbican.conf.tmpl"         /etc/barbican/barbican.conf
render "$T/local_settings.py.tmpl"     /etc/openstack-dashboard/local_settings.py

# Extended services.
render "$T/aodh.conf.tmpl"             /etc/aodh/aodh.conf
render "$T/designate.conf.tmpl"        /etc/designate/designate.conf
render "$T/designate-pools.yaml.tmpl"  /etc/designate/pools.yaml
render "$T/named.conf.tmpl"            /etc/bind/named.conf.lab
render "$T/freezer-api.conf.tmpl"      /etc/freezer/freezer-api.conf
render "$T/freezer-scheduler.conf.tmpl" /etc/freezer/freezer-scheduler.conf
render "$T/ironic.conf.tmpl"           /etc/ironic/ironic.conf
render "$T/magnum.conf.tmpl"           /etc/magnum/magnum.conf
render "$T/manila.conf.tmpl"           /etc/manila/manila.conf
render "$T/masakari.conf.tmpl"         /etc/masakari/masakari.conf
render "$T/masakari-api-paste.ini.tmpl" /etc/masakari/api-paste.ini
render "$T/mistral.conf.tmpl"          /etc/mistral/mistral.conf
render "$T/octavia.conf.tmpl"          /etc/octavia/octavia.conf
render "$T/trove.conf.tmpl"            /etc/trove/trove.conf
render "$T/zaqar.conf.tmpl"            /etc/zaqar/zaqar.conf

chown keystone:keystone   /etc/keystone/keystone.conf 2>/dev/null || true
chown glance:glance       /etc/glance/glance-api.conf 2>/dev/null || true
chown placement:placement /etc/placement/placement.conf 2>/dev/null || true
chown nova:nova           /etc/nova/nova.conf 2>/dev/null || true
chown neutron:neutron     /etc/neutron/*.conf /etc/neutron/plugins/ml2/*.ini 2>/dev/null || true
chown cinder:cinder       /etc/cinder/cinder.conf 2>/dev/null || true
chown -R swift:swift      /etc/swift 2>/dev/null || true
chown heat:heat           /etc/heat/heat.conf 2>/dev/null || true
chown barbican:barbican   /etc/barbican/barbican.conf 2>/dev/null || true
chown aodh:aodh           /etc/aodh/aodh.conf 2>/dev/null || true
chown designate:designate /etc/designate/designate.conf /etc/designate/pools.yaml 2>/dev/null || true
chown bind:bind           /etc/bind/named.conf.lab 2>/dev/null || true
chown freezer:freezer     /etc/freezer/freezer-api.conf /etc/freezer/freezer-scheduler.conf 2>/dev/null || true
chown ironic:ironic       /etc/ironic/ironic.conf 2>/dev/null || true
chown magnum:magnum       /etc/magnum/magnum.conf 2>/dev/null || true
chown manila:manila       /etc/manila/manila.conf 2>/dev/null || true
chown masakari:masakari   /etc/masakari/masakari.conf /etc/masakari/api-paste.ini 2>/dev/null || true
chown mistral:mistral     /etc/mistral/mistral.conf 2>/dev/null || true
chown octavia:octavia     /etc/octavia/octavia.conf 2>/dev/null || true
chown trove:trove         /etc/trove/trove.conf 2>/dev/null || true
chown zaqar:zaqar         /etc/zaqar/zaqar.conf 2>/dev/null || true
