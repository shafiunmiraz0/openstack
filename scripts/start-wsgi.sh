#!/bin/sh
# Common uwsgi launcher for the Debian WSGI-only APIs (Aodh, Freezer, Mistral).
# Usage: start-wsgi.sh <service-user> <port> <wsgi-file>
set -eu
user="$1"
port="$2"
wsgi_file="$3"

/opt/lab/render-configs.sh
/opt/lab/wait-for.sh db 3306
/opt/lab/wait-for.sh rabbitmq 5672

exec uwsgi \
    --plugin python3 \
    --http-socket "0.0.0.0:${port}" \
    --master \
    --lazy-apps \
    --buffer-size 65535 \
    --processes 2 \
    --threads 4 \
    --enable-threads \
    --die-on-term \
    --uid "$user" \
    --gid "$user" \
    --chdir "/var/lib/$user" \
    --wsgi-file "$wsgi_file"
