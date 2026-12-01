#!/usr/bin/env bash
# RF-28, RF-22 - Estado coherente y desenlace documentado ante desconexion.
# TC-019: desconexion durante una solicitud; tres desenlaces, servicio vivo.
# Modo: local autocontenido y remoto contra un servidor que el script no inicia.
set -euo pipefail
umask 077
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
EVIDENCIA="$REPO/verif/results/results_TC-019.md"
for herramienta in python3 ss mktemp tee; do
    command -v "$herramienta" >/dev/null || { echo "ENTORNO: falta $herramienta"; exit 2; }
done
[[ -x "$REPO/src/hermes/hermes" ]] || { echo 'ENTORNO: compile con make -C src/hermes hermes'; exit 2; }
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/hermes-TC-019.XXXXXX")"
export HOME="$TEST_ROOT/home" XDG_CONFIG_HOME="$TEST_ROOT/xdg"
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$REPO/verif/results"
cleanup() {
    local estado=$?
    trap - EXIT
    printf '\nCodigo de salida TC-019: %s\n```\n' "$estado"
    rm -rf -- "$TEST_ROOT"
    exit "$estado"
}
trap cleanup EXIT
case "${HERMES_TEST_HOST:-127.0.0.1}" in
    127.*|localhost) MODO=local ;;
    *) MODO=remoto ;;
esac
{
    printf '\n## Ejecucion: %s\n\n' "$(date '+%Y-%m-%d %H:%M:%S %z')"
    printf -- '- Modo: %s\n- Destino: %s:%s\n- Cliente: %s\n- Commit: %s\n' \
        "$MODO" "${HERMES_TEST_HOST:-127.0.0.1}" "${HERMES_TEST_PORT:-dinamico}" \
        "${HERMES_TEST_CLIENT_ID:-PC-B}" \
        "$(git -C "$REPO" rev-parse --short HEAD 2>/dev/null || echo desconocido)"
    printf -- '- Kernel: %s\n' "$(uname -r)"
    if [[ -n "$(git -C "$REPO" status --porcelain 2>/dev/null)" ]]; then
        printf -- '- Arbol: con cambios locales\n'
    else
        printf -- '- Arbol: limpio\n'
    fi
    printf '\n```text\n'
} >>"$EVIDENCIA"
exec > >(tee -a "$EVIDENCIA") 2>&1
python3 -u - "$REPO" "$TEST_ROOT" <<'PY'
import hashlib
import json
import os
import re
import select
import signal
import socket
import struct
import subprocess
import sys
import time
from pathlib import Path

repo, root = map(Path, sys.argv[1:])
binary = str(repo / 'src/hermes/hermes')
host = os.environ.get('HERMES_TEST_HOST', '127.0.0.1')
cliente = os.environ.get('HERMES_TEST_CLIENT_ID', 'PC-B')
solicitado = os.environ.get('HERMES_TEST_PORT')
AMBITO = 'tc019-local'
PREFIJO_DEDUPE = f'red-tcp-{AMBITO}-'
ESTADOS = {'QUEUED', 'RUNNING', 'SUCCEEDED', 'FAILED', 'CANCELED', 'INTERRUPTED'}
TERMINALES = {'SUCCEEDED', 'FAILED', 'CANCELED', 'INTERRUPTED'}
MOTIVOS_CORTE = {'ERROR_SOCKET', 'ERROR_LECTURA', 'ERROR_ESCRITURA'}
NO_EXISTE = 4294967295

escenarios = []
procesos = []
fases_servicio = []
omitido = False


class EnvironmentErrorTC(Exception):
    pass


def remoto():
    return not (host == 'localhost' or host.startswith('127.'))


def check(condicion, mensaje):
    if not condicion:
        raise AssertionError(mensaje)


def passed(n, mensaje):
    print(f'PASS V{n}/AC{n}: {mensaje}', flush=True)


def skip(n, mensaje):
    print(f'SKIP (modo remoto) V{n}/AC{n}: {mensaje}', flush=True)


def esperar(fn, mensaje, segundos=10.0, intervalo=0.05):
    limite = time.monotonic() + segundos
    while time.monotonic() < limite:
        if fn():
            return
        time.sleep(intervalo)
    raise AssertionError(mensaje)


def escuchando(puerto):
    r = subprocess.run(['ss', '-H', '-ltn', 'sport', '=', f':{puerto}'],
                       capture_output=True, text=True, timeout=10)
    check(r.returncode == 0, 'ss fallo')
    return bool(r.stdout.strip())


def puerto_libre(usar_solicitado=True):
    if solicitado and usar_solicitado:
        try:
            puerto = int(solicitado)
        except ValueError:
            raise EnvironmentErrorTC('HERMES_TEST_PORT no es numerico')
        if not 1024 <= puerto <= 65535:
            raise EnvironmentErrorTC('HERMES_TEST_PORT debe estar entre 1024 y 65535')
    else:
        with socket.socket() as s:
            s.bind(('127.0.0.1', 0))
            puerto = s.getsockname()[1]
    if puerto == 45820:
        raise EnvironmentErrorTC('45820 esta reservado para el servidor del operador')
    if not remoto() and escuchando(puerto):
        raise EnvironmentErrorTC(f'Puerto {puerto} ocupado')
    if not remoto():
        with socket.socket() as s:
            try:
                s.bind(('127.0.0.1', puerto))
            except OSError:
                raise EnvironmentErrorTC(f'Puerto {puerto} no se puede enlazar')
    return puerto


