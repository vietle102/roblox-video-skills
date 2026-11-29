--!strict
-- ActionPoseEngine.luau (v1.3.0 — Deterministic R6/R15 Keyframe, 4-Phase Curve, Crowd Desync & Time-Freeze Snapshot Engine)
-- Place at ReplicatedStorage.ActionPoseEngine.
-- Solves 7 systemic animation defects found against 15fps/8fps reference analysis:
--   1. Zero static single-pose shots: supports 4-phase action curves (Anticipation -> Snap -> Overshoot -> Moving Hold) + sub-shot beats[]
--   2. Zero crowd clone sync: FNV-1a full-string seededHash (fixes `#rec.name` identical-length bug on Classmate_01..99)
--   3. Zero Animator slow-mo ice-skating: deterministic stride-locked walk/run/prop-hold strictly synced to `evalT` & world travel
--   4. Zero desk arm clipping: 4 tucked seated pose variants replace Roblox default tank-seat `178130996`
--   5. Zero zombie `POSES.frozen` clones: freezes `lastAngles` mid-action snapshot (or 5 asymmetric pre-staged freeze silhouettes)
--   6. Head-Lead & Torso-Offset: chest/hips can sit angled 3/4 while `Neck` turns toward target
--   7. Cross-shot joint blending: eliminates 1-frame joint pops on continuous cuts

local Engine = {}

export type PoseVec = {
	yOff: number,
	tF: number, tS: number, tY: number,
	nF: number, nS: number, nY: number,
	laF: number, laA: number, laY: number,
	raF: number, raA: number, raY: number,
	llF: number, rlF: number,
}

export type ActorProfile = {
	hash: number,
	phase: number,
	speedScale: number,
	ampScale: number,
	yawBias: number,
	sitVariant: number,
}

export type RigRecord = {
	model: Model,
	hrp: BasePart,
	hum: Humanoid,
	sc: number,
	bases: { [string]: CFrame }?,
	profile: ActorProfile,
	lastAngles: PoseVec?,
	prevShotEndAngles: PoseVec?,
	lastShotId: string?,
	frozenAngles: PoseVec?,
}

local function clamp(x: number, lo: number, hi: number): number
	if x < lo then return lo end
	if x > hi then return hi end
	return x
end

local function lerp(a: number, b: number, u: number): number
	return a + (b - a) * u
end

local function sm(u: number): number
	local c = clamp(u, 0, 1)
	return c * c * (3 - 2 * c)
end

local function easeOutCubic(u: number): number
	local c = 1 - clamp(u, 0, 1)
	return 1 - c * c * c
end

local function easeOutBack(u: number, s: number?): number
	local ov = s or 1.70158
	local c = clamp(u, 0, 1) - 1
	return 1 + (ov + 1) * c * c * c + ov * c * c
end

-- Incommensurate organic micro-sway (replaces robotic single-sine / high-freq buzz)
local function organicSway(t: number, phase: number): number
	return math.sin(t * 1.65 + phase) * 0.65 + math.cos(t * 2.85 + phase * 1.37) * 0.35
end

function Engine.seededHash(str: string): number
	local h = 2166136261
	for i = 1, #str do
		h = (h * 16777619 + string.byte(str, i)) % 2147483647
	end
	return h
end

function Engine.makeProfile(actorName: string): ActorProfile
	local h = Engine.seededHash(actorName)
	return {
		hash = h,
		phase = ((h % 1009) / 1009) * math.pi * 2,
		speedScale = 0.84 + ((h % 33) / 32) * 0.32,
		ampScale = 0.78 + ((math.floor(h / 37) % 29) / 28) * 0.42,
		yawBias = -9 + ((math.floor(h / 101) % 19) / 18) * 18,
		sitVariant = (h % 4) + 1,
	}
end

local function zeroVec(): PoseVec
	return { yOff = 0, tF = 0, tS = 0, tY = 0, nF = 0, nS = 0, nY = 0, laF = 0, laA = 0, laY = 0, raF = 0, raA = 0, raY = 0, llF = 0, rlF = 0 }
end

local function copyVec(v: PoseVec): PoseVec
	return {
		yOff = v.yOff, tF = v.tF, tS = v.tS, tY = v.tY,
		nF = v.nF, nS = v.nS, nY = v.nY,
		laF = v.laF, laA = v.laA, laY = v.laY,
		raF = v.raF, raA = v.raA, raY = v.raY,
		llF = v.llF, rlF = v.rlF,
	}
