"""Robustheitstests: Parser, Teilfehler, ehrliche Abrechnung."""
from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path
from types import SimpleNamespace

import pytest

SRC_DIR = Path(__file__).resolve().parent.parent / "src"
sys.path.insert(0, str(SRC_DIR))


@pytest.fixture(scope="module")
def qapp():
    os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
    os.environ.setdefault("QQC2_STYLE", "Basic")
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    from PySide6.QtGui import QGuiApplication

    app = QGuiApplication.instance()
    if app is None:
        app = QGuiApplication([])
    yield app


def test_parse_apt_search_installed_and_dev_filter():
    from kernwacht.backend.app_manager import parse_apt_search

    text = "firefox - Webbrowser\nlibfirefox-dev - Development files\nvlc - Mediaplayer\n"
    items = parse_apt_search(text, {"vlc"}, query="firefox")
    names = [i["name"] for i in items]
    assert "firefox" in names and "vlc" in names
    assert not any(n.endswith("-dev") for n in names)
    vlc = next(i for i in items if i["name"] == "vlc")
    assert vlc["installed"] is True and vlc["remote"] == "apt"
    assert next(i for i in items if i["name"] == "firefox")["installed"] is False


def test_parse_pacman_search_block():
    from kernwacht.backend.app_manager import parse_pacman_search

    text = "extra/firefox 140.0-1\n    Webbrowser\ncommunity/vlc 3.0.21-1\n    Mediaplayer\n"
    items = parse_pacman_search(text, {"vlc"})
    assert {i["name"] for i in items} == {"firefox", "vlc"}
    ff = next(i for i in items if i["name"] == "firefox")
    assert ff["version"] == "140.0-1"
    assert ff["desc"] == "Webbrowser"
    assert ff["remote"] == "extra"
    assert next(i for i in items if i["name"] == "vlc")["installed"] is True


def test_parse_zypper_search_table():
    from kernwacht.backend.app_manager import parse_zypper_search

    text = ("S | Name | Summary | Type\n"
            "i | firefox | Webbrowser | package\n"
            "  | vlc | Mediaplayer | package\n")
    items = parse_zypper_search(text, {"firefox"})
    assert {i["name"] for i in items} == {"firefox", "vlc"}
    ff = next(i for i in items if i["name"] == "firefox")
    assert ff["installed"] is True
    assert ff["desc"] == "Webbrowser"


def _svc():
    from kernwacht.backend.updater import UpdaterService

    return UpdaterService.__new__(UpdaterService)


def test_flatpak_missing_binary_not_failed(monkeypatch):
    from kernwacht.backend import updater

    monkeypatch.setattr(updater, "which", lambda *_a, **_k: None)
    svc = _svc()
    items, failed = svc._check_flatpak()
    assert items == [] and failed is False
    items, failed = svc._check_flatpak_runtimes()
    assert items == [] and failed is False


def test_flatpak_rc_failure_is_failed(monkeypatch):
    from kernwacht.backend import updater

    monkeypatch.setattr(updater, "which", lambda *_a, **_k: "/usr/bin/flatpak")
    monkeypatch.setattr(updater, "run",
                        lambda *a, **k: subprocess.CompletedProcess([], 1, "", "offline"))
    svc = _svc()
    items, failed = svc._check_flatpak()
    assert items == [] and failed is True


def test_flatpak_rc0_empty_not_failed(monkeypatch):
    from kernwacht.backend import updater

    monkeypatch.setattr(updater, "which", lambda *_a, **_k: "/usr/bin/flatpak")
    monkeypatch.setattr(updater, "run",
                        lambda *a, **k: subprocess.CompletedProcess([], 0, "", ""))
    svc = _svc()
    items, failed = svc._check_flatpak()
    assert items == [] and failed is False


def test_needs_reboot_generic_flag(monkeypatch):
    from kernwacht.backend import updater

    class FakePath(Path):
        def exists(self):  # noqa: D102
            return str(self) == "/run/reboot-required"

    monkeypatch.setattr(updater, "Path", FakePath)
    monkeypatch.setattr(updater, "which", lambda *_a, **_k: None)
    assert _svc().needs_reboot() is True


def _stubbed_svc(monkeypatch, firmware_items, all_fail=False):
    from kernwacht.backend import updater

    svc = _svc()
    svc.checkProgress = SimpleNamespace(emit=lambda *a: None)

    def boom(*a, **k):
        raise RuntimeError("kaputt")

    svc._check_dnf = boom
    svc._check_flatpak = boom
    svc._check_flatpak_runtimes = boom
    svc._check_firmware = (boom if all_fail else lambda refresh=False: list(firmware_items))
    svc._check_tools = lambda: ([], [], [])
    svc._check_standalone = lambda: ([], [])
    svc._check_appimages = lambda: []
    svc._enrich_dnf_items = lambda items: None
    svc._enrich_flatpak_items = lambda items: None
    svc._enrich_flatpak_runtime_items = lambda items: None
    svc.needs_reboot = lambda: False
    monkeypatch.setattr(updater, "save_json", lambda *a, **k: None)
    return svc


def test_check_all_partial_firmware_only(monkeypatch):
    svc = _stubbed_svc(monkeypatch, [{"id": "fw1", "name": "BIOS"}])
    result = svc._check_all(False)
    assert result["total"] >= 1
    assert result["firmware"] and result["firmware"][0]["id"] == "fw1"


def test_check_all_all_fail_raises(monkeypatch):
    svc = _stubbed_svc(monkeypatch, [], all_fail=True)
    with pytest.raises(RuntimeError):
        svc._check_all(False)


def test_rm_failure_is_recorded(qapp, monkeypatch):
    from kernwacht.backend.install_flow import InstallController

    ctl = InstallController()
    monkeypatch.setattr(ctl._runner, "start", lambda *a, **k: True)
    target = Path.home() / "kernwacht-rm-test-target"
    ctl.start_job([("rm", [str(target)])], {}, "clean")
    ctl._on_runner_done(1, "Entferne kernwacht-rm-test-target …")
    assert "rm" in ctl._results["failed"]


def test_rm_success_is_recorded(qapp, monkeypatch):
    from kernwacht.backend.install_flow import InstallController

    ctl = InstallController()
    monkeypatch.setattr(ctl._runner, "start", lambda *a, **k: True)
    target = Path.home() / "kernwacht-rm-test-target"
    ctl.start_job([("rm", [str(target)])], {}, "clean")
    ctl._on_runner_done(0, "Entferne kernwacht-rm-test-target …")
    assert ctl._results["ok"] >= 1 and "rm" not in ctl._results["failed"]
