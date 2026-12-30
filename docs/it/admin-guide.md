# Guida per l'amministratore

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · [Español](../es/admin-guide.md) · **Italiano** · [Deutsch](../de/admin-guide.md)

Questa guida è per l'amministratore NS8 che installa e gestisce Syncthing.

## Cosa si può fare

L'istanza è un dispositivo Syncthing sempre acceso in sala server. Le persone sincronizzano
tramite esso le cartelle tra portatile, computer fisso e telefono, e il backup del cluster ne
conserva una copia.

- Mantenere identiche le cartelle di lavoro su diversi dispositivi di una persona.
- Raccogliere sul server i file di telefoni e portatili, con backup ogni notte.
- Condividere una cartella di gruppo: ogni dispositivo del gruppo riceve gli stessi file.

Syncthing non ha una pagina web per aprire i file né link di condivisione pubblici. I file
stanno in normali cartelle su ogni dispositivo. Per queste esigenze, usare Nextcloud o un
modulo simile.

## Cos'è un'istanza

Un'istanza è un dispositivo Syncthing, con un ID dispositivo. Syncthing non ha account utente:
l'accesso protegge solo la sua interfaccia web. Chiunque acceda vede e gestisce tutte le sue
cartelle e tutti i suoi dispositivi.

L'accesso ai file è per dispositivo, non per login. Un dispositivo riceve solo le cartelle
condivise con esso. Una cartella condivisa con i dispositivi di Alice non arriva mai ai
dispositivi di Bob, anche sulla stessa istanza.

## Due modi di gestirlo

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

| | Istanza condivisa, gestita dall'IT | Un'istanza per persona o per gruppo di lavoro |
| --- | --- | --- |
| Chi accede all'interfaccia web | Solo il team IT | Ogni persona o gruppo |
| Chi aggiunge dispositivi e cartelle | L'IT, su richiesta | Gli utenti stessi |
| Istanze, porte, nomi host | Uno solo | Un insieme per persona o gruppo |
| Cartelle visibili a un amministratore | Tutte | Solo quelle della propria istanza |
| Adatta a | La maggior parte delle aziende, da poche a qualche centinaio di persone | Gruppi autonomi, cartelle sensibili che l'IT non deve gestire |

### Istanza condivisa, gestita dall'IT

Installare un'istanza. Impostare l'accesso sull'account locale `admin`, oppure su un piccolo
gruppo IT del dominio utenti. Gli utenti non aprono mai l'interfaccia web del server.

Per ogni persona:

