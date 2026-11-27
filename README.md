# Roblox Video Skills (`roblox-video-skills` · `v1.1.0`)

Voice-First anti-bypass 7-gate AI production suite for viral vertical (`9:16`, `1080x1920`) Roblox Studio story shorts (*"In This Town..."* / *"Ở Thị Trấn Này..."*).

Unifies battle-tested techniques from `laSenu/roblox-in-this-town`, `@Gneef` visual forensics, `Zubairxuba/roblox-horror-shorts`, `HitanshG07/AI-Vid`, `Simply Azan` (`90°` sideways full-HD camera roll), ElevenLabs credit-safe per-block synthesis, and `story-video-skills` 5-pillar anti-bypass verification (`hooks/rv_guard.py` + `scripts/rv_cli.py`).

## Quick Start
```bash
python tools/doctor.py
python tools/validate_skills.py
python tools/new_episode.py <episode_dir> --track sprint --lang vi
```

## Voice-First Linear 7-Gate DAG (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`)
- `rbv-router`: Strict linear Voice-First 7-Gate DAG, ElevenLabs credit lock (`H7`), role separation (`Executor != Reviewer`), `LG-01..LG-12`.
- `rbv-script`: Gates `G1` & `G2` (`SC-01..SC-11`, `VO-07` — Active Physical Machine premise + 5-Knot Rule-Hack + sweet-spot `75–240` char `tts_blocks` with `[tags]` + `0`-credit `qa/tts_preview.md` user approval before spending TTS credits).
- `rbv-voice`: Gate `G3` (`VO-01..VO-08`, `H7` — **1-sentence sample audition first** (`qa/voice_sample.mp3` + `rv_cli.py voice approve-sample`), then per-block cached ElevenLabs synthesis, then silence trim & speed BEFORE Whisper `words.json` Master Clock — unlocks `G4`).
- `rbv-world-cast`: Gate `G4` (`WD-01..WD-10` — `Master_Gneef_Future_Baseplate.rbxlx` Future ShadowMap lighting, `CamFill`, Creator Store script sanitizer, Catalog R6/R15 outfits, `SurfaceGui 400 PPS` faces).
- `rbv-direction`: Gate `G5` (`SH-01..SH-12` — Catmull-Rom Player-Camera, living-town depth, `90°` sideways camera roll, `capture_90deg_win.py` 60 FPS capture, blind 9-check Reviewer QA).
- `rbv-audio-captions`: Gate `G6` (`AU-01..AU-05` — Variant-rotated SFX, `-14 LUFS`, 1–3 word yellow `*emph*` ASS captions).
- `rbv-delivery`: Gate `G7` (`DL-01..DL-05` — Sync-flash auto-trim, `transpose=2` upright `1080x1920` muxing, 12-frame `qa/final_check.jpg` spot check).
