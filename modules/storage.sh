#!/usr/bin/env bash
set -euo pipefail

IMG_FILE="/var/lib/rhel-sysadmin-disk.img"
VG_NAME="vg_sysadmin"
LV_NAME="lv_data"
LV_PATH="/dev/${VG_NAME}/${LV_NAME}"
MOUNT_POINT="/mnt/app_storage"

apply_module() {
    if [[ "${DRY_RUN}" == "true" ]]; then
        log_info "[DRY-RUN] Would create 600MB sparse file ${IMG_FILE}, attach loopback, create PV/VG (${VG_NAME})/LV (${LV_NAME} 500M), format ext4, mount at ${MOUNT_POINT}, update /etc/fstab, and lvextend +50M -r."
        return
    fi

    if [[ ! -f "${IMG_FILE}" ]]; then
        log_info "Allocating 600MB sparse loopback image at ${IMG_FILE}"
        fallocate -l 600M "${IMG_FILE}"
    fi

    local loop_dev
    loop_dev="$(losetup -j "${IMG_FILE}" | awk -F: '{print $1}' | head -n1)"
    if [[ -z "${loop_dev}" ]]; then
        loop_dev="$(losetup --find --show "${IMG_FILE}")"
        log_info "Attached ${IMG_FILE} to ${loop_dev}"
    else
        log_ok "Loopback device already attached at ${loop_dev}"
    fi

    if ! pvs "${loop_dev}" >/dev/null 2>&1; then
        log_info "Initializing Physical Volume on ${loop_dev}"
        pvcreate -y "${loop_dev}"
    fi

    if ! vgs "${VG_NAME}" >/dev/null 2>&1; then
        log_info "Creating Volume Group ${VG_NAME}"
        vgcreate -y "${VG_NAME}" "${loop_dev}"
    fi

    if ! lvs "${LV_PATH}" >/dev/null 2>&1; then
        log_info "Creating 500MB Logical Volume ${LV_NAME}"
        lvcreate -y -L 500M -n "${LV_NAME}" "${VG_NAME}"
        mkfs.ext4 -F "${LV_PATH}"
    fi

    mkdir -p "${MOUNT_POINT}"
    if ! findmnt -rn "${MOUNT_POINT}" >/dev/null 2>&1; then
        log_info "Mounting ${LV_PATH} to ${MOUNT_POINT}"
        mount "${LV_PATH}" "${MOUNT_POINT}"
    fi

    # Persist UUID entry in /etc/fstab
    local lv_uuid
    lv_uuid="$(blkid -s UUID -o value "${LV_PATH}")"
    if [[ -n "${lv_uuid}" ]] && ! grep -q "${lv_uuid}" /etc/fstab; then
        log_info "Adding UUID=${lv_uuid} entry to /etc/fstab"
        echo "UUID=${lv_uuid} ${MOUNT_POINT} ext4 defaults,nofail 0 2" >> /etc/fstab
    fi

    # Demonstrate idempotent online LV extension up to 550MB
    local current_size_mb
    current_size_mb="$(lvs --noheadings --units m -o lv_size "${LV_PATH}" | tr -d ' ' | cut -d'.' -f1)"
    if [[ "${current_size_mb}" -lt 540 ]]; then
        log_info "Extending ${LV_PATH} by +50M with online filesystem resize"
        lvextend -L +50M -r "${LV_PATH}"
    else
        log_ok "Logical volume ${LV_PATH} already extended (${current_size_mb}MB)."
    fi
}

cleanup_module() {
    if findmnt -rn "${MOUNT_POINT}" >/dev/null 2>&1; then
        umount "${MOUNT_POINT}"
        log_ok "Unmounted ${MOUNT_POINT}"
    fi
    rmdir "${MOUNT_POINT}" 2>/dev/null || true

    # Remove fstab entry
    if grep -q "${MOUNT_POINT}" /etc/fstab; then
        sed -i "\|${MOUNT_POINT}|d" /etc/fstab
        log_ok "Removed ${MOUNT_POINT} from /etc/fstab"
    fi

    if lvs "${LV_PATH}" >/dev/null 2>&1; then
        lvremove -f "${LV_PATH}"
    fi
    if vgs "${VG_NAME}" >/dev/null 2>&1; then
        vgremove -f "${VG_NAME}"
    fi

    if [[ -f "${IMG_FILE}" ]]; then
        local loop_dev
        loop_dev="$(losetup -j "${IMG_FILE}" | awk -F: '{print $1}' | head -n1)"
        if [[ -n "${loop_dev}" ]]; then
            pvremove -ff -y "${loop_dev}" 2>/dev/null || true
            losetup -d "${loop_dev}"
            log_ok "Detached loopback device ${loop_dev}"
        fi
        rm -f "${IMG_FILE}"
        log_ok "Removed ${IMG_FILE}"
    fi
}