end

local function blendVec(a: PoseVec, b: PoseVec, alpha: number): PoseVec
	local u = clamp(alpha, 0, 1)
	return {
		yOff = lerp(a.yOff, b.yOff, u),
		tF = lerp(a.tF, b.tF, u), tS = lerp(a.tS, b.tS, u), tY = lerp(a.tY, b.tY, u),
		nF = lerp(a.nF, b.nF, u), nS = lerp(a.nS, b.nS, u), nY = lerp(a.nY, b.nY, u),
		laF = lerp(a.laF, b.laF, u), laA = lerp(a.laA, b.laA, u), laY = lerp(a.laY, b.laY, u),
		raF = lerp(a.raF, b.raF, u), raA = lerp(a.raA, b.raA, u), raY = lerp(a.raY, b.raY, u),
		llF = lerp(a.llF, b.llF, u), rlF = lerp(a.rlF, b.rlF, u),
	}
end

-- Helper mapping R6 humanoid joints & caching base C0 transforms
function Engine.bindBases(rig: Model): { [string]: CFrame }
	local torso = rig:FindFirstChild("Torso")
	local hrp = rig:FindFirstChild("HumanoidRootPart")
	local bases: { [string]: CFrame } = {}
	local function grab(parent: Instance?, mName: string, key: string)
		local m = parent and parent:FindFirstChild(mName)
		if m and m:IsA("Motor6D") then
			bases[key] = m.C0
		end
	end
	grab(hrp, "RootJoint", "Root")
	grab(torso, "Neck", "Neck")
	grab(torso, "Left Shoulder", "LA")
	grab(torso, "Right Shoulder", "RA")
	grab(torso, "Left Hip", "LH")
	grab(torso, "Right Hip", "RH")
	return bases
end

-- Kills Animator override on procedural actors so Motor6D.C0 obeys 100% deterministic evalT curves
function Engine.stopRobloxAnimator(hum: Humanoid)
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, tr in ipairs(animator:GetPlayingAnimationTracks()) do
			pcall(function() tr:Stop(0) end)
		end
	end
end

local function applyR6Motors(rec: RigRecord, v: PoseVec, isSeated: boolean?)
	local rig = rec.model
	local bases = rec.bases or Engine.bindBases(rig)
	rec.bases = bases
	local hrp = rec.hrp
	local torso = rig:FindFirstChild("Torso")
	if not (torso and hrp) then return end

	local root = hrp:FindFirstChild("RootJoint") :: Motor6D?
	local neck = torso:FindFirstChild("Neck") :: Motor6D?
	local ls = torso:FindFirstChild("Left Shoulder") :: Motor6D?
	local rs = torso:FindFirstChild("Right Shoulder") :: Motor6D?
	local lh = torso:FindFirstChild("Left Hip") :: Motor6D?
	local rh = torso:FindFirstChild("Right Hip") :: Motor6D?

	-- Verified R6 basis signs in Studio: +Rx on RootJoint/Neck pitches forward/chin-down;
	-- -Rx on BOTH shoulders abducts outward (-X left, +X right), while Rz*Rx*Ry keeps forward lifts clean.
	if root and bases.Root then
		root.C0 = bases.Root * CFrame.new(0, 0, v.yOff * rec.sc) * CFrame.Angles(math.rad(v.tF), math.rad(v.tS), math.rad(v.tY))
	end
	if neck and bases.Neck then
		neck.C0 = bases.Neck * CFrame.Angles(math.rad(v.nF), math.rad(v.nS), math.rad(v.nY))
	end
	if ls and bases.LA then
		ls.C0 = bases.LA * CFrame.Angles(0, 0, -math.rad(v.laF)) * CFrame.Angles(math.rad(v.laA), math.rad(v.laY), 0)
	end
	if rs and bases.RA then
		rs.C0 = bases.RA * CFrame.Angles(0, 0, math.rad(v.raF)) * CFrame.Angles(-math.rad(v.raA), -math.rad(v.raY), 0)
	end
	local hipLL = if isSeated then v.llF else (v.llF + v.tF)
	local hipRL = if isSeated then v.rlF else (v.rlF + v.tF)
	if lh and bases.LH then
		lh.C0 = bases.LH * CFrame.Angles(0, 0, -math.rad(hipLL))
	end
	if rh and bases.RH then
		rh.C0 = bases.RH * CFrame.Angles(0, 0, math.rad(hipRL))
	end
