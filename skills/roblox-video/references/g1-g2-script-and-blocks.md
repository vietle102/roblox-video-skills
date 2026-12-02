# Gates `G1` & `G2` Playbook — Premise, 5-Knot Script & Sweet-Spot ElevenLabs `tts_blocks`

Read `standards/script_dna_db.json`, `standards/pacing.json`, and `standards/voice_standard.json` before writing `brief.md` or `script.json`.

---

## 1. Gate `G1` — Active Physical Machine Test & `brief.md` (`SC-01`, `SC-02`, `SC-09`)
1. **Active Physical Machine Test (`SC-05` checked at `G2`):** Every winning `"In This Town..."` / `"Ở Thị Trấn Này..."` premise is a **visible physical input -> output machine with a scale multiplier** readable at `1.5s` with sound OFF (e.g., *"Every lie adds +30 cm to your height immediately"*). Reject passive glowing status badges (*"kind people have a gold aura"*).
2. Author `brief.md` containing `## Rule Mechanic`, `## 5-Knot Spine`, and `## Planted Clues` (`SC-01`, `SC-02`), zero em-dashes (`SC-09`).
3. Run `python scripts/rv_cli.py ci brief --json`, present `brief.md` to the user, record verbatim `user_quote` in `gates/G1.review.md`, and pass `G1`.

---

## 2. Gate `G2` — Segmented `script.json` + Pre-Spend ElevenLabs `[tags]` (`SC-03..SC-11`, `VO-07`)
`script.json` unlocks ONLY after `G1` passes (`H3`).

### Sweet-Spot `tts_blocks` & `[tags]` Authoring Rules (`SC-11`, `VO-07`)
- **Block corridor (`SC-11`):** Segment spoken lines into `"tts_blocks"` (`B01`, `B02`...) where each block is **`75–240` characters (`1–2` sentences)** (`4–12` blocks for `sprint`, `8–24` blocks for `flagship`; last tail block `>= 40` chars). Never dump the whole episode into 1 giant block and never chop into 30 tiny fragments.
- **Tag hygiene at `G2` (`VO-07`) — Verified Against `creative_get_model_guide` (`0` Credits):**
  - `"tts_model": "eleven_v3"` or `"eleven_v4"`: check `creative_get_model_guide("<model_id>")` BEFORE authoring! Use at most **1–2 plain unhyphenated lowercase ASCII English words** (`[happy]`, `[serious]`, `[curious]`, `[nervous]`, `[sarcastic]`, `[surprised]`, `[excited]`, `[dramatically]`, `[cautiously]`), or **omit tags (`0` tags)** where natural neutral narration works best (tags hold until the next tag — only add a tag when delivery truly shifts!).
  - **NEVER use hyphenated tags** (`[matter-of-fact]`, `[high-pitched]`) — `eleven_v4`/`v3` explicitly mandates *"Plain words, no hyphens"*.
  - **STRICT NO-WHISPER NARRATION RULE:** **NEVER** use `[softly]`, `[whispers]`, or `[whispering]` on narration or slightly sad beats (`[softly]` causes Vietnamese voices like `Ngoc Cuong` to drop into breathy whisper and lose clarity). Reserve `[whispers]` strictly for whispered character dialogue inside quotation marks (`“...”`), and use **`[serious]`** (chest-voice, crisp articulation, gently lowered pitch) or `0` tags for clear grounded narration! Also avoid `[tired]`/`[sighs]`/`[ominous]` unless the user explicitly asks for a heavy/gloomy mood.
  - **NEVER** use Vietnamese tags (`[thì thầm]`), physical body/camera tags (`[grinning]`, `[standing]`), or combine `[speaking quickly]`/`[fast]` with `[whispers]`/`[sighs]`/`[yawns]`/`[laughs]`.
  - `"tts_model": "eleven_multilingual_v2"`: **zero `[tags]`** (shape rhythm with `,`, `...`, and smooth clause connectors).
  - Spell numbers out in `tts_text` (`"mười lăm"`, `"bảy phân"`, `"mười một nhát"`, `"ba mươi phân"`) while keeping digits (`"15"`, `"7 phân"`, `"11 nhát"`, `"30cm"`) in `lines[].text` for captions so ElevenLabs Vietnamese never slips into English numerals.

