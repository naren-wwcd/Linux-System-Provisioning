#!/usr/bin/env bash
set -euo pipefail

SSHD_CONFIG="/etc/ssh/sshd_config"
SSHD_BACKUP="/etc/ssh/sshd_config.bak.sysadmin"

set_sshd_option() {
    local key="$1"
    local val="$2"
    if grep -Eq "^[#[:space:]]*${key}[[:space:]]+" "${SSHD_CONFIG}"; then
        sed -i -E "s|^[#[:space:]]*${key}[[:space:]]+.*|${key} ${val}|" "${SSHD_CONFIG}"
    else
        echo "${key} ${val}" >> "${SSHD_CONFIG}"
    fi
}

apply_module() {
    log_info "Hardening SSH configuration in ${SSHD_CONFIG}"
    if [[ "${DRY_RUN}" == "true" ]]; then
        log_info "[DRY-RUN] Would set PermitRootLogin no, MaxAuthTries 3, X11Forwarding no, test with sshd -t, and reload sshd."
    else
        if [[ ! -f "${SSHD_BACKUP}" && -f "${SSHD_CONFIG}" ]]; then
            cp -p "${SSHD_CONFIG}" "${SSHD_BACKUP}"
        fi
        mkdir -p /run/sshd
        set_sshd_option "PermitRootLogin" "no"
        set_sshd_option "MaxAuthTries" "3"
        set_sshd_option "X11Forwarding" "no"

        log_info "Validating SSH daemon configuration with sshd -t"
        sshd -t
        if systemctl is-active --quiet sshd 2>/dev/null; then
            systemctl reload sshd
        elif systemctl is-active --quiet ssh 2>/dev/null; then
            systemctl reload ssh
        fi
        log_ok "SSH hardening validated and applied."
    fi

    log_info "Configuring host firewall rules (default deny incoming, allow 22/tcp)"
    if [[ "${DISTRO_FAMILY}" == "rhel" ]]; then
        run_cmd systemctl enable --now firewalld
        run_cmd firewall-cmd --permanent --set-default-zone=drop
        run_cmd firewall-cmd --permanent --zone=drop --add-service=ssh
        run_cmd firewall-cmd --reload
    else
        run_cmd ufw --force default deny incoming
        run_cmd ufw --force default allow outgoing
        run_cmd ufw allow 22/tcp
        run_cmd ufw --force enable
    fi
    log_ok "Firewall rules enforced."

    log_info "Checking SELinux status and context enforcement"
    if command -v getenforce >/dev/null 2>&1; then
        local se_mode
        se_mode="$(getenforce || echo 'Disabled')"
        log_info "Current SELinux mode: ${se_mode}"
        if [[ "${se_mode}" != "Disabled" ]] && command -v semanage >/dev/null 2>&1; then
            run_cmd semanage fcontext -a -t httpd_sys_rw_content_t "/srv/app_data(/.*)?" || \
                run_cmd semanage fcontext -m -t httpd_sys_rw_content_t "/srv/app_data(/.*)?"
            run_cmd restorecon -Rv /srv/app_data
            log_ok "Persistent SELinux file contexts applied to /srv/app_data."
        else
            log_warn "SELinux is Disabled or semanage unavailable; skipping fcontext relabeling."
        fi
    else
        log_warn "SELinux utilities not active on this host; skipping."
    fi
}

cleanup_module() {
    if [[ -f "${SSHD_BACKUP}" ]]; then
        mv -f "${SSHD_BACKUP}" "${SSHD_CONFIG}"
        sshd -t && (systemctl reload sshd 2>/dev/null || systemctl reload ssh 2>/dev/null || true)
        log_ok "Restored original ${SSHD_CONFIG}"
    fi
}
