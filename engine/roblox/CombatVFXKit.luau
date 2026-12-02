--!strict
-- CombatVFXKit.luau (v2.0.0 — 100% Deterministic `actionT` / `filmT` Anime & Battlegrounds Combat VFX Kit)
-- Zero external paid assets, zero unanchored physics RNG, zero `os.clock()` / `Heartbeat` drift.
-- All 5 systems are pure deterministic evaluators + pre-allocated object pools:
--   1. `createSlashArc` + `evalSlashArc`: 3-layer Sakuga sword slash (segmented neon crescent + additive Beam core + active Trail)
--   2. `createLightningArc` + `evalLightningArc`: Deterministic Quasiduck-style Perlin Bezier lightning bolt
--   3. `createSlimeDeflectSheen` + `evalSlimeDeflect`: Glossy cyan-emerald slime ripple + ForceField/Glass shimmer + VelocityParallel sparks & droplets
--   4. `createWallImpactCrater` + `evalWallImpact`: Pre-allocated pooled stone shards + crater rim + shockwave via analytical ballistics
--   5. `createRadialSpeedlines` + `evalRadialSpeedlines`: Procedural 28-ray tapered manga speedlines inside 90-roll-safe 9:16 rect

local VFX = {}

-- ============================================================================
-- Shared Deterministic Math & Pool Helpers
-- ============================================================================
local function makeVfxPart(name: string, parent: Instance, shape: Enum.PartType?, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Material = material or Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Parent = parent
	return p
end

local function makeOrthonormalBasis(normal: Vector3): (Vector3, Vector3, Vector3)
	local n = if normal.Magnitude > 1e-4 then normal.Unit else Vector3.new(0, 1, 0)
	local upRef = if math.abs(n:Dot(Vector3.new(0, 1, 0))) > 0.96
		then Vector3.new(1, 0, 0)
		else Vector3.new(0, 1, 0)
	local tangentU = n:Cross(upRef).Unit
	local tangentV = n:Cross(tangentU).Unit
	return n, tangentU, tangentV
end

local function easeOutCubic(u: number): number
	local x = math.clamp(u, 0, 1)
	return 1 - ((1 - x) ^ 3)
end

local function easeOutBack(u: number): number
	local x = math.clamp(u, 0, 1)
	local c1 = 1.70158
	local c3 = c1 + 1
	return 1 + c3 * ((x - 1) ^ 3) + c1 * ((x - 1) ^ 2)
end

local function defaultGet9x16SafeRect(viewportSize: Vector2?): { xBottom: number, xTop: number, visFrac: number, uprightWidthPx: number }
	local cam = workspace.CurrentCamera
	local vp = viewportSize or (if cam then cam.ViewportSize else Vector2.new(1280, 720))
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

-- ============================================================================
-- 1. Volumetric 3-Layer Sakuga Sword Slash Arc
-- ============================================================================
export type SlashArcConfig = {
	name: string?,
	origin: CFrame?,          -- Right = angle 0 radial, Up = plane normal, Look = +90 deg tangent
	center: Vector3?,
	normal: Vector3?,
	startDir: Vector3?,
	radius: number?,
	arcAngleDeg: number?,
	thickness: number?,
	height: number?,
	segments: number?,
	triggerT: number?,
	duration: number?,        -- 0.08..0.18s recommended
	direction: number?,       -- +1 or -1
	color: Color3?,
	coreColor: Color3?,
	bladeTip: Attachment?,
	bladeBase: Attachment?,
	trail: Trail?,
}

export type SlashArcHandle = {
	model: Model,
	anchorPart: Part,
	segments: { Part },
	beamCoreA: Beam,
	beamCoreB: Beam,
	beamAtt0: Attachment,
	beamAttMid: Attachment,
	beamAtt1: Attachment,
	trail: Trail,
	ownsTrail: boolean,
	trailAttTip: Attachment?,
	trailAttBase: Attachment?,
	center: Vector3,
	normal: Vector3,
	startRadial: Vector3,
	perpRadial: Vector3,
	radius: number,
	arcRad: number,
	thickness: number,
	height: number,
	triggerT: number,
	duration: number,
	direction: number,
	color: Color3,
	coreColor: Color3,
	destroy: (self: SlashArcHandle) -> (),
}

function VFX.createSlashArc(parent: Instance, config: SlashArcConfig?): SlashArcHandle
	local cfg = config or {}
	local segCount = math.clamp(math.floor(cfg.segments or 14), 6, 32)
	local radius = math.max(0.8, cfg.radius or 5.5)
	local arcDeg = math.clamp(cfg.arcAngleDeg or 155, 25, 300)
	local arcRad = math.rad(arcDeg)
	local thickness = math.max(0.12, cfg.thickness or 0.85)
	local height = math.max(0.06, cfg.height or 0.22)
	local triggerT = cfg.triggerT or 0
	local duration = math.max(0.04, cfg.duration or 0.14)
	local direction = if (cfg.direction or 1) >= 0 then 1 else -1
	local color = cfg.color or Color3.fromRGB(105, 225, 255)
	local rawCoreColor = cfg.coreColor or Color3.new(2.4, 3.0, 3.8)
	local coreMax = math.max(1, rawCoreColor.R, rawCoreColor.G, rawCoreColor.B)
	local coreColor = Color3.new(
		math.clamp(rawCoreColor.R / coreMax, 0, 1),
		math.clamp(rawCoreColor.G / coreMax, 0, 1),
		math.clamp(rawCoreColor.B / coreMax, 0, 1)
	)
	local safeColor = Color3.new(math.clamp(color.R, 0, 1), math.clamp(color.G, 0, 1), math.clamp(color.B, 0, 1))
	local coreBrightness = math.clamp(coreMax, 1, 5)

	local center: Vector3
	local normal: Vector3
	local startRadial: Vector3
	if cfg.origin then
		center = cfg.origin.Position
		normal = cfg.origin.UpVector.Unit
		startRadial = cfg.origin.RightVector.Unit
	else
		center = cfg.center or Vector3.new(0, 3, 0)
		local n, u = makeOrthonormalBasis(cfg.normal or Vector3.new(0, 1, 0))
		normal = n
		if cfg.startDir and cfg.startDir.Magnitude > 1e-4 then
			local proj = cfg.startDir - normal * cfg.startDir:Dot(normal)
			startRadial = if proj.Magnitude > 1e-4 then proj.Unit else u
		else
			startRadial = u
		end
	end
	local perpRadial = normal:Cross(startRadial).Unit

	local model = Instance.new("Model")
	model.Name = cfg.name or "SakugaSlashArc"
	model.Parent = parent

	local anchor = makeVfxPart("SlashAnchor", model, Enum.PartType.Block, Enum.Material.SmoothPlastic)
	anchor.CFrame = CFrame.fromMatrix(center, startRadial, normal)
	model.PrimaryPart = anchor

	-- Layer 1: Segmented Neon Crescent Arc Parts
	local segs: { Part } = {}
	for i = 1, segCount do
		local seg = makeVfxPart("CrescentSeg_" .. tostring(i), model, Enum.PartType.Block, Enum.Material.Neon)
		seg.Color = color
		seg.Transparency = 1
		table.insert(segs, seg)
	end

	-- Layer 2: Additive Curved Beam Core (2 chained circular Bezier halves)
	local beamAtt0 = Instance.new("Attachment")
	beamAtt0.Name = "SlashBeamA0"
	beamAtt0.Parent = anchor

	local beamAttMid = Instance.new("Attachment")
	beamAttMid.Name = "SlashBeamMid"
	beamAttMid.Parent = anchor

	local beamAtt1 = Instance.new("Attachment")
	beamAtt1.Name = "SlashBeamA1"
	beamAtt1.Parent = anchor

	local function makeCoreBeam(name: string, a0: Attachment, a1: Attachment): Beam
		local b = Instance.new("Beam")
		b.Name = name
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.FaceCamera = true
		b.TextureMode = Enum.TextureMode.Wrap
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Brightness = coreBrightness
		b.Segments = 10
		b.Color = ColorSequence.new(coreColor)
		b.Enabled = false
		b.Parent = anchor
		return b
	end

	local beamCoreA = makeCoreBeam("SlashBeamCoreA", beamAtt0, beamAttMid)
	local beamCoreB = makeCoreBeam("SlashBeamCoreB", beamAttMid, beamAtt1)

	-- Layer 3: Active Blade Trail Toggle
	local trail: Trail
	local ownsTrail = false
	local trailAttTip: Attachment? = nil
	local trailAttBase: Attachment? = nil
	if cfg.trail then
		trail = cfg.trail
		trail.Enabled = false
	else
		local resolvedTip: Attachment
		local resolvedBase: Attachment
		if cfg.bladeTip and cfg.bladeBase then
			resolvedTip = cfg.bladeTip
			resolvedBase = cfg.bladeBase
		else
			local tAtt = Instance.new("Attachment")
			tAtt.Name = "SlashTrailTip"
			tAtt.Parent = anchor
			local bAtt = Instance.new("Attachment")
			bAtt.Name = "SlashTrailBase"
			bAtt.Parent = anchor
			resolvedTip = tAtt
			resolvedBase = bAtt
			trailAttTip = tAtt
			trailAttBase = bAtt
		end
		trail = Instance.new("Trail")
		trail.Name = "SlashBladeTrail"
		trail.Attachment0 = resolvedTip
		trail.Attachment1 = resolvedBase
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.Brightness = coreBrightness
		trail.FaceCamera = true
		trail.Lifetime = math.clamp(duration * 0.75, 0.05, 0.20)
		trail.MinLength = 0.05
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, coreColor),
			ColorSequenceKeypoint.new(0.45, safeColor),
			ColorSequenceKeypoint.new(1, safeColor),
		})
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		trail.Enabled = false
		trail.Parent = anchor
		ownsTrail = true
	end

	local handle: SlashArcHandle = {
		model = model,
		anchorPart = anchor,
		segments = segs,
		beamCoreA = beamCoreA,
		beamCoreB = beamCoreB,
		beamAtt0 = beamAtt0,
		beamAttMid = beamAttMid,
		beamAtt1 = beamAtt1,
		trail = trail,
		ownsTrail = ownsTrail,
		trailAttTip = trailAttTip,
		trailAttBase = trailAttBase,
		center = center,
		normal = normal,
		startRadial = startRadial,
		perpRadial = perpRadial,
		radius = radius,
		arcRad = arcRad,
		thickness = thickness,
		height = height,
		triggerT = triggerT,
		duration = duration,
		direction = direction,
		color = color,
		coreColor = coreColor,
		destroy = function(self: SlashArcHandle)
			if self.ownsTrail and self.trail.Parent then
				self.trail:Destroy()
			elseif self.trail.Parent then
				self.trail.Enabled = false
			end
			if self.model.Parent then
				self.model:Destroy()
			end
		end,
	}

	return handle
