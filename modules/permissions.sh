#!/usr/bin/env bash
set -euo pipefail

SHARED_DIR="/srv/app_data"
SECRET_FILE="${SHARED_DIR}/.app_secrets.env"

apply_module() {
    log_info "Provisioning shared directory ${SHARED_DIR} with SGID (2775)"
    run_cmd mkdir -p "${SHARED_DIR}"
    run_cmd chown root:devops_team "${SHARED_DIR}"
    run_cmd chmod 2775 "${SHARED_DIR}"

    log_info "Applying POSIX ACLs on ${SHARED_DIR}"
    run_cmd setfacl -m u:sec_auditor:rx "${SHARED_DIR}"
    run_cmd setfacl -d -m g:devops_team:rwx "${SHARED_DIR}"
    run_cmd setfacl -d -m u:sec_auditor:rx "${SHARED_DIR}"

    log_info "Creating restrictive sensitive credential file (${SECRET_FILE}, chmod 600)"
    if [[ "${DRY_RUN}" == "false" ]]; then
        if [[ ! -f "${SECRET_FILE}" ]]; then
            echo "API_TOKEN=placeholder_secret_value" > "${SECRET_FILE}"
        fi
        chown root:root "${SECRET_FILE}"
        chmod 0600 "${SECRET_FILE}"
    else
        log_info "[DRY-RUN] Would create ${SECRET_FILE} with mode 0600"
    fi
    log_ok "Directory permissions and POSIX ACLs configured."
}

cleanup_module() {
    if [[ -d "${SHARED_DIR}" ]]; then
        rm -rf "${SHARED_DIR}"
        log_ok "Removed ${SHARED_DIR}"
    fi
}
