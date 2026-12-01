# RNF-19 — Compilación sin advertencias nuevas

## Descripción

El repositorio deberá compilar sin advertencias nuevas bajo las opciones acordadas por el equipo.

## Categoría

Mantenibilidad y construcción.

## Métrica de aceptación

La construcción completa debe terminar con código 0 sin advertencias nuevas usando las opciones del Makefile. La ejecución registrada obtuvo cero advertencias.

## Evidencia de verificación

Fecha: 2026-11-30. Árbol base: `707690b2532e08d429abdbd7f1997763f5e41bab`.
Entorno: Linux WSL2 `6.6.87.2-microsoft-standard-WSL2`, glibc 2.39, UID 1000, Python 3.15.2 y g++ 13.3.0 (Ubuntu 13.3.0-6ubuntu2~24.04.1).

Criterio proporcionado por el usuario: «El repositorio deberá compilar sin advertencias nuevas bajo las opciones acordadas por el equipo».

Resultado: **PASS**, código de salida 0. Se forzó la construcción con `make -B -C src/hermes hermes`, sin ejecutar el objetivo de inicialización `all`. Opciones del Makefile: `-Wall -Wextra -std=c++17 -Iinclude`, enlace con `-pthread`. Se capturaron stdout y stderr: cero diagnósticos de advertencia o error.

```text
make: Entering directory '/home/leo/tareas/proyecto/hermes/src/hermes'
g++ -Wall -Wextra -std=c++17 -Iinclude src/clean/clean.cpp src/events/event_log.cpp src/cancel/cancel.cpp src/storage/storage.cpp src/validator/validator.cpp src/recovery/recovery.cpp src/scheduler/scheduler.cpp src/main.cpp src/config/config_update.cpp src/config/config.cpp src/job/presentation.cpp src/job/job.cpp src/process/process.cpp src/status/status.cpp src/network/access.cpp src/network/server.cpp src/network/remote.cpp src/network/setup.cpp src/network/protocol.cpp src/network/service_status.cpp src/network/client.cpp src/health/health.cpp src/help/help.cpp src/filter/filter.cpp src/version/version.cpp -pthread  -o hermes
make: Leaving directory '/home/leo/tareas/proyecto/hermes/src/hermes'
Código de salida: 0
```
