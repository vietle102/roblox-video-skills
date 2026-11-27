# ElevenLabs Natural Storytelling Playbook (`rbv-voice`)

Distilled from empirical prosody measurements on million-like `"In This Town"` Shorts (`NARRATION_STUDY_2026-11-20`, `intown_v1`, `celoalze`, and ElevenLabs `v3`/`v4` vs `multilingual_v2` behavior).

---

## 1. Why `[tags]` Make ElevenLabs Sound Unnatural (5 Root Causes & Fixes)

1. **Wrong Model for `[tags]`:**
   - **Only `eleven_v3` and `eleven_v4`** parse inline `[audio tags]`.
   - `eleven_multilingual_v2`, `eleven_turbo_v2_5`, and `eleven_flash_v2_5` do **NOT** support `[tags]` — leaving `[whispers]` in text either gets read aloud literally or warps breath cadence. Strip all `[...]` tags when using v2/v2.5!
2. **Over-Stacking Dramatic Tags + Low `Stability` + High `Style` ("Cải Lương" Overacting):**
   - Viral `"In This Town"` narrators do **NOT** scream or hyperventilate from line 1. The comedy/tension comes from **deadpan, matter-of-fact delivery** over an absurd town rule.
   - Stacking `[terrified][screaming][fast]` with `Stability = 0.0` and `Style > 0.40` causes `eleven_v3`/`v4` to crack, gasp unnaturally, and swing pitch erratically.
   - **Fix:** Keep `Stability = 0.40–0.55` and `Style = 0.00–0.18` (`0.0` on `multilingual_v2`). Use at most **1 subtle delivery tag per paragraph**, never 3 tags in a row.
3. **Mixing `[speaking quickly]` with Physiological Tags (`[whispers]`, `[yawns]`, `[sighs]`, `[laughs]`):**
   - Empirically proven failure (`VOICE_SPEC v6.1`): combining `[speaking quickly]` or `[fast]` with `[whispers]`, `[yawns]`, or `[sighs]` creates robotic time-warped artifacts. Paragraphs containing whisper/yawn/laugh cues MUST omit speed tags.
4. **Non-English or Physical Stage-Direction Tags:**
   - Writing Vietnamese inside brackets (`[thì thầm]`, `[hốt hoảng]`) on `eleven_v3`/`v4` destabilizes Vietnamese lexical tones (dấu hỏi/ngã/nặng). Always write tags in **short English vocal-delivery terms** (`[whispers]`, `[curious]`, `[matter-of-fact]`).
   - Never use physical camera/body actions (`[grinning]`, `[standing up]`, `[looking around]`) — `v3`/`v4` tries to invent sound effects or strange throat noises.
5. **1-Line API Calls Without Context + Using `[fast]` Instead of Post-FX Silence Trimming:**
   - Calling TTS on isolated 4-word lines makes every sentence drop `-8 to -10 semitones` at the period ("newsreader cadence") and rushes short punchlines (`6.2 words/s` vs `5.0 words/s`).
   - Tags like `[fast, urgent]` barely raise raw WPM (`~185 WPM`) — they only make the voice sound panicked and breathless!
   - **Fix:** Group **2–4 sentences (`80–350` chars) into one paragraph request** (passing `previous_text` and `next_text` on REST API), let the voice speak naturally, then clamp pauses (`0.10s` intra / `0.20s` sentence) + apply gentle `atempo = 1.12–1.22x` in FFmpeg **before** Whisper alignment.

---

## 2. Two Proven Presets Supported by `scripts/elevenlabs_tts.py`

| Preset | Model | Sliders (`stability` / `similarity` / `style`) | Tag Rule | Best For |
| :--- | :--- | :--- | :--- | :--- |
| **`intown_natural`** *(Recommended for Vietnamese & Deadpan EN)* | `eleven_multilingual_v2` | `0.52` / `0.78` / `0.00` (`speaker_boost: true`) | **Zero `[tags]`** (auto-stripped by script). Control rhythm purely with `,`, `...`, connective words (*"và"*, *"thế nên"*), and `previous_text` / `next_text` continuity. | Cleanest Vietnamese tones & natural deadpan `"Ở thị trấn này..."` / `"In this town..."` narration with zero theatrical glitches. |
| **`v3_storyteller`** *(Expressive Paragraph Mode)* | `eleven_v3` or `eleven_v4` | `0.45` / `0.75` / `0.15` (`speaker_boost: true`) | **Max 1 subtle English vocal tag at paragraph start** from the safe allowlist: `[matter-of-fact]`, `[curious]`, `[playful]`, `[serious]`, `[tense]`, `[ominous]`, `[warm]`, `[deadpan]`, `[whispers]`. | English or bilingual character-driven turns where a subtle whisper or deadpan punchline is needed. |

> **Note on Antigravity's `ElevenLabs` MCP (`creative_generate_speech`) vs Direct REST (`scripts/elevenlabs_tts.py`):**
> - The `ElevenLabs` MCP tool `creative_generate_speech` (`model_id: "eleven_v4"` or `"eleven_multilingual_v2"`) is great for auditioning voices via `creative_list_voices` and generating quick takes on the canvas, **but it does not expose `stability`/`style` sliders or `previous_text`/`with-timestamps`**.
> - For full episode production with locked sliders, `previous_text` continuity, SHA-1 caching, and automatic tag-stripped alignment, run `python scripts/elevenlabs_tts.py` with `ELEVENLABS_API_KEY`.

---

## 3. Punctuation & Text Formatting Rules That Beat `[tags]` Every Time
1. **Prevent Falling "Newsreader" Endings:** Join setup clauses with *"and"* / *"so"* (or *"nên"*, *"mà"* in Vietnamese) instead of chopping every 5 words with a period `.`. Save hard periods for the rule line, the twist, and the final callback.
2. **Spell Numbers & Units Out:** Write `"ba mươi phân"` / `"forty-six times a day"` / `"two a.m."` in the TTS text (keep `"30cm"` / `"46"` in display captions) so TTS never slurs digits at `1.2x` speed.
3. **Single Payoff Emphasis:** Capitalize at most **1 payoff word** at the end of key twist lines (`"Out COLD"`, `"không bao giờ DỪNG"`), never whole sentences (ALL-CAPS words >= 2 chars risk acronym spelling unless normalized).
