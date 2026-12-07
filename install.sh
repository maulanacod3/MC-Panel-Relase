#!/usr/bin/env bash
# ==============================================================================
# MC-Panel (MCode Server & App Control Panel) Universal Installer
# Supported OS: 
#   - Ubuntu 20.04 / 22.04 / 24.04
#   - Debian 10 / 11 / 12
#   - AlmaLinux 8 / 9
#   - Rocky Linux 8 / 9
#   - CentOS 7 / 8 / 9 Stream & RHEL 8 / 9
# ==============================================================================
set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${CYAN}======================================================${NC}"
echo -e "${GREEN}${BOLD} 🚀 Installing MC-Panel Universal Server Manager ${NC}"
echo -e "${CYAN}======================================================${NC}"

if [ "$(id -u)" -ne 0 ]; then
    echo -e "${RED}[ERROR] Installer must be run as root (sudo).${NC}"
    exit 1
fi

# Options / Flags
INSTALL_MYSQL=${INSTALL_MYSQL:-true}
INSTALL_PHP=${INSTALL_PHP:-true}
MC_PANEL_PORT=${MC_PANEL_PORT:-9090}
MC_PANEL_ADMIN_USER=${MC_PANEL_ADMIN_USER:-admin}
MC_PANEL_ADMIN_PASS=${MC_PANEL_ADMIN_PASS:-admin123}
RESET_ADMIN=${RESET_ADMIN:-false}

for arg in "$@"; do
    case "$arg" in
        --no-mysql|--without-mysql)
            INSTALL_MYSQL=false
            ;;
        --with-mysql)
            INSTALL_MYSQL=true
            ;;
        --no-php|--without-php)
            INSTALL_PHP=false
            ;;
        --with-php)
            INSTALL_PHP=true
            ;;
        --dedicated-cbt)
            INSTALL_MYSQL=false
            INSTALL_PHP=false
            ;;
        --port=*)
            MC_PANEL_PORT="${arg#*=}"
            ;;
        --admin-user=*)
            MC_PANEL_ADMIN_USER="${arg#*=}"
            ;;
        --admin-pass=*)
            MC_PANEL_ADMIN_PASS="${arg#*=}"
            ;;
        --reset-admin)
            RESET_ADMIN=true
            ;;
    esac
done

# Detect Operating System Family
OS_FAMILY=""
OS_NAME=""
if [ -f /etc/os-release ]; then
    . /etc/os-release
    OS_NAME="$NAME $VERSION_ID"
    case "$ID" in
        ubuntu|debian|linuxmint|pop)
            OS_FAMILY="debian"
            ;;
        almalinux|rocky|centos|rhel|ol|fedora)
            OS_FAMILY="rhel"
            ;;
        *)
            if [[ "$ID_LIKE" =~ (debian|ubuntu) ]]; then
                OS_FAMILY="debian"
            elif [[ "$ID_LIKE" =~ (rhel|fedora|centos) ]]; then
                OS_FAMILY="rhel"
            else
                OS_FAMILY="unknown"
            fi
            ;;
    esac
else
    echo -e "${RED}[ERROR] Unable to detect OS from /etc/os-release.${NC}"
    exit 1
fi

echo -e "${CYAN}[*] Detected OS   : ${GREEN}${OS_NAME} (${OS_FAMILY})${NC}"
MYSQL_STATUS="${YELLOW}No (Skipped by option)${NC}"
if [ "$INSTALL_MYSQL" = "true" ]; then
    MYSQL_STATUS="${GREEN}Yes (Default)${NC}"
fi
PHP_STATUS="${YELLOW}No (Dedicated CBT mode)${NC}"
if [ "$INSTALL_PHP" = "true" ]; then
    PHP_STATUS="${GREEN}Yes (Default)${NC}"
fi
echo -e "${CYAN}[*] Install MySQL : ${MYSQL_STATUS}${NC}"
echo -e "${CYAN}[*] Install PHP   : ${PHP_STATUS}${NC}"
echo -e "${CYAN}[*] Panel Port    : ${GREEN}${MC_PANEL_PORT}${NC}"

echo -e "${YELLOW}[1/5] Updating system packages & installing core stacks...${NC}"

