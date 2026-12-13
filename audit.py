#!/usr/bin/env python3
"""
Production-grade Linux System & Security Compliance Auditor.
Inspects users/groups, sudoers, SGID/ACLs, LVM storage, process usage,
SSH hardening, firewall state, and SELinux enforcement.
"""

import argparse
import datetime
import grp
import json
import os
import pwd
import shutil
import stat
import subprocess
import sys
from typing import Any, Dict, List, Tuple

GREEN = "\033[92m"
RED = "\033[91m"
YELLOW = "\033[93m"
BOLD = "\033[1m"
RESET = "\033[0m"


def run_cmd(cmd: List[str]) -> Tuple[int, str, str]:
    """Execute a system command safely and return (returncode, stdout, stderr)."""
    if not shutil.which(cmd[0]):
        return 127, "", f"Command not found: {cmd[0]}"
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
        return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
    except Exception as exc:
        return 1, "", str(exc)


def check_users_and_sudoers() -> Dict[str, Any]:
    """Verify devops_team group, required users, and sudoers syntax."""
    group_exists = False
    try:
        grp.getgrnam("devops_team")
        group_exists = True
    except KeyError:
        pass

    users_present = {}
    for uname in ("app_runner", "sec_auditor"):
        try:
            pwd.getpwnam(uname)
            users_present[uname] = True
        except KeyError:
            users_present[uname] = False

    sudoers_path = "/etc/sudoers.d/devops_team"
    sudoers_valid = False
    if os.path.exists(sudoers_path):
        rc, _, _ = run_cmd(["visudo", "-cf", sudoers_path])
        sudoers_valid = rc == 0

    passed = group_exists and all(users_present.values()) and sudoers_valid
    return {
        "check": "users_and_sudoers",
        "status": "PASS" if passed else "FAIL",
        "details": {
            "devops_team_group": group_exists,
            "users": users_present,
            "sudoers_valid": sudoers_valid,
        },
    }


def check_permissions_and_acls(
    shared_dir: str = "/srv/app_data",
    secret_file: str = "/srv/app_data/.app_secrets.env",
) -> Dict[str, Any]:
    """Verify SGID bit on shared directory, ACL entries, and restrictive file mode."""
    sgid_ok = False
    acl_ok = False
    secret_ok = False

    if os.path.isdir(shared_dir):
        st = os.stat(shared_dir)
        sgid_ok = bool(st.st_mode & stat.S_ISGID)

        rc, out, _ = run_cmd(["getfacl", "-p", shared_dir])
        if rc == 0:
            acl_ok = (
                "user:sec_auditor:r-x" in out
                and "default:group:devops_team:rwx" in out
            )

    if os.path.isfile(secret_file):
        st_sec = os.stat(secret_file)
        secret_ok = stat.S_IMODE(st_sec.st_mode) == 0o600

    passed = sgid_ok and acl_ok and secret_ok
    return {
        "check": "permissions_and_acls",
        "status": "PASS" if passed else "FAIL",
        "details": {
            "sgid_enabled": sgid_ok,
            "acls_configured": acl_ok,
            "secret_file_0600": secret_ok,
        },
    }


def check_lvm_storage(
    mount_point: str = "/mnt/app_storage", max_usage_pct: float = 85.0
) -> Dict[str, Any]:
    """Verify LVM mount state, active LV, and disk usage threshold."""
    rc_mnt, _, _ = run_cmd(["findmnt", "-rn", mount_point])
    mounted = rc_mnt == 0

    rc_lvs, lvs_out, _ = run_cmd(["lvs", "--noheadings", "-o", "lv_name,vg_name"])
    lv_active = rc_lvs == 0 and "lv_data" in lvs_out and "vg_sysadmin" in lvs_out

    usage_pct = 0.0
    under_threshold = False
    if mounted and os.path.exists(mount_point):
        usage = shutil.disk_usage(mount_point)
        usage_pct = round((usage.used / usage.total) * 100, 2)
        under_threshold = usage_pct < max_usage_pct

    passed = mounted and lv_active and under_threshold
    return {
        "check": "lvm_storage",
        "status": "PASS" if passed else "FAIL",
        "details": {
            "mounted": mounted,
            "lv_active": lv_active,
            "disk_usage_percent": usage_pct,
            "threshold_percent": max_usage_pct,
        },
    }


