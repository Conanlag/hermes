# Uso de inteligencia artificial

# 59. TC-024 — Reposo y liberación de recursos

## Objetivo

Corregir la inestabilidad de TC-024 y la actividad del scheduler en reposo, cumpliendo RNF-33 sin aumentar la tolerancia de 8192 KiB por proceso ni omitir recursos.

## Solicitudes

El usuario compartió un fallo por no obtener cinco muestras consecutivas de reposo y pidió:

```text
puedes corregir el TC-024 que respete la liberacion de recursos en memoria y el RNF relacionado
```

Tras la corrección solicitó actualizar lo necesario en el repositorio.

## Diagnóstico

La última muestra del fallo coincidía con los FDs/sockets de base; no probaba estabilidad durante cinco muestras. Su delta RSS del scheduler era 7820 KiB, inferior a 8192 KiB, y el fallo ocurrió antes de la comprobación de memoria. El código releía jobs.json desde los workers y el coordinador cada 200 ms aun sin trabajo; además repetía lecturas para obtener request_id. Estas operaciones explican actividad transitoria y presión sobre el asignador, pero la muestra aislada no demuestra la causa exacta de cada oscilación ni ausencia de toda fuga.

## Implementación

- El scheduler recuerda la firma del archivo tras observar una cola sin trabajos reservables. La firma se toma antes de la transacción y se compara por dispositivo, inode, tamaño y tiempos mtime/ctime; una publicación concurrente provoca una revisión posterior en vez de quedar oculta en la caché. mutexArranque serializa las reservas.
- El coordinador omite la lectura de cancelaciones cuando no hay procesos activos. Los eventos RUNNING y finales obtienen request_id dentro de su transacción, sin volver a leer el historial.
- En glibc, malloc_trim(0) devuelve páginas libres al revisar una nueva versión vacía y sin procesos activos, después de destruir el JSON temporal. No se invoca en cada despertar ni garantiza devolver todos los bytes del asignador.
- TC-024 exige también RSS dentro de la tolerancia en las cinco muestras de reposo. Se mantienen el plazo de 15 s, FDs/sockets de base, ausencia de hijos, revisión de temporales y parada completa. El diagnóstico imprime las últimas 20 muestras y destinos de los FDs sin ocultar la aserción si /proc ya no existe.

## Validación y evidencia

Base registrada: `b1c6c7f` con cambios locales, Linux/WSL2, servidor y scheduler temporales en loopback.

| Ejecución del 2026-12-01 | Jobs | Delta RSS servidor / scheduler | Resultado |
|---|---|---|---|
| 07:10:23 | 202 | 768 / 756 KiB | AC1–AC6 PASS, código 0 |
| 07:17:35 | 1002 | 4480 / 776 KiB | AC1–AC6 PASS, código 0 |
| 07:24:27, entrada adicional registrada | 202 | 640 / 628 KiB | AC1–AC6 PASS, código 0 |

La compilación terminó sin advertencias y TC-005 pasó AC1–AC7 con código 0 como regresión de cancelación y continuidad del scheduler. Las comprobaciones controladas de reposo aceptaron RSS en el límite y actividad transitoria que cesa; rechazaron RSS excesivo, FDs/sockets retenidos e hijos supervivientes.

Se conservan los intentos fallidos: el aislamiento impidió inicialmente crear sockets (código 2); una primera corrida ampliada cumplió los criterios de recursos pero Bash terminó con código 2 por editar el script mientras se ejecutaba. Esta última no se considera PASS global; se repitió sin editar el archivo y se obtuvo código 0.

## Archivos y trazabilidad

- [scheduler.cpp](../../src/hermes/src/scheduler/scheduler.cpp) y [TC-024.sh](../../verif/scripts/TC-024.sh): corrección y medición.
- [TC-024](../../verif/test-cases/TC-024.md), [RNF-33](../technical-guide/2-Nucleo%20del%20proyecto/RNF-33-liberacion-recursos-estres.md) y [evidencia acumulativa](../../verif/results/results_TC-024.md): criterios, métricas e intentos originales.
- [TC-005](../../verif/results/results_TC-005.md): evidencia de regresión.
- Índices de casos/resultados, matriz, guía de scripts y nota histórica del contexto de red actualizados para distinguir cobertura vigente de auditorías antiguas. ADR-017 deja de atribuir saturación a la versión vigente de TC-024.

## Límites y aprendizaje

La cobertura es local e incluye TCP real; no demuestra LAN/VPN ni ausencia de fugas bajo carga ilimitada. Los cambios de documentación no implican una nueva ejecución completa de la suite. La evidencia adicional no permite afirmar identidad binaria entre corridas. Un PASS debe incluir el código final del script, no solo los mensajes internos de sus comprobaciones; el script debe permanecer sin cambios durante cada ejecución.
