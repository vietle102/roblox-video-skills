--!strict
-- GneefFutureLighting.luau (v2.0.0 — Calibrated Realistic HDR/ACES Presets, Oklab Perceptual Timeline Blending, Impact Flashes, Crossed Volumetric Shafts, Abyss Pitch-Black & Foreground/Background Bokeh DOF)
-- Backwards-compatible with v1.3.0 while adding v2.0.0 deterministic cinema timeline APIs:
--   1. `abyss_pitch_black` preset calibrated for ACES/Future pitch-black caverns & voids
--   2. `lerpColorOklab(c0, c1, u)` perceptual Oklab color interpolation (zero muddy gray mid-blends)
--   3. `evalLightingTimeline(keys, evalT)` deterministic stateless lighting keyframe evaluator (no os.clock())
--   4. `triggerImpactFlash(pos, color, peakBrightness, decayRate, filmT, triggerT)` pooled shadow-casting PointLight
--   5. `addCrossedLightShaft(...)` & upgraded `addLightShaftBeam(...)` 3-plane crossed volumetric Beam cones
--   6. `setControlledDOF(...)` supporting foreground `nearIntensity` (0.25..0.38+) & both v1.3 and v2.0 signatures

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local M = {}

export type AtmosphereSpec = {
	density: number,
	haze: number,
	glare: number,
	color: Color3,
	decay: Color3,
}

export type ColorCorrectionSpec = {
	contrast: number,
	sat: number,
	lift: number,
	tint: Color3,
}

export type BloomSpec = {
	intensity: number,
	size: number,
	threshold: number,
}

export type LightingPreset = {
	clock: number,
	lat: number,
	bright: number,
	exp: number,
	soft: number,
	envDiffuse: number,
	envSpecular: number?,
	amb: Color3,
	out: Color3,
	atm: AtmosphereSpec,
	cc: ColorCorrectionSpec,
	bloom: BloomSpec,
	rays: number,
	clouds: number,
	camFill: number,
}

export type LightingKeyframe = {
	t: number,
	preset: string?,
	ease: string?, -- "smoothstep" (default) | "linear" | "easeInOutCubic" | "easeOutCubic" | "step"
	clock: number?,
	lat: number?,
	bright: number?,
	exp: number?,
	soft: number?,
	envDiffuse: number?,
	envSpecular: number?,
	amb: Color3?,
	out: Color3?,
	atm: {
		density: number?,
		haze: number?,
		glare: number?,
		color: Color3?,
		decay: Color3?,
	}?,
	cc: {
		contrast: number?,
		sat: number?,
		lift: number?,
		tint: Color3?,
	}?,
	bloom: {
		intensity: number?,
		size: number?,
		threshold: number?,
	}?,
	rays: number?,
	clouds: number?,
	camFill: number?,
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Presets calibrated for Enum.LightingStyle.Realistic HDR/ACES tonemapping:
--   * Daylight keeps albedo headroom so stone paths and light shirts never clip #FFFFFF.
--   * Interiors suppress outdoor sky bleed (`envDiffuse <= 0.45`, `bright <= 0.95`) so window SpotLights carve 3D wrap.
--   * Night preserves slate-blue shadow detail (`haze <= 0.65`) so dark coats stay legible and lamps glow warmly.
--   * Abyss Pitch-Black drops ambient/diffuse/sun to pure void so only practical lamps & emissives carve space.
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
	abyss_pitch_black = {
		-- True ACES/Future pitch-black cavern/abyss preset: practical oil lamps & Neon eyes carve pure void
		clock = 0.0, lat = 28, bright = 0.0, exp = -0.65, soft = 0.05, envDiffuse = 0.05, envSpecular = 0.0,
		amb = rgb(0, 0, 0), out = rgb(0, 0, 0),
		atm = { density = 0.35, haze = 1.8, glare = 0.0, color = rgb(2, 3, 6), decay = rgb(0, 0, 0) },
		cc  = { contrast = 0.16, sat = 0.08, lift = -0.02, tint = rgb(245, 245, 255) },
		bloom = { intensity = 0.35, size = 28, threshold = 1.6 },
		rays = 0.0, clouds = 0.0, camFill = 0.0,
	},
} :: { [string]: LightingPreset }

