# ERR-01 Hermes job solo se puede ejecutar y cancelar en la ruta relativa del proyecto:

## Contexto:
Al estar en la ruta `hermes/src/hermes` podemos ejecutar compilar el proyecto. mediante el comando `make install` podemos ejecutar en cualquier parte del sistema el comando hermes por ejemplo `hermes --version,` `hermes filter` sin embargo, si ejecutamos `hermes job` o `hermes cancel`
fuera de `hermes/src/hermes` tendremos problemas en ejecutar el proceso pedido..

## Reproduccion:
1. Estar en  `hermes/src/hermes`
2. Ejecutar:
``
cd
``
3. Ejecutar `hermes job sleep 30`

4. Se muestra el error:
```
terminate called after throwing an instance of 'std::runtime_error'
  what():  No se pudo guardar jobs.json
Aborted (core dumped)
```
## Posibles soluciones:
1. Dejar de guardar jobs.json dentro del proyecto y que lo guarde en el directorio de datos del usuario.
El programa detecta automaticamente `$HOME`:
```
$HOME/.local/share/hermes/data/jobs.json
```
sin embargo esta solucion mientras estamos en la etapa de desarrollo dificultara la visualizacion de los procesos.

2. Misma solucion pero haciendo un mount bind en las carpetas para visualizar los datos.
```
sudo mount --bind /home/leo/proyecto/hermes/hermes-bin /home/leo/.local/bin
```
ayudara a ver los datos de jobs.json pero esto no puede ser posible para el usuario final. Solo para desarrolladores.

## Estado actual

El programa resuelve datos con `directorio_datos` válido o `$HOME/.local/share/hermes/data`; `src/hermes/data` es un enlace de desarrollo. Configuración está en `$XDG_CONFIG_HOME/hermes` si es absoluto o `$HOME/.config/hermes`; red en `$HOME/.local/share/hermes/network`. Estas rutas son independientes del CWD. Ver [SOL-01](../SOL-LIST/SOL-01.md) y [Estructura del proyecto](../../2-Nucleo%20del%20proyecto/Estructura%20del%20proyecto.md#enlaces-simbólicos-y-rutas-del-usuario).
