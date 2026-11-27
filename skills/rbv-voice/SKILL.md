---
name: rbv-voice
description: Use when synthesizing narration audio with ElevenLabs or local TTS, fixing unnatural [audio tags], trimming pauses, applying speed/pitch DSP, or running Whisper alignment for Gate G3 — enforces standards/voice_standard.json corridors, VO-07 tag hygiene, and VO-01..VO-07 verification.
---

# rbv-voice · Gate `G3` ("Voice Is The Master Clock" & Natural ElevenLabs Delivery)

Read `standards/voice_standard.json`, `standards/pacing.json`, and `references/elevenlabs-playbook.md` BEFORE writing `tts_text` or spending any ElevenLabs credits.

## 1. Natural ElevenLabs Synthesis (`VO-07` & `scripts/elevenlabs_tts.py`)
To prevent theatrical overacting, robotic pitch drops, or slurred Vietnamese tones:
1. **Pick the Right Preset (`references/elevenlabs-playbook.md`):**
   - **Vietnamese or Deadpan `"In This Town"` (`--preset intown_natural`, Recommended):** Uses `eleven_multilingual_v2` (`stability=0.52, similarity_boost=0.78, style=0.00`), **zero `[tags]`**, groups 2–4 lines per paragraph, and passes `previous_text`/`next_text` for seamless breath continuity.
   - **Expressive `v3`/`v4` (`--preset v3_storyteller` or `v4_storyteller`):** Uses `Stability 0.45–0.48`, `Style 0.12–0.15`, and at most **1 subtle English vocal tag per paragraph** (`[matter-of-fact]`, `[curious]`, `[deadpan]`, `[tense]`, `[whispers]`).
2. **Hard Tag Hygiene Bans (`VO-07` — checked before TTS spend!):**
   - Never put Vietnamese/non-ASCII words inside `[...]` (`[thì thầm]`, `[hốt hoảng]`).
   - Never stack `> 2` tags on one line (`[screaming][crying][fast]`).
   - Never combine `[speaking quickly]`/`[fast]` with `[whispers]`, `[yawns]`, `[sighs]`, or `[laughs]`.
   - Never put physical actions inside `[...]` (`[standing]`, `[grinning]`, `[pointing]`).
3. **Run Paragraph-Grouped Synthesis + Post-FX + Alignment:**
   ```bash
   python scripts/elevenlabs_tts.py --script script.json --voice-id <VOICE_ID> --preset intown_natural --speed 1.16
   ```

## 2. The Master-Clock Ordering Invariant (`VO-01..VO-06`)
Every shot cut, camera spline, face swap, SFX cue, and yellow caption word in `G5`–`G7` locks to `words.json`:
1. **Trim Silences & Speed Up FIRST:** Clamp intra-sentence pauses (`50–120 ms`) and sentence pauses (`80–220 ms`, max gap `<= 450 ms`, `VO-05`), apply gentle `atempo` (`1.10–1.35x`) -> finalize `narration.wav` (`>= 24000 Hz`, `VO-01`).
2. **Run Whisper Alignment SECOND (`VO-03`):** `words.json` mtime MUST be `>= narration.wav` mtime (`VO-03`), with speech rate inside `standards/pacing.json` (`VO-06`).
3. Verify with `python scripts/rv_cli.py ci voice --json` (`0` errors), complete Executor log, write `gates/G3.review.md`, and pass `G3`.
