# Admin guide

**English** · [Français](fr/admin-guide.md) · [Español](es/admin-guide.md) · [Italiano](it/admin-guide.md) · [Deutsch](de/admin-guide.md)

This guide is for the NS8 administrator who installs and runs Syncthing.

## What you can do with it

The instance is an always-on Syncthing device in your server room. People sync their folders
between their laptop, desktop and phone through it, and the cluster backup keeps a copy.

- Keep work folders the same on several devices of one person.
- Collect files from phones and laptops on the server, backed up every night.
- Share a team folder: every device of the team gets the same files.

Syncthing has no web page to open files and no public share link. The files live in plain
folders on each device. For that, use Nextcloud or a similar module.

## What an instance is

One instance is one Syncthing device, with one device ID. Syncthing has no user accounts: the
login only protects its web interface. Everyone who logs in sees and manages all its folders
and all its devices.

Access to the files is per device, not per login. A device gets only the folders shared with
it. A folder shared with the devices of Alice never reaches the devices of Bob, even on the
same instance.

## Two ways to run it

```mermaid
flowchart LR
    subgraph shared["Shared instance, run by IT"]
        S["syncthing1"]
    end
    A1["Laptop of Alice"] <-- "folder alice" --> S
    A2["Phone of Alice"] <-- "folder alice" --> S
    B1["Desktop of Bob"] <-- "folder bob" --> S
    B2["Laptop of Bob"] <-- "folder team" --> S
    A1 <-- "folder team" --> S
```

| | Shared instance, run by IT | One instance per person or team |
| --- | --- | --- |
| Who logs in to the web interface | The IT team only | Each person or team |
| Who adds devices and folders | IT, on request | The users themselves |
| Instances, ports, host names | One | One set per person or team |
| Folders an admin can see | All | Only those of their own instance |
| Good for | Most companies, from a few to a few hundred people | Autonomous teams, sensitive folders IT must not manage |

### Shared instance, run by IT

Install one instance. Set the login to the local `admin` account, or to a small IT group of the
user domain. Users never open the web interface of the server.

For each person:

