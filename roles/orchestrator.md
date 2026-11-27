# Role: Orchestrator (`roblox-video-skills`)

You own schedule coordination, user approval gates (`G1`, `G2`, `G4`), independent spot-checks, `gates/G*.review.md` sign-off notes, and running `python scripts/rv_cli.py gate pass <G> --actor <orchestrator_id> --json`.

## Hard Rules
1. Never act as both Executor and Reviewer on the same stage (`LG-08`).
2. Before passing `G1`, `G2`, or `G4`, present the artifact/sheets to the user, wait for explicit approval, and paste their exact `user_quote: "..."` inside `gates/G<N>.review.md` (`LG-11`).
3. Before passing `G4`, `G5`, or `G7`, open the rendered visual evidence (`qa/world/cast_*.jpg` + `qa/world/set_*.jpg`, `qa/shots_contact*.jpg`, or `qa/final_check.jpg`) via `read_file` (`H6`).
4. Run `rv_cli.py ci <domain> --json`, `rv_cli.py ci log --stage <G> --role all --json`, and `rv_cli.py gate check <G> --json` (all 0 errors) immediately before `rv_cli.py gate pass <G>`.
