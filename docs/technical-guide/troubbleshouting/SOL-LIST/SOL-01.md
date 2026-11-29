# SOL-01: Resolución de ERR-01 — Rutas independientes del directorio de trabajo

## Problema identificado

La versión inicial buscaba `data/jobs.json` según el directorio actual de la terminal; ejecutar job o cancel desde otra ruta podía fallar al guardar. [ERR-01](../ERR-LIST/ERR-01.md) conserva la reproducción histórica.

## Implementación vigente

[data_paths.h](../../../../src/hermes/include/data_paths.h) centraliza las rutas:

| Función/ruta | Resolución |
| --- | --- |
| `rutaConfiguracion()` | `$XDG_CONFIG_HOME/hermes` cuando es absoluto, o `$HOME/.config/hermes`. Allí están config.json y config.lock. |
| `rutaDatos()` | `directorio_datos` válido de config.json o `$HOME/.local/share/hermes/data`. Allí están Jobs, eventos y locks de datos/servicios. |
| `directorioRed()` | `$HOME/.local/share/hermes/network`, independiente del directorio de datos. |

Los módulos usan estas funciones; configuración ya no se obtiene con `rutaDatos("config.json")`. El programa puede operar desde otro CWD manteniendo el mismo contexto de usuario/configuración.

## Enlaces de desarrollo

En una copia con Makefile, include y src junto al ejecutable, invocarlo sin argumentos actualiza los enlaces `config`, `data` y `network` al contexto efectivo. Git guarda sus destinos literales, por lo que cada instalación puede necesitar adaptarlos. Si una de esas rutas es un archivo/directorio real, se conserva y se informa el conflicto; la inicialización no lo sustituye silenciosamente.

Desde la raíz del repositorio:

```bash
make -C src/hermes hermes
./src/hermes/hermes
readlink src/hermes/config
readlink src/hermes/data
readlink src/hermes/network
```

La invocación sin argumentos inicializa archivos del usuario y adapta enlaces. Para pruebas usar un contexto propio y revisar sus efectos; no hace falta configurar un mount bind ni migrar manualmente un directorio que ya es enlace.

## Verificación

Usar el binario por ruta absoluta desde dos directorios, con el mismo HOME/XDG y directorio de datos. Crear, consultar y cancelar un trabajo propio y comprobar que opera sobre el mismo jobs.json. TC-013 verifica rutas/configuración y TC-014 construcción/instalación de usuario. No se añade una ejecución nueva al actualizar este documento.

La configuración de workers y cola se guarda con configmax; el pool cambia al iniciar el scheduler. `clean scheduler` interrumpe explícitamente Jobs en ejecución y conserva pendientes; no borrar locks para aplicar configuración.
