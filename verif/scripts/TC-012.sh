#!/usr/bin/env bash
# RF-21, RF-22, RNF-14, RNF-24 - Protocolo de red: fragmentacion y desconexion.
# TC-012: delimitacion por \n, rechazos deterministas y aislamiento de cortes.
# Modo: local autocontenido y remoto contra un servidor que el script no inicia.
set -euo pipefail
umask 077
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
EVIDENCIA="$REPO/verif/results/results_TC-012.md"
for herramienta in python3 ss mktemp tee; do
    command -v "$herramienta" >/dev/null || { echo "ENTORNO: falta $herramienta"; exit 2; }
done
[[ -x "$REPO/src/hermes/hermes" ]] || { echo 'ENTORNO: compile con make -C src/hermes hermes'; exit 2; }
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/hermes-TC-012.XXXXXX")"
export HOME="$TEST_ROOT/home" XDG_CONFIG_HOME="$TEST_ROOT/xdg"
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$REPO/verif/results"
cleanup() {
    local estado=$?
    trap - EXIT
    printf '\nCodigo de salida TC-012: %s\n```\n' "$estado"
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
import json
import os
import re
import signal
import socket
import struct
import subprocess
import sys
import threading
import time
from pathlib import Path

repo, root = map(Path, sys.argv[1:])
binary = str(repo / 'src/hermes/hermes')
host = os.environ.get('HERMES_TEST_HOST', '127.0.0.1')
cliente = os.environ.get('HERMES_TEST_CLIENT_ID', 'PC-B')
solicitado = os.environ.get('HERMES_TEST_PORT')
AMBITO = 'tc012-local'
PREFIJO_DEDUPE = f'red-tcp-{AMBITO}-'
MOTIVOS = {'FIN_SIN_MENSAJE', 'TIMEOUT_LECTURA', 'ERROR_LECTURA', 'ERROR_SOCKET'}
ESTADOS = {'QUEUED', 'RUNNING', 'SUCCEEDED', 'FAILED', 'CANCELED', 'INTERRUPTED'}
TERMINALES = {'SUCCEEDED', 'FAILED', 'CANCELED', 'INTERRUPTED'}

escenarios = []
procesos = []
omitido = False


class EnvironmentErrorTC(Exception):
    pass


class OmitidoTC(Exception):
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


def sobre(rid, operacion='ping', params=None, version=1, extra=None):
    datos = {'version': version, 'request_id': rid, 'operation': operacion,
             'params': {} if params is None else params}
    if extra:
        for clave, valor in extra.items():
            datos[clave] = valor
    return json.dumps(datos, separators=(',', ':'), ensure_ascii=False).encode() + b'\n'


def pedir(puerto, datos, timeout=15.0):
    s = conectar(puerto, timeout)
    try:
        s.sendall(datos)
        linea, _ = leer_linea(s, timeout)
    finally:
        cerrar(s)
    return json.loads(linea.decode('utf-8'))


def ping(puerto, rid='tc012-ping', timeout=15.0):
    return pedir(puerto, sobre(rid), timeout)


def comprobar_pong(puerto, rid='tc012-ping'):
    r = ping(puerto, rid)
    check(r.get('ok') is True and r.get('result', {}).get('message') == 'pong',
          f'ping no respondio pong: {r}')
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


def mensaje_de_tamano(rid, tamano, programa='true'):
    base = {'version': 1, 'request_id': rid, 'operation': 'submit',
            'params': {'programa': programa, 'argumentos': ['']}}
    hueco = tamano - len(json.dumps(base, separators=(',', ':')))
    check(hueco >= 0, f'No cabe un mensaje de {tamano} bytes con {rid}')
    base['params']['argumentos'] = ['A' * hueco]
    datos = json.dumps(base, separators=(',', ':')).encode()
    check(len(datos) == tamano, f'Mensaje de {len(datos)} bytes, esperado {tamano}')
    return datos


def crear_jobs(puerto, e, cantidad, tamano, prefijo):
    ids = []
    for i in range(cantidad):
        rid = f'{prefijo}-{i:02d}'
        r = submit(puerto, rid, 'true', ['A' * tamano])
        jid = r['result']['job_id']
        ids.append(jid)
        esperar(lambda j=jid: any(x.get('job_id') == j and x.get('status') in TERMINALES
                                  for x in trabajos(e)),
                f'{rid} no alcanzo estado terminal', 20)
    return ids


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


def ac1(puerto):
    rid = 'tc012-ac1'
    s = conectar(puerto)
    try:
        s.sendall(sobre(rid))
        linea, resto = leer_linea(s)
        r = json.loads(linea.decode('utf-8'))
        check(r.get('version') == 1, f'AC1 version inesperada: {r}')
        check(r.get('ok') is True, f'AC1 respuesta no aceptada: {r}')
        check(r.get('request_id') == rid, 'AC1 request_id no ecoado')
        check(r.get('result') == {'message': 'pong'}, f'AC1 result inesperado: {r.get("result")}')
        check(resto == b'', f'AC1 bytes extra en la misma lectura: {resto!r}')
        s.settimeout(0.2)
        try:
            extra = s.recv(1)
        except socket.timeout:
            extra = None
        check(extra in (None, b''), f'AC1 entrego bytes adicionales: {extra!r}')
    finally:
        cerrar(s)
    return 'una linea JSON con pong, version 1 y request_id ecoado; sin bytes extra'


def ac2(puerto, e=None):
    rid = 'tc012-fragmentado'
    datos = sobre(rid, 'submit', {'programa': 'true', 'argumentos': []})
    s = conectar(puerto, 30)
    try:
        inicio = time.monotonic()
        for byte in datos:
            s.sendall(bytes([byte]))
            time.sleep(0.04)
        transcurrido = time.monotonic() - inicio
        linea, _ = leer_linea(s, 30)
    finally:
        cerrar(s)
    r = json.loads(linea.decode('utf-8'))
    check(r.get('ok') is True, f'AC2 submit fragmentado rechazado: {r}')
    check(r.get('request_id') == rid, 'AC2 request_id no ecoado')
    check(transcurrido > 3.0, f'AC2 el envio duro solo {transcurrido:.2f} s')
    if e is not None:
        clave = PREFIJO_DEDUPE + rid
        esperar(lambda: any(j.get('request_id') == clave for j in trabajos(e)),
                'AC2 jobs.json no contiene el Job fragmentado', 15)
        registros = [j for j in trabajos(e) if j.get('request_id') == clave]
        check(len(registros) == 1,
              f'AC2 {len(registros)} Jobs con la clave de deduplicacion {clave}')
    comprobar_pong(puerto, 'tc012-ac2-ping')
    return f'envio de {len(datos)} bytes en {transcurrido:.2f} s aceptado una sola vez'


def ac3(puerto, e):
    solicitud = sobre('tc012-ac3-list', 'list', {'limit': 50})
    s = conectar(puerto, 20)
    try:
        s.sendall(solicitud)
        s.settimeout(20)
        crudo = bytearray()
        while True:
            parte = s.recv(1)
            if not parte:
                raise AssertionError('AC3 EOF antes del delimitador')
            crudo += parte
            if parte == b'\n':
                break
    finally:
        cerrar(s)
    r = json.loads(bytes(crudo).decode('utf-8'))
    check(r.get('ok') is True, f'AC3 list rechazado: {r}')
    jobs = r['result']['jobs']
    check(len(jobs) == 40, f'AC3 list devolvio {len(jobs)} Jobs')
    ids_socket = {j['job_id'] for j in jobs}
    ids_disco = {j['job_id'] for j in trabajos(e) if j.get('propietario_remoto')}
    check(ids_socket == ids_disco, 'AC3 los identificadores no coinciden con jobs.json')
    p = cli(e, 'red', 'filter', '127.0.0.1', 'status', 'SUCCEEDED', timeout=90)
    mostrados = p.stdout.count('Job ID:')
    check(mostrados == 40, f'AC3 el CLI mostro {mostrados} Job ID')
    return '40 Jobs reconstruidos byte a byte y mostrados por el CLI sin truncamiento'


def ac4(puerto):
    def anidado(nivel):
        valor = 'SENTINELA'
        for _ in range(nivel):
            valor = [valor]
        return valor

    sin_version = json.dumps({'request_id': 'tc012-d08', 'operation': 'ping',
                              'params': {'SENTINELA': 1}},
                             separators=(',', ':')).encode()
    profundo = json.dumps({'version': 1, 'request_id': 'tc012-d04', 'operation': 'ping',
                           'params': anidado(40)}, separators=(',', ':')).encode()
    grande = mensaje_de_tamano('tc012-d13', 16385)
    casos = [
        ('INVALID_JSON', b'{"version":1,"request_id":"tc012-d01","operation":"ping",'
                         b'"params":{"SENTINELA":', None),
        ('NUL_BYTE', b'{"version":1,"request_id":"tc012-d02","operation":"ping",'
                     b'"params":{},"x":"SENTINELA"}\x00', None),
        ('INVALID_UTF8', b'{"version":1,"request_id":"tc012-d03","operation":"ping",'
                         b'"params":{},"x":"SENTINELA\xff"}', None),
        ('TOO_DEEP', profundo, None),
        ('INVALID_REQUEST', sobre('tc012-d05', extra={'SENTINELA': 1}), None),
        ('INVALID_REQUEST', b'["SENTINELA",1,2,3]', None),
        ('UNSUPPORTED_VERSION', sobre('tc012-d07', params={'SENTINELA': 1}, version=2), 'tc012-d07'),
        ('INVALID_VERSION', sin_version, 'tc012-d08'),
        ('INVALID_REQUEST_ID', sobre('tc012 d09', params={'SENTINELA': 1}), 'tc012 d09'),
        ('INVALID_OPERATION', sobre('tc012-d10', 'o' * 40, {'SENTINELA': 1}), 'tc012-d10'),
        ('INVALID_PARAMS', sobre('tc012-d11', 'ping', {'SENTINELA': 1}), 'tc012-d11'),
        ('UNKNOWN_OPERATION', sobre('tc012-d12', 'voltear', {'SENTINELA': 1}), 'tc012-d12'),
        ('MESSAGE_TOO_LARGE', grande, None),
    ]
    check(len(casos) == 13, 'AC4 la bateria no tiene trece defectos')
    for codigo, datos, eco in casos:
        s = conectar(puerto, 20)
        try:
            s.sendall(datos if datos.endswith(b'\n') else datos + b'\n')
            crudo = hasta_eof(s, 20)
        finally:
            cerrar(s)
        respuestas = lineas_json(crudo)
        check(len(respuestas) == 1, f'{codigo}: {len(respuestas)} respuestas')
        r = respuestas[0]
        texto = json.dumps(r)
        check('[json' not in texto and 'json.exception' not in texto and 'type_error' not in texto,
              f'{codigo}: excepcion de la libreria JSON en la respuesta')
        check('SENTINELA' not in texto, f'{codigo}: la respuesta expone el contenido del mensaje')
        check(set(r) == {'version', 'request_id', 'ok', 'error'},
              f'{codigo}: claves inesperadas {sorted(r)}')
        check(r.get('ok') is False and r.get('error') == codigo,
              f'{codigo}: se esperaba {codigo}, se recibio {r}')
        if eco is None:
            check(r.get('request_id') is None,
                  f'{codigo}: request_id deberia ser null, es {r.get("request_id")!r}')
        else:
            check(r.get('request_id') == eco,
                  f'{codigo}: request_id no ecoado ({r.get("request_id")!r})')
    return 'trece defectos con su codigo exacto, eco correcto y sin filtrar el mensaje'


def ac5(puerto, e):
    bueno = sobre('tc012-ac5-ok')
    malo = sobre('tc012-ac5-bad', extra={'SENTINELA': 1})
    tercero = sobre('tc012-ac5-descartado', 'submit',
                    {'programa': 'true', 'argumentos': []})
    s = conectar(puerto, 20)
    try:
        s.sendall(bueno + malo + tercero)
        crudo = hasta_eof(s, 15)
    finally:
        cerrar(s)
    respuestas = lineas_json(crudo)
    check(len(respuestas) == 2, f'AC5 se esperaban 2 respuestas, llegaron {len(respuestas)}')
    check(respuestas[0].get('ok') is True and respuestas[0].get('request_id') == 'tc012-ac5-ok',
          f'AC5 primera respuesta: {respuestas[0]}')
    check(respuestas[1].get('ok') is False and respuestas[1].get('error') == 'INVALID_REQUEST',
          f'AC5 rechazo: {respuestas[1]}')
    clave = PREFIJO_DEDUPE + 'tc012-ac5-descartado'
    time.sleep(0.5)
    check(not any(j.get('request_id') == clave for j in trabajos(e)),
          'AC5 el sobre encadenado detras del rechazo si se proceso')
    rechazos = [x for x in eventos(e) if x.get('message') == 'Mensaje rechazado'
                and contexto(x).get('codigo') == 'INVALID_REQUEST']
    check(rechazos, 'AC5 falta el evento Mensaje rechazado con codigo')
    interrumpidas = [x for x in eventos(e) if x.get('message') == 'Solicitud interrumpida'
                     and contexto(x).get('error') == 'INVALID_REQUEST']
    check(not interrumpidas, 'AC5 el rechazo tambien genero Solicitud interrumpida')
    comprobar_pong(puerto, 'tc012-ac5-ping')
    return 'sobre valido atendido, rechazo con EOF acotado y lo encadenado descartado'


def ac6(puerto, e):
    previas = [x for x in eventos(e) if x.get('message') == 'Solicitud interrumpida']

    s = conectar(puerto, 15)
    s.sendall(b'{"version":1,"request_id":"tc012-fin"')
    s.shutdown(socket.SHUT_WR)
    respuesta = lineas_json(hasta_eof(s, 10))
    cerrar(s)
    check(len(respuesta) == 1 and respuesta[0].get('error') == 'INCOMPLETE_MESSAGE',
          f'AC6 FIN: {respuesta}')

    s = conectar(puerto, 15)
    s.sendall(b'{"version":1,"request_id":"tc012-rst"')
    s.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))
    s.close()

    hijo = subprocess.Popen([sys.executable, '-c',
        'import socket,sys,time\n'
        's=socket.create_connection(("127.0.0.1",int(sys.argv[1])))\n'
        's.sendall(b\'{"version":1,"request_id":"tc012-kill"\')\n'
        'time.sleep(30)\n', str(puerto)])
    time.sleep(0.8)
    hijo.kill()
    hijo.wait(timeout=5)

    s = conectar(puerto, 15)
    s.sendall(b'{"version":1,"request_id":"tc012-idle"')
    respuesta = lineas_json(hasta_eof(s, 12))
    cerrar(s)
    check(len(respuesta) == 1 and respuesta[0].get('error') == 'REQUEST_TIMEOUT',
          f'AC6 inactividad: {respuesta}')

    esperar(lambda: len([x for x in eventos(e)
                         if x.get('message') == 'Solicitud interrumpida']) >= len(previas) + 4,
            'AC6 faltan desenlaces de interrupcion', 15)
    nuevas = [x for x in eventos(e) if x.get('message') == 'Solicitud interrumpida'][len(previas):]
    check(len(nuevas) >= 4, f'AC6 solo {len(nuevas)} desenlaces nuevos')
    for x in nuevas[:4]:
        c = contexto(x)
        check(c.get('resultado') == 'SIN_EFECTO', f'AC6 desenlace inesperado: {c}')
        check(c.get('motivo') in MOTIVOS, f'AC6 motivo fuera del conjunto: {c}')

    for job in trabajos(e):
        check(isinstance(job.get('job_id'), int), f'AC6 job_id no entero: {job}')
        check(bool(job.get('programa')), f'AC6 programa vacio: {job}')
        check(job.get('status') in ESTADOS, f'AC6 status desconocido: {job}')
    check(not any(contexto(x).get('motivo') == 'ERROR_INTERNO' for x in eventos(e)),
          'AC6 se registro ERROR_INTERNO')
    comprobar_pong(puerto, 'tc012-ac6-ping')
    return 'FIN, RST, SIGKILL e inactividad confinados a su descriptor y sin Jobs parciales'


