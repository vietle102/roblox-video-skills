#!/usr/bin/env python3
"""elevenlabs_tts.py — Credit-Safe Per-Block ElevenLabs Synthesizer & 1-Sentence Sample Auditioner (v1.1.0).

Protects ElevenLabs credits and guarantees natural storytelling prosody via 4 strict stages:
  1. `--mode preview` (0 credits, Gate G2):
     - Auto-builds or validates sweet-spot `tts_blocks` (`75-240` chars, `1-2` sentences per block — short enough that re-taking 1 block never wastes a giant paragraph, long enough to avoid 30 choppy API calls).
     - Writes `qa/tts_preview.md` showing every block's exact `[tags]`, character count, the exact 1-sentence sample to test first, and total credit estimate so the user approves text + `[tags]` BEFORE any API call.
  2. `--mode sample` (~80-160 credits, Gate G3 Step 1):
     - Synthesizes ONLY 1 sentence (`qa/voice_sample.mp3`) from the chosen block (default `B01`) so the user can listen and approve voice + `[tag]` behavior first.
  3. `--mode block --block B01 ...` or `--mode remaining` (Gate G3 Step 2 — locked until `gates/G3.sample.json` exists!):
     - Synthesizes block-by-block (`B01`, `B02`...) with independent per-block SHA-1 cache in `.cache/elevenlabs/`. Editing 1 block later re-synthesizes ONLY that ~150-char block; untouched blocks cost 0 credits. Never dumps the whole episode into 1 giant API request!
  4. `--mode assemble` (0 credits, Gate G3 Step 3):
     - Concatenates per-block takes, clamps silences (`0.11s`) + gentle `atempo` (`1.12-1.22x`), exports 48 kHz `narration.wav`, and runs Whisper alignment AFTER Post-FX (`VO-03` Master-Clock invariant).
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
import sys
import time
import urllib.request
from pathlib import Path

TAG_RE = re.compile(r"\[[^\]]+\]")

PRESETS = {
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
}


def find_ffmpeg() -> str:
    found = shutil.which("ffmpeg")
    if found:
        return found
    env_dir = os.environ.get("FFMPEG_DIR", "").strip()
    for cand in (
        str(Path(env_dir) / "ffmpeg.exe") if env_dir else "",
        os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Links\ffmpeg.exe"),
        os.path.expandvars(r"%USERPROFILE%\scoop\shims\ffmpeg.exe"),
        r"C:\ProgramData\chocolatey\bin\ffmpeg.exe",
        r"C:\ffmpeg\bin\ffmpeg.exe",
        r"C:\Work\Tools\ffmpeg\bin\ffmpeg.exe",
        r"D:\mmo\tools\heo-video-runtime\bin\ffmpeg.exe",
    ):
        if cand and Path(cand).is_file():
            return cand
    raise FileNotFoundError("ffmpeg not found. Install via 'winget install Gyan.FFmpeg' or set FFMPEG_DIR.")


def clean_spoken_text(raw: str, strip_tags: bool) -> str:
    txt = raw.replace("*", "").replace("\u2014", ", ").replace("--", ", ")
    if strip_tags:
        txt = TAG_RE.sub("", txt)
    else:
        if re.search(r"\[(?:whispers?|whispering|yawns?|sighs?|laughs?|chuckles?)\]", txt, re.I):
            txt = re.sub(r"\[(?:speaking quickly|fast|fast-paced|rushed)\]\s*", "", txt, flags=re.I)
    return re.sub(r"\s+", " ", txt).strip()


def count_sentences(text: str) -> int:
    stripped = TAG_RE.sub("", text).replace("...", " ").strip()
    parts = [p.strip() for p in re.split(r"[.!?]+", stripped) if p.strip()]
    return max(1, len(parts))


def extract_first_sentence(raw_block_text: str, max_chars: int = 180) -> str:
    """Extracts ONLY 1 sentence (preserving any leading [tag]) for low-cost voice audition."""
    txt = raw_block_text.replace("*", "").strip()
    lead_tags = " ".join(m.group(0) for m in re.finditer(r"^\s*(?:\[[^\]]+\]\s*)+", txt)).strip()
    body = re.sub(r"^\s*(?:\[[^\]]+\]\s*)+", "", txt).strip()
    # Protect '...' before splitting on first sentence terminator
    safe_body = body.replace("...", "\u2026")
    m = re.search(r"^(.+?[.!?])(?:\s+|$)", safe_body)
    first_sent = m.group(1) if m else safe_body
    first_sent = first_sent.replace("\u2026", "...").strip()
    combined = f"{lead_tags} {first_sent}".strip() if lead_tags else first_sent
    if len(combined) > max_chars:
        cut = combined[:max_chars].rsplit(" ", 1)[0].rstrip(",;:") + "."
        return cut
    return combined


def auto_build_tts_blocks(lines: list[dict], min_chars: int = 85, max_chars: int = 220) -> list[dict]:
    """Splits script lines into sweet-spot `tts_blocks` (75-240 chars, 1-2 sentences each)."""
    blocks: list[dict] = []
    cur_ids: list[int] = []
    cur_parts: list[str] = []
    cur_spk = "narrator"
    cur_len = 0

    for idx, ln in enumerate(lines):
        lid = int(ln.get("id", idx + 1))
        spk = str(ln.get("speaker") or "narrator")
        raw_t = str(ln.get("tts_text") or ln.get("text") or "").replace("*", "").strip()
        if not raw_t:
            continue
        if cur_parts and (
            spk != cur_spk
            or cur_len + 1 + len(raw_t) > max_chars
            or len(cur_parts) >= 2
        ):
            blocks.append({
                "id": f"B{len(blocks) + 1:02d}",
                "speaker": cur_spk,
                "line_ids": cur_ids,
                "tts_text": " ".join(cur_parts),
            })
            cur_ids = []
            cur_parts = []
            cur_len = 0
        cur_spk = spk
        cur_ids.append(lid)
        cur_parts.append(raw_t)
        cur_len += len(raw_t) + (1 if cur_len else 0)

    if cur_parts:
        # Merge tiny trailing orphan into previous block if it still fits <= 240 chars
        tail_txt = " ".join(cur_parts)
        if len(tail_txt) < min_chars and blocks and blocks[-1]["speaker"] == cur_spk and len(blocks[-1]["tts_text"]) + 1 + len(tail_txt) <= 240:
            blocks[-1]["line_ids"].extend(cur_ids)
            blocks[-1]["tts_text"] = f"{blocks[-1]['tts_text']} {tail_txt}".strip()
        else:
            blocks.append({
                "id": f"B{len(blocks) + 1:02d}",
                "speaker": cur_spk,
                "line_ids": cur_ids,
                "tts_text": tail_txt,
            })
    return blocks


def resolve_blocks(sdata: dict, auto_write_script: Path | None = None) -> list[dict]:
    blocks = sdata.get("tts_blocks")
    if isinstance(blocks, list) and blocks:
        return blocks
    built = auto_build_tts_blocks(sdata.get("lines") or [])
    if auto_write_script is not None:
        sdata["tts_blocks"] = built
        if "tts_provider" not in sdata:
            sdata["tts_provider"] = "elevenlabs"
        auto_write_script.write_text(json.dumps(sdata, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return built


def _passed_gates(ep_root: Path) -> set[str]:
    glog = ep_root / "gates" / "log.jsonl"
    if not glog.is_file():
        return set()
    out: set[str] = set()
    for ln in glog.read_text(encoding="utf-8", errors="ignore").splitlines():
        if ln.strip():
            try:
                r = json.loads(ln)
                if r.get("status") == "pass" and r.get("gate"):
                    out.add(str(r["gate"]).upper())
            except Exception:
                pass
    return out


def _require_sample_approval(ep_root: Path) -> dict:
    ap_file = ep_root / "gates" / "G3.sample.json"
    if not ap_file.is_file():
        raise RuntimeError(
            "CREDIT GUARD BLOCKED: 'gates/G3.sample.json' is missing! "
            "You MUST run '--mode sample' first (1 sentence only), let the user listen to 'qa/voice_sample.mp3', "
            "and record their approval via 'python scripts/rv_cli.py voice approve-sample --actor <orch_id> --quote \"...\"' "
            "before synthesizing multiple blocks."
        )
    data = json.loads(ap_file.read_text(encoding="utf-8"))
    if len(str(data.get("user_quote") or "").strip()) < 2:
        raise RuntimeError("CREDIT GUARD BLOCKED: 'gates/G3.sample.json' has no valid user_quote.")
    return data


def call_elevenlabs_block(
    api_key: str,
    voice_id: str,
    block_id: str,
    text: str,
    preset_cfg: dict,
    prev_text: str | None,
    next_text: str | None,
    cache_dir: Path,
    force_retake: bool = False,
) -> tuple[bytes, dict, bool]:
    cache_dir.mkdir(parents=True, exist_ok=True)
    body: dict = {
        "text": text,
        "model_id": preset_cfg["model_id"],
        "voice_settings": preset_cfg["voice_settings"],
    }
    if preset_cfg["supports_context"]:
        if prev_text:
            body["previous_text"] = prev_text[-200:]
        if next_text:
            body["next_text"] = next_text[:200]

    key_hash = hashlib.sha1(
        json.dumps({"voice": voice_id, "block": block_id, "body": body}, sort_keys=True, ensure_ascii=False).encode("utf-8")
    ).hexdigest()[:16]
    cache_file = cache_dir / f"{block_id}_{key_hash}.json"
    if cache_file.is_file() and not force_retake:
        cached = json.loads(cache_file.read_text(encoding="utf-8"))
        return base64.b64decode(cached["audio_base64"]), cached.get("alignment") or {}, True

    url = f"https://api.elevenlabs.io/v1/text-to-speech/{voice_id}/with-timestamps?output_format=mp3_44100_192"
    req = urllib.request.Request(
        url,
        data=json.dumps(body, ensure_ascii=False).encode("utf-8"),
        headers={"xi-api-key": api_key, "Content-Type": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=120) as resp:
        res = json.loads(resp.read().decode("utf-8"))
    al = res.get("alignment") or res.get("normalized_alignment") or {}
    cache_file.write_text(json.dumps({"audio_base64": res["audio_base64"], "alignment": al, "text": text}, ensure_ascii=False), encoding="utf-8")
    return base64.b64decode(res["audio_base64"]), al, False


def run_preview(script_path: Path, preset_name: str, auto_chunk: bool = False) -> int:
    ep_root = script_path.resolve().parent
    sdata = json.loads(script_path.read_text(encoding="utf-8"))
    preset = PRESETS[preset_name]
    blocks = resolve_blocks(sdata, script_path if auto_chunk else None)
    if not blocks:
        raise RuntimeError("No lines/tts_blocks found in script.json.")

    sample_raw = extract_first_sentence(str(blocks[0].get("tts_text") or ""))
    sample_final = clean_spoken_text(sample_raw, preset["strip_tags"])

    rows: list[str] = []
    total_chars = 0
    for b in blocks:
        bid = str(b.get("id") or "B00")
        raw_t = str(b.get("tts_text") or "").strip()
        sent_t = clean_spoken_text(raw_t, preset["strip_tags"])
        tags = TAG_RE.findall(raw_t)
        total_chars += len(sent_t)
        lids = ",".join(str(x) for x in (b.get("line_ids") or []))
        rows.append(
            f"| `{bid}` | `{lids}` | `{len(sent_t)}` | `{count_sentences(raw_t)}` | {', '.join(f'`{t}`' for t in tags) if tags else '*(none)*'} | {sent_t} |"
        )

    md_lines = [
        "# ElevenLabs Pre-Flight Script & Tag Approval Sheet (`0` Credits Spent)",
        "",
        f"- **Preset:** `{preset_name}` (`model_id`: `{preset['model_id']}`, `strip_tags`: `{preset['strip_tags']}`)",
        f"- **Total Segmented Blocks (`tts_blocks`):** `{len(blocks)}` blocks (sweet-spot `75-240` chars each — never 1 monolithic call)",
        f"- **Estimated Full Episode Credits:** `{total_chars}` characters",
        f"- **Step-1 Sample Audition Cost (1 sentence only):** `{len(sample_final)}` characters",
        "",
        "## 1. One-Sentence Sample To Synthesize First (`--mode sample`)",
        f"> `{sample_final}`",
        "",
        "## 2. Per-Block Script & `[tags]` Breakdown (Approve Before Recording)",
        "| Block | Lines | Chars | Sentences | `[tags]` | Exact Text Sent to ElevenLabs |",
        "| :--- | :--- | :---: | :---: | :--- | :--- |",
        *rows,
        "",
    ]
    out_md = ep_root / "qa" / "tts_preview.md"
    out_md.parent.mkdir(parents=True, exist_ok=True)
    out_md.write_text("\n".join(md_lines), encoding="utf-8")
    print(json.dumps({
        "ok": True,
        "mode": "preview",
        "credits_spent": 0,
        "preset": preset_name,
        "model_id": preset["model_id"],
        "block_count": len(blocks),
        "sample_chars": len(sample_final),
        "total_episode_chars": total_chars,
        "preview_file": str(out_md.relative_to(ep_root).as_posix()),
    }, indent=2, ensure_ascii=False))
    return 0


def run_sample(script_path: Path, voice_id: str, preset_name: str, block_id: str | None, force_retake: bool) -> int:
    ep_root = script_path.resolve().parent
    passed = _passed_gates(ep_root)
    if "G2" not in passed:
        raise RuntimeError("CREDIT GUARD BLOCKED: Gate G2 (user approval of script + [tags]) must pass BEFORE running '--mode sample'.")

    api_key = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    if not api_key:
        raise RuntimeError("Missing ELEVENLABS_API_KEY environment variable.")

    sdata = json.loads(script_path.read_text(encoding="utf-8"))
    blocks = resolve_blocks(sdata)
    target = next((b for b in blocks if str(b.get("id")) == block_id), blocks[0]) if block_id else blocks[0]
    bid = str(target.get("id") or "B01")
    preset = PRESETS[preset_name]

    sample_raw = extract_first_sentence(str(target.get("tts_text") or ""))
    sample_text = clean_spoken_text(sample_raw, preset["strip_tags"])

    cache_dir = ep_root / ".cache" / "elevenlabs"
    mp3_bytes, _, from_cache = call_elevenlabs_block(
        api_key, voice_id, f"SAMPLE_{bid}", sample_text, preset, None, None, cache_dir, force_retake=force_retake
    )
    out_mp3 = ep_root / "qa" / "voice_sample.mp3"
    out_mp3.parent.mkdir(parents=True, exist_ok=True)
    out_mp3.write_bytes(mp3_bytes)

    meta = {
        "block_id": bid,
        "voice_id": voice_id,
        "preset": preset_name,
        "model_id": preset["model_id"],
        "sample_text": sample_text,
        "chars_billed": 0 if from_cache else len(sample_text),
        "cached": from_cache,
        "sample_mp3": "qa/voice_sample.mp3",
    }
    (ep_root / "qa" / "voice_sample_meta.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({"ok": True, "mode": "sample", **meta}, indent=2, ensure_ascii=False))
    return 0


def run_blocks(
    script_path: Path,
    voice_id: str,
    preset_name: str,
    only_blocks: list[str] | None,
    force_retake: bool,
) -> int:
    ep_root = script_path.resolve().parent
    passed = _passed_gates(ep_root)
    if "G2" not in passed:
        raise RuntimeError("CREDIT GUARD BLOCKED: Gate G2 must pass before synthesizing ElevenLabs blocks.")
    _require_sample_approval(ep_root)

    api_key = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    if not api_key:
        raise RuntimeError("Missing ELEVENLABS_API_KEY environment variable.")

    sdata = json.loads(script_path.read_text(encoding="utf-8"))
    blocks = resolve_blocks(sdata)
    if len(blocks) < 2:
        raise RuntimeError("CREDIT GUARD BLOCKED: Refusing single-shot monolithic synthesis! Split script into sweet-spot tts_blocks first.")

    preset = PRESETS[preset_name]
    spoken_all = [clean_spoken_text(str(b.get("tts_text") or ""), preset["strip_tags"]) for b in blocks]
    wanted = {x.upper() for x in only_blocks} if only_blocks else {str(b.get("id")).upper() for b in blocks}

    cache_dir = ep_root / ".cache" / "elevenlabs"
    manifest_p = ep_root / "qa" / "voice_blocks_manifest.json"
    existing_map: dict[str, dict] = {}
    if manifest_p.is_file():
        for item in json.loads(manifest_p.read_text(encoding="utf-8")).get("blocks", []):
            existing_map[str(item.get("id")).upper()] = item

    billed_now = 0
    out_records: list[dict] = []
    for idx, b in enumerate(blocks):
        bid = str(b.get("id") or f"B{idx + 1:02d}").upper()
        txt = spoken_all[idx]
        mp3_rel = f".cache/elevenlabs/{bid}.mp3"
        mp3_abs = ep_root / mp3_rel
        if bid in wanted:
            prev_t = spoken_all[idx - 1] if idx > 0 else None
            next_t = spoken_all[idx + 1] if idx + 1 < len(spoken_all) else None
            mp3_bytes, _, from_cache = call_elevenlabs_block(
                api_key, voice_id, bid, txt, preset, prev_t, next_t, cache_dir, force_retake=force_retake
            )
            mp3_abs.write_bytes(mp3_bytes)
            if not from_cache:
                billed_now += len(txt)
            out_records.append({
                "id": bid,
                "chars": len(txt),
                "cached": from_cache,
                "mp3": mp3_rel,
                "text_sha1": hashlib.sha1(txt.encode("utf-8")).hexdigest()[:12],
            })
        elif bid in existing_map and (ep_root / existing_map[bid]["mp3"]).is_file():
            out_records.append(existing_map[bid])

    manifest_p.parent.mkdir(parents=True, exist_ok=True)
    manifest_p.write_text(json.dumps({
        "provider": "elevenlabs",
        "preset": preset_name,
        "model_id": preset["model_id"],
        "voice_id": voice_id,
        "total_blocks": len(blocks),
        "completed_blocks": len(out_records),
        "blocks": out_records,
    }, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    print(json.dumps({
        "ok": True,
        "mode": "block" if only_blocks else "remaining",
        "synthesized_or_verified": len(out_records),
        "total_blocks": len(blocks),
        "chars_billed_this_run": billed_now,
    }, indent=2, ensure_ascii=False))
    return 0


def run_assemble(script_path: Path, post_speed: float, out_wav: Path, out_words: Path) -> int:
    ep_root = script_path.resolve().parent
    _require_sample_approval(ep_root)
    ffmpeg = find_ffmpeg()
    sdata = json.loads(script_path.read_text(encoding="utf-8"))
    lines = sdata.get("lines") or []
    blocks = resolve_blocks(sdata)
    emph_vocab = {m.strip("*").lower() for ln in lines for m in re.findall(r"\*[^*]+\*", str(ln.get("text") or ""))}

    cache_dir = ep_root / ".cache" / "elevenlabs"
    part_mp3s: list[Path] = []
    for idx, b in enumerate(blocks):
        bid = str(b.get("id") or f"B{idx + 1:02d}").upper()
        p = cache_dir / f"{bid}.mp3"
        if not p.is_file():
            raise RuntimeError(f"Missing audio take for block '{bid}' ({p}). Synthesize it first with '--mode block --block {bid}'.")
        part_mp3s.append(p)

    concat_list = cache_dir / "concat.txt"
    concat_list.write_text("\n".join(f"file '{p.resolve().as_posix()}'" for p in part_mp3s) + "\n", encoding="utf-8")
    raw_concat = cache_dir / "raw_concat.wav"
    subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", str(concat_list), "-ar", "48000", "-ac", "1", str(raw_concat)], check=True)

    # Post-FX BEFORE Whisper alignment (VO-03 Master Clock Invariant)
    af = (
        f"silenceremove=stop_periods=-1:stop_duration=0.20:stop_threshold=-38dB:stop_silence=0.11,"
        f"atempo={post_speed:.3f},"
        f"highpass=f=80,"
        f"acompressor=threshold=-16dB:ratio=1.8:attack=15:release=200,"
        f"loudnorm=I=-14:TP=-1.5:LRA=9"
    )
    out_wav_abs = out_wav if out_wav.is_absolute() else ep_root / out_wav
    out_words_abs = out_words if out_words.is_absolute() else ep_root / out_words
    subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-i", str(raw_concat), "-af", af, "-ar", "48000", "-ac", "1", str(out_wav_abs)], check=True)
    time.sleep(0.05)

    from faster_whisper import WhisperModel  # type: ignore

    model = WhisperModel(os.environ.get("WHISPER_MODEL", "base"), device="auto", compute_type="int8")
    segs, _ = model.transcribe(str(out_wav_abs), word_timestamps=True, vad_filter=False)
    words_out = []
    for seg in segs:
        for w in seg.words or []:
            tok = w.word.strip()
            if tok:
                clean_tok = re.sub(r"[^\w]", "", tok.lower())
                words_out.append({"w": tok, "s": round(float(w.start), 3), "e": round(float(w.end), 3), "emph": clean_tok in emph_vocab})

    out_words_abs.write_text(json.dumps({"words": words_out}, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({"ok": True, "mode": "assemble", "credits_spent": 0, "blocks": len(part_mp3s), "words": len(words_out), "wav": str(out_wav_abs)}, indent=2))
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Credit-Safe ElevenLabs Step-by-Step Synthesizer (preview -> sample -> block/remaining -> assemble)")
    ap.add_argument("--mode", required=True, choices=["preview", "sample", "block", "remaining", "assemble"])
    ap.add_argument("--script", type=Path, default=Path("script.json"))
    ap.add_argument("--voice-id", default="")
    ap.add_argument("--preset", choices=sorted(PRESETS.keys()), default="v3_storyteller")
    ap.add_argument("--block", nargs="*", default=None, help="Block ID(s) e.g. B01 B02 for --mode sample or --mode block")
    ap.add_argument("--auto-chunk", action="store_true", help="In --mode preview: populate sweet-spot tts_blocks into script.json if missing")
    ap.add_argument("--force-retake", action="store_true", help="Bypass local SHA-1 cache for the specified sample/block(s)")
    ap.add_argument("--speed", type=float, default=1.16)
    ap.add_argument("--out-wav", type=Path, default=Path("narration.wav"))
    ap.add_argument("--out-words", type=Path, default=Path("words.json"))
    a = ap.parse_args()

    try:
        if a.mode == "preview":
            return run_preview(a.script, a.preset, auto_chunk=a.auto_chunk)
        if a.mode == "sample":
            if not a.voice_id:
                raise RuntimeError("--voice-id is required for --mode sample")
            bid = a.block[0] if a.block else None
            return run_sample(a.script, a.voice_id, a.preset, bid, force_retake=a.force_retake)
        if a.mode in ("block", "remaining"):
            if not a.voice_id:
                raise RuntimeError("--voice-id is required for --mode block/remaining")
            if a.mode == "block" and not a.block:
                raise RuntimeError("--mode block requires at least one --block <ID> (e.g. --block B02)")
            return run_blocks(a.script, a.voice_id, a.preset, a.block if a.mode == "block" else None, force_retake=a.force_retake)
        if a.mode == "assemble":
            return run_assemble(a.script, a.speed, a.out_wav, a.out_words)
    except Exception as exc:
        sys.stderr.write(f"ERROR: {exc}\n")
        return 2
    return 1


if __name__ == "__main__":
    sys.exit(main())
