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

## Evidencia

La matriz conserva una medición histórica de TC-004 del 2026-10-30: 100 Jobs consultados por programa en 0.013 s. El archivo `verif/results/tc004.log` no está presente en esta copia; para acreditar el árbol vigente debe ejecutarse el caso y conservar salida, código y entorno.

El [script TC-004](../../../verif/scripts/TC-004.sh) mide filtro por programa. TC-018 actual y sus resultados corresponden a idempotencia, por lo que no se citan como medición de rendimiento. El criterio de consulta por estado sigue pendiente de evidencia específica; esta actualización no cambia la métrica ni implementa una prueba nueva.

## Módulos o componentes afectados

- `filter`: lectura y presentación de los Jobs consultados.
- `storage`: lectura segura de `jobs.json`.
- `verif/scripts/TC-004.sh`: creación de 100 Jobs y medición de la consulta.

## Restricciones tecnológicas o de arquitectura

La medición depende del hardware, la carga del equipo y el almacenamiento. La prueba usa un `HOME` temporal para no medir ni modificar el historial personal. La referencia de aceptación es el entorno de prueba y no una garantía de latencia idéntica en cualquier equipo.
