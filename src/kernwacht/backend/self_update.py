"""Selbstaktualisierung von Kernwacht über GitHub-Releases.

Sicherheitsmodell (bewusst streng, fail-closed):
  * Geprüft wird nur das neueste *stabile* Release des offiziellen Repos
    (Entwürfe und Vorabversionen werden übersprungen).
  * Installiert wird ausschließlich das Release-Asset
    ``kernwacht-<Version>.tar.gz`` von github.com – die URL wird gegen das
    erwartete Repo geprüft.
  * Die SHA-256-Prüfsumme wird immer verifiziert (Digest des Assets oder
    die separate ``SHA256SUMS``-Datei). Fehlt sie, wird abgebrochen.
  * Entpackt wird manuell: keine absoluten Pfade, kein ``..``, keine
    Symlinks/Hardlinks/Spezialdateien, harte Größen- und Anzahl-Limits.
  * Vor dem Installieren wird die Version im entpackten Baum geprüft und
    die laufende Installation gesichert; bei Fehlern wird zurückgerollt.
  * Installiert wird nur im Benutzer-Installationsverzeichnis über das
    mitgelieferte ``install.sh`` (erhält die vorhandene ``.venv``).
    Entwicklungs-Installationen (Repo-Layout) aktualisieren sich nicht
    selbst – dafür zeigt die Oberfläche den Passenden Hinweis.
  * Es wird niemals ohne Klick der Nutzerin/des Nutzers installiert.
"""
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import tarfile
import time
import urllib.error
import urllib.request
from pathlib import Path

from .util import (STATE_DIR, AsyncTask, Property, QObject, Signal, Slot,
                   ensure_dirs, load_json, save_json)

try:  # Paketversion (funktioniert auch, wenn Qt fehlt)
    from .. import __version__ as _APP_VERSION
except Exception:  # noqa: BLE001
    _APP_VERSION = "0.0.0"

DEFAULT_REPO = "mixxermannipro/kernwacht"
CACHE_FILE = STATE_DIR / "app-update.json"
CHECK_INTERVAL_S = 24 * 3600          # Start-Prüfung höchstens 1x/Tag
MAX_DOWNLOAD_BYTES = 64 * 1024 * 1024
MAX_EXTRACT_BYTES = 512 * 1024 * 1024
MAX_MEMBERS = 20000

_REPO_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9][A-Za-z0-9._-]*$")
_VERSION_RE = re.compile(r"^(\d+(?:\.\d+)*)$")
_TREE_VERSION_RE = re.compile(r"""__version__\s*=\s*["']([^"']+)["']""")


def _user_agent() -> str:
    return f"Kernwacht/{_APP_VERSION} (self update)"


# ------------------------------------------------------------------ Versionen
def parse_version(value) -> tuple[int, ...] | None:
    """'v3.1.0' → (3, 1, 0). Nur reine Zahlen-Versionen, sonst None."""
    if not isinstance(value, str):
        return None
    text = value.strip()
    if text.startswith(("v", "V")):
        text = text[1:]
    m = _VERSION_RE.match(text)
    if not m:
        return None
    try:
        return tuple(int(p) for p in m.group(1).split("."))
    except ValueError:
        return None


def _pad(a: tuple, b: tuple) -> tuple[tuple, tuple]:
    n = max(len(a), len(b))
    return a + (0,) * (n - len(a)), b + (0,) * (n - len(b))


def compare_versions(a, b) -> int:
    """-1/0/1 wie üblich; ungültige Werte zählen als kleiner."""
    ta, tb = parse_version(a), parse_version(b)
    if ta is None and tb is None:
        return 0
    if ta is None:
        return -1
    if tb is None:
        return 1
    ta, tb = _pad(ta, tb)
    return (ta > tb) - (ta < tb)


def is_newer(candidate, current) -> bool:
    return parse_version(candidate) is not None and compare_versions(candidate, current) > 0


def valid_repo(repo) -> bool:
    return (isinstance(repo, str) and ".." not in repo
            and bool(_REPO_RE.match(repo)))


# ------------------------------------------------------------------ Releases
def _asset_url_ok(url: str, repo: str) -> bool:
    return url.startswith(f"https://github.com/{repo}/releases/download/")