def ac7(puerto, e):
    rid = 'tc012-rst'
    clave = PREFIJO_DEDUPE + rid
    datos = sobre(rid, 'submit', {'programa': 'sleep', 'argumentos': ['0.2']})
    s = conectar(puerto, 15)
    s.sendall(datos)
    time.sleep(0.1)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))
    s.close()
    esperar(lambda: any(j.get('request_id') == clave for j in trabajos(e)),
            'AC7 el Job no se creo', 15)
    esperar(lambda: all(j.get('status') in TERMINALES
                        for j in trabajos(e) if j.get('request_id') == clave),
            'AC7 el Job no alcanzo estado terminal', 25)
    registros = [j for j in trabajos(e) if j.get('request_id') == clave]
    check(len(registros) == 1, f'AC7 {len(registros)} registros con la misma clave')
    jid = registros[0]['job_id']
    check(isinstance(jid, int) and jid > 0, 'AC7 job_id invalido')
    p = cli(e, 'red', 'filter', '127.0.0.1', 'id', str(jid))
    check(f'Job ID: {jid}' in p.stdout, f'AC7 la consulta no mostro el Job: {p.stdout}')
    comprobar_pong(puerto, 'tc012-ac7-ping')
    return 'RST tras el submit deja un unico Job terminal, consultable y sin duplicados'


