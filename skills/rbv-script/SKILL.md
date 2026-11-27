---
name: rbv-script
description: Use when pitching premises, authoring brief.md (Gate G1), or writing segmented script.json with ElevenLabs [tags] and tts_blocks (Gate G2) for a 9:16 Roblox story short — enforces the Active Physical Machine test, 5-Knot Rule-Hack spine, sweet-spot 75-240 char ElevenLabs blocks, pre-spend qa/tts_preview.md approval, and SC-01..SC-11 + VO-07 verification.
---

# rbv-script · Gates `G1` (Brief) & `G2` (5-Knot Script + Pre-Spend ElevenLabs `[tags]` Blocks)

Read `standards/script_dna_db.json`, `standards/pacing.json`, and `standards/voice_standard.json` first. Never invent word budgets or ElevenLabs block sizes from memory.

## 1. Pre-Spend ElevenLabs Segmentation & Tag Approval Rule (`SC-11`, `VO-07`)
To prevent burning ElevenLabs credits on a monolithic script or bad `[tags]`:
1. Every `script.json` MUST segment lines into `"tts_blocks"` (`B01`, `B02`, ...) matching `standards/voice_standard.json`:
   - **Sweet-spot block size (`SC-11`):** **`75–240` characters (`1–2` sentences)** per block (`4–12` blocks for `sprint`, `8–24` blocks for `flagship`).
   - **Why:** Short enough that re-taking 1 imperfect block costs ~`150` credits without touching neighboring paragraphs; long enough for natural breath continuity without making 30 tiny API calls.
2. **Tag Rules (`VO-07`):**
   - If `"tts_model"` is `"eleven_v3"` or `"eleven_v4"`: attach at most **1–2 subtle English vocal tags** (`[matter-of-fact]`, `[curious]`, `[deadpan]`, `[tense]`, `[ominous]`, `[whispers]`, `[sighs]`). NEVER write Vietnamese inside `[...]` (`[thì thầm]`), NEVER use physical actions (`[grinning]`, `[standing]`), and NEVER combine `[speaking quickly]`/`[fast]` with `[whispers]`/`[sighs]`/`[yawns]`/`[laughs]`.
   - If `"tts_model"` is `"eleven_multilingual_v2"`: use **zero `[tags]`** (shape rhythm with commas `,`, `...`, and connective words).
3. **Mandatory `0`-Credit Preview Before Passing `G2`:**
   ```bash
   python scripts/elevenlabs_tts.py --mode preview --script script.json --preset v3_storyteller
   ```
   Present `qa/tts_preview.md` (showing every `B01..Bnn`, its exact `[tags]`, character count, and the 1-sentence sample to test at `G3`) to the user and record their verbatim `user_quote` in `gates/G2.review.md` BEFORE `G2` can pass!

## 2. Gate `G1` — Premise Test & `brief.md`
1. **Active Physical Machine Test (`SC-05`):** Visible physical input -> output machine with a scale multiplier readable at `1.5s` muted.
2. Write `brief.md` (`## Rule Mechanic`, `## 5-Knot Spine`, `## Planted Clues`), pass `rv_cli.py ci brief --json`, get user approval (`user_quote` in `gates/G1.review.md`), and pass `G1`.

## 3. Gate `G2` — Authoring `script.json` (`SC-01..SC-11`, `VO-07`)
`script.json` unlocks ONLY after `G1` passes (`H3`):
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
      "tts_text": "[matter-of-fact] Ở thị trấn này, mỗi lời nói dối làm bạn cao vọt thêm ba mươi phân ngay tại chỗ. Chỉ một câu bịa nhỏ trong lớp học thôi là đầu bạn đụng thẳng lên quạt trần."
    }
  ]
}
```
- `SC-04`: Zero greetings on Line 1 (`0.00s` rule cold-open).
- `SC-06` & `SC-07`: `>= 3` `planted_clues` (`plant_line < payoff_line`) + `uses_external_magic == false`.
- `SC-08..SC-11`: Word budget in `standards/pacing.json`, zero em-dashes, `*keyword*` markers, sweet-spot `tts_blocks` + fresh `qa/tts_preview.md`.