def escenario(nombre, puerto, trabajos=8, cola=8, con_red=True):
    carpeta = root / nombre
    home = carpeta / 'home'
    xdg = carpeta / 'xdg'
    entorno = dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(xdg))
    conf = xdg / 'hermes' / 'config.json'
    conf.parent.mkdir(parents=True)
    conf.write_text(json.dumps({'interfaz': '127.0.0.1', 'puerto': puerto,
                                'redes_permitidas': ['127.0.0.0/8'],
                                'trabajos_maximos': trabajos, 'max_cola': cola}))
    red = home / '.local' / 'share' / 'hermes' / 'network' / 'network.json'
    red.parent.mkdir(parents=True)
    if con_red:
        red.write_text(json.dumps({'habilitada': True, 'clientes': [{
            'id': cliente,
            'direcciones': ['127.0.0.1'],
            'operaciones': ['submit', 'query', 'list', 'cancel'],
            'programas': ['true', 'false', 'sleep', 'echo', 'ls', '/usr/bin/true',
                          '/usr/bin/false', '/usr/bin/sleep', '/usr/bin/echo', '/usr/bin/ls'],
            'ambito_trabajos': AMBITO}]}))
    datos = home / '.local' / 'share' / 'hermes' / 'data'
    datos.mkdir(parents=True)
    e = {'nombre': nombre, 'carpeta': carpeta, 'home': home, 'env': entorno,
         'conf': conf, 'red': red, 'datos': datos, 'puerto': puerto}
    escenarios.append(e)
    return e


def arrancar(e):
    puerto = e['puerto']
    check(not escuchando(puerto), f'Puerto {puerto} ocupado antes del arranque')
    registro = e['carpeta'] / f'servidor-{len(procesos)}.log'
    with registro.open('wb') as salida:
        p = subprocess.Popen([binary, 'red', 'start'], env=e['env'],
                             stdout=salida, stderr=subprocess.STDOUT)
    procesos.append({'esc': e, 'proc': p, 'log': registro, 'puerto': puerto})
    limite = time.monotonic() + 15
    while time.monotonic() < limite:
        if p.poll() is not None:
            raise AssertionError('El servidor termino al arrancar: '
                                 + registro.read_text(errors='replace'))
        texto = registro.read_text(errors='replace')
        if 'Hermes Red escuchando en' in texto and escuchando(puerto):
            filas = subprocess.run(['ss', '-H', '-ltn', 'sport', '=', f':{puerto}'],
                                   capture_output=True, text=True, timeout=10).stdout.splitlines()
            check(all(f'127.0.0.1:{puerto}' in fila for fila in filas),
                  'La escucha no esta en loopback')
            print(f'  Servidor {e["nombre"]} en 127.0.0.1:{puerto}')
            return puerto
        time.sleep(0.05)
    raise AssertionError('El servidor no escucho en 15 s: '
                         + registro.read_text(errors='replace'))


def trabajos(e):
    ruta = e['datos'] / 'jobs.json'
    if not ruta.exists():
        return []
    try:
        datos = json.loads(ruta.read_text())
    except json.JSONDecodeError:
        raise AssertionError('jobs.json no es JSON valido')
    check(isinstance(datos, list), 'jobs.json no es una lista')
    return datos


def sha_jobs(e):
    ruta = e['datos'] / 'jobs.json'
    check(ruta.exists(), 'jobs.json no existe')
    return hashlib.sha256(ruta.read_bytes()).hexdigest()


def eventos(e):
    ruta = e['datos'] / 'events.jsonl'
    if not ruta.exists():
        return []
    salida = []
    for linea in ruta.read_text(errors='replace').splitlines():
        if not linea.strip():
            continue
        try:
            valor = json.loads(linea)
        except json.JSONDecodeError:
            continue
        if isinstance(valor, dict):
            salida.append(valor)
    return salida


def contexto(evento):
    valor = evento.get('context')
    return valor if isinstance(valor, dict) else {}


def marca(e):
    return len(eventos(e))


def nuevos(e, desde, mensaje):
    return [x for x in eventos(e)[desde:] if x.get('message') == mensaje]


def esperar_evento(e, desde, mensaje, cantidad=1, segundos=20):
    esperar(lambda: len(nuevos(e, desde, mensaje)) >= cantidad,
            f'No aparecio el evento "{mensaje}" ({len(nuevos(e, desde, mensaje))} de {cantidad})',
            segundos)


def esperar_job(e, clave, terminal=False, segundos=30):
    esperar(lambda: any(j.get('request_id') == clave
                        and (not terminal or j.get('status') in TERMINALES)
                        for j in trabajos(e)),
            f'El Job {clave} no existe' + (' en estado terminal' if terminal else ''),
            segundos)


