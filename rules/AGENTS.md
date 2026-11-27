# Roblox Video Skills (`roblox-video-skills` · v1.1.0) — Mandatory Non-Bypass Rules

Applies to every primary agent, subagent, and swarm worker whenever working on a 9:16 Roblox Studio story-video episode (`"In This Town..."` / `"Ở Thị Trấn Này..."`) or any folder containing `.rbv_episode.json` or `.rbv_suite.json`.

## 1. TOP RULE #1: ElevenLabs Credit-Protection & Voice-First Order (Zero Wasted Credits)
1. **Voice-First Linear Gate Order (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`):** ElevenLabs script+tag review (`G2`) and voice synthesis (`G3`) sit strictly AT THE TOP of production. NEVER open or build Roblox Studio worlds/cast (`G4..G7`) until `G3` (Master-Clock Voice) has passed (`H3`).
2. **NEVER synthesize an entire episode in 1 shot (`SC-11`, `VO-08`, `H7`):**
   - **Sweet-Spot `tts_blocks` (`75–240` chars, `1–2` sentences each, `4–12` blocks for Sprint / `8–24` for Flagship):** Short enough that fixing 1 line never burns credits on a huge paragraph, long enough for natural breath continuity without 30 choppy calls.
   - **Step A — Approve Script + `[tags]` FIRST (`0` credits, Gate `G2`):** Run `python scripts/elevenlabs_tts.py --mode preview`, show `qa/tts_preview.md` (every block + exact `[tags]` + char estimate) to the user, and record verbatim `user_quote` in `gates/G2.review.md` BEFORE spending 1 credit.
   - **Step B — Synthesize ONLY 1 Sample Sentence FIRST (`G3` Audition, `H7`):** Run `python scripts/elevenlabs_tts.py --mode sample --voice-id <ID>`, let the user listen to `qa/voice_sample.mp3`, and record approval via `python scripts/rv_cli.py voice approve-sample --actor <orch_id> --quote "..."` (`gates/G3.sample.json`). `hooks/rv_guard.py` (`H7`) hard-blocks `--mode block|remaining` until that 1-sentence sample is approved!
   - **Step C — Per-Block Cached Synthesis & Master-Clock Assembly (`G3` Final):** Synthesize per block (`--mode block --block B01 ...` or `--mode remaining`, SHA-1 cached per block), run `--mode assemble` (clamp silences + speed up BEFORE Whisper `words.json`, `VO-03`), and record `user_quote` in `gates/G3.review.md`.

## 2. Strict Skill Routing & Single Source of Truth
1. **Start with `rbv-router`** (`skills/rbv-router/SKILL.md`) and scaffold with `python <suite>/tools/new_episode.py <dest> --track flagship|sprint --lang vi|en`.
2. **Load each phase's dedicated skill** before executing:
   - `G1`–`G2` Brief, Segmented `tts_blocks` & Pre-Spend `[tags]` Review: `rbv-script`
   - `G3` 1-Sentence Sample Audition, Per-Block ElevenLabs & Master-Clock Alignment: `rbv-voice`
   - `G4` Roblox Studio World, Cast & `@Gneef` Future Lighting (unlocks AFTER `G3`): `rbv-world-cast`
   - `G5` Player-Camera Direction, `90°` Roll & Playtest Capture: `rbv-direction`
   - `G6` SFX, BGM Ducking & Dynamic Yellow Captions: `rbv-audio-captions`
   - `G7` Sync-Flash Upright `1080x1920` Delivery & 12-Frame Audit: `rbv-delivery`
3. **Single Source of Truth:** Read exact numeric corridors from `standards/` (`voice_standard.json`, `pacing.json`, `lighting_and_camera.json`, `mix_targets.json`, `script_dna_db.json`).

## 3. Role Separation, Hash-Chained Logs & Roblox Visual Quality Locks
1. **Separation of duties (`LG-01..LG-12`):** Read `roles/{orchestrator,executor,reviewer}.md`. Every actor logs via `rv_cli.py log init|step|complete`. Executor NEVER self-approves samples/gates or blind-reviews its own shots (`LG-08`).
2. **User approval gates (`G1`, `G2`, `G3` sample + final, `G4`):** Record verbatim `user_quote` in `gates/G*.review.md` (`LG-11`). Open rendered visual sheets via `read_file` before passing `G4`/`G5`/`G7` (`H6`).
3. **Hard Roblox Visual Locks:** Start from `engine/place/Master_Gneef_Future_Baseplate.rbxlx` (`Future` lighting, `AvatarJointUpgrade = Disabled`, `WD-01..WD-02`), dress cylindrical-head rigs via Catalog `HumanoidDescription` (zero `Enum.Material.Fabric` 3D-box clothes, `WD-04`), and strip Creator Store scripts (`WD-07`).
