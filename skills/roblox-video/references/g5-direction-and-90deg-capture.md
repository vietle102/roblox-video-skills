# Gate `G5` Playbook — Player-Camera Craft, `90°` Sideways Roll, `60 FPS` Take & Blind QA

Unlocks ONLY after BOTH `G3` (voice) and `G4` (world) pass (`H3`). Read `standards/pacing.json`, `standards/lighting_and_camera.json`, and `engine/roblox/Camera90DegDirector.client.luau` first.

---

## 1. Word-Locked `shots.json` Corridors (`SH-01..SH-12`)
Anchor every cut and action to `words.json` timestamps (`0` gaps `> 40ms`, `SH-04`):
- **Shot Count & Cadence (`SH-01`, `SH-03`):** Meet track `min_shots`; every shot `> 0.25s`, median shot `0.95–2.20s` (`0.90–2.00s` sprint), max `<= 3.20s` (`<= 3.00s` sprint).
- **`90°` Vertical Roll (`SH-02`):** Set `"roll_90_deg": true` (`CFrame.lookAt(pos, lookAt) * CFrame.Angles(0, 0, math.rad(90 + dutch))`) so the `1920x1080` Playtest viewport records native `1080x1920` detail sideways.
- **FOV & Camera Height Corridors (`SH-05`, `SH-06`, `SH-10`):** Base shots use `FOV 52–70°` and `cam_height_studs 6.5–13.5` looking down `-12°..-32°`; `insert` prop shots use `FOV 35–45°`; `close`/`extreme` use `FOV 32–46°` strictly for key twists (`7–25%` of shots, `SH-10`).
- **Living-Town Depth & Face Yaw (`SH-07..SH-09`, `SH-11`, `SH-12`):**
  - `35–75%` of shots frame `2+` actors (`SH-09`) with `min_actor_spacing_studs >= 3.5` (`SH-08`) and `abs(face_yaw_deg) <= 40°` (`SH-07`, never backs of heads).
  - `>= 45%` same-place continuity cuts and `>= 80%` moving camera (`catmull_glide`, `push_in`, `whip_pan`, `SH-11`).
  - Final shot `t1` within `±2.5s` of last word in `words.json` + contact/rehearsal sheets in `qa/shots_contact*.jpg` (`SH-12`).

---

## 2. `@Gneef` / `laSenu` Staging Craft
1. **Places, Not Lonely Face Interviews:** Keep wide player-camera gliding through populated streets/classrooms so background life stays visible in depth.
2. **Shot Size by Meaning:** `wide` for new geography (`< 2s`), `full` for physical gags/chases, `medium`/`two_shot` angled `~45°` open horseshoe for dialogue, `close` (`36–44°`) / `insert` (`38–42°`) strictly for clues and twists.
3. **Shortest-Arc Angle Blending:** Interpolate position along Catmull-Rom splines and blend yaw/pitch along the shortest arc (never linear vector lerp across `180°`).
4. **Poses vs Walk Tracks:** Stop R6 walk tracks `0.15s` before custom arm/pose pops (`4–8f` wind-up -> `1.18x` overshoot -> moving hold). On screams or grunts, hold one strong expression face instead of rapid talking-mouth flaps.

---

## 3. Rehearsal, Real-Time `60 FPS` Take & Blind 9-Check Review (`LG-08`, `LG-09`, `H6`)
1. Stage shots in Studio via `Roblox_Studio` MCP, run `video_capture` / `screen_capture` rehearsal strips (`qa/shots_contact.jpg` / `qa/rehearsal/*.jpg`), and pass `python scripts/rv_cli.py ci shots --json`.
2. **Real `60 FPS` Sideways Take:** Ask user for hands-off window, trigger `FilmGoServerTime` (`[-0.50..-0.40s]` white sync-flash), and run:
   ```bash
   python scripts/capture_90deg_win.py record --seconds <dur+4> --out out/raw_sideways.mp4
   ```
3. **Independent Blind Reviewer (`reviewer_id != executor_id`):** Inspects `qa/shots_contact*.jpg` via `read_file` (`H6`) **without reading `shots.json`**, logs `init -> step -> complete`, and submits 9-check verdicts (`rv_cli.py review submit`) covering `100%` of `qa/blind_review/manifest.json` (`LG-08`, `LG-09`).