def parse_release(payload, current_version, repo: str = DEFAULT_REPO) -> dict | None:
    """Wandelt eine GitHub-Release-Antwort in ein Update-Angebot um (oder None)."""
    if not isinstance(payload, dict) or not valid_repo(repo):
        return None
    if payload.get("draft") or payload.get("prerelease"):
        return None
    tag = str(payload.get("tag_name") or "").strip()
    version = tag[1:] if tag.startswith(("v", "V")) else tag
    if parse_version(version) is None or not is_newer(version, current_version):
        return None
    want_name = f"kernwacht-{version}.tar.gz"
    asset = None
    for a in payload.get("assets") or []:
        if isinstance(a, dict) and a.get("name") == want_name:
            asset = a
            break
    if asset is None:
        return None
    url = str(asset.get("browser_download_url") or "")
    if not _asset_url_ok(url, repo):
        return None
    try:
        size = int(asset.get("size") or 0)
    except (TypeError, ValueError):
        size = 0
    if size > MAX_DOWNLOAD_BYTES:
        return None
    return {
        "version": version,
        "tag": tag,
        "name": str(payload.get("name") or f"Kernwacht {version}"),
        "url": str(payload.get("html_url") or
                   f"https://github.com/{repo}/releases/tag/{tag}"),
        "published_at": str(payload.get("published_at") or ""),
        "asset_name": want_name,
        "asset_url": url,
        "asset_size": size,
        "digest": str(asset.get("digest") or ""),
    }


