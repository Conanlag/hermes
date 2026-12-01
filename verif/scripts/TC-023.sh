#!/usr/bin/env bash
set -euo pipefail

REPO="$(cd "$(dirname "$0")/../.." && pwd)"
HERMES="$REPO/src/hermes/hermes"
TEST_HOME="$(mktemp -d)"
DATA="$TEST_HOME/.local/share/hermes/data/jobs.json"
EVENTS="$TEST_HOME/.local/share/hermes/data/events.jsonl"
OUTPUT_DIR="$TEST_HOME/output"
RESULTS_FILE="$REPO/verif/results/results_TC-023.md"
mkdir -p "$OUTPUT_DIR" "$TEST_HOME/.local/share/hermes/data"
mkdir -p "$REPO/verif/results"
export XDG_CONFIG_HOME="$TEST_HOME/.config"
mkdir -p "$XDG_CONFIG_HOME/hermes"
SERVER_PID=""

{
    printf '\n## Ejecucion: %s\n\n' "$(date '+%Y-%m-%d %H:%M:%S %z')"
    printf '```text\n'
} >>"$RESULTS_FILE"
exec > >(tee -a "$RESULTS_FILE") 2>&1

cleanup() {
    local estado=$?
    trap - EXIT
    local id
    if [[ -n "$SERVER_PID" ]] && kill -0 "$SERVER_PID" 2>/dev/null; then
        kill -TERM "$SERVER_PID" 2>/dev/null || true
        wait "$SERVER_PID" 2>/dev/null || true
    fi
    if [[ -f "$DATA" ]]; then
        while IFS= read -r id; do
            [[ -n "$id" ]] && HOME="$TEST_HOME" "$HERMES" cancel "$id" >/dev/null 2>&1 || true
        done < <(perl -MJSON::PP -e '
            use strict;
            use warnings;
            local $/;
            my $jobs = decode_json(<>);
            print "$_->{job_id}\n"
                for grep {
                    ($_->{status} // "") eq "QUEUED" ||
                    ($_->{status} // "") eq "RUNNING"
                } @$jobs;
        ' "$DATA" 2>/dev/null || true)
    fi
    HOME="$TEST_HOME" "$HERMES" clean scheduler >/dev/null 2>&1 || true
    rm -rf "$TEST_HOME"
    printf '\nCodigo de salida TC-023: %s\n```\n' "$estado"
    exit "$estado"
}
trap cleanup EXIT

if [[ ! -x "$HERMES" ]]; then
    echo "FAIL: no existe el ejecutable $HERMES. Compila Hermes antes de ejecutar la prueba."
    exit 1
fi

export HOME="$TEST_HOME"
printf '{\n  "trabajos_maximos": 2,\n  "max_cola": 0\n}\n' >"$XDG_CONFIG_HOME/hermes/config.json"

SEED_OUTPUT="$("$HERMES" job --request-id rf25-seed sleep 30 2>&1)"
SEED_ID="$(printf '%s\n' "$SEED_OUTPUT" | sed -n 's/^job ID: *//p' | head -n 1)"
if [[ -z "$SEED_ID" ]]; then
    echo "FAIL: no se pudo crear el Job semilla."
    echo "$SEED_OUTPUT"
    exit 1
fi

declare -a PROCESS_IDS=()
for index in $(seq 1 8); do
    (
        if timeout 5 "$HERMES" job sleep 30 \
            >"$OUTPUT_DIR/request-$index.txt" 2>&1; then
            result=0
        else
            result=$?
        fi
        printf '%s\n' "$result" >"$OUTPUT_DIR/request-$index.exit"
    ) &
    PROCESS_IDS+=("$!")
done

for pid in "${PROCESS_IDS[@]}"; do
    wait "$pid" || true
done

ACCEPTED=0
REJECTED=0
for index in $(seq 1 8); do
    OUTPUT="$(cat "$OUTPUT_DIR/request-$index.txt")"
    EXIT_CODE="$(cat "$OUTPUT_DIR/request-$index.exit")"
    if grep -q '^job ID:' <<<"$OUTPUT"; then
        if [[ "$EXIT_CODE" -ne 0 ]]; then
            echo "FAIL: una solicitud aceptada terminó con código $EXIT_CODE."
            exit 1
        fi
        ACCEPTED=$((ACCEPTED + 1))
    elif grep -q 'La cola está llena' <<<"$OUTPUT"; then
        if [[ "$EXIT_CODE" -eq 0 ]]; then
            echo "FAIL: una solicitud rechazada terminó con código cero."
            exit 1
        fi
        REJECTED=$((REJECTED + 1))
    else
        echo "FAIL: respuesta inesperada en solicitud $index:"
        echo "$OUTPUT"
        exit 1
    fi
done

if [[ "$ACCEPTED" -ne 1 || "$REJECTED" -ne 7 ]]; then
    echo "FAIL: con un espacio restante se esperaba 1 aceptación y 7 rechazos; se observaron $ACCEPTED y $REJECTED."
    exit 1
fi

read_counts() {
    perl -MJSON::PP -e '
        use strict;
        use warnings;
        my $path = shift;
        open my $file, "<", $path or die "No se pudo abrir $path: $!";
        local $/;
        my $jobs = decode_json(<$file>);
        ref($jobs) eq "ARRAY" or die "jobs.json no es un arreglo\n";
        my $active = grep {
            ($_->{status} // "") eq "QUEUED" ||
            ($_->{status} // "") eq "RUNNING"
        } @$jobs;
        print scalar(@$jobs), " ", $active;
    ' "$DATA"
}

read -r TOTAL ACTIVE <<<"$(read_counts)"
if [[ "$TOTAL" -ne 2 || "$ACTIVE" -ne 2 ]]; then
    echo "FAIL: los rechazos no deben crear Jobs; se encontraron $TOTAL registros y $ACTIVE activos."
    exit 1
fi

perl -MJSON::PP -e '
    use strict;
    use warnings;
    my $path = shift;
    open my $file, "<", $path or die "No se pudo abrir $path: $!\n";
    my @events = map { decode_json($_) } <$file>;
    my @rejections = grep {
        ($_->{message} // "") eq "Solicitud rechazada: cola llena"
    } @events;
    @rejections == 7
        or die "Se esperaban 7 eventos de rechazo; se encontraron " . scalar(@rejections) . "\n";
    for my $event (@rejections) {
        ($event->{level} // "") eq "WARN"
            or die "El rechazo debe registrarse con nivel WARN\n";
        !defined($event->{job_id})
            or die "El rechazo previo a la creación debe tener job_id null\n";
        my $context = $event->{context};
        ref($context) eq "HASH"
            or die "El evento de rechazo debe incluir contexto\n";
        ($context->{motivo_del_rechazo} // "") eq "capacidad_de_trabajos_alcanzada"
            or die "El evento no identifica el límite excedido\n";
        ($context->{trabajos_activos} // 0) == 2 &&
            ($context->{capacidad} // 0) == 2
            or die "El evento no registra trabajos activos y capacidad\n";
    }
' "$EVENTS"

RETRY_OUTPUT="$("$HERMES" job --request-id rf25-seed sleep 30 2>&1)"
RETRY_ID="$(printf '%s\n' "$RETRY_OUTPUT" | sed -n 's/^job ID: *//p' | head -n 1)"
read -r TOTAL ACTIVE <<<"$(read_counts)"
if [[ "$RETRY_ID" != "$SEED_ID" || "$TOTAL" -ne 2 || "$ACTIVE" -ne 2 ]]; then
    echo "FAIL: el reintento idempotente debe reutilizar el Job existente aunque la cola esté llena."
    echo "$RETRY_OUTPUT"
    exit 1
fi

"$HERMES" cancel "$SEED_ID" >/dev/null
for _ in $(seq 1 50); do
    STATUS="$("$HERMES" filter id "$SEED_ID" 2>/dev/null | sed -n 's/^Estado: *//p')"
    [[ "$STATUS" == "CANCELED" ]] && break
    sleep 0.1
done

if [[ "$STATUS" != "CANCELED" ]]; then
    echo "FAIL: el Job semilla no liberó capacidad al cancelarse."
    exit 1
fi

RELEASED_OUTPUT="$("$HERMES" job true 2>&1)"
RELEASED_ID="$(printf '%s\n' "$RELEASED_OUTPUT" | sed -n 's/^job ID: *//p' | head -n 1)"
if [[ -z "$RELEASED_ID" ]]; then
    echo "FAIL: la capacidad no se liberó después de finalizar un Job."
    echo "$RELEASED_OUTPUT"
    exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
    echo "FAIL: se requiere Python 3 para validar los sobres JSON del protocolo."
    exit 1
fi

PUERTO="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()')"
printf '{\n  "interfaz": "127.0.0.1",\n  "puerto": %s,\n  "redes_permitidas": ["127.0.0.0/8"],\n  "trabajos_maximos": 2,\n  "max_cola": 0\n}\n' "$PUERTO" >"$XDG_CONFIG_HOME/hermes/config.json"
mkdir -p "$TEST_HOME/.local/share/hermes/network"
cat >"$TEST_HOME/.local/share/hermes/network/network.json" <<'JSON'
{
  "habilitada": true,
  "clientes": [
    {
      "id": "TC-023",
      "direcciones": ["127.0.0.1"],
      "operaciones": ["submit"],
      "programas": ["true"]
    }
  ]
}
JSON

"$HERMES" red start >"$OUTPUT_DIR/server.log" 2>&1 &
SERVER_PID=$!
for _ in $(seq 1 100); do
    if python3 -c 'import socket,sys; s=socket.socket(); s.settimeout(.1); r=s.connect_ex(("127.0.0.1",int(sys.argv[1]))); s.close(); sys.exit(0 if r == 0 else 1)' "$PUERTO"; then
        break
    fi
    if ! kill -0 "$SERVER_PID" 2>/dev/null; then
        echo "FAIL: Hermes Red terminó durante el arranque."
        cat "$OUTPUT_DIR/server.log"
        exit 1
    fi
    sleep 0.1
done
if ! python3 -c 'import socket,sys; s=socket.socket(); s.settimeout(.5); r=s.connect_ex(("127.0.0.1",int(sys.argv[1]))); s.close(); sys.exit(0 if r == 0 else 1)' "$PUERTO"; then
    echo "FAIL: Hermes Red no abrió el puerto $PUERTO."
    cat "$OUTPUT_DIR/server.log"
    exit 1
fi

python3 - "$PUERTO" <<'PY'
import json
import socket
import sys

port = int(sys.argv[1])

def request(payload):
    with socket.create_connection(("127.0.0.1", port), timeout=3) as sock:
        sock.settimeout(3)
        sock.sendall((json.dumps(payload, separators=(",", ":")) + "\n").encode())
        data = bytearray()
        while b"\n" not in data:
            chunk = sock.recv(4096)
            if not chunk:
                raise AssertionError("El servidor cerró sin responder")
            data.extend(chunk)
    return json.loads(bytes(data).split(b"\n", 1)[0])

def envelope(version_marker):
    payload = {
        "request_id": "tc023-version",
        "operation": "ping",
        "params": {}
    }
    if version_marker is not ...:
        payload["version"] = version_marker
    return payload

valid = request(envelope(1))
assert valid.get("version") == 1 and valid.get("request_id") == "tc023-version"
assert valid.get("ok") is True and valid.get("result", {}).get("message") == "pong", valid
print("OK: version 1 compatible, respuesta pong en sobre versionado")

for version in (0, 2):
    rejected = request(envelope(version))
    assert rejected.get("version") == 1 and rejected.get("request_id") == "tc023-version"
    assert rejected.get("ok") is False and rejected.get("error") == "UNSUPPORTED_VERSION", rejected
    print(f"OK: version {version} rechazada como UNSUPPORTED_VERSION")

for label, payload in (
    ("ausente", envelope(...)),
    ("texto", envelope("1")),
    ("decimal", envelope(1.5)),
    ("booleano", envelope(True)),
):
    rejected = request(payload)
    assert rejected.get("version") == 1 and rejected.get("request_id") == "tc023-version"
    assert rejected.get("ok") is False and rejected.get("error") == "INVALID_VERSION", rejected
    print(f"OK: version {label} rechazada como INVALID_VERSION")

again = request(envelope(1))
assert again.get("ok") is True and again.get("result", {}).get("message") == "pong", again
print("OK: el servidor sigue atendiendo tras rechazos de compatibilidad")
PY

if ! kill -0 "$SERVER_PID" 2>/dev/null; then
    echo "FAIL: el servidor terminó durante la validación de versiones."
    cat "$OUTPUT_DIR/server.log"
    exit 1
fi
kill -TERM "$SERVER_PID"
if ! wait "$SERVER_PID"; then
    SERVER_PID=""
    echo "FAIL: Hermes Red no terminó limpiamente."
    cat "$OUTPUT_DIR/server.log"
    exit 1
fi
SERVER_PID=""

echo "PASS: TC-023 cubrió rechazo concurrente por capacidad y compatibilidad estricta con el protocolo v1."
