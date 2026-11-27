---
name: rbv-voice
description: Use when auditioning a 1-sentence ElevenLabs sample, synthesizing sweet-spot tts_blocks one by one, fixing unnatural [audio tags], trimming pauses, or running Whisper alignment for Gate G3 — enforces zero-waste credit guards (H7, VO-07, VO-08) and Master-Clock ordering (VO-01..VO-06) before Roblox Studio G4 unlocks.
---

# rbv-voice · Gate `G3` (Top-of-Pipeline Credit-Safe ElevenLabs & Master Clock)

Gate `G3` runs **right at the top after `G2` and BEFORE any Roblox Studio work (`G4..G7`)** (`H3`). Read `standards/voice_standard.json`, `standards/pacing.json`, and `references/elevenlabs-playbook.md` BEFORE calling ElevenLabs.

## 1. Mandatory 3-Step Credit-Safe ElevenLabs Workflow (`H7`, `VO-07`, `VO-08`)
Synthesizing a whole episode in 1 shot is **strictly forbidden** (`H7` + `VO-08`). Always execute in 3 surgical steps:

### Step 1 — Synthesize ONLY 1 Sentence Sample for User Approval (~80–160 credits)
Requires `G2` passed (user already approved `tts_blocks` + `[tags]` in `qa/tts_preview.md`):
```bash
python scripts/elevenlabs_tts.py --mode sample --script script.json --voice-id <VOICE_ID> --preset v3_storyteller
```
- Extracts **only 1 sentence** from `B01` (or `--block Bxx`) -> saves `qa/voice_sample.mp3`.
- Present `qa/voice_sample.mp3` to the user to verify voice timbre and `[tag]` naturalness.
- Once approved, Orchestrator unlocks multi-block recording:
  ```bash
  python scripts/rv_cli.py voice approve-sample --actor <orch_id> --quote "<verbatim user approval>"
  ```
  *(Hook `H7` hard-denies `--mode block|remaining|assemble` until `gates/G3.sample.json` exists!)*

### Step 2 — Synthesize Per-Block (`75–240` chars each, SHA-1 Cached Independently)
Record individual blocks or remaining approved blocks — never 1 giant paragraph:
```bash
# Option A: Record specific block(s) one by one (recommended for surgical control)
python scripts/elevenlabs_tts.py --mode block --block B01 B02 --script script.json --voice-id <VOICE_ID> --preset v3_storyteller

# Option B: Record all remaining uncached blocks (each block cached separately in .cache/elevenlabs/)
python scripts/elevenlabs_tts.py --mode remaining --script script.json --voice-id <VOICE_ID> --preset v3_storyteller
```
- If 1 block sounds off later, edit ONLY that block in `script.json` (or pass `--force-retake --mode block --block B04`): all other blocks stay cached at **`0` credits**!

### Step 3 — Assemble Master Clock (`0` credits, `VO-01..VO-06`)
Concatenate per-block MP3s, clamp pauses (`0.11s`) + gentle `atempo` (`1.12–1.22x`) **FIRST**, then run Whisper word alignment **SECOND** (`VO-03`: `words.json` mtime `>= narration.wav` mtime):
```bash
python scripts/elevenlabs_tts.py --mode assemble --script script.json --speed 1.16
python scripts/rv_cli.py ci voice --json
```
Present `narration.wav` to the user, record verbatim `user_quote` in `gates/G3.review.md`, and pass `G3` to unlock `G4` (Roblox Studio)!

## 2. Tag Hygiene Summary (`VO-07` — Full Guide in `references/elevenlabs-playbook.md`)
- **`v3_storyteller` / `v4_storyteller` (`eleven_v3` / `eleven_v4`):** Max **1–2 short English vocal tags** per block (`[matter-of-fact]`, `[curious]`, `[deadpan]`, `[tense]`, `[ominous]`, `[whispers]`, `[sighs]`). Zero Vietnamese tags (`[thì thầm]`), zero physical actions (`[grinning]`), zero `[fast]` + `[whispers]` collisions.
- **`intown_natural` (`eleven_multilingual_v2`):** **Zero `[tags]`** (uses `,`, `...`, and `previous_text`/`next_text` context).
