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

chown keystone:keystone   /etc/keystone/keystone.conf 2>/dev/null || true
chown glance:glance       /etc/glance/glance-api.conf 2>/dev/null || true
chown placement:placement /etc/placement/placement.conf 2>/dev/null || true
chown nova:nova           /etc/nova/nova.conf 2>/dev/null || true
chown neutron:neutron     /etc/neutron/*.conf /etc/neutron/plugins/ml2/*.ini 2>/dev/null || true
chown cinder:cinder       /etc/cinder/cinder.conf 2>/dev/null || true
chown -R swift:swift      /etc/swift 2>/dev/null || true
chown heat:heat           /etc/heat/heat.conf 2>/dev/null || true
chown barbican:barbican   /etc/barbican/barbican.conf 2>/dev/null || true
