# RNF-06 — Capacidad y conservación de metadatos de Jobs

## Descripción

Hermes deberá soportar al menos 500 registros de trabajos sin perder sus identificadores, argumentos, estados, marcas de tiempo ni resultados. La cantidad de workers limita la ejecución concurrente, pero no la cantidad de registros persistidos.

## Categoría

Escalabilidad y confiabilidad.

## Métrica de aceptación

- `jobs.json` conserva al menos 500 Jobs como un arreglo JSON válido.
- Cada registro conserva un `job_id` único y los campos de metadatos requeridos.
- Los argumentos mantienen su tipo de arreglo y los trabajos terminados conservan tiempos de inicio y terminación y código de salida.
- Una consulta posterior puede recuperar los registros sin alterar el historial.

## Verificación

La aceptación requiere un escenario aislado con al menos 500 registros, IDs únicos, metadatos íntegros y consulta posterior sin alterar el historial. El caso TC-018 actual verifica idempotencia de solicitudes, no esa capacidad; no debe atribuirse a ese script la validación de un fixture de 519 Jobs.

Un lote de envíos no prueba por sí solo el criterio: puede sufrir rechazos por capacidad, y debe contar los registros realmente admitidos y verificar su estructura. La revisión de cierre ejecutó este escenario como verificación manual complementaria, sin añadir casos TC.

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

- `job`: creación de registros y asignación de identificadores.
- `storage`: persistencia y lectura del arreglo de Jobs.
- `filter`: consulta de registros persistidos.
- Verificación: procedimiento y resultados conservados en la sección de evidencia de este documento.

## Restricciones tecnológicas o de arquitectura

El scheduler usa una cantidad acotada de workers configurada por separado de la capacidad del historial. Ejecutar el lote manual agrega datos persistentes al `HOME` indicado; debe usarse un entorno aislado para evitar mezclar los Jobs de prueba con datos de usuario.