1. La persona installa Syncthing sui propri dispositivi e invia ogni ID dispositivo. La
   [Guida utente](user-guide.md#collegare-il-dispositivo-al-server) mostra dove trovarlo.
2. Inviarle l'ID dispositivo del server, e il suo indirizzo quando il discovery globale è
   disattivato. Entrambi si trovano nella pagina Stato, in **Connetti un dispositivo**.
3. Nell'interfaccia web del server, aggiungere ogni dispositivo con **Aggiungi Dispositivo
   Remoto**. Dargli il nome della persona e del dispositivo, per esempio `Alice laptop`.
4. Creare una cartella per la persona, sotto `/var/syncthing/data`, e condividerla solo con i
   suoi dispositivi.
5. La persona accetta il server e la cartella su ogni dispositivo.

Per una cartella di gruppo, creare una sola cartella e condividerla con i dispositivi di ogni
membro.

Quando una persona se ne va, rimuovere i suoi dispositivi nell'interfaccia web del server. Le
sue copie smettono subito di sincronizzarsi. I file restano sul server e nel backup.

Usare **Gruppo del Dispositivo** e **Gruppo della Cartella** nell'interfaccia web di Syncthing
per ordinare dispositivi e cartelle per persona o per gruppo di lavoro.

### Un'istanza per persona o per gruppo di lavoro

Installare un'istanza per ogni persona o gruppo di lavoro che gestisce le proprie cartelle.
Impostare l'accesso con il dominio con un gruppo che contiene solo quella persona o quel
gruppo. Ogni istanza ha il proprio nome host, le proprie porte di sincronizzazione e il proprio
backup.

Gli utenti seguono l'intera [Guida utente](user-guide.md) sulla propria istanza.

Ogni istanza esegue un proprio Syncthing e chiede al nodo tre porte. Oltre qualche decina di
istanze su un nodo, l'istanza condivisa è più facile da gestire.

## Installazione

```sh
add-module ghcr.io/stephdl/syncthing:latest 1
```

Il comando stampa il nome dell'istanza, per esempio `syncthing1`. Al momento dell'installazione
il modulo:

- crea le chiavi del dispositivo, così l'ID dispositivo esiste fin dall'inizio
- imposta una password casuale sull'account `admin`: nessuno può accedere finché non se ne
  sceglie una
- chiede al nodo tre porte e ne apre due nel firewall

| Porta | Protocollo | Uso | Aperta nel firewall |
| --- | --- | --- | --- |
| prima porta TCP | TCP | Interfaccia web, per Traefik | No, solo `127.0.0.1` |
| seconda porta TCP | TCP | Connessioni di sincronizzazione | Sì |
| porta UDP | UDP | Connessioni di sincronizzazione su QUIC | Sì |

La pagina Impostazioni e la pagina Stato mostrano le due porte di sincronizzazione.

### Disco aggiuntivo

I file sincronizzati possono risiedere su un disco aggiuntivo del nodo. Quando il nodo ne ha
uno, la finestra di installazione permette di scegliere un disco per il volume
`syncthing-data`.

Da riga di comando, indicare il punto di mount del disco:

```sh
api-cli run cluster/add-module --data '{"image":"ghcr.io/stephdl/syncthing:latest","node":1,"volumes":{"syncthing-data":"/srv/pool0"}}'
```

La scelta viene fatta quando l'istanza viene creata. Per spostare un'istanza su un altro disco,
spostarla nel Software center e scegliere il disco.

## Prima della prima configurazione

Syncthing richiede un nome host per la sua interfaccia web, per esempio `sync.example.org`.
Creare il record DNS prima di salvare con Let's Encrypt. Una richiesta fallita viene
memorizzata come `NXDOMAIN` dai resolver pubblici per un massimo di 30 minuti.

Senza Let's Encrypt, Traefik fornisce un certificato autofirmato e il browser mostra un avviso.
HTTP viene sempre reindirizzato a HTTPS: l'accesso invia una password.

I dispositivi possono usare anche il nome host, nell'indirizzo mostrato nella pagina Stato.
Deve risolversi in questo nodo.

## Impostazioni

La pagina ha quattro sezioni. **Salva** resta in fondo alla finestra. Un campo rifiutato mostra
il proprio errore sotto di sé, e il primo riceve il focus.

| Sezione | Campo | Significato |
| --- | --- | --- |
| Accesso web | Nome host di Syncthing | Nome host dell'interfaccia web, usato anche nell'indirizzo fornito ai dispositivi. Deve contenere un punto e non deve essere usato da un'altra rotta. Modificarlo riavvia l'istanza. Vedere [Cambiare il nome host](#cambiare-il-nome-host). |
| Accesso web | Let's Encrypt | Richiede un certificato per il nome host. |
| Accesso all'interfaccia web | Modalità di accesso | **Account admin locale** oppure **Membri di un gruppo di un dominio utenti**. |
| Accesso all'interfaccia web | Password dell'account admin | Password dell'account `admin`. Obbligatoria al primo salvataggio in modalità locale, poi lasciare l'interruttore disattivato per mantenerla. Da 8 caratteri a 72 byte, con lettere minuscole e maiuscole, un numero e un simbolo. |
| Accesso all'interfaccia web | Dominio utenti, Gruppo consentito | Per l'accesso con il dominio: possono accedere solo i membri di questo gruppo. |
| Rete | Discovery globale | Annuncia il dispositivo ai server di discovery pubblici di Syncthing. Attivo per impostazione predefinita. |
| Rete | Relay | Passa dai relay pubblici di Syncthing quando una connessione diretta fallisce. Attivo per impostazione predefinita. |
| File e backup | Includi i file sincronizzati nel backup | Attivo per impostazione predefinita. Vedere [Backup](#backup-ripristino-clonazione-e-spostamento). |

### Cambiare il nome host

Il nome host è bloccato da quando un dispositivo conosce il server. Conta anche un dispositivo
in pausa o disconnesso. È bloccato anche quando Syncthing è fermo o non risponde, perché i
dispositivi sono sconosciuti.

Fare clic su **Cambia il nome host** per sbloccare il campo. Nulla cambia prima di **Salva**.
Per bloccare di nuovo il campo, ricaricare la pagina.

Ogni dispositivo che usa il vecchio indirizzo ha bisogno di quello nuovo.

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

Funziona una sola modalità alla volta. In modalità dominio l'account `admin` non può accedere,
ma la sua password viene conservata. Si può tornare alla modalità locale in qualsiasi momento,
anche quando il dominio utenti non è raggiungibile.

Il gruppo è obbligatorio in modalità dominio. Ogni membro ottiene il pieno controllo
dell'istanza, quindi scegliere un gruppo piccolo. In Active Directory i gruppi annidati
contano. In OpenLDAP contano solo i membri diretti.

Una modifica del gruppo ha effetto al login successivo: Syncthing interroga la directory ogni
volta. Una sessione aperta resta valida finché viene usata e scade dopo 7 giorni senza
richieste. Syncthing conserva le sessioni nel proprio database, quindi un riavvio non le
termina. La pagina Impostazioni lo ricorda dopo una modifica della modalità di accesso, del
dominio utenti, del gruppo o della password di admin.

Se il dominio utenti non esiste o il gruppo non ne fa parte, il salvataggio viene rifiutato. Se
ldapproxy o la directory non rispondono, le impostazioni vengono memorizzate ma l'attività
fallisce: Syncthing mantiene le regole di accesso precedenti. Eseguire
`runagent -m syncthing1 syncthing-apply-config` quando la directory torna a rispondere.
L'interfaccia web non si apre mai senza accesso.

### Rete

Gli altri dispositivi si collegano al nodo sulle due porte di sincronizzazione. Il modulo non
le apre sul router: UPnP è disattivato. Quando il nodo è dietro un router, inoltrare le due
porte verso di esso, con gli stessi numeri.

Senza inoltro delle porte, i dispositivi si collegano comunque tramite:

- il discovery globale, che comunica loro l'indirizzo pubblico del nodo
- i relay, che trasportano il traffico quando nessuna connessione diretta funziona. I dati
  restano cifrati end to end, ma i relay sono più lenti.

Disattivarli entrambi solo quando ogni dispositivo raggiunge il nodo direttamente, per esempio
in una LAN o una VPN. Aggiungere poi l'indirizzo a mano su ogni dispositivo. La pagina
Impostazioni lo mostra quando entrambi sono disattivati, e così anche la pagina Stato in
**Connetti un dispositivo**.

Il discovery locale è sempre disattivato. La sua porta di broadcast è fissa, andrebbe in
conflitto tra le istanze e non esce dalla rete del container.

## Stato

Dopo la prima configurazione, la pagina Stato ha due sezioni sulla sincronizzazione.

**Sincronizzazione** mostra gli avvisi, poi le cartelle, i dispositivi connessi e la
dimensione dei file sincronizzati. Non mostra nomi di cartelle né di dispositivi. Un "-"
significa che il valore è sconosciuto, per esempio quando Syncthing è fermo.

**Connetti un dispositivo** mostra l'ID dispositivo e l'indirizzo del server, le porte di
sincronizzazione e un link alla [Guida utente](user-guide.md).

| Avviso | Cosa fare |
| --- | --- |
| Syncthing non risponde | Controllare i log. Nel frattempo non compaiono altri avvisi. |
| Le porte di sincronizzazione non sono aperte | Controllare i log. |
| Cartelle non si sincronizzano | Aprire Syncthing per vedere il motivo. |
| I file andranno persi | Spostare la cartella sotto `/var/syncthing/data` prima del prossimo riavvio. |
| Il disco è quasi pieno | Resta libero meno del 10%. Liberare spazio o usare un disco più grande. |
| Nessun dispositivo si è connesso da più di 7 giorni | Controllare il firewall e il router. |
| Il dominio utenti non esiste più | Scegliere un altro tipo di accesso nelle Impostazioni. |
| Nessuno può accedere a Syncthing | Impostare una password per l'account admin nelle Impostazioni. |
| Questa istanza non ha un indirizzo web | Salvare di nuovo le impostazioni. |

Compare anche una notifica quando un dispositivo o una cartella attende l'approvazione.
Accettare solo i dispositivi conosciuti. Un dispositivo non in linea è normale e non genera
avvisi.

## Cartelle

Creare le cartelle nell'interfaccia web di Syncthing. Il percorso predefinito è
`/var/syncthing/data/<folder>`. Tenere tutte le cartelle sotto `/var/syncthing/data`.

Il container viene ricreato a ogni avvio. I file in qualsiasi altro percorso vengono persi al
riavvio o aggiornamento successivo, e non sono nel backup.

## Backup, ripristino, clonazione e spostamento

Il backup contiene sempre:

- le chiavi del dispositivo, così un ripristino mantiene l'ID dispositivo
- la configurazione: cartelle, dispositivi conosciuti, impostazioni di accesso
- la chiave API usata dal modulo

I file sincronizzati sono nel backup quando **Includi i file sincronizzati nel backup** è
attivo. Disattivarlo quando gli altri dispositivi conservano copie complete e lo spazio di
backup è importante.

Il database dell'indice non è mai nel backup. Syncthing lo ricostruisce con una scansione dopo
un ripristino. Contiene anche le sessioni web, quindi dopo un ripristino tutti devono accedere
di nuovo. Dopo uno spostamento o una clonazione, una sessione già aperta resta valida sulla
copia, anche quando il tipo di accesso è cambiato. Scade 7 giorni dopo il suo ultimo utilizzo.

| Operazione | ID dispositivo | Rotta web | Stato dopo |
| --- | --- | --- | --- |
| Ripristino | Mantenuto | Stesso nome host | Avviata. Let's Encrypt disattivato: riattivarlo nelle Impostazioni. L'origine continua a funzionare, a meno che non venga sostituita. |
| Spostamento (clonazione con sostituzione) | Mantenuto | Stesso nome host | Avviata. Let's Encrypt disattivato. L'origine viene rimossa. |
| Clonazione | Uguale all'origine | Stesso nome host | Avviata. Let's Encrypt disattivato. L'origine continua a funzionare. |

### Ripristino

Con i file nel backup, le cartelle tornano complete. Senza di essi, le cartelle tornano vuote e
si riempiono di nuovo dagli altri dispositivi. I file che esistevano solo su questo nodo vanno
persi.

La copia mantiene il tipo di accesso della sua origine, anche quando il dominio utenti non
esiste nel cluster. Syncthing è in esecuzione e sincronizza, ma nessuno può accedere
all'interfaccia web, nemmeno `admin`. L'accesso si apre da solo quando il dominio torna. Per
accedere prima, passare all'account locale `admin` nelle Impostazioni.

In Active Directory, l'accesso può restare chiuso quando il gruppo consentito viene creato dopo
il dominio, fuori da `CN=Users`. Salvare di nuovo le impostazioni per aprirlo.

Un accesso locale senza una password di admin nota resta chiuso: scegliere una password nelle
Impostazioni. Un'istanza ripristinata, spostata o clonata dalla versione 0.0.5 o precedente
indica che la sua password è impostata, anche quando nessuno la conosce. Il modulo non può
distinguerla da una password nota. Attivare **Cambia la password di admin** nelle Impostazioni
e salvarne una nuova.

È possibile ripristinare accanto all'origine in esecuzione, senza sostituirla. Entrambe hanno
lo stesso nome host, lo stesso tipo di accesso e lo stesso ID dispositivo. Due dispositivi con
un unico ID possono disturbare la sincronizzazione, e l'indirizzo web può aprire l'una o
l'altra. Scegliere quella da tenere e rimuovere l'altra.

Il ripristino funziona anche quando un'altra applicazione usa il nome host. L'indirizzo web può
allora aprire l'una o l'altra, quindi cambiare il nome host di una delle due.

Let's Encrypt funziona per nome host. Quando due rotte hanno lo stesso nome host, disattivare
Let's Encrypt su una lo disattiva su entrambe.

Un ripristino installa la versione che ha eseguito il backup. Un backup eseguito con la
versione 0.0.5 o precedente ha ancora i vecchi controlli. Senza sostituire l'origine, non può
essere ripristinato su un nodo in cui l'origine o un'altra applicazione usa il nome host. Con un
dominio utenti mancante, passa l'accesso all'account locale `admin`.

### Clonazione

Un clone è una copia della sua origine: stesso nome host, tipo di accesso, ID dispositivo e
file. Si avvia subito e l'origine continua a funzionare. Due dispositivi con un unico ID possono
disturbare la sincronizzazione, e l'indirizzo web può aprire l'uno o l'altro. Scegliere quello
da tenere e rimuovere l'altro.

Un dominio utenti mancante o un nome host usato da un'altra applicazione non bloccano la
clonazione. Gli effetti sono gli stessi di un [ripristino](#ripristino).

### Spostamento

Uno spostamento mantiene il nome host, il tipo di accesso, l'ID dispositivo e i file, poi
rimuove l'origine.

Un dominio utenti mancante o un nome host usato da un'altra applicazione non bloccano lo
spostamento. Gli effetti sono gli stessi di un [ripristino](#ripristino).

## Disinstallazione

```sh
remove-module --no-preserve syncthing1
```

Le porte di sincronizzazione vengono chiuse nel firewall. I file sul nodo vengono eliminati. Le
copie sugli altri dispositivi restano.

## Risoluzione dei problemi

Leggere i log dell'istanza:

```sh
api-server-logs logs -e module -n syncthing1
```

Controllare i servizi:

```sh
runagent -m syncthing1 systemctl --user status syncthing.service syncthing-app.service
```

Applicare di nuovo le impostazioni, per esempio dopo un'interruzione del dominio utenti:

```sh
runagent -m syncthing1 syncthing-apply-config
```

Leggere l'ID dispositivo e i contatori:

```sh
api-cli run module/syncthing1/get-sync-status
```

Casi comuni:

- Un utente del dominio non riesce ad accedere: controllare che l'utente sia nel gruppo
  consentito. In OpenLDAP, un membro di un gruppo annidato viene rifiutato.
- Le impostazioni mostrano l'accesso con il dominio ma funziona solo l'account `admin`: il
  salvataggio è fallito mentre il dominio non era raggiungibile, e sono rimaste le regole
  precedenti. Salvare di nuovo quando il dominio risponde.
- I dispositivi si collegano solo tramite un relay: inoltrare le porte di sincronizzazione sul
  router, oppure controllare il firewall del nodo con
  `firewall-cmd --info-service=syncthing1`.
- Una cartella è vuota dopo un aggiornamento: era fuori da `/var/syncthing/data`.
