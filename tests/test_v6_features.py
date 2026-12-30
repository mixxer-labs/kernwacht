"""Tests für Kernwacht 6.0.0: Auto-Self-Update, Snapshots, erweiterte Pins,
App-Kategorien, Flatpak-Berechtigungen, Favoriten, Export & 5-Tab-QML."""
from __future__ import annotations

import json
import os
import sys
import time
from pathlib import Path

SRC_DIR = Path(__file__).resolve().parent.parent / "src"
QML_DIR = SRC_DIR / "kernwacht" / "qml"
sys.path.insert(0, str(SRC_DIR))


def test_self_update_repo_migration_and_releases_list():
    from kernwacht.backend import self_update as su

    assert su.DEFAULT_REPO == "mixxer-labs/kernwacht"
    assert su._asset_url_ok(
        "https://github.com/mixxer-labs/kernwacht/releases/download/v6.0.0/kernwacht-6.0.0.tar.gz",
        "mixxer-labs/kernwacht",
    )
    # Altes umgezogenes Repo wird weiter sicher erkannt
    assert su._asset_url_ok(
        "https://github.com/mixxermannipro/kernwacht/releases/download/v5.0.0/kernwacht-5.0.0.tar.gz",
        "mixxer-labs/kernwacht",
    )
    assert not su._asset_url_ok(
        "https://evil.example/mixxer-labs/kernwacht/releases/download/v6.0.0/kernwacht-6.0.0.tar.gz",
        "mixxer-labs/kernwacht",
    )

    payload = [
        {
            "tag_name": "v6.1.0", "name": "Kernwacht 6.1.0",
            "draft": False, "prerelease": False,
            "published_at": "2027-01-05T10:00:00Z", "body": "- Feature A\n- Fix B",
            "html_url": "https://github.com/mixxer-labs/kernwacht/releases/tag/v6.1.0",
            "assets": [{
                "name": "kernwacht-6.1.0.tar.gz",
                "browser_download_url": "https://github.com/mixxer-labs/kernwacht/releases/download/v6.1.0/kernwacht-6.1.0.tar.gz",
                "size": 210000,
            }],
        },
        {
            "tag_name": "v6.0.0", "name": "Kernwacht 6.0.0",
            "draft": False, "prerelease": False,
            "published_at": "2026-12-30T10:00:00Z", "body": "Großes Release",
            "html_url": "https://github.com/mixxer-labs/kernwacht/releases/tag/v6.0.0",
            "assets": [],
        },
        {
            "tag_name": "v6.2.0-beta1", "draft": False, "prerelease": True,
            "assets": [],
        },
    ]
    rels = su.parse_releases_list(payload, "6.0.0", su.DEFAULT_REPO)
    assert [r["version"] for r in rels] == ["6.1.0", "6.0.0"]
    assert rels[0]["status"] == "available"
    assert rels[0]["notes"] == "- Feature A\n- Fix B"
    assert rels[1]["status"] == "current"


def test_version_pins_meta_export_import_and_clear(tmp_path):
    from kernwacht.backend import version_pins as vp

    p = tmp_path / "pinned.json"
    vp.skip_version("flatpak:user:org.videolan.VLC", "3.0.21", "VLC",
                    reason="Abwarten bis Codec-Fix", source="flatpak", path=p)
    vp.hold_item("dnf:kernel.x86_64", "Kernel",
                 reason="Treiber-Kompatibilität", source="dnf", path=p)

    entries = vp.list_entries(p)
    assert len(entries) == 2
    by_key = {e["key"]: e for e in entries}
    assert by_key["flatpak:user:org.videolan.VLC"]["label"] == "VLC"
    assert by_key["flatpak:user:org.videolan.VLC"]["note"] == "Abwarten bis Codec-Fix"
    assert by_key["dnf:kernel.x86_64"]["source"] == "dnf"

    exported = vp.export_pins_json(p)
    p2 = tmp_path / "imported.json"
    res = vp.import_pins_json(exported, merge=False, path=p2)
    assert res["imported_skipped"] == 1
    assert res["imported_held"] == 1
    assert len(vp.list_entries(p2)) == 2

    vp.clear_pins("skipped", path=p2)
    assert len(vp.list_entries(p2)) == 1
    vp.clear_pins("all", path=p2)
    assert vp.list_entries(p2) == []