-- ============================================================================
-- Oklab Perceptual Color Interpolation (eliminates muddy gray mid-transitions)
-- ============================================================================
local function srgbToLinear(c: number): number
	return if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
end

local function linearToSrgb(c: number): number
	if c <= 0 then
		return 0
	end
	local v = if c <= 0.0031308 then 12.92 * c else 1.055 * (c ^ (1 / 2.4)) - 0.055
	return math.clamp(v, 0, 1)
end

local function cbrt(x: number): number
	return if x >= 0 then x ^ (1 / 3) else -((-x) ^ (1 / 3))
end

local function colorToOklab(c: Color3): (number, number, number)
	local r = srgbToLinear(math.clamp(c.R, 0, 1))
	local g = srgbToLinear(math.clamp(c.G, 0, 1))
	local b = srgbToLinear(math.clamp(c.B, 0, 1))

	local l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
	local m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
	local s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)

	local L = 0.2104542553 * l + 0.7936177850 * m + 0.0040720468 * s
	local a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
	local bk = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
	return L, a, bk
end

local function oklabToColor(L: number, a: number, bk: number): Color3
	local l_ = L + 0.3963377774 * a + 0.2158037573 * bk
	local m_ = L - 0.1055613458 * a - 0.0638541728 * bk
	local s_ = L - 0.0894841775 * a - 1.2914855480 * bk

	local l = l_ * l_ * l_
	local m = m_ * m_ * m_
	local s = s_ * s_ * s_

	local r =  4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
	local g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
	local b = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s

	return Color3.new(linearToSrgb(r), linearToSrgb(g), linearToSrgb(b))
end

function M.lerpColorOklab(c0: Color3, c1: Color3, u: number): Color3
	local alpha = math.clamp(u, 0, 1)
	if alpha <= 0 then
		return c0
	elseif alpha >= 1 then
		return c1
	end
	local L0, a0, b0 = colorToOklab(c0)
	local L1, a1, b1 = colorToOklab(c1)
	return oklabToColor(
		L0 + (L1 - L0) * alpha,
		a0 + (a1 - a0) * alpha,
		b0 + (b1 - b0) * alpha
	)
end

-- ============================================================================
-- Managed PostFX / Lighting Hygiene
-- ============================================================================
local function ensureSingle(className: string, name: string): any
	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA(className) and child.Name ~= name then
			-- Preserve external ImpactCC effects used by Camera90DegDirector Impact Frames
			if not (className == "ColorCorrectionEffect" and child.Name == "ImpactCC") then
				child:Destroy()
			end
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

local hygieneInitialized = false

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
	hygieneInitialized = true
end

local function ensureManagedFX(): (Atmosphere, ColorCorrectionEffect, BloomEffect, SunRaysEffect, Clouds)
	local atm = Lighting:FindFirstChild("GneefAtmosphere") :: Atmosphere?
	local cc = Lighting:FindFirstChild("GneefGrade") :: ColorCorrectionEffect?
	local bloom = Lighting:FindFirstChild("GneefBloom") :: BloomEffect?
	local rays = Lighting:FindFirstChild("GneefSunRays") :: SunRaysEffect?
	if not hygieneInitialized or not atm or not cc or not bloom or not rays then
		M.initHygiene()
		atm = Lighting:FindFirstChild("GneefAtmosphere") :: Atmosphere
		cc = Lighting:FindFirstChild("GneefGrade") :: ColorCorrectionEffect
		bloom = Lighting:FindFirstChild("GneefBloom") :: BloomEffect
		rays = Lighting:FindFirstChild("GneefSunRays") :: SunRaysEffect
	end
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if not clouds then
		clouds = Instance.new("Clouds")
		clouds.Parent = workspace.Terrain
	end
	return atm :: Atmosphere, cc :: ColorCorrectionEffect, bloom :: BloomEffect, rays :: SunRaysEffect, clouds :: Clouds
