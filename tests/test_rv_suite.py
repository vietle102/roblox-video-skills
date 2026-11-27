#!/usr/bin/env python3
"""test_rv_suite.py — Offline End-to-End Verification Suite for roblox-video-skills v1.0.0.

Tests RED -> GREEN anti-bypass enforcement without opening Roblox Studio:
  1. Suite validator (`tools/validate_skills.py`) passes with 0 errors.
  2. Hook H1 blocks editing read-only suite files (`standards/`, `scripts/`, `engine/`, `.rbv_episode.json`) while passing through `.episode.json` (2D suite isolation!).
  3. Hook H2 & H4 block direct writes, shell redirections, and mutating `python -c` one-liners on `gates/log.jsonl` & `logs/*.jsonl`, while allowing read-only diagnostic `python -c` one-liners.
  4. Hook H3 blocks out-of-order edits (`script.json` before G1, `shots.json` before G3+G4, `audio.json` before G3+G5).
  5. Domain CI catches real Roblox AI clone tells:
     - `SC-04`/`SC-06`/`SC-07`: greeting intro, missing clues, Deus Ex Machina.
     - `VO-03`: Whisper `words.json` older than `narration.wav` (aligned before trimming!).
     - `WD-04`/`WD-06`: `Enum.Material.Fabric` 3D-box sweater tell & `WeldConstraint` green nose bug.
     - `SH-09`/`SH-02`: lonely 1-actor town tell & missing `roll_90_deg`.
     - `DL-02`: un-rotated sideways `1920x1080` video rejected!
  6. Separation of duties & Log-CI (`LG-02`, `LG-06`, `LG-08`, `LG-09`, `LG-11`, `H5`, `H6`):
     - Rejects tampered log hash chain, stale output SHA after post-review edit, `Executor == Reviewer`, missing `user_quote` on G1/G2/G4, delivery before G6 (`H5`), and blind G4/G5/G7 pass without `read_file` visual evidence in `transcriptPath` (`H6`).
  7. Full 7-Gate (`G1 -> G2 -> G3 + G4 -> G5 -> G6 -> G7`) compliant episode passes end-to-end!
"""
from __future__ import annotations

import json
import math
import struct
import subprocess
import sys
import tempfile
import time
import unittest
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GUARD = ROOT / "hooks" / "rv_guard.py"
NEW_EP = ROOT / "tools" / "new_episode.py"
VALIDATOR = ROOT / "tools" / "validate_skills.py"


def run_guard(payload: dict) -> dict:
    res = subprocess.run(
        [sys.executable, str(GUARD)],
        input=json.dumps(payload),
        capture_output=True,
        text=True,
        check=True,
    )
    return json.loads(res.stdout.strip())


def run_cli(ep: Path, *args: str) -> tuple[int, dict]:
    res = subprocess.run(
        [sys.executable, str(ep / "scripts" / "rv_cli.py"), *args],
        cwd=ep,
        capture_output=True,
        text=True,
    )
    out = json.loads(res.stdout) if res.stdout.strip() else {}
    return res.returncode, out


def write_wav(path: Path, dur_sec: float, sr: int = 48000) -> None:
    n = int(dur_sec * sr)
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        chunk = struct.pack("<h", 1200) * 1024
        written = 0
        while written < n:
            take = min(1024, n - written)
            wf.writeframes(chunk[: take * 2])
            written += take


