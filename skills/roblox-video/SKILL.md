---
name: roblox-video
description: Use when creating, resuming, or auditing any 9:16 Roblox Studio story-video episode ("In This Town..." or "O Thi Tran Nay...") end-to-end with a single command — orchestrates the v2.3.0 Picture-First Action 7-gate pipeline (and legacy Voice-First mode), Lightweight 3-Ring World Craft playbook (GeometryService carving, Cluster Method, 60fps budget), 3D Cinematography Director playbook & 11-archetype Camera90DegDirector (combat_one_shot + lateralDriftStuds, impact_lens_rush, ground_skim, attachToPart), real KeyframeSequence sourcing, flexible 0.8-18s Dai-Ngan pacing, credit-safe ElevenLabs [tags] & 1-sentence sample approval (H7, SC-11, VO-08), @Gneef Future lighting, 90-degree 60fps capture, and rv_cli.py anti-bypass QA.
---

# `/roblox-video` · All-in-One 7-Gate Roblox Story-Video Production Suite (`v2.3.0`)

One single skill drives the entire episode from blank folder to finished `1080x1920` `60 FPS` MP4. When invoked, automatically detect whether to **scaffold a new episode** (defaulting to **`--mode picture-first`**) or **resume at the next unfinished gate**.

---

## 1. Entry Point: Auto-Scaffold or Auto-Resume (Always Run First)
1. **If no `.rbv_episode.json` exists yet** -> scaffold a clean episode workspace (never hand-copy files):
   ```bash
   python <suite>/tools/new_episode.py <episode_dir> --track sprint|flagship --lang vi|en --mode picture-first
   ```
   - `--mode picture-first` (**v2.1.0 Default**): `G1 Brief -> G2 World/Cast -> G3 Full-Speed Animation & Capture -> G4 Picture-Fitted Script & [tags] -> G5 ElevenLabs Voice -> G6 Audio/Captions -> G7 Final Master`. Build & capture 100% real-speed animation FIRST (`0` credits!), then fit Vietnamese/English narration cleanly to exact captured scene durations (`~4.3` VN words/s @ `1.15x`) with intentional `1.5–3.5s` **Pure-Action No-VO Beats (`pure_action_gaps`)**!
   - `--mode voice-first` (Legacy): `G1 Brief -> G2 Script -> G3 Voice -> G4 World -> G5 Shots -> G6 Audio -> G7 Final`.
   - `--track sprint`: `42–128s` fast rule-twist short (`>= 12` shots, flexible `0.8–18s` per shot, `4–12` `tts_blocks`).
   - `--track flagship`: `120–175s` Wave-3 narrative short (`>= 24` shots, flexible `0.8–18s` per shot, `8–24` `tts_blocks`).
2. **If `.rbv_episode.json` already exists** -> check toolchain readiness and live gate state:
   ```bash
   python scripts/rv_cli.py doctor --stage <G> --json
   python scripts/rv_cli.py status --json
   ```
3. **Single Source of Truth:** Read exact numeric corridors from the episode's `standards/` (`voice_standard.json`, `pacing.json`, `lighting_and_camera.json`, `mix_targets.json`, `script_dna_db.json`) and role rules from `<suite>/roles/{orchestrator,executor,reviewer}.md`.

---

