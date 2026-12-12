# OpenStack Lab — full cloud reference model in Docker

A laptop-sized OpenStack cloud where **every component runs in its own Debian
12 container**, wired together over one Docker network and exposed through
**nginx**. It is a reference implementation for a manual production install:
the README maps every container to the Debian package, systemd unit, config
file, port, and database you would use on real hosts.

> **Scope:** this is a lab and a deployment model, not a production-ready
> cloud. It is intentionally single-host, single-rabbit, single-database, and
> uses lab passwords. The production section explains exactly what to replace.

---

## Progress tracker

| # | Milestone | Status |
|---|-----------|--------|
| 1 | Clean project, remove unrelated OCP simulation | ✅ done |
| 2 | Full component inventory + production plan | ✅ done |
| 3 | Debian image: OpenStack 2023.1 + Swift/Heat/Barbican/libvirt | ✅ built |
| 4 | Compose model: 36 containers, 10 databases, shared network | ✅ validated |
| 5 | Per-component configs + startup/bootstrap scripts | ✅ done |
| 6 | Keystone bootstrap + service catalog (public/internal URLs) | ✅ 10 services / 30 endpoints |
| 7 | Build and start infrastructure + control plane | ✅ running |
| 8 | Start Swift rings, Heat, Barbican, Nova metadata | ✅ running |
| 9 | Register compute nodes and Neutron agents | ✅ 2 computes, 5 agents up |
| 10 | Verify Horizon and all internal APIs through nginx | ✅ login + dashboard + static + upload |
| 11 | Capture dashboard output and final smoke test | ✅ captured below |

Legend: ✅ done · 🔄 running · ⏳ pending · ⚠️ best-effort

---

## Restart checklist (`down -v` → `up`, 2026-12-12)

These were reproduced from empty volumes, fixed in-tree, and re-verified one by
one.

- [x] **Flavors missing after a fresh DB** — `bootstrap` called the Nova API
      before `nova-api` existed. Moved to the one-shot `flavors` service
      (`scripts/create-flavors.sh`), gated on `nova-api` being healthy.
- [x] **Both computes stayed `down`** — Placement 2023.1 uses system-scoped
      policy for resource providers. `bootstrap` now grants the `placement`
      service account `admin` on `--system all` (implies `member` → `reader`).
- [x] **libvirt/QEMU hung probing KVM** — host and image `kvm` group IDs
      differ, so QEMU could not open `/dev/kvm` as `libvirt-qemu`.
      `start-nova-compute.sh` runs QEMU as root inside these throwaway
      containers.
- [x] **MariaDB `Too many connections`** (default 151) caused Glance `500`s
      under load. `db` now runs with `--max-connections=1000`.
- [x] **Horizon assets all 404 / `angular is not defined`** — Debian ships
      `local_settings.d/_0001_debian_debug.py` with `DEBUG = False`, which
      overrides the lab config; `runserver` does not serve `/static/` unless
      debug is on. The image now removes that Debian override.
- [x] **`/static/horizon/lib/angular/` was never collected** — Debian maps both
      `horizon/lib/angular` and `horizon/lib/angular_schema_form` to the same
      source directory; Django's finder keys storages by path and keeps only one
      prefix, so `collectstatic` skipped `angular/`. The image now copies the
      Angular bundle explicitly.
- [x] **Large image uploads would fail with `413`** — nginx's
      `client_max_body_size` was 100 MB; cloud images are several hundred MB.
      Raised to `5g` (direct upload through `/api/glance/images/` tested).
- [x] **Image upload from Horizon** — verified end-to-end: dashboard
      `POST /api/glance/images/` → `201` and Glance status `active`; direct
      `PUT /image/v2/images/<id>/file` through nginx → `204`.

---

## What “full” means here

Included because a usable OpenStack cloud needs them:

| Capability | Components |
|------------|------------|
| Identity & catalog | Keystone |
| Image service | Glance |
| Resource placement | Placement |
| Compute control plane | Nova API, metadata API, scheduler, conductor, NoVNC proxy |
| Compute data plane | 2 × `nova-compute` + libvirt/KVM |
| Networking | Neutron server, Linux bridge agents, DHCP, L3, metadata |
| Block storage | Cinder API, scheduler, LVM volume |
| Object storage | Swift proxy, account, container, object servers |
| Orchestration | Heat API, CloudFormation API, engine |
| Key management | Barbican API + worker |
| Dashboard | Horizon |
| Data services | MariaDB, RabbitMQ, Memcached |
| Edge | nginx single ingress |

