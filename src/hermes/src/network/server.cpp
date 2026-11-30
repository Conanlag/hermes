#include "network.h"
#include "network_status.h"
#include "config.h"
#include "network_access.h"
#include "network_protocol.h"
#include "scheduler.h"
#include "event_log.h"
#include <array>
#include <chrono>
#include <memory>
#include <vector>
#include <algorithm>

#include <arpa/inet.h>
#include <cerrno>
#include <csignal>
#include <cstring>
#include <iostream>
#include <poll.h>
#include <stdexcept>
#include <sys/socket.h>
#include <unistd.h>

namespace {
volatile std::sig_atomic_t detener = 0;
void solicitarCierre(int) { detener = 1; }

class Descriptor {
public:
    explicit Descriptor(int valor) : valor(valor) {}
    ~Descriptor() { if (valor >= 0) close(valor); }
    Descriptor(const Descriptor&) = delete;
    Descriptor& operator=(const Descriptor&) = delete;
    int valor;
};

class Senales {
public:
    Senales() {
        struct sigaction accion{};
        accion.sa_handler = solicitarCierre;
        sigemptyset(&accion.sa_mask);
        if (sigaction(SIGINT, &accion, &anteriorInt) == -1)
            throw std::runtime_error("No se pudo instalar SIGINT");
        if (sigaction(SIGTERM, &accion, &anteriorTerm) == -1) {
            sigaction(SIGINT, &anteriorInt, nullptr);
            throw std::runtime_error("No se pudo instalar SIGTERM");
        }
        struct sigaction ignorar{};
        ignorar.sa_handler = SIG_IGN;
        sigemptyset(&ignorar.sa_mask);
        if (sigaction(SIGPIPE, &ignorar, &anteriorPipe) == -1) {
            sigaction(SIGINT, &anteriorInt, nullptr);
            sigaction(SIGTERM, &anteriorTerm, nullptr);
            throw std::runtime_error("No se pudo instalar SIGPIPE");
        }
    }
    ~Senales() {
        sigaction(SIGINT, &anteriorInt, nullptr);
        sigaction(SIGTERM, &anteriorTerm, nullptr);
        sigaction(SIGPIPE, &anteriorPipe, nullptr);
    }
private:
    struct sigaction anteriorInt{}, anteriorTerm{}, anteriorPipe{};
};

void fallo(const char* operacion) {
    throw std::runtime_error(std::string(operacion) + ": " + std::strerror(errno));
}

using Reloj = std::chrono::steady_clock;

// Motivo de cierre de un cliente. Solo los motivos anómalos llegan a la
// bitácora: el cierre normal tras entregar la respuesta no se registra.
enum class Motivo : std::size_t {
    CierreNormal = 0,
    FinSinMensaje,
    TimeoutLectura,
    TimeoutEscritura,
    ErrorLectura,
    ErrorEscritura,
    ErrorSocket,
    ErrorInterno,
    OrigenRechazado,
    CupoExcedido,
    Total
};

constexpr std::size_t TOTAL_MOTIVOS = static_cast<std::size_t>(Motivo::Total);

const char* textoMotivo(Motivo motivo) {
    switch (motivo) {
        case Motivo::FinSinMensaje: return "FIN_SIN_MENSAJE";
        case Motivo::TimeoutLectura: return "TIMEOUT_LECTURA";
        case Motivo::TimeoutEscritura: return "TIMEOUT_ESCRITURA";
        case Motivo::ErrorLectura: return "ERROR_LECTURA";
        case Motivo::ErrorEscritura: return "ERROR_ESCRITURA";
        case Motivo::ErrorSocket: return "ERROR_SOCKET";
        case Motivo::ErrorInterno: return "ERROR_INTERNO";
        case Motivo::OrigenRechazado: return "ORIGEN_RECHAZADO";
        case Motivo::CupoExcedido: return "CUPO_EXCEDIDO";
        default: return "CIERRE_NORMAL";
    }
}

// Un aviso por motivo cada 60 s: EventLog hace open+flock+write+fsync+close
// por evento y el hilo de red no puede pagar ese coste por conexión rechazada.
bool avisoPermitido(Motivo motivo) {
    static std::array<Reloj::time_point, TOTAL_MOTIVOS> ultimo{};
    static std::array<bool, TOTAL_MOTIVOS> usado{};
    if (motivo == Motivo::CierreNormal) return false;
    const auto indice = static_cast<std::size_t>(motivo);
    const auto ahora = Reloj::now();
    if (usado[indice] && ahora - ultimo[indice] < std::chrono::seconds(60)) return false;
    usado[indice] = true;
    ultimo[indice] = ahora;
    return true;
}

// RNF-14: ventana de 60 s por código de rechazo. El primer rechazo de cada
// código siempre se registra, de modo que el diagnóstico real no se pierde.
// Un código ausente de la tabla se registra siempre: lo genera el servidor y
// no procede del cliente, así que no puede usarse para saturar la bitácora.
bool rechazoPermitido(const std::string& codigo) {
    static constexpr std::array<const char*, 12> CODIGOS{{
        "MESSAGE_TOO_LARGE", "NUL_BYTE", "INVALID_UTF8", "TOO_DEEP", "INVALID_JSON",
        "INVALID_REQUEST", "INVALID_REQUEST_ID", "INVALID_VERSION", "UNSUPPORTED_VERSION",
        "INVALID_OPERATION", "INVALID_PARAMS", "UNKNOWN_OPERATION"
    }};
    static std::array<Reloj::time_point, CODIGOS.size()> ultimo{};
    static std::array<bool, CODIGOS.size()> usado{};
    for (std::size_t indice = 0; indice < CODIGOS.size(); ++indice) {
        if (codigo != CODIGOS[indice]) continue;
        const auto ahora = Reloj::now();
        if (usado[indice] && ahora - ultimo[indice] < std::chrono::seconds(60)) return false;
        usado[indice] = true;
        ultimo[indice] = ahora;
        return true;
    }
    return true;
}
}

