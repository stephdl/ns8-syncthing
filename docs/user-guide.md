# User guide

**English** · [Français](fr/user-guide.md) · [Español](es/user-guide.md) · [Italiano](it/user-guide.md) · [Deutsch](de/user-guide.md)

This guide is for the people who sync their files with the Syncthing server of their company.

## What Syncthing does

Syncthing keeps the same folder up to date on several devices: your laptop, your desktop, your
phone and the company server. A file you change on one device appears on the others. Every
device holds a full copy of the folder. Nothing goes through a cloud.

```mermaid
flowchart LR
    L["Your laptop"] <--> S["Company server<br/>always on"]
    P["Your phone"] <--> S
    D["Your desktop"] <--> S
```

The server is always on. Your devices sync with it even when they are never on at the same
time. The server also gives you a copy of your files that the company backs up.

Common uses:

- keep your work folder the same on your laptop and your desktop
- send photos and documents from your phone to the server
- keep a copy of a project folder on the server, backed up every night

Syncthing is not a file sharing website. There is no link to send to someone outside the
company, and no web page to open your files: the files live in normal folders on your devices.

## How your company runs it

Your administrator chose one of two ways. Ask them which one applies to you.

| | Shared server | Your own server |
| --- | --- | --- |
| Who logs in to the server web interface | Only the administrator | You, with your company account |
| Who adds your devices and folders | The administrator | You |
| What you do | Send your device ID, accept the server and the folder | Everything in this guide |

On a shared server you only see the folders shared with your devices. Another person's
folder never reaches your devices.

## Install Syncthing on your device

Download Syncthing from [syncthing.net](https://syncthing.net/downloads/):

- Windows: the Syncthing Windows Setup
- macOS: the Syncthing macOS application
- Linux: the package of your distribution
- Android: the Syncthing-Fork application

Open the Syncthing web interface on your device. On a computer it is
[http://127.0.0.1:8384](http://127.0.0.1:8384). The first time, a message proposes to set a
user and a password for it: do it, everyone on your computer could open it otherwise.

## Connect your device to the server

Each device has a device ID, a long code like `HRC44AS-3VUMEZL-...`. Two devices connect when
each one knows the ID of the other. You can start from either side.

```mermaid
sequenceDiagram
    participant D as Your device
    participant S as Company server
    D->>S: device ID of your device
    S->>D: device ID of the server
    S->>D: share a folder
    D->>D: accept the folder, choose where to store it
    D-->>S: files sync both ways
```

### 1. Copy the ID of your device

On your device, open **Actions**, then **Show ID**. Click **Copy**.

![Show ID on the device](images/client-show-id.webp)

Send this ID to your administrator on a shared server. On your own server, keep it for step 3.

### 2. Add the server on your device

You need the device ID of the server. The administrator finds it on the Status page of the
NS8 administration, or in **Actions**, **Show ID** of the server web interface.

On your device, click **Add Remote Device**. Paste the ID of the server and give it a name.

![Add the server on the device](images/client-add-server.webp)

Open the **Advanced** tab. In **Addresses**, keep `dynamic`: your device finds the server
through the public discovery servers.

If your administrator turned discovery off, write the address of the server instead, with the
sync port the administrator gives you, for example `tcp://sync.example.org:20011`. You can keep
`dynamic` after it.

![Server address on the device](images/client-server-address.webp)

Click **Save**.

### 3. Accept your device on the server

On a shared server, the administrator does this step.

Log in to the server web interface. After a minute, a message says that your device wants to
connect. Click **Add Device**, then **Save**.

![The device asks to connect](images/server-new-device.webp)

If no message comes, add the device by hand: **Add Remote Device**, paste the ID from step 1.

### 4. Share a folder with your device

On a shared server, the administrator does this step.

In the server web interface, click **Add Folder**. Give it a label. Keep the path the server
proposes, under `/var/syncthing/data`: a folder elsewhere is lost when the server restarts.

![Add a folder on the server](images/server-add-folder.webp)

Open the **Sharing** tab and tick your device. Click **Save**.

![Share the folder with the device](images/server-share-folder.webp)

### 5. Accept the folder on your device

On your device, a message says that the server wants to share a folder. Click **Add**.

![The server offers a folder](images/client-folder-offer.webp)

Choose where to store the folder on your device, then click **Save**.

![Choose where to store the folder](images/client-accept-folder.webp)

The folder and the server show **Up to Date** once the first sync is done.

![The folder is up to date on the device](images/client-synced.webp)

The server shows the same state.

![The folder is up to date on the server](images/server-synced.webp)

### Add another device

Repeat the same steps for each device: phone, desktop. Each device connects to the server,
not to the others. Your devices do not need to be on at the same time.

## When the device does not connect

- The device says **Disconnected**: check the ID of the server, then the address in the
  **Advanced** tab. On a company network, the sync ports may be blocked: ask your
  administrator.
- The server never sees your device: add the server on your device first, step 2. Without
  that the device never calls the server.
- A correct password is refused on the server web interface: you are not in the allowed group.
  Ask your administrator.

## Good to know

- Deleting a file deletes it on every device. To keep old copies, open the folder settings on
  the server, tab **File Versioning**, and choose **Trash Can File Versioning**.
- Two people editing the same file at the same time creates a copy named
  `sync-conflict`. Keep the right one and delete the other.
- Files you never want to sync, like temporary files, go in the **Ignore Patterns** tab of the
  folder.
- Your session in the server web interface stays open as long as you use it. It ends after 7
  days without use. Log out on a shared computer.
