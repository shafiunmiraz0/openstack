#!/bin/sh
# shellcheck disable=SC1091
# Host-side smoke test. Safe to run repeatedly.
set -u
BASE="${BASE:-http://localhost:8080}"
cd "$(dirname "$0")/.." || exit 1
# shellcheck disable=SC1091
set -a; . ./.env; set +a

# Run an OpenStack client call inside a container using the internal catalog.
os() {
    service="$1"; shift
    docker compose exec -T \
        -e OS_AUTH_URL=http://keystone:5000/v3 \
        -e OS_INTERFACE=internal \
        -e OS_ENDPOINT_TYPE=internalURL \
        -e OS_IDENTITY_API_VERSION=3 \
        -e OS_USERNAME=admin \
        -e OS_PASSWORD="${ADMIN_PASSWORD}" \
        -e OS_PROJECT_NAME=admin \
        -e OS_USER_DOMAIN_NAME=Default \
        -e OS_PROJECT_DOMAIN_NAME=Default \
        -e OS_REGION_NAME=RegionOne \
        "$service" "$@"
}

echo "== containers"
docker compose ps --format 'table {{.Service}}\t{{.Status}}'

echo
echo "== edge"
curl -fsS -m 5 "$BASE/health" || echo "health FAILED"

echo
echo "== horizon"
code=$(curl -s -o /tmp/horizon-login.html -w '%{http_code}' -m 15 "$BASE/auth/login/")
echo "GET /auth/login/ -> $code"
grep -o '<title>[^<]*</title>' /tmp/horizon-login.html 2>/dev/null | head -n1

echo
echo "== keystone token (public endpoint through nginx)"
code=$(curl -s -o /dev/null -w '%{http_code}' -m 10 \
    -X POST "$BASE/identity/v3/auth/tokens" \
    -H 'Content-Type: application/json' \
    -d "{\"auth\":{\"identity\":{\"methods\":[\"password\"],\"password\":{\"user\":{\"name\":\"admin\",\"domain\":{\"name\":\"Default\"},\"password\":\"${ADMIN_PASSWORD}\"}}},\"scope\":{\"project\":{\"name\":\"admin\",\"domain\":{\"name\":\"Default\"}}}}}")
echo "POST /identity/v3/auth/tokens -> $code"

echo
echo "== keystone token (internal catalog)"
os keystone openstack token issue -f value -c id | cut -c1-24

echo
echo "== catalog"
os keystone openstack service list -f value -c Name -c Type | sort
echo "endpoints: $(os keystone openstack endpoint list -f value -c ID | wc -l)"

echo
echo "== placement resource providers"
os placement openstack resource provider list -f value \
    -c uuid -c name 2>/dev/null || true

echo
echo "== compute"
os nova-api nova-manage cell_v2 list_hosts
os nova-api openstack hypervisor list
os nova-api openstack compute service list -f value -c Binary -c Host -c State 2>/dev/null || true

echo
echo "== networks and servers"
os neutron-server openstack network list -f value -c ID -c Name -c Subnets 2>/dev/null || true
os nova-api openstack server list -f value -c ID -c Name -c Status -c Networks 2>/dev/null || true

echo
echo "== network agents"
os neutron-server openstack network agent list -f value \
    -c "Agent Type" -c Host -c Alive -c State 2>/dev/null || true

echo
echo "== block storage"
os cinder-api openstack volume service list -f value -c Binary -c Host -c State 2>/dev/null || true

echo
echo "== object storage"
os swift-proxy swift stat 2>&1 | head -n 8 || true

echo
echo "== orchestration"
os heat-api openstack stack list -f json 2>&1 | head -n 5 || true

echo
echo "== key manager"
os barbican-api openstack secret list -f json 2>&1 | head -n 5 || true

echo
echo "== extended services (public routes through nginx)"
for path in alarming dns backup baremetal container-infra share \
            instance-ha workflow load-balancer database messaging; do
    code=$(curl -s -o /dev/null -w '%{http_code}' -m 10 "$BASE/$path/")
    echo "/$path/ -> $code"
done

echo
echo "== extended services (API reachability via internal catalog)"
os aodh-api openstack alarm list -f value -c name 2>&1 | head -n 3 || true
os designate-api openstack zone list -f value -c name 2>&1 | head -n 3 || true
os ironic-api openstack baremetal node list -f value -c name 2>&1 | head -n 3 || true
os magnum-api openstack cluster template list -f value -c name 2>&1 | head -n 3 || true
os manila-api openstack share list -f value -c name 2>&1 | head -n 3 || true
os masakari-api openstack segment list -f value -c name 2>&1 | head -n 3 || true
os mistral-api openstack workflow list -f value -c name 2>&1 | head -n 3 || true
os octavia-api openstack loadbalancer list -f value -c name 2>&1 | head -n 3 || true
os trove-api openstack database instance list -f value -c name 2>&1 | head -n 3 || true
os zaqar openstack messaging queue list 2>&1 | head -n 3 || true

echo
echo "== flavors"
os keystone openstack flavor list -f value -c Name -c VCPUs -c RAM -c Disk

echo
echo "done"