Deliberately **not** included (optional/heavy, and not required for the core
cloud to operate): Telemetry (Ceilometer/Gnocchi/Aodh), Trove, Manila,
Octavia, Ironic, Magnum, Designate, Masakari, Senlin, Zun. The production
section shows how they would slot into the same pattern.

---

## Architecture

```
                              laptop :8080
                                   │
                         ┌─────────▼─────────┐
                         │       nginx       │
                         │ / → horizon       │
                         │ /identity/ ...    │
                         │ /object-store/ ...│
                         └─────────┬─────────┘
              ┌────────────────────┼──────────────────────────┐
              │                    │                          │
      ┌───────▼──────┐     ┌───────▼───────┐          ┌───────▼───────┐
      │   horizon    │     │   keystone    │          │  swift-proxy  │
      └───────┬──────┘     └───────┬───────┘          └───────┬───────┘
              │                    │                          │
              │        ┌───────────┴───────────┐      ┌───────┴────────┐
              │        │                       │      │ account        │
              │   ┌────▼─────┐  ┌──────────┐   │      │ container      │
              │   │ glance   │  │placement │   │      │ object         │
              │   └────┬─────┘  └────┬─────┘   │      └───────┬────────┘
              │        │             │         │              │
              │   ┌────▼─────────────▼─────────▼────┐   ┌─────▼──────┐
              └──▶│        nova-api / metadata     │   │RabbitMQ    │
                  │  scheduler / conductor / novnc │   │MariaDB     │
                  └───────────────┬────────────────┘   │Memcached   │
                                  │                    └─────┬──────┘
             ┌────────────────────┼──────────────────────────┘
             │                    │
      ┌──────▼──────┐     ┌───────▼───────┐     ┌──────────────┐
      │  compute1   │     │   compute2    │     │ cinder-api   │
      │ libvirt +   │     │ libvirt +     │     │ scheduler    │
      │ nova-compute│     │ nova-compute  │     │ volume (LVM) │
      └─────────────┘     └───────────────┘     └──────────────┘

      neutron-server + linuxbridge/dhcp/l3/metadata agents
      heat-api + heat-api-cfn + heat-engine
      barbican-api + barbican-worker
```

All control-plane containers share the `openstack-net` bridge. Only nginx is
published to the host (`8080:80`). Horizon uses the catalog’s **internal**
endpoints; external clients use nginx’s **public** endpoints.

---

## Component/container inventory (36 containers)

| Container | Role | Internal port | Database |
|-----------|------|---------------|----------|
| `db` | MariaDB 11 | 3306 | all schemas |
| `rabbitmq` | Message bus | 5672 / 15672 | — |
| `memcached` | Token/session cache | 11211 | — |
| `keystone` | Identity API (WSGI launcher) | 5000 | `keystone` |
| `bootstrap` | One-shot schema/catalog | — | all |
| `flavors` | One-shot flavor creation (after Nova API) | — | — |
| `glance` | Image API | 9292 | `glance` |
| `placement` | Placement API (WSGI launcher) | 8778 | `placement` |
| `nova-api` | Compute API | 8774 | `nova_api`, `nova` |
| `nova-api-metadata` | Instance metadata | 8775 | `nova` |
| `nova-scheduler` | Placement-aware scheduler | — | `nova` |
| `nova-conductor` | DB/RPC conductor | — | `nova` |
| `nova-novncproxy` | VNC console proxy | 6080 | — |
| `compute1`, `compute2` | libvirt + `nova-compute` | — | `nova` |
| `neutron-server` | Network API + RPC | 9696 | `neutron` |
| `neutron-linuxbridge-agent-1/2` | L2 agents | — | — |
| `neutron-dhcp-agent` | dnsmasq DHCP | — | — |
| `neutron-l3-agent` | Routing/namespaces | — | — |
| `neutron-metadata-agent` | Metadata proxy | — | — |
| `cinder-api` | Block storage API (WSGI launcher) | 8776 | `cinder` |
| `cinder-scheduler` | Volume scheduler | — | `cinder` |
| `cinder-volume` | LVM backend | — | `cinder` |
| `swift-setup` | One-shot ring builder | — | — |
| `swift-proxy` | Object storage API | 8080 | — |
| `swift-account` | Account server | 6202 | — |
| `swift-container` | Container server | 6201 | — |
| `swift-object` | Object server | 6200 | — |
| `heat-api` | Orchestration API | 8004 | `heat` |
| `heat-api-cfn` | CloudFormation API | 8000 | `heat` |
| `heat-engine` | Stack engine | — | `heat` |
| `barbican-api` | Key manager API | 9311 | `barbican` |
| `barbican-worker` | Key manager worker | — | `barbican` |
| `horizon` | Dashboard (Django runserver) | 8000 | — |
| `nginx` | Edge proxy | 80 → host 8080 | — |

