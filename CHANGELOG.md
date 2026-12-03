# Changelog

## `v2.3.0` (2026-12-03)
- **Lightweight 3D World & Environment Craft Playbook (`skills/roblox-video/references/world-environment-craft.md`):**
  - Distilled and unified the highest-signal lightweight map-building rules from `EL4CTEO/roblox-skills` (`roblox-world-building`, `roblox-performance`), `arjun988/blender-skills` (`environment-artist`, `set-dressing`, MIT), and `AshExplained/roblox-skills` (`roblox-world-level-design`), tuned specifically for **self-built procedural Luau worlds** holding rock-solid `60 FPS` (`<= 1,500` Parts).
  - Codifies the **3-Ring Lightweight Open-World Architecture** (Ring 1 Hero Stage `0–80` studs, Ring 2 Midground World `80–200` studs, Ring 3 Horizon Silhouette `200–450` studs + `Atmosphere`/`Clouds`), **`GeometryService:SubtractAsync` organic hollow carving** (hollow trees, arches, caves), **Cluster Method set dressing** (3–7 meaningful props per beat, zero uniform clutter), **Landmarks & Camera Corridor Sightlines**, and a hard **60 FPS Performance Hygiene Checklist** (`CastShadow = false` on foliage/decor, parent-last instancing, dynamic state-toggle folders).
  - Wired into `SKILL.md`, `references/g4-world-cast-and-lighting.md`, and `rules/AGENTS.md` (progressive disclosure: loads ONLY at `G2`/`G4` World Gate).

## `v2.2.0` (2026-12-03)
- **Unified 3D Cinematography & Shot Direction Playbook (`skills/roblox-video/references/cinematography-director.md`):**
  - Synthesized the highest-signal, zero-bloat filmmaking rules from `AustinZ21/cinematic-skills` (`shot-director`, MIT), `smixs/visual-skills` (`dramaturgy.md`, CC BY 4.0), `wuwangzhang1216/DirectorSKILL` (`blocking-and-staging.md`), and `arjun988/blender-skills` (`camera-cinematography`, MIT) and mapped every rule 1-to-1 onto Roblox 9:16 3D production.
  - Includes **Walter Murch Rule of Six**, **Fincher Motivated Camera**, **Three-Jobs Rule**, **Spielberg Spatial Clarity**, **Situation & Emotion -> Exact Roblox Camera Recipe Cheat Sheet**, **9 Look-Alike Camera Pairs** (Pan vs Truck, Tilt vs Pedestal, Zoom vs Dolly, Long Take vs Slow Motion, etc.), **Blocking Power Geometry**, and a **Pre-Capture Sequence Failure Checklist**.
- **Camera Engine `v2.1.0` (`engine/roblox/Camera90DegDirector.client.luau`):**
  - Expanded `frameShot` from 7 -> **11 framing archetypes**, adding `combat_one_shot` (breathing `11.5–13.5` stud wide-medium 1-take action shot), `impact_lens_rush` (wall-mounted receiver camera anchored `0.95` studs off `wallPos` so knocked-back actors fly straight into the lens), `ground_skim` (`1.15` studs off floor looking `+10..15°` upward), and `body_mount_preset`.
  - Added effortless `lateralDriftStuds` (gentle sideways parallax drift on any 1-take shot), `moveMode = "lateral_truck"` & `"pedestal"`, rigid `attachToPart` / `attachOffset` body/weapon/vehicle mounts (`"Actor.PartName"`), and `fovWarpPeakDeg` / `fovWarpT` Sakuga dash/impact FOV stretch pulse (100% backwards-compatible).
- **Real `KeyframeSequence` Sourcing & Flexible Dài–Ngắn Pacing (`standards/pacing.json`, `g4`, `g5`, `SKILL.md`):**
  - Added 3 legal real-animation sourcing paths (`search_asset`/`insert_asset` free Creator Store `AnimSaves`, Roblox Studio MCP `generate_animation` + `generate_mesh`/`generate_scene`/`generate_texture`, and Adobe Mixamo `.fbx` mocap).
  - Relaxed `standards/pacing.json` (`shot_median_sec: [0.80, 6.00]`, `shot_max_sec: 18.00`, `min_shots: 12` sprint / `24` flagship) so continuous 1-take action shots breathe naturally without forced `1.7s` mechanical cutting.

