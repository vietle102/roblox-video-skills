--!strict
-- Camera90DegDirector.client.luau (v2.1.0 — Cinema Camera Engine: 90° Roll, Calibrated 35mm Lenses,
--   Dual-Clock Hitstop/Double-Impact Overlap, Pre-Roll Composable Camera Stack, Arc-Length Centripetal
--   Catmull-Rom, Portrait TargetGroup Framing, Stateless Trauma² 6D Perlin Shake, Mocap Handheld Profiles,
--   Near/Far Rack-Focus DOF, 3-Frame Sakuga Impact Frame Sequencer, 11 Framing Archetypes incl.
--   combat_one_shot / impact_lens_rush / ground_skim, Lateral Parallax Drift, Pedestal & attachToPart Mounts)
-- Place in StarterPlayerScripts.
-- Features:
--   1. Native 90° camera roll applied strictly as the FINAL post-multiply layer:
--      `shakenUprightCF * CFrame.Angles(0, 0, math.rad(90 + dutchDeg))` (zero 90° axis-swap bugs).
--   2. Calibrated 90°-rolled 35mm Cinema Lens Grammar (`LENS_FOV_90`, `lensToFov90`, `lensMm` on keyframes & `frameShot`).
--   3. Dual-Clock (`filmT` vs `actionT` via `evalWarpedActionTime`) + Jackie Chan `worldTimeOffset` overlap cuts,
--      publishing `FilmClock_filmT`, `FilmClock_actionT`, and `FilmClock_timeScale` on `workspace` every frame.
--   4. Arc-Length Centripetal Catmull-Rom (`evalArcLengthSpline`), lookAt-locked curved tracks,
--      and portrait-corrected `TargetGroup` 9:16 framing (`targetActors`) with wall-occlusion raycast guard.
--   5. Stateless `Trauma²` + 6D `math.noise` Perlin shake + directional kickback + FOV punch (`evalTrauma6D`),
--      plus 4 compact mocap handheld profiles (`HANDHELD_PROFILES` / `evalMocapHandheld`).
--   6. 3-Frame Sakuga Impact Frame sequencer (`evalImpactFrames`) driving `ImpactCC` + `Highlight` (skipping `SharpFaceCard`).
--   7. Dynamic Rack-Focus DOF (`dofBlur`, `dofNear`, `dofFocusDist`), 35° off-axis `CamFill`, and 9:16 safe UI anchoring.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local ContentProvider = game:GetService("ContentProvider")

export type CameraImpulse = {
	t: number,
	trauma: number,
	decay: number?,
	freq: number?,
	dirWorld: Vector3?,
	kickStuds: number?,
	fovPunchDeg: number?,
	seed: number?,
}

export type HitstopWindow = {
	t: number,
	dur: number,
	slowScale: number?,
}

export type ImpactFrameEvent = {
	t: number,
	dur: number?,
	style: string?,
	highlightModels: { Model }?,
	highlightActors: { string }?,
}

export type CameraKeyframe = {
	t: number,
	pos: Vector3,
	lookAt: Vector3,
	fov: number?,
	lensMm: number?,         -- optional 35mm cinema focal length (takes precedence over `fov` via lensToFov90)
	dutchDeg: number?,       -- e.g. ±4..8° on tension shots; 0 default
	cut: boolean?,           -- true = hard cut at t; false = smooth interpolated transition
	moveMode: string?,       -- "catmull_glide" | "lateral_truck" | "pedestal" | "push_in" | "pull_back" | "orbit" | "whip_pan" | "crash_zoom" | "snap_in" | "dolly_zoom" | "ease_out_cubic" | "static"
	lateralDriftStuds: number?, -- optional gentle sideways parallax drift in studs along upright camera Right (+ right, - left) across k1->k2
	attachToPart: string?,   -- optional rigid body/weapon/vehicle mount ("ActorName.PartName" or workspace part name)
	attachOffset: CFrame?,   -- local CFrame offset on attachToPart (e.g. CFrame.new(0, 0.4, -3.5) for SnorriCam)
	attachLookOffset: Vector3?, -- optional local point on attachToPart to aim at when mounted
	fovWarpPeakDeg: number?, -- optional Sakuga momentary FOV stretch/punch peak in degrees (e.g. +12 on dash/impact)
	fovWarpT: number?,       -- episode time when fovWarp peaks
	fovWarpDur: number?,     -- duration of fovWarp pulse in seconds (default 0.32)
	shakeAmp: number?,       -- legacy continuous micro-tremor amplitude in studs
	impactT: number?,        -- legacy world/episode time when impact impulse triggers
	impactAmp: number?,      -- legacy peak impulse displacement in studs
	impactDecay: number?,    -- legacy exponential decay rate (default 7.5)
	bobAmp: number?,         -- legacy subtle handheld/step bob amplitude in studs
	bobFreq: number?,        -- legacy handheld bob frequency in rad/s
	dofBlur: number?,        -- distant bokeh strength (0 = crisp full depth; 0.12..0.45 = shallow focus)
	dofNear: number?,        -- foreground parallax bokeh strength (`GneefDOF.NearIntensity`, default 0, e.g. 0.25..0.38)
	dofFocusDist: number?,   -- optional explicit focus distance in studs for mid-shot rack-focus
	followActor: string?,    -- optional actor Model name to anchor camera position relative to live rig
	followOffset: Vector3?,  -- offset in actor local space (or world space if followWorldSpace = true)
	followWorldSpace: boolean?,
	lookAtActor: string?,    -- optional actor Model name to dynamically track with lookAt
	lookOffset: Vector3?,    -- local offset on lookAtActor (default Vector3.new(0, 1.45, 0) = eye level)
	worldTimeOffset: number?,-- optional Jackie Chan double-impact overlap offset (e.g. -0.07 on tight impact close-up)
	targetActors: { string }?, -- optional TargetGroup actor names for portrait 9:16 auto-framing
	targetWeights: { number }?,
	targetRadius: number?,
	targetFillRatio: number?,
	targetMinDist: number?,
	targetMaxDist: number?,
	targetHeadroom: number?,
	handheldProfile: string?, -- "idle" | "combat_stalk" | "heavy_impact" | "earthquake"
	handheldScale: number?,
	impulses: { CameraImpulse }?,
}

export type EvalCameraOpts = {
	impulses: { CameraImpulse }?,
	filmT: number?,
	seed: number?,
}

export type HandheldHarmonic = {
	freq: number,
	amp: number,
	phase: number,
}

export type HandheldProfile = {
	posAmp: Vector3,
	rotDegAmp: Vector3,
	baseFreq: number,
	perlinMix: number,
	harmonics: { HandheldHarmonic },
}

-- Calibrated 90°-rolled 35mm cinema lens FOV lookup (20.25mm portrait-horizontal gate)
local LENS_FOV_90 = {
	mm18 = 58.7,
	mm24 = 45.7,
	mm35 = 32.3,
	mm50 = 22.9,
	mm85 = 13.6,
	mm120 = 9.6,
}

local function lensToFov90(mm: number): number
	return math.deg(2 * math.atan(10.125 / math.max(8, mm)))
end

-- 4 compact distilled mocap handheld profiles (multi-harmonic + Perlin 6-DOF, applied pre-roll)
local HANDHELD_PROFILES: { [string]: HandheldProfile } = {
	idle = {
		posAmp = Vector3.new(0.025, 0.032, 0.015),
		rotDegAmp = Vector3.new(0.42, 0.35, 0.28),
		baseFreq = 1.35,
		perlinMix = 0.45,
		harmonics = {
			{ freq = 0.85, amp = 0.58, phase = 0.2 },
			{ freq = 1.75, amp = 0.28, phase = 1.4 },
			{ freq = 3.20, amp = 0.14, phase = 2.7 },
		},
	},
	combat_stalk = {
		posAmp = Vector3.new(0.065, 0.085, 0.042),
		rotDegAmp = Vector3.new(0.95, 0.80, 0.72),
		baseFreq = 2.65,
		perlinMix = 0.55,
		harmonics = {
			{ freq = 1.40, amp = 0.46, phase = 0.6 },
			{ freq = 2.95, amp = 0.34, phase = 2.1 },
			{ freq = 5.40, amp = 0.20, phase = 0.9 },
		},
	},
	heavy_impact = {
		posAmp = Vector3.new(0.16, 0.20, 0.11),
		rotDegAmp = Vector3.new(2.20, 1.75, 2.40),
		baseFreq = 5.20,
		perlinMix = 0.65,
		harmonics = {
			{ freq = 2.10, amp = 0.40, phase = 0.4 },
			{ freq = 5.80, amp = 0.36, phase = 1.9 },
			{ freq = 11.4, amp = 0.24, phase = 3.1 },
		},
	},
	earthquake = {
		posAmp = Vector3.new(0.28, 0.34, 0.20),
		rotDegAmp = Vector3.new(3.20, 2.60, 3.80),
		baseFreq = 8.40,
		perlinMix = 0.75,
		harmonics = {
			{ freq = 3.10, amp = 0.35, phase = 0.1 },
			{ freq = 7.90, amp = 0.38, phase = 1.6 },
			{ freq = 15.2, amp = 0.27, phase = 2.8 },
		},
	},
}

