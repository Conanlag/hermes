#!/usr/bin/env bash
set -euo pipefail

REPO="$(cd "$(dirname "$0")/../.." && pwd)"
HERMES="$REPO/src/hermes/hermes"
RESULTS="$REPO/verif/results/results_TC-009.md"
mkdir -p "$REPO/verif/results"

{
    printf '\n## Ejecucion: %s\n\n' "$(date '+%Y-%m-%d %H:%M:%S %z')"
    printf '```text\n'
} >>"$RESULTS"
exec > >(tee -a "$RESULTS") 2>&1

cerrar_resultados() {
    local estado=$?
    trap - EXIT
    printf '\nCodigo de salida TC-009: %s\n```\n' "$estado"
    exit "$estado"
}
trap cerrar_resultados EXIT

if [[ ! -x "$HERMES" ]]; then
    echo "ENTORNO: no existe $HERMES; compile con make -C src/hermes hermes."
    exit 2
fi
if ! command -v python3 >/dev/null 2>&1; then
    echo "ENTORNO: se requiere Python 3."
    exit 2
fi

python3 - "$REPO" "$HERMES" <<'PY'
import fcntl
import json
import os
from pathlib import Path
import re
import signal
import socket
import subprocess
import sys
import tempfile
import time

repo, binary = map(Path, sys.argv[1:])
test_root = Path(tempfile.mkdtemp(prefix="hermes-TC-009-"))
home = test_root / "home"
xdg = test_root / "xdg"
home.mkdir()
xdg.mkdir()
env = dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(xdg))
config_dir = xdg / "hermes"
data_dir = home / ".local/share/hermes/data"
network_dir = home / ".local/share/hermes/network"
config_dir.mkdir()
network_dir.mkdir(parents=True)

def require(condition, message):
    if not condition:
        raise AssertionError(message)

def cli(args, expected=0, timeout=35):
    completed = subprocess.run(
        [str(binary), *map(str, args)],
        env=env,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        timeout=timeout,
    )
    print("$ hermes " + " ".join(map(str, args)), flush=True)
    if completed.stdout:
        print(completed.stdout.rstrip(), flush=True)
    require(completed.returncode == expected,
            f"codigo {completed.returncode}, esperado {expected}")
    return completed.stdout

def jobs():
    path = data_dir / "jobs.json"
    return json.loads(path.read_text(encoding="utf-8"))

def get_job(job_id):
    return next(row for row in jobs() if row.get("job_id") == job_id)

def job_in_state(job_id, state):
    try:
        row = get_job(job_id)
    except StopIteration:
        return None
    return row if row.get("status") == state else None

def wait_for(predicate, description, timeout=10):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        result = predicate()
        if result:
            return result
        time.sleep(0.05)
    raise AssertionError(f"tiempo agotado esperando {description}")

def ping(port):
    request = {
        "version": 1,
        "request_id": "tc009-ping",
        "operation": "ping",
        "params": {},
    }
    with socket.create_connection(("127.0.0.1", port), timeout=1) as client:
        client.settimeout(1)
        client.sendall((json.dumps(request) + "\n").encode())
        response = b""
        while b"\n" not in response:
            chunk = client.recv(4096)
            require(bool(chunk), "el servidor cerro sin responder al ping")
            response += chunk
    return json.loads(response.split(b"\n", 1)[0])

def port_is_closed(port):
    probe = socket.socket()
    try:
        probe.settimeout(0.2)
        return probe.connect_ex(("127.0.0.1", port)) != 0
    finally:
        probe.close()

def check_port_reusable(port):
    probe = socket.socket()
    try:
        probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        probe.bind(("127.0.0.1", port))
        probe.listen(1)
    finally:
        probe.close()

