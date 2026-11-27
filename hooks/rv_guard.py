"""Antigravity native lifecycle hook guard for roblox-video-skills v1.1.0.

Enforces 7 hard PreToolUse anti-bypass invariants inside `.rbv_episode.json` workspaces:
  H1: Block writes/edits to read-only suite files copied into an episode (`standards/`, `scripts/`, `engine/`, `.rbv_episode.json`).
  H2: Block direct writes/edits to immutable role logs, gate logs, voice sample approvals, review summaries, and generated CI JSON reports.
  H3: Block out-of-order phase edits before upstream gates pass in `gates/log.jsonl` — strictly Voice-First (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`; Studio world/cast locked until G3 Voice passes!).
  H4: Block shell redirections or mutating `python -c` / `node -e` one-liners targeting protected logs, gates, voice sample approvals, or CI reports (allowing read-only diagnostic probes).
  H5: Block final upright delivery (`capture_90deg_win.py finish` / `rv_cli.py deliver`) unless `G1..G6` have all passed.
  H6: Verify `transcriptPath` proves `read_file`/`view_file` opened real on-disk visual JPEG/PNG evidence (`> 0 B`) before allowing blind review submission or passing visual gates (`G4`, `G5`, `G7`).
  H7: ElevenLabs Credit-Protection Guard — blocks direct raw `api.elevenlabs.io` bypasses, blocks `--mode sample` before `G2` (user approval of script + `[tags]`), and blocks multi-block synthesis (`--mode block|remaining`) until the 1-sentence sample is approved in `gates/G3.sample.json`.

Strictly scoped to directories containing `.rbv_episode.json` or `.rbv_suite.json` — zero interference with `story-video-skills` (`.episode.json`) or normal codebases.
"""
from __future__ import annotations

import json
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
READONLY_FILES = {
    ".rbv_episode.json",
    ".rbv_suite.json",
}
IMMUTABLE_CI_PREFIXES = ("logs/", "qa/review/")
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
    "qa/blind_review/manifest.json",
}


def _emit(payload: dict) -> None:
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def _allow() -> None:
    _emit({"decision": "allow"})


def _deny(reason: str) -> None:
    _emit({"decision": "deny", "reason": reason})


def _find_episode_root(start: Path | None) -> Path | None:
    if start is None:
        return None
    cur = start.resolve() if start.exists() else start
    if cur.is_file() or (not cur.exists() and cur.suffix):
        cur = cur.parent
    for cand in [cur, *cur.parents]:
        if (cand / "plugin.json").exists():
            return None
        if (cand / ".rbv_episode.json").exists() or (cand / ".rbv_suite.json").exists():
            return cand
    return None


def _rel_posix(ep_root: Path, target: Path) -> str | None:
    try:
        return target.resolve().relative_to(ep_root.resolve()).as_posix()
    except Exception:
        t_norm = str(target).replace("\\", "/")
        r_norm = str(ep_root).replace("\\", "/").rstrip("/") + "/"
        if t_norm.lower().startswith(r_norm.lower()):
            return t_norm[len(r_norm):]
    return None