-- 1. Hide all Roblox UI + mouse cursor immediately before frame 1
StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
task.spawn(function()
	for _ = 1, 20 do
		if pcall(StarterGui.SetCore, StarterGui, "TopbarEnabled", false) then break end
		task.wait(0.1)
	end
end)
pcall(function()
	game:GetService("TextChatService").ChatWindowConfiguration.Enabled = false
end)
UserInputService.MouseIconEnabled = false

local cam = workspace.CurrentCamera
cam.CameraType = Enum.CameraType.Scriptable

-- 2. Off-Axis Distance-Aware Bounce Fill Light (positioned 35° off key axis; disabled in bright daylight & scaled down in close-ups)
local camFillPart = Instance.new("Part")
camFillPart.Name = "CamFill"
camFillPart.Anchored = true
camFillPart.CanCollide = false
camFillPart.CanQuery = false
camFillPart.CastShadow = false
camFillPart.Transparency = 1
camFillPart.Size = Vector3.new(0.2, 0.2, 0.2)
camFillPart.Parent = workspace

local camFillLight = Instance.new("PointLight")
camFillLight.Range = 16
camFillLight.Brightness = 0.0
camFillLight.Color = Color3.fromRGB(255, 220, 192)
camFillLight.Shadows = false
camFillLight.Enabled = false
camFillLight.Parent = camFillPart

local function updateOffAxisFill(cf: CFrame, lookAtPos: Vector3, fov: number)
	local baseFill = Lighting:GetAttribute("CamFillBrightness")
	local fillNum = if type(baseFill) == "number" then baseFill else 0.0
	local dist = (cf.Position - lookAtPos).Magnitude
	local distScale = math.clamp(dist / 12.0, 0.20, 1.0)
	local fovScale = math.clamp(fov / 60.0, 0.65, 1.05)
	local eff = fillNum * distScale * fovScale
	if eff <= 0.02 then
		camFillLight.Enabled = false
		camFillLight.Brightness = 0
	else
		camFillLight.Enabled = true
		camFillLight.Brightness = eff
		-- +X on +90° Z-rolled camera = portrait UP; -Y = portrait RIGHT -> 35° off-axis upper-right fill
		camFillPart.CFrame = cf * CFrame.new(2.2, -1.6, -2.4)
	end
end

-- 3. Sync-Flash Overlay (Black pre-roll -> 100ms pure white flash at [-0.50, -0.40] -> transparent at t=0.00)
local syncGui = Instance.new("ScreenGui")
syncGui.Name = "SyncFlashGui"
syncGui.IgnoreGuiInset = true
syncGui.DisplayOrder = 999
syncGui.ResetOnSpawn = false

local syncFrame = Instance.new("Frame")
syncFrame.Size = UDim2.fromScale(1, 1)
syncFrame.BorderSizePixel = 0
syncFrame.BackgroundColor3 = Color3.new(0, 0, 0)
syncFrame.BackgroundTransparency = 1
syncFrame.Parent = syncGui
syncGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

-- 4. Preload & keep face textures resident in GPU memory (fixes 1-frame blank decal bug)
local function preloadFaceTextures(assetIds: { string })
	local keepGui = Instance.new("ScreenGui")
	keepGui.Name = "FaceKeepResident"
	keepGui.IgnoreGuiInset = true
	keepGui.ResetOnSpawn = false
	local preloadList = {}
	for i, tex in ipairs(assetIds) do
		local img = Instance.new("ImageLabel")
		img.Size = UDim2.fromOffset(2, 2)
		img.Position = UDim2.new(0, -10, 0, -10 - i * 3)
		img.BackgroundTransparency = 1
		img.ImageTransparency = 0.98
		img.Image = tex
		img.Parent = keepGui
		table.insert(preloadList, img)
	end
	keepGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	task.spawn(function()
		pcall(function() ContentProvider:PreloadAsync(preloadList) end)
	end)
end

-- 5. Viewport-Aspect-Safe 9:16 UI Helpers (immune to 1904x656 vs 1920x1080 Studio viewport cropping!)
-- When FFmpeg runs `transpose=2` (90° CCW) and center-crops to 9:16, only the central `visFrac = min(1, (vpY * 16/9) / vpX)`
-- of raw viewport X survives vertically (rawX = xTop -> upright TOP, rawX = xBottom -> upright BOTTOM).
local function get9x16SafeRect(viewportSize: Vector2?): { xBottom: number, xTop: number, visFrac: number, uprightWidthPx: number }
	local vp = viewportSize or (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(1280, 720)
	local vpX = if vp.X > 1 then vp.X else 1280
	local vpY = if vp.Y > 1 then vp.Y else 720
	local visFrac = math.min(1.0, (vpY * (16 / 9)) / vpX)
	return {
		xBottom = 0.5 - visFrac * 0.5,
		xTop = 0.5 + visFrac * 0.5,
		visFrac = visFrac,
		uprightWidthPx = vpY,
	}
end

-- Maps intuitive upright coordinates `uVert` (0 = bottom, 1 = top; e.g. 0.78 = upper quarter) and
-- `uHoriz` (0 = left, 1 = right; 0.50 = center) into exact ScreenGui Position & Rotation!
local function map9x16Anchor(uVert: number, uHoriz: number?, rolled90: boolean?, viewportSize: Vector2?): (UDim2, number)
	local h = if uHoriz == nil then 0.50 else math.clamp(uHoriz, 0, 1)
	local v = math.clamp(uVert, 0, 1)
	local isRolled = if rolled90 == nil then true else rolled90
	if not isRolled then
		return UDim2.fromScale(h, 1 - v), 0
	end
	local rect = get9x16SafeRect(viewportSize)
	-- Under transpose=2 (90° CCW): raw X increases -> upright TOP; raw Y increases -> upright RIGHT
	local rawX = rect.xBottom + v * rect.visFrac
	local rawY = h
	return UDim2.fromScale(rawX, rawY), 90
end

-- 6. Helper for overhead rule tags compensated for 90° camera roll (square container prevents rotated clipping)
local function attachRolledHeadTag(head: BasePart, text: string, textColor: Color3?): BillboardGui
	local bb = Instance.new("BillboardGui")
	bb.Name = "RuleTag90"
	bb.Adornee = head
	bb.MaxDistance = 300
	bb.AlwaysOnTop = false
	bb.ClipsDescendants = false
	bb.Size = UDim2.fromScale(4.4, 4.4)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 2.8, 0)

	local lbl = Instance.new("TextLabel")
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.Position = UDim2.fromScale(0.5, 0.5)
	lbl.Size = UDim2.fromScale(0.95, 0.48)
	lbl.BackgroundTransparency = 1
	lbl.Rotation = 90
	lbl.TextScaled = true
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextColor3 = textColor or Color3.new(1, 1, 1)
	lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
	lbl.TextStrokeTransparency = 0.05
	lbl.Text = text
	lbl.Parent = bb
	bb.Parent = head
	return bb
end

