# Gate `G3` (`picture-first`) / `G5` (`voice-first`) Playbook — Full-Speed Action, Real `KeyframeSequence` Sourcing, `90°` Roll & Blind QA (`v2.1.0`)

Unlocks after World/Cast (`G2` in `picture-first`, or `G3` + `G4` in legacy `voice-first`, `H3`). Read `standards/pacing.json`, `standards/lighting_and_camera.json`, `engine/roblox/ActionPoseEngine.luau`, `engine/roblox/LiveFaceRig.luau`, `engine/roblox/CombatVFXKit.luau`, and `engine/roblox/Camera90DegDirector.client.luau` first.

---

## 0. Real `KeyframeSequence` Animation Sourcing (Prefer Real Clips Over Hand-Typed Combat Angles!)
Before hand-coding complex combat joint Euler angles (`raF`/`raY`/`wYaw`), **ALWAYS prioritize real `KeyframeSequence` clips** scrubbed upload-free via `ActionPoseEngine.registerClip(clip)` + `ActionPoseEngine.evalAnimationClip(rec, clip, localT, { directSample = true })` (never steal private `AnimationId`s from other games — Roblox blocks cross-owner `AnimationId` playback):
1. **Creator Store Free `KeyframeSequence` Packs (`Roblox_Studio` MCP `search_asset` -> `insert_asset`):**
   - Search Creator Store for community-shared combat/sword/punch/dash/knockback models containing raw `KeyframeSequence` instances (typically inside `AnimSaves`), strip any scripts via `RigAndFaceKit.sanitizeCreatorStoreModel` (`WD-07`), and feed the `KeyframeSequence` directly into `ActionPoseEngine.evalAnimationClip` (zero cloud upload required!).
2. **Roblox Studio MCP Built-In AI `generate_animation`:**
   - Call `Roblox_Studio.generate_animation` directly from MCP with a clear R15 action prompt (e.g. two-handed sword horizontal slash, heavy gut punch, wall-slam knockback, acrobatic dodge) to generate native R15 `KeyframeSequence` clips on the spot, then scrub deterministically under `FilmTimeScale` with `ActionPoseEngine.evalAnimationClip`.
3. **Mixamo Free Motion-Capture (`.fbx` -> R15 Studio Import):**
   - When the user provides or requests AAA mocap combat/parkour moves, download free `.fbx` clips from Adobe Mixamo and import into an R15 rig in Roblox Studio (`Animation Editor -> Import -> From FBX Animation`) to save reusable `KeyframeSequence` clips under `ReplicatedStorage.AnimLibrary`.
4. **Hybrid Layering:** Combine real `KeyframeSequence` clips (`spec.clip`) with `ActionPoseEngine` procedural overlays (`lookAtWorldPos`, `hitstops`, `evalBallisticArc`, `solveTwoBoneIK`, `LiveFaceRig.evalFaceAtTime`) and **0.00s exact VFX sync** (`slashArc`, `ImpactFrame`, `slimeDeflect`)!

---