def _passed_gates(ep_root: Path) -> set[str]:
    log_p = ep_root / "gates" / "log.jsonl"
    if not log_p.is_file():
        return set()
    passed: set[str] = set()
    for raw in log_p.read_text(encoding="utf-8", errors="ignore").splitlines():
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
        text = src.read_text(encoding="utf-8", errors="ignore")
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
    if not target.is_absolute() and payload.get("cwd"):
        target = Path(str(payload["cwd"])) / target

    ep_root = _find_episode_root(target)
    if ep_root is None:
        _allow()
        return

    rel = _rel_posix(ep_root, target)
    if not rel:
        _allow()
        return

    # H1: Read-only suite copies
    if rel in READONLY_FILES or any(rel.startswith(d) for d in READONLY_DIRS):
        _deny(
            f"[RBV-GUARD H1] '{rel}' is a read-only suite file inside a Roblox episode workspace. "
            f"Edit episode files under episode/, brief.md, script.json, shots.json, or audio.json instead."
        )
        return

    # H2: Immutable logs, sample approval lock, review summaries & CI JSON reports
    if any(rel.startswith(p) for p in IMMUTABLE_CI_PREFIXES) or rel in IMMUTABLE_CI_FILES:
        _deny(
            f"[RBV-GUARD H2] Direct edits to '{rel}' are forbidden. "
            f"Use 'python scripts/rv_cli.py log|ci|voice|review|gate' commands only."
        )
        return

    # H3: Strict Voice-First upstream gate lock (G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7)
    passed = _passed_gates(ep_root)
    if rel == "script.json" and "G1" not in passed:
        _deny("[RBV-GUARD H3] Cannot edit 'script.json' before Gate G1 (brief) passes in gates/log.jsonl.")
        return
    if rel.startswith("episode/") or rel == "world_spec.json":
        if "G3" not in passed:
            _deny(
                f"[RBV-GUARD H3] Voice-First Lock: Cannot edit Roblox Studio world/cast file '{rel}' before Gate G3 "
                f"(ElevenLabs voice & Master-Clock alignment) passes in gates/log.jsonl."
            )
            return
    if rel == "shots.json" and not ({"G3", "G4"} <= passed):
        missing = sorted({"G3", "G4"} - passed)
        _deny(f"[RBV-GUARD H3] Cannot edit '{rel}' before upstream gate(s) {missing} pass in gates/log.jsonl.")
        return
    if rel in ("audio.json", "captions.ass") and not ({"G3", "G5"} <= passed):
        missing = sorted({"G3", "G5"} - passed)
        _deny(f"[RBV-GUARD H3] Cannot edit '{rel}' before upstream gate(s) {missing} pass in gates/log.jsonl.")
        return

    _allow()


def _extract_cmd_episode_root(payload: dict, cmd: str) -> Path | None:
    for m in re.finditer(r'(?:Set-Location|cd)\s+["\']?([^"\';&\r\n]+)', cmd, re.I):
        cand = Path(m.group(1).strip())
        ep = _find_episode_root(cand)
        if ep:
            return ep
    cwd = payload.get("cwd")
    if cwd:
        ep = _find_episode_root(Path(str(cwd)))
        if ep:
            return ep
    for ws in payload.get("workspacePaths") or []:
        ep = _find_episode_root(Path(str(ws)))
        if ep:
            return ep
    return None


