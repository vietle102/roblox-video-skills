# Gate `G5` Playbook — Player-Camera Craft, `ActionPoseEngine` Animation, `90°` Roll & Blind QA (`v1.3.0`)

Unlocks ONLY after BOTH `G3` (voice) and `G4` (world) pass (`H3`). Read `standards/pacing.json`, `standards/lighting_and_camera.json`, `engine/roblox/ActionPoseEngine.luau`, `engine/roblox/LiveFaceRig.luau`, and `engine/roblox/Camera90DegDirector.client.luau` first.

---

## 1. Word-Locked `shots.json` Corridors (`SH-01..SH-14`)
Anchor every cut and action to `words.json` timestamps (`0` gaps `> 40ms`, `SH-04`):
- **Shot Count & Cadence (`SH-01`, `SH-03`):** Meet track `min_shots`; every shot `> 0.25s`, median shot `0.95–2.20s` (`0.90–2.00s` sprint), max `<= 3.20s` (`<= 3.00s` sprint).
- **`90°` Vertical Roll (`SH-02`):** Set `"roll_90_deg": true` (`CFrame.lookAt(pos, lookAt) * CFrame.Angles(0, 0, math.rad(90 + dutch))`) so the `1920x1080` Playtest viewport records native `1080x1920` detail sideways.
- **FOV & Camera Height Corridors (`SH-05`, `SH-06`, `SH-10`):** Base shots use `FOV 52–70°` and `cam_height_studs 6.5–13.5` looking down `-12°..-32°`; `insert` prop shots use `FOV 35–45°`; `close`/`extreme` use `FOV 32–46°` strictly for key twists (`7–25%` of shots, `SH-10`).
- **Living-Town Depth, Spacing & Jump-Cut Guards (`SH-07..SH-09`, `SH-11`, `SH-12`, `SH-14`):**
  - `35–75%` of shots frame `2+` actors (`SH-09`) with `min_actor_spacing_studs >= 3.5` (`SH-08`), **except** genuine hugs, bandage-tying, or face-holding pairs marked `"intimacy_contact": true` / `"allow_intimate_contact": true` (allows `>= 1.0` stud closeness without floating apart!), and `abs(face_yaw_deg) <= 40°` (`SH-07`, never backs of heads unless deliberate OTS/reverse).
  - `>= 45%` same-place continuity cuts and `>= 80%` moving camera (`catmull_glide`, `push_in`, `orbit`, `whip_pan`, `SH-11`).
  - Final shot `t1` within `±2.5s` of last word in `words.json` + contact/rehearsal sheets in `qa/shots_contact*.jpg` (`SH-12`).
  - **No Jump-Cuts (`SH-14`):** Consecutive same-place cuts on the same sole hero and same framing `size` MUST shift camera position `>= 1.5 studs` or meaningfully switch shot size/angle; `whip_pan` & `orbit` shots must declare non-zero target/camera travel (use `easeInOutQuint` so whip-pans never sling off-target at frame 1).

---

## 2. Deterministic 4-Phase Animation & Facial Acting (`ActionPoseEngine` + `LiveFaceRig`, `SH-13`)
NEVER animate dramatic shots with 1 frozen static `POSE`, mechanical `sin(t*15)` motor shake, `#rec.name` length hashes, or wall-clock Roblox default `Animator` tracks under slow-mo!
1. **Use `ActionPoseEngine.luau` (`ReplicatedStorage.ActionPoseEngine`):**
   - **4-Phase Motion Curves & `beats[]` Sub-Shot Timeline (`SH-13`):** Every dramatic shot `> 0.90s` uses multi-beat progressions (`Anticipation -> Snap -> 1.15x Overshoot + Counter-Torso -> Settle + Organic Moving Hold`) or explicit `beats[]` arrays — NEVER repeat the identical static dramatic `pose` + `mood` across two consecutive cuts!
   - **Crowd Phase Desync (`FNV-1a` `seededHash`, `SH-13`):** Always hash full `actorName` (`ActionPoseEngine.seededHash`) with varied speed (`0.84–1.16x`), amp (`0.78–1.18x`), and 4 non-clipping `sit_variant` postures (ban Roblox `178130996` straight-arm desk stabbing!). NEVER map `idle_chat` to `wave` (crowd must never turn into a robot chorus waving at camera).
   - **Stride-Matched Walk/Prop Lock (`evalT`):** Drive walk/run cycles (`evalActor` with `walkDistStuds`) and prop arms (`holdRightArm`/`umbrella_walk`) cleanly inside `Motor6D.C0` strictly locked to `evalT` so `FilmTimeScale` slow-mo capture has zero ice-skating or `Animator.Transform` fights.
   - **True Time-Freeze Snapshot (`SH-13`):** When `pose = "frozen"` begins, `ActionPoseEngine` snapshots `lastAngles` mid-action (`frozenAngles`) so teachers/classmates freeze mid-gasp, mid-turn, or mid-recoil instead of snapping to 1 cloned zombie `POSES.frozen`.
   - **Head-Lead & Cross-Shot Blending:** Angle shoulders `20–35°` 3/4 via `torsoYawBias` while turning `Neck` toward the target (`headYawOffset`), and keep `0.12s` `blendInSec` on continuous cuts.
2. **Use `LiveFaceRig.evalFaceAtTime` (Zero Dead Faces):**
   - Drive blinks deterministically (`evalT`), cycle `talk_a`/`talk_e`/`o` over `wordsInShot` on speaking characters (hold 1 strong shape on screams/gasps), use **`worry_wave` (`~`)** / `run_so` for trembling whispers & fear, **`grit_teeth` (`quyet_tam`)** for determination, and `revealT` for eye-power reveal face-glow pulses — while locking `LiveFaceHideEyes = true` until a blindfold/bandage actually clears the brow!

---

## 3. Rehearsal (`8 FPS` Contact Sheets), Real-Time `60 FPS` Take & Blind 9-Check Review (`LG-08`, `LG-09`, `H6`)
1. Stage shots in Studio via `Roblox_Studio` MCP, capture compact **`8 FPS`** rehearsal strips (`4x4` grid, `2 rows = 8 frames = 1s`) into `qa/shots_contact*.jpg` / `qa/rehearsal/*.jpg` so keyframe arcs (`wind-up -> overshoot -> settle`) and lighting wrap stay readable without 15 FPS token bloat, and pass `python scripts/rv_cli.py ci shots --json`.
2. **Real `60 FPS` Sideways Take:** Ask user for hands-off window, trigger `FilmGoServerTime` (`[-0.50..-0.40s]` white sync-flash), and run:
   ```bash
   python scripts/capture_90deg_win.py record --seconds <dur+4> --out out/raw_sideways.mp4
   ```
   *(If Windows GDI blocks low-fps capture, use deterministic slow-motion `FilmTimeScale = 0.25..0.38` + `SyncFlashGui` trim + `ffmpeg` speed-up & `transpose=2` so output matches native `60 FPS` 1080x1920 cleanly!)*
3. **Independent Blind Reviewer (`reviewer_id != executor_id`):** Inspects `qa/shots_contact*.jpg` via `read_file` (`H6`) **without reading `shots.json`**, logs `init -> step -> complete`, and submits 9-check verdicts (`rv_cli.py review submit`) covering `100%` of `qa/blind_review/manifest.json` (`LG-08`, `LG-09`).