end

function VFX.evalSlashArc(handle: SlashArcHandle, actionT: number, originOverride: CFrame?)
	if originOverride then
		handle.center = originOverride.Position
		handle.normal = originOverride.UpVector.Unit
		handle.startRadial = originOverride.RightVector.Unit
		handle.perpRadial = handle.normal:Cross(handle.startRadial).Unit
		handle.anchorPart.CFrame = CFrame.fromMatrix(handle.center, handle.startRadial, handle.normal)
	end

	local u = (actionT - handle.triggerT) / handle.duration
	if u < 0 or u > 1 then
		for _, seg in ipairs(handle.segments) do
			seg.Transparency = 1
		end
		handle.beamCoreA.Enabled = false
		handle.beamCoreB.Enabled = false
		handle.trail.Enabled = false
		return
	end

	local leadFrac = easeOutCubic(math.min(u / 0.58, 1))
	local tailFrac = if u > 0.16 then (((u - 0.16) / 0.84) ^ 1.35) else 0
	local activeSpan = leadFrac - tailFrac
	local fade = math.clamp((1 - u) / 0.38, 0, 1) * math.clamp(u / 0.08, 0.25, 1)

	local segCount = #handle.segments
	local center = handle.center
	local n = handle.normal
	local r0 = handle.startRadial
	local r1 = handle.perpRadial
	local dirSign = handle.direction
	local arcRad = handle.arcRad
	local radius = handle.radius
	local thickness = handle.thickness
	local height = handle.height

	local function radialAt(frac: number): Vector3
		local theta = frac * arcRad * dirSign
		return (r0 * math.cos(theta) + r1 * math.sin(theta)).Unit
	end

	local function tangentAt(frac: number): Vector3
		local theta = frac * arcRad * dirSign
		return ((-r0 * math.sin(theta) + r1 * math.cos(theta)) * dirSign).Unit
	end

	-- Update Layer 1: Segmented Neon Crescent
	local segArcLen = (arcRad * radius) / segCount
	for i, seg in ipairs(handle.segments) do
		local sMid = (i - 0.5) / segCount
		if activeSpan <= 0.02 or sMid < tailFrac or sMid > leadFrac then
			seg.Transparency = 1
		else
			local w = math.clamp((sMid - tailFrac) / activeSpan, 0, 1)
			local profile = (math.sin(w * math.pi) ^ 0.65) * (0.45 + 0.55 * w)
			local radVec = radialAt(sMid)
			local tanVec = tangentAt(sMid)
			local rPos = radius - thickness * 0.35 * (1 - profile)
			local pos = center + radVec * rPos
			seg.Size = Vector3.new(
				math.max(0.12, segArcLen * 1.18),
				math.max(0.05, height * (0.35 + 0.65 * profile)),
				math.max(0.04, thickness * profile)
			)
			-- Align X along tangent, Y along plane normal, Z along radial thickness
			seg.CFrame = CFrame.fromMatrix(pos, tanVec, n)
			seg.Color = handle.color
			seg.Transparency = math.clamp(1 - (0.92 * fade * math.clamp(profile * 1.35, 0.15, 1)), 0.05, 1)
		end
	end

	-- Update Layer 2: Additive Curved Beam Core (2 halves along active arc)
	if activeSpan > 0.04 and fade > 0.02 then
		local midFrac = (tailFrac + leadFrac) * 0.5
		local subArc = (activeSpan * arcRad) * 0.5
		local rBeam = radius + thickness * 0.08
		local k = (4 / 3) * math.tan(math.min(subArc, math.pi * 0.9) * 0.25) * rBeam

		local pStart = center + radialAt(tailFrac) * rBeam
		local pMid = center + radialAt(midFrac) * rBeam
		local pEnd = center + radialAt(leadFrac) * rBeam

		local tStart = tangentAt(tailFrac)
		local tMid = tangentAt(midFrac)
		local tEnd = tangentAt(leadFrac)

		handle.beamAtt0.WorldCFrame = CFrame.fromMatrix(pStart, tStart, n)
		handle.beamAttMid.WorldCFrame = CFrame.fromMatrix(pMid, tMid, n)
		handle.beamAtt1.WorldCFrame = CFrame.fromMatrix(pEnd, tEnd, n)

		local coreWidth = math.max(0.04, thickness * 0.38 * fade)
		handle.beamCoreA.CurveSize0 = k
		handle.beamCoreA.CurveSize1 = k
		handle.beamCoreA.Width0 = coreWidth * 0.12
		handle.beamCoreA.Width1 = coreWidth
		handle.beamCoreA.Transparency = NumberSequence.new(math.clamp(1 - fade, 0.05, 1))
		handle.beamCoreA.Enabled = true

		handle.beamCoreB.CurveSize0 = k
		handle.beamCoreB.CurveSize1 = k
		handle.beamCoreB.Width0 = coreWidth
		handle.beamCoreB.Width1 = coreWidth * 0.18
		handle.beamCoreB.Transparency = NumberSequence.new(math.clamp(1 - fade, 0.05, 1))
		handle.beamCoreB.Enabled = true
	else
		handle.beamCoreA.Enabled = false
		handle.beamCoreB.Enabled = false
	end

	-- Update Layer 3: Blade Trail
	if handle.trailAttTip and handle.trailAttBase then
		local leadRad = radialAt(leadFrac)
		handle.trailAttTip.WorldPosition = center + leadRad * (radius + thickness * 0.35)
		handle.trailAttBase.WorldPosition = center + leadRad * math.max(0.2, radius - thickness * 0.85)
	end
	handle.trail.Enabled = (u >= 0 and u <= 0.78)
