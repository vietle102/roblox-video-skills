# 3D Cinematography & Shot Direction Playbook (`v2.2.0`)

Load alongside `references/g5-direction-and-90deg-capture.md` whenever planning `shots.json` or authoring `Camera90DegDirector` keyframes. Turns vague "make it cinematic" instincts into **motivated 3D camera grammar, blocking geometry, and executable Roblox Studio shots** without confusing bloat.

---

## 1. Core Directing Laws (Read Before Placing Any Camera)

1. **Walter Murch's Rule of Six (Why & When to Cut):**
   Cut in strict priority order: **Emotion (51%) > Story (23%) > Rhythm (10%) > Eye-trace (7%) > 2D Axis (5%) > 3D Space (4%)**. Cutting purely for "fast pace" while breaking emotion or readability ruins combat. Hold a continuous **6–15s one-take** whenever uninterrupted action hits harder than choppy close-ups!
2. **Fincher's Motivated Camera Law:**
   Every camera move MUST answer **"what changed?"** (a character decided, threat entered, pressure tightened, focus shifted). If nothing changed, keep the camera **static** or a subtle breath — never float aimlessly.
3. **Three-Jobs Rule:**
   Every shot must do at least ONE job: **(a) Change emotion**, **(b) Advance physical action/info**, or **(c) Increase pressure**. If it does none, cut it.
4. **Spielberg Spatial Clarity Law ("Geography Before Action"):**
   Before any fight or chase, establish the 1-sentence spatial map (*"Hero enters left, Boss blocks center exit, stone wall sits right"*). Keep the camera on ONE side of the **180° Axis of Action** so screen direction never flips randomly across cuts.
5. **Blocking First, Camera Second:**
   A badly blocked scene needs 6 choppy cuts to explain what 1 clean spatial arrangement says in silence. Decide actor distance, height differential, and movement paths FIRST, then place the camera to read that geometry.
6. **One Main Move Per Shot (Sealed Start -> End):**
   Pick **1 dominant camera move** per shot (2 max, joined by an explicit beat trigger). Every move has a clear start frame, end frame, speed, and what stays fixed. **Frame 0 is the thumbnail/poster** — never open on black or an empty frame.
7. **Stepped Rhythm Ladder (Pause Before Impact):**
   Avoid flat equal-length cuts. Build stepped rhythm (`long -> shorter -> shorter -> HELD PAUSE -> impact -> aftermath`). A 1–2s still or slow beat right before a strike makes the impact hit twice as hard.

---

## 2. Decision Cheat Sheet: Situation & Emotion -> Exact Roblox Camera Recipe

Choose the camera from **what the viewer should feel or learn**, never from what looks flashy.

| Situation / Feeling | Primary Camera Choice | Roblox `Camera90DegDirector` Recipe | Watch Out |
| :--- | :--- | :--- | :--- |
| **Fluid 1-Take Combat / Duel** *(preferred house style)* | Slightly wider breathing 1-take + gentle sideways drift | `frameShot("combat_one_shot", aPos, fwd, { secondaryPos = bPos, dist = 12.2 })` + `moveMode = "lateral_truck"` + `lateralDriftStuds = ±2.4` + `handheldProfile = "combat_stalk"` (`0.45`) | Never spin 360° dizzying orbits; keep both fighters + weapon arcs readable inside 9:16! |
| **Knockback / Wall Slam Impact** | Wall-mounted receiver lens (actor flies straight into camera) | `frameShot("impact_lens_rush", launchPos, dir, { wallPos = wallPt, dist = 0.95 })` + `fovWarpPeakDeg = 12` + `Trauma²` impulse + `evalImpactFrames` | Anchor camera `0.9–1.2` studs off wall so actor rushes toward lens without clipping through camera! |
| **Dash / Sprint / Towering Threat** | Low ground-skimming speed angle | `frameShot("ground_skim", pos, fwd, { dist = 7.4 })` + `followActor` / `lookAtActor` + subtle `fovWarpPeakDeg = 8` | Keep `1.0–1.3` studs off floor (`+10..15°` upward) so legs & foreground streaks rush past cleanly. |
| **Panic / Disorientation / Impact Recoil** | Rigid Body / Weapon Mount (SnorriCam / Dunkirk mount) | `attachToPart = "Nhim.HumanoidRootPart"` (or `"Boss.RightHand"`), `attachOffset = CFrame.new(0, 0.4, -3.2)` + `handheldProfile = "heavy_impact"` | Use briefly (`0.8–2.2s`) at peak shock; face/weapon stays locked while the 3D world whips past. |
| **Realization / Decision / Rising Tension** | Slow Push-In (camera physically approaches) | `frameShot("eye_close", ...)` -> tighter key, `moveMode = "push_in"`, `lensMm = 50` (`FOV ~38–42°`) | Stop moving the exact beat the jaw locks or eyes widen. Never confuse Push with Zoom! |
| **Isolation / Aftermath / Loss** | Slow Pull-Back (subject shrinks into space) | `eye_close` -> `wide_establish`, `moveMode = "pull_back"`, `lensMm = 24–35` | End frame MUST reveal the scale of the surrounding room/chasm swallowing the character. |
| **Dialogue / Power Standoff** | Static or OTS Shot-Reverse-Shot (same 180° side!) | `frameShot("ots", a, fwd, { secondaryPos = b, side = 1 })` + `dofNear = 0.30` foreground shoulder blur | Keep `side` locked across cuts (`+1` or `-1`); shift camera `>= 30°` between same-subject cuts (`SH-14`). |
| **Hidden Threat / Clue Already in Frame** | Rack Focus (near <-> far depth shift) | Static cam + interpolate `dofFocusDist` from foreground prop (`3.5`) to background threat (`14.0`), `dofBlur = 0.35`, `dofNear = 0.32` | Needs real depth separation (`>= 5` studs between foreground & background planes). |
| **New Info Off-Frame / Clearing Cover** | Reveal Pan (turn) or Pedestal Rise (lift level) | `moveMode = "pedestal"` (clears desk/pillar with level lens) or `whip_pan` / slow pan to target | Pan turns in place; Pedestal lifts straight up without tilting; Truck slides sideways for parallax. |
| **Sudden Shock / Horror Closing In** | Dolly Zoom (Vertigo) or Crash Zoom | `moveMode = "dolly_zoom"` (`FOV 42° -> 68°`) with corridor/pillar depth cues behind centered hero | Subject must stay centered; needs background pillars/hallway so space visibly stretches/crushes. |
| **Scale / Geography Establishing** | Wide Shot with Scale Ruler + 3-Layer Depth | `frameShot("wide_establish", ..., { dist = 14..18 })`, `lensMm = 18–24`, slow `lateral_truck` or `static` | Always place a known-size ruler (human figure/doorway) next to giant halls/monsters so scale reads huge! |