end

local function applySnapshot(P: LightingPreset, activeLabel: string?)
	local atm, cc, bloom, rays, clouds = ensureManagedFX()

	Lighting.ClockTime = P.clock
	Lighting.GeographicLatitude = P.lat
	Lighting.Brightness = P.bright
	Lighting.ExposureCompensation = P.exp
	Lighting.ShadowSoftness = P.soft
	Lighting.Ambient = P.amb
	Lighting.OutdoorAmbient = P.out
	Lighting.EnvironmentDiffuseScale = P.envDiffuse
	Lighting.EnvironmentSpecularScale = if P.envSpecular ~= nil then P.envSpecular else 0.12
	Lighting:SetAttribute("CamFillBrightness", P.camFill)
	if activeLabel then
		Lighting:SetAttribute("ActivePreset", activeLabel)
	end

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

	rays.Enabled = P.rays > 0.001
	rays.Intensity = P.rays
	rays.Spread = 0.65

	clouds.Enabled = P.clouds > 0.001
	clouds.Cover = P.clouds
	clouds.Density = 0.7
end

local function lerpNumber(a: number, b: number, u: number): number
	return a + (b - a) * u
end

local function lerpClockShortest(c0: number, c1: number, u: number): number
	local diff = ((c1 - c0 + 12) % 24) - 12
	return (c0 + diff * u) % 24
end

local function blendSnapshots(p0: LightingPreset, p1: LightingPreset, k: number): LightingPreset
	local spec0 = if p0.envSpecular ~= nil then p0.envSpecular else 0.12
	local spec1 = if p1.envSpecular ~= nil then p1.envSpecular else 0.12
	return {
		clock = lerpClockShortest(p0.clock, p1.clock, k),
		lat = lerpNumber(p0.lat, p1.lat, k),
		bright = lerpNumber(p0.bright, p1.bright, k),
		exp = lerpNumber(p0.exp, p1.exp, k),
		soft = lerpNumber(p0.soft, p1.soft, k),
		envDiffuse = lerpNumber(p0.envDiffuse, p1.envDiffuse, k),
		envSpecular = lerpNumber(spec0, spec1, k),
		amb = M.lerpColorOklab(p0.amb, p1.amb, k),
		out = M.lerpColorOklab(p0.out, p1.out, k),
		atm = {
			density = lerpNumber(p0.atm.density, p1.atm.density, k),
			haze = lerpNumber(p0.atm.haze, p1.atm.haze, k),
			glare = lerpNumber(p0.atm.glare, p1.atm.glare, k),
			color = M.lerpColorOklab(p0.atm.color, p1.atm.color, k),
			decay = M.lerpColorOklab(p0.atm.decay, p1.atm.decay, k),
		},
		cc = {
			contrast = lerpNumber(p0.cc.contrast, p1.cc.contrast, k),
			sat = lerpNumber(p0.cc.sat, p1.cc.sat, k),
			lift = lerpNumber(p0.cc.lift, p1.cc.lift, k),
			tint = M.lerpColorOklab(p0.cc.tint, p1.cc.tint, k),
		},
		bloom = {
			intensity = lerpNumber(p0.bloom.intensity, p1.bloom.intensity, k),
			size = lerpNumber(p0.bloom.size, p1.bloom.size, k),
			threshold = lerpNumber(p0.bloom.threshold, p1.bloom.threshold, k),
		},
		rays = lerpNumber(p0.rays, p1.rays, k),
		clouds = lerpNumber(p0.clouds, p1.clouds, k),
		camFill = lerpNumber(p0.camFill, p1.camFill, k),
	}
