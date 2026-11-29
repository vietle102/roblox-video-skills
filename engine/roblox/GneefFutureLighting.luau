--!strict
-- GneefFutureLighting.luau (v1.3.0 — Calibrated Realistic HDR/ACES Presets, Interior Wrap, Controlled Bokeh DOF & Selective Monochrome)
-- Combines best-in-class lighting & atmospheric VFX calibrated against cinema 15fps/8fps reference:
--   1. @Gneef forensic analysis (Future shadow-casting window SpotLights + ParticleEmitters + Beams)
--   2. Safe ACES highlight headroom (day Brightness <= 2.35, Negative Exp, Off-Axis CamFill = 0 in daylight)
--   3. Dedicated `interior_dramatic` (1-sided window light/shadow wrap) & `blue_time_freeze` (Selective Monochrome World)
--   4. Controlled subject-locked DepthOfFieldEffect helper for warm background bokeh without blurring hero

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local M = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Presets calibrated for Enum.LightingStyle.Realistic HDR/ACES tonemapping:
--   * Daylight keeps albedo headroom so stone paths and light shirts never clip #FFFFFF.
--   * Interiors suppress outdoor sky bleed (`envDiffuse <= 0.45`, `bright <= 0.95`) so window SpotLights carve 3D wrap.
--   * Night preserves slate-blue shadow detail (`haze <= 0.65`) so dark coats stay legible and lamps glow warmly.
M.PRESETS = {
	day = {
		clock = 15.6, lat = 28, bright = 2.15, exp = -0.10, soft = 0.08, envDiffuse = 0.85,
		amb = rgb(82, 86, 102), out = rgb(104, 112, 130),
		atm = { density = 0.20, haze = 0.28, glare = 0.0, color = rgb(202, 220, 244), decay = rgb(156, 176, 208) },
		cc  = { contrast = 0.08, sat = 0.12, lift = 0.0, tint = rgb(255, 250, 245) },
		bloom = { intensity = 0.08, size = 20, threshold = 2.8 },
		rays = 0.04, clouds = 0.45, camFill = 0.0,
	},
	golden_azan = {
		clock = 16.5, lat = 30, bright = 2.35, exp = -0.05, soft = 0.06, envDiffuse = 0.90,
		amb = rgb(94, 84, 86), out = rgb(134, 112, 108),
		atm = { density = 0.22, haze = 0.65, glare = 0.12, color = rgb(255, 214, 172), decay = rgb(188, 140, 118) },
		cc  = { contrast = 0.10, sat = 0.14, lift = 0.0, tint = rgb(255, 244, 232) },
		bloom = { intensity = 0.18, size = 22, threshold = 2.4 },
		rays = 0.12, clouds = 0.40, camFill = 0.12,
	},
	interior_dramatic = {
		-- Dedicated classroom/hall/courtroom interior preset: blocks ceiling sun bleed so 1-sided window spots sculpt faces!
		clock = 15.2, lat = 28, bright = 0.75, exp = -0.06, soft = 0.14, envDiffuse = 0.45,
		amb = rgb(72, 68, 74), out = rgb(62, 60, 68),
		atm = { density = 0.06, haze = 0.12, glare = 0.0, color = rgb(230, 224, 218), decay = rgb(170, 162, 154) },
		cc  = { contrast = 0.10, sat = 0.10, lift = 0.0, tint = rgb(255, 246, 236) },
		bloom = { intensity = 0.10, size = 20, threshold = 2.5 },
		rays = 0.0, clouds = 0.0, camFill = 0.15,
	},
	gneef_night_horror = {
		-- Deep blue cinematic night (@Gneef): crisp lamp & window highlights + legible dark fabrics (no mud haze)
		clock = 20.6, lat = 28, bright = 1.35, exp = -0.08, soft = 0.16, envDiffuse = 0.75,
		amb = rgb(62, 70, 106), out = rgb(80, 92, 138),
		atm = { density = 0.24, haze = 0.65, glare = 0.0, color = rgb(54, 66, 118), decay = rgb(24, 30, 64) },
		cc  = { contrast = 0.14, sat = 0.10, lift = 0.01, tint = rgb(232, 238, 255) },
		bloom = { intensity = 0.22, size = 24, threshold = 2.25 },
		rays = 0.0, clouds = 0.0, camFill = 0.45,
	},
	warm_interior = {
		-- Evening/night cozy interior (ClockTime 19.2 prevents noon sun flooding open camera wall!)
		clock = 19.2, lat = 28, bright = 0.85, exp = -0.08, soft = 0.16, envDiffuse = 0.42,
		amb = rgb(76, 68, 64), out = rgb(68, 62, 58),
		atm = { density = 0.04, haze = 0.08, glare = 0.0, color = rgb(240, 222, 204), decay = rgb(168, 150, 136) },
		cc  = { contrast = 0.10, sat = 0.12, lift = 0.0, tint = rgb(255, 242, 228) },
		bloom = { intensity = 0.08, size = 20, threshold = 2.7 },
		rays = 0.0, clouds = 0.0, camFill = 0.18,
	},
	blue_time_freeze = {
		-- True cold monochrome time-stop atmosphere (negative saturation -0.78). Pair with setSelectiveMonochromeWorld!
		clock = 15.0, lat = 28, bright = 1.05, exp = -0.06, soft = 0.16, envDiffuse = 0.55,
		amb = rgb(78, 92, 114), out = rgb(88, 104, 130),
		atm = { density = 0.26, haze = 0.55, glare = 0.0, color = rgb(148, 174, 210), decay = rgb(74, 96, 134) },
		cc  = { contrast = 0.16, sat = -0.78, lift = -0.02, tint = rgb(198, 222, 255) },
		bloom = { intensity = 0.14, size = 20, threshold = 2.35 },
		rays = 0.0, clouds = 0.0, camFill = 0.12,
	},
	snow_glare_safe = {
		-- Prevent snow & bright coats from clipping
		clock = 16.8, lat = 32, bright = 2.0, exp = -0.35, soft = 0.18, envDiffuse = 0.80,
		amb = rgb(104, 112, 142), out = rgb(126, 136, 172),
		atm = { density = 0.26, haze = 0.90, glare = 0.0, color = rgb(176, 188, 222), decay = rgb(110, 120, 164) },
		cc  = { contrast = 0.10, sat = 0.08, lift = 0.0, tint = rgb(238, 242, 255) },
		bloom = { intensity = 0.10, size = 22, threshold = 2.6 },
		rays = 0.0, clouds = 0.25, camFill = 0.35,
	},
}

