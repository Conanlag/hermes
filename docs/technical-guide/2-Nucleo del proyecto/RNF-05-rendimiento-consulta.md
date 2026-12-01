# RNF-05 — Rendimiento de consulta de estado

## Descripción

La consulta de estado de los Jobs deberá responder en menos de un segundo para al menos 100 trabajos almacenados en el entorno de prueba. Se mide el tiempo de respuesta del comando de consulta, no el tiempo que tarda un Job externo en ejecutarse.

## Categoría

Rendimiento.

## Métrica de aceptación

- Con 100 o más Jobs almacenados, la consulta devuelve sus resultados en menos de `1.0 s`.
- La consulta no modifica el historial persistido.
- La evidencia debe identificar el tipo de consulta medido: programa no acredita automáticamente el tiempo de consulta por estado.

## Verificación

El caso de sistema [TC-004](../../../verif/test-cases/TC-004.md) compila Hermes, configura 64 como límite de admisión en un `HOME` temporal, crea 100 Jobs `echo hola`, espera a que todos terminen y mide con `time` de Bash `hermes filter programa echo`. Comprueba que se devuelvan al menos 100 coincidencias y que la duración sea menor a un segundo.

La secuencia manual equivalente, en un entorno de prueba aislado, es:

```bash
for i in {1..100}; do hermes job echo hola; done
time hermes filter programa echo
```

La salida de `hermes filter programa echo` debe incluir al menos 100 Jobs. La prueba mide únicamente la duración de esa consulta, no el tiempo que tardan en ejecutarse los Jobs.

## Evidencia de verificación manual

Fecha: 2026-11-30. Árbol base: `707690b2532e08d429abdbd7f1997763f5e41bab`.
Entorno: Linux WSL2 `6.6.87.2-microsoft-standard-WSL2`, glibc 2.39, UID 1000, Python 3.15.2 y g++ 13.3.0 (Ubuntu 13.3.0-6ubuntu2~24.04.1).

Resultado: **PASS**, código de salida 0.

Se ejecutó una comprobación mediante Python y el CLI real, usando una copia temporal del binario y HOME/XDG propios, sin enlaces de desarrollo ni datos del usuario. SHA256 del binario probado: `d209a40a3e6a1c4e902c9c302d8e210dc40ba242c5da7988f9833d7f8ea3f567`.

Procedimiento ejecutado:

1. Configurar tres workers mediante `hermes configmax 3`.
2. Enviar secuencialmente 500 trabajos `hermes job --request-id <id-único> echo <argumento-único>`, comprobar retorno 0 e ID válido y esperar `SUCCEEDED` antes del siguiente envío, con plazo de 15 s por trabajo.
3. Leer el arreglo JSON y exigir exactamente 500 registros y 500 IDs únicos. Comprobar en cada registro programa, argumento y request_id esperados, estado SUCCEEDED, código 0 y tiempos de recepción, inicio y terminación no vacíos.
4. Detener el scheduler con `hermes clean scheduler` y guardar los bytes del historial.
5. Medir con `time.perf_counter()` cada proceso CLI completo: `hermes filter status SUCCEEDED` y `hermes filter programa echo`. Exigir 500 IDs, igualdad con los admitidos, duración estrictamente menor a 1 s y archivo idéntico byte por byte después de cada consulta.
6. Consultar por ID el último trabajo, exigir SUCCEEDED y volver a comprobar que el historial no cambió. Cerrar el servicio propio y eliminar el entorno temporal.

Resumen de salida observada:

```text
Admitidos y terminados: 100
Admitidos y terminados: 200
Admitidos y terminados: 300
Admitidos y terminados: 400
Admitidos y terminados: 500
PASS consulta status: 500 Jobs en 0.057101 s (< 1 s)
PASS consulta programa: 500 Jobs en 0.032064 s (< 1 s)
PASS conservación: 500 IDs únicos, argumentos, request_id, estados, tiempos y resultados íntegros tras cerrar scheduler
PASS RNF-05 RNF-06; código 0
```

TC-004 conserva su cobertura original de consultas. La medición por estado y la conservación de 500 registros se acreditan mediante esta verificación manual; TC-018 sigue siendo exclusivamente un caso de idempotencia. Las latencias corresponden al entorno medido y no garantizan el mismo tiempo en cualquier equipo.

## Módulos o componentes afectados

- `filter`: lectura y presentación de los Jobs consultados.
- `storage`: lectura segura de `jobs.json`.
- `verif/scripts/TC-004.sh`: creación de 100 Jobs y medición de la consulta.

## Restricciones tecnológicas o de arquitectura

La medición depende del hardware, la carga del equipo y el almacenamiento. La prueba usa un `HOME` temporal para no medir ni modificar el historial personal. La referencia de aceptación es el entorno de prueba y no una garantía de latencia idéntica en cualquier equipo.