def un_job(e, clave):
    registros = [j for j in trabajos(e) if j.get('request_id') == clave]
    check(len(registros) == 1, f'{len(registros)} registros con la clave {clave}')
    return registros[0]


def revisar_job(job, etiqueta):
    check(isinstance(job.get('job_id'), int) and job['job_id'] > 0,
          f'{etiqueta}: job_id invalido')
    check(isinstance(job.get('programa'), str) and job['programa'],
          f'{etiqueta}: programa vacio')
    check(job.get('status') in ESTADOS, f'{etiqueta}: status desconocido {job.get("status")}')
    check(isinstance(job.get('request_id'), str) and job['request_id'],
          f'{etiqueta}: request_id ausente')
    check(isinstance(job.get('propietario_remoto'), str) and job['propietario_remoto'],
          f'{etiqueta}: propietario_remoto ausente')


def cli(e, *args, code=0, timeout=60):
    p = subprocess.run([binary, *args], env=e['env'], capture_output=True,
                       text=True, timeout=timeout)
    check(p.returncode == code,
          f'CLI {" ".join(args)}: codigo {p.returncode}, esperado {code}: {p.stdout} {p.stderr}')
    return p


def conectar(puerto, timeout=10.0):
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.settimeout(timeout)
    s.connect((host if remoto() else '127.0.0.1', puerto))
    return s


def cerrar(s):
    try:
        s.close()
    except OSError:
        pass


def leer_linea(s, timeout=10.0, tope=400000):
    s.settimeout(timeout)
    datos = b''
    while b'\n' not in datos:
        parte = s.recv(4096)
        if not parte:
            raise EOFError('EOF sin delimitador')
        datos += parte
        check(len(datos) <= tope, 'La respuesta excede el tope de lectura')
    linea, resto = datos.split(b'\n', 1)
    return linea, resto


def hasta_eof(s, timeout=10.0, tope=400000):
    s.settimeout(timeout)
    datos = b''
    while True:
        try:
            parte = s.recv(4096)
        except socket.timeout:
            raise AssertionError('No se alcanzo el EOF en el plazo')
        if not parte:
            return datos
        datos += parte
        check(len(datos) <= tope, 'La respuesta excede el tope de lectura')


def lineas_json(crudo):
    salida = []
    for linea in crudo.split(b'\n'):
        if not linea:
            continue
        salida.append(json.loads(linea.decode('utf-8')))
    return salida


def sobre(rid, operacion='ping', params=None, version=1):
    datos = {'version': version, 'request_id': rid, 'operation': operacion,
             'params': {} if params is None else params}
    return json.dumps(datos, separators=(',', ':'), ensure_ascii=False).encode() + b'\n'


def prefijo(rid):
    return ('{"version":1,"request_id":"' + rid
            + '","operation":"submit","params":{"programa":"true"').encode()


def pedir(puerto, datos, timeout=15.0):
    s = conectar(puerto, timeout)
    try:
        s.sendall(datos)
        linea, _ = leer_linea(s, timeout)
    finally:
        cerrar(s)
    return json.loads(linea.decode('utf-8'))


def ping(puerto, rid, timeout=10.0):
    return pedir(puerto, sobre(rid), timeout)


def comprobar_pong(puerto, rid):
    r = ping(puerto, rid)
    check(r.get('ok') is True and r.get('result', {}).get('message') == 'pong',
          f'ping {rid} no respondio pong: {r}')
    return r


def submit(puerto, rid, programa='true', argumentos=None, timeout=20.0, reintentos=60):
    datos = sobre(rid, 'submit', {'programa': programa,
                                  'argumentos': [] if argumentos is None else argumentos})
    for _ in range(reintentos):
        r = pedir(puerto, datos, timeout)
        if r.get('ok') is True:
            return r
        if r.get('error') != 'JOB_OPERATION_FAILED':
            raise AssertionError(f'submit {rid} rechazado: {r}')
        time.sleep(0.1)
    raise AssertionError(f'submit {rid} sin cupo tras {reintentos} intentos')


def respuesta_disponible(s, timeout=8.0):
    """Espera a que la respuesta completa este en el socket sin consumirla."""
    limite = time.monotonic() + timeout
    while time.monotonic() < limite:
        listos, _, _ = select.select([s], [], [], 0.05)
        if not listos:
            time.sleep(0.02)
            continue
        datos = s.recv(65536, socket.MSG_PEEK)
        check(datos, 'El servidor cerro el socket sin entregar la respuesta')
        if b'\n' in datos:
            return
    raise AssertionError('La respuesta no llego completa al socket en el plazo')


def corte_diferido(puerto, datos, timeout=10.0):
    """Envia, espera la respuesta sin leerla y corta con RST."""
    s = conectar(puerto, timeout)
    try:
        s.sendall(datos)
        respuesta_disponible(s, timeout)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))
    finally:
        cerrar(s)


def corte_rst(puerto, datos, espera=0.3, timeout=10.0):
    """Envia datos sin respuesta esperada, espera y corta con RST."""
    s = conectar(puerto, timeout)
    try:
        s.sendall(datos)
        time.sleep(espera)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))
    finally:
        cerrar(s)


