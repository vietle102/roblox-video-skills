# Roblox Video Skills (`roblox-video-skills` · v1.0.0) — Mandatory Non-Bypass Rules

Applies to every primary agent, subagent, and swarm worker whenever working on a 9:16 Roblox Studio story-video episode (`"In This Town..."` / `"Ở Thị Trấn Này..."`) or any folder containing `.rbv_episode.json` or `.rbv_suite.json`.

## 1. Strict Skill Routing & Single Source of Truth
1. **Start with `rbv-router`** (`skills/rbv-router/SKILL.md`).
2. **Scaffold new episodes** with `python <suite>/tools/new_episode.py <dest> --track flagship|sprint --lang vi|en`. Never hand-copy folders or invent `.rbv_episode.json`.
3. **Load each phase's dedicated skill** before executing:
   - `G1`–`G2` Brief & Script: `rbv-script`
   - `G3` Master-Clock Voice & Alignment: `rbv-voice`
   - `G4` Roblox Studio World, Cast & `@Gneef` Future Lighting: `rbv-world-cast`
   - `G5` Player-Camera Direction, `90°` Roll & Playtest Capture: `rbv-direction`
   - `G6` SFX, BGM Ducking & Dynamic Yellow Captions: `rbv-audio-captions`
   - `G7` Sync-Flash Upright `1080x1920` Delivery & 12-Frame Audit: `rbv-delivery`
4. **Single Source of Truth:** Read exact numeric corridors from the episode's `standards/` (`pacing.json`, `voice_standard.json`, `lighting_and_camera.json`, `mix_targets.json`, `script_dna_db.json`). Never invent thresholds from memory.

## 2. 7-Gate DAG, Role Separation & 5-Pillar Verification
1. **Gate order:** `G1 -> G2 -> G3 || G4 -> G5 -> G6 -> G7`.
2. **Mandatory role prompts:** Read `roles/orchestrator.md`, `roles/executor.md`, or `roles/reviewer.md` matching your assigned role.
3. **Hash-chained logs (`LG-01..LG-12`):** Every Executor, Reviewer, and Orchestrator MUST log via `python scripts/rv_cli.py log init|step|complete` and pass `python scripts/rv_cli.py ci log --stage <G> --json` BEFORE `rv_cli.py gate check|pass <G>`.
4. **Separation of duties:** An Executor NEVER reviews shots it built (`LG-08`) and NEVER runs `gate pass`. A Reviewer NEVER edits episode files and audits visual sheets blind (without reading `shots.json`).
5. **User approval gates (`G1`, `G2`, `G4`):** Present evidence, wait for explicit confirmation, and record `user_quote` verbatim in `gates/G*.review.md`.
6. **Visual inspection proof (`H6`):** Open rendered JPEG/PNG sheets via `read_file` before submitting any review or passing `G4`/`G5`/`G7`. `hooks/rv_guard.py` enforces hard `PreToolUse` `deny` against read-only edits, log tampering, out-of-order writes, and blind passes.

## 3. Hard Roblox Visual Quality Locks (Zero Cheap AI Tells)
1. **Always start from `engine/place/Master_Gneef_Future_Baseplate.rbxlx`** (`Lighting.Technology = Future`, `AvatarJointUpgrade = Disabled`, `StreamingEnabled = false`).
2. **Zero `Enum.Material.Fabric` 3D-box clothing shells** (`WD-04`): Dress classic cylindrical-head R6/R15 rigs via `HumanoidDescription` real Catalog Shirt/Pants/Hair IDs, and strip all executable scripts from Creator Store models (`WD-07`).
3. **Trim silences & speed up voice BEFORE Whisper alignment** (`VO-03`): `words.json` is the immutable master clock for all shots, face swaps, captions, and SFX.
