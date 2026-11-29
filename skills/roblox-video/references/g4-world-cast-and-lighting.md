# Gate `G4` Playbook — Studio World, Canonical Cast, `LiveFaceRig v3` & Calibrated `@Gneef` `Future` Lighting (`v1.3.0`)

Unlocks **ONLY after Gate `G3` (ElevenLabs Voice & Master-Clock `words.json`) passes** (`H3`). Read `standards/lighting_and_camera.json`, `engine/roblox/GneefFutureLighting.luau`, `engine/roblox/ActionPoseEngine.luau`, `engine/roblox/LiveFaceRig.luau`, and `engine/roblox/RigAndFaceKit.luau` first.

---

## 1. Baseplate, Module Injection & Calibrated `@Gneef` `Future` Lighting (`WD-01`, `WD-02`, `WD-08`, `WD-09`, `WD-11`)
1. Open `engine/place/Master_Gneef_Future_Baseplate.rbxlx` (or active Studio place with `Future` lighting & `EditQualityLevel = Level21`), then inject the **5 engine scripts** via `Roblox_Studio` MCP `execute_luau`:
   - `ReplicatedStorage.GneefFutureLighting`
   - `ReplicatedStorage.ActionPoseEngine`
   - `ReplicatedStorage.RigAndFaceKit`
   - `ReplicatedStorage.FacePack.LiveFaceRig`
   - `StarterPlayer.StarterPlayerScripts.Camera90DegDirector` (`LocalScript`)
2. Apply mood presets strictly matching location type via `GneefFutureLighting.apply(preset)`:
   - **Outdoor presets (`is_interior: false`):** `day` (`ClockTime 15.6`, `Brightness <= 2.35`, `Exposure -0.10`, `camFill = 0`), `golden_azan` (`16.5`, `Brightness <= 2.35`), `gneef_night_horror` (`20.6`, `Haze 0.65`, `camFill >= 0.40`, `WD-09`), `snow_glare_safe`.
   - **Interior presets (`is_interior: true`, `WD-11`):** **NEVER use `day` or `golden_azan` indoors!** Use **`interior_dramatic`** (classrooms, halls — lowers ambient sky bleed `envDiffuse = 0.45` so **1-sided** window `SpotLight`s carve real face shadow wrap instead of flat symmetric blowout) or **`warm_interior`** (`ClockTime 19.2` dark exterior so evening/night bedrooms never flood from open camera walls).
   - **Selective Time-Freeze (`blue_time_freeze`, `WD-11`):** Uses negative world saturation (`cc.Saturation = -0.78`) paired with `GneefFutureLighting.setSelectiveMonochromeWorld(true, setsContainers, {heroModel})` so the entire frozen classroom/town turns cold monochrome slate while ONLY the hero remains full color!
3. **Anti-Blowout, Cage Shadow & VFX Hygiene (`WD-08`, `WD-11`):**
   - Keep `Bloom.Threshold >= 2.0` (`WD-08`), floor/stone/wall surfaces `albedo <= 215` via `GneefFutureLighting.clampSurfaceAlbedo(setModel, 210)` (`WD-11`), and thin lamp struts / window bars / rain parts `CastShadow = false` via `GneefFutureLighting.disableCageShadows(setModel)` (stops black `X` grid shadows on streets).
   - Build fire/magic/energy FX with `GneefFutureLighting.createOrganicEnergyOrb` (`Core <= 1.2` stud Neon diameter, layered `ParticleEmitter` flame tongues/sparks, `PointLight.Brightness <= 1.8`, `Range <= 14`) — NEVER spawn giant `2.5–3.5` stud solid Neon spheres, Saturn rings, or `Brightness 3.4+` floor-blasting lamps!
   - Check stage trims & overlapping floor plates (`StageTrim` vs `StageMarble`): offset trim vertically or build open border arcs so discs never Z-fight or flash yellow-white.
   - `Camera90DegDirector` automatically moves `CamFill` **35° off-axis** and scales intensity by camera distance (`camFill = 0` in daylight) so close-ups never suffer flashgun chest/face blowout. Use `dofBlur` / `GneefFutureLighting.setControlledDOF` only with exact target `FocusDistance` for gentle background bokeh on medium/close shots.

---

## 2. Canonical Hero **Nhím** & User-Locked Cast Conventions (`WD-03..WD-06`)
NEVER replace Nhím with a generic placeholder or force bulky 3D box clothes! Always follow the series canonical cast bible:

1. **Canonical Hero `Nhim` (Classic Blocky R6, `5.00 studs`):**
   - **Skin:** `#d89b70` (`RGB(216, 155, 112)`), Legs base `#16181e` (clean pant hem, **NO bulky 3D shoes on long pants**).
   - **Hair:** Official UGC `Short Black Messy Hair` (`HairAccessory = "6346833550"`, `MeshId = rbxassetid://6331878381`, `TextureId = rbxassetid://6346828311`, NO hat unless episode story explicitly requires headgear/bandage).
   - **Outfit:** Default town outfit = Real Madrid white home jersey (`ShirtId = 133564627589879` / `ShirtTemplate = "http://www.roblox.com/asset/?id=82391534754595"`) + realistic dark baggy jeans (`PantsId = 97745413092880` / `PantsTemplate = "http://www.roblox.com/asset/?id=81906245925985"`). **Story-Setting Continuity Exception:** When an episode takes place inside a **uniformed school / academy / faction** (e.g. classmates wearing navy blazers & ties), dress Nhím in that matching blazer/uniform (or childhood pajamas in age-5 flashcards) so his silhouette separates cleanly from pale floors/glow VFX instead of blowing out bright white!
   - **Story Attachments (optional per episode):** e.g., tight curved white eye bandage hugging `radius ≈ 0.625` smoothly around the Head (zero bulky protruding blocks).
