#!/usr/bin/env python3
"""test_rv_suite.py — Offline End-to-End Verification Suite for roblox-video-skills v1.1.0.

Tests RED -> GREEN anti-bypass & ElevenLabs credit-protection enforcement without opening Roblox Studio:
  1. Suite validator (`tools/validate_skills.py`) passes with 0 errors across all 7 skills & 62 lint rules.
  2. Hook H1/H2/H4 isolation & log tamper protection (including `gates/G3.sample.json`).
  3. Voice-First Lock (`H3`) & ElevenLabs Credit Guard (`H7`, `SC-11`, `VO-07`, `VO-08`):
     - `SC-11` blocks monolithic 1-block scripts & missing `qa/tts_preview.md`; passes sweet-spot `tts_blocks` + `--mode preview` (0 credits).
     - `H7` blocks raw `api.elevenlabs.io` bypasses, blocks `--mode sample` before `G2`, and blocks `--mode remaining|block` before `rv_cli.py voice approve-sample`.
     - `H3` blocks editing Roblox Studio `world_spec.json` / `episode/*.luau` BEFORE `G3` (Voice) passes!
     - `VO-08` enforces 1-sentence sample approval (`gates/G3.sample.json`) + per-block manifest (`qa/voice_blocks_manifest.json`), and `G3` requires `user_quote`.
  4. Full linear 7-Gate (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`) compliant episode passes end-to-end!
"""
from __future__ import annotations

