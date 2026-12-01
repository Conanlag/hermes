## Ejecucion: 2026-11-30 19:44:57 -0600

- Modo: local
- Destino: 127.0.0.1:dinamico
- Cliente: PC-B
- Commit: 0cb39c2
- Kernel: 6.18.33.2-microsoft-standard-WSL2
- Arbol: con cambios locales

```text
  Servidor principal en 127.0.0.1:59353
PASS V1/AC1: RST con la respuesta pendiente deja un unico evento ACEPTADA y un Job terminal
PASS V2/AC2: cancel de un Job terminal: RECHAZADA/NOT_CANCELABLE con jobs.json intacto
PASS V3/AC3: FIN a mitad de mensaje: INCOMPLETE_MESSAGE y un SIN_EFECTO sin identificadores
PASS V4/AC4: RST a mitad de mensaje: SIN_EFECTO por error de socket o lectura, sin Job
PASS V5/AC5: rechazo INVALID_JSON documentado una sola vez y sin duplicarse al cerrar
PASS V6/AC6: cancel inexistente: RECHAZADA/NOT_FOUND con el job_id solicitado
FAIL: AssertionError: AC11 red job sin Job ID: job ID: 3
PID: pendiente (en cola)

Resultado: 1

Codigo de salida TC-019: 1
```

## Ejecucion: 2026-11-30 19:46:15 -0600

- Modo: local
- Destino: 127.0.0.1:dinamico
- Cliente: PC-B
- Commit: 0cb39c2
- Kernel: 6.18.33.2-microsoft-standard-WSL2
- Arbol: con cambios locales

```text
  Servidor principal en 127.0.0.1:57599
PASS V1/AC1: RST con la respuesta pendiente deja un unico evento ACEPTADA y un Job terminal
PASS V2/AC2: cancel de un Job terminal: RECHAZADA/NOT_CANCELABLE con jobs.json intacto
PASS V3/AC3: FIN a mitad de mensaje: INCOMPLETE_MESSAGE y un SIN_EFECTO sin identificadores
PASS V4/AC4: RST a mitad de mensaje: SIN_EFECTO por error de socket o lectura, sin Job
PASS V5/AC5: rechazo INVALID_JSON documentado una sola vez y sin duplicarse al cerrar
PASS V6/AC6: cancel inexistente: RECHAZADA/NOT_FOUND con el job_id solicitado
PASS V7/AC7: doce desenlaces: cuatro ACEPTADA, cuatro RECHAZADA y cuatro SIN_EFECTO, sin repetir
PASS V8/AC8: todo ACEPTADA tiene su Job, los rechazados no dejan rastro y el esquema es completo
PASS V9/AC9: cinco cierres sin bytes amortiguados por la ventana y cinco con bytes documentados
PASS V10/AC10: mensaje parcial sin delimitador: REQUEST_TIMEOUT y SIN_EFECTO/TIMEOUT_LECTURA
PASS V11/AC11: servicio vivo tras cada fase: ping < 2 s, red job 8 y red filter responden
PASS V12/AC12: reenvio con el mismo request_id: duplicated true, mismo job_id y un solo Job
PASS V13/AC13: SIGTERM con codigo 0, puerto libre, Jobs terminales y scheduler sin huerfanos
PASS: RF-28 RF-22 TC-019 sin fallos.
Resultado: 0

Codigo de salida TC-019: 0
```

## Ejecucion: 2026-11-30 19:46:36 -0600

- Modo: local
- Destino: 127.0.0.1:dinamico
- Cliente: PC-B
- Commit: 0cb39c2
- Kernel: 6.18.33.2-microsoft-standard-WSL2
- Arbol: con cambios locales

```text
  Servidor principal en 127.0.0.1:39035
PASS V1/AC1: RST con la respuesta pendiente deja un unico evento ACEPTADA y un Job terminal
PASS V2/AC2: cancel de un Job terminal: RECHAZADA/NOT_CANCELABLE con jobs.json intacto
PASS V3/AC3: FIN a mitad de mensaje: INCOMPLETE_MESSAGE y un SIN_EFECTO sin identificadores
PASS V4/AC4: RST a mitad de mensaje: SIN_EFECTO por error de socket o lectura, sin Job
PASS V5/AC5: rechazo INVALID_JSON documentado una sola vez y sin duplicarse al cerrar
PASS V6/AC6: cancel inexistente: RECHAZADA/NOT_FOUND con el job_id solicitado
PASS V7/AC7: doce desenlaces: cuatro ACEPTADA, cuatro RECHAZADA y cuatro SIN_EFECTO, sin repetir
PASS V8/AC8: todo ACEPTADA tiene su Job, los rechazados no dejan rastro y el esquema es completo
PASS V9/AC9: cinco cierres sin bytes amortiguados por la ventana y cinco con bytes documentados
PASS V10/AC10: mensaje parcial sin delimitador: REQUEST_TIMEOUT y SIN_EFECTO/TIMEOUT_LECTURA
PASS V11/AC11: servicio vivo tras cada fase: ping < 2 s, red job 8 y red filter responden
PASS V12/AC12: reenvio con el mismo request_id: duplicated true, mismo job_id y un solo Job
PASS V13/AC13: SIGTERM con codigo 0, puerto libre, Jobs terminales y scheduler sin huerfanos
PASS: RF-28 RF-22 TC-019 sin fallos.
Resultado: 0

Codigo de salida TC-019: 0
```

## Ejecucion: 2026-11-30 19:47:18 -0600

- Modo: remoto
- Destino: 172.20.96.90:45871
- Cliente: PC-B
- Commit: 0cb39c2
- Kernel: 6.18.33.2-microsoft-standard-WSL2
- Arbol: con cambios locales

```text
ENTORNO: Host inalcanzable 172.20.96.90:45871: [Errno 111] Connection refused
Resultado: 2

Codigo de salida TC-019: 2
```

## Ejecucion: 2026-11-30 19:47:32 -0600

- Modo: remoto
- Destino: 172.20.96.90:45871
- Cliente: PC-B
- Commit: 0cb39c2
- Kernel: 6.18.33.2-microsoft-standard-WSL2
- Arbol: con cambios locales

```text
  Destino remoto 172.20.96.90:45871
SKIP (modo remoto) V1/AC1: submit cortado con RST y desenlace ACEPTADA
SKIP (modo remoto) V2/AC2: cancel de un Job terminal
SKIP (modo remoto) V3/AC3: mensaje truncado con FIN
SKIP (modo remoto) V4/AC4: mensaje truncado con RST
SKIP (modo remoto) V5/AC5: rechazo de formato sin duplicar el desenlace
SKIP (modo remoto) V6/AC6: rechazo de operacion NOT_FOUND
SKIP (modo remoto) V7/AC7: doce desenlaces unicos
SKIP (modo remoto) V8/AC8: cruce con jobs.json
SKIP (modo remoto) V9/AC9: ventana de 60 s
SKIP (modo remoto) V10/AC10: plazo de lectura
PASS V11/AC11: servicio vivo tras el corte: ping < 2 s, red job 1 y red filter responden
PASS V12/AC12: reenvio con el mismo request_id: duplicated true, mismo job_id y un solo Job
SKIP (modo remoto) V13/AC13: cierre ordenado del servidor y del scheduler
PARCIAL: TC-019 con comprobaciones omitidas.
Resultado: 3

Codigo de salida TC-019: 3
```