-- 7. Reusable 11-Archetype Cinema Framing Calculator
-- Computes grounded, rule-of-thirds camera `{ pos, lookAt, fov, dutchDeg }` relative to any subject CFrame/position.
-- Supports optional `lensMm` (taking precedence over preset default or `fov` via calibrated 90° `lensToFov90`).
-- Archetypes: eye_close, ots, low_hero, high_vulnerable, two_shot_side, tracking_lead, wide_establish,
--             combat_one_shot, impact_lens_rush, ground_skim, body_mount_preset
local function frameShot(preset: string, subjectPos: Vector3, subjectForward: Vector3?, opts: {
	secondaryPos: Vector3?,
	wallPos: Vector3?,
	dist: number?,
	side: number?, -- +1 right, -1 left
	eyeHeight: number?,
	dutchDeg: number?,
	lensMm: number?,
	fov: number?,
}?): { pos: Vector3, lookAt: Vector3, fov: number, dutchDeg: number }
	local o = opts or {}
	local fwd = if subjectForward and subjectForward.Magnitude > 1e-4 then Vector3.new(subjectForward.X, 0, subjectForward.Z).Unit else Vector3.new(0, 0, -1)
	local right = Vector3.new(-fwd.Z, 0, fwd.X)
	local side = o.side or 1
	local eyeY = o.eyeHeight or 4.15
	local headPos = Vector3.new(subjectPos.X, subjectPos.Y + eyeY, subjectPos.Z)
	local p = string.lower(preset or "eye_close")

	local function resolvePresetFov(defaultFov: number): number
		if o.lensMm then
			return lensToFov90(o.lensMm)
		elseif o.fov then
			return o.fov
		end
		return defaultFov
	end

	if p == "eye_close" then
		-- Intimate eye-level portrait (3/4 front, zero CCTV pitch)
		local d = o.dist or 4.2
		local camPos = headPos + fwd * d + right * (side * d * 0.26) + Vector3.new(0, -0.05, 0)
		return { pos = camPos, lookAt = headPos + Vector3.new(0, -0.15, 0), fov = resolvePresetFov(38), dutchDeg = o.dutchDeg or 0 }

	elseif p == "ots" then
		-- Over-The-Shoulder 2-shot: shoots past foreground speaker's shoulder toward secondaryPos
		local target = o.secondaryPos or (headPos + fwd * 8.0)
		local toTarget = Vector3.new(target.X - subjectPos.X, 0, target.Z - subjectPos.Z)
		local dir = if toTarget.Magnitude > 1e-3 then toTarget.Unit else fwd
		local rDir = Vector3.new(-dir.Z, 0, dir.X)
		local d = o.dist or 3.6
		local camPos = headPos - dir * d + rDir * (side * 1.45) + Vector3.new(0, 0.12, 0)
		local lookPos = Vector3.new(target.X, target.Y + eyeY - 0.15, target.Z)
		return { pos = camPos, lookAt = lookPos, fov = resolvePresetFov(44), dutchDeg = o.dutchDeg or 0 }

	elseif p == "low_hero" then
		-- Subtle heroic / imposing upward angle (+10..16° pitch)
		local d = o.dist or 6.0
		local camPos = Vector3.new(subjectPos.X, subjectPos.Y + 2.35, subjectPos.Z) + fwd * d + right * (side * d * 0.28)
		return { pos = camPos, lookAt = headPos + Vector3.new(0, -0.25, 0), fov = resolvePresetFov(48), dutchDeg = o.dutchDeg or 0 }

	elseif p == "high_vulnerable" then
		-- Intentional downward vulnerability / dread angle (-22..-26° pitch, never harsh top-down CCTV)
		local d = o.dist or 9.2
		local camPos = headPos + fwd * d + right * (side * d * 0.22) + Vector3.new(0, 3.8, 0)
		return { pos = camPos, lookAt = Vector3.new(subjectPos.X, subjectPos.Y + 2.9, subjectPos.Z), fov = resolvePresetFov(56), dutchDeg = o.dutchDeg or 0 }

	elseif p == "two_shot_side" then
		-- Eye-level 2-actor dialogue framing (preserves 180° line of action on `side`)
		local target = o.secondaryPos or (subjectPos + right * 4.2)
		local mid = (subjectPos + target) * 0.5
		local axis = Vector3.new(target.X - subjectPos.X, 0, target.Z - subjectPos.Z)
		local perp = if axis.Magnitude > 1e-3 then Vector3.new(-axis.Z, 0, axis.X).Unit else fwd
		local d = o.dist or 7.6
		local camPos = Vector3.new(mid.X, mid.Y + eyeY - 0.1, mid.Z) + perp * (side * d)
		return { pos = camPos, lookAt = Vector3.new(mid.X, mid.Y + 3.65, mid.Z), fov = resolvePresetFov(54), dutchDeg = o.dutchDeg or 0 }

	elseif p == "tracking_lead" then
		-- Leading follow-cam ahead & 3/4 to the side of a moving character
		local d = o.dist or 6.8
		local camPos = headPos + fwd * d + right * (side * d * 0.42) + Vector3.new(0, -0.25, 0)
		return { pos = camPos, lookAt = headPos + fwd * 0.6 + Vector3.new(0, -0.35, 0), fov = resolvePresetFov(56), dutchDeg = o.dutchDeg or 0 }

	elseif p == "combat_one_shot" then
		-- Breathing wide-medium 1-take action shot (11.5–13.5 studs back, both fighters + full weapon arcs readable; pair with lateralDriftStuds)
		local target = o.secondaryPos or (subjectPos + fwd * 4.5)
		local mid = (subjectPos + target) * 0.5
		local axis = Vector3.new(target.X - subjectPos.X, 0, target.Z - subjectPos.Z)
		local perp = if axis.Magnitude > 1e-3 then Vector3.new(-axis.Z, 0, axis.X).Unit else fwd
		local d = o.dist or 12.2
		local camPos = Vector3.new(mid.X, mid.Y + eyeY + 0.45, mid.Z) + perp * (side * d)
		return { pos = camPos, lookAt = Vector3.new(mid.X, mid.Y + 3.4, mid.Z), fov = resolvePresetFov(52), dutchDeg = o.dutchDeg or 0 }

	elseif p == "impact_lens_rush" then
		-- Wall-mounted receiver impact camera: anchored just off wallPos/secondaryPos looking back along the launch vector so the struck actor flies straight toward the lens!
		local wall = o.wallPos or o.secondaryPos or (subjectPos - fwd * 9.0)
		local toAttacker = Vector3.new(subjectPos.X - wall.X, 0, subjectPos.Z - wall.Z)
		local dir = if toAttacker.Magnitude > 1e-3 then toAttacker.Unit else fwd
		local rDir = Vector3.new(-dir.Z, 0, dir.X)
		local standOff = o.dist or 0.95
		local camPos = Vector3.new(wall.X, wall.Y + 3.35, wall.Z) + dir * standOff + rDir * (side * 1.15)
		local lookPos = Vector3.new(subjectPos.X, subjectPos.Y + 3.45, subjectPos.Z)
		return { pos = camPos, lookAt = lookPos, fov = resolvePresetFov(58), dutchDeg = o.dutchDeg or (side * 3.5) }

	elseif p == "ground_skim" then
		-- Low ground-skimming speed/scale angle (1.15 studs above floor looking slightly upward +10..15°)
		local d = o.dist or 7.4
		local camPos = Vector3.new(subjectPos.X, subjectPos.Y + 1.15, subjectPos.Z) + fwd * d + right * (side * d * 0.30)
		return { pos = camPos, lookAt = Vector3.new(subjectPos.X, subjectPos.Y + 3.35, subjectPos.Z), fov = resolvePresetFov(54), dutchDeg = o.dutchDeg or 0 }

	elseif p == "body_mount_preset" then
		-- Tight SnorriCam / chest-rigged framing locked directly in front of the actor's face
		local d = o.dist or 3.1
		local camPos = headPos + fwd * d + right * (side * 0.35) + Vector3.new(0, -0.20, 0)
		return { pos = camPos, lookAt = headPos + Vector3.new(0, -0.10, 0), fov = resolvePresetFov(46), dutchDeg = o.dutchDeg or (side * 2.5) }

	else -- "wide_establish"
		-- Clean wide establishing geography shot (>= 13 studs back so pitch stays shallow!)
		local d = math.max(13.0, o.dist or 15.0)
		local camPos = Vector3.new(subjectPos.X, subjectPos.Y + 7.2, subjectPos.Z) + fwd * d + right * (side * d * 0.20)
		return { pos = camPos, lookAt = Vector3.new(subjectPos.X, subjectPos.Y + 3.8, subjectPos.Z), fov = resolvePresetFov(62), dutchDeg = o.dutchDeg or 0 }
	end
end

-- 8. Dual-Clock Warping (`filmT` -> `actionT`, `currentScale`)
local function evalWarpedActionTime(hitstops: { HitstopWindow }?, filmT: number): (number, number)
	if not hitstops or #hitstops == 0 then
		return filmT, 1.0
	end

	-- Verify chronological order without allocating unless unsorted
	local isSorted = true
	for i = 2, #hitstops do
		if hitstops[i].t < hitstops[i - 1].t then
			isSorted = false
			break
		end
	end

	local ordered = hitstops
	if not isSorted then
		ordered = table.clone(hitstops)
		table.sort(ordered, function(a: HitstopWindow, b: HitstopWindow): boolean
			return a.t < b.t
		end)
	end

	local actionT = filmT
	local currentScale = 1.0
	local coveredEnd = -math.huge

	for _, hs in ipairs(ordered) do
		local rawDur = hs.dur
		if rawDur and rawDur > 0 then
			local tStart = math.max(hs.t, coveredEnd)
			local tEnd = hs.t + rawDur
			if tEnd > tStart then
				local slowScale = math.max(0, hs.slowScale or 0.02)
				if filmT > tStart then
					local overlap = math.min(filmT, tEnd) - tStart
					actionT += overlap * (slowScale - 1.0)
					if filmT < tEnd then
						currentScale = slowScale
					end
				end
				coveredEnd = tEnd
			end
		end
	end

	return actionT, currentScale
end