end

-- ============================================================================
-- 2. Deterministic Quasiduck-Style Perlin Bezier Lightning Bolt
-- ============================================================================
export type LightningArcConfig = {
	name: string?,
	p0: Vector3?,
	p1: Vector3?,
	attachment0: Attachment?,
	attachment1: Attachment?,
	curveOffset0: Vector3?,
	curveOffset1: Vector3?,
	segments: number?,
	thickness: number?,
	jitterAmp: number?,
	freq: number?,
	pulseSpeed: number?,
	triggerT: number?,
	duration: number?,        -- nil or <= 0 means always active while evaluated
	seed: number?,
	color: Color3?,
	coreColor: Color3?,
}

export type LightningArcHandle = {
	model: Model,
	segments: { Part },
	p0: Vector3,
	p1: Vector3,
	attachment0: Attachment?,
	attachment1: Attachment?,
	curveOffset0: Vector3,
	curveOffset1: Vector3,
	thickness: number,
	jitterAmp: number,
	freq: number,
	pulseSpeed: number,
	triggerT: number,
	duration: number?,
	seed: number,
	color: Color3,
	coreColor: Color3,
	destroy: (self: LightningArcHandle) -> (),
}

local function evalCubicBezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, s: number): Vector3
	local u = 1 - s
	return (u * u * u) * p0
		+ (3 * u * u * s) * p1
		+ (3 * u * s * s) * p2
		+ (s * s * s) * p3
end

function VFX.createLightningArc(parent: Instance, config: LightningArcConfig?): LightningArcHandle
	local cfg = config or {}
	local segCount = math.clamp(math.floor(cfg.segments or 18), 4, 48)
	local model = Instance.new("Model")
	model.Name = cfg.name or "PerlinLightningArc"
	model.Parent = parent

	local color = cfg.color or Color3.fromRGB(115, 225, 255)
	local coreColor = cfg.coreColor or Color3.fromRGB(235, 250, 255)

	local segs: { Part } = {}
	for i = 1, segCount do
		local cyl = makeVfxPart("BoltSeg_" .. tostring(i), model, Enum.PartType.Cylinder, Enum.Material.Neon)
		cyl.Color = color
		cyl.Transparency = 1
		table.insert(segs, cyl)
	end
	model.PrimaryPart = segs[1]

	local p0 = cfg.p0 or (if cfg.attachment0 then cfg.attachment0.WorldPosition else Vector3.new(0, 3, 0))
	local p1 = cfg.p1 or (if cfg.attachment1 then cfg.attachment1.WorldPosition else Vector3.new(6, 3, 0))

	local handle: LightningArcHandle = {
		model = model,
		segments = segs,
		p0 = p0,
		p1 = p1,
		attachment0 = cfg.attachment0,
		attachment1 = cfg.attachment1,
		curveOffset0 = cfg.curveOffset0 or Vector3.new(0, 1.2, 0),
		curveOffset1 = cfg.curveOffset1 or Vector3.new(0, 1.2, 0),
		thickness = math.max(0.03, cfg.thickness or 0.20),
		jitterAmp = math.max(0, cfg.jitterAmp or 1.25),
		freq = math.max(0.1, cfg.freq or 14.0),
		pulseSpeed = cfg.pulseSpeed or 3.5,
		triggerT = cfg.triggerT or 0,
		duration = cfg.duration,
		seed = cfg.seed or 101,
		color = color,
		coreColor = coreColor,
		destroy = function(self: LightningArcHandle)
			if self.model.Parent then
				self.model:Destroy()
			end
		end,
	}

	return handle
end

