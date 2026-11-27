# ElevenLabs Credit-Safe & Natural Storytelling Playbook (`rbv-voice`)

Distilled from empirical prosody measurements on million-like `"In This Town"` Shorts (`NARRATION_STUDY_2026-11-20`, `intown_v1`, `celoalze`, and ElevenLabs `v3`/`v4` vs `multilingual_v2` behavior).

---

## 1. Credit-Safe 4-Stage Recording Protocol (`SC-11`, `VO-08`, `H7`)

Never send an entire script to ElevenLabs at once: if 1 word has a strange inflection, regenerating a 1,800-character take wastes 1,800 credits and alters lines that were already good!

1. **Sweet-Spot `tts_blocks` (`75–240` chars, `1–2` sentences each):**
   - **Too long (`> 240` chars / whole script):** Expensive to re-roll; 1 bad word ruins a whole paragraph.
   - **Too short (`< 60` chars / 3-word fragments):** Requires 30+ API calls and causes newsreader `-8 to -10 semitone` pitch drops on every fragment.
   - **Sweet spot (`75–240` chars, `4–12` blocks per Short):** Natural breath flow, only `6–10` blocks per Short, and any retake costs only ~`140` credits while keeping all other blocks cached (`0` credits)!
2. **Stage 1 — `--mode preview` (`0` credits, Gate `G2`):** Generates `qa/tts_preview.md` showing every `B01..Bnn`, its exact `[tags]`, and total char budget for user approval BEFORE spending any credits.
3. **Stage 2 — `--mode sample` (~`80–160` credits, Gate `G3` Audition):** Synthesizes **ONLY 1 sentence** (`qa/voice_sample.mp3`). User listens and approves via `rv_cli.py voice approve-sample --quote "..."` (`gates/G3.sample.json`).
4. **Stage 3 & 4 — `--mode block` / `--mode remaining` -> `--mode assemble`:** Synthesizes approved blocks individually (SHA-1 cached in `.cache/elevenlabs/`), trims silences + speeds up audio FIRST, and runs Whisper alignment SECOND (`VO-03`).

---

## 2. How to Tag Naturally on ElevenLabs (`VO-07` Cheat Sheet)

### Rule A — Match `[tags]` to the Model
| Preset | Model | Sliders (`stability` / `similarity` / `style`) | Tag Policy |
| :--- | :--- | :--- | :--- |
| **`v3_storyteller` / `v4_storyteller`** | `eleven_v3` / `eleven_v4` | `0.45–0.48` / `0.75` / `0.12–0.15` | **Supports `[tags]`!** Use at most **1 subtle English vocal tag** at block/clause start. |
| **`intown_natural`** | `eleven_multilingual_v2` | `0.52` / `0.78` / `0.00` | **Zero `[tags]`!** `v2` does NOT parse tags (reads them aloud or warps Vietnamese tones). Shape delivery with `,`, `...`, and `previous_text`/`next_text`. |

### Rule B — Safe English Vocal Tags Allowlist (`eleven_v3` / `eleven_v4`)
Even when the script is in **Vietnamese**, `[tags]` MUST be written in **short ASCII English vocal cues**:
- **Cold-open / Rule setup (`K1`):** `[matter-of-fact]`, `[deadpan]`, `[serious]`
- **Curiosity / Clues (`K2`):** `[curious]`, `[warm]`, `[playful]`
- **Escalating danger (`K3`):** `[tense]`, `[ominous]`, `[urgent]`
- **Secret / Rule-hack (`K4`):** `[whispers]`, `[sighs]`, `[amused]`, `[proud]`
- **Final callback (`K5`):** `[deadpan]`, `[chuckles]`

### Rule C — 4 Hard Tag Bans Checked Automatically by `VO-07`
1. **NO Vietnamese/non-ASCII inside `[...]`:** `[thì thầm]`, `[hốt hoảng]` corrupts Vietnamese tones on `v3`/`v4`.
2. **NO tag stacking (`> 2` tags):** `[terrified][screaming][fast]` causes voice cracking and "cải lương" overacting. Viral `"In This Town"` works by deadpan contrast!
3. **NO speed + physiological tag collision:** Never combine `[speaking quickly]`/`[fast]` with `[whispers]`, `[yawns]`, `[sighs]`, or `[laughs]` (causes robotic time-warping). Achieve brisk pace via FFmpeg silence trimming + `atempo = 1.15x` in `--mode assemble` instead!
4. **NO physical camera/body actions:** Never write `[grinning]`, `[standing]`, `[walking]`, `[pointing]` (`v3`/`v4` invents weird throat noises).

---

## 3. Text Formatting Tips That Save Retakes
1. **Spell Numbers & Abbreviations Out in `tts_text`:** Write `"ba mươi phân"` / `"một mét tư"` in `tts_text` (while keeping `"30cm"` / `"1m4"` in `lines[].text` for captions) so TTS never slurs digits.
2. **Join Clauses Smoothly:** Connect setup clauses with `,` and *"nên"* / *"nhưng"* instead of chopping every 4 words with periods `.`.
