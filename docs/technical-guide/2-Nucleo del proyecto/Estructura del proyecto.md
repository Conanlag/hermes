# Núcleo del proyecto

## Estructura de archivos

Estructura actual de `/home/leo/tareas/proyecto/hermes/src/hermes`, revisada el **29 de noviembre de 2026**. Incluye fuentes, cabeceras, ejemplo de configuración, Makefile, ejecutable compilado y enlaces simbólicos. Se excluyen los archivos de respaldo de los árboles y las tablas de archivos.

Los enlaces simbólicos se muestran con `->`; el contenido de sus destinos se detalla más adelante.

```text
hermes/
├── Makefile
├── config -> /home/leo/.config/hermes
├── data -> /home/leo/.local/share/hermes/data
├── examples/
│   └── network/
│       └── network.json
├── hermes
├── include/
│   ├── cancel.h
│   ├── clean.h
│   ├── config.h
│   ├── data_paths.h
│   ├── event_log.h
│   ├── filter.h
│   ├── health.h
│   ├── help.h
│   ├── job.h
│   ├── job_presentation.h
│   ├── network.h
│   ├── network_access.h
│   ├── network_protocol.h
│   ├── network_remote.h
│   ├── network_status.h
│   ├── nlohmann/
│   │   └── json.hpp
│   ├── process.h
│   ├── recovery.h
│   ├── scheduler.h
│   ├── status.h
│   ├── storage.h
│   ├── terminal.colors.h
│   ├── timestamp.h
│   ├── validator.h
│   └── version.h
├── network -> /home/leo/.local/share/hermes/network
└── src/
    ├── cancel/
    │   └── cancel.cpp
    ├── clean/
    │   └── clean.cpp
    ├── config/
    │   ├── config.cpp
    │   └── config_update.cpp
    ├── events/
    │   └── event_log.cpp
    ├── filter/
    │   └── filter.cpp
    ├── health/
    │   └── health.cpp
    ├── help/
    │   └── help.cpp
    ├── job/
    │   ├── job.cpp
    │   └── presentation.cpp
    ├── main.cpp
    ├── network/
    │   ├── .gitkeep
    │   ├── access.cpp
    │   ├── client.cpp
    │   ├── protocol.cpp
    │   ├── remote.cpp
    │   ├── server.cpp
    │   ├── service_status.cpp
    │   └── setup.cpp
    ├── process/
    │   └── process.cpp
    ├── recovery/
    │   └── recovery.cpp
    ├── scheduler/
    │   └── scheduler.cpp
    ├── status/
    │   └── status.cpp
    ├── storage/
    │   └── storage.cpp
    ├── validator/
    │   └── validator.cpp
    └── version/
        └── version.cpp
```

## Archivos del núcleo y sus responsabilidades

Las rutas de esta sección son relativas a `src/hermes/`. `include/` contiene las interfaces y utilidades compartidas; `src/` contiene las implementaciones. El punto de entrada coordina los módulos mediante esas interfaces.