### Databases

`keystone`, `glance`, `placement`, `nova`, `nova_api`, `nova_cell0`,
`neutron`, `cinder`, `heat`, `barbican`. Swift is ring/device based and has no
SQL database.

---

## Single ingress (nginx)

| Public path | Backend | Catalog type |
|-------------|---------|--------------|
| `/` | `horizon:8000` | — |
| `/identity/` | `keystone:5000` | `identity` |
| `/image/` | `glance:9292` | `image` |
| `/placement/` | `placement:8778` | `placement` |
| `/compute/` | `nova-api:8774` | `compute` |
| `/network/` | `neutron-server:9696` | `network` |
| `/volume/` | `cinder-api:8776` | `volumev3` |
| `/orchestration/` | `heat-api:8004` | `orchestration` |
| `/heat-cfn/` | `heat-api-cfn:8000` | `cloudformation` |
| `/key-manager/` | `barbican-api:9311` | `key-manager` |
| `/object-store/` | `swift-proxy:8080` | `object-store` |
| `/novnc/` | `nova-novncproxy:6080` | — |
| `/health` | nginx itself | — |

The catalog stores **public** URLs through `http://localhost:8080/...` and
**internal** URLs through container DNS (`http://glance:9292`, etc.). Horizon
is configured with `OPENSTACK_ENDPOINT_TYPE = "internalURL"`.

---

## Quick start

```bash
cd ~/rnd-projects/openstack

# 0. first checkout only: create the lab credentials file
cp .env.example .env

# 1. build the one shared Debian image
docker compose build

# 2. start everything (36 containers)
docker compose up -d

# 3. watch the one-shot bootstrap
docker compose logs -f bootstrap
docker compose logs -f swift-setup

# 4. verify
./scripts/smoke-test.sh

# 5. open the dashboard
xdg-open http://localhost:8080
```

Default lab credentials (change `.env`; values are also used by the DB init):

| Field | Value |
|-------|-------|
| Domain | `Default` |
| Username | `admin` |
| Password | `admin` |
| Project | `admin` |
| Demo user | `demo` / `demo` (project `demo`, role `member`) |

> `.env` is read by Compose and passed into containers; configs are rendered
> from `configs/*.tmpl` with `envsubst` at container start. `.env` is
> git-ignored — commit only `.env.example`. On a real deployment these become
> Ansible/Kolla variables or Vault-managed secrets.

---

## Verified lab state (2026-12-12)

Captured from the running stack on this laptop (`./scripts/smoke-test.sh`):

| Check | Observed result |
|-------|-----------------|
| Edge | `GET /health` → `200 openstack-lab ok` |
| Horizon login page | `GET /auth/login/` → `200`, title “Login - OpenStack Dashboard” |
| Horizon login | `POST /auth/login/` (domain `Default`, user `admin`) → `302` |
| Horizon dashboard | `GET /project/` → `200`, title “Instance Overview” |
| Horizon static assets | all **372** assets referenced by the dashboard → `200` |
| Horizon image upload | `POST /api/glance/images/` → `201`, image `active` |
| Glance upload via nginx | 2 MiB `PUT /image/v2/images/<id>/file` → `204`, `active` |
| Keystone token | issued successfully |
| Service catalog | **10 services, 30 endpoints** (public + internal + admin each) |
| Compute cells | `cell1` with `compute1`, `compute2` |
| Hypervisors | `compute1`, `compute2` — both **up** (QEMU/KVM) |
| Nova services | `nova-scheduler`, `nova-conductor`, `nova-compute` ×2 — all **up** |
| Neutron agents | linuxbridge ×2, DHCP, L3, metadata — all **alive** |
| Cinder | `cinder-volume@lvm` **up**, `cinder-scheduler` **up** |
| Swift | `swift stat` returns account `AUTH_…` |
| Heat | `stack list` returns an empty list (API 200, no error) |
| Barbican | secret create + list succeed (`labtest`, `ACTIVE`) |
| Flavors | `m1.tiny`, `m1.small`, `m1.medium` |

Representative output:

```text
$ docker compose exec keystone /opt/lab/os-cli.sh service list
barbican   key-manager
cinder     volumev3
glance     image
heat       orchestration
heat-cfn   cloudformation
keystone   identity
neutron    network
nova       compute
placement  placement
swift      object-store

$ docker compose exec nova-api /opt/lab/os-cli.sh hypervisor list
+----+---------------------+-----------------+------------+-------+
| ID | Hypervisor Hostname | Hypervisor Type | Host IP    | State |
+----+---------------------+-----------------+------------+-------+
|  1 | compute2            | QEMU            | 172.28.0.8 | up    |
|  2 | compute1            | QEMU            | 172.28.0.9 | up    |
+----+---------------------+-----------------+------------+-------+
```

### Fixes discovered while bringing the stack up

These are the non-obvious Debian/2023.1 details worth knowing for a manual
install:

- **Neutron Linux Bridge is “experimental”** in this release. The server exits
  with `Feature 'linuxbridge' ... has to be explicitly enabled` unless
  `[experimental] linuxbridge = true` is set.
- **Cinder LVM defaults to thin provisioning**, which needs the device-mapper
  thin-pool kernel target. Inside a container that target may be unavailable;
  `lvm_type = default` uses plain LVM volumes instead.
- **Heat endpoints must include the project path**: `/v1/%(tenant_id)s`.
  Without it `stack list` returns `404`.
- **Heat and other service clients must use `endpoint_type = internalURL`**
  (`[clients]` in `heat.conf`) because the public URLs point at nginx on the
  host and are unreachable from inside containers.
- **The OpenStack CLI defaults to the public endpoint.** Use
  `OS_INTERFACE=internal` (the `scripts/os-cli.sh` wrapper does this) or calls
  fail with “internal endpoint ... not found”.
- **Horizon session cookies exceed nginx's default proxy buffers.** Set
  `proxy_buffer_size 128k`, `proxy_buffers 4 256k`, and
  `proxy_busy_buffers_size 256k` on the Horizon location, otherwise login POST
  returns `502 upstream sent too big header`.
- **Debian's Horizon package forces `DEBUG = False`** via
  `/etc/openstack-dashboard/local_settings.d/_0001_debian_debug.py`, even when
  `local_settings.py` sets `DEBUG = True`. Django's `runserver` only serves
  `/static/` with debug enabled, so the dashboard loads with every asset 404
  and `Uncaught ReferenceError: angular is not defined`. The lab image removes
  that snippet.
- **Debian's static dirs are not unique.** `STATICFILES_DIRS` maps
  `horizon/lib/angular` and `horizon/lib/angular_schema_form` to the same
  `/usr/share/javascript/angular.js` source. Django 3.2's `FileSystemFinder`
  keys storages by path, so `collectstatic` only writes the second prefix.
  The image copies the Angular bundle to `static/horizon/lib/angular/` itself.
- **nginx's default/reduced body limit rejects real images.** The server-level
  `client_max_body_size` is now `5g`; cloud images are several hundred MB and
  previously hit `413 Request Entity Too Large`.
- **`nova-api-metadata` is not a Debian package**; it ships inside `nova-api`
  and is launched with `/usr/bin/nova-metadata-wsgi`.
- **Placement 2023.1 uses system-scoped policy.** The `placement` service
  account needs a system role, otherwise Nova gets `403 Forbidden` on
  `placement:resource_providers:list` and both computes stay `down`.
  Bootstrap grants `admin` on `--system all`; `admin` implies
  `member` → `reader`.
- **Flavors cannot be created by `bootstrap`.** Creating a flavor is a Nova API
  call, but `nova-api` depends on `bootstrap` completing. The separate one-shot
  `flavors` service waits for the Nova API healthcheck and then creates the
  three lab flavors.
- **QEMU inside the privileged compute containers runs as `libvirt-qemu`**,
  which cannot open the host's `/dev/kvm` because the host and image use
  different KVM group IDs. `start-nova-compute.sh` runs QEMU as root in these
  throwaway containers so KVM probing completes quickly.

---

## Deployment plan (execution order)

This is the order the stack actually uses, and the order to follow manually.

### Phase 0 — Host and data services
1. Debian 12, fixed hostname, NTP, `/etc/hosts`, firewall.
2. MariaDB: create 10 schemas and one user per service.
3. RabbitMQ: one `openstack` user, vhost `/`, permissions.
4. Memcached: listen on the management network.

### Phase 1 — Identity and catalog
5. Install/configure Keystone (`/etc/keystone/keystone.conf`).
6. `keystone-manage db_sync`, `fernet_setup`, `credential_setup`,
   `bootstrap` (admin project/user, `RegionOne`).
7. Create `service`/`demo` projects, service users, `service` role.
8. Register all endpoints (public/internal/admin).