end

local function resolveKeyframeSnapshot(kf: LightingKeyframe, fallbackPreset: LightingPreset): LightingPreset
	local base: LightingPreset = fallbackPreset
	if kf.preset then
		local named = M.PRESETS[kf.preset]
		assert(named, "Unknown lighting preset in timeline: " .. tostring(kf.preset))
		base = named
	end
	local atmIn = kf.atm
	local ccIn = kf.cc
	local bloomIn = kf.bloom
	return {
		clock = if kf.clock ~= nil then kf.clock else base.clock,
		lat = if kf.lat ~= nil then kf.lat else base.lat,
		bright = if kf.bright ~= nil then kf.bright else base.bright,
		exp = if kf.exp ~= nil then kf.exp else base.exp,
		soft = if kf.soft ~= nil then kf.soft else base.soft,
		envDiffuse = if kf.envDiffuse ~= nil then kf.envDiffuse else base.envDiffuse,
		envSpecular = if kf.envSpecular ~= nil then kf.envSpecular else base.envSpecular,
		amb = kf.amb or base.amb,
		out = kf.out or base.out,
		atm = {
			density = if atmIn and atmIn.density ~= nil then atmIn.density else base.atm.density,
			haze = if atmIn and atmIn.haze ~= nil then atmIn.haze else base.atm.haze,
			glare = if atmIn and atmIn.glare ~= nil then atmIn.glare else base.atm.glare,
			color = (atmIn and atmIn.color) or base.atm.color,
			decay = (atmIn and atmIn.decay) or base.atm.decay,
		},
		cc = {
			contrast = if ccIn and ccIn.contrast ~= nil then ccIn.contrast else base.cc.contrast,
			sat = if ccIn and ccIn.sat ~= nil then ccIn.sat else base.cc.sat,
			lift = if ccIn and ccIn.lift ~= nil then ccIn.lift else base.cc.lift,
			tint = (ccIn and ccIn.tint) or base.cc.tint,
		},
		bloom = {
			intensity = if bloomIn and bloomIn.intensity ~= nil then bloomIn.intensity else base.bloom.intensity,
			size = if bloomIn and bloomIn.size ~= nil then bloomIn.size else base.bloom.size,
			threshold = if bloomIn and bloomIn.threshold ~= nil then bloomIn.threshold else base.bloom.threshold,
		},
		rays = if kf.rays ~= nil then kf.rays else base.rays,
		clouds = if kf.clouds ~= nil then kf.clouds else base.clouds,
		camFill = if kf.camFill ~= nil then kf.camFill else base.camFill,
	}
end

local function evalCurve(rawU: number, easeName: string?): number
	local u = math.clamp(rawU, 0, 1)
	if easeName == "linear" then
		return u
	elseif easeName == "step" then
		return if u >= 1 then 1 else 0
	elseif easeName == "easeInOutCubic" then
		return if u < 0.5 then 4 * u * u * u else 1 - ((-2 * u + 2) ^ 3) * 0.5
	elseif easeName == "easeOutCubic" then
		return 1 - ((1 - u) ^ 3)
	end
	return u * u * (3 - 2 * u)
end

