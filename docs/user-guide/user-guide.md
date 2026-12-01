# GUÍA DE USUARIO: HERMES

## 1. Prerrequisitos

Antes de comenzar, asegúrate de contar con los siguientes requisitos:

* **Git**
* **Linux** o **WSL (Windows Subsystem for Linux)**
* **Ubuntu**, en caso de utilizar WSL
* **Make**
* **Visual Studio Code**, recomendado para trabajar con el código fuente

> **Nota:** Hermes está diseñado para ejecutarse en Linux. Si utilizas Windows, se recomienda utilizar Ubuntu mediante WSL.

### Verificar Ubuntu

Si utilizas WSL, puedes iniciar Ubuntu desde CMD o PowerShell:

```bash
ubuntu
```

Para comprobar la versión de Ubuntu:

```bash
lsb_release -a
```

### Verificar Git

Comprueba que Git esté instalado:

```bash
git --version
```

Si Git no está instalado:

```bash
sudo apt update
sudo apt install git
```

### Actualizar los paquetes de Ubuntu

Se recomienda actualizar la información de los paquetes antes de instalar las herramientas necesarias:

```bash
sudo apt update
```

### Instalar Make y herramientas de compilación

Instala `build-essential`, que incluye Make y otras herramientas necesarias para compilar el proyecto:

```bash
sudo apt install build-essential
```

Comprueba la instalación:

```bash
make --version
```

### Visual Studio Code

Si utilizas Visual Studio Code con WSL, puedes abrir el proyecto desde la carpeta correspondiente utilizando:

```bash
code .
```

---

## 2. Clonar el repositorio

Clona el repositorio de Hermes:

```bash
git clone https://github.com/Conanlag/hermes.git
```

Después, entra al directorio del proyecto:

```bash
cd hermes/src/hermes
```

Puedes verificar que te encuentras en la ubicación correcta con:

```bash
pwd
```

---

## 3. Compilación del proyecto

Una vez dentro del directorio `hermes`, utiliza el Makefile incluido en el proyecto.

### Compilar e instalar Hermes

Ejecuta:

```bash
make install
```

Este comando compila el proyecto y coloca el ejecutable en:

```text
~/.local/bin/hermes
```

La instalación se realiza dentro del directorio personal del usuario, por lo que **no es necesario utilizar `sudo`**.

### Limpiar la compilación

Para eliminar los archivos generados durante la compilación:

```bash
make clean
```

Después puedes volver a compilar utilizando:

```bash
make install
```

---

## 4. Configurar el PATH

Para poder ejecutar `hermes` desde cualquier directorio, es necesario que `~/.local/bin` se encuentre en el `PATH`.

Ejecuta:

