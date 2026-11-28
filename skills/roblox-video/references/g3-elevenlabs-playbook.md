# Gate `G3` Playbook — Credit-Safe ElevenLabs Recording, `[tags]` Hygiene & Master Clock

Gate `G3` runs **immediately after `G2` and BEFORE any Roblox Studio work (`G4..G7`)** (`H3`). Read `standards/voice_standard.json` and `standards/pacing.json` first.

---

## 1. Mandatory 3-Step Credit-Safe Recording (`H7`, `VO-08`)

### Step 1 — Synthesize ONLY 1 Sentence Sample (~`80–160` credits)
Requires `G2` passed in `gates/log.jsonl` (preset auto-matches `script.json["tts_model"]`):
```bash
python scripts/elevenlabs_tts.py --mode sample --script script.json --voice-id <VOICE_ID>
```
- Synthesizes **only 1 sentence** (`qa/voice_sample.mp3`). Present it to the user to approve voice timbre and `[tag]` behavior.
- Once approved, Orchestrator writes the tamper-verified approval lock (`gates/G3.sample.json`, recording `sample_sha256`, `script_sha256`, `voice_id`, `preset`):
  ```bash
  python scripts/rv_cli.py voice approve-sample --actor <orch_id> --quote "<verbatim user approval>"
  ```
  *(Hook `H7` blocks `--mode block|remaining|assemble` and blocks raw `api.elevenlabs.io` calls until this lock exists and matches `script.json`!)*

### Step 2 — Per-Block Cached Synthesis (`75–240` chars each -> `qa/voice_blocks_manifest.json`)
```bash
# Record specific block(s) surgically:
python scripts/elevenlabs_tts.py --mode block --block B01 B02 --script script.json --voice-id <VOICE_ID>

# Record all remaining blocks (each cached by SHA-1 in .cache/elevenlabs/):
python scripts/elevenlabs_tts.py --mode remaining --script script.json --voice-id <VOICE_ID>

# Re-roll a single block's inflection even if tts_text is unchanged (bypasses local cache for B04 only):
python scripts/elevenlabs_tts.py --force-retake --mode block --block B04 --script script.json --voice-id <VOICE_ID>
```
- Editing or re-rolling 1 block re-synthesizes **only that ~150-char block**; all unchanged blocks cost **`0` credits**, verified by per-block `text_sha1` in `qa/voice_blocks_manifest.json` (`VO-08`).

### Step 3 — Assemble Master Clock (`0` credits, `VO-01..VO-06`)
Clamp silences (`0.11s`, max gap `<= 450 ms`, `VO-05`) + apply gentle `atempo` (`1.12–1.22x`) **FIRST**, then run Whisper alignment **SECOND** (`VO-03`: `words.json` mtime `>= narration.wav` mtime, `>= 24000 Hz` `VO-01`, non-empty `VO-02`, duration in track corridor `VO-04`, pace/coverage in corridor `VO-06`):
```bash
python scripts/elevenlabs_tts.py --mode assemble --script script.json --speed 1.16
python scripts/rv_cli.py ci voice --json
```
Present `narration.wav` to the user, record verbatim `user_quote` in `gates/G3.review.md`, and pass `G3`.

---

## 2. How to Tag & Format Naturally on ElevenLabs (`VO-07` Cheat Sheet)

| Preset | Model | Sliders (`stability` / `similarity` / `style`) | Tag Policy |
| :--- | :--- | :--- | :--- |
| **`v3_storyteller` / `v4_storyteller`** | `eleven_v3` / `eleven_v4` | `0.45–0.48` / `0.75` / `0.12–0.15` | **Supports `[tags]`!** Max **1–2 short English vocal tags** per block (`[matter-of-fact]`, `[deadpan]`, `[curious]`, `[tense]`, `[ominous]`, `[whispers]`, `[sighs]`, `[amused]`). |
| **`intown_natural`** | `eleven_multilingual_v2` | `0.52` / `0.78` / `0.00` | **Zero `[tags]`!** `v2` does NOT parse tags. Control cadence via `,`, `...`, and `previous_text`/`next_text`. |

### 4 Hard Bans Checked Automatically by `VO-07`
1. **NO Vietnamese/non-ASCII inside `[...]`** (`[thì thầm]`, `[hốt hoảng]` breaks Vietnamese tones).
2. **NO stacking `> 2` tags** (`[screaming][terrified][fast]` causes voice cracking and theatrical overacting).
3. **NO `[speaking quickly]`/`[fast]` + `[whispers]`/`[yawns]`/`[sighs]`/`[laughs]`** (causes robotic time-warping; use FFmpeg `--speed` in `--mode assemble` instead).
4. **NO physical body/camera tags** (`[grinning]`, `[standing]`, `[walking]`, `[pointing]`).

### 2 Prosody Formatting Habits That Save Retakes
- **Join Clauses Smoothly:** Connect setup clauses with `,` and *"nên"* / *"nhưng"* instead of chopping every 4 words with periods `.` (prevents `-8 to -10 semitone` newsreader drops).
- **Spell Numbers Out in `tts_text`:** Write `"ba mươi phân"` / `"một mét tư"` in `tts_text` while keeping `"30cm"` / `"1m4"` in `lines[].text` for captions.
