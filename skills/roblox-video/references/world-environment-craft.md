# Lightweight 3D World & Environment Craft Playbook (`v2.3.0`)

Load alongside `references/g4-world-cast-and-lighting.md` whenever building or upgrading any Roblox Studio set/map. Designed for **self-built procedural Luau worlds** that look wide, cohesive, and story-rich while staying **rock-solid 60 FPS** (`<= 1,500` Parts, zero Creator Store bloat or FPS capture drops).

---

## 1. The 3-Ring Lightweight Open-World Architecture (Wide Horizon, Low GPU Cost)

Never trap an outdoor/town story inside a cramped `40×40` flat box, and never spam 500 heavy meshes that tank 60 FPS capture. Split every world into **3 deliberate distance rings**:

| Ring | Radius | Part Budget | Craft Focus | Performance Lock |
| :--- | :--- | :--- | :--- | :--- |
| **Ring 1 — Hero Stage** | `0–80` studs | `300–600` Parts | Exact script architecture (windows, doors, shops, paths, hollow trees, streams), storytelling prop clusters, interactive rigged props (`WD-12`) | `Anchored = true`; `CanCollide = false` on decorative trim; `CastShadow = false` on tiny clutter & window bars |
| **Ring 2 — Midground World** | `80–200` studs | `250–550` Parts | Modular trees (`50–90` stylized trunks + 3–5 cluster canopy blocks), neighboring houses, fences, winding road/creek | **Instanced modular templates** (`Clone` + `PivotTo` + `0.80..1.35x` scale & random yaw); `CastShadow = false` on canopy leaves & bushes (only main trunks/buildings cast shadows!) |
| **Ring 3 — Horizon Silhouette** | `200–450` studs | `25–50` Parts | `12–18` low-poly layered hill/mountain wedges + tall distant forest silhouette ring + `Atmosphere` haze + `Clouds` | `CastShadow = false`, `CanCollide/CanTouch/CanQuery = false`; eliminates empty map edges on wide/one-shot pans! |

- **Multi-Level Stylized Ground (Better Than Flat Plates, Lighter Than Dense Voxel Grass):**
  - Build subtle terrain relief with layered `Part`/`Wedge` terraces (gentle slopes, sunken creek beds, raised rail embankments, dirt trails) instead of 1 flat rectangle — gives exact deterministic `Y` footing (zero character sinking!), zero Terrain `Decoration` grass lag, and instant `0.01s` world-state swapping (e.g. Summer Green -> Autumn Drought -> Burnt Ash -> Regrowth via attribute-tagged color/material tables!).
  - When true `workspace.Terrain` water/hills are used, keep `Terrain.Decoration = false` (or sparse) and carve thick chunks cleanly with `FillBlock`/`FillBall`/`FillCylinder`.

---

## 2. Organic Carving & Procedural Craft in Pure Luau (Zero Boxy Slop!)

Stop building curved or hollow story landmarks out of chunky stacked bricks:
1. **Real Hollow Cavities & Arches (`GeometryService:SubtractAsync` / `UnionAsync`):**
   - Carve real hollow tree trunks, cave mouths, arched doorways, tunnel portals, and broken walls in Edit mode via `GeometryService:SubtractAsync(basePart, { cutterPart }, { CollisionFidelity = Enum.CollisionFidelity.Default, RenderFidelity = Enum.RenderFidelity.Automatic, SplitApart = true })` (run once during world build, never per-frame!).
2. **Modular Kit Snapping & Variation:**
   - Build reusable modular kits on a clean grid (`4`-stud exterior facade / `2`-stud interior / `0.5`-stud props) with **2–4 variants** (corner, straight, door/window breakups, roof trim).
   - Never model unseen backfaces behind locked walls; vary tree lean (`±4..9°`), branch height, and 3–4 muted color tones (`albedo <= 215` RGB, `WD-11`) so rows never look cloned.
