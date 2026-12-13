#!/usr/bin/env bash
set -euo pipefail

GROUP_NAME="devops_team"
USERS=("app_runner" "sec_auditor")
SUDOERS_FILE="/etc/sudoers.d/devops_team"

apply_module() {
    if ! getent group "${GROUP_NAME}" >/dev/null 2>&1; then
        log_info "Creating group: ${GROUP_NAME}"
        run_cmd groupadd "${GROUP_NAME}"
    else
        log_ok "Group ${GROUP_NAME} already exists."
    fi

    for user in "${USERS[@]}"; do
        if ! id "${user}" >/dev/null 2>&1; then
            log_info "Creating user: ${user}"
            run_cmd useradd -m -s /bin/bash -G "${GROUP_NAME}" "${user}"
        else
            log_ok "User ${user} already exists; ensuring group membership."
            run_cmd usermod -aG "${GROUP_NAME}" "${user}"
        fi
        log_info "Enforcing 90-day password expiration on ${user}"
        run_cmd chage -M 90 "${user}"
    done

    log_info "Configuring scoped passwordless sudoers rule in ${SUDOERS_FILE}"
    local tmp_sudo
    tmp_sudo="$(mktemp)"
    cat <<EOF > "${tmp_sudo}"
# Managed by rhel-sysadmin-automation
%${GROUP_NAME} ALL=(ALL) NOPASSWD: /usr/bin/systemctl status *, /usr/bin/systemctl restart sysadmin-audit.service, /usr/sbin/lvs, /usr/sbin/vgs, /usr/sbin/pvs
EOF

    if [[ "${DRY_RUN}" == "true" ]]; then
        log_info "[DRY-RUN] Would validate and install ${SUDOERS_FILE}:"
        cat "${tmp_sudo}"
        rm -f "${tmp_sudo}"
    else
        visudo -cf "${tmp_sudo}"
        install -m 0440 -o root -g root "${tmp_sudo}" "${SUDOERS_FILE}"
        rm -f "${tmp_sudo}"
        log_ok "Sudoers rule validated with visudo and installed."
    fi
}

cleanup_module() {
    if [[ -f "${SUDOERS_FILE}" ]]; then
        rm -f "${SUDOERS_FILE}"
        log_ok "Removed ${SUDOERS_FILE}"
    fi

    for user in "${USERS[@]}"; do
        if id "${user}" >/dev/null 2>&1; then
            userdel -r "${user}" 2>/dev/null || userdel "${user}"
            log_ok "Removed user ${user}"
        fi
    done

    if getent group "${GROUP_NAME}" >/dev/null 2>&1; then
        groupdel "${GROUP_NAME}"
        log_ok "Removed group ${GROUP_NAME}"
    fi
}
