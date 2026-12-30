# ns8-syncthing

[English](README.md) · **Français** · [Español](README.es.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

[Syncthing](https://syncthing.net) pour [NethServer 8](https://github.com/NethServer/ns8-core).
Syncthing garde des dossiers synchronisés entre ordinateurs, téléphones et serveurs, de pair à
pair et de façon chiffrée. L'instance NS8 est un appareil toujours allumé avec lequel les autres
se synchronisent.

Une instance est un appareil Syncthing. Toute personne qui se connecte à son interface web voit
tous ses dossiers et appareils, mais chaque appareil ne reçoit que les dossiers partagés avec
lui. Exploitez une instance partagée gérée par le service informatique, ou une instance par
personne ou par équipe : voir [Deux façons de l'exploiter](docs/fr/admin-guide.md#deux-façons-de-lexploiter).

On se connecte à l'interface web avec un compte `admin` local, ou avec les comptes des membres
d'un groupe d'un domaine utilisateur NS8, OpenLDAP ou Active Directory.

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

## Documentation

- [Guide de l'administrateur](docs/fr/admin-guide.md) : installation, ports de synchronisation,
  modes de connexion, réseau, dossiers, sauvegarde, restauration, clonage, dépannage.
- [Guide de l'utilisateur](docs/fr/user-guide.md) : pour les personnes qui synchronisent leurs
  fichiers. Installer un client, le relier au serveur, partager un dossier, avec des captures
  d'écran.
- [Architecture](docs/fr/architecture.md) : ports, conteneur, unités, volumes, parcours des
  paramètres, connexion LDAP, sauvegarde, actions.

## Démarrage rapide

```sh
add-module ghcr.io/stephdl/syncthing:latest 1
```

Les fichiers synchronisés peuvent être placés sur un disque supplémentaire du nœud, choisi à
l'installation : voir le [Guide de l'administrateur](docs/fr/admin-guide.md#disque-supplémentaire).

La commande affiche le nom de l'instance, par exemple `syncthing1`. Remplissez la page
Paramètres, ou exécutez :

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

`admin_password` est obligatoire à la première configuration en mode local. Omettez-le ensuite
pour conserver le mot de passe actuel. Pour la connexion avec le domaine, définissez
`"auth_mode": "ldap"`, un `user_domain` et un `allowed_group`, et omettez `admin_password`.

La page Paramètres indique les deux ports de synchronisation. Redirigez-les sur votre routeur
quand le nœud est derrière un routeur.

## Limites connues

- Syncthing n'a pas de comptes utilisateur. Toute personne qui se connecte à une instance gère
  tous ses dossiers. Réservez la connexion au service informatique sur une instance partagée, ou
  utilisez une instance par personne ou par équipe.
- Les dossiers doivent rester sous `/var/syncthing/data`. Les fichiers placés ailleurs sont
  perdus au redémarrage suivant.
- Sur OpenLDAP, seuls les membres directs du groupe autorisé peuvent se connecter. Active
  Directory accepte les groupes imbriqués.
- Une session web expire après 7 jours sans utilisation. Chaque requête la renouvelle, une
  session utilisée survit donc au retrait de l'utilisateur du groupe. Un redémarrage ne la
  termine pas.
- La restauration, le clonage et le déplacement désactivent Let's Encrypt. Réactivez-le dans les
  Paramètres.
- La restauration, le clonage et le déplacement conservent la connexion avec le domaine, même
  quand le domaine utilisateur n'existe pas. Personne ne peut se connecter tant que le domaine
  n'est pas revenu, ou tant que vous n'avez pas choisi la connexion locale dans les Paramètres.
- Un clone, ou une restauration à côté de sa source en fonctionnement, donne deux instances avec
  un même ID d'appareil, ce qui peut perturber la synchronisation, et une même adresse web, qui
  peut ouvrir l'une ou l'autre. Gardez-en une et supprimez l'autre.

## Tests

Les tests Robot Framework de [tests/](tests/) couvrent l'installation, la mise à jour, les
connexions locale et LDAP, la synchronisation, la sauvegarde, la restauration, le clonage et le
déplacement.

Le workflow [Test module](.github/workflows/test-module.yml) les exécute sur un nœud QEMU après
chaque publication d'image.

Les tests unitaires de [tests/unit/](tests/unit/) couvrent le filtre de groupe LDAP, la
connexion d'une copie, les événements de domaine, les vérifications des paramètres, la liste
d'exclusion de la sauvegarde, les règles des mots de passe, les règles de la page Paramètres et
du verrou de son nom d'hôte, les clés de traduction, ainsi que l'état des services et les
avertissements de la page État. Lancez-les avec `tests/unit/run.sh` : seul podman est
nécessaire. `tests/unit/run.sh ui` exécute uniquement les tests du code du navigateur. Le
workflow [Publish images](.github/workflows/publish-images.yml) les exécute avant la
construction des images.

## Traductions

L'interface est traduite en anglais, français, italien, allemand, espagnol, portugais,
portugais du Brésil et basque, dans `ui/public/i18n/<lang>/translation.json`. Ce README et les
pages de `docs/` sont traduits en français, espagnol, italien et allemand, dans
`README.<lang>.md` et `docs/<lang>/`.
