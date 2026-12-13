import json
import os
import stat
from unittest.mock import MagicMock, patch

import audit


def test_check_ssh_hardening_pass(tmp_path):
    cfg = tmp_path / "sshd_config"
    cfg.write_text(
        "Port 22\n"
        "PermitRootLogin no\n"
        "MaxAuthTries 3\n"
        "X11Forwarding no\n",
        encoding="utf-8",
    )
    res = audit.check_ssh_hardening(str(cfg))
    assert res["status"] == "PASS"


def test_check_ssh_hardening_fail(tmp_path):
    cfg = tmp_path / "sshd_config"
    cfg.write_text("PermitRootLogin yes\nMaxAuthTries 6\n", encoding="utf-8")
    res = audit.check_ssh_hardening(str(cfg))
    assert res["status"] == "FAIL"


@patch("audit.run_cmd")
@patch("os.stat")
@patch("os.path.isfile", return_value=True)
@patch("os.path.isdir", return_value=True)
def test_check_permissions_and_acls_pass(mock_isdir, mock_isfile, mock_stat, mock_run_cmd):
    dir_stat = MagicMock()
    dir_stat.st_mode = stat.S_IFDIR | stat.S_ISGID | 0o775

    file_stat = MagicMock()
    file_stat.st_mode = stat.S_IFREG | 0o600

    mock_stat.side_effect = [dir_stat, file_stat]
    mock_run_cmd.return_value = (
        0,
        "user:sec_auditor:r-x\ndefault:group:devops_team:rwx\n",
        "",
    )

    res = audit.check_permissions_and_acls("/srv/app_data", "/srv/app_data/.app_secrets.env")
    assert res["status"] == "PASS"
    assert res["details"]["sgid_enabled"] is True
    assert res["details"]["secret_file_0600"] is True


@patch("audit.run_cmd")
@patch("os.path.exists", return_value=True)
@patch("pwd.getpwnam")
@patch("grp.getgrnam")
def test_check_users_and_sudoers_pass(mock_grp, mock_pwd, mock_exists, mock_run_cmd):
    mock_run_cmd.return_value = (0, "/etc/sudoers.d/devops_team: parsed OK", "")
    res = audit.check_users_and_sudoers()
    assert res["status"] == "PASS"


@patch("shutil.disk_usage")
@patch("os.path.exists", return_value=True)
@patch("audit.run_cmd")
def test_check_lvm_storage_pass(mock_run_cmd, mock_exists, mock_disk_usage):
    mock_run_cmd.side_effect = [
        (0, "/mnt/app_storage /dev/mapper/vg_sysadmin-lv_data ext4 rw", ""),
        (0, "  lv_data vg_sysadmin", ""),
    ]
    mock_disk_usage.return_value = MagicMock(total=500_000_000, used=50_000_000)

    res = audit.check_lvm_storage("/mnt/app_storage")
    assert res["status"] == "PASS"
    assert res["details"]["disk_usage_percent"] == 10.0


@patch("audit.collect_top_processes", return_value=[{"pid": "1", "command": "systemd", "cpu_percent": "0.1", "mem_percent": "0.2"}])
@patch("audit.check_firewall_and_selinux", return_value={"check": "firewall_and_selinux", "status": "PASS", "details": {}})
@patch("audit.check_ssh_hardening", return_value={"check": "ssh_hardening", "status": "PASS", "details": {}})
@patch("audit.check_lvm_storage", return_value={"check": "lvm_storage", "status": "PASS", "details": {}})
@patch("audit.check_permissions_and_acls", return_value={"check": "permissions_and_acls", "status": "PASS", "details": {}})
@patch("audit.check_users_and_sudoers", return_value={"check": "users_and_sudoers", "status": "PASS", "details": {}})
def test_run_audit_generates_json_report(
    mock_u, mock_p, mock_l, mock_s, mock_f, mock_procs, tmp_path
):
    report_file = tmp_path / "report.json"
    result = audit.run_audit(str(report_file))
    assert result["overall_status"] == "PASS"
    assert os.path.isfile(report_file)

    loaded = json.loads(report_file.read_text(encoding="utf-8"))
    assert loaded["overall_status"] == "PASS"
    assert len(loaded["checks"]) == 5
