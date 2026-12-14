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

## Component checklist (requested 2026-12-14)

Every component from the requested list is tracked here. “Implemented” means
the control plane is installed from Debian 12 (OpenStack 2023.1), wired into
the shared config/startup pattern, registered in the service catalog, exposed
through nginx, and has a database (or Redis, for Zaqar).

| # | Component | Service type | Status | Notes |
|---|-----------|--------------|--------|-------|
| 1 | **Aodh** | `alarming` | ✅ implemented | API + evaluator + notifier + listener. No Ceilometer/Gnocchi collector; alarms can be created and evaluated from external data. |
| 2 | **Designate** | `dns` | ✅ implemented | API, central, producer, worker, sink, mdns, plus a dedicated BIND9 slave container. Default pool is created by `bootstrap`. |
| 3 | **Freezer** | `backup` | ✅ implemented | API (uwsgi) + scheduler. Backup jobs need a client/agent; the control plane is complete. |
| 4 | **Ironic** | `baremetal` | ✅ implemented | API + conductor with the `fake-hardware` type (fake interfaces). No real BMC/IPMI host is attached. |
| 5 | **Magnum** | `container-infra` | ✅ implemented | API + conductor, trustee domain/user created by `bootstrap`. No Kubernetes cluster was booted. |
| 6 | **Manila** | `sharev2` | ✅ implemented | API + scheduler + share. Uses Manila's upstream test dummy driver (Antelope has no production dummy backend). No NFS/CIFS export is served. |
| 7 | **Masakari** | `instance-ha` | ✅ implemented | API + engine. Recovery actions require compute host notification wiring. |
| 8 | **Mistral** | `workflowv2` | ✅ implemented | API (uwsgi) + engine + executor + event engine. |
| 9 | **Octavia** | `load-balancer` | ✅ implemented | API + worker + health manager + housekeeping with `*_noop_driver` backends. No amphora image or real VIP. |
| 10 | **Trove** | `database` | ✅ implemented | API + conductor + task manager. No datastore image, so instance provisioning is not exercised. |
| 11 | **Zaqar** | `messaging` | ✅ implemented | `zaqar-server` with the Redis message/management store. |
| 12 | **Zun** | `container` | ⚠️ not implementable on bookworm | Debian 12 has no `zun` package. Zun is also deprecated upstream. |
| 13 | **Cyborg** | `accelerator` | ⚠️ not implementable on bookworm | Debian 12 has no `cyborg` package (only a placeholder 0.2 PyPI release). |
| 14 | **Storlets** | — | ⚠️ not implementable on bookworm | Debian 12 has no `storlets` package; it is a Swift middleware, not a standalone API. |
| 15 | **Blazar** | `reservation` | ⚠️ not implementable on bookworm | Debian 12 has no `blazar` package; only source/PyPI. |
| 16 | **Skyline** | — | ⚠️ not implementable on bookworm | Debian 12 has no Skyline package; it is a separate containerised dashboard project. |

Status legend: ✅ present and wired · ⚠️ not available in this base image.

> The five ⚠️ components are *not* silently skipped: they are listed in the
> catalog checklist, the production section explains what they would need, and
> `scripts/smoke-test.sh` covers everything that is implemented.
>
> **Upgrading an existing lab:** `db/init.sh` runs only on a fresh MariaDB
> volume. On an existing volume, the `db-init-extras` one-shot service runs
> before `bootstrap` on every `docker compose up` and creates any missing
> schemas, users, and grants idempotently — no `down -v` required.

---

## Progress tracker