### Required `script.json` Structure
```json
{
  "title": "Thị Trấn Nói Dối Cao Kêu",
  "tts_provider": "elevenlabs",
  "tts_model": "eleven_v3",
  "rule_mechanic": {
    "cause": "Nói dối trước mặt người khác",
    "physical_effect": "Cao thêm 30 cm ngay lập tức",
    "visual_at_1_5s": "Cậu học sinh đụng trúng quạt trần lớp học ngay giữa câu nói"
  },
  "knots": [
    {"id": "K1_RULE_HOOK"}, {"id": "K2_HANDICAP_AND_PLANTS"},
    {"id": "K3_ESCALATING_FAILURES"}, {"id": "K4_RULE_HACK_AND_COST"}, {"id": "K5_CALLBACK_AND_CTA"}
  ],
  "planted_clues": [
    {"clue": "Cổng đá thấp 1m4", "plant_line": 2, "payoff_line": 12},
    {"clue": "Loa đồng thị trưởng", "plant_line": 4, "payoff_line": 14},
    {"clue": "Câu đố ngày sinh bà ngoại", "plant_line": 6, "payoff_line": 15}
  ],
  "rule_hack": {"mechanism": "Ép kẻ phản diện chối câu phủ định kép ngay dưới cổng đá thấp", "uses_external_magic": false},
  "lines": [
    {"id": 1, "knot": "K1_RULE_HOOK", "speaker": "narrator", "text": "Ở thị trấn này, mỗi lời *nói dối* làm bạn cao vọt thêm ba mươi phân ngay tại chỗ."}
  ],
  "tts_blocks": [
    {
      "id": "B01",
      "speaker": "narrator",
      "line_ids": [1, 2],
      "tts_text": "[happy] Ở thị trấn này, mỗi lời nói dối làm bạn cao vọt thêm ba mươi phân ngay tại chỗ. [serious] Chỉ một câu bịa nhỏ trong lớp học thôi là đầu bạn đụng thẳng lên quạt trần."
    }
  ]
}
```

### Mandatory `0`-Credit Preview Before Passing `G2`
```bash
python scripts/elevenlabs_tts.py --mode preview --script script.json
python scripts/rv_cli.py ci script --json
```
Show `qa/tts_preview.md` (every block, its exact `[tags]`, the `B01` audition sample, and total char estimate) to the user and **wait for explicit user confirmation** of `qa/tts_preview.md` BEFORE passing `G2` or calling ElevenLabs TTS (never assume picking a voice name authorizes spending credits!). Record verbatim `user_quote` in `gates/G2.review.md`.

### Hard Script Lint Codes (`SC-01..SC-11`, `VO-07`)
- `SC-01` & `SC-02`: `brief.md` / `script.json` present with required sections.
- `SC-03` & `SC-04`: All 5 knot IDs (`K1_RULE_HOOK` .. `K5_CALLBACK_AND_CTA`) + `0.00s` rule cold-open on Line 1.
- `SC-05`: `rule_mechanic.{cause, physical_effect, visual_at_1_5s}` defined.
- `SC-06` & `SC-07`: `>= 3` `planted_clues` (`plant_line < payoff_line`) + `rule_hack.uses_external_magic == false`.
- `SC-08..SC-10`: Word budget in `standards/pacing.json`, zero em-dashes, `*keyword*` markers, zero preachy moral ending.
- `SC-11` & `VO-07`: Allowed `tts_provider`, sweet-spot `tts_blocks`, clean `[tags]`, and fresh model-matched `qa/tts_preview.md`.
