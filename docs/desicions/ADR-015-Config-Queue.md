# ADR-015: Configuración de concurrencia y relación con la cola

## Contexto

Hermes mantiene un pool de workers y una capacidad de espera configurable. Guardar ajustes y aplicarlos a un daemon activo son operaciones distintas.

## Decisión

1. `config.json` está en `$XDG_CONFIG_HOME/hermes` si la variable es absoluta o en `$HOME/.config/hermes`. Sus cambios se serializan con `config.lock` y se publican atómicamente.
2. `trabajos_maximos` define workers (1–64, predeterminado 5); `max_cola` agrega espera (0–256, predeterminado 0). La admisión cuenta QUEUED + RUNNING y compara con la suma. [ADR-017](ADR-017-Cola-Espera.md) sustituye la relación inicial de un único límite.
3. La lectura usa valores predeterminados para campos ausentes o de tipo incorrecto; los enteros fuera de rango se ajustan según el cargador. La actualización mediante `configmax` es estricta y rechaza valores inválidos sin cambios parciales. Las entradas unsigned extremas quedan fuera de la aceptación numérica acotada de TC-013; no se afirma que estén corregidas.
4. `configmax <N>`, `configmax --cola <M>` y la variante combinada guardan sin iniciar ni redimensionar el scheduler. Los workers se dimensionan al arrancar; la admisión lee la configuración vigente en cada operación de alta.
5. `clean scheduler` solicita cierre ordenado: los trabajos en ejecución se interrumpen explícitamente y los QUEUED se conservan. El siguiente comando que necesite scheduler lo inicia con la concurrencia vigente. No se borran manualmente los locks ni el historial.

## Justificación

| Justificación | La configuración permite ajustar límites sin recompilar y conserva un punto explícito de aplicación de workers. |
| --- | --- |
| Alternativas | Workers fijos, recarga en caliente o reinicio por borrado de archivos de bloqueo. |
| Consecuencias | Guardar un número nuevo no cambia los workers de un proceso ya activo; reiniciarlo afecta a sus Jobs en ejecución. |
| Riesgos | Concurrencia elevada consume recursos y cola grande aumenta espera; lectura tolerante no debe confundirse con aceptación estricta de cambios. |
| Evidencia técnica | [config.cpp](../../src/hermes/src/config/config.cpp), [config_update.cpp](../../src/hermes/src/config/config_update.cpp), [scheduler.cpp](../../src/hermes/src/scheduler/scheduler.cpp), [TC-002](../../verif/test-cases/TC-002.md) y [TC-013](../../verif/test-cases/TC-013.md). |
