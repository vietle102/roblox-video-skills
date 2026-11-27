---
name: rbv-delivery
description: Use when trimming the sync-flash pre-roll, rotating the 90-degree sideways Studio capture upright to 1080x1920, muxing mix.wav and captions.ass, or auditing the 12-frame final_check.jpg spot sheet for Gate G7 — enforces DL-01..DL-05 verification.
---

# rbv-delivery · Gate `G7` (Sync-Flash Trim, Upright `1080x1920` Assembly & 12-Frame Audit)

Unlocks ONLY after `G1..G6` have ALL passed in `gates/log.jsonl` (`H5`). Read `standards/lighting_and_camera.json` first.

## 1. Upright `1080x1920` Assembly (`capture_90deg_win.py finish`)
Run the assembler to auto-detect the `[-0.50..-0.40s]` white sync-flash, rotate counter-clockwise `90°` (`transpose=2`), burn `captions.ass`, mux `mix.wav`, and generate `qa/final_check.jpg`:
```bash
python scripts/capture_90deg_win.py finish --raw out/raw_sideways.mp4 --audio mix.wav --subs captions.ass --out out/final.mp4 --spot-sheet qa/final_check.jpg
```

## 2. Hard Delivery Verification (`DL-01..DL-05` & `H6`)
1. Run `python scripts/rv_cli.py ci deliver --json`:
   - `DL-01`: `out/final.mp4` exists and is non-empty.
   - `DL-02`: Resolution is strictly upright **`1080x1920`** (immediately catches forgotten `90°` rotation!).
   - `DL-03`: Frame rate `>= 30` FPS (`60` FPS target).
   - `DL-04`: Encoded AAC audio stream present and duration matches `narration.wav` within `±1.5s`.
   - `DL-05`: 12-frame `qa/final_check.jpg` spot sheet exists (`>= 512 B`).
2. **Mandatory Visual Audit (`H6`):** Open `qa/final_check.jpg` via `read_file` and verify upright orientation, sharp faces, readable yellow captions inside safe zone, and zero black/UI-corrupted tiles before writing `gates/G7.review.md` and running `python scripts/rv_cli.py gate pass G7`.