-- 2. Apply or smoothly blend to a preset (backwards-compatible v1.3 API using Oklab)
local activeToken = 0
function M.apply(presetName: string, blendSeconds: number?)
	local P = M.PRESETS[presetName]
	assert(P, "Unknown lighting preset: " .. tostring(presetName))
	M.initHygiene()
	activeToken += 1
	local token = activeToken

	local atm, cc, bloom, rays, clouds = ensureManagedFX()
	if not blendSeconds or blendSeconds <= 0 then
		applySnapshot(P, presetName)
		return
	end

	local startSnap: LightingPreset = {
		clock = Lighting.ClockTime,
		lat = Lighting.GeographicLatitude,
		bright = Lighting.Brightness,
		exp = Lighting.ExposureCompensation,
		soft = Lighting.ShadowSoftness,
		envDiffuse = Lighting.EnvironmentDiffuseScale,
		envSpecular = Lighting.EnvironmentSpecularScale,
		amb = Lighting.Ambient,
		out = Lighting.OutdoorAmbient,
		atm = {
			density = atm.Density,
			haze = atm.Haze,
			glare = atm.Glare,
			color = atm.Color,
			decay = atm.Decay,
		},
		cc = {
			contrast = cc.Contrast,
			sat = cc.Saturation,
			lift = cc.Brightness,
			tint = cc.TintColor,
		},
		bloom = {
			intensity = bloom.Intensity,
			size = bloom.Size,
			threshold = bloom.Threshold,
		},
		rays = if rays.Enabled then rays.Intensity else 0,
		clouds = if clouds.Enabled then clouds.Cover else 0,
		camFill = (function(): number
			local v = Lighting:GetAttribute("CamFillBrightness")
			return if type(v) == "number" then v else 0
		end)(),
	}

	task.spawn(function()
		local t0 = os.clock()
		while activeToken == token do
			local u = math.clamp((os.clock() - t0) / blendSeconds, 0, 1)
			local k = u * u * (3 - 2 * u)
			local blended = blendSnapshots(startSnap, P, k)
			applySnapshot(blended, if u >= 1 then presetName else nil)
			if u >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
	end)
end

-- 2b. Deterministic Stateless Timeline Lighting Evaluator (zero os.clock(), Oklab color blends)
function M.evalLightingTimeline(keys: { LightingKeyframe }, evalT: number): LightingPreset?
	local n = #keys
	if n == 0 then
		return nil
	end

	local defaultSnap = M.PRESETS.day
	if evalT <= keys[1].t then
		local snap = resolveKeyframeSnapshot(keys[1], defaultSnap)
		applySnapshot(snap, keys[1].preset or "timeline")
		return snap
	end

	local prevSnap = resolveKeyframeSnapshot(keys[1], defaultSnap)
	for i = 1, n - 1 do
		local k1 = keys[i]
		local k2 = keys[i + 1]
		local nextSnap = resolveKeyframeSnapshot(k2, prevSnap)
		if evalT <= k2.t then
			local span = k2.t - k1.t
			local rawU = if span > 1e-6 then (evalT - k1.t) / span else 1
			local u = evalCurve(rawU, k2.ease or k1.ease)
			local blended = blendSnapshots(prevSnap, nextSnap, u)
			local label = if u >= 0.999 and k2.preset then k2.preset else (k1.preset or k2.preset or "timeline")
			applySnapshot(blended, label)
			return blended
		end
		prevSnap = nextSnap
	end

	applySnapshot(prevSnap, keys[n].preset or "timeline")
	return prevSnap
end

-- 3. Subject-locked subtle DepthOfField for warm bokeh + foreground occlusion parallax
-- Supports BOTH v2.0 shorthand: setControlledDOF(focusDist, farIntensity, inFocusRadius, nearIntensity)
-- and legacy v1.3 signature:   setControlledDOF(enabled, focusDistance, inFocusRadius, farIntensity, nearIntensity)
function M.setControlledDOF(
	enabledOrFocusDist: (boolean | number)?,
	arg2: number?,
	arg3: number?,
	arg4: number?,
	arg5: number?
)
	local enabled = false
	local focusDistance: number? = nil
	local inFocusRadius: number? = nil
	local farIntensity: number? = nil
	local nearIntensity: number? = nil

	if type(enabledOrFocusDist) == "boolean" then
		enabled = enabledOrFocusDist
		focusDistance = arg2
		inFocusRadius = arg3
		farIntensity = arg4
		nearIntensity = arg5
	elseif type(enabledOrFocusDist) == "number" then
		enabled = true
		focusDistance = enabledOrFocusDist
		farIntensity = arg2
		inFocusRadius = arg3
		nearIntensity = arg4
	else
		enabled = false
	end

	local dof = Lighting:FindFirstChild("GneefDOF") :: DepthOfFieldEffect?
	if not enabled then
		if dof then
			dof.Enabled = false
		end
		return
	end
	if not dof then
		dof = Instance.new("DepthOfFieldEffect")
		dof.Name = "GneefDOF"
		dof.Parent = Lighting
	end
	local resolvedDof = dof :: DepthOfFieldEffect
	resolvedDof.FocusDistance = math.max(1.5, focusDistance or 12)
	resolvedDof.InFocusRadius = math.max(2.0, inFocusRadius or 10)
	resolvedDof.FarIntensity = math.clamp(farIntensity or 0.18, 0, 0.60)
	resolvedDof.NearIntensity = math.clamp(nearIntensity or 0.0, 0, 0.50)
	resolvedDof.Enabled = true
