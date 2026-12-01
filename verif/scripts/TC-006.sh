#!/bin/bash
# TC-006: Captura separada de stdout/stderr, tiempos y código de salida (RF-11, RF-07)
# Uso: bash verif/scripts/TC-006.sh
# Evidencia: verif/results/tc006.log y verif/results/results_TC-006.md

echo "=== Ejecutando TC-006 ==="

REPO="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$REPO/src/hermes" || exit 1

mkdir -p "$REPO/verif/results"
LOG="$REPO/verif/results/tc006.log"
RESULTS_MD="$REPO/verif/results/results_TC-006.md"
: > "$LOG"
{
    printf '# Resultados de Ejecución: TC-006\n\n'
    printf '* **Fecha:** %s\n\n```text\n' "$(date '+%Y-%m-%d %H:%M:%S %z')"
} > "$RESULTS_MD"
exec > >(tee -a "$LOG" "$RESULTS_MD") 2>&1

# Aislamiento: HOME temporal por prueba. Hermes resuelve sus datos con
# $HOME (data_paths.h), asi que cada test usa su propia carpeta y no toca
# los datos reales ni depende del symlink src/hermes/data.
TEST_HOME="$(mktemp -d)"
export HOME="$TEST_HOME"
DATA="$HOME/.local/share/hermes/data/jobs.json"
EVENTS="$HOME/.local/share/hermes/data/events.jsonl"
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

validar_tiempos_cli() {
    local salida="$1"
    local t_rec t_ini t_fin
    t_rec=$(printf '\%s\n' "$salida" | sed -n 's/^Recepcion: //p')
    t_ini=$(printf '\%s\n' "$salida" | sed -n 's/^Inicio: //p')
    t_fin=$(printf '\%s\n' "$salida" | sed -n 's/^Terminacion: //p')

    [[ "$t_rec" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}:[0-9]{2}$ ]] || return 1
    [[ "$t_ini" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}:[0-9]{2}$ ]] || return 1
    [[ "$t_fin" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}:[0-9]{2}$ ]] || return 1

    [[ ! "$t_rec" > "$t_ini" && ! "$t_ini" > "$t_fin" ]] || return 1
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
    rm -f /tmp/h_o.txt /tmp/h_e.txt /tmp/h_m.txt
    rm -rf "$TEST_HOME"
    printf '```\n' >> "$RESULTS_MD"
}
trap cleanup EXIT

rm -f "$DATA"

# Paso 1: Compilación
if ! (make clean && make > /dev/null); then
    echo "Paso 1 FAIL (error de compilación)"
    exit 1
fi
echo "Paso 1 OK (compilación limpia)"

# Paso 2: Caso stdout puro
./hermes job echo hola > /tmp/h_o.txt
O=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_o.txt)
sleep 2

ST_O=$(./hermes filter id "$O" 2>&1)
if echo "$ST_O" | grep -q "Estado: SUCCEEDED" \
   && echo "$ST_O" | grep -q "Codigo de salida: 0" \
   && echo "$ST_O" | grep -q "hola" \
   && ! grep -qx "hola" /tmp/h_o.txt \
   && validar_tiempos_cli "$ST_O"; then
    echo "Paso 2 OK (echo hola -> SUCCEEDED, código 0, stdout aislado y tiempos registrados)"
else
    echo "Paso 2 FAIL (Salida: $ST_O)"
    exit 1
fi

# Paso 3: Caso stderr puro
./hermes job ls /ruta_inexistente_xyz > /tmp/h_e.txt
E=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_e.txt)
sleep 2

ST_E=$(./hermes filter id "$E" 2>&1)
if echo "$ST_E" | grep -q "Estado: FAILED" \
   && ! echo "$ST_E" | grep -q "Codigo de salida: 0" \
   && echo "$ST_E" | grep -q "Mensaje de error:" \
   && ! grep -qi "No such file\|No existe el archivo" /tmp/h_e.txt \
   && validar_tiempos_cli "$ST_E"; then
    echo "Paso 3 OK (ls inexistente -> FAILED, código != 0, diagnóstico, stderr aislado y tiempos)"
