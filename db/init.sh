#!/bin/bash
# Runs inside the mariadb container on first boot only. (bash is used for pipefail.)
set -euo pipefail

mariadb --protocol=socket -uroot -p"${MARIADB_ROOT_PASSWORD}" <<SQL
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

CREATE USER IF NOT EXISTS 'keystone'@'%'  IDENTIFIED BY '${KEYSTONE_DBPASS}';
CREATE USER IF NOT EXISTS 'glance'@'%'    IDENTIFIED BY '${GLANCE_DBPASS}';
CREATE USER IF NOT EXISTS 'placement'@'%' IDENTIFIED BY '${PLACEMENT_DBPASS}';
CREATE USER IF NOT EXISTS 'nova'@'%'      IDENTIFIED BY '${NOVA_DBPASS}';
CREATE USER IF NOT EXISTS 'neutron'@'%'   IDENTIFIED BY '${NEUTRON_DBPASS}';
CREATE USER IF NOT EXISTS 'cinder'@'%'    IDENTIFIED BY '${CINDER_DBPASS}';
CREATE USER IF NOT EXISTS 'heat'@'%'      IDENTIFIED BY '${HEAT_DBPASS}';
CREATE USER IF NOT EXISTS 'barbican'@'%'  IDENTIFIED BY '${BARBICAN_DBPASS}';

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
FLUSH PRIVILEGES;
SQL

echo "openstack-lab: databases and service users created"
