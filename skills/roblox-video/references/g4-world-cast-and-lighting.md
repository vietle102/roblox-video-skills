# Gate `G4` Playbook — Studio World, Catalog Cast, `@Gneef` `Future` Lighting & Pitfalls

Unlocks **ONLY after Gate `G3` (ElevenLabs Voice & Master-Clock `words.json`) passes** (`H3`). Read `standards/lighting_and_camera.json`, `engine/roblox/GneefFutureLighting.luau`, and `engine/roblox/RigAndFaceKit.luau` first.

---

## 1. Baseplate, Module Injection & `@Gneef` `Future` Lighting (`WD-01`, `WD-02`, `WD-08`, `WD-09`)
1. Open `engine/place/Master_Gneef_Future_Baseplate.rbxlx` in Roblox Studio (`Lighting.Technology = Future` token `4`, `AvatarJointUpgrade = Disabled` token `1`, `StreamingEnabled = false`, `WD-01`, `WD-02`), then inject the 3 engine scripts via `Roblox_Studio` MCP `execute_luau` (`ReplicatedStorage.GneefFutureLighting` + `ReplicatedStorage.RigAndFaceKit` as `ModuleScript`s, and `StarterPlayer.StarterPlayerScripts.Camera90DegDirector` as a `LocalScript` reading from `engine/roblox/*.luau`).
2. Apply mood presets via `GneefFutureLighting.apply(preset)` (`day`, `golden_azan`, `gneef_night_horror`, `warm_interior`, `snow_glare_safe`):
   - Keep `Bloom.Threshold >= 2.0` (`WD-08`) so neon/lamps glow without blowing out skin.
   - On night/horror sets, add shadow-casting window `SpotLight`s (`GneefFutureLighting.addShadowSpotLight`, `.Shadows = true`), optional `addLightShaftBeam` / `attachFloatingMotes`, and `cam_fill_brightness >= 0.40` (`WD-09`).

---

## 2. Authentic Catalog Cast & Razor-Sharp `400 PPS` Faces (`WD-03..WD-06`)
1. Spawn actors via `RigAndFaceKit.spawnCatalogActor` (`CreateHumanoidModelFromDescription` with real Catalog `shirt_id`, `pants_id`, `hair_ids` on classic cylindrical `SpecialMesh` heads, `WD-03`).
2. **Hard Ban (`WD-04`):** NEVER build sweaters, scarves, beanies, or floors out of 3D `Part` boxes with `Enum.Material.Fabric` — the #1 cheap LLM-Luau tell!
3. **Sharp Faces (`WD-05`, `WD-06`):** Attach faces via `RigAndFaceKit.attachSharpFaceCard` (`SurfaceGui` `PixelsPerStud >= 350`, classic `Weld` `0.62` studs in front of `Head`, `AlwaysOnTop = false`).

---

## 3. Creator Store Kits, `world_spec.json` & Visual Sign-Off (`WD-07`, `WD-10`, `H6`)
1. Load `2–5` Creator Store kits, immediately run `RigAndFaceKit.sanitizeCreatorStoreModel` (`creator_store_scripts_stripped: true`, `WD-07`), leave 1 open camera wall + floor apron on interiors, and stage background NPCs.
2. Declare all cast & places in `world_spec.json`, capture `qa/world/cast_*.jpg` and `qa/world/set_*.jpg` via `Roblox_Studio` MCP `screen_capture` (`WD-10`), open **BOTH** via `read_file` (`H6`), run `python scripts/rv_cli.py ci world --json`, get `user_quote` in `gates/G4.review.md`, and pass `G4`.

---

## 4. 7 Known Roblox Studio Pitfalls & Exact Fixes
1. **Green Debug Square on Noses:** `WeldConstraint` draws a green gizmo -> always use classic `Weld` (`WD-06`).
2. **Blurry Foreground Rigs:** `DepthOfFieldEffect` disables Studio anti-aliasing -> keep `DepthOfFieldEffect.Enabled = false` and `EditQualityLevel = Level21`.
3. **1-Frame Blank Face Flash:** Preload swapped face textures in off-screen `2x2` `ImageLabel`s (`FaceKeepResident` in `Camera90DegDirector.client.luau`).
4. **Crowd Overhead Tags Bleeding Through Faces:** Keep `BillboardGui.AlwaysOnTop = false` (`WD-06`) and `TextLabel.Rotation = 90` for rolled camera.
5. **Actors Floating on Roofs or Sinking in Roads:** Raycast downward from `+6` studs (never `+25` studs) via `RigAndFaceKit.placeGrounded`.
6. **R6 Dropping Layered Clothing:** Use classic `Shirt`/`Pants` template IDs and rigid `HairAccessory`/`HatAccessory` meshes on R6.
7. **Snow & White Outfit Blowout:** Clamp `ExposureCompensation <= -0.25` (`snow_glare_safe`) and use saturated cyan/amber props.