-- 9. Easing, Centripetal Arc-Length Catmull-Rom Splines & Live Actor Tracking Helpers
local function centripetalCatmullRom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u: number, alpha: number?): Vector3
	local a = alpha or 0.5
	local function knotDelta(aPt: Vector3, bPt: Vector3): number
		local d = (bPt - aPt).Magnitude
		return math.max(1e-3, math.pow(d, a))
	end

	local t0 = 0.0
	local t1 = t0 + knotDelta(p0, p1)
	local t2 = t1 + knotDelta(p1, p2)
	local t3 = t2 + knotDelta(p2, p3)
	local t = t1 + math.clamp(u, 0, 1) * (t2 - t1)

	local a1 = ((t1 - t) / (t1 - t0)) * p0 + ((t - t0) / (t1 - t0)) * p1
	local a2 = ((t2 - t) / (t2 - t1)) * p1 + ((t - t1) / (t2 - t1)) * p2
	local a3 = ((t3 - t) / (t3 - t2)) * p2 + ((t - t2) / (t3 - t2)) * p3

	local b1 = ((t2 - t) / (t2 - t0)) * a1 + ((t - t0) / (t2 - t0)) * a2
	local b2 = ((t3 - t) / (t3 - t1)) * a2 + ((t - t1) / (t3 - t1)) * a3

	return ((t2 - t) / (t2 - t1)) * b1 + ((t - t1) / (t2 - t1)) * b2
end

-- Evaluates an arc-length-reparameterized Centripetal Catmull-Rom spline over `points` at normalized `u in [0, 1]`
-- so unevenly spaced camera keyframes glide at constant physical velocity.
local function evalArcLengthSpline(
	points: { Vector3 },
	u: number,
	opts: { samplesPerSeg: number?, startIdx: number?, endIdx: number?, alpha: number? }?
): Vector3
	local count = #points
	if count == 0 then
		return Vector3.zero
	elseif count == 1 then
		return points[1]
	end

	local o = opts or {}
	local samplesPerSeg = math.max(4, o.samplesPerSeg or 24)
	local startIdx = math.clamp(o.startIdx or 1, 1, count - 1)
	local endIdx = math.clamp(o.endIdx or count, startIdx + 1, count)
	local alpha = o.alpha or 0.5
	local clampedU = math.clamp(u, 0, 1)
	if clampedU <= 0 then
		return points[startIdx]
	elseif clampedU >= 1 then
		return points[endIdx]
	end

	local segCount = endIdx - startIdx
	local totalSamples = segCount * samplesPerSeg
	local cumDist = table.create(totalSamples + 1, 0)
	local segOfSample = table.create(totalSamples + 1, startIdx)
	local uOfSample = table.create(totalSamples + 1, 0)

	local runningLen = 0.0
	local prevPt = points[startIdx]
	cumDist[1] = 0
	segOfSample[1] = startIdx
	uOfSample[1] = 0

	local sampleWriteIdx = 1
	for seg = startIdx, endIdx - 1 do
		local p1 = points[seg]
		local p2 = points[seg + 1]
		local p0 = if seg > 1 then points[seg - 1] else (p1 + (p1 - p2))
		local p3 = if seg + 2 <= count then points[seg + 2] else (p2 + (p2 - p1))
		for s = 1, samplesPerSeg do
			sampleWriteIdx += 1
			local localU = s / samplesPerSeg
			local pt = centripetalCatmullRom(p0, p1, p2, p3, localU, alpha)
			runningLen += (pt - prevPt).Magnitude
			cumDist[sampleWriteIdx] = runningLen
			segOfSample[sampleWriteIdx] = seg
			uOfSample[sampleWriteIdx] = localU
			prevPt = pt
		end
	end

	if runningLen <= 1e-5 then
		return points[startIdx]:Lerp(points[endIdx], clampedU)
	end

	local targetDist = clampedU * runningLen
	local lo = 1
	local hi = totalSamples + 1
	while lo < hi - 1 do
		local mid = (lo + hi) // 2
		if cumDist[mid] <= targetDist then
			lo = mid
		else
			hi = mid
		end
	end

	local dLo = cumDist[lo]
	local dHi = cumDist[hi]
	local frac = if dHi - dLo > 1e-6 then (targetDist - dLo) / (dHi - dLo) else 0

	local seg = segOfSample[hi]
	local u0 = if segOfSample[lo] == seg then uOfSample[lo] else 0
	local u1 = uOfSample[hi]
	local finalU = u0 + (u1 - u0) * frac

	local p1 = points[seg]
	local p2 = points[seg + 1]
	local p0 = if seg > 1 then points[seg - 1] else (p1 + (p1 - p2))
	local p3 = if seg + 2 <= count then points[seg + 2] else (p2 + (p2 - p1))
	return centripetalCatmullRom(p0, p1, p2, p3, finalU, alpha)
end

local function dirToYawPitch(dir: Vector3): (number, number)
	local unit = if dir.Magnitude > 1e-4 then dir.Unit else Vector3.new(0, 0, -1)
	local yaw = math.atan2(-unit.X, -unit.Z)
	local pitch = math.asin(math.clamp(unit.Y, -0.999, 0.999))
	return yaw, pitch
end

local function lerpAngleShortest(a: number, b: number, u: number): number
	local diff = (b - a + math.pi) % (2 * math.pi) - math.pi
	return a + diff * u
end

local function safeLookAtCF(pos: Vector3, lookPos: Vector3, fallbackYaw: number, fallbackPitch: number): CFrame
	local delta = lookPos - pos
	if delta.Magnitude <= 1e-4 then
		return CFrame.new(pos) * CFrame.Angles(0, fallbackYaw, 0) * CFrame.Angles(fallbackPitch, 0, 0)
	end
	local dir = delta.Unit
	if math.abs(dir.Y) > 0.998 then
		local horiz = Vector3.new(-math.sin(fallbackYaw), 0, -math.cos(fallbackYaw))
		local upVec = if horiz.Magnitude > 1e-4 then horiz.Unit else Vector3.new(0, 0, -1)
		return CFrame.lookAt(pos, lookPos, upVec)
	end
	return CFrame.lookAt(pos, lookPos)
end

local function smoothstep(u: number): number
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

local function easeOutCubic(u: number): number
	local c = 1 - math.clamp(u, 0, 1)
	return 1 - c * c * c
end

local function easeOutExpo(u: number): number
	local c = math.clamp(u, 0, 1)
	return if c >= 1 then 1 else 1 - math.pow(2, -10 * c)
end

local function easeOutBack(u: number): number
	local c = math.clamp(u, 0, 1) - 1
	local s = 1.55
	return 1 + (s + 1) * c * c * c + s * c * c
end

local function easeInOutQuint(u: number): number
	u = math.clamp(u, 0, 1)
	if u < 0.5 then
		return 16 * u * u * u * u * u
	end
	local v = -2 * u + 2
	return 1 - (v * v * v * v * v) * 0.5
end

local function orbitLerp(p1: Vector3, p2: Vector3, c1: Vector3, c2: Vector3, u: number): Vector3
	local center = c1:Lerp(c2, u)
	local o1, o2 = p1 - center, p2 - center
	local r1, r2 = Vector2.new(o1.X, o1.Z).Magnitude, Vector2.new(o2.X, o2.Z).Magnitude
	local a1 = math.atan2(o1.Z, o1.X)
	local a2 = math.atan2(o2.Z, o2.X)
	local da = (a2 - a1 + math.pi) % (2 * math.pi) - math.pi
	local a = a1 + da * u
	local r = r1 + (r2 - r1) * u
	local y = o1.Y + (o2.Y - o1.Y) * u
	return center + Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
end

local actorCache: { [string]: Model? } = {}
local function findActorModel(actorName: string?): Model?
	if not actorName or actorName == "" then return nil end
	local cached = actorCache[actorName]
	if cached and cached.Parent then
		return cached
	end
	local castFolder = workspace:FindFirstChild("Cast")
	local found = (castFolder and castFolder:FindFirstChild(actorName, true)) or workspace:FindFirstChild(actorName, true)
	if found and found:IsA("Model") then
		actorCache[actorName] = found
		return found
	end
	return nil
end

local function findActorRootCF(actorName: string?): CFrame?
	local found = findActorModel(actorName)
	if not found then return nil end
	local hrp = found:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then return hrp.CFrame end
	return found:GetPivot()
end

local function findNamedPartCF(partSpec: string?): CFrame?
	if not partSpec or partSpec == "" then return nil end
	local dot = string.find(partSpec, ".", 1, true)
	if dot then
		local actorName = string.sub(partSpec, 1, dot - 1)
		local partName = string.sub(partSpec, dot + 1)
		local model = findActorModel(actorName)
		if model then
			local part = model:FindFirstChild(partName, true)
			if part and part:IsA("BasePart") then
				return part.CFrame
			end
		end
	end
	local found = workspace:FindFirstChild(partSpec, true)
	if found and found:IsA("BasePart") then
		return found.CFrame
	end
	return nil
end