### Phase 2 — Core services
9. Glance: DB sync, file store, start API.
10. Placement: DB sync, start API.
11. Nova: `api_db sync`, `map_cell0`, `create_cell`, `db sync`; start
    api/metadata/scheduler/conductor/novnc.
12. Neutron: DB sync; start server and agents; create provider network.
13. Cinder: DB sync; LVM VG; start api/scheduler/volume.

### Phase 3 — Extended services
14. Swift: hash config, proxy/account/container/object configs, rings,
    storage devices, proxy filters.
15. Heat: DB sync, domain/admin, API/CFN/engine.
16. Barbican: DB upgrade, KEK, API/worker.

### Phase 4 — Compute and dashboard
17. Compute nodes: libvirt + `nova-compute`; `discover_hosts`.
18. Horizon + nginx; verify login and panels.

### Phase 5 — Verification
19. Token issue, service list, endpoint list, hypervisor list, agent list.
20. Create network/subnet/image, boot a test instance if KVM works.
21. Upload/download a Swift object; create a Heat stack; store a Barbican
    secret.

---

## Docker model → production mapping

Use this table to translate the lab into a manual install. Debian 12 package
names are shown; on RHEL/SUSE the unit names are analogous.

| Container | Debian package(s) | systemd unit | Config file | Port |
|-----------|-------------------|--------------|-------------|------|
| `keystone` | `keystone` | `keystone.service` | `/etc/keystone/keystone.conf` | 5000 |
| `glance` | `glance-api` | `glance-api.service` | `/etc/glance/glance-api.conf` | 9292 |
| `placement` | `placement-api` | `placement-api.service` | `/etc/placement/placement.conf` | 8778 |
| `nova-api` | `nova-api` | `nova-api.service` | `/etc/nova/nova.conf` | 8774 |
| `nova-api-metadata` | `nova-api` + `nova-common` (WSGI launcher) | `nova-api-metadata.service` | `/etc/nova/nova.conf` | 8775 |
| `nova-scheduler` | `nova-scheduler` | `nova-scheduler.service` | `/etc/nova/nova.conf` | — |
| `nova-conductor` | `nova-conductor` | `nova-conductor.service` | `/etc/nova/nova.conf` | — |
| `nova-novncproxy` | `nova-novncproxy` | `nova-novncproxy.service` | `/etc/nova/nova.conf` | 6080 |
| `compute1/2` | `nova-compute`, `libvirt-daemon-system`, `qemu-system-x86` | `libvirtd.service`, `nova-compute.service` | `/etc/nova/nova.conf` | — |
| `neutron-server` | `neutron-server` | `neutron-server.service` | `/etc/neutron/neutron.conf`, `plugins/ml2/ml2_conf.ini` | 9696 |
| `neutron-linuxbridge-agent-*` | `neutron-linuxbridge-agent` | `neutron-linuxbridge-agent.service` | `plugins/ml2/linuxbridge_agent.ini` | — |
| `neutron-dhcp-agent` | `neutron-dhcp-agent` | `neutron-dhcp-agent.service` | `dhcp_agent.ini` | — |
| `neutron-l3-agent` | `neutron-l3-agent` | `neutron-l3-agent.service` | `l3_agent.ini` | — |
| `neutron-metadata-agent` | `neutron-metadata-agent` | `neutron-metadata-agent.service` | `metadata_agent.ini` | — |
| `cinder-api` | `cinder-api` | `cinder-api.service` | `/etc/cinder/cinder.conf` | 8776 |
| `cinder-scheduler` | `cinder-scheduler` | `cinder-scheduler.service` | `/etc/cinder/cinder.conf` | — |
| `cinder-volume` | `cinder-volume`, `lvm2`, `tgt` | `cinder-volume.service`, `tgt.service` | `/etc/cinder/cinder.conf` | — |
| `swift-proxy` | `swift-proxy` | `swift-proxy-server.service` | `/etc/swift/proxy-server.conf` | 8080 |
| `swift-account` | `swift-account` | `swift-account-server.service` | `/etc/swift/account-server.conf` | 6202 |
| `swift-container` | `swift-container` | `swift-container-server.service` | `/etc/swift/container-server.conf` | 6201 |
| `swift-object` | `swift-object` | `swift-object-server.service` | `/etc/swift/object-server.conf` | 6200 |
| `heat-api` | `heat-api` | `heat-api.service` | `/etc/heat/heat.conf` | 8004 |
| `heat-api-cfn` | `heat-api-cfn` | `heat-api-cfn.service` | `/etc/heat/heat.conf` | 8000 |
| `heat-engine` | `heat-engine` | `heat-engine.service` | `/etc/heat/heat.conf` | — |
| `barbican-api` | `barbican-api` | `barbican-api.service` | `/etc/barbican/barbican.conf` | 9311 |
| `barbican-worker` | `barbican-worker` | `barbican-worker.service` | `/etc/barbican/barbican.conf` | — |
| `horizon` | `openstack-dashboard`, `apache2`, `libapache2-mod-wsgi-py3` | `apache2.service` | `/etc/openstack-dashboard/local_settings.py` | 80/443 |
| `db` | `mariadb-server` | `mariadb.service` | `/etc/mysql/...` | 3306 |
| `rabbitmq` | `rabbitmq-server` | `rabbitmq-server.service` | `/etc/rabbitmq/` | 5672 |
| `memcached` | `memcached` | `memcached.service` | `/etc/memcached.conf` | 11211 |
| `nginx` | `nginx` | `nginx.service` | `/etc/nginx/sites-enabled/openstack` | 80/443 |

