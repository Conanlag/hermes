# ADR-008: Capacidad de admisión y respuesta ante saturación

## Contexto

Hermes debe limitar los trabajos admitidos y rechazar el excedente explícitamente sin perder los ya aceptados. La relación inicial entre capacidad y workers fue ampliada por ADR-017.

## Decisión

La capacidad total vigente es `trabajos_maximos + max_cola`. Se cuentan conjuntamente los Jobs `QUEUED` y `RUNNING`; los terminales no consumen capacidad activa. `trabajos_maximos` dimensiona los workers (1–64, predeterminado 5) y `max_cola` agrega cupos de espera (0–256, predeterminado 0).

La comprobación y creación ocurren dentro de `modificarJobsSeguros()`. Si la capacidad está ocupada, se rechaza sin añadir registro y se registra WARN con motivo, ocupación y límites. Una clave `request_id` repetida con programa/argumentos iguales devuelve el Job existente antes de comprobar capacidad, sin consumir otro cupo.

Ejemplo: con 3 workers y 1 cupo, tres trabajos pueden estar RUNNING y uno QUEUED; una nueva solicitud se rechaza mientras sigan activos. Con `max_cola=0`, el límite total vuelve a ser `trabajos_maximos`.

[ADR-017](ADR-017-Cola-Espera.md) sustituye la fórmula inicial de esta decisión; el rechazo explícito y la admisión atómica se mantienen.

## Justificación

| Justificación | Un límite explícito acota carga y permite reintentos sin retener indefinidamente al solicitante. |
| --- | --- |
| Alternativas | Admitir ilimitadamente o bloquear la solicitud hasta liberar capacidad. |
| Consecuencias | Un Job terminal libera capacidad; el solicitante distingue rechazo de admisión de fallo posterior de ejecución. |
| Riesgos | Un cupo de espera grande eleva latencia; un conteo fuera del bloqueo permitiría sobre-admisión. |
| Evidencia técnica | [job.cpp](../../src/hermes/src/job/job.cpp), [config.h](../../src/hermes/include/config.h), [TC-002](../../verif/test-cases/TC-002.md) y [TC-023.sh](../../verif/scripts/TC-023.sh). |