function VFX.evalLightningArc(handle: LightningArcHandle, actionT: number, p0Override: Vector3?, p1Override: Vector3?)
	local dur = handle.duration
	local dt = actionT - handle.triggerT
	local fade = 1.0
	if dur and dur > 0 then
		if dt < 0 or dt > dur then
			for _, seg in ipairs(handle.segments) do
				seg.Transparency = 1
			end
			return
		end
		local u = dt / dur
		fade = math.clamp((1 - u) * 3.2, 0, 1) * math.clamp(u * 10, 0.35, 1)
	end

	local p0 = p0Override or (if handle.attachment0 then handle.attachment0.WorldPosition else handle.p0)
	local p3 = p1Override or (if handle.attachment1 then handle.attachment1.WorldPosition else handle.p1)
	local p1 = p0 + handle.curveOffset0
	local p2 = p3 + handle.curveOffset1

	local chord = p3 - p0
	local _, perpU, perpV = makeOrthonormalBasis(chord)

	local nSeg = #handle.segments
	local freq = handle.freq
	local seed = handle.seed
	local jitterAmp = handle.jitterAmp
	local pts = table.create(nSeg + 1) :: { Vector3 }

	for k = 0, nSeg do
		local s = k / nSeg
		local basePt = evalCubicBezier(p0, p1, p2, p3, s)
		local env = math.sin(s * math.pi)
		local nx = math.noise(actionT * freq, k * 0.73, seed)
		local ny = math.noise(actionT * freq, k * 0.73, seed + 41.7)
		pts[k + 1] = basePt + (perpU * nx + perpV * ny) * (jitterAmp * env)
	end

	local rotY90 = CFrame.Angles(0, math.pi * 0.5, 0)
	for i = 1, nSeg do
		local seg = handle.segments[i]
		local a = pts[i]
		local b = pts[i + 1]
		local delta = b - a
		local dist = delta.Magnitude
		if dist < 1e-4 then
			seg.Transparency = 1
		else
			local sMid = (i - 0.5) / nSeg
			local pulse = 0.65 + 0.35 * math.sin((sMid - actionT * handle.pulseSpeed) * math.pi * 2)
			local taper = (0.45 + 0.55 * math.sin(sMid * math.pi)) * fade * pulse
			local diam = math.max(0.025, handle.thickness * taper)
			local mid = (a + b) * 0.5
			-- Cylinder length lies along local +X; CFrame.lookAt * Ry(+90) aligns +X toward b
			seg.Size = Vector3.new(dist + diam * 0.4, diam, diam)
			seg.CFrame = CFrame.lookAt(mid, b) * rotY90
			seg.Color = handle.color:Lerp(handle.coreColor, math.clamp(pulse * 0.65, 0, 1))
			seg.Transparency = math.clamp(1 - (0.95 * fade * (0.45 + 0.55 * pulse)), 0.02, 1)
		end
	end
end

-- ============================================================================
-- 3. Glossy Slime Deflection Sheen + Ripple + VelocityParallel Sparks
-- ============================================================================
export type SlimeShellEntry = {
	source: BasePart,
	shell: Part,
}

export type SlimeDropletSpec = {
	part: Part,
	dir: Vector3,
	speed: number,
	size: number,
}

export type SlimeDeflectHandle = {
	container: Model,
	shells: { SlimeShellEntry },
	emitterPart: Part,
	sparkEmitter: ParticleEmitter,
	dropletEmitter: ParticleEmitter,
	rippleAtt0A: Attachment,
	rippleAtt1A: Attachment,
	rippleAtt0B: Attachment,
	rippleAtt1B: Attachment,
	rippleBeamA: Beam,
	rippleBeamB: Beam,
	droplets: { SlimeDropletSpec },
	prevActionT: number,
	lastTriggerT: number,
	destroy: (self: SlimeDeflectHandle) -> (),
}

function VFX.createSlimeDeflectSheen(rig: Model): SlimeDeflectHandle
	local existing = rig:FindFirstChild("SlimeDeflectFX")
	if existing then
		existing:Destroy()
	end

	local container = Instance.new("Model")
	container.Name = "SlimeDeflectFX"
	container.Parent = rig

	local slimeCyan = Color3.fromRGB(58, 245, 205)
	local shells: { SlimeShellEntry } = {}
	local targetParts: { BasePart } = {}

	local preferredNames: { [string]: boolean } = {
		UpperTorso = true, LowerTorso = true, Torso = true,
		LeftUpperArm = true, RightUpperArm = true,
		["Left Arm"] = true, ["Right Arm"] = true,
		Head = true,
	}
	for _, d in ipairs(rig:GetDescendants()) do
		if d:IsA("BasePart") and preferredNames[d.Name] then
			table.insert(targetParts, d)
		end
	end
	if #targetParts == 0 then
		for _, d in ipairs(rig:GetDescendants()) do
			if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
				table.insert(targetParts, d)
				if #targetParts >= 8 then
					break
				end
			end
		end
	end

	for _, src in ipairs(targetParts) do
		local shell = makeVfxPart(src.Name .. "_SlimeShell", container, Enum.PartType.Block, Enum.Material.ForceField)
		shell.Size = src.Size * 1.07 + Vector3.new(0.05, 0.05, 0.05)
		shell.Color = slimeCyan
		shell.Reflectance = 0.45
		shell.Transparency = 1
		shell.CFrame = src.CFrame
		table.insert(shells, { source = src, shell = shell })
	end

	-- Contact emitter + expanding surface ripple (2 curved Beam halves = hollow ring, 90-roll safe!)
	local emitterPart = makeVfxPart("SlimeContactEmitter", container, Enum.PartType.Block, Enum.Material.SmoothPlastic)
	container.PrimaryPart = emitterPart

	local rippleAtt0A = Instance.new("Attachment")
	rippleAtt0A.Name = "RippleA0"
	rippleAtt0A.Parent = emitterPart
	local rippleAtt1A = Instance.new("Attachment")
	rippleAtt1A.Name = "RippleA1"
	rippleAtt1A.Parent = emitterPart
	local rippleAtt0B = Instance.new("Attachment")
	rippleAtt0B.Name = "RippleB0"
	rippleAtt0B.Parent = emitterPart
	local rippleAtt1B = Instance.new("Attachment")
	rippleAtt1B.Name = "RippleB1"
	rippleAtt1B.Parent = emitterPart

	local function makeRippleBeam(name: string, a0: Attachment, a1: Attachment): Beam
		local b = Instance.new("Beam")
		b.Name = name
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.FaceCamera = false
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Segments = 12
		b.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(145, 255, 235)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(40, 220, 185)),
		})
		b.Enabled = false
		b.Parent = emitterPart
		return b
	end

	local rippleBeamA = makeRippleBeam("SlimeRippleA", rippleAtt0A, rippleAtt1A)
	local rippleBeamB = makeRippleBeam("SlimeRippleB", rippleAtt0B, rippleAtt1B)

	-- Directional VelocityParallel metallic orange-cyan spark needles (90-roll safe)
	local sparkEmitter = Instance.new("ParticleEmitter")
	sparkEmitter.Name = "DeflectSparks"
	sparkEmitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkEmitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	sparkEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, Color3.fromRGB(255, 230, 155)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 138, 42)),
		ColorSequenceKeypoint.new(1.0, Color3.fromRGB(68, 242, 235)),
	})
	sparkEmitter.LightEmission = 1
	sparkEmitter.LightInfluence = 0
	sparkEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.24),
		NumberSequenceKeypoint.new(0.5, 0.18),
		NumberSequenceKeypoint.new(1, 0.02),
	})
	sparkEmitter.Squash = NumberSequence.new(-1.6)
	sparkEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.7, 0.25),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	sparkEmitter.EmissionDirection = Enum.NormalId.Front
	sparkEmitter.SpreadAngle = Vector2.new(58, 58)
	sparkEmitter.Speed = NumberRange.new(18, 34)
	sparkEmitter.Drag = 5.5
	sparkEmitter.Acceleration = Vector3.new(0, -32, 0)
	sparkEmitter.Lifetime = NumberRange.new(0.22, 0.40) -- kept constant for TimeScale=0 hitstop safety
	sparkEmitter.Rate = 0
	sparkEmitter.Parent = emitterPart

	local dropletEmitter = Instance.new("ParticleEmitter")
	dropletEmitter.Name = "SlimeDroplets"
	dropletEmitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	dropletEmitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	dropletEmitter.Color = ColorSequence.new(Color3.fromRGB(80, 255, 215), Color3.fromRGB(32, 195, 170))
	dropletEmitter.LightEmission = 0.55
	dropletEmitter.LightInfluence = 0.2
	dropletEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	dropletEmitter.Squash = NumberSequence.new(-0.7)
	dropletEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	dropletEmitter.EmissionDirection = Enum.NormalId.Front
	dropletEmitter.SpreadAngle = Vector2.new(68, 68)
	dropletEmitter.Speed = NumberRange.new(8, 17)
	dropletEmitter.Drag = 2.5
	dropletEmitter.Acceleration = Vector3.new(0, -40, 0)
	dropletEmitter.Lifetime = NumberRange.new(0.28, 0.48)
	dropletEmitter.Rate = 0
	dropletEmitter.Parent = emitterPart

	-- Deterministic analytical slime droplets (works identically in Edit scrub + Play + Hitstop)
	local rng = Random.new(907)
	local droplets: { SlimeDropletSpec } = {}
	for i = 1, 8 do
		local dPart = makeVfxPart("SlimeDrop_" .. tostring(i), container, Enum.PartType.Ball, Enum.Material.Glass)
		dPart.Color = slimeCyan
		dPart.Reflectance = 0.35
		table.insert(droplets, {
			part = dPart,
			dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0.2, 1.1), rng:NextNumber(-1, 1)).Unit,
			speed = rng:NextNumber(7, 15),
			size = rng:NextNumber(0.10, 0.20),
		})
	end

	local handle: SlimeDeflectHandle = {
		container = container,
		shells = shells,
		emitterPart = emitterPart,
		sparkEmitter = sparkEmitter,
		dropletEmitter = dropletEmitter,
		rippleAtt0A = rippleAtt0A,
		rippleAtt1A = rippleAtt1A,
		rippleAtt0B = rippleAtt0B,
		rippleAtt1B = rippleAtt1B,
		rippleBeamA = rippleBeamA,
		rippleBeamB = rippleBeamB,
		droplets = droplets,
		prevActionT = -math.huge,
		lastTriggerT = -math.huge,
		destroy = function(self: SlimeDeflectHandle)
			if self.container.Parent then
				self.container:Destroy()
			end
		end,
	}

	return handle
