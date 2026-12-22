"""Read Apollo's existing app list without writing to it or exposing commands."""
import base64
import hashlib
import json
from pathlib import Path
from uuid import UUID

MAX_COVER = 2 * 1024 * 1024
MAX_TOTAL_COVERS = 24 * 1024 * 1024

def load_games(apps_path: Path, artwork_roots: list[Path], hidden: list[str]) -> list[dict]:
    doc = json.loads(apps_path.read_text(encoding="utf-8-sig"))
    if not isinstance(doc, dict) or not isinstance(doc.get("apps"), list):
        raise ValueError("Apollo apps.json must contain an apps array")
    roots = [p.resolve() for p in artwork_roots]
    blocked = {n.casefold() for n in hidden}
    games, seen = [], set()
    budget = MAX_TOTAL_COVERS
    for app in doc["apps"]:
        if not isinstance(app, dict):
            continue
        name = app.get("name")
        if not isinstance(name, str) or not name.strip() or name.casefold() in blocked:
            continue
        raw_uuid = app.get("uuid")
        try:
            app_uuid = str(UUID(str(raw_uuid)))
        except (ValueError, TypeError):
            app_uuid = None
        id_ = app_uuid or hashlib.sha256(name.encode()).hexdigest()[:32]
        if id_ in seen:
            continue
        seen.add(id_)
        cover = None
        image = app.get("image-path")
        if isinstance(image, str) and image:
            p = Path(image)
            candidates = [p] if p.is_absolute() else [root / p for root in roots]
            for candidate in candidates:
                try:
                    resolved = candidate.resolve(strict=True)
                    if not any(resolved.is_relative_to(root) for root in roots):
                        continue
                    if resolved.suffix.lower() not in {".png", ".jpg", ".jpeg", ".webp"}:
                        continue
                    if not resolved.is_file() or resolved.stat().st_size > min(MAX_COVER, budget):
                        continue
                    data = resolved.read_bytes()
                    if len(data) > min(MAX_COVER, budget):
                        continue
                    if not (data.startswith(b"\x89PNG\r\n\x1a\n") or data.startswith(b"\xff\xd8\xff") or
                            (data.startswith(b"RIFF") and data[8:12] == b"WEBP")):
                        continue
                    cover = base64.b64encode(data).decode("ascii")
                    budget -= len(data)
                    break
                except OSError:
                    continue
        games.append({"id": id_, "name": name, "app_uuid": app_uuid, "cover": cover})
    return sorted(games, key=lambda x: x["name"].casefold())
