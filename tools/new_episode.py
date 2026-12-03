#!/usr/bin/env python3
"""new_episode.py — Scaffold a clean anti-bypass Roblox story-video episode workspace (v1.2.0)."""
from __future__ import annotations

import argparse
import datetime as dt
import json
import shutil
import sys
from pathlib import Path

for _st in (sys.stdout, sys.stderr):
    if hasattr(_st, "reconfigure"):
        try:
            _st.reconfigure(encoding="utf-8", errors="replace")
        except Exception:
            pass

SUITE_ROOT = Path(__file__).resolve().parents[1]


def scaffold(dest: Path, track: str, lang: str, mode: str = "picture-first") -> None:
    dest = dest.resolve()
    if (dest / ".rbv_episode.json").exists():
        raise FileExistsError(f"Episode already exists at {dest}")
    dest.mkdir(parents=True, exist_ok=True)

    ign = shutil.ignore_patterns("__pycache__", "*.pyc", "*.pyo")
    shutil.copytree(SUITE_ROOT / "standards", dest / "standards", dirs_exist_ok=True, ignore=ign)
    shutil.copytree(SUITE_ROOT / "engine" / "scripts", dest / "scripts", dirs_exist_ok=True, ignore=ign)
    shutil.copytree(SUITE_ROOT / "engine" / "place", dest / "engine" / "place", dirs_exist_ok=True, ignore=ign)
    shutil.copytree(SUITE_ROOT / "engine" / "roblox", dest / "engine" / "roblox", dirs_exist_ok=True, ignore=ign)

    for sub in ("episode", "gates", "logs", "qa/world", "qa/rehearsal", "qa/blind_review", "qa/review", "out"):
        (dest / sub).mkdir(parents=True, exist_ok=True)

    pipeline_mode = "picture_first" if mode == "picture-first" else "voice_first"
    meta = {
        "suite": "roblox-video-skills",
        "version": "2.1.0",
        "track": track,
        "lang": lang,
        "pipeline_mode": pipeline_mode,
        "created_at": dt.datetime.now(dt.timezone.utc).isoformat(),
    }
    (dest / ".rbv_episode.json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")
    (dest / "brief.md").write_text(
        "# Episode Brief\n\n## Rule Mechanic\n- Cause:\n- Physical Effect:\n- Muted 1.5s Visual:\n\n## 5-Knot Spine\n1. K1_RULE_HOOK:\n2. K2_HANDICAP_AND_PLANTS:\n3. K3_ESCALATING_FAILURES:\n4. K4_RULE_HACK_AND_COST:\n5. K5_CALLBACK_AND_CTA:\n\n## Pure-Action No-VO Beats (1.5-3.0s)\n1.\n\n## Planted Clues\n1.\n2.\n3.\n",
        encoding="utf-8",
    )
    print(json.dumps({"ok": True, "episode_root": str(dest), "track": track, "lang": lang, "pipeline_mode": pipeline_mode}, indent=2, ensure_ascii=False))


def upgrade_episode(dest: Path) -> None:
    dest = dest.resolve()
    meta_p = dest / ".rbv_episode.json"
    if not meta_p.is_file():
        raise FileNotFoundError(f"No .rbv_episode.json found at {dest}")
    ign = shutil.ignore_patterns("__pycache__", "*.pyc", "*.pyo")
    shutil.copytree(SUITE_ROOT / "standards", dest / "standards", dirs_exist_ok=True, ignore=ign)
    shutil.copytree(SUITE_ROOT / "engine" / "scripts", dest / "scripts", dirs_exist_ok=True, ignore=ign)
    shutil.copytree(SUITE_ROOT / "engine" / "place", dest / "engine" / "place", dirs_exist_ok=True, ignore=ign)
    shutil.copytree(SUITE_ROOT / "engine" / "roblox", dest / "engine" / "roblox", dirs_exist_ok=True, ignore=ign)
    meta = json.loads(meta_p.read_text(encoding="utf-8-sig"))
    meta["version"] = "2.1.0"
    meta["upgraded_at"] = dt.datetime.now(dt.timezone.utc).isoformat()
    meta_p.write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"ok": True, "upgraded": str(dest), "version": "2.1.0"}, indent=2, ensure_ascii=False))


def main() -> None:
    p = argparse.ArgumentParser(description="Scaffold or upgrade a roblox-video-skills episode", allow_abbrev=False)
    p.add_argument("dest", type=Path)
    p.add_argument("--track", choices=["flagship", "sprint"], default="flagship")
    p.add_argument("--lang", choices=["vi", "en"], default="vi")
    p.add_argument("--mode", choices=["picture-first", "voice-first"], default="picture-first", help="Pipeline order: picture-first (v2.1.0 default) or voice-first (legacy)")
    p.add_argument("--upgrade", action="store_true", help="Refresh standards/, scripts/, and engine/ from plugin root")
    a = p.parse_args()
    if a.upgrade:
        upgrade_episode(a.dest)
    else:
        scaffold(a.dest, a.track, a.lang, a.mode)


if __name__ == "__main__":
    main()