local function ensureSingle<T>(className: string, name: string): any
	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA(className) and child.Name ~= name then
			child:Destroy()
		end
	end
	local inst = Lighting:FindFirstChild(name)
	if inst and not inst:IsA(className) then
		inst:Destroy()
		inst = nil
	end
	if not inst then
		inst = Instance.new(className)
		inst.Name = name
		inst.Parent = Lighting
	end
	return inst
end

-- 1. Enforce Studio Level 21 + Future/Realistic Lighting + PostFX Hygiene
function M.initHygiene()
	pcall(function()
		settings().Rendering.EditQualityLevel = Enum.QualityLevel.Level21
	end)
	pcall(function()
		(Lighting :: any).Technology = Enum.Technology.Future
	end)
	pcall(function()
		(Lighting :: any).LightingStyle = Enum.LightingStyle.Realistic
	end)
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0.85
	Lighting.EnvironmentSpecularScale = 0.12

	-- Disable stray DepthOfFieldEffects; keep single managed `GneefDOF` (toggled via setControlledDOF)
	for _, fx in ipairs(Lighting:GetChildren()) do
		if fx:IsA("DepthOfFieldEffect") and fx.Name ~= "GneefDOF" then
			fx.Enabled = false
		end
	end

	ensureSingle("Sky", "GneefSky")
	ensureSingle("Atmosphere", "GneefAtmosphere")
	ensureSingle("ColorCorrectionEffect", "GneefGrade")
	ensureSingle("BloomEffect", "GneefBloom")
	ensureSingle("SunRaysEffect", "GneefSunRays")
end