end

function VFX.evalSlimeDeflect(
	handle: SlimeDeflectHandle,
	contactWorldPos: Vector3,
	contactNormal: Vector3,
	actionT: number,
	triggerT: number
)
	local dt = actionT - triggerT
	local rippleDur = 0.34
	local n, tanU, tanV = makeOrthonormalBasis(contactNormal)

	-- Hitstop synchronization for ParticleEmitters (freeze TimeScale without touching Lifetime!)
	local isFrozen = math.abs(actionT - handle.prevActionT) < 1e-5 and dt >= 0 and dt <= 0.6
	handle.sparkEmitter.TimeScale = if isFrozen then 0 else 1
	handle.dropletEmitter.TimeScale = if isFrozen then 0 else 1

	-- Position emitter part so Front (-LookVector -> actually NormalId.Front is -Z) faces contactNormal
	handle.emitterPart.CFrame = CFrame.lookAt(contactWorldPos + n * 0.08, contactWorldPos + n * 1.08, tanV)

	-- Edge-triggered deterministic particle emit on crossing triggerT
	local crossedTrigger = (actionT >= triggerT)
		and (handle.prevActionT < triggerT or handle.lastTriggerT ~= triggerT)
		and dt <= 0.16
	if crossedTrigger then
		handle.lastTriggerT = triggerT
		handle.sparkEmitter:Emit(18)
		handle.dropletEmitter:Emit(12)
	end
	handle.prevActionT = actionT

	-- Update ForceField/Glass shimmer shells on rig parts
	local sheenActive = dt >= 0 and dt <= 0.55
	local sheenEnv = if sheenActive
		then math.sin(math.clamp(dt / 0.55, 0, 1) * math.pi)
		else 0
	for _, entry in ipairs(handle.shells) do
		if entry.source.Parent then
			entry.shell.CFrame = entry.source.CFrame
			entry.shell.Size = entry.source.Size * (1.06 + 0.04 * sheenEnv) + Vector3.new(0.04, 0.04, 0.04)
			entry.shell.Transparency = if sheenActive then math.clamp(1 - 0.62 * sheenEnv, 0.35, 1) else 1
		end
	end

	-- Expanding hollow Beam ripple ring at contact point
	if dt >= 0 and dt <= rippleDur then
		local u = dt / rippleDur
		local r = 0.25 + 3.2 * easeOutCubic(u)
		local k = (4 / 3) * r -- semicircle Bezier control length (matches pi rad arc!)
		local pLeft = contactWorldPos - tanU * r + n * 0.06
		local pRight = contactWorldPos + tanU * r + n * 0.06
		local w = math.max(0.04, 0.32 * (1 - u))
		local trans = math.clamp(0.08 + 0.92 * (u ^ 1.2), 0, 1)

		handle.rippleAtt0A.WorldCFrame = CFrame.fromMatrix(pLeft, tanV, n)
		handle.rippleAtt1A.WorldCFrame = CFrame.fromMatrix(pRight, -tanV, n)
		handle.rippleBeamA.CurveSize0 = k
		handle.rippleBeamA.CurveSize1 = k
		handle.rippleBeamA.Width0 = w
		handle.rippleBeamA.Width1 = w
		handle.rippleBeamA.Transparency = NumberSequence.new(trans)
		handle.rippleBeamA.Enabled = true

		handle.rippleAtt0B.WorldCFrame = CFrame.fromMatrix(pRight, -tanV, n)
		handle.rippleAtt1B.WorldCFrame = CFrame.fromMatrix(pLeft, tanV, n)
		handle.rippleBeamB.CurveSize0 = k
		handle.rippleBeamB.CurveSize1 = k
		handle.rippleBeamB.Width0 = w
		handle.rippleBeamB.Width1 = w
		handle.rippleBeamB.Transparency = NumberSequence.new(trans)
		handle.rippleBeamB.Enabled = true
	else
		handle.rippleBeamA.Enabled = false
		handle.rippleBeamB.Enabled = false
	end

	-- Deterministic analytical slime droplets
	local dropDur = 0.45
	if dt >= 0 and dt <= dropDur then
		local fadeDrop = math.clamp((dt - 0.25) / 0.20, 0, 1)
		local g = 38
		for _, d in ipairs(handle.droplets) do
			local launchDir = (n * 0.55 + tanU * d.dir.X + tanV * d.dir.Z + Vector3.new(0, 0.25, 0)).Unit
			local v0 = launchDir * d.speed
			local pos = contactWorldPos + n * 0.1 + v0 * dt + Vector3.new(0, -0.5 * g * dt * dt, 0)
			d.part.Size = Vector3.new(d.size, d.size, d.size * 1.6)
			d.part.CFrame = CFrame.lookAt(pos, pos + (v0 + Vector3.new(0, -g * dt, 0)))
			d.part.Transparency = math.clamp(0.2 + 0.8 * fadeDrop, 0.2, 1)
		end
	else
		for _, d in ipairs(handle.droplets) do
			d.part.Transparency = 1
		end
	end