## `v2.1.0` (2026-12-03)
- **Picture-First Action Pipeline (`--mode picture-first` default in `tools/new_episode.py`; legacy `--mode voice-first` 100% preserved):**
  - Gate order `G1 Brief -> G2 World/Cast -> G3 Full-Speed Animation & Capture (Blind Review) -> G4 Picture-Fitted Script & [tags] -> G5 Credit-Safe ElevenLabs Voice -> G6 Audio/Captions -> G7 Final Master`.
  - Eliminates artificial slow-mo caused by stretching fast combat across long narration lines: build & capture 100% physical-speed animation at `0` credits FIRST, then let the LLM trim narration cleanly to captured scene timecodes (`~4.3` VN words/s @ `1.15x`), with intentional **`1.5–3.5s` Pure-Action No-VO Beats (`pure_action_gaps`)** exempted from `VO-05`.
- **Mode-Aware Anti-Bypass Guard (`hooks/rv_guard.py`) & Linter (`engine/scripts/rv_lint.py`):**
  - `H3`, `H6`, `H7`, `GATE_DEPS`, `STAGE_DOMAIN`, `USER_APPROVAL_GATES`, and `BLIND_REVIEW_GATES` automatically adapt to `.rbv_episode.json`'s `pipeline_mode` (`picture_first` vs `voice_first`).
- **Zero-Chin-Crease `VisualHead` (`engine/roblox/RigAndFaceKit.luau`):**
  - `ensureClassicCylindricalHead` strips R15 Dynamic Head `FaceControls`/decals/textures, hides the native `MeshPart Head` (`Transparency = 1`, keeping all 15 `Motor6D`s intact), and welds a 100% smooth classic cylindrical `VisualHead` (`SpecialMesh Head`, `Scale = 1.25`).
- **Action-Driven Dài–Ngắn & Full-Speed Combat Standards (`standards/pacing.json`, `rules/AGENTS.md`, `SKILL.md`):**
  - Raised `shot_max_sec` to `8.0s` (`action_shot_sec: [3.0, 6.5]`, `reaction_insert_sec: [0.8, 1.9]`, `max_capture_drops: 10`), codified **Multi-Angle Tension Cuts**, **Continuity Lock**, `0.18–0.22s` `150°` whip-fast sword swings synced `0.00s` to VFX/hitstop, and **Dense 72-frame + `10–12 FPS` motion-arc QA**.

## `v2.0.0` (2026-12-02)
- **Pre-Roll Cinema Camera v2.0 (`Camera90DegDirector.client.luau`):**
  - Added calibrated 90°-rolled 35mm cinema lens FOV table (`LENS_FOV_90`: `18mm..120mm`, `lensToFov90`, `lensMm` support) and `dofNear` (`NearIntensity`) foreground parallax bokeh.
  - Added Dual-Clock (`filmT` vs `actionT` via `evalWarpedActionTime`, synced via `FilmClock_filmT` / `FilmClock_actionT` / `FilmClock_timeScale` attributes) and Jackie Chan `worldTimeOffset` double-impact overlap cuts.
  - Upgraded to pre-roll composable camera stack: upright `CFrame.lookAt` + constant-velocity arc-length centripetal Catmull-Rom (`evalArcLengthSpline`), portrait-corrected `TargetGroup` 9:16 auto-framing (`targetActors` with wall-occlusion guard), stateless `Trauma²` 6D Perlin shake + directional kickback + FOV punch (`evalTrauma6D`), 4 mocap handheld profiles (`HANDHELD_PROFILES` / `evalMocapHandheld`: `idle`, `combat_stalk`, `heavy_impact`, `earthquake`), and 3-frame Sakuga Impact Frames (`evalImpactFrames`, Phase 1 `Contrast = -2` invert + Phase 2 B&W silhouette, `>= 50ms`/phase).
- **Seamless R15/R6 Rig & CombatAnimEngine v2.0 (`RigAndFaceKit.luau`, `ActionPoseEngine.luau`):**
  - Added Seamless Blocky R15 (`BodyTypeScale = 0`, `ProportionScale = 0`, `attachJointBridgeCaps` elbow/knee/waist gap bridges, `layeredClothingIds` `WrapLayer` support, `bodyScale`, and safe `SharpFaceCard` reparenting to `Workspace.FaceCards` so Impact Frame `Highlight`s never box faces).
  - Upgraded `ActionPoseEngine.luau` to rig-agnostic R6 + 15-joint articulated R15 with distributed 3-segment spine bending (40% Root / 40% Waist / 20% Neck), `Motor6D.Transform` option, upload-free `KeyframeSequence`/`CurveAnimation` scrubbing (`registerClip`, `scrubTrack`), Headstackk `BodyAttach` weapon `Motor6D` (`attachWeaponMotor` + `BladeHilt`/`BladeTip`), `t3ssel8r` 2nd-order dynamics (`createSecondOrder`), Sakurai hitstop + micro-jitter + optional `stepFps` (`evalCombatClocks`), Cascadeur analytic ballistics (`evalBallisticArc`), closed-form 2-Bone analytical IK (`solveTwoBoneIK`), and 11 new universal combat poses (`sword_ready`, `sword_slash_horiz`, `sword_deflect_recoil`, `sword_flurry`, `gauntlet_windup`, `gauntlet_punch`, `gut_punch_fold`, `wall_slam_back`, `wall_slide_down`, `limp_spike_slide`, `chasm_dive`).
