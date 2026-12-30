"""Tests für Kernwacht 4.0.0: Versionsverwaltung, neue Parser, UI-Invarianten."""
from __future__ import annotations

import re
import sys
from pathlib import Path

SRC_DIR = Path(__file__).resolve().parent.parent / "src"
sys.path.insert(0, str(SRC_DIR))


def test_version_pins_skip_hold_unpin(tmp_path):
    from kernwacht.backend import version_pins as vp

    p = tmp_path / "pinned.json"
    item = {"id": "flatpak:user:org.videolan.VLC", "name": "VLC", "version": "3.0.21"}

    # Anfangs nichts gepinnt
    active, pinned = vp.apply_pins([item], vp.load_pins(p))
    assert len(active) == 1 and len(pinned) == 0

    # Nur diese Version überspringen → neue Version kommt wieder durch
    vp.skip_version(vp.item_pin_key(item), "3.0.21", "VLC", path=p)
    active, pinned = vp.apply_pins([item], vp.load_pins(p))
    assert len(active) == 0 and len(pinned) == 1
    assert pinned[0]["pin_reason"] == "skipped"

    newer = {**item, "version": "3.0.22"}
    active, pinned = vp.apply_pins([newer], vp.load_pins(p))
    assert len(active) == 1 and len(pinned) == 0

    # Dauerhaft einfrieren → blockiert auch neue Versionen
    vp.hold_item(vp.item_pin_key(item), "VLC", path=p)
    active, pinned = vp.apply_pins([newer], vp.load_pins(p))
    assert len(active) == 0 and len(pinned) == 1
    assert pinned[0]["pin_reason"] == "held"

    # Wieder aktivieren
    vp.unpin_item(vp.item_pin_key(item), path=p)
    active, pinned = vp.apply_pins([item, newer], vp.load_pins(p))
    assert len(active) == 2 and len(pinned) == 0


def test_pipx_and_snap_parsers():
    from kernwacht.backend.updater import parse_pipx_list, parse_snap_refresh_list

    pipx_json = """
    {
      "venvs": {
        "ruff": {"metadata": {"main_package": {"package_version": "0.9.1"}}},
        "httpie": {"metadata": {"main_package": {"package_version": "3.2.3"}}},
        "bad/name": {"metadata": {"main_package": {"package_version": "1.0.0"}}}
      }
    }
    """
    items = parse_pipx_list(pipx_json)
    assert [i["name"] for i in items] == ["httpie", "ruff"]
    assert all(i["source"] == "pipx" for i in items)

    snap_out = """Name     Version   Rev    Size   Publisher    Notes
firefox  135.0.1   5600   250MB  mozilla✓     -
All snaps up to date.
"""
    snaps = parse_snap_refresh_list(snap_out)
    assert len(snaps) == 1
    assert snaps[0]["name"] == "firefox"
    assert snaps[0]["version"] == "135.0.1"
    assert snaps[0]["manual"] is True


def test_history_apt_and_pacman_parsers():
    from kernwacht.backend.history import parse_apt_history, parse_pacman_history

    apt_log = """
Start-Date: 2026-12-20  10:15:30
Commandline: apt upgrade -y
Upgrade: curl:amd64 (8.5.0-1, 8.5.0-2), openssl:amd64 (3.0.13-1, 3.0.14-1)
End-Date: 2026-12-20  10:16:00
"""
    apt_txs = parse_apt_history(apt_log)
    assert len(apt_txs) == 1
    assert apt_txs[0]["action"] == "Upgrade"
    assert apt_txs[0]["count"] == 2

    pac_log = """[2026-12-21T08:00:10+0100] [ALPM] upgraded firefox (134.0-1 -> 135.0-1)
[2026-12-21T08:00:12+0100] [ALPM] installed ripgrep (14.1.0-1)
"""
    pac_txs = parse_pacman_history(pac_log)
    assert len(pac_txs) == 2
    assert pac_txs[0]["action"] == "Install"
    assert pac_txs[1]["action"] == "Upgrade"


def test_process_groups_unescapes_systemd_and_filters_helpers():
    from kernwacht.backend.process_groups import group_processes, scope_to_app

    assert scope_to_app(r"app-antigravity\x2dapp-12345.scope") == "antigravity-app"

    procs = [
        {"pid": 100, "name": "polkit-kde-auth", "cmd": "/usr/libexec/kf6/polkit-kde-authentication-agent-1",
         "cpu": 0.0, "rss": 50 * 1024**2, "is_user": True, "cgroup_scope": ""},
        {"pid": 101, "name": "antigravity", "cmd": "/opt/antigravity/antigravity",
         "cpu": 1.5, "rss": 200 * 1024**2, "is_user": True,
         "cgroup_scope": r"app-antigravity\x2dapp-12345.scope"},
    ]
    groups = group_processes(procs, own_pid=999)
    by_id = {g["id"]: g for g in groups}
    assert "app:antigravity-app" in by_id
    assert by_id["app:antigravity-app"]["kind"] == "app"
    assert procs[0]["group"] == "system"


def test_short_distro_name_strips_parenthetical(monkeypatch):
    from kernwacht.backend import util

    monkeypatch.setattr(util, "distro_pretty_name",
                        lambda: "Fedora Linux 45 (KDE Plasma Desktop Edition)")
    assert util.short_distro_name() == "Fedora Linux 45"


def test_theme_rgba_uses_normalized_floats():
    """Verhindert den Qt.rgba(38, 41, 53, 0.66) → Weiß-Bug in Theme.qml."""
    theme_text = (SRC_DIR / "kernwacht" / "qml" / "Kernwacht" / "Theme.qml").read_text(encoding="utf-8")
    for m in re.finditer(r"Qt\.rgba\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)\s*\)", theme_text):
        r, g, b, a = (float(m.group(i)) for i in range(1, 5))
        assert 0.0 <= r <= 1.0 and 0.0 <= g <= 1.0 and 0.0 <= b <= 1.0 and 0.0 <= a <= 1.0, (
            f"Qt.rgba außerhalb 0..1 gefunden: {m.group(0)}"
        )


def test_updates_view_no_busy_shadowing():
    """Stellt sicher, dass PrimaryButton { busy: true } root.busy/root.checking nutzt."""
    txt = (SRC_DIR / "kernwacht" / "qml" / "views" / "UpdatesView.qml").read_text(encoding="utf-8")
    assert "visible: checking || busy" not in txt
    assert "visible: !checking && !busy" not in txt
