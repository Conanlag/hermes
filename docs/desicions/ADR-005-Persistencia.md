# ADR-005: Implementación de persistencia

## Contexto

Hermes necesita conservar Jobs y resultados entre invocaciones y recuperarse después de perder la supervisión del scheduler, con acceso concurrente desde CLI, workers y servidor.

## Decisión

Se usa un arreglo JSON en `jobs.json`, con `nlohmann/json` incluido en el repositorio. El directorio efectivo es `directorio_datos` válido de la configuración o `$HOME/.local/share/hermes/data`. El enlace `src/hermes/data` facilita inspeccionarlo en desarrollo.

Los registros conservan `job_id`, `programa`, `argumentos`, `status`, `pid`, tiempos, `codigo_salida`, `mensaje_error` y `cancel_requested`; `request_id`, propietario remoto e identidad de proceso se agregan cuando corresponde. La identidad incluye `boot_id`, `pid_inicio` y `sid`; las interrupciones pueden añadir `motivo` y `proceso_terminado`. La estructura `Job` usada por el CLI no representa necesariamente todos los campos persistidos.

`jobs.lock` serializa el acceso junto con el mutex interno. Las modificaciones usan temporal exclusivo en el mismo directorio, escritura completa, `fsync`, respaldo de la versión válida anterior, `rename` y sincronización del directorio. La lectura utiliza el principal válido o recupera desde `jobs.json.bak`; si no hay fuente válida informa error. La recuperación contempla temporales huérfanos y estados sin supervisión.

`events.jsonl` es una bitácora separada; `scheduler.lock` y `network-service.lock` registran exclusividad de servicios. `config.json` y `config.lock` están en el directorio de configuración, no en datos. `network.json` está en el directorio de red.

La inicialización crea los datos iniciales ausentes; no reemplaza silenciosamente un historial corrupto por vacío. [ADR-011](ADR-011-Recuperacion-de-datos.md) y [ADR-012](ADR-012-Atomicidad.md) precisan recuperación y atomicidad.

## Justificación

| Justificación | JSON permite inspección y persistencia sin configurar un servicio externo. |
| --- | --- |
| Alternativas | Texto sin esquema, almacenamiento solo en memoria o SQLite. |
| Consecuencias | El estado autoritativo reside en jobs.json; los eventos complementan el diagnóstico. |
| Riesgos | Reescribir el historial tiene coste creciente. La durabilidad depende del filesystem y de errores de I/O; una prueba de SIGKILL no acredita todos los cortes físicos de energía. |
| Evidencia técnica | [storage.cpp](../../src/hermes/src/storage/storage.cpp), [data_paths.h](../../src/hermes/include/data_paths.h), [scheduler.cpp](../../src/hermes/src/scheduler/scheduler.cpp) y [TC-022](../../verif/test-cases/TC-022.md). |