| Implementación | Cabeceras relacionadas | Responsabilidad actual |
| --- | --- | --- |
| `src/main.cpp` | Interfaces de los módulos | Inicializa configuración, red y datos; interpreta los comandos y deriva cada operación al módulo correspondiente. Al ejecutar sin argumentos en desarrollo también adapta los enlaces simbólicos. |
| `src/job/job.cpp` | `include/job.h` | Crea y admite Jobs, aplica concurrencia y capacidad de espera, conserva metadatos y deduplica solicitudes mediante `request_id`. |
| `src/job/presentation.cpp` | `include/job_presentation.h` | Presenta admisión, detalle y resumen de Jobs; convierte entre las representaciones `Job` y JSON para el CLI local y remoto. |
| `src/status/status.cpp` | `include/status.h` | Define la representación y conversión de los estados de los Jobs. |
| `src/filter/filter.cpp` | `include/filter.h` | Consulta el historial local por ID y filtra trabajos por los criterios admitidos. |
| `src/cancel/cancel.cpp` | `include/cancel.h` | Solicita o realiza la cancelación y comunica su resultado, incluido el control de propietario remoto. |
| `src/clean/clean.cpp` | `include/clean.h` | Gestiona la limpieza del historial y el cierre solicitado del scheduler. |
| `src/config/config.cpp` | `include/config.h` | Lee y valida la configuración general y aplica valores predeterminados cuando corresponde. |
| `src/config/config_update.cpp` | `include/config.h` | Inicializa y migra la configuración; valida y persiste cambios bajo `config.lock` mediante escritura atómica. |
| `src/events/event_log.cpp` | `include/event_log.h` | Escribe eventos estructurados en `events.jsonl` y ofrece las operaciones de consulta y seguimiento de la bitácora. |
| `src/health/health.cpp` | `include/health.h` | Construye el resumen de salud local, incluidos trabajos, scheduler, servicio de red y errores recientes, con salida de texto o JSON. |
| `src/help/help.cpp` | `include/help.h` | Muestra la ayuda y la sintaxis de los comandos. |
| `src/process/process.cpp` | `include/process.h` | Gestiona procesos hijos, espera, señales y terminación. |
| `src/recovery/recovery.cpp` | `include/recovery.h` | Revisa el estado persistido y reclasifica trabajos huérfanos o interrumpidos durante la recuperación. |
| `src/scheduler/scheduler.cpp` | `include/scheduler.h` | Mantiene el daemon y el pool de workers; toma Jobs pendientes, ejecuta procesos, supervisa su finalización y atiende cancelaciones. |
| `src/storage/storage.cpp` | `include/storage.h` | Serializa el acceso a `jobs.json` con `jobs.lock`, realiza reemplazos atómicos y recupera el almacenamiento. |
| `src/validator/validator.cpp` | `include/validator.h` | Valida comandos, programas, argumentos, identificadores y texto; clasifica errores para mostrar diagnósticos controlados. |
| `src/version/version.cpp` | `include/version.h` | Implementa la información de versión del programa. |
| `src/network/access.cpp` | `include/network_access.h` | Valida IPv4 y CIDR admitidos y comprueba el origen de una conexión contra `redes_permitidas`. |
| `src/network/client.cpp` | `include/network.h` | Resuelve el host IPv4 y envía solicitudes de ejecución, consulta, listado y cancelación; valida las respuestas. |
| `src/network/protocol.cpp` | `include/network_protocol.h` | Interpreta y valida el protocolo JSON delimitado por salto de línea y construye sus respuestas y errores. |
| `src/network/remote.cpp` | `include/network_remote.h` | Inicializa y carga `network.json`, asigna permisos y ejecuta las operaciones remotas sobre los Jobs del servidor. |
| `src/network/server.cpp` | `include/network.h` | Mantiene la escucha TCP, las conexiones no bloqueantes, los plazos de inactividad y el despacho de solicitudes al protocolo. |
| `src/network/service_status.cpp` | `include/network_status.h` | Registra la escucha activa bajo un bloqueo POSIX en `network-service.lock` y permite consultar su estado real. |
| `src/network/setup.cpp` | `include/network.h` | Implementa el asistente de red, conserva la configuración y prepara el script de proxy/firewall de Windows para WSL NAT. |
| `src/network/.gitkeep` | — | Archivo vacío de seguimiento de Git que permanece en el directorio de red. |

### Cabeceras con implementación en el propio archivo

| Cabecera | Función |
| --- | --- |
| `include/data_paths.h` | Resuelve las rutas de configuración, datos y red; inicializa los archivos de datos ausentes y actualiza los enlaces de desarrollo. |
| `include/timestamp.h` | Obtiene y formatea la fecha y hora utilizadas en los registros. |
| `include/terminal.colors.h` | Utilidades de salida y mensajes con color en terminal. |
| `include/nlohmann/json.hpp` | Dependencia externa header-only `nlohmann/json`, utilizada para persistencia, configuración y mensajes de red. |

### Compilación y ejemplo de red

`Makefile` descubre los fuentes con `find src -type f -name '*.cpp'` y los compila con `g++`, C++17, `-Wall`, `-Wextra`, `-Iinclude` y `-pthread`. El resultado es `src/hermes/hermes`, un ejecutable generado e ignorado por Git. No hay archivos objeto intermedios en esta construcción. La regla `all` ejecuta el binario sin argumentos después de compilar; `install` lo inicializa y copia a `$HOME/.local/bin/hermes`.

`examples/network/network.json` es una plantilla versionada para una prueba de red habilitada en loopback. Es distinta del archivo activo al que se accede mediante el enlace `network/network.json`. La inicialización normal crea la configuración de red del usuario con `habilitada: false` si todavía no existe.

## Enlaces simbólicos y rutas del usuario

Los tres enlaces de desarrollo son entradas del repositorio, no directorios físicos de datos dentro de `src/hermes/`. Git guarda el destino literal de cada enlace. En esta copia se observaron los siguientes destinos:

| Enlace desde la raíz del repositorio | Destino observado | Resolución utilizada por Hermes |
| --- | --- | --- |
| `src/hermes/config` | `/home/leo/.config/hermes` | `$XDG_CONFIG_HOME/hermes` si `XDG_CONFIG_HOME` contiene una ruta absoluta; en otro caso, `$HOME/.config/hermes`. |
| `src/hermes/data` | `/home/leo/.local/share/hermes/data` | `directorio_datos` de `config.json` cuando es válido; por defecto, `$HOME/.local/share/hermes/data`. |
| `src/hermes/network` | `/home/leo/.local/share/hermes/network` | `$HOME/.local/share/hermes/network`, independiente de `directorio_datos`. |

Al ejecutar el binario **sin argumentos** en la copia de desarrollo, `actualizarEnlacesDesarrollo()` adapta estos enlaces al usuario y a las rutas efectivas. Comprueba que junto al ejecutable existan `Makefile`, `include/` y `src/`; el binario instalado no crea enlaces en su carpeta de instalación. Si alguna ruta ya es un archivo o directorio real, se conserva y se informa el conflicto.

