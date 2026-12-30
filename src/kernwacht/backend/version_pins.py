"""Benutzerlokale Versionsverwaltung: Updates überspringen oder Apps einfrieren.

Speichert übersprungene Versionen und pausierte Apps unter
~/.local/state/kernwacht/pinned.json (keine Root-Rechte nötig, jederzeit
umkehrbar).
"""
from __future__ import annotations

from pathlib import Path

from .util import STATE_DIR, ensure_dirs, load_json, save_json

PIN_FILE = STATE_DIR / "pinned.json"


def _empty() -> dict:
    return {"skipped": {}, "held": {}}


def _normalize(data) -> dict:
    if not isinstance(data, dict):
        return _empty()
    skipped = data.get("skipped") if isinstance(data.get("skipped"), dict) else {}
    held = data.get("held") if isinstance(data.get("held"), dict) else {}
    return {
        "skipped": {str(k): str(v) for k, v in skipped.items() if str(k).strip()},
        "held": {str(k): str(v) for k, v in held.items() if str(k).strip()},
    }


def load_pins(path: Path | None = None) -> dict:
    p = Path(path) if path else PIN_FILE
    return _normalize(load_json(p, _empty()))


def save_pins(data: dict, path: Path | None = None) -> None:
    p = Path(path) if path else PIN_FILE
    ensure_dirs()
    save_json(p, _normalize(data))


def item_pin_key(item: dict) -> str:
    """Stabiler Schlüssel für ein Update-Item über mehrere Prüfungen hinweg."""
    if not isinstance(item, dict):
        return ""
    if item.get("id"):
        return str(item["id"])
    src = str(item.get("source") or "").strip().lower()
    if item.get("ref"):
        return f"flatpak-runtime:{item.get('scope', 'user')}:{item['ref']}"
    if item.get("app_id"):
        return f"flatpak:{item.get('scope', 'user')}:{item['app_id']}"
    name = str(item.get("name") or "").strip()
    if not name:
        return ""
    return f"{src}:{name}" if src else f"pkg:{name}"


def item_pin_version(item: dict) -> str:
    if not isinstance(item, dict):
        return ""
    return str(item.get("version") or item.get("release") or item.get("build") or "").strip()


def skip_version(key: str, version: str, label: str = "", path: Path | None = None) -> dict:
    key = str(key or "").strip()
    ver = str(version or "").strip()
    data = load_pins(path)
    if not key:
        return data
    if ver:
        data["skipped"][key] = ver
    else:
        data["held"][key] = label or key
    save_pins(data, path)
    return data


def hold_item(key: str, label: str = "", path: Path | None = None) -> dict:
    key = str(key or "").strip()
    data = load_pins(path)
    if not key:
        return data
    data["held"][key] = str(label or key).strip()
    data["skipped"].pop(key, None)
    save_pins(data, path)
    return data


def unpin_item(key: str, path: Path | None = None) -> dict:
    key = str(key or "").strip()
    data = load_pins(path)
    data["skipped"].pop(key, None)
    data["held"].pop(key, None)
    save_pins(data, path)
    return data


def is_pinned(item: dict, pins: dict | None = None) -> tuple[bool, str]:
    """Gibt (pinned, reason) zurück: reason ist 'held' | 'skipped' | ''."""
    pins = _normalize(pins if pins is not None else load_pins())
    key = item_pin_key(item)
    if not key:
        return (False, "")
    if key in pins["held"]:
        return (True, "held")
    ver = item_pin_version(item)
    skipped_ver = pins["skipped"].get(key)
    if skipped_ver and (not ver or skipped_ver == ver):
        return (True, "skipped")
    return (False, "")


def apply_pins(items: list[dict], pins: dict | None = None) -> tuple[list[dict], list[dict]]:
    """Teilt eine Item-Liste in (aktiv, pausiert/übersprungen)."""
    pins = _normalize(pins if pins is not None else load_pins())
    active: list[dict] = []
    pinned: list[dict] = []
    for raw in items or []:
        it = dict(raw)
        key = item_pin_key(it)
        flag, reason = is_pinned(it, pins)
        it["pin_key"] = key
        if flag:
            it["pinned"] = True
            it["pin_reason"] = reason
            pinned.append(it)
        else:
            it["pinned"] = False
            it["pin_reason"] = ""
            active.append(it)
    return active, pinned