-- 2. Apply or smoothly blend to a preset
local activeToken = 0
function M.apply(presetName: string, blendSeconds: number?)
	local P = M.PRESETS[presetName]
	assert(P, "Unknown lighting preset: " .. tostring(presetName))
	M.initHygiene()
	activeToken += 1
	local token = activeToken

	local atm = Lighting:FindFirstChild("GneefAtmosphere") :: Atmosphere
	local cc = Lighting:FindFirstChild("GneefGrade") :: ColorCorrectionEffect
	local bloom = Lighting:FindFirstChild("GneefBloom") :: BloomEffect
	local rays = Lighting:FindFirstChild("GneefSunRays") :: SunRaysEffect
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds", workspace.Terrain)

	local function snap()
		Lighting.ClockTime = P.clock
		Lighting.GeographicLatitude = P.lat
		Lighting.Brightness = P.bright
		Lighting.ExposureCompensation = P.exp
		Lighting.ShadowSoftness = P.soft
		Lighting.Ambient = P.amb
		Lighting.OutdoorAmbient = P.out
		Lighting.EnvironmentDiffuseScale = P.envDiffuse or 0.85
		Lighting:SetAttribute("CamFillBrightness", P.camFill)
		Lighting:SetAttribute("ActivePreset", presetName)

		atm.Density = P.atm.density
		atm.Offset = 0.15
		atm.Haze = P.atm.haze
		atm.Glare = P.atm.glare
		atm.Color = P.atm.color
		atm.Decay = P.atm.decay

		cc.Enabled = true
		cc.Contrast = P.cc.contrast
		cc.Saturation = P.cc.sat
		cc.Brightness = P.cc.lift
		cc.TintColor = P.cc.tint

		bloom.Enabled = true
		bloom.Intensity = P.bloom.intensity
		bloom.Size = P.bloom.size
		bloom.Threshold = P.bloom.threshold

		rays.Enabled = P.rays > 0
		rays.Intensity = P.rays
		rays.Spread = 0.65

		clouds.Enabled = P.clouds > 0
		clouds.Cover = P.clouds
		clouds.Density = 0.7
	end

	if not blendSeconds or blendSeconds <= 0 then
		snap()
		return
	end

	local c0, b0, e0, s0 = Lighting.ClockTime, Lighting.Brightness, Lighting.ExposureCompensation, Lighting.ShadowSoftness
	local amb0, out0 = Lighting.Ambient, Lighting.OutdoorAmbient
	local ed0 = Lighting.EnvironmentDiffuseScale
	local ed1 = P.envDiffuse or 0.85
	task.spawn(function()
		local t0 = os.clock()
		while activeToken == token do
			local u = math.clamp((os.clock() - t0) / blendSeconds, 0, 1)
			local k = u * u * (3 - 2 * u)
			Lighting.ClockTime = c0 + (P.clock - c0) * k
			Lighting.Brightness = b0 + (P.bright - b0) * k
			Lighting.ExposureCompensation = e0 + (P.exp - e0) * k
			Lighting.ShadowSoftness = s0 + (P.soft - s0) * k
			Lighting.EnvironmentDiffuseScale = ed0 + (ed1 - ed0) * k
			Lighting.Ambient = amb0:Lerp(P.amb, k)
			Lighting.OutdoorAmbient = out0:Lerp(P.out, k)
			if u >= 1 then
				snap()
				break
			end
			RunService.Heartbeat:Wait()
		end
	end)
end

-- Subject-locked subtle DepthOfField for warm distant lamp/window bokeh without blurring foreground heroes
function M.setControlledDOF(enabled: boolean, focusDistance: number?, inFocusRadius: number?, farIntensity: number?, nearIntensity: number?)
	local dof = Lighting:FindFirstChild("GneefDOF") :: DepthOfFieldEffect?
	if not enabled then
		if dof then dof.Enabled = false end
		return
	end
	if not dof then
		dof = Instance.new("DepthOfFieldEffect")
		dof.Name = "GneefDOF"
		dof.Parent = Lighting
	end
	dof.FocusDistance = math.max(1.5, focusDistance or 12)
	dof.InFocusRadius = math.max(4.0, inFocusRadius or 10)
	dof.FarIntensity = math.clamp(farIntensity or 0.18, 0, 0.45)
	dof.NearIntensity = math.clamp(nearIntensity or 0.0, 0, 0.25)
	dof.Enabled = true
end

-- Desaturates non-hero set geometry & frozen NPCs so ONLY Hero(es) stay full-color during time-freeze moments
local function toMonochromeColor(c: Color3): Color3
	local lum = 0.299 * c.R + 0.587 * c.G + 0.114 * c.B
	local r = math.clamp(lum * 0.86 + 0.04, 0, 1)
	local g = math.clamp(lum * 0.92 + 0.05, 0, 1)
	local b = math.clamp(lum * 1.04 + 0.09, 0, 1)
	return Color3.new(r, g, b)
end

