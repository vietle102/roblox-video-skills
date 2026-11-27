# Player-Camera Craft & Staging Rules (`@Gneef` / `laSenu` Synthesis)

1. **Places, Not Isolated Face Interviews:** Amateur AI videos frame 1 person alone at eye level (`FOV 40°`) on every sentence -> the town feels dead. Keep the wide player-camera (`FOV 58–65°`, `8–11` studs high) moving smoothly through populated rooms and streets so customers, classmates, and walkers remain visible in depth.
2. **Pick Shot Size by Sentence Meaning:**
   - *New place / crowd / town scale* -> `wide` (geography first within 2s).
   - *Physical action / slapstick / chase* -> `full` (body comedy reads in full figure).
   - *Dialogue / everyday beat* -> `medium` or `two_shot` angled `~45°` open toward the lens (horseshoe staging, never closed circles or collinear radial lines).
   - *Key twist / shock / object clue* -> `close` (`FOV 36–44°`) or `insert` (`FOV 38–42°`).
3. **Shortest-Arc Yaw/Pitch Blending:** Never linearly blend two opposite look vectors (which swings the camera into the sky or floor); interpolate position along Catmull-Rom splines and blend yaw/pitch angles along the shortest arc (`Camera90DegDirector.client.luau`).
4. **Poses vs Locomotion:** Never apply custom shoulder/arm poses while an R6 walk track is active (they fight each other); stop walking `0.15s` before a pose pop (`4–8f` wind-up -> `1.18x` overshoot -> moving hold). On screams or grunts, hold one strong expression face instead of rapid talking-mouth flaps.