def ac8(puerto, e):
    s = conectar(puerto, 20)
    try:
        s.sendall(sobre('tc012-ac8-corte', 'list', {'limit': 50}))
        s.settimeout(15)
        recibido = b''
        while len(recibido) < 512:
            parte = s.recv(512 - len(recibido))
            if not parte:
                break
            recibido += parte
        check(len(recibido) == 512, f'AC8 solo se leyeron {len(recibido)} bytes')
        s.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))
    finally:
        s.close()
    r = pedir(puerto, sobre('tc012-ac8-completo', 'list', {'limit': 50}), 25)
    check(r.get('ok') is True, f'AC8 list posterior rechazado: {r}')
    ids_socket = sorted(j['job_id'] for j in r['result']['jobs'])
    ids_disco = sorted(j['job_id'] for j in trabajos(e) if j.get('propietario_remoto'))
    check(ids_socket == ids_disco,
          f'AC8 el list posterior no coincide con jobs.json ({len(ids_socket)}/{len(ids_disco)})')
    comprobar_pong(puerto, 'tc012-ac8-ping')
    return 'el corte a 512 bytes no mezcla ni trunca el list posterior'


def ac9(puerto, e, registro):
    pid = registro['proc'].pid
    carpeta = Path('/proc') / str(pid) / 'fd'
    antes = len(list(carpeta.iterdir()))
    for _ in range(50):
        s = conectar(puerto, 5)
        s.close()
    time.sleep(1.5)
    despues = len(list(carpeta.iterdir()))
    check(abs(despues - antes) <= 1, f'AC9 descriptores {antes} -> {despues}')
    sobrantes = sorted(p.name for p in e['datos'].glob('jobs.json.tmp.*'))
    check(not sobrantes, f'AC9 quedaron temporales: {sobrantes}')
    return f'50 ciclos sin fuga de descriptores ({antes} -> {despues}) ni temporales'


