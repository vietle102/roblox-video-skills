#!/usr/bin/env python3
"""rv_cli.py — Unified JSON Envelope CLI for roblox-video-skills v1.2.0."""
from __future__ import annotations

import argparse
import datetime as dt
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

sys.path.insert(0, str(Path(__file__).resolve().parent))
import rv_lint as L  # noqa: E402


def _utc_now() -> str:
    return dt.datetime.now(dt.timezone.utc).isoformat()


def _find_ep_root() -> Path:
    cur = Path.cwd().resolve()
    for cand in [cur, *cur.parents]:
        if (cand / ".rbv_episode.json").is_file():
            return cand
    script_ep = Path(__file__).resolve().parents[1]
    if (script_ep / ".rbv_episode.json").is_file():
        return script_ep
    return cur


def _emit(ok: bool, command: str, data: dict, as_json: bool = True) -> int:
    env = {"suite": "roblox-video-skills", "version": "1.2.0", "ok": ok, "command": command, "timestamp": _utc_now(), "data": data}
    if as_json:
        sys.stdout.write(json.dumps(env, indent=2, ensure_ascii=False) + "\n")
    else:
        status = "PASS" if ok else "FAIL"
        sys.stdout.write(f"[{status}] {command}: {json.dumps(data, ensure_ascii=False)}\n")
    return 0 if ok else 1