## 1. Action-Driven Dài–Ngắn `shots.json` Corridors & Pre-Roll Cinema Camera v2.1 (`SH-01..SH-15`)
In `picture-first` mode (`v2.1.0` default), choreograph at **100% real physical speed** (`0` gaps `> 40ms`, `SH-04`) — NEVER stretch a `1.5s` fight move into artificial slow-mo to fill a long narration line!
- **Shot Count & Natural Dài–Ngắn Cadence (`SH-01`, `SH-03`):** NEVER cut mechanically on a fixed timer (e.g., `1.7s/shot`)! Every shot `> 0.25s`, flexible median `0.80–6.00s`, max up to **`18.0s`** (`min_shots: 12` sprint / `24` flagship) so continuous 1-take combat chains or atmospheric reveals can breathe for **`6–15s+`** whenever characters and camera are actively moving. Cut ONLY when switching action beats, showing a sharp facial reaction/insert (`0.8–2.2s`), or shifting angles purposefully (Multi-Angle Tension Cuts) — plus **Pure-Action No-VO Beats (`1.5–4.0s`)** where SFX + Impact Frames + music carry peak action!
- **`90°` Vertical Roll (`SH-02`):** Set `"roll_90_deg": true` (`CFrame.lookAt(pos, lookAt) * CFrame.Angles(0, 0, math.rad(90 + dutch))`) so the Playtest viewport records native `1080x1920` detail sideways. All camera translations/rotations/shakes are evaluated in upright space **strictly BEFORE** applying the `90°` roll!
- **Calibrated 35mm Cinema Lens Table & Eye-Level Framing (`SH-05`, `SH-06`, `SH-10`, `SH-15`):**
  - Base shots use `FOV 52–70°`, `cam_height_studs 3.2–12.5`, and `player_cam_pitch_deg -28°..+8°`; `insert` prop shots use `FOV 35–45°`; `close`/`extreme` use `FOV 32–46°` (`12–45%` of shots, `SH-10`). Shoot dialogue, portraits, emotional reactions, and close interaction at **eye-level (`3.4–4.8` studs, `-28°..+8°` pitch)** facing the character front/3/4; reserve elevated `6.5–9.0` stud cameras strictly for wide establishing shots (`>= 12` studs horizontal standoff to avoid ceiling CCTV angles).
  - Use **`LENS_FOV_90`** (`mm18 = 58.7`, `mm24 = 45.7`, `mm35 = 32.3`, `mm50 = 22.9`, `mm85 = 13.6`, `mm120 = 9.6`) or `lensToFov90(mm)` via optional `lensMm` on `CameraKeyframe` / `frameShot` (`dolly_zoom` clamps FOV `10..95`), and `dofNear` (`GneefDOF.NearIntensity` `0.25..0.38`) for foreground parallax bokeh.
- **7 Framing Archetypes (`Camera90DegDirector.frameShot(preset, subjectPos, subjectForward, opts)`) & `TargetGroup`:**
  - `eye_close` (`FOV 38°`, intimate 3/4 portrait), `ots` (`FOV 44°`, Over-The-Shoulder 2-shot with `secondaryPos`), `low_hero` (`FOV 48°`, `+10..16°` upward heroic angle), `high_vulnerable` (`FOV 56°`, `-22..-26°` dread/vulnerability angle), `two_shot_side` (`FOV 54°`, eye-level 2-actor dialogue), `tracking_lead` (`FOV 56°`, leading 3/4 follow-cam), and `wide_establish` (`FOV 62°`, `dist >= 13.0` studs back for shallow pitch).
  - Pass `targetActors: { string }?` for portrait-corrected **`TargetGroup` 9:16 auto-framing** (`AR = 9/16` projection + wall-occlusion raycast guard).
- **180° Line-of-Action / Shot-Reverse-Shot & Foreground Parallax Depth:**
  - Keep `side` (`+1` or `-1`) consistent across `ots` and `two_shot_side` dialogue cuts so characters maintain clean screen direction across edits without flipping eye-lines.
  - Layer foreground shoulders, props, or architectural frames near the lens edge in `ots`/`tracking_lead` shots for 3D parallax separation (`dofNear`).
- **Shot-Size Contrast Progression (Camera Monotony Guard, `SH-15`):**
  - Never string `>= 6` consecutive shots in the same `place_id` sharing the exact same `size`, exact same `cam_move`, and `<= 0.5` stud `cam_height_studs` variance (unless `intentional_match_cut: true` is declared). Alternate framing sizes (`wide` -> `medium` -> `close` -> `insert`), camera moves, and elevations across story beats!