else
    echo "Paso 3 FAIL (Salida: $ST_E)"
    exit 1
fi

# Paso 4: Caso mixto (stdout, stderr y código personalizado)
./hermes job sh -c 'echo salida-ok; echo fallo-ok >&2; exit 3' > /tmp/h_m.txt
M=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_m.txt)
sleep 2

ST_M=$(./hermes filter id "$M" 2>&1)
if echo "$ST_M" | grep -q "Estado: FAILED" \
   && echo "$ST_M" | grep -q "Codigo de salida: 3" \
   && echo "$ST_M" | grep -q "salida-ok" \
   && echo "$ST_M" | grep -q "fallo-ok" \
   && echo "$ST_M" | grep -q "Mensaje de error:" \
   && ! grep -qE "salida-ok|fallo-ok" /tmp/h_m.txt \
   && validar_tiempos_cli "$ST_M"; then
    echo "Paso 4 OK (Comando mixto -> FAILED, código 3, flujos aislados y tiempos registrados)"
else
    echo "Paso 4 FAIL (Salida: $ST_M)"
    exit 1
fi

# Paso 5: Persistencia de códigos, tiempos y eventos en JSON
if grep -q '"codigo_salida": 0' "$DATA" \
   && grep -q '"codigo_salida": 3' "$DATA" \
   && perl -MJSON::PP -e '
        use strict;
        use warnings;
        my ($path, $id_o, $id_e, $id_m) = @ARGV;
        open my $fh, "<:raw", $path or die "No se pudo abrir $path: $!\n";
        local $/;
        my $jobs = decode_json(<$fh>);
        close $fh;
        die "jobs.json no es un arreglo\n" unless ref($jobs) eq "ARRAY";
        my %by_id = map { $_->{job_id} => $_ } @$jobs;

        for my $id ($id_o, $id_e, $id_m) {
            my $j = $by_id{$id} or die "Falta job_id $id en jobs.json\n";
            for my $campo (qw(tiempo_recepcion tiempo_inicio tiempo_terminacion)) {
                my $v = $j->{$campo} // "";
                die "Campo $campo vacio o invalido en job $id: $v\n"
                    unless $v =~ /^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$/;
            }
            die "Orden cronologico invalido en job $id\n"
                if ($j->{tiempo_recepcion} gt $j->{tiempo_inicio})
                || ($j->{tiempo_inicio} gt $j->{tiempo_terminacion});
        }

        die "codigo_salida incorrecto en O\n" unless $by_id{$id_o}{codigo_salida} == 0;
        die "codigo_salida incorrecto en E\n" unless $by_id{$id_e}{codigo_salida} != 0;
        die "codigo_salida incorrecto en M\n" unless $by_id{$id_m}{codigo_salida} == 3;
        die "mensaje_error vacio en E\n" unless length($by_id{$id_e}{mensaje_error} // "") > 0;
        die "mensaje_error vacio en M\n" unless length($by_id{$id_m}{mensaje_error} // "") > 0;
   ' "$DATA" "$O" "$E" "$M" \
   && [[ -f "$EVENTS" ]] \
   && grep -q "\"job_id\":\"$O\"" "$EVENTS" \
   && grep -q "\"job_id\":\"$E\"" "$EVENTS" \
   && grep -q "\"job_id\":\"$M\"" "$EVENTS"; then
    echo "Paso 5 OK (Códigos, diagnósticos, tiempos cronológicos y bitácora persistidos en JSON)"
else
    echo "Paso 5 FAIL (Falla en persistencia de códigos, tiempos o eventos en JSON)"
    exit 1
fi

# Veredicto final
echo "[PASS] TC-006"
exit 0