def _find_ffmpeg_bin() -> str | None:
    found = shutil.which("ffmpeg")
    if found:
        return found
    env_dir = os.environ.get("FFMPEG_DIR", "").strip()
    for p in (
        str(Path(env_dir) / "ffmpeg.exe") if env_dir else "",
        os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Links\ffmpeg.exe"),
        os.path.expandvars(r"%USERPROFILE%\scoop\shims\ffmpeg.exe"),
        r"C:\ProgramData\chocolatey\bin\ffmpeg.exe",
        r"C:\ffmpeg\bin\ffmpeg.exe",
        r"C:\Work\Tools\ffmpeg\bin\ffmpeg.exe",
        r"D:\mmo\tools\heo-video-runtime\bin\ffmpeg.exe",
    ):
        if p and Path(p).is_file():
            return p
    winget_pkgs = Path(os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages"))
    if winget_pkgs.is_dir():
        for hit in winget_pkgs.glob("Gyan.FFmpeg*/**/bin/ffmpeg.exe"):
            if hit.is_file():
                return str(hit)
    return None


def cmd_status(ep: Path, as_json: bool) -> int:
    meta = L.load_ep_meta(ep)
    passed = []
    glog = ep / "gates" / "log.jsonl"
    if glog.is_file():
        for ln in glog.read_text(encoding="utf-8-sig").splitlines():
            if ln.strip():
                r = json.loads(ln)
                if r.get("status") == "pass":
                    passed.append(r.get("gate"))
    sample_approved = (ep / "gates" / "G3.sample.json").is_file()
    return _emit(True, "status", {"episode_root": str(ep), "meta": meta, "passed_gates": passed, "voice_sample_approved": sample_approved}, as_json)


def cmd_doctor(ep: Path, as_json: bool) -> int:
    ffmpeg = _find_ffmpeg_bin()
    studio_mcp = Path(os.path.expandvars(r"%LOCALAPPDATA%\Roblox")).exists()
    baseplate = (ep / "engine" / "place" / "Master_Gneef_Future_Baseplate.rbxlx").is_file()
    eleven_key = bool(os.environ.get("ELEVENLABS_API_KEY", "").strip())
    ok = bool(ffmpeg and baseplate)
    return _emit(ok, "doctor", {
        "python": sys.version.split()[0],
        "ffmpeg": ffmpeg,
        "elevenlabs_api_key_set": eleven_key,
        "roblox_localappdata_present": studio_mcp,
        "future_baseplate_present": baseplate,
    }, as_json)


def cmd_log(ep: Path, args: argparse.Namespace) -> int:
    log_dir = ep / "logs"
    log_dir.mkdir(parents=True, exist_ok=True)
    lf = log_dir / f"{args.role}_{args.actor}.jsonl"
    prev_hash = "0" * 64
    if lf.is_file():
        lines = [ln.strip() for ln in lf.read_text(encoding="utf-8-sig").splitlines() if ln.strip()]
        if lines:
            prev_hash = json.loads(lines[-1]).get("hash", prev_hash)

    in_hashes = {}
    for rel in (args.inputs or []):
        fp = ep / rel
        if fp.is_file():
            in_hashes[rel] = L.sha256_file(fp)
    out_hashes = {}
    for rel in (args.outputs or []):
        fp = ep / rel
        if fp.is_file():
            out_hashes[rel] = L.sha256_file(fp)

    payload = {
        "timestamp": _utc_now(),
        "role": args.role,
        "actor_id": args.actor,
        "stage": args.stage.upper(),
        "event": args.action,
        "note": args.note or "",
        "input_hashes": in_hashes,
        "output_hashes": out_hashes,
        "prev_hash": prev_hash,
    }
    payload["hash"] = L.sha256_str(json.dumps(payload, sort_keys=True, ensure_ascii=False))
    with lf.open("a", encoding="utf-8") as f:
        f.write(json.dumps(payload, ensure_ascii=False) + "\n")
    return _emit(True, f"log.{args.action}", {"log_file": str(lf.relative_to(ep).as_posix()), "hash": payload["hash"]}, args.json)


def cmd_voice_approve_sample(ep: Path, args: argparse.Namespace) -> int:
    glog = ep / "gates" / "log.jsonl"
    passed = set()
    if glog.is_file():
        for ln in glog.read_text(encoding="utf-8-sig").splitlines():
            if ln.strip():
                r = json.loads(ln)
                if r.get("status") == "pass":
                    passed.add(str(r.get("gate")).upper())
    if "G2" not in passed:
        return _emit(False, "voice.approve_sample", {"error": "Gate G2 (script + [tags] user approval) must pass before approving G3 voice sample."}, args.json)

    sample_mp3 = ep / "qa" / "voice_sample.mp3"
    if not sample_mp3.is_file() or sample_mp3.stat().st_size < 128:
        return _emit(False, "voice.approve_sample", {"error": "Missing or empty 'qa/voice_sample.mp3'. Run 'elevenlabs_tts.py --mode sample' (1 sentence only) first."}, args.json)

    actor = str(args.actor or "").strip()
    if not actor:
        return _emit(False, "voice.approve_sample", {"error": "Non-empty --actor <orchestrator_id> is required."}, args.json)

    quote = str(args.quote or "").strip()
    if len(quote) < 2:
        return _emit(False, "voice.approve_sample", {"error": "Verbatim --quote from the user (>= 2 chars) is required."}, args.json)

    log_res = L.lint_logs(ep, "G3", "executor")
    if actor in set(log_res.get("executors") or []):
        return _emit(False, "voice.approve_sample", {"error": f"Actor '{actor}' is a G3 Executor and cannot self-approve voice sample!"}, args.json)

    smeta_p = ep / "qa" / "voice_sample_meta.json"
    smeta = L.load_json(smeta_p) if smeta_p.is_file() else {}
    rec = {
        "timestamp": _utc_now(),
        "orchestrator_id": actor,
        "user_quote": quote,
        "voice_id": smeta.get("voice_id", ""),
        "preset": smeta.get("preset", ""),
        "model_id": smeta.get("model_id", ""),
        "sample_sha256": L.sha256_file(sample_mp3),
        "script_sha256": L.sha256_file(ep / "script.json") if (ep / "script.json").is_file() else "",
    }
    rec["hash"] = L.sha256_str(json.dumps(rec, sort_keys=True, ensure_ascii=False))
    out_p = ep / "gates" / "G3.sample.json"
    out_p.parent.mkdir(parents=True, exist_ok=True)
    out_p.write_text(json.dumps(rec, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return _emit(True, "voice.approve_sample", {"file": "gates/G3.sample.json", "hash": rec["hash"]}, args.json)


def cmd_review_submit(ep: Path, args: argparse.Namespace) -> int:
    rev_dir = ep / "qa" / "blind_review"
    rev_dir.mkdir(parents=True, exist_ok=True)
    rf = rev_dir / f"rev_{args.reviewer}.jsonl"
    nine_keys = [
        "cylindrical_head_catalog_outfit",
        "sharp_surfacegui_face_yaw",
        "zero_camera_occlusion",
        "feet_grounded",
        "living_town_depth",
        "future_shadow_and_camfill",
        "muted_rule_readability",
        "upright_tag_no_bleed",
        "beat_continuity",
    ]
    checks = {k: bool(args.all_9_ok and args.verdict == "pass") for k in nine_keys}
    if args.checks_json:
        checks.update(json.loads(args.checks_json))
    shot_ids = [str(s) for s in (args.shot if isinstance(args.shot, list) else [args.shot])]
    last_rec = {}
    with rf.open("a", encoding="utf-8") as f:
        for sid in shot_ids:
            rec = {
                "timestamp": _utc_now(),
                "reviewer_id": args.reviewer,
                "shot_id": sid,
                "verdict": args.verdict,
                "checks": checks,
                "notes": args.notes or "",
            }
            f.write(json.dumps(rec, ensure_ascii=False) + "\n")
            last_rec = rec

    sum_dir = ep / "qa" / "review"
    sum_dir.mkdir(parents=True, exist_ok=True)
    (sum_dir / f"latest_{args.reviewer}.json").write_text(json.dumps(last_rec, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return _emit(True, "review.submit", {"file": str(rf.relative_to(ep).as_posix()), "count": len(shot_ids), "verdict": args.verdict}, args.json)


def cmd_ci(ep: Path, args: argparse.Namespace) -> int:
    d = args.domain
    if d == "brief":
        res = L.lint_brief(ep)
    elif d == "script":
        res = L.lint_script(ep)
    elif d == "voice":
        res = L.lint_voice(ep)
    elif d == "world":
        res = L.lint_world(ep)
    elif d == "shots":
        res = L.lint_shots(ep)
    elif d == "audio":
        res = L.lint_audio(ep)
    elif d == "deliver":
        res = L.lint_deliver(ep)
    elif d == "log":
        res = L.lint_logs(ep, args.stage or "G1", args.role)
    else:
        return _emit(False, f"ci.{d}", {"error": f"Unknown domain {d}"}, args.json)
    return _emit(bool(res.get("ok")), f"ci.{d}", res, args.json)


def cmd_gate(ep: Path, args: argparse.Namespace) -> int:
    gate = args.gate.upper()
    if args.action == "check":
        res = L.check_gate(ep, gate, for_pass=False)
        return _emit(bool(res["ok"]), f"gate.check.{gate}", res, args.json)

    actor = str(args.actor or "").strip()
    if not actor:
        return _emit(False, f"gate.pass.{gate}", {"error": "Non-empty --actor <orchestrator_id> is required."}, args.json)

    os.environ["RBV_CLI_VERIFIED"] = "1"
    res = L.check_gate(ep, gate, for_pass=True, orchestrator_id=actor)
    if not res["ok"]:
        return _emit(False, f"gate.pass.{gate}", res, args.json)

    gdir = ep / "gates"
    gdir.mkdir(parents=True, exist_ok=True)
    glog = gdir / "log.jsonl"
    prev_hash = "0" * 64
    if glog.is_file():
        lines = [ln.strip() for ln in glog.read_text(encoding="utf-8-sig").splitlines() if ln.strip()]
        if lines:
            prev_hash = json.loads(lines[-1]).get("hash", prev_hash)
    entry = {
        "timestamp": _utc_now(),
        "gate": gate,
        "status": "pass",
        "orchestrator_id": actor,
        "prev_hash": prev_hash,
    }
    entry["hash"] = L.sha256_str(json.dumps(entry, sort_keys=True, ensure_ascii=False))
    with glog.open("a", encoding="utf-8") as f:
        f.write(json.dumps(entry, ensure_ascii=False) + "\n")
    return _emit(True, f"gate.pass.{gate}", {"gate": gate, "hash": entry["hash"], "orchestrator_id": actor}, args.json)


def main() -> int:
    p = argparse.ArgumentParser(description="roblox-video-skills unified CLI", allow_abbrev=False)
    sub = p.add_subparsers(dest="sub", required=True)

    ps = sub.add_parser("status")
    ps.add_argument("--json", action="store_true", default=True)

    pd = sub.add_parser("doctor")
    pd.add_argument("--stage", default=None)
    pd.add_argument("--json", action="store_true", default=True)

    pl = sub.add_parser("log")
    pl.add_argument("action", choices=["init", "step", "complete"])
    pl.add_argument("--role", required=True, choices=["executor", "reviewer", "orchestrator"])
    pl.add_argument("--actor", required=True)
    pl.add_argument("--stage", required=True)
    pl.add_argument("--note", default="")
    pl.add_argument("--inputs", nargs="*", default=[])
    pl.add_argument("--outputs", nargs="*", default=[])
    pl.add_argument("--json", action="store_true", default=True)

    pc = sub.add_parser("ci")
    pc.add_argument("domain", choices=["brief", "script", "voice", "world", "shots", "audio", "deliver", "log"])
    pc.add_argument("--stage", default="G1")
    pc.add_argument("--role", default="all", choices=["all", "executor", "reviewer"])
    pc.add_argument("--json", action="store_true", default=True)

    pv = sub.add_parser("voice")
    pv_sub = pv.add_subparsers(dest="voice_action", required=True)
    pva = pv_sub.add_parser("approve-sample")
    pva.add_argument("--actor", default="orchestrator-main")
    pva.add_argument("--quote", required=True)
    pva.add_argument("--json", action="store_true", default=True)

    pr = sub.add_parser("review")
    pr_sub = pr.add_subparsers(dest="rev_action", required=True)
    prs = pr_sub.add_parser("submit")
    prs.add_argument("--reviewer", required=True)
    prs.add_argument("--shot", nargs="+", required=True)
    prs.add_argument("--verdict", required=True, choices=["pass", "fail"])
    prs.add_argument("--all-9-ok", action="store_true")
    prs.add_argument("--checks-json", default=None)
    prs.add_argument("--notes", default="")
    prs.add_argument("--json", action="store_true", default=True)

    pg = sub.add_parser("gate")
    pg.add_argument("action", choices=["check", "pass"])
    pg.add_argument("gate")
    pg.add_argument("--actor", default="orchestrator-main")
    pg.add_argument("--json", action="store_true", default=True)

    args = p.parse_args()
    ep = _find_ep_root()
    if args.sub == "status":
        return cmd_status(ep, args.json)
    if args.sub == "doctor":
        return cmd_doctor(ep, args.json)
    if args.sub == "log":
        return cmd_log(ep, args)
    if args.sub == "ci":
        return cmd_ci(ep, args)
    if args.sub == "voice":
        return cmd_voice_approve_sample(ep, args)
    if args.sub == "review":
        return cmd_review_submit(ep, args)
    if args.sub == "gate":
        return cmd_gate(ep, args)
    return 1


if __name__ == "__main__":
    sys.exit(main())
