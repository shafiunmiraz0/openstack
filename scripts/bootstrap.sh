#!/bin/sh
# One-shot control-plane bootstrap. This container is disposable; everything
# it does is idempotent enough for repeated `docker compose up`.
set -u

/opt/lab/render-configs.sh
/opt/lab/wait-for.sh db 3306

echo "== waiting for keystone"
/opt/lab/wait-for.sh keystone 5000
until curl -fsS http://keystone:5000/v3 >/dev/null 2>&1; do sleep 2; done

export OS_AUTH_URL=http://keystone:5000/v3
export OS_INTERFACE=internal
export OS_ENDPOINT_TYPE=internalURL
export OS_IDENTITY_API_VERSION=3
export OS_USERNAME=admin
export OS_PASSWORD="${ADMIN_PASSWORD}"
export OS_PROJECT_NAME=admin
export OS_USER_DOMAIN_NAME=Default
export OS_PROJECT_DOMAIN_NAME=Default
export OS_REGION_NAME=RegionOne

run() {
    echo "+ $*"
    "$@" || echo "WARN: command failed: $*"
}

echo "== database schemas"
run glance-manage db_sync
run placement-manage db sync
run nova-manage api_db sync
run nova-manage cell_v2 map_cell0 \
    --database_connection "mysql+pymysql://nova:${NOVA_DBPASS}@db/nova_cell0"
run nova-manage cell_v2 create_cell --name=cell1 --verbose \
    --database_connection "mysql+pymysql://nova:${NOVA_DBPASS}@db/nova" \
    --transport-url "rabbit://${RABBIT_USER}:${RABBIT_PASS}@rabbitmq:5672/"
run nova-manage db sync
run neutron-db-manage \
    --config-file /etc/neutron/neutron.conf \
    --config-file /etc/neutron/plugins/ml2/ml2_conf.ini upgrade head
run cinder-manage db sync
run heat-manage db_sync
run barbican-manage db upgrade

echo "== extended-service database schemas"
run aodh-dbsync --config-file /etc/aodh/aodh.conf
run designate-manage --config-file /etc/designate/designate.conf database sync
run freezer-manage --config-file /etc/freezer/freezer-api.conf db sync
run ironic-dbsync --config-file /etc/ironic/ironic.conf
run magnum-db-manage --config-file /etc/magnum/magnum.conf upgrade
run manila-manage --config-file /etc/manila/manila.conf db sync
run masakari-manage --config-file /etc/masakari/masakari.conf db sync
run mistral-db-manage --config-file /etc/mistral/mistral.conf upgrade head
run octavia-db-manage --config-file /etc/octavia/octavia.conf upgrade head
run trove-manage --config-file /etc/trove/trove.conf db_sync

# Designate's default BIND9 pool. The file is rendered by render-configs.sh.
run designate-manage --config-file /etc/designate/designate.conf \
    pool update --file /etc/designate/pools.yaml


echo "== keystone domains / projects / roles"
openstack domain create heat >/dev/null 2>&1 || true
openstack project create --domain default --description "Service Project" service >/dev/null 2>&1 || true
openstack project create --domain default --description "Demo Project" demo >/dev/null 2>&1 || true
openstack role create service >/dev/null 2>&1 || true
openstack role create member >/dev/null 2>&1 || true

ensure_user() {
    user="$1"
    pass="$2"
    openstack user create --domain default --password "$pass" "$user" >/dev/null 2>&1 || true
    openstack role add --project service --user "$user" service >/dev/null 2>&1 || true
}

ensure_user glance    "${GLANCE_PASS}"
ensure_user placement "${PLACEMENT_PASS}"
ensure_user nova      "${NOVA_PASS}"

# Placement (2023.1) uses system-scoped policy for resource providers. Nova
# uses the placement service account to create/update its resource provider,
# so that account needs a system role; the admin role implies member/reader.
openstack role add --system all --user placement admin >/dev/null 2>&1 || true
ensure_user neutron   "${NEUTRON_PASS}"
ensure_user cinder    "${CINDER_PASS}"
ensure_user swift     "${SWIFT_PASS}"
ensure_user heat      "${HEAT_PASS}"
ensure_user barbican  "${BARBICAN_PASS}"
ensure_user aodh      "${AODH_PASS}"
ensure_user designate "${DESIGNATE_PASS}"
ensure_user freezer   "${FREEZER_PASS}"
ensure_user ironic    "${IRONIC_PASS}"
ensure_user magnum    "${MAGNUM_PASS}"
ensure_user manila    "${MANILA_PASS}"
ensure_user masakari  "${MASAKARI_PASS}"
ensure_user mistral   "${MISTRAL_PASS}"
ensure_user octavia   "${OCTAVIA_PASS}"
ensure_user trove     "${TROVE_PASS}"
ensure_user zaqar     "${ZAQAR_PASS}"

# Magnum creates a trustee domain and domain admin for cluster trusts.
openstack domain create magnum >/dev/null 2>&1 || true
openstack user create --domain magnum --password "${MAGNUM_DOMAIN_PASS}" \
    magnum_domain_admin >/dev/null 2>&1 || true
openstack role add --domain magnum --user-domain magnum \
    --user magnum_domain_admin admin >/dev/null 2>&1 || true

