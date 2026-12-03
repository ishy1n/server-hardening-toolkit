#!/usr/bin/env bash
# 04-sysctl-hardening.sh — Kernel and network hardening
# CIS Ubuntu 24.04 v1.0.0 — Section 1.5
# Usage: sudo ./04-sysctl-hardening.sh --dry-run | --apply

set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

parse_mode "$@"
require_root
require_cmd sysctl

SYSCTL_CONF="/etc/sysctl.d/99-hardening.conf"

# ---------- Preflight ----------
log "Mode: ${MODE}"
log "Target config: ${SYSCTL_CONF}"

# ---------- Backup & Apply ----------
if [[ "$MODE" == "apply" ]]; then
    mkdir -p /etc/sysctl.d/
    
    # Бэкап существующего файла
    if [ -f "$SYSCTL_CONF" ]; then
        BACKUP="${SYSCTL_CONF}.bak.$(date +%Y%m%d%H%M%S)"
        cp -a "$SYSCTL_CONF" "$BACKUP"
        ok "Backup created: $BACKUP"
    fi

    # Запись новых правил
    cat <<EOF > "$SYSCTL_CONF"
# CIS 1.5.x Hardening
net.ipv4.ip_forward = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.all.secure_redirects = 0
net.ipv4.conf.default.secure_redirects = 0
net.ipv4.conf.all.log_martians = 1
net.ipv4.conf.default.log_martians = 1
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1
net.ipv4.icmp_ignore_bogus_error_responses = 1
net.ipv4.tcp_syncookies = 1
EOF
    ok "Sysctl settings written to $SYSCTL_CONF"

    # Применяем ТОЛЬКО свой файл (без --system), флаг -e игнорирует ошибки отдельных ключей
    if ! sysctl -p "$SYSCTL_CONF" -e > /dev/null 2>&1; then
        warn "Some sysctl keys failed to apply (e.g., IPv6 disabled). Check output manually."
    else
        ok "Sysctl settings applied successfully."
    fi
else
    log "[dry-run] Would write to $SYSCTL_CONF and apply via sysctl -p."
fi
