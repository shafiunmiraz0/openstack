#!/bin/sh
# Heat API / CFN API / engine wrapper.
set -eu
/opt/lab/render-configs.sh
/opt/lab/wait-for.sh db 3306
/opt/lab/wait-for.sh rabbitmq 5672
exec "$@"