function M.setSelectiveMonochromeWorld(enabled: boolean, containers: { Instance }, keepColorModels: { Instance }?)
	local exempt: { [Instance]: boolean } = {}
	if keepColorModels then
		for _, km in ipairs(keepColorModels) do
			exempt[km] = true
		end
	end
	local function isExempt(inst: Instance): boolean
		local cur: Instance? = inst
		while cur do
			if exempt[cur] then return true end
			cur = cur.Parent
		end
		return false
	end

	for _, root in ipairs(containers) do
		for _, d in ipairs(root:GetDescendants()) do
			if isExempt(d) then continue end
			if d:IsA("BasePart") and not d.Name:find("Eye") then
				if enabled then
					if d:GetAttribute("RbvOrigColor") == nil then
						d:SetAttribute("RbvOrigColor", d.Color)
					end
					local orig = d:GetAttribute("RbvOrigColor")
					if typeof(orig) == "Color3" then
						d.Color = toMonochromeColor(orig)
					end
				else
					local orig = d:GetAttribute("RbvOrigColor")
					if typeof(orig) == "Color3" then
						d.Color = orig
					end
				end
			elseif d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") then
				if enabled then
					if d:GetAttribute("RbvOrigTint") == nil then
						d:SetAttribute("RbvOrigTint", d.Color3)
					end
					local orig = d:GetAttribute("RbvOrigTint")
					if typeof(orig) == "Color3" then
						d.Color3 = toMonochromeColor(orig)
					end
				else
					local orig = d:GetAttribute("RbvOrigTint")
					if typeof(orig) == "Color3" then
						d.Color3 = orig
					end
				end
			end
		end
	end
end

-- Prevents thin streetlamp cages, window bars, or rain drops from stamping black X-crosshatch shadows across streets
function M.disableCageShadows(container: Instance, keywords: { string }?): number
	local keys = keywords or { "Cage", "Strut", "Bar", "Mullion", "Wire", "Drop", "Rain", "Rim" }
	local changed = 0
	for _, d in ipairs(container:GetDescendants()) do
		if d:IsA("BasePart") then
			for _, kw in ipairs(keys) do
				if d.Name:lower():find(kw:lower(), 1, true) then
					d.CastShadow = false
					changed += 1
					break
				end
			end
		end
	end
	return changed
end

-- Keeps floor/wall albedos safely below ACES clipping threshold (default max channel 210/255)
function M.clampSurfaceAlbedo(container: Instance, maxChannel255: number?): number
	local limit = (maxChannel255 or 210) / 255
	local fixed = 0
	for _, d in ipairs(container:GetDescendants()) do
		if d:IsA("BasePart") and d.Material ~= Enum.Material.Neon then
			local c = d.Color
			if c.R > limit or c.G > limit or c.B > limit then
				local scale = limit / math.max(c.R, c.G, c.B, 1e-4)
				d.Color = Color3.new(c.R * scale, c.G * scale, c.B * scale)
				fixed += 1
			end
		end
	end
	return fixed
end

-- Clean layered Fireball / Energy Orb VFX (small inner core <= 0.65 stud + layered ParticleEmitter + bounded PointLight <= 1.6)
-- Eliminates flat yellow plastic Neon balls and floor-blasting PointLight flares!
function M.createOrganicEnergyOrb(name: string, parent: Instance, opts: {
	coreColor: Color3?,
	midColor: Color3?,
	edgeColor: Color3?,
	lightColor: Color3?,
	coreRadius: number?,
	lightBrightness: number?,
	lightRange: number?,
}?): Model
	local o = opts or {}
	local radius = math.clamp(o.coreRadius or 0.55, 0.2, 0.75)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local core = Instance.new("Part")
	core.Name = "Core"
	core.Shape = Enum.PartType.Ball
	core.Material = Enum.Material.Neon
	core.Size = Vector3.new(radius * 2, radius * 2, radius * 2)
	core.Color = o.coreColor or rgb(255, 224, 140)
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CastShadow = false
	core.Parent = model
	model.PrimaryPart = core

	local flame = Instance.new("ParticleEmitter")
	flame.Name = "FlameTongues"
	flame.Texture = "rbxasset://textures/particles/fire_main.dds"
	flame.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, o.coreColor or rgb(255, 232, 160)),
		ColorSequenceKeypoint.new(0.45, o.midColor or rgb(255, 132, 34)),
		ColorSequenceKeypoint.new(1.0, o.edgeColor or rgb(168, 32, 12)),
	})
	flame.LightEmission = 0.85
	flame.LightInfluence = 0.25
	flame.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, radius * 1.6),
		NumberSequenceKeypoint.new(0.6, radius * 2.2),
		NumberSequenceKeypoint.new(1.0, 0.15),
	})
	flame.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 0.15),
		NumberSequenceKeypoint.new(0.7, 0.35),
		NumberSequenceKeypoint.new(1.0, 1.0),
	})
	flame.Rate = 48
	flame.Lifetime = NumberRange.new(0.22, 0.42)
	flame.Speed = NumberRange.new(1.2, 3.2)
	flame.SpreadAngle = Vector2.new(180, 180)
	flame.Parent = core

	local light = Instance.new("PointLight")
	light.Name = "OrbLight"
	light.Color = o.lightColor or rgb(255, 148, 56)
	light.Brightness = math.clamp(o.lightBrightness or 1.45, 0.2, 1.6)
	light.Range = math.clamp(o.lightRange or 12, 4, 14)
	light.Shadows = true
	light.Parent = core

	return model
