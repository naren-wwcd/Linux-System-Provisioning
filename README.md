# rhel-sysadmin-automation

A modular, cross-distribution Linux System Provisioning, Security Hardening, LVM Storage, and Compliance Auditing toolkit built with **Bash**, **Python 3**, and **systemd**.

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

|  packages.sh |          |   users.sh    |          |permissions.sh|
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
```

## Quick Start

```bash
chmod +x setup.sh audit.py modules/*.sh

# 1. Preview changes safely without modifying the host
./setup.sh --dry-run

# 2. Apply provisioning, LVM storage, hardening, and systemd timer
sudo ./setup.sh --apply

# 3. Run manual compliance audit
sudo python3 audit.py --output report.json

# 4. Tear down loopback LVM, users, and configs cleanly
sudo ./setup.sh --cleanup
```
