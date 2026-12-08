# User guide

This guide is for the people who sync their files with the Syncthing server of their company.
Your administrator gives you the address of the server and tells you how to log in.

Syncthing keeps the same folder up to date on several devices: your laptop, your desktop, your
phone and the server. A file you change on one device appears on the others. There is no
central copy: every device holds the full folder.

```mermaid
flowchart LR
    L["Your laptop"] <--> S["Company server<br/>always on"]
    P["Your phone"] <--> S
    L <-.-> P
```

The server is always on. Your devices sync with it even when they are never on at the same
time.

## Before you start

Everyone who logs in to the same server sees the same folders. If your team shares the server,
your files are visible to the whole team.

Install Syncthing on your device from [syncthing.net](https://syncthing.net/downloads/). On
Android, use the Syncthing-Fork app.

## Log in to the server

Open the address your administrator gave you. Log in with:

- your company user name and password, when your administrator set up the company login
- the `admin` account, only when the server uses the local login and your administrator gave
  you its password

If a correct password is refused, you are not in the allowed group. Ask your administrator.

## Connect your device to the server

Each device has a device ID, a long code like `YPJJKWO-KQIHUH7-...`. Two devices connect when
each one knows the ID of the other.

```mermaid
sequenceDiagram
    participant D as Your device
    participant S as Server web interface
    D->>D: Actions, Show ID: copy your device ID
    S->>S: Add Remote Device: paste your ID
    S-->>D: connection request
    D->>D: accept the server
    S->>S: share a folder with your device
    S-->>D: folder offer
    D->>D: accept, choose where to store it
```

1. On your device, open **Actions**, then **Show ID**, and copy the ID.
2. In the server web interface, click **Add Remote Device** and paste the ID. Give it a name.
3. On your device, accept the server when the request appears. It can take a minute.
4. In the server web interface, edit a folder, open **Sharing** and tick your device.
5. On your device, accept the folder and choose where to store it.

The server ID is also on the Status page of the NS8 administration, if you need it.

## Create a folder on the server

Click **Add Folder** in the server web interface. Keep the proposed path, under
`/var/syncthing/data`. A folder created elsewhere is lost when the server restarts.

## Good to know

- Deleting a file deletes it on every device. To keep old copies, turn on **File
  Versioning** in the folder settings.
- Two people editing the same file at the same time creates a copy named
  `sync-conflict`. Keep the right one and delete the other.
- Your session in the web interface stays open as long as you use it. It ends after 7 days
  without use. Log out on a shared computer.