### Production topology to target

```
                 ┌─────────────── HAProxy / keepalived VIP :443 ───────────────┐
                 │                                                             │
   ┌─────────────▼─────────────┐   ┌─────────────────────┐   ┌────────────────▼─────────────┐
   │ controller1               │   │ controller2         │   │ controller3                  │
   │ keystone, glance, nova-*  │   │ same roles          │   │ same roles                   │
   │ neutron-*, cinder-*, heat │   │                     │   │                              │
   │ horizon, barbican         │   │                     │   │                              │
   └─────────────┬─────────────┘   └──────────┬──────────┘   └──────────────┬───────────────┘
                 │                            │                             │
        ┌────────▼────────────────────────────▼─────────────────────────────▼────────┐
        │ MariaDB Galera (3)   ·   RabbitMQ quorum queues (3)   ·   Memcached (3)     │
        └──────────────────────────────────────────────────────────────────────────────┘
                 │                                                        │
        ┌────────▼────────┐                                     ┌─────────▼─────────┐
        │ compute nodes   │  ...                                │ storage nodes     │
        │ OVN/OVS + KVM   │                                     │ Ceph / LVM / SAN  │
        └─────────────────┘                                     └───────────────────┘
```

### Production hardening checklist

- **TLS everywhere**: internal CA or Let’s Encrypt; change all catalog URLs to
  `https://`; set `www_authenticate_uri`, `auth_url`, and `api_servers`.
- **Secrets**: move `.env` values to Vault/Barbican/Ansible Vault; rotate
  `BARBICAN_KEK` and back it up separately.
- **Database**: Galera 3-node, `max_connections`, backups, monitoring; never
  run MariaDB on a controller with other services in production.
- **RabbitMQ**: 3-node cluster, quorum queues, HA policies, disk alarms.
- **Memcached**: multiple nodes, SASL/firewall, `memcached_servers` list.
- **APIs**: run uwsgi/gunicorn with multiple workers under systemd; put
  HAProxy/nginx in front; rate-limit and health-check.
- **Horizon**: Apache + mod_wsgi, `DEBUG=False`, strong `SECRET_KEY`, HTTPS,
  `ALLOWED_HOSTS`, session backend shared (Redis/Memcached).
- **Nova**: real `nova-compute` on dedicated hosts; KVM, hugepages, CPU
  pinning, live migration, cells v2; `discover_hosts` automation.
- **Neutron**: OVN or OVS + DPDK/SR-IOV for production; the Linux bridge lab is
  for wiring only. Separate provider/tenant networks.
- **Cinder**: Ceph/RBD or SAN instead of loop-backed LVM; multipath, backups,
  quotas, volume encryption.
- **Glance/Swift**: Ceph RGW or a real Swift cluster with 3+ zones and
  replication; never one disk/one replica.
- **Heat/Barbican**: HA APIs, DB backups, worker scaling; Barbican HSM/PKCS#11
  instead of `simple_crypto`.
- **Observability**: Prometheus exporters, Fluentd/Vector, Ceilometer/Gnocchi,
  Aodh alarms; central logs.
- **Backups**: MariaDB dumps, Keystone fernet/credential keys, Swift rings,
  Barbican KEK, Cinder/Glance data, configs.
- **Upgrades**: pin OpenStack release, read release notes, upgrade
  controllers first, then computes; drain instances.
- **Security groups/firewall**: expose only 443 externally; management network
  for 3306/5672/11211/API ports.

---

## Manual production install sequence (condensed) 

