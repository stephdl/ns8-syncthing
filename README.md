# ns8-syncthing

**English** · [Français](README.fr.md) · [Español](README.es.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

[Syncthing](https://syncthing.net) for [NethServer 8](https://github.com/NethServer/ns8-core).
Syncthing keeps folders in sync between computers, phones and servers, peer to peer and
encrypted. The NS8 instance is an always-on device the others sync with.

One instance is one Syncthing device. Everyone who logs in to its web interface sees all its
folders and devices, but each device only gets the folders shared with it. Run one shared
instance managed by IT, or one instance per person or team: see
[Two ways to run it](docs/admin-guide.md#two-ways-to-run-it).

The web interface logs in with a local `admin` account, or with the members of one group of an
NS8 user domain, OpenLDAP or Active Directory.

```mermaid
flowchart LR
    B[Browser] -- "https://host/" --> T["Traefik :443"]
    D1[Laptop] -- "sync TCP / QUIC" --> S
    D2[Phone] -- "sync TCP / QUIC" --> S
    subgraph NS8["NS8 node"]
        T --> S["syncthing-app<br/>Syncthing"]
        S -- "LDAP login" --> L["ldapproxy<br/>user domain"]
    end
```

## Documentation

- [Admin guide](docs/admin-guide.md): install, sync ports, login modes, network, folders,
  backup, restore, clone, troubleshooting.
- [User guide](docs/user-guide.md): for the people who sync their files. Install a client,
  connect it to the server, share a folder, with screenshots.
- [Architecture](docs/architecture.md): ports, container, units, volumes, settings flow, LDAP
  login, backup, actions.

## Quick start

```sh
add-module ghcr.io/stephdl/syncthing:latest 1
```

The synchronized files can go on an additional disk of the node, chosen at install: see the
[Admin guide](docs/admin-guide.md#additional-disk).

The command prints the instance name, for example `syncthing1`. Fill in the Settings page, or:

```sh
api-cli run module/syncthing1/configure-module --data - <<'EOF'
{
  "host": "sync.example.org",
  "lets_encrypt": true,
  "auth_mode": "local",
  "admin_password": "Choose,a-Strong1",
  "user_domain": "",
  "allowed_group": "",
  "global_discovery": true,
  "relays": true,
  "backup_data": true
}
EOF
```

`admin_password` is required at the first configuration in local mode. Leave it out later to
keep the current one. For the domain login, set `"auth_mode": "ldap"`, a `user_domain` and an
`allowed_group`, and leave out `admin_password`.

The Settings page shows the two sync ports. Forward them on your router when the node is behind
one.

## Known limits

- Syncthing has no user accounts. Everyone who logs in to an instance manages all its folders.
  Keep the login to IT on a shared instance, or use one instance per person or team.
- Folders must stay under `/var/syncthing/data`. Files elsewhere are lost at the next restart.
- On OpenLDAP only direct members of the allowed group can log in. Active Directory accepts
  nested groups.
- A web session expires after 7 days without use. Each request renews it, so a session in use
  outlives the removal of the user from the group. A restart does not end it.
- Restore, clone and move turn Let's Encrypt off. Enable it again in Settings.
- Restore, clone and move keep the domain login, even when the user domain does not exist. Nobody can
  log in until the domain comes back, or until you choose the local login in Settings.
- A clone, or a restore next to its running source, gives two instances with one device ID, which
  can disturb the sync, and one web address, which can open either one. Keep one and remove the
  other.

## Testing

The Robot Framework tests in [tests/](tests/) cover the install, the update, the local and LDAP
logins, the sync, the backup, the restore, the clone and the move.

The [Test module](.github/workflows/test-module.yml) workflow runs them on a QEMU node after
each image publication.

The unit tests in [tests/unit/](tests/unit/) cover the LDAP group filter, the login of a copy, the
domain events, the checks of the settings, the backup exclude list, the password rules, the rules
of the Settings page and of its host name lock, the translation keys, and the services state and
the warnings of the Status page. Run them with `tests/unit/run.sh`: only podman is needed.
`tests/unit/run.sh ui` runs the tests of the browser code only. The
[Publish images](.github/workflows/publish-images.yml) workflow runs them before the image build.

## Translations

The UI is translated into English, French, Italian, German, Spanish, Portuguese, Brazilian
Portuguese and Basque, in `ui/public/i18n/<lang>/translation.json`. This README and the pages
of `docs/` are translated into French, Spanish, Italian and German, in `README.<lang>.md` and
`docs/<lang>/`.
