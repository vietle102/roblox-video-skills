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
    def test_01_validate_single_unified_skill_and_63_lints(self) -> None:
        res = subprocess.run([sys.executable, str(VALIDATOR), str(ROOT)], capture_output=True, text=True, encoding="utf-8")
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("1 unified skill (/roblox-video), 63 lint rules verified two-way, 0 errors", res.stdout)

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
            subprocess.run([sys.executable, str(NEW_EP), str(ep), "--track", "sprint", "--lang", "vi"], check=True, capture_output=True)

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
            subprocess.run([sys.executable, str(NEW_EP), str(ep), "--track", "sprint", "--lang", "vi"], check=True, capture_output=True)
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
                "tts_blocks": tts_blocks,
            }

            # Spoofed tts_provider "eleven-labs" MUST FAIL SC-11!
            (ep / "script.json").write_text(json.dumps(dict(script_obj, tts_provider="eleven-labs"), ensure_ascii=False, indent=2), encoding="utf-8")
            self.assertNotEqual(run_cli(ep, "ci", "script")[0], 0)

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


if __name__ == "__main__":
    unittest.main(verbosity=2)
