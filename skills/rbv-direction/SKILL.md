---
name: rbv-direction
description: Use when planning word-locked shots.json, staging Player-Camera Catmull-Rom moves, rolling the camera 90 degrees sideways, running video_capture rehearsals, or submitting blind 9-check reviews for Gate G5 — enforces standards/pacing.json composition corridors and SH-01..SH-12 verification.
---

# rbv-direction · Gate `G5` (Player-Camera Choreography, `90°` Roll & Blind QA)

Unlocks ONLY after BOTH `G3` (voice) and `G4` (world) pass (`H3`). Read `standards/pacing.json`, `standards/lighting_and_camera.json`, `engine/roblox/Camera90DegDirector.client.luau`, and `references/player-camera-craft.md`.

## 1. Authoring Word-Locked `shots.json` (`SH-01..SH-12`)
Anchor every cut and action to `words.json` timestamps (`0` gaps `> 40ms`, `SH-04`):
- **Cadence (`SH-03`):** Median shot `0.95–2.20s` (`0.90–2.00s` sprint), max `<= 3.20s` (`<= 3.00s` sprint).
- **Base Player-Camera (`SH-05`, `SH-06`):** `FOV 52–70°`, `cam_height_studs 6.5–13.5` looking down `-12°..-32°`. Reserve `close`/`extreme` (`FOV 32–46°`) strictly for key twists/reactions (`7–25%` of shots, `SH-10`).
- **Living-Town Depth (`SH-08`, `SH-09`, `SH-11`):** `35–75%` of shots MUST frame `2+` actors (`min_actor_spacing_studs >= 3.5`), `>= 45%` of cuts stay inside the same revisited place, and `>= 80%` of shots keep the camera gliding (`catmull_glide`, `push_in`, `whip_pan`).
- **Readable Faces & `90°` Vertical Roll (`SH-02`, `SH-07`):** Set `"roll_90_deg": true` (`CFrame.lookAt(pos, lookAt) * CFrame.Angles(0, 0, math.rad(90 + dutch))`) and keep `abs(face_yaw_deg) <= 40°` (never backs of heads).

## 2. Rehearsal, Real-Time 60 FPS Take & Blind 9-Check Review
1. **Rehearsal:** Stage shots in Studio via `Roblox_Studio` MCP, run `video_capture` segments (or capture keyframe strips into `qa/shots_contact.jpg` / `qa/rehearsal/*.jpg`), and run `python scripts/rv_cli.py ci shots --json` (`0` errors).
2. **Real 60 FPS Sideways Take (when Studio is live):** Ask user for hands-off window, trigger `FilmGoServerTime` (`t = -0.50..-0.40s` white sync-flash), and run `python scripts/capture_90deg_win.py record --seconds <dur+4> --out out/raw_sideways.mp4`.
3. **Independent Blind Reviewer (`LG-08`, `LG-09`, `H6`):** A separate Reviewer (`reviewer_id != executor_id`) inspects `qa/shots_contact*.jpg` / `qa/rehearsal/*.jpg` via `read_file` WITHOUT reading `shots.json`, logs `init -> step -> complete`, and submits 9-check verdicts via `python scripts/rv_cli.py review submit` covering 100% of `manifest.json` shots.