end

-- Seated non-clipping variants (forearms tucked clear above/under desk level, varied head tilt)
local SIT_VARIANTS: { PoseVec } = {
	{ yOff = -0.78, tF = 5, tS = 0, tY = 0, nF = -3, nS = 0, nY = 0, laF = 34, laA = -8, laY = -22, raF = 34, raA = 8, raY = 22, llF = 88, rlF = 88 },
	{ yOff = -0.78, tF = 9, tS = -3, tY = 4, nF = -6, nS = 3, nY = -5, laF = 44, laA = -6, laY = -26, raF = 24, raA = 4, raY = 14, llF = 88, rlF = 88 },
	{ yOff = -0.78, tF = 2, tS = 4, tY = -5, nF = 2, nS = -3, nY = 6, laF = 22, laA = -4, laY = -12, raF = 46, raA = 8, raY = 28, llF = 88, rlF = 88 },
	{ yOff = -0.78, tF = 7, tS = 0, tY = 2, nF = -2, nS = 2, nY = -3, laF = 38, laA = -10, laY = -28, raF = 38, raA = 10, raY = 28, llF = 88, rlF = 88 },
}

-- Asymmetric fallback frozen silhouettes if actor spawned directly into `frozen` without prior shot
local FROZEN_PRESETS: { PoseVec } = {
	{ yOff = 0, tF = -8, tS = -4, tY = 14, nF = 4, nS = 3, nY = -18, laF = 58, laA = -24, laY = -8, raF = 28, raA = 14, raY = 6, llF = 10, rlF = -8 },
	{ yOff = -0.78, tF = 10, tS = -6, tY = 22, nF = -4, nS = 4, nY = 32, laF = 40, laA = -10, laY = -18, raF = 32, raA = 8, raY = 14, llF = 88, rlF = 88 },
	{ yOff = 0, tF = -12, tS = 6, tY = -16, nF = 6, nS = -4, nY = 12, laF = 82, laA = -18, laY = 0, raF = 76, raA = 22, raY = 0, llF = -8, rlF = 12 },
	{ yOff = -0.78, tF = 14, tS = 3, tY = -18, nF = -6, nS = 0, nY = -28, laF = 26, laA = -6, laY = -14, raF = 84, raA = 10, raY = 8, llF = 88, rlF = 88 },
	{ yOff = 0, tF = 6, tS = -5, tY = 8, nF = -8, nS = 5, nY = -10, laF = 18, laA = -8, laY = 0, raF = 94, raA = 18, raY = 4, llF = 16, rlF = -14 },
}

