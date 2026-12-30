"""Tests für Kernwacht 5.0.0: Apple Dark Mode, Command Palette, Bugfixes & Steuerung."""
from __future__ import annotations

import os
import re
import sys
from pathlib import Path

SRC_DIR = Path(__file__).resolve().parent.parent / "src"
QML_DIR = SRC_DIR / "kernwacht" / "qml"
sys.path.insert(0, str(SRC_DIR))


def test_theme_apple_dark_mode_and_normalized_rgba():
    txt = (QML_DIR / "Kernwacht" / "Theme.qml").read_text(encoding="utf-8")
    assert '"#1C1C1E"' in txt
    assert '"#161618"' in txt
    assert '"#252527"' in txt
    assert '"#0A84FF"' in txt
    assert "Qt.transparent" not in txt
    for m in re.finditer(r"Qt\.rgba\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)\s*\)", txt):
        vals = [float(m.group(i)) for i in range(1, 5)]
        assert all(0.0 <= v <= 1.0 for v in vals), f"Invalid Qt.rgba: {m.group(0)}"


def test_command_palette_and_shortcuts_exist_and_wired():
    assert (QML_DIR / "components" / "CommandPalette.qml").is_file()
    assert (QML_DIR / "components" / "ShortcutsDialog.qml").is_file()
    main_qml = (QML_DIR / "Main.qml").read_text(encoding="utf-8")
    assert 'sequence: "Ctrl+K"' in main_qml
    assert 'sequence: "Ctrl+,"' in main_qml
    assert 'sequence: "Ctrl+/"' in main_qml
    assert "CommandPalette {" in main_qml
    assert "ShortcutsDialog {" in main_qml
    # Keine alten Ambient-Glow-Blobs im Hauptfenster
    assert "ambientCanvas" not in main_qml


def test_text_scale_matches_between_main_and_settings():
    main_qml = (QML_DIR / "Main.qml").read_text(encoding="utf-8")
    settings_qml = (QML_DIR / "views" / "SettingsView.qml").read_text(encoding="utf-8")
    assert "1.25" in main_qml and "1.12" in main_qml
    assert "1.25" in settings_qml and "1.12" in settings_qml
    assert "1.3 : (i === 1 ? 1.15" not in settings_qml


def test_updates_view_uses_active_total_and_selected_sizes():
    txt = (QML_DIR / "views" / "UpdatesView.qml").read_text(encoding="utf-8")
    assert "function allSelected()" in txt
    assert "totalSelected() >= root.activeTotalCount" in txt
    assert "root.fwItems.forEach(function (x, i) { if (selFw[" in txt
    assert "root.runtimeItems.forEach(function (x, i) { if (selRuntime[" in txt
    assert "root.toolItems.forEach(function (x, i) { if (selTools[" in txt
    assert "root.openHistory()" in txt
    assert "visibleTotalCount === 0" in txt
    assert "Filter zurücksetzen" in txt
    # Original-Index-Fix in install()
    assert "saKeys.push(k)" in txt
    assert "aiKeys.push(k)" in txt


def test_activity_view_exposes_telemetry_reclaim_and_renice():
    txt = (QML_DIR / "views" / "ActivityView.qml").read_text(encoding="utf-8")
    assert "backend.reclaimableList" in txt
    assert "backend.reclaimProcesses" in txt
    assert "backend.renice" in txt
    assert "Swap" in txt and "zRAM" in txt
    assert "Laufwerk-Aktivität" in txt
    assert "Netzwerk" in txt
    # Keine redundanten ALL-CAPS-Labels über identischen Titeln
    assert 'text: "PROZESSOR"' not in txt
    assert 'text: "ARBEITSSPEICHER"' not in txt
    assert 'text: "SPEICHERPLATZ"' not in txt


def test_backend_open_parent_and_autostart_dir(tmp_path, monkeypatch):
    os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
    from PySide6.QtGui import QGuiApplication
    from kernwacht.main import Backend

    app = QGuiApplication.instance() or QGuiApplication([])
    b = Backend()
    f = tmp_path / "demo.AppImage"
    f.write_text("x", encoding="utf-8")
    opened = []
    from PySide6.QtGui import QDesktopServices
    monkeypatch.setattr(QDesktopServices, "openUrl", lambda url: (opened.append(url.toLocalFile()) or True))
    assert b.openParentPath(str(f)) is True
    assert opened[-1] == str(tmp_path)
    assert b.openParentPath(str(tmp_path / "no-such-dir" / "missing.AppImage")) is False
    ad = b.autostartDir()
    assert ad.endswith(".config/autostart")
    assert Path(ad).is_dir()
    _ = app


def test_command_palette_opens_and_closes_without_warnings():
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
        # Command Palette öffnen & Aktionen prüfen
        win.openCommandPalette()
        app.processEvents()
        actions = win.buildPaletteActions()
        if hasattr(actions, "toVariant"):
            actions = actions.toVariant()
        ids = {a["id"] for a in actions}
        assert {"nav-updates", "nav-apps", "nav-discover", "nav-activity", "nav-settings",
                "upd-check", "care-clean", "theme-dark", "theme-light", "shortcuts"}.issubset(ids)
        assert msgs == [], f"QML-Warnungen: {msgs}"
    finally:
        qInstallMessageHandler(prev)
