#!/usr/bin/env bash
# 01-ssh-hardening.sh — CIS-aligned SSH hardening
# CIS Ubuntu 24.04 v1.0.0 — Section 5.1
# Usage: sudo ./01-ssh-hardening.sh --dry-run | --apply

set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

parse_mode "$@"
require_root
require_cmd sshd
require_cmd grep

SSHD_CONFIG="/etc/ssh/sshd_config"

# ---------- Preflight ----------
[[ -f "$SSHD_CONFIG" ]] || die "Not found: $SSHD_CONFIG"
ok "Config: $SSHD_CONFIG"
log "Mode: ${MODE}"

# ---------- Backup ----------
BACKUP="${SSHD_CONFIG}.bak.$(date +%Y%m%d%H%M%S)"
if [[ "$MODE" == "apply" ]]; then
  cp -a "$SSHD_CONFIG" "$BACKUP"
  ok "Backup: $BACKUP"
fi

# -------- CIS 5.1 controls --------
HARDENING_CONF="/etc/ssh/sshd_config.d/99-hardening.conf"

if [[ "$MODE" == "apply" ]]; then
    # Убедимся, что папка существует
    mkdir -p /etc/ssh/sshd_config.d/
    
    # Создаем или очищаем наш файл
    > "$HARDENING_CONF"

    # Пишем настройки в наш файл (обрати внимание: первым аргументом идет HARDENING_CONF)
    set_kv "$HARDENING_CONF" "PermitRootLogin" "no"
    set_kv "$HARDENING_CONF" "PasswordAuthentication" "no"
    set_kv "$HARDENING_CONF" "PermitEmptyPasswords" "no"
    set_kv "$HARDENING_CONF" "PubkeyAuthentication" "yes"
    set_kv "$HARDENING_CONF" "MaxAuthTries" "4"
    set_kv "$HARDENING_CONF" "MaxSessions" "4"
    set_kv "$HARDENING_CONF" "LoginGraceTime" "60"
    set_kv "$HARDENING_CONF" "X11Forwarding" "no"
    set_kv "$HARDENING_CONF" "AllowAgentForwarding" "no"
    set_kv "$HARDENING_CONF" "ClientAliveInterval" "300"
    set_kv "$HARDENING_CONF" "ClientAliveCountMax" "3"
    set_kv "$HARDENING_CONF" "LogLevel" "VERBOSE"
    set_kv "$HARDENING_CONF" "Banner" "/etc/issue.net"

    # МАГИЯ: Чистим конфликты в облачных конфигах (fix first-value-wins)
    for conf_file in /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; do
        # Пропускаем наш файл и бэкапы
        if [[ "$conf_file" == "$HARDENING_CONF" ]] || [[ "$conf_file" == *.bak.* ]]; then
            continue
        fi
        if [ -f "$conf_file" ]; then
            # Комментируем наши ключи, если они там есть
            sed -i -E 's/^[[:space:]]*(PasswordAuthentication|PermitRootLogin|MaxAuthTries|PermitEmptyPasswords|PubkeyAuthentication)[[:space:]]+.*/# &/i' "$conf_file"
        fi
    done
fi

# -------- Validate & reload --------
if [[ "$MODE" == "apply" ]]; then
    # 1. Проверка синтаксиса
    if ! sshd -t; then
        warn "sshd -t FAILED. Restoring from $BACKUP"
        cp -a "$BACKUP" "$SSHD_CONFIG"
        die "Aborted: config rolled back."
    fi
    ok "sshd -t: config valid"

    # 2. ВАЛИДАЦИЯ ФАКТА (То, чего не хватало)
    # Проверяем, что SSH реально применил наши настройки, а не проигнорировал их
    if ! sshd -T | grep -qi "^passwordauthentication no"; then
        warn "CRITICAL: PasswordAuthentication is still enabled! Check configs."
        cp -a "$BACKUP" "$SSHD_CONFIG"
        rm -f "$HARDENING_CONF" # Удаляем наш файл при откате
        die "Aborted: actual config verification failed."
    fi
    ok "sshd -T: PasswordAuthentication is disabled"

    # 3. Релоад
    systemctl reload sshd 2>/dev/null || systemctl reload ssh 2>/dev/null || die "Failed to reload sshd"
    ok "sshd reloaded"
else
    log "Dry-run complete. No changes applied."
fi