def sin_error_interno(e, desde=0):
    return [x for x in eventos(e)[desde:] if contexto(x).get('motivo') == 'ERROR_INTERNO']


def pids_scheduler(e):
    objetivo = str(e['datos'] / 'scheduler.lock')
    encontrados = set()
    for proc in Path('/proc').glob('[0-9]*'):
        try:
            for fd in (proc / 'fd').iterdir():
                try:
                    if os.readlink(fd) == objetivo:
                        encontrados.add(int(proc.name))
                except OSError:
                    continue
        except OSError:
            continue
    return encontrados


# --- AC1: RCT tras submit aceptado deja un unico desenlace ACEPTADA ----------

def ac1(puerto, e):
    rid = 'tc019-aceptada'
    clave = PREFIJO_DEDUPE + rid
    desde = marca(e)
    corte_diferido(puerto, sobre(rid, 'submit', {'programa': 'true', 'argumentos': []}))
    esperar_evento(e, desde, 'Solicitud interrumpida')
    time.sleep(0.3)
    registros = nuevos(e, desde, 'Solicitud interrumpida')
    check(len(registros) == 1, f'AC1 se esperaba un desenlace, hay {len(registros)}')
    c = contexto(registros[0])
    check(c.get('resultado') == 'ACEPTADA', f'AC1 resultado: {c}')
    check(c.get('operacion') == 'submit', f'AC1 operacion: {c}')
    check(c.get('request_id') == rid, f'AC1 request_id: {c}')
    check(c.get('motivo') in MOTIVOS_CORTE, f'AC1 motivo inesperado: {c}')
    jid = c.get('job_id')
    check(isinstance(jid, int) and jid > 0, f'AC1 job_id ausente: {c}')
    esperar_job(e, clave, terminal=True)
    job = un_job(e, clave)
    check(job.get('job_id') == jid, 'AC1 el job_id del evento no coincide con jobs.json')
    revisar_job(job, f'AC1 {rid}')
    check(len(nuevos(e, desde, 'Solicitud interrumpida')) == 1,
          'AC1 el desenlace se duplico')
    return 'RST con la respuesta pendiente deja un unico evento ACEPTADA y un Job terminal'


# --- AC2: cancel de un Job terminal queda documentado como RECHAZADA ---------

def ac2(puerto, e):
    rid = 'tc019-terminal'
    crid = 'tc019-terminal-cancel'
    r = submit(puerto, rid, 'true', [])
    jid = r['result']['job_id']
    esperar_job(e, PREFIJO_DEDUPE + rid, terminal=True)
    sha = sha_jobs(e)
    antes = len(trabajos(e))
    desde = marca(e)
    corte_diferido(puerto, sobre(crid, 'cancel', {'job_id': jid}))
    esperar_evento(e, desde, 'Solicitud interrumpida')
    c = contexto(nuevos(e, desde, 'Solicitud interrumpida')[0])
    check(c.get('resultado') == 'RECHAZADA', f'AC2 resultado: {c}')
    check(c.get('error') == 'NOT_CANCELABLE', f'AC2 error: {c}')
    check(c.get('operacion') == 'cancel', f'AC2 operacion: {c}')
    check(c.get('job_id') == jid, f'AC2 job_id {c.get("job_id")} != {jid}')
    check(sha_jobs(e) == sha, 'AC2 jobs.json cambio tras el cancel rechazado')
    check(len(trabajos(e)) == antes, 'AC2 aparecio un Job nuevo')
    check(not any(j.get('request_id') == PREFIJO_DEDUPE + crid for j in trabajos(e)),
          'AC2 el cancel rechazado creo un Job')
    return 'cancel de un Job terminal: RECHAZADA/NOT_CANCELABLE con jobs.json intacto'


# --- AC3: mensaje truncado con FIN queda SIN_EFECTO -------------------------

def ac3(puerto, e):
    rid = 'tc019-sin-efecto-fin'
    sha = sha_jobs(e)
    desde = marca(e)
    s = conectar(puerto, 15)
    try:
        s.sendall(prefijo(rid))
        s.shutdown(socket.SHUT_WR)
        linea, resto = leer_linea(s, 10)
        cola = hasta_eof(s, 10)
    finally:
        cerrar(s)
    check(not resto and not cola, 'AC3 llegaron bytes despues del error')
    r = json.loads(linea.decode('utf-8'))
    check(r.get('ok') is False and r.get('error') == 'INCOMPLETE_MESSAGE', f'AC3 respuesta: {r}')
    check('request_id' in r and r.get('request_id') is None, f'AC3 request_id: {r}')
    esperar_evento(e, desde, 'Solicitud interrumpida')
    c = contexto(nuevos(e, desde, 'Solicitud interrumpida')[0])
    check(c.get('resultado') == 'SIN_EFECTO', f'AC3 resultado: {c}')
    check(c.get('motivo') == 'FIN_SIN_MENSAJE', f'AC3 motivo: {c}')
    check(isinstance(c.get('bytes_recibidos'), int) and c['bytes_recibidos'] > 0,
          f'AC3 bytes_recibidos: {c}')
    for clave in ('request_id', 'operacion', 'job_id', 'error'):
        check(clave not in c, f'AC3 el desenlace sin efecto incluye {clave}: {c}')
    check(sha_jobs(e) == sha, 'AC3 jobs.json cambio')
    return 'FIN a mitad de mensaje: INCOMPLETE_MESSAGE y un SIN_EFECTO sin identificadores'