La inicialización normal crea los directorios y los archivos iniciales que faltan. No sobrescribe la configuración existente. `config.json` y `config.lock` pertenecen al directorio de configuración; no son archivos del directorio de datos actual. Si existe una configuración antigua en el directorio de datos predeterminado y falta la nueva, se usa para migrar su contenido al inicializar la configuración.

### Archivos de configuración

| Archivo bajo `config/` | Función |
| --- | --- |
| `config.json` | Configuración general: `directorio_datos`, `trabajos_maximos` (workers, 1–64; predeterminado 5), `max_cola` (espera adicional, 0–256; predeterminado 0), `interfaz`, `puerto` y `redes_permitidas`. |
| `config.lock` | Serializa la inicialización y los cambios concurrentes de configuración. |
| `config.json.tmp.*` | Temporales utilizados durante el reemplazo atómico; no son archivos permanentes requeridos. |

`hermes configmax <N>`, `hermes configmax --cola <M>` y la variante combinada actualizan la concurrencia y la espera mediante este módulo. El número de workers se aplica al iniciar el scheduler.

### Archivos de datos persistentes

| Archivo bajo `data/` | Función |
| --- | --- |
| `jobs.json` | Arreglo con historial y metadatos de cada Job: ID, programa, argumentos, estado, PID, tiempos, resultado, identificador de solicitud y propietario remoto cuando corresponde. |
| `jobs.lock` | Bloqueo con `flock` para serializar lecturas y modificaciones del almacenamiento. |
| `events.jsonl` | Bitácora de eventos estructurados, con un objeto JSON por línea. |
| `scheduler.lock` | Bloqueo exclusivo del scheduler; contiene el PID del daemon y se utiliza para detectar la instancia activa y solicitar su cierre. |
| `network-service.lock` | Registro de interfaz y puerto del servidor de red con bloqueo POSIX mientras vive el proceso. Su existencia por sí sola no indica que el servidor esté activo. |
| `jobs.json.tmp.*` | Temporales de escritura atómica; pueden quedar tras una interrupción y se contemplan en la recuperación. |

`jobs.json`, `jobs.lock` y `events.jsonl` se crean si faltan al inicializar los datos. Los registros de servicios se crean cuando las operaciones que los necesitan se ejecutan. Los archivos de bloqueo pueden permanecer después de detener los servicios.

### Archivos de red

| Archivo bajo `network/` | Función |
| --- | --- |
| `network.json` | Habilitación y permisos remotos: clientes por ID, direcciones IPv4, operaciones y programas. El asistente también conserva los datos de `servidor`, `equipos` y el ámbito de trabajos del acceso. |
| `network.lock` | Serializa las modificaciones del asistente a la configuración de red. |
| `setup-windows-<id>.ps1` | Script generado por equipo para preparar el proxy TCP y la regla de firewall en Windows con WSL NAT. |
| `*.setup-XXXXXX`, `.network-inicial-XXXXXX` | Patrones de temporales del guardado del asistente y de la creación inicial de la configuración; los caracteres finales se sustituyen por un sufijo único. |

## Contenido observado detrás de los enlaces

Los siguientes árboles enumeran los archivos actuales de los destinos de `config`, `data` y `network`, excluyendo los respaldos. El contenido puede variar según las operaciones realizadas en cada instalación.

### `config` → `/home/leo/.config/hermes`

```text
config/
├── config.json
└── config.lock
```

### `data` → `/home/leo/.local/share/hermes/data`

```text
data/
├── events.jsonl
├── jobs.json
├── jobs.lock
├── network-service.lock
└── scheduler.lock
```

### `network` → `/home/leo/.local/share/hermes/network`

```text
network/
├── network.json
├── network.lock
├── setup-windows-PC-B.ps1
└── setup-windows-PC-C.ps1
```

## Inspección de las rutas

Desde la raíz del repositorio se pueden comprobar los enlaces y listar sus destinos sin iniciar Hermes:

```bash
readlink src/hermes/config
readlink src/hermes/data
readlink src/hermes/network
ls -la src/hermes/config/
ls -la src/hermes/data/
ls -la src/hermes/network/
```

La barra final de `ls` permite inspeccionar el contenido del directorio de destino. Para consultar las rutas predeterminadas, sin depender de los enlaces de desarrollo:

```bash
ls -la "${XDG_CONFIG_HOME:-$HOME/.config}/hermes"
ls -la "$HOME/.local/share/hermes/data"
ls -la "$HOME/.local/share/hermes/network"
```

La primera ruta presupone que `XDG_CONFIG_HOME`, si está definido, es absoluto; de lo contrario Hermes usa `$HOME/.config`. La segunda es solo la ruta de datos predeterminada: si se configuró otro `directorio_datos`, debe inspeccionarse ese destino.

La resolución e inicialización de rutas está implementada en [data_paths.h](../../../src/hermes/include/data_paths.h); el arranque se coordina en [main.cpp](../../../src/hermes/src/main.cpp). Los procedimientos de red se detallan en [red setup](../../user-guide/red-setup.md) y [nombres de host](../../user-guide/red-nombres-host.md).
