# RNF-17 — Organización modular del código

## Descripción

El código deberá organizarse en módulos con responsabilidades identificables y sin archivos monolíticos injustificados.

## Categoría

Mantenibilidad.

## Métrica de aceptación

Las responsabilidades del CLI, admisión, ejecución, supervisión, persistencia y red deben identificarse en módulos e interfaces. Los archivos extensos deben tener una responsabilidad y justificación explícitas.

## Evidencia de verificación

Fecha: 2026-11-30. Árbol base: `707690b2532e08d429abdbd7f1997763f5e41bab`.
Entorno: Linux WSL2 `6.6.87.2-microsoft-standard-WSL2`, glibc 2.39, UID 1000, Python 3.15.2 y g++ 13.3.0 (Ubuntu 13.3.0-6ubuntu2~24.04.1).

Criterio proporcionado por el usuario: «El código deberá organizarse en módulos con responsabilidades identificables y sin archivos monolíticos injustificados».

Resultado de inspección: **PASS**. Se contrastaron ADR-004, el inventario de `src/hermes/src/`, las cabeceras públicas y los puntos de entrada. `main.cpp` (396 líneas) despacha el CLI; `job` admite y representa trabajos; `process` ejecuta y señala procesos; `scheduler` coordina workers y supervisión; `storage` escribe/recupera JSON; `recovery` reconcilia procesos; `network` separa cliente, servidor, protocolo, acceso, operaciones remotas y configuración. Validación, configuración, eventos, filtros, ayuda y salud tienen implementaciones propias.

El archivo más extenso propio es `scheduler.cpp` (1562 líneas): su tamaño se justifica por reserva de trabajos, registro de procesos activos, workers, supervisión de cancelaciones y coordinación del apagado. Usa las interfaces de persistencia, procesos, recuperación y bitácora; no concentra sus implementaciones ni el protocolo TCP. La biblioteca externa `include/nlohmann/json.hpp` no es un módulo monolítico desarrollado por el equipo. La aceptación se basa en responsabilidades identificables, no en un límite de líneas no acordado.