2. **Supporting & Everyday Cast (User-Locked Series Convention — Diverse Silhouettes!):**
   - **NEVER make the whole cast identical blocky squares!** Mix **diverse official Roblox R6 `CharacterMesh` body silhouettes** (ALWAYS use the **RAW internal `.mesh` IDs** below — NEVER Catalog `HumanoidDescription` bundle wrapper IDs — and ALWAYS set `BaseTextureId = 0, OverlayTextureId = 0` on every `CharacterMesh` so bundle textures never bleed onto outfits):
     - **`Blocky`** (Classic R6 — canonical `Nhim` & `Nhim_5yo`, plus occasional chunky guys)
     - **`Woman` (239)** (`T=82987757, RA=83001181, LA=83001137, LL=746826007, RL=746825633`) — curved feminine silhouette for adult women & female leads
     - **`GirlBlocky_R20`** (`T=48112070, RA=27111864, LA=27111419, LL=27111857, RL=27111882`) — classic cinched-waist female torso + sleek limbs
     - **`RobloxGirl`** (`T=319346857, LA=376541126, RA=303665872, LL=303665905, RL=303665804`) — slender teen girl silhouette
     - **`Man` (238)** (`T=82907945, RA=82908019, LA=82907977, LL=81487640, RL=81487710`) — athletic adult male silhouette
     - **`R20` (311)** (`T=27111894, RA=27111864, LA=27111419, LL=27111857, RL=27111882`) — sleek modern teen/young-adult silhouette
     - **`RobloxBoy`** (`T=376169183, LA=279174949, RA=279174886, LL=319336109, RL=319336155`) — lean young teen boy silhouette
     - **`ChubbyMan`** (`T=46345096, RA=82908019, LA=82907977, LL=81487640, RL=81487710`) — warm round-belly baker / older craftsman silhouette
     - **`Superhero`** (`T=32328670, LA=32328397, RA=32328563, LL=32328520, RL=32328627`) — broad imposing bully / guard silhouette
   - **Diverse natural skin tones** (`#ffdec6`, `#f2c4a2`, `#e5b085`, `#d89a6f`, `#c6865c`, `#b57a52`, `#6d442b`) & varied hairstyles.
   - **Clean Everyday & Role Outfits:** Use verified pure-flat white classic `Shirt` templates tinted via `Shirt.Color3` (`Short = 3821306746`, `MidShort = 8885418977`, `Long = 10627019667`) so forearms/hands stay natural skin color, paired with clean dark solid legs/pants (`10831108088` / `81906245925985`, **NO bulky 3D shoes on long pants**). Add crisp story/role accents (school uniform lapels/ties/buttons fitted cleanly to the character's `bodyType`, teacher collar + pointer wand, baker toque + apron, guard cap, raincoat) whenever the story calls for uniforms or professions.
   - **Hard Ban (`WD-04`):** NEVER build sweaters, scarves, beanies, or floors out of 3D `Part` boxes with `Enum.Material.Fabric`!

---

## 3. Canonical Expression & Face System (`LiveFaceRig v3` + `FacePack.RANDOM`, `WD-05`, `WD-06`)
NEVER use a single flat rectangular `SharpFaceCard` sticking out in front of a curved cylindrical head (it clips on 3/4 angles and looks like a floating paper sticker)!

1. **Speaking / Hero / Featured Cast -> `LiveFaceRig v3` (`engine/roblox/LiveFaceRig.luau`):**
   - Uses 3 scale-aware **cheek-hugging curved plates** (`EyeRPlate`, `EyeLPlate` at `radius = 0.602 * scale`, `angle = ±16°`; `MouthPlate` at `Z = -0.604 * scale`) with classic `Weld` (zero `WeldConstraint`, `AlwaysOnTop = false`).
   - Crisp black-outlined white U-shaped sclera + moving capsule pupils (`lookAt`, `blink`, `startAutoBlink`, `setEyeColor` for colored eye powers!) + dynamic eyebrows + minimalist cartoon mouth (`13` moods: `binh_thuong`, `vui_tuoi`, `vui_nhe`, `hao_huc`, `cuoi_tit`, `dac_y_nhe`, `nghi_ngo`, `tuc_nhe`, `buon_nhe`, `lo_lang_nhe`, `ngac_nhien_nhe`, `mat_do`, `nham_mat`).
   - Respects `LiveFaceHideEyes = true` (e.g., opaque sunglasses or Nhím's white eye bandage hides `EyeRPlate`/`EyeLPlate` cleanly while keeping mouth animation alive).
2. **Non-Speaking Background Crowd -> `FacePack.RANDOM` `Decal` on `Head`:**
   - Pulls deterministically from the user's **filtered `RANDOM` folder** (`D:\mmo\youtube\roblox_face_pack\RANDOM\*.png` -> verified `rbxassetid://...` IDs in `face_catalog.json`), placed as a crisp `Decal` (`Name = "face"`, `Face = Enum.NormalId.Front`) directly curved onto `Head`.
   - Sets `rig:SetAttribute("HasFunnyCrowdFace", true)` so `LiveFaceRig` never overwrites funny crowd faces.
   - Labeled/meme decals may also be swapped briefly onto heroes ONLY for comedic punchlines (`useComplexEmotion`).

---

## 4. Creator Store Kits, `world_spec.json` & Visual Sign-Off (`WD-07`, `WD-10`, `H6`)
1. Load `2–5` Creator Store kits, immediately run `RigAndFaceKit.sanitizeCreatorStoreModel` (`creator_store_scripts_stripped: true`, `WD-07`), leave 1 open camera wall + floor apron on interiors, and stage background NPCs.
2. Declare all cast & places in `world_spec.json`, capture `qa/world/cast_*.jpg` and `qa/world/set_*.jpg` via `Roblox_Studio` MCP `screen_capture` (`WD-10`), open **BOTH** via `read_file` (`H6`), run `python scripts/rv_cli.py ci world --json`, get `user_quote` in `gates/G4.review.md`, and pass `G4`.

---

## 5. Known Roblox Studio Pitfalls & Exact Fixes
1. **Green Debug Square on Noses:** `WeldConstraint` draws a green gizmo -> always use classic `Weld` (`WD-06`).
2. **Blurry Foreground Rigs vs Background Bokeh:** Unmanaged `DepthOfFieldEffect` disables Studio anti-aliasing -> disable stray DOFs (`initHygiene`) and use `GneefFutureLighting.setControlledDOF(true, exactHeroDistance, ...)` ONLY on targeted close/medium shots for gentle warm background bokeh.
3. **Floating Flat Face Clipping:** Never use a flat `1.15x1.15` plane at `-0.62` studs -> use curved `LiveFaceRig v3` (`±16°`, `0.602*s`) for heroes and `Head` `Decal` (`FacePack.RANDOM`) for crowd.
4. **Crowd Overhead Tags Bleeding Through Faces:** Keep `BillboardGui.AlwaysOnTop = false` (`WD-06`) and `TextLabel.Rotation = 90` for rolled camera.
5. **Actors Floating or Sinking:** Measure `GetBoundingBox()` `pivToBottom` and raycast downward from `+6` studs (never `+25` studs) excluding `Cast`/`FX` folders.
6. **Bulky 3D Shoes on Long Pants:** Never slap thick shoe blocks under full-length jeans/slacks — keep clean dark leg hems flush with the floor.
7. **Streetlamp `X`-Shadows, Bright-Stone Blowout & Z-Fighting Stage Discs (`WD-11`):** Always run `disableCageShadows` on lamps/bars, keep surface albedos `<= 215` RGB (`clampSurfaceAlbedo`), never use outdoor `day`/`golden_azan` presets indoors, and never overlap decorative discs at the exact `Y` top of a stage floor.