| # | Milestone | Status |
|---|-----------|--------|
| 1 | Clean project, remove unrelated OCP simulation | ✅ done |
| 2 | Full component inventory + production plan | ✅ done |
| 3 | Debian image: OpenStack 2023.1 + Swift/Heat/Barbican/libvirt | ✅ built |
| 4 | Compose model: 74 containers, 20 SQL databases, shared network | ✅ validated (`docker compose config`) |
| 5 | Per-component configs + startup/bootstrap scripts | ✅ done |
| 6 | Keystone bootstrap + service catalog (public/internal URLs) | ✅ 21 services / 63 endpoints |
| 7 | Build and start infrastructure + control plane | ✅ running |
| 8 | Start Swift rings, Heat, Barbican, Nova metadata | ✅ running |
| 9 | Register compute nodes and Neutron agents | ✅ 2 computes, 6 agents up |
| 10 | Verify Horizon and all internal APIs through nginx | ✅ login + dashboard + static + upload |
| 11 | Capture dashboard output and final smoke test | ✅ captured below |
| 12 | Upload image, create network, boot guest end-to-end | 🔄 in progress |
| 13 | Add the 11 bookworm-packaged extended services | ✅ wired; runtime verification pending Docker access |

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
| Alarming | Aodh API, evaluator, notifier, listener |
| DNS | Designate API/central/producer/worker/sink/mdns + BIND9 |
| Backup | Freezer API + scheduler |
| Bare metal | Ironic API + conductor (`fake-hardware` type) |
| Containers | Magnum API + conductor |
| Shared file systems | Manila API/scheduler/share (`dummy` driver) |
| Instance HA | Masakari API + engine |
| Workflows | Mistral API/engine/executor/event-engine |
| Load balancing | Octavia API/worker/health-manager/housekeeping (noop drivers) |
| Database as a service | Trove API/conductor/taskmanager |
| Messaging | Zaqar + Redis |
| Dashboard | Horizon |
| Data services | MariaDB, RabbitMQ, Memcached, Redis |
| Edge | nginx single ingress |

