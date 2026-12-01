# Evidencias de ejecuciones de prueba

| Caso | Req ID | Descripción | Resultado | Evidencia |
|:---|:---|:---|:---|:---|
| TC-004 | RF-08, RF-09, RNF-05 | Consulta y listado por filtros; consulta de 100 Jobs `echo` en menos de 1 s | PASS (2026-10-30) | `verif/results/tc004.log` |
| TC-021 | RF-30 | Cancelación normal de un proceso que ignora SIGTERM y escalamiento forzoso después del periodo de gracia de 5 segundos | PASS | `verif/results/tc021.log` |
| TC-022 | RNF-28, RNF-31 | Interrupción durante persistencia y recuperación fail-closed | PASS | `verif/results/results_TC-022.md` |
| TC-024 | RNF-33 | Estrés local/TCP real, dos rondas de 202 y 1002 Jobs; RSS/FDs/sockets/hijos/temporales, cierre de clientes y reutilización del puerto | PASS completo, AC1–AC6, código 0 (2026-12-01) | [results_TC-024.md](./results_TC-024.md) |
| TC-002 | RF-03, RF-05, RNF-04, RNF-07 | Cola de espera con `trabajos_maximos: 3` y `max_cola: 1`: 4/4 solicitudes admitidas, 3 `RUNNING` + 1 `QUEUED`, y la retenida pasa a `RUNNING` | PASS (2026-11-07) | `verif/results/tc002.log` |
| TC-003 | RF-06, RF-07 | Estados y tiempos: `SUCCEEDED`, `FAILED`, `CANCELED` y `QUEUED` con 5 workers + 1 cupo de espera | PASS (2026-11-07) | `verif/results/tc003.log` |

La corrección de reposo del scheduler conserva el límite de RSS de **8192 KiB por proceso**, cinco muestras consecutivas y el plazo de 15 s. En la ejecución de 1002 Jobs, el incremento final fue **4480 KiB en servidor** y **776 KiB en scheduler**, con FDs/sockets de vuelta a su base y limpieza completa. La regresión de cancelación [TC-005](./results_TC-005.md) también terminó con AC1–AC7 PASS y código 0 el 2026-12-01. Los resultados parciales e intentos fallidos permanecen en los historiales; las entradas anteriores de otros casos no representan nuevas ejecuciones.
