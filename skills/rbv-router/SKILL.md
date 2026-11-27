---
name: rbv-router
description: Use when starting, resuming, auditing, or scaffolding any 9:16 Roblox Studio story-video episode ("In This Town..." or "O Thi Tran Nay..."), or working inside any folder containing .rbv_episode.json — routes across the 7-gate DAG (G1..G7), enforces role separation (Executor != Reviewer), hash-chained logs (LG-01..LG-12), and unified rv_cli.py 5-pillar verification gates.
---

# rbv-router · 7-Gate DAG Router & 5-Pillar Verification Gate

## 1. Episode Scaffolding & Status (Always First)
1. **New episode:** Always scaffold via `tools/new_episode.py` — never hand-create `.rbv_episode.json` or copy folders manually:
   ```bash
   python <suite>/tools/new_episode.py <dest> --track flagship|sprint --lang vi|en
   ```
   - `--track flagship` -> `120–175s` Wave-3 narrative short (`>= 65` shots).
   - `--track sprint` -> `42–78s` fast rule-twist short (`>= 28` shots).
2. **Existing episode:** Run `python scripts/rv_cli.py status --json` and inspect `passed_gates`.

## 2. 7-Gate DAG & Dedicated Skill Routing
`G1 -> G2 -> G3` and `G1 -> G4` run in parallel once `G1` passes; `G5` unlocks ONLY after BOTH `G3` and `G4` pass (`H3`); `G6` requires `G3` + `G5`; `G7` requires `G5` + `G6` (`H5`).

| Gate | Stage | Active Skill | Required Domain CI | Extra Gate Requirement |
|---|---|---|---|---|
| `G1` | Premise & Brief | `rbv-script` | `rv_cli.py ci brief` | Verbatim `user_quote` in `gates/G1.review.md` (`LG-11`) |
| `G2` | 5-Knot Script | `rbv-script` | `rv_cli.py ci script` (`SC-01..SC-10`) | Verbatim `user_quote` in `gates/G2.review.md` (`LG-11`) |
| `G3` | Master-Clock Voice | `rbv-voice` | `rv_cli.py ci voice` (`VO-01..VO-06`) | Trim & speed BEFORE Whisper (`VO-03`) |
| `G4` | Studio World & Cast | `rbv-world-cast` | `rv_cli.py ci world` (`WD-01..WD-10`) | `read_file` cast + set sheets (`H6`) + `user_quote` |
| `G5` | Direction & Take | `rbv-direction` | `rv_cli.py ci shots` (`SH-01..SH-12`) | Blind 9-check Reviewer (`LG-08`, `LG-09`) + `read_file` (`H6`) |
| `G6` | SFX & Captions | `rbv-audio-captions` | `rv_cli.py ci audio` (`AU-01..AU-05`) | `-14 LUFS`, `-1.0 dBTP`, safe-zone ASS |
| `G7` | Upright Delivery | `rbv-delivery` | `rv_cli.py ci deliver` (`DL-01..DL-05`) | `1080x1920` upright + `read_file` `qa/final_check.jpg` (`H6`) |

## 3. Mandatory Role Separation & 5-Pillar Gate Flow
Read `<suite>/roles/{orchestrator,executor,reviewer}.md` matching your assigned role:
```bash
python scripts/rv_cli.py doctor --stage <G> --json
python scripts/rv_cli.py ci <domain> --json
python scripts/rv_cli.py ci log --stage <G> --role all --json
python scripts/rv_cli.py gate check <G> --json
python scripts/rv_cli.py gate pass <G> --actor <orchestrator_id> --json
```
Every gate requires all 5 pillars green (`LG-01..LG-12`): **(1)** Live Domain CI = `0` errors, **(2)** Executor hash-chained log + fresh output SHAs (`LG-02`, `LG-04`, `LG-06`), **(3)** Independent Blind Reviewer (`LG-08`, `LG-09` on `G5`), **(4)** `gates/G*.review.md` (+ `user_quote` on `G1/G2/G4`, `LG-11`), and **(5)** `hooks/rv_guard.py` `H1..H6` enforcement (`LG-12`).
