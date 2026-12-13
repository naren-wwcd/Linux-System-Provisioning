# rhel-sysadmin-automation

A modular, cross-distribution **Linux System Provisioning, Security Hardening, LVM Storage, and Compliance Auditing** toolkit built with **Bash**, **Python 3**, and **systemd**. Designed to automate core Red Hat Enterprise Linux (RHEL) system administration tasks idempotently across RHEL/Fedora (`dnf`, `firewalld`, `SELinux`) and Debian/Ubuntu (`apt`, `ufw`) hosts.

---

## Features

- **Cross-Distro Compatibility:** Automatically detects `dnf`/`rpm` (RHEL/Fedora) vs. `apt`/`dpkg` (Ubuntu/Debian) to apply consistent system configurations across environments.
- **Safe Execution Modes:** Supports `--dry-run` (previews planned changes without modifying the host), `--apply` (idempotent system provisioning), and `--cleanup` (cleanly detaches loopback LVM storage, removes test users/groups, and restores configs).
- **Defensive Bash & Validation:** Enforces `set -euo pipefail`, validates `sshd_config` syntax (`sshd -t`) before reloading SSH, and verifies `/etc/sudoers.d/` rules with `visudo -cf`.
- **Loopback LVM Automation:** Safely provisions Physical Volumes, Volume Groups, Logical Volumes, persistent `/etc/fstab` UUID mounts, and online filesystem resizing (`lvextend -r`) without requiring an extra physical disk.
- **Automated `systemd` Compliance Auditing:** Schedules hourly background audits via a `systemd` `.service` and `.timer` unit running `audit.py` to generate terminal PASS/FAIL reports and structured `report.json` artifacts.
- **CI Quality Gates:** GitHub Actions workflow runs `ShellCheck` static analysis on all Bash scripts and `pytest` unit tests on the Python compliance auditor on every push.

---

## Architecture

```text
+-------------------------------------------------------------------+
|                         setup.sh (CLI)                            |
|               [--dry-run] | [--apply] | [--cleanup]               |
+---------------------------------+---------------------------------+
                                  |
       +--------------------------+--------------------------+
       v                          v                          v
+--------------+          +---------------+          +--------------+
| packages.sh  |          |   users.sh    |          |permissions.sh|
| dnf / apt    |          | devops_team   |          | SGID (2775)  |
| rpm/dpkg -V  |          | chage / sudo  |          | POSIX ACLs   |
+--------------+          +---------------+          +--------------+
       |                          |                          |
       v                          v                          v
+--------------+          +---------------+          +--------------+
|  storage.sh  |          |  security.sh  |          | services.sh  |
| 600MB Loop   |          | sshd -t       |          | systemd unit |
| PV/VG/LV     |          | firewalld/ufw |          | hourly timer |
| lvextend -r  |          | SELinux ctx   |          | audit.py     |
+--------------+          +---------------+          +--------------+
                                  |
                                  v
+-------------------------------------------------------------------+
|               audit.py (Compliance & Health Auditor)              |
|        CLI PASS/FAIL Table  +  Structured JSON (report.json)      |
+-------------------------------------------------------------------+
```

---

## RHEL Administration Coverage

| Administration Domain | Module | Key Tools & Implementation Details |
| :--- | :--- | :--- |
| **Package Management** | `modules/packages.sh` | Cross-distro `dnf`/`apt-get` installation, package integrity verification (`rpm -V` / `dpkg -V`), and cache cleanup |
| **User & Group Management** | `modules/users.sh` | Creates `devops_team` group and service accounts (`app_runner`, `sec_auditor`), enforces 90-day password aging (`chage -M 90`), and configures scoped `sudoers` rules (`visudo -cf`) |
| **File Permissions & ACLs** | `modules/permissions.sh` | Provisions `/srv/app_data` with SGID group inheritance (`chmod 2775`), fine-grained POSIX ACLs (`setfacl`/`getfacl`), and restrictive `600` permissions on sensitive configs |
| **Storage Management (LVM)** | `modules/storage.sh` | Creates a 600MB loopback block device (`fallocate` + `losetup`), initializes `pvcreate`, `vgcreate`, and `lvcreate`, formats `ext4`, mounts via `/etc/fstab` UUID, and tests `lvextend -r` |
| **Security & SELinux** | `modules/security.sh` | Hardens `/etc/ssh/sshd_config` (`PermitRootLogin no`, `MaxAuthTries 3`), configures `firewalld`/`ufw`, and enforces SELinux contexts (`semanage fcontext`, `restorecon`) |
| **Process & Service Management** | `modules/services.sh` & `audit.py` | Deploys `sysadmin-audit.service` and `sysadmin-audit.timer` via `systemctl`, and inspects top CPU/memory processes (`ps`) |

---

## Repository Structure

```text
rhel-sysadmin-automation/
├── .github/workflows/ci.yml       # ShellCheck linting + pytest CI pipeline
├── modules/
│   ├── packages.sh                # Package installation & verification
│   ├── users.sh                   # Users, groups, password aging, sudoers
│   ├── permissions.sh             # SGID directories & POSIX ACLs
│   ├── storage.sh                 # Loopback LVM provisioning & fstab persistence
│   ├── security.sh                # SSH hardening, firewall & SELinux enforcement
│   └── services.sh                # systemd service & timer installation
├── systemd/
│   ├── sysadmin-audit.service     # Oneshot systemd unit running audit.py
│   └── sysadmin-audit.timer       # Hourly systemd timer trigger
├── tests/
│   └── test_audit.py              # pytest unit tests for compliance checks
├── setup.sh                       # Main CLI orchestrator (--dry-run, --apply, --cleanup)
├── audit.py                       # Python system & security compliance auditor
└── README.md
```

---

## Quick Start

```bash
chmod +x setup.sh audit.py modules/*.sh

# 1. Preview changes safely without modifying the host
./setup.sh --dry-run

# 2. Apply provisioning, LVM storage, hardening, and systemd timer
sudo ./setup.sh --apply

# 3. Run manual compliance audit and export JSON report
sudo python3 audit.py --output report.json

# 4. Tear down loopback LVM, users, and configs cleanly
sudo ./setup.sh --cleanup
```

### Sample Audit Output

```text
[PASS] User 'app_runner' exists and belongs to 'devops_team'
[PASS] Sudoers policy '/etc/sudoers.d/devops_team' syntax verified
[PASS] Directory '/srv/app_data' has SGID (2775) and valid POSIX ACLs
[PASS] LVM volume '/dev/vg_sysadmin/lv_data' mounted at '/mnt/app_storage'
[PASS] SSH root login disabled in /etc/ssh/sshd_config
[PASS] Firewall service is active
[INFO] SELinux mode: Enforcing / Permissive
[INFO] Systemd timer 'sysadmin-audit.timer' is active
```

---

## Running Tests

```bash
# Lint all Bash scripts
shellcheck setup.sh modules/*.sh

# Run Python unit tests
pytest
```
