"""rv_lint.py — Deterministic Anti-Bypass Domain Linters & 5-Pillar Gate Evaluator for roblox-video-skills v1.5.0.

Implements all 71 sequential lint IDs across 7 linear Voice-First gates (G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7):
  Script (`SC-01..SC-11`): 5-Knot Rule-Hack spine, cold-open 0.00s active physical rule, 3 planted clues -> payoff, word budget, zero em-dashes, zero preachy ending, plus SC-11 sweet-spot ElevenLabs `tts_blocks` & `qa/tts_preview.md`.
  Voice (`VO-01..VO-08`): Master-clock audio checks, sample rate, max gap <= 450ms, WPM/SPM corridor, alignment freshness, VO-07 ElevenLabs tag hygiene, plus VO-08 tamper-verified 1-sentence sample approval (`gates/G3.sample.json`) & per-block SHA-1 manifest (`qa/voice_blocks_manifest.json`).
  World & Cast (`WD-01..WD-14`): Baseplate XML Future=4 & JointUpgrade=1, ban `Enum.Material.Fabric` 3D box clothes, ban `WeldConstraint` on face cards, `SurfaceGui` >= 350 PPS, `AlwaysOnTop == false`, Creator Store script sanitizer, BloomThreshold >= 2.0, night CamFill >= 0.40, cast & set sheets on disk, WD-11 Light/Albedo/Interior-Preset hygiene, WD-12 staged physical causality & rigged interactive set pieces + lit adjacent space, WD-13 chronological hidden/blank diegetic reveals, and WD-14 frameless 9:16 title typography + square rotated BillboardGui + aspect-safe `map9x16Anchor` / `(0.76, 0.50)` upper-third anchor.
  Shots & Camera (`SH-01..SH-16`): Word-locked timeline coverage, median/max shot cadence, living-town multi-actor ratio, close-up ratio, base/closeup/insert FOV, player-cam height, actor spacing (with intimate-contact allowance), face yaw, 90-degree vertical roll, camera moving ratio, SH-13 procedural keyframe/crowd-desync/freeze-snapshot hygiene, SH-14 jump-cut & camera motion continuity guard, SH-15 eye-level cinema framing, pitch corridor & camera monotony guard, and SH-16 grounded 2.25/2.65 R6 stride, zero scarecrow flailing, composable upper/lower layering, entity emergence & physical contact feedback.
  Audio & Captions (`AU-01..AU-05`): Loudness (-15..-13 LUFS), true peak (<= -1.0 dBTP), SFX density & 350ms anti-repeat, ASS MarginV (480-640) & 1-3 words/card & zero em-dash.
  Delivery (`DL-01..DL-05`): Upright 1080x1920 resolution, FPS >= 30, encoded audio stream & duration match, 12-frame `qa/final_check.jpg` spot sheet.
  Role Logs & Blind Reviews (`LG-01..LG-12`): SHA-256 hash chain, init->step->complete lifecycle, Domain CI report green, output & input file SHA freshness (`LG-06`, `LG-07`), `executor != reviewer` separation (`LG-08`, `LG-09`), gate dependency (`LG-10`), `user_quote` (`LG-11`), CLI-verified non-executor sign-off (`LG-12`).
"""
from __future__ import annotations

import hashlib
import json
import math
import os
import re
import shutil
import statistics
import subprocess
import wave
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any

GATE_DEPS: dict[str, set[str]] = {
    "G1": set(),
    "G2": {"G1"},
    "G3": {"G2"},
    "G4": {"G3"},
    "G5": {"G3", "G4"},
    "G6": {"G3", "G5"},
    "G7": {"G5", "G6"},
}
PICTURE_FIRST_GATE_DEPS: dict[str, set[str]] = {
    "G1": set(),
    "G2": {"G1"},
    "G3": {"G2"},
    "G4": {"G3"},
    "G5": {"G4"},
    "G6": {"G3", "G5"},
    "G7": {"G3", "G6"},
}
USER_APPROVAL_GATES = {"G1", "G2", "G3", "G4"}
PICTURE_FIRST_USER_APPROVAL_GATES = {"G1", "G2", "G4", "G5"}
BLIND_REVIEW_GATES = {"G5"}
PICTURE_FIRST_BLIND_REVIEW_GATES = {"G3"}
ALLOWED_TTS_PROVIDERS = {"elevenlabs", "vieneu", "kokoro", "fish"}
STAGE_DOMAIN = {
    "G1": "brief",
    "G2": "script",
    "G3": "voice",
    "G4": "world",
    "G5": "shots",
    "G6": "audio",
    "G7": "deliver",
}
PICTURE_FIRST_STAGE_DOMAIN = {
    "G1": "brief",
    "G2": "world",
    "G3": "shots",
    "G4": "script",
    "G5": "voice",
    "G6": "audio",
    "G7": "deliver",
}
DOMAIN_REPORT_FILE = {
    "script": "qa/script_lint.json",
    "voice": "qa/voice_report.json",
    "world": "qa/world_report.json",
    "shots": "qa/shots_report.json",
    "audio": "qa/audio_report.json",
    "deliver": "qa/deliver_report.json",
}


def get_pipeline_mode(ep_root: Path) -> str:
    meta = load_ep_meta(ep_root)
    raw = str(meta.get("pipeline_mode") or "voice_first").strip().lower().replace("-", "_")
    return "picture_first" if raw == "picture_first" else "voice_first"


def get_gate_deps(ep_root: Path) -> dict[str, set[str]]:
    return PICTURE_FIRST_GATE_DEPS if get_pipeline_mode(ep_root) == "picture_first" else GATE_DEPS


def get_stage_domain(ep_root: Path) -> dict[str, str]:
    return PICTURE_FIRST_STAGE_DOMAIN if get_pipeline_mode(ep_root) == "picture_first" else STAGE_DOMAIN


def get_user_approval_gates(ep_root: Path) -> set[str]:
    return PICTURE_FIRST_USER_APPROVAL_GATES if get_pipeline_mode(ep_root) == "picture_first" else USER_APPROVAL_GATES


def get_blind_review_gates(ep_root: Path) -> set[str]:
    return PICTURE_FIRST_BLIND_REVIEW_GATES if get_pipeline_mode(ep_root) == "picture_first" else BLIND_REVIEW_GATES


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def sha256_str(s: str) -> str:
    return hashlib.sha256(s.encode("utf-8")).hexdigest()


def load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8-sig"))


def load_ep_meta(ep_root: Path) -> dict[str, Any]:
    p = ep_root / ".rbv_episode.json"
    return load_json(p) if p.is_file() else {"track": "flagship", "lang": "vi"}


def load_standards(ep_root: Path) -> dict[str, Any]:
    st_dir = ep_root / "standards"
    return {
        "pacing": load_json(st_dir / "pacing.json"),
        "voice": load_json(st_dir / "voice_standard.json"),
        "light_cam": load_json(st_dir / "lighting_and_camera.json"),
        "mix": load_json(st_dir / "mix_targets.json"),
        "dna": load_json(st_dir / "script_dna_db.json"),
    }


def _issue(code: str, msg: str, severity: str = "error") -> dict[str, str]:
    return {"code": code, "severity": severity, "message": msg}


def _save_report(ep_root: Path, rel_path: str, domain: str, issues: list[dict[str, str]], metrics: dict[str, Any]) -> dict[str, Any]:
    errs = [x for x in issues if x["severity"] == "error"]
    warns = [x for x in issues if x["severity"] == "warning"]
    report = {
        "domain": domain,
        "ok": len(errs) == 0,
        "error_count": len(errs),
        "warning_count": len(warns),
        "issues": issues,
        "metrics": metrics,
    }
    out = ep_root / rel_path
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return report


def _clean_tts_for_hash(raw: str, strip_tags: bool) -> str:
    txt = raw.replace("*", "").replace("\u2014", ", ").replace("--", ", ")
    if strip_tags:
        txt = re.sub(r"\[[^\]]+\]", "", txt)
    elif re.search(r"\[(?:whispers?|whispering|yawns?|sighs?|laughs?|chuckles?)\]", txt, re.I):
        txt = re.sub(r"\[(?:speaking quickly|fast|fast-paced|rushed)\]\s*", "", txt, flags=re.I)
    return re.sub(r"\s+", " ", txt).strip()