def ac10(puerto, e):
    for _ in range(40):
        s = conectar(puerto, 5)
        s.sendall(b'{')
        s.close()
    inicio = time.monotonic()
    comprobar_pong(puerto, 'tc012-ac10-ping')
    transcurrido = (time.monotonic() - inicio) * 1000
    check(transcurrido < 2000, f'AC10 el ping tardo {transcurrido:.0f} ms')
    abiertas = []
    try:
        for _ in range(32):
            s = conectar(puerto, 15)
            s.sendall(b'{')
            abiertas.append(s)
        time.sleep(0.8)
        extra = conectar(puerto, 15)
        try:
            extra.sendall(b'{')
            extra.settimeout(5)
            try:
                datos = extra.recv(64)
            except socket.timeout:
                raise AssertionError('AC10 la 33a conexion no se cerro')
            except ConnectionResetError:
                datos = b''
            check(datos == b'', f'AC10 la 33a conexion recibio datos: {datos!r}')
        finally:
            cerrar(extra)
        esperar(lambda: any(x.get('message') == 'Conexión rechazada'
                            and contexto(x).get('motivo') == 'CUPO_EXCEDIDO'
                            for x in eventos(e)),
                'AC10 falta el evento Conexion rechazada con CUPO_EXCEDIDO', 15)
    finally:
        for s in abiertas:
            cerrar(s)
    time.sleep(0.8)
    comprobar_pong(puerto, 'tc012-ac10-final')
    return f'40 unibyte sin bloqueo (ping en {transcurrido:.0f} ms) y 33a conexion rechazada por cupo'