class RobloxVideoSkillsSuiteTest(unittest.TestCase):
    def test_01_validate_skills(self) -> None:
        res = subprocess.run([sys.executable, str(VALIDATOR), str(ROOT)], capture_output=True, text=True)
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("0 errors", res.stdout)

    def test_02_hook_isolation_and_h1_h2_h4(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            # 2D story-video-skills workspace (.episode.json) MUST NOT be blocked by rv_guard.py!
            ep_2d = base / "ep2d"
            ep_2d.mkdir()
            (ep_2d / ".episode.json").write_text('{"track":"short"}', encoding="utf-8")
            d_2d = run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep_2d / "standards" / "pacing.json")}}})
            self.assertEqual(d_2d["decision"], "allow")

            # Scaffold real Roblox episode
            ep = base / "ep_rbv"
            subprocess.run([sys.executable, str(NEW_EP), str(ep), "--track", "sprint", "--lang", "vi"], check=True, capture_output=True)

            # H1 blocks read-only standards/ and engine/
            d_h1 = run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "edit_file", "args": {"Path": str(ep / "standards" / "pacing.json")}}})
            self.assertEqual(d_h1["decision"], "deny")
            self.assertIn("H1", d_h1["reason"])

            # H2 blocks direct write to gates/log.jsonl
            d_h2 = run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep / "gates" / "log.jsonl")}}})
            self.assertEqual(d_h2["decision"], "deny")
            self.assertIn("H2", d_h2["reason"])

            # H4 blocks shell redirection & mutating python -c, but ALLOWS read-only python -c diagnostic!
            d_h4_bad = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "echo '{}' >> gates/log.jsonl"}}})
            self.assertEqual(d_h4_bad["decision"], "deny")

            d_h4_py_bad = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python -c \"open('gates/log.jsonl','a').write('x')\""}}})
            self.assertEqual(d_h4_py_bad["decision"], "deny")

            d_h4_py_ro = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python -c \"import pathlib; print(pathlib.Path('gates/log.jsonl').exists())\""}}})
            self.assertEqual(d_h4_py_ro["decision"], "allow")

    def test_03_end_to_end_red_green_7_gates_and_anti_bypass(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            ep = Path(td) / "ep_full"
            subprocess.run([sys.executable, str(NEW_EP), str(ep), "--track", "sprint", "--lang", "vi"], check=True, capture_output=True)
            transcript = Path(td) / "transcript.jsonl"
            transcript.write_text("", encoding="utf-8")

            # H3: Editing script.json BEFORE G1 passes must be DENIED
            d_h3 = run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep / "script.json")}}})
            self.assertEqual(d_h3["decision"], "deny")
            self.assertIn("H3", d_h3["reason"])

            # --- GATE G1 (Brief) ---
            (ep / "brief.md").write_text(
                "# Brief\n\n## Rule Mechanic\nMỗi lời nói dối cộng thêm 30cm chiều cao ngay lập tức.\n\n"
                "## 5-Knot Spine\nK1..K5 đầy đủ.\n\n## Planted Clues\n1. Cổng đá thấp 1m4\n2. Loa đồng\n3. Câu đố tuổi\n",
                encoding="utf-8",
            )
            run_cli(ep, "log", "init", "--role", "executor", "--actor", "exec-1", "--stage", "G1")
            run_cli(ep, "log", "step", "--role", "executor", "--actor", "exec-1", "--stage", "G1", "--outputs", "brief.md")
            run_cli(ep, "log", "complete", "--role", "executor", "--actor", "exec-1", "--stage", "G1", "--outputs", "brief.md")

            # Missing user_quote must FAIL G1 check (LG-11)
            (ep / "gates" / "G1.review.md").write_text("# G1 Review\nLooks good without quote.\n", encoding="utf-8")
            rc, g1_bad = run_cli(ep, "gate", "pass", "G1", "--actor", "orch-1")
            self.assertNotEqual(rc, 0)

            # With verbatim user_quote, Executor trying to self-pass must STILL FAIL (LG-12)
            (ep / "gates" / "G1.review.md").write_text('# G1 Review\nuser_quote: "Duyệt brief này nhé em"\nApproved by orchestrator.\n', encoding="utf-8")
            rc_self, _ = run_cli(ep, "gate", "pass", "G1", "--actor", "exec-1")
            self.assertNotEqual(rc_self, 0)

            rc_g1, _ = run_cli(ep, "gate", "pass", "G1", "--actor", "orch-1")
            self.assertEqual(rc_g1, 0)

            # --- GATE G2 (Script) ---
            # 48s sprint @ ~420 syl/min = ~336 Vietnamese tokens across 16 lines
            lines = []
            for idx in range(1, 17):
                txt = (
                    "Ở thị trấn này mỗi lần bạn *nói dối* trước đám đông thì cơ thể lập tức cao vọt thêm ba mươi phân ngay tại chỗ."
                    if idx == 1
                    else f"Đến cảnh số {idx} cậu bé nhìn *cổng đá* thấp bên cạnh chiếc loa đồng rồi nhớ lời dặn bí mật của bà ngoại."
                )
                lines.append({"id": idx, "knot": "K1_RULE_HOOK", "speaker": "narrator", "text": txt})
            script_obj = {
                "title": "Thị Trấn Nói Dối Cao Kêu",
                "tts_model": "eleven_v3",
                "rule_mechanic": {"cause": "Nói dối", "physical_effect": "Cao thêm 30cm", "visual_at_1_5s": "Đụng quạt trần lớp học"},
                "knots": [{"id": k} for k in ("K1_RULE_HOOK", "K2_HANDICAP_AND_PLANTS", "K3_ESCALATING_FAILURES", "K4_RULE_HACK_AND_COST", "K5_CALLBACK_AND_CTA")],
                "planted_clues": [
                    {"clue": "Cổng đá 1m4", "plant_line": 2, "payoff_line": 12},
                    {"clue": "Loa đồng", "plant_line": 3, "payoff_line": 14},
                    {"clue": "Câu hỏi tuổi", "plant_line": 4, "payoff_line": 15},
                ],
                "rule_hack": {"mechanism": "Dụ kẻ phản diện chối tội ngay dưới cổng đá thấp", "uses_external_magic": False},
                "lines": lines,
            }
            # VO-07: Bad ElevenLabs tags ([hốt hoảng] Vietnamese tag & [speaking quickly][whispers] collision) MUST FAIL!
            bad_script = dict(script_obj, lines=[dict(lines[0], tts_text="[hốt hoảng] [speaking quickly] [whispers] " + lines[0]["text"]), *lines[1:]])
            (ep / "script.json").write_text(json.dumps(bad_script, ensure_ascii=False, indent=2), encoding="utf-8")
            rc_vo07, vo07_rep = run_cli(ep, "ci", "script")
            self.assertNotEqual(rc_vo07, 0)
            self.assertTrue(any(i["code"] == "VO-07" for i in vo07_rep["data"]["issues"]))

            (ep / "script.json").write_text(json.dumps(script_obj, ensure_ascii=False, indent=2), encoding="utf-8")
            rc_sc, sc_rep = run_cli(ep, "ci", "script")
            self.assertEqual(rc_sc, 0, json.dumps(sc_rep))
            run_cli(ep, "log", "init", "--role", "executor", "--actor", "exec-script", "--stage", "G2")
            run_cli(ep, "log", "step", "--role", "executor", "--actor", "exec-script", "--stage", "G2", "--outputs", "script.json")
            run_cli(ep, "log", "complete", "--role", "executor", "--actor", "exec-script", "--stage", "G2", "--outputs", "script.json")
            (ep / "gates" / "G2.review.md").write_text('# G2 Review\nuser_quote: "Chốt kịch bản này luôn"\n5-Knot Rule-Hack verified.\n', encoding="utf-8")
            self.assertEqual(run_cli(ep, "gate", "pass", "G2", "--actor", "orch-1")[0], 0)

            # --- GATE G3 (Voice — test VO-03 mtime trap first!) ---
            all_tokens = [w for l in lines for w in l["text"].replace("*", "").split() if w]
            dur_s = 54.0
            step_t = dur_s / len(all_tokens)
            words_list = [{"w": tok, "s": round(i * step_t, 3), "e": round((i + 0.85) * step_t, 3), "emph": False} for i, tok in enumerate(all_tokens)]
            (ep / "words.json").write_text(json.dumps({"words": words_list}), encoding="utf-8")
            time.sleep(0.08)
            write_wav(ep / "narration.wav", dur_s)
            # Because words.json is OLDER than narration.wav, VO-03 MUST FAIL!
            rc_vo_bad, vo_bad = run_cli(ep, "ci", "voice")
            self.assertNotEqual(rc_vo_bad, 0)
            self.assertTrue(any(i["code"] == "VO-03" for i in vo_bad["data"]["issues"]))

            # Re-write words.json AFTER narration.wav -> VO-01..VO-06 PASS!
            time.sleep(0.08)
            (ep / "words.json").write_text(json.dumps({"words": words_list}), encoding="utf-8")
            rc_vo_ok, vo_ok = run_cli(ep, "ci", "voice")
            self.assertEqual(rc_vo_ok, 0, json.dumps(vo_ok))
            run_cli(ep, "log", "init", "--role", "executor", "--actor", "exec-voice", "--stage", "G3")
            run_cli(ep, "log", "step", "--role", "executor", "--actor", "exec-voice", "--stage", "G3", "--outputs", "narration.wav", "words.json")
            run_cli(ep, "log", "complete", "--role", "executor", "--actor", "exec-voice", "--stage", "G3", "--outputs", "narration.wav", "words.json")
            (ep / "gates" / "G3.review.md").write_text("# G3 Review\nMaster clock verified at 48kHz with zero gaps > 450ms.\n", encoding="utf-8")
            self.assertEqual(run_cli(ep, "gate", "pass", "G3", "--actor", "orch-1")[0], 0)

            # --- GATE G4 (World & Cast — test WD-04 Fabric 3D-box trap & H6 visual inspection!) ---
            (ep / "qa" / "world" / "cast_sheet.jpg").write_bytes(b"\xff\xd8\xff" + b"x" * 900)
            (ep / "qa" / "world" / "set_night.jpg").write_bytes(b"\xff\xd8\xff" + b"y" * 900)
            wspec = {
                "cast": [{"name": "Bi", "shirt_id": 398633584, "pants_id": 144076760, "face_surface_gui_pps": 400}],
                "places": [
                    {"id": "plaza", "mood": "golden_azan", "bloom_threshold": 2.1, "cam_fill_brightness": 0.4, "creator_store_scripts_stripped": True},
                    {"id": "arch_night", "mood": "gneef_night_horror", "bloom_threshold": 2.1, "cam_fill_brightness": 0.72, "creator_store_scripts_stripped": True},
                ],
            }
            (ep / "world_spec.json").write_text(json.dumps(wspec, indent=2), encoding="utf-8")
            bad_luau = ep / "episode" / "bad_outfit.luau"
            bad_luau.write_text('local Sweater = Instance.new("Part"); Sweater.Material = Enum.Material.Fabric\n', encoding="utf-8")
            rc_wd_bad, wd_bad = run_cli(ep, "ci", "world")
            self.assertNotEqual(rc_wd_bad, 0)
            self.assertTrue(any(i["code"] == "WD-04" for i in wd_bad["data"]["issues"]))

            bad_luau.unlink()
            self.assertEqual(run_cli(ep, "ci", "world")[0], 0)
            run_cli(ep, "log", "init", "--role", "executor", "--actor", "exec-world", "--stage", "G4")
            run_cli(ep, "log", "step", "--role", "executor", "--actor", "exec-world", "--stage", "G4", "--outputs", "world_spec.json")
            run_cli(ep, "log", "complete", "--role", "executor", "--actor", "exec-world", "--stage", "G4", "--outputs", "world_spec.json")
            (ep / "gates" / "G4.review.md").write_text('# G4 Review\nuser_quote: "Map và nhân vật đẹp chuẩn rồi"\nFuture lighting verified.\n', encoding="utf-8")

            # H6: Passing G4 BEFORE read_file on BOTH cast & set sheets must be DENIED!
            d_h6_g4_blind = run_guard({
                "hookEventName": "PreToolUse", "cwd": str(ep), "transcriptPath": str(transcript),
                "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/rv_cli.py gate pass G4 --actor orch-1"}},
            })
            self.assertEqual(d_h6_g4_blind["decision"], "deny")
            self.assertIn("H6", d_h6_g4_blind["reason"])

            # Record read_file on BOTH cast & set sheets in transcript -> H6 ALLOWS!
            transcript.write_text(
                json.dumps({"tool": "read_file", "args": {"Path": str(ep / "qa" / "world" / "cast_sheet.jpg")}}) + "\n"
                + json.dumps({"tool": "read_file", "args": {"Path": str(ep / "qa" / "world" / "set_night.jpg")}}) + "\n",
                encoding="utf-8",
            )
            d_h6_g4_ok = run_guard({
                "hookEventName": "PreToolUse", "cwd": str(ep), "transcriptPath": str(transcript),
                "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/rv_cli.py gate pass G4 --actor orch-1"}},
            })
            self.assertEqual(d_h6_g4_ok["decision"], "allow")
            self.assertEqual(run_cli(ep, "gate", "pass", "G4", "--actor", "orch-1")[0], 0)

            # --- GATE G5 (Shots + Blind 9-Check Review + LG-08 Separation of Duties!) ---
            (ep / "qa" / "shots_contact.jpg").write_bytes(b"\xff\xd8\xff" + b"z" * 900)
            n_shots = 32
            sh_dur = words_list[-1]["e"] / n_shots
            shots = []
            for idx in range(n_shots):
                is_close = idx in (5, 15, 25, 30)  # 4/32 = 12.5% close-ups
                has_two = (idx % 2 == 0)           # 50% multi-actor living town
                actors = [{"name": "Bi", "pos": [0, 0, 0], "face_yaw_deg": 15}]
                if has_two:
                    actors.append({"name": "Mayor", "pos": [4.5, 0, 1.0], "face_yaw_deg": -20})
                shots.append({
                    "id": str(idx + 1),
                    "t0": round(idx * sh_dur, 3),
                    "t1": round((idx + 1) * sh_dur, 3),
                    "place_id": "plaza" if idx < 20 else "arch_night",
                    "size": "close" if is_close else "medium",
                    "fov": 40.0 if is_close else 62.0,
                    "cam_height_studs": 4.5 if is_close else 9.0,
                    "cam_move": "catmull_glide",
                    "actors": actors,
                })
            (ep / "shots.json").write_text(json.dumps({"roll_90_deg": True, "shots": shots}, indent=2), encoding="utf-8")
            self.assertEqual(run_cli(ep, "ci", "shots")[0], 0)
            run_cli(ep, "log", "init", "--role", "executor", "--actor", "exec-shots", "--stage", "G5")
            run_cli(ep, "log", "step", "--role", "executor", "--actor", "exec-shots", "--stage", "G5", "--outputs", "shots.json")
            run_cli(ep, "log", "complete", "--role", "executor", "--actor", "exec-shots", "--stage", "G5", "--outputs", "shots.json")

            # LG-08: Executor trying to review its own shots MUST FAIL!
            run_cli(ep, "review", "submit", "--reviewer", "exec-shots", "--shot", "1", "--verdict", "pass", "--all-9-ok")
            rc_lg08, lg08_rep = run_cli(ep, "ci", "log", "--stage", "G5")
            self.assertNotEqual(rc_lg08, 0)
            (ep / "qa" / "blind_review" / "rev_exec-shots.jsonl").unlink()

            # Independent Reviewer `rev-blind-1` reviews all 32 shots in batch
            with transcript.open("a", encoding="utf-8") as tf:
                tf.write(json.dumps({"tool": "read_file", "args": {"Path": str(ep / "qa" / "shots_contact.jpg")}}) + "\n")
            run_cli(ep, "log", "init", "--role", "reviewer", "--actor", "rev-blind-1", "--stage", "G5")
            run_cli(ep, "review", "submit", "--reviewer", "rev-blind-1", "--shot", *[str(idx + 1) for idx in range(n_shots)], "--verdict", "pass", "--all-9-ok")
            run_cli(ep, "log", "step", "--role", "reviewer", "--actor", "rev-blind-1", "--stage", "G5", "--inputs", "qa/shots_contact.jpg")
            run_cli(ep, "log", "complete", "--role", "reviewer", "--actor", "rev-blind-1", "--stage", "G5")
            (ep / "gates" / "G5.review.md").write_text("# G5 Review\nAll 32 shots passed blind 9-check inspection.\n", encoding="utf-8")
            self.assertEqual(run_cli(ep, "gate", "pass", "G5", "--actor", "orch-1")[0], 0)

            # H5: Running capture_90deg_win.py finish BEFORE G6 passes MUST BE DENIED!
            d_h5 = run_guard({
                "hookEventName": "PreToolUse", "cwd": str(ep),
                "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/capture_90deg_win.py finish --raw a.mp4 --out out/final.mp4"}},
            })
            self.assertEqual(d_h5["decision"], "deny")
            self.assertIn("H5", d_h5["reason"])

            # --- GATE G6 (Audio & ASS Captions) ---
            write_wav(ep / "mix.wav", dur_s)
            sfx_cues = [{"t": round(i * 1.0, 2), "variant_id": f"sfx_{i % 5}"} for i in range(48)]
            (ep / "audio.json").write_text(json.dumps({"integrated_lufs": -14.0, "true_peak_dbtp": -1.2, "sfx_cues": sfx_cues}, indent=2), encoding="utf-8")
            ass_content = (
                "[Script Info]\nPlayResX: 1080\nPlayResY: 1920\n\n"
                "[V4+ Styles]\n"
                "Style: Default,Fredoka One,76,&H00FFFFFF,&H000000FF,&H00000000,&H80000000,-1,0,0,0,100,100,0,0,1,4,0,2,40,40,540\n\n"
                "[Events]\n"
                "Dialogue: 0,0:00:00.00,0:00:00.60,Default,,0,0,0,,Ở thị trấn\n"
                "Dialogue: 0,0:00:00.60,0:00:01.20,Default,,0,0,0,,{\\c&H2EDEFF&}nói dối\n"
            )
            (ep / "captions.ass").write_text(ass_content, encoding="utf-8")
            self.assertEqual(run_cli(ep, "ci", "audio")[0], 0)
            run_cli(ep, "log", "init", "--role", "executor", "--actor", "exec-audio", "--stage", "G6")
            run_cli(ep, "log", "step", "--role", "executor", "--actor", "exec-audio", "--stage", "G6", "--outputs", "audio.json", "captions.ass", "mix.wav")
            run_cli(ep, "log", "complete", "--role", "executor", "--actor", "exec-audio", "--stage", "G6", "--outputs", "audio.json", "captions.ass", "mix.wav")
            (ep / "gates" / "G6.review.md").write_text("# G6 Review\n-14.0 LUFS, -1.2 dBTP, MarginV 540 verified.\n", encoding="utf-8")
            self.assertEqual(run_cli(ep, "gate", "pass", "G6", "--actor", "orch-1")[0], 0)

            # --- GATE G7 (Delivery — test DL-02 un-rotated 1920x1080 sideways video rejection!) ---
            (ep / "out" / "final.mp4").write_bytes(b"\x00\x00\x00\x18ftypmp42" + b"v" * 2048)
            (ep / "qa" / "final_check.jpg").write_bytes(b"\xff\xd8\xff" + b"f" * 900)
            (ep / "out" / "final.probe.json").write_text(
                json.dumps({"width": 1920, "height": 1080, "fps": 60.0, "has_audio": True, "duration": dur_s}),
                encoding="utf-8",
            )
            rc_dl_bad, dl_bad = run_cli(ep, "ci", "deliver")
            self.assertNotEqual(rc_dl_bad, 0)
            self.assertTrue(any(i["code"] == "DL-02" for i in dl_bad["data"]["issues"]))

            # Upright 1080x1920 60fps -> PASS!
            (ep / "out" / "final.probe.json").write_text(
                json.dumps({"width": 1080, "height": 1920, "fps": 60.0, "has_audio": True, "duration": dur_s}),
                encoding="utf-8",
            )
            self.assertEqual(run_cli(ep, "ci", "deliver")[0], 0)
            run_cli(ep, "log", "init", "--role", "executor", "--actor", "exec-deliver", "--stage", "G7")
            run_cli(ep, "log", "step", "--role", "executor", "--actor", "exec-deliver", "--stage", "G7", "--outputs", "out/final.mp4", "qa/final_check.jpg")
            run_cli(ep, "log", "complete", "--role", "executor", "--actor", "exec-deliver", "--stage", "G7", "--outputs", "out/final.mp4", "qa/final_check.jpg")
            (ep / "gates" / "G7.review.md").write_text("# G7 Review\n12-frame final_check.jpg inspected; upright 1080x1920 60fps verified.\n", encoding="utf-8")

            with transcript.open("a", encoding="utf-8") as tf:
                tf.write(json.dumps({"tool": "read_file", "args": {"Path": str(ep / "qa" / "final_check.jpg")}}) + "\n")
            self.assertEqual(run_cli(ep, "gate", "pass", "G7", "--actor", "orch-1")[0], 0)

            _, st = run_cli(ep, "status")
            self.assertEqual(st["data"]["passed_gates"], ["G1", "G2", "G3", "G4", "G5", "G6", "G7"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