3. **Lightweight Material Richness (`MaterialVariant` + `Atmosphere` + `Clouds`):**
   - Upgrade flat primitives visually WITHOUT adding triangles by combining Roblox built-in PBR materials (`WoodPlanks`, `Slate`, `Cobblestone`, `LeafyGrass`, `Mud`, `Basalt`), optional `generate_material` `MaterialVariant`s, `Atmosphere` (`Density 0.25..0.42`, `Haze 1.2..2.4`), `SunRaysEffect`, and subtle `Clouds`.
   - Use **`generate_procedural_model`** (primitive-part parameterized models) when you want clean editable architecture/props, and reserve `generate_mesh` strictly for `1–3` focal organic hero shapes (`maxTriangles <= 3000`) when Luau primitives/Motor6D rigs cannot capture the silhouette.

---

## 3. Set Dressing, Sightlines & Environmental Storytelling

1. **Cluster Method (Zero Uniform Clutter Wallpaper):**
   - Pick **1 story beat per corner** (e.g. *noodle counter mid-lunch*, *rice cake offering at forest edge*, *child's windowsill with morning gifts*).
   - Place **3–7 meaningful props** + **1–2 wear/story cues**, then **STOP** — leave intentional negative space so characters read cleanly in silhouette!
2. **Landmarks & Sightlines:**
   - Every zone MUST have **1 tall readable landmark** (giant ancient tree, noodle shop lantern sign, wooden bridge, hilltop house) + a distinct color/value identity so viewers orient instantly within `0.5s`.
   - Use **leading lines** (dirt paths, stepping stones, creek banks, fences, warm lanterns) pointing straight toward the hero or dramatic destination.
   - **Camera Corridor Clearance:** Always keep `>= 8–12` studs of unobstructed sightline along main action/tracking lanes (especially for `combat_one_shot` lateral trucks and `wide_establish` shots) — never drop stray low branches or columns in front of the lens!
3. **Human Scale Reference:**
   - Verify every doorway (`>= 6.8` studs tall × `4.0` wide), window sill (`~2.8–3.2` studs from floor), counter (`~2.6` studs), and giant landmark against a `5.0`-stud canonical `Nhim` rig (`WD-03`) before locking the set.

---

## 4. Hard 60 FPS Performance Hygiene Checklist (Before Passing World Gate)

- [ ] **Parent Last:** Set all properties (`Anchored`, `Size`, `CFrame`, `Material`, `Color`, `CastShadow`, `CanCollide`) BEFORE setting `.Parent`.
- [ ] **Shadow Discipline:** `CastShadow = false` on all leaves, grass tufts, pebbles, fences, thin lamp cages (`disableCageShadows`), and Ring-3 horizon silhouettes; limit `Shadows = true` to sun + at most `1–3` hero local lights per active set.
- [ ] **Physics Off on Decor:** `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false` on all non-floor decorative parts.
- [ ] **Particle & Transparency Cap:** Keep active `ParticleEmitter`s focused on the active shot (rain, fire waves, embers) with bounded rates so overdraw never drops Studio below `60 FPS` (`<= 10` capture drops).
- [ ] **State-Toggle Ready:** Organize dynamic world parts into clean folders (`SummerFoliage`, `DroughtFoliage`, `BurntAsh`, `ActiveFire`, `HeroProps`) so time-of-day, weather, and story transformations switch deterministically with `evalT`.

---

## Credits & Open-Source Synthesis
Distilled and adapted for lightweight, self-built 60 FPS Roblox Studio story worlds from:
- **`roblox-world-building` & `roblox-performance`** — [EL4CTEO/roblox-skills](https://github.com/EL4CTEO/roblox-skills): Luau part/pivot hygiene, `GeometryService` carving, `ProceduralModel`, `Atmosphere`/`Clouds`, and client 60 FPS budgets.
- **`environment-artist` & `set-dressing`** — [arjun988/blender-skills](https://github.com/arjun988/blender-skills) *(MIT License)*: modular grid kits, 3-zone density rules, Cluster Method storytelling, and negative space.
- **`roblox-world-level-design`** — [AshExplained/roblox-skills](https://github.com/AshExplained/roblox-skills): landmark orientation, sightlines, leading lines, and performance-aware layout.
