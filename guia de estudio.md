# Guía de estudio de Hermes

Esta guía prepara a **cada integrante** para recibir al azar un requisito funcional, un requisito no funcional, un ADR, un módulo, un caso de prueba, un defecto, una modificación limitada o un incidente no anunciado. No se divide el conocimiento por integrante: todos deben poder recorrer el proyecto completo.

Base de revisión: copia de trabajo del **29 de noviembre de 2026**. Es una guía de defensa técnica, no una nueva acta de aceptación. Se inspeccionaron código, documentación, scripts y resultados existentes; **no se ejecutó la batería al redactarla**. Un resultado guardado pertenece a su fecha, commit, entorno y alcance. La documentación vigente se ha sincronizado con el código; los resultados históricos conservan sus salidas originales y su alcance se identifica expresamente.

## Índice de estudio

- [Cómo responder cualquier asignación](#cómo-responder-cualquier-asignación)
- [Mapa del funcionamiento actual](#mapa-del-funcionamiento-actual)
- [Recorridos resueltos para explicar sin memorizar](#recorridos-resueltos-para-explicar-sin-memorizar)
- [Glosario mínimo para la defensa](#glosario-mínimo-para-la-defensa)
- [Catálogo completo de requisitos funcionales](#catálogo-completo-de-requisitos-funcionales)
- [Catálogo completo de requisitos no funcionales](#catálogo-completo-de-requisitos-no-funcionales)
- [Los 17 ADR que pueden asignarse](#los-17-adr-que-pueden-asignarse)
- [Módulos: localizar, explicar y defender](#módulos-localizar-explicar-y-defender)
- [Catálogo de casos de prueba hasta TC-024](#catálogo-de-casos-de-prueba-hasta-tc-024)
- [Defectos e incidentes documentados](#defectos-e-incidentes-documentados)
- [Banco de modificaciones limitadas](#banco-de-modificaciones-limitadas)
- [Incidentes no anunciados: banco para el evaluador](#incidentes-no-anunciados-banco-para-el-evaluador)
- [Laboratorio y obtención de evidencia](#laboratorio-y-obtención-de-evidencia)
- [Preparación de cada integrante y simulacro completo](#preparación-de-cada-integrante-y-simulacro-completo)
- [Fuentes del proyecto para ampliar el estudio](#fuentes-del-proyecto-para-ampliar-el-estudio)
- [Control de cobertura de esta guía](#control-de-cobertura-de-esta-guía)

## Cómo responder cualquier asignación

1. **Comportamiento:** describir una entrada concreta, sus validaciones, el efecto esperado y lo que observa el usuario.
2. **Implementación:** abrir el archivo y la función responsable; seguir una llamada hasta almacenamiento, proceso o socket. Nombrar quién modifica el estado.
3. **Riesgo:** explicar al menos una carrera, límite, dependencia o modo de fallo real y la protección que existe, o la que falta.
4. **Evidencia:** mostrar la aserción de un script y el resultado pertinente; comprobar que ambos describen la misma versión y escenario. Si no existe evidencia suficiente, declararlo y proponer cómo obtenerla.
5. **Cambio o incidente:** delimitar alcance, preservar datos y procesos ajenos, definir resultado de aceptación, verificar la regresión relacionada y mostrar el diff o los datos de diagnóstico.

Una respuesta no termina en “está en este archivo” ni en “el caso dice PASS”: debe conectar **entrada → validación → operación → estado persistido → salida → evidencia**.

## Mapa del funcionamiento actual

Hermes es un gestor C++17 de Jobs para Linux/WSL. El CLI registra operaciones y un scheduler separado mantiene un pool de workers. La cola y el historial se representan en `jobs.json`; los workers reservan pendientes bajo almacenamiento protegido. `fork/execvp`, pipes, señales, grupos de procesos y `waitpid` permiten ejecutar y supervisar cada Job.

El servidor de red es otro proceso: `red start` escucha en primer plano y despacha solicitudes TCP/IPv4 con JSON delimitado por `\n`. Los trabajos remotos **se ejecutan en el scheduler del servidor**. No hay distribución a clientes ejecutores, TLS, UUID de instalación, descubrimiento automático ni emparejamiento autenticado. El servidor asigna permisos por la IP observada y limita consultas/cancelaciones al propietario remoto.

```text
CLI local → main/validator → dominio Job/cancel/filter → storage → jobs.json
                                      ↑                   ↑
Cliente remoto → TCP → server → protocol → remote          │
                                                          │
                         scheduler/workers → process → programa
                                      │
                                      └→ eventos → events.jsonl
```

### Estados que todos deben explicar

| Estado | Significado y transición relevante |
| --- | --- |
| QUEUED | Admitido y persistido; todavía no ejecutado. Se reserva para ejecución o se cancela sin lanzarlo. |
| RUNNING | Trabajo reservado/en curso bajo supervisión; puede existir una ventana de arranque antes de persistir toda la identidad del proceso. |
| SUCCEEDED | Terminación normal con código 0. |
| FAILED | Fallo de arranque, salida no cero o señal fatal no clasificada como cancelación gestionada. |
| CANCELED | Cancelación aplicada; puede tener código -9 si requirió SIGKILL. |
| INTERRUPTED | Se perdió la supervisión o no se puede establecer el resultado; la recuperación no afirma éxito ni reejecuta a ciegas. |

Concurrencia: `trabajos_maximos` vale 5 por defecto y admite 1–64; `max_cola` vale 0 y admite 0–256. La admisión limita `QUEUED + RUNNING` a la suma de ambos. La cantidad de workers se decide al arrancar el scheduler. El orden de reserva no garantiza orden de finalización con varios workers.

### Rutas y datos que deben localizarse

| Elemento | Ubicación/contrato |
| --- | --- |
| Configuración | `$XDG_CONFIG_HOME/hermes` si la variable es absoluta; en otro caso `$HOME/.config/hermes`. Contiene `config.json` y `config.lock`. |
| Datos | `directorio_datos` válido de la configuración o `$HOME/.local/share/hermes/data`. Contiene `jobs.json`, `jobs.lock`, `events.jsonl`, respaldo y registros de servicios. |
| Red | `$HOME/.local/share/hermes/network`, independiente de `directorio_datos`; contiene `network.json`, su lock y scripts del asistente. |
| Enlaces de desarrollo | `src/hermes/config`, `src/hermes/data`, `src/hermes/network`; se adaptan ejecutando el binario sin argumentos en desarrollo. |
| Historial | `jobs.json` es autoritativo para los Jobs; `events.jsonl` aporta trazabilidad. No intercambiarlos. |
| Servicios | `scheduler.lock` y `network-service.lock` deben interpretarse por su bloqueo activo, no por su mera existencia. |
| Propietario remoto | `tcp-<ambito_trabajos o id>`; el request_id persistido incorpora el propietario para separar deduplicación. |

Los respaldos sí se estudian aquí porque forman parte de recuperación; no se necesita enumerar copias personales ajenas al comportamiento del producto.

## Recorridos resueltos para explicar sin memorizar

### Crear un trabajo local y distinguir aceptación de ejecución

Ejemplo en datos propios: `job --request-id ejemplo-1 false`. `main` valida comando, identificador, programa y argumentos; carga capacidad; `crearJob` compara la clave con el historial y, si es nueva, comprueba la ocupación y persiste el Job QUEUED bajo `modificarJobsSeguros`. Si la clave ya existe con el mismo payload, devuelve ese Job; si cambió el payload, falla sin reemplazarlo.

El scheduler reserva un QUEUED, lo pasa a RUNNING y el worker inicia el proceso mediante `iniciarProceso`. `false` es un ejecutable válido: que devuelva 1 no lo vuelve una solicitud mal formada. `waitpid` permite clasificar su salida y persistir FAILED/código 1 con tiempo final. El retorno exitoso de la admisión, el ID del Job y su resultado final son tres datos distintos.

**Evidencia a mostrar:** entrada/ID de solicitud, Job persistido, transición y estado final. Abrir TC-001 para admisión, TC-003 para estados/tiempos y TC-018 para repetición de clave. Un programa inexistente sigue otro camino: error de arranque/exec, diagnóstico y FAILED, conservando la continuidad del scheduler.

### Saturar sin perder lo aceptado

Con `trabajos_maximos=3` y `max_cola=1`, lanzar trabajos suficientemente largos para observar tres procesos simultáneos. El cuarto se admite como QUEUED; la quinta solicitud se rechaza mientras los cuatro sigan activos. Al terminar uno, el pendiente puede arrancar. El conteo y la creación del registro pertenecen a la misma transacción protegida, por lo que dos solicitantes no pueden apropiarse del mismo cupo.

**Evidencia a mostrar:** configuración que cargó el scheduler, tres RUNNING, un QUEUED, ausencia de registro para la rechazada y evento de rechazo con capacidad/ocupación. TC-002 cubre espera real; TC-023 cubre competencia al límite. El orden de finalización depende de duración, scheduling y varios workers, aunque la selección de pendientes siga el orden persistido.

### Cancelar con carrera contra finalización

La validación rechaza un ID mal formado antes de consultar el dominio. `cancelarJobDetallado` comprueba existencia, propietario si es remoto y estado. Si está QUEUED puede quedar cancelado sin lanzar proceso; si está RUNNING se registra/atiende la petición y la supervisión gestiona señales y resultado. Si el trabajo terminó antes, la cancelación no debe regresarlo a un estado activo.

Con un programa que ignora SIGTERM, la política usa cinco segundos de gracia y después SIGKILL. La operación debe tratar los procesos del Job con su identidad/grupo, no un PID arbitrario leído de un archivo. Un SIGKILL provocado externamente no se clasifica automáticamente como la cancelación solicitada por Hermes.

**Evidencia a mostrar:** solicitud, estado final, código de salida, PID/grupo ya sin miembros vivos propios, continuidad de un testigo y bitácora. TC-005, TC-019 y TC-021 estudian ramas diferentes, por lo que uno no sustituye a los otros.

### Persistir y recuperar después de una caída

`modificarJobsSeguros` toma el mutex del proceso y `flock` en `jobs.lock`, lee, aplica la modificación y publica un JSON completo mediante un temporal exclusivo. La escritura sincroniza el archivo, conserva una versión válida anterior como respaldo, reemplaza mediante `rename` y sincroniza el directorio. Una lectora protegida debe observar un documento completo, no media escritura.

Al arrancar un nuevo scheduler con exclusividad, la recuperación verifica capacidades de identidad, almacenamiento y temporales. QUEUED y terminales conocidos se conservan; un RUNNING sin supervisor o un estado desconocido se clasifica de forma explícita. Si el proceso todavía existe, se comprueba identidad antes de señalarlo; un PID reciclado no se mata. Si principal está dañado y respaldo es válido, se recupera; si no hay fuente válida, no se inventa un historial vacío como si todo hubiera funcionado.

**Evidencia a mostrar:** principal y respaldo parseables cuando corresponda, temporales tratados, clasificación con motivo y ausencia de daño a un proceso testigo ajeno. TC-022 prueba estas ramas. No afirmar que SIGKILL cubre todos los fallos físicos de un disco o alimentación.

### Enviar por red y perder la respuesta

Una solicitud de diagnóstico válida tiene esta forma, seguida por un byte de salto de línea real:

```json
{"version":1,"request_id":"estudio-ping-1","operation":"ping","params":{}}
```

Para crear trabajo, una operación autorizada usa:

```json
{"version":1,"request_id":"estudio-red-1","operation":"submit","params":{"programa":"true","argumentos":[]}}
```

El servidor filtra IP de origen; el protocolo valida sobre, tipos, texto, versión y límites; `remote` comprueba permisos y usa la operación del dominio. La respuesta conserva versión y request_id e indica `ok` y `result` o `error`. Antes de disponer de un ID válido, un error de protocolo puede llevar `request_id: null`.

Si el cliente pierde la conexión después del guardado, el Job continúa en el scheduler del servidor aunque no haya recibido el ID de Job. Para recuperar la referencia puede repetir **la misma clave y el mismo payload** dentro del historial conservado; usar otra clave puede crear otro trabajo. TCP no hace transaccional la entrega de una respuesta junto con el efecto en disco.

**Evidencia a mostrar:** solicitud, respuesta o corte, propietario/request_id persistido, estado final y desenlace del servidor. TC-018 permite estudiar idempotencia y TC-010 el flujo remoto. Para el corte antes de recibir respuesta, revisar el código y documentar un ejercicio manual que distinga operación aceptada, rechazada y mensaje incompleto, sin atribuirle un TC de este catálogo.

### Observar salud y bitácora sin cambiar el sistema

`health` obtiene conteos, estado del scheduler y de la escucha y errores recientes. Un lock existente después de morir el proceso no basta para afirmar actividad: se consulta la exclusividad real. Una fuente ilegible o JSONL parcial debe reflejar advertencia o error controlado, sin arrancar servicios ni mutar Jobs para que la consulta “se vea bien”.

`logs` sigue eventos nuevos; el historial de Jobs sigue en `jobs.json`. Las entradas de bitácora se redactan antes de serializar, pero eso no oculta los argumentos reales de ejecución en el historial. La respuesta a “¿por qué falló?” debe comparar evento, estado y código, no usar el color de terminal como criterio de éxito.

**Evidencia a mostrar:** health de servicio activo/inactivo y fuentes dañadas en TC-013; para la redacción, revisar el logger y comprobar manualmente una asignación sensible y una bandera con argumento separado, usando datos ficticios. Un estado administrativo local correcto no demuestra que otra PC atraviese el firewall.

## Glosario mínimo para la defensa

| Término | Explicación aplicada a Hermes |
| --- | --- |
| Proceso/hilo | CLI, servidor, scheduler y programas son procesos; el pool del scheduler utiliza hilos workers dentro de su proceso. |
| fork/execvp | fork crea un hijo; execvp sustituye su programa por el solicitado usando un arreglo argv, con resolución PATH cuando corresponde. |
| waitpid | Recoge el resultado del hijo y evita dejar su entrada como zombie después de terminar. |
| Descriptor de archivo (FD) | Número con que un proceso accede a archivo, pipe o socket; debe cerrarse cuando deja de pertenecer a la operación. |
| Pipe | Canal de bytes entre extremos de lectura/escritura; Hermes lo usa para stderr del hijo. Si nadie drena, el escritor puede bloquearse. |
| dup2 | Conecta un descriptor con stdin/stdout/stderr; no crea por sí solo una terminal ni un archivo de captura. |
| O_CLOEXEC | Evita que el descriptor pase accidentalmente al programa ejecutado después de exec. |
| Grupo de procesos | Agrupa al Job y descendientes para control por señales; no es lo mismo que un único PID. |
| PID reciclado | El sistema puede reutilizar un número de proceso; Hermes contrasta boot_id, inicio y pertenencia antes de actuar sobre procesos persistidos. |
| PDEATHSIG | Señal que Linux entrega al hijo directo al morir su padre; no sustituye todo el tratamiento de grupos y descendientes. |
| Mutex/flock | Mutex serializa hilos del mismo proceso; flock sobre un archivo coordina también procesos diferentes que respetan ese contrato. |
| Transacción read-modify-write | Leer, decidir y escribir bajo la misma exclusión evita perder cambios o admitir por encima del límite. |
| rename atómico | Publica el nombre apuntando a un archivo completo en el mismo filesystem; la durabilidad requiere sincronizaciones adicionales. |
| fsync | Solicita sincronizar cambios del archivo o directorio al almacenamiento; tiene coste y puede fallar. |
| Idempotencia | Repetir una clave/payload ya registrados devuelve el mismo Job; la garantía depende de que ese registro siga existiendo. |
| Backpressure | Rechazo explícito al alcanzar capacidad; no es una cola infinita ni un bloqueo indefinido del solicitante. |
| Framing | Regla para reconocer fronteras de mensajes en un flujo TCP; Hermes usa salto de línea. |
| poll/no bloqueante | Permite atender varios sockets sin esperar a que uno tenga datos; no vuelve asíncronas las escrituras de disco del despachador. |
| CIDR | IP y longitud de prefijo que definen pertenencia a una red; /32 representa una dirección individual. |
| NAT/portproxy | Intermediación que puede ocultar la IP original; varios equipos pueden llegar a Hermes como el mismo gateway. |
| Autorización/autenticación | Autorizar decide qué operación está permitida; autenticar prueba identidad. La IP registrada actual no aporta autenticación criptográfica. |
| Fail-closed | Ante estado/identidad no verificable, no asumir éxito, no ejecutar a ciegas y no señalar procesos ajenos. |
| Evidencia histórica | Resultado de una fecha, código y entorno concretos; debe corresponder a las aserciones y alcance que se defienden hoy. |

## Catálogo completo de requisitos funcionales

Cada fila es una ficha de examen. Las referencias a TC llevan al catálogo de esta guía, donde se enlazan especificación, script y resultados. Un número sin ficha individual no se presenta como requisito inventado.

| Requisito y comportamiento que debe explicarse | Implementación que debe abrirse | Evidencia a contrastar | Riesgo/pregunta de defensa |
| --- | --- | --- | --- |
| [RF-01](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-01.job.md). Crear un Job válido con ID único y argumentos separados; la admisión y la ejecución son etapas diferentes. | [job.cpp](src/hermes/src/job/job.cpp), [main.cpp](src/hermes/src/main.cpp) | [TC-001](#tc-001) | No confundir el éxito del CLI con el resultado final del programa ni reutilizar IDs de un historial borrado. |
| [RF-02](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-02.validator.md). Rechazar comando, programa, ID, filtro y request_id inválidos con diagnóstico y código distinto de cero. | [validator.cpp](src/hermes/src/validator/validator.cpp), [main.cpp](src/hermes/src/main.cpp) | [TC-001](#tc-001), [TC-008](#tc-008) | Convertir antes de validar puede aceptar negativos, desbordamientos o texto de red mal formado. |
| [RF-03](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-03.cola-inicial.md). Con workers ocupados, admitir espera solo si max_cola lo permite; capacidad total = trabajos_maximos + max_cola. | [job.cpp](src/hermes/src/job/job.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp) | [TC-002](#tc-002) | Con max_cola=0 no existe cupo adicional de espera; una lectura fuera del bloqueo permitiría exceder la capacidad. |
| **RF-04**. La matriz reserva este ID sin descripción; no se localizó una especificación RF-04. | Sin implementación atribuible a una especificación vacía. | Sin caso específico acreditado; revisar la brecha indicada. | No asignarle un comportamiento inventado; solicitar definición y aceptación antes de implementarlo. |
| [RF-05](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-05.maximo-configurable.md). Configurar 1–64 workers, por defecto 5; un scheduler activo mantiene el tamaño con que arrancó. | [config.cpp](src/hermes/src/config/config.cpp), [config_update.cpp](src/hermes/src/config/config_update.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp) | [TC-002](#tc-002), [TC-013](#tc-013) | Cambiar config.json no redimensiona el pool activo; separar concurrencia y cola. |
| [RF-06](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-06.status.md). Explicar QUEUED, RUNNING, SUCCEEDED, FAILED, CANCELED e INTERRUPTED y quién persiste las transiciones. | [status.cpp](src/hermes/src/status/status.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp), [recovery.cpp](src/hermes/src/recovery/recovery.cpp) | [TC-003](#tc-003), [TC-022](#tc-022) | Un estado desconocido se trata como INTERRUPTED; no debe reencolarse automáticamente. |
| **RF-07**. Registrar recepción, inicio, terminación y código de salida cuando corresponda; la matriz define este ID aunque no tenga ficha individual. | [job.cpp](src/hermes/src/job/job.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp) | [TC-003](#tc-003), [TC-006](#tc-006) | Los campos pueden estar vacíos antes de la etapa correspondiente; no exigir código final a un Job todavía en cola. |
| [RF-08](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-08.consulta-id.md). Consultar un Job por su ID y distinguir ausencia de un error al leer los datos. | [filter.cpp](src/hermes/src/filter/filter.cpp), [job.cpp](src/hermes/src/job/job.cpp) | [TC-004](#tc-004) | La conversión de ID y los datos dañados pueden ocultar una consulta fallida. |
| [RF-09](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-09.filter.md). Filtrar por ID, estado o nombre exacto del programa persistido. | [filter.cpp](src/hermes/src/filter/filter.cpp), [validator.cpp](src/hermes/src/validator/validator.cpp) | [TC-004](#tc-004) | Una ruta absoluta y un nombre corto son textos diferentes; no atribuir normalización que el filtro no hace. |
| [RF-10](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-10.cancel.md). Cancelar QUEUED sin ejecutarlo y solicitar/gestionar la cancelación de RUNNING conservando a los demás Jobs. | [cancel.cpp](src/hermes/src/cancel/cancel.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp) | [TC-005](#tc-005), [TC-019](#tc-019), [TC-021](#tc-021) | La petición puede competir con la terminación natural; una solicitud de cancelación no garantiza efecto instantáneo. |
| [RF-11](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-11.stderr.md). Separar los canales del CLI; en los hijos actuales stdin/stdout van a /dev/null y stderr se captura por pipe. | [process.cpp](src/hermes/src/process/process.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp) | [TC-006](#tc-006) | No hay captura persistente completa de stdout ni sesión interactiva; la documentación de canales describe estas redirecciones. |
| [RF-12](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-12.persistencia-metadatos-resultados.md). Conservar metadatos y resultados en jobs.json mediante almacenamiento protegido y recuperable. | [storage.cpp](src/hermes/src/storage/storage.cpp), [job.cpp](src/hermes/src/job/job.cpp) | [TC-007](#tc-007), [TC-022](#tc-022) | TC-016 prueba saturación y no se usa como evidencia de persistencia. Su resultado Markdown histórico está identificado por alcance. |
| [RF-13](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-13.recuperacion-tras-reinicio.md). Al recuperar, conservar QUEUED y terminales y reclasificar RUNNING sin supervisor; verificar identidad antes de señalar procesos. | [recovery.cpp](src/hermes/src/recovery/recovery.cpp), [process.cpp](src/hermes/src/process/process.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp) | [TC-007](#tc-007), [TC-022](#tc-022) | Un PID puede reciclarse; matar por PID guardado sin boot_id/starttime/grupo puede afectar otro proceso. |
| [RF-14](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-14-Bitacora-de-eventos-y-errores.md). Registrar eventos JSONL con fecha, nivel, Job y contexto; el estado autoritativo sigue en jobs.json. | [event_log.cpp](src/hermes/src/events/event_log.cpp) | [TC-005](#tc-005), [TC-023](#tc-023) | El logger puede fallar o bloquear por disco/lock; un evento no reemplaza una transacción de Jobs. |
| **RF-15**. La matriz conserva este ID sin descripción ni ficha individual localizada. | Sin implementación atribuible a una especificación vacía. | Sin caso específico acreditado; revisar la brecha indicada. | No afirmar cobertura ni inferir que corresponde a una función vecina. |
| [RF-16](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-16.configuracion-de-interfaz.md). Separar configuración de datos y red; validar rutas, workers, cola, interfaz y puerto 1024–65535. | [config.cpp](src/hermes/src/config/config.cpp), [config_update.cpp](src/hermes/src/config/config_update.cpp) | [TC-013](#tc-013) | La lectura tolerante y la actualización estricta tienen contratos distintos; revisar la observación histórica de enteros unsigned extremos en TC-013, fuera de su alcance aceptado. |
| [RF-17](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-17.ayuda.md). Mostrar ayuda, versión, uso y códigos de salida 0/1 del CLI. | [help.cpp](src/hermes/src/help/help.cpp), [version.cpp](src/hermes/src/version/version.cpp), [main.cpp](src/hermes/src/main.cpp) | [TC-015](#tc-015) | Un mensaje correcto con código erróneo rompe scripts; no confundir códigos del CLI y del Job. |
| [RF-18](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-18.operaciones-remotas.md). Enviar, consultar, listar y cancelar Jobs propios en el servidor por TCP/IPv4 y JSON, sin TLS. | [client.cpp](src/hermes/src/network/client.cpp), [server.cpp](src/hermes/src/network/server.cpp), [remote.cpp](src/hermes/src/network/remote.cpp) | [TC-010](#tc-010) | La identidad depende de la IP observada; un proxy puede compartir permisos y propietario entre equipos. |
| [RF-19](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-19.semantica-local-remota.md). Reutilizar crearJob, cancelarJobDetallado y leerJobsSeguros en acceso local/remoto; conservar reglas del dominio. | [remote.cpp](src/hermes/src/network/remote.cpp), [job.cpp](src/hermes/src/job/job.cpp), [cancel.cpp](src/hermes/src/cancel/cancel.cpp) | [TC-001](#tc-001), [TC-004](#tc-004), [TC-005](#tc-005), [TC-010](#tc-010) | La forma de los errores y el alcance por propietario difieren entre interfaces; equivalencia no significa salida textual idéntica. |
| [RF-20](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-20.restriccion-redes-direcciones.md). Aplicar redes_permitidas al origen TCP mediante IPv4/CIDR válidos; registro de cliente y permisos son otra barrera. | [access.cpp](src/hermes/src/network/access.cpp), [server.cpp](src/hermes/src/network/server.cpp) | [TC-011](#tc-011) | Una conexión admitida puede recibir UNAUTHORIZED; en WSL NAT el origen visible puede ser el gateway. |
| [RF-21](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-21.protocolo-delimitado-errores.md). Delimitar JSON con salto de línea, acumular fragmentos, validar el sobre y devolver códigos propios. | [protocol.cpp](src/hermes/src/network/protocol.cpp), [server.cpp](src/hermes/src/network/server.cpp), [client.cpp](src/hermes/src/network/client.cpp) | Revisión de código y ejercicio manual; sin TC asignado dentro del alcance. | TCP no conserva mensajes; un recv puede contener medio sobre o varios. |
| [RF-22](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-22.desconexion-cliente.md). Tolerar FIN/RST/SIGKILL del cliente, liberar sockets y continuar atendiendo sin destruir Jobs aceptados. | [server.cpp](src/hermes/src/network/server.cpp), [client.cpp](src/hermes/src/network/client.cpp) | Revisión de código y ejercicio manual; sin TC asignado dentro del alcance. | Un corte puede ocurrir antes o después de persistir; los locks de disco siguen siendo bloqueantes. |
| [RF-23](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-23.rechazo-y-registro-de-solicitudes.md). Rechazar capacidad excedida antes de crear un Job y registrar motivo, ocupación y capacidad. | [job.cpp](src/hermes/src/job/job.cpp), [event_log.cpp](src/hermes/src/events/event_log.cpp) | [TC-023](#tc-023) | Medir y escribir en transacciones separadas permitiría sobre-admisión concurrente. |
| [RF-24](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-24.resumen-salud.md). health y health --json informan scheduler, escucha, conteos y diez errores recientes sin iniciar los servicios. | [health.cpp](src/hermes/src/health/health.cpp), [service_status.cpp](src/hermes/src/network/service_status.cpp), [event_log.cpp](src/hermes/src/events/event_log.cpp) | [TC-013](#tc-013) | Un archivo lock existente no prueba servicio activo; salud local no prueba accesibilidad LAN. |
| **RF-25**. Rechazar nuevas solicitudes al saturarse sin perder los trabajos ya aceptados; está descrito en la matriz. | [job.cpp](src/hermes/src/job/job.cpp) | [TC-016](#tc-016), [TC-023](#tc-023) | No demostrarlo con Jobs que terminan antes de saturar ni borrar el historial para forzar PASS. |
| [RF-26](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-26.cancelaciones-concurrentes.md). Serializar cancelaciones concurrentes y conservar un desenlace coherente y el JSON íntegro. | [cancel.cpp](src/hermes/src/cancel/cancel.cpp), [storage.cpp](src/hermes/src/storage/storage.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp) | [TC-017](#tc-017), [TC-019](#tc-019) | TC-017 y TC-019 tratan cancelaciones concurrentes; leer sus aserciones y distinguir los resultados históricos de otro alcance. |
| [RF-27](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-27.solicitudes-idempotentes.md). El mismo request_id y payload reutilizan un Job; cambiar programa/argumentos con la misma clave se rechaza. | [job.cpp](src/hermes/src/job/job.cpp), [storage.cpp](src/hermes/src/storage/storage.cpp) | [TC-018](#tc-018) | La deduplicación dura mientras existe el registro; no es una promesa de exactamente una ejecución para siempre. |
| [RF-28](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-28.estado-coherente-desconexion.md). Ante un corte, conservar lo aceptado, no mutar lo rechazado y dejar sin efecto lo incompleto; registrar el desenlace conocido. | [server.cpp](src/hermes/src/network/server.cpp), [protocol.cpp](src/hermes/src/network/protocol.cpp) | Revisión de código y ejercicio manual; sin TC asignado dentro del alcance. | La respuesta puede perderse después del efecto; no revertir un Job aceptado solo por no entregar la respuesta. |
| [RF-29](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-29.terminacion-inesperada.md). Interpretar waitpid para salida normal o señal fatal, registrar FAILED y liberar recursos del hijo. | [process.cpp](src/hermes/src/process/process.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp) | [TC-020](#tc-020) | No clasificar toda muerte por señal como cancelación ni confundir zombie con proceso vivo. |
| [RF-30](docs/technical-guide/2-Nucleo%20del%20proyecto/RF-30.escalamiento-cancelacion.md). Si el proceso ignora SIGTERM, esperar la gracia de cinco segundos y escalar a SIGKILL; cancelación forzosa queda CANCELED/-9. | [process.cpp](src/hermes/src/process/process.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp), [cancel.cpp](src/hermes/src/cancel/cancel.cpp) | [TC-021](#tc-021) | Señalar solo el líder puede dejar descendientes; verificar grupo e identidad. |

## Catálogo completo de requisitos no funcionales

Un RNF se demuestra bajo condiciones medibles: carga, entorno, límites y resultado. Las filas vacías de la matriz se conservan como huecos; una intención de diseño no equivale a medición.

| Requisito y comportamiento que debe explicarse | Implementación que debe abrirse | Evidencia a contrastar | Riesgo/pregunta de defensa |
| --- | --- | --- | --- |
| **RNF-01**. Construir y ejecutar bajo el Linux/WSL declarado. | [main.cpp](src/hermes/src/main.cpp), [process.cpp](src/hermes/src/process/process.cpp) | [TC-014](#tc-014) | La evidencia registrada prueba un entorno concreto; no toda distribución ni toda versión de WSL. |
| **RNF-02**. Repetir la construcción desde el mismo commit y toolchain con JSON incluido. | [Makefile](src/hermes/Makefile), [json.hpp](src/hermes/include/nlohmann/json.hpp) | [TC-014](#tc-014) | Dos clones del commit no incluyen cambios sin confirmar del árbol de trabajo. |
| **RNF-03**. Operar e instalar bajo usuario normal; el arranque rechaza geteuid()==0. | [main.cpp](src/hermes/src/main.cpp) | [TC-014](#tc-014) | Los cambios opcionales del firewall Windows requieren elevación propia; no equivalen a ejecutar Hermes como root. |
| [RNF-04](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-04-concurrencia-minima.md). Mantener al menos tres Jobs simultáneos con tres workers y carga suficiente. | [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp) | [TC-002](#tc-002) | El lanzamiento debe solaparse de verdad; tres Jobs históricos no prueban concurrencia. |
| [RNF-05](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-05-rendimiento-consulta.md). Consultar con al menos 100 Jobs en menos de un segundo, bajo el escenario medido. | [filter.cpp](src/hermes/src/filter/filter.cpp), [storage.cpp](src/hermes/src/storage/storage.cpp) | [TC-004](#tc-004) | TC-018 trata idempotencia; no usarlo para acreditar rendimiento actual. La matriz distingue la medición de programa del criterio de estado. |
| [RNF-06](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-06-capacidad-metadatos.md). Conservar metadatos de al menos 500 Jobs según la matriz. | [storage.cpp](src/hermes/src/storage/storage.cpp) | Sin caso específico acreditado; revisar la brecha indicada. | La matriz marca pendiente la evidencia de 500 registros; TC-018 actual prueba idempotencia y no acredita ese alcance. |
| [RNF-07](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-07-limite-concurrencia.md). No iniciar más procesos de trabajo simultáneos que workers configurados. | [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp), [job.cpp](src/hermes/src/job/job.cpp) | [TC-002](#tc-002), [TC-023](#tc-023), [TC-024](#tc-024) | Distinguir procesos de Job, hilos y descendientes creados por el propio programa. |
| [RNF-08](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-08.solicitudes-invalidas.md). Una entrada inválida no debe derribar el servicio ni impedir solicitudes posteriores. | [validator.cpp](src/hermes/src/validator/validator.cpp), [server.cpp](src/hermes/src/network/server.cpp), [protocol.cpp](src/hermes/src/network/protocol.cpp) | [TC-008](#tc-008) | Probar continuidad con una petición válida posterior, además del mensaje de error. |
| [RNF-09](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-09.aislamiento-fallos.md). El fallo de un Job no afecta a otros ni al scheduler. | [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp), [process.cpp](src/hermes/src/process/process.cpp) | [TC-008](#tc-008), [TC-020](#tc-020) | Un stderr voluminoso puede bloquear al hijo si el pipe no se drena. |
| [RNF-10](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-10-sin-running-tras-reinicio.md). Después de perder supervisión, no mostrar RUNNING obsoleto como si siguiera controlado. | [recovery.cpp](src/hermes/src/recovery/recovery.cpp), [status.cpp](src/hermes/src/status/status.cpp) | [TC-007](#tc-007), [TC-022](#tc-022) | El archivo de evidencia TC-007 mencionado por la matriz no está en esta copia; separar referencia y evidencia existente. |
| [RNF-11](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-11-escritura-atomica.md). Publicar JSON completo con temporal exclusivo, fsync, rename y sincronización del directorio. | [storage.cpp](src/hermes/src/storage/storage.cpp) | [TC-007](#tc-007), [TC-022](#tc-022) | Atomicidad de rename no basta para durabilidad ante caída; una prueba de SIGKILL no equivale a un corte físico de energía. |
| [RNF-12](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-12.no-escuchar-publicamente.md). Usar escucha predeterminada/fallback en loopback y fallar al no poder enlazar una interfaz válida o puerto ocupado. | [config.cpp](src/hermes/src/config/config.cpp), [server.cpp](src/hermes/src/network/server.cpp) | [TC-011](#tc-011) | No abrir 0.0.0.0 por comodidad: la validación actual restringe la interfaz y el filtro sigue siendo independiente. |
| [RNF-13](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-13.acceso-remoto-LAN-VPN.md). Limitar acceso a loopback, RFC1918 y 100.64/10, reglas autorizadas y permisos registrados. | [access.cpp](src/hermes/src/network/access.cpp), [server.cpp](src/hermes/src/network/server.cpp) | [TC-011](#tc-011), [TC-010](#tc-010) | Validar un rango VPN no demuestra que se haya ejecutado un túnel VPN. |
| [RNF-14](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-14.validacion-longitud-formato.md). Validar formato, UTF-8, NUL, profundidad, sobre y tamaño en ambos extremos: 16384 bytes de petición y 262144 de respuesta. | [protocol.cpp](src/hermes/src/network/protocol.cpp), [client.cpp](src/hermes/src/network/client.cpp), [server.cpp](src/hermes/src/network/server.cpp) | Revisión de código y ejercicio manual; sin TC asignado dentro del alcance. | La respuesta incluye su framing en el control del servidor; no intercambiar los topes ni ignorar la expansión al serializar JSON. |
| [RNF-15](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-15.registros-sin-secretos.md). Redactar secretos en eventos y controlar diagnósticos del parser sin alterar argumentos usados para ejecutar. | [event_log.cpp](src/hermes/src/events/event_log.cpp), [config.cpp](src/hermes/src/config/config.cpp), [remote.cpp](src/hermes/src/network/remote.cpp) | Revisión de código y ejercicio manual; sin TC asignado dentro del alcance. | jobs.json conserva valores reales; la redacción de bitácora no cifra datos ni cubre todos los textos mostrados en terminal. |
| [RNF-16](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-16-minimo-privilegio-amenazas.md). Mínimo privilegio y amenazas explícitas: usuario normal, argv directo y permisos de programa. | [main.cpp](src/hermes/src/main.cpp), [process.cpp](src/hermes/src/process/process.cpp), [remote.cpp](src/hermes/src/network/remote.cpp) | [TC-014](#tc-014) | No existe sandbox por Job. Autorizar bash/time puede permitir lanzar otros programas. |
| **RNF-17**. ID vacío en la matriz; no se localizó especificación concreta. | Sin implementación atribuible a una especificación vacía. | Sin caso específico acreditado; revisar la brecha indicada. | Registrar el hueco sin crear un requisito a partir del número. |
| [RNF-18](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-18.documentacion-interfaces-publicas.md). Documentar contratos del CLI, tipos públicos, argumentos, errores y efectos secundarios. | [help.cpp](src/hermes/src/help/help.cpp), [main.cpp](src/hermes/src/main.cpp) | [TC-015](#tc-015) | La ficha existente no enumera todas las ampliaciones actuales; revisar ayuda y cabeceras como contrato verificable. |
| **RNF-19**. ID vacío en la matriz; no se localizó especificación concreta. | Sin implementación atribuible a una especificación vacía. | Sin caso específico acreditado; revisar la brecha indicada. | No afirmar implementación ni cobertura. |
| [RNF-20](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-20-test-scripts.md). Mantener verificaciones automatizadas reproducibles en verif/scripts con evidencias rastreables. | [README.md](verif/scripts/README.md), [Makefile](src/hermes/Makefile) | [TC-001](#tc-001), [TC-013](#tc-013), [TC-014](#tc-014), [TC-024](#tc-024) | RNF-20 describe los scripts reales y la construcción separada. Revisar aislamiento y resultados del caso seleccionado. |
| **RNF-21**. Mensajes útiles para operación fallida, causa y acción cuando corresponda; la matriz lo relaciona con usabilidad. | [validator.cpp](src/hermes/src/validator/validator.cpp), [help.cpp](src/hermes/src/help/help.cpp), [main.cpp](src/hermes/src/main.cpp) | [TC-015](#tc-015) | Comprobar mensaje y código; no exponer secretos o excepciones crudas para dar más detalle. |
| [RNF-22](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-22-correlacion-solicitudes-trabajos-logs.md). Correlacionar request_id, job_id y eventos sin copiar identificadores rechazados. | [job.cpp](src/hermes/src/job/job.cpp), [event_log.cpp](src/hermes/src/events/event_log.cpp) | [TC-018](#tc-018) | El ID del Job y el ID de solicitud no son intercambiables; el remoto incorpora ámbito al identificador persistido. |
| **RNF-23**. La guía de uso debe permitir instalar, enviar y consultar sin asistencia. | [help.cpp](src/hermes/src/help/help.cpp), [main.cpp](src/hermes/src/main.cpp) | [TC-015](#tc-015), [TC-014](#tc-014) | La prueba automatizada no sustituye una observación real de usabilidad con un lector nuevo. |
| [RNF-24](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-24.mensajes-fragmentados-solicitudes-secuenciales.md). Aceptar mensajes fragmentados y varias solicitudes FIFO en una conexión; renovar inactividad al progresar. | [server.cpp](src/hermes/src/network/server.cpp), [client.cpp](src/hermes/src/network/client.cpp) | Revisión de código y ejercicio manual; sin TC asignado dentro del alcance. | No hay multiplexación; un error de framing cierra y descarta lo encadenado detrás; reintentos solo de paginación de lectura. |
| **RNF-25**. ID vacío en la matriz; no se localizó especificación concreta. | Sin implementación atribuible a una especificación vacía. | Sin caso específico acreditado; revisar la brecha indicada. | Solicitar definición antes de evaluar cumplimiento. |
| [RNF-26](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-26-demostracion-red-privada.md). Acreditar demostración por red privada; la política de código rechaza direcciones públicas. | [access.cpp](src/hermes/src/network/access.cpp), [config.cpp](src/hermes/src/config/config.cpp) | [TC-010](#tc-010), [TC-011](#tc-011) | La evidencia conjunta TC-010 acredita LAN reportada por el usuario, no VPN ni identidad criptográfica. |
| [RNF-27](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-27-consistencia-transiciones-concurrentes.md). Conservar transiciones coherentes y sin regresiones bajo solicitudes concurrentes. | [storage.cpp](src/hermes/src/storage/storage.cpp), [cancel.cpp](src/hermes/src/cancel/cancel.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp) | [TC-017](#tc-017), [TC-019](#tc-019), [TC-021](#tc-021) | Un Job terminal no debe volver a RUNNING por una cancelación tardía. |
| [RNF-28](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-28-persistencia-atomica-recuperable.md). Mantener persistencia atómica o recuperar el respaldo válido, limpiar temporales y fallar de forma explícita si no hay datos válidos. | [storage.cpp](src/hermes/src/storage/storage.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp) | [TC-022](#tc-022) | No reconstruir un historial vacío silenciosamente cuando tanto principal como respaldo están dañados. |
| [RNF-29](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-29-backpressure-limites-recursos.md). Aplicar rechazo al límite de admisión y permitir progreso al liberarse capacidad. | [job.cpp](src/hermes/src/job/job.cpp) | [TC-016](#tc-016), [TC-023](#tc-023) | Rechazar sin bloquear no elimina el coste de fsync ni la posible espera en flock. |
| [RNF-30](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-30-no-dejar-procesos-huerfanos.md). Evitar huérfanos mediante grupos, PDEATHSIG, identidad verificable y cierre coordinado. | [process.cpp](src/hermes/src/process/process.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp), [recovery.cpp](src/hermes/src/recovery/recovery.cpp) | [TC-020](#tc-020), [TC-022](#tc-022) | Un nieto puede sobrevivir al líder; no prometer control de programas que se separan deliberadamente de su grupo/sesión. |
| [RNF-31](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-31-recuperacion-correcta-trabajos.md). Recuperar QUEUED y terminales correctamente; RUNNING obsoleto y estado desconocido pasan a INTERRUPTED con motivo. | [recovery.cpp](src/hermes/src/recovery/recovery.cpp), [status.cpp](src/hermes/src/status/status.cpp) | [TC-022](#tc-022) | Ante identidad no verificable no señalar procesos ajenos ni asumir SUCCEEDED. |
| [RNF-32](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-32-compatibilidad-versionado.md). Aceptar versión de protocolo 1 y rechazar tipos/versiones incompatibles con código propio. | [protocol.cpp](src/hermes/src/network/protocol.cpp), [client.cpp](src/hermes/src/network/client.cpp) | Revisión de código y ejercicio manual; sin TC asignado dentro del alcance. | No existe negociación ni compatibilidad automática con una futura versión 2. |
| [RNF-33](docs/technical-guide/2-Nucleo%20del%20proyecto/RNF-33-liberacion-recursos-estres.md). Recuperar recursos después de estrés: RSS, FDs, sockets, procesos y temporales dentro de límites del escenario. | [server.cpp](src/hermes/src/network/server.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp) | [TC-024](#tc-024) | Las cifras históricas dependen de carga y plataforma; no garantizan ausencia de fuga para carga ilimitada. |

### Alcance y trazabilidad que deben poder defenderse

- Los IDs sin definición continúan pendientes; esta actualización no crea requisitos ni completa las filas vacías de la matriz.
- TC-018 corresponde a idempotencia y TC-017 a cancelaciones concurrentes. TC-004 mide consultas por programa con 100 Jobs; no se atribuye a TC-018 evidencia de rendimiento/capacidad.
- Los resultados históricos de TC-016 (persistencia) y TC-017 (idempotencia) están identificados como escenarios anteriores; no acreditan los scripts actuales de esos números.
- La configuración tiene su propio directorio; los pendientes viven en jobs.json y los workers ejecutan concurrentemente. Los Jobs tienen stdin/stdout en /dev/null y stderr en pipe.
- Las interfaces y direcciones de acceso admitidas son loopback, RFC1918 y 100.64/10. No hay excepción pública /32 ni escucha válida en 0.0.0.0.
- Las pruebas se ejecutan por script en verif/scripts; el Makefile no define un objetivo de pruebas. Revisar aislamiento, cleanup y código de salida de cada caso.
- TC-010 conserva su revisión conjunta local/LAN, con códigos 3 y SKIP de las variantes individuales; no acredita VPN.

## Los 17 ADR que pueden asignarse

Para cada decisión explicar problema, alternativa descartada, compromiso asumido y vigencia. Una decisión histórica puede necesitar reconciliarse con una posterior o con el código.

| ADR y decisión | Código/evidencia | Riesgo, vigencia y pregunta de defensa |
| --- | --- | --- |
| [ADR-001](docs/desicions/ADR-001-Lenguaje.md). C++ y API POSIX frente a un lenguaje de mayor nivel. | [process.cpp](src/hermes/src/process/process.cpp); [TC-014](#tc-014), [TC-020](#tc-020) | Control de recursos implica revisar RAII, errores, descriptores y carreras; el texto original promete pruebas futuras, el código actual aporta la realización. |
| [ADR-002](docs/desicions/ADR-002-Plataforma.md). Linux dentro de WSL2 como entorno de desarrollo/ejecución frente a VM o instalación nativa. | [process.cpp](src/hermes/src/process/process.cpp), [setup.cpp](src/hermes/src/network/setup.cpp); [TC-014](#tc-014), [TC-010](#tc-010) | WSL NAT y mirrored tienen recorridos distintos; un build en WSL no acredita toda la red Windows. |
| [ADR-003](docs/desicions/ADR-003-Entorno.md). Make y g++ frente a compilación manual o CMake. | [Makefile](src/hermes/Makefile); [TC-014](#tc-014) | ADR-003 identifica Make y g++ como entorno; abrir el Makefile para revisar objetivos y flags realmente disponibles. |
| [ADR-004](docs/desicions/ADR-004-Modulos.md). Cabeceras en include y responsabilidades separadas bajo src. | [main.cpp](src/hermes/src/main.cpp); [TC-014](#tc-014) | ADR-004 describe los módulos actuales; Estructura del proyecto.md mantiene el inventario y los tres enlaces de desarrollo. |
| [ADR-005](docs/desicions/ADR-005-Persistencia.md). Persistencia JSON frente a base de datos o memoria volátil. | [storage.cpp](src/hermes/src/storage/storage.cpp); [TC-007](#tc-007), [TC-022](#tc-022) | JSON completo simplifica inspección pero reescribe el historial y requiere locks, respaldo y reemplazo atómico; configuración ya está separada de datos. |
| [ADR-006](docs/desicions/ADR-006-Procesos.md). Job separa la solicitud y metadatos del detalle de ejecución del proceso. | [job.cpp](src/hermes/src/job/job.cpp); [TC-001](#tc-001), [TC-003](#tc-003) | ADR-006 describe la firma y ciclo actuales; job.h es la definición completa de PID, tiempos, resultado y request_id. |
| [ADR-007](docs/desicions/ADR-007-Commits.md). Convención de mensajes de commit por prefijo frente a mensajes sin clasificación. | `git log --oneline` y `git diff`; [ADR-007-Commits.md](docs/desicions/ADR-007-Commits.md); [TC-014](#tc-014) | Es una decisión de colaboración; su evidencia es git log/diff y revisión, no un supuesto efecto en tiempo de ejecución. |
| [ADR-008](docs/desicions/ADR-008-Max-Queue.md). Rechazo explícito al límite de capacidad frente a admitir indefinidamente. | [job.cpp](src/hermes/src/job/job.cpp); [TC-016](#tc-016), [TC-023](#tc-023) | Su fórmula original workers=capacidad quedó sustituida por ADR-017; max_cola=0 conserva el comportamiento histórico. |
| [ADR-009](docs/desicions/ADR-009-Gestion-Queue.md). Intención FIFO frente a otra política de selección. | [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp), [storage.cpp](src/hermes/src/storage/storage.cpp); [TC-002](#tc-002) | La cola persistente se reserva desde JSON con varios workers. No afirmar que coinciden llegada, inicio y finalización. |
| [ADR-010](docs/desicions/ADR-010-IPC.md). Pipes anónimos, fork/exec y waitpid frente a FIFOs, memoria compartida o sockets Unix. | [process.cpp](src/hermes/src/process/process.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp); [TC-006](#tc-006), [TC-020](#tc-020) | El pipe se crea antes de fork para heredarse. Drenarlo durante la supervisión evita bloqueo por stderr. |
| [ADR-011](docs/desicions/ADR-011-Recuperacion-de-datos.md). Recuperación con exclusividad, validación de identidad y clasificación explícita. | [recovery.cpp](src/hermes/src/recovery/recovery.cpp), [process.cpp](src/hermes/src/process/process.cpp); [TC-007](#tc-007), [TC-022](#tc-022) | Nunca matar un PID reciclado ni convertir falta de supervisión en éxito; conserva terminales y pendientes válidos. |
| [ADR-012](docs/desicions/ADR-012-Atomicidad.md). Transacción read-modify-write protegida y publicación atómica. | [storage.cpp](src/hermes/src/storage/storage.cpp); [TC-022](#tc-022), [TC-023](#tc-023) | El mutex solo cubre hilos del mismo proceso; flock cubre procesos. fsync del archivo y del directorio atienden durabilidad. |
| [ADR-013](docs/desicions/ADR-013-Politicas-de-concurrencia.md). Pool limitado, reserva protegida y coordinación de cancelación/cierre. | [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp), [cancel.cpp](src/hermes/src/cancel/cancel.cpp); [TC-002](#tc-002), [TC-005](#tc-005), [TC-019](#tc-019), [TC-021](#tc-021) | Lock y orden de adquisición afectan liveness; no ejecutar el programa externo manteniendo bloqueado el historial. |
| [ADR-014](docs/desicions/ADR-014-Bitacora-de-eventos.md). Bitácora JSONL append-only separada de jobs.json. | [event_log.cpp](src/hermes/src/events/event_log.cpp); | No hay rotación automática; un error de bitácora no debe reinterpretar el resultado del dominio. La redacción no elimina secretos de jobs.json. |
| [ADR-015](docs/desicions/ADR-015-Config-Queue.md). Configurar capacidad y cargar workers al arrancar. | [config.cpp](src/hermes/src/config/config.cpp), [config_update.cpp](src/hermes/src/config/config_update.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp); [TC-002](#tc-002), [TC-013](#tc-013) | Su punto de admisión se sustituye por ADR-017; reiniciar el scheduler aplica tamaño nuevo y debe hacerse controlando sus trabajos. |
| [ADR-016](docs/desicions/ADR-016-Red-propuesta.md). Servidor ejecutor central con TCP/JSON y permisos por IPv4. | [server.cpp](src/hermes/src/network/server.cpp), [remote.cpp](src/hermes/src/network/remote.cpp), [client.cpp](src/hermes/src/network/client.cpp); [TC-010](#tc-010), [TC-011](#tc-011) | No hay TLS, UUID ni distribución a clientes; detrás de NAT varios equipos pueden compartir ámbito. |
| [ADR-017](docs/desicions/ADR-017-Cola-Espera.md). Separar workers y cupos de espera: admisión = trabajos_maximos + max_cola. | [job.cpp](src/hermes/src/job/job.cpp), [config_update.cpp](src/hermes/src/config/config_update.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp); [TC-002](#tc-002), [TC-013](#tc-013), [TC-023](#tc-023) | Sustituye admisión de ADR-008 y punto 1 de ADR-015. Cola mayor aumenta espera; cero conserva rechazo al ocupar workers. |

La plantilla [ADR-XXX-TEMPLATE.md](docs/desicions/ADR-XXX-TEMPLATE.md) sirve para redactar nuevas decisiones; no es un ADR funcional adicional. Al recibir ADR-008 o ADR-015, abrir también ADR-017 antes de explicar la fórmula vigente.

## Módulos: localizar, explicar y defender

Las funciones citadas existen en el archivo enlazado; algunas son auxiliares internas y no API pública. Explicar entradas, salidas, efectos y quién las llama. Cabeceras definen contratos; el `.cpp` permite seguir el comportamiento.

### Módulo `main`

- **Abrir:** [main.cpp](src/hermes/src/main.cpp). Localizar `main`.
- **Explicar:** Inicializa configuración, red y datos; interpreta los comandos y deriva cada operación al módulo correspondiente. Al ejecutar sin argumentos en desarrollo también adapta los enlaces simbólicos.
- **Riesgo:** Iniciar/validar no es ejecutar el Job; revisar rutas antes de cualquier efecto y distinguir código de CLI de código de proceso.
- **Evidencia y práctica:** [TC-001](#tc-001), [TC-013](#tc-013), [TC-015](#tc-015). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `job/job`

- **Abrir:** [job.cpp](src/hermes/src/job/job.cpp). Localizar `crearJob`, `esperarInicioJob`, `obtenerJobPorId`.
- **Explicar:** Crea y admite Jobs, aplica concurrencia y capacidad de espera, conserva metadatos y deduplica solicitudes mediante `request_id`.
- **Riesgo:** Deduplicar y comprobar capacidad dentro de la misma transacción; esperar al scheduler desde el hilo de red bloquearía otras conexiones.
- **Evidencia y práctica:** [TC-001](#tc-001), [TC-002](#tc-002), [TC-018](#tc-018), [TC-023](#tc-023). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `job/presentation`

- **Abrir:** [presentation.cpp](src/hermes/src/job/presentation.cpp). Localizar `mostrarAdmisionJob`, `mostrarDetalleJob`, `mostrarResumenJob`, `jobDesdeJson`, `jsonDesdeJob`.
- **Explicar:** Presenta admisión, detalle y resumen de Jobs; convierte entre las representaciones `Job` y JSON para el CLI local y remoto.
- **Riesgo:** PID 0 significa pendiente; formato y capitalización de salida pueden romper consumidores y scripts históricos.
- **Evidencia y práctica:** [TC-004](#tc-004). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `status/status`

- **Abrir:** [status.cpp](src/hermes/src/status/status.cpp). Localizar `statusToString`, `statusDesdeTexto`, `statusEsTextoConocido`.
- **Explicar:** Define la representación y conversión de los estados de los Jobs.
- **Riesgo:** No convertir un texto desconocido a QUEUED; evitar reejecución accidental.
- **Evidencia y práctica:** [TC-003](#tc-003), [TC-022](#tc-022). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `filter/filter`

- **Abrir:** [filter.cpp](src/hermes/src/filter/filter.cpp). Localizar `filtrarPorId`, `filtrarPorStatus`, `filtrarPorPrograma`.
- **Explicar:** Consulta el historial local por ID y filtra trabajos por los criterios admitidos.
- **Riesgo:** Una lectura fallida no es lista vacía; programa se compara por su texto persistido.
- **Evidencia y práctica:** [TC-004](#tc-004). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `cancel/cancel`

- **Abrir:** [cancel.cpp](src/hermes/src/cancel/cancel.cpp). Localizar `cancelarJobDetallado`, `cancelarJob`.
- **Explicar:** Solicita o realiza la cancelación y comunica su resultado, incluido el control de propietario remoto.
- **Riesgo:** No señalar procesos ajenos; validar propietario remoto y preservar estados terminales.
- **Evidencia y práctica:** [TC-005](#tc-005), [TC-019](#tc-019), [TC-021](#tc-021). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `clean/clean`

- **Abrir:** [clean.cpp](src/hermes/src/clean/clean.cpp). Localizar `limpiarDatos`.
- **Explicar:** Gestiona la limpieza del historial y el cierre solicitado del scheduler.
- **Riesgo:** Limpiar historial y detener scheduler son operaciones distintas; no borrar trabajos activos para ocultar errores.
- **Evidencia y práctica:** [TC-016](#tc-016), [TC-022](#tc-022). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `config/config`

- **Abrir:** [config.cpp](src/hermes/src/config/config.cpp). Localizar `cargarConfiguracion`, `interfazValida`, `directorioDatosValido`.
- **Explicar:** Lee y valida la configuración general y aplica valores predeterminados cuando corresponde.
- **Riesgo:** Lectura tolerante no equivale a aceptar una actualización inválida; revisar comparaciones signed/unsigned ante entradas extremas.
- **Evidencia y práctica:** [TC-011](#tc-011), [TC-013](#tc-013). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `config/config_update`

- **Abrir:** [config_update.cpp](src/hermes/src/config/config_update.cpp). Localizar `inicializarConfiguracion`, `actualizarConfiguracion`, `establecerTrabajosMaximos`, `establecerMaxCola`.
- **Explicar:** Inicializa y migra la configuración; valida y persiste cambios bajo `config.lock` mediante escritura atómica.
- **Riesgo:** Validar todas las claves antes de guardar; conservar propiedades no modificadas bajo config.lock.
- **Evidencia y práctica:** [TC-013](#tc-013). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `events/event_log`

- **Abrir:** [event_log.cpp](src/hermes/src/events/event_log.cpp). Localizar `log_event`, `log_event_system`, `redactarTexto`, `redactarContexto`, `detalleSeguro`, `watch_logs`, `recent_errors`.
- **Explicar:** Escribe eventos estructurados en `events.jsonl` y ofrece las operaciones de consulta y seguimiento de la bitácora.
- **Riesgo:** Sin rotación crece el archivo; fsync/flock cuestan tiempo; no volcar argumentos sensibles en un error nuevo.
- **Evidencia y práctica:** Revisión de código y ejercicio manual; sin TC asignado dentro del alcance. Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `health/health`

- **Abrir:** [health.cpp](src/hermes/src/health/health.cpp). Localizar `mostrarSalud`, `schedulerActivo`.
- **Explicar:** Construye el resumen de salud local, incluidos trabajos, scheduler, servicio de red y errores recientes, con salida de texto o JSON.
- **Riesgo:** Debe observar sin iniciar servicios ni arreglar datos; mostrar advertencias ante fuentes dañadas.
- **Evidencia y práctica:** [TC-013](#tc-013). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `help/help`

- **Abrir:** [help.cpp](src/hermes/src/help/help.cpp). Localizar `mostrarAyuda`.
- **Explicar:** Muestra la ayuda y la sintaxis de los comandos.
- **Riesgo:** La ayuda debe corresponder al parser real: opciones y códigos aceptados.
- **Evidencia y práctica:** [TC-015](#tc-015). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `process/process`

- **Abrir:** [process.cpp](src/hermes/src/process/process.cpp). Localizar `iniciarProceso`, `esperarProceso`, `leerIdentidadProceso`, `identidadCoincide`, `estadoGrupoProceso`, `terminarGrupoProceso`.
- **Explicar:** Gestiona procesos hijos, espera, señales y terminación.
- **Riesgo:** Cerrar extremos de pipes; identificar grupos; cosechar hijos; stdin y stdout del Job actual van a /dev/null.
- **Evidencia y práctica:** [TC-006](#tc-006), [TC-020](#tc-020), [TC-021](#tc-021), [TC-022](#tc-022). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `recovery/recovery`

- **Abrir:** [recovery.cpp](src/hermes/src/recovery/recovery.cpp). Localizar `verificarCapacidadDeRecuperacion`, `recuperarTrabajosInterrumpidos`.
- **Explicar:** Revisa el estado persistido y reclasifica trabajos huérfanos o interrumpidos durante la recuperación.
- **Riesgo:** Recuperar solo bajo exclusividad; no señalar por PID sin comprobar identidad; repetir recuperación debe ser seguro.
- **Evidencia y práctica:** [TC-007](#tc-007), [TC-022](#tc-022). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `scheduler/scheduler`

- **Abrir:** [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp). Localizar `reservarTrabajo`, `guardarPid`, `finalizarTrabajo`, `trabajador`, `coordinarApagado`, `iniciarSchedulerSiNecesario`, `detenerSchedulerOrdenadamente`.
- **Explicar:** Mantiene el daemon y el pool de workers; toma Jobs pendientes, ejecuta procesos, supervisa su finalización y atiende cancelaciones.
- **Riesgo:** Coordinar transiciones y señales sin regresiones; no dejar pipes, locks ni descendientes vivos durante cierre.
- **Evidencia y práctica:** [TC-002](#tc-002), [TC-005](#tc-005), [TC-020](#tc-020), [TC-021](#tc-021), [TC-022](#tc-022), [TC-024](#tc-024). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `storage/storage`

- **Abrir:** [storage.cpp](src/hermes/src/storage/storage.cpp). Localizar `leerJobsSeguros`, `modificarJobsSeguros`, `guardarAtomico`, `actualizarRespaldo`, `limpiarTemporalesDeJobs`, `verificarYRestaurarJobsAlArranque`.
- **Explicar:** Serializa el acceso a `jobs.json` con `jobs.lock`, realiza reemplazos atómicos y recupera el almacenamiento.
- **Riesgo:** Read-modify-write completo bajo mutex y flock; temporales en el mismo filesystem y fsync de directorio.
- **Evidencia y práctica:** [TC-022](#tc-022), [TC-023](#tc-023). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `validator/validator`

- **Abrir:** [validator.cpp](src/hermes/src/validator/validator.cpp). Localizar `validarComando`, `validarPrograma`, `validarIdTexto`, `validarRequestId`, `validarTextoRed`, `utf8Valido`.
- **Explicar:** Valida comandos, programas, argumentos, identificadores y texto; clasifica errores para mostrar diagnósticos controlados.
- **Riesgo:** Validar antes de convertir; distinguir longitud, formato, rango y caracteres no admitidos.
- **Evidencia y práctica:** [TC-001](#tc-001), [TC-008](#tc-008). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `version/version`

- **Abrir:** [version.cpp](src/hermes/src/version/version.cpp). Localizar `version`.
- **Explicar:** Implementa la información de versión del programa.
- **Riesgo:** El binario instalado puede ser anterior al recién compilado; usar ruta absoluta y comprobar versión.
- **Evidencia y práctica:** [TC-014](#tc-014), [TC-015](#tc-015). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `network/access`

- **Abrir:** [access.cpp](src/hermes/src/network/access.cpp). Localizar `reglaRedValida`, `origenRedPermitido`.
- **Explicar:** Valida IPv4 y CIDR admitidos y comprueba el origen de una conexión contra `redes_permitidas`.
- **Riesgo:** CIDR normaliza bits de host; una lista inválida deniega todo, una vacía no abre la red.
- **Evidencia y práctica:** [TC-011](#tc-011). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `network/client`

- **Abrir:** [client.cpp](src/hermes/src/network/client.cpp). Localizar `ejecutarClienteRed`.
- **Explicar:** Resuelve el host IPv4 y envía solicitudes de ejecución, consulta, listado y cancelación; valida las respuestas.
- **Riesgo:** Validar respuesta completa y request_id; no reintentar escrituras automáticamente tras respuesta perdida.
- **Evidencia y práctica:** [TC-010](#tc-010). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `network/protocol`

- **Abrir:** [protocol.cpp](src/hermes/src/network/protocol.cpp). Localizar `procesarSolicitudRedDetallada`, `procesarSolicitudRed`, `errorProtocolo`.
- **Explicar:** Interpreta y valida el protocolo JSON delimitado por salto de línea y construye sus respuestas y errores.
- **Riesgo:** Antes de interpretar request_id, errores usan null; distinguir rechazo de formato de rechazo de operación.
- **Evidencia y práctica:** Revisión de código y ejercicio manual; sin TC asignado dentro del alcance. Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `network/remote`

- **Abrir:** [remote.cpp](src/hermes/src/network/remote.cpp). Localizar `interpretarConfiguracionRemota`, `ejecutarOperacionRemota`, `cargarConfiguracionRemota`.
- **Explicar:** Inicializa y carga `network.json`, asigna permisos y ejecuta las operaciones remotas sobre los Jobs del servidor.
- **Riesgo:** No confiar en identidad declarada por el cliente; query/list/cancel deben comprobar propietario.
- **Evidencia y práctica:** [TC-010](#tc-010). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `network/server`

- **Abrir:** [server.cpp](src/hermes/src/network/server.cpp). Localizar `iniciarServidorRed`, `avisoPermitido`, `rechazoPermitido`.
- **Explicar:** Mantiene la escucha TCP, las conexiones no bloqueantes, los plazos de inactividad y el despacho de solicitudes al protocolo.
- **Riesgo:** Buffers por conexión, máximo 32 y plazos; los callbacks de disco aún pueden bloquear el bucle de red.
- **Evidencia y práctica:** Revisión de código y ejercicio manual; sin TC asignado dentro del alcance. Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `network/service_status`

- **Abrir:** [service_status.cpp](src/hermes/src/network/service_status.cpp). Localizar `RegistroServidorRed`, `consultarEstadoServidorRed`.
- **Explicar:** Registra la escucha activa bajo un bloqueo POSIX en `network-service.lock` y permite consultar su estado real.
- **Riesgo:** El archivo puede sobrevivir al proceso; consultar bloqueo POSIX en vez de inferir actividad por contenido.
- **Evidencia y práctica:** [TC-013](#tc-013). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Módulo `network/setup`

- **Abrir:** [setup.cpp](src/hermes/src/network/setup.cpp). Localizar `configurarRedInteractiva`.
- **Explicar:** Implementa el asistente de red, conserva la configuración y prepara el script de proxy/firewall de Windows para WSL NAT.
- **Riesgo:** Dos JSON se escriben atómicamente por separado, no en una transacción conjunta; el proxy NAT pierde IP original. TC-011 comprueba controles relacionados, no el asistente completo: añadir revisión manual de sus archivos y escenarios.
- **Evidencia y práctica:** [TC-011](#tc-011). Seguir una llamada de entrada y una actualización o salida; contrastar el resultado con el archivo o proceso observado.

### Utilidades y construcción

- `data_paths.h`: resolver HOME/XDG, `directorio_datos`, inicialización y enlaces. Riesgo: mirar datos de otro usuario o creer que red cambia al cambiar datos. Evidencia: TC-013, TC-014 y `readlink` de los tres enlaces.
- `timestamp.h`: creación de marcas temporales. Riesgo: confundir el instante de recepción con inicio o finalización; comprobar TC-003 y TC-006.
- `terminal.colors.h`: `info`, `warning` y `error` y su canal stdout/stderr. Riesgo: agregar ANSI o texto a una salida que consume un script; estudiar TC-006 y TC-015.
- `nlohmann/json.hpp`: dependencia externa incluida. Riesgo: excepción del parser puede incluir datos sensibles; estudiar TC-014 y revisar manualmente los diagnósticos de configuración e historial corruptos. No editar esta dependencia para cambiar una regla del dominio.
- `Makefile`: descubrimiento de fuentes, flags, compilación, inicialización al ejecutar `all`, instalación y desinstalación. Riesgo: compilar el commit equivocado o inicializar el HOME real sin advertirlo; TC-014 comprueba clones del commit, no el árbol sin confirmar.
- `examples/network/network.json`: ejemplo versionado de acceso local; no es el archivo de permisos activo. Riesgo: modificar la plantilla y esperar un efecto sobre un servidor ya arrancado.
- `src/network/.gitkeep`: marcador de Git sin lógica ejecutable. No asignarle una prueba funcional ni una responsabilidad de red.

### Índice de cabeceras para el examen

[cancel.h](src/hermes/include/cancel.h), [clean.h](src/hermes/include/clean.h), [config.h](src/hermes/include/config.h), [data_paths.h](src/hermes/include/data_paths.h), [event_log.h](src/hermes/include/event_log.h), [filter.h](src/hermes/include/filter.h), [health.h](src/hermes/include/health.h), [help.h](src/hermes/include/help.h), [job.h](src/hermes/include/job.h), [job_presentation.h](src/hermes/include/job_presentation.h), [network.h](src/hermes/include/network.h), [network_access.h](src/hermes/include/network_access.h), [network_protocol.h](src/hermes/include/network_protocol.h), [network_remote.h](src/hermes/include/network_remote.h), [network_status.h](src/hermes/include/network_status.h), [json.hpp](src/hermes/include/nlohmann/json.hpp), [process.h](src/hermes/include/process.h), [recovery.h](src/hermes/include/recovery.h), [scheduler.h](src/hermes/include/scheduler.h), [status.h](src/hermes/include/status.h), [storage.h](src/hermes/include/storage.h), [terminal.colors.h](src/hermes/include/terminal.colors.h), [timestamp.h](src/hermes/include/timestamp.h), [validator.h](src/hermes/include/validator.h), [version.h](src/hermes/include/version.h).

## Catálogo de casos de prueba hasta TC-024

El catálogo se limita a TC-001–TC-024. Cada ficha ofrece el objetivo de defensa, los archivos reales, el riesgo y el resultado que se debe comprobar. Los demás temas del proyecto se estudian mediante implementación y ejercicios manuales cuando no hay un TC asignado dentro de este alcance. El comando de referencia es `bash verif/scripts/TC-NNN.sh` desde la raíz; **antes de ejecutarlo** leer precondiciones, aislamiento, cleanup y puerto del caso. Los scripts pueden compilar, escribir resultados, cambiar enlaces o enviar señales. TC-016 y TC-017 requieren especial revisión del aislamiento y limpieza; no se propone ejecutar toda la carpeta indiscriminadamente.

“Resultado registrado” indica un documento existente y no una nueva ejecución. La ausencia de archivo guardado no convierte el caso en FAIL: falta evidencia para afirmar PASS de una ejecución concreta. Tampoco la mera presencia de un Markdown con PASS permite ignorar que corresponda a otro alcance.

### TC-001

**Admisión y validación — RF-01, RF-02.**

- **Comportamiento y criterio:** Un envío válido crea ID y metadatos; entradas inválidas devuelven error sin crear trabajos inválidos.
- **Localizar implementación:** [job.cpp](src/hermes/src/job/job.cpp), [validator.cpp](src/hermes/src/validator/validator.cpp).
- **Riesgo al interpretar o reproducir:** No usar solo la salida de admisión para afirmar que el programa terminó bien.
- **Ficha(s):** [TC-001.md](verif/test-cases/TC-001.md)
- **Script y evidencia:** [TC-001.sh](verif/scripts/TC-001.sh); No existe `verif/results/results_TC-001.md` en esta copia. El script menciona `tc001.log`, ausente en esta copia; debe generarse en una ejecución revisada.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-002

**Concurrencia y espera — RF-03, RF-05, RNF-04, RNF-07.**

- **Comportamiento y criterio:** Con 3 workers y 1 cupo, observar tres RUNNING y uno QUEUED; luego el pendiente progresa sin superar tres procesos.
- **Localizar implementación:** [job.cpp](src/hermes/src/job/job.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp).
- **Riesgo al interpretar o reproducir:** Medir solapamiento real; con max_cola=0 el cuarto se rechazaría.
- **Ficha(s):** [TC-002.md](verif/test-cases/TC-002.md)
- **Script y evidencia:** [TC-002.sh](verif/scripts/TC-002.sh); No existe `verif/results/results_TC-002.md` en esta copia. El script menciona `tc002.log`, ausente en esta copia; debe generarse en una ejecución revisada.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-003

**Estados y tiempos — RF-06, RF-07.**

- **Comportamiento y criterio:** Observar estados y marcas de recepción/inicio/terminación coherentes para ejecuciones válidas, fallidas y canceladas.
- **Localizar implementación:** [status.cpp](src/hermes/src/status/status.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp).
- **Riesgo al interpretar o reproducir:** La ficha histórica enumera cinco estados; complementar INTERRUPTED con TC-022.
- **Ficha(s):** [TC-003.md](verif/test-cases/TC-003.md)
- **Script y evidencia:** [TC-003.sh](verif/scripts/TC-003.sh); No existe `verif/results/results_TC-003.md` en esta copia. El script menciona `tc003.log`, ausente en esta copia; debe generarse en una ejecución revisada.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-004

**Consulta y filtros con medición — RF-08, RF-09, RNF-05.**

- **Comportamiento y criterio:** Consultar ID, estado y programa; probar ausencia; medir filtro por programa con 100 registros en menos de un segundo.
- **Localizar implementación:** [filter.cpp](src/hermes/src/filter/filter.cpp).
- **Riesgo al interpretar o reproducir:** El rendimiento pertenece a esa carga y entorno; no inferir 500 registros ni latencia de red.
- **Ficha(s):** [TC-004.md](verif/test-cases/TC-004.md)
- **Script y evidencia:** [TC-004.sh](verif/scripts/TC-004.sh); No existe `verif/results/results_TC-004.md` en esta copia. El script menciona `tc004.log`, ausente en esta copia; debe generarse en una ejecución revisada.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-005

**Cancelación local e independencia — RF-10.**

- **Comportamiento y criterio:** Cancelar QUEUED y RUNNING reales, verificar proceso, persistencia, eventos y que un trabajo testigo continúa.
- **Localizar implementación:** [cancel.cpp](src/hermes/src/cancel/cancel.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp).
- **Riesgo al interpretar o reproducir:** Comprobar estado final además del retorno de cancel; la ficha antigua modificable no es la vigente.
- **Ficha(s):** [TC-005.md](verif/test-cases/TC-005.md)
- **Script y evidencia:** [TC-005.sh](verif/scripts/TC-005.sh); [resultado registrado](verif/results/results_TC-005.md) Log local presente: [tc005.log](verif/results/tc005.log).
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-006

**Canales de salida y resultado — RF-07, RF-11.**

- **Comportamiento y criterio:** Contrastar stdout/stderr del CLI, resultado del hijo y código de salida del Job según aserciones del script.
- **Localizar implementación:** [process.cpp](src/hermes/src/process/process.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp).
- **Riesgo al interpretar o reproducir:** No prometer conservación de stdout del programa ni sesión de terminal: process.cpp lo descarta.
- **Ficha(s):** [TC-006-MODIFICAR_PARA_ULTIMA_VERSION.md](verif/test-cases/TC-006-MODIFICAR_PARA_ULTIMA_VERSION.md)
- **Script y evidencia:** [TC-006.sh](verif/scripts/TC-006.sh); No existe `verif/results/results_TC-006.md` en esta copia. Log local presente: [tc006.log](verif/results/tc006.log).
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-007

**Reinicio y persistencia — RF-12, RF-13, RNF-10, RNF-11.**

- **Comportamiento y criterio:** Interrumpir el supervisor y verificar recuperación coherente, sin perder historial ni afirmar RUNNING obsoleto.
- **Localizar implementación:** [recovery.cpp](src/hermes/src/recovery/recovery.cpp), [storage.cpp](src/hermes/src/storage/storage.cpp).
- **Riesgo al interpretar o reproducir:** No hay results_TC-007.md en esta copia; el script escribe tc007.log y la matriz cita también evidencia existente de TC-022. Revisar el alcance de cada ejecución.
- **Ficha(s):** [TC-007.md](verif/test-cases/TC-007.md)
- **Script y evidencia:** [TC-007.sh](verif/scripts/TC-007.sh); No existe `verif/results/results_TC-007.md` en esta copia. El script menciona `tc007.log`, ausente en esta copia; debe generarse en una ejecución revisada.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-008

**Aislamiento y validación local — RNF-08, RNF-09.**

- **Comportamiento y criterio:** Una orden inválida o un Job fallido no impiden ejecutar ni consultar un trabajo válido posterior.
- **Localizar implementación:** [validator.cpp](src/hermes/src/validator/validator.cpp), [process.cpp](src/hermes/src/process/process.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp).
- **Riesgo al interpretar o reproducir:** Un error esperado no prueba continuidad si no hay petición posterior.
- **Ficha(s):** [TC-008_MODIFICAR_PARA_ULTIMA_VERSION.md](verif/test-cases/TC-008_MODIFICAR_PARA_ULTIMA_VERSION.md)
- **Script y evidencia:** [TC-008.sh](verif/scripts/TC-008.sh); No existe `verif/results/results_TC-008.md` en esta copia. Log local presente: [tc008.log](verif/results/tc008.log).
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-010

**Operación remota local y LAN — RF-18, RF-19, RNF-26.**

- **Comportamiento y criterio:** Crear, consultar, listar y cancelar; contrastar SUCCEEDED/0, FAILED/1 y autorización entre equipos.
- **Localizar implementación:** [client.cpp](src/hermes/src/network/client.cpp), [remote.cpp](src/hermes/src/network/remote.cpp), [server.cpp](src/hermes/src/network/server.cpp).
- **Riesgo al interpretar o reproducir:** Cada variante puede devolver 3 por cobertura parcial; la revisión conjunta histórica acredita LAN privada y no VPN.
- **Ficha(s):** [TC-010.md](verif/test-cases/TC-010.md)
- **Script y evidencia:** [TC-010.sh](verif/scripts/TC-010.sh); [resultado registrado](verif/results/results_TC-010.md). Revisar en el script la ruta de salida y la ejecución concreta del documento enlazado.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-011

**Origen TCP y escucha — RF-20, RNF-12, RNF-13.**

- **Comportamiento y criterio:** Probar IP, /32, CIDR, listas vacías/invalidas, origen denegado, bind ocupado, reinicio y cierre.
- **Localizar implementación:** [access.cpp](src/hermes/src/network/access.cpp), [server.cpp](src/hermes/src/network/server.cpp).
- **Riesgo al interpretar o reproducir:** Permitir red no otorga submit; loopback con IPs de origen no equivale a dos computadoras.
- **Ficha(s):** [TC-011.md](verif/test-cases/TC-011.md)
- **Script y evidencia:** [TC-011.sh](verif/scripts/TC-011.sh); [resultado registrado](verif/results/results_TC-011.md). Revisar en el script la ruta de salida y la ejecución concreta del documento enlazado.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-013

**Configuración y salud — RF-16, RF-24.**

- **Comportamiento y criterio:** Comprobar rutas, límites 1–64/0–256, atomicidad de cambios y salud fiel con fuentes válidas/dañadas.
- **Localizar implementación:** [config.cpp](src/hermes/src/config/config.cpp), [config_update.cpp](src/hermes/src/config/config_update.cpp), [health.cpp](src/hermes/src/health/health.cpp), [service_status.cpp](src/hermes/src/network/service_status.cpp).
- **Riesgo al interpretar o reproducir:** UINT64_MAX fue excluido del alcance aceptado; el PASS no lo corrige.
- **Ficha(s):** [TC-013.md](verif/test-cases/TC-013.md)
- **Script y evidencia:** [TC-013.sh](verif/scripts/TC-013.sh); [resultado registrado](verif/results/results_TC-013.md). Revisar en el script la ruta de salida y la ejecución concreta del documento enlazado.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-014

**Dos construcciones limpias e instalación — RNF-01, RNF-02, RNF-03.**

- **Comportamiento y criterio:** Dos clones del mismo commit compilan y ejecutan; instalar y desinstalar en HOME temporal bajo usuario normal.
- **Localizar implementación:** [main.cpp](src/hermes/src/main.cpp).
- **Riesgo al interpretar o reproducir:** No cubre cambios sin commit ni demuestra funcionamiento LAN; revisar compilador y hash registrados.
- **Ficha(s):** [TC-014.md](verif/test-cases/TC-014.md), [TC-014_MODIFICAR_PARA_ULTIMA_VERSION.md](verif/test-cases/TC-014_MODIFICAR_PARA_ULTIMA_VERSION.md)
- **Script y evidencia:** [TC-014.sh](verif/scripts/TC-014.sh); [resultado registrado](verif/results/results_TC-014.md). Revisar en el script la ruta de salida y la ejecución concreta del documento enlazado.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-015

**Ayuda y usabilidad documental — RF-17, RNF-21, RNF-23.**

- **Comportamiento y criterio:** Comprobar guía, opciones de ayuda, mensajes y códigos de salida para comandos correctos e incorrectos.
- **Localizar implementación:** [help.cpp](src/hermes/src/help/help.cpp), [validator.cpp](src/hermes/src/validator/validator.cpp).
- **Riesgo al interpretar o reproducir:** Reconocer cobertura automatizada limitada frente a una evaluación con usuario nuevo.
- **Ficha(s):** [TC-015_MODIFICAR_PARA_ULTIMA_VERSION.md](verif/test-cases/TC-015_MODIFICAR_PARA_ULTIMA_VERSION.md)
- **Script y evidencia:** [TC-015.sh](verif/scripts/TC-015.sh); No existe `verif/results/results_TC-015.md` en esta copia. El script menciona `tc015.log`, ausente en esta copia; debe generarse en una ejecución revisada.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-016

**Saturación histórica — RF-25, RNF-29.**

- **Comportamiento y criterio:** Con cinco trabajos activos, el sexto debe rechazarse explícitamente y no aparecer en jobs.json.
- **Localizar implementación:** [job.cpp](src/hermes/src/job/job.cpp).
- **Riesgo al interpretar o reproducir:** El script usa pkill por patrón, recompila e inicializa enlaces y no aísla XDG de forma completa; no ejecutarlo en una sesión compartida. results_TC-016.md corresponde a otro alcance histórico.
- **Ficha(s):** [TC-016.md](verif/test-cases/TC-016.md)
- **Script y evidencia:** [TC-016.sh](verif/scripts/TC-016.sh); [resultado registrado](verif/results/results_TC-016.md). El script menciona `tc016.log`, ausente en esta copia; debe generarse en una ejecución revisada.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-017

**Cancelaciones concurrentes históricas — RF-26, RNF-27.**

- **Comportamiento y criterio:** Varios clientes cancelan el mismo Job y el JSON permanece válido con estado final CANCELED.
- **Localizar implementación:** [cancel.cpp](src/hermes/src/cancel/cancel.cpp), [storage.cpp](src/hermes/src/storage/storage.cpp).
- **Riesgo al interpretar o reproducir:** Recompila y modifica enlaces bajo HOME temporal; usa archivos /tmp compartidos. results_TC-017.md contiene idempotencia, no prueba esta ejecución actual.
- **Ficha(s):** [TC-017.md](verif/test-cases/TC-017.md)
- **Script y evidencia:** [TC-017.sh](verif/scripts/TC-017.sh); [resultado registrado](verif/results/results_TC-017.md). El script menciona `tc017.log`, ausente en esta copia; debe generarse en una ejecución revisada.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-018

**Idempotencia actual — RF-27, RNF-22.**

- **Comportamiento y criterio:** Solicitudes concurrentes con igual clave/payload producen un solo Job; payload diferente falla; reintento terminal conserva resultado.
- **Localizar implementación:** [job.cpp](src/hermes/src/job/job.cpp), [storage.cpp](src/hermes/src/storage/storage.cpp).
- **Riesgo al interpretar o reproducir:** No usar este script como prueba de 500 Jobs o rendimiento; la matriz lo identifica como idempotencia.
- **Ficha(s):** [TC-018.md](verif/test-cases/TC-018.md)
- **Script y evidencia:** [TC-018.sh](verif/scripts/TC-018.sh); [resultado registrado](verif/results/results_TC-018.md). Revisar en el script la ruta de salida y la ejecución concreta del documento enlazado.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-019

**Cancelaciones repetidas y JSON íntegro — RF-26, RNF-27.**

- **Comportamiento y criterio:** Repetir carreras de cancelación y exigir CANCELED y JSON válido en cada iteración.
- **Localizar implementación:** [cancel.cpp](src/hermes/src/cancel/cancel.cpp), [storage.cpp](src/hermes/src/storage/storage.cpp).
- **Riesgo al interpretar o reproducir:** Identificar las iteraciones y el resultado final real: un archivo de resultados existente puede no contener veredicto suficiente.
- **Ficha(s):** [TC-019_VOLVER_A_HACER.md](verif/test-cases/TC-019_VOLVER_A_HACER.md)
- **Script y evidencia:** [TC-019.sh](verif/scripts/TC-019.sh); [resultado registrado](verif/results/results_TC-019.md). Revisar en el script la ruta de salida y la ejecución concreta del documento enlazado.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-020

**Muerte anormal y recursos — RF-29, RNF-30.**

- **Comportamiento y criterio:** Provocar señal fatal en el hijo, registrar FAILED/diagnóstico y verificar liberación y continuidad.
- **Localizar implementación:** [process.cpp](src/hermes/src/process/process.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp).
- **Riesgo al interpretar o reproducir:** Nunca señalar un PID ajeno para simular el fallo; zombie y proceso vivo no son equivalentes.
- **Ficha(s):** [TC-020.md](verif/test-cases/TC-020.md)
- **Script y evidencia:** [TC-020.sh](verif/scripts/TC-020.sh); No existe `verif/results/results_TC-020.md` en esta copia. El script menciona `tc020.log`, ausente en esta copia; debe generarse en una ejecución revisada.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-021

**Escalamiento de cancelación — RF-30.**

- **Comportamiento y criterio:** El programa ignora SIGTERM; tras la gracia recibe SIGKILL y termina CANCELED con código -9.
- **Localizar implementación:** [process.cpp](src/hermes/src/process/process.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp).
- **Riesgo al interpretar o reproducir:** Medir la espera y revisar grupo/descendientes; distinguir de un SIGKILL externo no asociado a cancelación.
- **Ficha(s):** [TC-021.md](verif/test-cases/TC-021.md)
- **Script y evidencia:** [TC-021.sh](verif/scripts/TC-021.sh); [resultado registrado](verif/results/results_TC-021.md). Revisar en el script la ruta de salida y la ejecución concreta del documento enlazado.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-022

**Recuperación y persistencia interrumpida — RF-13, RNF-10, RNF-11, RNF-28, RNF-30, RNF-31.**

- **Comportamiento y criterio:** Verificar apagado, caída del daemon, PID ajeno, pendientes, terminales, estados desconocidos, respaldo y temporales.
- **Localizar implementación:** [storage.cpp](src/hermes/src/storage/storage.cpp), [recovery.cpp](src/hermes/src/recovery/recovery.cpp), [process.cpp](src/hermes/src/process/process.cpp).
- **Riesgo al interpretar o reproducir:** SIGKILL durante escritura simula una caída de proceso, no todos los modos de pérdida eléctrica del almacenamiento.
- **Ficha(s):** [TC-022.md](verif/test-cases/TC-022.md)
- **Script y evidencia:** [TC-022.sh](verif/scripts/TC-022.sh); [resultado registrado](verif/results/results_TC-022.md). Revisar en el script la ruta de salida y la ejecución concreta del documento enlazado.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-023

**Admisión concurrente al límite — RF-23, RF-25, RNF-07, RNF-29.**

- **Comportamiento y criterio:** Competidores no exceden capacidad; rechazos no persisten Jobs extra, sí dejan aviso y se libera capacidad.
- **Localizar implementación:** [job.cpp](src/hermes/src/job/job.cpp), [storage.cpp](src/hermes/src/storage/storage.cpp).
- **Riesgo al interpretar o reproducir:** El conteo y alta deben compartir lock; una prueba sin competencia real puede no detectar la carrera.
- **Ficha(s):** [TC-023_VOLVER_A_HACER.md](verif/test-cases/TC-023_VOLVER_A_HACER.md)
- **Script y evidencia:** [TC-023.sh](verif/scripts/TC-023.sh); [resultado registrado](verif/results/results_TC-023.md). Revisar en el script la ruta de salida y la ejecución concreta del documento enlazado.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### TC-024

**Estrés y liberación local/TCP — RNF-33.**

- **Comportamiento y criterio:** Dos rondas y 202 Jobs predeterminados; medir RSS, FDs, sockets, hijos, temporales y puerto reutilizable al cerrar.
- **Localizar implementación:** [server.cpp](src/hermes/src/network/server.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp).
- **Riesgo al interpretar o reproducir:** Los umbrales del script y la plataforma forman parte del resultado; no extrapolar a carga ilimitada.
- **Ficha(s):** [TC-024.md](verif/test-cases/TC-024.md), [TC-024_MODIFICAR_PARA_ULTIMA_VERSION.md](verif/test-cases/TC-024_MODIFICAR_PARA_ULTIMA_VERSION.md)
- **Script y evidencia:** [TC-024.sh](verif/scripts/TC-024.sh); [resultado registrado](verif/results/results_TC-024.md). Revisar en el script la ruta de salida y la ejecución concreta del documento enlazado.
- **Demostración:** ejecutar el script solo en el entorno acotado que define; mostrar la aserción que comprueba el criterio, el código de salida, la salida final y el estado de los datos/procesos correspondiente.

### Numeración y variantes históricas

Dentro del alcance de esta guía, no se localizaron scripts TC-009 ni TC-012. Referencias a ellos en documentos antiguos son referencias pendientes de reconciliar, no pruebas ejecutables disponibles. Las fichas con `MODIFICAR_PARA_ULTIMA_VERSION`, `VOLVER_A_HACER` o variantes similares están enlazadas en su TC para poder comparar, pero su nombre y contenido histórico no sustituyen las aserciones actuales.

TC-006, TC-008, TC-015, TC-019 y TC-023 tienen documentación con nombre histórico en lugar de una ficha canónica de igual nombre. TC-018 conserva un fixture histórico en `verif/json_test/TC-18/jobs.json`; su existencia no demuestra que el script actual de idempotencia pruebe capacidad de metadatos.

## Defectos e incidentes documentados

Defecto es una diferencia entre resultado esperado y observado; incidente es una interrupción o síntoma operativo que debe investigarse. Una propuesta de solución, un cambio de alcance y una corrección verificada son estados distintos. Las filas siguientes abarcan los registros concretos localizados y señalan dónde falta prueba vigente.

### ERR-01: dependencia del directorio de trabajo

- **Registro:** [ERR-01.md](docs/technical-guide/troubbleshouting/ERR-LIST/ERR-01.md); solución/propuesta: [SOL-01.md](docs/technical-guide/troubbleshouting/SOL-LIST/SOL-01.md).
- **Síntoma y reproducción que explicar:** Fuera de src/hermes, job/cancel fallaban al guardar jobs.json por una ruta relativa.
- **Localizar:** [data_paths.h](src/hermes/include/data_paths.h).
- **Estado y evidencia:** El código y SOL-01 describen rutas del usuario y enlaces de desarrollo. RF-16/TC-013 y TC-014 son referencias pertinentes; reproducir desde otro directorio con binario absoluto y HOME/XDG propios.
- **Riesgo:** Riesgo de leer/escribir un historial distinto según CWD o de confundir ruta del binario con directorio de datos.

### ERR-02: programas interactivos reciben EOF

- **Registro:** [ERR-02.md](docs/technical-guide/troubbleshouting/ERR-LIST/ERR-02.md); solución/propuesta: [SOL-02.md](docs/technical-guide/troubbleshouting/SOL-LIST/SOL-02.md).
- **Síntoma y reproducción que explicar:** Un programa que usa input() no recibe entrada y puede acabar FAILED/1.
- **Localizar:** [process.cpp](src/hermes/src/process/process.cpp).
- **Estado y evidencia:** El proceso hijo actual redirige stdin y stdout a /dev/null y stderr a pipe; el daemon también desconecta terminal. SOL-02 explica el estado actual y una propuesta pendiente; no acredita una interfaz interactiva completa. No declarar resuelto este defecto solo por heredar stdin en un punto del código.
- **Riesgo:** Modificar stdin solamente puede introducir bloqueos y problemas de varios Jobs compitiendo por terminal; definir primero si la interacción es requisito.

### ERR-03: ID negativo convertido a unsigned

- **Registro:** [ERR-03.md](docs/technical-guide/troubbleshouting/ERR-LIST/ERR-03.md); solución/propuesta: [SOL-03.md](docs/technical-guide/troubbleshouting/SOL-LIST/SOL-03.md).
- **Síntoma y reproducción que explicar:** cancel -1 se interpretaba como 4294967295 en lugar de rechazar formato.
- **Localizar:** [validator.cpp](src/hermes/src/validator/validator.cpp).
- **Estado y evidencia:** validarIdTexto actual exige dígitos y rango antes de convertir. Reproducir -1, 0, abc, 1.5, exceso de rango y un ID positivo; comparar mensaje/código y ausencia de mutación. TC-005 y TC-008 son referencias de regresión, pero hay que localizar su aserción concreta.
- **Riesgo:** Reintroducir conversión anticipada o aceptar parcialmente una cadena; no señalar procesos a partir de entradas sin validar.

### Issue #102: inexistencia de cola de espera real

- **Registro:** [ADR-017-Cola-Espera.md](docs/desicions/ADR-017-Cola-Espera.md).
- **Síntoma y reproducción que explicar:** Cuando admisión y workers compartían límite, todos los cupos podían estar RUNNING y el excedente no permanecía QUEUED.
- **Localizar:** [job.cpp](src/hermes/src/job/job.cpp).
- **Estado y evidencia:** ADR-017 separa workers y max_cola; código actual calcula su suma. Demostrar 3 RUNNING + 1 QUEUED con TC-002 y rechazo al saturar con TC-023. El número de issue aparece en el ADR; no se consultó un cierre remoto del ticket.
- **Riesgo:** Arreglarlo quitando todo límite rompería RF-23/RF-25; arreglarlo solo en documentación no modifica admisión.

### Observaciones de verificación que no deben inventarse como tickets cerrados

- La matriz y los encabezados de resultados distinguen TC-016/017 actuales de sus escenarios históricos; no se les asigna un ID oficial de defecto.
- El cleanup por patrones amplios de TC-016 y el uso de rutas compartidas de algunos scripts son riesgos concretos del arnés. El arreglo debería dirigirse al arnés y comprobar que solo termina procesos propios.
- Redacción de `-p` puede ocultar argumentos no secretos; la lista de claves sensibles es finita; ciertos errores solo de consola quedan fuera de la redacción de eventos. Son límites documentados de RNF-15, no una promesa de secreto absoluto.
- `flock` y `fsync` siguen pudiendo bloquear o retrasar el hilo que atiende red. `poll` no convierte las operaciones de disco que ejecuta el despachador en operaciones asíncronas.

Para defender cualquier defecto, presentar: entrada exacta, esperado, observado, contexto/versión, código causal, alcance del daño, corrección o propuesta, prueba que falla antes/pasa después y regresión relacionada. Si falta un paso, declararlo pendiente.

## Banco de modificaciones limitadas

Estos son **ejercicios propuestos**, no cambios ya realizados ni requisitos nuevos aceptados. Cada integrante debe poder recibir cualquiera. Antes de tocar código, escribir el contrato de aceptación y el archivo mínimo que debe cambiar; después mostrar diff, prueba focalizada y regresión relacionada. Las referencias de prueba son puntos de partida: añadir un caso específico cuando la aserción necesaria no exista.

| Ejercicio | Alcance y localización | Evidencia y aceptación | Riesgo que debe explicarse |
| --- | --- | --- | --- |
| MC-01 | Añadir un ejemplo de ayuda para --request-id sin cambiar parser ni ejecución. [help.cpp](src/hermes/src/help/help.cpp). | Ayuda incluye el ejemplo y conserva sintaxis/códigos; revisar salida completa y diff. [TC-015](#tc-015). | Evitar prometer opciones no implementadas. |
| MC-02 | Mejorar diagnóstico de ID inválido conservando categorías y códigos. [validator.cpp](src/hermes/src/validator/validator.cpp). | Probar -1, cero, letras, decimal, exceso y positivo; la entrada rechazada no cambia Jobs. [TC-005](#tc-005), [TC-008](#tc-008). | No convertir antes de comprobar formato; revisar consumidores de mensajes. |
| MC-03 | Investigar y corregir el ajuste de una entrada unsigned extrema en la lectura numérica con semántica definida para unsigned extremos. [config.cpp](src/hermes/src/config/config.cpp). | Añadir reproducción UINT64_MAX, límites y adyacentes; conservar actualización estricta sin guardado parcial. [TC-013](#tc-013). | No modificar expectativas para obtener PASS ni extender el parche a puertos sin evidencia. |
| MC-04 | Conservar un campo desconocido al actualizar workers/cola. [config_update.cpp](src/hermes/src/config/config_update.cpp). | Config inicial con campo extra; cambiar solo las claves solicitadas y comprobar integridad y bloqueo. [TC-013](#tc-013). | No sobrescribir documento completo a partir de una estructura que pierda propiedades. |
| MC-05 | Añadir prueba de capacidad de 500 registros que hoy no queda acreditada por TC-018. [storage.cpp](src/hermes/src/storage/storage.cpp), [filter.cpp](src/hermes/src/filter/filter.cpp). | Caso nuevo con al menos 500 registros reales/fixture válido y validación de metadatos; mantener idempotencia TC-018 intacta. [TC-004](#tc-004), [TC-018](#tc-018). | No reutilizar un ID histórico para otro propósito sin reconciliar trazabilidad. |
| MC-06 | Mejorar presentación de PID pendiente sin alterar dominio ni JSON del protocolo. [presentation.cpp](src/hermes/src/job/presentation.cpp), [client.cpp](src/hermes/src/network/client.cpp). | QUEUED/pid 0 se presenta correctamente; detalle de terminal y páginas se conservan. . | El formato textual puede ser consumido por scripts. |
| MC-07 | Añadir aserción de no regresión de estados terminales ante cancelación tardía. [cancel.cpp](src/hermes/src/cancel/cancel.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp). | Terminal conserva estado/resultado/timestamps; intento devuelve resultado coherente y no señala proceso ajeno. [TC-005](#tc-005), [TC-019](#tc-019), [TC-021](#tc-021). | Una carrera no se prueba solo repitiendo una ejecución secuencial. |
| MC-08 | Ampliar una clave sensible del redactor con formas de asignación y bandera separada. [event_log.cpp](src/hermes/src/events/event_log.cpp). | Valor ausente en events.jsonl, argumento real conservado en jobs.json y correlación intacta. . | No redactar datos del dominio antes de ejecutar ni filtrar por un mensaje nuevo. |
| MC-09 | Reportar una advertencia de salud para una fuente inaccesible. [health.cpp](src/hermes/src/health/health.cpp). | Salida texto y JSON coherentes, error controlado y sin iniciar ni detener servicios. [TC-013](#tc-013). | No interpretar archivo existente como servicio activo ni mutar datos al observarlos. |
| MC-10 | Agregar validación de un campo del sobre sin cambiar versión ni permisos. [protocol.cpp](src/hermes/src/network/protocol.cpp), [client.cpp](src/hermes/src/network/client.cpp). | Entradas válidas siguen funcionando; malformadas reciben código acordado; no quedan Jobs extra. . | Debe definirse antes si es compatible; no aceptar campos arbitrarios por comodidad. |
| MC-11 | Corregir gestión de un buffer residual por conexión. [server.cpp](src/hermes/src/network/server.cpp). | Fragmentación, varios sobres, cierre, exceso y dos clientes conservan aislamiento y orden. . | No consumir un mensaje hasta tener delimitador ni perder bytes del siguiente. |
| MC-12 | Evitar reintento automático de una operación de escritura al reconectar. [client.cpp](src/hermes/src/network/client.cpp). | La paginación sigue reconectando; submit/cancel conservan error de transporte y request_id recuperable. . | La respuesta perdida puede ocultar un efecto ya aplicado. |
| MC-13 | Preservar otro equipo al actualizar una regla de red existente. [setup.cpp](src/hermes/src/network/setup.cpp), [remote.cpp](src/hermes/src/network/remote.cpp). | Configurar B y luego C conserva ambos registros, permisos y reglas; revisar script generado sin aplicarlo para validar texto. [TC-011](#tc-011). | NAT no permite inventar identidad por equipo; dos JSON no son transacción única. |
| MC-14 | Revisar cierre de un descriptor de proceso ante error de arranque. [process.cpp](src/hermes/src/process/process.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp). | Fallo de exec y ejecución válida posterior no dejan FDs ni zombies; estado y stderr controlados. [TC-006](#tc-006), [TC-020](#tc-020), [TC-024](#tc-024). | Cerrar el extremo incorrecto del pipe puede perder diagnóstico o causar bloqueo. |
| MC-15 | Corregir trazabilidad histórica sin cambiar producción. [job.cpp](src/hermes/src/job/job.cpp). | Actualizar referencias para reflejar alcance real conservando resultados previos y su contexto. [TC-016](#tc-016), [TC-017](#tc-017), [TC-018](#tc-018), [TC-023](#tc-023). | No renombrar un PASS antiguo como evidencia de un script distinto. |
| MC-16 | Hacer que el arnés termine solo sus propios procesos y aísle también XDG. [main.cpp](src/hermes/src/main.cpp). | Demostrar que procesos testigo ajenos sobreviven, enlaces se conservan/restauran y todos los procesos del caso terminan. [TC-016](#tc-016), [TC-017](#tc-017). | No usar pkill genérico ni borrar temporales antes de cerrar el scheduler. |
| MC-17 | Actualizar una referencia de rutas o una explicación de ADR histórico. [recovery.cpp](src/hermes/src/recovery/recovery.cpp), [storage.cpp](src/hermes/src/storage/storage.cpp). | Documento corresponde al código, enlaces resuelven y se conserva explicación de qué decisión sustituye a cuál. [TC-022](#tc-022). | Un cambio documental no cierra por sí solo un defecto operativo. |
| MC-18 | Añadir una prueba para timestamps de un reintento terminal. [job.cpp](src/hermes/src/job/job.cpp), [presentation.cpp](src/hermes/src/job/presentation.cpp). | Mismo request_id devuelve mismo Job y mantiene recepción/fin originales; payload incompatible falla. [TC-003](#tc-003), [TC-018](#tc-018). | No actualizar timestamps al deduplicar ni reejecutar silenciosamente. |

### Protocolo para realizar el cambio durante la evaluación

1. Mostrar `git status --short` y `git diff` para distinguir cambios previos.
2. Reproducir el problema en datos propios del ejercicio y guardar evidencia del antes.
3. Editar el menor conjunto de archivos que cumpla el contrato; conservar API y persistencia si la tarea no pide alterarlas.
4. Compilar el objetivo `hermes`; ejecutar la prueba focal y las regresiones afectadas, después de revisar su arnés.
5. Revisar efectos en archivos, procesos, locks y sockets. Confirmar que el resultado esperado no se obtuvo borrando datos o debilitando validaciones.
6. Mostrar diff final, comandos, versión del código y límites de la verificación. Proponer un mensaje de commit según ADR-007 si se solicita; este ejercicio no implica crear el commit automáticamente.

## Incidentes no anunciados: banco para el evaluador

Los IDs IN son **simulaciones de estudio**, no incidentes reportados como ocurridos. El evaluador puede entregar solo la columna “síntoma”; quien responde debe formular hipótesis, recoger evidencia y decidir si el comportamiento es esperado, defectuoso o todavía no determinado. No se solicita introducir fallos en la instalación real.

| Ejercicio y síntoma | Diagnóstico y localización | Evidencia/criterio de cierre |
| --- | --- | --- |
| IN-01: La cuarta solicitud es rechazada con tres workers. | Comprobar max_cola y contar QUEUED/RUNNING; distinguir ausencia de espera de un fallo del worker. [job.cpp](src/hermes/src/job/job.cpp), [config.cpp](src/hermes/src/config/config.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp). | Con max_cola=0 el rechazo es esperado; con 1, exigir un pendiente y progreso posterior. [TC-002](#tc-002), [TC-023](#tc-023). |
| IN-02: configmax 8 no aumenta trabajos simultáneos del daemon existente. | Comparar configuración guardada y tamaño del pool al arrancar; identificar scheduler activo. [config_update.cpp](src/hermes/src/config/config_update.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp). | Documentar necesidad de aplicar el cambio mediante reinicio coordinado, sin detener trabajos ajenos a la evaluación. [TC-002](#tc-002), [TC-013](#tc-013). |
| IN-03: Un Job queda RUNNING tras matar el scheduler. | Observar identidad, bloqueo del scheduler y recuperación al siguiente arranque; no señalizar por PID sin verificar. [recovery.cpp](src/hermes/src/recovery/recovery.cpp), [process.cpp](src/hermes/src/process/process.cpp). | Tras recuperación no se afirma supervisión inexistente y se registra motivo de INTERRUPTED. [TC-007](#tc-007), [TC-022](#tc-022). |
| IN-04: cancel devuelve éxito pero el proceso no termina inmediatamente. | Distinguir solicitud registrada, terminación natural y programa que ignora SIGTERM; revisar plazo de cinco segundos y grupo. [cancel.cpp](src/hermes/src/cancel/cancel.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp), [process.cpp](src/hermes/src/process/process.cpp). | Si fue cancelación forzosa gestionada, CANCELED/-9 y grupo sin miembros vivos propios. [TC-005](#tc-005), [TC-021](#tc-021). |
| IN-05: El PID guardado ahora pertenece a otra aplicación. | Comparar boot_id, starttime, grupo y sesión; detener investigación invasiva ante identidad no verificable. [process.cpp](src/hermes/src/process/process.cpp), [recovery.cpp](src/hermes/src/recovery/recovery.cpp). | El proceso ajeno sobrevive y el Job queda clasificado explícitamente sin fingir resultado. [TC-022](#tc-022). |
| IN-06: jobs.json está truncado. | Conservar una copia para diagnóstico, comprobar principal/respaldo y locks; inspeccionar recuperación sin borrar historial. [storage.cpp](src/hermes/src/storage/storage.cpp). | Restaurar solo desde fuente válida; si ambas fallan, error controlado y sin filtrar contenido al log. [TC-022](#tc-022). |
| IN-07: Existen jobs.json.tmp.* después de caída. | Determinar si pertenecen a escritura activa o quedaron huérfanos; revisar limpieza bajo exclusividad. [storage.cpp](src/hermes/src/storage/storage.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp). | Temporal huérfano se atiende según recuperación y principal sigue parseable; no eliminar uno activo a ciegas. [TC-022](#tc-022). |
| IN-08: health dice red inactiva aunque existe network-service.lock. | Consultar bloqueo POSIX y proceso propietario, no solo el contenido histórico del archivo. [service_status.cpp](src/hermes/src/network/service_status.cpp), [health.cpp](src/hermes/src/health/health.cpp). | Ausencia de lock activo implica inactividad; un archivo persistente es compatible con cierre o SIGKILL. [TC-013](#tc-013). |
| IN-09: red start falla con address already in use. | Identificar interfaz, puerto y listener con ss; no matar un servidor por nombre sin comprobar identidad. [server.cpp](src/hermes/src/network/server.cpp), [config.cpp](src/hermes/src/config/config.cpp). | Explicar fallo de bind y preparar puerto libre del laboratorio, sin sustituir el de la instalación del operador. [TC-011](#tc-011). |
| IN-10: ping responde pero submit devuelve UNAUTHORIZED. | Separar redes_permitidas, habilitada, cliente registrado, operación y programa; comprobar IP de origen observada. [server.cpp](src/hermes/src/network/server.cpp), [remote.cpp](src/hermes/src/network/remote.cpp). | Diagnóstico identifica la barrera correcta; abrir CIDR no sustituye permisos de operación. [TC-010](#tc-010), [TC-011](#tc-011). |
| IN-11: Detrás de WSL, B y C ven los mismos trabajos remotos. | Inspeccionar origen común del proxy, ambito_trabajos y registro gateway-PC-A; contrastar reglas Windows por equipo. [setup.cpp](src/hermes/src/network/setup.cpp), [remote.cpp](src/hermes/src/network/remote.cpp). | Explicar ámbito compartido actual y límite de identidad; no atribuir autenticación por nombre de equipo. [TC-010](#tc-010), [TC-011](#tc-011). |
| IN-12: Cambió DHCP y el nombre de servidor resuelve, pero no hay autorización. | Comprobar resolución IPv4 de destino, origen TCP real y direcciones del registro de cliente; revisar firewall/proxy por separado. [client.cpp](src/hermes/src/network/client.cpp), [access.cpp](src/hermes/src/network/access.cpp), [remote.cpp](src/hermes/src/network/remote.cpp). | Actualizar una entrada DNS no actualiza permisos por IP; aislar conectividad de autorización. [TC-011](#tc-011). |
| IN-13: El cliente perdió la respuesta después de submit. | Buscar request_id/Job y consultar estado; si se reenvía usar misma clave y mismo payload, no generar otro ID. [job.cpp](src/hermes/src/job/job.cpp), [server.cpp](src/hermes/src/network/server.cpp), [client.cpp](src/hermes/src/network/client.cpp). | Un solo Job por clave dentro del historial conservado; no asegurar que no ocurrió por un error de conexión. [TC-018](#tc-018). |
| IN-14: Mensaje de cinco segundos parece superar el timeout de tres. | Medir intervalos sin bytes, delimitador y progreso, no solo duración total. [server.cpp](src/hermes/src/network/server.cpp). | Progreso continuo se atiende; inactividad mayor al plazo provoca timeout y cierre. . |
| IN-15: Un cliente parcial parece bloquear a otro. | Examinar buffers por cliente, cupo, poll y posible espera en almacenamiento/logger. [server.cpp](src/hermes/src/network/server.cpp), [storage.cpp](src/hermes/src/storage/storage.cpp), [event_log.cpp](src/hermes/src/events/event_log.cpp). | El otro cliente recibe respuesta en el escenario esperado; si no, evidencia diferencia bloqueo TCP de bloqueo de disco. . |
| IN-16: Dos solicitudes de un mismo write solo producen un efecto. | Distinguir segundo sobre inválido, framing excesivo y bug del residual; comparar IDs de respuestas. [server.cpp](src/hermes/src/network/server.cpp), [protocol.cpp](src/hermes/src/network/protocol.cpp). | Dos válidas se atienden; tras framing inválido se cierra y no se procesa lo encadenado detrás. . |
| IN-17: Aparece un secreto en el log. | Usar un sentinela del laboratorio y revisar ruta del mensaje: redactor, parser o texto solo de consola; no publicar secretos reales. [event_log.cpp](src/hermes/src/events/event_log.cpp). | Evidencia del canal afectado y dato redactado tras corrección; jobs.json puede conservar argumento por contrato. . |
| IN-18: input() termina con EOFError. | Revisar stdin/stdout del hijo y daemon; contrastar ERR-02 y propuesta SOL-02. [process.cpp](src/hermes/src/process/process.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp). | Identificar que no hay terminal interactiva; no resolverlo entregando la misma terminal simultáneamente a varios Jobs. [TC-006](#tc-006). |
| IN-19: El servidor atiende cada vez más lento y crecen los FDs. | Comparar FDs/sockets/RSS antes y después de una carga acotada; identificar quién mantiene cada descriptor. [server.cpp](src/hermes/src/network/server.cpp), [scheduler.cpp](src/hermes/src/scheduler/scheduler.cpp). | Mostrar tendencia y limpieza tras recuperar clientes; un snapshot aislado no prueba fuga. [TC-024](#tc-024). |
| IN-20: La bitácora crece rápidamente tras muchos cortes. | Separar cierres sin bytes, rechazos de formato y solicitudes iniciadas; localizar ventanas por motivo/código. [server.cpp](src/hermes/src/network/server.cpp), [event_log.cpp](src/hermes/src/events/event_log.cpp). | Ruido previo se limita, desenlaces no se silencian; no borrar events.jsonl para ocultar el síntoma. . |
| IN-21: Un filtro por programa no devuelve trabajos existentes. | Comparar nombre exacto persistido, ruta absoluta, propietario si remoto y fichero consultado. [filter.cpp](src/hermes/src/filter/filter.cpp), [remote.cpp](src/hermes/src/network/remote.cpp). | No atribuir coincidencia parcial ni normalización inexistente; demostrar la condición real del filtro. [TC-004](#tc-004), [TC-010](#tc-010). |
| IN-22: TC-014 pasa pero el cambio local sigue fallando. | Comparar commit de clones, árbol sin confirmar y binario invocado; leer qué construyó el script. [main.cpp](src/hermes/src/main.cpp). | Acreditar el binario que contiene la modificación; no usar PASS del commit anterior como evidencia del árbol actual. [TC-014](#tc-014). |
| IN-23: TC-013 pasa y alguien declara corregida la observación numérica extrema. | Leer alcance actual y resultados históricos; repetir exactamente el extremo en auxiliar aislado. [config.cpp](src/hermes/src/config/config.cpp). | Separar aceptación acotada y defecto extremo no corregido; conservar su observación. [TC-013](#tc-013). |
| IN-24: alguien intenta ejecutar una orden de pruebas no definida por el Makefile. | Abrir Makefile y carpeta de scripts; contrastar la ejecución por scripts documentada en RNF-20. [main.cpp](src/hermes/src/main.cpp). | Mostrar comando real del caso correspondiente y explicar el objetivo disponible y el script elegido sin inventar una ejecución global. [TC-014](#tc-014), [TC-015](#tc-015). |

### Orden de investigación para cualquier incidente

1. Identificar el binario, usuario, directorio de datos, versión de código, configuración y modo local/remoto.
2. Recoger síntoma, hora, request_id/job_id, códigos y estado de archivos/procesos/sockets antes de alterar nada.
3. Formular dos o tres hipótesis distinguibles y elegir una observación que las separe. Por ejemplo: fallo DNS, fallo TCP y rechazo de autorización requieren pruebas distintas.
4. Reproducir con un caso mínimo en el laboratorio. Una inspección de salud no debe iniciar ni reparar silenciosamente los servicios.
5. Aplicar la intervención mínima propia del ejercicio, verificar continuidad y descartar daño a Jobs/procesos ajenos.
6. Entregar causa confirmada o incertidumbre restante, impacto, recuperación aplicada y evidencia del cierre. Conservar datos del antes y del después.

## Laboratorio y obtención de evidencia

Trabajar desde la raíz del repositorio y con un usuario normal. Para compilar sin ejecutar la regla `all` que inicializa el HOME del operador:

```bash
make -C src/hermes hermes
```

Este ejemplo manual crea datos propios, conserva el directorio para inspección y detiene únicamente su scheduler mediante el mismo contexto. No ejecuta `red setup` ni aplica cambios Windows. Requiere el binario compilado:

```bash
(
    LAB_DIR=$(mktemp -d /tmp/hermes-estudio.XXXXXX)
    HERMES_BIN=$(realpath src/hermes/hermes)
    run_lab() {
        env HOME="$LAB_DIR" XDG_CONFIG_HOME="$LAB_DIR/.config" "$HERMES_BIN" "$@"
    }
    trap 'run_lab clean scheduler >/dev/null 2>&1; printf "Evidencia conservada en %s\n" "$LAB_DIR"' EXIT
    run_lab configmax 3 --cola 1
    run_lab job --request-id estudio-01 sleep 10
    run_lab job --request-id estudio-01 sleep 10
    run_lab filter programa sleep
    run_lab health --json
    python3 -m json.tool "$LAB_DIR/.local/share/hermes/data/jobs.json"
)
```

Demostrar que ambos envíos conservan un solo Job y que sus IDs de solicitud coinciden; el estado observado puede haber avanzado entre comandos. El cierre del laboratorio puede clasificar como INTERRUPTED un Job aún supervisado: ese cierre no es una prueba de finalización exitosa. Al tener argumentos, estas invocaciones no adaptan los enlaces de desarrollo del repositorio.

Para un caso automatizado seleccionado, revisar primero el script enlazado. Guardar la salida y el código del proceso real, evitando que un `tee` sustituya el código de la prueba:

```bash
EVIDENCE_DIR=$(mktemp -d /tmp/hermes-evidencia.XXXXXX)
if bash verif/scripts/TC-013.sh >"$EVIDENCE_DIR/TC-013.log" 2>&1; then
    TEST_RC=0
else
    TEST_RC=$?
fi
printf 'Código de la prueba: %s\nSalida: %s\n' "$TEST_RC" "$EVIDENCE_DIR/TC-013.log"
```

TC-013 es un ejemplo de selección, no sustituto de otros casos. Los scripts pueden escribir además sus resultados acumulativos en `verif/results/`. TC-010 tiene modos/cobertura propios y puede devolver 3 por evidencia parcial; leer sus instrucciones antes de interpretar el código.

### Qué debe acompañar una evidencia

| Campo | Qué registrar |
| --- | --- |
| Identificación | Requisito, ADR, módulo, caso o defecto asignado y criterio concreto. |
| Código | Commit, cambios locales relevantes y ruta/hash del binario si se comparan builds. |
| Entorno | Linux/WSL, herramientas, usuario, HOME/XDG del laboratorio, datos, interfaz y puerto si corresponde. |
| Entrada | Comando exacto o mensaje JSON y fixture utilizado, sin incluir secretos reales. |
| Resultado | Salida, código del CLI/prueba, estado final del Job, timestamps y eventos pertinentes. |
| Recursos | Identidad del proceso, grupo, descriptores, sockets y estado de locks cuando formen parte del criterio. |
| Alcance | Qué fue comprobado, qué fue omitido/condicional y por qué; no extender loopback a LAN/VPN. |
| Integridad | Conservar historial previo de resultados y señalar si son anteriores al cambio estudiado. |

### Búsquedas útiles para localizar implementación

```bash
rg -n 'crearJob|capacidadTotal|propietario_remoto|request_id' src/hermes/src/job/job.cpp
rg -n 'reservarTrabajo|finalizarTrabajo|coordinarApagado' src/hermes/src/scheduler/scheduler.cpp
rg -n 'flock|fsync|rename|actualizarRespaldo' src/hermes/src/storage/storage.cpp
rg -n 'setpgid|PDEATHSIG|dup2|execvp|waitpid' src/hermes/src/process/process.cpp
rg -n 'MAX_MENSAJE_RED|MAX_RESPUESTA_RED|VERSION_PROTOCOLO' src/hermes/include/network_protocol.h
rg -n 'ACEPTADA|RECHAZADA|SIN_EFECTO|TIMEOUT|identidades' src/hermes/src/network
rg -n 'REDACTED|redactar|detalleSeguro' src/hermes/src/events/event_log.cpp
rg -n 'PASS|FAIL|SKIP|AC[0-9]' verif/scripts/TC-013.sh verif/results/results_TC-013.md
```

No hace falta memorizar números de línea que cambian al editar; sí la responsabilidad, función y relación entre módulos.

## Preparación de cada integrante y simulacro completo

### Primera vuelta: comprender el sistema

Explicar el recorrido de `job`, `cancel`, `filter`, `configmax`, `health`, `logs`, `clean`, `red setup`, `red start` y comandos remotos. Abrir ayuda y `main.cpp` para localizar validaciones y efectos. Dibujar qué proceso es CLI, scheduler, Job y servidor; señalar quién conserva cada lock y cuándo se cierra.

### Segunda vuelta: recorrer todo el catálogo

Usar una lista por integrante con RF-01–RF-30, RNF-01–RNF-33, ADR-001–ADR-017, módulos y cabeceras, los TC comprendidos entre TC-001 y TC-024 y los defectos/incidentes documentados. Marcar para cada elemento: “explico”, “localizo”, “identifico riesgo”, “muestro evidencia” y “declaro límites”. Los IDs sin definición se estudian como huecos, no se rellenan por intuición.

Para practicar sin especializar a una sola persona, rotar: una persona responde, otra elige el elemento y otra verifica el código y la evidencia; en la siguiente ronda cambian roles. Al finalizar, cada persona debe haber defendido todas las familias.

### Tercera vuelta: ocho asignaciones por persona

1. Elegir cualquier RF y defender un ejemplo válido y uno de rechazo.
2. Elegir cualquier RNF y precisar cómo se mide y qué alcance tiene la evidencia.
3. Elegir cualquier ADR y explicar alternativa, consecuencia y vigencia frente al código.
4. Elegir cualquier módulo y seguir una llamada desde entrada hasta efecto observable.
5. Elegir cualquier TC y mostrar precondición, estímulo, aserción, limpieza, código y evidencia.
6. Elegir un defecto registrado y distinguir síntoma, causa/propuesta, estado de corrección y regresión.
7. Entregar un MC del banco y pedir contrato, diff y verificación focalizada.
8. Entregar solo el síntoma de un IN y evaluar hipótesis, diagnóstico, recuperación y evidencia del cierre.

No reservar RF a una persona y RNF a otra: cualquiera puede recibir cualquiera de los ocho tipos.

### Preguntas de defensa que atraviesan todo el proyecto

- ¿Por qué una admisión con retorno 0 puede terminar después en FAILED?
- ¿Por qué `max_cola=0` no prohíbe que un Job pase brevemente por QUEUED durante su arranque?
- ¿Qué protege el mutex y qué protege flock? ¿Qué significa publicar mediante rename y qué añade fsync?
- ¿Por qué no se debe matar el PID de jobs.json sin comprobar identidad?
- ¿Cómo se diferencia cancelación solicitada, muerte externa por señal e interrupción de supervisión?
- ¿Por qué un evento, un archivo lock y un PASS histórico no bastan por sí solos para afirmar estado actual?
- ¿Qué diferencia hay entre autorizar red, registrar IP, permitir operación y permitir programa?
- ¿Por qué un hostname no es la identidad autenticada del cliente?
- ¿Qué se comparte detrás de portproxy en WSL NAT y qué separa realmente el firewall?
- ¿Qué ocurre si una respuesta se pierde después del commit del Job? ¿Cómo se reintenta sin duplicar?
- ¿Por qué `recv` no define la frontera de un mensaje y por qué cada conexión necesita residual propio?
- ¿Qué protección existe ante formatos inválidos y qué límites de CPU/disco/concurrencia quedan?
- ¿Por qué logs redactados no significan que jobs.json esté libre de secretos?
- ¿Qué evidencia falta hoy para afirmar RNF-06, una VPN real, TLS o interacción de terminal?
- ¿Cómo demostrar que un cambio de texto no altera un consumidor, un mensaje JSON o un script de prueba?

### Criterios para considerar preparada a una persona

| Dimensión | Respuesta suficiente | Señal de preparación incompleta |
| --- | --- | --- |
| Comportamiento | Predice entrada, estado, resultado y rechazos con un ejemplo concreto. | Recita el título del requisito o confunde CLI y Job. |
| Código | Localiza función y sigue el flujo hasta el efecto y sus dependencias. | Solo muestra una carpeta o una cabecera sin seguir la implementación. |
| Riesgos | Explica una carrera/límite real y la protección o brecha actual. | Dice “es seguro” sin condiciones ni límites. |
| Evidencia | Relaciona aserción, resultado, versión y alcance; reconoce ausencias. | Usa cualquier PASS o una referencia inexistente. |
| Modificación | Define alcance, hace un cambio revisable y comprueba regresión pertinente. | Cambia expectativas o elimina validaciones para pasar. |
| Incidente | Investiga con hipótesis y observaciones sin afectar procesos/datos ajenos. | Borra historial, mata procesos por nombre o atribuye causa sin comprobarla. |

## Fuentes del proyecto para ampliar el estudio

Las rutas son enlaces relativos al repositorio para poder navegar desde este archivo.

- **Orientación y estructura:** [README.md](README.md), [RESUMEN-FASES-HERMES.md](RESUMEN-FASES-HERMES.md), [Estructura del proyecto.md](docs/technical-guide/2-Nucleo%20del%20proyecto/Estructura%20del%20proyecto.md), [main.cpp.md](docs/technical-guide/2-Nucleo%20del%20proyecto/main.cpp.md).

- **Instalación y dependencias:** [Instalacion_y_Ejecucion.md](docs/technical-guide/1-Requisitos-de-instalacion/Instalacion_y_Ejecucion.md), [Librerias.md](docs/technical-guide/1-Requisitos-de-instalacion/Librerias.md), [Requisitos-previos.md](docs/technical-guide/1-Requisitos-de-instalacion/Requisitos-previos.md), [Makefile](src/hermes/Makefile).

- **Uso y red:** [user-guide.md](docs/user-guide/user-guide.md), [red-setup.md](docs/user-guide/red-setup.md), [red-nombres-host.md](docs/user-guide/red-nombres-host.md), [red-wsl-pc-a-pc-b.md](docs/user-guide/red-wsl-pc-a-pc-b.md), [CONTEXTO-RED-ACTUAL.md](docs/technical-guide/2-Nucleo%20del%20proyecto/CONTEXTO-RED-ACTUAL.md).

- **Verificación:** [traceability-matrix.md](verif/verification-plan/traceability-matrix.md), [verification-plan.md](verif/verification-plan/verification-plan.md), [test-cases.md](verif/test-cases/test-cases.md), [README.md](verif/scripts/README.md), [GUIA-PRUEBAS-RED.md](verif/scripts/GUIA-PRUEBAS-RED.md), [results.md](verif/results/results.md), [test-data.md](verif/test-data/test-data.md), [jobs.json](verif/json_test/TC-18/jobs.json).

- **Diseños e historial relevantes:** [DESARROLLO-RF-22.desconexion-cliente.md](docs/technical-guide/2-Nucleo%20del%20proyecto/DESARROLLO-RF-22.desconexion-cliente.md), [implementacion-inicial-RF-13.md](docs/technical-guide/2-Nucleo%20del%20proyecto/implementacion-inicial-RF-13.md), [44-cola-espera-limite-concurrencia.md](docs/ai-usage/44-cola-espera-limite-concurrencia.md), [52-RNF-15-redaccion-secretos.md](docs/ai-usage/52-RNF-15-redaccion-secretos.md), [58-TC-011-restriccion-red.md](docs/ai-usage/58-TC-011-restriccion-red.md), [RF-09.filter.change.md](docs/change-requests/RF-09.filter.change.md).

- **Gestión y responsabilidades:** [roles.md](project-managment/roles.md), [riesgos.md](project-managment/riesgos.md), [cronograma.md](project-managment/cronograma.md), [minutas.md](project-managment/meetings/minutas.md).

Las minutas MIN-01 a MIN-06 y los registros de `docs/ai-usage/` aportan contexto de decisiones y cambios; contrastarlos siempre con el código y no tratarlos como evidencia de ejecución nueva. La solicitud de cambio de filtro por programa es histórica: hoy `filtrarPorPrograma` existe. El plan de verificación general contiene poco desarrollo; los casos y sus aserciones dan el detalle concreto.

## Control de cobertura de esta guía

- **30 IDs RF:** RF-01 a RF-30, incluidos los dos huecos explícitos RF-04/RF-15 y los IDs definidos solo en matriz/pruebas.
- **33 IDs RNF:** RNF-01 a RNF-33, incluidos los huecos RNF-17/RNF-19/RNF-25 y las discrepancias de evidencia.
- **17 ADR numerados:** ADR-001 a ADR-017, más la referencia a su plantilla y las sustituciones relevantes.
- **25 implementaciones C++ y 25 cabeceras:** módulos, contratos, utilidades, dependencia, construcción, ejemplo y enlaces de datos/configuración/red.
- **22 scripts TC del rango TC-001 a TC-024:** todos tienen ficha de estudio; también se enlazan sus especificaciones alternativas y los resultados realmente presentes.
- **Defectos e incidentes registrados:** ERR-01, ERR-02, ERR-03 y el problema de cola referido como Issue #102, diferenciando propuesta, corrección y evidencia.
- **18 modificaciones limitadas y 24 incidentes de práctica:** ejercicios explícitamente propuestos para cubrir comportamiento, localización, riesgos y evidencia.

Antes de una evaluación posterior, repetir el inventario y revisar los cambios desde esta fecha. Esta cobertura describe los artefactos existentes y sus huecos; no convierte documentación contradictoria o evidencia ausente en cumplimiento demostrado.
