# Architecture

[English](../architecture.md) · **Français** · [Español](../es/architecture.md) · [Italiano](../it/architecture.md) · [Deutsch](../de/architecture.md)

Cette page s'adresse aux développeurs et aux administrateurs qui déboguent le module.

## Réseau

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

Le module est rootless et demande au nœud deux ports TCP et un port UDP.

| Variable | Publié sous | Dans le pod | Usage |
| --- | --- | --- | --- |
| `TCP_PORT` | `127.0.0.1:TCP_PORT` | `8384` | Interface web et API REST |
| seconde valeur de `TCP_PORTS` | toutes les adresses, même numéro | même numéro | Synchronisation via TCP |
| `UDP_PORT` | toutes les adresses, même numéro | même numéro | Synchronisation via QUIC |

Syncthing écoute sur les mêmes numéros de port dans le pod qu'à l'extérieur. Les adresses qu'il
annonce à la découverte correspondent ainsi aux ports que le nœud ouvre. `create-module` ouvre
les deux ports de synchronisation avec `agent.add_public_service`, `destroy-module` les ferme.

Le pod utilise `slirp4netns` avec `allow_host_loopback` : depuis l'intérieur du pod, `10.0.2.2`
est la boucle locale du nœud, où ldapproxy écoute. Le pod associe `accountprovider` à
`10.0.2.2`. Son nom d'hôte est le nom d'hôte de Syncthing.

L'interface graphique écoute sur `0.0.0.0:8384` dans le pod. Syncthing ne vérifie l'en-tête
`Host` que lorsque l'interface écoute sur une adresse de bouclage, Traefik peut donc transmettre
le nom d'hôte public tel quel.

## Composants

| Conteneur | Image | Rôle |
| --- | --- | --- |
| `syncthing-app` | `docker.io/syncthing/syncthing` | Syncthing, exécuté en root dans le conteneur rootless. Les fichiers appartiennent ainsi à l'utilisateur du module sur le nœud |

Le conteneur s'exécute avec `--image-volume=ignore`. L'image déclare `/var/syncthing` comme
volume : sans cette option, chaque démarrage ajoute un volume anonyme, et `clone-module` échoue à
le transférer. `update-module.d/20restart` supprime les volumes anonymes laissés par les
anciennes versions.

### Unités systemd

| Unité | Rôle |
| --- | --- |
| `syncthing.service` | Le pod. Requiert `syncthing-app.service`. |
| `syncthing-app.service` | Syncthing, avec `STNOUPGRADE=1` et la clé d'API tirée de `state/secrets/syncthing.env`. |

### Volumes

| Volume | Chemin dans le conteneur | Contenu | Sauvegarde |
| --- | --- | --- | --- |
| `syncthing-config` | `/var/syncthing/config` | Clés de l'appareil, `config.xml`, base de données d'index `index-v2`, qui contient aussi les sessions web | Oui, sauf `index-v2` et le fichier de verrou |
| `syncthing-data` | `/var/syncthing/data` | Dossiers synchronisés. Peut être placé sur un disque supplémentaire. | Quand `backup_data` est activé |

## Parcours des paramètres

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

`bin/syncthing-apply-config` est idempotent. Il s'exécute depuis `configure-module`, depuis
`update-module.d/10apply_config` et depuis les [événements de domaine](#événements-de-domaine). Il
s'adresse à l'API REST depuis le nœud, avec la clé d'API, sur `127.0.0.1:TCP_PORT`.
`configure-module`, la mise à jour et les événements l'exécutent sous un verrou,
`state/apply-config.lock`, deux exécutions ne se mélangent donc jamais.

Ordre et règles :

1. Options : adresses d'écoute (plus `dynamic+https://relays.syncthing.net/endpoint` quand les
   relais sont activés), découverte globale, relais, découverte locale et UPnP désactivés,
   rapports d'utilisation et de plantage désactivés, mise à niveau automatique désactivée,
   chemin par défaut des dossiers `/var/syncthing/data`. Avec `STNOUPGRADE=1` dans l'unité,
   Syncthing ne change de version qu'avec une mise à jour du module. Un nom d'appareil qui est
   encore l'identifiant du conteneur reçoit le nom d'hôte, les autres appareils voient ainsi un
   nom lisible.