import json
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

    def test_02_hook_isolation_and_h1_h2_h4_h7(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            ep_2d = base / "ep2d"
            ep_2d.mkdir()
            (ep_2d / ".episode.json").write_text('{"track":"short"}', encoding="utf-8")
            d_2d = run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep_2d / "standards" / "pacing.json")}}})
            self.assertEqual(d_2d["decision"], "allow")

            ep = base / "ep_rbv"
            subprocess.run([sys.executable, str(NEW_EP), str(ep), "--track", "sprint", "--lang", "vi"], check=True, capture_output=True)

            # H1 blocks read-only standards/
            d_h1 = run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "edit_file", "args": {"Path": str(ep / "standards" / "pacing.json")}}})
            self.assertEqual(d_h1["decision"], "deny")
            self.assertIn("H1", d_h1["reason"])

            # H2 blocks direct write to gates/G3.sample.json (cannot forge sample approval!)
            d_h2 = run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep / "gates" / "G3.sample.json")}}})
            self.assertEqual(d_h2["decision"], "deny")
            self.assertIn("H2", d_h2["reason"])

            # H4 blocks shell redirection to gates/G3.sample.json, allows read-only python -c diagnostic
            d_h4_bad = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "echo '{}' > gates/G3.sample.json"}}})
            self.assertEqual(d_h4_bad["decision"], "deny")

            d_h4_py_ro = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python -c \"import pathlib; print(pathlib.Path('gates/log.jsonl').exists())\""}}})
            self.assertEqual(d_h4_py_ro["decision"], "allow")

            # H7 blocks raw curl to api.elevenlabs.io AND blocks --mode sample before G2, while allowing 0-credit --mode preview!
            d_h7_raw = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "curl -X POST https://api.elevenlabs.io/v1/text-to-speech/abc"}}})
            self.assertEqual(d_h7_raw["decision"], "deny")
            self.assertIn("H7", d_h7_raw["reason"])

            d_h7_prev = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/elevenlabs_tts.py --mode preview --script script.json"}}})
            self.assertEqual(d_h7_prev["decision"], "allow")

            d_h7_pre_g2 = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/elevenlabs_tts.py --mode sample --voice-id v1"}}})
            self.assertEqual(d_h7_pre_g2["decision"], "deny")
            self.assertIn("H7", d_h7_pre_g2["reason"])

    def test_03_end_to_end_voice_first_7_gates_and_credit_guards(self) -> None:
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
            (ep / "gates" / "G1.review.md").write_text('# G1 Review\nuser_quote: "Duyệt brief này nhé em"\nApproved.\n', encoding="utf-8")
            self.assertEqual(run_cli(ep, "gate", "pass", "G1", "--actor", "orch-1")[0], 0)

            # H3 Voice-First Lock: Even AFTER G1 passes, editing world_spec.json BEFORE G3 (Voice) passes MUST BE DENIED!
            d_h3_world_early = run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep / "world_spec.json")}}})
            self.assertEqual(d_h3_world_early["decision"], "deny")
            self.assertIn("G3", d_h3_world_early["reason"])

            # --- GATE G2 (Segmented Script + [tags] + 0-Credit Preview) ---
            lines = []
            for idx in range(1, 17):
                txt = (
                    "Ở thị trấn này mỗi lần bạn *nói dối* trước đám đông thì cơ thể lập tức cao vọt thêm ba mươi phân."
                    if idx == 1
                    else f"Đến cảnh số {idx} cậu bé nhìn *cổng đá* thấp bên cạnh chiếc loa đồng rồi nhớ lời dặn của bà."
                )
                lines.append({"id": idx, "knot": "K1_RULE_HOOK", "speaker": "narrator", "text": txt})

            # Build 8 sweet-spot tts_blocks (~195 chars each, 2 lines per block, with clean English [tags])
            tts_blocks = []
            tag_cycle = ["[matter-of-fact]", "[curious]", "[tense]", "[ominous]", "[whispers]", "[serious]", "[amused]", "[deadpan]"]
            for b_idx in range(8):
                l1, l2 = lines[b_idx * 2], lines[b_idx * 2 + 1]
                clean_pair = f"{l1['text'].replace('*', '')}. {l2['text'].replace('*', '')}."
                tts_blocks.append({
                    "id": f"B{b_idx + 1:02d}",
                    "speaker": "narrator",
                    "line_ids": [l1["id"], l2["id"]],
                    "tts_text": f"{tag_cycle[b_idx]} {clean_pair}",
                })

            script_obj = {
                "title": "Thị Trấn Nói Dối Cao Kêu",
                "tts_provider": "elevenlabs",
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

            # RED 1: Missing tts_blocks + missing qa/tts_preview.md MUST FAIL SC-11!
            (ep / "script.json").write_text(json.dumps(script_obj, ensure_ascii=False, indent=2), encoding="utf-8")
            rc_no_blk, rep_no_blk = run_cli(ep, "ci", "script")
            self.assertNotEqual(rc_no_blk, 0)
            self.assertTrue(any(i["code"] == "SC-11" for i in rep_no_blk["data"]["issues"]))

            # RED 2: Bad Vietnamese tag [hốt hoảng] & [speaking quickly][whispers] collision MUST FAIL VO-07!
            bad_blk = [dict(tts_blocks[0], tts_text="[hốt hoảng] [speaking quickly] [whispers] " + tts_blocks[0]["tts_text"]), *tts_blocks[1:]]
            (ep / "script.json").write_text(json.dumps(dict(script_obj, tts_blocks=bad_blk), ensure_ascii=False, indent=2), encoding="utf-8")
            rc_vo07, rep_vo07 = run_cli(ep, "ci", "script")
            self.assertNotEqual(rc_vo07, 0)
            self.assertTrue(any(i["code"] == "VO-07" for i in rep_vo07["data"]["issues"]))

            # GREEN G2: Write sweet-spot tts_blocks + run 0-credit `--mode preview` -> generates qa/tts_preview.md!
            script_obj["tts_blocks"] = tts_blocks
            (ep / "script.json").write_text(json.dumps(script_obj, ensure_ascii=False, indent=2), encoding="utf-8")
            time.sleep(0.05)
            prev_res = subprocess.run(
                [sys.executable, str(ep / "scripts" / "elevenlabs_tts.py"), "--mode", "preview", "--script", str(ep / "script.json"), "--preset", "v3_storyteller"],
                cwd=ep, capture_output=True, text=True, check=True,
            )
            prev_json = json.loads(prev_res.stdout)
            self.assertEqual(prev_json["credits_spent"], 0)
            self.assertEqual(prev_json["block_count"], 8)
            self.assertLessEqual(prev_json["sample_chars"], 180)
            self.assertTrue((ep / "qa" / "tts_preview.md").is_file())

            rc_sc, sc_rep = run_cli(ep, "ci", "script")
            self.assertEqual(rc_sc, 0, json.dumps(sc_rep))
            run_cli(ep, "log", "init", "--role", "executor", "--actor", "exec-script", "--stage", "G2")
            run_cli(ep, "log", "step", "--role", "executor", "--actor", "exec-script", "--stage", "G2", "--outputs", "script.json", "qa/tts_preview.md")
            run_cli(ep, "log", "complete", "--role", "executor", "--actor", "exec-script", "--stage", "G2", "--outputs", "script.json", "qa/tts_preview.md")
            (ep / "gates" / "G2.review.md").write_text('# G2 Review\nuser_quote: "Duyệt kịch bản 8 đoạn và các tag này luôn"\nApproved.\n', encoding="utf-8")
            self.assertEqual(run_cli(ep, "gate", "pass", "G2", "--actor", "orch-1")[0], 0)

            # --- GATE G3 (ElevenLabs 1-Sentence Sample -> Approval -> Per-Block -> Master Clock!) ---
            # H7: After G2 passes, `--mode sample` is ALLOWED, but `--mode remaining` MUST STILL BE DENIED before sample approval!
            d_h7_samp_ok = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/elevenlabs_tts.py --mode sample --voice-id v1"}}})
            self.assertEqual(d_h7_samp_ok["decision"], "allow")

            d_h7_rem_blocked = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/elevenlabs_tts.py --mode remaining --voice-id v1"}}})
            self.assertEqual(d_h7_rem_blocked["decision"], "deny")
            self.assertIn("H7", d_h7_rem_blocked["reason"])

            # Simulate 1-sentence sample file + G3 executor log
            run_cli(ep, "log", "init", "--role", "executor", "--actor", "exec-voice", "--stage", "G3")
            (ep / "qa" / "voice_sample.mp3").write_bytes(b"ID3" + b"s" * 512)

            # Executor trying to self-approve sample MUST FAIL!
            rc_self_samp, _ = run_cli(ep, "voice", "approve-sample", "--actor", "exec-voice", "--quote", "Ok")
            self.assertNotEqual(rc_self_samp, 0)

            # Orchestrator records verbatim user approval of 1-sentence sample -> H7 now ALLOWS `--mode remaining`!
            rc_samp_ok, _ = run_cli(ep, "voice", "approve-sample", "--actor", "orch-1", "--quote", "Câu mẫu đọc tự nhiên rồi, thu tiếp từng đoạn đi em")
            self.assertEqual(rc_samp_ok, 0)
            d_h7_rem_allowed = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/elevenlabs_tts.py --mode remaining --voice-id v1"}}})
            self.assertEqual(d_h7_rem_allowed["decision"], "allow")

            # Test VO-03 (words.json older than narration.wav) & VO-08 (missing per-block manifest) traps
            all_tokens = [w for l in lines for w in l["text"].replace("*", "").split() if w]
            dur_s = 50.0
            step_t = dur_s / len(all_tokens)
            words_list = [{"w": tok, "s": round(i * step_t, 3), "e": round((i + 0.85) * step_t, 3), "emph": False} for i, tok in enumerate(all_tokens)]
            (ep / "words.json").write_text(json.dumps({"words": words_list}), encoding="utf-8")
            time.sleep(0.08)
            write_wav(ep / "narration.wav", dur_s)
            rc_vo_bad, vo_bad = run_cli(ep, "ci", "voice")
            self.assertNotEqual(rc_vo_bad, 0)
            bad_codes = {i["code"] for i in vo_bad["data"]["issues"]}
            self.assertIn("VO-03", bad_codes)
            self.assertIn("VO-08", bad_codes)

            # Write per-block manifest + fresh words.json -> VO-01..VO-08 PASS!
            (ep / "qa" / "voice_blocks_manifest.json").write_text(
                json.dumps({"provider": "elevenlabs", "total_blocks": 8, "completed_blocks": 8, "blocks": [{"id": f"B{i:02d}"} for i in range(1, 9)]}),
                encoding="utf-8",
            )
            time.sleep(0.08)
            (ep / "words.json").write_text(json.dumps({"words": words_list}), encoding="utf-8")
            rc_vo_ok, vo_ok = run_cli(ep, "ci", "voice")
            self.assertEqual(rc_vo_ok, 0, json.dumps(vo_ok))
            run_cli(ep, "log", "step", "--role", "executor", "--actor", "exec-voice", "--stage", "G3", "--outputs", "narration.wav", "words.json")
            run_cli(ep, "log", "complete", "--role", "executor", "--actor", "exec-voice", "--stage", "G3", "--outputs", "narration.wav", "words.json")
            (ep / "gates" / "G3.review.md").write_text('# G3 Review\nuser_quote: "Giọng cả bài ghép lại mượt rồi em"\nMaster clock verified.\n', encoding="utf-8")
            self.assertEqual(run_cli(ep, "gate", "pass", "G3", "--actor", "orch-1")[0], 0)

            # NOW that G3 passed, H3 ALLOWS editing world_spec.json for G4 Roblox Studio!
            d_h3_world_ok = run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep / "world_spec.json")}}})
            self.assertEqual(d_h3_world_ok["decision"], "allow")

            # --- GATE G4 (World & Cast) ---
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
            self.assertEqual(run_cli(ep, "ci", "world")[0], 0)
            run_cli(ep, "log", "init", "--role", "executor", "--actor", "exec-world", "--stage", "G4")
            run_cli(ep, "log", "step", "--role", "executor", "--actor", "exec-world", "--stage", "G4", "--outputs", "world_spec.json")
            run_cli(ep, "log", "complete", "--role", "executor", "--actor", "exec-world", "--stage", "G4", "--outputs", "world_spec.json")
            (ep / "gates" / "G4.review.md").write_text('# G4 Review\nuser_quote: "Map và nhân vật đẹp chuẩn rồi"\nFuture lighting verified.\n', encoding="utf-8")
            transcript.write_text(
                json.dumps({"tool": "read_file", "args": {"Path": str(ep / "qa" / "world" / "cast_sheet.jpg")}}) + "\n"
                + json.dumps({"tool": "read_file", "args": {"Path": str(ep / "qa" / "world" / "set_night.jpg")}}) + "\n",
                encoding="utf-8",
            )
            self.assertEqual(run_cli(ep, "gate", "pass", "G4", "--actor", "orch-1")[0], 0)

            # --- GATE G5 (Shots + Blind 9-Check Review) ---
            (ep / "qa" / "shots_contact.jpg").write_bytes(b"\xff\xd8\xff" + b"z" * 900)
            n_shots = 32
            sh_dur = words_list[-1]["e"] / n_shots
            shots = []
            for idx in range(n_shots):
                is_close = idx in (5, 15, 25, 30)
                has_two = (idx % 2 == 0)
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

            with transcript.open("a", encoding="utf-8") as tf:
                tf.write(json.dumps({"tool": "read_file", "args": {"Path": str(ep / "qa" / "shots_contact.jpg")}}) + "\n")
            run_cli(ep, "log", "init", "--role", "reviewer", "--actor", "rev-blind-1", "--stage", "G5")
            run_cli(ep, "review", "submit", "--reviewer", "rev-blind-1", "--shot", *[str(idx + 1) for idx in range(n_shots)], "--verdict", "pass", "--all-9-ok")
            run_cli(ep, "log", "step", "--role", "reviewer", "--actor", "rev-blind-1", "--stage", "G5", "--inputs", "qa/shots_contact.jpg")
            run_cli(ep, "log", "complete", "--role", "reviewer", "--actor", "rev-blind-1", "--stage", "G5")
            (ep / "gates" / "G5.review.md").write_text("# G5 Review\nAll 32 shots passed blind 9-check inspection.\n", encoding="utf-8")
            self.assertEqual(run_cli(ep, "gate", "pass", "G5", "--actor", "orch-1")[0], 0)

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

            # --- GATE G7 (Delivery) ---
            (ep / "out" / "final.mp4").write_bytes(b"\x00\x00\x00\x18ftypmp42" + b"v" * 2048)
            (ep / "qa" / "final_check.jpg").write_bytes(b"\xff\xd8\xff" + b"f" * 900)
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
            self.assertTrue(st["data"]["voice_sample_approved"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
