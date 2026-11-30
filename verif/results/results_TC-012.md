
## Ejecucion: 2026-11-29 18:33:43 -0600

- Modo: local
- Destino: 127.0.0.1:dinamico
- Cliente: PC-B
- Commit: 398a6f5
- Kernel: 6.18.33.2-microsoft-standard-WSL2
- Arbol: con cambios locales

```text
  Servidor principal en 127.0.0.1:52363
  Servidor listado en 127.0.0.1:38681
  Preparando 40 Jobs con argumento de 2000 bytes...
  Servidor excesiva en 127.0.0.1:36069
  Preparando 50 Jobs con argumento de 6000 bytes...
PASS V1/AC1: una linea JSON con pong, version 1 y request_id ecoado; sin bytes extra
PASS V2/AC2: envio de 113 bytes en 4.56 s aceptado una sola vez
PASS V3/AC3: 40 Jobs reconstruidos byte a byte y mostrados por el CLI sin truncamiento
PASS V4/AC4: trece defectos con su codigo exacto, eco correcto y sin filtrar el mensaje
PASS V5/AC5: sobre valido atendido, rechazo con EOF acotado y lo encadenado descartado
PASS V6/AC6: FIN, RST, SIGKILL e inactividad confinados a su descriptor y sin Jobs parciales
PASS V7/AC7: RST tras el submit deja un unico Job terminal, consultable y sin duplicados
PASS V8/AC8: el corte a 512 bytes no mezcla ni trunca el list posterior
PASS V9/AC9: 50 ciclos sin fuga de descriptores (4 -> 4) ni temporales
PASS V10/AC10: 40 unibyte sin bloqueo (ping en 5 ms) y 33a conexion rechazada por cupo
PASS V11/AC11: un aviso por motivo en la ventana, cierre normal silencioso y bitacora sin contenido
PASS V12/AC12: bordes 16384/16385, operation 32/33 y request_id 128/129; exceso sin cerrar
PASS V13/AC13: siete respuestas mal formadas con diagnostico propio, codigo 1 y sin trazas JSON
PASS V14/AC14: 20 transacciones FIFO, pausas de 2,2 s sin corte, control de 4,0 s y FIN limpio
PASS V15/AC15: A a medias no bloquea a B y cada respuesta vuelve a su socket
PASS: RF-21 RF-22 RNF-14 RNF-24 TC-012 sin fallos.
Resultado: 0

Codigo de salida TC-012: 0
```

## Ejecucion: 2026-11-29 18:35:29 -0600

- Modo: local
- Destino: 127.0.0.1:dinamico
- Cliente: PC-B
- Commit: 398a6f5
- Kernel: 6.18.33.2-microsoft-standard-WSL2
- Arbol: con cambios locales

```text
  Servidor principal en 127.0.0.1:42939
  Servidor listado en 127.0.0.1:57647
  Preparando 40 Jobs con argumento de 2000 bytes...
  Servidor excesiva en 127.0.0.1:40465
  Preparando 50 Jobs con argumento de 6000 bytes...
PASS V1/AC1: una linea JSON con pong, version 1 y request_id ecoado; sin bytes extra
PASS V2/AC2: envio de 113 bytes en 4.56 s aceptado una sola vez
PASS V3/AC3: 40 Jobs reconstruidos byte a byte y mostrados por el CLI sin truncamiento
PASS V4/AC4: trece defectos con su codigo exacto, eco correcto y sin filtrar el mensaje
PASS V5/AC5: sobre valido atendido, rechazo con EOF acotado y lo encadenado descartado
PASS V6/AC6: FIN, RST, SIGKILL e inactividad confinados a su descriptor y sin Jobs parciales
PASS V7/AC7: RST tras el submit deja un unico Job terminal, consultable y sin duplicados
PASS V8/AC8: el corte a 512 bytes no mezcla ni trunca el list posterior
PASS V9/AC9: 50 ciclos sin fuga de descriptores (4 -> 4) ni temporales
PASS V10/AC10: 40 unibyte sin bloqueo (ping en 4 ms) y 33a conexion rechazada por cupo
PASS V11/AC11: un aviso por motivo en la ventana, cierre normal silencioso y bitacora sin contenido
PASS V12/AC12: bordes 16384/16385, operation 32/33 y request_id 128/129; exceso sin cerrar
PASS V13/AC13: siete respuestas mal formadas con diagnostico propio, codigo 1 y sin trazas JSON
PASS V14/AC14: 20 transacciones FIFO, pausas de 2,2 s sin corte, control de 4,0 s y FIN limpio
PASS V15/AC15: A a medias no bloquea a B y cada respuesta vuelve a su socket
PASS: RF-21 RF-22 RNF-14 RNF-24 TC-012 sin fallos.
Resultado: 0

Codigo de salida TC-012: 0
```

## Ejecucion: 2026-11-29 18:37:16 -0600

- Modo: remoto
- Destino: 172.20.96.90:45869
- Cliente: PC-B
- Commit: 398a6f5
- Kernel: 6.18.33.2-microsoft-standard-WSL2
- Arbol: con cambios locales

```text
  Destino remoto 172.20.96.90:45869
PASS V1/AC1: una linea JSON con pong, version 1 y request_id ecoado; sin bytes extra
PASS V2/AC2: envio de 113 bytes en 4.57 s aceptado una sola vez
SKIP (modo remoto) V3/AC3: list de 40 Jobs leido byte a byte
SKIP (modo remoto) V5/AC5: sobre valido seguido de uno invalido
SKIP (modo remoto) V6/AC6: cortes a mitad de mensaje
SKIP (modo remoto) V7/AC7: RST tras un submit valido
SKIP (modo remoto) V8/AC8: corte del list con respuesta grande
SKIP (modo remoto) V9/AC9: conteo de descriptores y temporales
SKIP (modo remoto) V10/AC10: cupo de 32 conexiones
SKIP (modo remoto) V11/AC11: ventana de avisos de 60 s
SKIP (modo remoto) V12/AC12: bordes de longitud
PASS V4/AC4: trece defectos con su codigo exacto, eco correcto y sin filtrar el mensaje
PASS V13/AC13: siete respuestas mal formadas con diagnostico propio, codigo 1 y sin trazas JSON
PASS V14/AC14: 20 transacciones FIFO, pausas de 2,2 s sin corte, control de 4,0 s y FIN limpio
PASS V15/AC15: A a medias no bloquea a B y cada respuesta vuelve a su socket
PARCIAL: TC-012 con comprobaciones omitidas.
Resultado: 3

Codigo de salida TC-012: 3
```
