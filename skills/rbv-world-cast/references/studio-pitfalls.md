# Roblox Studio Pitfalls & Fixes (Distilled from `laSenu`, `Zubairxuba` & `HitanshG07`)

1. **Green Debug Square on Noses:** `WeldConstraint` renders a green gizmo in Studio Edit captures -> always join `SharpFaceCard` with classic `Weld` (`WD-06`).
2. **Blurry Foreground Rigs & Jagged Edges:** `DepthOfFieldEffect` disables Roblox Studio's anti-aliasing -> keep `DepthOfFieldEffect.Enabled = false` and force `settings().Rendering.EditQualityLevel = Enum.QualityLevel.Level21`.
3. **1-Frame Old/Blank Face Flash:** Swapped face textures appear 1 frame late unless preloaded -> keep 2x2 off-screen `ImageLabel` residents via `FaceKeepResident` in `Camera90DegDirector.client.luau`.
4. **Crowd Overhead Tags Bleeding Through Faces:** `BillboardGui.AlwaysOnTop = true` draws background tags over foreground actors -> always keep `AlwaysOnTop = false` and set `TextLabel.Rotation = 90` for the rolled camera.
5. **Actors Landing on Roof Overhangs or Sinking Into Roads:** Sidewalks sit higher than roads -> raycast downward from `+6` studs (never `+25` studs, which hits ceilings/awnings) via `RigAndFaceKit.placeGrounded`.
6. **R6 Dropping Layered Clothing:** R6 silently drops 3.0 layered clothing -> use classic `Shirt`/`Pants` template IDs and rigid `HairAccessory`/`HatAccessory` meshes, verifying accessory count after spawn.
7. **Snow & White Outfit Blowout:** On winter/snow sets, clamp `ExposureCompensation <= -0.25` (`snow_glare_safe`) and use saturated cyan/amber props so evidence never vanishes into white snow.
