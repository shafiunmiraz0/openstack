#!/bin/sh
# Horizon's Django development server is good enough for a laptop lab and
# avoids installing Apache/mod_wsgi into the container.
set -eu
/opt/lab/render-configs.sh
/opt/lab/wait-for.sh keystone 5000

cd /usr/share/openstack-dashboard
export DJANGO_SETTINGS_MODULE=openstack_dashboard.settings
exec python3 manage.py runserver 0.0.0.0:8000 --noreload
