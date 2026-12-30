# Architettura

[English](../architecture.md) · [Français](../fr/architecture.md) · [Español](../es/architecture.md) · **Italiano** · [Deutsch](../de/architecture.md)

Questa pagina è per gli sviluppatori e per gli amministratori che eseguono il debug del modulo.

## Rete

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

Il modulo è rootless e chiede al nodo due porte TCP e una porta UDP.

| Variabile | Pubblicata come | Dentro il pod | Uso |
| --- | --- | --- | --- |
| `TCP_PORT` | `127.0.0.1:TCP_PORT` | `8384` | Interfaccia web e API REST |
| secondo valore di `TCP_PORTS` | ogni indirizzo, stesso numero | stesso numero | Sincronizzazione su TCP |
| `UDP_PORT` | ogni indirizzo, stesso numero | stesso numero | Sincronizzazione su QUIC |

Dentro il pod, Syncthing è in ascolto sugli stessi numeri di porta usati all'esterno. Gli
indirizzi che annuncia al discovery corrispondono così alle porte aperte dal nodo. `create-module` apre
le due porte di sincronizzazione con `agent.add_public_service`, `destroy-module` le chiude.

Il pod usa `slirp4netns` con `allow_host_loopback`: da dentro il pod, `10.0.2.2` è il loopback
del nodo, dove è in ascolto ldapproxy. Il pod associa `accountprovider` a `10.0.2.2`. Il suo
nome host è il nome host di Syncthing.

La GUI è in ascolto su `0.0.0.0:8384` dentro il pod. Syncthing controlla l'header `Host` solo
quando la GUI è in ascolto su un indirizzo di loopback, quindi Traefik può inoltrare il nome
host pubblico così com'è.

## Componenti

| Container | Immagine | Ruolo |
| --- | --- | --- |
| `syncthing-app` | `docker.io/syncthing/syncthing` | Syncthing, eseguito come root dentro il container rootless, così i file appartengono all'utente del modulo sul nodo |

Il container viene eseguito con `--image-volume=ignore`. L'immagine dichiara `/var/syncthing`
come volume: senza questo flag ogni avvio aggiunge un volume anonimo, e `clone-module` non
riesce a trasferirlo. `update-module.d/20restart` rimuove i volumi anonimi lasciati dalle
versioni precedenti.

### Unità systemd

| Unità | Ruolo |
| --- | --- |
| `syncthing.service` | Il pod. Richiede `syncthing-app.service`. |
| `syncthing-app.service` | Syncthing, con `STNOUPGRADE=1` e la chiave API da `state/secrets/syncthing.env`. |

### Volumi

| Volume | Percorso nel container | Contenuto | Backup |
| --- | --- | --- | --- |
| `syncthing-config` | `/var/syncthing/config` | Chiavi del dispositivo, `config.xml`, database dell'indice `index-v2`, che contiene anche le sessioni web | Sì, tranne `index-v2` e il file di lock |
| `syncthing-data` | `/var/syncthing/data` | Cartelle sincronizzate. Può stare su un disco aggiuntivo. | Quando `backup_data` è attivo |

## Flusso delle impostazioni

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