end

-- 4. Pooled Shadow-Casting Future PointLight Impact Flash (blade clashes, fireballs, heavy punches)
type FlashSlot = {
	part: Part,
	light: PointLight,
	key: string?,
	triggerT: number,
	lastEvalT: number,
}

local MAX_FLASH_POOL = 8
local flashPool: { FlashSlot } = {}

local function getFxContainer(): Instance
	return workspace:FindFirstChild("FX") or workspace
end

local function ensureFlashPool()
	local fxParent = getFxContainer()
	for i = #flashPool, 1, -1 do
		local slot = flashPool[i]
		if not slot.part.Parent or not slot.light.Parent then
			pcall(function() slot.part:Destroy() end)
			table.remove(flashPool, i)
		end
	end
	while #flashPool < MAX_FLASH_POOL do
		local idx = #flashPool + 1
		local holder = Instance.new("Part")
		holder.Name = "GneefImpactFlash_" .. tostring(idx)
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.CastShadow = false
		holder.Transparency = 1
		holder.Size = Vector3.new(0.2, 0.2, 0.2)
		holder.Parent = fxParent

		local light = Instance.new("PointLight")
		light.Name = "ImpactFlashLight"
		light.Shadows = true
		light.Enabled = false
		light.Brightness = 0
		light.Range = 24
		light.Parent = holder

		table.insert(flashPool, {
			part = holder,
			light = light,
			key = nil,
			triggerT = -math.huge,
			lastEvalT = -math.huge,
		})
	end
end

function M.clearImpactFlashes()
	for _, slot in ipairs(flashPool) do
		slot.key = nil
		slot.triggerT = -math.huge
		slot.lastEvalT = -math.huge
		if slot.light.Parent then
			slot.light.Enabled = false
			slot.light.Brightness = 0
		end
	end
end