def ac11(puerto, e):
    def cuenta(motivo):
        return len([x for x in eventos(e) if x.get('message') == 'Cliente desconectado'
                    and contexto(x).get('motivo') == motivo])

    base_fin = cuenta('FIN_SIN_MENSAJE')
    for _ in range(2):
        s = conectar(puerto, 5)
        s.close()
    time.sleep(1.0)
    check(cuenta('FIN_SIN_MENSAJE') - base_fin <= 1,
          'AC11 mas de un aviso del mismo motivo dentro de la ventana')

    base_timeout = cuenta('TIMEOUT_LECTURA')
    s = conectar(puerto, 15)
    try:
        respuesta = lineas_json(hasta_eof(s, 12))
    finally:
        cerrar(s)
    check(len(respuesta) == 1 and respuesta[0].get('error') == 'REQUEST_TIMEOUT',
          f'AC11 timeout: {respuesta}')
    time.sleep(0.8)
    check(cuenta('TIMEOUT_LECTURA') - base_timeout == 1,
          'AC11 falta el aviso de TIMEOUT_LECTURA')

    s = conectar(puerto, 10)
    s.sendall(b'{"version":1,"request_id":"tc012-SENTINELA-BITACORA"')
    s.close()
    time.sleep(1.0)
    texto = (e['datos'] / 'events.jsonl').read_text(errors='replace')
    check('SENTINELA-BITACORA' not in texto, 'AC11 la bitacora expone el contenido del mensaje')

    base_eventos = len(eventos(e))
    comprobar_pong(puerto, 'tc012-ac11-ping')
    time.sleep(1.0)
    nuevos = eventos(e)[base_eventos:]
    check(not [x for x in nuevos if x.get('message') in ('Cliente desconectado',
                                                        'Solicitud interrumpida')],
          f'AC11 el cierre normal dejo evento: {nuevos}')
    check(not any(contexto(x).get('motivo') == 'ERROR_INTERNO' for x in eventos(e)),
          'AC11 se registro ERROR_INTERNO')
    return 'un aviso por motivo en la ventana, cierre normal silencioso y bitacora sin contenido'


