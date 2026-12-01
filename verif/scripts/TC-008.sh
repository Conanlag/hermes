#!/bin/bash
# TC-008: Aislamiento de fallos, solicitudes inválidas y desconexión de cliente (RNF-08, RNF-09)
# Uso: bash verif/scripts/TC-008.sh
# Evidencia: verif/results/tc008.log y verif/results/results_TC-008.md

echo "=== Ejecutando TC-008 ==="

REPO="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$REPO/src/hermes" || exit 1

mkdir -p "$REPO/verif/results"
LOG="$REPO/verif/results/tc008.log"
RESULTS_MD="$REPO/verif/results/results_TC-008.md"
: > "$LOG"
{
    printf '# Resultados de Ejecución: TC-008\n\n'
    printf '* **Fecha:** %s\n\n```text\n' "$(date '+%Y-%m-%d %H:%M:%S %z')"
} > "$RESULTS_MD"
exec > >(tee -a "$LOG" "$RESULTS_MD") 2>&1

# Paso 1: Compilación limpia antes de aislar HOME para conservar enlaces de desarrollo
if ! (make clean && make > /dev/null); then
    echo "Paso 1 FAIL (error de compilación)"
    printf '```\n' >> "$RESULTS_MD"
    exit 1
fi
echo "Paso 1 OK (compilación limpia)"

# Aislamiento: HOME temporal por prueba
TEST_HOME="$(mktemp -d)"
export HOME="$TEST_HOME"
DATA="$HOME/.local/share/hermes/data/jobs.json"
LOCK="$HOME/.local/share/hermes/data/scheduler.lock"
RED_PID=""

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
    if [[ -n "$RED_PID" ]] && kill -0 "$RED_PID" 2>/dev/null; then
        kill -INT "$RED_PID" 2>/dev/null || true
        for _ in $(seq 1 20); do
            kill -0 "$RED_PID" 2>/dev/null || break
            sleep 0.1
        done
        kill -9 "$RED_PID" 2>/dev/null || true
    fi
    scheduler_pid="$(find_scheduler_pid)"
    if [[ -n "$scheduler_pid" ]]; then
        kill "$scheduler_pid" 2>/dev/null || true
        for _ in $(seq 1 20); do
            kill -0 "$scheduler_pid" 2>/dev/null || break
            sleep 0.1
        done
    fi
    rm -f /tmp/h_t1.txt /tmp/h_t2.txt /tmp/h_f.txt /tmp/h_x.txt /tmp/h_s.txt 
    rm -f /tmp/h_tc.txt /tmp/h_cf1.txt /tmp/h_cf2.txt /tmp/h_cf3.txt /tmp/h_cf4.txt /tmp/h_red.txt /tmp/h_red_ok.txt
    rm -rf "$TEST_HOME"
    printf '```\n' >> "$RESULTS_MD"
}
trap cleanup EXIT

rm -f "$DATA"

# Precondición: Crear el trabajo testigo que debe sobrevivir a toda la prueba
./hermes job echo testigo-principal > /tmp/h_t1.txt
T1=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_t1.txt)

# Paso 2: Comandos inválidos locales
S1=$(./hermes foo 2>&1); C1=$?
S2=$(./hermes filter id abc 2>&1); C2=$?
S3=$(./hermes job "" 2>&1); C3=$?
S4=$(./hermes cancel 999999 2>&1); C4=$?

if [ "$C1" -eq 1 ] && [ "$C2" -eq 1 ] && [ "$C3" -eq 1 ] && [ "$C4" -eq 1 ]; then
    echo "Paso 2 OK (4 solicitudes inválidas locales rechazadas limpiamente con código 1)"
else
    echo "Paso 2 FAIL (Códigos de salida no coinciden con 1: $C1, $C2, $C3, $C4)"
    exit 1
fi

# Paso 3: Confirmar operatividad tras los fallos
./hermes job echo testigo-post > /tmp/h_t2.txt
T2=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_t2.txt)
if [ -n "$T2" ]; then
    echo "Paso 3 OK (Servicio vivo tras rechazos, job $T2 creado con éxito)"
else
    echo "Paso 3 FAIL (El servicio colapsó y no pudo crear más trabajos)"
    exit 1
fi

# Paso 4: Fallo normal aislado (Comando false)
./hermes job false > /tmp/h_f.txt
F=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_f.txt)
sleep 2

