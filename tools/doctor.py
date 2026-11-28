#!/usr/bin/env python3
"""doctor.py — Cross-platform environment readiness check for roblox-video-skills."""
from __future__ import annotations

import json
import os
import shutil
import sys
from pathlib import Path

SUITE_ROOT = Path(__file__).resolve().parents[1]


def _find_tool(name: str) -> str | None:
    env_dir = os.environ.get("FFMPEG_DIR", "").strip()
    cands = [
        str(Path(env_dir) / f"{name}.exe") if env_dir else "",
        os.path.expandvars(rf"%LOCALAPPDATA%\Microsoft\WinGet\Links\{name}.exe"),
        os.path.expandvars(rf"%USERPROFILE%\scoop\shims\{name}.exe"),
        rf"C:\ProgramData\chocolatey\bin\{name}.exe",
        rf"C:\ffmpeg\bin\{name}.exe",
        rf"C:\Work\Tools\ffmpeg\bin\{name}.exe",
        rf"D:\mmo\tools\heo-video-runtime\bin\{name}.exe",
    ]
    return shutil.which(name) or next((p for p in cands if p and Path(p).is_file()), None)


def main() -> int:
    ffmpeg = _find_tool("ffmpeg")
    ffprobe = _find_tool("ffprobe")
    roblox_dir = Path(os.path.expandvars(r"%LOCALAPPDATA%\Roblox")).exists()
    mcp_schema = Path(os.path.expandvars(r"%USERPROFILE%\.gemini\antigravity\mcp\Roblox_Studio\instructions.md")).is_file()
    baseplate = (SUITE_ROOT / "engine" / "place" / "Master_Gneef_Future_Baseplate.rbxlx").is_file()

    report = {
        "ok": bool(ffmpeg and ffprobe and baseplate),
        "python": sys.version.split()[0],
        "ffmpeg": ffmpeg,
        "ffprobe": ffprobe,
        "roblox_studio_installed": roblox_dir,
        "antigravity_roblox_mcp_detected": mcp_schema,
        "master_future_baseplate": baseplate,
    }
    print(json.dumps(report, indent=2))
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
