# ADR-009: Cola persistente y reserva de trabajos pendientes

## Contexto

Hermes ejecuta Jobs concurrentemente mediante un pool limitado. Los pendientes deben sobrevivir al cierre del CLI y poder continuar tras recuperar el scheduler.

## Decisión

Los pendientes se representan como registros `QUEUED` en `jobs.json`. `reservarTrabajo()` recorre el arreglo persistido y toma el primer pendiente válido dentro de una modificación protegida; lo pasa a `RUNNING` para que otro worker no lo reserve otra vez.

La selección sigue el orden del arreglo persistido. Con varios workers, ese orden de reserva no garantiza el orden de arranque efectivo ni de terminación de los programas.

`trabajos_maximos` dimensiona el pool; `max_cola` agrega cupos de espera y la admisión limita activos a su suma, según [ADR-017](ADR-017-Cola-Espera.md). En cierre y recuperación, los QUEUED válidos se conservan; RUNNING sin supervisor se trata según ADR-011.

Esta descripción reemplaza el diseño inicial de cola exclusivamente en memoria y procesamiento secuencial: la fuente de pendientes actual es el almacenamiento persistente.

## Justificación

| Justificación | Usar el estado persistido como cola mantiene una fuente de verdad para CLI, scheduler y recuperación. |
| --- | --- |
| Alternativas | Cola exclusivamente volátil, broker externo o base de datos. |
| Consecuencias | Varios workers pueden ejecutar simultáneamente; las reservas se serializan y los pendientes se conservan entre reinicios. |
| Riesgos | Recorrer y reescribir JSON tiene coste creciente; bloqueos y disco afectan progreso. FIFO de selección no implica justicia temporal ni finalización FIFO. |
| Evidencia técnica | [scheduler.cpp](../../src/hermes/src/scheduler/scheduler.cpp), [storage.cpp](../../src/hermes/src/storage/storage.cpp), [TC-002](../../verif/test-cases/TC-002.md) y [TC-022](../../verif/test-cases/TC-022.md). |