```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

Estos comandos realizan lo siguiente:

* `echo ... >> ~/.bashrc` agrega permanentemente `~/.local/bin` al `PATH`.
* `source ~/.bashrc` recarga la configuración actual de la terminal para aplicar el cambio inmediatamente.

> **Nota:** Esta configuración solo necesita realizarse una vez.

Puedes comprobar que Hermes está disponible con:

```bash
which hermes
```

Deberías obtener una ruta similar a:

```text
/home/usuario/.local/bin/hermes
```

---

## 5. Ejecutar Hermes

Una vez instalado y configurado el `PATH`, Hermes puede ejecutarse desde cualquier directorio.

Para comprobar que la instalación funciona correctamente:

```bash
hermes --version
```

Si la instalación fue correcta, se mostrará la versión actual de Hermes.

---

## 6. Dónde se guardan los datos

Hermes inicializa los archivos que faltan al arrancar. No necesitas crearlos manualmente.

| Directorio | Contenido |
| --- | --- |
| `$HOME/.config/hermes` o `$XDG_CONFIG_HOME/hermes` si XDG es una ruta absoluta | `config.json` y `config.lock`: configuración y bloqueo de sus cambios. |
| `$HOME/.local/share/hermes/data` por defecto | `jobs.json`, `events.jsonl` y registros de servicios. `directorio_datos` permite elegir otro destino para los datos. |
| `$HOME/.local/share/hermes/network` | `network.json`, permisos remotos y archivos del asistente de red. No cambia al configurar otro directorio de datos. |

En desarrollo, `src/hermes/config`, `src/hermes/data` y `src/hermes/network` son enlaces a esas rutas. No borres ni edites manualmente los archivos de bloqueo para detener un servicio.

## 7. Resumen de comandos

Los ejemplos siguientes usan el ejecutable instalado `hermes`. Desde `src/hermes`, también puedes usar `./hermes`. Ejecuta Hermes como usuario normal, sin `sudo`.

| Comando | Para qué sirve |
| --- | --- |
| `hermes --help` | Muestra sintaxis, estados, ejemplos y códigos de salida. |
| `hermes --version` | Muestra la versión del binario que estás ejecutando. |
| `hermes job [--request-id <clave>] <programa> [args...]` | Crea un Job local y solicita su ejecución. |
| `hermes filter <id/status/programa> <valor>` | Consulta el historial local. Usa uno de los tres criterios, no el texto completo entre corchetes. |
| `hermes cancel <id>` | Cancela un Job local pendiente o solicita cancelar uno en ejecución. |
| `hermes configmax <N>` | Guarda el máximo de workers simultáneos, de 1 a 64. |
| `hermes configmax --cola <M>` | Guarda los cupos adicionales de espera, de 0 a 256. |
| `hermes configmax <N> --cola <M>` | Cambia ambos límites en una operación. |
| `hermes logs` | Sigue eventos nuevos de la instalación local hasta Ctrl+C. |
| `hermes health` | Muestra una consulta puntual de salud local. |
| `hermes health --json` | Devuelve el resumen de salud como JSON. |
| `hermes clean data` | Vacía el historial cuando no hay Jobs pendientes ni en ejecución. |
| `hermes clean scheduler` | Detiene ordenadamente el scheduler local. |
| `hermes red setup` | Prepara el servidor y registra el acceso de otro equipo. |
| `hermes red start` | Abre la escucha del servidor en primer plano. |
| `hermes red job <host> [--request-id <clave>] <programa> [args...]` | Envía un Job para ejecutarlo en el servidor indicado. |
| `hermes red filter <host> <id/status/programa> <valor>` | Consulta los Jobs del ámbito remoto autorizado. |
| `hermes red cancel <host> <id>` | Solicita cancelar un Job de ese ámbito en el servidor. |

En los ejemplos, **7 es un ID ilustrativo**: sustitúyelo por el `job ID` devuelto por tu envío. Es el ID del Job, no su PID. `192.168.1.83` es una IP privada de ejemplo: cámbiala por la dirección real de tu servidor.

### 7.1. Ayuda y versión

```bash
hermes --help
hermes --version
```

Empieza por `--help` si no recuerdas la sintaxis. Puedes comprobar qué instalación estás usando con `command -v hermes`; después de recompilar, reinstala con `make install` si quieres actualizar el ejecutable del PATH.

## 8. Crear, consultar y cancelar Jobs locales

### `hermes job`: enviar un programa

```bash
hermes job sleep 60
hermes job true
hermes job false
hermes job echo "Hola desde Hermes"
```

`sleep` permite observar un trabajo en ejecución; `true` termina con código 0 y `false` con código 1. Separa programa y argumentos: usa `hermes job sleep 60`, no `hermes job "sleep 60"`.

El comando muestra un ID y puede mostrar PID pendiente si el Job sigue en cola. Consulta después su estado: recibir un ID no significa que el programa haya terminado correctamente. Los Jobs no tienen terminal interactiva; su stdout se descarta y stderr se procesa para diagnóstico. Por eso el ejemplo de `echo` no promete mostrar su texto en pantalla.

Para repetir un envío sin crear otro Job, usa una clave estable:

```bash
hermes job --request-id estudio-local-01 sleep 60
hermes job --request-id estudio-local-01 sleep 60
```

Misma clave, programa y argumentos devuelven el mismo Job; cambiar el programa o los argumentos con esa clave se rechaza. La clave admite de 1 a 128 caracteres: letras, números, punto, guion, guion bajo y dos puntos. La deduplicación dura mientras exista su registro en el historial.

### `hermes filter`: consultar el resultado

```bash
hermes filter id 7
hermes filter programa sleep
hermes filter status QUEUED
hermes filter status RUNNING
hermes filter status SUCCEEDED
hermes filter status FAILED
hermes filter status CANCELED
hermes filter status INTERRUPTED
```

`id` muestra el detalle de un Job. `programa` y `status` muestran las coincidencias. Escribe los estados en mayúsculas y el programa tal como se envió: `sleep` y `/usr/bin/sleep` son valores distintos para este filtro.

| Estado | Cómo interpretarlo |
| --- | --- |
| `QUEUED` | Admitido y pendiente de ejecución. |
| `RUNNING` | Reservado o en ejecución bajo supervisión. |
| `SUCCEEDED` | Terminó normalmente con código 0. |
| `FAILED` | Falló el arranque, terminó con error o recibió una señal fatal sin ser una cancelación gestionada. |
| `CANCELED` | Cancelación aplicada. |
| `INTERRUPTED` | Se perdió o se interrumpió la supervisión; no se afirma que el programa haya terminado correctamente. |

### `hermes cancel`: cancelar por ID

```bash
hermes cancel 7
hermes filter id 7
```

Un Job en cola puede cancelarse sin ejecutarlo. Para uno que está ejecutándose, Hermes puede informar “Cancelación solicitada”; consulta de nuevo hasta comprobar el resultado. Si el programa no responde a SIGTERM, la cancelación puede tardar la gracia de cinco segundos antes de forzar su terminación. Un Job ya finalizado puede rechazar la cancelación.

## 9. Configurar concurrencia y espera

```bash
hermes configmax 3
hermes configmax --cola 2
hermes configmax 3 --cola 2
```

Con tres workers y dos cupos adicionales se admiten hasta cinco Jobs activos: hasta tres se ejecutan simultáneamente y el resto espera. Cuando se ocupa toda esa capacidad, una solicitud nueva se rechaza explícitamente. Los valores predeterminados son cinco workers y cero cupos adicionales.

Para quitar la espera adicional:

```bash
hermes configmax --cola 0
```

Guardar configuración no redimensiona un scheduler ya activo. Para aplicar un nuevo número de workers, espera a que terminen los Jobs que quieras conservar o acepta que el cierre los interrumpa, y ejecuta:

```bash
hermes clean scheduler
hermes job sleep 30
```

El segundo comando vuelve a iniciar el scheduler con la configuración vigente. Las operaciones de admisión leen los límites guardados; los workers activos mantienen el tamaño con que arrancaron hasta detenerlos.

## 10. Observar eventos y salud

### `hermes logs`: eventos nuevos en tiempo real

En una terminal:

```bash
hermes logs
```

Déjala abierta y, en otra terminal del mismo equipo y usuario, crea o cancela un trabajo:

```bash
hermes job --request-id observar-01 sleep 60
hermes cancel 7
```

Sustituye 7 por el ID del envío. La primera terminal muestra los eventos nuevos. **Ctrl+C termina el seguimiento**, sin cancelar los Jobs ni detener el scheduler. No reproduce todo el historial anterior ni muestra stdout completo de los programas.

Los eventos de trabajos enviados a otro equipo se observan ejecutando `hermes logs` **en el servidor**. Ejecutarlo en el cliente muestra los eventos de esa instalación local.

### `hermes health`: resumen puntual

```bash
hermes health
hermes health --json
hermes health --json > salud-hermes.json
```

Informa estado del scheduler y Hermes Red, dirección/puerto activos y configurados, conteos de Jobs en ejecución y espera y los últimos diez eventos ERROR. `--json` sirve para guardar o procesar el resumen.

La consulta termina por sí sola y no inicia ni detiene los servicios. Un servicio inactivo puede ser un resultado normal; si alguna fuente no está disponible, se informa y el comando devuelve 1. Si detecta RUNNING sin supervisor, avisa: consultar salud no recupera esos Jobs. Salud local tampoco confirma que otra PC pueda alcanzar el puerto.

## 11. Limpiar historial o detener el scheduler

### `hermes clean data`: vaciar historial

```bash
hermes health
hermes clean data
```

Vacía `jobs.json` **solo si no hay Jobs QUEUED ni RUNNING**. No elimina selectivamente un Job: limpia el historial completo en ese momento. Si todavía hay trabajos activos, espera su finalización o cancela los que corresponda antes de repetir la limpieza. Si el scheduler cayó, puede reconciliar estados antes de limpiar.

Al borrar registros también se pierden sus claves de deduplicación; reenviar después una clave eliminada puede crear un Job nuevo. Este comando no es una limpieza de `events.jsonl` ni desinstala Hermes.

### `hermes clean scheduler`: detener supervisión

```bash
hermes clean scheduler
hermes health
```

Espera el cierre ordenado del scheduler local. Los Jobs en ejecución se detienen y quedan como INTERRUPTED; los pendientes se conservan para un próximo arranque. No vacía el historial ni borra la configuración.

`hermes clean` necesita el objetivo `data` o `scheduler`. No hay un subcomando remoto de limpieza: para estas operaciones en PC A, ejecútalas en PC A. `clean scheduler` tampoco cierra la escucha de `red start`; son servicios distintos.

## 12. Hermes Red: preparar el servidor

**PC A es el servidor y ejecuta los trabajos; PC B es el cliente que los solicita.** Instala Hermes en ambos. El cliente no necesita iniciar su propio servidor ni preparar certificados.

En PC A:

```bash
hermes red setup
```

El asistente ayuda a identificar direcciones, registrar el otro equipo y revisar los cambios antes de guardarlos. En WSL NAT prepara un script para proxy y firewall de Windows; aplicar esos cambios solicita una autorización separada de Windows. El asistente no inicia el servidor.

Después, en PC A:

```bash
hermes red start
```

La terminal permanece ocupada atendiendo conexiones. Déjala abierta y usa otra terminal para `hermes logs` o `hermes health`. **Ctrl+C detiene esa escucha**; los trabajos ya aceptados siguen bajo el scheduler. Para volver a aceptar solicitudes, ejecuta `hermes red start` nuevamente. Reinicia la escucha después de cambiar su configuración o los permisos remotos.

Antes de enviar desde B, comprueba:

- La dirección indicada pertenece a PC A y es alcanzable desde B. Se admite IPv4 o un hostname que resuelva a IPv4; no uses `IP:puerto` como argumento host.
- Cliente y servidor tienen el mismo `puerto` configurado; el predeterminado es `45820` y estos comandos no tienen opción `--port`.
- PC A permite el origen TCP y tiene habilitadas las operaciones, programas y acceso del cliente. Estar en la misma LAN no concede permisos por sí solo.
- Las direcciones de acceso deben pertenecer a loopback, redes privadas RFC1918 o `100.64/10`; no se escucha en `0.0.0.0`.

Para el procedimiento completo consulta [red setup](red-setup.md), [configuración y diagnóstico WSL](red-wsl-pc-a-pc-b.md) y [usar nombres de host](red-nombres-host.md). En WSL NAT puede ser necesario autorizar el origen del proxy; los equipos detrás de ese acceso comparten permisos y ámbito de trabajos. La comunicación actual es TCP sin cifrado.

## 13. Enviar, consultar y cancelar desde el cliente

### `hermes red job`: ejecutar en PC A

Sintaxis:

```text
hermes red job <host> [--request-id <clave>] <programa> [argumentos...]
```

En PC B:

```bash
hermes red job 192.168.1.83 sleep 60
hermes red job 192.168.1.83 true
hermes red job 192.168.1.83 false
hermes red job 192.168.1.83 echo "Mensaje con espacios"
```

El host va **antes del programa**. El programa debe estar instalado y permitido en PC A; no se ejecuta en B y no se copia automáticamente ningún archivo del cliente. Un argumento que sea una ruta debe existir en el servidor. Las comillas agrupan un argumento; una tubería o redirección escrita fuera de comillas la interpreta tu terminal local, no el programa remoto.

Anota el ID de Job recibido y consulta su resultado. `PID: pendiente (en cola)` indica admisión pendiente de arranque, no un fallo de conexión.

Para un envío que podrías repetir:

```bash
hermes red job 192.168.1.83 --request-id envio-b-01 sleep 60
hermes red job 192.168.1.83 --request-id envio-b-01 sleep 60
```

La clave va **después del host y antes del programa**. Repetirla con el mismo programa y argumentos recupera el mismo Job dentro del ámbito autorizado mientras exista su registro. Si se corta la conexión antes de recibir respuesta, la ejecución podría haberse aceptado: usa la misma clave para recuperar la referencia, en vez de generar otro envío con otra clave.

### `hermes red filter`: consultar en PC A

Sintaxis:

```text
hermes red filter <host> <id|status|programa> <valor>
```

```bash
hermes red filter 192.168.1.83 id 7
hermes red filter 192.168.1.83 programa sleep
hermes red filter 192.168.1.83 status QUEUED
hermes red filter 192.168.1.83 status RUNNING
hermes red filter 192.168.1.83 status SUCCEEDED
hermes red filter 192.168.1.83 status FAILED
hermes red filter 192.168.1.83 status CANCELED
hermes red filter 192.168.1.83 status INTERRUPTED
```

Usa el ID que devolvió el servidor. Las consultas muestran los trabajos del ámbito remoto autorizado, no todo el historial ni los Jobs locales de B. Para ID se necesita permiso de consulta; para estado/programa, permiso de listado. Si hay varias páginas, el cliente las solicita automáticamente; no necesitas una opción de paginación.

### `hermes red cancel`: cancelar en PC A

```text
hermes red cancel <host> <id>
```

```bash
hermes red cancel 192.168.1.83 7
hermes red filter 192.168.1.83 id 7
```

Necesita permiso de cancelación y un Job del ámbito autorizado. Puede cancelar uno pendiente o solicitar detener uno en ejecución; consulta después el estado final. Un ID ajeno o inexistente puede responder NOT_FOUND; un trabajo terminado puede responder NOT_CANCELABLE.

Si `equipo-a` ya resuelve a la IPv4 del servidor, puedes usar el nombre en cualquiera de los tres comandos:

```bash
hermes red job equipo-a --request-id envio-b-02 sleep 60
hermes red filter equipo-a programa sleep
hermes red cancel equipo-a 7
```

El nombre es un ejemplo que debes configurar/resolver; `red setup` no crea automáticamente un hostname ni permite omitir el argumento host.

## 14. Dos flujos para practicar

### Flujo local

Abre `hermes logs` en una terminal y, en otra:

```bash
hermes job --request-id practica-local-01 sleep 60
hermes filter programa sleep
hermes filter id 7
hermes cancel 7
hermes filter id 7
hermes health
```

Reemplaza 7 por el ID del primer comando. Comprueba el estado final antes de ejecutar una limpieza opcional del historial.

### Flujo entre PC A y PC B

En A, prepara y deja la escucha abierta:

```bash
hermes red setup
hermes red start
```

En otra terminal de A, observa eventos:

```bash
hermes logs
```

En B, envía y administra el Job de A:

```bash
hermes red job 192.168.1.83 --request-id practica-red-01 sleep 60
hermes red filter 192.168.1.83 id 7
hermes red cancel 192.168.1.83 7
hermes red filter 192.168.1.83 id 7
```

Usa la IP real de A y el ID recibido. Para ver la salud de A ejecuta `hermes health` **en A**; en B ese comando informa únicamente sobre B.

## 15. Problemas frecuentes

| Situación | Qué revisar |
| --- | --- |
| `hermes` no se encuentra | PATH e instalación. Prueba `command -v hermes` o `./hermes` desde src/hermes. |
| Solicitud rechazada por capacidad | Hay demasiados Jobs activos para workers + cola. Consulta estado y espera o cancela los que corresponda. |
| Job FAILED después de recibir ID | Consulta por ID: programa/argumentos, código y diagnóstico en el equipo ejecutor. |
| `red job` no conecta | Host, resolución IPv4, servidor iniciado, puerto configurado en ambos equipos y firewall/proxy. |
| `UNAUTHORIZED` o `PROGRAM_NOT_ALLOWED` | Permisos del acceso, operación y programa en PC A; reiniciar escucha tras modificarlos. |
| No hay coincidencias al filtrar | Criterio, mayúsculas del estado, texto exacto del programa y ámbito remoto. Un filtro sin resultados puede terminar con código 0. |
| No se puede limpiar | Todavía hay trabajos QUEUED o RUNNING; la limpieza no es una orden de cancelación. |
| Logs no muestran eventos anteriores | El comando sigue eventos nuevos desde que se inicia; no reproduce todo el historial. |
| La nueva concurrencia no se aplica | El scheduler mantiene sus workers hasta detenerlo y arrancarlo de nuevo. |

La ayuda anuncia 0 para éxito y 1 para error del CLI; esos códigos son distintos del código de salida del programa ejecutado. Confirma siempre el estado del Job mediante `filter` o `red filter`, y revisa el mensaje además del código del comando.
