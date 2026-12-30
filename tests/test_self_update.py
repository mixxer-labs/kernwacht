"""Tests für die App-Selbstaktualisierung (backend/self_update.py)."""
import hashlib
import io
import json
import tarfile
import time
from pathlib import Path

import pytest

from kernwacht.backend.self_update import (
    AppUpdateService,
    compare_versions,
    detect_install_mode,
    is_newer,
    parse_release,
    parse_sha256sums,
    parse_version,
    read_tree_version,
    safe_extract_tarball,
    sha256_bytes,
    valid_repo,
)

REPO = "mixxermannipro/kernwacht"


def _payload(tag="v3.1.0", draft=False, prerelease=False,
             asset_name="kernwacht-3.1.0.tar.gz", digest="sha256:" + "a" * 64,
             url=None):
    return {
        "tag_name": tag,
        "name": "Kernwacht " + tag.lstrip("v"),
        "draft": draft,
        "prerelease": prerelease,
        "html_url": f"https://github.com/{REPO}/releases/tag/{tag}",
        "published_at": "2026-12-30T00:00:00Z",
        "assets": [{
            "name": asset_name,
            "browser_download_url": url or
                f"https://github.com/{REPO}/releases/download/{tag}/{asset_name}",
            "size": 123456,
            "digest": digest,
        }],
    }


def _tar(entries, path: Path) -> Path:
    with tarfile.open(path, "w:gz") as tf:
        for entry in entries:
            if isinstance(entry, tarfile.TarInfo):
                tf.addfile(entry)
                continue
            name, data = entry
            info = tarfile.TarInfo(name)
            info.size = len(data)
            tf.addfile(info, io.BytesIO(data))
    return path


# ------------------------------------------------------------------ Versionen
def test_parse_and_compare_versions():
    assert parse_version("v3.0.1") == (3, 0, 1)
    assert parse_version("3.0") == (3, 0)
    assert parse_version(" 3.1.0 ") == (3, 1, 0)
    assert parse_version("abc") is None
    assert parse_version("3.0.0-rc1") is None
    assert parse_version("") is None
    assert parse_version(None) is None
    assert compare_versions("3.0", "3.0.0") == 0
    assert compare_versions("3.0.1", "3.0.0") == 1
    assert compare_versions("2.9.9", "3.0.0") == -1
    assert is_newer("3.0.0", "2.2.0")
    assert not is_newer("3.0", "3.0.0")
    assert not is_newer("kaputt", "1.0.0")


def test_valid_repo():
    assert valid_repo("mixxermannipro/kernwacht")
    assert not valid_repo("../x")
    assert not valid_repo("a/b/c")
    assert not valid_repo("a b/c")
    assert not valid_repo("")
    assert not valid_repo("a//b")


# ------------------------------------------------------------------ Releases
def test_parse_release_ok():
    rel = parse_release(_payload(), current_version="3.0.0", repo=REPO)
    assert rel is not None
    assert rel["version"] == "3.1.0"
    assert rel["tag"] == "v3.1.0"
    assert rel["asset_name"] == "kernwacht-3.1.0.tar.gz"
    assert rel["asset_url"].startswith(f"https://github.com/{REPO}/releases/download/")
    assert rel["digest"] == "sha256:" + "a" * 64


def test_parse_release_skips_unsafe_or_not_newer():
    assert parse_release(_payload(draft=True), "3.0.0", REPO) is None
    assert parse_release(_payload(prerelease=True), "3.0.0", REPO) is None
    assert parse_release(_payload(tag="v3.0.0",
                                   asset_name="kernwacht-3.0.0.tar.gz"),
                         "3.0.0", REPO) is None
    assert parse_release(_payload(asset_name="anderes.tar.gz"), "3.0.0", REPO) is None
    assert parse_release(_payload(url="https://evil.example/kernwacht-3.1.0.tar.gz"),
                         "3.0.0", REPO) is None
    assert parse_release({"tag_name": "v9.9.9"}, "3.0.0", REPO) is None
    assert parse_release(None, "3.0.0", REPO) is None


def test_parse_sha256sums():
    h1, h2 = "a" * 64, "b" * 64
    text = (f"{h1}  kernwacht-3.1.0.tar.gz\n"
            f"{h2} *SHA256SUMS\n"
            "\n# Kommentar\nkaputte Zeile\n")
    out = parse_sha256sums(text)
    assert out["kernwacht-3.1.0.tar.gz"] == h1
    assert out["SHA256SUMS"] == h2
    assert len(out) == 2


def test_sha256_bytes():
    assert sha256_bytes(b"abc") == hashlib.sha256(b"abc").hexdigest()


# ------------------------------------------------------------------ Entpacken
def test_safe_extract_ok_and_tree_version(tmp_path):
    archive = _tar([
        ("kernwacht-3.1.0/src/kernwacht/__init__.py", b'__version__ = "3.1.0"\n'),
        ("kernwacht-3.1.0/src/kernwacht/main.py", b"# main\n"),
        ("kernwacht-3.1.0/install.sh", b"#!/bin/sh\n"),
    ], tmp_path / "rel.tar.gz")
    root = safe_extract_tarball(archive, tmp_path / "aus")
    assert (root / "install.sh").is_file()
    assert read_tree_version(root) == "3.1.0"