---

## 3. Look-Alike Camera Pairs (Never Confuse These!)

- **Pan vs Truck (`lateral_truck`):** Pan turns in place (sweeps scene); Truck slides the whole camera sideways so near props race past while far walls drift slowly (**true 3D parallax**).
- **Tilt vs Pedestal (`pedestal`):** Tilt pitches up/down in place (shoes -> face); Pedestal raises/lowers the whole camera with a level lens (rising over a wall/table to reveal behind it).
- **Zoom vs Dolly (`push_in`/`pull_back`):** Zoom changes `FOV` only (flattens/enlarges evenly); Dolly moves the camera physically through 3D space (foreground/background separate).
- **Long Take vs Slow Motion:** Long take = **no cut** at full physical speed (builds real-time immersion); Slow motion = playback speed stretch (use sparingly, never to pad narration!).
- **Dutch Angle vs Roll:** Static `dutchDeg = ±4..8°` adds tension/unease; animated roll = vertigo/falling.
- **Handheld vs Gimbal:** Same route, different texture — `handheldProfile = "idle"` / `"combat_stalk"` adds grounded breath/presence; clean `catmull_glide` / `lateral_truck` feels smooth and controlled.

---

## 4. Blocking & Power Geometry (Stage Subtext Before Shooting)

| Power Device | 3D Geometry | Audience Read |
| :--- | :--- | :--- |
| **Height Differential** | Standing vs kneeling (`~1.8` studs) / floor (`~3.2` studs) / towering boss | Higher body owns the room; floor = defeat/vulnerability. |
| **Level Break** | Character deliberately kneels, stands, or slams down mid-shot | Cheapest visible status reversal without needing a cut. |
| **Foreground Dominance** | Near actor/weapon fills 2–3× frame height of far actor (`dofNear`) | Whoever is closest to the lens commands attention even silently. |
| **Stillness vs Movement** | One advances (`10 -> 4` studs); the other does not flinch or step back | Stillness = dominance; whoever moves first wants/fears something. |
| **Boxed by Architecture** | Doorframe, archway, or pillars hugging the silhouette | Character is trapped or judged by the space. |
| **3-Layer Depth Staging** | Foreground edge prop (`dofNear`) + Midground action + Lit background world | Turns flat 9:16 vertical shots into theatrical 3D cinema. |

---

## 5. Pre-Capture & Blind-Review Failure Checklist

Before locking `shots.json` or running final 60 FPS capture, verify zero hits on these sequence killers:
- [ ] **Too many moves in 1 shot:** Fighting push + orbit + climb in 2s -> simplify to 1 clean move.
- [ ] **Subject & camera colliding:** Actor runs straight into a pushing-in camera -> decide: lead backwards (`tracking_lead`), wait static (`impact_lens_rush`), or truck sideways (`combat_one_shot` + `lateralDriftStuds`).
- [ ] **Every shot moving at the same speed:** Add at least 1 held/static beat before the climax so motion lands.
- [ ] **Screen direction flips:** Hero moves left->right in Shot A, suddenly right->left in Shot B -> restore 180° side.
- [ ] **Missing geography or scale ruler:** Action starts before viewer knows where hero, threat, and walls sit.
- [ ] **Flat mechanical rhythm:** Every shot identical length -> apply stepped Dài–Ngắn rhythm (`6–14s` breathing combat one-takes contrasted with `0.8–1.9s` sharp reactions/inserts).
- [ ] **9:16 vertical framing check:** Keep captions lower-third clear, preserve intentional headroom, and use vertical space (low `ground_skim`, `pedestal`, tall architecture) as an advantage.

---

## Credits & Open-Source Synthesis
Distilled and adapted for 9:16 Roblox Studio 3D production (`Camera90DegDirector.client.luau`) from:
- **`shot-director`** — [AustinZ21/cinematic-skills](https://github.com/AustinZ21/cinematic-skills) *(MIT License)*: move cheat sheets, 9 look-alike pairs, Nolan/Spielberg/Fincher time-and-space direction, and review checklist.
- **`dramaturgy.md`** — [smixs/visual-skills](https://github.com/smixs/visual-skills) by Serge Shima *(CC BY 4.0)*: Walter Murch Rule of Six, Three-Jobs Rule, Fincher motivated camera, Spielberg spatial clarity, and Rhythm Ladder.
- **`blocking-and-staging.md`** — [wuwangzhang1216/DirectorSKILL](https://github.com/wuwangzhang1216/DirectorSKILL): power geometry and blocking-first staging principles.
- **`camera-cinematography`** — [arjun988/blender-skills](https://github.com/arjun988/blender-skills) *(MIT License)*: 3D MCP lens/composition checklist.