def check_ssh_hardening(sshd_config: str = "/etc/ssh/sshd_config") -> Dict[str, Any]:
    """Verify SSH hardening directives in sshd_config."""
    required = {
        "PermitRootLogin": "no",
        "MaxAuthTries": "3",
        "X11Forwarding": "no",
    }
    found: Dict[str, str] = {}

    if os.path.isfile(sshd_config):
        with open(sshd_config, "r", encoding="utf-8") as fh:
            for raw_line in fh:
                line = raw_line.strip()
                if not line or line.startswith("#"):
                    continue
                parts = line.split()
                if len(parts) >= 2 and parts[0] in required:
                    found[parts[0]] = parts[1]

    passed = all(found.get(k) == v for k, v in required.items())
    return {
        "check": "ssh_hardening",
        "status": "PASS" if passed else "FAIL",
        "details": {
            "expected": required,
            "configured": found,
        },
    }


def check_firewall_and_selinux() -> Dict[str, Any]:
    """Inspect active host firewall (firewalld/ufw) and SELinux state."""
    fw_active = False
    fw_backend = "none"

    if shutil.which("firewall-cmd"):
        rc, out, _ = run_cmd(["firewall-cmd", "--state"])
        if rc == 0 and out == "running":
            fw_active = True
            fw_backend = "firewalld"
    if not fw_active and shutil.which("ufw"):
        rc, out, _ = run_cmd(["ufw", "status"])
        if rc == 0 and "Status: active" in out:
            fw_active = True
            fw_backend = "ufw"

    se_status = "Unavailable"
    if shutil.which("getenforce"):
        rc, out, _ = run_cmd(["getenforce"])
        if rc == 0:
            se_status = out

    return {
        "check": "firewall_and_selinux",
        "status": "PASS" if fw_active else "FAIL",
        "details": {
            "firewall_active": fw_active,
            "firewall_backend": fw_backend,
            "selinux_mode": se_status,
        },
    }


def collect_top_processes(limit: int = 5) -> List[Dict[str, str]]:
    """Capture top CPU-consuming processes via ps."""
    rc, out, _ = run_cmd(["ps", "-eo", "pid,comm,%cpu,%mem", "--sort=-%cpu"])
    processes: List[Dict[str, str]] = []
    if rc == 0:
        lines = out.splitlines()[1 : limit + 1]
        for line in lines:
            parts = line.split(None, 3)
            if len(parts) == 4:
                processes.append(
                    {
                        "pid": parts[0],
                        "command": parts[1],
                        "cpu_percent": parts[2],
                        "mem_percent": parts[3],
                    }
                )
    return processes


def run_audit(output_path: str = "report.json") -> Dict[str, Any]:
    """Execute all compliance checks, print terminal table, and write JSON artifact."""
    checks = [
        check_users_and_sudoers(),
        check_permissions_and_acls(),
        check_lvm_storage(),
        check_ssh_hardening(),
        check_firewall_and_selinux(),
    ]
    top_procs = collect_top_processes()

    overall_pass = all(c["status"] == "PASS" for c in checks)
    report = {
        "timestamp_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "hostname": os.uname().nodename,
        "overall_status": "PASS" if overall_pass else "FAIL",
        "checks": checks,
        "top_processes": top_procs,
    }

    print(f"\n{BOLD}{'=' * 62}")
    print(f" SYSTEM & SECURITY COMPLIANCE AUDIT ({report['hostname']})")
    print(f"{'=' * 62}{RESET}")
    print(f"{'CHECK NAME':<32} | {'STATUS':<10}")
    print("-" * 62)

    for item in checks:
        status = item["status"]
        color = GREEN if status == "PASS" else RED
        print(f"{item['check']:<32} | {color}{BOLD}{status:<10}{RESET}")

    print("-" * 62)
    overall_color = GREEN if overall_pass else RED
    print(f"{'OVERALL COMPLIANCE':<32} | {overall_color}{BOLD}{report['overall_status']}{RESET}")
    print("=" * 62 + "\n")

    with open(output_path, "w", encoding="utf-8") as fh:
        json.dump(report, fh, indent=2)

    print(f"JSON compliance report written to: {output_path}")
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description="Linux System & Security Compliance Auditor")
    parser.add_argument(
        "--output",
        default="report.json",
        help="Destination path for JSON audit artifact (default: report.json)",
    )
    args = parser.parse_args()
    report = run_audit(output_path=args.output)
    return 0 if report["overall_status"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