function M.triggerImpactFlash(
	pos: Vector3,
	color: Color3?,
	peakBrightness: number?,
	decayRate: number?,
	filmT: number?,
	triggerT: number?
): PointLight?
	ensureFlashPool()

	local peak = math.clamp(peakBrightness or 6.0, 0.05, 16.0)
	local decay = math.max(0.5, decayRate or 14.0)
	local flashColor = color or rgb(255, 224, 165)

	-- Deterministic timeline mode when filmT and triggerT are supplied
	if filmT ~= nil and triggerT ~= nil then
		local slotKey = string.format("%.4f_%.2f_%.2f_%.2f", triggerT, pos.X, pos.Y, pos.Z)
		local dt = filmT - triggerT

		-- Find matching slot if already allocated
		local targetSlot: FlashSlot? = nil
		for _, slot in ipairs(flashPool) do
			if slot.key == slotKey then
				targetSlot = slot
				break
			end
		end

		-- Outside active window: turn off if previously owned and return nil
		local maxDt = math.log(math.max(peak / 0.015, 2)) / decay
		if dt < 0 or dt > maxDt then
			if targetSlot then
				targetSlot.light.Enabled = false
				targetSlot.light.Brightness = 0
			end
			return nil
		end

		local brightness = peak * math.exp(-decay * dt)
		if brightness <= 0.015 then
			if targetSlot then
				targetSlot.light.Enabled = false
				targetSlot.light.Brightness = 0
			end
			return nil
		end

		if not targetSlot then
			-- Acquire free slot (prefer disabled, else oldest lastEvalT)
			local oldestScore = math.huge
			for _, slot in ipairs(flashPool) do
				if not slot.light.Enabled then
					targetSlot = slot
					break
				end
				if slot.lastEvalT < oldestScore then
					oldestScore = slot.lastEvalT
					targetSlot = slot
				end
			end
		end

		local chosen = targetSlot :: FlashSlot
		chosen.key = slotKey
		chosen.triggerT = triggerT
		chosen.lastEvalT = filmT
		chosen.part.CFrame = CFrame.new(pos)
		chosen.light.Color = flashColor
		chosen.light.Shadows = true
		chosen.light.Range = math.clamp(16 + peak * 2.5, 14, 48)
		chosen.light.Brightness = brightness
		chosen.light.Enabled = true
		return chosen.light
	end

	-- Imperative fallback when called without filmT/triggerT (e.g. ad-hoc test)
	local chosen: FlashSlot? = nil
	for _, slot in ipairs(flashPool) do
		if not slot.light.Enabled then
			chosen = slot
			break
		end
	end
	if not chosen then
		chosen = flashPool[1]
	end
	local slot = chosen :: FlashSlot
	slot.key = nil
	slot.part.CFrame = CFrame.new(pos)
	slot.light.Color = flashColor
	slot.light.Shadows = true
	slot.light.Range = math.clamp(16 + peak * 2.5, 14, 48)
	slot.light.Brightness = peak
	slot.light.Enabled = true
	return slot.light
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
			if exempt[cur] then
				return true
			end
			cur = cur.Parent
		end
		return false
	end

	for _, root in ipairs(containers) do
		for _, d in ipairs(root:GetDescendants()) do
			if isExempt(d) then
				continue
			end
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

-- 5. @Gneef Signature Local Shadow-Casting Window / Street Lamps (Future ShadowMap)
-- Casts real mullions/bars/character silhouettes across walls & streets!
function M.addShadowSpotLight(parent: BasePart, opts: {
	face: Enum.NormalId?,
	color: Color3?,
	brightness: number?,
	range: number?,
	angle: number?,
}?)
	local o = opts or {}
	local existing = parent:FindFirstChild("GneefSpot")
	local light: SpotLight = if existing and existing:IsA("SpotLight") then existing else Instance.new("SpotLight")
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
	local existing = parent:FindFirstChild("GneefPoint")
	local light: PointLight = if existing and existing:IsA("PointLight") then existing else Instance.new("PointLight")
	light.Name = "GneefPoint"
	light.Color = o.color or rgb(255, 198, 138)
	light.Brightness = math.clamp(o.brightness or 1.4, 0, 2.2)
	light.Range = o.range or 20
	light.Shadows = if o.shadows == nil then true else o.shadows
	light.Parent = parent
	return light
end

