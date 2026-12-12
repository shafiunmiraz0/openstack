#!/bin/sh
# Keystone is a WSGI app in Debian; its built-in launcher serves :5000.
set -eu
/opt/lab/render-configs.sh
/opt/lab/wait-for.sh db 3306
/opt/lab/wait-for.sh rabbitmq 5672
/opt/lab/wait-for.sh memcached 11211

keystone-manage db_sync
keystone-manage fernet_setup \
    --keystone-user keystone --keystone-group keystone || true
keystone-manage credential_setup \
    --keystone-user keystone --keystone-group keystone || true
chown -R keystone:keystone /etc/keystone/fernet-keys /etc/keystone/credential-keys 2>/dev/null || true

keystone-manage bootstrap \
    --bootstrap-password "${ADMIN_PASSWORD}" \
    --bootstrap-admin-url http://keystone:5000/v3/ \
    --bootstrap-internal-url http://keystone:5000/v3/ \
    --bootstrap-public-url http://localhost:8080/identity/v3/ \
    --bootstrap-region-id RegionOne || true

exec keystone-wsgi-public --host 0.0.0.0 --port 5000
