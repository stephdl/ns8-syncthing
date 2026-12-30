# Guide de l'utilisateur

[English](../user-guide.md) · **Français** · [Español](../es/user-guide.md) · [Italiano](../it/user-guide.md) · [Deutsch](../de/user-guide.md)

Ce guide s'adresse aux personnes qui synchronisent leurs fichiers avec le serveur Syncthing de
leur entreprise.

## Ce que fait Syncthing

Syncthing garde un même dossier à jour sur plusieurs appareils : votre ordinateur portable,
votre ordinateur de bureau, votre téléphone et le serveur de l'entreprise. Un fichier que vous
modifiez sur un appareil apparaît sur les autres. Chaque appareil détient une copie complète du
dossier. Rien ne passe par un cloud.

```mermaid
flowchart LR
    L["Your laptop"] <--> S["Company server<br/>always on"]
    P["Your phone"] <--> S
    D["Your desktop"] <--> S
```

Le serveur est toujours allumé. Vos appareils se synchronisent avec lui même quand ils ne sont
jamais allumés en même temps. Le serveur vous offre aussi une copie de vos fichiers que
l'entreprise sauvegarde.

Usages courants :

- garder votre dossier de travail identique sur votre portable et votre ordinateur de bureau
- envoyer des photos et des documents de votre téléphone vers le serveur
- garder sur le serveur une copie d'un dossier de projet, sauvegardée chaque nuit

Syncthing n'est pas un site de partage de fichiers. Il n'y a pas de lien à envoyer à quelqu'un
d'extérieur à l'entreprise, ni de page web pour ouvrir vos fichiers : les fichiers se trouvent
dans des dossiers ordinaires sur vos appareils.

## Comment votre entreprise l'exploite

Votre administrateur a choisi l'une des deux façons. Demandez-lui laquelle vous concerne.

| | Serveur partagé | Votre propre serveur |
| --- | --- | --- |
| Qui se connecte à l'interface web du serveur | Seulement l'administrateur | Vous, avec votre compte d'entreprise |
| Qui ajoute vos appareils et dossiers | L'administrateur | Vous |
| Ce que vous faites | Envoyer votre ID d'appareil, accepter le serveur et le dossier | Tout ce que décrit ce guide |

Sur un serveur partagé, vous ne voyez que les dossiers partagés avec vos appareils. Le dossier
d'une autre personne n'arrive jamais sur vos appareils.

## Installer Syncthing sur votre appareil