2. Mot de passe admin : appliqué depuis `state/secrets/admin_password`, puis le fichier est
   supprimé, même quand Syncthing le refuse. `ADMIN_PASSWORD_SET` n'est défini qu'après un
   succès. En mode local sans mot de passe connu, le script ferme la connexion : il définit un
   nouveau mot de passe aléatoire sur `admin` et le mode `static` en un seul appel. Il
   n'enregistre jamais ce mot de passe, et `ADMIN_PASSWORD_SET` ne change pas.
3. Mode de connexion : le groupe est résolu avant toute modification. Si l'annuaire ne répond
   pas, ou si `AUTH_MODE=ldap` n'a ni domaine ni groupe, les règles de connexion précédentes
   restent et le script se termine avec le code 1. Depuis `configure-module`, cela fait échouer
   la tâche, après l'enregistrement de l'environnement.

Une copie et un événement de domaine exécutent le script avec `--no-check`. L'annuaire n'est
alors jamais une cause d'échec :

| Appelant | Domaine absent | Annuaire hors service ou groupe absent |
| --- | --- | --- |
| Paramètres, mise à jour du module, à la main | Règles de connexion inchangées, code 1 | Règles de connexion inchangées, code 1 |
| Restauration, clonage, déplacement | Connexion fermée, code 0 | Paramètres LDAP écrits, code 0 |
| Événement de domaine | Script non exécuté, règles de connexion inchangées | Paramètres LDAP écrits, code 0 |

Pour fermer la connexion, le script définit l'adresse LDAP à `127.0.0.1:1`, où rien n'écoute dans
le pod, et le mode `ldap`. Syncthing refuse une connexion quand il ne peut pas joindre l'annuaire. Le mot de
passe `admin` et le filtre LDAP ne changent pas.

Avec `--no-check`, OpenLDAP ne demande aucune recherche : les paramètres n'ont besoin que du nom
du groupe. Active Directory a besoin du DN du groupe. Le script essaie pendant environ 30
secondes. Si l'annuaire ne répond toujours pas, un filtre en service pour le même DN de base
reste en l'état. Quand la connexion est fermée, ou quand l'annuaire ne contient pas le groupe, le
script conserve le DN du filtre actuel si son `CN` est le nom du groupe. Sinon, il utilise
`CN=<group>,CN=Users,<base>`.

Syncthing ne lit sa section LDAP qu'au démarrage du serveur de l'interface graphique. Une
modification de cette seule section ne le redémarre pas, le script appelle donc
`POST /rest/system/restart`, une fois, puis attend le contrôle de santé.

## Connexion

Syncthing a un seul mode de connexion à la fois : `static` (le compte `admin`, hachage bcrypt
dans `config.xml`) ou `ldap`. En mode `ldap`, Syncthing s'authentifie auprès de l'annuaire avec
le compte de l'utilisateur, puis lance une recherche avec les identifiants de l'utilisateur. La
connexion n'est acceptée que si la recherche renvoie exactement une entrée.

| Schéma | `bindDN` | `searchBaseDN` | `searchFilter` |
| --- | --- | --- | --- |
| OpenLDAP (`rfc2307`) | `uid=%s,ou=People,<base>` | l'entrée de groupe `cn=<group>,ou=Groups,<base>` | `(&(objectClass=posixGroup)(memberUid=%s))` |
| Active Directory | `%s@<realm>` | `<base>` | `(&(objectClass=user)(sAMAccountName=%s)(memberOf:1.2.840.113556.1.4.1941:=<group DN>))` |

L'OpenLDAP de NS8 n'a pas de `memberOf` : la recherche lit l'entrée du groupe elle-même. Le
filtre AD utilise la règle de correspondance pour les groupes imbriqués. L'adresse LDAP est
`accountprovider:<ldapproxy port>`, en LDAP non chiffré : ldapproxy s'exécute sur le nœud.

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