ST_F=$(./hermes filter id "$F")
if echo "$ST_F" | grep -q "Estado: FAILED"; then
    echo "Paso 4 OK (Trabajo 'false' se aisló y terminó en FAILED)"
else
    echo "Paso 4 FAIL (No se registró el FAILED)"
    exit 1
fi

# Paso 5: Programa inexistente
./hermes job programa_que_no_existe_xyz > /tmp/h_x.txt
X=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_x.txt)
sleep 2

ST_X=$(./hermes filter id "$X")
if echo "$ST_X" | grep -q "Estado: FAILED"; then
    echo "Paso 5 OK (Programa inválido se aisló y terminó en FAILED)"
else
    echo "Paso 5 FAIL (No se registró el FAILED del programa inexistente)"
    exit 1
fi

# Paso 6: Señal aislada y validación del testigo principal
./hermes job sleep 30 > /tmp/h_s.txt
S=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_s.txt)
./hermes cancel "$S" > /dev/null
sleep 2

ST_S=$(./hermes filter id "$S")
ST_T1=$(./hermes filter id "$T1")

if echo "$ST_S" | grep -q "Estado: CANCELED" && echo "$ST_T1" | grep -q "Estado: SUCCEEDED"; then
    echo "Paso 6 OK (Señal aislada en CANCELED. Testigo principal quedó intacto)"
else
    echo "Paso 6 FAIL (Fallo en aislamiento de cancelación o testigo principal fue afectado)"
    exit 1
fi

# Paso 7: Aislamiento de fallos concurrentes (RNF-09)
./hermes job sh -c 'sleep 2; echo testigo-concurrente' > /tmp/h_tc.txt
TC=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_tc.txt)

./hermes job false > /tmp/h_cf1.txt
CF1=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_cf1.txt)

./hermes job programa_que_no_existe_xyz > /tmp/h_cf2.txt
CF2=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_cf2.txt)

./hermes job sh -c 'kill -9 $$' > /tmp/h_cf3.txt
CF3=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_cf3.txt)

./hermes job sleep 30 > /tmp/h_cf4.txt
CF4=$(grep -oP 'job ID: \K[0-9]+' /tmp/h_cf4.txt)
./hermes cancel "$CF4" > /dev/null

sleep 3

ST_TC=$(./hermes filter id "$TC")
ST_CF1=$(./hermes filter id "$CF1")
ST_CF2=$(./hermes filter id "$CF2")
ST_CF3=$(./hermes filter id "$CF3")
ST_CF4=$(./hermes filter id "$CF4")

if echo "$ST_TC" | grep -q "Estado: SUCCEEDED" \
   && echo "$ST_TC" | grep -q "Codigo de salida: 0" \
   && echo "$ST_CF1" | grep -q "Estado: FAILED" \
   && echo "$ST_CF2" | grep -q "Estado: FAILED" \
   && echo "$ST_CF3" | grep -q "Estado: FAILED" \
   && echo "$ST_CF4" | grep -q "Estado: CANCELED"; then
    echo "Paso 7 OK (RNF-09: fallos concurrentes por error, exec, SIGKILL y cancelación no afectaron al testigo)"
else
    echo "Paso 7 FAIL (RNF-09: inconsistencia en aislamiento concurrente)"
    exit 1
fi

# Paso 8: Desconexión abrupta de cliente y tramas inválidas en red loopback (RNF-08)
mkdir -p "$HOME/.local/share/hermes/network"
cp "$REPO/src/hermes/examples/network/network.json" "$HOME/.local/share/hermes/network/network.json"