# --- AC4: mensaje truncado con RST queda SIN_EFECTO -------------------------

def ac4(puerto, e):
    rid = 'tc019-sin-efecto-rst'
    clave = PREFIJO_DEDUPE + rid
    sha = sha_jobs(e)
    desde = marca(e)
    corte_rst(puerto, prefijo(rid))
    esperar_evento(e, desde, 'Solicitud interrumpida')
    time.sleep(0.3)
    registros = nuevos(e, desde, 'Solicitud interrumpida')
    check(len(registros) == 1, f'AC4 se esperaba un desenlace, hay {len(registros)}')
    c = contexto(registros[0])
    check(c.get('resultado') == 'SIN_EFECTO', f'AC4 resultado: {c}')
    check(c.get('motivo') in {'ERROR_SOCKET', 'ERROR_LECTURA'}, f'AC4 motivo: {c}')
    check(isinstance(c.get('bytes_recibidos'), int) and c['bytes_recibidos'] > 0,
          f'AC4 bytes_recibidos: {c}')
    check(sha_jobs(e) == sha, 'AC4 jobs.json cambio')
    check(not any(j.get('request_id') == clave for j in trabajos(e)),
          'AC4 el corte creo un Job')
    check(not sin_error_interno(e), f'AC4 se registro ERROR_INTERNO: {sin_error_interno(e)}')
    return 'RST a mitad de mensaje: SIN_EFECTO por error de socket o lectura, sin Job'


# --- AC5: el rechazo de formato no duplica el desenlace al cerrar -----------

def ac5(puerto, e):
    sha = sha_jobs(e)
    roto = b'{"version":1,"request_id":"tc019-formato","operation":"submit","params":}\n'
    desde = marca(e)
    corte_diferido(puerto, roto)
    esperar_evento(e, desde, 'Mensaje rechazado')
    time.sleep(0.3)
    rechazos = nuevos(e, desde, 'Mensaje rechazado')
    check(len(rechazos) == 1, f'AC5 se esperaban 1 rechazo, hay {len(rechazos)}')
    c = contexto(rechazos[0])
    check(c.get('codigo') == 'INVALID_JSON', f'AC5 codigo: {c}')
    check(isinstance(c.get('bytes_recibidos'), int) and c['bytes_recibidos'] > 0,
          f'AC5 bytes_recibidos: {c}')
    check(not nuevos(e, desde, 'Solicitud interrumpida'),
          'AC5 el rechazo de formato tambien genero Solicitud interrumpida')
    check(sha_jobs(e) == sha, 'AC5 jobs.json cambio')
    comprobar_pong(puerto, 'tc019-ac5-ping')
    return 'rechazo INVALID_JSON documentado una sola vez y sin duplicarse al cerrar'


# --- AC6: rechazo de operacion queda documentado como RECHAZADA -------------

def ac6(puerto, e):
    rid = 'tc019-notfound'
    sha = sha_jobs(e)
    desde = marca(e)
    corte_diferido(puerto, sobre(rid, 'cancel', {'job_id': NO_EXISTE}))
    esperar_evento(e, desde, 'Solicitud interrumpida')
    time.sleep(0.3)
    registros = nuevos(e, desde, 'Solicitud interrumpida')
    check(len(registros) == 1, f'AC6 se esperaba un desenlace, hay {len(registros)}')
    c = contexto(registros[0])
    check(c.get('resultado') == 'RECHAZADA', f'AC6 resultado: {c}')
    check(c.get('error') == 'NOT_FOUND', f'AC6 error: {c}')
    check(c.get('operacion') == 'cancel', f'AC6 operacion: {c}')
    check(c.get('job_id') == NO_EXISTE, f'AC6 job_id: {c}')
    check(not nuevos(e, desde, 'Mensaje rechazado'), 'AC6 el rechazo de operacion uso Mensaje rechazado')
    check(sha_jobs(e) == sha, 'AC6 jobs.json cambio')
    return 'cancel inexistente: RECHAZADA/NOT_FOUND con el job_id solicitado'


# --- AC7: doce desenlaces unicos, cuatro de cada tipo -----------------------

