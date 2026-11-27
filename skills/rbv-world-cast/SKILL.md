---
name: rbv-world-cast
description: Use when building Roblox Studio places, sanitizing Creator Store kits, dressing R6/R15 catalog characters, attaching 400 PPS SurfaceGui faces, or configuring @Gneef Future ShadowMap lighting for Gate G4 after Gate G3 voice passes — enforces Master_Gneef_Future_Baseplate.rbxlx, blocks Fabric 3D-box clothing tells, and verifies WD-01..WD-10.
---

# rbv-world-cast · Gate `G4` (Studio World, Catalog Cast & `@Gneef` Future Lighting)

Unlocks ONLY after Gate `G3` (ElevenLabs Voice & Master-Clock `words.json`) passes in `gates/log.jsonl` (`H3` Voice-First Lock). Read `standards/lighting_and_camera.json`, `engine/roblox/GneefFutureLighting.luau`, `engine/roblox/RigAndFaceKit.luau`, and `references/studio-pitfalls.md` before building any set or character.

## 1. Baseplate & `@Gneef` Future Lighting (`WD-01`, `WD-02`, `WD-08`, `WD-09`)
1. Always open `engine/place/Master_Gneef_Future_Baseplate.rbxlx` in Roblox Studio (`Lighting.Technology = Future`, `AvatarJointUpgrade = Disabled`, `StreamingEnabled = false` pre-baked in XML).
2. Apply one mood preset per place via `GneefFutureLighting.apply(preset)` (`day`, `golden_azan`, `gneef_night_horror`, `warm_interior`, `snow_glare_safe`):
   - Keep `Bloom.Threshold >= 2.0` (`WD-08`) so lamps/neon glow without blowing out character skin.
   - On night/horror sets, add shadow-casting window `SpotLight`s (`GneefFutureLighting.addShadowSpotLight`, `.Shadows = true`), optional `addLightShaftBeam` / `attachFloatingMotes`, and set `cam_fill_brightness >= 0.40` (`WD-09`).
   - Keep `DepthOfFieldEffect` OFF (`EditQualityLevel = Level21`).

## 2. Authentic Catalog Cast & Razor-Sharp Faces (`WD-03..WD-06`)
1. Spawn actors via `RigAndFaceKit.spawnCatalogActor` (`CreateHumanoidModelFromDescription` with real Catalog `shirt_id`, `pants_id`, `hair_ids` on classic cylindrical `SpecialMesh` heads).
2. **Hard Ban (`WD-04`):** NEVER build sweaters, scarves, beanies, or floors out of 3D `Part` boxes with `Enum.Material.Fabric` — that is the #1 cheap LLM-Luau tell!
3. **Sharp Faces (`WD-05`, `WD-06`):** Render faces via `RigAndFaceKit.attachSharpFaceCard` (`SurfaceGui` `PixelsPerStud >= 350` welded `0.62` studs in front of `Head` with classic `Weld`, NEVER `WeldConstraint`; `AlwaysOnTop = false`).

## 3. Living Creator Store Places & Visual Approval (`WD-07`, `WD-10`, `H6`)
1. Load well-voted Creator Store kits (`2–5` reusable places), immediately run `RigAndFaceKit.sanitizeCreatorStoreModel` (`creator_store_scripts_stripped: true`, `WD-07`), build interiors with 1 open camera wall + floor apron, and stage place-appropriate background NPCs.
2. Declare all cast & places in `world_spec.json`, capture `qa/world/cast_*.jpg` and `qa/world/set_*.jpg` via Studio MCP `screen_capture`, inspect BOTH via `read_file` (`H6`), run `python scripts/rv_cli.py ci world --json`, secure user approval (`user_quote` in `gates/G4.review.md`), and pass `G4`.
