# ADR-004: Estructura de módulos

## Contexto

Hermes implementa admisión, ejecución, supervisión, persistencia y operaciones de red. Separar estas responsabilidades permite seguir el comportamiento sin concentrarlo en `main.cpp`.

## Decisión

Las interfaces y utilidades compartidas están en `include/`; las implementaciones se organizan bajo `src/` en `job`, `status`, `filter`, `cancel`, `clean`, `config`, `events`, `health`, `help`, `process`, `recovery`, `scheduler`, `validator`, `version` y `network`. El IPC local se implementa en `process` y `scheduler`; no existe un directorio `src/IPC`.

`main.cpp` coordina el CLI. `include/nlohmann/json.hpp` es la dependencia JSON incluida. El `Makefile` descubre los `.cpp` y usa `-Iinclude`.

`config`, `data` y `network` junto al ejecutable de desarrollo son enlaces simbólicos. Configuración: `$XDG_CONFIG_HOME/hermes` si la variable es absoluta, o `$HOME/.config/hermes`. Datos: `directorio_datos` válido o `$HOME/.local/share/hermes/data`. Red: `$HOME/.local/share/hermes/network`, independiente de los datos. El binario sin argumentos adapta los enlaces en una copia de desarrollo; conserva y reporta conflictos con directorios reales.

El inventario completo se mantiene en [Estructura del proyecto](../technical-guide/2-Nucleo%20del%20proyecto/Estructura%20del%20proyecto.md).

## Justificación

| Justificación | La separación permite revisar contratos, efectos y dependencias por módulo. |
| --- | --- |
| Alternativas | Concentrar el código en main o declarar interfaces directamente entre archivos de implementación. |
| Consecuencias | Los módulos comparten el dominio y las rutas centralizadas sin compartir archivos de datos entre equipos. |
| Riesgos | Dependencias circulares o contratos duplicados pueden dificultar cambios y pruebas. |
| Evidencia técnica | [main.cpp](../../src/hermes/src/main.cpp), [data_paths.h](../../src/hermes/include/data_paths.h) y [Makefile](../../src/hermes/Makefile) implementan coordinación, rutas y construcción. |