def _check_run_command(payload: dict) -> None:
    args = (payload.get("toolCall") or {}).get("args") or {}
    cmd = str(args.get("CommandLine") or args.get("command") or "")
    if not cmd.strip():
        _allow()
        return

    ep_root = _extract_cmd_episode_root(payload, cmd)
    if ep_root is None:
        _allow()
        return

    # H4: Shell & inline-script tampering guard (allows read-only python -c diagnostic probes)
    protected_target_re = (
        r'(?:gates[\\/](?:log\.jsonl|G3\.sample\.json)|logs[\\/][^\s"\']+\.jsonl|qa[\\/]review[\\/]|'
        r'qa[\\/](?:script_lint|voice_report|world_report|shots_report|audio_report|deliver_report|voice_blocks_manifest)\.json|'
        r'standards[\\/][^\s"\']+\.json|\.rbv_episode\.json)'
    )
    tamper_re = re.compile(
        r'(?:>>?|\bSet-Content\b|\bOut-File\b|\bAdd-Content\b|\bCopy-Item\b|\bMove-Item\b|\bRemove-Item\b|'
        r'\bcp\s|\bmv\s|\brm\s|\bdel\s|\btee\s|\bsed\s+-i|\btruncate\b)'
        r"[^\r\n;&|]*" + protected_target_re,
        re.I,
    )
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
            "[RBV-GUARD H4] Direct shell or inline-script mutation of protected logs, gates/log.jsonl, gates/G3.sample.json, qa/*_report.json, or standards/* is forbidden. "
            "Use 'python scripts/rv_cli.py' commands only."
        )
        return

    passed = _passed_gates(ep_root)

    # H7: ElevenLabs Credit-Protection Guard (no raw HTTP bypass, no pre-G2 spend, 1-sentence sample approval before multi-block!)
    if re.search(r"api\.elevenlabs\.io", cmd, re.I) and "elevenlabs_tts.py" not in cmd:
        _deny(
            "[RBV-GUARD H7] Direct calls to api.elevenlabs.io outside 'scripts/elevenlabs_tts.py' are forbidden inside an episode workspace "
            "to prevent burning ElevenLabs credits on unapproved monolithic takes."
        )
        return

    if re.search(r"\belevenlabs_tts\.py\b", cmd, re.I):
        if not re.search(r"(?:--help|-h)\b", cmd):
            m_mode = re.search(r"--mode\s+([A-Za-z0-9_-]+)", cmd)
            mode = (m_mode.group(1).lower() if m_mode else "")
            if mode != "preview":
                if "G2" not in passed:
                    _deny(
                        "[RBV-GUARD H7] Blocked ElevenLabs credit spend before Gate G2: present 'qa/tts_preview.md' "
                        "(script blocks + [tags]) to the user and pass Gate G2 first."
                    )
                    return
                if mode in ("block", "remaining", "assemble", ""):
                    samp_ok = False
                    samp_p = ep_root / "gates" / "G3.sample.json"
                    if samp_p.is_file():
                        try:
                            srec = json.loads(samp_p.read_text(encoding="utf-8"))
                            samp_ok = len(str(srec.get("user_quote") or "").strip()) >= 2
                        except Exception:
                            samp_ok = False
                    if not samp_ok:
                        _deny(
                            "[RBV-GUARD H7] Credit Guard: You MUST synthesize ONLY 1 sentence first ('elevenlabs_tts.py --mode sample'), "
                            "present 'qa/voice_sample.mp3' to the user, and record their approval via "
                            "'python scripts/rv_cli.py voice approve-sample --quote \"...\"' before running '--mode block|remaining|assemble'."
                        )
                        return

    # H5: Final delivery requires G1..G6 PASS
    if re.search(r"\b(?:capture_90deg_win\.py\s+finish|rv_cli\.py\s+deliver)\b", cmd):
        req = {"G1", "G2", "G3", "G4", "G5", "G6"}
        missing = sorted(req - passed)
        if missing:
            _deny(f"[RBV-GUARD H5] Cannot run final upright delivery while upstream gate(s) {missing} are not PASS in gates/log.jsonl.")
            return

    # H6: Visual inspection proof via transcriptPath before blind review submit or G4/G5/G7 pass
    tp = payload.get("transcriptPath")
    if tp and Path(str(tp)).is_file():
        is_review_submit = bool(re.search(r"\brv_cli\.py\s+review\s+submit\b", cmd))
        m_gate = re.search(r"\brv_cli\.py\s+gate\s+pass\s+([A-Za-z0-9._-]+)", cmd)
        visual_req: tuple[str, tuple[str, ...]] | None = None
        if is_review_submit:
            visual_req = ("shot review submission", ("qa/rehearsal/", "qa/shots_contact", "qa/strips/"))
        elif m_gate:
            gate_arg = (m_gate.group(1) or "").upper()
            if gate_arg == "G4":
                visual_req = ("Gate G4 pass", ("qa/world/",))
            elif gate_arg == "G5":
                visual_req = ("Gate G5 pass", ("qa/rehearsal/", "qa/shots_contact", "qa/strips/"))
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
            if label == "Gate G4 pass":
                wdir = ep_root / "qa" / "world"
                has_cast = wdir.is_dir() and any(wdir.glob("cast_*"))
                has_sets = wdir.is_dir() and any(wdir.glob("set_*"))
                read_cast = any("qa/world/cast_" in p for p in seen_reads)
                read_sets = any("qa/world/set_" in p for p in seen_reads)
                if (has_cast and not read_cast) or (has_sets and not read_sets):
                    _deny(
                        "[RBV-GUARD H6] Blocked Gate G4 pass: transcript must prove read_file opened BOTH cast sheet(s) "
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