def ac7(puerto, e):
    desde = marca(e)
    aceptados = [f'tc019-lote-{i:02d}' for i in range(1, 5)]
    rechazados = [f'tc019-lote-{i:02d}' for i in range(5, 9)]
    truncados = [f'tc019-lote-{i:02d}' for i in range(9, 13)]
    for rid in aceptados:
        corte_diferido(puerto, sobre(rid, 'submit', {'programa': 'true', 'argumentos': []}))
    for rid in rechazados:
        corte_diferido(puerto, sobre(rid, 'cancel', {'job_id': NO_EXISTE}))
    for rid in truncados:
        s = conectar(puerto, 10)
        try:
            s.sendall(prefijo(rid))
            s.shutdown(socket.SHUT_WR)
            hasta_eof(s, 10)
        finally:
            cerrar(s)
    esperar_evento(e, desde, 'Solicitud interrumpida', 12, 30)
    time.sleep(0.5)
    registros = nuevos(e, desde, 'Solicitud interrumpida')
    check(len(registros) == 12, f'AC7 se esperaban 12 desenlaces, hay {len(registros)}')
    conteo = {'ACEPTADA': 0, 'RECHAZADA': 0, 'SIN_EFECTO': 0}
    ids = []
    for x in registros:
        c = contexto(x)
        check(c.get('resultado') in conteo, f'AC7 desenlace desconocido: {c}')
        conteo[c['resultado']] += 1
        if c.get('request_id'):
            ids.append(c['request_id'])
    check(conteo == {'ACEPTADA': 4, 'RECHAZADA': 4, 'SIN_EFECTO': 4},
          f'AC7 conteo inesperado: {conteo}')
    check(len(ids) == 8 and len(set(ids)) == 8,
          f'AC7 request_id repetidos o ausentes: {sorted(ids)}')
    check(set(ids) == set(aceptados) | set(rechazados),
          f'AC7 los request_id no son los doce esperados: {sorted(ids)}')
    return registros


# --- AC8: los desenlaces de AC7 cruzan con jobs.json ------------------------

def ac8(e, registros):
    check(len(registros) == 12, 'AC8 depende de los doce desenlaces de AC7')
    claves_ok = {PREFIJO_DEDUPE + f'tc019-lote-{i:02d}' for i in range(1, 5)}
    claves_no = {PREFIJO_DEDUPE + f'tc019-lote-{i:02d}' for i in range(5, 9)}
    for x in registros:
        c = contexto(x)
        if c.get('resultado') == 'ACEPTADA':
            jid = c.get('job_id')
            check(isinstance(jid, int) and jid > 0, f'AC8 ACEPTADA sin job_id: {c}')
            check(any(j.get('job_id') == jid for j in trabajos(e)),
                  f'AC8 el Job {jid} no esta en jobs.json')
    for clave in claves_no:
        check(not any(j.get('request_id') == clave for j in trabajos(e)),
              f'AC8 un desenlace rechazado creo el Job {clave}')
    for job in trabajos(e):
        revisar_job(job, 'AC8 jobs.json')
    check(all(j.get('request_id') not in claves_no for j in trabajos(e)),
          'AC8 algun rechazado dejo Job')
    return 'todo ACEPTADA tiene su Job, los rechazados no dejan rastro y el esquema es completo'


# --- AC9: la ventana de 60 s solo ampara el cierre sin bytes ----------------

def ac9(puerto, e):
    desde = marca(e)
    for _ in range(5):
        s = conectar(puerto, 10)
        cerrar(s)
    for i in range(5):
        s = conectar(puerto, 10)
        try:
            s.sendall(b'{')
            s.shutdown(socket.SHUT_WR)
            hasta_eof(s, 10)
        finally:
            cerrar(s)
    esperar_evento(e, desde, 'Solicitud interrumpida', 5, 20)
    time.sleep(0.5)
    ruido = nuevos(e, desde, 'Cliente desconectado')
    check(len(ruido) <= 1, f'AC9 {len(ruido)} eventos Cliente desconectado, maximo uno')
    cortes = nuevos(e, desde, 'Solicitud interrumpida')
    check(len(cortes) == 5, f'AC9 se esperaban 5 desenlaces, hay {len(cortes)}')
    for x in cortes:
        c = contexto(x)
        check(c.get('resultado') == 'SIN_EFECTO', f'AC9 resultado: {c}')
        check(isinstance(c.get('bytes_recibidos'), int) and c['bytes_recibidos'] > 0,
              f'AC9 bytes_recibidos: {c}')
    check(not sin_error_interno(e), f'AC9 se registro ERROR_INTERNO: {sin_error_interno(e)}')
    comprobar_pong(puerto, 'tc019-ac9-ping')
    return 'cinco cierres sin bytes amortiguados por la ventana y cinco con bytes documentados'


# --- AC10: el plazo de lectura deja SIN_EFECTO ------------------------------

def ac10(puerto, e):
    rid = 'tc019-timeout'
    sha = sha_jobs(e)
    desde = marca(e)
    s = conectar(puerto, 20)
    try:
        s.sendall(prefijo(rid))
        linea, _ = leer_linea(s, 15)
        cola = hasta_eof(s, 10)
    finally:
        cerrar(s)
    check(not cola, 'AC10 llegaron bytes despues del error')
    r = json.loads(linea.decode('utf-8'))
    check(r.get('ok') is False and r.get('error') == 'REQUEST_TIMEOUT', f'AC10 respuesta: {r}')
    check('request_id' in r and r.get('request_id') is None, f'AC10 request_id: {r}')
    esperar_evento(e, desde, 'Solicitud interrumpida')
    c = contexto(nuevos(e, desde, 'Solicitud interrumpida')[0])
    check(c.get('resultado') == 'SIN_EFECTO', f'AC10 resultado: {c}')
    check(c.get('motivo') == 'TIMEOUT_LECTURA', f'AC10 motivo: {c}')
    check('request_id' not in c, f'AC10 el desenlace incluye request_id: {c}')
    check(sha_jobs(e) == sha, 'AC10 jobs.json cambio')
    comprobar_pong(puerto, 'tc019-ac10-ping')
    return 'mensaje parcial sin delimitador: REQUEST_TIMEOUT y SIN_EFECTO/TIMEOUT_LECTURA'