def ac12(puerto, e, puerto_excesivo=None):
    if e is not None:
        esperar(lambda: all(j.get('status') in TERMINALES for j in trabajos(e)),
                'AC12 quedaron Jobs no terminales antes de la prueba', 30)
    r = pedir(puerto, mensaje_de_tamano('tc012-borde-16384', 16384) + b'\n', 25)
    check(r.get('ok') is True, f'AC12 16384 bytes rechazado: {r}')
    r = pedir(puerto, mensaje_de_tamano('tc012-borde-16385', 16385) + b'\n', 25)
    check(r.get('ok') is False and r.get('error') == 'MESSAGE_TOO_LARGE',
          f'AC12 16385 bytes: {r}')

    s = conectar(puerto, 15)
    try:
        s.sendall(sobre('tc012-op32', 'o' * 32))
        r = lineas_json(hasta_eof(s, 12))
    finally:
        cerrar(s)
    check(len(r) == 1 and r[0].get('error') == 'UNKNOWN_OPERATION',
          f'AC12 operation de 32 bytes: {r}')

    s = conectar(puerto, 15)
    try:
        s.sendall(sobre('tc012-op33', 'o' * 33))
        r = lineas_json(hasta_eof(s, 12))
    finally:
        cerrar(s)
    check(len(r) == 1 and r[0].get('error') == 'INVALID_OPERATION',
          f'AC12 operation de 33 bytes: {r}')

    largo = 'a' * 128
    r = pedir(puerto, sobre(largo), 20)
    check(r.get('ok') is True and r.get('request_id') == largo,
          f'AC12 request_id de 128: {r}')
    r = pedir(puerto, sobre('a' * 129), 20)
    check(r.get('ok') is False and r.get('error') == 'INVALID_REQUEST_ID',
          f'AC12 request_id de 129: {r}')

    if puerto_excesivo is not None:
        s = conectar(puerto_excesivo, 40)
        try:
            s.sendall(sobre('tc012-respuesta-grande', 'list', {'limit': 50}))
            r = json.loads(leer_linea(s, 40)[0].decode('utf-8'))
            check(r.get('ok') is False and r.get('error') == 'RESPONSE_TOO_LARGE',
                  f'AC12 respuesta excesiva: {r}')
            s.sendall(sobre('tc012-tras-exceso'))
            r = json.loads(leer_linea(s, 20)[0].decode('utf-8'))
            check(r.get('ok') is True and r.get('result', {}).get('message') == 'pong',
                  f'AC12 ping tras el exceso: {r}')
        finally:
            cerrar(s)
    return 'bordes 16384/16385, operation 32/33 y request_id 128/129; exceso sin cerrar'


class ServidorFalso:
    def __init__(self, constructores):
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.sock.bind(('127.0.0.1', 0))
        self.sock.listen(16)
        self.puerto = self.sock.getsockname()[1]
        self.constructores = list(constructores)
        self.hilo = threading.Thread(target=self._servir, daemon=True)
        self.hilo.start()

    def _servir(self):
        try:
            for constructor in self.constructores:
                try:
                    conexion, _ = self.sock.accept()
                except OSError:
                    return
                conexion.settimeout(15)
                datos = b''
                try:
                    while b'\n' not in datos:
                        parte = conexion.recv(4096)
                        if not parte:
                            break
                        datos += parte
                except OSError:
                    pass
                rid = None
                try:
                    rid = json.loads(datos.split(b'\n', 1)[0].decode('utf-8')).get('request_id')
                except Exception:
                    rid = None
                try:
                    conexion.sendall(constructor(rid))
                except OSError:
                    pass
                finally:
                    try:
                        conexion.close()
                    except OSError:
                        pass
        finally:
            try:
                self.sock.close()
            except OSError:
                pass


def ac13():
    def sobre_falso(rid, **cambios):
        datos = {'version': 1, 'request_id': rid, 'ok': True, 'result': {}}
        datos.update(cambios)
        return json.dumps(datos, separators=(',', ':')).encode() + b'\n'

    constructores = [
        lambda rid: b'',
        lambda rid: json.dumps({'version': 1, 'request_id': rid, 'ok': True,
                                'result': {'pad': 'P' * 262200}},
                               separators=(',', ':')).encode(),
        lambda rid: json.dumps({'version': 1, 'request_id': rid, 'ok': True,
                                'result': {}}, separators=(',', ':')).encode() + b'\x00\n',
        lambda rid: sobre_falso(rid, version=2),
        lambda rid: json.dumps({'version': 1, 'request_id': rid, 'ok': True},
                               separators=(',', ':')).encode() + b'\n',
        lambda rid: json.dumps({'version': 1, 'request_id': rid, 'ok': False},
                               separators=(',', ':')).encode() + b'\n',
        lambda rid: b'{"version":1,"request_id":"tc012-falso",\n',
    ]
    esperados = ['cerró o rechazó la conexión', 'Respuesta demasiado grande', 'byte nulo',
                 'version ausente o distinta de 1', 'result ausente o no es objeto',
                 'error ausente o vacío', 'Respuesta inválida del servidor']
    check(len(constructores) == len(esperados) == 7, 'AC13 la bateria no tiene siete casos')
    falso = ServidorFalso(constructores)
    e = escenario('falso', falso.puerto, con_red=False)
    for esperado in esperados:
        p = cli(e, 'red', 'filter', '127.0.0.1', 'id', '1', code=1, timeout=30)
        salida = p.stdout + p.stderr
        check(esperado in salida, f'AC13 falta el diagnostico "{esperado}": {salida!r}')
        for prohibido in ('json.exception', 'type_error', '[json'):
            check(prohibido not in salida, f'AC13 se filtro "{prohibido}": {salida!r}')
    falso.hilo.join(timeout=10)
    return 'siete respuestas mal formadas con diagnostico propio, codigo 1 y sin trazas JSON'