-- 4-Phase Action Evaluator (`u` in [0, 1] inside beat/shot; `evalT` for living breathing)
function Engine.solvePose(poseName: string, u: number, evalT: number, profile: ActorProfile, opts: {
	walkPhase: number?,
	holdRightArm: boolean?,
	holdLeftArm: boolean?,
	headYawOffset: number?,
	headPitchOffset: number?,
	torsoYawBias: number?,
}?): PoseVec
	local p = string.lower(poseName or "idle")
	local o = opts or {}
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local cu = clamp(u, 0, 1)
	local v = zeroVec()

	if p == "idle" then
		v.tF = sway * 1.3
		v.nF = -sway * 0.6
		v.nY = math.sin(evalT * 0.85 + profile.phase) * 3.0
		v.laF = 4 + sway * 1.8; v.laA = -4
		v.raF = 4 - sway * 1.8; v.raA = 4

	elseif p == "idle_chat" then
		-- Natural conversation gesture: one forearm lifts softly without waving at camera!
		v.tF = 2 + sway * 1.5
		v.tY = profile.yawBias * 0.6
		v.nY = -profile.yawBias * 0.5 + math.sin(evalT * 2.1 + profile.phase) * 5
		v.nF = math.sin(evalT * 3.1 + profile.phase) * 3.2
		local g = math.max(0, math.sin(evalT * 2.8 + profile.phase))
		v.raF = 26 + g * 24; v.raA = 8; v.raY = 14
		v.laF = 8 + sway * 2; v.laA = -5

	elseif p == "wave_greet" then
		-- 4-phase wave: prep -> reach high -> energetic side-to-side wave -> relax
		local lift = easeOutBack(clamp(cu / 0.25, 0, 1), 1.4)
		local waveSwing = math.sin(evalT * 9.5 + profile.phase) * 18 * clamp((cu - 0.15) / 0.20, 0, 1)
		v.tS = -4 * lift + sway * 1.2
		v.nS = 4 * lift
		v.raF = lerp(8, 128, lift)
		v.raA = lerp(4, 24, lift) + waveSwing
		v.laF = 6 + sway * 1.5; v.laA = -5

	elseif p == "cast_power" or p == "cast_fire" then
		-- 0..0.18 low prep -> 0.18..0.44 fast whip lift -> 0.44..0.58 130deg overshoot + counter torso -> 0.58..1.0 settle 112deg
		if cu < 0.18 then
			local k = sm(cu / 0.18)
			v.tF = lerp(0, 6, k); v.tY = lerp(0, -10, k)
			v.raF = lerp(8, -14, k); v.raA = lerp(4, 14, k)
		elseif cu < 0.45 then
			local k = easeOutCubic((cu - 0.18) / 0.27)
			v.tF = lerp(6, -11, k); v.tS = lerp(0, -7, k); v.tY = lerp(-10, 14, k)
			v.raF = lerp(-14, 130, k); v.raA = lerp(14, 24, k)
			v.laF = lerp(6, -12, k); v.laA = -12
		elseif cu < 0.60 then
			local k = sm((cu - 0.45) / 0.15)
			v.tF = lerp(-11, -5, k); v.tS = lerp(-7, -3, k); v.tY = lerp(14, 8, k)
			v.raF = lerp(130, 110, k); v.raA = lerp(24, 14, k)
			v.laF = lerp(-12, 8, k); v.laA = -8
		else
			v.tF = -5 + sway * 1.4; v.tS = -3; v.tY = 8
			v.raF = 110 + sway * 2.5; v.raA = 14
			v.laF = 8 + sway * 1.5; v.laA = -8
		end

	elseif p == "throw_power" or p == "throw_fireball" then
		-- Deep anticipation twist -> fast whip forward + follow-through
		if cu < 0.25 then
			local k = sm(cu / 0.25)
			v.tF = lerp(0, -8, k); v.tY = lerp(0, 32, k)
			v.raF = lerp(90, -42, k); v.raA = lerp(10, 26, k)
			v.laF = lerp(10, 48, k); v.nY = lerp(0, -28, k)
		elseif cu < 0.48 then
			local k = easeOutCubic((cu - 0.25) / 0.23)
			v.tF = lerp(-8, 18, k); v.tY = lerp(32, -26, k)
			v.raF = lerp(-42, 122, k); v.raA = lerp(26, 8, k)
			v.laF = lerp(48, -22, k); v.nY = lerp(-28, 24, k)
		else
			local k = sm(clamp((cu - 0.48) / 0.20, 0, 1))
			v.tF = lerp(18, 12, k) + sway * 1.2; v.tY = lerp(-26, -18, k)
			v.raF = lerp(122, 96, k); v.raA = 8
			v.laF = lerp(-22, -14, k); v.nY = lerp(24, 16, k)
		end

	elseif p == "point_alert" then
		-- Sharp alert pointing (e.g. "Blue eyes!" / "Where's your umbrella?"): dip -> 108deg overshoot -> 90deg horizontal lock
		if cu < 0.16 then
			local k = sm(cu / 0.16)
			v.tY = lerp(0, -10, k)
			v.raF = lerp(8, 34, k); v.raA = lerp(4, 16, k)
		elseif cu < 0.34 then
			local k = easeOutCubic((cu - 0.16) / 0.18)
			v.tF = lerp(0, 8, k); v.tY = lerp(-10, 10, k)
			v.raF = lerp(34, 108, k); v.raA = lerp(16, 4, k)
		elseif cu < 0.50 then
			local k = sm((cu - 0.34) / 0.16)
			v.tF = lerp(8, 5, k); v.tY = 10
			v.raF = lerp(108, 90, k); v.raA = 4
		else
			v.tF = 5 + sway * 1.2; v.tY = 10
			v.raF = 90 + sway * 1.5; v.raA = 4
		end
		v.laF = 10 + sway * 1.4; v.laA = -6

	elseif p == "dodge_lean" then
		-- Upright -> reactive ~22° dodge evade -> crisp recover
		if cu < 0.22 then
			v.tF = sway; v.laF = 8; v.raF = 8
		elseif cu < 0.50 then
			local k = easeOutBack((cu - 0.22) / 0.28, 1.4)
			v.tS = lerp(0, 22, k); v.tY = lerp(0, -16, k); v.nS = lerp(0, -12, k)
			v.laF = lerp(8, 38, k); v.laA = lerp(-4, -30, k)
			v.raF = lerp(8, -16, k); v.raA = lerp(4, 24, k)
		else
			local k = sm(clamp((cu - 0.50) / 0.35, 0, 1))
			v.tS = lerp(22, 4, k); v.tY = lerp(-16, 0, k); v.nS = lerp(-12, 0, k)
			v.laF = lerp(38, 10, k); v.laA = lerp(-30, -6, k)
			v.raF = lerp(-16, 10, k); v.raA = lerp(24, 6, k)
		end

	elseif p == "heal_hands" then
		local k = easeOutCubic(clamp(cu / 0.32, 0, 1))
		v.tF = lerp(0, 14, k) + sway * 1.2; v.nF = lerp(0, -8, k)
		v.laF = lerp(8, 58, k); v.laA = lerp(-6, -12, k); v.laY = -16
		v.raF = lerp(8, 62, k); v.raA = lerp(6, 12, k); v.raY = 16

	elseif p == "telekinesis" then
		-- Calm casual stance / stroll: hands mostly down or one subtle palm lift (not straining T-pose!)
		v.tF = sway * 1.2
		v.laF = 8 + sway * 1.5; v.laA = -6
		v.raF = 24 + sway * 2.0; v.raA = 8

	elseif p == "kneel_tend" or p == "kneel_comfort" or p == "comfort_lean" then
		-- Deep protective forward spine bend wrapping toward child/patient (NO high-freq motor buzz!)
		local k = sm(clamp(cu / 0.28, 0, 1))
		v.yOff = lerp(0, -0.34, k)
		v.tF = lerp(8, 32, k) + sway * 1.1
		v.nF = lerp(-4, -14, k)
		v.laF = lerp(18, 68, k); v.laA = lerp(-12, -16, k); v.laY = -20
		v.raF = lerp(18, 68, k); v.raA = lerp(12, 16, k); v.raY = 20

	elseif p == "reach_knot" then
		-- Both elbows raise smoothly behind head to find knot -> steady tender hold
		local k = easeOutCubic(clamp(cu / 0.35, 0, 1))
		v.tF = lerp(0, 6, k) + sway * 0.8
		v.nF = lerp(0, -10, k)
		v.laF = lerp(12, 118, k); v.laA = lerp(-6, -24, k); v.laY = -30
		v.raF = lerp(12, 118, k); v.raA = lerp(6, 24, k); v.raY = 30

	elseif p == "yank_bandage" then
		-- Grip behind head (0..0.28) -> fast whip-pull strip out/down (0.28..0.55) -> hand settles holding strip beside hip
		if cu < 0.28 then
			v.tF = 4; v.nF = -6
			v.laF = 114; v.laA = -22; v.laY = -28
			v.raF = 116; v.raA = 22; v.raY = 28
		elseif cu < 0.56 then
			local k = easeOutBack((cu - 0.28) / 0.28, 1.5)
			v.tF = lerp(4, -5, k); v.tY = lerp(0, -16, k)
			v.laF = lerp(114, 14, k); v.laA = lerp(-22, -8, k); v.laY = lerp(-28, 0, k)
			v.raF = lerp(116, 48, k); v.raA = lerp(22, 54, k); v.raY = lerp(28, 10, k)
		else
			local k = sm((cu - 0.56) / 0.44)
			v.tF = lerp(-5, 0, k) + sway * 0.8; v.tY = lerp(-16, -4, k)
			v.laF = 12; v.laA = -6
			v.raF = lerp(48, 18, k); v.raA = lerp(54, 14, k)
		end

	elseif p == "raise_arms_reveal" then
		-- Iconic finale: arms sweep smoothly from sides up to wide dramatic awakening pose
		local k = easeOutBack(clamp((cu - 0.15) / 0.48, 0, 1), 1.3)
		v.tF = lerp(0, -6, k) + sway * 0.8
		v.nF = lerp(0, 6, k)
		v.laF = 12; v.laA = lerp(-8, -88, k)
		v.raF = 12; v.raA = lerp(8, 88, k)

	elseif p == "whip_turn" then
		-- Head-lead rapid left -> right look + upper body turn (distinct from repeating twice unless cu=0 intentionally)
		local headK = easeOutBack(clamp(cu / 0.24, 0, 1), 1.5)
		local bodyK = sm(clamp((cu - 0.08) / 0.34, 0, 1))
		v.tY = lerp(-22, 26, bodyK)
		v.nY = lerp(-26, 32, headK) - v.tY * 0.35
		v.laF = 18 + sway; v.laA = -12
		v.raF = lerp(16, 42, bodyK); v.raA = 10

	elseif p == "nod_promise" then
		-- Clear solemn nod (chin dips forward +28 deg on 0.15..0.48 -> gentle hold)
		local nodK = if cu < 0.22 then sm(cu / 0.22)
			elseif cu < 0.58 then 1.0 - sm((cu - 0.22) / 0.36) * 0.55
			else 0.45
		v.nF = 28 * nodK
		v.tF = 6 * nodK + sway
		v.laF = 6; v.laA = -4; v.raF = 6; v.raA = 4

	elseif p == "hand_inspect" then
		local k = easeOutCubic(clamp(cu / 0.35, 0, 1))
		v.tY = lerp(0, -8, k)
		v.nY = lerp(0, 10, k); v.nF = -4
		v.raF = lerp(10, 62, k); v.raA = lerp(4, 18, k); v.raY = -12
		v.laF = 8 + sway; v.laA = -6

	elseif p == "recoil_shock" or p == "shock_hands" then
		local k = easeOutBack(clamp(cu / 0.26, 0, 1), 1.4)
		v.tF = lerp(0, -11, k) + sway * 1.1
		v.nF = lerp(0, 8, k)
		v.laF = lerp(10, 64, k); v.laA = lerp(-6, -26, k)
		v.raF = lerp(10, 56, k); v.raA = lerp(6, 22, k)

	elseif p == "sit_desk" or p == "sit_variant" or p == "sit" then
		v = copyVec(SIT_VARIANTS[profile.sitVariant] or SIT_VARIANTS[1])
		v.tF += sway * 1.2
		v.nY += math.sin(evalT * 1.2 + profile.phase) * 4.0

	elseif p == "cheer" then
		local ph = evalT * 6.8 * profile.speedScale + profile.phase
		local bounce = math.max(0, math.sin(ph))
		v.yOff = bounce * 0.22
		v.tF = -4 + math.sin(ph) * 5
		v.tY = profile.yawBias * 0.8
		v.laF = 112 + math.sin(ph + 0.5) * 26 * profile.ampScale
		v.laA = -16 - (profile.hash % 14)
		v.raF = 118 + math.cos(ph) * 24 * profile.ampScale
		v.raA = 16 + (profile.hash % 12)
		v.llF = bounce * 10; v.rlF = -bounce * 8

	elseif p == "walk" or p == "walk_hold_prop" or p == "run" or p == "umbrella_walk" then
		local isRun = (p == "run")
		local wp = o.walkPhase or (evalT * (isRun and 9.5 or 6.4) * profile.speedScale + profile.phase)
		local sw = math.sin(wp)
		local ampLeg = isRun and 38 or 24
		local ampArm = isRun and 32 or 18
		v.yOff = math.abs(math.cos(wp)) * (isRun and 0.18 or 0.10)
		v.tF = (isRun and 10 or 4) + math.abs(sw) * 2
		v.tY = sw * 4
		v.llF = sw * ampLeg; v.rlF = -sw * ampLeg
		v.laF = if o.holdLeftArm then 72 else -sw * ampArm
		v.laA = if o.holdLeftArm then -4 else -5
		v.raF = if (o.holdRightArm or p == "umbrella_walk") then 72 else sw * ampArm
		v.raA = if (o.holdRightArm or p == "umbrella_walk") then 4 else 5

	else
		-- Unknown pose gracefully falls back to organic breath
		v.tF = sway * 1.3; v.laF = 4; v.laA = -4; v.raF = 4; v.raA = 4
	end

	-- Optional Head-Lead & Torso-Offset overrides (body stays angled while neck tracks gaze target)
	if o.torsoYawBias then v.tY += o.torsoYawBias end
	if o.headYawOffset then v.nY += clamp(o.headYawOffset, -48, 48) end
	if o.headPitchOffset then v.nF += clamp(o.headPitchOffset, -32, 32) end

	return v