server = None
result = 1
try:
    with socket.socket() as reservation:
        reservation.bind(("127.0.0.1", 0))
        port = reservation.getsockname()[1]
    (config_dir / "config.json").write_text(json.dumps({
        "interfaz": "127.0.0.1",
        "puerto": port,
        "redes_permitidas": ["127.0.0.0/8"],
        "trabajos_maximos": 1,
        "max_cola": 4,
    }), encoding="utf-8")
    (network_dir / "network.json").write_text(json.dumps({
        "habilitada": True,
        "clientes": [{
            "id": "TC-009",
            "direcciones": ["127.0.0.1"],
            "operaciones": ["submit"],
            "programas": ["bash", "true"],
        }],
    }), encoding="utf-8")

    log = (test_root / "server.log").open("w+", encoding="utf-8")
    server = subprocess.Popen(
        [str(binary), "red", "start"],
        env=env,
        stdout=log,
        stderr=subprocess.STDOUT,
        text=True,
    )
    def server_ready():
        if server.poll() is not None:
            return False
        try:
            response = ping(port)
        except (ConnectionError, OSError, TimeoutError):
            return False
        return response.get("ok") is True

    wait_for(server_ready,
             "servidor Hermes Red disponible")
    print("PASS AC1: el servicio inicia y responde al ping con protocolo v1.")

    output = cli([
        "red", "job", "127.0.0.1",
        "--request-id", "tc009-running",
        "bash", "-c", "trap '' TERM; while :; do sleep 1; done",
    ])
    match = re.search(r"^job ID: ([0-9]+)\s*$", output, re.M)
    require(match is not None, "no se obtuvo el ID del Job activo")
    job_id = int(match.group(1))
    running = wait_for(
        lambda: job_in_state(job_id, "RUNNING"),
        f"Job {job_id} en RUNNING",
    )
    child_pid = running.get("pid", 0)
    require(isinstance(child_pid, int) and child_pid > 0,
            "el Job RUNNING no tiene PID verificable")
    before_count = len(jobs())
    print(f"PASS AC2: Job {job_id} activo con proceso hijo PID {child_pid}.")

    stopping = subprocess.Popen(
        [str(binary), "clean", "scheduler"],
        env=env,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )
    marker = data_dir / "scheduler.stopping"
    wait_for(marker.exists, "cierre de admisiones publicado")
    print("OK: scheduler.stopping publicado antes de terminar el scheduler.")

    rejected = cli(["job", "true"], expected=1)
    require("no se aceptan nuevos trabajos" in rejected.lower(),
            "el rechazo no explica que el scheduler está cerrándose")
    require(len(jobs()) == before_count,
            "se persistió un Job nuevo después de iniciar el cierre")
    print("PASS AC3: una solicitud concurrente al cierre se rechaza sin crear un Job.")

    stop_output, _ = stopping.communicate(timeout=25)
    print("$ hermes clean scheduler")
    if stop_output:
        print(stop_output.rstrip(), flush=True)
    require(stopping.returncode == 0,
            f"clean scheduler termino con {stopping.returncode}")
    interrupted = get_job(job_id)
    require(interrupted.get("status") == "INTERRUPTED" and
            interrupted.get("motivo") == "apagado" and
            interrupted.get("proceso_terminado") is True,
            f"el Job no se persistio como interrumpido: {interrupted}")
    try:
        os.kill(child_pid, 0)
    except ProcessLookupError:
        pass
    else:
        raise AssertionError(f"el proceso hijo {child_pid} sigue vivo")
    with (data_dir / "scheduler.lock").open("r+") as lock_file:
        fcntl.flock(lock_file, fcntl.LOCK_EX | fcntl.LOCK_NB)
        fcntl.flock(lock_file, fcntl.LOCK_UN)
    print("PASS AC4: el hijo terminó, el Job quedó INTERRUPTED y scheduler.lock se liberó.")

    output = cli(["job", "true"])
    match = re.search(r"^job ID: ([0-9]+)\s*$", output, re.M)
    require(match is not None, "no se acepto un Job tras reiniciar el scheduler")
    restarted_id = int(match.group(1))
    wait_for(lambda: job_in_state(restarted_id, "SUCCEEDED"),
             f"Job de reinicio {restarted_id} exitoso")
    require(not marker.exists(), "el marcador de cierre no se retiro al reiniciar")
    cli(["clean", "scheduler"])
    print("PASS AC5: se puede iniciar de nuevo y admitir trabajos tras el cierre.")

    server.send_signal(signal.SIGTERM)
    server_code = server.wait(timeout=5)
    log.flush()
    log.seek(0)
    server_log = log.read()
    log.close()
    require(server_code == 0, f"red start termino con codigo {server_code}")
    require("Hermes Red detenido" in server_log,
            "el servidor no informó el cierre ordenado")
    wait_for(lambda: port_is_closed(port), "cierre del socket de escucha")
    check_port_reusable(port)
    with (data_dir / "network-service.lock").open("r+") as service_lock:
        fcntl.lockf(service_lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        fcntl.lockf(service_lock, fcntl.LOCK_UN)
    print("PASS AC6: SIGTERM detuvo el listener, liberó el socket y el registro de servicio.")

    result = 0
    print("PASS: TC-009 (RF-15, RNF-25)")
finally:
    if server is not None and server.poll() is None:
        server.send_signal(signal.SIGTERM)
        try:
            server.wait(timeout=5)
        except subprocess.TimeoutExpired:
            server.kill()
            server.wait(timeout=5)
    if "stopping" in locals() and stopping.poll() is None:
        stopping.terminate()
        try:
            stopping.wait(timeout=5)
        except subprocess.TimeoutExpired:
            stopping.kill()
            stopping.wait(timeout=5)
    if data_dir.exists():
        final_cleanup = subprocess.run(
            [str(binary), "clean", "scheduler"],
            env=env,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=35,
        )
        if final_cleanup.returncode != 0:
            print("FAIL: no se pudo limpiar el scheduler de prueba.")
            print(final_cleanup.stdout.rstrip())
            result = 1
    import shutil
    shutil.rmtree(test_root)

sys.exit(result)
PY
