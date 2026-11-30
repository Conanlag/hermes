
## Ejecucion: 2026-11-29 22:06:50 -0600

```text
PASS AC1: el servicio inicia y responde al ping con protocolo v1.
$ hermes red job 127.0.0.1 --request-id tc009-running bash -c trap '' TERM; while :; do sleep 1; done
job ID: 1
PID: pendiente (en cola)
PASS AC2: Job 1 activo con proceso hijo PID 492.
OK: scheduler.stopping publicado antes de terminar el scheduler.
$ hermes job true
[31mNo se pudo crear el Job: El scheduler está cerrándose; no se aceptan nuevos trabajos[0m
PASS AC3: una solicitud concurrente al cierre se rechaza sin crear un Job.
$ hermes clean scheduler
[34mScheduler detenido correctamente.[0m
PASS AC4: el hijo terminó, el Job quedó INTERRUPTED y scheduler.lock se liberó.
$ hermes job true
job ID: 2
PID: 572
$ hermes clean scheduler
[34mScheduler detenido correctamente.[0m
PASS AC5: se puede iniciar de nuevo y admitir trabajos tras el cierre.
PASS AC6: SIGTERM detuvo el listener, liberó el socket y el registro de servicio.
PASS: TC-009 (RF-15, RNF-25)

Codigo de salida TC-009: 0
```

## Ejecucion: 2026-11-29 22:21:14 -0600

```text
PASS AC1: el servicio inicia y responde al ping con protocolo v1.
$ hermes red job 127.0.0.1 --request-id tc009-running bash -c trap '' TERM; while :; do sleep 1; done
job ID: 1
PID: pendiente (en cola)
PASS AC2: Job 1 activo con proceso hijo PID 573.
OK: scheduler.stopping publicado antes de terminar el scheduler.
$ hermes job true
[31mNo se pudo crear el Job: El scheduler está cerrándose; no se aceptan nuevos trabajos[0m
PASS AC3: una solicitud concurrente al cierre se rechaza sin crear un Job.
$ hermes clean scheduler
[34mScheduler detenido correctamente.[0m
PASS AC4: el hijo terminó, el Job quedó INTERRUPTED y scheduler.lock se liberó.
$ hermes job true
job ID: 2
PID: 656
$ hermes clean scheduler
[34mScheduler detenido correctamente.[0m
PASS AC5: se puede iniciar de nuevo y admitir trabajos tras el cierre.
PASS AC6: SIGTERM detuvo el listener, liberó el socket y el registro de servicio.
PASS: TC-009 (RF-15, RNF-25)

Codigo de salida TC-009: 0
```
