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

Un lote de envíos no prueba por sí solo el criterio: puede sufrir rechazos por capacidad, y debe contar los registros realmente admitidos y verificar su estructura. Esta actualización no añade ni ejecuta una prueba de capacidad.

## Evidencia

Existe [jobs.json de prueba](../../../verif/json_test/TC-18/jobs.json) como fixture histórico. Su presencia no demuestra que un script vigente lo haya validado. [results_TC-018.md](../../../verif/results/results_TC-018.md) contiene resultados de idempotencia y no se usa como evidencia de 500 registros. La matriz deja la evidencia de RNF-06 pendiente; su requisito y métricas se mantienen.

## Módulos o componentes afectados

- `job`: creación de registros y asignación de identificadores.
- `storage`: persistencia y lectura del arreglo de Jobs.
- `filter`: consulta de registros persistidos.
- Verificación: falta identificar una ejecución vigente que valide la capacidad y los metadatos requeridos.

## Restricciones tecnológicas o de arquitectura

El scheduler usa una cantidad acotada de workers configurada por separado de la capacidad del historial. Ejecutar el lote manual agrega datos persistentes al `HOME` indicado; debe usarse un entorno aislado para evitar mezclar los Jobs de prueba con datos de usuario.
