# ADR-006: Creación y ejecución de procesos

## Contexto

Hermes representa cada solicitud como un Job persistido y ejecuta el programa en un proceso hijo supervisado por un worker. La admisión y la ejecución tienen resultados y tiempos diferentes.

## Decisión

`crearJob()` admite y persiste el trabajo en `QUEUED`; no ejecuta el programa. El scheduler reserva pendientes, los marca `RUNNING`, inicia el proceso y persiste su resultado final. La interfaz actual es:

```cpp
Job crearJob(const string& programa,
             const vector<string>& argumentos,
             const string& requestId = "",
             int trabajosMaximos = 5,
             int maxCola = 0,
             const string& propietarioRemoto = "");
```

`Job` contiene ID, PID, programa, argumentos, estado, tiempos de recepción/inicio/terminación, código y mensaje de resultado, `solicitudDuplicada` y `request_id`. [job.h](../../src/hermes/include/job.h) es la definición completa. El ID nuevo se deriva del máximo persistido dentro de la transacción protegida; una clave repetida con igual payload reutiliza su Job y una clave con payload incompatible se rechaza.

`iniciarProceso()` prepara los pipes antes de `fork()`, configura un grupo propio mediante `setpgid`, fija `PR_SET_PDEATHSIG=SIGKILL`, comprueba la carrera de muerte del padre y ejecuta con `execvp` y argv separado. El pipe auxiliar informa errores de arranque; stderr usa otro pipe. stdin y stdout se redirigen a `/dev/null`; no se ofrece terminal interactiva ni captura completa de stdout.

La identidad persistida permite distinguir un proceso propio de un PID reciclado: boot_id, inicio y grupo; sid permite revisar miembros del grupo sin líder. El worker interpreta `waitpid` para distinguir salida normal, error y señal. Cancelación gestionada y muerte externa por señal no se confunden.

El cierre coordinado detiene el arranque de nuevos procesos, termina los grupos propios con TERM, gracia de cinco segundos y KILL cuando corresponde, y registra `INTERRUPTED` para trabajos cuya supervisión se interrumpe. La recuperación no señala procesos cuya identidad no puede verificar.

## Justificación

| Justificación | Separar solicitud y proceso mantiene admisión, deduplicación y supervisión consistentes. |
| --- | --- |
| Alternativas | Ejecutar directamente en main sin historial; lanzar sin supervisión; usar posix_spawn sin la configuración Linux de muerte del padre. |
| Consecuencias | El CLI puede aceptar una solicitud que luego termine FAILED; PID y resultado deben consultarse en el ciclo de vida del Job. |
| Riesgos | Hay carreras entre reserva, arranque, cancelación y salida. Un programa que se separa deliberadamente de grupo/sesión limita el control basado en grupos; no hay sandbox por Job. |
| Evidencia técnica | [job.cpp](../../src/hermes/src/job/job.cpp), [process.cpp](../../src/hermes/src/process/process.cpp), [scheduler.cpp](../../src/hermes/src/scheduler/scheduler.cpp), [TC-005](../../verif/test-cases/TC-005.md), [TC-020](../../verif/test-cases/TC-020.md) y [TC-022](../../verif/test-cases/TC-022.md). |