- **Dual-Clock (`filmT` vs `actionT`), Overlap Cuts, Splines, `Trauma²` Shake & Impact Frames (`Camera90DegDirector.client.luau`):**
  - **Dual-Clock & Overlap Cuts:** `evalWarpedActionTime(hitstops, filmT)` integrates hitstop time-dilation and publishes `FilmClock_filmT`, `FilmClock_actionT`, and `FilmClock_timeScale` workspace attributes every frame so `ActionPoseEngine` & `CombatVFXKit` freeze in lockstep. Use `worldTimeOffset` (e.g. `-0.07s` on incoming tight impact close-up) for Jackie Chan double-impact overlap cuts.
  - **Live Rig Tracking & Arc-Length Splines:** Anchor camera keys via `followActor` / `lookAtActor`; `evalArcLengthSpline` glides uneven keyframes at constant velocity with upright `CFrame.lookAt` orientation (`catmull_glide`, `push_in`, `pull_back`, `orbit`, `whip_pan`, `crash_zoom`, `snap_in`, `ease_out_cubic`, `dolly_zoom`).
  - **Stateless `Trauma²` 6D Shake & Mocap Handheld (`evalTrauma6D`, `HANDHELD_PROFILES` / `evalMocapHandheld`):** Trigger `impulses` (`trauma`, `decay`, `freq`, `dirWorld`, `kickStuds`, `fovPunchDeg`) for `trauma * trauma` 6D Perlin shake + directional kickback + FOV punch, and layer 4 mocap handheld profiles (`idle`, `combat_stalk`, `heavy_impact`, `earthquake`) pre-roll.
  - **3-Frame Sakuga Impact Frames (`evalImpactFrames`):** Declare `impactFrames` (`dur >= 0.11s` so each phase is `>= 50ms` and survives `30 FPS` capture): Phase 1 (`Contrast = -2.0`, `Saturation = -1.0`, `Brightness = 0.08` invert) -> Phase 2 (`Contrast = 50`, B&W silhouette + optional `Highlight` skipping `SharpFaceCard` parts).
- **Living-Town Depth, Spacing & Jump-Cut Guards (`SH-07..SH-09`, `SH-11`, `SH-12`, `SH-14`):**
  - `35–75%` of shots frame `2+` actors (`SH-09`) with `min_actor_spacing_studs >= 3.5` (`SH-08`), **except** genuine intimacy/contact pairs marked `"intimacy_contact": true` / `"allow_intimate_contact": true` (`>= 1.0` stud closeness), and `abs(face_yaw_deg) <= 40°` (`SH-07`).
  - `>= 45%` same-place continuity cuts and `>= 80%` moving camera (`SH-11`); final `t1` within `±2.5s` of last word in `words.json` + contact sheets in `qa/shots_contact*.jpg` (`SH-12`).
  - **No Jump-Cuts (`SH-14`):** Consecutive same-place cuts on the same solo hero and same `size` MUST shift camera position `>= 1.5 studs` or switch shot size/angle; `whip_pan` & `orbit` shots must declare non-zero camera/target travel.

---

