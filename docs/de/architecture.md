# Architektur

[English](../architecture.md) · [Français](../fr/architecture.md) · [Español](../es/architecture.md) · [Italiano](../it/architecture.md) · **Deutsch**

Diese Seite ist für Entwickler und für Administratoren, die Fehler im Modul suchen.

## Netzwerk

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

Das Modul ist rootless und fordert vom Knoten zwei TCP-Ports und einen UDP-Port an.

| Variable | Veröffentlicht als | Im Pod | Verwendung |
| --- | --- | --- | --- |
| `TCP_PORT` | `127.0.0.1:TCP_PORT` | `8384` | Weboberfläche und REST-API |
| zweiter Wert von `TCP_PORTS` | jede Adresse, gleiche Nummer | gleiche Nummer | Synchronisierung über TCP |
| `UDP_PORT` | jede Adresse, gleiche Nummer | gleiche Nummer | Synchronisierung über QUIC |

Syncthing lauscht im Pod auf denselben Portnummern wie außerhalb. Die Adressen, die es an die
Erkennung meldet, entsprechen damit den Ports, die der Knoten öffnet. `create-module` öffnet die
beiden Sync-Ports mit `agent.add_public_service`, `destroy-module` schließt sie.

Der Pod verwendet `slirp4netns` mit `allow_host_loopback`: Vom Pod aus ist `10.0.2.2` der
Loopback des Knotens, wo ldapproxy lauscht. Der Pod ordnet `accountprovider` der Adresse
`10.0.2.2` zu. Sein Hostname ist der Hostname von Syncthing.

Die GUI lauscht im Pod auf `0.0.0.0:8384`. Syncthing prüft den `Host`-Header nur, wenn die GUI
auf einer Loopback-Adresse lauscht, Traefik kann den öffentlichen Hostnamen also unverändert
weiterleiten.

## Komponenten

| Container | Image | Rolle |
| --- | --- | --- |
| `syncthing-app` | `docker.io/syncthing/syncthing` | Syncthing, als root im rootless Container ausgeführt, die Dateien gehören auf dem Knoten also dem Modulbenutzer |

Der Container läuft mit `--image-volume=ignore`. Das Image deklariert `/var/syncthing` als
Volume: Ohne diese Option legt jeder Start ein anonymes Volume an, und `clone-module` kann es
nicht übertragen. `update-module.d/20restart` entfernt die anonymen Volumes, die ältere
Versionen hinterlassen haben.

### Systemd-Units

| Unit | Rolle |
| --- | --- |
| `syncthing.service` | Der Pod. Erfordert `syncthing-app.service`. |
| `syncthing-app.service` | Syncthing, mit `STNOUPGRADE=1` und dem API-Schlüssel aus `state/secrets/syncthing.env`. |

### Volumes

| Volume | Pfad im Container | Inhalt | Backup |
| --- | --- | --- | --- |
| `syncthing-config` | `/var/syncthing/config` | Geräteschlüssel, `config.xml`, Indexdatenbank `index-v2`, die auch die Websitzungen enthält | Ja, außer `index-v2` und der Sperrdatei |
| `syncthing-data` | `/var/syncthing/data` | Synchronisierte Ordner. Kann auf einer zusätzlichen Festplatte liegen. | Wenn `backup_data` an ist |

## Ablauf der Einstellungen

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

