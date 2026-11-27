---
name: rbv-script
description: Use when pitching premises, authoring brief.md (Gate G1), or writing script.json (Gate G2) for a 9:16 Roblox story short — enforces the Active Physical Machine premise test, 5-Knot Rule-Hack spine, 3 planted clues with concrete payoffs, word-budget corridors from standards/pacing.json, and SC-01..SC-10 verification.
---

# rbv-script · Gates `G1` (Brief) & `G2` (5-Knot Rule-Hack Script)

Read `standards/script_dna_db.json` and `standards/pacing.json` first. Never invent word budgets or knot spans from memory.

## 1. Gate `G1` — Premise Test & `brief.md`
1. **Active Physical Machine Test (`SC-05`):** Every winning `"In This Town..."` / `"Ở Thị Trấn Này..."` premise is a **visible physical input -> output machine with a scale multiplier** readable at `1.5s` with sound OFF (e.g., *"Every secret spoken aloud spawns a gray rat proportional to the secret's weight"*). Reject passive status badges (*"kind people glow"*).
2. Write `brief.md` containing `## Rule Mechanic`, `## 5-Knot Spine`, and `## Planted Clues` (`SC-01`, `SC-02`, `SC-09`).
3. Log Executor run, run `python scripts/rv_cli.py ci brief --json`, present `brief.md` to the user, record verbatim `user_quote` in `gates/G1.review.md`, and pass `G1`.

## 2. Gate `G2` — Authoring `script.json` (`SC-01..SC-10`)
`script.json` unlocks ONLY after `G1` passes (`H3`). Structure:
```json
{
  "title": "Episode Title",
  "rule_mechanic": {
    "cause": "Telling a lie out loud",
    "physical_effect": "Adds +30 cm to torso height immediately",
    "visual_at_1_5s": "Kid hits ceiling fan mid-sentence next to normal classmates"
  },
  "knots": [
    {"id": "K1_RULE_HOOK"}, {"id": "K2_HANDICAP_AND_PLANTS"},
    {"id": "K3_ESCALATING_FAILURES"}, {"id": "K4_RULE_HACK_AND_COST"}, {"id": "K5_CALLBACK_AND_CTA"}
  ],
  "planted_clues": [
    {"clue": "Low stone tunnel gate (1.4m)", "plant_line": 3, "payoff_line": 18},
    {"clue": "Mayor's brass megaphone", "plant_line": 5, "payoff_line": 21},
    {"clue": "Grandma's exact birthday riddle", "plant_line": 7, "payoff_line": 23}
  ],
  "rule_hack": {"mechanism": "Forces villain to deny a double-negative truth under the low stone arch", "uses_external_magic": false},
  "lines": [
    {"id": 1, "knot": "K1_RULE_HOOK", "speaker": "narrator", "text": "Ở thị trấn này, mỗi lời *nói dối* làm bạn cao thêm cả thước."}
  ]
}
```

## 3. Hard Lint Invariants
- `SC-04`: Zero greetings or throat-clearing on Line 1 — word 1 starts at `0.00s` inside the rule hook.
- `SC-06`: At least `3` `planted_clues` with `plant_line < payoff_line`.
- `SC-07`: `rule_hack.uses_external_magic` MUST be `false` (hero weaponizes the town's rule itself).
- `SC-08`: Total spoken tokens inside `standards/pacing.json` corridor for the episode's `track` and `lang`.
- `SC-09` & `SC-10`: Zero em-dashes (`—` or `--`), `>= 1` `*keyword*` emphasis per ~4 lines, zero preachy moral ending lecture.
