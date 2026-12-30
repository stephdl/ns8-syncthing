# Arquitectura

[English](../architecture.md) · [Français](../fr/architecture.md) · **Español** · [Italiano](../it/architecture.md) · [Deutsch](../de/architecture.md)

Esta página es para desarrolladores y para administradores que depuran el módulo.

## Red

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

El módulo es rootless y pide al nodo dos puertos TCP y un puerto UDP.

| Variable | Publicado como | Dentro del pod | Uso |
| --- | --- | --- | --- |
| `TCP_PORT` | `127.0.0.1:TCP_PORT` | `8384` | Interfaz web y API REST |
| segundo valor de `TCP_PORTS` | todas las direcciones, mismo número | mismo número | Sincronización sobre TCP |
| `UDP_PORT` | todas las direcciones, mismo número | mismo número | Sincronización sobre QUIC |

Syncthing escucha en los mismos números de puerto dentro del pod que fuera. Así, las direcciones
que anuncia al descubrimiento coinciden con los puertos que abre el nodo. `create-module` abre
los dos puertos de sincronización con `agent.add_public_service`; `destroy-module` los cierra.

El pod usa `slirp4netns` con `allow_host_loopback`: desde dentro del pod, `10.0.2.2` es el
loopback del nodo, donde escucha ldapproxy. El pod asocia `accountprovider` con `10.0.2.2`. Su
nombre de host es el nombre de host de Syncthing.

La GUI escucha en `0.0.0.0:8384` dentro del pod. Syncthing comprueba la cabecera `Host` solo
cuando la GUI escucha en una dirección de loopback, así que Traefik puede reenviar el nombre de
host público tal cual.

## Componentes

| Contenedor | Imagen | Función |
| --- | --- | --- |
| `syncthing-app` | `docker.io/syncthing/syncthing` | Syncthing, ejecutado como root dentro del contenedor rootless, así los archivos pertenecen al usuario del módulo en el nodo |

El contenedor se ejecuta con `--image-volume=ignore`. La imagen declara `/var/syncthing` como
volumen: sin esta opción cada arranque añade un volumen anónimo, y `clone-module` falla al
transferirlo. `update-module.d/20restart` elimina los volúmenes anónimos que dejaron las
versiones anteriores.

### Unidades systemd

| Unidad | Función |
| --- | --- |
| `syncthing.service` | El pod. Requiere `syncthing-app.service`. |
| `syncthing-app.service` | Syncthing, con `STNOUPGRADE=1` y la clave de API de `state/secrets/syncthing.env`. |

### Volúmenes

| Volumen | Ruta en el contenedor | Contenido | Copia de seguridad |
| --- | --- | --- | --- |
| `syncthing-config` | `/var/syncthing/config` | Claves del dispositivo, `config.xml`, base de datos del índice `index-v2`, que también contiene las sesiones web | Sí, excepto `index-v2` y el archivo de bloqueo |
| `syncthing-data` | `/var/syncthing/data` | Carpetas sincronizadas. Puede ir en un disco adicional. | Cuando `backup_data` está activado |

## Flujo de la configuración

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

