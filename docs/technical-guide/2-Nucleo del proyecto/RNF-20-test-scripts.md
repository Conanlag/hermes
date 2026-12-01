# RNF-20 — Pruebas automatizadas

## Descripción

La verificación ejecutable de Hermes está en `verif/scripts/`, mediante scripts Bash por caso. Las fichas están en `verif/test-cases/` y las salidas conservadas en `verif/results/`. El Makefile actual no define un objetivo `test` ni utiliza un archivo `tests/test.sh`.

## Construcción y ejecución

Desde la raíz del repositorio, compilar el objetivo del binario y ejecutar el caso seleccionado:

```bash
make -C src/hermes hermes
bash verif/scripts/TC-013.sh
```

El objetivo `hermes` compila sin la inicialización adicional de la regla `all`. Algunos scripts realizan su propia construcción; revisar sus precondiciones antes de ejecutarlos.

El catálogo vigente comprende los scripts TC-001 a TC-024, incluidos TC-009 y TC-012. La [guía de scripts](../../../verif/scripts/README.md) y las [fichas](../../../verif/test-cases/test-cases.md) describen los escenarios. No se exige otorgar permiso de ejecución cuando se invoca el script mediante `bash`.

## Aislamiento y efectos

Las rutas del programa se resuelven por HOME, XDG y configuración de datos. Los casos deben preparar su contexto propio y cerrar solo sus servicios y Jobs. Un enlace de desarrollo apunta a datos reales del usuario; no es un fixture aislado por sí mismo.

Revisar especialmente los scripts históricos: TC-016 emplea limpieza por patrones de procesos y TC-017 usa archivos temporales compartidos; ambos pueden compilar e inicializar enlaces. No se afirma que todo el arnés esté aislado únicamente porque usa un HOME temporal. En red, comprobar puerto, interfaz y propiedad del servicio antes de modificarlo.

## Resultados y evidencia

Registrar comando, commit/árbol, binario, entorno, código de salida y aserciones. Distinguir salida de la prueba, retorno del CLI y código del Job. TC-010 puede devolver 3 por cobertura parcial según modo; su revisión conjunta local/LAN conserva esos resultados y no demuestra VPN.

Los scripts antiguos pueden guardar logs y los más recientes documentos acumulativos; consultar la ruta real en cada script. `results_TC-016.md` y `results_TC-017.md` conservan escenarios históricos distintos de sus scripts actuales y están identificados como tales. Un PASS de otra versión no acredita la ejecución actual.

## Implementación y límites

[Makefile](../../../src/hermes/Makefile) define construcción e instalación. [TC-014.sh](../../../verif/scripts/TC-014.sh) verifica dos clones del mismo commit e instalación de usuario; no incluye cambios locales sin confirmar. La actualización de esta descripción no añade pruebas ni acredita escenarios faltantes.

## Evidencia de inspección documental

Fecha: 2026-11-30. Árbol base: `707690b2532e08d429abdbd7f1997763f5e41bab`.
Entorno: Linux WSL2 `6.6.87.2-microsoft-standard-WSL2`, glibc 2.39, UID 1000, Python 3.15.2 y g++ 13.3.0 (Ubuntu 13.3.0-6ubuntu2~24.04.1).

Resultado de inspección: **PASS**. El repositorio contiene TC-001 a TC-024 en `verif/scripts/`, con fichas y evidencias por caso. Existen resultados acumulativos de integración local, red, recuperación, concurrencia y estrés. Esto acredita la existencia y trazabilidad de la automatización, no que toda la suite se haya ejecutado nuevamente. Las referencias históricas de la documentación técnica no agregan scripts al catálogo vigente.
