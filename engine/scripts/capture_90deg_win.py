"""capture_90deg_win.py — Windows 60-FPS Real-Time Playtest Capture + 90-Degree Upright 1080x1920 Assembly (v1.2.0)."""
from __future__ import annotations

import argparse
import ctypes
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

for _st in (sys.stdout, sys.stderr):
    if hasattr(_st, "reconfigure"):
        try:
            _st.reconfigure(encoding="utf-8", errors="replace")
        except Exception:
            pass


class RECT(ctypes.Structure):
    _fields_ = [
        ("left", ctypes.c_long),
        ("top", ctypes.c_long),
        ("right", ctypes.c_long),
        ("bottom", ctypes.c_long),
    ]


def find_bin(name: str) -> str:
    found = shutil.which(name)
    if found:
        return found
    env_dir = os.environ.get("FFMPEG_DIR", "").strip()
    for base in (
        env_dir,
        os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Links"),
        os.path.expandvars(r"%USERPROFILE%\scoop\shims"),
        r"C:\ProgramData\chocolatey\bin",
        r"C:\ffmpeg\bin",
        r"C:\Work\Tools\ffmpeg\bin",
        r"D:\mmo\tools\heo-video-runtime\bin",
    ):
        if base:
            cand = Path(base) / f"{name}.exe"
            if cand.is_file():
                return str(cand)
    winget_pkgs = Path(os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages"))
    if winget_pkgs.is_dir():
        for hit in winget_pkgs.glob(f"Gyan.FFmpeg*/**/bin/{name}.exe"):
            if hit.is_file():
                return str(hit)
    raise FileNotFoundError(f"{name} not found on PATH or standard Windows FFmpeg folders (install via 'winget install Gyan.FFmpeg').")


def find_studio_window_title() -> str:
    cmd = "(Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue | Where-Object MainWindowTitle | Select-Object -First 1).MainWindowTitle"
    res = subprocess.run(["powershell", "-NoProfile", "-Command", cmd], capture_output=True, text=True, encoding="utf-8", errors="replace")
    title = res.stdout.strip()
    if not title:
        raise RuntimeError("Roblox Studio window not found. Open and maximize Roblox Studio first.")
    return title


def record_sideways_take(seconds: float, out_path: str, fps: int = 60, x: int = 0, y: int = 0, w: int = 1920, h: int = 1080, title: str | None = None) -> None:
    ffmpeg = find_bin("ffmpeg")
    try:
        ctypes.windll.user32.SetProcessDPIAware()
    except Exception:
        pass
    desk_w = int(ctypes.windll.user32.GetSystemMetrics(0)) or 1920
    desk_h = int(ctypes.windll.user32.GetSystemMetrics(1)) or 1080
    x = max(0, min(x, desk_w - 64))
    y = max(0, min(y, desk_h - 64))
    w = max(64, min(w, desk_w - x)) - (max(64, min(w, desk_w - x)) % 2)
    h = max(64, min(h, desk_h - y)) - (max(64, min(h, desk_h - y)) % 2)

    wnd = (title or find_studio_window_title()).replace("'", "''")
    subprocess.run(["powershell", "-NoProfile", "-Command", f"(New-Object -ComObject WScript.Shell).AppActivate('{wnd}') | Out-Null"], check=False)
    ctypes.windll.user32.SetCursorPos(900, 12)
    ctypes.windll.user32.ClipCursor(ctypes.byref(RECT(900, 12, 901, 13)))
    try:
        Path(out_path).parent.mkdir(parents=True, exist_ok=True)
        nvenc_cmd = [
            ffmpeg, "-y", "-loglevel", "warning", "-f", "gdigrab", "-framerate", str(fps), "-draw_mouse", "0",
            "-offset_x", str(x), "-offset_y", str(y), "-video_size", f"{w}x{h}", "-t", f"{seconds:.2f}",
            "-i", "desktop", "-c:v", "h264_nvenc", "-preset", "p3", "-cq", "16", "-pix_fmt", "yuv420p", out_path,
        ]
        if subprocess.run(nvenc_cmd).returncode != 0:
            cpu_cmd = [
                ffmpeg, "-y", "-loglevel", "warning", "-f", "gdigrab", "-framerate", str(fps), "-draw_mouse", "0",
                "-offset_x", str(x), "-offset_y", str(y), "-video_size", f"{w}x{h}", "-t", f"{seconds:.2f}",
                "-i", "desktop", "-c:v", "libx264", "-preset", "ultrafast", "-crf", "14", "-pix_fmt", "yuv420p", out_path,
            ]
            subprocess.run(cpu_cmd, check=True)
    finally:
        ctypes.windll.user32.ClipCursor(None)


def detect_story_start(ffmpeg: str, raw_video: str) -> float:
    # Restrict scan to first 10s pre-roll so dark @Gneef night scenes mid-episode are never mistaken for sync-flash!
    proc = subprocess.run(
        [ffmpeg, "-t", "10", "-i", raw_video, "-vf", "blackdetect=d=0.12:pix_th=0.08", "-an", "-f", "null", "-"],
        capture_output=True, text=True, encoding="utf-8", errors="replace",
    )
    matches = re.findall(r"black_start:([\d.]+)\s+black_end:([\d.]+)", proc.stderr)
    for idx in range(len(matches) - 1):
        flash_gap = float(matches[idx + 1][0]) - float(matches[idx][1])
        if 0.04 <= flash_gap <= 0.35:
            return float(matches[idx + 1][1])
    if matches and float(matches[0][0]) < 2.0:
        return float(matches[0][1])
    return 0.0


def build_12_frame_spot_sheet(ffmpeg: str, ffprobe: str, video_path: str, sheet_out: str) -> None:
    probe = subprocess.run(
        [ffprobe, "-v", "error", "-show_entries", "format=duration", "-of", "json", video_path],
        capture_output=True, text=True, encoding="utf-8", errors="replace", check=True,
    )
    dur = max(1.0, float(json.loads(probe.stdout)["format"]["duration"]))
    step = max(0.25, dur / 12.5)
    Path(sheet_out).parent.mkdir(parents=True, exist_ok=True)
    vf = f"fps=1/{step:.4f},scale=270:480,tile=4x3:padding=6:margin=6:color=0x121624"
    subprocess.run([ffmpeg, "-y", "-loglevel", "warning", "-i", video_path, "-frames:v", "1", "-vf", vf, "-q:v", "3", sheet_out], check=True)


def finish_upright_short(raw_video: str, out_path: str, audio_path: str | None = None, ass_subs: str | None = None, rotate_dir: str = "ccw", manual_trim_sec: float | None = None, spot_sheet: str = "qa/final_check.jpg") -> None:
    ffmpeg = find_bin("ffmpeg")
    ffprobe = find_bin("ffprobe")
    start_s = manual_trim_sec if manual_trim_sec is not None else detect_story_start(ffmpeg, raw_video)
    # +90° Z-roll puts Head at 3 o'clock (x=1919) -> transpose=2 (90° CCW) puts Head upright at TOP (y=0)!
    transpose = "transpose=2" if rotate_dir == "ccw" else "transpose=1"
    vf_parts = [transpose, "scale=1080:1920:flags=lanczos:force_original_aspect_ratio=increase", "crop=1080:1920"]
    if ass_subs:
        escaped_ass = Path(ass_subs).resolve().as_posix().replace(":", r"\:")
        vf_parts.append(f"ass='{escaped_ass}'")
    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    cmd = [ffmpeg, "-y", "-ss", f"{start_s:.3f}", "-i", raw_video]
    if audio_path:
        cmd += ["-i", audio_path, "-shortest", "-map", "0:v:0", "-map", "1:a:0", "-c:a", "aac", "-b:a", "192k"]
    cmd += ["-vf", ",".join(vf_parts), "-c:v", "libx264", "-preset", "medium", "-crf", "17", "-pix_fmt", "yuv420p", "-movflags", "+faststart", out_path]
    subprocess.run(cmd, check=True)
    if spot_sheet:
        build_12_frame_spot_sheet(ffmpeg, ffprobe, out_path, spot_sheet)


def main() -> None:
    p = argparse.ArgumentParser(allow_abbrev=False)
    sub = p.add_subparsers(dest="cmd", required=True)
    pr = sub.add_parser("record")
    pr.add_argument("--seconds", type=float, required=True)
    pr.add_argument("--out", required=True)
    pr.add_argument("--fps", type=int, default=60)
    pr.add_argument("--x", type=int, default=0)
    pr.add_argument("--y", type=int, default=0)
    pr.add_argument("--w", type=int, default=1920)
    pr.add_argument("--h", type=int, default=1080)
    pf = sub.add_parser("finish")
    pf.add_argument("--raw", required=True)
    pf.add_argument("--out", required=True)
    pf.add_argument("--audio", default=None)
    pf.add_argument("--subs", default=None)
    pf.add_argument("--rotate", choices=["ccw", "cw"], default="ccw")
    pf.add_argument("--trim-sec", type=float, default=None)
    pf.add_argument("--spot-sheet", default="qa/final_check.jpg")
    a = p.parse_args()
    if a.cmd == "record":
        record_sideways_take(a.seconds, a.out, a.fps, a.x, a.y, a.w, a.h)
    else:
        finish_upright_short(a.raw, a.out, a.audio, a.subs, a.rotate, a.trim_sec, a.spot_sheet)


if __name__ == "__main__":
    main()
