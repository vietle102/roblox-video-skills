#!/usr/bin/env python3
"""test_rv_suite.py — Offline End-to-End Verification Suite for roblox-video-skills v1.2.0.

Tests RED -> GREEN anti-bypass & ElevenLabs credit-protection enforcement across 1 unified `/roblox-video` skill & 63 lint rules:
  1. Single-skill validator (`tools/validate_skills.py`) passes with 0 errors and two-way parity across all 63 lint rules.
  2. Hook H1/H2/H4/H7 red-team vectors (`--mode preview --mode remaining`, `--mode=preview`, `-h` substring, comment `# elevenlabs_tts.py`, parent-folder `cwd`, `Set-Location -Path`, blind review tamper).
  3. Voice-First Lock (`H3`) & ElevenLabs Credit Guard (`H7`, `SC-11`, `VO-07`, `VO-08`), including UTF-8 BOM resilience and `G3.sample.json` SHA-256 tamper/drift detection.
  4. Full linear 7-Gate (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`) compliant episode passes end-to-end!
"""
from __future__ import annotations

import hashlib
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
        encoding="utf-8",
        check=True,
    )
    return json.loads(res.stdout.strip())


def run_cli(ep: Path, *args: str) -> tuple[int, dict]:
    res = subprocess.run(
        [sys.executable, str(ep / "scripts" / "rv_cli.py"), *args],
        cwd=ep,
        capture_output=True,
        text=True,
        encoding="utf-8",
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
    def test_01_validate_single_unified_skill_and_71_lints(self) -> None:
        res = subprocess.run([sys.executable, str(VALIDATOR), str(ROOT)], capture_output=True, text=True, encoding="utf-8")
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("1 unified skill (/roblox-video), 71 lint rules verified two-way, 0 errors", res.stdout)

    def test_02_redteam_hook_vectors_h1_h2_h4_h7(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            ep_2d = base / "ep2d"
            ep_2d.mkdir()
            (ep_2d / ".episode.json").write_text('{"track":"short"}', encoding="utf-8")
            self.assertEqual(
                run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep_2d / "standards" / "pacing.json")}}})["decision"],
                "allow",
            )

            ep = base / "ep_rbv"
            subprocess.run([sys.executable, str(NEW_EP), str(ep), "--track", "sprint", "--lang", "vi", "--mode", "voice-first"], check=True, capture_output=True)

            # H1 & H2 (including blind_review tamper & G3.sample.json)
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "edit_file", "args": {"Path": str(ep / "standards" / "pacing.json")}}})["decision"], "deny")
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep / "gates" / "G3.sample.json")}}})["decision"], "deny")
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep / "qa" / "blind_review" / "rev_fake.jsonl")}}})["decision"], "deny")

            # H4 blocks scripts/ overwrite via shell, allows read-only python -c
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "Set-Content scripts/rv_lint.py ''"}}})["decision"], "deny")
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python -c \"import pathlib; print(pathlib.Path('gates/log.jsonl').exists())\""}}})["decision"], "allow")

            # H7 Red-Team Vectors:
            # 1) Comment trick `# elevenlabs_tts.py -h` on raw curl MUST BE DENIED!
            d_comment = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "curl -X POST https://api.elevenlabs.io/v1/text-to-speech/v1 # elevenlabs_tts.py -h"}}})
            self.assertEqual(d_comment["decision"], "deny")

            # 2) `--mode=preview` (with `=`) MUST BE ALLOWED at 0 credits!
            d_eq_prev = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/elevenlabs_tts.py --mode=preview --script script.json"}}})
            self.assertEqual(d_eq_prev["decision"], "allow")

            # 3) Double-flag `--mode preview --mode remaining` or `--voice-id abc-h` MUST BE DENIED!
            d_dbl = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/elevenlabs_tts.py --mode preview --mode remaining --voice-id abc-h"}}})
            self.assertEqual(d_dbl["decision"], "deny")

            # 4) Parent-folder `cwd` without `cd` (`python ep_rbv/scripts/elevenlabs_tts.py --mode remaining`) MUST STILL BE CAUGHT!
            d_parent = run_guard({"hookEventName": "PreToolUse", "cwd": str(base), "toolCall": {"name": "run_command", "args": {"CommandLine": f'python "{ep / "scripts" / "elevenlabs_tts.py"}" --mode remaining --voice-id v1'}}})
            self.assertEqual(d_parent["decision"], "deny")

    def test_03_end_to_end_voice_first_7_gates_and_credit_guards(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            ep = Path(td) / "ep_full_tiếng_việt"
            subprocess.run([sys.executable, str(NEW_EP), str(ep), "--track", "sprint", "--lang", "vi", "--mode", "voice-first"], check=True, capture_output=True)
            transcript = Path(td) / "transcript.jsonl"
            transcript.write_text("", encoding="utf-8")

            # H3 blocks narration.wav & script.json before upstream gates
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep / "narration.wav")}}})["decision"], "deny")

            # --- GATE G1 (Brief — written with UTF-8 BOM to verify PowerShell 5.1 resilience!) ---
            (ep / "brief.md").write_bytes(
                "\ufeff# Brief\n\n## Rule Mechanic\nMỗi lời nói dối cộng thêm 30cm chiều cao ngay lập tức.\n\n"
                "## 5-Knot Spine\nK1..K5 đầy đủ.\n\n## Planted Clues\n1. Cổng đá thấp 1m4\n2. Loa đồng\n3. Câu đố tuổi\n".encode("utf-8")
            )
            run_cli(ep, "log", "init", "--role", "executor", "--actor", "exec-1", "--stage", "G1")
            run_cli(ep, "log", "step", "--role", "executor", "--actor", "exec-1", "--stage", "G1", "--outputs", "brief.md")
            run_cli(ep, "log", "complete", "--role", "executor", "--actor", "exec-1", "--stage", "G1", "--outputs", "brief.md")
            (ep / "gates" / "G1.review.md").write_text('# G1 Review\nuser_quote: "Duyệt brief này nhé em"\nApproved.\n', encoding="utf-8")
            self.assertEqual(run_cli(ep, "gate", "pass", "G1", "--actor", "orch-1")[0], 0)

            # H3 Voice-First Lock (including shell write to world_spec.json before G3!)
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "Set-Content world_spec.json '{}'"}}})["decision"], "deny")

            # --- GATE G2 (Segmented Script + [tags] + 0-Credit Preview) ---
            lines = []
            for idx in range(1, 17):
                txt = (
                    "Ở thị trấn này mỗi lần bạn *nói dối* trước đám đông thì cơ thể lập tức cao vọt thêm ba mươi phân."
                    if idx == 1
                    else f"Đến cảnh số {idx} cậu bé nhìn *cổng đá* thấp bên cạnh chiếc loa đồng rồi nhớ lời dặn của bà."
                )
                lines.append({"id": idx, "knot": "K1_RULE_HOOK", "speaker": "narrator", "text": txt})

            tts_blocks = []
            tag_cycle = ["[happy]", "[curious]", "[nervous]", "[dramatically]", "[sarcastic]", "[serious]", "[excited]", "[cautiously]"]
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
                "tts_blocks": tts_blocks,
            }

            # Spoofed tts_provider "eleven-labs" MUST FAIL SC-11!
            (ep / "script.json").write_text(json.dumps(dict(script_obj, tts_provider="eleven-labs"), ensure_ascii=False, indent=2), encoding="utf-8")
            self.assertNotEqual(run_cli(ep, "ci", "script")[0], 0)

            # Hyphenated tag [matter-of-fact] & narration [softly] outside quotes MUST FAIL VO-07!
            bad_hyphen = json.loads(json.dumps(script_obj))
            bad_hyphen["tts_blocks"][0]["tts_text"] = "[matter-of-fact] " + bad_hyphen["tts_blocks"][0]["tts_text"].split(" ", 1)[1]
            (ep / "script.json").write_text(json.dumps(bad_hyphen, ensure_ascii=False, indent=2), encoding="utf-8")
            rc_hy, out_hy = run_cli(ep, "ci", "script")
            self.assertNotEqual(rc_hy, 0)
            self.assertTrue(any(i.get("code") == "VO-07" for i in out_hy.get("data", {}).get("issues", [])))

            bad_soft = json.loads(json.dumps(script_obj))
            bad_soft["tts_blocks"][0]["tts_text"] = "[softly] " + bad_soft["tts_blocks"][0]["tts_text"].split(" ", 1)[1]
            (ep / "script.json").write_text(json.dumps(bad_soft, ensure_ascii=False, indent=2), encoding="utf-8")
            rc_sf, out_sf = run_cli(ep, "ci", "script")
            self.assertNotEqual(rc_sf, 0)
            self.assertTrue(any(i.get("code") == "VO-07" for i in out_sf.get("data", {}).get("issues", [])))

            # Valid script (saved with UTF-8 BOM) + 0-credit preview (auto-resolving v3_storyteller from tts_model!)
            (ep / "script.json").write_bytes(("\ufeff" + json.dumps(script_obj, ensure_ascii=False, indent=2)).encode("utf-8"))
            time.sleep(0.05)
            prev_res = subprocess.run(
                [sys.executable, str(ep / "scripts" / "elevenlabs_tts.py"), "--mode=preview", "--script", str(ep / "script.json")],
                cwd=ep, capture_output=True, text=True, encoding="utf-8", check=True,
            )
            self.assertEqual(json.loads(prev_res.stdout)["credits_spent"], 0)
            self.assertEqual(run_cli(ep, "ci", "script")[0], 0)

            run_cli(ep, "log", "init", "--role", "executor", "--actor", "exec-script", "--stage", "G2")
            run_cli(ep, "log", "step", "--role", "executor", "--actor", "exec-script", "--stage", "G2", "--inputs", "brief.md", "--outputs", "script.json", "qa/tts_preview.md")
            run_cli(ep, "log", "complete", "--role", "executor", "--actor", "exec-script", "--stage", "G2", "--outputs", "script.json", "qa/tts_preview.md")
            (ep / "gates" / "G2.review.md").write_text('# G2 Review\nuser_quote: "Duyệt kịch bản 8 đoạn và các tag này luôn"\nApproved.\n', encoding="utf-8")
            self.assertEqual(run_cli(ep, "gate", "pass", "G2", "--actor", "orch-1")[0], 0)

            # --- GATE G3 (1-Sentence Sample -> Approval -> Per-Block SHA-1 Manifest -> Master Clock!) ---
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/elevenlabs_tts.py --mode=sample --voice-id v1"}}})["decision"], "allow")
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/elevenlabs_tts.py --mode=remaining --voice-id v1"}}})["decision"], "deny")

            run_cli(ep, "log", "init", "--role", "executor", "--actor", "exec-voice", "--stage", "G3")
            (ep / "qa" / "voice_sample.mp3").write_bytes(b"ID3" + b"s" * 512)
            (ep / "qa" / "voice_sample_meta.json").write_text(json.dumps({"voice_id": "v1", "preset": "v3_storyteller", "model_id": "eleven_v3"}), encoding="utf-8")

            self.assertEqual(run_cli(ep, "voice", "approve-sample", "--actor", "orch-1", "--quote", "Câu mẫu ổn, thu tiếp từng đoạn đi em")[0], 0)
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/elevenlabs_tts.py --mode=remaining --voice-id v1"}}})["decision"], "allow")

            all_tokens = [w for l in lines for w in l["text"].replace("*", "").split() if w]
            dur_s = 50.0
            step_t = dur_s / len(all_tokens)
            words_list = [{"w": tok, "s": round(i * step_t, 3), "e": round((i + 0.85) * step_t, 3), "emph": False} for i, tok in enumerate(all_tokens)]
            write_wav(ep / "narration.wav", dur_s)
            time.sleep(0.05)
            (ep / "words.json").write_text(json.dumps({"words": words_list}), encoding="utf-8")

            manifest_blocks = [
                {
                    "id": b["id"],
                    "text_sha1": hashlib.sha1(b["tts_text"].encode("utf-8")).hexdigest()[:12],
                }
                for b in tts_blocks
            ]
            (ep / "qa" / "voice_blocks_manifest.json").write_text(
                json.dumps({"provider": "elevenlabs", "model_id": "eleven_v3", "total_blocks": 8, "completed_blocks": 8, "blocks": manifest_blocks}),
                encoding="utf-8",
            )
            rc_vo_ok, vo_ok = run_cli(ep, "ci", "voice")
            self.assertEqual(rc_vo_ok, 0, json.dumps(vo_ok))
            run_cli(ep, "log", "step", "--role", "executor", "--actor", "exec-voice", "--stage", "G3", "--inputs", "script.json", "--outputs", "narration.wav", "words.json")
            run_cli(ep, "log", "complete", "--role", "executor", "--actor", "exec-voice", "--stage", "G3", "--outputs", "narration.wav", "words.json")
            (ep / "gates" / "G3.review.md").write_text('# G3 Review\nuser_quote: "Giọng cả bài ghép lại mượt rồi em"\nMaster clock verified.\n', encoding="utf-8")
            self.assertEqual(run_cli(ep, "gate", "pass", "G3", "--actor", "orch-1")[0], 0)

            # --- GATE G4 (World & Cast + H6 `--actor` before `G4` order check!) ---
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

            # H6: Passing `--actor orch-1` BEFORE `G4` without read_file MUST STILL BE DENIED!
            self.assertEqual(
                run_guard({
                    "hookEventName": "PreToolUse", "cwd": str(ep), "transcriptPath": str(transcript),
                    "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/rv_cli.py gate pass --actor orch-1 G4"}},
                })["decision"],
                "deny",
            )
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

    def test_04_v130_lighting_animation_and_lint_guards(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            ep = Path(td) / "ep_v130_checks"
            subprocess.run([sys.executable, str(NEW_EP), str(ep), "--track", "sprint", "--lang", "vi"], check=True, capture_output=True)

            # Verify ActionPoseEngine & calibrated Luau modules scaffolded cleanly into episode
            for rel in (
                "engine/roblox/ActionPoseEngine.luau",
                "engine/roblox/GneefFutureLighting.luau",
                "engine/roblox/LiveFaceRig.luau",
                "engine/roblox/Camera90DegDirector.client.luau",
            ):
                self.assertTrue((ep / rel).is_file(), f"Missing scaffolded {rel}")
            pose_src = (ep / "engine/roblox/ActionPoseEngine.luau").read_text(encoding="utf-8")
            self.assertIn("seededHash", pose_src)
            self.assertIn("frozenAngles", pose_src)
            light_src = (ep / "engine/roblox/GneefFutureLighting.luau").read_text(encoding="utf-8")
            self.assertIn("interior_dramatic", light_src)
            self.assertIn("blue_time_freeze", light_src)
            self.assertIn("setSelectiveMonochromeWorld", light_src)
            face_src = (ep / "engine/roblox/LiveFaceRig.luau").read_text(encoding="utf-8")
            self.assertIn("evalFaceAtTime", face_src)
            self.assertIn("worry_wave", face_src)

            # --- WD-11 RED checks ---
            (ep / "qa" / "world" / "cast_sheet.jpg").write_bytes(b"\xff\xd8\xff" + b"a" * 800)
            (ep / "qa" / "world" / "set_sheet.jpg").write_bytes(b"\xff\xd8\xff" + b"b" * 800)
            bad_wspec = {
                "cast": [{"name": "Nhim", "shirt_id": 82391534754595, "face_system": "LiveFaceRig_v3"}],
                "places": [
                    {"id": "academy_classroom", "is_interior": True, "mood": "golden_azan", "bloom_threshold": 2.1, "creator_store_scripts_stripped": True, "max_surface_albedo_rgb": 238},
                    {"id": "freeze_hall", "is_interior": True, "mood": "blue_time_freeze", "cc_saturation": 0.08, "bloom_threshold": 2.1, "creator_store_scripts_stripped": True},
                ],
            }
            (ep / "world_spec.json").write_text(json.dumps(bad_wspec, indent=2), encoding="utf-8")
            (ep / "episode" / "BadSet.luau").write_text(
                "local STONE_LT = Color3.fromRGB(222, 212, 194)\nlocal fbL = { Brightness = 3.6 }\n",
                encoding="utf-8",
            )
            rc_w_bad, rep_w_bad = run_cli(ep, "ci", "world")
            self.assertNotEqual(rc_w_bad, 0)
            w_codes = {i["code"] for i in rep_w_bad["data"]["issues"]}
            self.assertIn("WD-11", w_codes)
            self.assertGreaterEqual(sum(1 for i in rep_w_bad["data"]["issues"] if i["code"] == "WD-11"), 4)

            # --- WD-11 GREEN check ---
            good_wspec = {
                "cast": [{"name": "Nhim", "shirt_id": 82391534754595, "face_system": "LiveFaceRig_v3"}],
                "places": [
                    {"id": "academy_classroom", "is_interior": True, "mood": "interior_dramatic", "bloom_threshold": 2.4, "creator_store_scripts_stripped": True, "max_surface_albedo_rgb": 205},
                    {"id": "freeze_hall", "is_interior": True, "mood": "blue_time_freeze", "cc_saturation": -0.78, "bloom_threshold": 2.35, "creator_store_scripts_stripped": True},
                ],
            }
            (ep / "world_spec.json").write_text(json.dumps(good_wspec, indent=2), encoding="utf-8")
            (ep / "episode" / "BadSet.luau").unlink()
            rc_w_ok, rep_w_ok = run_cli(ep, "ci", "world")
            self.assertEqual(rc_w_ok, 0, json.dumps(rep_w_ok))

            # --- SH-08 / SH-13 / SH-14 RED & GREEN checks ---
            (ep / "qa" / "shots_contact.jpg").write_bytes(b"\xff\xd8\xff" + b"c" * 800)
            (ep / "words.json").write_text(json.dumps({"words": [{"w": "end", "s": 44.0, "e": 44.8}]}), encoding="utf-8")
            (ep / "episode" / "BadDirector.luau").write_text(
                "local br = math.sin(t * 2.2 + #rec.name)\n"
                "if p == 'idle_chat' then tr = 'wave' end\n"
                "if p == 'frozen' and not rec.curTrack then pose = POSES.frozen end\n",
                encoding="utf-8",
            )
            bad_shots = []
            for idx in range(30):
                t0 = idx * 1.5
                t1 = (idx + 1) * 1.5
                is_c = idx in (5, 10, 15, 20)
                sh = {
                    "id": f"S{idx + 1:02d}",
                    "t0": t0, "t1": t1,
                    "place_id": "academy_classroom",
                    "size": "medium" if not is_c else "close",
                    "fov": 60.0 if not is_c else 38.0,
                    "cam_height_studs": 8.0 if not is_c else 5.0,
                    "cam_move": "whip_pan" if idx == 4 else "catmull_glide",
                    "cam_pos_start": [0, 7, 10] if idx in (1, 2, 4) else [idx * 2.0, 7, 10],
                    "cam_pos_end": [0, 7, 10] if idx == 4 else [idx * 2.0 + 1.0, 7, 10],
                    "look_at_start": [0, 4, 0],
                    "look_at_end": [0, 4, 0],
                    "actors": [{"name": "Nhim", "pos": [0, 0, 0], "pose": "cast_fire", "mood": "tuc_nhe"}] if idx in (1, 2) else (
                        [{"name": "Nhim", "pos": [0, 0, 0]}, {"name": "Mom", "pos": [1.5, 0, 0]}] if idx % 2 == 0 else [{"name": "Nhim", "pos": [0, 0, 0]}]
                    ),
                }
                bad_shots.append(sh)
            (ep / "shots.json").write_text(json.dumps({"roll_90_deg": True, "shots": bad_shots}, indent=2), encoding="utf-8")
            rc_s_bad, rep_s_bad = run_cli(ep, "ci", "shots")
            self.assertNotEqual(rc_s_bad, 0)
            s_codes = {i["code"] for i in rep_s_bad["data"]["issues"]}
            self.assertIn("SH-08", s_codes)
            self.assertIn("SH-13", s_codes)
            self.assertIn("SH-14", s_codes)

            # Fix shots & Luau -> passes cleanly!
            (ep / "episode" / "BadDirector.luau").unlink()
            for idx, sh in enumerate(bad_shots):
                sh["cam_move"] = "catmull_glide"
                sh["cam_pos_start"] = [idx * 2.5, 7, 10]
                sh["cam_pos_end"] = [idx * 2.5 + 1.2, 7, 10]
                if idx in (1, 2):
                    sh["actors"][0]["beats"] = [{"u": 0.0, "pose": "idle"}, {"u": 0.25, "pose": "cast_power"}]
                if len(sh["actors"]) == 2:
                    sh["allow_intimate_contact"] = True
            (ep / "shots.json").write_text(json.dumps({"roll_90_deg": True, "shots": bad_shots}, indent=2), encoding="utf-8")
            rc_s_ok, rep_s_ok = run_cli(ep, "ci", "shots")
            self.assertEqual(rc_s_ok, 0, json.dumps(rep_s_ok))

    def test_05_v140_cinema_framing_locomotion_and_world_guards(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            ep = Path(td) / "ep_v140_checks"
            subprocess.run([sys.executable, str(NEW_EP), str(ep), "--track", "sprint", "--lang", "vi"], check=True, capture_output=True)

            # 1. Verify ActionPoseEngine v1.4.0 upgrades + widened standards
            pose_src = (ep / "engine/roblox/ActionPoseEngine.luau").read_text(encoding="utf-8")
            self.assertIn("2.25", pose_src)
            self.assertIn("2.65", pose_src)
            self.assertIn("beatBlendSec", pose_src)
            for pose_name in (
                "inspect_low", "hold_object_chest", "melee_ready", "melee_flurry", "push_heavy",
                "book_touch", "book_hold_open", "knife_ready", "knife_flurry", "door_slam_push",
            ):
                self.assertIn(pose_name, pose_src)
            self.assertNotIn("laA = lerp(-8, -88, k)", pose_src)
            self.assertNotIn("raA = lerp(8, 88, k)", pose_src)

            lc = json.loads((ep / "standards/lighting_and_camera.json").read_text(encoding="utf-8"))
            self.assertEqual(lc["camera_corridors"]["player_cam_height_studs"], [3.2, 12.5])
            self.assertEqual(lc["camera_corridors"]["player_cam_pitch_deg"], [-28.0, 8.0])
            pc = json.loads((ep / "standards/pacing.json").read_text(encoding="utf-8"))
            self.assertEqual(pc["composition"]["closeup_shot_ratio"], [0.12, 0.45])

            # 2. WD-12 / WD-13 / WD-14 RED checks
            (ep / "qa" / "world" / "cast_sheet.jpg").write_bytes(b"\xff\xd8\xff" + b"a" * 800)
            (ep / "qa" / "world" / "set_sheet.jpg").write_bytes(b"\xff\xd8\xff" + b"b" * 800)
            (ep / "world_spec.json").write_text(json.dumps({
                "cast": [{"name": "Nhim", "shirt_id": 82391534754595, "face_system": "LiveFaceRig_v3"}],
                "places": [
                    {"id": "hallway_room", "is_interior": True, "mood": "interior_dramatic", "bloom_threshold": 2.2, "creator_store_scripts_stripped": True, "has_threshold_action": True, "has_moving_barrier": False, "lit_adjacent_space": False},
                    {"id": "courtyard", "is_interior": False, "mood": "day", "bloom_threshold": 2.2, "creator_store_scripts_stripped": True},
                ],
                "diegetic_props": [{"id": "StoryReadout", "starts_hidden": False}],
            }, indent=2), encoding="utf-8")
            (ep / "episode" / "BadWorld140.luau").write_text(
                "local TitleCard = { BorderSizePixel = 2, BackgroundTransparency = 0.2 }\n"
                "local bb = Instance.new('BillboardGui'); bb.Size = UDim2.fromOffset(300, 120); local lbl = { Rotation = 90 }\n"
                "local DiegeticCallout = { Position = UDim2.fromScale(0.50, 0.15) }\n",
                encoding="utf-8",
            )
            rc_w_bad, rep_w_bad = run_cli(ep, "ci", "world")
            self.assertNotEqual(rc_w_bad, 0)
            w_codes = {i["code"] for i in rep_w_bad["data"]["issues"]}
            self.assertTrue({"WD-12", "WD-13", "WD-14"}.issubset(w_codes), f"Got {w_codes}")

            # WD-12 / WD-13 / WD-14 GREEN check
            (ep / "world_spec.json").write_text(json.dumps({
                "cast": [{"name": "Nhim", "shirt_id": 82391534754595, "face_system": "LiveFaceRig_v3"}],
                "places": [
                    {"id": "hallway_room", "is_interior": True, "mood": "interior_dramatic", "bloom_threshold": 2.2, "creator_store_scripts_stripped": True, "has_threshold_action": True, "has_moving_barrier": True, "lit_adjacent_space": True},
                    {"id": "courtyard", "is_interior": False, "mood": "day", "bloom_threshold": 2.2, "creator_store_scripts_stripped": True},
                ],
                "diegetic_props": [{"id": "StoryReadout", "starts_hidden": True}],
            }, indent=2), encoding="utf-8")
            (ep / "episode" / "BadWorld140.luau").write_text(
                "local function setThresholdOpen(deg) local BarrierAssembly = deg end\n"
                "local TitleCard = { BorderSizePixel = 0, BackgroundTransparency = 1 }\n"
                "local bb = Instance.new('BillboardGui'); bb.Size = UDim2.fromOffset(300, 300); local lbl = { Rotation = 90 }\n"
                "local DiegeticCallout = { Position = UDim2.fromScale(0.76, 0.50) }\n",
                encoding="utf-8",
            )
            rc_w_ok, rep_w_ok = run_cli(ep, "ci", "world")
            self.assertEqual(rc_w_ok, 0, json.dumps(rep_w_ok))

            # 3. SH-15 / SH-16 RED checks (steep CCTV angle, strideStuds=3.6, scarecrow ±88°)
            (ep / "qa" / "shots_contact.jpg").write_bytes(b"\xff\xd8\xff" + b"c" * 800)
            (ep / "words.json").write_text(json.dumps({"words": [{"w": "end", "s": 44.0, "e": 44.8}]}), encoding="utf-8")
            (ep / "episode" / "BadPose140.luau").write_text(
                "local badPose = { laA = -88, raA = 88 }\nlocal strideStuds = 3.6\n",
                encoding="utf-8",
            )
            shots_140 = []
            for idx in range(30):
                is_c = idx in range(0, 12)  # 40% close-ups (legal under widened 12-45%!)
                shots_140.append({
                    "id": f"S{idx + 1:02d}",
                    "t0": idx * 1.5, "t1": (idx + 1) * 1.5,
                    "place_id": "hallway_room",
                    "size": "close" if is_c else "medium",
                    "fov": 38.0 if is_c else 60.0,
                    "cam_height_studs": 4.2 if is_c else 3.8,
                    "cam_move": "catmull_glide",
                    "cam_pos_start": [idx * 2.5, 11.0, 4.0] if idx == 15 else [idx * 2.5, 4.2, 8.0],
                    "cam_pos_end": [idx * 2.5 + 1.0, 4.2, 8.0],
                    "look_at_start": [idx * 2.5, 3.8, 0.0],
                    "look_at_end": [idx * 2.5, 3.8, 0.0],
                    "actors": [{"name": "Nhim", "pos": [0, 0, 0], "stride_studs": 3.6 if idx == 2 else 2.25}] + (
                        [{"name": "Mom", "pos": [4.0, 0, 0]}] if idx % 2 == 0 else []
                    ),
                })
            (ep / "shots.json").write_text(json.dumps({"roll_90_deg": True, "shots": shots_140}, indent=2), encoding="utf-8")
            rc_s_bad, rep_s_bad = run_cli(ep, "ci", "shots")
            self.assertNotEqual(rc_s_bad, 0)
            s_codes = {i["code"] for i in rep_s_bad["data"]["issues"]}
            self.assertIn("SH-15", s_codes, f"Got {s_codes}")
            self.assertIn("SH-16", s_codes, f"Got {s_codes}")

            # SH-15 / SH-16 GREEN check (eye-level 4.2 studs, 40% close-up ratio, 2.25 stride)
            (ep / "episode" / "BadPose140.luau").unlink()
            shots_140[15]["cam_pos_start"] = [15 * 2.5, 4.2, 8.0]
            shots_140[2]["actors"][0]["stride_studs"] = 2.25
            (ep / "shots.json").write_text(json.dumps({"roll_90_deg": True, "shots": shots_140}, indent=2), encoding="utf-8")
            rc_s_ok, rep_s_ok = run_cli(ep, "ci", "shots")
            self.assertEqual(rc_s_ok, 0, json.dumps(rep_s_ok))

    def test_06_v150_camera_and_animation_engine_upgrades(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            ep = Path(td) / "ep_v150_checks"
            subprocess.run([sys.executable, str(NEW_EP), str(ep), "--track", "sprint", "--lang", "vi"], check=True, capture_output=True)

            # (a) Camera90DegDirector.client.luau v1.5.0 exports & cinema features
            cam_src = (ep / "engine/roblox/Camera90DegDirector.client.luau").read_text(encoding="utf-8")
            for tok in ("frameShot", "map9x16Anchor", "get9x16SafeRect", "dolly_zoom", "crash_zoom", "impactAmp", "followActor"):
                self.assertIn(tok, cam_src, f"Camera90DegDirector missing {tok}")

            # (b) ActionPoseEngine.luau v1.5.0 composable exports
            pose_src = (ep / "engine/roblox/ActionPoseEngine.luau").read_text(encoding="utf-8")
            for tok in ("layerUpperOverLower", "composeKeyframes", "computeWorldGaze", "evalPathLocomotion"):
                self.assertIn(tok, pose_src, f"ActionPoseEngine missing {tok}")

            # (c) De-overfitted WD-12 (no false positive on "mở cửa hàng bánh" without DoorLeaf; catches unrigged interactive_set_pieces & unlit connects_adjacent_space) + WD-14 map9x16Anchor
            (ep / "qa" / "world" / "cast_sheet.jpg").write_bytes(b"\xff\xd8\xff" + b"a" * 800)
            (ep / "qa" / "world" / "set_sheet.jpg").write_bytes(b"\xff\xd8\xff" + b"b" * 800)
            (ep / "script.json").write_text(
                json.dumps({"lines": [{"id": 1, "text": "Sáng nay tôi mở cửa hàng bánh ở góc phố yên tĩnh."}]}, ensure_ascii=False),
                encoding="utf-8",
            )
            (ep / "episode" / "BakerySet.luau").write_text(
                "local pos, rot = Camera90DegDirector.map9x16Anchor(0.76, 0.50, true)\n"
                "local SystemPopup = { Position = UDim2.fromScale(0.50, 0.20) } -- fallback ignored when map9x16Anchor/visFrac is used\n"
                "SystemPopup.Position = pos\n",
                encoding="utf-8",
            )
            bad_wspec_150 = {
                "cast": [{"name": "Nhim", "shirt_id": 82391534754595, "face_system": "LiveFaceRig_v3"}],
                "places": [
                    {"id": "bakery_interior", "is_interior": True, "mood": "warm_interior", "bloom_threshold": 2.2, "creator_store_scripts_stripped": True, "connects_adjacent_space": True, "lit_adjacent_space": False},
                    {"id": "street", "is_interior": False, "mood": "day", "bloom_threshold": 2.2, "creator_store_scripts_stripped": True},
                ],
                "interactive_set_pieces": [{"id": "BakeryAwningGear", "rigged_state_api": False}],
            }
            (ep / "world_spec.json").write_text(json.dumps(bad_wspec_150, indent=2), encoding="utf-8")
            rc_w_bad, rep_w_bad = run_cli(ep, "ci", "world")
            self.assertNotEqual(rc_w_bad, 0)
            wd12_msgs = [i["message"] for i in rep_w_bad["data"]["issues"] if i["code"] == "WD-12"]
            self.assertEqual(len(wd12_msgs), 2, f"Expected 2 WD-12 issues, got {wd12_msgs}")
            self.assertFalse(any(i["code"] == "WD-14" for i in rep_w_bad["data"]["issues"]), f"Unexpected WD-14 issue: {rep_w_bad}")

            good_wspec_150 = {
                "cast": [{"name": "Nhim", "shirt_id": 82391534754595, "face_system": "LiveFaceRig_v3"}],
                "places": [
                    {"id": "bakery_interior", "is_interior": True, "mood": "warm_interior", "bloom_threshold": 2.2, "creator_store_scripts_stripped": True, "connects_adjacent_space": True, "lit_adjacent_space": True},
                    {"id": "street", "is_interior": False, "mood": "day", "bloom_threshold": 2.2, "creator_store_scripts_stripped": True},
                ],
                "interactive_set_pieces": [{"id": "BakeryAwningGear", "rigged_state_api": True}],
            }
            (ep / "world_spec.json").write_text(json.dumps(good_wspec_150, indent=2), encoding="utf-8")
            rc_w_ok, rep_w_ok = run_cli(ep, "ci", "world")
            self.assertEqual(rc_w_ok, 0, json.dumps(rep_w_ok))

            # (d) SH-15 camera monotony guard RED -> GREEN
            (ep / "qa" / "shots_contact.jpg").write_bytes(b"\xff\xd8\xff" + b"c" * 800)
            (ep / "words.json").write_text(json.dumps({"words": [{"w": "end", "s": 44.0, "e": 44.8}]}), encoding="utf-8")
            mono_shots = []
            for idx in range(30):
                is_c = idx >= 24  # 20% close-ups at the end, leaving 0..23 as a monotonous medium/push_in/4.2 run!
                mono_shots.append({
                    "id": f"S{idx + 1:02d}",
                    "t0": idx * 1.5, "t1": (idx + 1) * 1.5,
                    "place_id": "bakery_interior",
                    "size": "close" if is_c else "medium",
                    "fov": 38.0 if is_c else 58.0,
                    "cam_height_studs": 4.2,
                    "cam_move": "push_in",
                    "cam_pos_start": [idx * 2.5, 4.2, 8.0],
                    "cam_pos_end": [idx * 2.5, 4.2, 6.8],
                    "look_at_start": [idx * 2.5, 3.9, 0.0],
                    "look_at_end": [idx * 2.5, 3.9, 0.0],
                    "actors": [{"name": "Nhim", "pos": [0, 0, 0]}] + ([{"name": "Baker", "pos": [4.0, 0, 0]}] if idx % 2 == 0 else []),
                })
            (ep / "shots.json").write_text(json.dumps({"roll_90_deg": True, "shots": mono_shots}, indent=2), encoding="utf-8")
            rc_s_bad, rep_s_bad = run_cli(ep, "ci", "shots")
            self.assertNotEqual(rc_s_bad, 0)
            sh15_issues = [i for i in rep_s_bad["data"]["issues"] if i["code"] == "SH-15"]
            self.assertTrue(any("Monotonous camera run" in i["message"] for i in sh15_issues), f"Got SH-15: {sh15_issues}")

            # Fix monotony by varying framing sizes & cinema moves across beats
            moves = ["catmull_glide", "push_in", "orbit", "crash_zoom", "dolly_zoom"]
            for idx, sh in enumerate(mono_shots):
                if idx % 4 == 1:
                    sh["size"] = "close"
                    sh["fov"] = 38.0
                elif idx % 4 == 3:
                    sh["size"] = "wide"
                    sh["fov"] = 62.0
                    sh["cam_height_studs"] = 7.0
                    sh["cam_pos_start"] = [idx * 2.5, 7.0, 14.0]
                    sh["cam_pos_end"] = [idx * 2.5 + 1.0, 7.0, 14.0]
                else:
                    sh["size"] = "medium"
                    sh["fov"] = 58.0
                sh["cam_move"] = moves[idx % len(moves)]
                if sh["cam_move"] == "orbit":
                    sh["cam_pos_end"] = [idx * 2.5 + 2.0, sh["cam_height_studs"], 7.5]
            (ep / "shots.json").write_text(json.dumps({"roll_90_deg": True, "shots": mono_shots}, indent=2), encoding="utf-8")
            rc_s_ok, rep_s_ok = run_cli(ep, "ci", "shots")
            self.assertEqual(rc_s_ok, 0, json.dumps(rep_s_ok))

    def test_07_v200_cinema_combat_and_r15_engine(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            ep = Path(td) / "ep_v200_checks"
            subprocess.run([sys.executable, str(NEW_EP), str(ep), "--track", "sprint", "--lang", "vi"], check=True, capture_output=True)

            req_files = (
                "engine/roblox/Camera90DegDirector.client.luau",
                "engine/roblox/ActionPoseEngine.luau",
                "engine/roblox/RigAndFaceKit.luau",
                "engine/roblox/GneefFutureLighting.luau",
                "engine/roblox/CombatVFXKit.luau",
            )
            for rel in req_files:
                self.assertTrue((ROOT / rel).is_file(), f"Missing plugin {rel}")
                self.assertTrue((ep / rel).is_file(), f"Missing scaffolded {rel}")

            cam_src = (ep / "engine/roblox/Camera90DegDirector.client.luau").read_text(encoding="utf-8")
            for tok in (
                "LENS_FOV_90",
                "lensToFov90",
                "evalWarpedActionTime",
                "worldTimeOffset",
                "targetActors",
                "evalArcLengthSpline",
                "evalTrauma6D",
                "HANDHELD_PROFILES",
                "evalMocapHandheld",
                "dofNear",
                "NearIntensity",
                "evalImpactFrames",
            ):
                self.assertIn(tok, cam_src, f"Camera90DegDirector v2.0 missing {tok}")

            rig_src = (ep / "engine/roblox/RigAndFaceKit.luau").read_text(encoding="utf-8")
            for tok in (
                "BodyTypeScale",
                "attachJointBridgeCaps",
                "layeredClothingIds",
                "seamlessJointCaps",
                "SharpFaceCard",
                "FaceCards",
            ):
                self.assertIn(tok, rig_src, f"RigAndFaceKit v2.0 missing {tok}")

            pose_src = (ep / "engine/roblox/ActionPoseEngine.luau").read_text(encoding="utf-8")
            for tok in (
                "registerClip",
                "scrubTrack",
                "attachWeaponMotor",
                "createSecondOrder",
                "evalCombatClocks",
                "evalBallisticArc",
                "solveTwoBoneIK",
                "stepFps",
                "Transform",
                "sword_ready",
                "sword_slash_horiz",
                "sword_deflect_recoil",
                "gauntlet_punch",
                "gut_punch_fold",
                "wall_slam_back",
                "chasm_dive",
            ):
                self.assertIn(tok, pose_src, f"ActionPoseEngine v2.0 missing {tok}")

            light_src = (ep / "engine/roblox/GneefFutureLighting.luau").read_text(encoding="utf-8")
            for tok in (
                "abyss_pitch_black",
                "lerpColorOklab",
                "evalLightingTimeline",
                "triggerImpactFlash",
                "addCrossedLightShaft",
                "nearIntensity",
            ):
                self.assertIn(tok, light_src, f"GneefFutureLighting v2.0 missing {tok}")

            vfx_src = (ep / "engine/roblox/CombatVFXKit.luau").read_text(encoding="utf-8")
            for tok in (
                "createSlashArc",
                "evalSlashArc",
                "createLightningArc",
                "evalLightningArc",
                "createSlimeDeflectSheen",
                "evalSlimeDeflect",
                "createWallImpactCrater",
                "evalWallImpact",
                "createRadialSpeedlines",
                "evalRadialSpeedlines",
            ):
                self.assertIn(tok, vfx_src, f"CombatVFXKit v2.0 missing {tok}")

    def test_08_picture_first_action_pipeline_v21(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            ep = Path(td) / "ep_picture_first"
            # Default v2.1.0 mode MUST be picture_first!
            subprocess.run([sys.executable, str(NEW_EP), str(ep), "--track", "sprint", "--lang", "vi"], check=True, capture_output=True)
            meta = json.loads((ep / ".rbv_episode.json").read_text(encoding="utf-8-sig"))
            self.assertEqual(meta.get("pipeline_mode"), "picture_first")
            self.assertEqual(meta.get("version"), "2.1.0")

            # VisualHead zero-chin-crease must be present in RigAndFaceKit.luau
            rig_src = (ep / "engine/roblox/RigAndFaceKit.luau").read_text(encoding="utf-8")
            self.assertIn("VisualHead", rig_src)
            self.assertIn("FaceControls", rig_src)

            # H3 Picture-First Lock: world_spec.json blocked before G1, script.json blocked before G3!
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep / "world_spec.json")}}})["decision"], "deny")
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep / "script.json")}}})["decision"], "deny")

            # After G1 passes, episode/ and world_spec.json are ALLOWED (0 ElevenLabs credits spent!) while script.json is STILL blocked until G3!
            (ep / "gates" / "log.jsonl").write_text(json.dumps({"gate": "G1", "status": "pass"}) + "\n", encoding="utf-8")
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep / "world_spec.json")}}})["decision"], "allow")
            self.assertEqual(run_guard({"hookEventName": "PreToolUse", "toolCall": {"name": "write_file", "args": {"Path": str(ep / "script.json")}}})["decision"], "deny")

            # H7 Credit Guard still blocks ElevenLabs sample before G4 script approval!
            d_samp = run_guard({"hookEventName": "PreToolUse", "cwd": str(ep), "toolCall": {"name": "run_command", "args": {"CommandLine": "python scripts/elevenlabs_tts.py --mode sample --voice-id v1"}}})
            self.assertEqual(d_samp["decision"], "deny")

            # Pacing v2.1.0 supports Dai-Ngan long combat shots (shot_max_sec == 8.0) & pure_action_gap_sec
            pacing = json.loads((ep / "standards/pacing.json").read_text(encoding="utf-8-sig"))
            self.assertGreaterEqual(pacing["tracks"]["sprint"]["shot_max_sec"], 8.0)
            self.assertIn("pure_action_gap_sec", pacing["tracks"]["sprint"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
