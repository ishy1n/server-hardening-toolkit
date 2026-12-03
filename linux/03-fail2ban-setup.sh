#!/usr/bin/env bash
# 03-fail2ban-setup.sh — Anti-bruteforce protection
# CIS Ubuntu 24.04 v1.0.0 — Section 5.2
# Usage: sudo ./03-fail2ban-setup.sh --dry-run | --apply

set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

parse_mode "$@"
require_root
require_cmd fail2ban-client

JAIL_LOCAL="/etc/fail2ban/jail.local"

# ---------- Preflight ----------
log "Mode: ${MODE}"
log "Target config: ${JAIL_LOCAL}"

# ---------- Backup & Apply ----------
if [[ "$MODE" == "apply" ]]; then
    # Бэкап существующего jail.local
    if [ -f "$JAIL_LOCAL" ]; then
        BACKUP="${JAIL_LOCAL}.bak.$(date +%Y%m%d%H%M%S)"
        cp -a "$JAIL_LOCAL" "$BACKUP"
        ok "Backup created: $BACKUP"
    fi

    # Запись конфига
    cat <<EOF > "$JAIL_LOCAL"
[DEFAULT]
bantime = 1h
findtime = 10m
maxretry = 5

[sshd]
enabled = true
port = ${SSH_PORT:-22}
logpath = %(sshd_log)s
backend = %(sshd_backend)s
EOF
    ok "Fail2ban configuration written."

    # Рестарт и валидация
    systemctl restart fail2ban
    sleep 2 # Даем время на запуск
    
    if systemctl is-active --quiet fail2ban; then
        ok "Fail2ban is running."
    else
        die "Fail2ban failed to start! Check logs with: journalctl -u fail2ban -n 20"
    fi
else
    log "[dry-run] Would write to $JAIL_LOCAL and restart fail2ban."
fi