end

-- ============================================================================
-- 4. Deterministic Pooled Wall/Floor Impact Crater + Analytical Ballistic Shards
-- ============================================================================
type RimRockSpec = {
	part: Part,
	retractedCF: CFrame,
	targetCF: CFrame,
	size: Vector3,
}

type ShardSpec = {
	part: Part,
	p0: Vector3,
	v0: Vector3,
	rot0: CFrame,
	angVel: Vector3,
	size: Vector3,
	halfH: number,
}

export type WallImpactHandle = {
	model: Model,
	hitPos: Vector3,
	hitNormal: Vector3,
	tanU: Vector3,
	tanV: Vector3,
	floorY: number,
	gravity: number,
	rimPersist: boolean,
	rimRocks: { RimRockSpec },
	shards: { ShardSpec },
	shockAtt0A: Attachment,
	shockAtt1A: Attachment,
	shockAtt0B: Attachment,
	shockAtt1B: Attachment,
	shockBeamA: Beam,
	shockBeamB: Beam,
	destroy: (self: WallImpactHandle) -> (),
}

export type WallImpactOpts = {
	radius: number?,
	rimCount: number?,
	shardCount: number?,
	gravity: number?,
	floorY: number?,
	rimPersist: boolean?,
	shockColor: Color3?,
}

function VFX.createWallImpactCrater(
	parent: Instance,
	hitPos: Vector3,
	hitNormal: Vector3,
	seed: number?,
	material: Enum.Material?,
	color: Color3?,
	opts: WallImpactOpts?
): WallImpactHandle
	local o = opts or {}
	local n, tanU, tanV = makeOrthonormalBasis(hitNormal)
	local rng = Random.new(seed or 404)

	-- Auto-sample struck surface material & color via deterministic raycast if omitted
	local resolvedMat = material
	local resolvedColor = color
	if not resolvedMat or not resolvedColor then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { parent }
		local hit = workspace:Raycast(hitPos + n * 0.6, -n * 1.6, params)
		if hit and hit.Instance and hit.Instance:IsA("BasePart") then
			resolvedMat = resolvedMat or hit.Material
			resolvedColor = resolvedColor or hit.Instance.Color
		end
	end
	local rockMat = resolvedMat or Enum.Material.Slate
	local rockColor = resolvedColor or Color3.fromRGB(82, 84, 92)

	-- Sample floor Y once at creation for analytical single-bounce shard clamp
	local resolvedFloorY: number
	if o.floorY ~= nil then
		resolvedFloorY = o.floorY
	elseif math.abs(n.Y) > 0.7 then
		resolvedFloorY = hitPos.Y
	else
		local fParams = RaycastParams.new()
		fParams.FilterType = Enum.RaycastFilterType.Exclude
		fParams.FilterDescendantsInstances = { parent }
		local fHit = workspace:Raycast(hitPos + n * 2.0, Vector3.new(0, -32, 0), fParams)
		resolvedFloorY = if fHit then fHit.Position.Y else (hitPos.Y - 3.8)
	end

	local model = Instance.new("Model")
	model.Name = "WallImpactCrater"
	model.Parent = parent

	local anchor = makeVfxPart("CraterAnchor", model, Enum.PartType.Block, Enum.Material.SmoothPlastic)
	anchor.CFrame = CFrame.fromMatrix(hitPos, tanU, n)
	model.PrimaryPart = anchor

	-- Pre-allocated Crater Rim Ring
	local radius = math.max(1.0, o.radius or 3.2)
	local rimCount = math.clamp(math.floor(o.rimCount or 14), 6, 28)
	local rimRocks: { RimRockSpec } = {}
	for i = 1, rimCount do
		local theta = ((i - 1) / rimCount) * math.pi * 2 + rng:NextNumber(-0.12, 0.12)
		local radial = (tanU * math.cos(theta) + tanV * math.sin(theta)).Unit
		local tangent = n:Cross(radial).Unit
		local rDist = radius * rng:NextNumber(0.72, 1.05)
		local tiltRad = math.rad(rng:NextNumber(26, 48))
		local rockSize = Vector3.new(
			rng:NextNumber(0.85, 1.45),
			rng:NextNumber(0.55, 1.15),
			rng:NextNumber(0.70, 1.20)
		)
		local outUp = (n * math.cos(tiltRad) + radial * math.sin(tiltRad)).Unit
		local baseOrient = CFrame.fromMatrix(Vector3.zero, tangent, outUp)
			* CFrame.Angles(0, rng:NextNumber(-0.25, 0.25), rng:NextNumber(-0.18, 0.18))
		local targetPos = hitPos + radial * rDist + n * (rockSize.Y * 0.22)
		local retractedPos = hitPos + radial * (rDist * 0.72) - n * (rockSize.Y * 0.95)

		local rock = makeVfxPart("CraterRim_" .. tostring(i), model, Enum.PartType.Block, rockMat)
		rock.Color = rockColor
		rock.Size = rockSize
		rock.CastShadow = true
		rock.CFrame = baseOrient + retractedPos
		table.insert(rimRocks, {
			part = rock,
			retractedCF = baseOrient + retractedPos,
			targetCF = baseOrient + targetPos,
			size = rockSize,
		})
	end

	-- Pre-allocated Analytical Ballistic Shards
	local shardCount = math.clamp(math.floor(o.shardCount or 20), 4, 48)
	local shards: { ShardSpec } = {}
	for i = 1, shardCount do
		local theta = rng:NextNumber(0, math.pi * 2)
		local radial = (tanU * math.cos(theta) + tanV * math.sin(theta)).Unit
		local p0 = hitPos + radial * rng:NextNumber(0.2, radius * 0.65) + n * 0.35
		local v0 = n * rng:NextNumber(13, 28)
			+ radial * rng:NextNumber(7, 21)
			+ Vector3.new(0, rng:NextNumber(3, 12), 0)
		local sz = Vector3.new(
			rng:NextNumber(0.26, 0.72),
			rng:NextNumber(0.20, 0.52),
			rng:NextNumber(0.28, 0.76)
		)
		local rot0 = CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28))
		local angVel = Vector3.new(rng:NextNumber(-11, 11), rng:NextNumber(-11, 11), rng:NextNumber(-11, 11))

		local shard = makeVfxPart("DebrisShard_" .. tostring(i), model, Enum.PartType.Block, rockMat)
		shard.Color = rockColor
		shard.Size = sz
		shard.CastShadow = true
		table.insert(shards, {
			part = shard,
			p0 = p0,
			v0 = v0,
			rot0 = rot0,
			angVel = angVel,
			size = sz,
			halfH = sz.Y * 0.5,
		})
	end

	-- Shockwave Ring (2 hollow curved Beam halves)
	local shockColor = o.shockColor or Color3.fromRGB(235, 240, 255)
	local shockAtt0A = Instance.new("Attachment")
	shockAtt0A.Parent = anchor
	local shockAtt1A = Instance.new("Attachment")
	shockAtt1A.Parent = anchor
	local shockAtt0B = Instance.new("Attachment")
	shockAtt0B.Parent = anchor
	local shockAtt1B = Instance.new("Attachment")
	shockAtt1B.Parent = anchor

	local function makeShockBeam(name: string, a0: Attachment, a1: Attachment): Beam
		local b = Instance.new("Beam")
		b.Name = name
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.FaceCamera = false
		b.LightEmission = 0.85
		b.LightInfluence = 0
		b.Segments = 14
		b.Color = ColorSequence.new(shockColor)
		b.Enabled = false
		b.Parent = anchor
		return b
	end

	local shockBeamA = makeShockBeam("ShockRingA", shockAtt0A, shockAtt1A)
	local shockBeamB = makeShockBeam("ShockRingB", shockAtt0B, shockAtt1B)

	local handle: WallImpactHandle = {
		model = model,
		hitPos = hitPos,
		hitNormal = n,
		tanU = tanU,
		tanV = tanV,
		floorY = resolvedFloorY,
		gravity = o.gravity or 52.0,
		rimPersist = if o.rimPersist == nil then true else o.rimPersist,
		rimRocks = rimRocks,
		shards = shards,
		shockAtt0A = shockAtt0A,
		shockAtt1A = shockAtt1A,
		shockAtt0B = shockAtt0B,
		shockAtt1B = shockAtt1B,
		shockBeamA = shockBeamA,
		shockBeamB = shockBeamB,
		destroy = function(self: WallImpactHandle)
			if self.model.Parent then
				self.model:Destroy()
			end
		end,
	}

	return handle
