# Changelog

## `v1.2.0` (2026-11-28)
- **Single All-in-One Skill Consolidation (`/roblox-video`):** Consolidated the 7 fragmented `rbv-*` slash skills into **1 unified master skill** (`skills/roblox-video/SKILL.md`) backed by 5 progressive-disclosure gate playbooks in `skills/roblox-video/references/` (`g1-g2-script-and-blocks.md`, `g3-elevenlabs-playbook.md`, `g4-world-cast-and-lighting.md`, `g5-direction-and-90deg-capture.md`, `g6-g7-audio-captions-delivery.md`). Invoking `/roblox-video` once now orchestrates all 7 linear gates end-to-end without cluttering the Skills menu.

## `v1.1.0` (2026-11-27)
- **Voice-First Linear Top Pipeline (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`):** Moved ElevenLabs `[tag]` review and voice synthesis strictly ahead of Roblox Studio (`G4` world/cast requires `G3` PASS in `rv_lint.py` & `hooks/rv_guard.py` `H3`).
- **ElevenLabs Credit-Protection Protocol (`SC-11`, `VO-08`, `H7`):** Sweet-spot `tts_blocks` (`75–240` chars), `0`-credit `qa/tts_preview.md` `[tags]` sheet, 1-sentence sample audition (`--mode sample` + `rv_cli.py voice approve-sample`), and per-block SHA-1 cached takes.

## `v1.0.0` (2026-11-27)
- Initial release of `roblox-video-skills` (`Master_Gneef_Future_Baseplate.rbxlx`, Luau Studio modules, `60 FPS` `90°` capture, 60+ lint rules, and `PreToolUse` anti-bypass guard).
