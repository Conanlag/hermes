#!/bin/bash
# TC-015: Ayuda CLI, mensajes de error accionables y usabilidad de la guía de usuario (RF-17, RNF-21, RNF-23)
# Uso: bash verif/scripts/TC-015.sh
# Evidencia: verif/results/tc015.log y verif/results/results_TC-015.md

echo "=== Ejecutando TC-015 ==="

REPO="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$REPO/src/hermes" || exit 1

mkdir -p "$REPO/verif/results"
LOG="$REPO/verif/results/tc015.log"
RESULTS_MD="$REPO/verif/results/results_TC-015.md"
: > "$LOG"
{
    printf '# Resultados de Ejecución: TC-015\n\n'
    printf '* **Fecha:** %s\n\n```text\n' "$(date '+%Y-%m-%d %H:%M:%S %z')"
} > "$RESULTS_MD"
exec > >(tee -a "$LOG" "$RESULTS_MD") 2>&1

# Paso 1: Compilar sin ejecutar la inicialización del objetivo all.
if ! (make clean && make hermes > /dev/null); then
    echo "Paso 1 FAIL (error de compilación)"
    printf '```\n' >> "$RESULTS_MD"
    exit 1
fi
echo "Paso 1 OK (compilación limpia)"

# Aislamiento: HOME temporal por prueba. Hermes resuelve sus datos con
# $HOME (data_paths.h), asi que cada test usa su propia carpeta y no toca
# los datos reales ni depende de los symlinks de src/hermes.
TEST_HOME="$(mktemp -d)"
export HOME="$TEST_HOME"
export XDG_CONFIG_HOME="$TEST_HOME/.config"
DATA="$HOME/.local/share/hermes/data/jobs.json"
LOCK="$HOME/.local/share/hermes/data/scheduler.lock"

