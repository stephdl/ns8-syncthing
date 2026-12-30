# Guida utente

[English](../user-guide.md) · [Français](../fr/user-guide.md) · [Español](../es/user-guide.md) · **Italiano** · [Deutsch](../de/user-guide.md)

Questa guida è per chi sincronizza i propri file con il server Syncthing della propria azienda.

## Cosa fa Syncthing

Syncthing mantiene aggiornata la stessa cartella su diversi dispositivi: il portatile, il
computer fisso, il telefono e il server aziendale. Un file modificato su un dispositivo compare
sugli altri. Ogni dispositivo conserva una copia completa della cartella. Nulla passa da un
cloud.

```mermaid
flowchart LR
    L["Your laptop"] <--> S["Company server<br/>always on"]
    P["Your phone"] <--> S
    D["Your desktop"] <--> S
```

Il server è sempre acceso. I dispositivi si sincronizzano con esso anche quando non sono mai
accesi contemporaneamente. Il server offre inoltre una copia dei file di cui l'azienda esegue
il backup.

Usi comuni:

- mantenere identica la cartella di lavoro sul portatile e sul computer fisso
- inviare foto e documenti dal telefono al server
- tenere sul server una copia di una cartella di progetto, con backup ogni notte

Syncthing non è un sito di condivisione file. Non esiste un link da inviare a qualcuno esterno
all'azienda, né una pagina web per aprire i file: i file stanno in normali cartelle sui
dispositivi.

## Come lo gestisce l'azienda

L'amministratore ha scelto uno di due modi. Chiedergli quale vale nel proprio caso.

| | Server condiviso | Server personale |
| --- | --- | --- |
| Chi accede all'interfaccia web del server | Solo l'amministratore | L'utente, con il proprio account aziendale |
| Chi aggiunge dispositivi e cartelle | L'amministratore | L'utente |
| Cosa fare | Inviare il proprio ID dispositivo, accettare il server e la cartella | Tutto ciò che è in questa guida |

Su un server condiviso si vedono solo le cartelle condivise con i propri dispositivi. La
cartella di un'altra persona non arriva mai sui propri dispositivi.

## Installare Syncthing sul proprio dispositivo

