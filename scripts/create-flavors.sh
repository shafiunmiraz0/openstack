#!/bin/sh
# One-shot: create the lab flavors once the Nova API is reachable.
#
# This cannot live in bootstrap.sh: nova-api depends on bootstrap completing,
# so the API does not exist yet when bootstrap runs.
set -eu

/opt/lab/wait-for.sh nova-api 8774

create() {
    /opt/lab/os-cli.sh flavor create "$@" >/dev/null 2>&1 \
        || echo "WARN: flavor already exists or create failed: $*"
}

create --id 1 --ram 512  --disk 1  --vcpus 1 m1.tiny
create --id 2 --ram 1024 --disk 5  --vcpus 1 m1.small
create --id 3 --ram 2048 --disk 10 --vcpus 2 m1.medium

/opt/lab/os-cli.sh flavor list -f value -c ID -c Name -c VCPUs -c RAM -c Disk