local function resolveKeyPosAndLook(k: CameraKeyframe): (Vector3, Vector3)
	local pos = k.pos
	local look = k.lookAt
	if k.attachToPart then
		local partCF = findNamedPartCF(k.attachToPart)
		if partCF then
			local offCF = k.attachOffset or CFrame.new(0, 0.35, -3.2)
			local camCF = partCF * offCF
			pos = camCF.Position
			if k.attachLookOffset then
				look = partCF:PointToWorldSpace(k.attachLookOffset)
			elseif not k.lookAtActor then
				look = partCF.Position
			end
		end
	elseif k.followActor then
		local cf = findActorRootCF(k.followActor)
		if cf then
			local off = k.followOffset or Vector3.new(0, 1.5, -5.0)
			pos = if k.followWorldSpace then (cf.Position + off) else cf:PointToWorldSpace(off)
		end
	end
	if k.lookAtActor then
		local cf = findActorRootCF(k.lookAtActor)
		if cf then
			local off = k.lookOffset or Vector3.new(0, 1.45, 0)
			look = cf:PointToWorldSpace(off)
		end
	end
	return pos, look
end

local function evalFovWarp(k: CameraKeyframe, evalT: number): number
	local peak = k.fovWarpPeakDeg
	if not peak or math.abs(peak) <= 1e-3 then
		return 0
	end
	local tPeak = k.fovWarpT or k.t
	local dur = math.max(0.06, k.fovWarpDur or 0.32)
	local dt = evalT - tPeak
	if dt < -dur * 0.25 or dt > dur then
		return 0
	end
	if dt < 0 then
		-- Fast ramp-up into peak (25% of dur)
		local ramp = 1 + dt / (dur * 0.25)
		return peak * (ramp * ramp)
	else
		-- Smooth ease-out settle back to base lens FOV
		local rem = 1 - (dt / dur)
		return peak * (rem * rem * (3 - 2 * rem))
	end
end

local function resolveKeyFov(k: CameraKeyframe): number
	if k.lensMm then
		return lensToFov90(k.lensMm)
	end
	return k.fov or 62
end

-- 10. Portrait-Corrected `TargetGroup` Auto-Framing (AR = 9/16 when rolled 90°) + Wall-Occlusion Raycast Guard
local function evalTargetGroupFrame(
	actorNames: { string },
	vantageOffset: Vector3,
	fovDeg: number,
	roll90: boolean,
	opts: {
		weights: { number }?,
		radius: number?,
		fillRatio: number?,
		minDist: number?,
		maxDist: number?,
		headroomBias: number?,
	}?
): (Vector3?, Vector3?)
	local o = opts or {}
	local positions: { Vector3 } = {}
	local modelsToIgnore: { Instance } = { camFillPart }
	local totalW = 0.0
	local weightedSum = Vector3.zero

	for i, name in ipairs(actorNames) do
		local model = findActorModel(name)
		if model then
			table.insert(modelsToIgnore, model)
			local cf = findActorRootCF(name)
			if cf then
				local targetPt = cf.Position + Vector3.new(0, 0.85, 0)
				local w = if o.weights and o.weights[i] then math.max(0.05, o.weights[i]) else 1.0
				table.insert(positions, targetPt)
				weightedSum += targetPt * w
				totalW += w
			end
		end
	end

	if totalW <= 1e-4 or #positions == 0 then
		return nil, nil
	end

	local centroid = weightedSum / totalW
	local backDir = if vantageOffset.Magnitude > 1e-4 then vantageOffset.Unit else Vector3.new(0, 0.15, 1).Unit
	local fwd = -backDir
	local rightUpright = fwd:Cross(Vector3.yAxis)
	if rightUpright.Magnitude <= 1e-4 then
		rightUpright = Vector3.xAxis
	else
		rightUpright = rightUpright.Unit
	end
	local upUpright = rightUpright:Cross(fwd).Unit

	local radius = o.radius or 2.8
	local minU, maxU = math.huge, -math.huge
	local minV, maxV = math.huge, -math.huge
	for _, pt in ipairs(positions) do
		local d = pt - centroid
		local projU = d:Dot(rightUpright)
		local projV = d:Dot(upUpright)
		minU = math.min(minU, projU - radius)
		maxU = math.max(maxU, projU + radius)
		minV = math.min(minV, projV - radius)
		maxV = math.max(maxV, projV + radius)
	end

	local bw = math.max(0.5, maxU - minU)
	local bh = math.max(0.5, maxV - minV)

	local fovRad = math.rad(math.clamp(fovDeg, 8, 105))
	local fovHorizPortrait: number
	local fovVertPortrait: number
	if roll90 then
		-- Under 90° roll, Roblox Camera.FieldOfView IS portrait horizontal FOV (AR = 9/16)
		fovHorizPortrait = fovRad
		fovVertPortrait = 2 * math.atan(math.tan(fovRad * 0.5) * (16 / 9))
	else
		fovVertPortrait = fovRad
		fovHorizPortrait = 2 * math.atan(math.tan(fovRad * 0.5) * (16 / 9))
	end

	local fillRatio = math.clamp(o.fillRatio or 0.68, 0.30, 0.92)
	local dWidth = bw / (2 * fillRatio * math.max(0.05, math.tan(fovHorizPortrait * 0.5)))
	local dHeight = bh / (2 * fillRatio * math.max(0.05, math.tan(fovVertPortrait * 0.5)))
	local minDist = o.minDist or 6.0
	local maxDist = math.max(minDist, o.maxDist or 28.0)
	local dReq = math.clamp(math.max(dWidth, dHeight), minDist, maxDist)

	local headroomBias = o.headroomBias or 0.35
	local desiredPos = centroid + backDir * dReq + upUpright * headroomBias
	local lookPos = centroid + upUpright * (headroomBias * 0.35)

	-- Wall-occlusion raycast guard so camera never clips behind crypt walls/pillars
	local castFolder = workspace:FindFirstChild("Cast")
	if castFolder then
		table.insert(modelsToIgnore, castFolder)
	end
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.RespectCanCollide = true
	rayParams.IgnoreWater = true
	rayParams.FilterDescendantsInstances = modelsToIgnore

	local rayVec = desiredPos - lookPos
	if rayVec.Magnitude > 0.5 then
		local hit = workspace:Raycast(lookPos, rayVec, rayParams)
		if hit then
			desiredPos = hit.Position + hit.Normal * 0.65
		end
	end

	return desiredPos, lookPos
end

-- 11. Stateless `Trauma²` + 6D `math.noise` Perlin Shake + Directional Kickback + FOV Punch (Pre-Roll!)
local function evalTrauma6D(
	baseCF: CFrame,
	evalT: number,
	impulses: { CameraImpulse }?,
	seed: number?
): (CFrame, number)
	if not impulses or #impulses == 0 then
		return baseCF, 0
	end

	local trauma = 0.0
	local freqWeighted = 0.0
	local kickWorld = Vector3.zero
	local fovDelta = 0.0

	for _, imp in ipairs(impulses) do
		local dt = evalT - imp.t
		if dt >= 0 and dt < 3.0 then
			local rem = math.max(0, imp.trauma - (imp.decay or 1.8) * dt)
			trauma += rem
			freqWeighted += rem * (imp.freq or 18.0)
			if imp.dirWorld and imp.kickStuds and imp.dirWorld.Magnitude > 1e-4 then
				local kickEnv = math.exp(-9.5 * dt) * math.sin(math.min(dt / 0.065, 1) * math.pi * 0.5)
				kickWorld += imp.dirWorld.Unit * (imp.kickStuds * kickEnv)
			end
			if imp.fovPunchDeg then
				fovDelta += imp.fovPunchDeg * math.exp(-11.0 * dt)
			end
		end
	end

	trauma = math.clamp(trauma, 0, 1)
	if trauma <= 1e-4 and kickWorld.Magnitude <= 1e-4 and math.abs(fovDelta) <= 1e-3 then
		return baseCF, 0
	end

	local shake = trauma * trauma
	local freq = if trauma > 1e-4 then (freqWeighted / math.max(trauma, 1e-4)) else 18.0
	local sT = evalT * freq
	local s = seed or 13.7

	local nx = math.noise(sT, s + 1.1, 0) * 0.55 * shake
	local ny = math.noise(sT, s + 2.3, 0) * 0.55 * shake
	local nz = math.noise(sT, s + 3.7, 0) * 0.25 * shake
	local pitchRad = math.rad(math.noise(sT, s + 5.1, 0) * 4.8 * shake)
	local yawRad = math.rad(math.noise(sT, s + 7.3, 0) * 4.2 * shake)
	local rollRad = math.rad(math.noise(sT, s + 9.7, 0) * 6.5 * shake)

	local shaken = (baseCF + kickWorld) * CFrame.new(nx, ny, nz) * CFrame.Angles(pitchRad, yawRad, rollRad)
	return shaken, fovDelta
end

