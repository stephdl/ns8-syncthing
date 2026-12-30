# Benutzerhandbuch

[English](../user-guide.md) · [Français](../fr/user-guide.md) · [Español](../es/user-guide.md) · [Italiano](../it/user-guide.md) · **Deutsch**

Dieses Handbuch ist für die Personen, die ihre Dateien mit dem Syncthing-Server ihres
Unternehmens synchronisieren.

## Was Syncthing macht

Syncthing hält denselben Ordner auf mehreren Geräten aktuell: auf Ihrem Laptop, Ihrem
Desktop-PC, Ihrem Telefon und dem Server des Unternehmens. Eine Datei, die Sie auf einem Gerät
ändern, erscheint auf den anderen. Jedes Gerät hat eine vollständige Kopie des Ordners. Nichts
läuft über eine Cloud.

```mermaid
flowchart LR
    L["Your laptop"] <--> S["Company server<br/>always on"]
    P["Your phone"] <--> S
    D["Your desktop"] <--> S
```

Der Server ist immer eingeschaltet. Ihre Geräte synchronisieren sich mit ihm, auch wenn sie
nie gleichzeitig eingeschaltet sind. Der Server bietet Ihnen außerdem eine Kopie Ihrer
Dateien, die das Unternehmen sichert.

Häufige Verwendungen:

- den Arbeitsordner auf Laptop und Desktop-PC gleich halten
- Fotos und Dokumente vom Telefon an den Server senden
- eine Kopie eines Projektordners auf dem Server behalten, jede Nacht gesichert

Syncthing ist keine Website zum Teilen von Dateien. Es gibt keinen Link, den Sie an jemanden
außerhalb des Unternehmens senden können, und keine Webseite zum Öffnen Ihrer Dateien: Die
Dateien liegen in normalen Ordnern auf Ihren Geräten.

## Wie Ihr Unternehmen es betreibt

Ihr Administrator hat eine von zwei Varianten gewählt. Fragen Sie ihn, welche für Sie gilt.

| | Gemeinsamer Server | Ihr eigener Server |
| --- | --- | --- |
| Wer sich an der Weboberfläche des Servers anmeldet | Nur der Administrator | Sie, mit Ihrem Firmenkonto |
| Wer Ihre Geräte und Ordner hinzufügt | Der Administrator | Sie |
| Was Sie tun | Ihre Geräte-ID senden, den Server und den Ordner akzeptieren | Alles in diesem Handbuch |

Auf einem gemeinsamen Server sehen Sie nur die Ordner, die mit Ihren Geräten geteilt sind. Der
Ordner einer anderen Person gelangt nie auf Ihre Geräte.

## Syncthing auf Ihrem Gerät installieren