# --- AC11: el servicio sigue vivo y el CLI responde tras cada corte ---------

def comprobar_servicio(e, puerto, previo, etiqueta):
    destino = host if remoto() else '127.0.0.1'
    inicio = time.monotonic()
    r = ping(puerto, f'tc019-ping-{etiqueta}', 10)
    ms = (time.monotonic() - inicio) * 1000
    check(r.get('ok') is True and r.get('result', {}).get('message') == 'pong',
          f'AC11 ping {etiqueta} no respondio pong: {r}')
    check(ms < 2000, f'AC11 ping {etiqueta} tardo {ms:.0f} ms')
    p = cli(e, 'red', 'job', destino, 'true', timeout=40)
    coincidencia = re.search(r'job ID:\s*(\d+)', p.stdout)
    check(coincidencia is not None, f'AC11 red job sin Job ID: {p.stdout}')
    jid = int(coincidencia.group(1))
    check(jid > previo, f'AC11 red job devolvio {jid}, no mayor que {previo}')
    p2 = cli(e, 'red', 'filter', destino, 'id', str(jid), timeout=40)
    check(f'Job ID: {jid}' in p2.stdout, f'AC11 red filter no mostro el Job {jid}: {p2.stdout}')
    s = conectar(puerto, 10)
    try:
        listos, _, _ = select.select([s], [], [], 0.4)
        check(not listos, 'AC11 una conexion nueva recibio bytes sin haberlos pedido')
    finally:
        cerrar(s)
    check(escuchando(puerto), 'AC11 el servidor dejo de escuchar')
    return jid


def ac11(e, puerto, previo):
    jid = comprobar_servicio(e, puerto, previo, f'fase{len(fases_servicio) + 1}')
    fases_servicio.append(jid)
    return jid


# --- AC12: el reenvio con el mismo request_id se deduplica ------------------

def ac12(puerto, e):
    rid = 'tc019-reenvio'
    clave = PREFIJO_DEDUPE + rid
    datos = sobre(rid, 'submit', {'programa': 'true', 'argumentos': []})
    corte_diferido(puerto, datos)
    esperar(lambda: any(j.get('request_id') == clave for j in trabajos(e)) or remoto(),
            'AC12 el primer submit no llego a persistirse', 20)
    r = pedir(puerto, datos, 20)
    check(r.get('ok') is True, f'AC12 el reenvio fue rechazado: {r}')
    check(r.get('request_id') == rid, f'AC12 request_id: {r}')
    check(r['result'].get('duplicated') is True, f'AC12 no marco duplicated: {r}')
    jid = r['result'].get('job_id')
    check(isinstance(jid, int) and jid > 0, f'AC12 job_id: {r}')
    if not remoto():
        registros = [j for j in trabajos(e) if j.get('request_id') == clave]
        check(len(registros) == 1, f'AC12 {len(registros)} Jobs con la clave {clave}')
        check(registros[0].get('job_id') == jid, 'AC12 el job_id del reenvio no coincide')
    return 'reenvio con el mismo request_id: duplicated true, mismo job_id y un solo Job'


# --- AC13: cierre ordenado del servicio y del scheduler ---------------------

def ac13(e, registro):
    p = registro['proc']
    esperar(lambda: all(j.get('status') in TERMINALES for j in trabajos(e)),
            'AC13 quedan Jobs no terminales antes del cierre', 60)
    p.terminate()
    p.wait(timeout=20)
    check(p.returncode == 0, f'AC13 el servidor termino con codigo {p.returncode}')
    texto = registro['log'].read_text(errors='replace')
    check('Hermes Red detenido' in texto, 'AC13 el log no registra el cierre ordenado')
    esperar(lambda: not escuchando(e['puerto']), 'AC13 el puerto sigue en LISTEN', 10)
    subprocess.run([binary, 'clean', 'scheduler'], env=e['env'],
                   capture_output=True, timeout=40)
    esperar(lambda: not pids_scheduler(e), 'AC13 el scheduler sigue vivo', 15)
    abiertos = []
    for proc in Path('/proc').glob('[0-9]*'):
        try:
            for fd in (proc / 'fd').iterdir():
                try:
                    destino = os.readlink(fd)
                except OSError:
                    continue
                if destino in (str(e['datos'] / 'jobs.json'),
                               str(e['datos'] / 'events.jsonl')):
                    abiertos.append(f'{proc.name}:{destino}')
        except OSError:
            continue
    check(not abiertos, f'AC13 descriptores abiertos: {abiertos}')
    return 'SIGTERM con codigo 0, puerto libre, Jobs terminales y scheduler sin huerfanos'


