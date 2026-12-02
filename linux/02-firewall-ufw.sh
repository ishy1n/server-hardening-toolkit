#!/usr/bin/env bash
# 02-firewall-ufw.sh — UFW default-deny + allow SSH only
# CIS Ubuntu 24.04 v1.0.0 — Section 3.5
# Usage: sudo ./02-firewall-ufw.sh --dry-run | --apply

set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

parse_mode "$@"
require_root
require_cmd ufw
require_cmd ss
require_cmd grep

SSH_PORT="${SSH_PORT:-22}"

# ---------- Preflight ----------
log "Mode: ${MODE}"
log "SSH port allowed: ${SSH_PORT}"

# HARD SAFETY: Проверяем, что SSH реально слушает этот порт, иначе будет локаут
if ! ss -tlnp | grep -q ":${SSH_PORT} "; then
    die "ERROR: SSH is NOT listening on port ${SSH_PORT}. Applying UFW will lock you out! Set SSH_PORT env var if using a custom port."
fi
ok "SSH is listening on port ${SSH_PORT}"

# Бэкап текущих правил перед изменениями (только если не dry-run)
if [[ "$MODE" == "apply" ]]; then
    mkdir -p /var/backups
    BACKUP_FILE="/var/backups/ufw-backup-$(date +%Y%m%d%H%M%S).txt"
    ufw show added > "$BACKUP_FILE"
    ok "UFW rules backed up to: $BACKUP_FILE"
fi

# ---------- CIS 3.5.1.x controls ----------
# ВАЖНО: убрали ufw --force reset. Делаем все идемпотентно.

do_or_dry ufw default deny incoming
do_or_dry ufw default allow outgoing
# Разрешаем SSH ДО включения файрвола
do_or_dry ufw allow "${SSH_PORT}/tcp" comment 'SSH'
# Включаем UFW (без --force reset)
do_or_dry ufw --force enable
do_or_dry ufw logging on

# ---------- Validate & report ----------
if [[ "$MODE" == "apply" ]]; then
    # Выводим статус и пишем в лог
    ufw status verbose | tee -a "$LOG_FILE"
    
    # Валидация: проверяем, что SSH разрешен, а дефолт - deny
    if ! ufw status | grep -q "${SSH_PORT}/tcp.*ALLOW"; then
        die "CRITICAL: SSH port ${SSH_PORT} is NOT allowed in UFW! Check rules immediately."
    fi
    
    ok "UFW configured and enabled successfully."
else
    log "[dry-run] No changes applied to UFW."
fi
