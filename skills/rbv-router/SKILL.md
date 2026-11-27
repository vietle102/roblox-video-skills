---
name: rbv-router
description: Use when starting, resuming, auditing, or scaffolding any 9:16 Roblox Studio story-video episode ("In This Town..." or "O Thi Tran Nay..."), or working inside any folder containing .rbv_episode.json — enforces the Voice-First linear 7-gate DAG (G1..G7), ElevenLabs credit-safe per-block synthesis (H7, SC-11, VO-08), role separation, and rv_cli.py verification gates.
---

# rbv-router · Voice-First 7-Gate Router & ElevenLabs Credit Guard

## 1. Priority #1: ElevenLabs Credit-Safe Voice-First Protocol (`H7`, `SC-11`, `VO-08`)
Before touching Roblox Studio (`G4..G7`), lock the script, `[tags]`, and ElevenLabs voice at the very top with zero wasted credits:
1. **Gate `G2` (`0` credits):** Segment `script.json` into sweet-spot `tts_blocks` (`75–240` chars, `1–2` sentences each — never 1 giant episode take and never 30 tiny fragments), run `python scripts/elevenlabs_tts.py --mode preview`, and get the user's explicit approval on `qa/tts_preview.md` (`[tags]` + char count) BEFORE any TTS call.
2. **Gate `G3` Step A (`1` sentence only):** Run `python scripts/elevenlabs_tts.py --mode sample --voice-id <ID>` -> generates ONLY 1 sentence (`qa/voice_sample.mp3`). Present it to the user and lock approval with `python scripts/rv_cli.py voice approve-sample --actor <orch_id> --quote "..."` (`gates/G3.sample.json`). Hook `H7` blocks multi-block synthesis until this passes!
3. **Gate `G3` Step B (Per-block cached takes -> Master Clock):** Synthesize per block (`--mode block --block B01 ...` or `--mode remaining`), run `--mode assemble` (`0` credits: silence trim + speed BEFORE Whisper `words.json`, `VO-03`), and get user sign-off on `G3` BEFORE unlocking `G4` Studio World!

## 2. Episode Scaffolding & Status
1. **New episode:** Scaffold via `python <suite>/tools/new_episode.py <dest> --track flagship|sprint --lang vi|en`.
2. **Existing episode:** Run `python scripts/rv_cli.py status --json` (`passed_gates` + `voice_sample_approved`).

## 3. Strict Linear 7-Gate DAG (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`)

| Gate | Stage | Active Skill | Required Domain CI | Mandatory Gate Lock |
|---|---|---|---|---|
| `G1` | Premise & Brief | `rbv-script` | `rv_cli.py ci brief` | Verbatim `user_quote` in `gates/G1.review.md` (`LG-11`) |
| `G2` | Segmented Script & `[tags]` | `rbv-script` | `rv_cli.py ci script` (`SC-01..SC-11`, `VO-07`) | `qa/tts_preview.md` (`0` credits) + `user_quote` (`LG-11`) |
| `G3` | ElevenLabs Voice (Sample -> Blocks) | `rbv-voice` | `rv_cli.py ci voice` (`VO-01..VO-08`) | `gates/G3.sample.json` (`H7`) + `user_quote` in `G3.review.md` |
| `G4` | Studio World & Cast *(after `G3`!)* | `rbv-world-cast` | `rv_cli.py ci world` (`WD-01..WD-10`) | `read_file` cast + set sheets (`H6`) + `user_quote` |
| `G5` | Direction & `90°` Take | `rbv-direction` | `rv_cli.py ci shots` (`SH-01..SH-12`) | Blind 9-check Reviewer (`LG-08`, `LG-09`) + `read_file` (`H6`) |
| `G6` | SFX & Yellow Captions | `rbv-audio-captions` | `rv_cli.py ci audio` (`AU-01..AU-05`) | `-14 LUFS`, `-1.0 dBTP`, safe-zone ASS |
| `G7` | Upright `1080x1920` Delivery | `rbv-delivery` | `rv_cli.py ci deliver` (`DL-01..DL-05`) | `1080x1920` upright + `read_file` `qa/final_check.jpg` (`H6`) |

## 4. Mandatory Role Separation & 5-Pillar Gate Flow
Read `<suite>/roles/{orchestrator,executor,reviewer}.md` matching your assigned role:
```bash
python scripts/rv_cli.py doctor --stage <G> --json
python scripts/rv_cli.py ci <domain> --json
python scripts/rv_cli.py ci log --stage <G> --role all --json
python scripts/rv_cli.py gate check <G> --json
python scripts/rv_cli.py gate pass <G> --actor <orchestrator_id> --json
```
Every gate requires all 5 pillars green (`LG-01..LG-12`): **(1)** Live Domain CI = `0` errors, **(2)** Executor hash-chained log + fresh output SHAs (`LG-02`, `LG-04`, `LG-06`), **(3)** Independent Blind Reviewer (`LG-08`, `LG-09` on `G5`), **(4)** `gates/G*.review.md` (+ `user_quote` on `G1/G2/G3/G4`, `LG-11`), and **(5)** `hooks/rv_guard.py` `H1..H7` enforcement (`LG-12`).
