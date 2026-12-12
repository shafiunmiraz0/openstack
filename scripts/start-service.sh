#!/bin/sh
# Common wrapper: render config, wait for shared services, exec the daemon.
set -eu
/opt/lab/render-configs.sh
/opt/lab/wait-for.sh db 3306
/opt/lab/wait-for.sh rabbitmq 5672
exec "$@"
