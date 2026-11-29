---
name: roblox-video
description: Use when creating, resuming, or auditing any 9:16 Roblox Studio story-video episode ("In This Town..." or "O Thi Tran Nay...") end-to-end with a single command — orchestrates all 7 linear Voice-First gates (G1..G7), credit-safe ElevenLabs [tags] preview and 1-sentence sample approval (H7, SC-11, VO-08), @Gneef Future lighting, 90-degree 60fps capture, and rv_cli.py anti-bypass QA.
---

# `/roblox-video` · All-in-One 7-Gate Roblox Story-Video Production Suite (`v1.3.0`)

One single skill drives the entire episode from blank folder to finished `1080x1920` `60 FPS` MP4. When invoked, automatically detect whether to **scaffold a new episode** or **resume at the next unfinished gate** (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`).

---

## 1. Entry Point: Auto-Scaffold or Auto-Resume (Always Run First)
1. **If no `.rbv_episode.json` exists yet** -> scaffold a clean episode workspace (never hand-copy files):
   ```bash
   python <suite>/tools/new_episode.py <episode_dir> --track sprint|flagship --lang vi|en
   ```
   - `--track sprint`: `42–78s` fast rule-twist short (`>= 28` shots, `4–12` `tts_blocks`).
   - `--track flagship`: `120–175s` Wave-3 narrative short (`>= 65` shots, `8–24` `tts_blocks`).
2. **If `.rbv_episode.json` already exists** -> check toolchain readiness and live gate state:
   ```bash
   python scripts/rv_cli.py doctor --stage <G> --json
   python scripts/rv_cli.py status --json
   ```
3. **Single Source of Truth:** Read exact numeric corridors from the episode's `standards/` (`voice_standard.json`, `pacing.json`, `lighting_and_camera.json`, `mix_targets.json`, `script_dna_db.json`) and role rules from `<suite>/roles/{orchestrator,executor,reviewer}.md`.

---

## 2. TOP RULE #1: ElevenLabs Credit-Safe Voice-First Order (`H3`, `H7`, `SC-11`, `VO-07`, `VO-08`)
ElevenLabs script+`[tags]` approval (`G2`) and voice recording (`G3`) sit **strictly at the very top BEFORE any Roblox Studio work (`G4..G7`)**. Synthesizing a whole episode in 1 shot is hard-blocked (`H7` + `VO-08`):
1. **Sweet-Spot `tts_blocks` (`75–240` chars, `1–2` sentences per block, `SC-11`):** Short enough that fixing 1 line costs only ~`140` credits without touching neighboring paragraphs; long enough for natural breath flow without 30 choppy API calls.
2. **Approve `[tags]` at `0` Credits FIRST (`G2`):** Run `python scripts/elevenlabs_tts.py --mode preview --script script.json`, present `qa/tts_preview.md` (every `B01..Bnn` + exact `[tags]` + 1-sentence sample + total char budget) to the user, and pass `G2` (`user_quote` in `gates/G2.review.md`) BEFORE spending 1 credit!
3. **Synthesize ONLY 1 Sample Sentence FIRST (`G3` Step 1, `H7`):** Run `--mode sample` (~`80–160` credits -> `qa/voice_sample.mp3`), let the user listen and approve, then unlock multi-block recording via:
   ```bash
   python scripts/rv_cli.py voice approve-sample --actor <orch_id> --quote "<verbatim user approval>"
   ```
4. **Record Per-Block (Cached) -> Assemble Master Clock (`G3` Steps 2–3):** Run `--mode block --block B01 ...` (or `--mode remaining`; untouched blocks cost `0` credits via SHA-1 cache), then `--mode assemble` (`0` credits: clamp silences + speed up BEFORE Whisper `words.json`, `VO-03`), get user sign-off on `G3`, and ONLY THEN unlock `G4` Roblox Studio!

---

## 3. Master 7-Gate Linear Pipeline & On-Demand Playbooks

Load ONLY the reference file for the gate you are currently executing:

| Gate | Stage | Reference Playbook to Read | Domain CI (`0` errors) | Mandatory Gate Lock |
| :--- | :--- | :--- | :--- | :--- |
| **`G1`** | Premise & `brief.md` | `references/g1-g2-script-and-blocks.md` | `rv_cli.py ci brief` (`SC-01`, `SC-02`, `SC-09`) | User `user_quote` in `gates/G1.review.md` (`LG-11`) |
| **`G2`** | 5-Knot `script.json` + `tts_blocks` & `[tags]` | `references/g1-g2-script-and-blocks.md` | `rv_cli.py ci script` (`SC-01..SC-11`, `VO-07`) | `0`-credit `qa/tts_preview.md` + `user_quote` (`LG-11`) |
| **`G3`** | 1-Sentence Sample -> Per-Block ElevenLabs | `references/g3-elevenlabs-playbook.md` | `rv_cli.py ci voice` (`VO-01..VO-08`) | `gates/G3.sample.json` (`H7`) + `user_quote` in `G3.review.md` |
| **`G4`** | Studio World, Cast, `LiveFaceRig v3` & Calibrated `@Gneef` `Future` | `references/g4-world-cast-and-lighting.md` | `rv_cli.py ci world` (`WD-01..WD-11`) | `read_file` cast + set sheets (`H6`) + `user_quote` |
| **`G5`** | `ActionPoseEngine` 4-Phase Animation, `90°` Roll & `60 FPS` Take | `references/g5-direction-and-90deg-capture.md` | `rv_cli.py ci shots` (`SH-01..SH-14`) | `8 FPS` strips + Independent Blind 9-Check Reviewer (`LG-08`, `LG-09`, `H6`) |
| **`G6`** | Foley/SFX, Ducking & Yellow ASS Captions | `references/g6-g7-audio-captions-delivery.md` | `rv_cli.py ci audio` (`AU-01..AU-05`) | `-14 LUFS`, `<= -1.0 dBTP`, `<= 3` words/card |
| **`G7`** | Sync-Flash Trim & Upright `1080x1920` MP4 | `references/g6-g7-audio-captions-delivery.md` | `rv_cli.py ci deliver` (`DL-01..DL-05`) | `1080x1920` upright + `read_file` `qa/final_check.jpg` (`H6`) |

---

## 4. Mandatory 5-Pillar Verification & Role-Log Invariants (`LG-01..LG-12`)
Every gate requires all 12 role-log & anti-bypass invariants green:
- **Pillar 1 — Live Domain CI (`LG-05`):** `qa/*_report.json` exists and passes with `0` errors.
- **Pillar 2 — Tamper-Evident Role Logs (`LG-01..LG-04`, `LG-06`, `LG-07`):** `logs/` directory exists (`LG-01`), unbroken SHA-256 `prev_hash` + record hash chain (`LG-02`), required role records present (`LG-03`), `init -> step -> complete` lifecycle (`LG-04`), and logged `output_hashes` (`LG-06`) + `input_hashes` (`LG-07`) match current on-disk files.
- **Pillar 3 — Blind Reviewer Separation (`LG-08`, `LG-09`):** On `G5`, `reviewer_id != executor_id` (`LG-08`) with `100%` 9-check shot coverage (`LG-09`).
- **Pillar 4 — Gate Order & User Approval (`LG-10`, `LG-11`):** Upstream `GATE_DEPS` passed (`LG-10`) and `gates/G*.review.md` contains verbatim `user_quote` on `G1/G2/G3/G4` (`LG-11`).
- **Pillar 5 — CLI & Hook Enforcement (`LG-12`, `H1..H7`):** Non-executor Orchestrator runs `rv_cli.py gate pass <G> --actor <orch_id> --json` (`LG-12`).