## 2. CombatAnimEngine v2.0 (`R15`/`R6`) & Facial Acting (`ActionPoseEngine` + `LiveFaceRig`, `SH-13`, `SH-16`)
NEVER animate dramatic shots with 1 frozen static `POSE`, mechanical `sin(t*15)` motor shake, `#rec.name` length hashes, T-pose arm flailing, or wall-clock default `Animator` tracks under slow-mo!
1. **Use `ActionPoseEngine.luau` v2.0 (`ReplicatedStorage.ActionPoseEngine`):**
   - **15-Joint Articulated R15 + Distributed 3-Segment Spine:** Auto-detects R15 vs R6. Supports full 6-DOF Root (`xOff`, `zOff`, `rPitch`, `rRoll`, `rYaw`), 3-DOF Hips (`llA`/`llY`/`rlA`/`rlY`), R15 Elbows/Knees/Wrists/Waist (`lElbow`, `rElbow`, `lKnee`, `rKnee`, `lWrist`, `rWrist`, `waistF`, `waistS`, `waistY`), and distributes R15 torso flexion across `Root` (40%) + `Waist` (40%) + `Neck` (20%) to prevent waist gaps. Drive joints via `Motor6D.Transform` (`useTransform = true`) or `C0`.
   - **Upload-Free Clip Scrubbing (`registerClip`, `scrubTrack`):** Register studio-generated `KeyframeSequence` / `CurveAnimation` clips locally via `AnimationClipProvider:RegisterAnimationClip` and scrub deterministically (`Speed = 0`, `TimePosition = clamp(...)`) under `FilmTimeScale` with zero cloud upload.
   - **Headstackk `BodyAttach` Weapon `Motor6D` (`attachWeaponMotor`):** Attach weapons onto `BodyAttach` `Motor6D` driven by `wPitch/wYaw/wRoll/wX/wY/wZ` (automatically ensuring `BladeHilt` + `BladeTip` attachments for `CombatVFXKit`).
   - **`t3ssel8r` 2nd-Order Dynamics (`createSecondOrder`):** Deterministic `1/120s` sub-stepped spring-damper overshoot/follow-through with automatic reset on `shotId` change or negative `worldTimeOffset` cuts.
   - **Sakurai Hitstop, Micro-Jitter & Stepped Frames (`evalCombatClocks`):** Freezes `actorT` during `hitstops`, outputs deterministic strike-axis `hitJitter`, and supports optional `stepFps` (e.g. `12` or `15` fps *Spider-Verse* stepped lightning/slashes).
   - **Cascadeur Analytic Ballistics (`evalBallisticArc`) & 2-Bone Analytical IK (`solveTwoBoneIK`):** Deterministic parabolic launch/slam arcs `(pos, vel)` and O(1) Law-of-Cosines two-bone IK for two-handed grips & collar grabs.
   - **Upper/Lower-Body Channel Layering (`layerUpperOverLower`):** Combine `lowerPose` (`walk`, `run`, `sneak`, `sit_desk`) with any `upperPose` (`point_alert`, `idle_chat`, `hold_object_chest`, `cower_shield`, `melee_ready`, `sword_ready`) and optional `upperWeight` (`0..1`) inside `evalActor` so characters gesture, carry props, or look around while moving!
   - **3D World-Space Gaze Solver (`lookAtWorldPos` -> `computeWorldGaze`):** Pass `lookAtWorldPos` into `evalActor` to compute exact relative yaw/pitch from the actor's `HumanoidRootPart`, driving Head-Lead (`Neck` `70%`) + Torso follow-through (`30%`).
   - **Custom Data-Driven `keyframes[]` Clips (`composeKeyframes`):** Author bespoke multi-beat R6/R15 animations as pure data (`spec.keyframes = { {u=0, ...}, {u=0.35, ease="outBack", ...} }`) supporting `linear`, `smooth`, `outCubic`, `inCubic`, `outBack`, `outBounce`, and `snap` easing.
   - **Zero-Slide Path Locomotion (`evalPathLocomotion`):** Evaluate `waypoints` via `ActionPoseEngine.evalPathLocomotion(waypoints, u, opts)` to get world `cframe`, exact arc-length `walkDistStuds` locked to `2.25` (walk) / `2.65` (run) stride, turn-banking lean (`bankDeg` -> `tS`), and start/stop deceleration settling (`motionScale`) so legs plant cleanly instead of freezing mid-stride (`SH-16`).
   - **6-Category Universal Pose Library (`solvePose`):**
     1. *Social/Dialogue:* `idle`, `idle_chat`, `listen_nod`, `shrug_doubt`, `whisper_lean`, `laugh_hard`, `wave_greet`, `point_alert`
     2. *Emotional/Reaction:* `heroic_resolve` (grounded, replaces `±88°` scarecrow T-pose `SH-16`), `recoil_shock`, `cower_shield`, `slump_defeat`, `shiver_fear`, `whip_turn`, `cheer`
     3. *Object Interaction:* `inspect_low`, `reach_grab`, `hold_object_chest`, `push_heavy`, `pull_heavy`, `reach_knot`, `yank_bandage`
     4. *Action/Combat:* `melee_ready`, `melee_strike`, `melee_flurry`, `sword_ready`, `sword_slash_horiz`, `sword_deflect_recoil`, `sword_flurry`, `gauntlet_windup`, `gauntlet_punch`, `gut_punch_fold`, `wall_slam_back`, `wall_slide_down`, `limp_spike_slide`, `chasm_dive`, `cast_power`, `throw_power`, `dodge_lean`, `heal_hands`, `telekinesis`
     5. *Locomotion:* `walk`, `run`, `sneak`, `umbrella_walk`, `stumble_back`
     6. *Seated/Kneeling:* `kneel_tend`, `sit_desk` (4 `sit_variant` postures; ban Roblox `178130996`)
   - **4-Phase Curves, Crowd Desync & Time-Freeze (`SH-13`):** Every dramatic shot `> 0.90s` uses multi-beat progressions (`beats[]` auto-blending `0.12s`) — NEVER repeat the identical static dramatic `pose` + `mood` across consecutive cuts. Hash full `actorName` via `seededHash` (never `#rec.name`, never map `idle_chat` to `wave`), and use `pose = "frozen"` for `frozenAngles` Time-Freeze Snapshots (never shared `POSES.frozen`).
