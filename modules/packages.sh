#!/usr/bin/env bash
set -euo pipefail

apply_module() {
    if [[ "${DISTRO_FAMILY}" == "rhel" ]]; then
        local pkgs=(acl lvm2 sysstat curl firewalld policycoreutils-python-utils)
        log_info "Installing RHEL packages: ${pkgs[*]}"
        run_cmd dnf install -y "${pkgs[@]}"
        log_info "Verifying package integrity with rpm -V..."
        if [[ "${DRY_RUN}" == "false" ]]; then
            rpm -V acl lvm2 sysstat curl || log_warn "Some package metadata verification warnings occurred."
        fi
        run_cmd dnf clean all
    else
        local pkgs=(acl lvm2 sysstat curl ufw selinux-utils)
        log_info "Updating apt cache and installing Debian/Ubuntu packages: ${pkgs[*]}"
        run_cmd apt-get update -qq
        run_cmd env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${pkgs[@]}"
        log_info "Verifying package integrity with dpkg -V..."
        if [[ "${DRY_RUN}" == "false" ]]; then
            dpkg -V acl lvm2 sysstat curl || log_warn "Some package metadata verification warnings occurred."
        fi
        run_cmd apt-get clean
    fi
    log_ok "Package installation and verification complete."
}

cleanup_module() {
    log_info "Package cleanup: keeping core system utilities (acl, lvm2, sysstat, curl) intact."
}
