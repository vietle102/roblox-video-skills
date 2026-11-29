# Roblox Video Skills (`roblox-video-skills` · v1.3.0) — Mandatory Non-Bypass Rules

Applies to every primary agent, subagent, and swarm worker whenever working on a 9:16 Roblox Studio story-video episode (`"In This Town..."` / `"Ở Thị Trấn Này..."`) or any folder containing `.rbv_episode.json` or `.rbv_suite.json`.

## 1. TOP RULE #1: ElevenLabs Credit-Protection & Voice-First Order (Zero Wasted Credits)
1. **Voice-First Linear Gate Order (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`):** ElevenLabs script+tag review (`G2`) and voice synthesis (`G3`) sit strictly AT THE TOP of production. NEVER open or build Roblox Studio worlds/cast (`G4..G7`) until `G3` (Master-Clock Voice) has passed (`H3`).
2. **NEVER synthesize an entire episode in 1 shot (`SC-11`, `VO-08`, `H7`):**
   - **Sweet-Spot `tts_blocks` (`75–240` chars, `1–2` sentences each, `4–12` blocks for Sprint / `8–24` for Flagship):** Short enough that fixing 1 line never burns credits on a huge paragraph, long enough for natural breath continuity without 30 choppy calls.
   - **Step A — Approve Script + `[tags]` FIRST (`0` credits, Gate `G2`):** Run `python scripts/elevenlabs_tts.py --mode preview`, show `qa/tts_preview.md` (every block + exact `[tags]` + char estimate) to the user, and record verbatim `user_quote` in `gates/G2.review.md` BEFORE spending 1 credit.
   - **Step B — Synthesize ONLY 1 Sample Sentence FIRST (`G3` Audition, `H7`):** Run `python scripts/elevenlabs_tts.py --mode sample --voice-id <ID>`, let the user listen to `qa/voice_sample.mp3`, and record approval via `python scripts/rv_cli.py voice approve-sample --actor <orch_id> --quote "..."` (`gates/G3.sample.json`). `hooks/rv_guard.py` (`H7`) hard-blocks `--mode block|remaining` until that 1-sentence sample is approved!
   - **Step C — Per-Block Cached Synthesis & Master-Clock Assembly (`G3` Final):** Synthesize per block (`--mode block --block B01 ...` or `--mode remaining`, SHA-1 cached per block), run `--mode assemble` (clamp silences + speed up BEFORE Whisper `words.json`, `VO-03`), and record `user_quote` in `gates/G3.review.md`.

## 2. Single Unified Skill Entry Point (`/roblox-video`)
1. **Always load the unified master skill `roblox-video`** (`skills/roblox-video/SKILL.md`), then read only the active gate's playbook under `skills/roblox-video/references/`:
   - `G1`–`G2`: `references/g1-g2-script-and-blocks.md`
   - `G3`: `references/g3-elevenlabs-playbook.md`
   - `G4`: `references/g4-world-cast-and-lighting.md`
   - `G5`: `references/g5-direction-and-90deg-capture.md`
   - `G6`–`G7`: `references/g6-g7-audio-captions-delivery.md`
2. **Scaffold new episodes** with `python <suite>/tools/new_episode.py <dest> --track sprint|flagship --lang vi|en` and read exact numeric corridors from `standards/*.json`.

## 3. Role Separation, Hash-Chained Logs & Roblox Visual Quality Locks
1. **Separation of duties (`LG-01..LG-12`):** Read `roles/{orchestrator,executor,reviewer}.md`. Every actor logs via `rv_cli.py log init|step|complete`. Executor NEVER self-approves samples/gates or blind-reviews its own shots (`LG-08`).
2. **User approval gates (`G1`, `G2`, `G3` sample + final, `G4`):** Record verbatim `user_quote` in `gates/G*.review.md` (`LG-11`). Open rendered visual sheets via `read_file` before passing `G4`/`G5`/`G7` (`H6`).
3. **Hard Roblox Visual, Lighting & Motion Locks (`WD-01..WD-11`, `SH-01..SH-14`):** Start from `engine/place/Master_Gneef_Future_Baseplate.rbxlx` (`Future` lighting, `AvatarJointUpgrade = Disabled`, `WD-01..WD-02`), calibrate indoors with `interior_dramatic` / `warm_interior` and time-freeze with `blue_time_freeze` (`setSelectiveMonochromeWorld`), keep floor/stone albedos `<= 215` and VFX `PointLight <= 1.8`, use canonical hero **Nhím** (Real Madrid white jersey `82391534754595` — or matching uniform in academy/school stories — dark baggy jeans `81906245925985`, `Short Black Messy Hair` `6346833550`, skin `#d89b70`), drive 4-phase action curves & `FNV-1a` crowd desync via `ActionPoseEngine.luau` + `LiveFaceRig.evalFaceAtTime` (never `#rec.name`, cloned `POSES.frozen`, or static 2s holds), use curved **`LiveFaceRig v3`** (`engine/roblox/LiveFaceRig.luau`) for speaking/hero cast and filtered **`FacePack.RANDOM`** `Head` decals for background crowd (never flat floating `SharpFaceCard` rectangles), and strip Creator Store scripts (`WD-07`).