if [ "$OS_FAMILY" = "debian" ]; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y

    MYSQL_PKGS=""
    if [ "$INSTALL_MYSQL" = "true" ]; then
        # Detect available MySQL/MariaDB package
        MYSQL_PKG="default-mysql-server"
        if apt-cache show default-mysql-server >/dev/null 2>&1; then
            MYSQL_PKG="default-mysql-server"
        elif apt-cache show mariadb-server >/dev/null 2>&1; then
            MYSQL_PKG="mariadb-server"
        elif apt-cache show mysql-server >/dev/null 2>&1; then
            MYSQL_PKG="mysql-server"
        fi
        MYSQL_PKGS="${MYSQL_PKG}"
        echo -e "MySQL/MariaDB will be installed (${GREEN}${MYSQL_PKG}${NC})."
    else
        echo -e "${YELLOW}[!] Skipping MySQL/MariaDB installation (user option: --no-mysql / INSTALL_MYSQL=false).${NC}"
    fi

    PHP_PKGS=""
    PHP_CORE_PKGS=""
    if [ "$INSTALL_PHP" = "true" ]; then
        PHP_PKGS="php-fpm php-cli php-mysql php-pgsql php-mbstring php-xml php-curl php-zip php-bcmath php-gd php-sqlite3"
        PHP_CORE_PKGS="php-fpm php-cli php-mysql php-pgsql php-mbstring"
    else
        echo -e "${YELLOW}[!] Skipping PHP-FPM installation (user option: --no-php / Dedicated CBT mode).${NC}"
    fi

    echo -e "Installing Debian/Ubuntu packages..."
    apt-get install -y curl wget git unzip openssl nginx certbot python3-certbot-nginx ufw postgresql postgresql-contrib ${MYSQL_PKGS} ${PHP_PKGS} || {
        echo -e "${YELLOW}Retrying with essential packages...${NC}"
        apt-get install -y curl wget git unzip openssl nginx certbot ufw postgresql ${MYSQL_PKGS} ${PHP_CORE_PKGS}
    }

elif [ "$OS_FAMILY" = "rhel" ]; then
    PKG_MGR="dnf"
    if ! command -v dnf >/dev/null 2>&1; then
        PKG_MGR="yum"
    fi

    echo -e "Enabling EPEL repository on ${OS_NAME}..."
    $PKG_MGR install -y epel-release || true
    $PKG_MGR update -y --skip-broken || true

    RHEL_MYSQL_PKGS=""
    if [ "$INSTALL_MYSQL" = "true" ]; then
        RHEL_MYSQL_PKGS="mariadb-server mariadb"
        echo -e "MySQL/MariaDB will be installed (${GREEN}mariadb-server${NC})."
    else
        echo -e "${YELLOW}[!] Skipping MariaDB installation (user option: --no-mysql / INSTALL_MYSQL=false).${NC}"
    fi

    RHEL_PHP_PKGS=""
    RHEL_PHP_CORE_PKGS=""
    if [ "$INSTALL_PHP" = "true" ]; then
        RHEL_PHP_PKGS="php-fpm php-cli php-mysqlnd php-pgsql php-mbstring php-xml php-gd php-bcmath php-zip php-json php-pdo"
        RHEL_PHP_CORE_PKGS="php-fpm php-cli php-mysqlnd php-pgsql"
    else
        echo -e "${YELLOW}[!] Skipping PHP-FPM installation (user option: --no-php / Dedicated CBT mode).${NC}"
    fi

    echo -e "Installing RHEL/AlmaLinux packages via ${PKG_MGR}..."
    $PKG_MGR install -y curl wget git unzip openssl nginx certbot python3-certbot-nginx firewalld postgresql-server postgresql-contrib ${RHEL_MYSQL_PKGS} ${RHEL_PHP_PKGS} || {
        echo -e "${YELLOW}Retrying with core packages...${NC}"
        $PKG_MGR install -y curl wget git unzip openssl nginx certbot postgresql-server ${RHEL_MYSQL_PKGS} ${RHEL_PHP_CORE_PKGS}
    }

    # Initialize PostgreSQL data cluster if not already done on RHEL/CentOS
    if [ ! -f /var/lib/pgsql/data/PG_VERSION ]; then
        echo -e "Initializing PostgreSQL database cluster..."
        postgresql-setup --initdb 2>/dev/null || postgresql-setup initdb 2>/dev/null || true
    fi

    # Enable and start underlying services on RHEL/CentOS
    SERVICES_TO_ENABLE="nginx postgresql"
    if [ "$INSTALL_PHP" = "true" ]; then
        SERVICES_TO_ENABLE="$SERVICES_TO_ENABLE php-fpm"
    fi
    if [ "$INSTALL_MYSQL" = "true" ]; then
        SERVICES_TO_ENABLE="$SERVICES_TO_ENABLE mariadb"
    fi
    systemctl enable --now ${SERVICES_TO_ENABLE} 2>/dev/null || true

