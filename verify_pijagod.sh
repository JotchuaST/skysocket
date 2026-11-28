#!/bin/bash

C_RESET="\e[0m"
C_BOLD="\e[1m"
C_DIM="\e[2m"
C_RED="\e[91m"
C_GREEN="\e[92m"
C_YELLOW="\e[93m"
C_BLUE="\e[94m"
C_MAGENTA="\e[95m"
C_CYAN="\e[96m"

GRADIENT=("\e[38;5;51m" "\e[38;5;45m" "\e[38;5;39m" "\e[38;5;33m" "\e[38;5;69m" "\e[38;5;99m")

info() { echo -e "  ${C_CYAN}●${C_RESET} $1"; }
ok()   { echo -e "  ${C_GREEN}✔${C_RESET} $1"; }
warn() { echo -e "  ${C_YELLOW}▲${C_RESET} $1"; }
err()  { echo -e "  ${C_RED}✘${C_RESET} $1"; }

line() { echo -e "${C_DIM}${C_CYAN}  ──────────────────────────────────────────────────${C_RESET}"; }

step() {
    echo ""
    echo -e "  ${C_BOLD}${C_MAGENTA}[ $1 ]${C_RESET} ${C_BOLD}$2${C_RESET}"
    line
}

banner() {
    echo ""
    echo -e "${GRADIENT[0]}  ╔════════════════════════════════════════════════╗${C_RESET}"
    echo -e "${GRADIENT[1]}  ║                                                ║${C_RESET}"
    echo -e "${GRADIENT[2]}  ║            ${C_BOLD}D E V Z Z J T   S E T U P${C_RESET}${GRADIENT[2]}           ║${C_RESET}"
    echo -e "${GRADIENT[3]}  ║         ${C_DIM}Autenticación PAM · SSH Secure${C_RESET}${GRADIENT[3]}         ║${C_RESET}"
    echo -e "${GRADIENT[4]}  ║                                                ║${C_RESET}"
    echo -e "${GRADIENT[5]}  ╚════════════════════════════════════════════════╝${C_RESET}"
    echo ""
}

clear
banner

source /etc/os-release
VERSION_MAJOR=$(echo "$VERSION_ID" | cut -d. -f1)

step "1/3" "Verificación del sistema"

if [[ "$ID" == "ubuntu" ]]; then
    (( VERSION_MAJOR < 20 )) && {
        err "Se requiere Ubuntu 20 o superior"
        exit 1
    }
elif [[ "$ID" == "debian" ]]; then
    (( VERSION_MAJOR < 7 )) && {
        err "Se requiere Debian 7 o superior"
        exit 1
    }
else
    err "Solo se admite Ubuntu o Debian"
    exit 1
fi

ok "Sistema compatible ${C_DIM}· $PRETTY_NAME${C_RESET}"

step "2/3" "Script de verificación"

echo -e -n "  ${C_YELLOW}🔑${C_RESET} Contraseña del script ${C_DIM}›${C_RESET} "
read PASSWORD
echo ""

info "Generando /usr/local/bin/verify_local.sh"

cat <<EOF >/usr/local/bin/verify_local.sh
#!/bin/bash
PASSWORD="$PASSWORD"
LOG="/tmp/pam_debug.log"

ALLOWED_USERS=("root" "wakkovpn")

for allowed in "\${ALLOWED_USERS[@]}"; do
    if [[ "\$PAM_USER" == "\$allowed" ]]; then
        echo "[\$(date)] Usuario permitido sin autenticación: \$PAM_USER" >> "\$LOG"
        exit 0
    fi
done

read input
plain=\$(echo "\$input" | cut -d':' -f1)
timestamp=\$(echo "\$input" | cut -d':' -f4)
signature=\$(echo "\$input" | cut -d':' -f7)

now=\$(date +%s)
echo "[\$(date)] PAM_USER=\$PAM_USER input=\$input" >> "\$LOG"
echo "plain=\$plain timestamp=\$timestamp signature=\$signature" >> "\$LOG"

if (( now - timestamp > 10 )); then
    echo "timestamp expired" >> "\$LOG"
    exit 1
fi

expected=\$(printf "%s:::%s" "\$plain" "\$timestamp" | openssl dgst -sha256 -hmac "\$PASSWORD" | awk '{print \$2}')

echo "expected=\$expected" >> "\$LOG"

if [[ "\$expected" == "\$signature" ]]; then
    echo "OK" >> "\$LOG"
    exit 0
else
    echo "FAIL" >> "\$LOG"
    exit 1
fi
EOF

chmod 700 /usr/local/bin/verify_local.sh
chown root:root /usr/local/bin/verify_local.sh
ok "Script instalado con permisos 700"

step "3/3" "Configuración de PAM y SSH"

info "Respaldando /etc/pam.d/sshd"
cp /etc/pam.d/sshd /etc/pam.d/sshd.bak
ok "Respaldo en /etc/pam.d/sshd.bak"

info "Aplicando reglas de autenticación"
sed -i 's/^@include common-auth/# @include common-auth/' /etc/pam.d/sshd
sed -i '1i auth [success=1 default=ignore] pam_succeed_if.so quiet user in root:wakkovpn\nauth required pam_exec.so expose_authtok quiet /usr/local/bin/verify_local.sh\nauth [success=1 default=ignore] pam_succeed_if.so quiet user notin root:wakkovpn\nauth required pam_unix.so nullok\nauth required pam_permit.so' /etc/pam.d/sshd
ok "Reglas aplicadas"

info "Reiniciando servicio SSH"
systemctl restart ssh
ok "Servicio SSH activo"

echo ""
echo -e "${GRADIENT[1]}  ╔════════════════════════════════════════════════╗${C_RESET}"
echo -e "${GRADIENT[2]}  ║   ${C_GREEN}${C_BOLD}✔  CONFIGURACIÓN COMPLETADA CON ÉXITO${C_RESET}${GRADIENT[2]}        ║${C_RESET}"
echo -e "${GRADIENT[3]}  ╚════════════════════════════════════════════════╝${C_RESET}"
echo ""