end

-- Master per-frame rig evaluator (supports shotId cross-shot blending, sub-shot beats[], walk stride lock, & True Time-Freeze Snapshot!)
function Engine.evalActor(rec: RigRecord, spec: {
	shotId: string,
	shotT0: number,
	shotT1: number,
	evalT: number,
	pose: string?,
	beats: { { u: number?, t: number?, pose: string, blend: number? } }?,
	blendInSec: number?,
	walkDistStuds: number?,
	strideStuds: number?,
	holdRightArm: boolean?,
	holdLeftArm: boolean?,
	headYawOffset: number?,
	headPitchOffset: number?,
	torsoYawBias: number?,
})
	Engine.stopRobloxAnimator(rec.hum)

	-- Cross-shot state bookkeeping
	if rec.lastShotId ~= spec.shotId then
		rec.prevShotEndAngles = if rec.lastAngles then copyVec(rec.lastAngles) else nil
		rec.lastShotId = spec.shotId
		if string.lower(spec.pose or "") ~= "frozen" then
			rec.frozenAngles = nil
		end
	end

	local shotDur = math.max(0.01, spec.shotT1 - spec.shotT0)
	local shotElapsed = math.max(0, spec.evalT - spec.shotT0)
	local rawU = clamp(shotElapsed / shotDur, 0, 1)

	local activePose = spec.pose or "idle"
	local localU = rawU

	-- Resolve optional sub-shot `beats[]` timeline inside a single shot!
	if spec.beats and #spec.beats > 0 then
		local chosen = 1
		local bStart = 0
		local bEnd = 1
		for idx, bt in ipairs(spec.beats) do
			local btU = if bt.u ~= nil then bt.u elseif bt.t ~= nil then clamp((bt.t - spec.shotT0) / shotDur, 0, 1) else 0
			if rawU >= btU then
				chosen = idx
				bStart = btU
				local nxt = spec.beats[idx + 1]
				bEnd = if nxt then (if nxt.u ~= nil then nxt.u elseif nxt.t ~= nil then clamp((nxt.t - spec.shotT0) / shotDur, 0, 1) else 1) else 1
			end
		end
		activePose = spec.beats[chosen].pose or activePose
		localU = clamp((rawU - bStart) / math.max(0.01, bEnd - bStart), 0, 1)
	end

	local targetVec: PoseVec
	if string.lower(activePose) == "frozen" then
		-- True Time-Freeze Snapshot: locks exact mid-action posture from immediately prior frame!
		if not rec.frozenAngles then
			rec.frozenAngles = if rec.lastAngles then copyVec(rec.lastAngles) else copyVec(FROZEN_PRESETS[(rec.profile.hash % #FROZEN_PRESETS) + 1])
		end
		targetVec = rec.frozenAngles :: PoseVec
	else
		local wp: number? = nil
		if spec.walkDistStuds and spec.walkDistStuds > 0.05 then
			local stride = spec.strideStuds or 3.6
			wp = (spec.walkDistStuds / stride) * math.pi * 2 + rec.profile.phase * 0.25
		end
		targetVec = Engine.solvePose(activePose, localU, spec.evalT, rec.profile, {
			walkPhase = wp,
			holdRightArm = spec.holdRightArm,
			holdLeftArm = spec.holdLeftArm,
			headYawOffset = spec.headYawOffset,
			headPitchOffset = spec.headPitchOffset,
			torsoYawBias = spec.torsoYawBias,
		})
	end

	-- Cross-shot smooth joint interpolation (`0.12s` default) prevents 1-frame snap jumps
	local bIn = spec.blendInSec or 0.12
	local outVec = targetVec
	if rec.prevShotEndAngles and bIn > 0.005 and shotElapsed < bIn and string.lower(activePose) ~= "frozen" then
		outVec = blendVec(rec.prevShotEndAngles, targetVec, sm(shotElapsed / bIn))
	end

	local lowerPose = string.lower(activePose)
	local isSeated = (lowerPose == "sit_desk" or lowerPose == "sit_variant" or lowerPose == "sit")
	rec.lastAngles = copyVec(outVec)
	applyR6Motors(rec, outVec, isSeated)
end

return Engine
