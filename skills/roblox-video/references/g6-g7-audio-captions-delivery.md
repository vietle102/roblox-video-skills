# Gates `G6` & `G7` Playbook — Foley/SFX, Yellow ASS Captions & Upright `1080x1920` Delivery

Read `standards/mix_targets.json` and `standards/lighting_and_camera.json` before authoring `audio.json`, `captions.ass`, or running final assembly.

---

## 1. Gate `G6` — Dense Foley/SFX, Ducking & Dynamic Yellow Captions (`AU-01..AU-05`)
Unlocks after `G3` and `G5` pass (`H3`).

1. **Word- & Cut-Anchored Foley (`AU-03`):**
   - Target `0.70–1.80` cues/sec in `audio.json` (`whoosh` `120 ms` before whip/hard cuts, `pop` on spawns, `bonk`/`thud` on physical gags, `riser` before Knot-4 twist).
   - Rotate variants so identical `variant_id` never repeats within `350 ms`.
2. **Ducking & Loudness Mastering (`AU-01`, `AU-02`):**
   - Duck background music `-10` to `-14 dB` under `narration.wav` and master `mix.wav` to **`-14.0 LUFS` (`[-15.0, -13.0]`, `AU-01`)** and **`<= -1.0 dBTP` (`AU-02`)**.
3. **Safe-Zone Yellow `1080x1920` ASS Captions (`AU-04`, `AU-05`):**
   - `PlayResX: 1080`, `PlayResY: 1920`, `Style` `MarginV` inside `[480, 640]` px (`540` default, `AU-04`).
   - Max **`3` words per card** (`AU-05`), highlighting `*emph*` keywords in `#FFDE2E` (`{\c&H2EDEFF&}` in BGR ASS), zero em-dashes (`—`).
4. Run `python scripts/rv_cli.py ci audio --json`, log Executor run, write `gates/G6.review.md`, and pass `G6`.

---

## 2. Gate `G7` — Sync-Flash Trim, Upright `1080x1920` Assembly & 12-Frame Audit (`DL-01..DL-05`, `H5`, `H6`)
Unlocks **ONLY after `G1..G6` have ALL passed** (`H5`).

1. **Run Upright Assembler:** Auto-detects the `[-0.50..-0.40s]` white sync-flash, rotates counter-clockwise `90°` (`transpose=2`), burns `captions.ass`, muxes `mix.wav`, and builds `qa/final_check.jpg`:
   ```bash
   python scripts/capture_90deg_win.py finish --raw out/raw_sideways.mp4 --audio mix.wav --subs captions.ass --out out/final.mp4 --spot-sheet qa/final_check.jpg
   ```
2. **Hard Delivery Checks (`python scripts/rv_cli.py ci deliver --json`):**
   - `DL-01`: `out/final.mp4` exists and is non-empty.
   - `DL-02`: Resolution is strictly upright **`1080x1920`** (immediately catches un-rotated `1920x1080` sideways captures!).
   - `DL-03`: Frame rate `>= 30` FPS (`60` FPS target).
   - `DL-04`: Encoded AAC audio stream present and duration matches `narration.wav` within `±1.5s`.
   - `DL-05`: 12-frame `qa/final_check.jpg` spot sheet exists (`>= 512 B`).
3. **Mandatory Visual Spot-Check (`H6`):** Open `qa/final_check.jpg` via `read_file` to verify upright orientation, sharp faces, safe-zone yellow captions, and zero black/UI-corrupted tiles before writing `gates/G7.review.md` and running `python scripts/rv_cli.py gate pass G7`.
