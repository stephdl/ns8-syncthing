# ns8-syncthing

[English](README.md) · [Français](README.fr.md) · [Español](README.es.md) · **Italiano** · [Deutsch](README.de.md)

[Syncthing](https://syncthing.net) per [NethServer 8](https://github.com/NethServer/ns8-core).
Syncthing mantiene sincronizzate le cartelle tra computer, telefoni e server, in modalità peer
to peer e cifrata. L'istanza NS8 è un dispositivo sempre acceso con cui gli altri si
sincronizzano.

Un'istanza è un dispositivo Syncthing. Chiunque acceda alla sua interfaccia web vede tutte le
sue cartelle e i suoi dispositivi, ma ogni dispositivo riceve solo le cartelle condivise con
esso. Si può gestire un'unica istanza condivisa amministrata dall'IT, oppure un'istanza per
persona o per gruppo di lavoro: vedere
[Due modi di gestirlo](docs/it/admin-guide.md#due-modi-di-gestirlo).

L'interfaccia web accetta l'accesso con un account locale `admin`, oppure con i membri di un
gruppo di un dominio utenti NS8, OpenLDAP o Active Directory.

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

## Documentazione

- [Guida per l'amministratore](docs/it/admin-guide.md): installazione, porte di sincronizzazione,
  modalità di accesso, rete, cartelle, backup, ripristino, clonazione, risoluzione dei problemi.
- [Guida utente](docs/it/user-guide.md): per chi sincronizza i propri file. Installare un client,
  collegarlo al server, condividere una cartella, con schermate.
- [Architettura](docs/it/architecture.md): porte, container, unità, volumi, flusso delle
  impostazioni, accesso LDAP, backup, azioni.

## Avvio rapido

```sh
add-module ghcr.io/stephdl/syncthing:latest 1
```

I file sincronizzati possono stare su un disco aggiuntivo del nodo, scelto al momento
dell'installazione: vedere la
[Guida per l'amministratore](docs/it/admin-guide.md#disco-aggiuntivo).

Il comando stampa il nome dell'istanza, per esempio `syncthing1`. Compilare la pagina
Impostazioni, oppure:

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

`admin_password` è obbligatoria alla prima configurazione in modalità locale. In seguito si può
omettere per mantenere quella attuale. Per l'accesso con il dominio, impostare
`"auth_mode": "ldap"`, un `user_domain` e un `allowed_group`, e omettere `admin_password`.

La pagina Impostazioni mostra le due porte di sincronizzazione. Inoltrarle sul router quando il
nodo si trova dietro un router.

## Limiti noti

- Syncthing non ha account utente. Chiunque acceda a un'istanza ne gestisce tutte le cartelle.
  Riservare l'accesso all'IT su un'istanza condivisa, oppure usare un'istanza per persona o per
  gruppo di lavoro.
- Le cartelle devono restare sotto `/var/syncthing/data`. I file altrove vengono persi al
  riavvio successivo.
- In OpenLDAP possono accedere solo i membri diretti del gruppo consentito. Active Directory
  accetta i gruppi annidati.
- Una sessione web scade dopo 7 giorni senza utilizzo. Ogni richiesta la rinnova, quindi una
  sessione in uso sopravvive alla rimozione dell'utente dal gruppo. Un riavvio non la termina.
- Il ripristino, la clonazione e lo spostamento disattivano Let's Encrypt. Riattivarlo nelle
  Impostazioni.
- Il ripristino, la clonazione e lo spostamento mantengono l'accesso con il dominio, anche
  quando il dominio utenti non esiste. Nessuno può accedere finché il dominio non torna, o
  finché non si sceglie l'accesso locale nelle Impostazioni.
- Un clone, o un ripristino accanto alla sua origine in esecuzione, produce due istanze con un
  unico ID dispositivo, il che può disturbare la sincronizzazione, e un unico indirizzo web,
  che può aprire l'una o l'altra. Tenerne una e rimuovere l'altra.

## Test

I test Robot Framework in [tests/](tests/) coprono l'installazione, l'aggiornamento, gli accessi
locale e LDAP, la sincronizzazione, il backup, il ripristino, la clonazione e lo spostamento.

Il workflow [Test module](.github/workflows/test-module.yml) li esegue su un nodo QEMU dopo ogni
pubblicazione delle immagini.

I test unitari in [tests/unit/](tests/unit/) coprono il filtro dei gruppi LDAP, l'accesso di una
copia, gli eventi del dominio, i controlli delle impostazioni, l'elenco delle esclusioni del
backup, le regole delle password, le regole della pagina Impostazioni e del blocco del suo nome
host, le chiavi di traduzione, e lo stato dei servizi e gli avvisi della pagina Stato. Si
eseguono con `tests/unit/run.sh`: serve solo podman. `tests/unit/run.sh ui` esegue solo i test
del codice del browser. Il workflow [Publish images](.github/workflows/publish-images.yml) li
esegue prima della build dell'immagine.

## Traduzioni

L'interfaccia è tradotta in inglese, francese, italiano, tedesco, spagnolo, portoghese,
portoghese brasiliano e basco, in `ui/public/i18n/<lang>/translation.json`. Questo README e le
pagine di `docs/` sono tradotti in francese, spagnolo, italiano e tedesco, in
`README.<lang>.md` e `docs/<lang>/`.