```bash
# 0. host prep
apt update && apt install -y chrony openssl python3-pip

# 1. data services
apt install -y mariadb-server rabbitmq-server memcached
# create DBs/users exactly as db/init.sh

# 2. keystone
apt install -y keystone
# edit /etc/keystone/keystone.conf (DB, fernet)
su -s /bin/sh -c 'keystone-manage db_sync' keystone
keystone-manage fernet_setup --keystone-user keystone --keystone-group keystone
keystone-manage credential_setup --keystone-user keystone --keystone-group keystone
keystone-manage bootstrap --bootstrap-password '...' \
  --bootstrap-admin-url https://controller:5000/v3/ \
  --bootstrap-internal-url https://controller:5000/v3/ \
  --bootstrap-public-url https://controller:5000/v3/ \
  --bootstrap-region-id RegionOne
systemctl enable --now keystone

# 3. repeat per service: apt install, config, db sync, enable/start
#    glance-api, placement-api, nova-*, neutron-*, cinder-*, swift-*,
#    heat-*, barbican-*, openstack-dashboard

# 4. create users/services/endpoints with openstack CLI
#    (see scripts/bootstrap.sh for the exact catalog)

# 5. compute node
apt install -y nova-compute neutron-linuxbridge-agent
systemctl enable --now libvirtd nova-compute neutron-linuxbridge-agent

# 6. nginx + TLS in front of Horizon and APIs
```

Use `scripts/bootstrap.sh` as the authoritative list of databases, users,
roles, services, endpoints, and flavors.

---

## Operations runbook

```bash
# state
docker compose ps
docker compose logs -f --tail=100 keystone
docker compose logs -f --tail=100 bootstrap

# All `openstack` calls use the internal catalog. The wrapper sets the
# auth URL, admin credentials, and OS_INTERFACE=internal.
# (Public URLs point at nginx on the host and are unreachable inside containers.)

# keystone
docker compose exec keystone /opt/lab/os-cli.sh token issue
docker compose exec keystone /opt/lab/os-cli.sh service list
docker compose exec keystone /opt/lab/os-cli.sh endpoint list

# compute
docker compose exec nova-api nova-manage cell_v2 list_hosts
docker compose exec nova-api /opt/lab/os-cli.sh hypervisor list
docker compose exec nova-api /opt/lab/os-cli.sh compute service list

# network
docker compose exec neutron-server /opt/lab/os-cli.sh network agent list

# storage
docker compose exec cinder-api /opt/lab/os-cli.sh volume service list
docker compose exec swift-proxy swift stat

# orchestration / keys
docker compose exec heat-api /opt/lab/os-cli.sh stack list
docker compose exec barbican-api /opt/lab/os-cli.sh secret list

# restart one component
docker compose restart nova-api nova-scheduler nova-conductor
```

### Add a third compute node

1. Copy the `compute2` service block to `compute3`.
2. Give it a unique `hostname` and volume.
3. Start it; wait 60 s for `discover_hosts_in_cells_interval`.
4. Verify with `openstack hypervisor list`.

### Reset the lab

```bash
docker compose down -v      # deletes databases, images, rings, volumes
docker compose up -d
```

---

## Troubleshooting

| Symptom | Check |
|---------|-------|
| `bootstrap` exits early | `docker compose logs bootstrap`; usually DB/Keystone not ready |
| Keystone 503 | `docker compose logs keystone`; DB connection or fernet permissions |
| Horizon login loops | Keystone URL/internal endpoint; `OPENSTACK_ENDPOINT_TYPE` |
| Horizon assets 404 / `angular is not defined` | `docker compose exec horizon grep -n '^DEBUG' /etc/openstack-dashboard/local_settings.py`; ensure `local_settings.d/_0001_debian_debug.py` is absent and `static/horizon/lib/angular/angular.js` exists |
| Image upload fails in Horizon | check the static assets first, then `openstack image list` after a `POST /api/glance/images/`; Glance `500` usually means DB connections (`--max-connections`) or the image directory volume |
| Nova no hypervisors | compute logs, libvirt socket, `/dev/kvm`, `discover_hosts` |
| Neutron agents down | `openstack network agent list`, RabbitMQ, `dummy0` creation |
| Cinder volume down | `vgdisplay cinder-volumes`, `tgtd`, loop device |
| Swift 503 | ring files in `/etc/swift`, account/container/object logs |
| Heat stack create fails | `heat-engine` logs, trustee/domain setup, RabbitMQ |
| Barbican 500 | KEK base64 length, DB migration, `barbican-worker` |
| nginx 502 | backend service not up; check `docker compose ps` |

