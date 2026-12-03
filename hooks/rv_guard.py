"""Antigravity native lifecycle hook guard for roblox-video-skills v1.2.0.

Enforces 7 hardened PreToolUse anti-bypass invariants inside `.rbv_episode.json` workspaces:
  H1: Block writes/edits to read-only suite files (`standards/`, `scripts/`, `engine/`, `.rbv_episode.json`).
  H2: Block direct writes/edits to immutable role logs, gate logs, blind review JSONLs, voice sample approvals, and CI JSON reports.
  H3: Block out-of-order phase edits/shell writes (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`; Studio world/cast locked until G3 Voice passes!).
  H4: Block shell redirections or mutating inline scripts targeting protected logs, gates, blind reviews, scripts, engine, or CI reports.
  H5: Block final upright delivery (`capture_90deg_win.py finish` / `rv_cli.py deliver`) unless `G1..G6` have all passed.
  H6: Verify `transcriptPath` proves `read_file`/`view_file` opened real on-disk visual JPEG/PNG evidence before blind review submit or `G4`/`G5`/`G7` pass.
  H7: ElevenLabs Credit-Protection Guard — blocks raw `api.elevenlabs.io` / SDK bypasses, blocks `--mode sample` before `G2`, and blocks multi-block synthesis (`--mode block|remaining|assemble`) until tamper-verified `gates/G3.sample.json` matches current `script.json` & `qa/voice_sample.mp3`.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import sys
from pathlib import Path

for _st in (sys.stdin, sys.stdout, sys.stderr):
    if hasattr(_st, "reconfigure"):
        try:
            _st.reconfigure(encoding="utf-8", errors="replace")
        except Exception:
            pass

READONLY_DIRS = ("standards/", "scripts/", "engine/")
READONLY_FILES = {".rbv_episode.json", ".rbv_suite.json"}
IMMUTABLE_CI_PREFIXES = ("logs/", "qa/review/", "qa/blind_review/")
IMMUTABLE_CI_FILES = {
    "gates/log.jsonl",
    "gates/G3.sample.json",
    "qa/voice_blocks_manifest.json",
    "qa/script_lint.json",
    "qa/voice_report.json",
    "qa/world_report.json",
    "qa/shots_report.json",
    "qa/audio_report.json",
    "qa/deliver_report.json",
}


def _emit(payload: dict) -> None:
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def _allow() -> None:
    _emit({"decision": "allow"})


def _deny(reason: str) -> None:
    _emit({"decision": "deny", "reason": reason})


def _sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def _find_episode_root(start: Path | None) -> Path | None:
    if start is None:
        return None
    cur = Path(os.path.abspath(str(start)))
    if cur.is_file() or (not cur.exists() and cur.suffix):
        cur = cur.parent
    for cand in [cur, *cur.parents]:
        if (cand / "plugin.json").exists():
            return None
        if (cand / ".rbv_episode.json").exists() or (cand / ".rbv_suite.json").exists():
            return cand
    return None


def _rel_posix(ep_root: Path, target: Path) -> str | None:
    abs_t = Path(os.path.abspath(str(target)))
    abs_r = Path(os.path.abspath(str(ep_root)))
    try:
        return abs_t.relative_to(abs_r).as_posix()
    except Exception:
        t_norm = str(abs_t).replace("\\", "/")
        r_norm = str(abs_r).replace("\\", "/").rstrip("/") + "/"
        if t_norm.lower().startswith(r_norm.lower()):
            return t_norm[len(r_norm):]
    return None


def _passed_gates(ep_root: Path) -> set[str]:
    log_p = ep_root / "gates" / "log.jsonl"
    if not log_p.is_file():
        return set()
    passed: set[str] = set()
    for raw in log_p.read_text(encoding="utf-8-sig", errors="ignore").splitlines():
        raw = raw.strip()
        if not raw:
            continue
        try:
            rec = json.loads(raw)
        except Exception:
            continue
        if isinstance(rec, dict) and rec.get("gate") and rec.get("status", "pass") == "pass":
            passed.add(str(rec["gate"]).upper())
    return passed


def _verify_sample_lock(ep_root: Path) -> bool:
    samp_p = ep_root / "gates" / "G3.sample.json"
    mp3_p = ep_root / "qa" / "voice_sample.mp3"
    sp_p = ep_root / "script.json"
    if not samp_p.is_file() or not mp3_p.is_file():
        return False
    try:
        srec = json.loads(samp_p.read_text(encoding="utf-8-sig"))
        if len(str(srec.get("user_quote") or "").strip()) < 2:
            return False
        payload = {k: v for k, v in srec.items() if k != "hash"}
        expect_h = hashlib.sha256(json.dumps(payload, sort_keys=True, ensure_ascii=False).encode("utf-8")).hexdigest()
        if srec.get("hash") != expect_h:
            return False
        if srec.get("sample_sha256") and srec["sample_sha256"] != _sha256_file(mp3_p):
            return False
        if sp_p.is_file() and srec.get("script_sha256") and srec["script_sha256"] != _sha256_file(sp_p):
            return False
        return True
    except Exception:
        return False


def _pipeline_mode(ep_root: Path) -> str:
    meta_p = ep_root / ".rbv_episode.json"
    if not meta_p.is_file():
        return "voice_first"
    try:
        meta = json.loads(meta_p.read_text(encoding="utf-8-sig"))
        raw = str(meta.get("pipeline_mode") or "voice_first").strip().lower().replace("-", "_")
        return "picture_first" if raw == "picture_first" else "voice_first"
    except Exception:
        return "voice_first"


def _h3_gate_reason(rel: str, passed: set[str], mode: str = "voice_first") -> str | None:
    if mode == "picture_first":
        if (rel.startswith("episode/") or rel == "world_spec.json") and "G1" not in passed:
            return f"[RBV-GUARD H3] Picture-First Lock: Cannot edit '{rel}' before Gate G1 (brief) passes in gates/log.jsonl."
        if rel == "shots.json" and "G2" not in passed:
            return f"[RBV-GUARD H3] Picture-First Lock: Cannot edit '{rel}' before Gate G2 (world & cast) passes."
        if rel == "script.json" and "G3" not in passed:
            return f"[RBV-GUARD H3] Picture-First Lock: Cannot edit '{rel}' before Gate G3 (full-speed animation & capture) passes."
        if rel in ("narration.wav", "words.json", "qa/voice_sample.mp3") and "G4" not in passed:
            return f"[RBV-GUARD H3] Cannot write '{rel}' before Gate G4 (picture-fitted script + [tags] user approval) passes."
        if rel in ("audio.json", "captions.ass", "mix.wav") and not ({"G3", "G5"} <= passed):
            return f"[RBV-GUARD H3] Cannot edit '{rel}' before upstream gate(s) {sorted({'G3', 'G5'} - passed)} pass."
        return None

    if rel == "script.json" and "G1" not in passed:
        return "[RBV-GUARD H3] Cannot edit 'script.json' before Gate G1 (brief) passes in gates/log.jsonl."
    if rel in ("narration.wav", "words.json", "qa/voice_sample.mp3") and "G2" not in passed:
        return f"[RBV-GUARD H3] Cannot write '{rel}' before Gate G2 (script + [tags] user approval) passes."
    if (rel.startswith("episode/") or rel == "world_spec.json") and "G3" not in passed:
        return (
            f"[RBV-GUARD H3] Voice-First Lock: Cannot edit Roblox Studio world/cast file '{rel}' before Gate G3 "
            f"(ElevenLabs voice & Master-Clock alignment) passes in gates/log.jsonl."
        )
    if rel == "shots.json" and not ({"G3", "G4"} <= passed):
        return f"[RBV-GUARD H3] Cannot edit '{rel}' before upstream gate(s) {sorted({'G3', 'G4'} - passed)} pass."
    if rel in ("audio.json", "captions.ass", "mix.wav") and not ({"G3", "G5"} <= passed):
        return f"[RBV-GUARD H3] Cannot edit '{rel}' before upstream gate(s) {sorted({'G3', 'G5'} - passed)} pass."
    return None


def _walk_strings(obj) -> list[str]:
    out: list[str] = []
    if isinstance(obj, str):
        out.append(obj)
    elif isinstance(obj, dict):
        for v in obj.values():
            out.extend(_walk_strings(v))
    elif isinstance(obj, list):
        for v in obj:
            out.extend(_walk_strings(v))
    return out


def _extract_read_targets_from_obj(obj) -> list[str]:
    if isinstance(obj, dict):
        tcs = obj.get("tool_calls")
        if isinstance(tcs, list):
            scoped: list[str] = []
            for tc in tcs:
                if isinstance(tc, dict) and str(tc.get("name") or tc.get("tool") or "").lower() in ("read_file", "view_file"):
                    scoped.extend(_walk_strings(tc.get("args") if "args" in tc else tc))
            return scoped
        tname = str(
            obj.get("tool")
            or obj.get("name")
            or ((obj.get("toolCall") or {}).get("name") if isinstance(obj.get("toolCall"), dict) else "")
            or ""
        ).lower()
        if tname in ("read_file", "view_file"):
            return _walk_strings(obj.get("args") if "args" in obj else obj)
    return _walk_strings(obj)


def _resolve_existing_evidence(raw_cand: str, ep_root: Path | None) -> str | None:
    norm = re.sub(r"[\\/]+", "/", raw_cand.strip()).lower()
    if ep_root is None:
        return norm
    ep_norm = re.sub(r"[\\/]+", "/", str(ep_root.resolve())).rstrip("/").lower()
    cand_p = Path(raw_cand.strip())
    if cand_p.is_absolute():
        resolved = cand_p
    elif norm.startswith(ep_norm + "/"):
        resolved = ep_root / raw_cand.strip()[len(ep_norm) + 1:]
    else:
        resolved = ep_root / raw_cand.strip()
    try:
        if resolved.is_file() and resolved.stat().st_size > 0:
            return re.sub(r"[\\/]+", "/", str(resolved.resolve())).lower()
    except Exception:
        pass
    return None


def _transcript_read_patterns(transcript_path: str | None, ep_root: Path | None = None) -> list[str]:
    if not transcript_path:
        return []
    tp = Path(transcript_path)
    if not tp.is_file():
        return []
    paths: list[str] = []
    img_end_re = re.compile(r"\.(?:jpg|jpeg|png|webp)$", re.I)
    img_any_re = re.compile(r'([^\s"\'<>|*?,;]+?\.(?:jpg|jpeg|png|webp))', re.I)

    sources = [tp]
    full_tp = tp.with_name("transcript_full.jsonl")
    if tp.name == "transcript.jsonl" and full_tp.is_file():
        sources.append(full_tp)

    for src in sources:
        text = src.read_text(encoding="utf-8-sig", errors="ignore")
        for line in text.splitlines():
            if not line.strip():
                continue
            low = line.lower()
            if "read_file" not in low and "view_file" not in low:
                continue
            try:
                obj = json.loads(line)
                for s in _extract_read_targets_from_obj(obj):
                    unquoted = s.replace('\\"', '"').replace("\\\\", "/").strip().strip("\"'").strip()
                    if img_end_re.search(unquoted):
                        hit = _resolve_existing_evidence(unquoted, ep_root)
                        if hit:
                            paths.append(hit)
                    else:
                        for m in img_any_re.finditer(unquoted):
                            hit = _resolve_existing_evidence(m.group(1), ep_root)
                            if hit:
                                paths.append(hit)
            except Exception:
                for m in img_any_re.finditer(line.replace('\\"', '"').replace("\\\\", "/")):
                    hit = _resolve_existing_evidence(m.group(1), ep_root)
                    if hit:
                        paths.append(hit)
    return paths


def _check_write_or_edit(payload: dict) -> None:
    args = (payload.get("toolCall") or {}).get("args") or {}
    raw_path = args.get("Path") or args.get("TargetFile") or args.get("path") or ""
    if not raw_path:
        _allow()
        return
    target = Path(str(raw_path))
    if not target.is_absolute():
        base_cwd = payload.get("cwd") or ((payload.get("workspacePaths") or [None])[0])
        if base_cwd:
            target = Path(str(base_cwd)) / target

    ep_root = _find_episode_root(target)
    if ep_root is None:
        _allow()
        return

    rel = _rel_posix(ep_root, target)
    if not rel:
        _allow()
        return

    if rel in READONLY_FILES or any(rel.startswith(d) for d in READONLY_DIRS):
        _deny(
            f"[RBV-GUARD H1] '{rel}' is a read-only suite file inside a Roblox episode workspace. "
            f"Edit episode files under episode/, brief.md, script.json, shots.json, or audio.json instead."
        )
        return

    if any(rel.startswith(p) for p in IMMUTABLE_CI_PREFIXES) or rel in IMMUTABLE_CI_FILES:
        _deny(
            f"[RBV-GUARD H2] Direct edits to '{rel}' are forbidden. "
            f"Use 'python scripts/rv_cli.py log|ci|voice|review|gate' commands only."
        )
        return

    h3_err = _h3_gate_reason(rel, _passed_gates(ep_root), _pipeline_mode(ep_root))
    if h3_err:
        _deny(h3_err)
        return

    _allow()


def _extract_cmd_episode_root(payload: dict, cmd: str) -> Path | None:
    base_cwd = Path(str(payload["cwd"])) if payload.get("cwd") else (Path(str(payload["workspacePaths"][0])) if payload.get("workspacePaths") else None)
    for m in re.finditer(r'(?:Set-Location|Push-Location|chdir|\bsl\b|\bcd\b)\s+(?:-(?:Literal)?Path\s+|/d\s+)?["\']?([^"\';&\r\n]+)', cmd, re.I):
        raw_c = m.group(1).strip()
        cand = Path(raw_c) if Path(raw_c).is_absolute() or base_cwd is None else (base_cwd / raw_c)
        ep = _find_episode_root(cand)
        if ep:
            return ep
    if base_cwd:
        ep = _find_episode_root(base_cwd)
        if ep:
            return ep
    for ws in payload.get("workspacePaths") or []:
        ep = _find_episode_root(Path(str(ws)))
        if ep:
            return ep
    # Scan path-like tokens in cmd so running from a parent folder (`python ep1/scripts/elevenlabs_tts.py`) never escapes!
    for tok in re.findall(r'["\']([^"\']+)[ "\']|([^\s;&|"\']+)', cmd):
        raw_t = (tok[0] or tok[1] or "").strip()
        if "/" in raw_t or "\\" in raw_t:
            cand = Path(raw_t) if Path(raw_t).is_absolute() or base_cwd is None else (base_cwd / raw_t)
            ep = _find_episode_root(cand)
            if ep:
                return ep
    return None


def _strip_shell_comments(cmd: str) -> str:
    out = []
    for ln in cmd.splitlines():
        out.append(re.sub(r"(?:^|\s)#.*$", "", ln))
    return "\n".join(out)


def _check_run_command(payload: dict) -> None:
    args = (payload.get("toolCall") or {}).get("args") or {}
    raw_cmd = str(args.get("CommandLine") or args.get("command") or "")
    if not raw_cmd.strip():
        _allow()
        return

    cmd = _strip_shell_comments(raw_cmd)
    ep_root = _extract_cmd_episode_root(payload, cmd)
    if ep_root is None:
        _allow()
        return

    # H4: Shell & inline-script tampering guard
    protected_target_re = (
        r'(?:(?:gates[\\/])?(?:log\.jsonl|G3\.sample\.json)|logs[\\/][^\s"\']+\.jsonl|qa[\\/](?:review|blind_review)[\\/]|'
        r'qa[\\/](?:script_lint|voice_report|world_report|shots_report|audio_report|deliver_report|voice_blocks_manifest)\.json|'
        r'(?:standards|scripts|engine)[\\/][^\s"\']+|\.rbv_episode\.json)'
    )
    shell_write_verb_re = (
        r'(?:>>?|\bSet-Content\b|\bOut-File\b|\bAdd-Content\b|\bCopy-Item\b|\bMove-Item\b|\bRemove-Item\b|'
        r'\bcp\s|\bmv\s|\brm\s|\bdel\s|\btee\s|\bsed\s+-i|\btruncate\b)'
    )
    tamper_re = re.compile(shell_write_verb_re + r"[^\r\n;&|]*" + protected_target_re, re.I)
    inline_code_head_re = re.compile(r"\b(?:python3?|py|node)\b[^\r\n;&|]*\s(?:-c|-e|--eval)\s", re.I)
    inline_code_mut_re = re.compile(
        r"(?:write_text|write_bytes|writeFileSync|writeFile|appendFileSync|appendFile|"
        r"createWriteStream|unlinkSync|unlink|rmSync|rmdirSync|remove|rmtree|rename|replace|"
        r"truncate|copyfile|copy2|shutil\.|os\.remove|os\.unlink|os\.replace|os\.rename|"
        r"open\s*\([^)]*(?:,\s*['\"][wa+][^'\"]*['\"]|mode\s*=\s*['\"][wa+]))",
        re.I,
    )
    is_inline_tamper = bool(
        inline_code_head_re.search(cmd)
        and re.search(protected_target_re, cmd, re.I)
        and inline_code_mut_re.search(cmd)
    )
    if tamper_re.search(cmd) or is_inline_tamper:
        _deny(
            "[RBV-GUARD H4] Direct shell or inline-script mutation of protected logs, gates, blind reviews, scripts, engine, or standards is forbidden. "
            "Use 'python scripts/rv_cli.py' commands only."
        )
        return

    passed = _passed_gates(ep_root)
    p_mode = _pipeline_mode(ep_root)

    # H3 on shell writes to out-of-order phase files
    h3_shell_targets = ("script.json", "narration.wav", "words.json", "world_spec.json", "shots.json", "audio.json", "captions.ass", "mix.wav")
    for rel_t in h3_shell_targets:
        if re.search(shell_write_verb_re + r"[^\r\n;&|]*" + re.escape(rel_t), cmd, re.I):
            err = _h3_gate_reason(rel_t, passed, p_mode)
            if err:
                _deny(err)
                return
    ep_req_gate = "G1" if p_mode == "picture_first" else "G3"
    if re.search(shell_write_verb_re + r"[^\r\n;&|]*episode[\\/]", cmd, re.I) and ep_req_gate not in passed:
        _deny(f"[RBV-GUARD H3] Cannot write into 'episode/' via shell before Gate {ep_req_gate} passes.")
        return

    # H7: Hardened ElevenLabs Credit-Protection Guard
    script_gate = "G4" if p_mode == "picture_first" else "G2"
    if re.search(r"api\.elevenlabs\.io|\bcall_elevenlabs_block\b", cmd, re.I):
        _deny(
            "[RBV-GUARD H7] Direct calls to api.elevenlabs.io or call_elevenlabs_block outside 'scripts/elevenlabs_tts.py' CLI are forbidden "
            "to prevent burning ElevenLabs credits on unapproved takes."
        )
        return

    for sub_cmd in re.split(r"[;&|\r\n]+", cmd):
        if not re.search(r"\belevenlabs_tts\.py\b", sub_cmd, re.I):
            continue
        if re.search(r"(?:^|\s)(?:--help|-h)(?:\s|$)", sub_cmd):
            continue
        modes = [m.lower() for m in re.findall(r'--mode(?:=|\s+)["\']?([A-Za-z0-9_-]+)', sub_cmd)]
        if not modes:
            _deny("[RBV-GUARD H7] 'elevenlabs_tts.py' requires an explicit '--mode preview|sample|block|remaining|assemble'.")
            return
        for mode in modes:
            if mode == "preview":
                continue
            if script_gate not in passed:
                _deny(
                    f"[RBV-GUARD H7] Blocked ElevenLabs credit spend before Gate {script_gate}: present 'qa/tts_preview.md' "
                    f"(script blocks + [tags]) to the user and pass Gate {script_gate} first."
                )
                return
            if mode != "sample" and not _verify_sample_lock(ep_root):
                _deny(
                    "[RBV-GUARD H7] Credit Guard: You MUST synthesize ONLY 1 sentence first ('elevenlabs_tts.py --mode sample'), "
                    "present 'qa/voice_sample.mp3' to the user, and record valid approval via "
                    "'python scripts/rv_cli.py voice approve-sample --quote \"...\"' (matching current script.json) before running '--mode block|remaining|assemble'."
                )
                return

    # H5: Final delivery requires G1..G6 PASS
    if re.search(r"\b(?:capture_90deg_win\.py\s+finish|rv_cli\.py\s+deliver)\b", cmd):
        req = {"G1", "G2", "G3", "G4", "G5", "G6"}
        missing = sorted(req - passed)
        if missing:
            _deny(f"[RBV-GUARD H5] Cannot run final upright delivery while upstream gate(s) {missing} are not PASS in gates/log.jsonl.")
            return

    # H6: Visual inspection proof via transcriptPath before blind review submit or World/Shots/G7 pass
    world_gate = "G2" if p_mode == "picture_first" else "G4"
    shots_gate = "G3" if p_mode == "picture_first" else "G5"
    tp = payload.get("transcriptPath")
    if tp and Path(str(tp)).is_file():
        is_review_submit = bool(re.search(r"\brv_cli\.py\s+review\s+submit\b", cmd))
        m_gate = re.search(r"\brv_cli\.py\s+gate\s+pass\b[^\r\n;&|]*?\b(G[1-7])\b", cmd, re.I)
        visual_req: tuple[str, tuple[str, ...]] | None = None
        if is_review_submit:
            visual_req = ("shot review submission", ("qa/rehearsal/", "qa/shots_contact", "qa/strips/"))
        elif m_gate:
            gate_arg = (m_gate.group(1) or "").upper()
            if gate_arg == world_gate:
                visual_req = (f"Gate {world_gate} pass", ("qa/world/",))
            elif gate_arg == shots_gate:
                visual_req = (f"Gate {shots_gate} pass", ("qa/rehearsal/", "qa/shots_contact", "qa/strips/"))
            elif gate_arg == "G7":
                visual_req = ("Gate G7 pass", ("qa/final_check.jpg",))

        if visual_req is not None:
            label, needles = visual_req
            seen_reads = _transcript_read_patterns(str(tp), ep_root)
            if not any(any(n in p for n in needles) for p in seen_reads):
                _deny(
                    f"[RBV-GUARD H6] Blocked {label}: transcript has zero read_file calls on existing on-disk visual evidence "
                    f"({', '.join(needles)}). Render and open the image evidence with read_file first — blind passing is forbidden."
                )
                return
            if label == f"Gate {world_gate} pass":
                wdir = ep_root / "qa" / "world"
                has_cast = wdir.is_dir() and any(wdir.glob("cast_*"))
                has_sets = wdir.is_dir() and any(wdir.glob("set_*"))
                read_cast = any("qa/world/cast_" in p for p in seen_reads)
                read_sets = any("qa/world/set_" in p for p in seen_reads)
                if (has_cast and not read_cast) or (has_sets and not read_sets):
                    _deny(
                        f"[RBV-GUARD H6] Blocked Gate {world_gate} pass: transcript must prove read_file opened BOTH cast sheet(s) "
                        "(qa/world/cast_*.jpg) AND set lighting sheet(s) (qa/world/set_*.jpg)."
                    )
                    return

    _allow()


def main() -> int:
    try:
        raw = sys.stdin.read()
        payload = json.loads(raw) if raw.strip() else {}
    except Exception:
        _allow()
        return 0

    if str(payload.get("hookEventName") or "") == "PostToolUse":
        _emit({})
        return 0

    tool_name = str((payload.get("toolCall") or {}).get("name") or "").lower()
    if tool_name in ("write_file", "edit_file"):
        _check_write_or_edit(payload)
    elif tool_name == "run_command":
        _check_run_command(payload)
    else:
        _allow()
    return 0


if __name__ == "__main__":
    sys.exit(main())