else
    echo -e "${RED}[ERROR] Unsupported OS family. Please run on Ubuntu, Debian, AlmaLinux, Rocky, or CentOS.${NC}"
    exit 1
fi

echo -e "${YELLOW}[2/5] Creating /opt/mc-panel directory & stopping existing daemon if running...${NC}"
systemctl stop mc-panel 2>/dev/null || true
mkdir -p /opt/mc-panel /etc/mc-panel /var/www /opt/mc-examgo

# Ensure dedicated unprivileged system user exists for new MC-ExamGO workloads
if ! id -u mc-examgo >/dev/null 2>&1; then
    NOLOGIN_BIN="/usr/sbin/nologin"
    [ -x "$NOLOGIN_BIN" ] || NOLOGIN_BIN="/sbin/nologin"
    [ -x "$NOLOGIN_BIN" ] || NOLOGIN_BIN="/bin/false"
    useradd --system --no-create-home --shell "$NOLOGIN_BIN" mc-examgo 2>/dev/null || \
    adduser --system --group --no-create-home --shell "$NOLOGIN_BIN" mc-examgo 2>/dev/null || true
fi

# Ensure standard permissions for /tmp so MySQL and daemons can write temporary tables safely
chmod 1777 /tmp 2>/dev/null || true
if id -u mysql >/dev/null 2>&1; then
    mkdir -p /var/tmp/mysql && chmod 777 /var/tmp/mysql && chown -R mysql:mysql /var/tmp/mysql 2>/dev/null || true
fi

echo -e "${YELLOW}[3/5] Downloading MC-Panel Linux Binary...${NC}"
ARCH=$(uname -m)
BINARY_NAME="mc-panel-linux-amd64"
if [ "$ARCH" = "aarch64" ] || [ "$ARCH" = "arm64" ]; then
    BINARY_NAME="mc-panel-linux-arm64"
fi

DOWNLOAD_URL="https://github.com/maulanacod3/MC-Panel-Relase/releases/latest/download/${BINARY_NAME}"
echo -e "Downloading: ${DOWNLOAD_URL}..."

DOWNLOADED=false

# 1. Coba download langsung raw binary
if curl -sSL -f -o /opt/mc-panel/mc-panel.new "${DOWNLOAD_URL}"; then
    if [ -s /opt/mc-panel/mc-panel.new ]; then
        DOWNLOADED=true
    fi
fi