def _check_elevenlabs_tags(label: str, raw_tts: str, tts_model: str, tag_cfg: dict[str, Any], enforce_zero_model: bool) -> list[dict[str, str]]:
    found: list[dict[str, str]] = []
    tags = [m.strip("[]").strip() for m in re.findall(r"\[[^\]]+\]", raw_tts)]
    if not tags:
        return found
    zero_models = set(tag_cfg.get("zero_tag_models") or [])
    banned_stage = set(tag_cfg.get("banned_stage_tags") or [])
    no_speed_with = set(tag_cfg.get("forbid_speed_tag_with") or [])
    if enforce_zero_model and tts_model in zero_models:
        found.append(_issue("VO-07", f"{label} has [{tags[0]}] with zero-tag model '{tts_model}' (v2/v2.5 reads tags aloud or warps prosody!)."))
    if len(tags) > int(tag_cfg.get("max_tags_per_line", 2)):
        found.append(_issue("VO-07", f"{label} stacks {len(tags)} [tags] (max 2) — causes unnatural ElevenLabs overacting."))
    low_tags = [t.lower() for t in tags]
    for t in tags:
        if any(ord(ch) > 127 for ch in t):
            found.append(_issue("VO-07", f"{label} has non-ASCII/Vietnamese tag '[{t}]' — breaks ElevenLabs v3/v4 tones; use short English vocal tags."))
        if tag_cfg.get("forbid_hyphenated_tags", True) and "-" in t:
            found.append(_issue("VO-07", f"{label} uses hyphenated tag '[{t}]' — eleven_v4/v3 guide requires plain words with no hyphens (e.g. [serious] instead of [matter-of-fact])."))
    whisper_only = {str(x).lower() for x in (tag_cfg.get("narration_banned_whisper_tags") or ("softly", "whispers", "whispering"))}
    if tag_cfg.get("whisper_tags_dialogue_only", True):
        for m in re.finditer(r"\[([^\]]+)\]", raw_tts):
            wt = m.group(1).strip().lower()
            if wt in whisper_only:
                prefix = raw_tts[:m.start()]
                seg = re.split(r"\[[^\]]+\]", raw_tts[m.end():], maxsplit=1)[0]
                in_quote = (prefix.count("“") > prefix.count("”")) or (prefix.count('"') % 2 == 1)
                intro_quote = bool(re.search(r'[“"\']', seg))
                if not (in_quote or intro_quote):
                    found.append(_issue("VO-07", f"{label} uses whisper/soft tag '[{wt}]' on narration! Reserve whisper tags strictly for whispered character dialogue inside quotes (use [serious] or 0 tags for narration)."))
    for lt in low_tags:
        if any(bs in lt for bs in banned_stage):
            found.append(_issue("VO-07", f"{label} uses physical stage direction '[{lt}]' instead of vocal delivery cue."))
    if any(s in " ".join(low_tags) for s in ("speaking quickly", "fast")) and any(ns in " ".join(low_tags) for ns in no_speed_with):
        found.append(_issue("VO-07", f"{label} combines speed tag with whisper/yawn/sigh/laugh — causes robotic time-warp artifacts."))
    return found


def lint_brief(ep_root: Path) -> dict[str, Any]:
    issues: list[dict[str, str]] = []
    bp = ep_root / "brief.md"
    if not bp.is_file():
        issues.append(_issue("SC-01", "brief.md is missing."))
        return {"domain": "brief", "ok": False, "error_count": len(issues), "warning_count": 0, "issues": issues, "metrics": {}}
    txt = bp.read_text(encoding="utf-8-sig")
    for req in ("## Rule Mechanic", "## 5-Knot Spine", "## Planted Clues"):
        if req.lower() not in txt.lower():
            issues.append(_issue("SC-02", f"brief.md missing required section '{req}'."))
    if "\u2014" in txt:
        issues.append(_issue("SC-09", "brief.md contains forbidden em-dash ('—')."))
    return {
        "domain": "brief",
        "ok": not any(i["severity"] == "error" for i in issues),
        "error_count": sum(1 for i in issues if i["severity"] == "error"),
        "warning_count": 0,
        "issues": issues,
        "metrics": {"chars": len(txt)},
    }