| Fichier | Contenu | Sauvegarde |
| --- | --- | --- |
| `state/secrets/syncthing.env` | `STGUIAPIKEY`, la clé de l'API REST | Oui |
| `state/secrets/admin_password` | Mot de passe admin en attente, saisi par l'administrateur, jamais un mot de passe aléatoire. Supprimé une fois appliqué. | Non |

`create-module` exécute `syncthing generate` avec un mot de passe admin aléatoire avant le
premier démarrage, l'interface graphique ne fonctionne donc jamais sans authentification.

## Sauvegarde et restauration

`etc/state-include.conf` liste le fichier des secrets et les deux volumes.
`bin/module-dump-state` s'exécute avant chaque sauvegarde et réécrit `etc/state-exclude.conf` :

- toujours `volumes/syncthing-config/index-v2` et `volumes/syncthing-config/syncthing.lock`
- `volumes/syncthing-data/*` quand `BACKUP_DATA` vaut `False`

`update-module` ramène le fichier d'exclusion livré, c'est pourquoi l'étape de préparation de la
sauvegarde l'écrit à nouveau à chaque fois.

`restore-module/06copyenv` copie les paramètres. `50configure` appelle `configure-module` avec
`lets_encrypt` désactivé et `copy` activé. `sm.copy_settings` construit cette entrée pour une
restauration, un clonage et un déplacement.

Avec `copy`, `configure-module` conserve les paramètres de la source et ne vérifie rien : ni le
nom d'hôte, ni le domaine utilisateur, ni le groupe, ni le mot de passe admin. Un échec de la
liaison au domaine utilisateur n'est pas une erreur, et `syncthing-apply-config` s'exécute avec
`--no-check`. La page Paramètres n'envoie jamais `copy`, un enregistrement passe donc toutes les
vérifications.