def ac14(puerto, e=None):
    if e is not None:
        esperar(lambda: all(j.get('status') in TERMINALES for j in trabajos(e)),
                'AC14 quedaron Jobs no terminales antes de la prueba', 30)
        base_timeout = len([x for x in eventos(e) if x.get('message') == 'Solicitud interrumpida'
                            and contexto(x).get('motivo') == 'TIMEOUT_LECTURA'])
    else:
        base_timeout = 0

    s = conectar(puerto, 40)
    try:
        esperadas = []
        lote = b''
        for i in range(1, 21):
            rid = f'tc012-seq-{i:02d}'
            if i % 2:
                lote += sobre(rid)
                esperadas.append((rid, None))
            else:
                lote += sobre(rid, 'submit', {'programa': 'true', 'argumentos': []})
                esperadas.append((rid, 'job'))
        s.sendall(lote)
        pendiente = b''
        def siguiente_linea(timeout=30.0):
            nonlocal pendiente
            s.settimeout(timeout)
            while b'\n' not in pendiente:
                parte = s.recv(4096)
                if not parte:
                    raise EOFError('EOF sin delimitador')
                pendiente += parte
                check(len(pendiente) <= 400000, 'La respuesta excede el tope de lectura')
            linea, pendiente = pendiente.split(b'\n', 1)
            return linea

        ids = set()
        for indice, (rid, tipo) in enumerate(esperadas, 1):
            r = json.loads(siguiente_linea(30).decode('utf-8'))
            check(r.get('ok') is True, f'AC14 respuesta {indice} rechazada: {r}')
            check(r.get('request_id') == rid,
                  f'AC14 orden FIFO roto en {indice}: {r.get("request_id")!r} != {rid!r}')
            if tipo == 'job':
                ids.add(r['result']['job_id'])
        check(len(ids) == 10, f'AC14 los diez submit crearon {len(ids)} Jobs distintos')

        for i in range(5):
            s.sendall(sobre(f'tc012-pausa-{i}'))
            r = json.loads(leer_linea(s, 15)[0].decode('utf-8'))
            check(r.get('ok') is True and r.get('error') != 'REQUEST_TIMEOUT',
                  f'AC14 la transaccion espaciada {i} fallo: {r}')
            if i < 4:
                time.sleep(2.2)
    finally:
        cerrar(s)

    if e is not None:
        nuevos = [x for x in eventos(e) if x.get('message') == 'Solicitud interrumpida'
                  and contexto(x).get('motivo') == 'TIMEOUT_LECTURA']
        check(len(nuevos) == base_timeout,
              'AC14 las pausas de 2,2 s generaron TIMEOUT_LECTURA')

    s = conectar(puerto, 20)
    try:
        s.sendall(b'{"version":1,"request_id":"tc012-control"')
        time.sleep(4.0)
        respuesta = lineas_json(hasta_eof(s, 15))
    finally:
        cerrar(s)
    check(len(respuesta) == 1, f'AC14 control: {respuesta}')
    check(respuesta[0].get('error') == 'REQUEST_TIMEOUT', f'AC14 control: {respuesta[0]}')
    check(respuesta[0].get('request_id') is None,
          'AC14 el control de 4,0 s no emitio request_id nulo')
    if e is not None:
        esperar(lambda: any(x.get('message') == 'Solicitud interrumpida'
                            and contexto(x).get('motivo') == 'TIMEOUT_LECTURA'
                            and contexto(x).get('resultado') == 'SIN_EFECTO'
                            for x in eventos(e)),
                'AC14 el control no dejo SIN_EFECTO/TIMEOUT_LECTURA', 10)

    base_eventos = len(eventos(e)) if e is not None else 0
    s = conectar(puerto, 20)
    try:
        s.sendall(sobre('tc012-fin-final'))
        r = json.loads(leer_linea(s, 15)[0].decode('utf-8'))
        check(r.get('ok') is True, f'AC14 ping final: {r}')
        s.shutdown(socket.SHUT_WR)
    finally:
        cerrar(s)
    if e is not None:
        time.sleep(1.0)
        nuevos = eventos(e)[base_eventos:]
        check(not [x for x in nuevos if x.get('message') in ('Cliente desconectado',
                                                            'Solicitud interrumpida')],
              f'AC14 el FIN final genero un evento anomalo: {nuevos}')
    return '20 transacciones FIFO, pausas de 2,2 s sin corte, control de 4,0 s y FIN limpio'