Scaricare Syncthing da [syncthing.net](https://syncthing.net/downloads/):

- Windows: Syncthing Windows Setup
- macOS: l'applicazione Syncthing per macOS
- Linux: il pacchetto della propria distribuzione
- Android: l'applicazione Syncthing-Fork

Aprire l'interfaccia web di Syncthing sul dispositivo. Su un computer è
[http://127.0.0.1:8384](http://127.0.0.1:8384). La prima volta, un messaggio propone di
impostare un utente e una password: farlo, altrimenti chiunque usi il computer potrebbe
aprirla.

## Collegare il dispositivo al server

Ogni dispositivo ha un ID dispositivo, un codice lungo come `HRC44AS-3VUMEZL-...`. Due
dispositivi si collegano quando ciascuno conosce l'ID dell'altro. Si può iniziare da una parte
o dall'altra.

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

### 1. Copiare l'ID del proprio dispositivo

Sul dispositivo, aprire **Azioni**, poi **Mostra ID**. Fare clic su **Copia**.

![Mostra ID sul dispositivo](../images/client-show-id.webp)

Su un server condiviso, inviare questo ID all'amministratore. Sul proprio server, conservarlo
per il passo 3.

### 2. Aggiungere il server sul proprio dispositivo

Serve l'ID dispositivo del server. L'amministratore lo trova nella pagina Stato
dell'amministrazione NS8, oppure in **Azioni**, **Mostra ID** dell'interfaccia web del server.

Sul dispositivo, fare clic su **Aggiungi Dispositivo Remoto**. Incollare l'ID del server e
dargli un nome.

![Aggiungere il server sul dispositivo](../images/client-add-server.webp)

Aprire la scheda **Avanzate**. In **Indirizzi**, lasciare `dynamic`: il dispositivo trova il
server tramite i server di discovery pubblici.

Se l'amministratore ha disattivato il discovery, scrivere invece l'indirizzo del server, con la
porta di sincronizzazione fornita dall'amministratore, per esempio
`tcp://sync.example.org:20011`. Si può lasciare `dynamic` dopo di esso.

![Indirizzo del server sul dispositivo](../images/client-server-address.webp)

Fare clic su **Salva**.

### 3. Accettare il dispositivo sul server

Su un server condiviso, questo passo lo esegue l'amministratore.

Accedere all'interfaccia web del server. Dopo un minuto, un messaggio segnala che il
dispositivo vuole collegarsi. Fare clic su **Aggiungi Dispositivo**, poi su **Salva**.

![Il dispositivo chiede di collegarsi](../images/server-new-device.webp)

Se non compare alcun messaggio, aggiungere il dispositivo a mano: **Aggiungi Dispositivo
Remoto**, incollare l'ID del passo 1.

### 4. Condividere una cartella con il dispositivo

Su un server condiviso, questo passo lo esegue l'amministratore.

Nell'interfaccia web del server, fare clic su **Aggiungi Cartella**. Assegnarle un'etichetta.
Mantenere il percorso proposto dal server, sotto `/var/syncthing/data`: una cartella altrove va
persa quando il server si riavvia.

![Aggiungere una cartella sul server](../images/server-add-folder.webp)

Aprire la scheda **Condivisione** e spuntare il proprio dispositivo. Fare clic su **Salva**.

![Condividere la cartella con il dispositivo](../images/server-share-folder.webp)

### 5. Accettare la cartella sul proprio dispositivo

Sul dispositivo, un messaggio segnala che il server vuole condividere una cartella. Fare clic
su **Aggiungi**.

![Il server propone una cartella](../images/client-folder-offer.webp)

Scegliere dove salvare la cartella sul dispositivo, poi fare clic su **Salva**.

![Scegliere dove salvare la cartella](../images/client-accept-folder.webp)

La cartella e il server mostrano **Sincronizzato** al termine della prima sincronizzazione.

![La cartella è aggiornata sul dispositivo](../images/client-synced.webp)

Il server mostra lo stesso stato.

![La cartella è aggiornata sul server](../images/server-synced.webp)

### Aggiungere un altro dispositivo

Ripetere gli stessi passi per ogni dispositivo: telefono, computer fisso. Ogni dispositivo si
collega al server, non agli altri. Non è necessario che i dispositivi siano accesi
contemporaneamente.

## Quando il dispositivo non si collega

- Il dispositivo mostra **Disconnesso**: controllare l'ID del server, poi l'indirizzo nella
  scheda **Avanzate**. In una rete aziendale, le porte di sincronizzazione potrebbero essere
  bloccate: chiedere all'amministratore.
- Il server non vede mai il dispositivo: aggiungere prima il server sul proprio dispositivo,
  passo 2. Senza questo, il dispositivo non contatta mai il server.
- Una password corretta viene rifiutata sull'interfaccia web del server: non si fa parte del
  gruppo consentito. Chiedere all'amministratore.

## Da sapere

- Eliminare un file lo elimina su tutti i dispositivi. Per conservare le vecchie copie, aprire
  le impostazioni della cartella sul server, scheda **Controllo Versione File**, e scegliere
  **Controllo Versione con Cestino**.
- Se due persone modificano lo stesso file nello stesso momento, viene creata una copia
  denominata `sync-conflict`. Tenere quella giusta ed eliminare l'altra.
- I file da non sincronizzare mai, come i file temporanei, vanno nella scheda **Schemi
  Esclusione File** della cartella.
- La sessione nell'interfaccia web del server resta aperta finché la si usa. Termina dopo 7
  giorni senza utilizzo. Su un computer condiviso, disconnettersi.