PUERTO_LIBRE=$(perl -MIO::Socket::INET -e '
    my $s = IO::Socket::INET->new(LocalAddr => "127.0.0.1", LocalPort => 0, Proto => "tcp", Listen => 1) or die $!;
    print $s->sockport();
    close $s;
')

perl -MJSON::PP -e '
    use strict;
    use warnings;
    my ($cfg_path, $net_path, $port) = @ARGV;

    sub actualizar_puerto {
        my ($node, $p) = @_;
        return unless ref($node) eq "HASH";
        for my $k (keys %$node) {
            if ($k eq "puerto") {
                $node->{$k} = int($p);
            } elsif (ref($node->{$k}) eq "HASH") {
                actualizar_puerto($node->{$k}, $p);
            }
        }
    }

    open my $fc, "<:raw", $cfg_path or die $!;
    local $/;
    my $cfg = decode_json(<$fc>);
    close $fc;
    $cfg->{interfaz} = "127.0.0.1";
    $cfg->{puerto} = int($port);
    $cfg->{redes_permitidas} = ["127.0.0.1/32"];
    open my $fco, ">:raw", $cfg_path or die $!;
    print {$fco} JSON::PP->new->utf8->pretty->encode($cfg);
    close $fco;

    open my $fn, "<:raw", $net_path or die $!;
    my $net = decode_json(<$fn>);
    close $fn;
    actualizar_puerto($net, $port);
    open my $fno, ">:raw", $net_path or die $!;
    print {$fno} JSON::PP->new->utf8->pretty->encode($net);
    close $fno;
' "$HOME/.config/hermes/config.json" "$HOME/.local/share/hermes/network/network.json" "$PUERTO_LIBRE"

./hermes red start > /tmp/h_red.txt 2>&1 &
RED_PID=$!

SERVIDOR_LISTO=0
for _ in $(seq 1 30); do
    if ./hermes health 2>/dev/null | grep -q "Servicio (Hermes Red): ACTIVO"; then
        SERVIDOR_LISTO=1
        break
    fi
    sleep 0.1
done

if [ $SERVIDOR_LISTO -ne 1 ]; then
    echo "Paso 8 FAIL (No se pudo levantar Hermes Red en 127.0.0.1:$PUERTO_LIBRE)"
    cat /tmp/h_red.txt
    exit 1
fi

# 8a. Desconexión abrupta a mitad de trama JSON (EOF sin salto de línea) y trama mal formada
perl -MIO::Socket::INET -e '
    use strict;
    use warnings;
    my ($port) = @ARGV;

    my $s1 = IO::Socket::INET->new(PeerAddr => "127.0.0.1", PeerPort => $port, Proto => "tcp", Timeout => 3)
        or die "No conecto s1: $!";
    print {$s1} "{\"version\":1,\"operacion\":\"filter\"";
    close $s1;

    my $s2 = IO::Socket::INET->new(PeerAddr => "127.0.0.1", PeerPort => $port, Proto => "tcp", Timeout => 3)
        or die "No conecto s2: $!";
    print {$s2} "{trama_invalida_sin_comillas\n";
    my $resp = <$s2>;
    close $s2;
' "$PUERTO_LIBRE"

# 8b. Petición remota no autorizada rechazada limpiamente
./hermes red job 127.0.0.1 programa_no_autorizado_xyz > /dev/null 2>&1
RC_UNAUTH=$?

# 8c. Verificar que servidor de red y scheduler siguen activos y responden peticiones válidas
./hermes red job 127.0.0.1 echo testigo-red > /tmp/h_red_ok.txt 2>&1
RC_RED_JOB=$?
sleep 1
SALUD_POST=$(./hermes health 2>&1)
RED_FILTER_OUT=$(./hermes red filter 127.0.0.1 status SUCCEEDED 2>&1)
RC_RED_OK=$?

if kill -0 "$RED_PID" 2>/dev/null \
   && [ $RC_UNAUTH -ne 0 ] \
   && [ $RC_RED_JOB -eq 0 ] \
   && [ $RC_RED_OK -eq 0 ] \
   && echo "$SALUD_POST" | grep -q "Servicio (scheduler): ACTIVO" \
   && echo "$SALUD_POST" | grep -q "Servicio (Hermes Red): ACTIVO" \
   && echo "$RED_FILTER_OUT" | grep -q "testigo-red"; then
    echo "Paso 8 OK (RNF-08: desconexiones abruptas y tramas inválidas en red no detuvieron el servicio)"
else
    echo "Paso 8 FAIL (RC_UNAUTH=$RC_UNAUTH, RC_RED_JOB=$RC_RED_JOB, RC_RED_OK=$RC_RED_OK)"
    echo "--- SALIDA RED JOB ---"
    cat /tmp/h_red_ok.txt
    echo "--- SALIDA RED FILTER ---"
    echo "$RED_FILTER_OUT"
    exit 1
fi

# Veredicto final
echo "[PASS] TC-008"
exit 0