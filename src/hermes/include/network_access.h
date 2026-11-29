#pragma once
#include <string>
#include <vector>

namespace hermes {
// Una IP sin prefijo equivale a /32. Solo admite subredes completas de
// loopback, RFC1918 y espacio compartido 100.64/10 usado por algunas VPN.
// Las direcciones individuales (/32) deben pertenecer a esos mismos espacios.
bool reglaRedValida(const std::string& regla);
bool origenRedPermitido(const std::string& origen,
                        const std::vector<std::string>& reglas);
}
