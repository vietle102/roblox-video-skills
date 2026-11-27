--!strict
-- GneefFutureLighting.luau
-- Combines best-in-class lighting & atmospheric VFX from:
--   1. @Gneef forensic analysis (Future shadow-casting window SpotLights + ParticleEmitters + Beams)
--   2. 04-Zubairxuba/Kit.lua (K.LOOKS mood blending, CamFill face bounce light, Bloom threshold >= 2.0 skin guard)
--   3. 09-SimplyAzan (Golden-hour ClockTime 16.3, ShadowSoftness 0.05, layered horizon atmosphere)
--   4. 02-HitanshG07/roblox_look.luau (EditQualityLevel 21, single post-FX hygiene, snow glare guard)

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local M = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Presets calibrated so faces NEVER turn muddy on mobile while shadows stay razor-sharp in Future mode.
-- Bloom Threshold >= 2.0 ensures neon/lamps glow while character skin never blows out.
M.PRESETS = {
	day = {
		clock = 13.4, lat = 28, bright = 3.2, exp = 0.12, soft = 0.06,
		amb = rgb(102, 102, 112), out = rgb(138, 138, 150),
		atm = { density = 0.20, haze = 0.25, glare = 0.0, color = rgb(205, 222, 245), decay = rgb(160, 180, 212) },
		cc  = { contrast = 0.12, sat = 0.18, lift = 0.02, tint = rgb(255, 252, 248) },
		bloom = { intensity = 0.10, size = 24, threshold = 2.6 },
		rays = 0.05, clouds = 0.45, camFill = 0.25,
	},
	golden_azan = {
		clock = 16.3, lat = 30, bright = 3.2, exp = 0.18, soft = 0.05,
		amb = rgb(118, 102, 98), out = rgb(168, 142, 132),
		atm = { density = 0.24, haze = 0.85, glare = 0.20, color = rgb(255, 214, 172), decay = rgb(188, 140, 118) },
		cc  = { contrast = 0.14, sat = 0.20, lift = 0.03, tint = rgb(255, 244, 232) },
		bloom = { intensity = 0.28, size = 24, threshold = 2.1 },
		rays = 0.18, clouds = 0.40, camFill = 0.40,
	},
	gneef_night_horror = {
		-- Deep blue cinematic night (@Gneef "Never Be Caught Awake At Night"):
		-- Low global moon brightness so window SpotLights & street PointLights cast dramatic Future shadows!
		clock = 20.6, lat = 28, bright = 1.45, exp = -0.18, soft = 0.18,
		amb = rgb(68, 74, 112), out = rgb(86, 96, 144),
		atm = { density = 0.28, haze = 0.65, glare = 0.0, color = rgb(54, 64, 118), decay = rgb(24, 28, 62) },
		cc  = { contrast = 0.16, sat = 0.12, lift = 0.03, tint = rgb(232, 238, 255) },
		bloom = { intensity = 0.30, size = 26, threshold = 2.05 },
		rays = 0.0, clouds = 0.0, camFill = 0.72,
	},
	warm_interior = {
		clock = 15.0, lat = 28, bright = 1.6, exp = -0.15, soft = 0.15,
		amb = rgb(98, 90, 84), out = rgb(98, 90, 84),
		atm = { density = 0.0, haze = 0.0, glare = 0.0, color = rgb(255, 245, 235), decay = rgb(200, 185, 175) },
		cc  = { contrast = 0.10, sat = 0.14, lift = 0.02, tint = rgb(255, 246, 236) },
		bloom = { intensity = 0.06, size = 20, threshold = 2.8 },
		rays = 0.0, clouds = 0.0, camFill = 0.35,
	},
	snow_glare_safe = {
		-- HitanshG07 Story 003 guard: prevents snow & white shirts from blowing out
		clock = 16.8, lat = 32, bright = 2.1, exp = -0.35, soft = 0.18,
		amb = rgb(116, 122, 154), out = rgb(138, 148, 186),
		atm = { density = 0.28, haze = 1.0, glare = 0.0, color = rgb(176, 188, 222), decay = rgb(110, 120, 164) },
		cc  = { contrast = 0.12, sat = 0.10, lift = 0.0, tint = rgb(238, 242, 255) },
		bloom = { intensity = 0.12, size = 22, threshold = 2.5 },
		rays = 0.0, clouds = 0.25, camFill = 0.55,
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

-- 1. Enforce Studio Level 21 + Future/Realistic Lighting + Anti-Aliasing (DOF forced OFF per laSenu)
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
	Lighting.EnvironmentDiffuseScale = 1.0
	Lighting.EnvironmentSpecularScale = 0.85

	-- Disable any stray DepthOfFieldEffect (switches off Studio anti-aliasing and blurs foreground rigs)
	for _, fx in ipairs(Lighting:GetChildren()) do
		if fx:IsA("DepthOfFieldEffect") then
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
		Lighting:SetAttribute("CamFillBrightness", P.camFill)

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
	task.spawn(function()
		local t0 = os.clock()
		while activeToken == token do
			local u = math.clamp((os.clock() - t0) / blendSeconds, 0, 1)
			local k = u * u * (3 - 2 * u)
			Lighting.ClockTime = c0 + (P.clock - c0) * k
			Lighting.Brightness = b0 + (P.bright - b0) * k
			Lighting.ExposureCompensation = e0 + (P.exp - e0) * k
			Lighting.ShadowSoftness = s0 + (P.soft - s0) * k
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
	light.Brightness = o.brightness or 2.4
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
	light.Brightness = o.brightness or 1.6
	light.Range = o.range or 22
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
