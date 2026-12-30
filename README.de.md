# ns8-syncthing

[English](README.md) · [Français](README.fr.md) · [Español](README.es.md) · [Italiano](README.it.md) · **Deutsch**

[Syncthing](https://syncthing.net) für [NethServer 8](https://github.com/NethServer/ns8-core).
Syncthing hält Ordner zwischen Computern, Telefonen und Servern synchron, direkt von Gerät zu
Gerät und verschlüsselt. Die NS8-Instanz ist ein ständig eingeschaltetes Gerät, mit dem sich
die anderen synchronisieren.

Eine Instanz ist ein Syncthing-Gerät. Jeder, der sich an ihrer Weboberfläche anmeldet, sieht
alle ihre Ordner und Geräte, aber jedes Gerät erhält nur die mit ihm geteilten Ordner.
Betreiben Sie eine gemeinsame, von der IT verwaltete Instanz, oder eine Instanz pro Person
oder Team: siehe [Zwei Betriebsarten](docs/de/admin-guide.md#zwei-betriebsarten).

An der Weboberfläche meldet man sich mit einem lokalen Konto `admin` an, oder als Mitglied
einer Gruppe einer NS8-Benutzerdomäne, OpenLDAP oder Active Directory.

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

## Dokumentation

- [Administratorhandbuch](docs/de/admin-guide.md): Installation, Sync-Ports, Anmeldemodi,
  Netzwerk, Ordner, Backup, Wiederherstellung, Klonen, Fehlerbehebung.
- [Benutzerhandbuch](docs/de/user-guide.md): für die Personen, die ihre Dateien synchronisieren.
  Einen Client installieren, ihn mit dem Server verbinden, einen Ordner teilen, mit
  Screenshots.
- [Architektur](docs/de/architecture.md): Ports, Container, Units, Volumes, Ablauf der
  Einstellungen, LDAP-Anmeldung, Backup, Aktionen.

## Schnellstart

```sh
add-module ghcr.io/stephdl/syncthing:latest 1
```

Die synchronisierten Dateien können auf einer zusätzlichen Festplatte des Knotens liegen, die
bei der Installation gewählt wird: siehe
[Administratorhandbuch](docs/de/admin-guide.md#zusätzliche-festplatte).

Der Befehl gibt den Namen der Instanz aus, zum Beispiel `syncthing1`. Füllen Sie die Seite
Einstellungen aus, oder führen Sie Folgendes aus:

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

`admin_password` ist bei der ersten Konfiguration im lokalen Modus erforderlich. Lassen Sie es
später weg, um das aktuelle Passwort zu behalten. Für die Domänenanmeldung setzen Sie
`"auth_mode": "ldap"`, eine `user_domain` und eine `allowed_group`, und lassen Sie
`admin_password` weg.

Die Seite Einstellungen zeigt die beiden Sync-Ports. Leiten Sie sie auf Ihrem Router weiter,
wenn der Knoten hinter einem steht.

## Bekannte Einschränkungen

- Syncthing hat keine Benutzerkonten. Jeder, der sich an einer Instanz anmeldet, verwaltet
  alle ihre Ordner. Beschränken Sie bei einer gemeinsamen Instanz die Anmeldung auf
  die IT, oder verwenden Sie eine Instanz pro Person oder Team.
- Ordner müssen unter `/var/syncthing/data` bleiben. Dateien an anderen Orten gehen beim
  nächsten Neustart verloren.
- In OpenLDAP können sich nur direkte Mitglieder der erlaubten Gruppe anmelden. Active
  Directory akzeptiert verschachtelte Gruppen.
- Eine Websitzung läuft nach 7 Tagen ohne Nutzung ab. Jede Anfrage verlängert sie, eine
  genutzte Sitzung überdauert also die Entfernung des Benutzers aus der Gruppe. Ein Neustart
  beendet sie nicht.
- Wiederherstellen, Klonen und Verschieben schalten Let's Encrypt aus. Aktivieren Sie es in den
  Einstellungen wieder.
- Wiederherstellen, Klonen und Verschieben behalten die Domänenanmeldung, auch wenn die
  Benutzerdomäne nicht existiert. Niemand kann sich anmelden, bis die Domäne zurück ist oder
  bis Sie in den Einstellungen die lokale Anmeldung wählen.
- Ein Klon, oder eine Wiederherstellung neben der laufenden Quelle, ergibt zwei Instanzen mit
  einer Geräte-ID, was die Synchronisierung stören kann, und einer Webadresse, die eine der
  beiden öffnen kann. Behalten Sie eine und entfernen Sie die andere.

## Tests

Die Robot-Framework-Tests in [tests/](tests/) decken die Installation, die Aktualisierung, die
lokale und die LDAP-Anmeldung, die Synchronisierung, das Backup, die Wiederherstellung, das
Klonen und das Verschieben ab.

Der Workflow [Test module](.github/workflows/test-module.yml) führt sie nach jeder
Veröffentlichung eines Images auf einem QEMU-Knoten aus.

Die Unit-Tests in [tests/unit/](tests/unit/) decken den LDAP-Gruppenfilter, die Anmeldung
einer Kopie, die Domänenereignisse, die Prüfungen der Einstellungen, die Ausschlussliste des
Backups, die Passwortregeln, die Regeln der Seite Einstellungen und ihrer Hostnamensperre, die
Übersetzungsschlüssel sowie den Dienstzustand und die Warnungen der Seite Status ab. Führen Sie
sie mit `tests/unit/run.sh` aus: Nur podman ist erforderlich. `tests/unit/run.sh ui` führt nur
die Tests des Browsercodes aus. Der Workflow
[Publish images](.github/workflows/publish-images.yml) führt sie vor dem Image-Build aus.

## Übersetzungen

Die Benutzeroberfläche ist ins Englische, Französische, Italienische, Deutsche, Spanische,
Portugiesische, brasilianische Portugiesisch und Baskische übersetzt, in
`ui/public/i18n/<lang>/translation.json`. Diese README und die Seiten in `docs/` sind ins
Französische, Spanische, Italienische und Deutsche übersetzt, in `README.<lang>.md` und
`docs/<lang>/`.
