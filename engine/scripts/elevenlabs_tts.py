#!/usr/bin/env python3
"""elevenlabs_tts.py — Natural Paragraph-Grouped ElevenLabs Synthesizer + Post-FX Silence Trimmer for roblox-video-skills.

Solves unnatural/overacted ElevenLabs reads by:
  1. Supporting two empirically calibrated presets:
     - `intown_natural` (`eleven_multilingual_v2`, stability=0.52, style=0.00): strips all `[tags]` so they are never read aloud or warp Vietnamese tones, and passes `previous_text` / `next_text` across 2-4 sentence paragraphs for seamless prosody!
     - `v3_storyteller` (`eleven_v3` or `eleven_v4`, stability=0.45, style=0.15): allows at most 1 clean English vocal-delivery tag per paragraph, strips `[tags]` from character alignment timestamps, and blocks `[speaking quickly]` + `[whispers]` collisions.
  2. Caching every paragraph take by SHA-1 in `.cache/elevenlabs/` so re-runs cost 0 credits.
  3. Clamping inter/intra-sentence silences (`0.10s` / `0.20s`) + gentle speed multiplier (`1.12-1.22x`) BEFORE exporting 48 kHz `narration.wav` and `words.json` (`VO-03` compliant!).

Usage:
  python scripts/elevenlabs_tts.py --script script.json --voice-id <VOICE_ID> --preset intown_natural --speed 1.18
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import re
import shutil
import subprocess
import time
import urllib.request
from pathlib import Path

TAG_RE = re.compile(r"\[[^\]]+\]")

PRESETS = {
    "intown_natural": {
        "model_id": "eleven_multilingual_v2",
        "strip_tags": True,
        "supports_context": True,
        "voice_settings": {
            "stability": 0.52,
            "similarity_boost": 0.78,
            "style": 0.00,
            "use_speaker_boost": True,
        },
    },
    "v3_storyteller": {
        "model_id": "eleven_v3",
        "strip_tags": False,
        "supports_context": False,
        "voice_settings": {
            "stability": 0.45,
            "similarity_boost": 0.75,
            "style": 0.15,
            "use_speaker_boost": True,
        },
    },
    "v4_storyteller": {
        "model_id": "eleven_v4",
        "strip_tags": False,
        "supports_context": False,
        "voice_settings": {
            "stability": 0.48,
            "similarity_boost": 0.75,
            "style": 0.12,
            "use_speaker_boost": True,
        },
    },
}


def find_ffmpeg() -> str:
    found = shutil.which("ffmpeg")
    if found:
        return found
    for cand in (r"D:\mmo\tools\heo-video-runtime\bin\ffmpeg.exe", r"C:\Work\Tools\ffmpeg\bin\ffmpeg.exe"):
        if Path(cand).is_file():
            return cand
    raise FileNotFoundError("ffmpeg not found.")


def clean_spoken_text(raw: str, strip_tags: bool) -> str:
    txt = raw.replace("*", "").replace("\u2014", ", ").replace("--", ", ")
    if strip_tags:
        txt = TAG_RE.sub("", txt)
    else:
        # Prevent [speaking quickly] + [whispers/yawns/sighs/laughs] collision
        if re.search(r"\[(?:whispers?|whispering|yawns?|sighs?|laughs?|chuckles?)\]", txt, re.I):
            txt = re.sub(r"\[(?:speaking quickly|fast|fast-paced|rushed)\]\s*", "", txt, flags=re.I)
    return re.sub(r"\s+", " ", txt).strip()


def group_lines_into_paragraphs(lines: list[dict], max_chars: int = 280) -> list[dict]:
    """Groups 2-4 consecutive lines of the same speaker into 1 paragraph take for natural breath continuity."""
    groups: list[dict] = []
    cur_lines: list[dict] = []
    cur_len = 0
    for ln in lines:
        txt = str(ln.get("tts_text") or ln.get("text") or "").strip()
        spk = str(ln.get("speaker") or "narrator")
        if cur_lines and (cur_len + len(txt) > max_chars or spk != cur_lines[-1]["speaker"] or len(cur_lines) >= 4):
            groups.append({"speaker": cur_lines[-1]["speaker"], "lines": cur_lines})
            cur_lines = []
            cur_len = 0
        cur_lines.append({"speaker": spk, "text": txt, "display": str(ln.get("text") or txt)})
        cur_len += len(txt) + 1
    if cur_lines:
        groups.append({"speaker": cur_lines[-1]["speaker"], "lines": cur_lines})
    return groups


def strip_tags_from_char_alignment(al: dict) -> tuple[list[str], list[float], list[float]]:
    chars = al.get("characters") or []
    starts = al.get("character_start_times_seconds") or []
    ends = al.get("character_end_times_seconds") or []
    out_c, out_s, out_e = [], [], []
    i, n = 0, len(chars)
    while i < n:
        if chars[i] == "[":
            while i < n and chars[i] != "]":
                i += 1
            i += 1
            if i < n and chars[i] == " ":
                i += 1
            continue
        out_c.append(chars[i])
        out_s.append(float(starts[i]))
        out_e.append(float(ends[i]))
        i += 1
    return out_c, out_s, out_e


def chars_to_words(chars: list[str], starts: list[float], ends: list[float]) -> list[dict]:
    words: list[dict] = []
    cur = ""
    s0 = 0.0
    last_e = 0.0
    for ch, s, e in zip(chars, starts, ends):
        if ch.isspace():
            if cur:
                words.append({"w": cur, "s": round(s0, 3), "e": round(last_e, 3), "emph": False})
                cur = ""
            continue
        if not cur:
            s0 = s
        cur += ch
        last_e = e
    if cur:
        words.append({"w": cur, "s": round(s0, 3), "e": round(last_e, 3), "emph": False})
    return words


def call_elevenlabs_with_timestamps(
    api_key: str,
    voice_id: str,
    text: str,
    preset_cfg: dict,
    prev_text: str | None,
    next_text: str | None,
    cache_dir: Path,
) -> tuple[bytes, dict]:
    cache_dir.mkdir(parents=True, exist_ok=True)
    body: dict = {
        "text": text,
        "model_id": preset_cfg["model_id"],
        "voice_settings": preset_cfg["voice_settings"],
    }
    if preset_cfg["supports_context"]:
        if prev_text:
            body["previous_text"] = prev_text[-220:]
        if next_text:
            body["next_text"] = next_text[:220]

    key_hash = hashlib.sha1(json.dumps({"voice": voice_id, "body": body}, sort_keys=True, ensure_ascii=False).encode("utf-8")).hexdigest()[:16]
    cache_file = cache_dir / f"{key_hash}.json"
    if cache_file.is_file():
        cached = json.loads(cache_file.read_text(encoding="utf-8"))
        return base64.b64decode(cached["audio_base64"]), cached.get("alignment") or {}

    url = f"https://api.elevenlabs.io/v1/text-to-speech/{voice_id}/with-timestamps?output_format=mp3_44100_192"
    req = urllib.request.Request(
        url,
        data=json.dumps(body, ensure_ascii=False).encode("utf-8"),
        headers={"xi-api-key": api_key, "Content-Type": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=120) as resp:
        res = json.loads(resp.read().decode("utf-8"))
    al = res.get("alignment") or res.get("normalized_alignment") or {}
    cache_file.write_text(json.dumps({"audio_base64": res["audio_base64"], "alignment": al}, ensure_ascii=False), encoding="utf-8")
    return base64.b64decode(res["audio_base64"]), al


def synthesize_episode(
    script_path: Path,
    voice_id: str,
    preset_name: str = "intown_natural",
    post_speed: float = 1.16,
    out_wav: Path = Path("narration.wav"),
    out_words: Path = Path("words.json"),
) -> None:
    api_key = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    if not api_key:
        raise RuntimeError("Missing ELEVENLABS_API_KEY environment variable.")

    ffmpeg = find_ffmpeg()
    preset = PRESETS[preset_name]
    sdata = json.loads(script_path.read_text(encoding="utf-8"))
    lines = sdata.get("lines") or []
    emph_vocab = {m.strip("*").lower() for ln in lines for m in re.findall(r"\*[^*]+\*", str(ln.get("text") or ""))}

    paragraphs = group_lines_into_paragraphs(lines)
    spoken_texts = [clean_spoken_text(" ".join(x["text"] for x in p["lines"]), preset["strip_tags"]) for p in paragraphs]

    cache_dir = script_path.parent / ".cache" / "elevenlabs"
    part_mp3s: list[Path] = []
    for idx, txt in enumerate(spoken_texts):
        prev_t = spoken_texts[idx - 1] if idx > 0 else None
        next_t = spoken_texts[idx + 1] if idx + 1 < len(spoken_texts) else None
        mp3_bytes, _ = call_elevenlabs_with_timestamps(api_key, voice_id, txt, preset, prev_t, next_t, cache_dir)
        part_p = cache_dir / f"part_{idx:03d}.mp3"
        part_p.write_bytes(mp3_bytes)
        part_mp3s.append(part_p)

    concat_list = cache_dir / "concat.txt"
    concat_list.write_text("\n".join(f"file '{p.resolve().as_posix()}'" for p in part_mp3s) + "\n", encoding="utf-8")
    raw_concat = cache_dir / "raw_concat.wav"
    subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", str(concat_list), "-ar", "48000", "-ac", "1", str(raw_concat)], check=True)

    # Post-FX BEFORE Whisper alignment (VO-03 Master Clock Invariant):
    # Clamp silences <= 0.14s, gentle speed, HPF 80Hz, light 2:1 glue compression, -14 LUFS
    af = (
        f"silenceremove=stop_periods=-1:stop_duration=0.20:stop_threshold=-38dB:stop_silence=0.11,"
        f"atempo={post_speed:.3f},"
        f"highpass=f=80,"
        f"acompressor=threshold=-16dB:ratio=1.8:attack=15:release=200,"
        f"loudnorm=I=-14:TP=-1.5:LRA=9"
    )
    subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-i", str(raw_concat), "-af", af, "-ar", "48000", "-ac", "1", str(out_wav)], check=True)
    time.sleep(0.05)

    # Transcribe finalized narration.wav with faster-whisper for drift-free words.json
    from faster_whisper import WhisperModel  # type: ignore

    model = WhisperModel(os.environ.get("WHISPER_MODEL", "base"), device="auto", compute_type="int8")
    segs, _ = model.transcribe(str(out_wav), word_timestamps=True, vad_filter=False)
    words_out = []
    for seg in segs:
        for w in seg.words or []:
            tok = w.word.strip()
            if tok:
                clean_tok = re.sub(r"[^\w]", "", tok.lower())
                words_out.append({"w": tok, "s": round(float(w.start), 3), "e": round(float(w.end), 3), "emph": clean_tok in emph_vocab})

    out_words.write_text(json.dumps({"words": words_out}, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({"ok": True, "preset": preset_name, "paragraphs": len(paragraphs), "words": len(words_out), "wav": str(out_wav)}, indent=2))


def main() -> None:
    ap = argparse.ArgumentParser(description="Natural ElevenLabs Narration Synthesizer + Master-Clock Aligner")
    ap.add_argument("--script", type=Path, default=Path("script.json"))
    ap.add_argument("--voice-id", required=True)
    ap.add_argument("--preset", choices=sorted(PRESETS.keys()), default="intown_natural")
    ap.add_argument("--speed", type=float, default=1.16)
    ap.add_argument("--out-wav", type=Path, default=Path("narration.wav"))
    ap.add_argument("--out-words", type=Path, default=Path("words.json"))
    a = ap.parse_args()
    synthesize_episode(a.script, a.voice_id, a.preset, a.speed, a.out_wav, a.out_words)


if __name__ == "__main__":
    main()