# 2. Fallback: jika raw binary tidak tersedia di release asset, unduh paket .zip release terbaru
if [ "$DOWNLOADED" = false ]; then
    echo -e "${YELLOW}Raw binary tidak ditemukan di release asset, mencoba mengunduh paket .zip release...${NC}"
    LATEST_JSON=$(curl -sSL https://api.github.com/repos/maulanacod3/MC-Panel-Relase/releases/latest 2>/dev/null || true)
    ZIP_URL=$(echo "$LATEST_JSON" | grep -o 'https://[^"]*'"${BINARY_NAME}"'[^"]*\.zip' | head -n 1)

    if [ -z "$ZIP_URL" ]; then
        # Fallback pola zip generik
        ZIP_URL=$(echo "$LATEST_JSON" | grep -o 'https://[^"]*mc-panel[^"]*\.zip' | head -n 1)
    fi

    if [ -n "$ZIP_URL" ]; then
        echo -e "Mengunduh paket zip: ${ZIP_URL}..."
        if curl -sSL -f -o /opt/mc-panel/release-temp.zip "${ZIP_URL}"; then
            # Ekstrak binary dari dalam zip
            unzip -p /opt/mc-panel/release-temp.zip mc-panel > /opt/mc-panel/mc-panel.new 2>/dev/null || \
            unzip -p /opt/mc-panel/release-temp.zip "${BINARY_NAME}" > /opt/mc-panel/mc-panel.new 2>/dev/null || true
            rm -f /opt/mc-panel/release-temp.zip

            if [ -s /opt/mc-panel/mc-panel.new ]; then
                DOWNLOADED=true
                echo -e "${GREEN}Berhasil mengekstrak binary dari paket zip release!${NC}"
            fi
        fi
    fi
fi

# 3. Fallback terakhir ke tag v1.0.0
if [ "$DOWNLOADED" = false ]; then
    echo -e "${YELLOW}Mencoba download fallback dari tag v1.0.0...${NC}"
    curl -sSL -f -o /opt/mc-panel/mc-panel.new "https://github.com/maulanacod3/MC-Panel-Relase/releases/download/v1.0.0/${BINARY_NAME}" || true
fi

if [ ! -s /opt/mc-panel/mc-panel.new ]; then
    echo -e "${RED}[ERROR] Gagal mengunduh binary MC-Panel dari GitHub Releases.${NC}"
    echo -e "${RED}Pastikan release di repository maulanacod3/MC-Panel-Relase memuat binary '${BINARY_NAME}' atau file zip terkait.${NC}"
    exit 1
fi

chmod +x /opt/mc-panel/mc-panel.new
mv -f /opt/mc-panel/mc-panel.new /opt/mc-panel/mc-panel
chmod +x /opt/mc-panel/mc-panel

echo -e "${YELLOW}[4/5] Setting up environment, admin bootstrap, & systemd service...${NC}"
PANEL_DB_PATH="/etc/mc-panel/mc-panel.db"
PANEL_ENV_FILE="/etc/mc-panel/mc-panel.env"

DB_EXISTED=false
if [ -s "$PANEL_DB_PATH" ]; then
    DB_EXISTED=true
fi

JWT_SECRET_VAL=""
if [ -f "$PANEL_ENV_FILE" ]; then
    JWT_SECRET_VAL=$(grep -E '^JWT_SECRET=' "$PANEL_ENV_FILE" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '"' | tr -d "'" || true)
fi
if [ -z "$JWT_SECRET_VAL" ]; then
    JWT_SECRET_VAL=$(openssl rand -hex 32 2>/dev/null || tr -dc 'a-f0-9' </dev/urandom | head -c 64 || echo "MC-Panel-Secret-$(date +%s)")
fi

cat << EOF > "$PANEL_ENV_FILE"
MC_PANEL_PORT=${MC_PANEL_PORT}
MC_PANEL_DB=${PANEL_DB_PATH}
JWT_SECRET=${JWT_SECRET_VAL}
EOF
chmod 600 "$PANEL_ENV_FILE"

if [ "$DB_EXISTED" = false ]; then
    if /opt/mc-panel/mc-panel --help 2>&1 | grep -q 'reset-admin'; then
        MC_PANEL_DB="$PANEL_DB_PATH" /opt/mc-panel/mc-panel --reset-admin --db "$PANEL_DB_PATH" --admin-user "$MC_PANEL_ADMIN_USER" --admin-pass "$MC_PANEL_ADMIN_PASS"
    else
        echo -e "${YELLOW}[!] Binary belum mendukung --reset-admin; fallback seed default admin.${NC}"
    fi
elif [ "$RESET_ADMIN" = true ]; then
    if /opt/mc-panel/mc-panel --help 2>&1 | grep -q 'reset-admin'; then
        MC_PANEL_DB="$PANEL_DB_PATH" /opt/mc-panel/mc-panel --reset-admin --db "$PANEL_DB_PATH" --admin-user "$MC_PANEL_ADMIN_USER" --admin-pass "$MC_PANEL_ADMIN_PASS"
    fi
else
    echo -e "${GREEN}[+] Existing MC-Panel database detected; preserving current admin & site records.${NC}"
fi

cat << 'EOF' > /etc/systemd/system/mc-panel.service
[Unit]
Description=MC-Panel Server & App Control Daemon
After=network.target nginx.service postgresql.service mysql.service mariadb.service

[Service]
Type=simple
User=root
WorkingDirectory=/opt/mc-panel
ExecStart=/opt/mc-panel/mc-panel
Restart=always
RestartSec=5
LimitNOFILE=65535
EnvironmentFile=/etc/mc-panel/mc-panel.env

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now mc-panel
systemctl restart mc-panel

echo -e "${YELLOW}[5/5] Configuring & enabling firewall (SSH, 80, 443, ${MC_PANEL_PORT}, & ExamGO ports)...${NC}"
# Collect ports of pre-installed ExamGO instances that are NOT already proxied behind an enabled Nginx vhost
EXAMGO_DIRECT_PORTS=""
for env_file in /opt/mc-examgo/.env /opt/mc-examgo-*/.env; do
    [ -f "$env_file" ] || continue
    exam_port=$(grep -E '^SERVER_PORT=' "$env_file" 2>/dev/null | head -n1 | cut -d'=' -f2 | tr -d ' "\r\n' || true)
    if echo "$exam_port" | grep -qE '^[0-9]+$' && [ "$exam_port" -gt 0 ] 2>/dev/null; then
        if ! grep -Eq "(127\.0\.0\.1|localhost):${exam_port}\b" /etc/nginx/sites-enabled/*.conf 2>/dev/null; then
            EXAMGO_DIRECT_PORTS="${EXAMGO_DIRECT_PORTS} ${exam_port}"
        fi
    fi
done

if command -v ufw >/dev/null 2>&1; then
    # Detect active SSH port(s) so SSH access is never locked out when enabling UFW
    SSH_PORTS=$(grep -RhoE '^\s*Port\s+[0-9]+' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/ 2>/dev/null | awk '{print $2}' | sort -u || true)
    if [ -z "$SSH_PORTS" ]; then
        SSH_PORTS="22"
    fi

    # Set default policies only if UFW is currently inactive to preserve existing custom setups
    if ! ufw status 2>/dev/null | grep -qi "Status: active"; then
        ufw default deny incoming >/dev/null 2>&1 || true
        ufw default allow outgoing >/dev/null 2>&1 || true
    fi

    # Always allow SSH before enabling UFW
    ufw allow 22/tcp comment 'SSH' >/dev/null 2>&1 || true
    for ssh_port in $SSH_PORTS; do
        if [ "$ssh_port" != "22" ]; then
            ufw allow "${ssh_port}/tcp" comment 'SSH Custom' >/dev/null 2>&1 || true
        fi
    done

    # Allow Web (HTTP/HTTPS), MC-Panel port, and any domainless ExamGO direct ports
    ufw allow 80/tcp comment 'HTTP' >/dev/null 2>&1 || true
    ufw allow 443/tcp comment 'HTTPS' >/dev/null 2>&1 || true
    ufw allow "${MC_PANEL_PORT}/tcp" comment 'MC-Panel' >/dev/null 2>&1 || true
    for exam_port in $EXAMGO_DIRECT_PORTS; do
        ufw allow "${exam_port}/tcp" comment 'MC-ExamGO' >/dev/null 2>&1 || true
    done

    # Enable UFW non-interactively and ensure service persists on boot
    ufw --force enable >/dev/null 2>&1 || true
    systemctl enable ufw >/dev/null 2>&1 || true
    echo -e "${GREEN}[+] UFW Firewall enabled (SSH, 80, 443, ${MC_PANEL_PORT}${EXAMGO_DIRECT_PORTS:+ + ExamGO:$EXAMGO_DIRECT_PORTS} allowed).${NC}"
elif command -v firewall-cmd >/dev/null 2>&1; then
    systemctl enable --now firewalld 2>/dev/null || true
    if systemctl is-active --quiet firewalld; then
        firewall-cmd --permanent --add-service=ssh 2>/dev/null || true
        firewall-cmd --permanent --add-port=80/tcp 2>/dev/null || true
        firewall-cmd --permanent --add-port=443/tcp 2>/dev/null || true
        firewall-cmd --permanent --add-port="${MC_PANEL_PORT}/tcp" 2>/dev/null || true
        for exam_port in $EXAMGO_DIRECT_PORTS; do
            firewall-cmd --permanent --add-port="${exam_port}/tcp" 2>/dev/null || true
        done
        firewall-cmd --reload 2>/dev/null || true
    fi
fi

# Detect Server IP
SERVER_IP=$(curl -s4 ifconfig.me || curl -s4 icanhazip.com || hostname -I | awk '{print $1}')

echo -e "${CYAN}======================================================${NC}"
echo -e "${GREEN}${BOLD}  🎉 MC-Panel Installed Successfully on ${OS_NAME}! ${NC}"
echo -e "${CYAN}  Access URL   : ${BOLD}http://${SERVER_IP}:${MC_PANEL_PORT}${NC}"
if [ "$DB_EXISTED" = true ] && [ "$RESET_ADMIN" != true ]; then
    echo -e "${CYAN}  Admin Auth   : ${YELLOW}Existing credentials preserved${NC}"
else
    echo -e "${CYAN}  Admin User   : ${BOLD}${MC_PANEL_ADMIN_USER}${NC}"
    echo -e "${CYAN}  Admin Pass   : ${BOLD}${MC_PANEL_ADMIN_PASS}${NC}"
fi
echo -e "${CYAN}======================================================${NC}"