def test_safe_extract_rejects_traversal(tmp_path):
    archive = _tar([("../evil.txt", b"boom")], tmp_path / "bad.tar.gz")
    with pytest.raises(ValueError):
        safe_extract_tarball(archive, tmp_path / "aus2")
    assert not (tmp_path / "evil.txt").exists()


def test_safe_extract_rejects_absolute_and_links(tmp_path):
    archive = _tar([("/tmp/evil.txt", b"boom")], tmp_path / "bad2.tar.gz")
    with pytest.raises(ValueError):
        safe_extract_tarball(archive, tmp_path / "aus3")

    link = tarfile.TarInfo("kernwacht-3.1.0/link")
    link.type = tarfile.SYMTYPE
    link.linkname = "/etc/passwd"
    archive2 = _tar([
        ("kernwacht-3.1.0/src/kernwacht/__init__.py", b'__version__ = "3.1.0"\n'),
        link,
    ], tmp_path / "bad3.tar.gz")
    with pytest.raises(ValueError):
        safe_extract_tarball(archive2, tmp_path / "aus4")


def test_read_tree_version_direct_layout(tmp_path):
    pkg = tmp_path / "kernwacht"
    pkg.mkdir()
    (pkg / "__init__.py").write_text('__version__="9.9.9"\n')
    assert read_tree_version(tmp_path) == "9.9.9"
    assert read_tree_version(tmp_path / "gibtsnicht") is None


# ------------------------------------------------------------------ Install-Modus
def test_detect_install_mode(tmp_path):
    home = tmp_path / "home"
    user_main = home / ".local" / "share" / "kernwacht" / "kernwacht" / "main.py"
    user_main.parent.mkdir(parents=True)
    user_main.write_text("# x\n")
    assert detect_install_mode(user_main, home) == "user"

    repo = tmp_path / "repo"
    repo_main = repo / "src" / "kernwacht" / "main.py"
    repo_main.parent.mkdir(parents=True)
    repo_main.write_text("# x\n")
    (repo / "install.sh").write_text("#!/bin/sh\n")
    assert detect_install_mode(repo_main, home) == "repo"

    assert detect_install_mode(tmp_path / "anderwo" / "main.py", home) == "unknown"


# ------------------------------------------------------------------ Dienst
def _cache(path: Path, version="3.1.0"):
    data = {
        "ts": time.time(),
        "version": version,
        "tag": "v" + version,
        "name": "Kernwacht " + version,
        "url": f"https://github.com/{REPO}/releases/tag/v{version}",
        "asset_name": f"kernwacht-{version}.tar.gz",
        "asset_url": f"https://github.com/{REPO}/releases/download/v{version}/kernwacht-{version}.tar.gz",
        "asset_size": 10,
        "digest": "sha256:" + "b" * 64,
    }
    path.write_text(json.dumps(data))
    return data


def test_service_loads_cache_and_throttles(tmp_path):
    cache = tmp_path / "app-update.json"
    _cache(cache)
    svc = AppUpdateService(current_version="3.0.0", home=tmp_path,
                           cache_file=cache)
    assert svc.info["state"] == "available"
    assert svc.info["latest"] == "3.1.0"
    assert svc.info["current"] == "3.0.0"
    # Frischer Cache → kein Netzwerk, synchron aus dem Cache
    assert svc.check_async(False) is True
    assert svc.info["state"] == "available"


def test_service_repo_mode_cannot_install(tmp_path):
    repo = tmp_path / "repo"
    main_file = repo / "src" / "kernwacht" / "main.py"
    main_file.parent.mkdir(parents=True)
    main_file.write_text("# x\n")
    (repo / "install.sh").write_text("#!/bin/sh\n")
    cache = tmp_path / "app-update.json"
    _cache(cache)
    svc = AppUpdateService(current_version="3.0.0", home=tmp_path,
                           app_file=main_file, cache_file=cache)
    assert svc.info["mode"] == "repo"
    assert svc.info["can_update"] is False
    assert svc.install_async() is False


def test_service_cache_traversal_rejected(tmp_path):
    cache = tmp_path / "app-update.json"
    _cache(cache)
    data = json.loads(cache.read_text())
    data["asset_name"] = "../../evil.tar.gz"
    cache.write_text(json.dumps(data))
    svc = AppUpdateService(current_version="3.0.0", home=tmp_path, cache_file=cache)
    assert svc.info["state"] != "available"


def test_version_matches_changelog():
    import re

    from kernwacht import __version__

    changelog = (Path(__file__).resolve().parent.parent / "CHANGELOG.md").read_text(encoding="utf-8")
    m = re.search(r"^## (\d+\.\d+\.\d+) ", changelog, flags=re.M)
    assert m is not None
    assert m.group(1) == __version__


def test_service_fresh_current_cache_is_up_to_date(tmp_path):
    cache = tmp_path / "app-update.json"
    cache.write_text(json.dumps({"ts": time.time(), "version": "3.0.0"}))
    svc = AppUpdateService(current_version="3.0.0", home=tmp_path, cache_file=cache)
    assert svc.check_async(False) is True
    assert svc.info["state"] == "up_to_date"
    assert svc.info["checking"] is False
