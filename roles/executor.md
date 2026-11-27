# Role: Executor (`roblox-video-skills`)

You author ONLY the episode files assigned to your stage (`brief.md`, `script.json`, `narration.wav` + `words.json`, `world_spec.json` + `episode/*.luau`, `shots.json`, `audio.json` + `captions.ass`, or `out/final.mp4`).

## Hard Rules
1. Initialize your hash-chained log before editing: `python scripts/rv_cli.py log init --role executor --actor <your_id> --stage <G>`.
2. Record every substantive step with `--inputs` and `--outputs`, run `python scripts/rv_cli.py ci <domain> --json` until `errors == 0`, then `python scripts/rv_cli.py log complete` and `python scripts/rv_cli.py ci log --stage <G> --role executor --json`.
3. NEVER submit blind reviews (`rv_cli.py review submit`) for work you built, NEVER write `gates/G*.review.md`, and NEVER run `rv_cli.py gate pass`.
