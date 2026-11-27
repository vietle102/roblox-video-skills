---
name: rbv-voice
description: Use when synthesizing narration audio, trimming pauses, applying speed/pitch DSP, or running Whisper word-level alignment for Gate G3 — enforces the Master Clock invariant (trim and speed BEFORE Whisper alignment), standards/voice_standard.json corridors, and VO-01..VO-06 verification.
---

# rbv-voice · Gate `G3` ("Voice Is The Master Clock")

Read `standards/voice_standard.json` and `standards/pacing.json` before synthesizing or processing audio.

## 1. The Master-Clock Ordering Invariant (`VO-03`)
Every shot cut, camera spline, face swap, SFX cue, and yellow caption word in `G5`–`G7` locks to `words.json`. Never align before trimming:
1. **Joined-Sentence Synthesis:** Synthesize multi-shot sentences in ONE continuous breath (`join_multi_shot_sentences: true`) so prosody flows naturally across rapid `1.2s` cuts.
2. **FFmpeg Silence Clamp & Speed DSP FIRST:**
   - Clamp intra-sentence pauses to `50–120 ms` and inter-sentence pauses to `80–220 ms` (`0` gaps `> 450 ms`, `VO-05`).
   - Apply speed multiplier inside `standards/voice_standard.json` (`1.10–1.35x`), `highpass=f=85`, `+3 dB` presence at `3.5 kHz`, peak normalized to `-1.5 dBFS` -> save final `narration.wav` (`>= 24000 Hz`, `VO-01`).
3. **Word-Level Alignment SECOND (`words.json`):**
   - Run `faster-whisper` / Forced Alignment **strictly AFTER `narration.wav` is finalized** (`words.json` mtime MUST be `>= narration.wav` mtime, `VO-03`).
   - Output `words.json` as `{"words": [{"w": "token", "s": 0.00, "e": 0.18, "emph": false}, ...]}`.

## 2. Verification & Sign-Off
Run `python scripts/rv_cli.py ci voice --json` (`VO-01..VO-06`: sample rate, timestamp monotonicity, post-trim mtime freshness, track duration corridor, max gap `<= 450 ms`, WPM/SPM corridor, and `>= 98%` token coverage), complete Executor log, write `gates/G3.review.md`, and pass `G3`.
