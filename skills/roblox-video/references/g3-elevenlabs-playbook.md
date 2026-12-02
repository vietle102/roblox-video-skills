# Gate `G3` Playbook — Credit-Safe Block-by-Block ElevenLabs Recording, `[tags]` Hygiene & Master Clock

Gate `G3` runs **immediately after `G2` and BEFORE any Roblox Studio work (`G4..G7`)** (`H3`). Read `standards/voice_standard.json`, `standards/pacing.json`, and call `creative_get_model_guide("<model_id>")` (`0` credits) first.

---

## 1. Mandatory Credit-Safe Block-by-Block Recording (`H7`, `VO-08`)

### Pre-Flight Discipline (`0` Credits)
1. **Never assume voice selection = TTS go-ahead:** Wait for explicit user confirmation of `qa/tts_preview.md` (`G2`) before running ANY ElevenLabs generation.
2. **MCP Parameter Lock:** Whenever calling `creative_generate_speech`:
   - **ALWAYS pass `generations_count: 1`** (never leave the MCP default `2`, which silently doubles credit usage!).
   - Call `creative_create_flow` once per episode and pass that single `flow_id` to every block call.

### Step 1 — Synthesize ONLY `1` Take of `B01` First & Audition at Target Speed (`1.15x`)
Requires `G2` passed in `gates/log.jsonl`:
- **REST/API Key path (`elevenlabs_tts.py`):**
  ```bash
  python scripts/elevenlabs_tts.py --mode sample --script script.json --voice-id <VOICE_ID>
  ```
- **ElevenLabs MCP path:** Generate **ONLY `B01`** (`generations_count: 1`, `<= 180` chars) -> save identical raw MP3 bytes to BOTH `qa/voice_sample.mp3` AND `.cache/elevenlabs/B01.mp3` (so approved `B01` is reused for `0` extra credits!).
- **Mandatory `x1.15` Render + Self-Audit BEFORE User Review:**
  Render `qa/blocks_x115/B01_x115.mp3` using the exact assembly DSP filter (`silenceremove=stop_periods=-1:stop_duration=0.20:stop_threshold=-38dB:stop_silence=0.11,atempo=1.150,highpass=f=80,acompressor=threshold=-16dB:ratio=1.8:attack=15:release=200,loudnorm=I=-14:TP=-1.5:LRA=9 -ar 48000 -ac 1`) and **listen to BOTH `qa/voice_sample.mp3` and `qa/blocks_x115/B01_x115.mp3` via `read_file` yourself first** to catch whispering (`[softly]` bug), slurred words, or misread numerals.
- Present **`B01_x115.mp3`** (primary speed-matched audition) + `qa/voice_sample.mp3` to the user. Once approved, Orchestrator writes `gates/G3.sample.json`:
  ```bash
  python scripts/rv_cli.py voice approve-sample --actor <orch_id> --quote "<verbatim user approval>"
  ```
  *(Hook `H7` blocks `--mode block|remaining|assemble` and raw `api.elevenlabs.io` calls until this lock exists and matches `script.json`!)*

### Step 2 — Block-by-Block Synthesis & User Approval (`B02..Bnn` -> `qa/blocks_x115/`)
- **Default Rule — Let User Review Each Block (`B02`, `B03`...):**
  - Generate **`1` take (`generations_count: 1`)** per block (`--mode block --block B02` or MCP per-block), save to `.cache/elevenlabs/Bxx.mp3`, render `qa/blocks_x115/Bxx_x115.mp3` immediately, **listen via `read_file` first**, and **deliver the clickable `qa/blocks_x115/Bxx_x115.mp3` links so the user can review and approve individual blocks** (`B02`, `B03`... `Bnn`)!
  - Only run all remaining blocks without intermediate per-block pauses if the user **explicitly** asks to batch all remaining blocks, and STILL present every `qa/blocks_x115/B01_x115.mp3 .. Bnn_x115.mp3` link cleanly as soon as they finish downloading!
- **Retake Rule:** Fixing any 1 block re-synthesizes **only that ~140-char block** (`1` take only, `--force-retake` if REST); untouched neighbor blocks remain cached at **`0` credits** (`qa/voice_blocks_manifest.json`, `VO-08`).
- **Register MCP Takes (`0` credits):**
  ```bash
  python scripts/elevenlabs_tts.py --mode register-mcp --script script.json --voice-id <VOICE_ID>
  ```