`bin/syncthing-apply-config` ist idempotent. Es wird von `configure-module`, von
`update-module.d/10apply_config` und von den [Domänenereignissen](#domänenereignisse) ausgeführt. Es
spricht vom Knoten aus mit der REST-API, mit dem API-Schlüssel, auf `127.0.0.1:TCP_PORT`.
`configure-module`, die Aktualisierung und die Ereignisse führen es unter einer Sperre aus,
`state/apply-config.lock`, zwei Läufe vermischen sich also nie.

Reihenfolge und Regeln:

1. Optionen: Listen-Adressen (zusätzlich `dynamic+https://relays.syncthing.net/endpoint`, wenn
   Relays an sind), globale Erkennung, Relays, lokale Erkennung und UPnP aus, Nutzungs- und
   Absturzberichte aus, automatische Aktualisierung aus, Standardpfad für Ordner
   `/var/syncthing/data`. Mit `STNOUPGRADE=1` in der Unit ändert Syncthing die Version nur mit
   einer Modulaktualisierung. Ein Gerätename, der noch die Container-ID ist, erhält den
   Hostnamen, damit andere Geräte einen lesbaren Namen sehen.
2. Admin-Passwort: wird aus `state/secrets/admin_password` angewendet, dann wird die Datei
   gelöscht, auch wenn Syncthing es ablehnt. `ADMIN_PASSWORD_SET` wird nur nach Erfolg gesetzt.
   Im lokalen Modus ohne bekanntes Passwort schließt das Skript die Anmeldung: Es setzt in einem
   Aufruf ein neues zufälliges Passwort für `admin` und den Modus `static`. Es speichert dieses
   Passwort nie, und `ADMIN_PASSWORD_SET` ändert sich nicht.
3. Anmeldemodus: Die Gruppe wird vor jeder Änderung aufgelöst. Antwortet das Verzeichnis nicht,
   oder hat `AUTH_MODE=ldap` keine Domäne oder Gruppe, bleiben die bisherigen Anmelderegeln, und
   das Skript endet mit 1. Aus `configure-module` lässt das die Aufgabe fehlschlagen, nachdem die
   Umgebung gespeichert wurde.

Eine Kopie und ein Domänenereignis führen das Skript mit `--no-check` aus. Das Verzeichnis ist
dann nie ein Grund für ein Fehlschlagen:

| Aufrufer | Domäne fehlt | Verzeichnis nicht erreichbar oder Gruppe fehlt |
| --- | --- | --- |
| Einstellungen, Modulaktualisierung, von Hand | Anmelderegeln bleiben, Exit 1 | Anmelderegeln bleiben, Exit 1 |
| Wiederherstellen, Klonen, Verschieben | Anmeldung geschlossen, Exit 0 | LDAP-Einstellungen geschrieben, Exit 0 |
| Domänenereignis | Skript wird nicht ausgeführt, Anmelderegeln bleiben | LDAP-Einstellungen geschrieben, Exit 0 |

Um die Anmeldung zu schließen, setzt das Skript die LDAP-Adresse auf `127.0.0.1:1`, wo im Pod
nichts lauscht, und den Modus `ldap`. Syncthing lehnt eine Anmeldung ab, wenn die Verbindung
fehlschlägt. Das Passwort von `admin` und der LDAP-Filter ändern sich nicht.

Mit `--no-check` benötigt OpenLDAP keine Abfrage: Die Einstellungen brauchen nur den
Gruppennamen. Active Directory benötigt den DN der Gruppe. Das Skript versucht es etwa 30
Sekunden lang. Antwortet das Verzeichnis dann immer noch nicht, bleibt ein bereits verwendeter
Filter für dasselbe Base-DN unverändert. Wenn die Anmeldung geschlossen ist, oder wenn das
Verzeichnis die Gruppe nicht hat, behält das Skript den DN des aktuellen Filters, wenn dessen
`CN` der Gruppenname ist. Andernfalls verwendet es `CN=<group>,CN=Users,<base>`.

Syncthing liest seinen LDAP-Abschnitt nur beim Start des GUI-Servers. Eine Änderung nur dieses
Abschnitts startet ihn nicht neu, daher ruft das Skript einmal `POST /rest/system/restart` auf
und wartet dann auf die Zustandsprüfung.

## Anmeldung

Syncthing hat immer nur einen Anmeldemodus: `static` (das Konto `admin`, bcrypt-Hash in
`config.xml`) oder `ldap`. Im Modus `ldap` meldet sich Syncthing als der Benutzer am
Verzeichnis an (Bind) und führt dann eine Suche mit den Anmeldedaten des Benutzers aus. Die
Anmeldung gelingt nur, wenn die Suche genau einen Eintrag zurückgibt.

| Schema | `bindDN` | `searchBaseDN` | `searchFilter` |
| --- | --- | --- | --- |
| OpenLDAP (`rfc2307`) | `uid=%s,ou=People,<base>` | der Gruppeneintrag `cn=<group>,ou=Groups,<base>` | `(&(objectClass=posixGroup)(memberUid=%s))` |
| Active Directory | `%s@<realm>` | `<base>` | `(&(objectClass=user)(sAMAccountName=%s)(memberOf:1.2.840.113556.1.4.1941:=<group DN>))` |

OpenLDAP unter NS8 hat kein `memberOf`: Die Suche liest den Gruppeneintrag selbst. Der AD-Filter
verwendet die Matching-Regel für verschachtelte Gruppen. Die LDAP-Adresse ist
`accountprovider:<ldapproxy port>`, unverschlüsseltes LDAP: ldapproxy läuft auf dem Knoten.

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

| Datei | Inhalt | Backup |
| --- | --- | --- |
| `state/secrets/syncthing.env` | `STGUIAPIKEY`, der Schlüssel der REST-API | Ja |
| `state/secrets/admin_password` | Ausstehendes, vom Administrator eingegebenes Admin-Passwort, nie ein zufälliges. Wird nach der Anwendung gelöscht. | Nein |

`create-module` führt vor dem ersten Start `syncthing generate` mit einem zufälligen
Admin-Passwort aus, die GUI läuft also nie ohne Anmeldung.

## Backup und Wiederherstellung

`etc/state-include.conf` führt die Secrets-Datei und die beiden Volumes auf.
`bin/module-dump-state` läuft vor jedem Backup und schreibt `etc/state-exclude.conf` neu:

- immer `volumes/syncthing-config/index-v2` und `volumes/syncthing-config/syncthing.lock`
- `volumes/syncthing-data/*`, wenn `BACKUP_DATA` den Wert `False` hat

`update-module` bringt die mitgelieferte Ausschlussdatei zurück, deshalb schreibt der
Dump-Schritt sie jedes Mal neu.

`restore-module/06copyenv` kopiert die Einstellungen. `50configure` ruft `configure-module` mit
`lets_encrypt` aus und `copy` an auf. `sm.copy_settings` erzeugt diese Eingabe für eine
Wiederherstellung, ein Klonen und ein Verschieben.

Mit `copy` behält `configure-module` die Einstellungen der Quelle und prüft nichts: weder den
Hostnamen noch die Benutzerdomäne, die Gruppe oder das Admin-Passwort. Eine fehlgeschlagene
Verknüpfung mit der Benutzerdomäne ist kein Fehler, und `syncthing-apply-config` läuft mit
`--no-check`. Die Seite Einstellungen sendet nie `copy`, ein Speichern durchläuft also jede
Prüfung.

- Benutzerdomäne fehlt: `AUTH_MODE`, `USER_DOMAIN` und `ALLOWED_GROUP` bleiben, und die
  Anmeldung ist geschlossen, bis ein [Domänenereignis](#domänenereignisse) sie öffnet.
- Lokale Anmeldung ohne bekanntes Admin-Passwort: Die Anmeldung ist geschlossen.
  `get-configuration` gibt `admin_password_set: false` zurück, die Seite Einstellungen fragt
  also nach einem Passwort.
- Hostname von einer anderen Route verwendet: Die Kopie erhält ihre eigene Route mit demselben
  Hostnamen. Traefik kann mit einer der beiden antworten. Das Ausschalten von Let's Encrypt bei
  der einen schaltet es bei beiden aus.

Eine Kopie und ihre Quelle teilen sich eine Geräte-ID, was die Synchronisierung stören kann.
Jede hat ihre eigenen Sync-Ports.

## Klonen

```mermaid
flowchart TD
    C["clone-module"] --> CF["50configure calls configure-module"]
    CF --> F["core 90finalize enables the units of the source"]
    F --> R{"replace?"}
    R -- "yes (move)" --> D["the core removes the source"]
    R -- "no" --> K["the source keeps running"]
```

`50configure` sendet dieselbe Eingabe wie bei einer Wiederherstellung, mit `copy` an. Ein Klon
und seine Quelle sind zwei Kopien eines Geräts: Die Auswirkungen stehen unter
[Backup und Wiederherstellung](#backup-und-wiederherstellung).

Ein Klonen und ein Verschieben kopieren auch ein ausstehendes
`state/secrets/admin_password`: Es wird angewendet, und `ADMIN_PASSWORD_SET` wird `True`.

Eine auf der Quelle offene Websitzung bleibt auf einer geklonten oder verschobenen Instanz
gültig, aber nicht nach einer Wiederherstellung: Der Core kopiert das gesamte
Konfigurationsvolume einschließlich der Sitzungen, während ein Backup `index-v2` auslässt.

## Aktionen

| Aktion | Rolle |
| --- | --- |
| `create-module` | Erstellt den API-Schlüssel, erzeugt die Geräteschlüssel und ein zufälliges Admin-Passwort, öffnet die Sync-Ports. |
| `configure-module` | Prüft die Eingaben, setzt die Route, speichert die Umgebung, bindet die Benutzerdomäne, startet die Dienste, führt das Apply-Skript aus. |
| `get-configuration` | Gibt die Einstellungen, die Sync-Ports, den Zustand der Route und die Benutzerdomänen zurück. |
| `get-sync-status` | Gibt die Geräte-ID, die Syncthing-Version, die Anzahl der Ordner und Geräte und den Zustand der Synchronisierung zurück. |
| `restore-module` | Stellt die Einstellungen wieder her und konfiguriert dann. |
| `clone-module` | Kopiert die Quelle und konfiguriert dann. |
| `destroy-module` | Schließt die Sync-Ports und gibt die Benutzerdomäne frei. |

Traefik kann die Route ablehnen, zum Beispiel wenn kein Zertifikat ausgestellt werden kann. Die
Route wird zuerst gesetzt, ein abgelehntes Speichern lässt also den alten Hostnamen und die alte
Anmeldung bestehen.

Bei einer Aktualisierung führt `update-module.d/10apply_config` das Apply-Skript aus, während
Syncthing noch läuft. Ein Fehler dort wird protokolliert und ist nicht fatal. Dann startet
`20restart` die laufenden Dienste neu und entfernt alte anonyme Volumes. Eine gestoppte Instanz
bleibt gestoppt und erhält die Einstellungen beim nächsten Speichern.

### Domänenereignisse

Ein Handler bedient `user-domain-changed` und `service-ldap-changed`. Das zweite wird für eine
interne Domäne benötigt, die entfernt und dann neu erstellt wird: ldapproxy behält den Port der
entfernten Domäne und sendet daher kein `user-domain-changed`.

Der Handler wird nur aktiv, wenn die Instanz die Domäne des Ereignisses verwendet und die Domäne
existiert:

1. Er verknüpft die Instanz wieder mit der Domäne, wenn `cluster/module_domains` keine solche
   Verknüpfung hat, auch wenn die Instanz gestoppt ist.
2. Er führt das Apply-Skript mit `--no-check` aus, wenn die Instanz läuft.

Eine entfernte Domäne ändert nichts: Die Anmelderegeln bleiben, und Anmeldungen schlagen fehl.
Kein Ereignis meldet, dass eine Gruppe erstellt wurde, daher prüft der Handler die Gruppe nicht.

### Zustand der Synchronisierung

`get-sync-status` fügt diese Felder hinzu, berechnet von `pypkg/syncthing_health.py`. Ein Feld
ist `null`, wenn es unbekannt ist, nie irrtümlich `0`. Ist Syncthing gestoppt, hat `running` den
Wert `false`, und alle sind `null`. Eine fehlgeschlagene Quelle setzt nur ihre eigenen Felder
auf `null`. Die Aktion gibt für sie keine Ordner- oder Gerätenamen, Pfade, Adressen oder
Fehlertexte zurück und protokolliert keine.

| Feld | Quelle | Bedeutung |
| --- | --- | --- |
| `folder_states` | `/rest/db/status` jedes Ordners | Ordner `up_to_date`, `incomplete`, `error` und `paused`. Die Summe ist `folders`. |
| `data` | dieselben Aufrufe | Lokale `files` und `bytes`, summiert. Ein angehaltener Ordner wird nicht gezählt. |
| `folders_outside_data` | `/rest/config` | Ordner, deren Pfad nicht unter `/var/syncthing/data` liegt. |
| `disk` | `df` im Container | `free` und `size` des Datenvolumes, in Bytes. |
| `devices_never_connected` | `/rest/stats/device` | Andere Geräte, die nie gesehen wurden. Angehaltene Geräte werden nicht gezählt. |
| `last_device_seen` | `/rest/stats/device` | UTC-Datum des zuletzt gesehenen Geräts, `""`, wenn nie eines gesehen wurde. |
| `pending_devices` | `/rest/cluster/pending/devices` | Unbekannte Geräte, die sich verbinden möchten. |
| `pending_folders` | `/rest/cluster/pending/folders` | Angebotene Ordner, jeder einmal gezählt. |
| `listening` | `/rest/system/status` | Ein TCP- oder QUIC-Listener hat keinen Fehler. Ein Relay zählt nicht. |

Ein Ordner ist in genau einem Zustand, in dieser Reihenfolge: angehalten, Fehler, unvollständig,
aktuell. Die Ordneraufrufe werden nach insgesamt 10 Sekunden abgebrochen: `folder_states` und
`data` sind dann `null`.

## Versionen

Das Image ist in [build-images.sh](../../build-images.sh) festgelegt und wird von Renovate
aktualisiert:

- Syncthing `2.2.0`

Eine neue Hauptversion von Syncthing erfordert einen manuellen Merge: siehe
[renovate.json](../../renovate.json).