- **Lighting v2.0 & Deterministic `CombatVFXKit.luau` (`GneefFutureLighting.luau`, `CombatVFXKit.luau`):**
  - Added `abyss_pitch_black` preset, Oklab perceptual color interpolation (`lerpColorOklab`) + deterministic `evalLightingTimeline`, shadow-casting pooled `triggerImpactFlash`, crossed 3-plane volumetric shafts (`addCrossedLightShaft`), and `nearIntensity` parameter on `setControlledDOF`.
  - Created `engine/roblox/CombatVFXKit.luau` with 100% deterministic `actionT`/`filmT` combat VFX: `createSlashArc` / `evalSlashArc`, `createLightningArc` / `evalLightningArc`, `createSlimeDeflectSheen` / `evalSlimeDeflect`, `createWallImpactCrater` / `evalWallImpact`, and `createRadialSpeedlines` / `evalRadialSpeedlines`.

## `v1.5.0` (2026-12-02)
- **Cinema Camera Engine (`Camera90DegDirector.client.luau`, `WD-14`, `SH-15`):**
  - Added live rig tracking (`followActor`, `lookAtActor`, local/world offsets), cinema motion curves (`crash_zoom`, `snap_in`, `dolly_zoom`, `ease_out_cubic`), physics-damped impact shake (`impactT`, `impactAmp`, `impactDecay`), organic handheld breathing/step-bob (`bobAmp`, `bobFreq`), dynamic rack-focus (`dofBlur`, `dofFocusDist`), and reusable 7-archetype framing calculator (`frameShot`: `eye_close`, `ots`, `low_hero`, `high_vulnerable`, `two_shot_side`, `tracking_lead`, `wide_establish`).
  - Added viewport-aspect-safe 9:16 UI anchoring (`get9x16SafeRect`, `map9x16Anchor(uVert, uHoriz, rolled90)`) using `visFrac` so rolled `ScreenGui`s stay cleanly framed inside 9:16 on any Studio viewport aspect ratio (`1904x656`, `1920x1080`, etc.), and updated `WD-14` in `rv_lint.py` + docs to accept `map9x16Anchor` / `visFrac`.
  - Upgraded `g5-direction-and-90deg-capture.md` with actionable playbooks for the 7 `frameShot` archetypes, 180° line-of-action continuity, shot-size contrast progression, foreground parallax depth, live rig tracking, and beat-matched motion energy; added universal `SH-15` camera monotony guard in `rv_lint.py` (`>= 6` consecutive same-place shots sharing identical `size`, `cam_move`, and `<= 0.5` stud `cam_height_studs` variance without `intentional_match_cut`).
- **Composable R6 Animation Engine (`ActionPoseEngine.luau`, `SH-16`):**
  - Added Upper/Lower-body channel layering (`upperPose` + `lowerPose` via `layerUpperOverLower`), 3D world-space gaze & Head-Lead + Torso solver (`lookAtWorldPos` -> `computeWorldGaze`), custom data-driven `spec.keyframes` composer (`composeKeyframes`), zero-slide `evalPathLocomotion` (arc-length `walkDistStuds` locked to `2.25`/`2.65`, corner turn banking, start/stop deceleration settling), and a clean 6-category universal pose library.
- **De-Overfitted `WD-12` (Staged Physical Causality & Interactive Set Pieces):**
  - Removed the episode-overfitted door-keyword regex (`sập cửa|đóng cửa|mở cửa|DoorLeaf|setDoorOpenAngle`) from `engine/scripts/rv_lint.py`.
  - Reframed `WD-12` universally across `rv_lint.py`, `g4-world-cast-and-lighting.md`, `SKILL.md`, and `rules/AGENTS.md`: any `interactive_set_pieces` entry in `world_spec.json` must declare `rigged_state_api: true` driven by `evalT` instead of static geometry, and any place declaring `connects_adjacent_space: true` (or legacy `has_threshold_action: true`) must confirm `lit_adjacent_space: true`.

