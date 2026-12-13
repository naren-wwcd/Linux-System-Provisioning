#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SCRIPT_DIR

# shellcheck source=modules/common.sh
source "${SCRIPT_DIR}/modules/common.sh"

MODE=""
usage() {
    cat <<EOF
Usage: $0 [--dry-run | --apply | --cleanup]

Options:
  --dry-run   Preview planned provisioning & hardening steps without modifying the system
  --apply     Idempotently apply system configuration, LVM storage, hardening, and timers
  --cleanup   Safely unmount loopback LVM, remove test users/groups, and restore configs
EOF
    exit 1
}

if [[ $# -ne 1 ]]; then
    usage
fi

case "$1" in
    --dry-run) export DRY_RUN="true"; MODE="apply" ;;
    --apply)   export DRY_RUN="false"; MODE="apply" ;;
    --cleanup) export DRY_RUN="false"; MODE="cleanup" ;;
    *) usage ;;
esac

require_root
DISTRO_FAMILY="$(detect_distro)"
export DISTRO_FAMILY

log_info "Starting rhel-sysadmin-automation | Mode: ${MODE} | Dry-Run: ${DRY_RUN} | OS Family: ${DISTRO_FAMILY}"

MODULES=(
    "packages.sh"
    "users.sh"
    "permissions.sh"
    "storage.sh"
    "security.sh"
    "services.sh"
)

if [[ "${MODE}" == "apply" ]]; then
    for mod in "${MODULES[@]}"; do
        log_info "=== Executing module: ${mod} ==="
        # shellcheck disable=SC1090
        source "${SCRIPT_DIR}/modules/${mod}"
        apply_module
    done
    log_ok "Provisioning and hardening completed successfully."
elif [[ "${MODE}" == "cleanup" ]]; then
    # Reverse order for safe teardown
    for (( idx=${#MODULES[@]}-1 ; idx>=0 ; idx-- )); do
        mod="${MODULES[idx]}"
        log_info "=== Cleaning up module: ${mod} ==="
        # shellcheck disable=SC1090
        source "${SCRIPT_DIR}/modules/${mod}"
        cleanup_module
    done
    log_ok "Cleanup completed successfully."
fi
