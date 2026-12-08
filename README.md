# ns8-syncthing

[Syncthing](https://syncthing.net) continuous file synchronization for
[NethServer 8](https://github.com/NethServer/ns8-core).

One instance is one Syncthing device. Everyone who logs in to an instance sees
all its folders and devices. Install one instance for each person or team that
needs its own folders.

## Install

Instantiate the module with:

    add-module ghcr.io/stephdl/syncthing:latest 1

The output of the command will return the instance name.
Output example:

    {"module_id": "syncthing1", "image_name": "syncthing", "image_url": "ghcr.io/stephdl/syncthing:latest"}

At install time the module:

- generates the device keys and a random admin password, so the web interface never starts without a login
- allocates three ports: the web interface (TCP, local only), the sync port (TCP) and the QUIC sync port (UDP)
- opens the two sync ports in the node firewall

## Configure

Let's assume that the instance is named `syncthing1`.

Local admin login:

    api-cli run module/syncthing1/configure-module --data - <<EOF
    {
      "host": "sync.example.org",
      "lets_encrypt": false,
      "auth_mode": "local",
      "admin_password": "Choose,a-Strong1",
      "user_domain": "",
      "allowed_group": "",
      "global_discovery": true,
      "relays": true,
      "backup_data": true
    }
    EOF

Login with the members of one group of a user domain:

    api-cli run module/syncthing1/configure-module --data - <<EOF
    {
      "host": "sync.example.org",
      "lets_encrypt": false,
      "auth_mode": "ldap",
      "user_domain": "example.org",
      "allowed_group": "syncthing-users",
      "global_discovery": true,
      "relays": true,
      "backup_data": true
    }
    EOF

Settings:

- `host`: host name of the web interface. HTTP is always redirected to HTTPS.
- `auth_mode`: `local` for the `admin` account, `ldap` for the members of
  `allowed_group` in `user_domain`. The admin password is kept in LDAP mode,
  so the local login can come back at any time.
- `admin_password`: omit it to keep the current one. From 8 characters to
  72 bytes, with lowercase and uppercase letters, a number and a symbol.
- `global_discovery`: announce the device to the public discovery servers.
- `relays`: use the public relays when a direct connection is not possible.
- `backup_data`: include the synchronized files in the cluster backup. The
  device keys and the configuration are always backed up.

Local discovery is always off: its broadcast port is fixed, and it would clash
between instances.

Read the current settings, the sync ports and the domains:

    api-cli run module/syncthing1/get-configuration

Read the device ID and counters of the running Syncthing:

    api-cli run module/syncthing1/get-sync-status

## How it works

The pod `syncthing` runs one container, `syncthing-app`, from the official
`docker.io/syncthing/syncthing` image. The web interface is published on
`127.0.0.1:TCP_PORT` for Traefik. The sync ports are published on every
address, and Syncthing listens on the same port numbers inside the pod.

Volumes:

- `syncthing-config`: device keys, `config.xml` and the index database
- `syncthing-data`: the synchronized folders. New folders default to
  `/var/syncthing/data`. This volume can go on an additional disk.

Create every folder under `/var/syncthing/data`. The container is recreated at
each start: files written to another path are lost, and they are not backed up.

`bin/syncthing-apply-config` pushes the NS8 settings into Syncthing through its
REST API, with the API key stored in `state/secrets/syncthing.env`. It runs from
`configure-module`, `update-module` and the `user-domain-changed` event.

LDAP login goes through the node ldapproxy. Syncthing binds as the user, then
checks the group:

- OpenLDAP (rfc2307): search the group entry for `memberUid=<user>`
- Active Directory: search the user with `memberOf` on the group, nested groups included

If the group cannot be read, the previous login rules stay. The web interface
is never left without a login.

## Backup, restore and clone

The index database is left out of the backup: it changes during the copy, and
Syncthing rebuilds it from the files after a restore.

A restore keeps the device ID. A restored instance gets `lets_encrypt` off:
enable it again in Settings. If its user domain does not exist on the target
cluster, the login goes back to the local admin account.

A clone has the same device ID as its source. Two running copies of one device
would fight over the same files, so a clone is left stopped and without web
route. Stop the source first, then save the Settings page of the clone with a
new host name. The core starts the clone for a few seconds before the module
stops it: peers may see the device twice for that time.

## Uninstall

    remove-module --no-preserve syncthing1

The sync ports are closed in the firewall.

## Testing

Test the module using the `test-module.sh` script:

    ./test-module.sh <NODE_ADDR> ghcr.io/stephdl/syncthing:latest

The tests are made using [Robot Framework](https://robotframework.org/)