Téléchargez Syncthing depuis [syncthing.net](https://syncthing.net/downloads/) :

- Windows : le Syncthing Windows Setup
- macOS : l'application Syncthing macOS
- Linux : le paquet de votre distribution
- Android : l'application Syncthing-Fork

Ouvrez l'interface web de Syncthing sur votre appareil. Sur un ordinateur, c'est
[http://127.0.0.1:8384](http://127.0.0.1:8384). La première fois, un message propose de la protéger
par un utilisateur et un mot de passe : faites-le, sinon toute personne sur votre
ordinateur pourrait l'ouvrir.

## Relier votre appareil au serveur

Chaque appareil a un ID d'appareil, un long code du type `HRC44AS-3VUMEZL-...`. Deux appareils se
connectent quand chacun connaît l'ID de l'autre. Vous pouvez commencer d'un côté ou de l'autre.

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

### 1. Copiez l'ID de votre appareil

Sur votre appareil, ouvrez **Actions**, puis **Afficher mon ID**. Cliquez sur **Copier**.

![Afficher mon ID sur l'appareil](../images/client-show-id.webp)

Sur un serveur partagé, envoyez cet ID à votre administrateur. Sur votre propre serveur,
gardez-le pour l'étape 3.

### 2. Ajoutez le serveur sur votre appareil

Il vous faut l'ID d'appareil du serveur. L'administrateur le trouve sur la page État de
l'administration NS8, ou dans **Actions**, **Afficher mon ID** de l'interface web du serveur.

Sur votre appareil, cliquez sur **Ajouter un appareil...**. Collez l'ID du serveur et
donnez-lui un nom.

![Ajouter le serveur sur l'appareil](../images/client-add-server.webp)

Ouvrez l'onglet **Avancé**. Dans **Adresses**, gardez `dynamic` : votre appareil trouve le
serveur grâce aux serveurs de découverte publics.

Si votre administrateur a désactivé la découverte, saisissez plutôt l'adresse du serveur, avec
le port de synchronisation que l'administrateur vous donne, par exemple
`tcp://sync.example.org:20011`. Vous pouvez garder `dynamic` à la suite.

![L'adresse du serveur sur l'appareil](../images/client-server-address.webp)

Cliquez sur **Enregistrer**.

### 3. Acceptez votre appareil sur le serveur

Sur un serveur partagé, c'est l'administrateur qui fait cette étape.

Connectez-vous à l'interface web du serveur. Au bout d'une minute, un message indique que votre
appareil veut se connecter. Cliquez sur **Ajouter l'appareil**, puis sur **Enregistrer**.

![L'appareil demande à se connecter](../images/server-new-device.webp)

Si aucun message n'arrive, ajoutez l'appareil à la main : **Ajouter un appareil...**, puis
collez l'ID de l'étape 1.

### 4. Partagez un dossier avec votre appareil

Sur un serveur partagé, c'est l'administrateur qui fait cette étape.

Dans l'interface web du serveur, cliquez sur **Ajouter un partage...**. Donnez-lui un nom. Gardez
le chemin que le serveur propose, sous `/var/syncthing/data` : un dossier placé ailleurs est perdu
au redémarrage du serveur.

![Ajouter un dossier sur le serveur](../images/server-add-folder.webp)

Ouvrez l'onglet **Liaisons** et cochez votre appareil. Cliquez sur **Enregistrer**.

![Partager le dossier avec l'appareil](../images/server-share-folder.webp)

### 5. Acceptez le dossier sur votre appareil

Sur votre appareil, un message indique que le serveur veut partager un dossier. Cliquez sur
**Ajouter**.

![Le serveur propose un dossier](../images/client-folder-offer.webp)

Choisissez où ranger le dossier sur votre appareil, puis cliquez sur **Enregistrer**.

![Choisir où ranger le dossier](../images/client-accept-folder.webp)

Le dossier et le serveur affichent **À jour** une fois la première synchronisation terminée.

![Le dossier est à jour sur l'appareil](../images/client-synced.webp)

Le serveur affiche le même état.

![Le dossier est à jour sur le serveur](../images/server-synced.webp)

### Ajouter un autre appareil

Répétez les mêmes étapes pour chaque appareil : téléphone, ordinateur de bureau. Chaque appareil
se connecte au serveur, pas aux autres. Vos appareils n'ont pas besoin d'être allumés en même
temps.

## Quand l'appareil ne se connecte pas

- L'appareil indique **Déconnecté** : vérifiez l'ID du serveur, puis l'adresse dans l'onglet
  **Avancé**. Sur un réseau d'entreprise, les ports de synchronisation peuvent être bloqués :
  demandez à votre administrateur.
- Le serveur ne voit jamais votre appareil : ajoutez d'abord le serveur sur votre appareil,
  étape 2. Sans cela, l'appareil n'appelle jamais le serveur.
- Un mot de passe correct est refusé sur l'interface web du serveur : vous n'êtes pas dans le
  groupe autorisé. Demandez à votre administrateur.

## Bon à savoir

- Supprimer un fichier le supprime sur tous les appareils. Pour garder les anciennes copies,
  ouvrez les réglages du dossier sur le serveur, onglet **Préservation des fichiers**, et
  choisissez **Style poubelle**.
- Quand deux personnes modifient le même fichier en même temps, une copie nommée
  `sync-conflict` est créée. Gardez la bonne et supprimez l'autre.
- Les fichiers que vous ne voulez jamais synchroniser, comme les fichiers temporaires, se
  déclarent dans l'onglet **Exclusions** du dossier.
- Votre session dans l'interface web du serveur reste ouverte tant que vous l'utilisez. Elle se
  termine après 7 jours sans utilisation. Déconnectez-vous sur un ordinateur partagé.