namespace hermes {
int iniciarServidorRed() {
    try {
        const auto config = cargarConfiguracion();
        if (!config.reglasRedValidas)
            throw std::runtime_error("redes_permitidas inválida; corrija config.json antes de iniciar");
        const auto remota = cargarConfiguracionRemota();
        if (remota.habilitada) {
            // Antes de abrir sockets: el daemon no debe heredar conexiones TCP.
            iniciarSchedulerSiNecesario(config.trabajosMaximos);
        }
        sockaddr_in direccion{};
        direccion.sin_family = AF_INET;
        direccion.sin_port = htons(static_cast<unsigned short>(config.puerto));
        if (inet_pton(AF_INET, config.interfaz.c_str(), &direccion.sin_addr) != 1)
            throw std::runtime_error("Interfaz IPv4 inválida");

        Descriptor servidor(socket(AF_INET, SOCK_STREAM | SOCK_CLOEXEC | SOCK_NONBLOCK, 0));
        if (servidor.valor == -1) fallo("socket");
        int reutilizar = 1;
        if (setsockopt(servidor.valor, SOL_SOCKET, SO_REUSEADDR,
                       &reutilizar, sizeof(reutilizar)) == -1) fallo("setsockopt");
        if (bind(servidor.valor, reinterpret_cast<sockaddr*>(&direccion), sizeof(direccion)) == -1)
            fallo("No se pudo escuchar en la interfaz y puerto configurados");
        if (listen(servidor.valor, 10) == -1) fallo("listen");

        RegistroServidorRed registro(config.interfaz, config.puerto);

        detener = 0;
        Senales senales;
        std::cout << "Hermes Red escuchando en " << config.interfaz << ':' << config.puerto
                  << " (primer plano; Ctrl+C para detener)" << std::endl;
        struct Cliente {
            explicit Cliente(int fd) : socket(fd), limite(Reloj::now() + std::chrono::seconds(3)) {}
            Descriptor socket;
            short esperado = POLLIN;
            std::string identidad;
            std::string ip;
            const PermisosRemotos* permisos = nullptr;
            std::string entrada, salida;
            std::size_t enviado = 0;
            Reloj::time_point limite;
            bool cerrado = false;
            // RNF-24: la respuesta se entrega y la conexión se cierra; un
            // rechazo de framing o de validación sí cierra el descriptor.
            bool cerrarTrasEnviar = false;
            // RNF-24: bytes de la transacción en curso. Se mide aquí y no con
            // `entrada.size()` porque los bytes ya consumidos se descartan y
            // RF-28 debe documentar igual el desenlace de la última solicitud.
            std::size_t bytesSolicitud = 0;
            Motivo motivo = Motivo::CierreNormal;
            // RF-28: desenlace de la solicitud en curso o de la última
            // atendida en esta conexión.
            DetalleSolicitud detalle;
        };
        std::vector<std::unique_ptr<Cliente>> clientes;
        while (!detener) {
            std::vector<pollfd> eventos{{servidor.valor, POLLIN, 0}};
            for (const auto& cliente : clientes)
                eventos.push_back({cliente->socket.valor,
                    cliente->esperado, 0});
            const int resultado = poll(eventos.data(), eventos.size(), 100);
            if (resultado < 0) {
                if (errno == EINTR) continue;
                fallo("poll");
            }
            if (detener) break;
            if (eventos[0].revents & (POLLERR | POLLHUP | POLLNVAL))
                throw std::runtime_error("Error en el socket de escucha");
            auto responder = [](Cliente& cliente, std::string respuesta) {
                cliente.salida = std::move(respuesta);
                cliente.enviado = 0;
                cliente.esperado = POLLOUT;
                cliente.limite = Reloj::now() + std::chrono::seconds(3);
            };
            // Error de cortesía: un solo intento de escritura y cierre inmediato.
            // Retener el descriptor esperando POLLOUT de un par desconectado agota
            // el cupo sin beneficio: el cliente oficial no interpreta
            // request_id: null (protocol.cpp:9 vs client.cpp:178).
            auto despedida = [](Cliente& cliente, const char* codigo, Motivo motivo) {
                cliente.salida = errorProtocolo(codigo);
                cliente.enviado = 0;
                if (!cliente.salida.empty())
                    (void)send(cliente.socket.valor, cliente.salida.data(),
                               cliente.salida.size(), MSG_NOSIGNAL);
                cliente.motivo = motivo;
                cliente.cerrado = true;
            };
            // RNF-14: documenta el rechazo de protocolo en el momento en que se
            // produce, no al cerrar la conexión.
            auto registrarRechazo = [](const Cliente& cliente, unsigned bytes) noexcept {
                try {
                    if (!rechazoPermitido(cliente.detalle.error)) return;
                    nlohmann::json contexto{
                        {"ip", cliente.ip},
                        {"identidad", cliente.identidad},
                        {"codigo", cliente.detalle.error},
                        {"bytes_recibidos", bytes},
                        {"motivo", textoMotivo(cliente.motivo)}
                    };
                    (void)EventLog::log_event_system(EventLevel::WARN, "Mensaje rechazado", contexto);
                } catch (...) {
                    // El registro nunca puede tumbar el hilo de red.
                }
            };
            // RF-28: la ventana de 60 s solo amortigua el ruido previo al
            // protocolo (sin bytes recibidos). Toda solicitud que empezó a
            // recibirse se documenta siempre con su desenlace.
            auto registrar = [](const Cliente& cliente) {
                try {
                    // RNF-14: el rechazo de protocolo ya quedó documentado como
                    // "Mensaje rechazado"; no se duplica aquí.
                    if (cliente.detalle.formatoInvalido) return;
                    if (cliente.motivo == Motivo::CierreNormal) return;
                    // RNF-24: los bytes se cuentan por transacción; el búfer
                    // descarta lo ya consumido.
                    const auto bytes = cliente.bytesSolicitud;
                    if (!cliente.detalle.procesada && bytes == 0) {
                        if (!avisoPermitido(cliente.motivo)) return;
                        (void)EventLog::log_event_system(EventLevel::WARN, "Cliente desconectado", {
                            {"ip", cliente.ip},
                            {"motivo", textoMotivo(cliente.motivo)},
                            {"bytes_recibidos", bytes}
                        });
                        return;
                    }
                    nlohmann::json contexto{
                        {"ip", cliente.ip},
                        {"motivo", textoMotivo(cliente.motivo)},
                        {"resultado", !cliente.detalle.procesada
                            ? "SIN_EFECTO"
                            : (cliente.detalle.aceptada ? "ACEPTADA" : "RECHAZADA")},
                        {"bytes_recibidos", bytes}
                    };
                    if (!cliente.detalle.operacion.empty()) contexto["operacion"] = cliente.detalle.operacion;
                    if (!cliente.detalle.requestId.empty()) contexto["request_id"] = cliente.detalle.requestId;
                    if (!cliente.identidad.empty()) contexto["identidad"] = cliente.identidad;
                    if (cliente.detalle.jobId != 0) contexto["job_id"] = cliente.detalle.jobId;
                    if (!cliente.detalle.error.empty()) contexto["error"] = cliente.detalle.error;
                    (void)EventLog::log_event_system(EventLevel::WARN, "Solicitud interrumpida", contexto);
                } catch (...) {
                    // El registro nunca puede tumbar el hilo de red.
                }
            };
            // RNF-24: atiende todas las solicitudes completas que ya estén en
            // `entrada`, en orden FIFO y de una en una: mientras haya una
            // respuesta pendiente no se consume el mensaje siguiente, lo que
            // impide que una ráfaga encolada desborde la memoria.
            auto atenderPendientes = [&](Cliente& cliente) {
                bool progreso = false;
                while (!detener && !cliente.cerrado && cliente.salida.empty()) {
                    const auto fin = cliente.entrada.find('\n');
                    if (fin == std::string::npos) {
                        // Mensaje incompleto: solo es un error si ya superó el
                        // tope sin delimitador (RNF-14).
                        if (cliente.entrada.size() <= static_cast<std::size_t>(MAX_MENSAJE_RED))
                            break;
                        cliente.detalle.procesada = true;
                        cliente.detalle.formatoInvalido = true;
                        cliente.detalle.error = "MESSAGE_TOO_LARGE";
                        registrarRechazo(cliente, cliente.bytesSolicitud);
                        responder(cliente, errorProtocolo("MESSAGE_TOO_LARGE"));
                        cliente.cerrarTrasEnviar = true;
                        cliente.entrada.clear();
                        progreso = true;
                        break;
                    }
                    // RNF-24: el límite se aplica al mensaje, no al búfer: un
                    // flujo con varias solicitudes encadenadas puede superar
                    // el tope en total sin que ninguna lo supere por separado.
                    if (static_cast<std::size_t>(fin) > static_cast<std::size_t>(MAX_MENSAJE_RED)) {
                        cliente.detalle.procesada = true;
                        cliente.detalle.formatoInvalido = true;
                        cliente.detalle.error = "MESSAGE_TOO_LARGE";
                        registrarRechazo(cliente, cliente.bytesSolicitud);
                        responder(cliente, errorProtocolo("MESSAGE_TOO_LARGE"));
                        cliente.cerrarTrasEnviar = true;
                        cliente.entrada.clear();
                        progreso = true;
                        break;
                    }
                    if (detener) break;
                    DetalleSolicitud detalle;
                    auto respuesta = procesarSolicitudRedDetallada(
                        cliente.entrada.substr(0, fin), cliente.identidad,
                        cliente.permisos, detalle);
                    // Consumido el mensaje, los bytes posteriores al delimitador
                    // siguen en `entrada` para la siguiente solicitud.
                    cliente.entrada.erase(0, fin + 1);
                    cliente.detalle = std::move(detalle);
                    // RNF-14: un rechazo se documenta y cierra la conexión para
                    // que el flujo no quede desincronizado.
                    const bool rechazada = cliente.detalle.formatoInvalido;
                    if (rechazada) registrarRechazo(cliente, cliente.bytesSolicitud);
                    responder(cliente, std::move(respuesta));
                    cliente.cerrarTrasEnviar = rechazada;
                    // Los bytes posteriores al delimitador pertenecen a la
                    // solicitud siguiente: su transacción empieza aquí y no
                    // hereda el desenlace de la anterior. En un rechazo no
                    // importa, porque la conexión se cierra.
                    if (!rechazada && !cliente.entrada.empty()) {
                        cliente.detalle = DetalleSolicitud{};
                        cliente.bytesSolicitud = cliente.entrada.size();
                    }
                    progreso = true;
                }
                return progreso;
            };
            auto leer = [&](Cliente& cliente, bool errorTerminal) {
                char buffer[4096];
                const auto leidos = recv(cliente.socket.valor, buffer, sizeof(buffer), 0);
                if (leidos > 0) {
                    // RNF-24: una transacción empieza cuando el búfer está
                    // vacío; así RF-28 no mezcla el desenlace de dos solicitudes.
                    if (cliente.entrada.empty()) cliente.detalle = DetalleSolicitud{};
                    cliente.entrada.append(buffer, static_cast<std::size_t>(leidos));
                    cliente.bytesSolicitud = cliente.entrada.size();
                    // RNF-24: el plazo protege la inactividad, no el tiempo
                    // total desde `accept`. Un mensaje fragmentado que avanza
                    // nunca se corta a mitad.
                    cliente.limite = Reloj::now() + std::chrono::seconds(3);
                    return true;
                }
                if (leidos == 0) {
                    // RNF-24: FIN con el flujo sincronizado es un cierre normal.
                    // Un cliente que terminó su solicitud y se despide no
                    // produce INCOMPLETE_MESSAGE ni un cierre anómalo.
                    if (cliente.entrada.empty() && cliente.detalle.procesada) {
                        cliente.cerrado = true;
                        return false;
                    }
                    despedida(cliente, "INCOMPLETE_MESSAGE", Motivo::FinSinMensaje);
                    return false;
                }
                if (errno != EINTR && errno != EAGAIN && errno != EWOULDBLOCK) {
                    cliente.motivo = errorTerminal ? Motivo::ErrorSocket : Motivo::ErrorLectura;
                    cliente.cerrado = true;
                }
                return false;
            };
            auto escribir = [&](Cliente& cliente) {
                const auto enviados = send(cliente.socket.valor,
                    cliente.salida.data() + cliente.enviado,
                    cliente.salida.size() - cliente.enviado, MSG_NOSIGNAL);
                if (enviados <= 0) {
                    if (enviados < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK))
                        return false;
                    cliente.motivo = Motivo::ErrorEscritura;
                    cliente.cerrado = true;
                    return false;
                }
                cliente.enviado += static_cast<std::size_t>(enviados);
                if (cliente.enviado < cliente.salida.size()) return false;
                // RNF-24: respuesta entregada. Un rechazo cierra; una solicitud
                // aceptada deja la conexión lista para la siguiente.
                if (cliente.cerrarTrasEnviar) {
                    cliente.cerrado = true;
                    return true;
                }
                cliente.salida.clear();
                cliente.enviado = 0;
                cliente.esperado = POLLIN;
                cliente.limite = Reloj::now() + std::chrono::seconds(3);
                return true;
            };
            for (std::size_t i = 0; i < clientes.size(); ++i) {
                if (detener) break;
                auto& cliente = *clientes[i];
                const auto evento = eventos[i + 1].revents;
                // Un fallo al atender a un cliente nunca puede terminar el
                // servicio: se cierra ese cliente y se sigue con el resto.
                try {
                    const bool errorTerminal = (evento & (POLLERR | POLLNVAL)) != 0;
                    const bool colgado = (evento & POLLHUP) != 0;
                    // RNF-24: una conexión puede atender varias solicitudes
                    // seguidas. El bucle alterna lectura, atención y escritura
                    // mientras haya progreso inmediato; los bytes que llegan
                    // encadenados se consumen sin volver a esperar a poll.
                    bool leido = false;
                    bool avanzar = true;
                    while (avanzar && !cliente.cerrado) {
                        avanzar = false;
                        if (cliente.salida.empty()) {
                            // RF-28: los bytes que llegaron antes del corte se
                            // atienden primero. Clasificar el cierre antes de
                            // leer perdía el desenlace de solicitudes ya
                            // completas (RST tras enviar).
                            if (!leido && (evento & (cliente.esperado | POLLHUP | POLLERR))) {
                                leido = true;
                                avanzar = leer(cliente, errorTerminal);
                            }
                            if (!cliente.cerrado && atenderPendientes(cliente)) avanzar = true;
                        } else if (evento & cliente.esperado) {
                            avanzar = escribir(cliente);
                        }
                    }
                    if (!cliente.cerrado && errorTerminal) {
                        cliente.motivo = Motivo::ErrorSocket;
                        cliente.cerrado = true;
                    }
                    // Hang up con respuesta pendiente: ya no hay par que lea.
                    if (!cliente.cerrado && colgado && !cliente.salida.empty()) {
                        cliente.motivo = Motivo::ErrorEscritura;
                        cliente.cerrado = true;
                    }
                    if (!cliente.cerrado && Reloj::now() >= cliente.limite) {
                        if (cliente.salida.empty())
                            despedida(cliente, "REQUEST_TIMEOUT", Motivo::TimeoutLectura);
                        else {
                            cliente.motivo = Motivo::TimeoutEscritura;
                            cliente.cerrado = true;
                        }
                    }
                } catch (const std::exception& error) {
                    EventLog::log_event_system(EventLevel::ERROR, "Error interno al procesar cliente", {
                        {"ip", cliente.ip}, {"detalle", detalleSeguro(error)}
                    });
                    cliente.motivo = Motivo::ErrorInterno;
                    cliente.cerrado = true;
                } catch (...) {
                    EventLog::log_event_system(EventLevel::ERROR, "Error interno al procesar cliente", {
                        {"ip", cliente.ip}
                    });
                    cliente.motivo = Motivo::ErrorInterno;
                    cliente.cerrado = true;
                }
            }
            if (detener) break;
            for (const auto& cliente : clientes) registrar(*cliente);
            clientes.erase(std::remove_if(clientes.begin(), clientes.end(),
                [](const auto& cliente) { return cliente->cerrado; }), clientes.end());
            if (eventos[0].revents & POLLIN) {
                sockaddr_in origen{};
                socklen_t longitud = sizeof(origen);
                Descriptor conexion(accept4(servidor.valor, reinterpret_cast<sockaddr*>(&origen),
                                           &longitud, SOCK_CLOEXEC | SOCK_NONBLOCK));
                if (conexion.valor < 0) {
                    if (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK || errno == ECONNABORTED)
                        continue;
                    fallo("accept");
                }
                char ip[INET_ADDRSTRLEN]{};
                if (!inet_ntop(AF_INET, &origen.sin_addr, ip, sizeof(ip)))
                    continue;
                if (!origenRedPermitido(ip, config.redesPermitidas)) {
                    if (avisoPermitido(Motivo::OrigenRechazado))
                        EventLog::log_event_system(EventLevel::WARN, "Conexión rechazada", {
                            {"ip", ip}, {"motivo", textoMotivo(Motivo::OrigenRechazado)}
                        });
                    continue;
                }
                if (clientes.size() >= 32) {
                    if (avisoPermitido(Motivo::CupoExcedido))
                        EventLog::log_event_system(EventLevel::WARN, "Conexión rechazada", {
                            {"ip", ip}, {"motivo", textoMotivo(Motivo::CupoExcedido)}
                        });
                    continue;
                }
                auto cliente = std::make_unique<Cliente>(conexion.valor);
                conexion.valor = -1;
                cliente->ip = ip;
                if (remota.habilitada) {
                    const auto identidad = remota.identidades.find(ip);
                    if (identidad != remota.identidades.end()) {
                        cliente->identidad = "tcp-" + remota.ambitosTrabajos.at(identidad->second);
                        cliente->permisos = &remota.clientes.at(identidad->second);
                    }
                }
                clientes.push_back(std::move(cliente));
            }
        }
        EventLog::log_event_system(EventLevel::INFO, "Hermes Red detenido", {
            {"puerto", config.puerto}
        });
        std::cout << "Hermes Red detenido" << std::endl;
        return 0;
    } catch (const std::exception& e) {
        std::cerr << "No se pudo iniciar o mantener Hermes Red: " << detalleSeguro(e) << '\n';
        return 1;
    }
}
}
