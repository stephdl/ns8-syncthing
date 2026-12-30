# Architecture

**English** · [Français](fr/architecture.md) · [Español](es/architecture.md) · [Italiano](it/architecture.md) · [Deutsch](de/architecture.md)

This page is for developers and for administrators who debug the module.

## Network

```mermaid
flowchart LR
    B["Browser"] -- "HTTPS host name" --> T["Traefik :443"]
    D["Other devices"] -- "sync TCP / QUIC" --> FW["Node firewall"]
    subgraph NS8["NS8 node"]
        T -- "127.0.0.1:TCP_PORT" --> POD
        FW --> POD
        subgraph POD["pod syncthing (slirp4netns)"]
            S["syncthing-app<br/>GUI :8384<br/>sync :SYNC_TCP / :UDP_PORT"]
        end
        S -- "accountprovider = 10.0.2.2" --> L["ldapproxy"]
        A["syncthing-apply-config<br/>(host)"] -- "REST + API key" --> T2["127.0.0.1:TCP_PORT"]
    end
    T2 --> S
    S -. "optional" .-> G["Public discovery<br/>and relays"]
```

The module is rootless and asks the node for two TCP ports and one UDP port.

| Variable | Published as | Inside the pod | Use |
| --- | --- | --- | --- |
| `TCP_PORT` | `127.0.0.1:TCP_PORT` | `8384` | Web interface and REST API |
| second value of `TCP_PORTS` | every address, same number | same number | Sync over TCP |
| `UDP_PORT` | every address, same number | same number | Sync over QUIC |

Syncthing listens on the same port numbers inside the pod as outside. The addresses it
announces to discovery then match the ports the node opens. `create-module` opens the two sync
ports with `agent.add_public_service`, `destroy-module` closes them.

The pod uses `slirp4netns` with `allow_host_loopback`: from inside the pod, `10.0.2.2` is the
node loopback, where ldapproxy listens. The pod maps `accountprovider` to `10.0.2.2`. Its host
name is the Syncthing host name.

The GUI listens on `0.0.0.0:8384` inside the pod. Syncthing checks the `Host` header only when
the GUI listens on a loopback address, so Traefik can forward the public host name as is.

## Components

| Container | Image | Role |
| --- | --- | --- |
| `syncthing-app` | `docker.io/syncthing/syncthing` | Syncthing, run as root inside the rootless container, so files belong to the module user on the node |

The container runs with `--image-volume=ignore`. The image declares `/var/syncthing` as a
volume: without this flag each start adds an anonymous volume, and `clone-module` fails to
transfer it. `update-module.d/20restart` removes the anonymous volumes older versions left.

### Systemd units

| Unit | Role |
| --- | --- |
| `syncthing.service` | The pod. Requires `syncthing-app.service`. |
| `syncthing-app.service` | Syncthing, with `STNOUPGRADE=1` and the API key from `state/secrets/syncthing.env`. |

### Volumes

| Volume | Path in the container | Content | Backup |
| --- | --- | --- | --- |
| `syncthing-config` | `/var/syncthing/config` | Device keys, `config.xml`, index database `index-v2`, which also holds the web sessions | Yes, except `index-v2` and the lock file |
| `syncthing-data` | `/var/syncthing/data` | Synchronized folders. Can go on an additional disk. | When `backup_data` is on |

## Settings flow

```mermaid
sequenceDiagram
    participant UI as Settings page
    participant C as configure-module
    participant A as syncthing-apply-config
    participant S as Syncthing REST API
    participant L as ldapproxy
    UI->>C: host, auth_mode, password, domain, group, toggles
    C->>C: 01 validate host, 02 validate password, domain, group
    C->>C: 05 Traefik route
    C->>C: 10 save environment, pending password, state-exclude.conf
    C->>C: 30 bind user domain
    C->>A: 80 start services, run apply
    A->>S: wait for /rest/noauth/health
    A->>S: PATCH options, default folder path
    A->>S: PATCH gui: admin password (if pending)
    A->>L: resolve the group
    A->>S: PATCH ldap, authMode ldap or static
    A->>S: POST restart when the LDAP section changed
```