def cleanup():
    errores = []
    for registro in procesos:
        p = registro['proc']
        if p.poll() is None:
            try:
                p.terminate()
                p.wait(timeout=10)
            except subprocess.TimeoutExpired:
                p.kill()
                p.wait(timeout=5)
                errores.append(f'Servidor {registro["esc"]["nombre"]} requirio SIGKILL')
        if escuchando(registro['puerto']):
            errores.append(f'Puerto {registro["puerto"]} sigue ocupado')
    for e in escenarios:
        try:
            if pids_scheduler(e):
                subprocess.run([binary, 'clean', 'scheduler'], env=e['env'],
                               capture_output=True, timeout=40)
            for pid in pids_scheduler(e):
                os.kill(pid, signal.SIGTERM)
                esperar(lambda p=pid: p not in pids_scheduler(e),
                        'El scheduler no termino', 10)
        except BaseException as exc:
            errores.append(f'Scheduler de {e["nombre"]}: {exc}')
            for pid in pids_scheduler(e):
                try:
                    os.kill(pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
    homes = {('HOME=' + str(e['home'])).encode() for e in escenarios}
    for proc in Path('/proc').glob('[0-9]*'):
        try:
            entorno = (proc / 'environ').read_bytes().split(b'\0')
        except OSError:
            continue
        if homes.intersection(entorno):
            try:
                nombre = (proc / 'comm').read_text().strip()
            except OSError:
                nombre = '?'
            errores.append(f'Proceso {proc.name} ({nombre}) conserva un HOME temporal')
    check(not errores, '; '.join(errores))


def interrumpir(signum, frame):
    raise KeyboardInterrupt(f'Senal {signum}')


signal.signal(signal.SIGTERM, interrumpir)
code = 1
try:
    check(os.geteuid() != 0, 'Ejecutar como usuario sin privilegios')
    check(re.fullmatch(r'[A-Za-z0-9._:-]{1,128}', cliente) is not None,
          'HERMES_TEST_CLIENT_ID invalido')

    if remoto():
        if not solicitado:
            raise EnvironmentErrorTC('HERMES_TEST_PORT es obligatorio en modo remoto')
        puerto = puerto_libre()
        try:
            s = conectar(puerto, 5)
            cerrar(s)
        except OSError as exc:
            raise EnvironmentErrorTC(f'Host inalcanzable {host}:{puerto}: {exc}')
        e = escenario('remoto', puerto, con_red=False)
        print(f'  Destino remoto {host}:{puerto}')
        for n, nombre in ((1, 'submit cortado con RST y desenlace ACEPTADA'),
                          (2, 'cancel de un Job terminal'),
                          (3, 'mensaje truncado con FIN'),
                          (4, 'mensaje truncado con RST'),
                          (5, 'rechazo de formato sin duplicar el desenlace'),
                          (6, 'rechazo de operacion NOT_FOUND'),
                          (7, 'doce desenlaces unicos'),
                          (8, 'cruce con jobs.json'),
                          (9, 'ventana de 60 s'),
                          (10, 'plazo de lectura')):
            skip(n, nombre)
        ultimo = ac11(e, puerto, 0)
        passed(11, f'servicio vivo tras el corte: ping < 2 s, red job {ultimo} y red filter responden')
        passed(12, ac12(puerto, e))
        skip(13, 'cierre ordenado del servidor y del scheduler')
        omitido = True
        code = 3
    else:
        puerto = puerto_libre()
        principal = escenario('principal', puerto)
        arrancar(principal)
        registro = procesos[-1]

        passed(1, ac1(puerto, principal))
        passed(2, ac2(puerto, principal))
        passed(3, ac3(puerto, principal))
        passed(4, ac4(puerto, principal))
        passed(5, ac5(puerto, principal))
        passed(6, ac6(puerto, principal))
        ac11(principal, puerto, 0)
        lote = ac7(puerto, principal)
        passed(7, 'doce desenlaces: cuatro ACEPTADA, cuatro RECHAZADA y cuatro SIN_EFECTO, sin repetir')
        passed(8, ac8(principal, lote))
        passed(9, ac9(puerto, principal))
        passed(10, ac10(puerto, principal))
        ultimo = ac11(principal, puerto, fases_servicio[-1])
        passed(11, f'servicio vivo tras cada fase: ping < 2 s, red job {ultimo} y red filter responden')
        passed(12, ac12(puerto, principal))
        passed(13, ac13(principal, registro))
        code = 3 if omitido else 0
except EnvironmentErrorTC as exc:
    print('ENTORNO:', exc, flush=True)
    code = 2
except (PermissionError,) as exc:
    print('ENTORNO:', exc, flush=True)
    code = 2
except BaseException as exc:
    print(f'FAIL: {type(exc).__name__}: {exc}', flush=True)
    code = 1
finally:
    signal.signal(signal.SIGINT, signal.SIG_IGN)
    signal.signal(signal.SIGTERM, signal.SIG_IGN)
    try:
        cleanup()
    except BaseException as exc:
        print('FALLO DE LIMPIEZA:', exc, flush=True)
        code = 1
    if code == 0:
        print('PASS: RF-28 RF-22 TC-019 sin fallos.')
    elif code == 3:
        print('PARCIAL: TC-019 con comprobaciones omitidas.')
    print('Resultado:', code, flush=True)
sys.exit(code)
PY