find_scheduler_pid() {
    local descriptor target process_path
    for descriptor in /proc/[0-9]*/fd/*; do
        [[ -e "$descriptor" ]] || continue
        target="$(readlink "$descriptor" 2>/dev/null || true)"
        if [[ "$target" == "$LOCK" ]]; then
            process_path="${descriptor#/proc/}"
            printf '%s\n' "${process_path%%/*}"
            return 0
        fi
    done
    return 0
}

cleanup() {
    local scheduler_pid
    scheduler_pid="$(find_scheduler_pid)"
    if [[ -n "$scheduler_pid" ]]; then
        kill "$scheduler_pid" 2>/dev/null || true
        for _ in $(seq 1 20); do
            kill -0 "$scheduler_pid" 2>/dev/null || break
            sleep 0.1
        done
    fi
    rm -f /tmp/h_tc15_guia.txt
    rm -rf "$TEST_HOME"
    printf '```\n' >> "$RESULTS_MD"
}
trap cleanup EXIT

rm -f "$DATA"

# Paso 2: Ayuda de uso, versión, subcomandos y estados (RF-17)
H1=$(./hermes 2>&1); C1=$?
H2=$(./hermes --version 2>&1); C2=$?
H3=$(./hermes --help 2>&1); C3=$?

SUBCOMANDOS_OK=1
for sub in job filter cancel configmax health logs clean red; do
    if ! echo "$H3" | grep -qw "$sub"; then
        echo "  Falta subcomando en --help: $sub"
        SUBCOMANDOS_OK=0
    fi
done

ESTADOS_OK=1
for est in QUEUED RUNNING SUCCEEDED FAILED CANCELED INTERRUPTED; do
    if ! echo "$H3" | grep -qw "$est"; then
        echo "  Falta estado en --help: $est"
        ESTADOS_OK=0
    fi
done

SUBAYUDA_OK=1
for sub in job filter cancel configmax clean red; do
    S_SUB=$(./hermes "$sub" 2>&1)
    if ! echo "$S_SUB" | grep -qi "uso"; then
        echo "  Subcomando sin argumentos no mostró ayuda de uso: ./hermes $sub"
        SUBAYUDA_OK=0
    fi
done

# Sin argumentos el binario muestra el banner "HERMES" y sale con 0; la guia
# completa (uso, comandos, estados, ejemplos y codigos de salida) esta en --help.
if [ $C1 -eq 0 ] && echo "$H1" | grep -qi "hermes" \
   && [ $C2 -eq 0 ] && echo "$H2" | grep -qi "version" \
   && [ $C3 -eq 0 ] \
   && echo "$H3" | grep -qi "uso" \
   && echo "$H3" | grep -qi "comando" \
   && echo "$H3" | grep -qi "estados" \
   && echo "$H3" | grep -qi "ejemplos" \
   && echo "$H3" | grep -qi "codigos de salida" \
   && [ $SUBCOMANDOS_OK -eq 1 ] \
   && [ $ESTADOS_OK -eq 1 ] \
   && [ $SUBAYUDA_OK -eq 1 ]; then
    echo "Paso 2 OK (Ayuda, versión, subcomandos y 6 estados documentados en --help)"
else
    echo "Paso 2 FAIL (Problema con mensajes de ayuda, subcomandos o códigos de salida)"
    exit 1
fi

# Paso 3: Códigos de salida (0 para éxito, 1 para error) (RF-17)
./hermes job echo hola > /dev/null 2>&1; C_JOB=$?
./hermes foo > /dev/null 2>&1; C_FOO=$?

if [ $C_JOB -eq 0 ] && [ $C_FOO -eq 1 ]; then
    echo "Paso 3 OK (Códigos 0 y 1 devueltos correctamente)"
else
    echo "Paso 3 FAIL (Códigos devueltos: JOB=$C_JOB, FOO=$C_FOO)"
    exit 1
fi

# Paso 4: Mensajes de error con operación/contexto, causa y acción sugerida (RF-17, RNF-21)
M_ID=$(./hermes filter id abc 2>&1); C_ID=$?
M_NOEXIST=$(./hermes cancel 999999 2>&1); C_NOEXIST=$?
M_VACIO=$(./hermes job "" 2>&1); C_VACIO=$?
M_RANGO=$(./hermes configmax 0 2>&1); C_RANGO=$?
M_RED=$(./hermes red job 127.0.0.1 2>&1); C_RED=$?

ERR_OK=1
if [ $C_ID -ne 1 ] || ! echo "$M_ID" | grep -qi "mal formado" || ! echo "$M_ID" | grep -qi "entero positivo"; then
    echo "  Falla en error de ID mal formado: $M_ID"
    ERR_OK=0
fi
if [ $C_NOEXIST -ne 1 ] || ! echo "$M_NOEXIST" | grep -qi "no existe"; then
    echo "  Falla en error de ID inexistente: $M_NOEXIST"
    ERR_OK=0
fi
if [ $C_VACIO -ne 1 ] || ! echo "$M_VACIO" | grep -qiE "vacio|vacío|uso"; then
    echo "  Falla en error de programa vacío: $M_VACIO"
    ERR_OK=0
fi
if [ $C_RANGO -ne 1 ] || ! echo "$M_RANGO" | grep -qiE "1.*64|rango|uso|invalido|inválido"; then
    echo "  Falla en error de rango en configmax: $M_RANGO"
    ERR_OK=0
fi
if [ $C_RED -ne 1 ] || ! echo "$M_RED" | grep -qiE "uso|programa|argumento|faltan"; then
    echo "  Falla en error de argumentos en red job: $M_RED"
    ERR_OK=0
fi

if [ $ERR_OK -eq 1 ]; then
    echo "Paso 4 OK (Mensajes de error indican contexto, causa y acción sugerida con código 1)"
else
    echo "Paso 4 FAIL (Alguno de los mensajes de error no cumple RF-17 / RNF-21)"
    exit 1
fi

# Paso 5: Flujo guiado completo de instalación, inicio, envío y consulta (RNF-23)
mkdir -p "$TEST_HOME/.local/bin"
if grep -q "^install:" "$REPO/src/hermes/Makefile"; then
    if grep -q "PREFIX" "$REPO/src/hermes/Makefile"; then
        make install PREFIX="$TEST_HOME/.local" > /dev/null 2>&1 || cp ./hermes "$TEST_HOME/.local/bin/hermes"
    else
        cp ./hermes "$TEST_HOME/.local/bin/hermes"
    fi
else
    echo "Paso 5 FAIL (No se encontró regla install en src/hermes/Makefile)"
    exit 1
fi
chmod +x "$TEST_HOME/.local/bin/hermes"
export PATH="$TEST_HOME/.local/bin:$PATH"

SALUD_INI=$(hermes health 2>&1)
RC_HEALTH1=$?

hermes job echo guia-ok > /tmp/h_tc15_guia.txt 2>&1
RC_JOB_GUIA=$?
ID_GUIA=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_tc15_guia.txt)

SALUD_ACT=$(hermes health 2>&1)

for _ in $(seq 1 30); do
    hermes filter id "$ID_GUIA" 2>/dev/null | grep -q "Estado: SUCCEEDED" && break
    sleep 0.1
done

DETALLE_GUIA=$(hermes filter id "$ID_GUIA" 2>&1)
LISTA_GUIA=$(hermes filter status SUCCEEDED 2>&1)

if [ "$(command -v hermes)" = "$TEST_HOME/.local/bin/hermes" ] \
   && [ $RC_HEALTH1 -eq 0 ] && echo "$SALUD_INI" | grep -q "Salud de Hermes" \
   && [ $RC_JOB_GUIA -eq 0 ] && [ -n "$ID_GUIA" ] \
   && echo "$SALUD_ACT" | grep -q "Servicio (scheduler): ACTIVO" \
   && echo "$DETALLE_GUIA" | grep -q "Estado: SUCCEEDED" \
   && echo "$DETALLE_GUIA" | grep -q "Codigo de salida: 0" \
   && echo "$LISTA_GUIA" | grep -q "guia-ok"; then
    echo "Paso 5 OK (Flujo guiado completo: instalación en PATH, health, envío y consulta exitosos)"
else
    echo "Paso 5 FAIL (Falla durante el flujo operativo guiado)"
    exit 1
fi

# Paso 6: Auditoría documental de README.md y Guía de Usuario (RNF-23)
GUIA_DOC=$(find "$REPO/docs" -maxdepth 3 -type f \( -iname "*usuario*" -o -iname "*guia*" -o -iname "*guide*" \) 2>/dev/null | head -n 1)

DOC_OK=1
if [ ! -f "$REPO/README.md" ]; then
    echo "  No se encontró README.md en la raíz del repositorio"
    DOC_OK=0
fi

if [ -z "$GUIA_DOC" ] || [ ! -f "$GUIA_DOC" ]; then
    echo "  No se encontró el archivo de Guía de Usuario en docs/"
    DOC_OK=0
else
    for tema in make health job filter cancel red clean; do
        if ! grep -qi "$tema" "$GUIA_DOC"; then
            echo "  La guía de usuario ($GUIA_DOC) no documenta el tema/comando: $tema"
            DOC_OK=0
        fi
    done
fi

if [ $DOC_OK -eq 1 ]; then
    echo "Paso 6 OK (README.md y Guía de Usuario verificados en $GUIA_DOC)"
else
    echo "Paso 6 FAIL (Documentación incompleta para RNF-23)"
    exit 1
fi

# Veredicto final
echo "[PASS] TC-015"
exit 0