`bin/syncthing-apply-config` is idempotent. It runs from `configure-module`, from
`update-module.d/10apply_config` and from the [domain events](#domain-events). It talks to the REST API
from the node, with the API key, on `127.0.0.1:TCP_PORT`. `configure-module`, the update and the events run it
under a lock, `state/apply-config.lock`, so two runs never mix.

Order and rules:

1. Options: listen addresses (plus `dynamic+https://relays.syncthing.net/endpoint` when relays
   are on), global discovery, relays, local discovery and UPnP off, usage and crash reports
   off, auto upgrade off, default folder path `/var/syncthing/data`. With `STNOUPGRADE=1` in
   the unit, Syncthing changes version only with a module update. A device name that is still
   the container id gets the host name, so other devices see a readable name.
2. Admin password: applied from `state/secrets/admin_password`, then the file is deleted, even
   when Syncthing refuses it. `ADMIN_PASSWORD_SET` is set only after success. In local mode
   with no known password, the script closes the login: it sets a new random password on `admin`
   and the `static` mode in one call. It never stores this password, and `ADMIN_PASSWORD_SET`
   does not change.
3. Login mode: the group is resolved before any change. If the directory does not answer, or
   `AUTH_MODE=ldap` has no domain or group, the previous login rules stay and the script
   exits 1. From `configure-module` that fails the task, after the environment is saved.

A copy and a domain event run the script with `--no-check`. The directory is then never a reason
to fail:

| Caller | Domain missing | Directory down or group missing |
| --- | --- | --- |
| Settings, module update, by hand | Login rules left, exit 1 | Login rules left, exit 1 |
| Restore, clone, move | Login closed, exit 0 | LDAP settings written, exit 0 |
| Domain event | Script not run, login rules left | LDAP settings written, exit 0 |

To close the login, the script sets the LDAP address to `127.0.0.1:1`, where nothing listens in the
pod, and the `ldap` mode. Syncthing refuses a login when the connection fails. The `admin` password
and the LDAP filter do not change.

With `--no-check`, OpenLDAP needs no lookup: the settings only need the group name. Active Directory
needs the DN of the group. The script tries for about 30 seconds. If the directory still does not
answer, a filter in use for the same base DN stays as it is. When the login is closed, or when the
directory does not have the group, the script keeps the DN of the current filter if its `CN` is the
group name. Else it uses `CN=<group>,CN=Users,<base>`.

Syncthing reads its LDAP section only when the GUI server starts. A change of that section
alone does not restart it, so the script calls `POST /rest/system/restart`, once, then waits
for the health check.

## Login

Syncthing has one login mode at a time: `static` (the `admin` account, bcrypt hash in
`config.xml`) or `ldap`. In `ldap` mode Syncthing binds as the user, then runs a search with
the user credentials. The login passes only when the search returns exactly one entry.

| Schema | `bindDN` | `searchBaseDN` | `searchFilter` |
| --- | --- | --- | --- |
| OpenLDAP (`rfc2307`) | `uid=%s,ou=People,<base>` | the group entry `cn=<group>,ou=Groups,<base>` | `(&(objectClass=posixGroup)(memberUid=%s))` |
| Active Directory | `%s@<realm>` | `<base>` | `(&(objectClass=user)(sAMAccountName=%s)(memberOf:1.2.840.113556.1.4.1941:=<group DN>))` |

NS8 OpenLDAP has no `memberOf`: the search reads the group entry itself. The AD filter uses the
matching rule for nested groups. The LDAP address is `accountprovider:<ldapproxy port>`, plain
LDAP: ldapproxy runs on the node.

```mermaid
sequenceDiagram
    participant B as Browser
    participant S as Syncthing
    participant L as ldapproxy
    B->>S: POST /rest/noauth/auth/password
    S->>L: bind with the bindDN of the user
    L-->>S: ok or invalid credentials
    S->>L: search searchBaseDN with searchFilter
    L-->>S: entries
    S-->>B: 204 and session cookie if one entry, else 403
```

## Secrets

| File | Content | Backup |
| --- | --- | --- |
| `state/secrets/syncthing.env` | `STGUIAPIKEY`, the REST API key | Yes |
| `state/secrets/admin_password` | Pending admin password typed by the admin, never a random one. Deleted once applied. | No |

`create-module` runs `syncthing generate` with a random admin password before the first
start, so the GUI never runs without a login.

## Backup and restore

`etc/state-include.conf` lists the secrets file and the two volumes. `bin/module-dump-state`
runs before each backup and rewrites `etc/state-exclude.conf`:

- always `volumes/syncthing-config/index-v2` and `volumes/syncthing-config/syncthing.lock`
- `volumes/syncthing-data/*` when `BACKUP_DATA` is `False`

`update-module` brings back the shipped exclude file, which is why the dump step writes it
again each time.

`restore-module/06copyenv` copies the settings. `50configure` calls `configure-module` with
`lets_encrypt` off and `copy` on. `sm.copy_settings` builds this input for a restore, a clone and a
move.

With `copy`, `configure-module` keeps the settings of the source and checks nothing: not the host
name, the user domain, the group or the admin password. A failed link to the user domain is not an
error, and `syncthing-apply-config` runs with `--no-check`. Settings never sends `copy`, so a save
gets every check.

- User domain missing: `AUTH_MODE`, `USER_DOMAIN` and `ALLOWED_GROUP` stay, and the login is closed
  until a [domain event](#domain-events) opens it.
- Local login with no known admin password: the login is closed. `get-configuration` returns
  `admin_password_set: false`, so Settings asks for a password.
- Host name used by another route: the copy gets its own route with the same host name. Traefik can
  answer with either one. Turning Let's Encrypt off on one turns it off on both.

A copy and its source share one device ID, which can disturb the sync. Each one has its own sync
ports.

## Clone

```mermaid
flowchart TD
    C["clone-module"] --> CF["50configure calls configure-module"]
    CF --> F["core 90finalize enables the units of the source"]
    F --> R{"replace?"}
    R -- "yes (move)" --> D["the core removes the source"]
    R -- "no" --> K["the source keeps running"]
```

`50configure` sends the same input as a restore, with `copy` on. A clone and its source are two
copies of one device: see [Backup and restore](#backup-and-restore) for the effects.

A clone and a move also copy a pending
`state/secrets/admin_password`: it is applied, and `ADMIN_PASSWORD_SET` becomes `True`.

A web session open on the source stays valid on a clone or a moved instance, but not after a
restore: the core copies the whole configuration volume, sessions included, while a backup leaves
`index-v2` out.

## Actions

| Action | Role |
| --- | --- |
| `create-module` | Creates the API key, generates the device keys and a random admin password, opens the sync ports. |
| `configure-module` | Validates, sets the route, saves the environment, binds the user domain, starts the services, runs the apply script. |
| `get-configuration` | Returns the settings, the sync ports, the route state and the user domains. |
| `get-sync-status` | Returns the device ID, the Syncthing version, the folder and device counts, and the sync health. |
| `restore-module` | Restores the settings, then configures. |
| `clone-module` | Copies the source, then configures. |
| `destroy-module` | Closes the sync ports and releases the user domain. |

Traefik can refuse the route, for example when a certificate cannot be obtained. The route is set
first, so a refused save leaves the old host name and login in place.

On an update, `update-module.d/10apply_config` runs the apply script while Syncthing still runs.
A failure there is logged, not fatal. Then `20restart` restarts the running services and removes old
anonymous volumes. A stopped instance stays stopped and gets the settings at the next save.

### Domain events

One handler serves `user-domain-changed` and `service-ldap-changed`. The second one is needed for an
internal domain that is removed, then created again: ldapproxy keeps the port of the removed domain,
so it does not send `user-domain-changed`.

The handler acts only when the instance uses the domain of the event and the domain exists:

1. It links the instance to the domain again when `cluster/module_domains` has no such link, even
   when the instance is stopped.
2. It runs the apply script with `--no-check` when the instance runs.

A removed domain changes nothing: the login rules stay, and logins fail. No event tells that a group
was created, so the handler does not check the group.

### Sync health

`get-sync-status` adds these fields, computed by `pypkg/syncthing_health.py`. A field is `null`
when it is unknown, never `0` by mistake. When Syncthing is stopped, `running` is `false` and all
of them are `null`. A source that fails makes only its own fields `null`. The action returns and
logs no folder or device name, path, address or error text for them.

| Field | Source | Meaning |
| --- | --- | --- |
| `folder_states` | `/rest/db/status` of each folder | Folders `up_to_date`, `incomplete`, `error` and `paused`. The sum is `folders`. |
| `data` | same calls | Local `files` and `bytes`, summed. A paused folder is not counted. |
| `folders_outside_data` | `/rest/config` | Folders whose path is not under `/var/syncthing/data`. |
| `disk` | `df` in the container | `free` and `size` of the data volume, in bytes. |
| `devices_never_connected` | `/rest/stats/device` | Other devices never seen. Paused devices are not counted. |
| `last_device_seen` | `/rest/stats/device` | UTC date of the most recent device, `""` when none was ever seen. |
| `pending_devices` | `/rest/cluster/pending/devices` | Unknown devices that ask to connect. |
| `pending_folders` | `/rest/cluster/pending/folders` | Offered folders, each counted once. |
| `listening` | `/rest/system/status` | A TCP or QUIC listener has no error. A relay does not count. |

One folder is in one state, in this order: paused, error, incomplete, up to date. The folder calls
stop after 10 seconds in total: `folder_states` and `data` are then `null`.

## Versions

The image is pinned in [build-images.sh](../build-images.sh) and updated by Renovate:

- Syncthing `2.2.0`

A Syncthing major needs a manual merge: see [renovate.json](../renovate.json).
