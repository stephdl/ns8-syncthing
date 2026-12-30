# ns8-syncthing

[English](README.md) · [Français](README.fr.md) · **Español** · [Italiano](README.it.md) · [Deutsch](README.de.md)

[Syncthing](https://syncthing.net) para [NethServer 8](https://github.com/NethServer/ns8-core).
Syncthing mantiene sincronizadas carpetas entre ordenadores, teléfonos y servidores, de igual a
igual y con cifrado. La instancia NS8 es un dispositivo siempre encendido con el que se
sincronizan los demás.

Una instancia es un dispositivo de Syncthing. Todos los que inician sesión en su interfaz web
ven todas sus carpetas y dispositivos, pero cada dispositivo solo recibe las carpetas que se
comparten con él. Ejecute una instancia compartida gestionada por informática, o una instancia
por persona o equipo: vea
[Dos formas de ejecutarlo](docs/es/admin-guide.md#dos-formas-de-ejecutarlo).

En la interfaz web se inicia sesión con una cuenta local `admin`, o con los miembros de un grupo
de un dominio de usuarios de NS8, OpenLDAP o Active Directory.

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

## Documentación

- [Guía de administración](docs/es/admin-guide.md): instalación, puertos de sincronización, modos
  de inicio de sesión, red, carpetas, copia de seguridad, restauración, clonación, solución de
  problemas.
- [Guía de usuario](docs/es/user-guide.md): para las personas que sincronizan sus archivos.
  Instalar un cliente, conectarlo al servidor, compartir una carpeta, con capturas de pantalla.
- [Arquitectura](docs/es/architecture.md): puertos, contenedor, unidades, volúmenes, flujo de la
  configuración, inicio de sesión LDAP, copia de seguridad, acciones.

## Inicio rápido

```sh
add-module ghcr.io/stephdl/syncthing:latest 1
```

Los archivos sincronizados pueden ir en un disco adicional del nodo, elegido durante la
instalación: vea la [Guía de administración](docs/es/admin-guide.md#disco-adicional).

El comando imprime el nombre de la instancia, por ejemplo `syncthing1`. Rellene la página
Configuración, o ejecute:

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

`admin_password` es obligatorio en la primera configuración en modo local. Omítalo después para
conservar la contraseña actual. Para el inicio de sesión de dominio, ponga `"auth_mode": "ldap"`,
un `user_domain` y un `allowed_group`, y omita `admin_password`.

La página Configuración muestra los dos puertos de sincronización. Rediríjalos en su router
cuando el nodo esté detrás de uno.

## Limitaciones conocidas

- Syncthing no tiene cuentas de usuario. Todos los que inician sesión en una instancia gestionan
  todas sus carpetas. En una instancia compartida, reserve el inicio de sesión a informática, o
  use una instancia por persona o equipo.
- Las carpetas deben permanecer en `/var/syncthing/data`. Los archivos que estén en otro sitio
  se pierden en el siguiente reinicio.
- En OpenLDAP solo pueden iniciar sesión los miembros directos del grupo permitido. Active
  Directory acepta grupos anidados.
- Una sesión web caduca después de 7 días sin uso. Cada petición la renueva, así que una sesión
  en uso sobrevive a la eliminación del usuario del grupo. Un reinicio no la termina.
- La restauración, la clonación y el traslado desactivan Let's Encrypt. Actívelo otra vez en
  Configuración.
- La restauración, la clonación y el traslado conservan el inicio de sesión de dominio, incluso
  cuando el dominio de usuarios no existe. Nadie puede iniciar sesión hasta que el dominio
  vuelva, o hasta que usted elija el inicio de sesión local en Configuración.
- Una clonación, o una restauración junto a su origen en ejecución, da dos instancias con un
  mismo ID de dispositivo, lo que puede perturbar la sincronización, y una misma dirección web,
  que puede abrir cualquiera de las dos. Conserve una y elimine la otra.

## Pruebas

Las pruebas de Robot Framework de [tests/](tests/) cubren la instalación, la actualización, los
inicios de sesión local y LDAP, la sincronización, la copia de seguridad, la restauración, la
clonación y el traslado.

El flujo de trabajo [Test module](.github/workflows/test-module.yml) las ejecuta en un nodo QEMU
después de cada publicación de imagen.

Las pruebas unitarias de [tests/unit/](tests/unit/) cubren el filtro de grupo LDAP, el inicio de
sesión de una copia, los eventos del dominio, las comprobaciones de la configuración, la lista de
exclusiones de la copia de seguridad, las reglas de contraseña, las reglas de la página
Configuración y del bloqueo de su nombre de host, las claves de traducción, y el estado de los
servicios y los avisos de la página Estado. Ejecútelas con `tests/unit/run.sh`: solo hace falta
podman. `tests/unit/run.sh ui` ejecuta solo las pruebas del código del navegador. El flujo de
trabajo [Publish images](.github/workflows/publish-images.yml) las ejecuta antes de construir las
imágenes.

## Traducciones

La interfaz está traducida al inglés, francés, italiano, alemán, español, portugués, portugués
de Brasil y euskera, en `ui/public/i18n/<lang>/translation.json`. Este README y las páginas
de `docs/` están traducidos al francés, español, italiano y alemán, en `README.<lang>.md` y
`docs/<lang>/`.