end

-- Positive root t > 0 where p0.Y + v0.Y * t - 0.5 * g * t^2 == targetY
local function solveFloorImpactTime(y0: number, vy0: number, g: number, targetY: number): number?
	local a = 0.5 * g
	local b = -vy0
	local c = targetY - y0
	local disc = b * b - 4 * a * c
	if disc < 0 then
		return nil
	end
	local sqrtD = math.sqrt(disc)
	local t1 = (-b - sqrtD) / (2 * a)
	local t2 = (-b + sqrtD) / (2 * a)
	if t1 > 1e-4 then
		return t1
	elseif t2 > 1e-4 then
		return t2
	end
	return nil
end

function VFX.evalWallImpact(handle: WallImpactHandle, actionT: number, triggerT: number)
	local dt = actionT - triggerT
	if dt < 0 then
		for _, r in ipairs(handle.rimRocks) do
			r.part.Transparency = 1
		end
		for _, s in ipairs(handle.shards) do
			s.part.Transparency = 1
		end
		handle.shockBeamA.Enabled = false
		handle.shockBeamB.Enabled = false
		return
	end

	-- 1. Crater Rim Ring pop-out (easeOutBack over 0.08s)
	local rimU = math.clamp(dt / 0.08, 0, 1)
	local rimAlpha = easeOutBack(rimU)
	local rimTrans = if handle.rimPersist
		then 0
		else math.clamp((dt - 2.4) / 0.6, 0, 1)
	for _, r in ipairs(handle.rimRocks) do
		r.part.CFrame = r.retractedCF:Lerp(r.targetCF, rimAlpha)
		r.part.Transparency = rimTrans
	end

	-- 2. Shockwave Ring (0..0.28s)
	local shockDur = 0.28
	if dt <= shockDur then
		local su = dt / shockDur
		local rad = 0.5 + 5.6 * easeOutCubic(su)
		local k = (4 / 3) * rad
		local pLeft = handle.hitPos - handle.tanU * rad + handle.hitNormal * 0.12
		local pRight = handle.hitPos + handle.tanU * rad + handle.hitNormal * 0.12
		local w = math.max(0.05, 0.55 * (1 - su))
		local trans = math.clamp(0.15 + 0.85 * su, 0, 1)

		handle.shockAtt0A.WorldCFrame = CFrame.fromMatrix(pLeft, handle.tanV, handle.hitNormal)
		handle.shockAtt1A.WorldCFrame = CFrame.fromMatrix(pRight, -handle.tanV, handle.hitNormal)
		handle.shockBeamA.CurveSize0 = k
		handle.shockBeamA.CurveSize1 = k
		handle.shockBeamA.Width0 = w
		handle.shockBeamA.Width1 = w
		handle.shockBeamA.Transparency = NumberSequence.new(trans)
		handle.shockBeamA.Enabled = true

		handle.shockAtt0B.WorldCFrame = CFrame.fromMatrix(pRight, -handle.tanV, handle.hitNormal)
		handle.shockAtt1B.WorldCFrame = CFrame.fromMatrix(pLeft, handle.tanV, handle.hitNormal)
		handle.shockBeamB.CurveSize0 = k
		handle.shockBeamB.CurveSize1 = k
		handle.shockBeamB.Width0 = w
		handle.shockBeamB.Width1 = w
		handle.shockBeamB.Transparency = NumberSequence.new(trans)
		handle.shockBeamB.Enabled = true
	else
		handle.shockBeamA.Enabled = false
		handle.shockBeamB.Enabled = false
	end

	-- 3. Analytical Ballistic Shards with Single-Bounce Floor Clamp
	local g = handle.gravity
	local shardLife = 1.9
	local shardTrans = if dt <= shardLife then math.clamp((dt - 1.35) / 0.55, 0, 1) else 1
	for _, s in ipairs(handle.shards) do
		if dt > shardLife then
			s.part.Transparency = 1
		else
			local minY = handle.floorY + s.halfH
			local tHit = solveFloorImpactTime(s.p0.Y, s.v0.Y, g, minY)
			local pos: Vector3
			local rot: CFrame
			if tHit and dt > tHit then
				local pHit = s.p0 + s.v0 * tHit + Vector3.new(0, -0.5 * g * tHit * tHit, 0)
				pHit = Vector3.new(pHit.X, minY, pHit.Z)
				local vyBefore = s.v0.Y - g * tHit
				local vBounce = Vector3.new(s.v0.X * 0.62, math.abs(vyBefore) * 0.35, s.v0.Z * 0.62)
				local tb = dt - tHit
				local pAfter = pHit + vBounce * tb + Vector3.new(0, -0.5 * g * tb * tb, 0)
				pos = Vector3.new(pAfter.X, math.max(minY, pAfter.Y), pAfter.Z)
				local spinT = tHit + math.min(tb, 0.35) * 0.45
				rot = s.rot0 * CFrame.Angles(s.angVel.X * spinT, s.angVel.Y * spinT, s.angVel.Z * spinT)
			else
				local pFree = s.p0 + s.v0 * dt + Vector3.new(0, -0.5 * g * dt * dt, 0)
				pos = Vector3.new(pFree.X, math.max(minY, pFree.Y), pFree.Z)
				rot = s.rot0 * CFrame.Angles(s.angVel.X * dt, s.angVel.Y * dt, s.angVel.Z * dt)
			end
			s.part.CFrame = rot + pos
			s.part.Transparency = shardTrans
		end
	end
