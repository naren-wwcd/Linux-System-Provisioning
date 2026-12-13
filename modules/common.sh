#!/usr/bin/env bash
# Shared utility library for rhel-sysadmin-automation

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info()  { echo -e "${BLUE}[INFO]${NC} $*"; }
log_ok()    { echo -e "${GREEN}[OK]${NC} $*"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC} $*"; }
log_error() { echo -e "${RED}[ERROR]${NC} $*" >&2; }

# Executes a command or prints it if DRY_RUN=true
run_cmd() {
    if [[ "${DRY_RUN:-false}" == "true" ]]; then
        echo -e "${YELLOW}[DRY-RUN]${NC} $*"
    else
        "$@"
    fi
}

# Detect OS Family (rhel vs debian)
detect_distro() {
    if [[ -f /etc/os-release ]]; then
        # shellcheck disable=SC1091
        source /etc/os-release
        case "${ID_LIKE:-$ID}" in
            *rhel*|*fedora*|*centos*)
                echo "rhel"
                return
                ;;
            *debian*|*ubuntu*)
                echo "debian"
                return
                ;;
        esac
    fi
    log_error "Unsupported Linux distribution."
    exit 1
}

require_root() {
    if [[ "${DRY_RUN:-false}" == "false" && "${EUID}" -ne 0 ]]; then
        log_error "This action requires root privileges (run with sudo)."
        exit 1
    fi
}
