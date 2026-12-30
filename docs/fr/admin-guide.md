# Guide de l'administrateur

[English](../admin-guide.md) · **Français** · [Español](../es/admin-guide.md) · [Italiano](../it/admin-guide.md) · [Deutsch](../de/admin-guide.md)

Ce guide s'adresse à l'administrateur NS8 qui installe et exploite Syncthing.

## Ce que vous pouvez faire avec

L'instance est un appareil Syncthing toujours allumé dans votre salle serveur. Les utilisateurs
synchronisent leurs dossiers entre leur portable, leur ordinateur de bureau et leur téléphone en
passant par lui, et la sauvegarde du cluster en garde une copie.

- Garder des dossiers de travail identiques sur plusieurs appareils d'une personne.
- Rassembler sur le serveur les fichiers des téléphones et des portables, sauvegardés chaque
  nuit.
- Partager un dossier d'équipe : chaque appareil de l'équipe reçoit les mêmes fichiers.

Syncthing n'a ni page web pour ouvrir les fichiers ni lien de partage public. Les fichiers se
trouvent dans des dossiers ordinaires sur chaque appareil. Pour cela, utilisez Nextcloud ou un
module similaire.

## Ce qu'est une instance

Une instance est un appareil Syncthing, avec un ID d'appareil. Syncthing n'a pas de comptes
utilisateur : l'authentification protège seulement son interface web. Toute personne qui se
connecte voit et gère tous ses dossiers et tous ses appareils.

L'accès aux fichiers se fait par appareil, pas par identifiant. Un appareil ne reçoit que les
dossiers partagés avec lui. Un dossier partagé avec les appareils d'Alice n'arrive jamais sur les
appareils de Bob, même sur la même instance.

## Deux façons de l'exploiter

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

| | Instance partagée, gérée par le service informatique | Une instance par personne ou par équipe |
| --- | --- | --- |
| Qui se connecte à l'interface web | Seulement le service informatique | Chaque personne ou équipe |
| Qui ajoute les appareils et les dossiers | Le service informatique, sur demande | Les utilisateurs eux-mêmes |
| Instances, ports, noms d'hôte | Un de chaque | Un jeu par personne ou par équipe |
| Dossiers qu'un administrateur peut voir | Tous | Seulement ceux de sa propre instance |
| Adapté à | La plupart des entreprises, de quelques personnes à quelques centaines | Des équipes autonomes, des dossiers sensibles que le service informatique ne doit pas gérer |

### Instance partagée, gérée par le service informatique

Installez une seule instance. Réglez la connexion sur le compte `admin` local, ou sur un petit
groupe informatique du domaine utilisateur. Les utilisateurs n'ouvrent jamais l'interface web du
serveur.

Pour chaque personne :

