# Resultados de Ejecución: TC-015

* **Fecha:** 2026-11-30 23:50:38 -0600

* **Árbol:** `707690b` + ajuste local de aislamiento de `TC-015.sh`.
* **Entorno:** WSL2, UID 1000; copia temporal del repositorio, HOME y XDG de prueba separados.
* **Comando:** `bash verif/scripts/TC-015.sh` dentro de esa copia.
* **Código de salida:** 0.

```text
rm -f hermes
Paso 1 OK (compilación limpia)
Paso 2 OK (Ayuda, versión, subcomandos y 6 estados documentados en --help)
Paso 3 OK (Códigos 0 y 1 devueltos correctamente)
Paso 4 OK (Mensajes de error indican contexto, causa y acción sugerida con código 1)
Paso 5 OK (Flujo guiado completo: instalación en PATH, health, envío y consulta exitosos)
Paso 6 OK (README.md y Guía de Usuario verificados en /tmp/hermes-tc015-review-qbc57hag/docs/user-guide/user-guide.md)
[PASS] TC-015
```

## Ajuste de aislamiento y reejecución

Resultado final: **PASS**, código 0, pasos 1–6; salida completa en este documento. Se ejecutó en una copia temporal del árbol base con el ajuste local del script, conservando el código de aplicación. Una ejecución inicial falló en el paso 2 al conservar XDG_CONFIG_HOME entre la construcción y el cambio de HOME: cargaba una configuración ajena al contexto de prueba. Se corrigió el script existente para exportar XDG_CONFIG_HOME dentro del HOME temporal y compilar el objetivo `hermes`, sin la inicialización de `all`. Tras la corrección pasaron ayuda, errores, instalación/envío/consulta y revisión de guía. La ficha y la matriz apuntan al resultado final; no se añade ningún caso.