`bin/syncthing-apply-config` es idempotente. Se ejecuta desde `configure-module`, desde
`update-module.d/10apply_config` y desde los [eventos del dominio](#eventos-del-dominio). Habla con la
API REST desde el nodo, con la clave de API, en `127.0.0.1:TCP_PORT`. `configure-module`, la
actualización y los eventos lo ejecutan bajo un bloqueo, `state/apply-config.lock`, así que dos
ejecuciones nunca se mezclan.

Orden y reglas:

1. Opciones: direcciones de escucha (más `dynamic+https://relays.syncthing.net/endpoint` cuando
   los relés están activados), descubrimiento global, relés, descubrimiento local y UPnP
   desactivados, informes de uso y de fallos desactivados, actualización automática desactivada,
   ruta de carpeta predeterminada `/var/syncthing/data`. Con `STNOUPGRADE=1` en la unidad,
   Syncthing cambia de versión solo con una actualización del módulo. Un nombre de dispositivo que
   todavía es el id del contenedor pasa a ser el nombre de host, para que los otros dispositivos
   vean un nombre legible.
2. Contraseña de admin: se aplica desde `state/secrets/admin_password` y después se borra el
   archivo, incluso cuando Syncthing la rechaza. `ADMIN_PASSWORD_SET` se define solo si tiene
   éxito. En modo local sin contraseña conocida, el script cierra el inicio de sesión: pone una
   nueva contraseña aleatoria en `admin` y el modo `static` en una sola llamada. Nunca guarda esta
   contraseña, y `ADMIN_PASSWORD_SET` no cambia.
3. Modo de inicio de sesión: el grupo se resuelve antes de cualquier cambio. Si el directorio no
   responde, o `AUTH_MODE=ldap` no tiene dominio o grupo, se mantienen las reglas de inicio de
   sesión anteriores y el script termina con el código 1. Desde `configure-module` eso hace fallar
   la tarea, después de guardar el entorno.

Una copia y un evento del dominio ejecutan el script con `--no-check`. Entonces el directorio
nunca es motivo de fallo:

| Quién lo llama | Falta el dominio | Directorio caído o falta el grupo |
| --- | --- | --- |
| Configuración, actualización del módulo, a mano | Reglas de inicio de sesión intactas, salida 1 | Reglas de inicio de sesión intactas, salida 1 |
| Restauración, clonación, traslado | Inicio de sesión cerrado, salida 0 | Ajustes LDAP escritos, salida 0 |
| Evento del dominio | El script no se ejecuta, reglas de inicio de sesión intactas | Ajustes LDAP escritos, salida 0 |

Para cerrar el inicio de sesión, el script pone la dirección LDAP en `127.0.0.1:1`, donde nada
escucha en el pod, y el modo `ldap`. Syncthing rechaza un inicio de sesión cuando la conexión
falla. La contraseña de `admin` y el filtro LDAP no cambian.

Con `--no-check`, OpenLDAP no necesita ninguna consulta: los ajustes solo necesitan el nombre del
grupo. Active Directory necesita el DN del grupo. El script lo intenta durante unos 30 segundos.
Si el directorio sigue sin responder, un filtro en uso para el mismo base DN se queda como está.
Cuando el inicio de sesión está cerrado, o cuando el directorio no tiene el grupo, el script
conserva el DN del filtro actual si su `CN` es el nombre del grupo. Si no, usa
`CN=<group>,CN=Users,<base>`.

Syncthing lee su sección LDAP solo cuando arranca el servidor de la GUI. Un cambio de esa sección
por sí sola no lo reinicia, así que el script llama a `POST /rest/system/restart`, una vez, y
después espera la comprobación de estado.

## Inicio de sesión

Syncthing tiene un modo de inicio de sesión a la vez: `static` (la cuenta `admin`, hash bcrypt en
`config.xml`) o `ldap`. En modo `ldap` Syncthing hace un bind como el usuario y después ejecuta
una búsqueda con las credenciales del usuario. El inicio de sesión se acepta solo cuando la
búsqueda devuelve exactamente una entrada.

| Esquema | `bindDN` | `searchBaseDN` | `searchFilter` |
| --- | --- | --- | --- |
| OpenLDAP (`rfc2307`) | `uid=%s,ou=People,<base>` | la entrada del grupo `cn=<group>,ou=Groups,<base>` | `(&(objectClass=posixGroup)(memberUid=%s))` |
| Active Directory | `%s@<realm>` | `<base>` | `(&(objectClass=user)(sAMAccountName=%s)(memberOf:1.2.840.113556.1.4.1941:=<group DN>))` |

El OpenLDAP de NS8 no tiene `memberOf`: la búsqueda lee la propia entrada del grupo. El filtro de
AD usa la regla de coincidencia para grupos anidados. La dirección LDAP es
`accountprovider:<ldapproxy port>`, LDAP sin cifrar: ldapproxy se ejecuta en el nodo.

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

## Secretos

| Archivo | Contenido | Copia de seguridad |
| --- | --- | --- |
| `state/secrets/syncthing.env` | `STGUIAPIKEY`, la clave de la API REST | Sí |
| `state/secrets/admin_password` | Contraseña de admin pendiente, escrita por el administrador, nunca una aleatoria. Se borra una vez aplicada. | No |

`create-module` ejecuta `syncthing generate` con una contraseña de admin aleatoria antes del
primer arranque, así que la GUI nunca funciona sin un inicio de sesión.

## Copia de seguridad y restauración

`etc/state-include.conf` incluye el archivo de secretos y los dos volúmenes.
`bin/module-dump-state` se ejecuta antes de cada copia y reescribe `etc/state-exclude.conf`:

- siempre `volumes/syncthing-config/index-v2` y `volumes/syncthing-config/syncthing.lock`
- `volumes/syncthing-data/*` cuando `BACKUP_DATA` es `False`

`update-module` restablece el archivo de exclusiones original del módulo. Por eso el paso de
volcado lo escribe de nuevo cada vez.

`restore-module/06copyenv` copia la configuración. `50configure` llama a `configure-module` con
`lets_encrypt` desactivado y `copy` activado. `sm.copy_settings` construye esta entrada para una
restauración, una clonación y un traslado.

Con `copy`, `configure-module` conserva la configuración del origen y no comprueba nada: ni el
nombre de host, ni el dominio de usuarios, ni el grupo, ni la contraseña de admin. Un enlace
fallido con el dominio de usuarios no es un error, y `syncthing-apply-config` se ejecuta con
`--no-check`. La página Configuración nunca envía `copy`, así que un guardado pasa todas las
comprobaciones.

- Falta el dominio de usuarios: `AUTH_MODE`, `USER_DOMAIN` y `ALLOWED_GROUP` se mantienen, y el
  inicio de sesión queda cerrado hasta que un [evento del dominio](#eventos-del-dominio) lo abre.
- Inicio de sesión local sin contraseña de admin conocida: el inicio de sesión queda cerrado.
  `get-configuration` devuelve `admin_password_set: false`, así que la página Configuración pide
  una contraseña.
- Nombre de host usado por otra ruta: la copia recibe su propia ruta con el mismo nombre de host.
  Traefik puede responder con cualquiera de las dos. Desactivar Let's Encrypt en una lo desactiva
  en las dos.

Una copia y su origen comparten un ID de dispositivo, lo que puede perturbar la sincronización.
Cada uno tiene sus propios puertos de sincronización.

## Clonación

```mermaid
flowchart TD
    C["clone-module"] --> CF["50configure calls configure-module"]
    CF --> F["core 90finalize enables the units of the source"]
    F --> R{"replace?"}
    R -- "yes (move)" --> D["the core removes the source"]
    R -- "no" --> K["the source keeps running"]
```

`50configure` envía la misma entrada que una restauración, con `copy` activado. Una clonación y
su origen son dos copias de un mismo dispositivo: vea
[Copia de seguridad y restauración](#copia-de-seguridad-y-restauración) para los efectos.

Una clonación y un traslado también copian un `state/secrets/admin_password` pendiente: se aplica,
y `ADMIN_PASSWORD_SET` pasa a ser `True`.

Una sesión web abierta en el origen sigue siendo válida en una clonación o en una instancia
trasladada, pero no después de una restauración: el núcleo copia todo el volumen de
configuración, sesiones incluidas, mientras que una copia de seguridad deja fuera `index-v2`.

## Acciones

| Acción | Función |
| --- | --- |
| `create-module` | Crea la clave de API, genera las claves del dispositivo y una contraseña de admin aleatoria, abre los puertos de sincronización. |
| `configure-module` | Valida, define la ruta, guarda el entorno, vincula el dominio de usuarios, arranca los servicios, ejecuta el script de aplicación. |
| `get-configuration` | Devuelve la configuración, los puertos de sincronización, el estado de la ruta y los dominios de usuarios. |
| `get-sync-status` | Devuelve el ID de dispositivo, la versión de Syncthing, los recuentos de carpetas y dispositivos, y el estado de la sincronización. |
| `restore-module` | Restaura la configuración y después configura. |
| `clone-module` | Copia el origen y después configura. |
| `destroy-module` | Cierra los puertos de sincronización y libera el dominio de usuarios. |

Traefik puede rechazar la ruta, por ejemplo cuando no se puede obtener un certificado. La ruta se
define primero, así que un guardado rechazado deja el nombre de host y el inicio de sesión
antiguos.

En una actualización, `update-module.d/10apply_config` ejecuta el script de aplicación mientras
Syncthing sigue en ejecución. Un fallo ahí se registra, no es fatal. Después `20restart` reinicia
los servicios en ejecución y elimina los volúmenes anónimos antiguos. Una instancia detenida sigue
detenida y recibe la configuración en el siguiente guardado.

### Eventos del dominio

Un mismo gestor atiende `user-domain-changed` y `service-ldap-changed`. El segundo es necesario
para un dominio interno que se elimina y se crea de nuevo: ldapproxy conserva el puerto del
dominio eliminado, así que no envía `user-domain-changed`.

El gestor actúa solo cuando la instancia usa el dominio del evento y el dominio existe:

1. Vincula de nuevo la instancia con el dominio cuando `cluster/module_domains` no tiene ese
   enlace, incluso cuando la instancia está detenida.
2. Ejecuta el script de aplicación con `--no-check` cuando la instancia está en ejecución.

Un dominio eliminado no cambia nada: las reglas de inicio de sesión se mantienen, y los inicios de
sesión fallan. Ningún evento avisa de que se creó un grupo, así que el gestor no comprueba el
grupo.

### Estado de la sincronización

`get-sync-status` añade estos campos, calculados por `pypkg/syncthing_health.py`. Un campo es
`null` cuando se desconoce, nunca `0` por error. Cuando Syncthing está detenido, `running` es
`false` y todos ellos son `null`. Una fuente que falla solo deja `null` sus propios campos. La
acción no devuelve ni registra para ellos ningún nombre de carpeta o dispositivo, ruta, dirección
o texto de error.

| Campo | Fuente | Significado |
| --- | --- | --- |
| `folder_states` | `/rest/db/status` de cada carpeta | Carpetas `up_to_date`, `incomplete`, `error` y `paused`. La suma es `folders`. |
| `data` | las mismas llamadas | `files` y `bytes` locales, sumados. Una carpeta en pausa no se cuenta. |
| `folders_outside_data` | `/rest/config` | Carpetas cuya ruta no está dentro de `/var/syncthing/data`. |
| `disk` | `df` en el contenedor | `free` y `size` del volumen de datos, en bytes. |
| `devices_never_connected` | `/rest/stats/device` | Otros dispositivos nunca vistos. Los dispositivos en pausa no se cuentan. |
| `last_device_seen` | `/rest/stats/device` | Fecha UTC del dispositivo más reciente, `""` cuando nunca se ha visto ninguno. |
| `pending_devices` | `/rest/cluster/pending/devices` | Dispositivos desconocidos que piden conectarse. |
| `pending_folders` | `/rest/cluster/pending/folders` | Carpetas ofrecidas, cada una contada una vez. |
| `listening` | `/rest/system/status` | Un receptor TCP o QUIC no tiene ningún error. Un relé no cuenta. |

Cada carpeta está en un solo estado, en este orden: en pausa, con error, incompleta, al día. Las
llamadas de carpetas se detienen tras 10 segundos en total: entonces `folder_states` y `data` son
`null`.

## Versiones

La imagen está fijada en [build-images.sh](../../build-images.sh) y Renovate la actualiza:

- Syncthing `2.2.0`

Una versión mayor de Syncthing necesita una fusión manual: vea [renovate.json](../../renovate.json).