def fetch_latest(repo: str = DEFAULT_REPO, current_version=None, timeout: int = 20):
    """Holt das neueste stabile Release. Wirft bei Netzwerk-/HTTP-Fehlern."""
    if not valid_repo(repo):
        raise ValueError("Ungültiges Repository")
    req = urllib.request.Request(
        f"https://api.github.com/repos/{repo}/releases/latest",
        headers={"User-Agent": _user_agent(),
                 "Accept": "application/vnd.github+json"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        payload = json.load(resp)
    return parse_release(payload, current_version or _APP_VERSION, repo)


def parse_sha256sums(text: str) -> dict[str, str]:
    out: dict[str, str] = {}
    for line in str(text or "").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split()
        if len(parts) < 2 or not re.fullmatch(r"[0-9a-fA-F]{8,128}", parts[0]):
            continue
        name = parts[-1].lstrip("*")
        out[name] = parts[0].lower()
    return out


def sha256_bytes(data: bytes) -> str:
    import hashlib
    return hashlib.sha256(data or b"").hexdigest()


def sha256_file(path: Path) -> str:
    import hashlib
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


# ------------------------------------------------------------------ Sicheres Entpacken
def _safe_member_path(member: tarfile.TarInfo, dest: Path) -> Path:
    name = member.name
    if not name or name.startswith(("/", "\\")) or ":" in name.split("/")[0]:
        raise ValueError("Ungültiger Pfad im Archiv")
    parts = [p for p in name.replace("\\", "/").split("/") if p not in ("", ".")]
    if not parts or any(p == ".." for p in parts):
        raise ValueError("Ungültiger Pfad im Archiv")
    target = dest.joinpath(*parts)
    resolved_dest = dest.resolve()
    resolved_target = (resolved_dest / Path(*parts))
    if resolved_dest not in resolved_target.parents and resolved_target != resolved_dest:
        raise ValueError("Pfad verlässt das Zielverzeichnis")
    return target


def safe_extract_tarball(archive: Path, dest: Path) -> Path:
    """Entpackt ein .tar.gz manuell und sicher. Gibt das Wurzelverzeichnis zurück."""
    dest = Path(dest)
    dest.mkdir(parents=True, exist_ok=True)
    total = 0
    count = 0
    tops: set[str] = set()
    with tarfile.open(archive, "r:*") as tf:
        for member in tf.getmembers():
            count += 1
            if count > MAX_MEMBERS:
                raise ValueError("Zu viele Dateien im Archiv")
            if member.issym() or member.islnk() or member.isdev() or member.isfifo():
                raise ValueError("Unerlaubter Link im Archiv")
            target = _safe_member_path(member, dest)
            rel = target.relative_to(dest)
            if rel.parts:
                tops.add(rel.parts[0])
            if member.isdir():
                target.mkdir(parents=True, exist_ok=True)
            elif member.isreg():
                total += member.size
                if total > MAX_EXTRACT_BYTES:
                    raise ValueError("Archiv zu groß")
                target.parent.mkdir(parents=True, exist_ok=True)
                src = tf.extractfile(member)
                if src is None:
                    raise ValueError("Datei im Archiv unlesbar")
                with open(target, "wb") as out:
                    shutil.copyfileobj(src, out, length=1024 * 1024)
            else:
                raise ValueError("Unerlaubter Eintrag im Archiv")
    if len(tops) == 1:
        root = dest / next(iter(tops))
        if root.is_dir():
            return root
    return dest


def read_tree_version(root: Path) -> str | None:
    """Liest __version__ aus einem entpackten Kernwacht-Baum."""
    root = Path(root)
    for candidate in (root / "src" / "kernwacht" / "__init__.py",
                      root / "kernwacht" / "__init__.py",
                      root / "__init__.py"):
        try:
            text = candidate.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        m = _TREE_VERSION_RE.search(text)
        if m:
            return m.group(1).strip()
    return None


def detect_install_mode(app_file: Path, home: Path | None = None) -> str:
    """'user' (installierte App), 'repo' (Entwicklungs-Layout) oder 'unknown'."""
    home = Path(home) if home else Path.home()
    p = Path(app_file).resolve()
    user_pkg = (home / ".local" / "share" / "kernwacht" / "kernwacht").resolve()
    if p.parent == user_pkg and p.name == "main.py":
        return "user"
    # Repo-Layout: <root>/src/kernwacht/main.py mit install.sh in <root>
    repo_root = p.parent.parent.parent
    if (p.name == "main.py" and p.parent.name == "kernwacht"
            and p.parent.parent.name == "src"
            and (repo_root / "install.sh").is_file()):
        return "repo"
    return "unknown"


def load_cache(cache_file: Path | None = None) -> dict:
    data = load_json(Path(cache_file) if cache_file else CACHE_FILE, {})
    return data if isinstance(data, dict) else {}


def save_cache(data: dict, cache_file: Path | None = None) -> None:
    try:
        save_json(Path(cache_file) if cache_file else CACHE_FILE, data)
    except Exception:  # noqa: BLE001 – Cache ist nie kritisch
        pass


# ------------------------------------------------------------------ Dienst
class AppUpdateService(QObject):
    """QML-Dienst: prüfen, sicher herunterladen, installieren, neu starten."""

    infoChanged = Signal()
    restartRequested = Signal()

    def __init__(self, parent=None, repo: str | None = None,
                 current_version: str | None = None,
                 app_file: Path | None = None, home: Path | None = None,
                 cache_file: Path | None = None):
        super().__init__(parent)
        if repo is None:
            env_repo = os.environ.get("KERNWACHT_UPDATE_REPO", "")
            repo = env_repo if valid_repo(env_repo) else DEFAULT_REPO
        self._repo = repo if valid_repo(repo) else DEFAULT_REPO
        self._current = current_version or _APP_VERSION
        self._home = Path(home) if home else Path.home()
        if app_file is None:
            app_file = Path(__file__).resolve().parent.parent / "main.py"
        self._app_file = Path(app_file)
        self._mode = detect_install_mode(self._app_file, self._home)
        self._cache_file = Path(cache_file) if cache_file else CACHE_FILE
        self._pending: dict | None = None
        self._task = None
        self._info: dict = {
            "state": "idle", "current": self._current, "latest": "",
            "name": "", "url": "", "message": "", "mode": self._mode,
            "repo": self._repo, "can_update": self._mode == "user",
            "checking": False, "installing": False,
        }
        self._apply_cache(load_cache(self._cache_file))

    # -- QML-Property ---------------------------------------------------------
    def _get_info(self):
        return dict(self._info)

    info = Property("QVariant", _get_info, notify=infoChanged)

    def _set_info(self, **kw) -> None:
        self._info.update(kw)
        self.infoChanged.emit()

    # -- Cache ----------------------------------------------------------------
    def _apply_cache(self, cache: dict) -> bool:
        if not cache or parse_version(str(cache.get("version") or "")) is None:
            return False
        if str(cache.get("asset_name") or "") != f"kernwacht-{cache.get('version')}.tar.gz":
            return False
        if not is_newer(str(cache.get("version") or ""), self._current):
            return False
        rel = {k: cache.get(k, "") for k in
               ("version", "tag", "name", "url", "asset_name", "asset_url",
                "asset_size", "digest", "published_at")}
        if not rel["version"] or not _asset_url_ok(str(rel["asset_url"]), self._repo):
            return False
        self._pending = rel  # type: ignore[assignment]
        self._set_info(state="available", latest=rel["version"],
                       name=rel["name"], url=rel["url"],
                       message="Eine neue Kernwacht-Version ist verfügbar.")
        return True

    def _cache_fresh(self, cache: dict) -> bool:
        try:
            return bool(cache) and time.time() - float(cache.get("ts") or 0) < CHECK_INTERVAL_S
        except (TypeError, ValueError):
            return False

    # -- Prüfen ---------------------------------------------------------------
    @Slot(bool, result=bool)
    def check_async(self, force: bool = False) -> bool:
        if self._info.get("checking") or self._info.get("installing"):
            return False
        if not force:
            cache = load_cache(self._cache_file)
            if self._cache_fresh(cache):
                if self._apply_cache(cache):
                    return True
                # Frischer Cache ohne neuere Version: aktuell melden statt
                # bei jedem Start erneut das Netzwerk zu fragen
                if parse_version(str(cache.get("version") or "")) == parse_version(self._current) \
                        or cache.get("version") == self._current:
                    self._pending = None
                    self._set_info(state="up_to_date", checking=False, latest="",
                                   message="Kernwacht ist auf dem neuesten Stand.")
                    return True
        self._set_info(state="checking", checking=True, installing=False,
                       message="Suche nach einer neuen Kernwacht-Version …")
        task = AsyncTask(lambda: fetch_latest(self._repo, self._current))
        task.signals.done.connect(self._on_check_done)
        task.signals.error.connect(self._on_check_error)
        self._task = task
        task.start()
        return True

    @Slot(object)
    def _on_check_done(self, rel) -> None:
        if rel:
            self._pending = rel
            data = dict(rel)
            data["ts"] = time.time()
            save_cache(data, self._cache_file)
            self._set_info(state="available", checking=False,
                           latest=rel["version"], name=rel["name"], url=rel["url"],
                           message=f"Kernwacht {rel['version']} ist verfügbar.")
        else:
            save_cache({"ts": time.time(), "version": self._current},
                       self._cache_file)
            self._pending = None
            self._set_info(state="up_to_date", checking=False, latest="",
                           message="Kernwacht ist auf dem neuesten Stand.")

    @Slot(str)
    def _on_check_error(self, msg: str) -> None:
        clean = str(msg or "")
        for pref in ("URLError:", "HTTPError:", "OSError:", "ValueError:",
                     "TimeoutError:", "ConnectionError:"):
            if clean.startswith(pref):
                clean = clean[len(pref):].strip()
        self._set_info(state="error", checking=False,
                       message=("Die neue Version konnte nicht geprüft werden"
                                + (f" ({clean})" if clean else "")
                                + ". Bitte versuche es später erneut."))

    # -- Installieren -----------------------------------------------------------
    @Slot(result=bool)
    def install_async(self) -> bool:
        if self._info.get("installing") or self._info.get("checking"):
            return False
        if self._mode != "user":
            return False
        if self._info.get("state") != "available" or not self._pending:
            return False
        rel = dict(self._pending)
        self._set_info(state="installing", installing=True,
                       message=f"Kernwacht {rel['version']} wird installiert …")
        task = AsyncTask(lambda: self._install_release(rel))
        task.signals.done.connect(self._on_install_done)
        task.signals.error.connect(self._on_install_error)
        self._task = task
        task.start()
        return True

    @Slot(object)
    def _on_install_done(self, _res) -> None:
        self._set_info(state="restarting", installing=False,
                       message="Kernwacht wird neu gestartet …")
        self._spawn_relauncher()
        self.restartRequested.emit()

    @Slot(str)
    def _on_install_error(self, msg: str) -> None:
        clean = str(msg or "Unbekannter Fehler")
        for pref in ("RuntimeError:", "ValueError:", "OSError:"):
            if clean.startswith(pref):
                clean = clean[len(pref):].strip()
        self._set_info(state="available", installing=False,
                       message=f"Die Aktualisierung wurde abgebrochen: {clean}")

    @Slot()
    def open_release_page(self) -> None:
        url = self._info.get("url") or f"https://github.com/{self._repo}/releases"
        try:
            from PySide6.QtCore import QUrl
            from PySide6.QtGui import QDesktopServices
            QDesktopServices.openUrl(QUrl(str(url)))
        except Exception:  # noqa: BLE001 – ohne GUI einfach nichts tun
            pass

    # -- Intern: Download + Prüfsumme + Installieren ---------------------------
    def _download(self, url: str, dest: Path) -> None:
        req = urllib.request.Request(url, headers={"User-Agent": _user_agent()})
        total = 0
        with urllib.request.urlopen(req, timeout=120) as resp, open(dest, "wb") as out:
            while True:
                chunk = resp.read(1024 * 1024)
                if not chunk:
                    break
                total += len(chunk)
                if total > MAX_DOWNLOAD_BYTES:
                    raise RuntimeError("Die Datei ist zu groß und wurde verworfen.")
                out.write(chunk)

    def _sums_sha256(self, rel: dict) -> str:
        """SHA-256 aus der SHA256SUMS-Datei des Releases ('' wenn nicht ladbar)."""
        tag = str(rel.get("tag") or f"v{rel.get('version')}")
        sums_url = (f"https://github.com/{self._repo}/releases/download/"
                    f"{tag}/SHA256SUMS")
        try:
            req = urllib.request.Request(sums_url,
                                         headers={"User-Agent": _user_agent()})
            with urllib.request.urlopen(req, timeout=30) as resp:
                text = resp.read(1024 * 1024).decode("utf-8", "ignore")
        except (urllib.error.URLError, OSError, ValueError):
            return ""
        want = parse_sha256sums(text).get(str(rel.get("asset_name") or ""), "")
        return want if re.fullmatch(r"[0-9a-f]{64}", want or "") else ""

    def _expected_sha256(self, rel: dict) -> str:
        digest = str(rel.get("digest") or "")
        if digest.lower().startswith("sha256:"):
            want = digest.split(":", 1)[1].strip().lower()
            if re.fullmatch(r"[0-9a-f]{64}", want):
                return want
        want = self._sums_sha256(rel)
        if not want:
            raise RuntimeError("Es wurde keine gültige Prüfsumme gefunden – "
                               "die Aktualisierung wurde sicher abgebrochen.")
        return want

    def _restore_backup(self, app_root: Path, backup: Path) -> None:
        try:
            if app_root.is_dir():
                for child in app_root.iterdir():
                    if child.name == ".venv":
                        continue  # Laufzeitumgebung niemals anfassen
                    if child.is_dir() and not child.is_symlink():
                        shutil.rmtree(child, ignore_errors=True)
                    else:
                        child.unlink(missing_ok=True)
            shutil.copytree(backup, app_root, dirs_exist_ok=True)
        except OSError:
            pass

    def _install_release(self, rel: dict) -> bool:
        # Wrapper: Archiv und Entpack-Verzeichnis werden immer aufgeräumt
        # (das Sicherungsverzeichnis backup-app bleibt für einen Notfall erhalten)
        work = STATE_DIR / "self-update"
        version = str(rel.get("version") or "")
        try:
            return self._install_release_inner(rel)
        finally:
            try:
                candidates = {work / f"kernwacht-{version}.tar.gz"}
                raw_name = Path(str(rel.get("asset_name") or "")).name
                if raw_name:
                    candidates.add(work / raw_name)
                for cand in candidates:
                    cand.unlink(missing_ok=True)
                shutil.rmtree(work / "extract", ignore_errors=True)
            except OSError:
                pass

    def _install_release_inner(self, rel: dict) -> bool:
        ensure_dirs()
        work = STATE_DIR / "self-update"
        work.mkdir(parents=True, exist_ok=True)
        version = str(rel.get("version") or "")
        if parse_version(version) is None:
            raise RuntimeError("Die angebotene Version war ungültig.")
        archive = work / f"kernwacht-{version}.tar.gz"
        url = str(rel.get("asset_url") or "")
        if not _asset_url_ok(url, self._repo):
            raise RuntimeError("Die Download-Adresse wurde nicht erkannt.")
        self._download(url, archive)
        actual = sha256_file(archive)
        expected = self._expected_sha256(rel)
        if actual.lower() != expected.lower():
            raise RuntimeError("Die heruntergeladene Datei stimmt nicht mit der "
                               "Prüfsumme überein und wurde verworfen.")
        # Zweite, unabhängige Kontrolle gegen SHA256SUMS, falls vorhanden
        sums = self._sums_sha256(rel)
        if sums and sums.lower() != actual.lower():
            raise RuntimeError("Die Prüfsumme in SHA256SUMS stimmt nicht überein "
                               "– die Aktualisierung wurde sicher abgebrochen.")

        extract_dir = work / "extract"
        shutil.rmtree(extract_dir, ignore_errors=True)
        root = safe_extract_tarball(archive, extract_dir)
        tree_version = read_tree_version(root)
        if tree_version != version:
            raise RuntimeError("Die heruntergeladene Version passt nicht zum "
                               "Angebot und wurde verworfen.")
        installer = root / "install.sh"
        if not installer.is_file():
            raise RuntimeError("Im Download fehlt die Installationsdatei.")
        # Pflichtdateien: ein unvollständiger Download darf nie installiert werden
        for rel_path in ("src/kernwacht/__init__.py", "src/kernwacht/main.py",
                         "src/kernwacht/data/main-launcher.py",
                         "src/kernwacht/data/kernwacht-check.py",
                         "src/kernwacht/data/kernwacht-standalone-update.py",
                         "src/kernwacht/data/kernwacht-helper",
                         "src/kernwacht/data/org.kernwacht.policy",
                         "src/kernwacht/qml/Main.qml"):
            if not (root / rel_path).is_file():
                raise RuntimeError("Im Download fehlen wichtige Dateien – "
                                   "die Aktualisierung wurde abgebrochen.")

        app_root = self._home / ".local" / "share" / "kernwacht"
        backup = STATE_DIR / "backup-app"
        backed_up = False
        if app_root.is_dir():
            shutil.rmtree(backup, ignore_errors=True)
            shutil.copytree(app_root, backup,
                            ignore=shutil.ignore_patterns(".venv", "__pycache__"))
            backed_up = True
        try:
            proc = subprocess.run(["bash", str(installer)], cwd=str(root),
                                  capture_output=True, text=True, timeout=600,
                                  check=False)
            ok = proc.returncode == 0 and (app_root / "kernwacht" / "main.py").is_file()
        except (OSError, subprocess.TimeoutExpired):
            ok = False
        if not ok:
            if backed_up:
                self._restore_backup(app_root, backup)
            raise RuntimeError("Die neue Version konnte nicht installiert werden"
                               + (" – die vorherige wurde wiederhergestellt." if backed_up else "."))
        return True

    def _spawn_relauncher(self) -> None:
        """Startet Kernwacht nach dem Beenden dieser Instanz neu (abgekoppelt)."""
        launcher = self._home / ".local" / "bin" / "kernwacht"
        if not launcher.is_file():
            return
        log_dir = STATE_DIR
        log_dir.mkdir(parents=True, exist_ok=True)
        log = log_dir / "self-update.log"
        script = (
            f"while kill -0 {os.getpid()} 2>/dev/null; do sleep 0.2; done; "
            f"exec {shlex_quote(str(launcher))} >> {shlex_quote(str(log))} 2>&1"
        )
        try:
            subprocess.Popen(["bash", "-c", script],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                             stdin=subprocess.DEVNULL, start_new_session=True)
        except OSError:
            pass


def shlex_quote(value: str) -> str:
    import shlex
    return shlex.quote(value)