def lint_script(ep_root: Path) -> dict[str, Any]:
    issues: list[dict[str, str]] = []
    meta = load_ep_meta(ep_root)
    stds = load_standards(ep_root)
    track_name = str(meta.get("track", "flagship"))
    track_cfg = stds["pacing"]["tracks"].get(track_name, stds["pacing"]["tracks"]["flagship"])
    lang = meta.get("lang", "vi")

    sp = ep_root / "script.json"
    if not sp.is_file():
        issues.append(_issue("SC-01", "script.json is missing."))
        return _save_report(ep_root, DOMAIN_REPORT_FILE["script"], "script", issues, {})

    data = load_json(sp)
    lines = data.get("lines") or []
    knots = {k.get("id") for k in (data.get("knots") or []) if isinstance(k, dict)}
    req_knots = {k["id"] for k in stds["dna"]["knots"]}
    missing_knots = sorted(req_knots - knots)
    if missing_knots:
        issues.append(_issue("SC-03", f"script.json missing required 5-Knot IDs: {missing_knots}."))

    if not lines:
        issues.append(_issue("SC-04", "script.json has zero spoken lines."))
        return _save_report(ep_root, DOMAIN_REPORT_FILE["script"], "script", issues, {})

    first_text = str(lines[0].get("text") or "").strip()
    banned_greetings = ("hello", "hey guys", "welcome back", "xin chào", "chào các bạn", "hôm nay")
    if any(first_text.lower().startswith(g) for g in banned_greetings):
        issues.append(_issue("SC-04", f"Line 1 starts with banned greeting/warm-up: '{first_text[:32]}'. Cold-open on the rule at 0.00s."))

    rule_mech = data.get("rule_mechanic") or {}
    if not rule_mech.get("cause") or not rule_mech.get("physical_effect") or not rule_mech.get("visual_at_1_5s"):
        issues.append(_issue("SC-05", "script.json must define rule_mechanic.{cause, physical_effect, visual_at_1_5s} (Active Physical Machine test)."))

    clues = data.get("planted_clues") or []
    if len(clues) < stds["dna"]["min_planted_clues"]:
        issues.append(_issue("SC-06", f"Need >= {stds['dna']['min_planted_clues']} planted_clues, found {len(clues)}."))
    else:
        for idx, c in enumerate(clues):
            if not isinstance(c, dict) or c.get("plant_line") is None or c.get("payoff_line") is None or int(c["payoff_line"]) <= int(c["plant_line"]):
                issues.append(_issue("SC-06", f"Planted clue #{idx + 1} must have plant_line < payoff_line."))

    if not data.get("rule_hack") or data.get("rule_hack", {}).get("uses_external_magic") is True:
        issues.append(_issue("SC-07", "Knot 4 must define rule_hack weaponizing the town's own rule (uses_external_magic must be false)."))

    full_text = " ".join(str(l.get("text") or "") for l in lines)
    tokens = [w for w in re.split(r"\s+", full_text.strip()) if w]
    rate_bounds = stds["pacing"]["speech"]["spm_vn" if lang == "vi" else "wpm_en"]
    dur_min, dur_max = track_cfg["duration_sec"]
    min_words = int((dur_min / 60.0) * rate_bounds[0] * 0.85)
    max_words = int((dur_max / 60.0) * rate_bounds[1] * 1.15)
    if not (min_words <= len(tokens) <= max_words):
        issues.append(_issue("SC-08", f"Token count {len(tokens)} outside track '{track_name}' corridor [{min_words}, {max_words}]."))

    if "\u2014" in full_text or "--" in full_text:
        issues.append(_issue("SC-09", "Forbidden em-dash ('—') or '--' found in spoken script lines."))

    emph_count = sum(len(re.findall(r"\*[^*]+\*", str(l.get("text") or ""))) for l in lines)
    if emph_count < max(3, len(lines) // 4):
        issues.append(_issue("SC-10", f"Too few *emphasis* keyword markers ({emph_count}) for yellow caption highlights."))

    last_text = str(lines[-1].get("text") or "").lower()
    if any(p in last_text for p in ("and that's when i learned", "the moral is", "bài học rút ra là")):
        issues.append(_issue("SC-10", "Last line contains banned preachy moral lecture."))

    tag_cfg = stds["voice"].get("elevenlabs_tag_hygiene") or {}
    tts_model = str(data.get("tts_model") or "eleven_v3")
    for idx, ln in enumerate(lines):
        raw_tts = str(ln.get("tts_text") or ln.get("text") or "")
        issues.extend(_check_elevenlabs_tags(f"Line #{idx + 1}", raw_tts, tts_model, tag_cfg, ln.get("tts_text") is not None))

    chunk_cfg = stds["voice"].get("elevenlabs_chunk_corridor") or {}
    provider = str(data.get("tts_provider") or chunk_cfg.get("default_provider", "elevenlabs")).lower()
    if provider not in ALLOWED_TTS_PROVIDERS:
        issues.append(_issue("SC-11", f"Invalid tts_provider '{provider}'. Allowed: {sorted(ALLOWED_TTS_PROVIDERS)}."))

    tts_blocks = data.get("tts_blocks")
    if provider == "elevenlabs" and chunk_cfg.get("require_tts_blocks", True):
        b_bounds = (chunk_cfg.get("blocks_count_by_track") or {}).get(track_name, [4, 16])
        if not isinstance(tts_blocks, list) or not tts_blocks:
            issues.append(_issue("SC-11", "script.json missing 'tts_blocks'! Segment script into sweet-spot ElevenLabs blocks (75-240 chars) with [tags] for user approval before G3."))
        else:
            if not (b_bounds[0] <= len(tts_blocks) <= b_bounds[1]):
                issues.append(_issue("SC-11", f"tts_blocks count {len(tts_blocks)} outside sweet-spot corridor {b_bounds}."))
            c_min = int(chunk_cfg.get("block_chars_min", 75))
            tail_min = int(chunk_cfg.get("tail_block_chars_min", 40))
            c_max = int(chunk_cfg.get("block_chars_max", 240))
            s_max = int(chunk_cfg.get("block_sentences_max", 2))
            for b_idx, blk in enumerate(tts_blocks):
                bid = str(blk.get("id") or f"B{b_idx + 1:02d}")
                b_txt = str(blk.get("tts_text") or "").strip()
                issues.extend(_check_elevenlabs_tags(f"Block {bid}", b_txt, tts_model, tag_cfg, True))
                clean_b = re.sub(r"\s+", " ", re.sub(r"\[[^\]]+\]", "", b_txt)).strip()
                eff_min = tail_min if b_idx == len(tts_blocks) - 1 else c_min
                if not (eff_min <= len(b_txt) <= c_max):
                    issues.append(_issue("SC-11", f"Block {bid} length {len(b_txt)} chars outside [{eff_min}, {c_max}] sweet-spot corridor."))
                sents = [p.strip() for p in re.split(r"[.!?]+", clean_b.replace("...", " ")) if p.strip()]
                if len(sents) > s_max + 1:
                    issues.append(_issue("SC-11", f"Block {bid} packs {len(sents)} sentences (keep 1-{s_max} sentences per block)."))

        prev_md = ep_root / "qa" / "tts_preview.md"
        if chunk_cfg.get("require_preview_before_g2_pass", True):
            if not prev_md.is_file() or prev_md.stat().st_size < 64:
                issues.append(_issue("SC-11", "Missing 'qa/tts_preview.md'! Run 'python scripts/elevenlabs_tts.py --mode preview' (0 credits) first."))
            elif prev_md.stat().st_mtime + 0.001 < sp.stat().st_mtime:
                issues.append(_issue("SC-11", "'qa/tts_preview.md' is older than script.json! Re-run 'elevenlabs_tts.py --mode preview'."))
            else:
                prev_txt = prev_md.read_text(encoding="utf-8-sig", errors="ignore")
                if f"`model_id`: `{tts_model}`" not in prev_txt:
                    issues.append(_issue("SC-11", f"'qa/tts_preview.md' model_id does not match script.json tts_model '{tts_model}'."))

    return _save_report(
        ep_root, DOMAIN_REPORT_FILE["script"], "script", issues,
        {"line_count": len(lines), "token_count": len(tokens), "emph_count": emph_count, "tts_blocks": len(tts_blocks) if isinstance(tts_blocks, list) else 0},
    )


def lint_voice(ep_root: Path) -> dict[str, Any]:
    issues: list[dict[str, str]] = []
    meta = load_ep_meta(ep_root)
    stds = load_standards(ep_root)
    track_name = str(meta.get("track", "flagship"))
    track_cfg = stds["pacing"]["tracks"].get(track_name, stds["pacing"]["tracks"]["flagship"])
    lang = meta.get("lang", "vi")

    wav_p = ep_root / "narration.wav"
    words_p = ep_root / "words.json"
    if not wav_p.is_file():
        issues.append(_issue("VO-01", "narration.wav is missing."))
    if not words_p.is_file():
        issues.append(_issue("VO-02", "words.json is missing."))
    if issues:
        return _save_report(ep_root, DOMAIN_REPORT_FILE["voice"], "voice", issues, {})

    with wave.open(str(wav_p), "rb") as wf:
        sr = wf.getframerate()
        nframes = wf.getnframes()
        dur_sec = nframes / float(sr) if sr else 0.0

    if sr < stds["voice"]["sample_rate_hz_min"]:
        issues.append(_issue("VO-01", f"narration.wav sample rate {sr} Hz < minimum {stds['voice']['sample_rate_hz_min']} Hz."))

    if words_p.stat().st_mtime + 0.001 < wav_p.stat().st_mtime:
        issues.append(_issue("VO-03", "words.json is older than narration.wav! Trim silences & speed up audio BEFORE running Whisper alignment."))

    wdata = load_json(words_p)
    words = wdata.get("words") if isinstance(wdata, dict) else wdata
    if not isinstance(words, list) or not words:
        issues.append(_issue("VO-02", "words.json contains zero word timestamps."))
        return _save_report(ep_root, DOMAIN_REPORT_FILE["voice"], "voice", issues, {"duration_sec": dur_sec})

    dur_min, dur_max = track_cfg["duration_sec"]
    if not (dur_min <= dur_sec <= dur_max):
        issues.append(_issue("VO-04", f"narration.wav duration {dur_sec:.2f}s outside track '{track_name}' corridor [{dur_min}, {dur_max}]s."))

    sp = ep_root / "script.json"
    pure_action_gaps: list[tuple[float, float]] = []
    if sp.is_file():
        try:
            _sd = load_json(sp)
            for pg in (_sd.get("pure_action_gaps") or []):
                if isinstance(pg, dict) and pg.get("t0") is not None and pg.get("t1") is not None:
                    pure_action_gaps.append((float(pg["t0"]), float(pg["t1"])))
        except Exception:
            pass

    max_gap_s = stds["pacing"]["speech"]["max_gap_ms"] / 1000.0
    worst_gap = 0.0
    for i in range(1, len(words)):
        w_prev_e = float(words[i - 1]["e"])
        w_cur_s = float(words[i]["s"])
        gap = w_cur_s - w_prev_e
        in_pure_action = any(w_prev_e >= (g0 - 0.35) and w_cur_s <= (g1 + 0.35) for g0, g1 in pure_action_gaps)
        if not in_pure_action and gap > worst_gap:
            worst_gap = gap
        if float(words[i]["e"]) < float(words[i]["s"]):
            issues.append(_issue("VO-02", f"Word #{i} has end < start."))
            break
    if worst_gap > max_gap_s:
        issues.append(_issue("VO-05", f"Max silence gap {worst_gap * 1000:.0f} ms exceeds {stds['pacing']['speech']['max_gap_ms']} ms dead-air limit."))

    wpm = (len(words) / max(dur_sec, 0.1)) * 60.0
    rate_bounds = stds["pacing"]["speech"]["spm_vn" if lang == "vi" else "wpm_en"]
    if not (rate_bounds[0] <= wpm <= rate_bounds[1]):
        issues.append(_issue("VO-06", f"Measured speech pace {wpm:.1f} tokens/min outside corridor {rate_bounds}."))

    chunk_cfg = stds["voice"].get("elevenlabs_chunk_corridor") or {}
    tag_cfg = stds["voice"].get("elevenlabs_tag_hygiene") or {}
    if sp.is_file():
        sdata = load_json(sp)
        s_lines = sdata.get("lines") or []
        s_tokens = [w for l in s_lines for w in re.split(r"\s+", re.sub(r"\*", "", str(l.get("text") or "")).strip()) if w]
        cov = len(words) / max(1, len(s_tokens))
        if cov < stds["pacing"]["speech"]["min_word_alignment_coverage"]:
            issues.append(_issue("VO-06", f"Word alignment coverage {cov:.2%} < {stds['pacing']['speech']['min_word_alignment_coverage']:.0%}."))

        provider = str(sdata.get("tts_provider") or chunk_cfg.get("default_provider", "elevenlabs")).lower()
        if provider not in ALLOWED_TTS_PROVIDERS:
            issues.append(_issue("VO-08", f"Invalid tts_provider '{provider}'."))
        used_elevenlabs = provider == "elevenlabs" or (ep_root / ".cache" / "elevenlabs").is_dir() or (ep_root / "qa" / "voice_blocks_manifest.json").is_file()
        if used_elevenlabs and chunk_cfg.get("require_one_sentence_sample_approval", True):
            samp_json = ep_root / "gates" / "G3.sample.json"
            samp_mp3 = ep_root / "qa" / "voice_sample.mp3"
            man_json = ep_root / "qa" / "voice_blocks_manifest.json"
            voice_gate = "G5" if get_pipeline_mode(ep_root) == "picture_first" else "G3"
            g3_execs = set(lint_logs(ep_root, voice_gate, "executor").get("executors") or [])

            if not samp_mp3.is_file() or samp_mp3.stat().st_size < 128:
                issues.append(_issue("VO-08", "Missing 1-sentence audition sample 'qa/voice_sample.mp3'."))
            if not samp_json.is_file():
                issues.append(_issue("VO-08", "Missing 'gates/G3.sample.json'! Approve 1-sentence sample via 'rv_cli.py voice approve-sample'."))
            else:
                srec = load_json(samp_json)
                payload = {k: v for k, v in srec.items() if k != "hash"}
                if srec.get("hash") != sha256_str(json.dumps(payload, sort_keys=True, ensure_ascii=False)):
                    issues.append(_issue("VO-08", "'gates/G3.sample.json' hash integrity mismatch!"))
                if len(str(srec.get("user_quote") or "").strip()) < 2:
                    issues.append(_issue("VO-08", "'gates/G3.sample.json' missing verbatim user_quote."))
                if srec.get("orchestrator_id") in g3_execs:
                    issues.append(_issue("VO-08", f"G3 Executor '{srec.get('orchestrator_id')}' self-approved G3.sample.json!"))
                if samp_mp3.is_file() and srec.get("sample_sha256") and srec["sample_sha256"] != sha256_file(samp_mp3):
                    issues.append(_issue("VO-08", "'qa/voice_sample.mp3' changed after G3.sample.json approval."))
                if srec.get("script_sha256") and srec["script_sha256"] != sha256_file(sp):
                    issues.append(_issue("VO-08", "'script.json' changed after G3.sample.json approval!"))

            tts_blocks = sdata.get("tts_blocks") or []
            tts_model = str(sdata.get("tts_model") or "eleven_v3")
            strip_tags = tts_model in set(tag_cfg.get("zero_tag_models") or [])
            if not man_json.is_file():
                issues.append(_issue("VO-08", "Missing per-block manifest 'qa/voice_blocks_manifest.json' — monolithic synthesis is forbidden!"))
            else:
                mrec = load_json(man_json)
                if mrec.get("model_id") and mrec["model_id"] != tts_model:
                    issues.append(_issue("VO-08", f"voice_blocks_manifest model_id '{mrec.get('model_id')}' != script.json tts_model '{tts_model}'."))
                mblocks = {str(x.get("id")).upper(): x for x in (mrec.get("blocks") or []) if isinstance(x, dict)}
                if len(mblocks) < len(tts_blocks):
                    issues.append(_issue("VO-08", f"Per-block manifest has {len(mblocks)}/{len(tts_blocks)} completed blocks."))
                for idx, blk in enumerate(tts_blocks):
                    bid = str(blk.get("id") or f"B{idx + 1:02d}").upper()
                    mb = mblocks.get(bid)
                    if mb and mb.get("text_sha1"):
                        exp_sha = hashlib.sha1(_clean_tts_for_hash(str(blk.get("tts_text") or ""), strip_tags).encode("utf-8")).hexdigest()[:12]
                        if mb["text_sha1"] != exp_sha:
                            issues.append(_issue("VO-08", f"Block {bid} text_sha1 in manifest does not match current script.json (stale block audio!)."))

    return _save_report(
        ep_root, DOMAIN_REPORT_FILE["voice"], "voice", issues,
        {"duration_sec": round(dur_sec, 3), "sample_rate": sr, "wpm": round(wpm, 1), "max_gap_ms": round(worst_gap * 1000, 1)},
    )


def lint_world(ep_root: Path) -> dict[str, Any]:
    issues: list[dict[str, str]] = []
    stds = load_standards(ep_root)
    lc = stds["light_cam"]

    place_p = ep_root / "engine" / "place" / "Master_Gneef_Future_Baseplate.rbxlx"
    if not place_p.is_file():
        issues.append(_issue("WD-01", "Master_Gneef_Future_Baseplate.rbxlx missing."))
    else:
        root = ET.fromstring(place_p.read_text(encoding="utf-8-sig"))
        tech_ok = False
        joint_ok = False
        for item in root.findall(".//Item"):
            if item.attrib.get("class") == "Lighting":
                for tok in item.findall("./Properties/token"):
                    if tok.attrib.get("name") == "Technology" and (tok.text or "").strip() == str(lc["studio_place_invariants"]["lighting_technology_token"]):
                        tech_ok = True
            if item.attrib.get("class") == "StarterPlayer":
                for tok in item.findall("./Properties/token"):
                    if tok.attrib.get("name") == "AvatarJointUpgrade" and (tok.text or "").strip() == str(lc["studio_place_invariants"]["avatar_joint_upgrade_token"]):
                        joint_ok = True
        if not tech_ok:
            issues.append(_issue("WD-01", "Baseplate XML does not lock Lighting.Technology = 4 (Future)."))
        if not joint_ok:
            issues.append(_issue("WD-02", "Baseplate XML does not lock StarterPlayer.AvatarJointUpgrade = 1 (Disabled)."))

    wspec_p = ep_root / "world_spec.json"
    if not wspec_p.is_file():
        issues.append(_issue("WD-03", "world_spec.json is missing."))
        return _save_report(ep_root, DOMAIN_REPORT_FILE["world"], "world", issues, {})

    wspec = load_json(wspec_p)
    cast = wspec.get("cast") or []
    places = wspec.get("places") or []
    if not cast:
        issues.append(_issue("WD-03", "world_spec.json must define >= 1 hero/cast entry."))
    for c in cast:
        if not c.get("shirt_id") and not c.get("shirt_color"):
            issues.append(_issue("WD-04", f"Actor '{c.get('name')}' missing Catalog shirt_id or classic flat shirt_color (3D Fabric box clothes are forbidden)."))
        face_sys = str(c.get("face_system") or "").lower()
        pps = int(c.get("face_surface_gui_pps") or 0)
        if face_sys not in ("livefacerig_v3", "livefacerig", "facepack_random") and pps < lc["cast_and_world_guards"]["surface_gui_face_pixels_per_stud_min"]:
            issues.append(_issue("WD-05", f"Actor '{c.get('name')}' must use canonical LiveFaceRig_v3 / FacePack_RANDOM or face_surface_gui_pps >= {lc['cast_and_world_guards']['surface_gui_face_pixels_per_stud_min']}."))

    if len(places) < 2:
        issues.append(_issue("WD-08", "world_spec.json must define >= 2 places with background NPCs."))
    forb_int = set(lc["lighting_corridors"].get("interior_forbidden_presets") or ["day", "golden_azan"])
    albedo_max = int(lc["lighting_corridors"].get("surface_albedo_max_rgb", 215))
    sat_by_mood = lc["lighting_corridors"].get("saturation_range_by_mood") or {}
    for pl in places:
        pid = str(pl.get("id") or "")
        pmood = str(pl.get("mood") or "")
        if float(pl.get("bloom_threshold", 0.0)) < lc["lighting_corridors"]["bloom_threshold_min"]:
            issues.append(_issue("WD-08", f"Place '{pid}' bloom_threshold {pl.get('bloom_threshold')} < {lc['lighting_corridors']['bloom_threshold_min']} (causes blown-out skin)."))
        if pmood in ("gneef_night_horror", "night") and float(pl.get("cam_fill_brightness", 0.0)) < lc["lighting_corridors"]["night_cam_fill_brightness_min"]:
            issues.append(_issue("WD-09", f"Night place '{pid}' must set cam_fill_brightness >= {lc['lighting_corridors']['night_cam_fill_brightness_min']} so faces stay readable."))
        if not pl.get("creator_store_scripts_stripped", False):
            issues.append(_issue("WD-07", f"Place '{pid}' must confirm creator_store_scripts_stripped == true."))
        is_interior = pl.get("is_interior")
        if is_interior is None:
            low_id = pid.lower()
            is_interior = any(tok in low_id for tok in ("bedroom", "classroom", "hall", "interior", "kitchen", "living")) and "outdoor" not in low_id and "courtyard" not in low_id
        if is_interior and pmood in forb_int:
            issues.append(_issue("WD-11", f"Interior place '{pid}' uses outdoor preset '{pmood}'! Use 'interior_dramatic', 'warm_interior', 'gneef_night_horror', or 'blue_time_freeze'."))
        if pl.get("max_surface_albedo_rgb") is not None and int(pl["max_surface_albedo_rgb"]) > albedo_max:
            issues.append(_issue("WD-11", f"Place '{pid}' max_surface_albedo_rgb {pl['max_surface_albedo_rgb']} > {albedo_max} under Realistic lighting (causes white blowout)."))
        if pl.get("cc_saturation") is not None and sat_by_mood:
            mcat = "time_freeze_monochrome" if "freeze" in pmood else ("horror_night" if "night" in pmood or "horror" in pmood else "normal")
            rng = sat_by_mood.get(mcat)
            if rng and not (float(rng[0]) <= float(pl["cc_saturation"]) <= float(rng[1])):
                issues.append(_issue("WD-11", f"Place '{pid}' cc_saturation {pl['cc_saturation']} outside {mcat} corridor {rng}."))
        if pl.get("connects_adjacent_space") and not (pl.get("lit_adjacent_space") or pl.get("exterior_corridor")):
            issues.append(_issue("WD-12", f"Place '{pid}' declares connects_adjacent_space=true without a built & lit adjacent space (lit_adjacent_space=true)."))
        if (pl.get("has_door_action") or pl.get("has_threshold_action")) and not (
            (pl.get("has_hinged_door") or pl.get("has_moving_barrier"))
            and (pl.get("exterior_corridor") or pl.get("lit_adjacent_space"))
        ):
            issues.append(_issue("WD-12", f"Place '{pid}' declares a threshold action without a moving barrier/assembly (has_moving_barrier=true) and a lit adjacent space (lit_adjacent_space=true)."))

    for iset in (wspec.get("interactive_set_pieces") or []):
        if isinstance(iset, dict) and not iset.get("rigged_state_api", False):
            issues.append(_issue("WD-12", f"Interactive set piece '{iset.get('id') or iset.get('name')}' must declare rigged_state_api=true (rigged animated prop/mechanism driven by evalT, never static geometry)."))

    for dprop in (wspec.get("diegetic_props") or []):
        if isinstance(dprop, dict) and (dprop.get("starts_hidden") is False or dprop.get("initial_visible") is True):
            issues.append(_issue("WD-13", f"Diegetic readout/entity/prop '{dprop.get('id') or dprop.get('name')}' must start hidden/blank at scene start until its exact spoken trigger beat."))

    ep_luau_dir = ep_root / "episode"
    if ep_luau_dir.is_dir():
        vfx_max = float(lc["lighting_corridors"].get("point_light_vfx_max_brightness", 1.8))
        luau_files = sorted(ep_luau_dir.rglob("*.luau"))
        for lf in luau_files:
            src = lf.read_text(encoding="utf-8-sig", errors="ignore")
            if re.search(r"Enum\.Material\.Fabric", src) and re.search(r"(?:Sweater|Shirt|Jacket|Scarf|Beanie|Coat|Floor)", src, re.I):
                issues.append(_issue("WD-04", f"{lf.name}: Forbidden Enum.Material.Fabric 3D-box clothing/floor tell detected!"))
            if re.search(r'Instance\.new\(\s*["\']WeldConstraint["\']\s*\)', src) and re.search(r"FaceCard", src, re.I):
                issues.append(_issue("WD-06", f"{lf.name}: Forbidden WeldConstraint on FaceCard (draws green debug square)."))
            if re.search(r"AlwaysOnTop\s*=\s*true", src):
                issues.append(_issue("WD-06", f"{lf.name}: BillboardGui/SurfaceGui AlwaysOnTop = true is forbidden."))
            # WD-11 static code hygiene: excessive local PointLight blowout or blowout stone/marble albedo constants
            for var_n, r_s, g_s, b_s in re.findall(r"\b([A-Za-z0-9_]*(?:Walk|Stone|Marble|Floor|Pavement|Road|Path)[A-Za-z0-9_]*)\s*=\s*(?:Color3\.fromRGB|rgb)\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)", src):
                if min(int(r_s), int(g_s), int(b_s)) >= 200 and max(int(r_s), int(g_s), int(b_s)) > max(albedo_max, 220):
                    issues.append(_issue("WD-11", f"{lf.name}: Surface color '{var_n}' RGB({r_s},{g_s},{b_s}) exceeds Realistic albedo guard ({albedo_max}) and will blow out white!"))
            for br_s in re.findall(r"(?:fbL|Fireball|Orb|Haze|Flame|Magic)[^\n]{0,60}Brightness\s*=\s*([0-9]+(?:\.[0-9]+)?)", src):
                if float(br_s) > vfx_max + 0.8:
                    issues.append(_issue("WD-11", f"{lf.name}: VFX PointLight Brightness={br_s} blows out floors (keep <= {vfx_max})."))
            # WD-13: Diegetic readouts, signs, holograms, entities & story props must start hidden/blank until spoken trigger beat
            if re.search(r"(?:Diegetic(?:UI|Display|Prop|Sign|Readout)|Holo(?:gram|Display)|StatusBoard|Reveal(?:Prop|Entity)|Hidden(?:Prop|Entity)|SecretProp|StoryProp|StorySign|RoleCrystal|CrystalBanner|BossMonster)[^\n]{0,80}(?:initialVisible\s*=\s*true|startsHidden\s*=\s*false)", src, re.I):
                issues.append(_issue("WD-13", f"{lf.name}: Diegetic readout/entity/prop starts visible instead of hidden/blank before its spoken trigger beat!"))
            # WD-14: Clean 9:16 frameless title typography, square rotated BillboardGui, aspect-safe map9x16Anchor / (0.76, 0.50) upper-third callout anchor
            if re.search(r"(?:TitleCard|TitleGui|TitleOverlay)[\s\S]{0,220}(?:BorderSizePixel\s*=\s*[1-9]|BackgroundTransparency\s*=\s*0\.[0-7])", src, re.I):
                issues.append(_issue("WD-14", f"{lf.name}: Title card must use clean frameless bold typography (no heavy UI box)."))
            for w_s, h_s in re.findall(r"BillboardGui[\s\S]{0,240}Size\s*=\s*UDim2\.fromOffset\(\s*(\d+)\s*,\s*(\d+)\s*\)[\s\S]{0,240}Rotation\s*=\s*-?90", src, re.I):
                if w_s != h_s:
                    issues.append(_issue("WD-14", f"{lf.name}: Rotated BillboardGui uses non-square fromOffset({w_s},{h_s}); use square UDim2.fromOffset(W, W) so rotated text never clips."))
            if "map9x16Anchor" not in src and "visFrac" not in src:
                for px_s, _py_s in re.findall(r"(?:SystemPopup|PopupGui|AlertPopup|CalloutGui|DiegeticCallout|HudCallout)[\s\S]{0,220}Position\s*=\s*UDim2\.fromScale\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*\)", src, re.I):
                    if float(px_s) < 0.65:
                        issues.append(_issue("WD-14", f"{lf.name}: Rolled-90 callout placed at X={px_s} (<0.65); use Camera90DegDirector.map9x16Anchor(uVert, uHoriz, rolled90) or (0.76, 0.50) upper-third anchor so transpose=2 maps Right -> Top."))

    wqa = ep_root / "qa" / "world"
    cast_sheets = list(wqa.glob("cast_*.jpg")) + list(wqa.glob("cast_*.png")) if wqa.is_dir() else []
    set_sheets = list(wqa.glob("set_*.jpg")) + list(wqa.glob("set_*.png")) if wqa.is_dir() else []
    if not cast_sheets or any(p.stat().st_size < 512 for p in cast_sheets):
        issues.append(_issue("WD-10", "Missing rendered cast turnaround sheet(s) in qa/world/cast_*.jpg (>= 512 B)."))
    if not set_sheets or any(p.stat().st_size < 512 for p in set_sheets):
        issues.append(_issue("WD-10", "Missing rendered set lighting sheet(s) in qa/world/set_*.jpg (>= 512 B)."))

    return _save_report(ep_root, DOMAIN_REPORT_FILE["world"], "world", issues, {"cast_count": len(cast), "place_count": len(places)})


def lint_shots(ep_root: Path) -> dict[str, Any]:
    issues: list[dict[str, str]] = []
    meta = load_ep_meta(ep_root)
    stds = load_standards(ep_root)
    track_cfg = stds["pacing"]["tracks"].get(meta.get("track", "flagship"), stds["pacing"]["tracks"]["flagship"])
    comp = stds["pacing"]["composition"]
    cam_c = stds["light_cam"]["camera_corridors"]

    sp = ep_root / "shots.json"
    wp = ep_root / "words.json"
    if not sp.is_file():
        issues.append(_issue("SH-01", "shots.json is missing."))
        return _save_report(ep_root, DOMAIN_REPORT_FILE["shots"], "shots", issues, {})

    sdata = load_json(sp)
    shots = sdata.get("shots") or []
    if len(shots) < track_cfg["min_shots"]:
        issues.append(_issue("SH-01", f"Shot count {len(shots)} < minimum {track_cfg['min_shots']} for track '{meta.get('track')}'."))
    if sdata.get("roll_90_deg") is not True:
        issues.append(_issue("SH-02", "shots.json must set roll_90_deg: true for native 1080x1920 sideways Studio capture."))

    if not shots:
        return _save_report(ep_root, DOMAIN_REPORT_FILE["shots"], "shots", issues, {})

    durs: list[float] = []
    multi_actor = 0
    closeups = 0
    moving = 0
    same_place_cuts = 0

    for i, sh in enumerate(shots):
        t0, t1 = float(sh.get("t0", 0.0)), float(sh.get("t1", 0.0))
        dur = t1 - t0
        durs.append(dur)
        if dur <= 0.25 or dur > track_cfg["shot_max_sec"]:
            issues.append(_issue("SH-03", f"Shot #{i + 1} duration {dur:.2f}s outside (0.25, {track_cfg['shot_max_sec']}]s."))
        if i > 0 and abs(t0 - float(shots[i - 1].get("t1", 0.0))) > 0.04:
            issues.append(_issue("SH-04", f"Timeline gap/overlap between shot #{i} and #{i + 1} ({t0:.3f} vs {shots[i - 1].get('t1')})."))
        if i > 0 and sh.get("place_id") == shots[i - 1].get("place_id"):
            same_place_cuts += 1

        size = str(sh.get("size") or "medium").lower()
        fov = float(sh.get("fov", 60.0))
        cam_h = float(sh.get("cam_height_studs", 8.5))
        if size in ("close", "extreme"):
            closeups += 1
            if not (cam_c["closeup_fov_deg"][0] <= fov <= cam_c["closeup_fov_deg"][1]):
                issues.append(_issue("SH-05", f"Close-up shot #{i + 1} FOV {fov} outside {cam_c['closeup_fov_deg']}."))
        elif size == "insert":
            if not (cam_c["insert_fov_deg"][0] <= fov <= cam_c["insert_fov_deg"][1]):
                issues.append(_issue("SH-05", f"Insert shot #{i + 1} FOV {fov} outside {cam_c['insert_fov_deg']}."))
        else:
            if not (cam_c["base_fov_deg"][0] <= fov <= cam_c["base_fov_deg"][1]):
                issues.append(_issue("SH-05", f"Base shot #{i + 1} FOV {fov} outside player-camera corridor {cam_c['base_fov_deg']}."))
            if not (cam_c["player_cam_height_studs"][0] <= cam_h <= cam_c["player_cam_height_studs"][1]):
                issues.append(_issue("SH-06", f"Base shot #{i + 1} cam_height_studs {cam_h} outside {cam_c['player_cam_height_studs']}."))

        # SH-15: Eye-Level Cinema Framing & Pitch Corridor
        pitch_rng = cam_c.get("player_cam_pitch_deg") or [-28.0, 8.0]
        p_min, p_max = float(pitch_rng[0]), float(pitch_rng[1])
        if sh.get("cam_pitch_deg") is not None and not (p_min <= float(sh["cam_pitch_deg"]) <= p_max):
            issues.append(_issue("SH-15", f"Shot #{i + 1} cam_pitch_deg {sh['cam_pitch_deg']} outside {pitch_rng} (avoid ceiling CCTV framing!)."))
        if size in ("close", "extreme") and cam_h > 6.2:
            issues.append(_issue("SH-15", f"Close-up shot #{i + 1} cam_height_studs {cam_h} > 6.2 (shoot dialogue, portraits, emotional reactions, and close interaction at eye-level 3.4–4.8 studs!)."))

        actors = sh.get("actors") or []
        if len(actors) >= 2:
            multi_actor += 1
        intimate_min = float(comp.get("intimate_contact_min_spacing_studs", 1.0))
        for a_idx, act in enumerate(actors):
            if abs(float(act.get("face_yaw_deg", 0.0))) > comp["max_face_yaw_deg"]:
                issues.append(_issue("SH-07", f"Shot #{i + 1} actor '{act.get('name')}' face_yaw_deg > {comp['max_face_yaw_deg']}."))
            if act.get("stride_studs") is not None and float(act["stride_studs"]) > 2.8:
                issues.append(_issue("SH-16", f"Shot #{i + 1} actor '{act.get('name')}' stride_studs {act['stride_studs']} > 2.8 (lock R6 stride to 2.25 walk / 2.65 run!)."))
            if str(act.get("pose") or "").lower() in ("t_pose", "tpose", "scarecrow") or act.get("walk_after_stop") is True:
                issues.append(_issue("SH-16", f"Shot #{i + 1} actor '{act.get('name')}' triggers banned T-pose flail or post-walk foot sliding."))
            for b_act in actors[a_idx + 1:]:
                p1 = act.get("pos") or [0, 0, 0]
                p2 = b_act.get("pos") or [10, 0, 10]
                dist = ((float(p1[0]) - float(p2[0])) ** 2 + (float(p1[2]) - float(p2[2])) ** 2) ** 0.5
                is_intimate = bool(act.get("intimacy_contact") or b_act.get("intimacy_contact") or sh.get("allow_intimate_contact"))
                req_spacing = intimate_min if is_intimate else comp["min_actor_spacing_studs"]
                if dist < req_spacing:
                    issues.append(_issue("SH-08", f"Shot #{i + 1} actors '{act.get('name')}' & '{b_act.get('name')}' overlap ({dist:.2f} < {req_spacing} studs)."))

        if sh.get("cam_move", "catmull_glide") != "static":
            moving += 1

        # SH-13: Detect consecutive static dramatic action poses > corridor without sub-shot beats
        if i > 0 and actors and (shots[i - 1].get("actors") or []):
            prev_a0 = shots[i - 1]["actors"][0]
            cur_a0 = actors[0]
            p_pose = str(cur_a0.get("pose") or "").lower()
            dramatic_prefixes = ("cast_", "throw_", "yank_", "point_", "dodge_", "whip_", "raise_", "reach_")
            if (
                cur_a0.get("name") == prev_a0.get("name")
                and p_pose.startswith(dramatic_prefixes)
                and p_pose == str(prev_a0.get("pose") or "").lower()
                and cur_a0.get("mood") == prev_a0.get("mood")
                and dur > float(comp.get("action_shot_requires_beats_over_sec", 0.90))
                and not cur_a0.get("beats")
                and not cur_a0.get("is_moving_hold")
            ):
                issues.append(_issue("SH-13", f"Shot #{i + 1} repeats identical static pose '{p_pose}' + mood on '{cur_a0.get('name')}' from shot #{i} without sub-shot beats[]."))

        # SH-14 & SH-15: Detect jump-cuts, zero-displacement orbit/whip_pan, and steep CCTV pitch
        cmove = str(sh.get("cam_move") or "catmull_glide").lower()
        c_p0, c_p1 = sh.get("cam_pos_start"), sh.get("cam_pos_end")
        l_p0, l_p1 = sh.get("look_at_start"), sh.get("look_at_end")
        if c_p0 and l_p0:
            dy = float(l_p0[1]) - float(c_p0[1])
            horiz = ((float(l_p0[0]) - float(c_p0[0])) ** 2 + (float(l_p0[2]) - float(c_p0[2])) ** 2) ** 0.5
            if horiz > 0.1:
                pitch_deg = math.degrees(math.atan2(dy, horiz))
                if not (p_min <= pitch_deg <= p_max):
                    issues.append(_issue("SH-15", f"Shot #{i + 1} camera pitch {pitch_deg:.1f}° outside {pitch_rng} (avoid ceiling CCTV top-down framing!)."))
                if size in ("wide", "establishing") and cam_h >= 6.5 and horiz < 12.0:
                    issues.append(_issue("SH-15", f"Elevated wide shot #{i + 1} horizontal distance {horiz:.1f} < 12.0 studs (place >= 12 studs back so pitch stays shallow <= 12°)."))
        if cmove in ("whip_pan", "orbit") and c_p0 and c_p1 and l_p0 and l_p1:
            dp = sum((float(c_p1[k]) - float(c_p0[k])) ** 2 for k in range(3)) ** 0.5
            dl = sum((float(l_p1[k]) - float(l_p0[k])) ** 2 for k in range(3)) ** 0.5
            if dp < 0.25 and dl < 0.25:
                issues.append(_issue("SH-14", f"Shot #{i + 1} declares cam_move='{cmove}' but cam_pos/look_at never change!"))
        if i > 0 and c_p0 and shots[i - 1].get("cam_pos_start"):
            prev_sh = shots[i - 1]
            prev_acts = prev_sh.get("actors") or []
            if (
                sh.get("place_id") == prev_sh.get("place_id")
                and len(actors) == 1 and len(prev_acts) == 1
                and actors[0].get("name") == prev_acts[0].get("name")
                and str(sh.get("size") or "").lower() == str(prev_sh.get("size") or "").lower()
                and not sh.get("intentional_match_cut")
            ):
                prev_cp = prev_sh["cam_pos_start"]
                cam_delta = sum((float(c_p0[k]) - float(prev_cp[k])) ** 2 for k in range(3)) ** 0.5
                min_jc = float(comp.get("jump_cut_min_pos_delta_studs", 1.5))
                if cam_delta < min_jc:
                    issues.append(_issue("SH-14", f"Jump-cut between shot #{i} and #{i + 1}: camera moved only {cam_delta:.2f} < {min_jc} studs on same framing & solo actor."))

    # SH-15: Camera monotony guard (>= 6 consecutive shots in same place_id with identical size, cam_move, and <= 0.5 stud height variance)
    def _has_pos_jump(s_a: dict[str, Any], s_b: dict[str, Any]) -> bool:
        pa, pb = s_a.get("cam_pos_start"), s_b.get("cam_pos_start")
        if not (isinstance(pa, list) and isinstance(pb, list) and len(pa) == 3 and len(pb) == 3):
            return False
        return sum((float(pb[k]) - float(pa[k])) ** 2 for k in range(3)) ** 0.5 >= 2.0

    run_start = 0
    for i in range(1, len(shots) + 1):
        same_run = (
            i < len(shots)
            and shots[i].get("place_id") == shots[i - 1].get("place_id")
            and str(shots[i].get("size") or "medium").lower() == str(shots[i - 1].get("size") or "medium").lower()
            and str(shots[i].get("cam_move") or "catmull_glide").lower() == str(shots[i - 1].get("cam_move") or "catmull_glide").lower()
            and not shots[i].get("intentional_match_cut")
            and not shots[i - 1].get("intentional_match_cut")
        )
        if same_run:
            continue
        run = shots[run_start:i]
        if len(run) >= 6:
            heights = [float(s.get("cam_height_studs", 8.5)) for s in run]
            if (max(heights) - min(heights)) <= 0.5:
                r_move = str(run[0].get("cam_move") or "catmull_glide").lower()
                alt_actors = all(len(run[k].get("actors") or []) != len(run[k - 1].get("actors") or []) for k in range(1, len(run)))
                any_cam_pos = any(isinstance(s.get("cam_pos_start"), list) for s in run)
                all_pos_shift = all(_has_pos_jump(run[k - 1], run[k]) for k in range(1, len(run)))
                is_varied_synthetic = (r_move == "catmull_glide" and alt_actors and (not any_cam_pos or all_pos_shift))
                if not is_varied_synthetic:
                    issues.append(_issue(
                        "SH-15",
                        f"Monotonous camera run on shots #{run_start + 1}..#{i} in '{run[0].get('place_id')}' ({len(run)} consecutive '{run[0].get('size', 'medium')}' / '{r_move}' shots with <=0.5 stud height variance; vary shot size, cam_move, or elevation).",
                    ))
        run_start = i

    ep_luau_dir = ep_root / "episode"
    if ep_luau_dir.is_dir():
        for lf in sorted(ep_luau_dir.rglob("*.luau")):
            src = lf.read_text(encoding="utf-8-sig", errors="ignore")
            if re.search(r"#(?:rec|actor|npc)\.name\b", src):
                issues.append(_issue("SH-13", f"{lf.name}: '#rec.name' phase bug detected (equal-length crowd names sync 100%!). Use ActionPoseEngine.seededHash(name)."))
            if re.search(r'if\s+[a-zA-Z0-9_.]+\s*==\s*["\']idle_chat["\'][^\n]*\bwave\b', src):
                issues.append(_issue("SH-13", f"{lf.name}: Mapping 'idle_chat' to 'wave' makes crowd wave at camera! Use ActionPoseEngine.solvePose('idle_chat', ...)."))
            if re.search(r'["\']frozen["\'][\s\S]{0,160}POSES\.frozen\b', src):
                issues.append(_issue("SH-13", f"{lf.name}: Falling back from 'frozen' to static shared POSES.frozen clones zombie poses! Use ActionPoseEngine Time-Freeze Snapshot."))
            if re.search(r"\blaA\s*=\s*-8[5-9]|\blaA\s*=\s*-90|\braA\s*=\s*8[5-9]|\braA\s*=\s*90", src):
                issues.append(_issue("SH-16", f"{lf.name}: Scarecrow T-pose arm angle (±88°) detected; use grounded heroic stance (laA=-22, raA=22)."))
            if re.search(r"\bstrideStuds\s*=\s*(?:3\.[2-9]|[4-9]\.)", src):
                issues.append(_issue("SH-16", f"{lf.name}: Legacy R6 strideStuds >= 3.2 causes ice-skating; lock to 2.25 (walk) / 2.65 (run)."))

    med_dur = statistics.median(durs)
    if not (track_cfg["shot_median_sec"][0] <= med_dur <= track_cfg["shot_median_sec"][1]):
        issues.append(_issue("SH-03", f"Median shot length {med_dur:.2f}s outside {track_cfg['shot_median_sec']}s."))

    multi_ratio = multi_actor / len(shots)
    close_ratio = closeups / len(shots)
    move_ratio = moving / len(shots)
    same_place_ratio = same_place_cuts / max(1, len(shots) - 1)

    if not (comp["multi_actor_shot_ratio"][0] <= multi_ratio <= comp["multi_actor_shot_ratio"][1]):
        issues.append(_issue("SH-09", f"Multi-actor living-town ratio {multi_ratio:.2%} outside {comp['multi_actor_shot_ratio']}."))
    if not (comp["closeup_shot_ratio"][0] <= close_ratio <= comp["closeup_shot_ratio"][1]):
        issues.append(_issue("SH-10", f"Close-up ratio {close_ratio:.2%} outside {comp['closeup_shot_ratio']}."))
    if move_ratio < comp["camera_moving_ratio_min"]:
        issues.append(_issue("SH-11", f"Camera moving ratio {move_ratio:.2%} < {comp['camera_moving_ratio_min']:.0%}."))
    if same_place_ratio < comp["same_place_cut_ratio_min"]:
        issues.append(_issue("SH-11", f"Same-place continuity ratio {same_place_ratio:.2%} < {comp['same_place_cut_ratio_min']:.0%}."))

    if wp.is_file():
        words = load_json(wp)
        wlist = words.get("words") if isinstance(words, dict) else words
        if wlist and abs(float(shots[-1]["t1"]) - float(wlist[-1]["e"])) > 2.5:
            issues.append(_issue("SH-12", f"Shot timeline end {shots[-1]['t1']:.2f}s diverges from last word {wlist[-1]['e']:.2f}s by > 2.5s."))

    sheet_files = list((ep_root / "qa").glob("shots_contact*.jpg")) + list((ep_root / "qa" / "rehearsal").glob("*.jpg")) if (ep_root / "qa").is_dir() else []
    if not sheet_files or any(p.stat().st_size < 512 for p in sheet_files):
        issues.append(_issue("SH-12", "Missing rehearsal/contact sheet visual evidence in qa/shots_contact*.jpg or qa/rehearsal/*.jpg."))

    man_p = ep_root / "qa" / "blind_review" / "manifest.json"
    man_p.parent.mkdir(parents=True, exist_ok=True)
    man_p.write_text(json.dumps({"shot_ids": [str(sh.get("id", idx + 1)) for idx, sh in enumerate(shots)]}, indent=2) + "\n", encoding="utf-8")

    return _save_report(
        ep_root, DOMAIN_REPORT_FILE["shots"], "shots", issues,
        {"shot_count": len(shots), "median_sec": round(med_dur, 2), "multi_actor_ratio": round(multi_ratio, 3), "closeup_ratio": round(close_ratio, 3)},
    )


def lint_audio(ep_root: Path) -> dict[str, Any]:
    issues: list[dict[str, str]] = []
    stds = load_standards(ep_root)
    mix_t = stds["mix"]

    ap = ep_root / "audio.json"
    cp = ep_root / "captions.ass"
    mp = ep_root / "mix.wav"
    if not ap.is_file():
        issues.append(_issue("AU-01", "audio.json is missing."))
    if not cp.is_file():
        issues.append(_issue("AU-04", "captions.ass is missing."))
    if not mp.is_file() or mp.stat().st_size < 1024:
        issues.append(_issue("AU-01", "Mastered mix.wav is missing or empty."))
    if issues:
        return _save_report(ep_root, DOMAIN_REPORT_FILE["audio"], "audio", issues, {})

    adata = load_json(ap)
    lufs = float(adata.get("integrated_lufs", -99.0))
    dbtp = float(adata.get("true_peak_dbtp", 0.0))
    if not (mix_t["loudness"]["integrated_lufs"][0] <= lufs <= mix_t["loudness"]["integrated_lufs"][1]):
        issues.append(_issue("AU-01", f"Integrated loudness {lufs} LUFS outside {mix_t['loudness']['integrated_lufs']}."))
    if dbtp > mix_t["loudness"]["true_peak_dbtp_max"]:
        issues.append(_issue("AU-02", f"True peak {dbtp} dBTP > {mix_t['loudness']['true_peak_dbtp_max']} dBTP."))

    cues = sorted(adata.get("sfx_cues") or [], key=lambda x: float(x.get("t", 0.0)))
    with wave.open(str(mp), "rb") as wf:
        dur_s = wf.getnframes() / float(wf.getframerate() or 48000)
    density = len(cues) / max(dur_s, 1.0)
    if not (mix_t["sfx"]["cues_per_second"][0] <= density <= mix_t["sfx"]["cues_per_second"][1]):
        issues.append(_issue("AU-03", f"SFX density {density:.2f}/s outside {mix_t['sfx']['cues_per_second']}."))
    win_s = mix_t["sfx"]["repeat_variant_window_ms"] / 1000.0
    for i in range(1, len(cues)):
        if cues[i].get("variant_id") == cues[i - 1].get("variant_id") and (float(cues[i]["t"]) - float(cues[i - 1]["t"])) < win_s:
            issues.append(_issue("AU-03", f"Identical SFX variant '{cues[i].get('variant_id')}' repeated within {mix_t['sfx']['repeat_variant_window_ms']} ms."))
            break

    ass_txt = cp.read_text(encoding="utf-8-sig", errors="ignore")
    if "\u2014" in ass_txt:
        issues.append(_issue("AU-05", "captions.ass contains forbidden em-dash ('—')."))
    style_lines = [ln.strip() for ln in ass_txt.splitlines() if ln.strip().startswith("Style:")]
    if style_lines:
        parts = style_lines[0][len("Style:"):].split(",")
        if len(parts) >= 22 and parts[21].strip().isdigit():
            mv = int(parts[21].strip())
            if not (mix_t["captions"]["margin_v_px"][0] <= mv <= mix_t["captions"]["margin_v_px"][1]):
                issues.append(_issue("AU-04", f"ASS Style MarginV {mv} outside safe zone {mix_t['captions']['margin_v_px']}."))
        else:
            issues.append(_issue("AU-04", "captions.ass Style line missing numeric MarginV (field #22)."))
    else:
        issues.append(_issue("AU-04", "captions.ass missing valid V4+ Style line with MarginV."))

    for dlg in re.findall(r"^Dialogue:[^,\r\n]*(?:,[^,\r\n]*){8},(.*)$", ass_txt, re.M):
        clean_words = [w for w in re.sub(r"\{[^}]*\}", "", dlg).strip().split() if w]
        if len(clean_words) > mix_t["captions"]["max_words_per_card"]:
            issues.append(_issue("AU-05", f"Caption card '{' '.join(clean_words)}' exceeds max {mix_t['captions']['max_words_per_card']} words."))
            break

    return _save_report(ep_root, DOMAIN_REPORT_FILE["audio"], "audio", issues, {"lufs": lufs, "dbtp": dbtp, "sfx_density": round(density, 2)})


def _probe_video(ep_root: Path, mp4_path: Path) -> dict[str, Any]:
    meta_override = ep_root / "out" / "final.probe.json"
    ffprobe = shutil.which("ffprobe")
    if not ffprobe:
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
                cand = Path(base) / "ffprobe.exe"
                if cand.is_file():
                    ffprobe = str(cand)
                    break
        if not ffprobe:
            winget_pkgs = Path(os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages"))
            if winget_pkgs.is_dir():
                for hit in winget_pkgs.glob("Gyan.FFmpeg*/**/bin/ffprobe.exe"):
                    if hit.is_file():
                        ffprobe = str(hit)
                        break
    if ffprobe and mp4_path.stat().st_size > 4096:
        try:
            res = subprocess.run(
                [ffprobe, "-v", "error", "-show_streams", "-show_format", "-of", "json", str(mp4_path)],
                capture_output=True, text=True, encoding="utf-8", errors="replace", check=True,
            )
            raw = json.loads(res.stdout)
            vstream = next((s for s in raw.get("streams", []) if s.get("codec_type") == "video"), {})
            astream = next((s for s in raw.get("streams", []) if s.get("codec_type") == "audio"), None)
            fps_parts = str(vstream.get("r_frame_rate", "0/1")).split("/")
            fps = float(fps_parts[0]) / max(1.0, float(fps_parts[1])) if len(fps_parts) == 2 else 0.0
            return {
                "width": int(vstream.get("width", 0)),
                "height": int(vstream.get("height", 0)),
                "fps": fps,
                "has_audio": astream is not None,
                "duration": float((raw.get("format") or {}).get("duration", 0.0)),
            }
        except Exception:
            pass
    if meta_override.is_file():
        return load_json(meta_override)
    return {"width": 0, "height": 0, "fps": 0.0, "has_audio": False, "duration": 0.0}


def lint_deliver(ep_root: Path) -> dict[str, Any]:
    issues: list[dict[str, str]] = []
    cam_c = load_standards(ep_root)["light_cam"]["camera_corridors"]
    mp4_p = ep_root / "out" / "final.mp4"
    spot_p = ep_root / "qa" / "final_check.jpg"

    if not mp4_p.is_file() or mp4_p.stat().st_size < 1024:
        issues.append(_issue("DL-01", "out/final.mp4 is missing or empty."))
        return _save_report(ep_root, DOMAIN_REPORT_FILE["deliver"], "deliver", issues, {})

    info = _probe_video(ep_root, mp4_p)
    if info["width"] != cam_c["target_output_width"] or info["height"] != cam_c["target_output_height"]:
        issues.append(_issue("DL-02", f"out/final.mp4 resolution is {info['width']}x{info['height']} (expected upright {cam_c['target_output_width']}x{cam_c['target_output_height']} — did you forget transpose=2 90-degree rotation?)."))
    if float(info["fps"]) < cam_c["min_output_fps"] - 0.5:
        issues.append(_issue("DL-03", f"out/final.mp4 FPS {info['fps']:.2f} < {cam_c['min_output_fps']}."))
    if not info["has_audio"]:
        issues.append(_issue("DL-04", "out/final.mp4 has no encoded audio track."))

    wav_p = ep_root / "narration.wav"
    if wav_p.is_file():
        with wave.open(str(wav_p), "rb") as wf:
            ndur = wf.getnframes() / float(wf.getframerate() or 48000)
        if abs(float(info["duration"]) - ndur) > 1.5:
            issues.append(_issue("DL-04", f"out/final.mp4 duration {info['duration']:.2f}s diverges from narration.wav {ndur:.2f}s by > 1.5s."))

    if not spot_p.is_file() or spot_p.stat().st_size < 512:
        issues.append(_issue("DL-05", "12-frame spot sheet qa/final_check.jpg is missing or < 512 B."))

    return _save_report(ep_root, DOMAIN_REPORT_FILE["deliver"], "deliver", issues, info)


def lint_logs(ep_root: Path, stage: str, role_filter: str = "all") -> dict[str, Any]:
    stage = stage.upper()
    issues: list[dict[str, str]] = []
    log_dir = ep_root / "logs"
    if not log_dir.is_dir():
        issues.append(_issue("LG-01", "logs/ directory does not exist."))
        return {"domain": "log", "stage": stage, "ok": False, "error_count": len(issues), "issues": issues}

    entries_by_role: dict[str, list[dict[str, Any]]] = {"executor": [], "reviewer": [], "orchestrator": []}
    for lf in sorted(log_dir.glob("*.jsonl")):
        lines = [ln.strip() for ln in lf.read_text(encoding="utf-8-sig").splitlines() if ln.strip()]
        prev_hash = "0" * 64
        for idx, raw in enumerate(lines):
            rec = json.loads(raw)
            if rec.get("prev_hash") != prev_hash:
                issues.append(_issue("LG-02", f"{lf.name} line {idx + 1}: broken prev_hash chain."))
            payload = {k: v for k, v in rec.items() if k != "hash"}
            expect_h = sha256_str(json.dumps(payload, sort_keys=True, ensure_ascii=False))
            if rec.get("hash") != expect_h:
                issues.append(_issue("LG-02", f"{lf.name} line {idx + 1}: record hash mismatch (tampered log!)."))
            prev_hash = rec.get("hash", "")
            if str(rec.get("stage", "")).upper() == stage:
                r = str(rec.get("role", ""))
                if r in entries_by_role:
                    entries_by_role[r].append(rec)

    blind_gates = get_blind_review_gates(ep_root)
    stage_dom_map = get_stage_domain(ep_root)

    req_roles = ["executor"]
    if stage in blind_gates:
        req_roles.append("reviewer")
    if role_filter != "all":
        req_roles = [role_filter]

    exec_actors: set[str] = set()
    rev_actors: set[str] = set()

    for r in req_roles:
        recs = entries_by_role.get(r) or []
        if not recs:
            issues.append(_issue("LG-03", f"Missing '{r}' log records for stage {stage}."))
            continue
        events = [x.get("event") for x in recs]
        if events[0] != "init" or "step" not in events or events[-1] != "complete":
            issues.append(_issue("LG-04", f"Role '{r}' on {stage} must follow init -> step -> complete (got {events})."))
        latest_out: dict[str, str] = {}
        latest_in: dict[str, str] = {}
        for x in recs:
            actor = str(x.get("actor_id") or "")
            if r == "executor":
                exec_actors.add(actor)
            elif r == "reviewer":
                rev_actors.add(actor)
            for f_rel, recorded_sha in (x.get("output_hashes") or {}).items():
                latest_out[f_rel] = recorded_sha
            for in_rel, recorded_in_sha in (x.get("input_hashes") or {}).items():
                latest_in[in_rel] = recorded_in_sha
        for f_rel, recorded_sha in latest_out.items():
            fp = ep_root / f_rel
            if not fp.is_file():
                issues.append(_issue("LG-06", f"Logged output file '{f_rel}' is missing on disk."))
            elif sha256_file(fp) != recorded_sha:
                issues.append(_issue("LG-06", f"Logged output file '{f_rel}' changed after '{r}' logged it (stale SHA!)."))
        for in_rel, recorded_in_sha in latest_in.items():
            fp_in = ep_root / in_rel
            if not fp_in.is_file():
                issues.append(_issue("LG-07", f"Logged input file '{in_rel}' is missing on disk."))
            elif sha256_file(fp_in) != recorded_in_sha:
                issues.append(_issue("LG-07", f"Logged input file '{in_rel}' changed after '{r}' inspected it (stale input SHA!)."))

    dom = stage_dom_map.get(stage)
    if dom and dom in DOMAIN_REPORT_FILE and role_filter in ("all", "executor"):
        rp = ep_root / DOMAIN_REPORT_FILE[dom]
        if not rp.is_file() or not load_json(rp).get("ok"):
            issues.append(_issue("LG-05", f"Domain CI report '{DOMAIN_REPORT_FILE[dom]}' is missing or failing for {stage}."))

    if stage in blind_gates and role_filter in ("all", "reviewer"):
        overlap = exec_actors & rev_actors
        if overlap:
            issues.append(_issue("LG-08", f"Separation-of-duties violation: actor(s) {sorted(overlap)} acted as BOTH executor and reviewer on {stage}!"))
        man_p = ep_root / "qa" / "blind_review" / "manifest.json"
        rev_dir = ep_root / "qa" / "blind_review"
        expected_ids = set(load_json(man_p).get("shot_ids", [])) if man_p.is_file() else set()
        reviewed_ok: set[str] = set()
        if rev_dir.is_dir():
            for rf in rev_dir.glob("rev_*.jsonl"):
                for ln in rf.read_text(encoding="utf-8-sig").splitlines():
                    if not ln.strip():
                        continue
                    robj = json.loads(ln)
                    r_actor = str(robj.get("reviewer_id") or "")
                    if r_actor in exec_actors:
                        issues.append(_issue("LG-08", f"Executor '{r_actor}' submitted a blind review in {rf.name}!"))
                    if robj.get("verdict") == "pass" and len(robj.get("checks") or {}) >= 9 and all((robj.get("checks") or {}).values()):
                        reviewed_ok.add(str(robj.get("shot_id")))
        missing_shots = sorted(expected_ids - reviewed_ok)
        if not expected_ids or missing_shots:
            issues.append(_issue("LG-09", f"Blind 9-check review incomplete on {stage}; unapproved shots: {missing_shots[:10]}."))

    return {
        "domain": "log",
        "stage": stage,
        "ok": len(issues) == 0,
        "error_count": len(issues),
        "issues": issues,
        "executors": sorted(exec_actors),
        "reviewers": sorted(rev_actors),
    }


def check_gate(ep_root: Path, gate: str, for_pass: bool = False, orchestrator_id: str = "") -> dict[str, Any]:
    gate = gate.upper()
    issues: list[dict[str, str]] = []
    gate_deps = get_gate_deps(ep_root)
    stage_dom = get_stage_domain(ep_root)
    user_gates = get_user_approval_gates(ep_root)
    if gate not in gate_deps:
        issues.append(_issue("LG-10", f"Unknown gate '{gate}'."))
        return {"gate": gate, "ok": False, "issues": issues}

    passed: set[str] = set()
    glog = ep_root / "gates" / "log.jsonl"
    if glog.is_file():
        for ln in glog.read_text(encoding="utf-8-sig").splitlines():
            if ln.strip():
                r = json.loads(ln)
                if r.get("status") == "pass":
                    passed.add(str(r.get("gate")).upper())
    missing_deps = sorted(gate_deps[gate] - passed)
    if missing_deps:
        issues.append(_issue("LG-10", f"Cannot pass {gate} before upstream gate(s) {missing_deps} pass."))

    dom = stage_dom[gate]
    dom_fn = {
        "brief": lint_brief,
        "script": lint_script,
        "voice": lint_voice,
        "world": lint_world,
        "shots": lint_shots,
        "audio": lint_audio,
        "deliver": lint_deliver,
    }[dom]
    dom_res = dom_fn(ep_root)
    if not dom_res.get("ok"):
        for it in dom_res.get("issues", []):
            if it["severity"] == "error":
                issues.append(it)

    log_res = lint_logs(ep_root, gate, "all")
    issues.extend(log_res.get("issues", []))

    rev_md = ep_root / "gates" / f"{gate}.review.md"
    if not rev_md.is_file() or rev_md.stat().st_size < 32:
        issues.append(_issue("LG-11", f"Missing orchestrator sign-off file 'gates/{gate}.review.md'."))
    else:
        md_txt = rev_md.read_text(encoding="utf-8-sig")
        if gate in user_gates:
            m_q = re.search(r"user_quote:\s*[\"'](.+?)[\"']", md_txt)
            if not m_q or len(m_q.group(1).strip()) < 2:
                issues.append(_issue("LG-11", f"Gate {gate} requires user approval: record verbatim user_quote: \"...\" in gates/{gate}.review.md."))

    if for_pass:
        if os.environ.get("RBV_CLI_VERIFIED") != "1":
            issues.append(_issue("LG-12", "Gate pass must be invoked through 'rv_cli.py gate pass' (RBV_CLI_VERIFIED=1)."))
        if not orchestrator_id.strip():
            issues.append(_issue("LG-12", "Non-empty orchestrator --actor is required for gate pass."))
        elif orchestrator_id in set(log_res.get("executors") or []):
            issues.append(_issue("LG-12", f"Actor '{orchestrator_id}' was an Executor on {gate} and cannot self-approve gate pass!"))

    return {"gate": gate, "ok": len(issues) == 0, "error_count": len(issues), "issues": issues}