## `v1.4.0` (2026-12-01)
- **Eye-Level 9:16 Cinema Framing & Portrait Corridors (`lighting_and_camera.json`, `pacing.json`, `SH-15`):**
  - Widened `camera_corridors.player_cam_height_studs` from `[6.5, 13.5]` to `[3.2, 12.5]` and `player_cam_pitch_deg` from `[-32.0, -12.0]` to `[-28.0, 8.0]`, eliminating forced ceiling-CCTV top-down angles on medium/dialogue shots.
  - Widened `composition.closeup_shot_ratio` from `[0.07, 0.25]` to `[0.12, 0.45]` to match vertical 9:16 storytelling reliance on expressive chest-up portraits and close reactions.
  - Added `SH-15` (eye-level `3.4–4.8` stud, `-28°..+8°` pitch framing for dialogue/portraits/emotional reactions/close interaction; `6.5–9.0` studs reserved strictly for `>= 12`-stud wide establishing shots) and **8-FPS Transition Spot-Check Audit** in `g5-direction-and-90deg-capture.md`.
- **Grounded R6 Locomotion, Physical Contact & Universal Cinema Poses (`ActionPoseEngine.luau`, `SH-16`):**
  - Locked default R6 `strideStuds` to `2.25` (walk) / `2.65` (run) matching physical 2-stud R6 leg geometry to eliminate foot sliding / ice-skating.
  - Added deterministic `0.12s` intra-shot `beats[]` damping to eliminate 1-frame snap pops between sub-shot beats.
  - Replaced scarecrow T-pose `raise_arms_reveal` (`±88°`) with a clean grounded heroic stance (`laF=24, laA=-22, raF=24, raA=22`), added natural weight-shifted legs (`llF/rlF`) across standing poses, and added universal poses `inspect_low`, `hold_object_chest`, `melee_ready`, `melee_flurry`, and `push_heavy` (with backwards-compatible aliases `book_touch`, `book_hold_open`, `knife_ready`, `knife_flurry`, `door_slam_push`).
  - Added `SH-16` enforcing zero post-walk slide, zero scarecrow flailing, animated entity emergence (`0.12->1.0`), physical contact/impact feedback, and `8 fps` transition spot-checks.
- **Interactive Thresholds, Chronological Diegetic Reveals & Clean 9:16 UI Locks (`g4-world-cast-and-lighting.md`, `WD-12..WD-14`, `rv_lint.py`):**
  - Added `WD-12` (Interactive Thresholds & Portals: real hinged/sliding moving door/gate/barrier assembly with a lit adjacent space beyond the threshold), `WD-13` (Chronological Diegetic State Reveals: in-world readouts, signs, holograms, entities, and story props start hidden/blank and reveal ONLY on their exact spoken trigger beat, hiding during full-screen title cards), and `WD-14` (Clean 9:16 Typography & Rotated UI Geometry: frameless bold title typography without heavy UI boxes, square `UDim2.fromOffset(W, W)` containers for 90°-rotated `BillboardGui`s, and `(0.76, 0.50)` upper-third screen-space anchor for `rolled90 = true` diegetic/system callouts).
  - Expanded `rv_lint.py` from `66 -> 71` two-way verified rules (`WD-12..WD-14`, `SH-15`, `SH-16`) and synced `rules/AGENTS.md`.

## `v1.3.1` (2026-11-30)
- **Strict G2/G3 ElevenLabs Credit-Safety, Tag Hygiene & Block-by-Block Review (`VO-07`, `VO-08`, `AGENTS.md`, `g1-g2`, `g3`, `orchestrator.md`):**
  - Enforced `creative_get_model_guide` check at `0` credits before `G2`, banning hyphenated `[tags]` (`[matter-of-fact]`) per `eleven_v4`/`v3` `"plain words, no hyphens"` rule in `rv_lint.py` (`VO-07`) and `standards/voice_standard.json`.
  - Enforced **No-Whisper Narration Lock (`VO-07`)**: `[softly]`, `[whispers]`, and `[whispering]` are strictly forbidden on narration lines or slightly sad beats and allowed ONLY when character dialogue quotes explicitly require whispering (use `[serious]` or `0` tags for clear grounded narration).
  - Enforced **`generations_count: 1`** on every ElevenLabs MCP `creative_generate_speech` call (never leave default `2`x spend), `read_file` self-listening QA on every block take before sending to the user, and **block-by-block `qa/blocks_x115/B*_x115.mp3` delivery** (`B01` sample -> `B02`, `B03`... approved per block unless the user explicitly asks to auto-generate all remaining blocks).
  - Documented zero-credit `VO-05` dead-air (`> 450 ms`) remediation: FFmpeg `silencedetect` (`-34 dB`), `WHISPER_MODEL=small` re-alignment, and surgical dead-air/breath trims with `qa/_raw_backup/` preservation.