-- 12. 4 Compact Mocap Handheld Profiles (Multi-Harmonic + Perlin 6-DOF, applied pre-roll!)
local function evalMocapHandheld(
	profileName: string?,
	evalT: number,
	scale: number?,
	seed: number?
): (Vector3, Vector3)
	if not profileName or profileName == "" then
		return Vector3.zero, Vector3.zero
	end
	local prof = HANDHELD_PROFILES[string.lower(profileName)]
	if not prof then
		return Vector3.zero, Vector3.zero
	end
	local s = if scale == nil then 1.0 else scale
	if math.abs(s) <= 1e-4 then
		return Vector3.zero, Vector3.zero
	end

	local sd = seed or 5.3
	local hX, hY, hZ = 0.0, 0.0, 0.0
	local hPitch, hYaw, hRoll = 0.0, 0.0, 0.0
	for i, h in ipairs(prof.harmonics) do
		local w = evalT * h.freq + h.phase
		hX += math.sin(w * 1.03 + i * 0.7) * h.amp
		hY += math.cos(w * 0.91 + i * 1.3) * h.amp
		hZ += math.sin(w * 0.79 + i * 2.1) * h.amp
		hPitch += math.sin(w * 0.97 + i * 1.1 + 0.4) * h.amp
		hYaw += math.cos(w * 0.83 + i * 1.7 + 0.8) * h.amp
		hRoll += math.sin(w * 1.11 + i * 2.3 + 1.2) * h.amp
	end

	local nT = evalT * prof.baseFreq
	local pm = prof.perlinMix
	local hm = 1.0 - pm
	local px = hm * hX + pm * math.noise(nT, sd + 0.3, 0)
	local py = hm * hY + pm * math.noise(nT, sd + 1.7, 0)
	local pz = hm * hZ + pm * math.noise(nT, sd + 3.1, 0)
	local rx = hm * hPitch + pm * math.noise(nT, sd + 4.9, 0)
	local ry = hm * hYaw + pm * math.noise(nT, sd + 6.7, 0)
	local rz = hm * hRoll + pm * math.noise(nT, sd + 8.3, 0)

	local posOff = Vector3.new(px * prof.posAmp.X, py * prof.posAmp.Y, pz * prof.posAmp.Z) * s
	local rotRad = Vector3.new(
		math.rad(rx * prof.rotDegAmp.X * s),
		math.rad(ry * prof.rotDegAmp.Y * s),
		math.rad(rz * prof.rotDegAmp.Z * s)
	)
	return posOff, rotRad
end

-- 13. 3-Frame Sakuga Impact Frame Sequencer (`ImpactCC` + `Highlight`, skipping `SharpFaceCard` parts)
local impactHighlightPool: { Highlight } = {}

local function getOrCreateImpactCC(): ColorCorrectionEffect
	local existing = Lighting:FindFirstChild("ImpactCC")
	if existing and existing:IsA("ColorCorrectionEffect") then
		return existing
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "ImpactCC"
	cc.Enabled = false
	cc.Parent = Lighting
	return cc
end

local function clearImpactHighlights()
	for _, hl in ipairs(impactHighlightPool) do
		hl.Enabled = false
		hl.Adornee = nil
	end
end

local function applyImpactHighlight(
	models: { Model }?,
	actorNames: { string }?,
	fillColor: Color3,
	outlineColor: Color3
)
	local targets: { Instance } = {}
	local function addModelTargets(model: Model)
		local hasFaceCard = model:FindFirstChild("SharpFaceCard", true) ~= nil
		if not hasFaceCard then
			table.insert(targets, model)
			return
		end
		for _, desc in ipairs(model:GetDescendants()) do
			if desc:IsA("BasePart")
				and desc.Name ~= "SharpFaceCard"
				and not desc:FindFirstAncestor("SharpFaceCard")
				and desc.Transparency < 0.99
			then
				table.insert(targets, desc)
			end
		end
	end

	if models then
		for _, m in ipairs(models) do
			if m and m.Parent then
				addModelTargets(m)
			end
		end
	end
	if actorNames then
		for _, name in ipairs(actorNames) do
			local m = findActorModel(name)
			if m then
				addModelTargets(m)
			end
		end
	end

	local used = 0
	for _, adornee in ipairs(targets) do
		used += 1
		local hl: Highlight? = impactHighlightPool[used]
		if not hl then
			local created = Instance.new("Highlight")
			created.Name = "ImpactSakugaHL_" .. tostring(used)
			created.Parent = Lighting
			impactHighlightPool[used] = created
			hl = created
		end
		if hl then
			hl.Adornee = adornee
			hl.FillColor = fillColor
			hl.FillTransparency = 0
			hl.OutlineColor = outlineColor
			hl.OutlineTransparency = 0
			hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			hl.Enabled = true
		end
	end

	for i = used + 1, #impactHighlightPool do
		local unusedHl = impactHighlightPool[i]
		if unusedHl then
			unusedHl.Enabled = false
			unusedHl.Adornee = nil
		end
	end
end

local function evalImpactFrames(impactFrames: { ImpactFrameEvent }?, evalT: number): boolean
	local impactCC = getOrCreateImpactCC()
	if not impactFrames or #impactFrames == 0 then
		impactCC.Enabled = false
		clearImpactHighlights()
		return false
	end

	for _, ev in ipairs(impactFrames) do
		local dur = ev.dur or 0.11 -- >= 50ms per phase so 30fps capture never drops either phase!
		if dur > 0 then
			local dt = evalT - ev.t
			if dt >= 0 and dt < dur then
				local frac = dt / dur
				impactCC.TintColor = Color3.new(1, 1, 1)
				impactCC.Enabled = true
				if frac < 0.5 then
					-- Phase 1: True framebuffer negative inversion (Contrast = -2.0)
					impactCC.Contrast = -2.0
					impactCC.Saturation = -1.0
					impactCC.Brightness = 0.08
					applyImpactHighlight(ev.highlightModels, ev.highlightActors, Color3.new(1, 1, 1), Color3.new(0, 0, 0))
				else
					-- Phase 2: Stark crushed B&W manga ink silhouette
					impactCC.Contrast = 50
					impactCC.Saturation = -1.0
					impactCC.Brightness = 0.30
					applyImpactHighlight(ev.highlightModels, ev.highlightActors, Color3.new(0, 0, 0), Color3.new(1, 1, 1))
				end
				return true
			end
		end
	end

	impactCC.Enabled = false
	clearImpactHighlights()
	return false
end

-- 14. Composable Pre-Roll Camera Evaluator (100% Backwards-Compatible with v1.5.0)
local function mergeImpulses(planImpulses: { CameraImpulse }?, keyImpulses: { CameraImpulse }?): { CameraImpulse }?
	if not planImpulses and not keyImpulses then
		return nil
	elseif not planImpulses then
		return keyImpulses
	elseif not keyImpulses then
		return planImpulses
	end
	local combined = table.clone(planImpulses)
	for _, imp in ipairs(keyImpulses) do
		table.insert(combined, imp)
	end
	return combined
end

local function findActiveKeyframeIdx(keys: { CameraKeyframe }, t: number): number
	local n = #keys
	if n <= 1 or t <= keys[1].t then
		return 1
	end
	if t >= keys[n].t then
		return n
	end
	for i = 1, n - 1 do
		if t >= keys[i].t and t < keys[i + 1].t then
			return i
		end
	end
	return n
end

