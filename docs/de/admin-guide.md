# Administratorhandbuch

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · [Español](../es/admin-guide.md) · [Italiano](../it/admin-guide.md) · **Deutsch**

Dieses Handbuch ist für den NS8-Administrator, der Syncthing installiert und betreibt.

## Was Sie damit tun können

Die Instanz ist ein ständig eingeschaltetes Syncthing-Gerät in Ihrem Serverraum. Die Personen
synchronisieren darüber ihre Ordner zwischen Laptop, Desktop-PC und Telefon, und die
Cluster-Sicherung behält eine Kopie.

- Arbeitsordner auf mehreren Geräten einer Person gleich halten.
- Dateien von Telefonen und Laptops auf dem Server sammeln, jede Nacht gesichert.
- Einen Teamordner teilen: Jedes Gerät des Teams erhält dieselben Dateien.

Syncthing hat keine Webseite zum Öffnen von Dateien und keinen öffentlichen Freigabelink. Die
Dateien liegen in einfachen Ordnern auf jedem Gerät. Verwenden Sie dafür Nextcloud oder ein
ähnliches Modul.

## Was eine Instanz ist

Eine Instanz ist ein Syncthing-Gerät mit einer Geräte-ID. Syncthing hat keine Benutzerkonten:
Die Anmeldung schützt nur die Weboberfläche. Jeder, der sich anmeldet, sieht und verwaltet
alle ihre Ordner und alle ihre Geräte.

Der Zugriff auf die Dateien gilt pro Gerät, nicht pro Anmeldung. Ein Gerät erhält nur die
Ordner, die mit ihm geteilt sind. Ein Ordner, der mit den Geräten von Alice geteilt ist,
gelangt nie auf die Geräte von Bob, auch nicht auf derselben Instanz.

## Zwei Betriebsarten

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

| | Gemeinsame Instanz, von der IT betrieben | Eine Instanz pro Person oder Team |
| --- | --- | --- |
| Wer sich an der Weboberfläche anmeldet | Nur das IT-Team | Jede Person oder jedes Team |
| Wer Geräte und Ordner hinzufügt | Die IT, auf Anfrage | Die Benutzer selbst |
| Instanzen, Ports, Hostnamen | Je eines | Ein Satz pro Person oder Team |
| Ordner, die ein Administrator sehen kann | Alle | Nur die seiner eigenen Instanz |
| Geeignet für | Die meisten Unternehmen, von wenigen bis zu einigen hundert Personen | Eigenständige Teams, sensible Ordner, die die IT nicht verwalten darf |

### Gemeinsame Instanz, von der IT betrieben

Installieren Sie eine Instanz. Stellen Sie die Anmeldung auf das lokale Konto `admin` oder auf
eine kleine IT-Gruppe der Benutzerdomäne ein. Die Benutzer öffnen die Weboberfläche des Servers
nie.

Für jede Person:

