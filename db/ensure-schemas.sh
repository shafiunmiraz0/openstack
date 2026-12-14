#!/bin/bash
# Idempotent schema/user bootstrap for an existing lab volume.
# database's first-boot hook (init.sh) only runs once; this service runs on
# every `docker compose up` so adding a component to an existing lab works
# without destroying the MariaDB volume.
set -euo pipefail

host="${MARIADB_HOST:-db}"

until mariadb --protocol=tcp -h "$host" -uroot -p"${MARIADB_ROOT_PASSWORD}" \
    -e 'SELECT 1' >/dev/null 2>&1; do
    sleep 2
done

mariadb --protocol=tcp -h "$host" -uroot -p"${MARIADB_ROOT_PASSWORD}" <<SQL
CREATE DATABASE IF NOT EXISTS keystone;
CREATE DATABASE IF NOT EXISTS glance;
CREATE DATABASE IF NOT EXISTS placement;
CREATE DATABASE IF NOT EXISTS nova;
CREATE DATABASE IF NOT EXISTS nova_api;
CREATE DATABASE IF NOT EXISTS nova_cell0;
CREATE DATABASE IF NOT EXISTS neutron;
CREATE DATABASE IF NOT EXISTS cinder;
CREATE DATABASE IF NOT EXISTS heat;
CREATE DATABASE IF NOT EXISTS barbican;
CREATE DATABASE IF NOT EXISTS aodh;
CREATE DATABASE IF NOT EXISTS designate;
CREATE DATABASE IF NOT EXISTS freezer;
CREATE DATABASE IF NOT EXISTS ironic;
CREATE DATABASE IF NOT EXISTS magnum;
CREATE DATABASE IF NOT EXISTS manila;
CREATE DATABASE IF NOT EXISTS masakari;
CREATE DATABASE IF NOT EXISTS mistral;
CREATE DATABASE IF NOT EXISTS octavia;
CREATE DATABASE IF NOT EXISTS trove;

CREATE USER IF NOT EXISTS 'keystone'@'%'  IDENTIFIED BY '${KEYSTONE_DBPASS}';
CREATE USER IF NOT EXISTS 'glance'@'%'    IDENTIFIED BY '${GLANCE_DBPASS}';
CREATE USER IF NOT EXISTS 'placement'@'%' IDENTIFIED BY '${PLACEMENT_DBPASS}';
CREATE USER IF NOT EXISTS 'nova'@'%'      IDENTIFIED BY '${NOVA_DBPASS}';
CREATE USER IF NOT EXISTS 'neutron'@'%'   IDENTIFIED BY '${NEUTRON_DBPASS}';
CREATE USER IF NOT EXISTS 'cinder'@'%'    IDENTIFIED BY '${CINDER_DBPASS}';
CREATE USER IF NOT EXISTS 'heat'@'%'      IDENTIFIED BY '${HEAT_DBPASS}';
CREATE USER IF NOT EXISTS 'barbican'@'%'  IDENTIFIED BY '${BARBICAN_DBPASS}';
CREATE USER IF NOT EXISTS 'aodh'@'%'      IDENTIFIED BY '${AODH_DBPASS}';
CREATE USER IF NOT EXISTS 'designate'@'%' IDENTIFIED BY '${DESIGNATE_DBPASS}';
CREATE USER IF NOT EXISTS 'freezer'@'%'   IDENTIFIED BY '${FREEZER_DBPASS}';
CREATE USER IF NOT EXISTS 'ironic'@'%'    IDENTIFIED BY '${IRONIC_DBPASS}';
CREATE USER IF NOT EXISTS 'magnum'@'%'    IDENTIFIED BY '${MAGNUM_DBPASS}';
CREATE USER IF NOT EXISTS 'manila'@'%'    IDENTIFIED BY '${MANILA_DBPASS}';
CREATE USER IF NOT EXISTS 'masakari'@'%'  IDENTIFIED BY '${MASAKARI_DBPASS}';
CREATE USER IF NOT EXISTS 'mistral'@'%'   IDENTIFIED BY '${MISTRAL_DBPASS}';
CREATE USER IF NOT EXISTS 'octavia'@'%'   IDENTIFIED BY '${OCTAVIA_DBPASS}';
CREATE USER IF NOT EXISTS 'trove'@'%'     IDENTIFIED BY '${TROVE_DBPASS}';

GRANT ALL PRIVILEGES ON keystone.*  TO 'keystone'@'%';
GRANT ALL PRIVILEGES ON glance.*    TO 'glance'@'%';
GRANT ALL PRIVILEGES ON placement.* TO 'placement'@'%';
GRANT ALL PRIVILEGES ON nova.*      TO 'nova'@'%';
GRANT ALL PRIVILEGES ON nova_api.*  TO 'nova'@'%';
GRANT ALL PRIVILEGES ON nova_cell0.* TO 'nova'@'%';
GRANT ALL PRIVILEGES ON neutron.*   TO 'neutron'@'%';
GRANT ALL PRIVILEGES ON cinder.*    TO 'cinder'@'%';
GRANT ALL PRIVILEGES ON heat.*      TO 'heat'@'%';
GRANT ALL PRIVILEGES ON barbican.*  TO 'barbican'@'%';
GRANT ALL PRIVILEGES ON aodh.*      TO 'aodh'@'%';
GRANT ALL PRIVILEGES ON designate.* TO 'designate'@'%';
GRANT ALL PRIVILEGES ON freezer.*   TO 'freezer'@'%';
GRANT ALL PRIVILEGES ON ironic.*    TO 'ironic'@'%';
GRANT ALL PRIVILEGES ON magnum.*    TO 'magnum'@'%';
GRANT ALL PRIVILEGES ON manila.*    TO 'manila'@'%';
GRANT ALL PRIVILEGES ON masakari.*  TO 'masakari'@'%';
GRANT ALL PRIVILEGES ON mistral.*   TO 'mistral'@'%';
GRANT ALL PRIVILEGES ON octavia.*   TO 'octavia'@'%';
GRANT ALL PRIVILEGES ON trove.*     TO 'trove'@'%';
FLUSH PRIVILEGES;
SQL

echo "openstack-lab: schemas and service users are present"