local function evalCamera90(
	keys: { CameraKeyframe },
	t: number,
	roll90: boolean,
	opts: EvalCameraOpts?
): (CFrame, number, Vector3, number, number?, number)
	local o = opts or {}
	local filmT = o.filmT or t
	local seed = o.seed or 13.7
	local n = #keys
	if n == 0 then
		local l0 = Vector3.new(0, 4, 0)
		local baseCF = CFrame.lookAt(Vector3.new(0, 10, 14), l0)
		local shakenCF, fovPunch = evalTrauma6D(baseCF, filmT, o.impulses, seed)
		local finalFov = math.clamp(62 + fovPunch, 6, 110)
		return shakenCF * CFrame.Angles(0, 0, roll90 and math.rad(90) or 0), finalFov, l0, 0, nil, 0
	end

	local function evalSingleKey(k: CameraKeyframe): (CFrame, number, Vector3, number, number?, number)
		local p, l = resolveKeyPosAndLook(k)
		local baseFov = resolveKeyFov(k)
		if k.targetActors and #k.targetActors > 0 then
			local tgPos, tgLook = evalTargetGroupFrame(k.targetActors, p - l, baseFov, roll90, {
				weights = k.targetWeights,
				radius = k.targetRadius,
				fillRatio = k.targetFillRatio,
				minDist = k.targetMinDist,
				maxDist = k.targetMaxDist,
				headroomBias = k.targetHeadroom,
			})
			if tgPos and tgLook then
				p, l = tgPos, tgLook
			end
		end

		local yaw, pitch = dirToYawPitch(l - p)
		local uprightCF = safeLookAtCF(p, l, yaw, pitch)
		local hhPos, hhRot = evalMocapHandheld(k.handheldProfile, filmT, k.handheldScale, seed)
		if hhPos.Magnitude > 1e-5 or hhRot.Magnitude > 1e-5 then
			uprightCF = uprightCF * CFrame.new(hhPos) * CFrame.fromOrientation(hhRot.X, hhRot.Y, hhRot.Z)
		end

		local impulses = mergeImpulses(o.impulses, k.impulses)
		local shakenCF, fovPunch = evalTrauma6D(uprightCF, filmT, impulses, seed)
		local roll = (roll90 and 90 or 0) + (k.dutchDeg or 0)
		local fovWarp = evalFovWarp(k, filmT)
		local finalFov = math.clamp(baseFov + fovPunch + fovWarp, 6, 110)
		return shakenCF * CFrame.Angles(0, 0, math.rad(roll)), finalFov, l, k.dofBlur or 0, k.dofFocusDist, k.dofNear or 0
	end

	if n == 1 or t <= keys[1].t then
		return evalSingleKey(keys[1])
	end
	if t >= keys[n].t then
		return evalSingleKey(keys[n])
	end

	local idx = findActiveKeyframeIdx(keys, t)
	local k1, k2 = keys[idx], keys[idx + 1]
	if k2.cut then
		return evalSingleKey(k1)
	end

	local p1, l1 = resolveKeyPosAndLook(k1)
	local p2, l2 = resolveKeyPosAndLook(k2)
	local rawU = math.clamp((t - k1.t) / math.max(k2.t - k1.t, 1e-4), 0, 1)
	local mode = string.lower(k1.moveMode or "catmull_glide")
	local u: number
	if mode == "whip_pan" then
		u = easeInOutQuint(rawU)
	elseif mode == "crash_zoom" then
		u = easeOutExpo(rawU)
	elseif mode == "snap_in" then
		u = easeOutBack(rawU)
	elseif mode == "ease_out_cubic" then
		u = easeOutCubic(rawU)
	elseif mode == "static" then
		u = 0
	else
		u = smoothstep(rawU)
	end

	local fov1 = resolveKeyFov(k1)
	local fov2 = resolveKeyFov(k2)
	local baseFov = fov1 + (fov2 - fov1) * u

	local pos: Vector3
	local lookPos = l1:Lerp(l2, u)
	if mode == "orbit" then
		pos = orbitLerp(p1, p2, l1, l2, u)
	elseif mode == "pedestal" then
		-- Pure vertical lift/descent keeping horizontal lens direction level (Tilt vs Pedestal distinction)
		local dy = (p2.Y - p1.Y) * u
		pos = Vector3.new(p1.X, p1.Y + dy, p1.Z)
		lookPos = Vector3.new(l1.X, l1.Y + dy, l1.Z)
	elseif mode == "lateral_truck" then
		-- Parallel sideways parallax truck keeping constant camera height & clean horizon
		pos = p1:Lerp(p2, u)
		lookPos = l1:Lerp(l2, u)
	elseif mode == "dolly_zoom" then
		-- Vertigo effect: counter-shifts distance proportionally to 1/tan(fov/2) so subject stays framed while background warps!
		local d1 = math.max(1.0, (p1 - l1).Magnitude)
		local tan1 = math.tan(math.rad(math.clamp(fov1, 10, 95) * 0.5))
		local tanCur = math.tan(math.rad(math.clamp(baseFov, 10, 95) * 0.5))
		local dCur = d1 * (tan1 / math.max(0.05, tanCur))
		local dir = (p1 - l1):Lerp(p2 - l2, u)
		dir = if dir.Magnitude > 1e-4 then dir.Unit else Vector3.new(0, 0, 1)
		pos = lookPos + dir * dCur
	elseif mode == "catmull_glide" then
		local p0: Vector3
		if idx > 1 and not k1.cut then
			local prevPos = resolveKeyPosAndLook(keys[idx - 1])
			p0 = prevPos
		else
			p0 = p1 + (p1 - p2)
		end
		local p3: Vector3
		if idx + 2 <= n and not keys[idx + 2].cut then
			local nextPos = resolveKeyPosAndLook(keys[idx + 2])
			p3 = nextPos
		else
			p3 = p2 + (p2 - p1)
		end
		pos = evalArcLengthSpline({ p0, p1, p2, p3 }, u, { startIdx = 2, endIdx = 3, samplesPerSeg = 24 })
	else
		pos = p1:Lerp(p2, u)
	end

	-- Optional effortless gentle sideways lateral drift along camera upright Right (+ right, - left)
	local driftStuds = k1.lateralDriftStuds
	if driftStuds and math.abs(driftStuds) > 1e-4 then
		local fwdHoriz = Vector3.new(lookPos.X - pos.X, 0, lookPos.Z - pos.Z)
		if fwdHoriz.Magnitude > 1e-4 then
			local rightHoriz = Vector3.new(-fwdHoriz.Z, 0, fwdHoriz.X).Unit
			local driftVec = rightHoriz * (driftStuds * (u - 0.5))
			pos += driftVec
			if mode == "lateral_truck" then
				lookPos += driftVec * 0.65
			end
		end
	end

	-- Portrait-corrected TargetGroup framing (overrides/adapts framing cleanly while preserving vantage & wall occlusion)
	local hasTG1 = k1.targetActors ~= nil and #k1.targetActors > 0
	local hasTG2 = k2.targetActors ~= nil and #k2.targetActors > 0
	if hasTG1 and hasTG2 and k1.targetActors and k2.targetActors then
		local tgPos, tgLook = evalTargetGroupFrame(k1.targetActors, pos - lookPos, baseFov, roll90, {
			weights = k1.targetWeights,
			radius = k1.targetRadius or k2.targetRadius,
			fillRatio = (k1.targetFillRatio or 0.68) + ((k2.targetFillRatio or 0.68) - (k1.targetFillRatio or 0.68)) * u,
			minDist = k1.targetMinDist or k2.targetMinDist,
			maxDist = k1.targetMaxDist or k2.targetMaxDist,
			headroomBias = (k1.targetHeadroom or 0.35) + ((k2.targetHeadroom or 0.35) - (k1.targetHeadroom or 0.35)) * u,
		})
		if tgPos and tgLook then
			pos, lookPos = tgPos, tgLook
		end
	elseif hasTG1 and k1.targetActors then
		local tgPos, tgLook = evalTargetGroupFrame(k1.targetActors, p1 - l1, fov1, roll90, {
			weights = k1.targetWeights,
			radius = k1.targetRadius,
			fillRatio = k1.targetFillRatio,
			minDist = k1.targetMinDist,
			maxDist = k1.targetMaxDist,
			headroomBias = k1.targetHeadroom,
		})
		if tgPos and tgLook then
			pos = tgPos:Lerp(p2, u)
			lookPos = tgLook:Lerp(l2, u)
		end
	elseif hasTG2 and k2.targetActors then
		local tgPos, tgLook = evalTargetGroupFrame(k2.targetActors, p2 - l2, fov2, roll90, {
			weights = k2.targetWeights,
			radius = k2.targetRadius,
			fillRatio = k2.targetFillRatio,
			minDist = k2.targetMinDist,
			maxDist = k2.targetMaxDist,
			headroomBias = k2.targetHeadroom,
		})
		if tgPos and tgLook then
			pos = p1:Lerp(tgPos, u)
			lookPos = l1:Lerp(tgLook, u)
		end
	end

	-- Legacy deterministic handheld breathing / step-bob (safe under FilmTimeScale)
	local bAmp = k1.bobAmp or 0
	if bAmp > 1e-4 then
		local bf = k1.bobFreq or 2.4
		pos += Vector3.new(
			math.sin(t * bf * 0.72) * bAmp * 0.55,
			math.abs(math.cos(t * bf)) * bAmp * 0.85,
			math.cos(t * bf * 0.51) * bAmp * 0.30
		)
	end

	-- Legacy physics-damped impact camera shake (exponential decay after impactT)
	local impAmp = k1.impactAmp or 0
	if impAmp > 1e-4 then
		local impT = k1.impactT or k1.t
		local dt = t - impT
		if dt >= 0 and dt < 1.8 then
			local dec = math.exp(-(k1.impactDecay or 7.5) * dt) * impAmp
			pos += Vector3.new(
				math.sin(dt * 42.0) * dec * 0.65,
				math.cos(dt * 35.0) * dec * 0.85,
				math.sin(dt * 29.0 + 0.9) * dec * 0.35
			)
		end
	end

	-- Legacy continuous tremor support
	local sAmp = k1.shakeAmp or 0
	if sAmp > 1e-4 then
		pos += Vector3.new(
			math.sin(t * 23.0) * sAmp * 0.6,
			math.cos(t * 17.3) * sAmp * 0.5,
			math.sin(t * 31.1 + 1.2) * sAmp * 0.35
		)
	end

	-- Upright orientation locked to continuous lookPos (fixes v1.5.0 curved-track lookAt drift!),
	-- with shortest-arc yaw/pitch fallback only when lookPos coincides with pos.
	local yaw1, pitch1 = dirToYawPitch(l1 - p1)
	local yaw2, pitch2 = dirToYawPitch(l2 - p2)
	local fallbackYaw = lerpAngleShortest(yaw1, yaw2, u)
	local fallbackPitch = pitch1 + (pitch2 - pitch1) * u
	local uprightCF = safeLookAtCF(pos, lookPos, fallbackYaw, fallbackPitch)

	-- Pre-roll Mocap Handheld profile (interpolating scale cleanly across k1 -> k2)
	local hhScale1 = if k1.handheldProfile then (k1.handheldScale or 1.0) else 0
	local hhScale2 = if k2.handheldProfile then (k2.handheldScale or 1.0) else 0
	if hhScale1 > 1e-4 or hhScale2 > 1e-4 then
		local pos1Off, rot1Off = evalMocapHandheld(k1.handheldProfile, filmT, hhScale1, seed)
		local pos2Off, rot2Off = evalMocapHandheld(k2.handheldProfile, filmT, hhScale2, seed)
		local hhPos = pos1Off:Lerp(pos2Off, u)
		local hhRot = rot1Off:Lerp(rot2Off, u)
		uprightCF = uprightCF * CFrame.new(hhPos) * CFrame.fromOrientation(hhRot.X, hhRot.Y, hhRot.Z)
	end

	-- Pre-roll Stateless Trauma² + 6D Perlin Shake + Directional Kickback + FOV Punch
	local impulses = mergeImpulses(o.impulses, mergeImpulses(k1.impulses, k2.impulses))
	local shakenUprightCF, fovPunch = evalTrauma6D(uprightCF, filmT, impulses, seed)

	local dutch = (k1.dutchDeg or 0) + ((k2.dutchDeg or 0) - (k1.dutchDeg or 0)) * u
	local rollRad = math.rad((roll90 and 90 or 0) + dutch)
	local dof = (k1.dofBlur or 0) + ((k2.dofBlur or 0) - (k1.dofBlur or 0)) * u
	local dofNear = (k1.dofNear or 0) + ((k2.dofNear or 0) - (k1.dofNear or 0)) * u
	local focusDist: number? = nil
	if k1.dofFocusDist and k2.dofFocusDist then
		focusDist = k1.dofFocusDist + (k2.dofFocusDist - k1.dofFocusDist) * u
	elseif k1.dofFocusDist then
		focusDist = k1.dofFocusDist
	end

	-- SINGLE FINAL 90° PORTRAIT ROLL (guarantees pitch/yaw/recoil axes are NEVER swapped!)
	local fovWarp = evalFovWarp(k1, filmT) + evalFovWarp(k2, filmT)
	local finalFov = math.clamp(baseFov + fovPunch + fovWarp, 6, 110)
	return shakenUprightCF * CFrame.Angles(0, 0, rollRad), finalFov, lookPos, dof, focusDist, dofNear