1. Die Person installiert Syncthing auf ihren Geräten und sendet Ihnen jede Geräte-ID. Das
   [Benutzerhandbuch](user-guide.md#ihr-gerät-mit-dem-server-verbinden) zeigt, wo sie zu finden
   ist.
2. Senden Sie ihr die Geräte-ID des Servers, und seine Adresse, wenn die globale Erkennung aus
   ist. Beides steht auf der Seite Status unter **Gerät verbinden**.
3. Fügen Sie in der Weboberfläche des Servers jedes Gerät mit **Gerät hinzufügen** hinzu.
   Benennen Sie es nach der Person und dem Gerät, zum Beispiel `Alice laptop`.
4. Erstellen Sie einen Ordner für die Person unter `/var/syncthing/data` und teilen Sie ihn
   nur mit ihren Geräten.
5. Die Person akzeptiert auf jedem Gerät den Server und den Ordner.

Erstellen Sie für einen Teamordner einen Ordner und teilen Sie ihn mit den Geräten aller
Mitglieder.

Wenn eine Person ausscheidet, entfernen Sie ihre Geräte in der Weboberfläche des Servers. Ihre
Kopien werden sofort nicht mehr synchronisiert. Die Dateien bleiben auf dem Server und im
Backup.

Verwenden Sie **Gerätegruppe** und **Ordnergruppe** in der Syncthing-Weboberfläche, um Geräte
und Ordner nach Person oder Team zu sortieren.

### Eine Instanz pro Person oder Team

Installieren Sie eine Instanz für jede Person oder jedes Team, das seine eigenen Ordner
verwaltet. Richten Sie die Domänenanmeldung mit einer Gruppe ein, die nur diese Person oder
dieses Team enthält. Jede Instanz hat ihren eigenen Hostnamen, ihre eigenen Sync-Ports und ihr
eigenes Backup.

Die Benutzer folgen auf ihrer eigenen Instanz dem gesamten
[Benutzerhandbuch](user-guide.md).

Jede Instanz führt ihr eigenes Syncthing aus und fordert vom Knoten drei Ports an. Ab einigen
Dutzend Instanzen auf einem Knoten ist die gemeinsame Instanz einfacher zu betreiben.

## Installation

```sh
add-module ghcr.io/stephdl/syncthing:latest 1
```

Der Befehl gibt den Namen der Instanz aus, zum Beispiel `syncthing1`. Bei der Installation
führt das Modul Folgendes aus:

- es erzeugt die Geräteschlüssel, die Geräte-ID existiert also von Anfang an
- es setzt ein zufälliges Passwort für das Konto `admin`: Niemand kann sich anmelden, bis Sie
  eines wählen
- es fordert vom Knoten drei Ports an und öffnet zwei davon in der Firewall

| Port | Protokoll | Verwendung | In der Firewall offen |
| --- | --- | --- | --- |
| erster TCP-Port | TCP | Weboberfläche, für Traefik | Nein, nur `127.0.0.1` |
| zweiter TCP-Port | TCP | Sync-Verbindungen | Ja |
| UDP-Port | UDP | Sync-Verbindungen über QUIC | Ja |

Die Seite Einstellungen und die Seite Status zeigen die beiden Sync-Ports.

### Zusätzliche Festplatte

Die synchronisierten Dateien können auf einer zusätzlichen Festplatte des Knotens liegen. Hat
der Knoten eine, können Sie im Installationsdialog eine Festplatte für das Volume
`syncthing-data` wählen.

Geben Sie auf der Befehlszeile den Einhängepunkt der Festplatte an:

```sh
api-cli run cluster/add-module --data '{"image":"ghcr.io/stephdl/syncthing:latest","node":1,"volumes":{"syncthing-data":"/srv/pool0"}}'
```

Die Wahl wird beim Erstellen der Instanz getroffen. Um eine Instanz auf eine andere Festplatte
zu verlegen, verschieben Sie sie im SoftwareCenter und wählen Sie dort die Festplatte.

## Vor der ersten Konfiguration

Syncthing benötigt einen Hostnamen für seine Weboberfläche, zum Beispiel `sync.example.org`.
Legen Sie den DNS-Eintrag an, bevor Sie mit Let's Encrypt speichern. Eine fehlgeschlagene
Anfrage wird von öffentlichen Resolvern bis zu 30 Minuten lang als `NXDOMAIN`
zwischengespeichert.

Ohne Let's Encrypt liefert Traefik ein selbstsigniertes Zertifikat aus, und der Browser zeigt
eine Warnung. HTTP wird immer auf HTTPS umgeleitet: Die Anmeldung sendet ein Passwort.

Geräte können den Hostnamen auch in der Adresse verwenden, die auf der Seite Status angezeigt
wird. Er muss auf diesen Knoten auflösen.

## Einstellungen

Die Seite hat vier Abschnitte. **Speichern** bleibt am unteren Rand des Fensters. Ein
abgelehntes Feld zeigt seinen Fehler darunter an, und das erste erhält den Fokus.

| Abschnitt | Feld | Bedeutung |
| --- | --- | --- |
| Webzugriff | Hostname von Syncthing | Hostname der Weboberfläche, auch in der Adresse verwendet, die den Geräten genannt wird. Er muss einen Punkt enthalten und darf nicht von einer anderen Route verwendet werden. Eine Änderung startet die Instanz neu. Siehe [Den Hostnamen ändern](#den-hostnamen-ändern). |
| Webzugriff | Let's Encrypt | Ein Zertifikat für den Hostnamen anfordern. |
| Anmeldung an der Weboberfläche | Anmeldemodus | **Lokales Admin-Konto** oder **Mitglieder einer Gruppe einer Benutzerdomäne**. |
| Anmeldung an der Weboberfläche | Passwort des Admin-Kontos | Passwort des Kontos `admin`. Beim ersten Speichern im lokalen Modus erforderlich, danach lassen Sie den Schalter aus, um es zu behalten. Von 8 Zeichen bis 72 Bytes, mit Klein- und Großbuchstaben, einer Zahl und einem Symbol. |
| Anmeldung an der Weboberfläche | Benutzerdomäne, Erlaubte Gruppe | Für die Domänenanmeldung: Nur die Mitglieder dieser Gruppe können sich anmelden. |
| Netzwerk | Globale Erkennung | Das Gerät bei den öffentlichen Syncthing-Erkennungsservern bekannt geben. Standardmäßig an. |
| Netzwerk | Relays | Über die öffentlichen Syncthing-Relays gehen, wenn eine direkte Verbindung fehlschlägt. Standardmäßig an. |
| Dateien und Sicherung | Synchronisierte Dateien in das Backup einschließen | Standardmäßig an. Siehe [Backup](#backup-wiederherstellung-klonen-und-verschieben). |

### Den Hostnamen ändern

Der Hostname ist gesperrt, sobald ein Gerät den Server kennt. Ein angehaltenes oder getrenntes
Gerät zählt mit. Er ist auch gesperrt, solange Syncthing gestoppt ist oder nicht antwortet,
weil die Geräte dann unbekannt sind.

Klicken Sie auf **Hostnamen ändern**, um das Feld zu entsperren. Vor **Speichern** ändert sich
nichts. Um das Feld wieder zu sperren, laden Sie die Seite neu.

Jedes Gerät, das die alte Adresse verwendet, braucht die neue.

### Anmeldung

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

Es funktioniert immer nur ein Modus. Im Domänenmodus kann sich das Konto `admin` nicht
anmelden, sein Passwort bleibt aber erhalten. Sie können jederzeit in den lokalen Modus
zurückwechseln, auch wenn die Benutzerdomäne ausgefallen ist.

Die Gruppe ist im Domänenmodus erforderlich. Jedes Mitglied erhält die volle Kontrolle über die
Instanz, wählen Sie also eine kleine Gruppe. In Active Directory zählen verschachtelte Gruppen.
In OpenLDAP zählen nur direkte Mitglieder.

Eine Gruppenänderung wirkt bei der nächsten Anmeldung: Syncthing fragt jedes Mal das
Verzeichnis. Eine offene Sitzung bleibt gültig, solange sie genutzt wird, und läuft nach 7
Tagen ohne Anfrage ab. Syncthing speichert die Sitzungen in seiner Datenbank, ein Neustart
beendet sie also nicht. Die Seite Einstellungen erinnert Sie daran, wenn Anmeldemodus,
Benutzerdomäne, Gruppe oder Admin-Passwort geändert wurden.

Existiert die Benutzerdomäne nicht oder ist die Gruppe nicht in ihr, wird das Speichern
abgelehnt. Antwortet ldapproxy oder das Verzeichnis nicht, werden die Einstellungen
gespeichert, aber die Aufgabe schlägt fehl: Syncthing behält seine bisherigen Anmelderegeln.
Führen Sie `runagent -m syncthing1 syncthing-apply-config` aus, sobald das Verzeichnis
antwortet. Die Weboberfläche öffnet sich nie ohne Anmeldung.

### Netzwerk

Andere Geräte verbinden sich auf den beiden Sync-Ports mit dem Knoten. Das Modul öffnet sie
nicht auf Ihrem Router: UPnP ist aus. Steht der Knoten hinter einem Router, leiten Sie die
beiden Ports mit denselben Nummern an ihn weiter.

Ohne Portweiterleitung verbinden sich die Geräte trotzdem über:

- die globale Erkennung, die ihnen die öffentliche Adresse des Knotens mitteilt
- die Relays, die den Datenverkehr übertragen, wenn keine direkte Verbindung funktioniert. Die
  Daten bleiben Ende-zu-Ende verschlüsselt, aber die Relays sind langsamer.

Schalten Sie beide nur aus, wenn jedes Gerät den Knoten direkt erreicht, zum Beispiel in einem
LAN oder VPN. Tragen Sie dann die Adresse auf jedem Gerät von Hand ein. Die Seite
Einstellungen zeigt sie an, wenn beide aus sind, und ebenso die Seite Status unter
**Gerät verbinden**.

Die lokale Erkennung ist immer aus. Ihr Broadcast-Port ist fest, er würde zwischen Instanzen
kollidieren, und sie verlässt das Container-Netzwerk nicht.

## Status

Nach der ersten Konfiguration hat die Seite Status zwei Abschnitte zur Synchronisierung.

**Synchronisierung** zeigt die Warnungen, dann die Ordner, die verbundenen Geräte und die Größe
der synchronisierten Dateien. Der Abschnitt zeigt keinen Ordnernamen und keinen Gerätenamen. Ein "-"
bedeutet, dass der Wert unbekannt ist, zum Beispiel wenn Syncthing gestoppt ist.

**Gerät verbinden** zeigt die Geräte-ID und die Adresse des Servers, die Sync-Ports und einen
Link zum [Benutzerhandbuch](user-guide.md).

| Warnung | Was zu tun ist |
| --- | --- |
| Syncthing antwortet nicht | Prüfen Sie die Protokolle. Währenddessen wird keine andere Warnung angezeigt. |
| Die Synchronisierungsports sind nicht offen | Prüfen Sie die Protokolle. |
| Ordner werden nicht synchronisiert | Öffnen Sie Syncthing, um den Grund zu sehen. |
| Dateien gehen verloren | Verschieben Sie den Ordner vor dem nächsten Neustart nach `/var/syncthing/data`. |
| Die Festplatte ist fast voll | Weniger als 10% sind frei. Geben Sie Speicherplatz frei oder verwenden Sie eine größere Festplatte. |
| Seit mehr als 7 Tagen hat sich kein Gerät verbunden | Prüfen Sie die Firewall und den Router. |
| Die Benutzerdomäne existiert nicht mehr | Wählen Sie in den Einstellungen eine andere Anmeldung. |
| Niemand kann sich bei Syncthing anmelden | Legen Sie in den Einstellungen ein Passwort für das Konto admin fest. |
| Diese Instanz hat keine Webadresse | Speichern Sie die Einstellungen erneut. |

Auch wenn ein Gerät oder ein Ordner auf Freigabe wartet, wird ein Hinweis angezeigt.
Akzeptieren Sie nur Geräte, die Sie kennen. Ein Gerät, das offline ist, ist normal und löst
keine Warnung aus.

## Ordner

Erstellen Sie die Ordner in der Syncthing-Weboberfläche. Der Standardpfad ist
`/var/syncthing/data/<folder>`. Legen Sie alle Ordner unter `/var/syncthing/data` ab.

Der Container wird bei jedem Start neu erstellt. Dateien unter einem anderen Pfad gehen beim
nächsten Neustart oder bei der nächsten Aktualisierung verloren, und sie sind nicht im Backup.

## Backup, Wiederherstellung, Klonen und Verschieben

Das Backup enthält immer:

- die Geräteschlüssel, eine Wiederherstellung behält also die Geräte-ID
- die Konfiguration: Ordner, bekannte Geräte, Anmeldeeinstellungen
- den API-Schlüssel, den das Modul verwendet

Die synchronisierten Dateien sind im Backup, wenn **Synchronisierte Dateien in das Backup
einschließen** an ist. Schalten Sie die Option aus, wenn die anderen Geräte vollständige Kopien
behalten und der Speicherplatz für das Backup wichtig ist.

Die Indexdatenbank ist nie im Backup. Syncthing baut sie nach einer Wiederherstellung durch
einen Scan neu auf. Sie enthält auch die Websitzungen, nach einer Wiederherstellung meldet
sich also jeder erneut an. Nach einem Verschieben oder Klonen bleibt eine bereits offene Sitzung
auf der Kopie gültig, auch wenn sich die Anmeldung geändert hat. Sie läuft 7 Tage nach ihrer
letzten Nutzung ab.

| Vorgang | Geräte-ID | Webroute | Zustand danach |
| --- | --- | --- | --- |
| Wiederherstellen | Bleibt erhalten | Derselbe Hostname | Gestartet. Let's Encrypt aus: in den Einstellungen wieder aktivieren. Die Quelle läuft weiter, sofern Sie sie nicht ersetzen. |
| Verschieben (Klonen mit Ersetzen) | Bleibt erhalten | Derselbe Hostname | Gestartet. Let's Encrypt aus. Die Quelle wird entfernt. |
| Klonen | Dieselbe wie bei der Quelle | Derselbe Hostname | Gestartet. Let's Encrypt aus. Die Quelle läuft weiter. |

### Wiederherstellung

Mit den Dateien im Backup kommen die Ordner vollständig zurück. Ohne sie kommen die Ordner leer
zurück und füllen sich wieder von den anderen Geräten. Dateien, die nur auf diesem Knoten
vorhanden waren, sind verloren.

Die Kopie behält die Anmeldung ihrer Quelle, auch wenn die Benutzerdomäne im Cluster nicht
existiert. Syncthing läuft und synchronisiert, aber niemand kann sich an der Weboberfläche
anmelden, nicht einmal `admin`. Die Anmeldung öffnet sich von selbst, wenn die Domäne
zurückkommt. Um sich vorher anzumelden, wechseln Sie in den Einstellungen zum lokalen Konto
`admin`.

In Active Directory kann die Anmeldung geschlossen bleiben, wenn die erlaubte Gruppe nach der
Domäne erstellt wird, außerhalb von `CN=Users`. Speichern Sie die Einstellungen erneut, um sie
zu öffnen.

Eine lokale Anmeldung ohne bekanntes Admin-Passwort bleibt geschlossen: Wählen Sie in den
Einstellungen ein Passwort. Eine Instanz, die mit Version 0.0.5 oder älter wiederhergestellt,
verschoben oder geklont wurde, meldet, dass ihr Passwort gesetzt ist, auch wenn niemand es
kennt. Das Modul kann es nicht von einem bekannten Passwort unterscheiden. Schalten Sie in den
Einstellungen **Admin-Passwort ändern** ein und speichern Sie ein neues.

Sie können neben der laufenden Quelle wiederherstellen, ohne sie zu ersetzen. Beide haben
denselben Hostnamen, dieselbe Anmeldung und dieselbe Geräte-ID. Zwei Geräte mit einer ID können
die Synchronisierung stören, und die Webadresse kann eines von beiden öffnen. Wählen Sie, welches
Sie behalten, und entfernen Sie das andere.

Die Wiederherstellung funktioniert auch, wenn eine andere Anwendung den Hostnamen verwendet. Die
Webadresse kann dann eine der beiden öffnen, ändern Sie also den Hostnamen einer von ihnen.

Let's Encrypt wirkt pro Hostname. Haben zwei Routen denselben Hostnamen, schaltet das
Ausschalten von Let's Encrypt bei der einen es bei beiden aus.

Eine Wiederherstellung installiert die Version, die das Backup erstellt hat. Ein Backup, das mit
Version 0.0.5 oder älter erstellt wurde, hat noch die alten Prüfungen. Ohne die Quelle zu
ersetzen, kann es nicht auf einem Knoten wiederhergestellt werden, auf dem die Quelle oder eine
andere Anwendung den Hostnamen verwendet. Bei fehlender Benutzerdomäne schaltet es die Anmeldung
auf das lokale Konto `admin` um.

### Klonen

Ein Klon ist eine Kopie seiner Quelle: derselbe Hostname, dieselbe Anmeldung, dieselbe
Geräte-ID und dieselben Dateien. Er startet sofort, und die Quelle läuft weiter. Zwei Geräte mit
einer ID können die Synchronisierung stören, und die Webadresse kann eines von beiden öffnen.
Wählen Sie, welches Sie behalten, und entfernen Sie das andere.

Eine fehlende Benutzerdomäne oder ein von einer anderen Anwendung verwendeter Hostname hält das
Klonen nicht auf. Die Auswirkungen sind dieselben wie bei einer
[Wiederherstellung](#wiederherstellung).

### Verschieben

Ein Verschieben behält den Hostnamen, die Anmeldung, die Geräte-ID und die Dateien und entfernt
dann die Quelle.

Eine fehlende Benutzerdomäne oder ein von einer anderen Anwendung verwendeter Hostname hält das
Verschieben nicht auf. Die Auswirkungen sind dieselben wie bei einer
[Wiederherstellung](#wiederherstellung).

## Deinstallation

```sh
remove-module --no-preserve syncthing1
```

Die Sync-Ports werden in der Firewall geschlossen. Die Dateien auf dem Knoten werden gelöscht.
Die Kopien auf den anderen Geräten bleiben erhalten.

## Fehlerbehebung

Lesen Sie die Logs der Instanz:

```sh
api-server-logs logs -e module -n syncthing1
```

Prüfen Sie die Dienste:

```sh
runagent -m syncthing1 systemctl --user status syncthing.service syncthing-app.service
```

Wenden Sie die Einstellungen erneut an, zum Beispiel nach einem Ausfall der Benutzerdomäne:

```sh
runagent -m syncthing1 syncthing-apply-config
```

Lesen Sie die Geräte-ID und die Zähler aus:

```sh
api-cli run module/syncthing1/get-sync-status
```

Häufige Fälle:

- Ein Domänenbenutzer kann sich nicht anmelden: Prüfen Sie, ob der Benutzer in der erlaubten
  Gruppe ist. In OpenLDAP wird ein Mitglied einer verschachtelten Gruppe abgelehnt.
- Die Einstellungen zeigen die Domänenanmeldung, aber nur das Konto `admin` funktioniert: Das
  Speichern schlug fehl, während die Domäne ausgefallen war, und die bisherigen Regeln blieben.
  Speichern Sie erneut, sobald die Domäne antwortet.
- Geräte verbinden sich nur über ein Relay: Leiten Sie die Sync-Ports auf dem Router weiter,
  oder prüfen Sie die Firewall des Knotens mit `firewall-cmd --info-service=syncthing1`.
- Ein Ordner ist nach einer Aktualisierung leer: Er lag außerhalb von `/var/syncthing/data`.
