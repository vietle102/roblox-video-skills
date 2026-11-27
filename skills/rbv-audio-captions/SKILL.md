---
name: rbv-audio-captions
description: Use when designing word-anchored SFX cues, ducking background music, mastering mix.wav to -14 LUFS, or generating 1-3 word yellow-highlighted captions.ass for Gate G6 — enforces standards/mix_targets.json corridors and AU-01..AU-05 verification.
---

# rbv-audio-captions · Gate `G6` (Foley/SFX, Ducking & Dynamic Yellow Captions)

Unlocks after `G3` and `G5` pass (`H3`). Read `standards/mix_targets.json` before authoring `audio.json`, `mix.wav`, or `captions.ass`.

## 1. Dense Foley/SFX & Mastered `mix.wav` (`AU-01..AU-03`)
1. Anchor all foley/accents to `words.json` and `shots.json` cuts inside `audio.json`:
   - Target `0.70–1.80` cues/sec (`AU-03`): place `whoosh` `120 ms` before whip/hard cuts, `pop` on visual spawns/stickers, `bonk`/`thud` on physical gags, `riser` before Knot-4 twist.
   - Rotate SFX variants so identical `variant_id` never repeats within `350 ms` (`AU-03`).
2. Envelope-duck the licensed/original music bed `-10` to `-14 dB` under `narration.wav` and master `mix.wav` to **`-14.0 LUFS` (`[-15.0, -13.0]`, `AU-01`)** and **`<= -1.0 dBTP` (`AU-02`)**.

## 2. Dynamic `1080x1920` ASS Captions (`AU-04`, `AU-05`)
1. Author `captions.ass` (`PlayResX: 1080`, `PlayResY: 1920`) synced to `words.json`:
   - Keep `Style` `MarginV` inside `[480, 640]` px (`540` default, `AU-04`) so text sits cleanly above platform UI and below faces/world signs.
   - Maximum `3` words per card (`AU-05`), bold stroke, highlighting `*emph*` keywords in `#FFDE2E` (`{\c&H2EDEFF&}` in BGR ASS).
   - Zero em-dashes (`—`) anywhere in `captions.ass` (`AU-05`).
2. Run `python scripts/rv_cli.py ci audio --json` (`0` errors), complete Executor log, write `gates/G6.review.md`, and pass `G6`.
