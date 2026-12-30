"""Leichter Oneshot-Check für den systemd --user Timer.

Prüft alle günstigen Quellen parallel (Systempakete, Flatpak-Apps und
-Laufzeiten, npm/Cargo/rustup/pipx sowie eigenständige Apps) und beendet
sich sofort danach. Benachrichtigt bei Bedarf per notify-send.

Bei aktiviertem ``app_auto_install`` (Standard: ein) installiert der Timer
neue stabile Kernwacht-Releases aus GitHub vollautomatisch im Benutzerordner
(mit doppelter SHA-256-Prüfung, Backup und Rollback bei Fehlern).
"""
from __future__ import annotations

import os
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

_here = Path(__file__).resolve().parent
for _cand in (_here, _here.parent.parent):
    if (_cand / "kernwacht").is_dir() and str(_cand) not in sys.path:
        sys.path.insert(0, str(_cand))

from kernwacht.backend.updater import UpdaterService  # noqa: E402
from kernwacht.backend.util import CONFIG_FILE, LAST_CHECK_FILE, load_json, save_json  # noqa: E402


def _check_and_maybe_autoupdate_kernwacht(cfg: dict) -> None:
    if cfg.get("app_updates_enabled", True) is False:
        return
    try:
        from kernwacht import __version__ as _app_version
        from kernwacht.backend.self_update import (
            CHECK_INTERVAL_S, DEFAULT_REPO, compare_versions,
            detect_install_mode, fetch_latest, install_release_sync,
            load_cache, save_cache, valid_repo)
        from kernwacht.backend.util import run as _notify_run

        cache = load_cache()
        try:
            cache_ts = int(cache.get("ts") or 0)
        except (TypeError, ValueError):
            cache_ts = 0
        rel = None
        env_repo = os.environ.get("KERNWACHT_UPDATE_REPO", "")
        repo = env_repo if valid_repo(env_repo) else DEFAULT_REPO
        if time.time() - cache_ts >= CHECK_INTERVAL_S:
            rel = fetch_latest(repo=repo, current_version=_app_version)
            save_cache({"ts": int(time.time()),
                        **(rel or {"version": _app_version})})
        elif cache.get("asset_url") and compare_versions(str(cache.get("version") or ""), _app_version) > 0:
            rel = cache
        if not rel:
            return

        notify_on = cfg.get("notifications", True) is not False
        auto_install = cfg.get("app_auto_install", True) is not False
        # Nur in echter Benutzer-Installation automatisch aktualisieren
        main_py = Path(__file__).resolve().parent / "kernwacht" / "main.py"
        if auto_install and detect_install_mode(main_py) == "user" and rel.get("asset_url"):
            try:
                install_release_sync(rel, repo=repo)
                save_cache({"ts": int(time.time()), "version": str(rel["version"])})
                if notify_on:
                    _notify_run([
                        "notify-send", "--app-name=Kernwacht",
                        f"Kernwacht {rel['version']} installiert",
                        "Die App wurde automatisch auf die neueste Version aktualisiert.",
                    ], timeout=10)
                return
            except Exception:  # noqa: BLE001 – bei Fehler bleibt Alt-Version intact
                pass

        if notify_on:
            _notify_run([
                "notify-send", "--app-name=Kernwacht",
                f"Kernwacht {rel['version']} verfügbar",
                "In Kernwacht unter Versionen → Releases installieren.",
            ], timeout=10)
    except Exception:  # noqa: BLE001
        pass


def main() -> int:
    svc = UpdaterService()

    def _dnf():
        try:
            items, _ = svc._check_dnf(refresh=True)
            return len(items)
        except Exception:  # noqa: BLE001
            return 0

    def _flatpak():
        try:
            items, _ = svc._check_flatpak()
            return len(items)
        except Exception:  # noqa: BLE001
            return 0

    def _runtimes():
        try:
            items, _ = svc._check_flatpak_runtimes()
            return len(items)
        except Exception:  # noqa: BLE001
            return 0

    def _tools():
        try:
            items, _skipped, _errors = svc._check_tools()
            return len(items)
        except Exception:  # noqa: BLE001
            return 0

    def _standalone():
        try:
            items, _errors = svc._check_standalone()
            return len([it for it in items if not it.get("manual")])
        except Exception:  # noqa: BLE001
            return 0

    with ThreadPoolExecutor(max_workers=5) as pool:
        counts = list(pool.map(
            lambda fn: fn(), (_dnf, _flatpak, _runtimes, _tools, _standalone)))
    total = sum(counts)
    save_json(LAST_CHECK_FILE, {"ts": int(time.time()), "total": total})
    cfg = load_json(CONFIG_FILE, {})
    if total > 0 and cfg.get("notifications", True) is not False:
        try:
            from kernwacht.backend.util import run
            run(["notify-send", "--app-name=Kernwacht",
                 f"{total} Updates verfügbar",
                 "Kernwacht öffnen, um zu installieren."], timeout=10)
        except Exception:  # noqa: BLE001
            pass

    _check_and_maybe_autoupdate_kernwacht(cfg)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