`bin/syncthing-apply-config` è idempotente. Viene eseguito da `configure-module`, da
`update-module.d/10apply_config` e dagli [eventi del dominio](#eventi-del-dominio). Dialoga con
l'API REST dal nodo, con la chiave API, su `127.0.0.1:TCP_PORT`. `configure-module`,
l'aggiornamento e gli eventi lo eseguono sotto un lock, `state/apply-config.lock`, così due
esecuzioni non si mescolano mai.

Ordine e regole:

1. Opzioni: indirizzi di ascolto (più `dynamic+https://relays.syncthing.net/endpoint` quando i
   relay sono attivi), discovery globale, relay, discovery locale e UPnP disattivati, report di
   utilizzo e di crash disattivati, aggiornamento automatico disattivato, percorso predefinito
   delle cartelle `/var/syncthing/data`. Con `STNOUPGRADE=1` nell'unità, Syncthing cambia
   versione solo con un aggiornamento del modulo. Un nome di dispositivo che è ancora l'id del
   container riceve il nome host, così gli altri dispositivi vedono un nome leggibile.
2. Password di admin: applicata da `state/secrets/admin_password`, poi il file viene eliminato,
   anche quando Syncthing la rifiuta. `ADMIN_PASSWORD_SET` viene impostato solo dopo un esito
   positivo. In modalità locale senza una password nota, lo script chiude l'accesso: imposta
   una nuova password casuale su `admin` e la modalità `static` in un'unica chiamata. Non
   memorizza mai questa password, e `ADMIN_PASSWORD_SET` non cambia.
3. Modalità di accesso: il gruppo viene risolto prima di qualsiasi modifica. Se la directory
   non risponde, o `AUTH_MODE=ldap` non ha dominio o gruppo, restano le regole di accesso
   precedenti e lo script esce con 1. Da `configure-module` questo fa fallire l'attività, dopo
   che l'ambiente è stato salvato.

Una copia e un evento del dominio eseguono lo script con `--no-check`. In questi casi la
directory non è mai un motivo di fallimento:

| Chiamante | Dominio mancante | Directory non raggiungibile o gruppo mancante |
| --- | --- | --- |
| Impostazioni, aggiornamento del modulo, a mano | Regole di accesso invariate, uscita 1 | Regole di accesso invariate, uscita 1 |
| Ripristino, clonazione, spostamento | Accesso chiuso, uscita 0 | Impostazioni LDAP scritte, uscita 0 |
| Evento del dominio | Script non eseguito, regole di accesso invariate | Impostazioni LDAP scritte, uscita 0 |

Per chiudere l'accesso, lo script imposta l'indirizzo LDAP a `127.0.0.1:1`, dove nel pod non è
in ascolto nulla, e la modalità `ldap`. Syncthing rifiuta un login quando la connessione
fallisce. La password di `admin` e il filtro LDAP non cambiano.

Con `--no-check`, OpenLDAP non richiede alcuna ricerca: alle impostazioni serve solo il nome del
gruppo. Active Directory richiede il DN del gruppo. Lo script prova per circa 30 secondi. Se la
directory ancora non risponde, un filtro in uso per lo stesso base DN resta com'è. Quando
l'accesso è chiuso, o quando la directory non ha il gruppo, lo script mantiene il DN del filtro
attuale se il suo `CN` è il nome del gruppo. Altrimenti usa `CN=<group>,CN=Users,<base>`.

Syncthing legge la propria sezione LDAP solo quando si avvia il server GUI. Una modifica di
quella sola sezione non lo riavvia, quindi lo script chiama `POST /rest/system/restart`, una
volta, poi attende il controllo di stato.

## Login

Syncthing ha una sola modalità di accesso alla volta: `static` (l'account `admin`, hash bcrypt
in `config.xml`) oppure `ldap`. In modalità `ldap` Syncthing esegue il bind come utente, poi
esegue una ricerca con le credenziali dell'utente. L'accesso riesce solo quando la ricerca
restituisce esattamente una voce.

| Schema | `bindDN` | `searchBaseDN` | `searchFilter` |
| --- | --- | --- | --- |
| OpenLDAP (`rfc2307`) | `uid=%s,ou=People,<base>` | la voce del gruppo `cn=<group>,ou=Groups,<base>` | `(&(objectClass=posixGroup)(memberUid=%s))` |
| Active Directory | `%s@<realm>` | `<base>` | `(&(objectClass=user)(sAMAccountName=%s)(memberOf:1.2.840.113556.1.4.1941:=<group DN>))` |

L'OpenLDAP di NS8 non ha `memberOf`: la ricerca legge direttamente la voce del gruppo. Il filtro AD usa
la regola di corrispondenza per i gruppi annidati. L'indirizzo LDAP è
`accountprovider:<ldapproxy port>`, LDAP in chiaro: ldapproxy è eseguito sul nodo.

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

## Segreti

| File | Contenuto | Backup |
| --- | --- | --- |
| `state/secrets/syncthing.env` | `STGUIAPIKEY`, la chiave dell'API REST | Sì |
| `state/secrets/admin_password` | Password di admin in attesa, digitata dall'amministratore, mai una casuale. Eliminata una volta applicata. | No |

`create-module` esegue `syncthing generate` con una password di admin casuale prima del primo
avvio, così la GUI non è mai in esecuzione senza un accesso protetto.

## Backup e ripristino

`etc/state-include.conf` elenca il file dei segreti e i due volumi. `bin/module-dump-state`
viene eseguito prima di ogni backup e riscrive `etc/state-exclude.conf`:

- sempre `volumes/syncthing-config/index-v2` e `volumes/syncthing-config/syncthing.lock`
- `volumes/syncthing-data/*` quando `BACKUP_DATA` è `False`

`update-module` ripristina il file di esclusione fornito, ed è per questo che il passo di dump
lo riscrive ogni volta.

`restore-module/06copyenv` copia le impostazioni. `50configure` chiama `configure-module` con
`lets_encrypt` disattivato e `copy` attivo. `sm.copy_settings` costruisce questo input per un
ripristino, una clonazione e uno spostamento.

Con `copy`, `configure-module` mantiene le impostazioni dell'origine e non controlla nulla: né
il nome host, né il dominio utenti, né il gruppo, né la password di admin. Un collegamento
fallito al dominio utenti non è un errore, e `syncthing-apply-config` viene eseguito con
`--no-check`. La pagina Impostazioni non invia mai `copy`, quindi un salvataggio subisce tutti
i controlli.

- Dominio utenti mancante: `AUTH_MODE`, `USER_DOMAIN` e `ALLOWED_GROUP` restano, e l'accesso è
  chiuso finché un [evento del dominio](#eventi-del-dominio) non lo apre.
- Accesso locale senza una password di admin nota: l'accesso è chiuso. `get-configuration`
  restituisce `admin_password_set: false`, quindi la pagina Impostazioni chiede una password.
- Nome host usato da un'altra rotta: la copia ottiene una propria rotta con lo stesso nome
  host. Traefik può rispondere con l'una o l'altra. Disattivare Let's Encrypt su una lo
  disattiva su entrambe.

Una copia e la sua origine condividono un unico ID dispositivo, il che può disturbare la
sincronizzazione. Ognuna ha le proprie porte di sincronizzazione.

## Clonazione

```mermaid
flowchart TD
    C["clone-module"] --> CF["50configure calls configure-module"]
    CF --> F["core 90finalize enables the units of the source"]
    F --> R{"replace?"}
    R -- "yes (move)" --> D["the core removes the source"]
    R -- "no" --> K["the source keeps running"]
```

`50configure` invia lo stesso input di un ripristino, con `copy` attivo. Un clone e la sua
origine sono due copie di un unico dispositivo: per gli effetti, vedere
[Backup e ripristino](#backup-e-ripristino).

Una clonazione e uno spostamento copiano anche un eventuale
`state/secrets/admin_password` in attesa: viene applicato, e `ADMIN_PASSWORD_SET` diventa
`True`.

Una sessione web aperta sull'origine resta valida su un clone o su un'istanza spostata, ma non
dopo un ripristino: il core copia l'intero volume di configurazione, sessioni comprese, mentre
un backup esclude `index-v2`.

## Azioni

| Azione | Ruolo |
| --- | --- |
| `create-module` | Crea la chiave API, genera le chiavi del dispositivo e una password di admin casuale, apre le porte di sincronizzazione. |
| `configure-module` | Valida, imposta la rotta, salva l'ambiente, collega il dominio utenti, avvia i servizi, esegue lo script di applicazione. |
| `get-configuration` | Restituisce le impostazioni, le porte di sincronizzazione, lo stato della rotta e i domini utenti. |
| `get-sync-status` | Restituisce l'ID dispositivo, la versione di Syncthing, il numero di cartelle e dispositivi e lo stato della sincronizzazione. |
| `restore-module` | Ripristina le impostazioni, poi configura. |
| `clone-module` | Copia l'origine, poi configura. |
| `destroy-module` | Chiude le porte di sincronizzazione e rilascia il dominio utenti. |

Traefik può rifiutare la rotta, per esempio quando non è possibile ottenere un certificato. La
rotta viene impostata per prima, quindi un salvataggio rifiutato lascia in essere il vecchio
nome host e il vecchio accesso.

In un aggiornamento, `update-module.d/10apply_config` esegue lo script di applicazione mentre
Syncthing è ancora in esecuzione. Un errore in questa fase viene registrato nel log, non è
fatale. Poi `20restart` riavvia i servizi in esecuzione e rimuove i vecchi volumi anonimi.
Un'istanza fermata resta fermata e riceve le impostazioni al salvataggio successivo.

### Eventi del dominio

Un unico handler gestisce `user-domain-changed` e `service-ldap-changed`. Il secondo serve per
un dominio interno che viene rimosso e poi creato di nuovo: ldapproxy mantiene la porta del
dominio rimosso, quindi non invia `user-domain-changed`.

L'handler agisce solo quando l'istanza usa il dominio dell'evento e il dominio esiste:

1. Collega di nuovo l'istanza al dominio quando `cluster/module_domains` non ha tale
   collegamento, anche quando l'istanza è fermata.
2. Esegue lo script di applicazione con `--no-check` quando l'istanza è in esecuzione.

Un dominio rimosso non cambia nulla: le regole di accesso restano, e i login falliscono. Nessun
evento segnala che un gruppo è stato creato, quindi l'handler non controlla il gruppo.

### Stato della sincronizzazione

`get-sync-status` aggiunge questi campi, calcolati da `pypkg/syncthing_health.py`. Un campo è
`null` quando è sconosciuto, mai `0` per errore. Quando Syncthing è fermato, `running` è `false`
e tutti sono `null`. Una fonte che fallisce rende `null` solo i propri campi. Per questi campi
l'azione non restituisce né registra nomi di cartelle o dispositivi, percorsi, indirizzi o
testi di errore.

| Campo | Fonte | Significato |
| --- | --- | --- |
| `folder_states` | `/rest/db/status` di ogni cartella | Cartelle `up_to_date`, `incomplete`, `error` e `paused`. La somma è `folders`. |
| `data` | stesse chiamate | `files` e `bytes` locali, sommati. Una cartella in pausa non è conteggiata. |
| `folders_outside_data` | `/rest/config` | Cartelle il cui percorso non è sotto `/var/syncthing/data`. |
| `disk` | `df` nel container | `free` e `size` del volume dei dati, in byte. |
| `devices_never_connected` | `/rest/stats/device` | Altri dispositivi mai visti. I dispositivi in pausa non sono conteggiati. |
| `last_device_seen` | `/rest/stats/device` | Data UTC del dispositivo più recente, `""` quando non ne è mai stato visto nessuno. |
| `pending_devices` | `/rest/cluster/pending/devices` | Dispositivi sconosciuti che chiedono di collegarsi. |
| `pending_folders` | `/rest/cluster/pending/folders` | Cartelle proposte, ciascuna contata una sola volta. |
| `listening` | `/rest/system/status` | Un listener TCP o QUIC non ha errori. Un relay non conta. |

Una cartella è in un solo stato, in quest'ordine: in pausa, errore, incompleta, aggiornata. Le
chiamate per le cartelle si interrompono dopo 10 secondi in totale: `folder_states` e `data`
sono allora `null`.

## Versioni

L'immagine è fissata in [build-images.sh](../../build-images.sh) e aggiornata da Renovate:

- Syncthing `2.2.0`

Una major di Syncthing richiede un merge manuale: vedere [renovate.json](../../renovate.json).