1. The person installs Syncthing on their devices and sends you each device ID. The
   [User guide](user-guide.md#connect-your-device-to-the-server) shows where to find it.
2. Send them the device ID of the server, and its address when global discovery is off. Both
   are on the Status page, under **Connect a device**.
3. In the server web interface, add each device with **Add Remote Device**. Name it after the
   person and the device, for example `Alice laptop`.
4. Create a folder for the person, under `/var/syncthing/data`, and share it with their
   devices only.
5. The person accepts the server and the folder on each device.

For a team folder, create one folder and share it with the devices of every member.

When a person leaves, remove their devices in the server web interface. Their copies stop
syncing at once. The files stay on the server and in the backup.

Use **Device Group** and **Folder Group** in the Syncthing web interface to sort devices and
folders by person or team.

### One instance per person or team

Install one instance for each person or team that manages its own folders. Set the domain login
with a group that holds only that person or team. Each instance has its own host name, its own
sync ports and its own backup.

The users follow the whole [User guide](user-guide.md) on their own instance.

Each instance runs its own Syncthing and asks the node for three ports. Past a few dozen
instances on one node, the shared instance is easier to run.

## Install

```sh
add-module ghcr.io/stephdl/syncthing:latest 1
```

The command prints the instance name, for example `syncthing1`. At install time the module:

- creates the device keys, so the device ID exists from the start
- sets a random password on the `admin` account: nobody can log in until you choose one
- asks the node for three ports and opens two of them in the firewall

| Port | Protocol | Use | Open in the firewall |
| --- | --- | --- | --- |
| first TCP port | TCP | Web interface, for Traefik | No, `127.0.0.1` only |
| second TCP port | TCP | Sync connections | Yes |
| UDP port | UDP | Sync connections over QUIC | Yes |

The Settings page and the Status page show the two sync ports.

### Additional disk

The synchronized files can live on an additional disk of the node. When the node has one, the
install dialog lets you choose a disk for the `syncthing-data` volume.

From the command line, give the mount point of the disk:

```sh
api-cli run cluster/add-module --data '{"image":"ghcr.io/stephdl/syncthing:latest","node":1,"volumes":{"syncthing-data":"/srv/pool0"}}'
```

The choice is made when the instance is created. To move an instance to another disk, move it
in the software center and pick the disk.

## Before the first configuration

Syncthing needs one host name for its web interface, for example `sync.example.org`. Create
the DNS record before you save with Let's Encrypt. A failed request is cached as `NXDOMAIN` by
public resolvers for up to 30 minutes.

Without Let's Encrypt, Traefik serves a self-signed certificate and the browser shows a
warning. HTTP is always redirected to HTTPS: the login sends a password.

Devices can also use the host name, in the address shown on the Status page. It must resolve to
this node.

## Settings

The page has four sections. **Save** stays at the bottom of the window. A field that is
refused shows its error under it, and the first one gets the focus.

| Section | Field | Meaning |
| --- | --- | --- |
| Web access | Syncthing host name | Host name of the web interface, also used in the address given to devices. It must contain a dot and must not be used by another route. Changing it restarts the instance. See [Change the host name](#change-the-host-name). |
| Web access | Let's Encrypt | Request a certificate for the host name. |
| Login to the web interface | Login mode | **Local admin account** or **Members of a group of a user domain**. |
| Login to the web interface | Password of the admin account | Password of the `admin` account. Required at the first save in local mode, then leave the toggle off to keep it. From 8 characters to 72 bytes, with lowercase and uppercase letters, a number and a symbol. |
| Login to the web interface | User domain, Allowed group | For the domain login: only the members of this group can log in. |
| Network | Global discovery | Announce the device to the public Syncthing discovery servers. On by default. |
| Network | Relays | Go through the public Syncthing relays when a direct connection fails. On by default. |
| Files and backup | Include the synchronized files in the backup | On by default. See [Backup](#backup-restore-clone-and-move). |

### Change the host name

The host name is locked once a device knows the server. A paused or disconnected device counts.
It is also locked while Syncthing is stopped or does not answer, because the devices are unknown.

Click **Change host name** to unlock the field. Nothing changes before **Save**. To lock the
field again, reload the page.

Each device that uses the old address needs the new one.

### Login

```mermaid
flowchart TD
    L["Login page of Syncthing"] --> M{"Login mode"}
    M -- local --> A["admin + password"]
    M -- domain --> D["user name + domain password"]
    D --> G{"member of the allowed group?"}
    G -- yes --> OK["Access to all folders and devices"]
    G -- no --> KO["Refused"]
    A --> OK
```

Only one mode works at a time. In domain mode the `admin` account cannot log in, but its
password is kept. Switch back to the local mode at any time, even when the user domain is
down.

The group is required in domain mode. Every member gets full control of the instance, so pick
a small group. Nested groups count on Active Directory. On OpenLDAP only direct members count.

A group change applies at the next login: Syncthing asks the directory each time. An open
session stays valid while it is used, and expires after 7 days without a request. Syncthing
keeps the sessions in its database, so a restart does not end them. The Settings page reminds
you of this after a change of login mode, user domain, group or admin password.

If the user domain does not exist or the group is not in it, the save is refused. If ldapproxy
or the directory does not answer, the settings are stored but the task fails: Syncthing keeps
its previous login rules. Run `runagent -m syncthing1 syncthing-apply-config` once the
directory answers. The web interface never opens without a login.

### Network

Other devices connect to the node on the two sync ports. The module does not open them on
your router: UPnP is off. When the node is behind a router, forward the two ports to it, with
the same numbers.

Without a port forward, devices still connect through:

- global discovery, which tells them the public address of the node
- the relays, which carry the traffic when no direct connection works. The data stays
  encrypted end to end, but the relays are slower.

Turn both off only when every device reaches the node directly, for example on a LAN or a VPN.
Then add the address by hand on each device. The Settings page shows it when both are off,
and so does the Status page under **Connect a device**.

Local discovery is always off. Its broadcast port is fixed, it would clash between instances,
and it does not leave the container network.

## Status

After the first configuration, the Status page has two sections about the sync.

**Synchronization** shows the warnings, then the folders, the connected devices and the size of
the synchronized files. It shows no folder name and no device name. A "-" means that the value
is unknown, for example when Syncthing is stopped.

**Connect a device** shows the device ID and the address of the server, the sync ports and a
link to the [User guide](user-guide.md).

| Warning | What to do |
| --- | --- |
| Syncthing does not answer | Check the logs. No other warning shows meanwhile. |
| The sync ports are not open | Check the logs. |
| Folders do not sync | Open Syncthing to see why. |
| Files will be lost | Move the folder under `/var/syncthing/data` before the next restart. |
| The disk is almost full | Less than 10% is free. Free some space or use a larger disk. |
| No device has connected for more than 7 days | Check the firewall and the router. |
| The user domain no longer exists | Choose another login in Settings. |
| Nobody can log in to Syncthing | Set a password for the admin account in Settings. |
| This instance has no web address | Save the settings again. |

A notice also shows when a device or a folder waits for approval. Accept only the devices
you know. A device that is offline is normal and gives no warning.

## Folders

Create the folders in the Syncthing web interface. The default path is
`/var/syncthing/data/<folder>`. Keep every folder under `/var/syncthing/data`.

The container is created again at each start. Files under any other path are lost at the next
restart or update, and they are not in the backup.

## Backup, restore, clone and move

The backup always contains:

- the device keys, so a restore keeps the device ID
- the configuration: folders, known devices, login settings
- the API key the module uses

The synchronized files are in the backup when **Include the synchronized files in the
backup** is on. Turn it off when the other devices keep full copies and the backup space
matters.

The index database is never in the backup. Syncthing rebuilds it with a scan after a restore.
It also holds the web sessions, so everyone logs in again after a restore. After a move or a
clone, a session already open stays valid on the copy, even when the login has changed. It
expires 7 days after its last use.

| Operation | Device ID | Web route | State after |
| --- | --- | --- | --- |
| Restore | Kept | Same host name | Started. Let's Encrypt off: enable it again in Settings. The source keeps running, unless you replace it. |
| Move (clone with replace) | Kept | Same host name | Started. Let's Encrypt off. The source is removed. |
| Clone | Same as the source | Same host name | Started. Let's Encrypt off. The source keeps running. |

### Restore

With the files in the backup, the folders come back full. Without them, the folders come back
empty and fill again from the other devices. Files that only existed on this node are lost.

The copy keeps the login of its source, even when the user domain does not exist on the cluster.
Syncthing runs and syncs, but nobody can log in to the web interface, not even `admin`. The login
opens by itself when the domain comes back. To log in before that, switch to the local `admin`
account in Settings.

On Active Directory, the login can stay closed when the allowed group is created after the domain,
outside `CN=Users`. Save the settings again to open it.

A local login with no known admin password stays closed: choose a password in Settings. An instance
restored, moved or cloned by version 0.0.5 or older says that its password is set, even when nobody
knows it. The module cannot tell it from a known password. Turn on **Change the admin password** in
Settings and save a new one.

You can restore next to the running source, without replacing it. Both have the same host name,
login and device ID. Two devices with one ID can disturb the sync, and the web address can open
either one. Choose the one to keep and remove the other.

The restore also works when another application uses the host name. The web address can then open
either one, so change the host name of one of them.

Let's Encrypt works per host name. When two routes have the same host name, turning Let's Encrypt
off on one turns it off on both.

A restore installs the version that made the backup. A backup made with version 0.0.5 or older still
has the old checks. Without replacing the source, it cannot be restored on a node where the source or
another application uses the host name. With a missing user domain, it switches the login to the
local `admin` account.

### Clone

A clone is a copy of its source: same host name, login, device ID and files. It starts at once,
and the source keeps running. Two devices with one ID can disturb the sync, and the web address
can open either one. Choose the one to keep and remove the other.

A missing user domain or a host name used by another application does not stop the clone. The effects
are the same as for a [restore](#restore).

### Move

A move keeps the host name, the login, the device ID and the files, then removes the source.

A missing user domain or a host name used by another application does not stop the move. The effects
are the same as for a [restore](#restore).

## Uninstall

```sh
remove-module --no-preserve syncthing1
```

The sync ports are closed in the firewall. The files on the node are deleted. Copies on the
other devices stay.

## Troubleshooting

Read the logs of the instance:

```sh
api-server-logs logs -e module -n syncthing1
```

Check the services:

```sh
runagent -m syncthing1 systemctl --user status syncthing.service syncthing-app.service
```

Apply the settings again, for example after a user domain outage:

```sh
runagent -m syncthing1 syncthing-apply-config
```

Read the device ID and the counters:

```sh
api-cli run module/syncthing1/get-sync-status
```

Common cases:

- A domain user cannot log in: check the user is in the allowed group. On OpenLDAP, a member
  of a nested group is refused.
- Settings show the domain login but only the `admin` account works: the save failed while the
  domain was down, and the previous rules stayed. Save again once the domain answers.
- Devices only connect through a relay: forward the sync ports on the router, or check the
  node firewall with `firewall-cmd --info-service=syncthing1`.
- A folder is empty after an update: it was outside `/var/syncthing/data`.
