# SOL-02: Estado y propuesta para ERR-02 — Entrada interactiva

## Problema

Un programa que necesita entrada de terminal puede terminar con EOFError al ejecutarse como Job. El comportamiento está registrado en [ERR-02](../ERR-LIST/ERR-02.md).

## Implementación actual

`iniciarProceso()` en [process.cpp](../../../../src/hermes/src/process/process.cpp) redirige stdin y stdout a `/dev/null`, y stderr a un pipe. El [scheduler](../../../../src/hermes/src/scheduler/scheduler.cpp) se ejecuta en segundo plano y también desconecta sus canales de terminal.

Por tanto, el producto actual no ofrece una sesión interactiva para los Jobs. Que un hijo herede stdin en un punto aislado no garantiza entrada de usuario: puede heredar el descriptor ya desconectado del daemon. No se presenta ERR-02 como corregido.

## Propuesta pendiente

Antes de implementar interacción debe definirse cómo un usuario se conecta al Job, recibe prompts y entrega respuestas, cómo se separan sesiones concurrentes y qué sucede ante desconexión o cancelación. Conservar stdin sin esa definición puede bloquear workers o hacer competir Jobs por una terminal.

La propuesta histórica de heredar stdin no está aplicada en el código actual y no basta como solución completa. No se requiere modificar producción para documentar este estado.

## Verificación y criterios de una futura solución

Reproducir con un programa mínimo que lea una línea, en un entorno de datos propio. Contrastar canal de entrada del proceso, salida visible, código y estado final; conservar un Job no interactivo como testigo. Para declarar solución, demostrar entrada/salida de la sesión definida, aislamiento entre dos Jobs, cancelación y desconexión, sin romper supervisión ni persistencia.

TC-006 trata canales y códigos; no acredita por sí solo interacción de terminal.