### Step 3 — Assemble Master Clock (`0` credits, `VO-01..VO-06`) & Zero-Credit `VO-05` Troubleshooting
Clamp silences (`0.11s`, max gap `<= 450 ms`, `VO-05`) + apply `atempo` (`1.15x`) **FIRST**, then run Whisper alignment **SECOND** (`VO-03`: `words.json` mtime `>= narration.wav` mtime, `>= 24000 Hz` `VO-01`, non-empty `VO-02`, duration in corridor `VO-04`, pace/coverage in corridor `VO-06`):
```bash
python scripts/elevenlabs_tts.py --mode assemble --script script.json --speed 1.15
python scripts/rv_cli.py ci voice --json
```
**If `ci voice` flags `VO-05` (`Max silence gap > 450 ms`) on clean audio — NEVER spend ElevenLabs credits retaking cleanly spoken blocks!** Fix at **`0` credits**:
1. Inspect real acoustic silences via FFmpeg (`ffmpeg -i narration.wav -af "silencedetect=noise=-34dB:d=0.05" -f null -`) and top gaps in `words.json`.
2. Whisper `base` often mis-aligns soft consonants (`b`, `g`, `k`) or breath tails -> re-run `--mode assemble` with `$env:WHISPER_MODEL="small"` (`0` credits).
3. Note `silenceremove` skips pauses `< 0.20s`, MP3 encoder priming adds `26–50 ms` per boundary, and soft inhales (`-28..-36 dB`, e.g. before `[nervous]`) sit above `-38 dB`. **Back up originals** to `qa/_raw_backup/` first, then surgically trim ONLY pure non-speech dead-air/breath padding in the offending `.cache/elevenlabs/B*.mp3` (`10–15 ms` fades/crossfades, zero spoken syllables cut), refresh `qa/blocks_x115/`, re-run `--mode register-mcp` -> `--mode assemble` -> `ci voice`, and listen via `read_file` to verify clean continuity.

Present `narration.wav` + `qa/narration_x115.mp3` + all `B01..Bnn` takes to the user, record verbatim `user_quote` in `gates/G3.review.md`, and pass `G3`.

---

## 2. How to Tag & Format Naturally on ElevenLabs (`VO-07` Cheat Sheet)

| Preset | Model | Sliders (`stability` / `similarity` / `style`) | Tag Policy |
| :--- | :--- | :--- | :--- |
| **`v3_storyteller` / `v4_storyteller`** | `eleven_v3` / `eleven_v4` | `0.45–0.48` / `0.75` / `0.12–0.15` | **Plain unhyphenated words ONLY!** Max **1–2** short English vocal tags (`[happy]`, `[serious]`, `[curious]`, `[nervous]`, `[sarcastic]`, `[surprised]`, `[excited]`, `[dramatically]`, `[cautiously]`), or **`0` tags** on neutral narration. |
| **`intown_natural`** | `eleven_multilingual_v2` | `0.52` / `0.78` / `0.00` | **Zero `[tags]`!** `v2` does NOT parse tags. Control cadence via `,`, `...`, and `previous_text`/`next_text`. |

### 6 Hard Bans Checked by `VO-07` & Orchestrator Self-Audit
1. **NO hyphenated `[tags]`** (`[matter-of-fact]`, `[high-pitched]`) — violates `eleven_v4`/`v3` *"Plain words, no hyphens"* guide.
2. **NO whispering on narration (`[softly]`, `[whispers]`, `[whispering]`):** On Vietnamese voices (`Ngoc Cuong`), `[softly]` drops straight into breathy whispering and destroys clarity/flow. **ONLY** use `[whispers]` inside or directly introducing whispered character dialogue quotes (`“...”`); use **`[serious]`** or **`0` tags** when narration needs a slightly lower, grounded tone. Avoid `[tired]` / `[sighs]` / `[ominous]` on upbeat stories unless explicitly requested.
3. **NO Vietnamese/non-ASCII inside `[...]`** (`[thì thầm]`, `[hốt hoảng]` breaks Vietnamese tones).
4. **NO stacking `> 2` tags** (`[screaming][terrified][fast]` causes voice cracking and theatrical overacting).
5. **NO `[speaking quickly]`/`[fast]` + `[whispers]`/`[yawns]`/`[sighs]`/`[laughs]`** (causes robotic time-warping; use FFmpeg `--speed` in `--mode assemble` instead).
6. **NO physical body/camera tags** (`[grinning]`, `[standing]`, `[walking]`, `[pointing]`).

### 2 Prosody Formatting Habits That Save Retakes
- **Join Clauses Smoothly:** Connect setup clauses with `,` and *"nên"* / *"nhưng"* instead of chopping every 4 words with periods `.` (prevents `-8 to -10 semitone` newsreader drops), and leave neutral blocks untagged so tags change only when mood shifts.
- **Spell Numbers Out in Vietnamese in `tts_text`:** Write `"mười lăm"`, `"bảy phân"`, `"mười một nhát"` in `tts_text` (preventing English `"fifteen"`/`"eleven"` bleed) while keeping digits (`"15"`, `"7 phân"`, `"11 nhát"`) in `lines[].text` for captions.
