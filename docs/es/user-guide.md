# Guía de usuario

[English](../user-guide.md) · [Français](../fr/user-guide.md) · **Español** · [Italiano](../it/user-guide.md) · [Deutsch](../de/user-guide.md)

Esta guía es para las personas que sincronizan sus archivos con el servidor Syncthing de su
empresa.

## Qué hace Syncthing

Syncthing mantiene la misma carpeta al día en varios dispositivos: su portátil, su ordenador de
sobremesa, su teléfono y el servidor de la empresa. Un archivo que usted cambia en un dispositivo
aparece en los demás. Cada dispositivo tiene una copia completa de la carpeta. Nada pasa por una
nube.

```mermaid
flowchart LR
    L["Your laptop"] <--> S["Company server<br/>always on"]
    P["Your phone"] <--> S
    D["Your desktop"] <--> S
```

El servidor está siempre encendido. Sus dispositivos se sincronizan con él aunque nunca estén
encendidos al mismo tiempo. El servidor también guarda una copia de sus archivos, y la
empresa la incluye en sus copias de seguridad.

Usos habituales:

- mantener igual su carpeta de trabajo en el portátil y en el ordenador de sobremesa
- enviar fotos y documentos desde el teléfono al servidor
- conservar en el servidor una copia de una carpeta de proyecto, con copia de seguridad cada noche

Syncthing no es un sitio web para compartir archivos. No hay ningún enlace que enviar a alguien
de fuera de la empresa, ni ninguna página web para abrir sus archivos: los archivos están en
carpetas normales de sus dispositivos.

## Cómo lo ejecuta su empresa

Su administrador eligió una de dos formas. Pregúntele cuál es la suya.

| | Servidor compartido | Su propio servidor |
| --- | --- | --- |
| Quién inicia sesión en la interfaz web del servidor | Solo el administrador | Usted, con su cuenta de la empresa |
| Quién añade sus dispositivos y carpetas | El administrador | Usted |
| Qué hace usted | Enviar su ID de dispositivo, aceptar el servidor y la carpeta | Todo lo que dice esta guía |

En un servidor compartido solo ve las carpetas compartidas con sus dispositivos. La carpeta de
otra persona nunca llega a sus dispositivos.

## Instalar Syncthing en su dispositivo

Descargue Syncthing desde [syncthing.net](https://syncthing.net/downloads/):

- Windows: Syncthing Windows Setup
- macOS: la aplicación Syncthing macOS
- Linux: el paquete de su distribución
- Android: la aplicación Syncthing-Fork

Abra la interfaz web de Syncthing en su dispositivo. En un ordenador es
[http://127.0.0.1:8384](http://127.0.0.1:8384). La primera vez, un mensaje propone definir un
usuario y una contraseña para ella: hágalo, porque si no cualquiera que use su ordenador podría
abrirla.

## Conectar su dispositivo al servidor

Cada dispositivo tiene un ID de dispositivo, un código largo como `HRC44AS-3VUMEZL-...`. Dos
dispositivos se conectan cuando cada uno conoce el ID del otro. Puede empezar por cualquiera de
los dos lados.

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

### 1. Copiar el ID de su dispositivo

En su dispositivo, abra **Acciones** y después **Mostrar ID**. Haga clic en **Copiar**.

![Mostrar ID en el dispositivo](../images/client-show-id.webp)

En un servidor compartido, envíe este ID a su administrador. En su propio servidor, guárdelo
para el paso 3.

### 2. Añadir el servidor en su dispositivo

Necesita el ID de dispositivo del servidor. El administrador lo encuentra en la página Estado de
la administración de NS8, o en **Acciones**, **Mostrar ID** de la interfaz web del servidor.

En su dispositivo, haga clic en **Añadir dispositivo remoto**. Pegue el ID del servidor y
póngale un nombre.

![Añadir el servidor en el dispositivo](../images/client-add-server.webp)

Abra la pestaña **Avanzado**. En **Direcciones**, deje `dynamic`: su dispositivo encuentra el
servidor mediante los servidores de descubrimiento públicos.

Si su administrador desactivó el descubrimiento, escriba en su lugar la dirección del servidor,
con el puerto de sincronización que le dé el administrador, por ejemplo
`tcp://sync.example.org:20011`. Puede dejar `dynamic` después.

![Dirección del servidor en el dispositivo](../images/client-server-address.webp)

Haga clic en **Guardar**.

### 3. Aceptar su dispositivo en el servidor

En un servidor compartido, este paso lo hace el administrador.

Inicie sesión en la interfaz web del servidor. Después de un minuto, un mensaje dice que su
dispositivo quiere conectarse. Haga clic en **Añadir dispositivo** y después en **Guardar**.

![El dispositivo pide conectarse](../images/server-new-device.webp)

Si no aparece ningún mensaje, añada el dispositivo a mano: **Añadir dispositivo remoto**, pegue
el ID del paso 1.

### 4. Compartir una carpeta con su dispositivo

En un servidor compartido, este paso lo hace el administrador.

En la interfaz web del servidor, haga clic en **Añadir carpeta**. Póngale una etiqueta.
Conserve la ruta que propone el servidor, dentro de `/var/syncthing/data`: una carpeta en otro
sitio se pierde cuando el servidor se reinicia.

![Añadir una carpeta en el servidor](../images/server-add-folder.webp)

Abra la pestaña **Compartir** y marque su dispositivo. Haga clic en **Guardar**.

![Compartir la carpeta con el dispositivo](../images/server-share-folder.webp)

### 5. Aceptar la carpeta en su dispositivo

En su dispositivo, un mensaje dice que el servidor quiere compartir una carpeta. Haga clic en
**Añadir**.

![El servidor ofrece una carpeta](../images/client-folder-offer.webp)

Elija dónde guardar la carpeta en su dispositivo y haga clic en **Guardar**.

![Elegir dónde guardar la carpeta](../images/client-accept-folder.webp)

La carpeta y el servidor muestran **Actualizado** cuando termina la primera sincronización.

![La carpeta está al día en el dispositivo](../images/client-synced.webp)

El servidor muestra el mismo estado.

![La carpeta está al día en el servidor](../images/server-synced.webp)

### Añadir otro dispositivo

Repita los mismos pasos con cada dispositivo: teléfono, ordenador de sobremesa. Cada dispositivo
se conecta al servidor, no a los demás. No hace falta que sus dispositivos estén encendidos al
mismo tiempo.

## Cuando el dispositivo no se conecta

- El dispositivo dice **Desconectado**: compruebe el ID del servidor y después la dirección en
  la pestaña **Avanzado**. En la red de una empresa, los puertos de sincronización pueden estar
  bloqueados: pregunte a su administrador.
- El servidor nunca ve su dispositivo: añada primero el servidor en su dispositivo, paso 2. Sin
  eso, el dispositivo nunca llama al servidor.
- La interfaz web del servidor rechaza una contraseña correcta: no está en el grupo permitido.
  Pregunte a su administrador.

## Conviene saber

- Borrar un archivo lo borra en todos los dispositivos. Para conservar copias antiguas, abra los
  ajustes de la carpeta en el servidor, pestaña **Versionado de archivos**, y elija
  **Papelera**.
- Si dos personas editan el mismo archivo al mismo tiempo se crea una copia con
  `sync-conflict` en el nombre. Conserve la buena y borre la otra.
- Los archivos que no quiera sincronizar nunca, como los archivos temporales, van en la pestaña
  **Patrones a ignorar** de la carpeta.
- Su sesión en la interfaz web del servidor permanece abierta mientras la usa. Termina después de
  7 días sin uso. Cierre la sesión en un ordenador compartido.