- Domaine utilisateur absent : `AUTH_MODE`, `USER_DOMAIN` et `ALLOWED_GROUP` restent, et la
  connexion est fermée jusqu'à ce qu'un [événement de domaine](#événements-de-domaine) l'ouvre.
- Connexion locale sans mot de passe admin connu : la connexion est fermée. `get-configuration`
  renvoie `admin_password_set: false`, la page Paramètres demande donc un mot de passe.
- Nom d'hôte utilisé par une autre route : la copie reçoit sa propre route avec le même nom
  d'hôte. Traefik peut répondre avec l'une ou l'autre. Désactiver Let's Encrypt sur l'une le
  désactive sur les deux.

Une copie et sa source partagent un même ID d'appareil, ce qui peut perturber la
synchronisation. Chacune a ses propres ports de synchronisation.

## Clonage

```mermaid
flowchart TD
    C["clone-module"] --> CF["50configure calls configure-module"]
    CF --> F["core 90finalize enables the units of the source"]
    F --> R{"replace?"}
    R -- "yes (move)" --> D["the core removes the source"]
    R -- "no" --> K["the source keeps running"]
```

`50configure` envoie la même entrée qu'une restauration, avec `copy` activé. Un clone et sa
source sont deux copies d'un même appareil : voir
[Sauvegarde et restauration](#sauvegarde-et-restauration) pour les effets.

Un clonage et un déplacement copient aussi un fichier `state/secrets/admin_password` en
attente : il est appliqué, et `ADMIN_PASSWORD_SET` devient `True`.

Une session web ouverte sur la source reste valide sur un clone ou une instance déplacée, mais
pas après une restauration : le cœur copie tout le volume de configuration, sessions comprises,
alors qu'une sauvegarde laisse `index-v2` de côté.

## Actions

| Action | Rôle |
| --- | --- |
| `create-module` | Crée la clé d'API, génère les clés de l'appareil et un mot de passe admin aléatoire, ouvre les ports de synchronisation. |
| `configure-module` | Valide, crée la route, enregistre l'environnement, lie le domaine utilisateur, démarre les services, exécute le script d'application. |
| `get-configuration` | Renvoie les paramètres, les ports de synchronisation, l'état de la route et les domaines utilisateur. |
| `get-sync-status` | Renvoie l'ID d'appareil, la version de Syncthing, les nombres de dossiers et d'appareils, et la santé de la synchronisation. |
| `restore-module` | Restaure les paramètres, puis configure. |
| `clone-module` | Copie la source, puis configure. |
| `destroy-module` | Ferme les ports de synchronisation et libère le domaine utilisateur. |

Traefik peut refuser la route, par exemple quand un certificat ne peut pas être obtenu. La route
est créée en premier, un enregistrement refusé laisse donc en place l'ancien nom d'hôte et
l'ancien mode de connexion.

Lors d'une mise à jour, `update-module.d/10apply_config` exécute le script d'application pendant
que Syncthing fonctionne encore. Un échec à cette étape est journalisé, sans être bloquant.
Ensuite, `20restart` redémarre les services en cours d'exécution et supprime les anciens volumes
anonymes. Une instance arrêtée reste arrêtée et reçoit les paramètres à l'enregistrement
suivant.

### Événements de domaine

Un même gestionnaire traite `user-domain-changed` et `service-ldap-changed`. Le second est
nécessaire pour un domaine interne supprimé puis recréé : ldapproxy conserve le port du domaine
supprimé, il n'envoie donc pas `user-domain-changed`.

Le gestionnaire n'agit que lorsque l'instance utilise le domaine de l'événement et que ce domaine
existe :

1. Il lie à nouveau l'instance au domaine quand `cluster/module_domains` n'a pas ce lien, même
   quand l'instance est arrêtée.
2. Il exécute le script d'application avec `--no-check` quand l'instance fonctionne.

Un domaine supprimé ne change rien : les règles de connexion restent, et les connexions échouent.
Aucun événement ne signale la création d'un groupe, le gestionnaire ne vérifie donc pas le
groupe.

### Santé de la synchronisation

`get-sync-status` ajoute les champs suivants, calculés par `pypkg/syncthing_health.py`. Un champ
vaut `null` quand il est inconnu, jamais `0` par erreur. Quand Syncthing est arrêté, `running`
vaut `false` et tous valent `null`. Une source en échec ne met à `null` que ses propres champs.
L'action ne renvoie et ne journalise pour eux aucun nom de dossier ou d'appareil, chemin,
adresse ou texte d'erreur.

| Champ | Source | Signification |
| --- | --- | --- |
| `folder_states` | `/rest/db/status` de chaque dossier | Dossiers `up_to_date`, `incomplete`, `error` et `paused`. La somme est `folders`. |
| `data` | mêmes appels | `files` et `bytes` locaux, additionnés. Un dossier en pause n'est pas compté. |
| `folders_outside_data` | `/rest/config` | Dossiers dont le chemin n'est pas sous `/var/syncthing/data`. |
| `disk` | `df` dans le conteneur | `free` et `size` du volume de données, en octets. |
| `devices_never_connected` | `/rest/stats/device` | Autres appareils jamais vus. Les appareils en pause ne sont pas comptés. |
| `last_device_seen` | `/rest/stats/device` | Date UTC de l'appareil vu le plus récemment, `""` quand aucun n'a jamais été vu. |
| `pending_devices` | `/rest/cluster/pending/devices` | Appareils inconnus qui demandent à se connecter. |
| `pending_folders` | `/rest/cluster/pending/folders` | Dossiers proposés, chacun compté une fois. |
| `listening` | `/rest/system/status` | Un écouteur TCP ou QUIC est sans erreur. Un relais ne compte pas. |

Un dossier est dans un seul état, dans cet ordre : en pause, en erreur, incomplet, à jour. Les
appels sur les dossiers s'arrêtent après 10 secondes au total : `folder_states` et `data` valent
alors `null`.

## Versions

L'image est épinglée dans [build-images.sh](../../build-images.sh) et mise à jour par Renovate :

- Syncthing `2.2.0`

Une version majeure de Syncthing demande une fusion manuelle : voir
[renovate.json](../../renovate.json).
