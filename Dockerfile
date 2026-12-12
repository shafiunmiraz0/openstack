# One Debian image that contains every OpenStack package used by the lab.
# Each container runs a different binary/entrypoint from this same image.
FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    TZ=UTC

# OpenStack 2023.1 (Antelope) from Debian 12 "bookworm".
# APIs that Debian ships as WSGI apps (keystone, placement, cinder, nova
# metadata) use their built-in WSGI launchers in this lab; production should
# put them behind gunicorn/uwsgi/Apache.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        keystone \
        glance-api \
        placement-api \
        nova-api \
        nova-scheduler \
        nova-conductor \
        nova-novncproxy \
        nova-compute \
        neutron-server \
        neutron-linuxbridge-agent \
        neutron-dhcp-agent \
        neutron-l3-agent \
        neutron-metadata-agent \
        cinder-api \
        cinder-scheduler \
        cinder-volume \
        openstack-dashboard \
        python3-openstackclient \
        python3-pymysql \
        uwsgi \
        uwsgi-plugin-python3 \
        mariadb-client \
        lvm2 \
        tgt \
        libvirt-daemon-system \
        libvirt-clients \
        qemu-system-x86 \
        python3-libvirt \
        curl \
        ca-certificates \
        netcat-openbsd \
        jq \
        gettext-base \
        iproute2 \
        iputils-ping \
        procps \
        psmisc \
        vim-tiny \
 && rm -rf /var/lib/apt/lists/*

# Full-cloud additions: object storage, orchestration, key manager,
# plus the separate Nova metadata API.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        swift-proxy \
        swift-account \
        swift-container \
        swift-object \
        heat-api \
        heat-api-cfn \
        heat-engine \
        barbican-api \
        barbican-worker \
        python3-swiftclient \
        python3-heatclient \
        python3-barbicanclient \
 && rm -rf /var/lib/apt/lists/*

# Keep a copy outside the /etc/swift volume mount used for rings.
RUN cp /etc/swift/mime.types /opt/lab/mime.types 2>/dev/null || true

RUN set -eux; \
    install -d -o keystone  -g keystone  /var/log/keystone  /var/lib/keystone; \
    install -d -o glance    -g glance    /var/log/glance    /var/lib/glance/images; \
    install -d -o placement -g placement /var/log/placement /var/lib/placement; \
    install -d -o nova      -g nova      /var/log/nova      /var/lib/nova; \
    install -d -o neutron   -g neutron   /var/log/neutron   /var/lib/neutron; \
    install -d -o cinder    -g cinder    /var/log/cinder    /var/lib/cinder; \
    install -d -o swift     -g swift     /var/log/swift     /var/lib/swift /srv/node/d1; \
    install -d -o heat      -g heat      /var/log/heat      /var/lib/heat; \
    install -d -o barbican  -g barbican  /var/log/barbican  /var/lib/barbican

WORKDIR /opt/lab
COPY scripts/ /opt/lab/
COPY configs/ /opt/lab/templates/
RUN chmod +x /opt/lab/*.sh \
 && install -m 0755 /opt/lab/lvcreate /usr/local/sbin/lvcreate

# Horizon static assets.
#
# 1. Debian drops a local_settings.d snippet that forces DEBUG = False, which
#    overrides the lab's DEBUG = True. With DEBUG off, Django's runserver does
#    not serve /static/ at all, so every asset 404s and the dashboard dies with
#    "angular is not defined". Drop the Debian override; the lab config wins.
#
# 2. Debian's Django 3.2 packaging maps both `horizon/lib/angular` and
#    `horizon/lib/angular_schema_form` to the same source directory. The
#    FileSystemFinder stores that directory once, keyed by path, so
#    `collectstatic` writes only the second prefix and never creates
#    static/horizon/lib/angular/. Copy it in explicitly.
RUN set -eux; \
    rm -f /etc/openstack-dashboard/local_settings.d/_0001_debian_debug.py; \
    cd /usr/share/openstack-dashboard; \
    DJANGO_SETTINGS_MODULE=openstack_dashboard.settings \
        python3 manage.py collectstatic --noinput --clear >/dev/null; \
    mkdir -p /var/lib/openstack-dashboard/static/horizon/lib/angular; \
    cp -a /usr/share/javascript/angular.js/. \
        /var/lib/openstack-dashboard/static/horizon/lib/angular/; \
    chown -R www-data:www-data /var/lib/openstack-dashboard/static

# Each compose service overrides this.
CMD ["sleep", "infinity"]
