#!/usr/bin/env python3
"""doctor.py — Cross-PC environment readiness check for roblox-video-skills v1.2.0."""
from __future__ import annotations

import importlib.util
import json
import os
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


def _find_tool(name: str) -> str | None:
    found = shutil.which(name)
    if found:
        return found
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
    hit = next((p for p in cands if p and Path(p).is_file()), None)
    if hit:
        return hit
    winget_pkgs = Path(os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages"))
    if winget_pkgs.is_dir():
        for pkg_hit in winget_pkgs.glob(f"Gyan.FFmpeg*/**/bin/{name}.exe"):
            if pkg_hit.is_file():
                return str(pkg_hit)
    return None


def main() -> int:
    ffmpeg = _find_tool("ffmpeg")
    ffprobe = _find_tool("ffprobe")
    whisper_ok = importlib.util.find_spec("faster_whisper") is not None
    eleven_key = bool(os.environ.get("ELEVENLABS_API_KEY", "").strip())
    roblox_dir = Path(os.path.expandvars(r"%LOCALAPPDATA%\Roblox")).exists()
    mcp_detected = any(
        Path(os.path.expandvars(p)).exists()
        for p in (
            r"%USERPROFILE%\.gemini\antigravity\mcp\Roblox_Studio\instructions.md",
            r"%USERPROFILE%\.gemini\config\mcp_config.json",
            r"%USERPROFILE%\.claude.json",
        )
    )
    baseplate = (SUITE_ROOT / "engine" / "place" / "Master_Gneef_Future_Baseplate.rbxlx").is_file()

    report = {
        "ok": bool(ffmpeg and ffprobe and baseplate),
        "python": sys.version.split()[0],
        "ffmpeg": ffmpeg,
        "ffprobe": ffprobe,
        "faster_whisper_installed": whisper_ok,
        "elevenlabs_api_key_set": eleven_key,
        "roblox_studio_installed": roblox_dir,
        "mcp_config_detected": mcp_detected,
        "master_future_baseplate": baseplate,
    }
    print(json.dumps(report, indent=2, ensure_ascii=False))
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