def ac15(puerto):
    a = conectar(puerto, 25)
    b = conectar(puerto, 25)
    try:
        a.sendall(b'{"version":1,"request_id":"tc012-a-medias"')
        b.sendall(sobre('tc012-b-completo', 'submit', {'programa': 'true', 'argumentos': []}))
        rb = json.loads(leer_linea(b, 20)[0].decode('utf-8'))
        check(rb.get('ok') is True and rb.get('request_id') == 'tc012-b-completo',
              f'AC15 B no fue atendida: {rb}')
        check(rb['result']['job_id'] > 0, 'AC15 B no obtuvo Job')
        a.sendall(b',"operation":"ping","params":{}}\n')
        ra = json.loads(leer_linea(a, 20)[0].decode('utf-8'))
        check(ra.get('ok') is True and ra.get('request_id') == 'tc012-a-medias',
              f'AC15 A no recibio su respuesta: {ra}')
        check(ra.get('result') == {'message': 'pong'}, f'AC15 A: {ra}')
    finally:
        cerrar(a)
        cerrar(b)
    return 'A a medias no bloquea a B y cada respuesta vuelve a su socket'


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
        passed(1, ac1(puerto))
        passed(2, ac2(puerto))
        for n, nombre in ((3, 'list de 40 Jobs leido byte a byte'),
                          (5, 'sobre valido seguido de uno invalido'),
                          (6, 'cortes a mitad de mensaje'),
                          (7, 'RST tras un submit valido'),
                          (8, 'corte del list con respuesta grande'),
                          (9, 'conteo de descriptores y temporales'),
                          (10, 'cupo de 32 conexiones'),
                          (11, 'ventana de avisos de 60 s'),
                          (12, 'bordes de longitud')):
            skip(n, nombre)
        passed(4, ac4(puerto))
        passed(13, ac13())
        passed(14, ac14(puerto))
        passed(15, ac15(puerto))
        omitido = True
        code = 3
    else:
        puerto = puerto_libre()
        principal = escenario('principal', puerto)
        arrancar(principal)
        registro = procesos[-1]

        listado_puerto = puerto_libre(usar_solicitado=False)
        listado = escenario('listado', listado_puerto)
        arrancar(listado)
        print('  Preparando 40 Jobs con argumento de 2000 bytes...')
        crear_jobs(listado_puerto, listado, 40, 2000, 'tc012-listado')

        excesivo_puerto = puerto_libre(usar_solicitado=False)
        excesivo = escenario('excesiva', excesivo_puerto, trabajos=64, cola=64)
        arrancar(excesivo)
        try:
            print('  Preparando 50 Jobs con argumento de 6000 bytes...')
            crear_jobs(excesivo_puerto, excesivo, 50, 6000, 'tc012-exceso')
        except BaseException as exc:
            excesivo_puerto = None
            omitido = True
            print('SKIP: subcaso de respuesta excesiva no preparable:', exc, flush=True)

        passed(1, ac1(puerto))
        passed(2, ac2(puerto, principal))
        passed(3, ac3(listado_puerto, listado))
        passed(4, ac4(puerto))
        passed(5, ac5(puerto, principal))
        passed(6, ac6(puerto, principal))
        passed(7, ac7(puerto, principal))
        passed(8, ac8(listado_puerto, listado))
        passed(9, ac9(puerto, principal, registro))
        passed(10, ac10(puerto, principal))
        passed(11, ac11(puerto, principal))
        if excesivo_puerto is None:
            print('SKIP: AC12 sin el subcaso de respuesta excesiva', flush=True)
        else:
            passed(12, ac12(puerto, principal, excesivo_puerto))
        passed(13, ac13())
        passed(14, ac14(puerto, principal))
        passed(15, ac15(puerto))
        code = 3 if omitido else 0
except OmitidoTC as exc:
    print('SKIP:', exc, flush=True)
    omitido = True
    code = 3
except (EnvironmentErrorTC, PermissionError) as exc:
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
        print('PASS: RF-21 RF-22 RNF-14 RNF-24 TC-012 sin fallos.')
    elif code == 3:
        print('PARCIAL: TC-012 con comprobaciones omitidas.')
    print('Resultado:', code, flush=True)
sys.exit(code)
PY
