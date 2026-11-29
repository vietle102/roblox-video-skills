# Changelog

## `v1.3.0` (2026-11-29)
- **Cinema Lighting & VFX Recalibration (`GneefFutureLighting.luau`, `Camera90DegDirector.client.luau`, `WD-11`):**
  - Recalibrated `day` (`ClockTime 15.6`, `Brightness <= 2.35`, `Exposure -0.10`, `camFill = 0`) & `warm_interior` (`ClockTime 19.2`) to stop ACES `#FFFFFF` daylight/bedroom blowouts.
  - Added dedicated **`interior_dramatic`** (reduces outdoor sky bleed so 1-sided window spots carve real face shadow wrap indoors) and **`blue_time_freeze`** (`Saturation = -0.78` monochrome world + `setSelectiveMonochromeWorld` preserving hero color).
  - Upgraded `CamFill` to a **35° off-axis, distance-scaled bounce light** (auto-disabled in bright daylight and scaled down in close-ups), added target-locked optional `setControlledDOF` bokeh, `disableCageShadows`, `clampSurfaceAlbedo` (`<= 215` RGB), and `createOrganicEnergyOrb` (`<= 1.2` stud Neon core + layered fire emitters + bounded `<= 1.6` PointLight).
- **Deterministic 4-Phase R6/R15 Keyframe & Facial Engine (`ActionPoseEngine.luau`, `LiveFaceRig.luau`, `SH-13`, `SH-14`):**
  - Added `engine/roblox/ActionPoseEngine.luau`: `evalT`-locked 4-phase action curves (*Anticipation -> Snap -> 1.15x Overshoot -> Settle + Moving Hold*), sub-shot `beats[]` timelines, `FNV-1a` `seededHash` crowd phase/speed/variant desync (fixing `#rec.name` length collisions), 4 non-clipping seated poses replacing `178130996`, **True Time-Freeze Snapshot** (`frozenAngles` preserving mid-action pose), stride-matched walk/prop locks (zero slow-mo ice-skating), Head-Lead & Torso-Offset, and 120ms cross-shot joint blending.
  - Upgraded `LiveFaceRig.luau` with `worry_wave` (`~`), `grit_teeth`, tighter `EyePowerLight <= 1.4` floor-safe clamping, and slow-mo-safe `evalFaceAtTime` (multi-beat `mood_beats`, deterministic blinks, `words.json` lip-sync, and `revealT` blue face-glow pulse).
  - Expanded `rv_lint.py` from `63 -> 66` two-way verified rules (`WD-11`, `SH-13`, `SH-14` + `SH-08` `intimacy_contact` spacing exception) and aligned `8 FPS` contact-sheet inspection in `G5`.

## `v1.2.0` (2026-11-28)
- **Single All-in-One Skill Consolidation (`/roblox-video`):** Consolidated the 7 fragmented `rbv-*` slash skills into **1 unified master skill** (`skills/roblox-video/SKILL.md`) backed by 5 progressive-disclosure gate playbooks in `skills/roblox-video/references/` (`g1-g2-script-and-blocks.md`, `g3-elevenlabs-playbook.md`, `g4-world-cast-and-lighting.md`, `g5-direction-and-90deg-capture.md`, `g6-g7-audio-captions-delivery.md`). Invoking `/roblox-video` once now orchestrates all 7 linear gates end-to-end without cluttering the Skills menu.

## `v1.1.0` (2026-11-27)
- **Voice-First Linear Top Pipeline (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`):** Moved ElevenLabs `[tag]` review and voice synthesis strictly ahead of Roblox Studio (`G4` world/cast requires `G3` PASS in `rv_lint.py` & `hooks/rv_guard.py` `H3`).
- **ElevenLabs Credit-Protection Protocol (`SC-11`, `VO-08`, `H7`):** Sweet-spot `tts_blocks` (`75–240` chars), `0`-credit `qa/tts_preview.md` `[tags]` sheet, 1-sentence sample audition (`--mode sample` + `rv_cli.py voice approve-sample`), and per-block SHA-1 cached takes.

## `v1.0.0` (2026-11-27)
- Initial release of `roblox-video-skills` (`Master_Gneef_Future_Baseplate.rbxlx`, Luau Studio modules, `60 FPS` `90°` capture, 60+ lint rules, and `PreToolUse` anti-bypass guard).
