# Changelog

## `v1.0.0` (2026-11-27)
- Initial unified release of `roblox-video-skills`:
  - 7 modular skills (`rbv-router`, `rbv-script`, `rbv-voice`, `rbv-world-cast`, `rbv-direction`, `rbv-audio-captions`, `rbv-delivery`).
  - Pre-baked `Master_Gneef_Future_Baseplate.rbxlx` (`Lighting.Technology = Future`, `AvatarJointUpgrade = Disabled`, `StreamingEnabled = false`).
  - Luau Studio engine (`GneefFutureLighting.luau`, `RigAndFaceKit.luau`, `Camera90DegDirector.client.luau`) + Windows 60 FPS `h264_nvenc` `ClipCursor` recorder & `transpose=2` upright `1080x1920` assembler (`capture_90deg_win.py`).
  - 41 deterministic domain & role-log lint rules (`SC-01..SC-10`, `VO-01..VO-06`, `WD-01..WD-10`, `SH-01..SH-12`, `AU-01..AU-05`, `DL-01..DL-05`, `LG-01..LG-12`) in `rv_lint.py` + `rv_cli.py`.
  - Native Antigravity `PreToolUse` guard `hooks/rv_guard.py` (`H1..H6`) scoped strictly to `.rbv_episode.json` workspaces (zero collision with 2D `.episode.json` workspaces).
