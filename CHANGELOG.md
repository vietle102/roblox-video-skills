# Changelog

## `v1.1.0` (2026-11-27)
- **Voice-First Linear Top Pipeline (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`):** Moved ElevenLabs `[tag]` review and voice synthesis strictly ahead of Roblox Studio (`G4` world/cast now requires `G3` PASS in `rv_lint.py` & `hooks/rv_guard.py` `H3`).
- **ElevenLabs Credit-Protection Protocol (`SC-11`, `VO-08`, `H7`):**
  - Enforced sweet-spot `tts_blocks` (`75–240` chars, `1–2` sentences per block; `4–12` blocks for Sprint, `8–24` for Flagship) + `0`-credit `qa/tts_preview.md` `[tags]` approval sheet before passing `G2`.
  - Upgraded `scripts/elevenlabs_tts.py` into 4 surgical modes: `--mode preview` (`0` credits), `--mode sample` (**1 sentence only** -> `qa/voice_sample.mp3`), `--mode block` / `--mode remaining` (per-block SHA-1 cached takes), and `--mode assemble` (`0` credits).
  - Added `rv_cli.py voice approve-sample --quote "..."` (`gates/G3.sample.json`) and `PreToolUse` Guard `H7` blocking raw `api.elevenlabs.io` bypasses, pre-`G2` TTS spend, and multi-block synthesis before 1-sentence sample approval.
  - Added `G3` to `USER_APPROVAL_GATES` requiring verbatim `user_quote` in `gates/G3.review.md`.

## `v1.0.0` (2026-11-27)
- Initial unified release of `roblox-video-skills`:
  - 7 modular skills (`rbv-router`, `rbv-script`, `rbv-voice`, `rbv-world-cast`, `rbv-direction`, `rbv-audio-captions`, `rbv-delivery`).
  - Pre-baked `Master_Gneef_Future_Baseplate.rbxlx` (`Lighting.Technology = Future`, `AvatarJointUpgrade = Disabled`, `StreamingEnabled = false`).
  - Luau Studio engine (`GneefFutureLighting.luau`, `RigAndFaceKit.luau`, `Camera90DegDirector.client.luau`) + Windows 60 FPS `h264_nvenc` `ClipCursor` recorder & `transpose=2` upright `1080x1920` assembler (`capture_90deg_win.py`).
  - Deterministic domain & role-log lint rules in `rv_lint.py` + `rv_cli.py`, plus `PreToolUse` guard `hooks/rv_guard.py` (`H1..H6`).
