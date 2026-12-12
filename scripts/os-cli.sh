#!/bin/sh
# Convenience wrapper: run the openstack client against the internal catalog.
# Usage: docker compose exec keystone /opt/lab/os-cli.sh service list
set -eu
export OS_AUTH_URL="${OS_AUTH_URL:-http://keystone:5000/v3}"
export OS_INTERFACE=internal
export OS_ENDPOINT_TYPE=internalURL
export OS_IDENTITY_API_VERSION=3
export OS_USERNAME=admin
export OS_PASSWORD="${ADMIN_PASSWORD}"
export OS_PROJECT_NAME=admin
export OS_USER_DOMAIN_NAME=Default
export OS_PROJECT_DOMAIN_NAME=Default
export OS_REGION_NAME=RegionOne
exec openstack "$@"
