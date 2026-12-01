# ADR-010: Mecanismo de comunicación entre procesos (IPC)

## Contexto

El scheduler local necesita ejecutar programas, recoger su resultado y drenar stderr sin confundir ese canal con el protocolo TCP entre computadoras.

## Decisión

Se usan pipes anónimos, `fork()`, `dup2()`, `execvp()` y `waitpid()` para la supervisión local:

1. El padre crea antes de fork un pipe de stderr y otro auxiliar de errores de arranque, con cierre en exec cuando corresponde.
2. Tras fork, el hijo configura grupo propio y muerte por desaparición del padre, redirige stdin/stdout a `/dev/null` y stderr al extremo de escritura.
3. El hijo ejecuta el programa con argv separado. Si falla el arranque, informa el error por el canal auxiliar.
4. El padre cierra los extremos que no necesita; el worker drena stderr durante la supervisión y recoge el resultado mediante waitpid.
5. La cancelación y cierre usan señales y tratamiento de grupos propios, con gracia y escalamiento cuando corresponde.

No se captura stdout completo ni se implementa una terminal interactiva. La comunicación remota TCP/JSON es una capa independiente, descrita en ADR-016.

## Justificación

| Justificación | Los pipes son compatibles con el modelo padre-hijo y evitan una infraestructura de IPC adicional. |
| --- | --- |
| Alternativas | FIFOs, sockets Unix, memoria compartida o archivos temporales como canal. |
| Consecuencias | Se distinguen error de arranque, stderr del programa y resultado de terminación. |
| Riesgos | No drenar stderr puede bloquear el hijo; heredar extremos o descriptores innecesarios puede impedir detectar cierre o retener recursos. |
| Evidencia técnica | [process.h](../../src/hermes/include/process.h), [process.cpp](../../src/hermes/src/process/process.cpp) y [scheduler.cpp](../../src/hermes/src/scheduler/scheduler.cpp); scripts [TC-006](../../verif/scripts/TC-006.sh), [TC-020](../../verif/scripts/TC-020.sh) y [TC-021](../../verif/scripts/TC-021.sh). |