end

-- ============================================================================
-- 5. Procedural 28-Ray Tapered Radial Manga Speedlines (90-Roll & 9:16 Safe)
-- ============================================================================
export type SafeRectResult = {
	xBottom: number,
	xTop: number,
	visFrac: number,
	uprightWidthPx: number,
}

export type SpeedlineRay = {
	pivot: Frame,
	ray: Frame,
	baseAngleDeg: number,
	innerBias: number,
	thickScale: number,
}

export type RadialSpeedlinesHandle = {
	gui: ScreenGui,
	clipFrame: Frame,
	portraitRoot: Frame,
	rays: { SpeedlineRay },
	getSafeRect: (viewportSize: Vector2?) -> SafeRectResult,
	destroy: (self: RadialSpeedlinesHandle) -> (),
}

local RAY_COUNT = 28

function VFX.createRadialSpeedlines(
	playerGui: Instance,
	get9x16SafeRectFn: ((viewportSize: Vector2?) -> SafeRectResult)?
): RadialSpeedlinesHandle
	local existing = playerGui:FindFirstChild("CombatSpeedlinesGui")
	if existing then
		existing:Destroy()
	end

	local getSafeRect = get9x16SafeRectFn or defaultGet9x16SafeRect

	local gui = Instance.new("ScreenGui")
	gui.Name = "CombatSpeedlinesGui"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 45
	gui.Enabled = false
	gui.Parent = playerGui

	local clipFrame = Instance.new("Frame")
	clipFrame.Name = "Safe9x16Clip"
	clipFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	clipFrame.Position = UDim2.fromScale(0.5, 0.5)
	clipFrame.Size = UDim2.fromScale(1, 1)
	clipFrame.BackgroundTransparency = 1
	clipFrame.BorderSizePixel = 0
	clipFrame.ClipsDescendants = true
	clipFrame.Parent = gui

	local portraitRoot = Instance.new("Frame")
	portraitRoot.Name = "SpeedlinesPortraitRoot"
	portraitRoot.AnchorPoint = Vector2.new(0.5, 0.5)
	portraitRoot.Position = UDim2.fromScale(0.5, 0.5)
	portraitRoot.Size = UDim2.fromOffset(720, 1280)
	portraitRoot.Rotation = 90
	portraitRoot.BackgroundTransparency = 1
	portraitRoot.BorderSizePixel = 0
	portraitRoot.Parent = clipFrame

	local rays: { SpeedlineRay } = {}
	for i = 1, RAY_COUNT do
		local baseAngleDeg = ((i - 1) / RAY_COUNT) * 360 + math.noise(i * 1.37, 0.5, 3.1) * 5.0
		local pivot = Instance.new("Frame")
		pivot.Name = "RayPivot_" .. tostring(i)
		pivot.AnchorPoint = Vector2.new(0.5, 0.5)
		pivot.Position = UDim2.fromScale(0.5, 0.5)
		pivot.Size = UDim2.fromOffset(0, 0)
		pivot.Rotation = baseAngleDeg
		pivot.BackgroundTransparency = 1
		pivot.BorderSizePixel = 0
		pivot.Parent = portraitRoot

		local ray = Instance.new("Frame")
		ray.Name = "Ray_" .. tostring(i)
		ray.AnchorPoint = Vector2.new(0, 0.5)
		ray.Position = UDim2.fromOffset(220, 0)
		ray.Size = UDim2.fromOffset(600, 4)
		ray.BackgroundColor3 = Color3.new(1, 1, 1)
		ray.BackgroundTransparency = 0
		ray.BorderSizePixel = 0
		ray.Parent = pivot

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = ray

		-- Tapered alpha gradient: transparent inner needle tip -> crisp outer streak
		local grad = Instance.new("UIGradient")
		grad.Rotation = 0
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0.0, 1.0),
			NumberSequenceKeypoint.new(0.28, 0.35),
			NumberSequenceKeypoint.new(0.65, 0.05),
			NumberSequenceKeypoint.new(1.0, 0.0),
		})
		grad.Parent = ray

		table.insert(rays, {
			pivot = pivot,
			ray = ray,
			baseAngleDeg = baseAngleDeg,
			innerBias = 0.22 + 0.08 * math.abs(math.noise(i * 2.1, 1.7, 4.9)),
			thickScale = 0.75 + 0.55 * math.abs(math.noise(i * 3.3, 2.9, 9.1)),
		})
	end

	local handle: RadialSpeedlinesHandle = {
		gui = gui,
		clipFrame = clipFrame,
		portraitRoot = portraitRoot,
		rays = rays,
		getSafeRect = getSafeRect,
		destroy = function(self: RadialSpeedlinesHandle)
			if self.gui.Parent then
				self.gui:Destroy()
			end
		end,
	}

	return handle
end

function VFX.evalRadialSpeedlines(
	handle: RadialSpeedlinesHandle,
	filmT: number,
	intensity: number,
	colorOverride: Color3?
)
	local clamped = math.clamp(intensity, 0, 1)
	if clamped <= 0.01 then
		handle.gui.Enabled = false
		return
	end
	handle.gui.Enabled = true

	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local vpX = if vp.X > 1 then vp.X else 1280
	local vpY = if vp.Y > 1 then vp.Y else 720
	local rect = handle.getSafeRect(vp)

	local safeW = rect.visFrac * vpX
	local safeH = rect.uprightWidthPx
	handle.clipFrame.Size = UDim2.fromScale(rect.visFrac, 1)
	-- Under Rotation=90: local X spans portrait width (safeH), local Y spans portrait height (safeW)
	handle.portraitRoot.Size = UDim2.fromOffset(safeH, safeW)

	local halfW = math.max(100, safeH * 0.5)
	local halfH = math.max(100, safeW * 0.5)
	local rayColor = colorOverride or Color3.new(1, 1, 1)

	for i, entry in ipairs(handle.rays) do
		local n = math.noise(filmT * 24, i, 7.3) -- [-1, 1] deterministic 24Hz manga flicker
		local angleDeg = entry.baseAngleDeg + n * 1.4
		local angleRad = math.rad(angleDeg)
		local edgeR = 1 / math.max(math.abs(math.cos(angleRad)) / halfW, math.abs(math.sin(angleRad)) / halfH)
		local innerFrac = math.clamp((entry.innerBias * 2.1) + (1 - clamped) * 0.32 + n * 0.09, 0.32, 0.92)
		local innerR = edgeR * innerFrac
		local rayLen = math.max(24, edgeR * 1.15 - innerR)
		local thick = math.max(1.5, (2.2 + clamped * 4.2) * entry.thickScale * (0.7 + 0.35 * n))
		local visStrength = clamped * math.clamp(0.65 + 0.55 * n, 0.1, 1.0)

		entry.pivot.Rotation = angleDeg
		entry.ray.Position = UDim2.fromOffset(innerR, 0)
		entry.ray.Size = UDim2.fromOffset(rayLen, thick)
		entry.ray.BackgroundColor3 = rayColor
		entry.ray.BackgroundTransparency = math.clamp(1 - visStrength, 0.04, 1)
	end
end

return VFX
