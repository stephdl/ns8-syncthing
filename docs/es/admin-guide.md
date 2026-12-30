# Guía de administración

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · **Español** · [Italiano](../it/admin-guide.md) · [Deutsch](../de/admin-guide.md)

Esta guía es para el administrador de NS8 que instala y gestiona Syncthing.

## Qué puede hacer con él

La instancia es un dispositivo de Syncthing siempre encendido en su sala de servidores. Las
personas sincronizan sus carpetas entre el portátil, el ordenador de sobremesa y el teléfono a
través de él, y la copia de seguridad del clúster conserva una copia.

- Mantener iguales las carpetas de trabajo en varios dispositivos de una persona.
- Reunir en el servidor archivos de teléfonos y portátiles, con copia de seguridad cada noche.
- Compartir una carpeta de equipo: todos los dispositivos del equipo reciben los mismos archivos.

Syncthing no tiene ninguna página web para abrir archivos ni enlaces públicos para compartir.
Los archivos están en carpetas normales en cada dispositivo. Para eso, use Nextcloud o un módulo
similar.

## Qué es una instancia

Una instancia es un dispositivo de Syncthing, con un ID de dispositivo. Syncthing no tiene
cuentas de usuario: el inicio de sesión solo protege su interfaz web. Todos los que inician
sesión ven y gestionan todas sus carpetas y todos sus dispositivos.

El acceso a los archivos es por dispositivo, no por inicio de sesión. Un dispositivo recibe solo
las carpetas compartidas con él. Una carpeta compartida con los dispositivos de Alice nunca llega
a los dispositivos de Bob, ni siquiera en la misma instancia.

## Dos formas de ejecutarlo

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

| | Instancia compartida, gestionada por informática | Una instancia por persona o equipo |
| --- | --- | --- |
| Quién inicia sesión en la interfaz web | Solo el equipo de informática | Cada persona o equipo |
| Quién añade dispositivos y carpetas | Informática, a petición | Los propios usuarios |
| Instancias, puertos, nombres de host | Uno de cada | Un juego por persona o equipo |
| Carpetas que un administrador puede ver | Todas | Solo las de su propia instancia |
| Indicado para | La mayoría de las empresas, desde unas pocas hasta unos cientos de personas | Equipos autónomos, carpetas sensibles que informática no debe gestionar |

### Instancia compartida, gestionada por informática

Instale una instancia. Configure el inicio de sesión con la cuenta local `admin`, o con un
pequeño grupo de informática del dominio de usuarios. Los usuarios nunca abren la interfaz web
del servidor.

Para cada persona:

1. La persona instala Syncthing en sus dispositivos y le envía el ID de cada dispositivo. La
   [Guía de usuario](user-guide.md#conectar-su-dispositivo-al-servidor) muestra dónde encontrarlo.
2. Envíele el ID de dispositivo del servidor, y su dirección cuando el descubrimiento global está
   desactivado. Los dos están en la página Estado, en **Conectar un dispositivo**.
3. En la interfaz web del servidor, añada cada dispositivo con **Añadir dispositivo remoto**.
   Póngale el nombre de la persona y del dispositivo, por ejemplo `Alice laptop`.
4. Cree una carpeta para la persona, dentro de `/var/syncthing/data`, y compártala solo con sus
   dispositivos.
5. La persona acepta el servidor y la carpeta en cada dispositivo.

Para una carpeta de equipo, cree una carpeta y compártala con los dispositivos de todos los
miembros.

Cuando una persona se va, elimine sus dispositivos en la interfaz web del servidor. Sus copias
dejan de sincronizarse de inmediato. Los archivos permanecen en el servidor y en la copia de
seguridad.

Use **Grupo dispositivo** y **Grupo carpeta** en la interfaz web de Syncthing para ordenar los
dispositivos y las carpetas por persona o equipo.

### Una instancia por persona o equipo

Instale una instancia para cada persona o equipo que gestione sus propias carpetas. Configure el
inicio de sesión de dominio con un grupo que contenga solo a esa persona o equipo. Cada instancia
tiene su propio nombre de host, sus propios puertos de sincronización y su propia copia de
seguridad.

Los usuarios siguen la [Guía de usuario](user-guide.md) completa en su propia instancia.

Cada instancia ejecuta su propio Syncthing y pide tres puertos al nodo. A partir de unas pocas
docenas de instancias en un nodo, la instancia compartida es más fácil de gestionar.

## Instalación

```sh
add-module ghcr.io/stephdl/syncthing:latest 1
```

El comando imprime el nombre de la instancia, por ejemplo `syncthing1`. Durante la instalación el
módulo:

- crea las claves del dispositivo, así que el ID de dispositivo existe desde el principio
- pone una contraseña aleatoria en la cuenta `admin`: nadie puede iniciar sesión hasta que usted
  elija una
- pide tres puertos al nodo y abre dos de ellos en el cortafuegos

| Puerto | Protocolo | Uso | Abierto en el cortafuegos |
| --- | --- | --- | --- |
| primer puerto TCP | TCP | Interfaz web, para Traefik | No, solo `127.0.0.1` |
| segundo puerto TCP | TCP | Conexiones de sincronización | Sí |
| puerto UDP | UDP | Conexiones de sincronización sobre QUIC | Sí |

La página Configuración y la página Estado muestran los dos puertos de sincronización.

### Disco adicional

Los archivos sincronizados pueden estar en un disco adicional del nodo. Cuando el nodo tiene
uno, el diálogo de instalación permite elegir un disco para el volumen `syncthing-data`.

Desde la línea de comandos, indique el punto de montaje del disco:

```sh
api-cli run cluster/add-module --data '{"image":"ghcr.io/stephdl/syncthing:latest","node":1,"volumes":{"syncthing-data":"/srv/pool0"}}'
```

La elección se hace cuando se crea la instancia. Para pasar una instancia a otro disco,
trasládela en el Centro de Software y elija el disco.

## Antes de la primera configuración

Syncthing necesita un nombre de host para su interfaz web, por ejemplo `sync.example.org`. Cree
el registro DNS antes de guardar con Let's Encrypt. Los resolvedores públicos guardan en caché
una petición fallida como `NXDOMAIN` hasta 30 minutos.

Sin Let's Encrypt, Traefik sirve un certificado autofirmado y el navegador muestra un aviso.
HTTP siempre se redirige a HTTPS: el inicio de sesión envía una contraseña.

Los dispositivos también pueden usar el nombre de host, en la dirección que muestra la página
Estado. Debe resolverse a este nodo.

## Configuración

La página tiene cuatro secciones. **Guardar** permanece en la parte inferior de la ventana. Un
campo rechazado muestra su error debajo, y el primero recibe el foco.

| Sección | Campo | Significado |
| --- | --- | --- |
| Acceso web | Nombre de host de Syncthing | Nombre de host de la interfaz web, usado también en la dirección que se da a los dispositivos. Debe contener un punto y no debe usarlo otra ruta. Cambiarlo reinicia la instancia. Vea [Cambiar el nombre de host](#cambiar-el-nombre-de-host). |
| Acceso web | Let's Encrypt | Solicitar un certificado para el nombre de host. |
| Inicio de sesión en la interfaz web | Modo de inicio de sesión | **Cuenta admin local** o **Miembros de un grupo de un dominio de usuarios**. |
| Inicio de sesión en la interfaz web | Contraseña de la cuenta admin | Contraseña de la cuenta `admin`. Obligatoria la primera vez que se guarda en modo local; después deje el conmutador desactivado para conservarla. De 8 caracteres a 72 bytes, con minúsculas, mayúsculas, un número y un símbolo. |
| Inicio de sesión en la interfaz web | Dominio de usuarios, Grupo permitido | Para el inicio de sesión de dominio: solo los miembros de este grupo pueden iniciar sesión. |
| Red | Descubrimiento global | Anunciar el dispositivo a los servidores de descubrimiento públicos de Syncthing. Activado por defecto. |
| Red | Relés | Pasar por los relés públicos de Syncthing cuando falla una conexión directa. Activado por defecto. |
| Archivos y copia de seguridad | Incluir los archivos sincronizados en la copia de seguridad | Activado por defecto. Vea [Copia de seguridad](#copia-de-seguridad-restauración-clonación-y-traslado). |

### Cambiar el nombre de host

El nombre de host queda bloqueado en cuanto un dispositivo conoce el servidor. Un dispositivo en
pausa o desconectado cuenta. También queda bloqueado mientras Syncthing está detenido o no
responde, porque los dispositivos son desconocidos.

Haga clic en **Cambiar el nombre de host** para desbloquear el campo. Nada cambia antes de
**Guardar**. Para volver a bloquear el campo, recargue la página.

Cada dispositivo que usa la dirección antigua necesita la nueva.

### Inicio de sesión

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

Solo funciona un modo a la vez. En modo dominio la cuenta `admin` no puede iniciar sesión, pero
se conserva su contraseña. Vuelva al modo local en cualquier momento, incluso cuando el dominio
de usuarios está caído.

El grupo es obligatorio en modo dominio. Cada miembro tiene el control completo de la instancia,
así que elija un grupo pequeño. En Active Directory cuentan los grupos anidados. En OpenLDAP solo
cuentan los miembros directos.

Un cambio de grupo se aplica en el siguiente inicio de sesión: Syncthing pregunta al directorio
cada vez. Una sesión abierta sigue siendo válida mientras se usa, y caduca después de 7 días sin
ninguna petición. Syncthing guarda las sesiones en su base de datos, así que un reinicio no las
termina. La página Configuración le recuerda esto después de cambiar el modo de inicio de sesión,
el dominio de usuarios, el grupo o la contraseña de admin.

Si el dominio de usuarios no existe o el grupo no está en él, se rechaza el guardado. Si
ldapproxy o el directorio no responden, la configuración se guarda pero la tarea falla:
Syncthing conserva sus reglas de inicio de sesión anteriores. Ejecute
`runagent -m syncthing1 syncthing-apply-config` cuando el directorio responda. La interfaz web
nunca se abre sin un inicio de sesión.

### Red

Los demás dispositivos se conectan al nodo por los dos puertos de sincronización. El módulo no
los abre en su router: UPnP está desactivado. Cuando el nodo está detrás de un router, redirija
los dos puertos hacia él, con los mismos números.

Sin redirección de puertos, los dispositivos siguen conectándose mediante:

- el descubrimiento global, que les indica la dirección pública del nodo
- los relés, que transportan el tráfico cuando no funciona ninguna conexión directa. Los datos
  siguen cifrados de extremo a extremo, pero los relés son más lentos.

Desactive los dos solo cuando todos los dispositivos lleguen directamente al nodo, por ejemplo en
una LAN o una VPN. Después añada la dirección a mano en cada dispositivo. La página Configuración
la muestra cuando los dos están desactivados, y la página Estado también, en
**Conectar un dispositivo**.

El descubrimiento local siempre está desactivado. Su puerto de difusión es fijo, habría conflictos
entre instancias y no sale de la red del contenedor.

## Estado

Después de la primera configuración, la página Estado tiene dos secciones sobre la
sincronización.

**Sincronización** muestra los avisos, después las carpetas, los dispositivos conectados y el
tamaño de los archivos sincronizados. No muestra ningún nombre de carpeta ni de dispositivo. Un
"-" significa que el valor se desconoce, por ejemplo cuando Syncthing está detenido.

**Conectar un dispositivo** muestra el ID de dispositivo y la dirección del servidor, los puertos
de sincronización y un enlace a la [Guía de usuario](user-guide.md).

| Aviso | Qué hacer |
| --- | --- |
| Syncthing no responde | Revise los registros. Mientras tanto no se muestra ningún otro aviso. |
| Los puertos de sincronización no están abiertos | Revise los registros. |
| Las carpetas no se sincronizan | Abra Syncthing para ver por qué. |
| Los archivos se perderán | Mueva la carpeta a `/var/syncthing/data` antes del siguiente reinicio. |
| El disco está casi lleno | Queda menos del 10% libre. Libere espacio o use un disco más grande. |
| Ningún dispositivo se ha conectado desde hace más de 7 días | Revise el cortafuegos y el router. |
| El dominio de usuarios ya no existe | Elija otro inicio de sesión en Configuración. |
| Nadie puede iniciar sesión en Syncthing | Establezca una contraseña para la cuenta admin en Configuración. |
| Esta instancia no tiene dirección web | Guarde de nuevo la configuración. |

También aparece un mensaje informativo cuando un dispositivo o una carpeta espera aprobación.
Acepte solo los dispositivos que conozca. Un dispositivo desconectado es normal y no genera ningún aviso.

## Carpetas

Cree las carpetas en la interfaz web de Syncthing. La ruta predeterminada es
`/var/syncthing/data/<folder>`. Mantenga todas las carpetas dentro de `/var/syncthing/data`.

El contenedor se crea de nuevo en cada arranque. Los archivos que estén en cualquier otra ruta se
pierden en el siguiente reinicio o actualización, y no están en la copia de seguridad.

## Copia de seguridad, restauración, clonación y traslado

La copia de seguridad siempre contiene:

- las claves del dispositivo, así una restauración conserva el ID de dispositivo
- la configuración: carpetas, dispositivos conocidos, ajustes de inicio de sesión
- la clave de API que usa el módulo

Los archivos sincronizados están en la copia cuando
**Incluir los archivos sincronizados en la copia de seguridad** está activado. Desactívelo cuando
los otros dispositivos tienen copias completas y el espacio de la copia importa.

La base de datos del índice nunca está en la copia de seguridad. Syncthing la reconstruye con un
análisis después de una restauración. También contiene las sesiones web, así que todos vuelven a
iniciar sesión después de una restauración. Después de un traslado o una clonación, una sesión ya
abierta sigue siendo válida en la copia, incluso cuando el inicio de sesión ha cambiado. Caduca 7
días después de su último uso.

| Operación | ID de dispositivo | Ruta web | Estado posterior |
| --- | --- | --- | --- |
| Restauración | Se conserva | Mismo nombre de host | Arrancada. Let's Encrypt desactivado: actívelo otra vez en Configuración. El origen sigue en ejecución, salvo que usted lo sustituya. |
| Traslado (clonación con sustitución) | Se conserva | Mismo nombre de host | Arrancada. Let's Encrypt desactivado. El origen se elimina. |
| Clonación | El mismo que el origen | Mismo nombre de host | Arrancada. Let's Encrypt desactivado. El origen sigue en ejecución. |

### Restauración

Con los archivos en la copia, las carpetas vuelven completas. Sin ellos, las carpetas vuelven
vacías y se llenan de nuevo desde los demás dispositivos. Los archivos que solo existían en este
nodo se pierden.

La copia conserva el inicio de sesión de su origen, incluso cuando el dominio de usuarios no
existe en el clúster. Syncthing se ejecuta y sincroniza, pero nadie puede iniciar sesión en la
interfaz web, ni siquiera `admin`. El inicio de sesión se abre por sí solo cuando vuelve el
dominio. Para iniciar sesión antes, cambie a la cuenta local `admin` en Configuración.

En Active Directory, el inicio de sesión puede seguir cerrado cuando el grupo permitido se crea
después del dominio, fuera de `CN=Users`. Guarde otra vez la configuración para abrirlo.

Un inicio de sesión local sin ninguna contraseña de admin conocida permanece cerrado: elija una
contraseña en Configuración. Una instancia restaurada, trasladada o clonada con la versión 0.0.5
o anterior indica que su contraseña está definida, incluso cuando nadie la conoce. El módulo no
puede distinguirla de una contraseña conocida. Active **Cambiar la contraseña de admin** en
Configuración y guarde una nueva.

Puede restaurar junto al origen en ejecución, sin sustituirlo. Los dos tienen el mismo nombre de
host, inicio de sesión e ID de dispositivo. Dos dispositivos con un mismo ID pueden perturbar la
sincronización, y la dirección web puede abrir cualquiera de los dos. Elija cuál conservar y
elimine el otro.

La restauración también funciona cuando otra aplicación usa el nombre de host. La dirección web
puede entonces abrir cualquiera de las dos, así que cambie el nombre de host de una de ellas.

Let's Encrypt funciona por nombre de host. Cuando dos rutas tienen el mismo nombre de host,
desactivar Let's Encrypt en una lo desactiva en las dos.

Una restauración instala la versión que hizo la copia de seguridad. Una copia hecha con la versión
0.0.5 o anterior todavía tiene las comprobaciones antiguas. Sin sustituir el origen, no se puede
restaurar en un nodo donde el origen u otra aplicación usa el nombre de host. Si falta el dominio
de usuarios, cambia el inicio de sesión a la cuenta local `admin`.

### Clonación

Una clonación es una copia de su origen: mismo nombre de host, inicio de sesión, ID de
dispositivo y archivos. Arranca de inmediato, y el origen sigue en ejecución. Dos dispositivos con
un mismo ID pueden perturbar la sincronización, y la dirección web puede abrir cualquiera de los
dos. Elija cuál conservar y elimine el otro.

La falta del dominio de usuarios o un nombre de host usado por otra aplicación no detienen la
clonación. Los efectos son los mismos que en una [restauración](#restauración).

### Traslado

Un traslado conserva el nombre de host, el inicio de sesión, el ID de dispositivo y los archivos,
y después elimina el origen.

La falta del dominio de usuarios o un nombre de host usado por otra aplicación no detienen el
traslado. Los efectos son los mismos que en una [restauración](#restauración).

## Desinstalación

```sh
remove-module --no-preserve syncthing1
```

Los puertos de sincronización se cierran en el cortafuegos. Los archivos del nodo se borran. Las
copias de los demás dispositivos permanecen.

## Solución de problemas

Lea los registros de la instancia:

```sh
api-server-logs logs -e module -n syncthing1
```

Compruebe los servicios:

```sh
runagent -m syncthing1 systemctl --user status syncthing.service syncthing-app.service
```

Aplique otra vez la configuración, por ejemplo después de una caída del dominio de usuarios:

```sh
runagent -m syncthing1 syncthing-apply-config
```

Lea el ID de dispositivo y los contadores:

```sh
api-cli run module/syncthing1/get-sync-status
```

Casos habituales:

- Un usuario del dominio no puede iniciar sesión: compruebe que el usuario está en el grupo
  permitido. En OpenLDAP, se rechaza a un miembro de un grupo anidado.
- La configuración muestra el inicio de sesión de dominio pero solo funciona la cuenta `admin`: el
  guardado falló mientras el dominio estaba caído, y se mantuvieron las reglas anteriores. Guarde
  otra vez cuando el dominio responda.
- Los dispositivos solo se conectan a través de un relé: redirija los puertos de sincronización en
  el router, o compruebe el cortafuegos del nodo con `firewall-cmd --info-service=syncthing1`.
- Una carpeta está vacía después de una actualización: estaba fuera de `/var/syncthing/data`.
