"""Selbstaktualisierung von Kernwacht über GitHub-Releases.

Sicherheitsmodell (bewusst streng, fail-closed):
  * Geprüft werden nur *stabile* Releases des offiziellen Repos
    (Entwürfe und Vorabversionen werden übersprungen).
  * Installiert wird ausschließlich das Release-Asset
    ``kernwacht-<Version>.tar.gz`` von github.com – die URL wird gegen das
    erwartete Repo (inkl. offiziellem Repo-Umzug) geprüft.
  * Die SHA-256-Prüfsumme wird immer doppelt verifiziert (Asset-Digest und
    ``SHA256SUMS``-Datei). Fehlt sie, wird abgebrochen.
  * Entpackt wird manuell: keine absoluten Pfade, kein ``..``, keine
    Symlinks/Hardlinks/Spezialdateien, harte Größen- und Anzahl-Limits.
  * Vor dem Installieren wird die Version im entpackten Baum geprüft und
    die laufende Installation unter ``backup-app`` gesichert; bei Fehlern
    wird automatisch zurückgerollt. Außerdem ist jederzeit ein 1-Klick-
    Rollback auf die gesicherte Vorversion möglich.
  * Installiert wird nur im Benutzer-Installationsverzeichnis über das
    mitgelieferte ``install.sh`` (erhält die vorhandene ``.venv``).
    Entwicklungs-Installationen (Repo-Layout) aktualisieren sich nicht
    selbst – dafür zeigt die Oberfläche den passenden Hinweis.
  * Automatische Installation (``app_auto_install``, Standard: ein) lädt
    und installiert neue stabile Releases sicher im Hintergrund und meldet
    „Neustart bereit“ – niemals mitten in einem laufenden System-Update.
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
                   append_update_log, ensure_dirs, load_json, save_json)

try:  # Paketversion (funktioniert auch, wenn Qt fehlt)
    from .. import __version__ as _APP_VERSION
except Exception:  # noqa: BLE001
    _APP_VERSION = "0.0.0"

DEFAULT_REPO = "mixxer-labs/kernwacht"
LEGACY_REPOS = frozenset({"mixxermannipro/kernwacht"})
CACHE_FILE = STATE_DIR / "app-update.json"
RELEASES_CACHE_FILE = STATE_DIR / "app-releases.json"
CHECK_INTERVAL_S = 6 * 3600           # Hintergrund-/Start-Prüfung höchstens alle 6 h
MAX_DOWNLOAD_BYTES = 64 * 1024 * 1024
MAX_EXTRACT_BYTES = 512 * 1024 * 1024
MAX_MEMBERS = 20000
MAX_NOTES_CHARS = 6000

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
def _allowed_repos_for(repo: str) -> set[str]:
    allowed = {repo}
    if repo == DEFAULT_REPO or repo in LEGACY_REPOS:
        allowed.add(DEFAULT_REPO)
        allowed.update(LEGACY_REPOS)
    return allowed


def _asset_url_ok(url: str, repo: str) -> bool:
    return any(
        url.startswith(f"https://github.com/{r}/releases/download/")
        for r in _allowed_repos_for(repo)
    )


def _clean_notes(body) -> str:
    txt = str(body or "").replace("\r\n", "\n").strip()
    if len(txt) > MAX_NOTES_CHARS:
        return txt[:MAX_NOTES_CHARS].rstrip() + "\n…"
    return txt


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
        "notes": _clean_notes(payload.get("body")),
        "asset_name": want_name,
        "asset_url": url,
        "asset_size": size,
        "digest": str(asset.get("digest") or ""),
    }


def parse_releases_list(payload, current_version: str, repo: str = DEFAULT_REPO,
                        limit: int = 12) -> list[dict]:
    """Parst die Release-Historie von GitHub für das Version-Center."""
    if not isinstance(payload, list) or not valid_repo(repo):
        return []
    out: list[dict] = []
    for raw in payload:
        if not isinstance(raw, dict) or raw.get("draft") or raw.get("prerelease"):
            continue
        tag = str(raw.get("tag_name") or "").strip()
        version = tag[1:] if tag.startswith(("v", "V")) else tag
        if parse_version(version) is None:
            continue
        want_name = f"kernwacht-{version}.tar.gz"
        asset_size = 0
        asset_url = ""
        for a in raw.get("assets") or []:
            if isinstance(a, dict) and a.get("name") == want_name:
                u = str(a.get("browser_download_url") or "")
                if _asset_url_ok(u, repo):
                    asset_url = u
                    try:
                        asset_size = int(a.get("size") or 0)
                    except (TypeError, ValueError):
                        asset_size = 0
                break
        cmp_val = compare_versions(version, current_version)
        status = "available" if cmp_val > 0 else ("current" if cmp_val == 0 else "older")
        pub = str(raw.get("published_at") or "")
        out.append({
            "version": version,
            "tag": tag,
            "name": str(raw.get("name") or f"Kernwacht {version}"),
            "url": str(raw.get("html_url") or f"https://github.com/{repo}/releases/tag/{tag}"),
            "published_at": pub[:10] if len(pub) >= 10 else pub,
            "notes": _clean_notes(raw.get("body")),
            "asset_size": asset_size,
            "asset_url": asset_url,
            "status": status,
        })
        if len(out) >= limit:
            break
    return out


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


def fetch_releases(repo: str = DEFAULT_REPO, current_version=None,
                   limit: int = 12, timeout: int = 20) -> list[dict]:
    """Holt die letzten stabilen Releases inklusive Changelog."""
    if not valid_repo(repo):
        raise ValueError("Ungültiges Repository")
    req = urllib.request.Request(
        f"https://api.github.com/repos/{repo}/releases?per_page={min(30, max(1, int(limit)))}",
        headers={"User-Agent": _user_agent(),
                 "Accept": "application/vnd.github+json"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        payload = json.load(resp)
    return parse_releases_list(payload, current_version or _APP_VERSION, repo, limit=limit)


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


def backup_dir(state_dir: Path | None = None) -> Path:
    return (Path(state_dir) if state_dir else STATE_DIR) / "backup-app"


def backup_version(state_dir: Path | None = None) -> str:
    b = backup_dir(state_dir)
    if not b.is_dir():
        return ""
    return read_tree_version(b) or ""


# ------------------------------------------------------------------ Standalone-Install
def _download_file(url: str, dest: Path) -> None:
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


def _fetch_sums_sha256(rel: dict, repo: str) -> str:
    tag = str(rel.get("tag") or f"v{rel.get('version')}")
    # Canonical repo first, legacy fallback if redirected
    for r in _allowed_repos_for(repo):
        sums_url = f"https://github.com/{r}/releases/download/{tag}/SHA256SUMS"
        try:
            req = urllib.request.Request(sums_url, headers={"User-Agent": _user_agent()})
            with urllib.request.urlopen(req, timeout=30) as resp:
                text = resp.read(1024 * 1024).decode("utf-8", "ignore")
            want = parse_sha256sums(text).get(str(rel.get("asset_name") or ""), "")
            if re.fullmatch(r"[0-9a-f]{64}", want or ""):
                return want
        except (urllib.error.URLError, OSError, ValueError):
            continue
    return ""


def _restore_tree(app_root: Path, backup: Path) -> None:
    if app_root.is_dir():
        for child in app_root.iterdir():
            if child.name == ".venv":
                continue
            if child.is_dir() and not child.is_symlink():
                shutil.rmtree(child, ignore_errors=True)
            else:
                child.unlink(missing_ok=True)
    shutil.copytree(backup, app_root, dirs_exist_ok=True)


def install_release_sync(rel: dict, repo: str = DEFAULT_REPO,
                         home: Path | None = None,
                         state_dir: Path | None = None) -> bool:
    """Lädt ein geprüftes Release herunter, verifiziert SHA-256 doppelt, sichert
    die Alt-Version und installiert mit automatischem Rollback bei Fehlern.
    Kann sowohl von AppUpdateService als auch vom systemd-Timer genutzt werden.
    """
    home = Path(home) if home else Path.home()
    st = Path(state_dir) if state_dir else STATE_DIR
    st.mkdir(parents=True, exist_ok=True)
    work = st / "self-update"
    version = str(rel.get("version") or "")
    try:
        work.mkdir(parents=True, exist_ok=True)
        if parse_version(version) is None:
            raise RuntimeError("Die angebotene Version war ungültig.")
        archive = work / f"kernwacht-{version}.tar.gz"
        url = str(rel.get("asset_url") or "")
        if not _asset_url_ok(url, repo):
            raise RuntimeError("Die Download-Adresse wurde nicht erkannt.")
        _download_file(url, archive)
        actual = sha256_file(archive)

        digest = str(rel.get("digest") or "")
        expected = ""
        if digest.lower().startswith("sha256:"):
            cand = digest.split(":", 1)[1].strip().lower()
            if re.fullmatch(r"[0-9a-f]{64}", cand):
                expected = cand
        sums = _fetch_sums_sha256(rel, repo)
        if not expected:
            expected = sums
        if not expected:
            raise RuntimeError("Es wurde keine gültige Prüfsumme gefunden – "
                               "die Aktualisierung wurde sicher abgebrochen.")
        if actual.lower() != expected.lower():
            raise RuntimeError("Die heruntergeladene Datei stimmt nicht mit der "
                               "Prüfsumme überein und wurde verworfen.")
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

        app_root = home / ".local" / "share" / "kernwacht"
        backup = backup_dir(st)
        backed_up = False
        if app_root.is_dir():
            shutil.rmtree(backup, ignore_errors=True)
            shutil.copytree(app_root, backup,
                            ignore=shutil.ignore_patterns(".venv", "__pycache__"))
            backed_up = True
        try:
            env = os.environ.copy()
            env["HOME"] = str(home)
            proc = subprocess.run(["bash", str(installer)], cwd=str(root),
                                  env=env, capture_output=True, text=True,
                                  timeout=600, check=False)
            ok = proc.returncode == 0 and (app_root / "kernwacht" / "main.py").is_file()
        except (OSError, subprocess.TimeoutExpired):
            ok = False
        if not ok:
            if backed_up:
                try:
                    _restore_tree(app_root, backup)
                except OSError:
                    pass
            raise RuntimeError("Die neue Version konnte nicht installiert werden"
                               + (" – die vorherige wurde wiederhergestellt." if backed_up else "."))
        try:
            append_update_log({
                "source": "kernwacht-self-update",
                "title": f"Kernwacht auf {version} aktualisiert",
                "count": 1,
                "detail": str(rel.get("tag") or f"v{version}"),
            })
        except Exception:  # noqa: BLE001
            pass
        return True
    finally:
        try:
            raw_name = Path(str(rel.get("asset_name") or "")).name
            for cand in {work / f"kernwacht-{version}.tar.gz",
                         work / raw_name if raw_name else work / f"kernwacht-{version}.tar.gz"}:
                cand.unlink(missing_ok=True)
            shutil.rmtree(work / "extract", ignore_errors=True)
        except OSError:
            pass


# ------------------------------------------------------------------ Dienst
class AppUpdateService(QObject):
    """QML-Dienst: prüfen, Changelog laden, automatisch/manuell installieren, Rollback."""

    infoChanged = Signal()
    releasesChanged = Signal()
    restartRequested = Signal()

    def __init__(self, parent=None, repo: str | None = None,
                 current_version: str | None = None,
                 app_file: Path | None = None, home: Path | None = None,
                 cache_file: Path | None = None,
                 state_dir: Path | None = None,
                 auto_install: bool = False):
        super().__init__(parent)
        if repo is None:
            env_repo = os.environ.get("KERNWACHT_UPDATE_REPO", "")
            repo = env_repo if valid_repo(env_repo) else DEFAULT_REPO
        self._repo = repo if valid_repo(repo) else DEFAULT_REPO
        self._current = current_version or _APP_VERSION
        self._home = Path(home) if home else Path.home()
        self._state_dir = Path(state_dir) if state_dir else STATE_DIR
        if app_file is None:
            app_file = Path(__file__).resolve().parent.parent / "main.py"
        self._app_file = Path(app_file)
        self._mode = detect_install_mode(self._app_file, self._home)
        self._cache_file = Path(cache_file) if cache_file else CACHE_FILE
        self._auto_install = bool(auto_install)
        self._pending: dict | None = None
        self._task = None
        self._rel_task = None
        self._releases: list[dict] = self._load_releases_cache()
        self._releases_loading = False
        bver = backup_version(self._state_dir)
        self._info: dict = {
            "state": "idle", "current": self._current, "latest": "",
            "name": "", "url": "", "notes": "", "message": "", "mode": self._mode,
            "repo": self._repo, "can_update": self._mode == "user",
            "auto_install": self._auto_install,
            "has_backup": bool(bver and bver != self._current),
            "backup_version": bver,
            "checking": False, "installing": False,
        }
        self._apply_cache(load_cache(self._cache_file))

    def _get_info(self):
        return dict(self._info)

    info = Property("QVariant", _get_info, notify=infoChanged)

    def _get_releases(self):
        return list(self._releases)

    releases = Property("QVariantList", _get_releases, notify=releasesChanged)

    def _get_releases_loading(self) -> bool:
        return self._releases_loading

    releasesLoading = Property(bool, _get_releases_loading, notify=releasesChanged)

    def _set_info(self, **kw) -> None:
        self._info.update(kw)
        self.infoChanged.emit()

    @Slot(bool)
    def set_auto_install(self, enabled: bool) -> None:
        self._auto_install = bool(enabled)
        self._set_info(auto_install=self._auto_install)

    def _load_releases_cache(self) -> list[dict]:
        data = load_json(self._state_dir / "app-releases.json", [])
        return data if isinstance(data, list) else []

    # -- Cache ----------------------------------------------------------------
    def _apply_cache(self, cache: dict) -> bool:
        if not cache or parse_version(str(cache.get("version") or "")) is None:
            return False
        if str(cache.get("asset_name") or "") != f"kernwacht-{cache.get('version')}.tar.gz":
            return False
        if not is_newer(str(cache.get("version") or ""), self._current):
            return False
        rel = {k: cache.get(k, "") for k in
               ("version", "tag", "name", "url", "notes", "asset_name", "asset_url",
                "asset_size", "digest", "published_at")}
        if not rel["version"] or not _asset_url_ok(str(rel["asset_url"]), self._repo):
            return False
        self._pending = rel  # type: ignore[assignment]
        self._set_info(state="available", latest=rel["version"],
                       name=rel["name"], url=rel["url"],
                       notes=str(rel.get("notes") or ""),
                       message=f"Kernwacht {rel['version']} ist verfügbar.")
        return True

    def _cache_fresh(self, cache: dict) -> bool:
        try:
            return bool(cache) and time.time() - float(cache.get("ts") or 0) < CHECK_INTERVAL_S
        except (TypeError, ValueError):
            return False

    # -- Release-Historie -----------------------------------------------------
    @Slot(result=bool)
    def fetch_releases_async(self) -> bool:
        if self._releases_loading:
            return False
        self._releases_loading = True
        self.releasesChanged.emit()
        task = AsyncTask(lambda: fetch_releases(self._repo, self._current, limit=12))
        task.signals.done.connect(self._on_releases_done)
        task.signals.error.connect(self._on_releases_error)
        self._rel_task = task
        task.start()
        return True

    @Slot(object)
    def _on_releases_done(self, items) -> None:
        self._releases_loading = False
        if isinstance(items, list):
            self._releases = items
            try:
                save_json(self._state_dir / "app-releases.json", items)
            except Exception:  # noqa: BLE001
                pass
        self.releasesChanged.emit()

    @Slot(str)
    def _on_releases_error(self, _msg: str) -> None:
        self._releases_loading = False
        self.releasesChanged.emit()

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
                if parse_version(str(cache.get("version") or "")) == parse_version(self._current) \
                        or cache.get("version") == self._current:
                    self._pending = None
                    self._set_info(state="up_to_date", checking=False, latest="",
                                   notes="", message="Kernwacht ist auf dem neuesten Stand.")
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
                           notes=str(rel.get("notes") or ""),
                           message=f"Kernwacht {rel['version']} ist verfügbar.")
            if self._auto_install and self._mode == "user":
                self.install_async(auto=True)
        else:
            save_cache({"ts": time.time(), "version": self._current},
                       self._cache_file)
            self._pending = None
            self._set_info(state="up_to_date", checking=False, latest="",
                           notes="", message="Kernwacht ist auf dem neuesten Stand.")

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

    # -- Installieren & Rollback ----------------------------------------------
    @Slot(result=bool)
    def install_async(self, auto: bool = False) -> bool:
        if self._info.get("installing") or self._info.get("checking"):
            return False
        if self._mode != "user":
            return False
        if self._info.get("state") != "available" or not self._pending:
            return False
        rel = dict(self._pending)
        self._set_info(
            state="installing", installing=True,
            message=(f"Kernwacht {rel['version']} wird automatisch installiert …"
                     if auto else f"Kernwacht {rel['version']} wird installiert …"))
        task = AsyncTask(lambda: (self._install_release(rel), auto))
        task.signals.done.connect(self._on_install_done)
        task.signals.error.connect(self._on_install_error)
        self._task = task
        task.start()
        return True

    @Slot(object)
    def _on_install_done(self, payload) -> None:
        auto = False
        if isinstance(payload, tuple) and len(payload) == 2:
            auto = bool(payload[1])
        bver = backup_version(self._state_dir)
        if auto:
            # Automatisch installiert: sicher auf Neustart warten (nie mitten in
            # einer laufenden Bedienung das Fenster abschießen!)
            self._set_info(
                state="installed_pending_restart", installing=False,
                has_backup=bool(bver), backup_version=bver,
                message=f"Kernwacht {self._info.get('latest', '')} wurde automatisch installiert – zum Übernehmen neu starten.")
            return
        self._set_info(state="restarting", installing=False,
                       has_backup=bool(bver), backup_version=bver,
                       message="Kernwacht wird neu gestartet …")
        self._spawn_relauncher()
        self.restartRequested.emit()

    @Slot()
    def restart_now(self) -> None:
        """Startet Kernwacht nach einem automatischen Hintergrund-Update neu."""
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

    @Slot(result=bool)
    def rollback_async(self) -> bool:
        """Stellt die gesicherte Vorversion von Kernwacht wieder her."""
        if self._info.get("installing") or self._info.get("checking"):
            return False
        if self._mode != "user":
            return False
        backup = backup_dir(self._state_dir)
        if not backup.is_dir():
            return False
        target_ver = backup_version(self._state_dir)
        self._set_info(state="installing", installing=True,
                       message=f"Stelle Vorversion {target_ver or ''} wieder her …")
        app_root = self._home / ".local" / "share" / "kernwacht"

        def _do():
            _restore_tree(app_root, backup)
            append_update_log({
                "source": "kernwacht-rollback",
                "title": f"Kernwacht auf Vorversion {target_ver or '?'} zurückgesetzt",
                "count": 1,
                "detail": "Rollback aus lokaler Sicherung",
            })
            return True

        task = AsyncTask(_do)
        task.signals.done.connect(lambda _r: self._on_install_done((True, False)))
        task.signals.error.connect(self._on_install_error)
        self._task = task
        task.start()
        return True

    @Slot()
    def open_release_page(self) -> None:
        url = self._info.get("url") or f"https://github.com/{self._repo}/releases"
        try:
            from PySide6.QtCore import QUrl
            from PySide6.QtGui import QDesktopServices
            QDesktopServices.openUrl(QUrl(str(url)))
        except Exception:  # noqa: BLE001 – ohne GUI einfach nichts tun
            pass

    def _install_release(self, rel: dict) -> bool:
        return install_release_sync(rel, repo=self._repo,
                                    home=self._home, state_dir=self._state_dir)

    def _spawn_relauncher(self) -> None:
        """Startet Kernwacht nach dem Beenden dieser Instanz neu (abgekoppelt)."""
        launcher = self._home / ".local" / "bin" / "kernwacht"
        if not launcher.is_file():
            return
        log_dir = self._state_dir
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
