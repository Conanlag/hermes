# Resultados TC-023 — Rechazo explícito cuando la cola está llena

**Fecha:** 2026-10-30  
**Entorno:** Linux WSL2, `HOME` temporal  
**Resultado:** PASS

## Ejecución

```bash
bash verif/scripts/TC-023.sh
```

El script completó con código `0` y reportó:

```text
PASS: el límite concurrente rechazó sin persistir Jobs extra, registró los rechazos y liberó la capacidad.
```

La prueba verificó que, con capacidad `2`, las solicitudes excedentes no se persistieran como Jobs, que los rechazos se registraran como eventos `WARN` y que cancelar un Job liberara capacidad para una solicitud posterior.

## Ejecucion: 2026-11-29 22:06:50 -0600

```text
OK: version 1 compatible, respuesta pong en sobre versionado
OK: version 0 rechazada como UNSUPPORTED_VERSION
OK: version 2 rechazada como UNSUPPORTED_VERSION
OK: version ausente rechazada como INVALID_VERSION
OK: version texto rechazada como INVALID_VERSION
OK: version decimal rechazada como INVALID_VERSION
OK: version booleano rechazada como INVALID_VERSION
OK: el servidor sigue atendiendo tras rechazos de compatibilidad
PASS: TC-023 cubrió rechazo concurrente por capacidad y compatibilidad estricta con el protocolo v1.

Codigo de salida TC-023: 0
```

## Ejecucion: 2026-11-29 22:21:14 -0600

```text
OK: version 1 compatible, respuesta pong en sobre versionado
OK: version 0 rechazada como UNSUPPORTED_VERSION
OK: version 2 rechazada como UNSUPPORTED_VERSION
OK: version ausente rechazada como INVALID_VERSION
OK: version texto rechazada como INVALID_VERSION
OK: version decimal rechazada como INVALID_VERSION
OK: version booleano rechazada como INVALID_VERSION
OK: el servidor sigue atendiendo tras rechazos de compatibilidad
PASS: TC-023 cubrió rechazo concurrente por capacidad y compatibilidad estricta con el protocolo v1.

Codigo de salida TC-023: 0
```