1. La personne installe Syncthing sur ses appareils et vous envoie chaque ID d'appareil. Le
   [Guide de l'utilisateur](user-guide.md#relier-votre-appareil-au-serveur) montre où le
   trouver.
2. Envoyez-lui l'ID d'appareil du serveur, et son adresse quand la découverte globale est
   désactivée. Les deux sont sur la page État, sous **Connecter un appareil**.
3. Dans l'interface web du serveur, ajoutez chaque appareil avec **Ajouter un appareil...**.
   Nommez-le d'après la personne et l'appareil, par exemple `Alice laptop`.
4. Créez un dossier pour la personne, sous `/var/syncthing/data`, et partagez-le uniquement avec
   ses appareils.
5. La personne accepte le serveur et le dossier sur chaque appareil.

Pour un dossier d'équipe, créez un seul dossier et partagez-le avec les appareils de tous les
membres.

Quand une personne s'en va, retirez ses appareils dans l'interface web du serveur. Ses copies
cessent aussitôt de se synchroniser. Les fichiers restent sur le serveur et dans la sauvegarde.

Utilisez **Groupe d'appareils** et **Groupe de partages** dans l'interface web de Syncthing pour
classer les appareils et les dossiers par personne ou par équipe.

### Une instance par personne ou par équipe

Installez une instance pour chaque personne ou équipe qui gère ses propres dossiers. Réglez la
connexion avec le domaine sur un groupe qui ne contient que cette personne ou cette équipe.
Chaque instance a son propre nom d'hôte, ses propres ports de synchronisation et sa propre
sauvegarde.

Les utilisateurs suivent tout le [Guide de l'utilisateur](user-guide.md) sur leur propre
instance.

Chaque instance exécute son propre Syncthing et demande trois ports au nœud. Au-delà de quelques
dizaines d'instances sur un nœud, l'instance partagée est plus facile à exploiter.

## Installation

```sh
add-module ghcr.io/stephdl/syncthing:latest 1
```

La commande affiche le nom de l'instance, par exemple `syncthing1`. À l'installation, le module :

- crée les clés de l'appareil, l'ID d'appareil existe donc dès le départ
- définit un mot de passe aléatoire sur le compte `admin` : personne ne peut se connecter tant
  que vous n'en avez pas choisi un
- demande trois ports au nœud et en ouvre deux dans le pare-feu

| Port | Protocole | Usage | Ouvert dans le pare-feu |
| --- | --- | --- | --- |
| premier port TCP | TCP | Interface web, pour Traefik | Non, `127.0.0.1` seulement |
| second port TCP | TCP | Connexions de synchronisation | Oui |
| port UDP | UDP | Connexions de synchronisation via QUIC | Oui |

La page Paramètres et la page État indiquent les deux ports de synchronisation.

### Disque supplémentaire

Les fichiers synchronisés peuvent être placés sur un disque supplémentaire du nœud. Quand le
nœud en a un, la fenêtre d'installation vous permet de choisir un disque pour le volume
`syncthing-data`.

En ligne de commande, indiquez le point de montage du disque :

```sh
api-cli run cluster/add-module --data '{"image":"ghcr.io/stephdl/syncthing:latest","node":1,"volumes":{"syncthing-data":"/srv/pool0"}}'
```

Le choix se fait à la création de l'instance. Pour passer une instance sur un autre disque,
déplacez-la dans le Software center (centre des logiciels) et choisissez le disque.

## Avant la première configuration

Syncthing a besoin d'un nom d'hôte pour son interface web, par exemple `sync.example.org`. Créez
l'enregistrement DNS avant d'enregistrer avec Let's Encrypt. Une demande en échec est mise en
cache comme `NXDOMAIN` par les résolveurs publics pendant 30 minutes au maximum.

Sans Let's Encrypt, Traefik présente un certificat autosigné et le navigateur affiche un
avertissement. HTTP est toujours redirigé vers HTTPS : la connexion envoie un mot de passe.

Les appareils peuvent aussi utiliser le nom d'hôte, dans l'adresse affichée sur la page État. Il
doit se résoudre vers ce nœud.

## Paramètres

La page a quatre sections. **Enregistrer** reste en bas de la fenêtre. Un champ refusé affiche
son erreur en dessous, et le premier reçoit le focus.

| Section | Champ | Signification |
| --- | --- | --- |
| Accès web | Nom d'hôte de Syncthing | Nom d'hôte de l'interface web, utilisé aussi dans l'adresse donnée aux appareils. Il doit contenir un point et ne doit pas être utilisé par une autre route. Le modifier redémarre l'instance. Voir [Changer le nom d'hôte](#changer-le-nom-dhôte). |
| Accès web | Let's Encrypt | Demander un certificat pour le nom d'hôte. |
| Connexion à l'interface web | Mode de connexion | **Compte admin local** ou **Membres d'un groupe d'un domaine utilisateur**. |
| Connexion à l'interface web | Mot de passe du compte admin | Mot de passe du compte `admin`. Obligatoire au premier enregistrement en mode local, laissez ensuite l'interrupteur désactivé pour le conserver. De 8 caractères à 72 octets, avec des minuscules, des majuscules, un chiffre et un symbole. |
| Connexion à l'interface web | Domaine utilisateur, Groupe autorisé | Pour la connexion avec le domaine : seuls les membres de ce groupe peuvent se connecter. |
| Réseau | Découverte globale | Annonce l'appareil aux serveurs de découverte publics de Syncthing. Activé par défaut. |
| Réseau | Relais | Passe par les relais publics de Syncthing quand une connexion directe échoue. Activé par défaut. |
| Fichiers et sauvegarde | Inclure les fichiers synchronisés dans la sauvegarde | Activé par défaut. Voir [Sauvegarde](#sauvegarde-restauration-clonage-et-déplacement). |

### Changer le nom d'hôte

Le nom d'hôte est verrouillé dès qu'un appareil connaît le serveur. Un appareil en pause ou
déconnecté compte. Il est aussi verrouillé tant que Syncthing est arrêté ou ne répond pas, car
les appareils sont inconnus.

Cliquez sur **Changer le nom d'hôte** pour déverrouiller le champ. Rien ne change avant
**Enregistrer**. Pour verrouiller à nouveau le champ, rechargez la page.

Chaque appareil qui utilise l'ancienne adresse a besoin de la nouvelle.

### Connexion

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

Un seul mode fonctionne à la fois. En mode domaine, le compte `admin` ne peut pas se connecter,
mais son mot de passe est conservé. Revenez au mode local à tout moment, même quand le domaine
utilisateur est hors service.

Le groupe est obligatoire en mode domaine. Chaque membre obtient le contrôle total de
l'instance, choisissez donc un petit groupe. Sur Active Directory, les groupes imbriqués sont pris
en compte. Sur OpenLDAP, seuls les membres directs le sont.

Un changement de groupe s'applique à la connexion suivante : Syncthing interroge l'annuaire à
chaque fois. Une session ouverte reste valide tant qu'elle est utilisée, et expire après 7 jours
sans requête. Syncthing conserve les sessions dans sa base de données, un redémarrage ne les
termine donc pas. La page Paramètres vous le rappelle après un changement de mode de connexion,
de domaine utilisateur, de groupe ou de mot de passe admin.

Si le domaine utilisateur n'existe pas ou si le groupe n'y figure pas, l'enregistrement est
refusé. Si ldapproxy ou l'annuaire ne répond pas, les paramètres sont enregistrés mais la tâche
échoue : Syncthing conserve ses règles de connexion précédentes. Exécutez
`runagent -m syncthing1 syncthing-apply-config` une fois que l'annuaire répond. L'interface web
ne s'ouvre jamais sans authentification.

### Réseau

Les autres appareils se connectent au nœud sur les deux ports de synchronisation. Le module ne
les ouvre pas sur votre routeur : UPnP est désactivé. Quand le nœud est derrière un routeur,
redirigez les deux ports vers lui, avec les mêmes numéros.

Sans redirection de port, les appareils se connectent quand même grâce à :

- la découverte globale, qui leur indique l'adresse publique du nœud
- les relais, qui transportent le trafic quand aucune connexion directe ne fonctionne. Les
  données restent chiffrées de bout en bout, mais les relais sont plus lents.

Ne désactivez les deux que si chaque appareil atteint le nœud directement, par exemple sur un
LAN ou un VPN. Ajoutez alors l'adresse à la main sur chaque appareil. La page Paramètres
l'affiche quand les deux sont désactivés, tout comme la page État sous
**Connecter un appareil**.

La découverte locale est toujours désactivée. Son port de diffusion est fixe, il entrerait en
conflit entre les instances, et elle ne sort pas du réseau du conteneur.

## État

Après la première configuration, la page État comporte deux sections sur la synchronisation.

**Synchronisation** affiche les avertissements, puis les dossiers, les appareils connectés et la
taille des fichiers synchronisés. Elle n'affiche ni nom de dossier ni nom d'appareil. Un « - »
signifie que la valeur est inconnue, par exemple quand Syncthing est arrêté.

**Connecter un appareil** affiche l'ID d'appareil et l'adresse du serveur, les ports de
synchronisation et un lien vers le [Guide de l'utilisateur](user-guide.md).

| Avertissement | Que faire |
| --- | --- |
| Syncthing ne répond pas | Consultez les journaux. Aucun autre avertissement ne s'affiche pendant ce temps. |
| Les ports de synchronisation ne sont pas ouverts | Consultez les journaux. |
| Des dossiers ne se synchronisent pas | Ouvrez Syncthing pour voir pourquoi. |
| Des fichiers seront perdus | Déplacez le dossier sous `/var/syncthing/data` avant le prochain redémarrage. |
| Le disque est presque plein | Il reste moins de 10% d'espace libre. Libérez de l'espace ou utilisez un disque plus grand. |
| Aucun appareil ne s'est connecté depuis plus de 7 jours | Vérifiez le pare-feu et le routeur. |
| Le domaine utilisateur n'existe plus | Choisissez un autre mode de connexion dans les Paramètres. |
| Personne ne peut se connecter à Syncthing | Définissez un mot de passe pour le compte admin dans les Paramètres. |
| Cette instance n'a pas d'adresse web | Enregistrez à nouveau les paramètres. |

Un avis s'affiche aussi quand un appareil ou un dossier attend une approbation.
N'acceptez que les appareils que vous connaissez. Un appareil hors ligne est normal et ne
provoque aucun avertissement.

## Dossiers

Créez les dossiers dans l'interface web de Syncthing. Le chemin par défaut est
`/var/syncthing/data/<folder>`. Gardez tous les dossiers sous `/var/syncthing/data`.

Le conteneur est recréé à chaque démarrage. Les fichiers placés sous un autre chemin sont perdus
au redémarrage ou à la mise à jour suivante, et ils ne sont pas dans la sauvegarde.

## Sauvegarde, restauration, clonage et déplacement

La sauvegarde contient toujours :

- les clés de l'appareil, une restauration conserve donc l'ID d'appareil
- la configuration : dossiers, appareils connus, réglages de connexion
- la clé d'API qu'utilise le module

Les fichiers synchronisés sont dans la sauvegarde quand
**Inclure les fichiers synchronisés dans la sauvegarde** est activé. Désactivez cette option
quand les autres appareils gardent des copies complètes et que l'espace de sauvegarde compte.

La base de données d'index n'est jamais dans la sauvegarde. Syncthing la reconstruit par une
analyse après une restauration. Elle contient aussi les sessions web, tout le monde doit donc se
reconnecter après une restauration. Après un déplacement ou un clonage, une session déjà ouverte
reste valide sur la copie, même quand la connexion a changé. Elle expire 7 jours après sa
dernière utilisation.

| Opération | ID d'appareil | Route web | État ensuite |
| --- | --- | --- | --- |
| Restauration | Conservé | Même nom d'hôte | Démarrée. Let's Encrypt désactivé : réactivez-le dans les Paramètres. La source continue de fonctionner, sauf si vous la remplacez. |
| Déplacement (clonage avec remplacement) | Conservé | Même nom d'hôte | Démarrée. Let's Encrypt désactivé. La source est supprimée. |
| Clonage | Identique à la source | Même nom d'hôte | Démarrée. Let's Encrypt désactivé. La source continue de fonctionner. |

### Restauration

Avec les fichiers dans la sauvegarde, les dossiers reviennent pleins. Sans eux, les dossiers
reviennent vides et se remplissent à nouveau depuis les autres appareils. Les fichiers qui
n'existaient que sur ce nœud sont perdus.

La copie conserve le mode de connexion de sa source, même quand le domaine utilisateur n'existe
pas sur le cluster. Syncthing fonctionne et synchronise, mais personne ne peut se connecter à
l'interface web, pas même `admin`. La connexion s'ouvre d'elle-même quand le domaine revient.
Pour vous connecter avant cela, passez au compte `admin` local dans les Paramètres.

Sur Active Directory, la connexion peut rester fermée quand le groupe autorisé est créé après le
domaine, hors de `CN=Users`. Enregistrez à nouveau les paramètres pour l'ouvrir.

Une connexion locale sans mot de passe admin connu reste fermée : choisissez un mot de passe
dans les Paramètres. Une instance restaurée, déplacée ou clonée par la version 0.0.5 ou une
version antérieure indique que son mot de passe est défini, même quand personne ne le connaît.
Le module ne peut pas le distinguer d'un mot de passe connu. Activez
**Changer le mot de passe admin** dans les Paramètres et enregistrez-en un nouveau.

Vous pouvez restaurer à côté de la source en fonctionnement, sans la remplacer. Les deux ont le
même nom d'hôte, le même mode de connexion et le même ID d'appareil. Deux appareils avec un même
ID peuvent perturber la synchronisation, et l'adresse web peut ouvrir l'un ou l'autre.
Choisissez celui à garder et supprimez l'autre.

La restauration fonctionne aussi quand une autre application utilise le nom d'hôte. L'adresse
web peut alors ouvrir l'une ou l'autre, changez donc le nom d'hôte de l'une d'elles.

Let's Encrypt fonctionne par nom d'hôte. Quand deux routes ont le même nom d'hôte, désactiver
Let's Encrypt sur l'une le désactive sur les deux.

Une restauration installe la version qui a fait la sauvegarde. Une sauvegarde faite avec la
version 0.0.5 ou une version antérieure garde les anciennes vérifications. Sans remplacement de
la source, elle ne peut pas être restaurée sur un nœud où la source ou une autre application
utilise le nom d'hôte. Avec un domaine utilisateur absent, elle bascule la connexion sur le
compte `admin` local.

### Clonage

Un clone est une copie de sa source, avec le même nom d'hôte, le même mode de connexion, le même
ID d'appareil et les mêmes fichiers. Il démarre aussitôt, et la source continue de fonctionner. Deux appareils avec un même
ID peuvent perturber la synchronisation, et l'adresse web peut ouvrir l'un ou l'autre.
Choisissez celui à garder et supprimez l'autre.

Un domaine utilisateur absent ou un nom d'hôte utilisé par une autre application n'arrête pas le
clonage. Les effets sont les mêmes que pour une [restauration](#restauration).

### Déplacement

Un déplacement conserve le nom d'hôte, le mode de connexion, l'ID d'appareil et les fichiers,
puis supprime la source.

Un domaine utilisateur absent ou un nom d'hôte utilisé par une autre application n'arrête pas le
déplacement. Les effets sont les mêmes que pour une [restauration](#restauration).

## Désinstallation

```sh
remove-module --no-preserve syncthing1
```

Les ports de synchronisation sont fermés dans le pare-feu. Les fichiers du nœud sont supprimés.
Les copies sur les autres appareils restent.

## Dépannage

Lisez les journaux de l'instance :

```sh
api-server-logs logs -e module -n syncthing1
```

Vérifiez les services :

```sh
runagent -m syncthing1 systemctl --user status syncthing.service syncthing-app.service
```

Appliquez à nouveau les paramètres, par exemple après une panne du domaine utilisateur :

```sh
runagent -m syncthing1 syncthing-apply-config
```

Lisez l'ID d'appareil et les compteurs :

```sh
api-cli run module/syncthing1/get-sync-status
```

Cas courants :

- Un utilisateur du domaine ne peut pas se connecter : vérifiez qu'il est dans le groupe
  autorisé. Sur OpenLDAP, un membre d'un groupe imbriqué est refusé.
- Les Paramètres affichent la connexion avec le domaine mais seul le compte `admin`
  fonctionne : l'enregistrement a échoué pendant que le domaine était hors service, et les
  règles précédentes sont restées. Enregistrez à nouveau une fois que le domaine répond.
- Les appareils ne se connectent que par un relais : redirigez les ports de synchronisation sur
  le routeur, ou vérifiez le pare-feu du nœud avec `firewall-cmd --info-service=syncthing1`.
- Un dossier est vide après une mise à jour : il était hors de `/var/syncthing/data`.