end

-- 3. @Gneef Signature Local Shadow-Casting Window / Street Lamps (Future ShadowMap)
-- Casts real mullions/bars/character silhouettes across walls & streets!
function M.addShadowSpotLight(parent: BasePart, opts: {
	face: Enum.NormalId?,
	color: Color3?,
	brightness: number?,
	range: number?,
	angle: number?,
}?)
	local o = opts or {}
	local light = parent:FindFirstChild("GneefSpot") :: SpotLight? or Instance.new("SpotLight")
	light.Name = "GneefSpot"
	light.Face = o.face or Enum.NormalId.Front
	light.Color = o.color or rgb(255, 208, 152)
	light.Brightness = o.brightness or 2.0
	light.Range = o.range or 32
	light.Angle = o.angle or 68
	light.Shadows = true -- Requires Future Lighting (enabled in Master_Gneef_Future_Baseplate.rbxlx)
	light.Parent = parent
	return light
end

function M.addPracticalPointLight(parent: BasePart, opts: {
	color: Color3?,
	brightness: number?,
	range: number?,
	shadows: boolean?,
}?)
	local o = opts or {}
	local light = parent:FindFirstChild("GneefPoint") :: PointLight? or Instance.new("PointLight")
	light.Name = "GneefPoint"
	light.Color = o.color or rgb(255, 198, 138)
	light.Brightness = math.clamp(o.brightness or 1.4, 0, 2.2)
	light.Range = o.range or 20
	light.Shadows = if o.shadows == nil then true else o.shadows
	light.Parent = parent
	return light
end

-- 4. Subtle Volumetric Light Shaft (Beam) & Atmospheric Dust / Music-Note Emitters (@Gneef Doll Scene)
function M.addLightShaftBeam(originCFrame: CFrame, endCFrame: CFrame, width0: number?, width1: number?, color: Color3?): Part
	local fxFolder = workspace:FindFirstChild("FX") or workspace
	local holder = Instance.new("Part")
	holder.Name = "LightShaftHolder"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CastShadow = false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.CFrame = originCFrame
	holder.Parent = fxFolder

	local a0 = Instance.new("Attachment", holder)
	local a1 = Instance.new("Attachment", holder)
	a1.WorldCFrame = endCFrame

	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Width0 = width0 or 2.5
	beam.Width1 = width1 or 7.5
	beam.FaceCamera = true
	beam.LightEmission = 0.65
	beam.LightInfluence = 0
	beam.Color = ColorSequence.new(color or rgb(255, 232, 190))
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 0.90),
		NumberSequenceKeypoint.new(0.3, 0.86),
		NumberSequenceKeypoint.new(1.0, 1.00),
	})
	beam.Parent = holder
	return holder
end

function M.attachFloatingMotes(targetPart: BasePart, textureId: string?, rate: number?): ParticleEmitter
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "AtmosphericMotes"
	pe.Texture = textureId or "rbxasset://textures/particles/sparkles_main.dds"
	pe.Rate = rate or 6
	pe.Lifetime = NumberRange.new(2.2, 3.8)
	pe.Speed = NumberRange.new(0.5, 1.4)
	pe.SpreadAngle = Vector2.new(35, 35)
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 0.0),
		NumberSequenceKeypoint.new(0.2, 0.22),
		NumberSequenceKeypoint.new(0.8, 0.18),
		NumberSequenceKeypoint.new(1.0, 0.0),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 1.0),
		NumberSequenceKeypoint.new(0.2, 0.35),
		NumberSequenceKeypoint.new(1.0, 1.0),
	})
	pe.LightEmission = 0.5
	pe.Parent = targetPart
	return pe
end

return M