Common lab fixes:

```bash
# rebuild one image layer after config/package changes
docker compose build --no-cache

# re-run bootstrap without recreating everything
docker compose run --rm bootstrap

# inspect rendered config inside a container
docker compose exec glance cat /etc/glance/glance-api.conf

# check the Docker network / static Swift addresses
docker network inspect openstack-net
```

---

## Known limitations

1. **Nested virtualization** needs `/dev/kvm`; both computes register and are
   `up`, but actually booting an instance was not exercised in this run. If
   libvirt/KVM fails inside the container, APIs still work but guests will not
   start.
2. **Neutron** uses a `dummy0` interface; tenant traffic is isolated from the
   real LAN. This is a wiring demo, not a router.
3. **NoVNC** is proxied at `/novnc/`, but `server_proxyclient_address` is
   `127.0.0.1`; consoles need per-compute adjustment.
4. **Cinder** is `up` on a loop-backed LVM VG with `lvm_type = default` (thin
   pools need a kernel target that may be unavailable in a container). Volume
   attach across containers would still need extra iSCSI plumbing.
5. **Swift** is a single zone with one replica; production needs 3+ zones.
6. **Horizon** runs Django `runserver` with `DEBUG=True`; never expose it. The
   nginx proxy buffers must stay enlarged for the signed-cookie session.
7. **Barbican** uses `simple_crypto` with a lab KEK; production needs an HSM or
   PKCS#11 backend.
8. **Heat** API listing works; creating a real stack (trusts, nested resources)
   was not exercised end-to-end and needs a proper service user/domain review.
9. Debian ships OpenStack **2023.1 (Antelope)**; client/server microversion
   mismatches are possible with newer CLIs.
10. The image is large (~2.5 GB) because one shared layer contains every
    OpenStack package. Production splits these across hosts/packages.

---

## Layout

```
.
├── docker-compose.yml       # 36-container reference cloud
├── Dockerfile               # Debian 12 + OpenStack 2023.1 + Swift/Heat/Barbican
├── .env                     # lab credentials (production: Vault)
├── configs/                 # ${VAR} templates rendered at start
├── scripts/                 # render, wait, bootstrap, start, smoke-test
│   ├── bootstrap.sh         # schemas, users, catalog
│   ├── create-flavors.sh    # one-shot flavors (needs Nova API)
│   ├── os-cli.sh            # openstack CLI against internal catalog
│   └── smoke-test.sh        # host-side end-to-end check
├── db/init.sh               # 10 schemas + grants
├── nginx/nginx.conf         # Horizon + every API behind path prefixes
└── README.md                # plan, model, production mapping, runbook
```

The old `components/`, `images/`, `lib/`, and empty `openstack.yaml` were an
unrelated OpenShift simulation. They were archived to
`/tmp/opencode/openstack-unrelated-*.tgz` and removed from this project.

---

## Progress log

- **2026-12-10** — Inspected and cleaned the directory; archived unrelated OCP
  files.
- **2026-12-10** — Core stack written and first Debian image built.
- **2026-12-10** — Expanded to full reference cloud: Swift, Heat, Barbican,
  Nova metadata; 35 containers; public/internal catalog split; nginx path
  ingress; 10 databases.
- **2026-12-10** — `docker compose config` validates all 35 services.
- **2026-12-10** — Image rebuilt with Swift/Heat/Barbican/Nova metadata; stack
  started. Fixed Debian packaging (`nova-api-metadata`), DB init (`mariadb`
  client + missing passwords), WSGI launchers, duplicate service catalog rows,
  Neutron `linuxbridge` opt-in, Cinder thin-pool fallback, Heat tenant
  endpoints, and nginx login buffers.
- **2026-12-10** — Verified end-to-end: Horizon login + dashboard, 10 services /
  30 endpoints, 2 computes + hypervisors, 5 Neutron agents, Cinder volume,
  Swift, Heat API, Barbican secret create/list. `smoke-test.sh` covers all of
  them.
- **Next** — optional: boot a guest end-to-end (glance image → server →
  console), exercise a real Heat stack, and test volume attach with iSCSI.
- **2026-12-12** — Restarted from `docker compose down -v`. Fixed missing
  flavors (`flavors` one-shot), Placement system-scope `403` (computes `down`),
  KVM permission hang in QEMU, MariaDB connection limit (`Too many
  connections`), Horizon `DEBUG` override, missing `horizon/lib/angular` static
  assets, and verified Horizon image upload through `/api/glance/images/`.
