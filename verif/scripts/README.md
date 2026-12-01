Las pruebas deben ejecutarse en un entorno Linux nativo o WSL. Si el repositorio fue clonado desde herramientas de Windows y los scripts arrojan errores de formato (\r: command not found), ejecute dos2unix verif/scripts/*.sh antes de probar.

`TC-009.sh` valida cierre controlado, rechazo de nuevas admisiones, terminación de procesos y liberación de recursos. `TC-023.sh` conserva la cobertura de admisión concurrente y añade compatibilidad estricta con protocolo v1.

`TC-024.sh` verifica RNF-33 con servidor TCP y scheduler propios, HOME/XDG temporales y puerto libre en loopback. Requiere el binario compilado, Python 3, `ss`, `mktemp` y `tee`, y debe ejecutarse como usuario sin privilegios:

```bash
make -C src/hermes hermes
bash verif/scripts/TC-024.sh      # 100 Jobs por vía + 2 de calentamiento
bash verif/scripts/TC-024.sh 500  # 500 Jobs por vía + 2 de calentamiento
```

Se mantienen los mismos servicios entre las dos rondas. El reposo exige cinco muestras consecutivas con FDs/sockets de base, sin hijos de trabajos y RSS hasta **8192 KiB** sobre la base de cada proceso, dentro de 15 s; también se comprueban temporales y cierre. Ante un fallo se imprimen las últimas 20 muestras y los destinos de los descriptores. Los códigos son 0 (PASS), 1 (comprobación o limpieza fallida) y 2 (entorno incompatible); la evidencia acumulativa está en [results_TC-024.md](../results/results_TC-024.md). No se debe editar el script mientras se ejecuta.
