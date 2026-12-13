#!/usr/bin/env bash
set -euo pipefail

INSTALL_DIR="/opt/rhel-sysadmin-automation"
SYSTEMD_DIR="/etc/systemd/system"

apply_module() {
    log_info "Deploying audit.py and systemd units to ${INSTALL_DIR} and ${SYSTEMD_DIR}"
    run_cmd mkdir -p "${INSTALL_DIR}"
    run_cmd install -m 0755 "${SCRIPT_DIR}/audit.py" "${INSTALL_DIR}/audit.py"
    run_cmd install -m 0644 "${SCRIPT_DIR}/systemd/sysadmin-audit.service" "${SYSTEMD_DIR}/sysadmin-audit.service"
    run_cmd install -m 0644 "${SCRIPT_DIR}/systemd/sysadmin-audit.timer" "${SYSTEMD_DIR}/sysadmin-audit.timer"

    run_cmd systemctl daemon-reload
    run_cmd systemctl enable --now sysadmin-audit.timer
    log_ok "Systemd timer sysadmin-audit.timer enabled and started."
}

cleanup_module() {
    systemctl disable --now sysadmin-audit.timer 2>/dev/null || true
    rm -f "${SYSTEMD_DIR}/sysadmin-audit.service" "${SYSTEMD_DIR}/sysadmin-audit.timer"
    rm -rf "${INSTALL_DIR}"
    systemctl daemon-reload
    log_ok "Removed systemd units and ${INSTALL_DIR}"
}