Laden Sie Syncthing von [syncthing.net](https://syncthing.net/downloads/) herunter:

- Windows: das Syncthing Windows Setup
- macOS: die macOS-Anwendung von Syncthing
- Linux: das Paket Ihrer Distribution
- Android: die Anwendung Syncthing-Fork

Öffnen Sie die Syncthing-Weboberfläche auf Ihrem Gerät. Auf einem Computer ist das
[http://127.0.0.1:8384](http://127.0.0.1:8384). Beim ersten Mal schlägt eine Meldung vor,
dafür einen Benutzer und ein Passwort festzulegen: Tun Sie das, sonst könnte jeder an Ihrem
Computer die Oberfläche öffnen.

## Ihr Gerät mit dem Server verbinden

Jedes Gerät hat eine Geräte-ID, einen langen Code wie `HRC44AS-3VUMEZL-...`. Zwei Geräte
verbinden sich, wenn jedes die ID des anderen kennt. Sie können auf beiden Seiten beginnen.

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

### 1. Die ID Ihres Geräts kopieren

Öffnen Sie auf Ihrem Gerät **Aktionen** und dann **Eigene Kennung**. Klicken Sie auf
**Kopieren**.

![Die eigene Kennung auf dem Gerät](../images/client-show-id.webp)

Senden Sie diese ID bei einem gemeinsamen Server an Ihren Administrator. Bei Ihrem eigenen
Server bewahren Sie sie für Schritt 3 auf.

### 2. Den Server auf Ihrem Gerät hinzufügen

Sie benötigen die Geräte-ID des Servers. Der Administrator findet sie auf der Seite Status der
NS8-Verwaltung oder unter **Aktionen**, **Eigene Kennung** in der Weboberfläche des Servers.

Klicken Sie auf Ihrem Gerät auf **Gerät hinzufügen**. Fügen Sie die ID des Servers ein und
geben Sie ihm einen Namen.

![Den Server auf dem Gerät hinzufügen](../images/client-add-server.webp)

Öffnen Sie den Reiter **Erweitert**. Lassen Sie bei **Adressen** den Wert `dynamic` stehen:
Ihr Gerät findet den Server über die öffentlichen Erkennungsserver.

Hat Ihr Administrator die Erkennung ausgeschaltet, tragen Sie stattdessen die Adresse des
Servers ein, mit dem Sync-Port, den der Administrator Ihnen nennt, zum Beispiel
`tcp://sync.example.org:20011`. Sie können `dynamic` dahinter stehen lassen.

![Adresse des Servers auf dem Gerät](../images/client-server-address.webp)

Klicken Sie auf **Speichern**.

### 3. Ihr Gerät auf dem Server akzeptieren

Bei einem gemeinsamen Server erledigt der Administrator diesen Schritt.

Melden Sie sich an der Weboberfläche des Servers an. Nach einer Minute zeigt eine Meldung an,
dass Ihr Gerät sich verbinden möchte. Klicken Sie auf **Gerät hinzufügen** und dann auf
**Speichern**.

![Das Gerät möchte sich verbinden](../images/server-new-device.webp)

Erscheint keine Meldung, fügen Sie das Gerät von Hand hinzu: **Gerät hinzufügen**, dann die ID
aus Schritt 1 einfügen.

### 4. Einen Ordner mit Ihrem Gerät teilen

Bei einem gemeinsamen Server erledigt der Administrator diesen Schritt.

Klicken Sie in der Weboberfläche des Servers auf **Ordner hinzufügen**. Geben Sie ihm eine
Bezeichnung. Behalten Sie den Pfad bei, den der Server unter `/var/syncthing/data`
vorschlägt: Ein Ordner an einem anderen Ort geht beim Neustart des Servers verloren.

![Einen Ordner auf dem Server hinzufügen](../images/server-add-folder.webp)

Öffnen Sie den Reiter **Teilen** und kreuzen Sie Ihr Gerät an. Klicken Sie auf **Speichern**.

![Den Ordner mit dem Gerät teilen](../images/server-share-folder.webp)

### 5. Den Ordner auf Ihrem Gerät akzeptieren

Auf Ihrem Gerät zeigt eine Meldung an, dass der Server einen Ordner teilen möchte. Klicken Sie
auf **Hinzufügen**.

![Der Server bietet einen Ordner an](../images/client-folder-offer.webp)

Wählen Sie, wo der Ordner auf Ihrem Gerät gespeichert werden soll, und klicken Sie dann auf
**Speichern**.

![Den Speicherort des Ordners wählen](../images/client-accept-folder.webp)

Der Ordner und der Server zeigen **Aktuell**, sobald die erste Synchronisierung abgeschlossen
ist.

![Der Ordner ist auf dem Gerät aktuell](../images/client-synced.webp)

Der Server zeigt denselben Zustand.

![Der Ordner ist auf dem Server aktuell](../images/server-synced.webp)

### Ein weiteres Gerät hinzufügen

Wiederholen Sie dieselben Schritte für jedes Gerät: Telefon, Desktop-PC. Jedes Gerät
verbindet sich mit dem Server, nicht mit den anderen. Ihre Geräte müssen nicht gleichzeitig
eingeschaltet sein.

## Wenn sich das Gerät nicht verbindet

- Das Gerät zeigt **Getrennt**: Prüfen Sie die ID des Servers und dann die Adresse im Reiter
  **Erweitert**. In einem Firmennetzwerk können die Sync-Ports blockiert sein: Fragen Sie
  Ihren Administrator.
- Der Server sieht Ihr Gerät nie: Fügen Sie zuerst den Server auf Ihrem Gerät hinzu,
  Schritt 2. Ohne das ruft das Gerät den Server nie an.
- Ein richtiges Passwort wird an der Weboberfläche des Servers abgelehnt: Sie sind nicht in
  der erlaubten Gruppe. Fragen Sie Ihren Administrator.

## Gut zu wissen

- Wenn Sie eine Datei löschen, wird sie auf jedem Gerät gelöscht. Um alte Kopien zu behalten,
  öffnen Sie auf dem Server die Ordnereinstellungen, Reiter **Dateiversionierung**, und wählen
  Sie **Papierkorb-Dateiversionierung**.
- Wenn zwei Personen dieselbe Datei gleichzeitig bearbeiten, entsteht eine Kopie mit dem Namen
  `sync-conflict`. Behalten Sie die richtige und löschen Sie die andere.
- Dateien, die Sie nie synchronisieren möchten, etwa temporäre Dateien, gehören in den Reiter
  **Ignoriermuster** des Ordners.
- Ihre Sitzung in der Weboberfläche des Servers bleibt offen, solange Sie sie nutzen. Sie
  endet nach 7 Tagen ohne Nutzung. Melden Sie sich an einem gemeinsam genutzten Computer ab.