2. **Use `LiveFaceRig.evalFaceAtTime` (Zero Dead Faces):**
   - Drive blinks deterministically (`evalT`), cycle `talk_a`/`talk_e`/`o` over `wordsInShot` on speaking characters (hold 1 strong shape on screams/gasps), use **`worry_wave` (`~`)** / `run_so` for trembling whispers & fear, **`grit_teeth` (`quyet_tam`)** for determination, and `revealT` for eye-power reveal face-glow pulses — while locking `LiveFaceHideEyes = true` until blindfolds/bandages clear the brow!

---

## 3. Rehearsal (`8 FPS` Motion-Arc Spot-Checks), Real-Time `60 FPS` Take & Blind 9-Check Review (`LG-08`, `LG-09`, `H6`)
1. Stage shots in Studio via `Roblox_Studio` MCP, capture compact **`8 FPS`** rehearsal strips (`4x4` grid, `2 rows = 8 frames = 1s`) into `qa/shots_contact*.jpg` / `qa/rehearsal/*.jpg` so keyframe arcs (`wind-up -> overshoot -> settle`) and lighting wrap stay readable without 15 FPS token bloat, and pass `python scripts/rv_cli.py ci shots --json`.
2. **`8 FPS` Motion-Arc Spot-Check Audit (`SH-16`):** Extract `8 fps` contact strips on key dramatic transitions (title reveal, interactive set-piece trigger, combat/contact climax, final reveal) and verify eye-level framing, zero foot-sliding, and clean prop/diegetic timing before passing `G7`!
3. **Real `60 FPS` Sideways Take:** Ask user for hands-off window, trigger `FilmGoServerTime` (`[-0.50..-0.40s]` white sync-flash), and run:
   ```bash
   python scripts/capture_90deg_win.py record --seconds <dur+4> --out out/raw_sideways.mp4
   ```
   *(If Windows GDI blocks low-fps capture, use deterministic slow-motion `FilmTimeScale = 0.25..0.38` + `SyncFlashGui` trim + `ffmpeg` speed-up & `transpose=2` so output matches native `60 FPS` 1080x1920 cleanly!)*
4. **Independent Blind Reviewer (`reviewer_id != executor_id`):** Inspects `qa/shots_contact*.jpg` via `read_file` (`H6`) **without reading `shots.json`**, logs `init -> step -> complete`, and submits 9-check verdicts (`rv_cli.py review submit`) covering `100%` of `qa/blind_review/manifest.json` (`LG-08`, `LG-09`).