-- 6. 3-Plane Crossed Volumetric Light Shaft Cone (visible from any 360-degree orbit angle & 90-degree roll)
function M.addCrossedLightShaft(
	originCFrame: CFrame,
	endCFrame: CFrame,
	width0: number?,
	width1: number?,
	color: Color3?,
	opts: {
		lightEmission: number?,
		brightness: number?,
		peakOpacity: number?,
		includeCoreFaceCamera: boolean?,
		texture: string?,
	}?
): Part
	local o = opts or {}
	local fxFolder = getFxContainer()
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

	local p0 = originCFrame.Position
	local p1 = endCFrame.Position
	local delta = p1 - p0
	local shaftDir = if delta.Magnitude > 1e-4 then delta.Unit else originCFrame.LookVector
	local upRef = if math.abs(shaftDir:Dot(Vector3.new(0, 1, 0))) > 0.96
		then Vector3.new(1, 0, 0)
		else Vector3.new(0, 1, 0)
	local perpA = shaftDir:Cross(upRef).Unit
	local perpB = shaftDir:Cross(perpA).Unit

	local w0 = width0 or 2.5
	local w1 = width1 or 7.5
	local shaftColor = ColorSequence.new(color or rgb(255, 232, 190))
	local peakTrans = math.clamp(1 - (o.peakOpacity or 0.14), 0.1, 0.98)
	local transSeq = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, math.min(0.96, peakTrans + 0.06)),
		NumberSequenceKeypoint.new(0.25, peakTrans),
		NumberSequenceKeypoint.new(0.75, math.min(0.98, peakTrans + 0.08)),
		NumberSequenceKeypoint.new(1.0, 1.00),
	})

	for i = 0, 2 do
		local theta = i * (math.pi / 3)
		local widthAxis = (perpA * math.cos(theta) + perpB * math.sin(theta)).Unit

		local a0 = Instance.new("Attachment")
		a0.Name = "ShaftA0_" .. tostring(i + 1)
		a0.Parent = holder
		a0.WorldCFrame = CFrame.fromMatrix(p0, shaftDir, widthAxis)

		local a1 = Instance.new("Attachment")
		a1.Name = "ShaftA1_" .. tostring(i + 1)
		a1.Parent = holder
		a1.WorldCFrame = CFrame.fromMatrix(p1, shaftDir, widthAxis)

		local beam = Instance.new("Beam")
		beam.Name = if i == 0 then "Beam" else ("BeamPlane" .. tostring(i + 1))
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.Width0 = w0
		beam.Width1 = w1
		beam.FaceCamera = false
		beam.Segments = 4
		beam.LightEmission = o.lightEmission or 0.65
		beam.LightInfluence = 0
		beam.Brightness = o.brightness or 1.15
		beam.Color = shaftColor
		beam.Transparency = transSeq
		if o.texture then
			beam.Texture = o.texture
		end
		beam.Parent = holder
	end

	-- Optional soft FaceCamera center core for smooth grazing angles
	if o.includeCoreFaceCamera ~= false then
		local coreA0 = Instance.new("Attachment")
		coreA0.Name = "ShaftCoreA0"
		coreA0.Parent = holder
		coreA0.WorldCFrame = CFrame.fromMatrix(p0, shaftDir, perpA)

		local coreA1 = Instance.new("Attachment")
		coreA1.Name = "ShaftCoreA1"
		coreA1.Parent = holder
		coreA1.WorldCFrame = CFrame.fromMatrix(p1, shaftDir, perpA)

		local coreBeam = Instance.new("Beam")
		coreBeam.Name = "BeamCore"
		coreBeam.Attachment0 = coreA0
		coreBeam.Attachment1 = coreA1
		coreBeam.Width0 = w0 * 0.65
		coreBeam.Width1 = w1 * 0.65
		coreBeam.FaceCamera = true
		coreBeam.LightEmission = o.lightEmission or 0.65
		coreBeam.LightInfluence = 0
		coreBeam.Color = shaftColor
		coreBeam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0.0, 0.93),
			NumberSequenceKeypoint.new(0.3, 0.90),
			NumberSequenceKeypoint.new(1.0, 1.00),
		})
		coreBeam.Parent = holder
	end

	return holder
end

-- Backwards-compatible light shaft helper upgraded to 3-plane crossed volumetric cone
function M.addLightShaftBeam(originCFrame: CFrame, endCFrame: CFrame, width0: number?, width1: number?, color: Color3?): Part
	return M.addCrossedLightShaft(originCFrame, endCFrame, width0, width1, color)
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
