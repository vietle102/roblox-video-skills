---
name: roblox-video
description: Use when creating, resuming, or auditing any 9:16 Roblox Studio story-video episode ("In This Town..." or "O Thi Tran Nay...") end-to-end with a single command — orchestrates all 7 linear Voice-First gates (G1..G7), credit-safe ElevenLabs [tags] preview and 1-sentence sample approval (H7, SC-11, VO-08), @Gneef Future lighting, 90-degree 60fps capture, and rv_cli.py anti-bypass QA.
---

# `/roblox-video` · All-in-One 7-Gate Roblox Story-Video Production Suite (`v2.0.0`)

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
ElevenLabs script+`[tags]` approval (`G2`) and block-by-block voice recording (`G3`) sit **strictly at the very top BEFORE any Roblox Studio work (`G4..G7`)**. Synthesizing a whole episode in 1 shot is hard-blocked (`H7` + `VO-08`):
1. **Sweet-Spot `tts_blocks` (`75–240` chars, `1–2` sentences per block, `SC-11`):** Short enough that fixing 1 block never burns credits on neighboring paragraphs; long enough for natural breath flow without 30 choppy calls.
2. **Model-Guide Check + Approve `[tags]` at `0` Credits FIRST (`G2`):** Run `creative_get_model_guide("<model_id>")` FIRST (`0` credits): plain unhyphenated English words ONLY on `eleven_v4`/`v3` (never `[matter-of-fact]`), **NO `[softly]`/`[whispers]` on narration** (whisper tags are strictly for whispered character dialogue inside quotes; use `[serious]` or `0` tags for clear grounded narration). Run `python scripts/elevenlabs_tts.py --mode preview --script script.json`, show `qa/tts_preview.md` to the user, and wait for explicit `G2` approval (`user_quote` in `gates/G2.review.md`) BEFORE spending 1 credit (never assume choosing a voice name alone approves TTS generation!).
3. **Synthesize ONLY `1` Take (`generations_count: 1`) of `B01` FIRST (`G3` Step 1, `H7`):** Always pass **`generations_count: 1`** on ElevenLabs MCP `creative_generate_speech` (never default `2`!), reuse one `flow_id`, render `qa/blocks_x115/B01_x115.mp3` at target speed (`1.15x`), **listen with `read_file` yourself first**, then send BOTH `B01_x115.mp3` and `qa/voice_sample.mp3` to the user and lock `gates/G3.sample.json` via `rv_cli.py voice approve-sample` (reusing `.cache/elevenlabs/B01.mp3` for `0` extra credits).
4. **Block-by-Block Review (`B02..Bnn`) -> Master Clock (`G3` Steps 2–3):** Synthesize `1` take per block (`generations_count: 1`), immediately render each `qa/blocks_x115/B*_x115.mp3`, inspect via `read_file`, and **present every individual block (`B02_x115.mp3`, `B03_x115.mp3`...) for user approval** (only batch all remaining blocks without intermediate per-block handoff if user explicitly requests it). Fix any `VO-05` dead-air flag at `0` credits via `WHISPER_MODEL=small` + surgical silence trimming (`qa/_raw_backup/` preserved), run `--mode assemble` (`VO-03`), get `user_quote` in `gates/G3.review.md`, and ONLY THEN unlock `G4` Roblox Studio!

---

## 3. Master 7-Gate Linear Pipeline & On-Demand Playbooks

Load ONLY the reference file for the gate you are currently executing:

| Gate | Stage | Reference Playbook to Read | Domain CI (`0` errors) | Mandatory Gate Lock |
| :--- | :--- | :--- | :--- | :--- |
| **`G1`** | Premise & `brief.md` | `references/g1-g2-script-and-blocks.md` | `rv_cli.py ci brief` (`SC-01`, `SC-02`, `SC-09`) | User `user_quote` in `gates/G1.review.md` (`LG-11`) |
| **`G2`** | 5-Knot `script.json` + `tts_blocks` & `[tags]` | `references/g1-g2-script-and-blocks.md` | `rv_cli.py ci script` (`SC-01..SC-11`, `VO-07`) | `0`-credit `qa/tts_preview.md` + `user_quote` (`LG-11`) |
| **`G3`** | `1`-Take Sample -> Block-by-Block `x1.15` Review | `references/g3-elevenlabs-playbook.md` | `rv_cli.py ci voice` (`VO-01..VO-08`) | `gates/G3.sample.json` (`H7`), `qa/blocks_x115/B*_x115.mp3` & `user_quote` in `G3.review.md` |
| **`G4`** | Studio World, Seamless R15/R6 Cast, `CombatVFXKit` & `@Gneef` `Future` v2.0 | `references/g4-world-cast-and-lighting.md` | `rv_cli.py ci world` (`WD-01..WD-14`) | `read_file` cast + set sheets (`H6`) + `user_quote` |
| **`G5`** | Pre-Roll Cinema Camera v2.0, Combat `ActionPoseEngine` v2.0, `90°` Roll & `60 FPS` | `references/g5-direction-and-90deg-capture.md` | `rv_cli.py ci shots` (`SH-01..SH-16`) | `8 FPS` motion-arc strips + Independent Blind 9-Check Reviewer (`LG-08`, `LG-09`, `H6`) |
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