## `v1.3.0` (2026-11-29)
- **Cinema Lighting & VFX Recalibration (`GneefFutureLighting.luau`, `Camera90DegDirector.client.luau`, `WD-11`):**
  - Recalibrated `day` (`ClockTime 15.6`, `Brightness <= 2.35`, `Exposure -0.10`, `camFill = 0`) & `warm_interior` (`ClockTime 19.2`) to stop ACES `#FFFFFF` daylight/bedroom blowouts.
  - Added dedicated **`interior_dramatic`** (reduces outdoor sky bleed so 1-sided window spots carve real face shadow wrap indoors) and **`blue_time_freeze`** (`Saturation = -0.78` monochrome world + `setSelectiveMonochromeWorld` preserving hero color).
  - Upgraded `CamFill` to a **35° off-axis, distance-scaled bounce light** (auto-disabled in bright daylight and scaled down in close-ups), added target-locked optional `setControlledDOF` bokeh, `disableCageShadows`, `clampSurfaceAlbedo` (`<= 215` RGB), and `createOrganicEnergyOrb` (`<= 1.2` stud Neon core + layered fire emitters + bounded `<= 1.6` PointLight).
- **Deterministic 4-Phase R6/R15 Keyframe & Facial Engine (`ActionPoseEngine.luau`, `LiveFaceRig.luau`, `SH-13`, `SH-14`):**
  - Added `engine/roblox/ActionPoseEngine.luau`: `evalT`-locked 4-phase action curves (*Anticipation -> Snap -> 1.15x Overshoot -> Settle + Moving Hold*), sub-shot `beats[]` timelines, `FNV-1a` `seededHash` crowd phase/speed/variant desync (fixing `#rec.name` length collisions), 4 non-clipping seated poses replacing `178130996`, **True Time-Freeze Snapshot** (`frozenAngles` preserving mid-action pose), stride-matched walk/prop locks (zero slow-mo ice-skating), Head-Lead & Torso-Offset, and 120ms cross-shot joint blending.
  - Upgraded `LiveFaceRig.luau` with `worry_wave` (`~`), `grit_teeth`, tighter `EyePowerLight <= 1.4` floor-safe clamping, and slow-mo-safe `evalFaceAtTime` (multi-beat `mood_beats`, deterministic blinks, `words.json` lip-sync, and `revealT` blue face-glow pulse).
  - Expanded `rv_lint.py` from `63 -> 66` two-way verified rules (`WD-11`, `SH-13`, `SH-14` + `SH-08` `intimacy_contact` spacing exception) and aligned `8 FPS` contact-sheet inspection in `G5`.

## `v1.2.0` (2026-11-28)
- **Single All-in-One Skill Consolidation (`/roblox-video`):** Consolidated the 7 fragmented `rbv-*` slash skills into **1 unified master skill** (`skills/roblox-video/SKILL.md`) backed by 5 progressive-disclosure gate playbooks in `skills/roblox-video/references/` (`g1-g2-script-and-blocks.md`, `g3-elevenlabs-playbook.md`, `g4-world-cast-and-lighting.md`, `g5-direction-and-90deg-capture.md`, `g6-g7-audio-captions-delivery.md`). Invoking `/roblox-video` once now orchestrates all 7 linear gates end-to-end without cluttering the Skills menu.

## `v1.1.0` (2026-11-27)
- **Voice-First Linear Top Pipeline (`G1 -> G2 -> G3 -> G4 -> G5 -> G6 -> G7`):** Moved ElevenLabs `[tag]` review and voice synthesis strictly ahead of Roblox Studio (`G4` world/cast requires `G3` PASS in `rv_lint.py` & `hooks/rv_guard.py` `H3`).
- **ElevenLabs Credit-Protection Protocol (`SC-11`, `VO-08`, `H7`):** Sweet-spot `tts_blocks` (`75–240` chars), `0`-credit `qa/tts_preview.md` `[tags]` sheet, 1-sentence sample audition (`--mode sample` + `rv_cli.py voice approve-sample`), and per-block SHA-1 cached takes.

## `v1.0.0` (2026-11-27)
- Initial release of `roblox-video-skills` (`Master_Gneef_Future_Baseplate.rbxlx`, Luau Studio modules, `60 FPS` `90°` capture, 60+ lint rules, and `PreToolUse` anti-bypass guard).