# Heat's stack user domain + domain admin.
openstack user create --domain heat --password "${HEAT_DOMAIN_PASS}" heat_domain_admin >/dev/null 2>&1 || true
openstack role add --domain heat --user-domain heat --user heat_domain_admin admin >/dev/null 2>&1 || true

openstack user create --domain default --password "${DEMO_PASS}" demo >/dev/null 2>&1 || true
openstack role add --project demo --user demo member >/dev/null 2>&1 || true

echo "== service catalog (public via nginx, internal via container DNS)"
ensure_service() {
    name="$1"; type="$2"; desc="$3"; public_url="$4"; internal_url="$5"

    # Reuse an existing service with the same name/type, otherwise create one.
    # This client has no server-side --name/--type filters, so filter locally.
    ids=$(openstack service list -f value -c ID -c Name -c Type 2>/dev/null \
        | awk -v n="$name" -v t="$type" '$2==n && $3==t {print $1}')
    service_id=$(echo "$ids" | head -n1)

    # Drop accidental duplicates left by older bootstrap runs.
    for dup in $(echo "$ids" | tail -n +2); do
        openstack service delete "$dup" >/dev/null 2>&1 || true
    done

    if [ -z "$service_id" ]; then
        service_id=$(openstack service create --name "$name" --description "$desc" \
            "$type" -f value -c id)
    fi

    ensure_endpoint() {
        interface="$1"; url="$2"
        endpoint_id=$(openstack endpoint list --service "$service_id" \
            --interface "$interface" -f value -c ID 2>/dev/null | head -n1)
        if [ -n "$endpoint_id" ]; then
            openstack endpoint set --url "$url" "$endpoint_id" >/dev/null
        else
            openstack endpoint create --region RegionOne "$service_id" \
                "$interface" "$url" >/dev/null
        fi
    }

    ensure_endpoint public   "$public_url"
    ensure_endpoint internal "$internal_url"
    ensure_endpoint admin    "$internal_url"
}

ensure_service keystone  identity       "OpenStack Identity" \
    http://localhost:8080/identity/v3   http://keystone:5000/v3
ensure_service glance    image          "OpenStack Image" \
    http://localhost:8080/image         http://glance:9292
ensure_service placement placement      "OpenStack Placement" \
    http://localhost:8080/placement     http://placement:8778
ensure_service nova      compute        "OpenStack Compute" \
    http://localhost:8080/compute/v2.1  http://nova-api:8774/v2.1
ensure_service neutron   network        "OpenStack Networking" \
    http://localhost:8080/network       http://neutron-server:9696
ensure_service cinder    volumev3       "OpenStack Block Storage" \
    http://localhost:8080/volume/v3     http://cinder-api:8776/v3
ensure_service heat      orchestration  "OpenStack Orchestration" \
    "http://localhost:8080/orchestration/v1/%(tenant_id)s" \
    "http://heat-api:8004/v1/%(tenant_id)s"
ensure_service heat-cfn  cloudformation "OpenStack CloudFormation" \
    http://localhost:8080/heat-cfn/v1   http://heat-api-cfn:8000/v1
ensure_service barbican  key-manager    "OpenStack Key Manager" \
    http://localhost:8080/key-manager   http://barbican-api:9311
ensure_service swift     object-store   "OpenStack Object Storage" \
    "http://localhost:8080/object-store/v1/AUTH_%(tenant_id)s" \
    "http://swift-proxy:8080/v1/AUTH_%(tenant_id)s"
ensure_service aodh      alarming       "OpenStack Alarming" \
    http://localhost:8080/alarming     http://aodh-api:8042
ensure_service designate dns            "OpenStack DNS" \
    http://localhost:8080/dns          http://designate-api:9001
ensure_service freezer   backup         "OpenStack Backup/Restore" \
    http://localhost:8080/backup       http://freezer-api:9090
ensure_service ironic    baremetal      "OpenStack Bare Metal" \
    http://localhost:8080/baremetal    http://ironic-api:6385
ensure_service magnum    container-infra "OpenStack Container Infrastructure" \
    http://localhost:8080/container-infra http://magnum-api:9511
ensure_service manila    sharev2        "OpenStack Shared File Systems" \
    http://localhost:8080/share/v2     http://manila-api:8786/v2
ensure_service masakari  instance-ha    "OpenStack Instance HA" \
    http://localhost:8080/instance-ha  http://masakari-api:15868
ensure_service mistral   workflowv2     "OpenStack Workflow" \
    http://localhost:8080/workflow/v2  http://mistral-api:8989/v2
ensure_service octavia   load-balancer  "OpenStack Load Balancing" \
    http://localhost:8080/load-balancer http://octavia-api:9876
ensure_service trove     database       "OpenStack Database" \
    "http://localhost:8080/database/v1.0/%(tenant_id)s" \
    "http://trove-api:8779/v1.0/%(tenant_id)s"
ensure_service zaqar     messaging      "OpenStack Messaging" \
    http://localhost:8080/messaging    http://zaqar:8888

# Flavors are created by the separate one-shot `flavors` service. They need
# the Nova API, which cannot start until this bootstrap container has finished.

echo "== catalog"
openstack service list || true
echo "== bootstrap done"