def test_snapshots_create_list_diff_delete(tmp_path):
    from kernwacht.backend import snapshots as sn

    s1 = sn.create_snapshot(
        label="Vor Update", trigger="preupdate", base_dir=tmp_path,
        packages={"firefox": "135.0", "curl": "8.5.0", "old-pkg": "1.0"},
        flatpaks={"flatpak:user:org.videolan.VLC": "3.0.20"},
        kernwacht_version="5.0.0",
    )
    time.sleep(1.05)
    s2 = sn.create_snapshot(
        label="Nach Update", trigger="manual", base_dir=tmp_path,
        packages={"firefox": "136.0", "curl": "8.5.0", "new-pkg": "2.0"},
        flatpaks={"flatpak:user:org.videolan.VLC": "3.0.21"},
        kernwacht_version="6.0.0",
    )
    listed = sn.list_snapshots(tmp_path)
    assert len(listed) == 2
    assert listed[0]["id"] == s2["id"]

    a = sn.load_snapshot(s1["id"], tmp_path)
    b = sn.load_snapshot(s2["id"], tmp_path)
    diff = sn.diff_snapshots(a, b)
    assert diff["counts"] == {"added": 1, "upgraded": 2, "removed": 1}
    assert any(x["name"] == "firefox" and x["old"] == "135.0" and x["new"] == "136.0" for x in diff["upgraded"])
    assert any(x["name"] == "new-pkg" for x in diff["added"])
    assert any(x["name"] == "old-pkg" for x in diff["removed"])

    assert sn.delete_snapshot(s1["id"], tmp_path) is True
    assert sn.delete_snapshot("../evil", tmp_path) is False
    assert len(sn.list_snapshots(tmp_path)) == 1


def test_app_categories_permissions_and_markdown_export():
    from kernwacht.backend.app_manager import (
        format_apps_markdown, map_desktop_category, parse_flatpak_permissions,
    )

    assert map_desktop_category("GTK;Office;WordProcessor;") == "Büro"
    assert map_desktop_category("Development;IDE;") == "Entwicklung"
    assert map_desktop_category("AudioVideo;Player;") == "Medien"
    assert map_desktop_category("UnknownCat;") == "Sonstige"

    perms_txt = """
[Context]
shared=network;ipc;
sockets=wayland;pulseaudio;ssh-auth;
devices=dri;all;
filesystems=host;xdg-download;
"""
    perms = parse_flatpak_permissions(perms_txt)
    labels = {p["label"]: p["risk"] for p in perms}
    assert labels["Netzwerk"] == "normal"
    assert labels["Alle Dateien"] == "high"
    assert labels["SSH-Schlüssel"] == "high"
    assert labels["Alle Geräte / USB"] == "high"
    assert labels["Downloads"] == "normal"

    md = format_apps_markdown([
        {"name": "Firefox", "version": "136.0", "source": "Systempaket", "pkg": "firefox"},
        {"name": "VLC", "version": "3.0.21", "source": "Flatpak", "app_id": "org.videolan.VLC"},
    ])
    assert "**Firefox**" in md and "`136.0`" in md
    assert "org.videolan.VLC" in md


def test_settings_default_auto_install_and_auto_snapshot(tmp_path, monkeypatch):
    from kernwacht.backend import settings as st_mod

    monkeypatch.setattr(st_mod, "CONFIG_FILE", tmp_path / "config.json")
    svc = st_mod.SettingsService()
    assert svc.get("app_auto_install") is True
    assert svc.get("auto_snapshot_before_update") is True


def test_versions_view_and_all_five_tabs_zero_warnings():
    os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
    os.environ.setdefault("QQC2_STYLE", "Basic")
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    from PySide6.QtCore import qInstallMessageHandler
    from PySide6.QtGui import QGuiApplication
    from PySide6.QtQml import QQmlApplicationEngine
    from kernwacht.main import Backend

    app = QGuiApplication.instance() or QGuiApplication([])
    msgs: list[str] = []
    prev = qInstallMessageHandler(lambda t, c, m: msgs.append(f"{t.name}: {m}"))
    try:
        b = Backend()
        eng = QQmlApplicationEngine()
        eng.addImportPath(str(QML_DIR))
        eng.rootContext().setContextProperty("backend", b)
        eng.load(str(QML_DIR / "Main.qml"))
        assert eng.rootObjects()
        win = eng.rootObjects()[0]
        for idx in range(5):
            win.setProperty("currentIndex", idx)
            app.processEvents()
        # Check Command Palette includes v6 actions
        actions = win.buildPaletteActions()
        if hasattr(actions, "toVariant"):
            actions = actions.toVariant()
        ids = {a["id"] for a in actions}
        assert {"nav-versions", "nav-versions-snaps", "nav-versions-pins",
                "snap-create", "apps-export", "kw-check"}.issubset(ids)
        assert msgs == [], f"QML-Warnungen: {msgs}"
    finally:
        qInstallMessageHandler(prev)