end

-- 15. Stage Shot 1 immediately on load & bind to RenderStepped right after Roblox camera priority
local planMod = ReplicatedStorage:FindFirstChild("ShotPlan")
local plan: {
	keys: { CameraKeyframe },
	duration: number?,
	roll90: boolean?,
	faceAssets: { string }?,
	hitstops: { HitstopWindow }?,
	impulses: { CameraImpulse }?,
	impactFrames: { ImpactFrameEvent }?,
	seed: number?,
} = if planMod and planMod:IsA("ModuleScript") then require(planMod) else { keys = {}, duration = 0, roll90 = true }

if plan.faceAssets then
	preloadFaceTextures(plan.faceAssets)
end

do
	local initT = if #plan.keys > 0 then plan.keys[1].t else 0
	local cf0, fov0, look0 = evalCamera90(plan.keys, initT, plan.roll90 ~= false, {
		impulses = plan.impulses,
		filmT = initT,
		seed = plan.seed,
	})
	cam.FieldOfView = fov0
	cam.CFrame = cf0
	updateOffAxisFill(cf0, look0, fov0)
end

RunService:BindToRenderStep("GneefDirectorCam90", Enum.RenderPriority.Camera.Value + 1, function()
	local goTime = workspace:GetAttribute("FilmGoServerTime") :: number?
	if not goTime then return end
	local t = workspace:GetServerTimeNow() - goTime
	local ts = workspace:GetAttribute("FilmTimeScale")
	local rawFilmT = if type(ts) == "number" and ts > 0 then t * ts else t

	if t < -0.50 then
		syncFrame.BackgroundColor3 = Color3.new(0, 0, 0)
		syncFrame.BackgroundTransparency = 0
		workspace:SetAttribute("FilmClock_filmT", rawFilmT)
		workspace:SetAttribute("FilmClock_actionT", rawFilmT)
		workspace:SetAttribute("FilmClock_timeScale", 1.0)
		return
	elseif t < -0.40 then
		syncFrame.BackgroundColor3 = Color3.new(1, 1, 1)
		syncFrame.BackgroundTransparency = 0
		workspace:SetAttribute("FilmClock_filmT", rawFilmT)
		workspace:SetAttribute("FilmClock_actionT", rawFilmT)
		workspace:SetAttribute("FilmClock_timeScale", 1.0)
		return
	elseif t < 0.0 then
		syncFrame.BackgroundColor3 = Color3.new(0, 0, 0)
		syncFrame.BackgroundTransparency = 0
		workspace:SetAttribute("FilmClock_filmT", rawFilmT)
		workspace:SetAttribute("FilmClock_actionT", rawFilmT)
		workspace:SetAttribute("FilmClock_timeScale", 1.0)
		return
	else
		syncFrame.BackgroundTransparency = 1
	end

	-- Dual-Clock + Jackie Chan Double-Impact `worldTimeOffset`
	local worldTimeOffset = 0.0
	if #plan.keys > 0 then
		local activeIdx = findActiveKeyframeIdx(plan.keys, rawFilmT)
		local activeKey = plan.keys[activeIdx]
		if activeKey and activeKey.worldTimeOffset then
			worldTimeOffset = activeKey.worldTimeOffset
		end
	end
	local filmT = rawFilmT + worldTimeOffset
	local actionT, currentScale = evalWarpedActionTime(plan.hitstops, filmT)

	workspace:SetAttribute("FilmClock_filmT", filmT)
	workspace:SetAttribute("FilmClock_actionT", actionT)
	workspace:SetAttribute("FilmClock_timeScale", currentScale)

	local cf, fov, lookPos, dofBlur, focusDist, dofNear = evalCamera90(plan.keys, rawFilmT, plan.roll90 ~= false, {
		impulses = plan.impulses,
		filmT = filmT,
		seed = plan.seed,
	})
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = fov
	cam.CFrame = cf
	updateOffAxisFill(cf, lookPos, fov)

	local dofInst = Lighting:FindFirstChild("GneefDOF")
	local dof: DepthOfFieldEffect? = if dofInst and dofInst:IsA("DepthOfFieldEffect") then dofInst else nil
	if dofBlur > 0.01 or dofNear > 0.01 then
		if not dof then
			local created = Instance.new("DepthOfFieldEffect")
			created.Name = "GneefDOF"
			created.Parent = Lighting
			dof = created
		end
		if dof then
			dof.FocusDistance = math.max(1.5, focusDist or (cf.Position - lookPos).Magnitude)
			dof.InFocusRadius = math.max(4.0, dof.FocusDistance * 0.42)
			dof.FarIntensity = math.clamp(dofBlur, 0, 0.60)
			dof.NearIntensity = math.clamp(dofNear, 0, 0.75)
			dof.Enabled = true
		end
	elseif dof and Lighting:GetAttribute("ManualDOFOverride") ~= true then
		dof.Enabled = false
	end

	evalImpactFrames(plan.impactFrames, filmT)
end)

return {
	-- v1.5.0 exports (100% preserved)
	attachRolledHeadTag = attachRolledHeadTag,
	preloadFaceTextures = preloadFaceTextures,
	evalCamera90 = evalCamera90,
	updateOffAxisFill = updateOffAxisFill,
	frameShot = frameShot,
	get9x16SafeRect = get9x16SafeRect,
	map9x16Anchor = map9x16Anchor,
	-- v2.0.0 exports
	LENS_FOV_90 = LENS_FOV_90,
	lensToFov90 = lensToFov90,
	evalWarpedActionTime = evalWarpedActionTime,
	evalArcLengthSpline = evalArcLengthSpline,
	evalTargetGroupFrame = evalTargetGroupFrame,
	evalTrauma6D = evalTrauma6D,
	HANDHELD_PROFILES = HANDHELD_PROFILES,
	evalMocapHandheld = evalMocapHandheld,
	evalImpactFrames = evalImpactFrames,
	-- v2.1.0 exports
	evalFovWarp = evalFovWarp,
}