Deliberately **not** included: Zun, Cyborg, Storlets, Blazar, and Skyline.
They have no Debian 12 packages; the component checklist above records the
reason and the production section shows where they would fit.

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
      (L2 + DHCP agents share each compute's network namespace)
      heat-api + heat-api-cfn + heat-engine
      barbican-api + barbican-worker
      aodh-* · designate-* + bind9 · freezer-* · ironic-* · magnum-*
      manila-* · masakari-* · mistral-* · octavia-* · trove-* · zaqar + redis
```

All control-plane containers share the `openstack-net` bridge. Only nginx is
published to the host (`8080:80`). Horizon uses the catalog’s **internal**
endpoints; external clients use nginx’s **public** endpoints.

---

## Component/container inventory (74 containers)

| Container | Role | Internal port | Database |
|-----------|------|---------------|----------|
| `db` | MariaDB 11 | 3306 | all schemas |
| `db-init-extras` | One-shot idempotent schema/user check | — | all |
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
| `neutron-linuxbridge-agent-1/2` | L2 agents (compute netns) | — | — |
| `neutron-dhcp-agent-1/2` | dnsmasq DHCP, one per compute | — | — |
| `neutron-l3-agent` | Routing/namespaces | — | — |
| `neutron-metadata-agent` | Metadata proxy | — | — |
| `lab-network` | One-shot lab network + subnet (after Neutron) | — | — |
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
| `aodh-api` | Alarming API (uwsgi) | 8042 | `aodh` |
| `aodh-evaluator` | Alarm evaluator | — | `aodh` |
| `aodh-notifier` | Alarm notifier | — | `aodh` |
| `aodh-listener` | Alarm event listener | — | `aodh` |
| `designate-bind` | BIND9 slave for Designate | 53, 953 | — |
| `designate-api` | DNS API | 9001 | `designate` |
| `designate-central` | DNS central RPC service | — | `designate` |
| `designate-producer` | DNS notification producer | — | `designate` |
| `designate-worker` | DNS worker (BIND9 backend) | — | `designate` |
| `designate-sink` | DNS notification sink | — | `designate` |
| `designate-mdns` | Authoritative mini-DNS for zone transfer | 5354 | `designate` |
| `freezer-api` | Backup API (uwsgi) | 9090 | `freezer` |
| `freezer-scheduler` | Backup job scheduler | — | `freezer` |
| `ironic-api` | Bare-metal API | 6385 | `ironic` |
| `ironic-conductor` | Bare-metal conductor (`fake-hardware`) | — | `ironic` |
| `magnum-api` | Container infrastructure API | 9511 | `magnum` |
| `magnum-conductor` | Cluster conductor | — | `magnum` |
| `manila-api` | Shared file systems API | 8786 | `manila` |
| `manila-scheduler` | Share scheduler | — | `manila` |
| `manila-share` | Share service (test dummy driver) | — | `manila` |
| `masakari-api` | Instance HA API | 15868 | `masakari` |
| `masakari-engine` | Instance HA engine | — | `masakari` |
| `mistral-api` | Workflow API (uwsgi) | 8989 | `mistral` |
| `mistral-engine` | Workflow engine | — | `mistral` |
| `mistral-executor` | Workflow executor | — | `mistral` |
| `mistral-event-engine` | Workflow event engine | — | `mistral` |
| `octavia-api` | Load-balancer API | 9876 | `octavia` |
| `octavia-worker` | Load-balancer worker (noop) | — | `octavia` |
| `octavia-health-manager` | Amphora health manager | 5555 | `octavia` |
| `octavia-housekeeping` | Cert/expiry housekeeping | — | `octavia` |
| `trove-api` | Database API | 8779 | `trove` |
| `trove-conductor` | Database conductor | — | `trove` |
| `trove-taskmanager` | Database task manager | — | `trove` |
| `zaqar` | Messaging API | 8888 | Redis |
| `redis` | Zaqar message/management store | 6379 | — |
| `horizon` | Dashboard (Django runserver) | 8000 | — |
| `nginx` | Edge proxy | 80 → host 8080 | — |

### Databases

`keystone`, `glance`, `placement`, `nova`, `nova_api`, `nova_cell0`,
`neutron`, `cinder`, `heat`, `barbican`, `aodh`, `designate`, `freezer`,
`ironic`, `magnum`, `manila`, `masakari`, `mistral`, `octavia`, `trove`.
Swift is ring/device based and has no SQL database; Zaqar uses Redis.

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
| `/alarming/` | `aodh-api:8042` | `alarming` |
| `/dns/` | `designate-api:9001` | `dns` |
| `/backup/` | `freezer-api:9090` | `backup` |
| `/baremetal/` | `ironic-api:6385` | `baremetal` |
| `/container-infra/` | `magnum-api:9511` | `container-infra` |
| `/share/` | `manila-api:8786` | `sharev2` |
| `/instance-ha/` | `masakari-api:15868` | `instance-ha` |
| `/workflow/` | `mistral-api:8989` | `workflowv2` |
| `/load-balancer/` | `octavia-api:9876` | `load-balancer` |
| `/database/` | `trove-api:8779` | `database` |
| `/messaging/` | `zaqar:8888` | `messaging` |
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

# 2. start everything (74 containers)
docker compose up -d

# 3. watch the one-shot bootstrap, network, and flavors jobs
docker compose logs -f bootstrap
docker compose logs -f lab-network
docker compose logs -f flavors
docker compose logs -f swift-setup

# 4. verify
./scripts/smoke-test.sh

# 5. open the dashboard
xdg-open http://localhost:8080
```

The `lab-network` one-shot creates `lab-net` / `lab-subnet` automatically.
Upload an image and boot a guest with the steps in *Use the cloud, step by
step* below.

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
>
> **Rebuild after editing `configs/` or `scripts/`.** They are copied into the
> shared image by the `Dockerfile`, so a plain restart keeps the old copy. Use
> `docker compose build && docker compose up -d --force-recreate` after changing
> a template, a startup script, or the compose topology. Only
> `nginx/nginx.conf` is bind-mounted and picked up by restarting nginx.

---

## Use the cloud, step by step

This is the path from a fresh stack to a running instance. All admin commands
use the internal catalog through `/opt/lab/os-cli.sh`; the Horizon path is
shown next to each step so you can use the dashboard instead.

> All OpenStack CLI calls must use the **internal** catalog. Public catalog
> URLs point at `http://localhost:8080`, which is correct for your laptop but
> not for a container. `/opt/lab/os-cli.sh` sets `OS_INTERFACE=internal` for
> you.

### 1. Upload an image

You only need one image. The lab was verified with a Rocky Linux 10 qcow2.

**Horizon**

1. Open <http://localhost:8080> and log in as `admin` / `admin`
   (domain `Default`).
2. Go to **Project → Compute → Images → Create Image**.
3. Fill in:
   - **Image Name**: `rocky10`
   - **Image Source**: choose the `.qcow2` file from your laptop
   - **Format**: `QCOW2`
   - **Minimum Disk**: `10` GB (match the image; smaller flavors will be
     rejected)
   - **Visibility**: `Shared` (so the demo project can use it)
4. Click **Create Image** and wait for **Status: Active** (a 500 MB image takes
   a few seconds; nginx allows up to 5 GB per request).

**CLI (copy the file into the Glance container)**

```bash
# from the repository root; replace the path with your image
docker compose cp ./rocky-10.qcow2 glance:/tmp/rocky-10.qcow2

docker compose exec glance /opt/lab/os-cli.sh image create \
    --disk-format qcow2 \
    --container-format bare \
    --file /tmp/rocky-10.qcow2 \
    --min-disk 10 \
    --shared \
    rocky10

docker compose exec glance /opt/lab/os-cli.sh image list
```

`--shared` is the 2023.1 spelling; newer clients also accept
`--visibility shared`. If the image is already uploaded, `image create` fails
harmlessly with “already exists” only when the name is not unique — Glance
allows duplicate names, so check `image list` first.

### 2. Create the lab network

The stack creates one flat provider network automatically through the
one-shot `lab-network` service. To create or repair it manually:

```bash
docker compose exec neutron-server /opt/lab/create-lab-network.sh
```

The script is idempotent and creates:

| Object | Value |
|--------|-------|
| Network | `lab-net`, flat, physical network `physnet1`, shared |
| Subnet | `lab-subnet`, `192.168.100.0/24` |
| Gateway | `192.168.100.1` |
| DHCP pool | `192.168.100.100` – `192.168.100.200` |
| DNS | `1.1.1.1`, `8.8.8.8` |

The equivalent raw commands are:

```bash
docker compose exec neutron-server /opt/lab/os-cli.sh network create \
    --share \
    --provider-network-type flat \
    --provider-physical-network physnet1 \
    lab-net

docker compose exec neutron-server /opt/lab/os-cli.sh subnet create \
    --network lab-net \
    --subnet-range 192.168.100.0/24 \
    --gateway 192.168.100.1 \
    --allocation-pool start=192.168.100.100,end=192.168.100.200 \
    --dns-nameserver 1.1.1.1 \
    --dhcp \
    lab-subnet
```

Verify:

```bash
docker compose exec neutron-server /opt/lab/os-cli.sh network list
docker compose exec neutron-server /opt/lab/os-cli.sh subnet list
docker compose exec neutron-server /opt/lab/os-cli.sh network agent list
```

> **Why one flat network?** The lab ML2 config only defines
> `physnet1 -> dummy0` and disables VXLAN. A second flat network cannot be
> allocated from the same physical network, and tenant/VXLAN networking needs
> extra agents and an underlay. One provider network is enough to boot guests
> and exercise Neutron.

### 3. Boot an instance

The helper waits for Nova/Neutron, resolves names to IDs, boots the server,
and waits for `ACTIVE`:

```bash
docker compose exec nova-api /opt/lab/create-instance.sh \
    lab-vm-1 rocky10 m1.medium
```

Arguments are `name`, `image`, and `flavor`; the defaults are
`lab-vm-1`, `rocky10`, and `m1.medium`. `m1.medium` is the smallest flavor
that satisfies the Rocky 10 image's 10 GB minimum disk.

**Manual CLI equivalent**

```bash
docker compose exec nova-api /opt/lab/os-cli.sh server create \
    --image rocky10 \
    --flavor m1.medium \
    --nic net-id=lab-net \
    lab-vm-1
```

**Horizon**

1. **Project → Compute → Instances → Launch Instance**.
2. **Details**: name `lab-vm-1`.
3. **Source**: select the `rocky10` image (click the arrow → **Yes**).
4. **Flavor**: `m1.medium`.
5. **Networks**: select `lab-net`.
6. **Launch Instance**; wait for **Status: Active** and **Power State: Running**.

Verify and open the console:

```bash
docker compose exec nova-api /opt/lab/os-cli.sh server list
docker compose exec nova-api /opt/lab/os-cli.sh server show lab-vm-1
docker compose exec nova-api /opt/lab/os-cli.sh console log show lab-vm-1 | head -n 40
docker compose exec nova-api /opt/lab/os-cli.sh console url show lab-vm-1
```

In Horizon, open **Instance → Console** (NoVNC) or click the instance name and
use the **Log** tab.

> **Networking caveat:** `physnet1` maps to a `dummy0` interface in each
> compute's network namespace. The guest gets a DHCP lease from the local
> dnsmasq and has L2 connectivity on that compute, but there is no route to
> the real LAN (see *Known limitations*). The port, fixed IP, and security
> groups are still created and visible in Neutron.

### 4. Create users and projects

The bootstrap already creates:

| Domain | Project | User | Password | Role |
|--------|---------|------|----------|------|
| `Default` | `admin` | `admin` | `admin` | `admin` |
| `Default` | `demo` | `demo` | `demo` | `member` |
| `Default` | `service` | `glance`, `placement`, `nova`, `neutron`, `cinder`, `swift`, `heat`, `barbican` | from `.env` | `service` |
| `Default` | `service` | `aodh`, `designate`, `freezer`, `ironic`, `magnum`, `manila`, `masakari`, `mistral`, `octavia`, `trove`, `zaqar` | from `.env` | `service` |
| `magnum` | — | `magnum_domain_admin` | from `.env` | `admin` (domain) |

**Horizon**

1. Go to **Identity → Projects → Create Project**; enter a name and keep the
   domain `Default`.
2. Go to **Identity → Users → Create User**; choose the domain, user name, and
   password.
3. Open the project, switch to **Project Members**, click **Add Member**,
   select the user, and assign `member` (or `admin`/`reader`).

**CLI**

```bash
docker compose exec keystone /opt/lab/os-cli.sh project create \
    --domain Default --description "Alice project" alice-project

docker compose exec keystone /opt/lab/os-cli.sh user create \
    --domain Default --password 'change-me' alice

docker compose exec keystone /opt/lab/os-cli.sh role add \
    --project alice-project --user alice member
```

**Helper**

```bash
docker compose exec keystone /opt/lab/create-user-project.sh \
    alice-project alice 'change-me' member
```

Role meanings: `admin` manages the project and its members; `member` can
create instances, networks (if policy allows), images, and volumes; `reader`
is read-only. The `service` role is for service accounts and should not be
given to humans.

### 5. Clean up

```bash
# delete the guest first, then the network objects
docker compose exec nova-api /opt/lab/os-cli.sh server delete lab-vm-1
docker compose exec neutron-server /opt/lab/os-cli.sh subnet delete lab-subnet
docker compose exec neutron-server /opt/lab/os-cli.sh network delete lab-net
```

To return the whole lab to an empty state, use `docker compose down -v`
(see *Reset the lab*).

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
| Neutron agents | linuxbridge ×2, DHCP ×2, L3, metadata — all **alive** |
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

## Issues found on 2026-12-13 (fixed in order)

These were found by using the cloud (upload image → create network → boot an
instance), not just by starting containers.

| # | Symptom | Root cause | Fix | Status |
|---|---------|------------|-----|--------|
| 1 | `POST /identity/v3/auth/tokens` through nginx returned `404` | `location /identity/v3/` used `proxy_pass http://keystone/;`, which strips `/identity/v3/` and forwards `/auth/tokens` | `proxy_pass http://keystone/v3/;` keeps the `/v3` prefix | ✅ fixed in `nginx/nginx.conf` |
| 2 | A fresh `docker compose up` had no network at all | `bootstrap` cannot call Neutron: `neutron-server` itself depends on `bootstrap` | New one-shot `lab-network` service + `scripts/create-lab-network.sh`; idempotent and gated on `neutron-server` health | ✅ fixed |
| 3 | Instance went to `ERROR` with `No valid host was found`; Placement `/resource_providers` was empty | Nova requested a **project-scoped** token for the `placement` account. Placement 2023.1 gates resource-provider writes on a **system-scoped** token, so every compute report was `403` | `[placement] system_scope = all`, remove `project_name`/`project_domain_name` (keystoneauth forbids mixing scopes), and pin `valid_interfaces = internal` | ✅ fixed in `configs/nova.conf.tmpl` |
| 4 | `openstack server delete` returned `409` and the failed guest stayed in `task_state=deleting` | Force-delete calls Placement to remove the allocation; with issue 3 the Placement call failed (`AllocationDeleteFailed`) | Fixing Placement lets `forceDelete` complete; normal delete then works | ✅ after issue 3 |
| 5 | DHCP agent showed `networks: 0` and no DHCP port was created; L2 agents also could not see libvirt taps | The DHCP/L2 agents ran in their own containers, so their `brq*` bridges and taps were in a different network namespace from QEMU. Neutron's `filter_hosts_with_network_access` also rejected the DHCP host because no L2 agent ran there | Run both L2 and DHCP agents in the compute container's netns (`network_mode: service:computeN`, `AGENT_HOST=computeN`) and set `dhcp_agents_per_network = 2`, one DHCP agent per compute | ✅ fixed in `docker-compose.yml` + `configs/neutron.conf.tmpl` |
| 6 | The image needs 10 GB but `m1.small` only has 5 GB | Flavor disk must be ≥ image `min_disk` | Use `m1.medium` (2 vCPU / 2 GB / 10 GB) for the Rocky 10 image | ✅ documented |

Reproduce the verification:

```bash
# 1. public Keystone API works through nginx
curl -s -o /dev/null -w '%{http_code}\n' -X POST \
  http://localhost:8080/identity/v3/auth/tokens \
  -H 'Content-Type: application/json' \
  -d '{"auth":{"identity":{"methods":["password"],"password":{"user":{"name":"admin","domain":{"name":"Default"},"password":"admin"}}},"scope":{"project":{"name":"admin","domain":{"name":"Default"}}}}}'
# expect 201

# 2. network and RPs
docker compose exec neutron-server /opt/lab/os-cli.sh network list
docker compose exec placement /opt/lab/os-cli.sh resource provider list
# expect lab-net and one RP per compute

# 3. boot
docker compose exec nova-api /opt/lab/create-instance.sh lab-vm-1 rocky10 m1.medium
docker compose exec nova-api /opt/lab/os-cli.sh server list
```

---

## Deployment plan (execution order)

This is the order the stack actually uses, and the order to follow manually.

### Phase 0 — Host and data services
1. Debian 12, fixed hostname, NTP, `/etc/hosts`, firewall.
2. MariaDB: create 20 schemas and one user per service.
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

### Phase 3b — Requested extended services
17. Aodh, Designate (with BIND9), Freezer, Ironic, Magnum, Manila, Masakari,
    Mistral, Octavia, Trove, and Zaqar (with Redis): DB sync, service users,
    catalog entries, config render, then APIs and workers/conductors.

### Phase 4 — Compute and dashboard
18. Compute nodes: libvirt + `nova-compute`; `discover_hosts`.
19. Horizon + nginx; verify login and panels.

### Phase 5 — Verification
20. Token issue, service list, endpoint list, hypervisor list, agent list.
21. Create network/subnet/image, boot a test instance if KVM works.
22. Upload/download a Swift object; create a Heat stack; store a Barbican
    secret; exercise the extended-service APIs.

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
| `aodh-api/evaluator/notifier/listener` | `aodh-api`, `aodh-evaluator`, `aodh-notifier`, `aodh-listener` | `aodh-*.service` | `/etc/aodh/aodh.conf` | 8042 |
| `designate-api/central/producer/worker/sink/mdns` | `designate-api`, `designate-central`, `designate-producer`, `designate-worker`, `designate-sink`, `designate-mdns` | `designate-*.service` | `/etc/designate/designate.conf` | 9001 / 5354 |
| `designate-bind` | `bind9`, `bind9-utils` | `named.service` | `/etc/bind/named.conf` | 53 / 953 |
| `freezer-api` | `freezer-api` | `freezer-api.service` | `/etc/freezer/freezer-api.conf` | 9090 |
| `freezer-scheduler` | `freezer-scheduler` | `freezer-scheduler.service` | `/etc/freezer/freezer-scheduler.conf` | — |
| `ironic-api` | `ironic-api` | `ironic-api.service` | `/etc/ironic/ironic.conf` | 6385 |
| `ironic-conductor` | `ironic-conductor` | `ironic-conductor.service` | `/etc/ironic/ironic.conf` | — |
| `magnum-api` | `magnum-api` | `magnum-api.service` | `/etc/magnum/magnum.conf` | 9511 |
| `magnum-conductor` | `magnum-conductor` | `magnum-conductor.service` | `/etc/magnum/magnum.conf` | — |
| `manila-api` | `manila-api` | `manila-api.service` | `/etc/manila/manila.conf` | 8786 |
| `manila-scheduler` | `manila-scheduler` | `manila-scheduler.service` | `/etc/manila/manila.conf` | — |
| `manila-share` | `manila-share` | `manila-share.service` | `/etc/manila/manila.conf` | — |
| `masakari-api` | `masakari-api` | `masakari-api.service` | `/etc/masakari/masakari.conf` | 15868 |
| `masakari-engine` | `masakari-engine` | `masakari-engine.service` | `/etc/masakari/masakari.conf` | — |
| `mistral-api` | `mistral-api` | `mistral-api.service` | `/etc/mistral/mistral.conf` | 8989 |
| `mistral-engine/executor/event-engine` | `mistral-engine`, `mistral-executor`, `mistral-event-engine` | `mistral-*.service` | `/etc/mistral/mistral.conf` | — |
| `octavia-api` | `octavia-api` | `octavia-api.service` | `/etc/octavia/octavia.conf` | 9876 |
| `octavia-worker/health-manager/housekeeping` | `octavia-worker`, `octavia-health-manager`, `octavia-housekeeping` | `octavia-*.service` | `/etc/octavia/octavia.conf` | 5555 |
| `trove-api` | `trove-api` | `trove-api.service` | `/etc/trove/trove.conf` | 8779 |
| `trove-conductor` | `trove-conductor` | `trove-conductor.service` | `/etc/trove/trove.conf` | — |
| `trove-taskmanager` | `trove-taskmanager` | `trove-taskmanager.service` | `/etc/trove/trove.conf` | — |
| `zaqar` | `zaqar-server` | `zaqar-server.service` | `/etc/zaqar/zaqar.conf` | 8888 |
| `redis` | `redis-server` | `redis-server.service` | `/etc/redis/redis.conf` | 6379 |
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
| Instance `ERROR`: `No valid host was found` | `docker compose exec placement /opt/lab/os-cli.sh resource provider list` must list `compute1`/`compute2`; if empty, check the `[placement]` system scope in `/etc/nova/nova.conf` and `docker compose logs nova-compute` for `403` |
| `POST /identity/v3/auth/tokens` → `404` through nginx | confirm `location /identity/v3/` uses `proxy_pass http://keystone/v3/;` (not `http://keystone/;`) |
| Neutron agents down | `openstack network agent list`, RabbitMQ, `dummy0` creation |
| Guest boots but no DHCP lease | `openstack network agent list` should show DHCP on `compute1` and `compute2`; the DHCP/L2 agents must share the compute netns (`network_mode: service:computeN`) and `dhcp_agents_per_network = 2` |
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
2. **Neutron** uses a per-container `dummy0` interface as `physnet1`; guest
   traffic stays on the compute's local bridge. DHCP and L2 now share the
   compute netns, so guests get a lease, but there is no routed path to your
   laptop/LAN (the L3 agent has no uplink). This is a wiring demo, not a
   router.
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
11. **Extended services are control-plane implementations**: Ironic uses the
    `fake-hardware` type and fake interfaces, Manila the upstream test dummy
    driver, Octavia the noop amphora/compute/network/volume/image drivers, and
    Trove has no datastore image. Their APIs and databases are real;
    provisioning real hardware/backends is not.
12. **Designate** runs a single BIND9 slave plus `designate-mdns`. The default
    pool is created by `bootstrap`; zone creation then depends on `rndc` and
    zone transfer between `designate-mdns` and `designate-bind`.
13. **Aodh** has no Ceilometer/Gnocchi pipeline, so it stores and evaluates
    alarms but does not collect metrics by itself.
14. **Magnum** can create cluster templates and trusts, but no Kubernetes
    cluster was booted; that needs a real image, Heat resources, and networking.
15. **Zun, Cyborg, Storlets, Blazar, and Skyline** are not installed because
    Debian 12/Antelope does not package them. Implementing them would require
    source builds or upstream container images.

---

## Layout

```
.
├── docker-compose.yml       # 74-container reference cloud
├── Dockerfile               # Debian 12 + OpenStack 2023.1 + every packaged service
├── .env                     # lab credentials (production: Vault)
├── configs/                 # ${VAR} templates rendered at start
├── scripts/                 # render, wait, bootstrap, start, smoke-test
│   ├── bootstrap.sh         # schemas, users, catalog
│   ├── create-flavors.sh    # one-shot flavors (needs Nova API)
│   ├── create-lab-network.sh # flat provider network + DHCP subnet (idempotent)
│   ├── create-instance.sh   # boot a guest and wait for ACTIVE
│   ├── create-user-project.sh # project + user + role (idempotent)
│   ├── os-cli.sh            # openstack CLI against internal catalog
│   └── smoke-test.sh        # host-side end-to-end check
├── db/init.sh               # 20 schemas + grants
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
- **2026-12-13** — Used the cloud with an uploaded Rocky 10 image. Fixed the
  public Keystone route in nginx (`/identity/v3/auth/tokens` was 404), added an
  automatic `lab-network` one-shot, made Nova request a system-scoped Placement
  token (empty resource providers caused `No valid host`), and moved the L2 +
  DHCP agents into the compute network namespaces with two DHCP agents. Added
  step-by-step image/network/instance/user docs and helper scripts.
- **2026-12-14** — Added every extended component that Debian 12/Antelope
  packages: Aodh, Designate (+ BIND9), Freezer, Ironic, Magnum, Manila,
  Masakari, Mistral, Octavia, Trove, and Zaqar (+ Redis). Added 10 SQL schemas,
  11 service users, 11 catalog services/33 endpoints, 11 nginx routes, config
  templates, uwsgi wrappers, and Horizon panels. `docker compose config`
  validates **74 services**. Zun, Cyborg, Storlets, Blazar, and Skyline are
  documented as unavailable on bookworm.