## 2. TOP RULES: Full-Speed Action Craft + ElevenLabs Credit Protection (`H3`, `H7`, `SC-11`, `VO-07`, `VO-08`)
1. **Zero Artificial Slow-Mo & Action-Driven Dài–Ngắn Cutting:**
   - **Long Action / 1-Take Shots (`3.0–18.0s`):** NEVER cut mechanically on a fixed `1.7s` timer! Keep continuous combat combos, sword swings (`0.18–0.22s` whip-fast `150°` arcs with `raY`/`wYaw`/`tY` synced `0.00s` to `slashArc`/`Hitstop`/`slimeDeflect`), punches, chases, and reveals as long as needed (`>= 3.2–4.3` studs actor spacing, **Continuity Lock** so `evalPathLocomotion` never turns an actor's back on `spec.lookAt`).
   - **Short Reaction/Insert Cuts (`0.8–1.9s`) & Multi-Angle Tension Cuts:** Cut fast ONLY on facial reactions, inserts, and Jackie Chan angle shifts to hold tension at 100% physical speed.
   - **Pure-Action No-VO Beats (`1.5–3.5s`):** Leave declared `pure_action_gaps` in `script.json` during peak fights so SFX + Impact Frames + music carry the beat without voiceover (exempt from `VO-05`).
   - **Zero-Chin-Crease `VisualHead` & `<= 10` Drops Guard:** `RigAndFaceKit.ensureClassicCylindricalHead` automatically hides R15 Dynamic Head `FaceControls` and welds a smooth `VisualHead` cylinder. Re-capture any Studio take with `> 10` frame drops, and verify with **Dense 72-frame audit sheets** + **`10–12 FPS` motion-arc strips**.
   - **Real `KeyframeSequence` & Studio MCP AI Asset Sourcing:** For complex combat/choreography, prioritize real `KeyframeSequence` clips scrubbed upload-free via `ActionPoseEngine.registerClip` / `evalAnimationClip` from 3 sources: (1) Creator Store free `AnimSaves` (`search_asset`/`insert_asset`, sanitized via `WD-07`), (2) Roblox Studio MCP's built-in `generate_animation` (plus `generate_mesh`/`generate_scene`/`generate_texture` for sculpted sets/props), and (3) free Adobe Mixamo `.fbx` mocap imported onto R15 rigs.
2. **ElevenLabs Credit Protection (NEVER synthesize an episode in 1 shot — `H7`, `SC-11`, `VO-08`):**
   - **Sweet-Spot `tts_blocks` (`75–240` chars, `1–2` sentences per block, `SC-11`)** fitted to exact captured scene timecodes (`~4.3` VN words/s @ `1.15x`).
   - **Approve `[tags]` at `0` Credits FIRST (`G4` in `picture-first` / `G2` in `voice-first`):** Check `creative_get_model_guide("<model_id>")` (`0` credits; plain unhyphenated words; NO `[softly]`/`[whispers]` on narration). Run `elevenlabs_tts.py --mode preview`, show `qa/tts_preview.md`, and wait for verbatim `user_quote`.
   - **Synthesize ONLY `1` Take (`generations_count: 1`) of `B01` FIRST (`H7`),** listen via `read_file`, present `B01_x115.mp3` + `qa/voice_sample.mp3`, lock `gates/G3.sample.json` via `rv_cli.py voice approve-sample`, then synthesize `B02..Bnn` block-by-block (`generations_count: 1`) for user review.

---

## 3. Master 7-Gate Linear Pipeline (`v2.1.0 Picture-First` Default) & Playbooks

Load ONLY the reference file for the gate you are currently executing:

| Gate (`picture-first` / `voice-first`) | Stage | Reference Playbook | Domain CI (`0` errors) | Mandatory Gate Lock |
| :--- | :--- | :--- | :--- | :--- |
| **`G1` / `G1`** | Premise, 5-Knot Spine & Pure-Action Beats (`brief.md`) | `references/g1-g2-script-and-blocks.md` | `rv_cli.py ci brief` (`SC-01`, `SC-02`, `SC-09`) | User `user_quote` in `gates/G1.review.md` (`LG-11`) |
| **`G2` / `G4`** | Lightweight 3-Ring World (`world-environment-craft.md`), Seamless R15 (`VisualHead`) & `@Gneef` `Future` | `references/g4-world-cast-and-lighting.md` + `references/world-environment-craft.md` | `rv_cli.py ci world` (`WD-01..WD-14`) | `read_file` cast + set sheets (`H6`) + `user_quote` |
| **`G3` / `G5`** | Full-Speed Direction, 3D Cinematography (`cinematography-director.md`), Dài–Ngắn Cuts & `90°` `60 FPS` (`<= 10` drops) | `references/g5-direction-and-90deg-capture.md` + `references/cinematography-director.md` | `rv_cli.py ci shots` (`SH-01..SH-16`) | Dense 72-frame + `10 FPS` arc strips + Blind 9-Check Reviewer (`LG-08`, `LG-09`, `H6`) |
| **`G4` / `G2`** | Picture-Fitted `script.json`, `pure_action_gaps`, `tts_blocks` & `[tags]` | `references/g1-g2-script-and-blocks.md` | `rv_cli.py ci script` (`SC-01..SC-11`, `VO-07`) | `0`-credit `qa/tts_preview.md` + `user_quote` (`LG-11`) |
| **`G5` / `G3`** | `1`-Take Sample -> Block-by-Block `x1.15` Voice Review | `references/g3-elevenlabs-playbook.md` | `rv_cli.py ci voice` (`VO-01..VO-08`) | `gates/G3.sample.json` (`H7`), `qa/blocks_x115/B*_x115.mp3` & `user_quote` |
| **`G6` / `G6`** | Layered SFX, Underscore, Ducking & Yellow ASS Captions | `references/g6-g7-audio-captions-delivery.md` | `rv_cli.py ci audio` (`AU-01..AU-05`) | `-14 LUFS`, `<= -1.0 dBTP`, `<= 3` words/card |
| **`G7` / `G7`** | Sync-Flash Trim & Upright `1080x1920` `60 FPS` MP4 | `references/g6-g7-audio-captions-delivery.md` | `rv_cli.py ci deliver` (`DL-01..DL-05`) | `1080x1920` upright + `read_file` `qa/final_check.jpg` (`H6`) |

---

## 4. Mandatory 5-Pillar Verification & Role-Log Invariants (`LG-01..LG-12`)
Every gate requires all 12 role-log & anti-bypass invariants green:
- **Pillar 1 — Live Domain CI (`LG-05`):** `qa/*_report.json` exists and passes with `0` errors.
- **Pillar 2 — Tamper-Evident Role Logs (`LG-01..LG-04`, `LG-06`, `LG-07`):** `logs/` directory exists (`LG-01`), unbroken SHA-256 `prev_hash` + record hash chain (`LG-02`), required role records present (`LG-03`), `init -> step -> complete` lifecycle (`LG-04`), and logged `output_hashes` (`LG-06`) + `input_hashes` (`LG-07`) match current on-disk files.
- **Pillar 3 — Blind Reviewer Separation (`LG-08`, `LG-09`):** On `G5`, `reviewer_id != executor_id` (`LG-08`) with `100%` 9-check shot coverage (`LG-09`).
- **Pillar 4 — Gate Order & User Approval (`LG-10`, `LG-11`):** Upstream `GATE_DEPS` passed (`LG-10`) and `gates/G*.review.md` contains verbatim `user_quote` on `G1/G2/G3/G4` (`LG-11`).
- **Pillar 5 — CLI & Hook Enforcement (`LG-12`, `H1..H7`):** Non-executor Orchestrator runs `rv_cli.py gate pass <G> --actor <orch_id> --json` (`LG-12`).
