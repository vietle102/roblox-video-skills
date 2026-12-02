--!strict
-- ActionPoseEngine.luau (v2.0.0 — Rig-Agnostic R6 + Seamless R15 Combat Engine: 15-Joint Articulation, Distributed Spine, Motor6D.Transform, Clip Scrubber, BodyAttach Weapon Motor, Second-Order Dynamics, Hitstop, Analytic Ballistics & 2-Bone IK)
-- Place at ReplicatedStorage.ActionPoseEngine.
-- 100% backwards-compatible with all v1.5.0 R6 calls while adding full AAA combat capabilities.

local AnimationClipProvider = game:GetService("AnimationClipProvider")

local Engine = {}

export type PoseVec = {
	yOff: number,
	tF: number, tS: number, tY: number,
	nF: number, nS: number, nY: number,
	laF: number, laA: number, laY: number,
	raF: number, raA: number, raY: number,
	llF: number, rlF: number,
	-- v2.0.0 Combat DOFs (all optional, default 0 for R6 backwards compatibility)
	xOff: number?, zOff: number?,
	rPitch: number?, rRoll: number?, rYaw: number?,
	llA: number?, llY: number?,
	rlA: number?, rlY: number?,
	lElbow: number?, rElbow: number?,
	lKnee: number?, rKnee: number?,
	lWrist: number?, rWrist: number?,
	waistF: number?, waistS: number?, waistY: number?,
	wPitch: number?, wYaw: number?, wRoll: number?,
	wX: number?, wY: number?, wZ: number?,
}

export type PartialPoseKeyframe = {
	u: number,
	ease: string?, -- "linear" | "smooth" | "outCubic" | "inCubic" | "outBack" | "outBounce" | "snap"
	yOff: number?,
	tF: number?, tS: number?, tY: number?,
	nF: number?, nS: number?, nY: number?,
	laF: number?, laA: number?, laY: number?,
	raF: number?, raA: number?, raY: number?,
	llF: number?, rlF: number?,
	xOff: number?, zOff: number?,
	rPitch: number?, rRoll: number?, rYaw: number?,
	llA: number?, llY: number?,
	rlA: number?, rlY: number?,
	lElbow: number?, rElbow: number?,
	lKnee: number?, rKnee: number?,
	lWrist: number?, rWrist: number?,
	waistF: number?, waistS: number?, waistY: number?,
	wPitch: number?, wYaw: number?, wRoll: number?,
	wX: number?, wY: number?, wZ: number?,
}

export type ActorProfile = {
	hash: number,
	phase: number,
	speedScale: number,
	ampScale: number,
	yawBias: number,
	sitVariant: number,
}

export type HitstopWindow = {
	t: number,
	dur: number,
	jitterAmp: number?,
	axis: Vector3?,
	actors: { string }?,
}

export type SecondOrderSolver = {
	f: number,
	z: number,
	r: number,
	k1: number,
	k2: number,
	k3: number,
	xp: number,
	y: number,
	yd: number,
	accum: number,
	lastT: number?,
	lastShotId: string?,
	reset: (self: SecondOrderSolver, x0: number) -> (),
	step: (self: SecondOrderSolver, dt: number, x: number, xd: number?) -> number,
	eval: (self: SecondOrderSolver, actionT: number, x: number, shotId: string?, targetCurve: ((number) -> number)?) -> number,
}

export type PoseSolveOpts = {
	walkPhase: number?,
	motionScale: number?,
	bankDeg: number?,
	holdRightArm: boolean?,
	holdLeftArm: boolean?,
	headYawOffset: number?,
	headPitchOffset: number?,
	torsoYawBias: number?,
}

export type RigRecord = {
	model: Model,
	hrp: BasePart,
	hum: Humanoid,
	sc: number,
	isR15: boolean?,
	bases: { [string]: CFrame }?,
	profile: ActorProfile,
	lastAngles: PoseVec?,
	prevShotEndAngles: PoseVec?,
	lastShotId: string?,
	frozenAngles: PoseVec?,
	weaponMotor: Motor6D?,
	clipTracks: { [AnimationClip]: AnimationTrack }?,
	prevActionT: number?,
	dynamicsState: { [string]: SecondOrderSolver }?,
	lastJointCFs: { [string]: CFrame }?,
	prevShotJointCFs: { [string]: CFrame }?,
}

local registeredClipCache: { [AnimationClip]: string } = {}
setmetatable(registeredClipCache :: any, { __mode = "k" })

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

local function easeInCubic(u: number): number
	local c = clamp(u, 0, 1)
	return c * c * c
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

local function easeOutBounce(u: number): number
	local c = clamp(u, 0, 1)
	if c < 1 / 2.75 then
		return 7.5625 * c * c
	elseif c < 2 / 2.75 then
		c -= 1.5 / 2.75
		return 7.5625 * c * c + 0.75
	elseif c < 2.5 / 2.75 then
		c -= 2.25 / 2.75
		return 7.5625 * c * c + 0.9375
	else
		c -= 2.625 / 2.75
		return 7.5625 * c * c + 0.984375
	end
end

local function applyEase(u: number, easeName: string?): number
	local e = string.lower(easeName or "smooth")
	if e == "linear" then return clamp(u, 0, 1)
	elseif e == "outcubic" or e == "out_cubic" then return easeOutCubic(u)
	elseif e == "incubic" or e == "in_cubic" then return easeInCubic(u)
	elseif e == "outback" or e == "out_back" then return easeOutBack(u, 1.55)
	elseif e == "outbounce" or e == "out_bounce" then return easeOutBounce(u)
	elseif e == "snap" then return if u >= 0.99 then 1 else 0
	else return sm(u)
	end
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
	return {
		yOff = 0,
		tF = 0, tS = 0, tY = 0,
		nF = 0, nS = 0, nY = 0,
		laF = 0, laA = 0, laY = 0,
		raF = 0, raA = 0, raY = 0,
		llF = 0, rlF = 0,
		xOff = 0, zOff = 0,
		rPitch = 0, rRoll = 0, rYaw = 0,
		llA = 0, llY = 0,
		rlA = 0, rlY = 0,
		lElbow = 0, rElbow = 0,
		lKnee = 0, rKnee = 0,
		lWrist = 0, rWrist = 0,
		waistF = 0, waistS = 0, waistY = 0,
		wPitch = 0, wYaw = 0, wRoll = 0,
		wX = 0, wY = 0, wZ = 0,
	}
end

local function nz(val: number?): number
	return val or 0
end

local function copyVec(v: PoseVec): PoseVec
	return {
		yOff = v.yOff, tF = v.tF, tS = v.tS, tY = v.tY,
		nF = v.nF, nS = v.nS, nY = v.nY,
		laF = v.laF, laA = v.laA, laY = v.laY,
		raF = v.raF, raA = v.raA, raY = v.raY,
		llF = v.llF, rlF = v.rlF,
		xOff = nz(v.xOff), zOff = nz(v.zOff),
		rPitch = nz(v.rPitch), rRoll = nz(v.rRoll), rYaw = nz(v.rYaw),
		llA = nz(v.llA), llY = nz(v.llY),
		rlA = nz(v.rlA), rlY = nz(v.rlY),
		lElbow = nz(v.lElbow), rElbow = nz(v.rElbow),
		lKnee = nz(v.lKnee), rKnee = nz(v.rKnee),
		lWrist = nz(v.lWrist), rWrist = nz(v.rWrist),
		waistF = nz(v.waistF), waistS = nz(v.waistS), waistY = nz(v.waistY),
		wPitch = nz(v.wPitch), wYaw = nz(v.wYaw), wRoll = nz(v.wRoll),
		wX = nz(v.wX), wY = nz(v.wY), wZ = nz(v.wZ),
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
		xOff = lerp(nz(a.xOff), nz(b.xOff), u),
		zOff = lerp(nz(a.zOff), nz(b.zOff), u),
		rPitch = lerp(nz(a.rPitch), nz(b.rPitch), u),
		rRoll = lerp(nz(a.rRoll), nz(b.rRoll), u),
		rYaw = lerp(nz(a.rYaw), nz(b.rYaw), u),
		llA = lerp(nz(a.llA), nz(b.llA), u), llY = lerp(nz(a.llY), nz(b.llY), u),
		rlA = lerp(nz(a.rlA), nz(b.rlA), u), rlY = lerp(nz(a.rlY), nz(b.rlY), u),
		lElbow = lerp(nz(a.lElbow), nz(b.lElbow), u),
		rElbow = lerp(nz(a.rElbow), nz(b.rElbow), u),
		lKnee = lerp(nz(a.lKnee), nz(b.lKnee), u),
		rKnee = lerp(nz(a.rKnee), nz(b.rKnee), u),
		lWrist = lerp(nz(a.lWrist), nz(b.lWrist), u),
		rWrist = lerp(nz(a.rWrist), nz(b.rWrist), u),
		waistF = lerp(nz(a.waistF), nz(b.waistF), u),
		waistS = lerp(nz(a.waistS), nz(b.waistS), u),
		waistY = lerp(nz(a.waistY), nz(b.waistY), u),
		wPitch = lerp(nz(a.wPitch), nz(b.wPitch), u),
		wYaw = lerp(nz(a.wYaw), nz(b.wYaw), u),
		wRoll = lerp(nz(a.wRoll), nz(b.wRoll), u),
		wX = lerp(nz(a.wX), nz(b.wX), u),
		wY = lerp(nz(a.wY), nz(b.wY), u),
		wZ = lerp(nz(a.wZ), nz(b.wZ), u),
	}
end

-- Upper-Body / Lower-Body Channel Compositor:
-- Combines lower-body locomotion (`yOff`, `llF`, `rlF`, knees, hip ab/yaw) with upper-body acting (`tF/S/Y`, `waist`, `Neck`, `Arms`, `Elbows`, `Wrists`, `Weapon`)!
function Engine.layerUpperOverLower(lower: PoseVec, upper: PoseVec, upperWeight: number?): PoseVec
	local w = clamp(if upperWeight == nil then 1.0 else upperWeight, 0, 1)
	return {
		yOff = lower.yOff + upper.yOff * 0.25 * w,
		xOff = nz(lower.xOff) + nz(upper.xOff) * 0.25 * w,
		zOff = nz(lower.zOff) + nz(upper.zOff) * 0.25 * w,
		rPitch = nz(lower.rPitch),
		rRoll = nz(lower.rRoll),
		rYaw = nz(lower.rYaw),
		tF = lerp(lower.tF, upper.tF + lower.tF * 0.35, w),
		tS = lerp(lower.tS, upper.tS + lower.tS * 0.5, w),
		tY = lerp(lower.tY, upper.tY + lower.tY * 0.4, w),
		waistF = lerp(nz(lower.waistF), nz(upper.waistF), w),
		waistS = lerp(nz(lower.waistS), nz(upper.waistS), w),
		waistY = lerp(nz(lower.waistY), nz(upper.waistY), w),
		nF = lerp(lower.nF, upper.nF, w),
		nS = lerp(lower.nS, upper.nS, w),
		nY = lerp(lower.nY, upper.nY, w),
		laF = lerp(lower.laF, upper.laF, w),
		laA = lerp(lower.laA, upper.laA, w),
		laY = lerp(lower.laY, upper.laY, w),
		raF = lerp(lower.raF, upper.raF, w),
		raA = lerp(lower.raA, upper.raA, w),
		raY = lerp(lower.raY, upper.raY, w),
		lElbow = lerp(nz(lower.lElbow), nz(upper.lElbow), w),
		rElbow = lerp(nz(lower.rElbow), nz(upper.rElbow), w),
		lWrist = lerp(nz(lower.lWrist), nz(upper.lWrist), w),
		rWrist = lerp(nz(lower.rWrist), nz(upper.rWrist), w),
		llF = lower.llF,
		rlF = lower.rlF,
		llA = nz(lower.llA),
		llY = nz(lower.llY),
		rlA = nz(lower.rlA),
		rlY = nz(lower.rlY),
		lKnee = nz(lower.lKnee),
		rKnee = nz(lower.rKnee),
		wPitch = lerp(nz(lower.wPitch), nz(upper.wPitch), w),
		wYaw = lerp(nz(lower.wYaw), nz(upper.wYaw), w),
		wRoll = lerp(nz(lower.wRoll), nz(upper.wRoll), w),
		wX = lerp(nz(lower.wX), nz(upper.wX), w),
		wY = lerp(nz(lower.wY), nz(upper.wY), w),
		wZ = lerp(nz(lower.wZ), nz(upper.wZ), w),
	}
end

-- Custom Data-Driven Keyframe Clip Composer:
-- Evaluates arbitrary per-episode keyframe arrays `{ {u=0, ...}, {u=0.35, ease="outBack", ...}, ... }`!
function Engine.composeKeyframes(keyframes: { PartialPoseKeyframe }, u: number, baseFallback: PoseVec?): PoseVec
	local base = if baseFallback then copyVec(baseFallback) else zeroVec()
	local n = #keyframes
	if n == 0 then return base end

	local function fillFrom(k: PartialPoseKeyframe): PoseVec
		return {
			yOff = k.yOff or base.yOff,
			tF = k.tF or base.tF, tS = k.tS or base.tS, tY = k.tY or base.tY,
			nF = k.nF or base.nF, nS = k.nS or base.nS, nY = k.nY or base.nY,
			laF = k.laF or base.laF, laA = k.laA or base.laA, laY = k.laY or base.laY,
			raF = k.raF or base.raF, raA = k.raA or base.raA, raY = k.raY or base.raY,
			llF = k.llF or base.llF, rlF = k.rlF or base.rlF,
			xOff = k.xOff or base.xOff, zOff = k.zOff or base.zOff,
			rPitch = k.rPitch or base.rPitch, rRoll = k.rRoll or base.rRoll, rYaw = k.rYaw or base.rYaw,
			llA = k.llA or base.llA, llY = k.llY or base.llY,
			rlA = k.rlA or base.rlA, rlY = k.rlY or base.rlY,
			lElbow = k.lElbow or base.lElbow, rElbow = k.rElbow or base.rElbow,
			lKnee = k.lKnee or base.lKnee, rKnee = k.rKnee or base.rKnee,
			lWrist = k.lWrist or base.lWrist, rWrist = k.rWrist or base.rWrist,
			waistF = k.waistF or base.waistF, waistS = k.waistS or base.waistS, waistY = k.waistY or base.waistY,
			wPitch = k.wPitch or base.wPitch, wYaw = k.wYaw or base.wYaw, wRoll = k.wRoll or base.wRoll,
			wX = k.wX or base.wX, wY = k.wY or base.wY, wZ = k.wZ or base.wZ,
		}
	end

	local cu = clamp(u, 0, 1)
	if n == 1 or cu <= keyframes[1].u then return fillFrom(keyframes[1]) end
	if cu >= keyframes[n].u then return fillFrom(keyframes[n]) end

	local idx = 1
	for i = 1, n - 1 do
		if cu >= keyframes[i].u and cu < keyframes[i + 1].u then
			idx = i
			break
		end
	end
	local k1, k2 = keyframes[idx], keyframes[idx + 1]
	local segU = clamp((cu - k1.u) / math.max(1e-4, k2.u - k1.u), 0, 1)
	local eased = applyEase(segU, k2.ease or k1.ease)
	return blendVec(fillFrom(k1), fillFrom(k2), eased)
end

-- 3D World-Space Gaze & Head-Lead Solver:
-- Computes relative yaw/pitch from an actor's HRP CFrame toward any 3D world target.
function Engine.computeWorldGaze(hrpCF: CFrame, targetWorldPos: Vector3, eyeHeightOffset: number?): (number, number, number)
	local eyeWorld = hrpCF.Position + Vector3.new(0, eyeHeightOffset or 1.45, 0)
	local localDir = hrpCF:VectorToObjectSpace(targetWorldPos - eyeWorld)
	if localDir.Magnitude < 1e-3 then return 0, 0, 0 end
	local yawDeg = math.deg(math.atan2(-localDir.X, -localDir.Z))
	local horiz = math.max(0.01, Vector2.new(localDir.X, localDir.Z).Magnitude)
	local pitchDeg = math.deg(math.atan2(-localDir.Y, horiz))
	local clampedYaw = clamp(yawDeg, -72, 72)
	local torsoYaw = clampedYaw * 0.30
	local neckYaw = clamp(clampedYaw - torsoYaw, -48, 48)
	local neckPitch = clamp(pitchDeg, -30, 32)
	return neckYaw, neckPitch, torsoYaw
end

-- Zero-Slide Path-Driven Locomotion Evaluator:
function Engine.evalPathLocomotion(waypoints: { Vector3 }, u: number, opts: {
	isRun: boolean?,
	strideStuds: number?,
	easeEdges: boolean?,
	finalFacingPos: Vector3?,
}?): { cframe: CFrame, walkDistStuds: number, bankDeg: number, motionScale: number, strideStuds: number }
	local o = opts or {}
	local isRun = o.isRun == true
	local stride = o.strideStuds or (if isRun then 2.65 else 2.25)
	local n = #waypoints
	if n == 0 then
		return { cframe = CFrame.new(), walkDistStuds = 0, bankDeg = 0, motionScale = 0, strideStuds = stride }
	end
	if n == 1 then
		local p = waypoints[1]
		local cf = if o.finalFacingPos then CFrame.lookAt(p, Vector3.new(o.finalFacingPos.X, p.Y, o.finalFacingPos.Z)) else CFrame.new(p)
		return { cframe = cf, walkDistStuds = 0, bankDeg = 0, motionScale = 0, strideStuds = stride }
	end

	local cum: { number } = { 0 }
	local totalLen = 0
	for i = 2, n do
		totalLen += (waypoints[i] - waypoints[i - 1]).Magnitude
		table.insert(cum, totalLen)
	end
	local rawU = clamp(u, 0, 1)
	local travelU = if o.easeEdges ~= false then sm(rawU) else rawU
	local distNow = totalLen * travelU

	local seg = 1
	for i = 1, n - 1 do
		if distNow >= cum[i] and distNow <= cum[i + 1] then
			seg = i
			break
		end
	end
	local segLen = math.max(1e-4, cum[seg + 1] - cum[seg])
	local segU = clamp((distNow - cum[seg]) / segLen, 0, 1)
	local pos = waypoints[seg]:Lerp(waypoints[seg + 1], segU)

	local segDir = waypoints[seg + 1] - waypoints[seg]
	local flatDir = Vector3.new(segDir.X, 0, segDir.Z)
	if flatDir.Magnitude < 1e-4 then flatDir = Vector3.new(0, 0, -1) else flatDir = flatDir.Unit end

	local bankDeg = 0
	if seg < n - 1 then
		local nextDir = waypoints[seg + 2] - waypoints[seg + 1]
		local nextFlat = Vector3.new(nextDir.X, 0, nextDir.Z)
		if nextFlat.Magnitude > 1e-4 then
			nextFlat = nextFlat.Unit
			local crossY = flatDir:Cross(nextFlat).Y
			local cornerProximity = sm(clamp((segU - 0.55) / 0.45, 0, 1))
			bankDeg = clamp(-crossY * (if isRun then 14 else 7) * cornerProximity, -14, 14)
		end
	end

	local lookDir = flatDir
	if rawU > 0.94 and o.finalFacingPos then
		local endDir = Vector3.new(o.finalFacingPos.X - pos.X, 0, o.finalFacingPos.Z - pos.Z)
		if endDir.Magnitude > 1e-4 then
			lookDir = flatDir:Lerp(endDir.Unit, sm((rawU - 0.94) / 0.06)).Unit
		end
	end

	local stopFade = if o.easeEdges ~= false then (1.0 - sm(clamp((rawU - 0.92) / 0.08, 0, 1))) else 1.0
	local startFade = if o.easeEdges ~= false then sm(clamp(rawU / 0.06, 0, 1)) else 1.0
	local motionScale = if totalLen > 0.08 then math.min(startFade, stopFade) else 0

	return {
		cframe = CFrame.lookAt(pos, pos + lookDir),
		walkDistStuds = distNow,
		bankDeg = bankDeg,
		motionScale = motionScale,
		strideStuds = stride,
	}
end

-- Locate Headstackk `BodyAttach` Motor6D on either R6 or R15 rigs
local function findWeaponMotor(rig: Model): Motor6D?
	for _, d in ipairs(rig:GetDescendants()) do
		if d:IsA("Motor6D") and d.Name == "BodyAttach" then
			return d
		end
	end
	return nil
end

local function isRigR15(rig: Model): boolean
	local hum = rig:FindFirstChildOfClass("Humanoid")
	if hum then
		return hum.RigType == Enum.HumanoidRigType.R15
	end
	return rig:FindFirstChild("UpperTorso") ~= nil
end

-- Helper mapping R6 OR R15 humanoid joints & caching base C0 transforms
function Engine.bindBases(rig: Model): { [string]: CFrame }
	local bases: { [string]: CFrame } = {}
	local function grab(parent: Instance?, mName: string, key: string)
		local m = parent and parent:FindFirstChild(mName)
		if m and m:IsA("Motor6D") then
			bases[key] = m.C0
		end
	end

	if isRigR15(rig) then
		grab(rig:FindFirstChild("LowerTorso"), "Root", "Root")
		grab(rig:FindFirstChild("UpperTorso"), "Waist", "Waist")
		grab(rig:FindFirstChild("Head"), "Neck", "Neck")
		grab(rig:FindFirstChild("LeftUpperArm"), "LeftShoulder", "LA")
		grab(rig:FindFirstChild("LeftLowerArm"), "LeftElbow", "LE")
		grab(rig:FindFirstChild("LeftHand"), "LeftWrist", "LW")
		grab(rig:FindFirstChild("RightUpperArm"), "RightShoulder", "RA")
		grab(rig:FindFirstChild("RightLowerArm"), "RightElbow", "RE")
		grab(rig:FindFirstChild("RightHand"), "RightWrist", "RW")
		grab(rig:FindFirstChild("LeftUpperLeg"), "LeftHip", "LH")
		grab(rig:FindFirstChild("LeftLowerLeg"), "LeftKnee", "LK")
		grab(rig:FindFirstChild("LeftFoot"), "LeftAnkle", "LAk")
		grab(rig:FindFirstChild("RightUpperLeg"), "RightHip", "RH")
		grab(rig:FindFirstChild("RightLowerLeg"), "RightKnee", "RK")
		grab(rig:FindFirstChild("RightFoot"), "RightAnkle", "RAk")
	else
		local torso = rig:FindFirstChild("Torso")
		local hrp = rig:FindFirstChild("HumanoidRootPart")
		grab(hrp, "RootJoint", "Root")
		grab(torso, "Neck", "Neck")
		grab(torso, "Left Shoulder", "LA")
		grab(torso, "Right Shoulder", "RA")
		grab(torso, "Left Hip", "LH")
		grab(torso, "Right Hip", "RH")
	end

	local wm = findWeaponMotor(rig)
	if wm then
		bases.Weapon = wm.C0
	end
	return bases
end

-- Kills Animator override on procedural actors so Motor6D obeys 100% deterministic evalT curves
function Engine.stopRobloxAnimator(hum: Humanoid)
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, tr in ipairs(animator:GetPlayingAnimationTracks()) do
			pcall(function() tr:Stop(0) end)
		end
	end
end

-- Headstackk `BodyAttach` Weapon Motor6D (`Torso`/`UpperTorso` -> `BodyAttach`) + BladeHilt/BladeTip sockets
function Engine.attachWeaponMotor(rig: Model, weaponModel: Model | BasePart, parentPartName: string?, c0: CFrame?): Motor6D?
	local parentPart: BasePart? = nil
	if parentPartName then
		local found = rig:FindFirstChild(parentPartName)
		if found and found:IsA("BasePart") then
			parentPart = found
		end
	else
		local preferred = { "UpperTorso", "Torso", "RightHand", "Right Arm", "HumanoidRootPart" }
		for _, pName in ipairs(preferred) do
			local cand = rig:FindFirstChild(pName)
			if cand and cand:IsA("BasePart") then
				parentPart = cand
				break
			end
		end
	end
	if not parentPart then
		return nil
	end

	local attachPart: BasePart? = nil
	local allParts: { BasePart } = {}
	if weaponModel:IsA("BasePart") then
		attachPart = weaponModel
		table.insert(allParts, weaponModel)
	elseif weaponModel:IsA("Model") then
		local ba = weaponModel:FindFirstChild("BodyAttach")
		if ba and ba:IsA("BasePart") then
			attachPart = ba
		elseif weaponModel.PrimaryPart then
			attachPart = weaponModel.PrimaryPart
		else
			local handle = weaponModel:FindFirstChild("Handle")
			if handle and handle:IsA("BasePart") then
				attachPart = handle
			end
		end
		for _, d in ipairs(weaponModel:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(allParts, d)
				if not attachPart then
					attachPart = d
				end
			end
		end
	end

	if not attachPart then
		return nil
	end

	for _, bp in ipairs(allParts) do
		bp.Anchored = false
		bp.CanCollide = false
		bp.Massless = true
		if bp ~= attachPart then
			local alreadyWelded = false
			for _, j in ipairs(bp:GetJoints()) do
				if (j:IsA("WeldConstraint") or j:IsA("Weld") or j:IsA("Motor6D")) and (j.Part0 == attachPart or j.Part1 == attachPart) then
					alreadyWelded = true
					break
				end
			end
			if not alreadyWelded then
				local wc = Instance.new("WeldConstraint")
				wc.Name = "WeaponSubWeld"
				wc.Part0 = attachPart
				wc.Part1 = bp
				wc.Parent = bp
			end
		end
	end

	if weaponModel.Parent ~= rig and not weaponModel:IsDescendantOf(rig) then
		weaponModel.Parent = rig
	end

	local oldMotor = parentPart:FindFirstChild("BodyAttach")
	if oldMotor and oldMotor:IsA("Motor6D") then
		oldMotor:Destroy()
	end

	local defaultC0 = if (parentPart.Name == "Torso" or parentPart.Name == "UpperTorso")
		then CFrame.new(0.95, -0.10, -0.45)
		else CFrame.new(0, -0.85, 0) * CFrame.Angles(-math.pi * 0.5, 0, 0)

	local motor = Instance.new("Motor6D")
	motor.Name = "BodyAttach"
	motor.Part0 = parentPart
	motor.Part1 = attachPart
	motor.C0 = c0 or defaultC0
	motor.C1 = CFrame.new()
	motor.Parent = parentPart

	-- Ensure standardized BladeHilt and BladeTip Attachments exist for CombatVFXKit
	local hasHilt = weaponModel:FindFirstChild("BladeHilt", true) ~= nil
	local hasTip = weaponModel:FindFirstChild("BladeTip", true) ~= nil
	if not (hasHilt and hasTip) then
		local bladePart: BasePart = attachPart
		local bestLen = 0
		for _, bp in ipairs(allParts) do
			local maxDim = math.max(bp.Size.X, bp.Size.Y, bp.Size.Z)
			if maxDim > bestLen then
				bestLen = maxDim
				bladePart = bp
			end
		end
		local sz = bladePart.Size
		local axisVec = if sz.Y >= sz.X and sz.Y >= sz.Z
			then Vector3.new(0, sz.Y * 0.5, 0)
			elseif sz.Z >= sz.X and sz.Z >= sz.Y
			then Vector3.new(0, 0, sz.Z * 0.5)
			else Vector3.new(sz.X * 0.5, 0, 0)

		if not hasHilt then
			local hilt = Instance.new("Attachment")
			hilt.Name = "BladeHilt"
			hilt.Position = -axisVec * 0.72
			hilt.Parent = bladePart
		end
		if not hasTip then
			local tip = Instance.new("Attachment")
			tip.Name = "BladeTip"
			tip.Position = axisVec * 0.96
			tip.Parent = bladePart
		end
	end

	return motor
end

-- Deterministic `KeyframeSequence` / `CurveAnimation` Registration & Scrubber
function Engine.registerClip(clip: AnimationClip): string?
	local cached = registeredClipCache[clip]
	if cached then
		return cached
	end
	local ok, contentId = pcall(function()
		return AnimationClipProvider:RegisterAnimationClip(clip)
	end)
	if ok and type(contentId) == "string" and contentId ~= "" then
		registeredClipCache[clip] = contentId
		return contentId
	end
	return nil
end

function Engine.scrubTrack(track: AnimationTrack, localT: number, weight: number?)
	local w = if weight ~= nil then clamp(weight, 0, 1) else 1.0
	if not track.IsPlaying then
		pcall(function()
			track:Play(0, w, 0)
		end)
	end
	pcall(function()
		track:AdjustSpeed(0)
		if weight ~= nil then
			track:AdjustWeight(w, 0)
		end
		local len = track.Length
		if len > 0 then
			track.TimePosition = clamp(localT, 0, len)
		else
			track.TimePosition = math.max(0, localT)
		end
	end)
end

-- Direct spline/pose sampler fallback for CurveAnimation / KeyframeSequence without Animator
local function sampleClipDirectToMotors(rig: Model, clip: AnimationClip, sampleT: number, weight: number)
	local motors: { [string]: Motor6D } = {}
	for _, d in ipairs(rig:GetDescendants()) do
		if d:IsA("Motor6D") and d.Part1 then
			motors[d.Part1.Name] = d
		end
	end

	if clip:IsA("CurveAnimation") then
		local function walkCurveFolder(inst: Instance)
			for _, ch in ipairs(inst:GetChildren()) do
				local motor = motors[ch.Name]
				if motor then
					local posOffset = Vector3.zero
					local rotCF = CFrame.identity
					local posCurve = ch:FindFirstChild("Position")
					if posCurve and posCurve:IsA("Vector3Curve") then
						local okP, valP = pcall(function()
							return posCurve:GetValueAtTime(sampleT)
						end)
						if okP then
							if typeof(valP) == "Vector3" then
								posOffset = valP
							elseif type(valP) == "table" then
								local tbl = valP :: any
								posOffset = Vector3.new(tbl[1] or 0, tbl[2] or 0, tbl[3] or 0)
							end
						end
					end
					local rotCurve = ch:FindFirstChild("Rotation")
					if rotCurve then
						if rotCurve:IsA("EulerRotationCurve") then
							local okR, cfR = pcall(function()
								return rotCurve:GetRotationAtTime(sampleT)
							end)
							if okR and typeof(cfR) == "CFrame" then
								rotCF = cfR
							end
						elseif rotCurve:IsA("RotationCurve") then
							local okR, cfR = pcall(function()
								return rotCurve:GetValueAtTime(sampleT)
							end)
							if okR and typeof(cfR) == "CFrame" then
								rotCF = cfR
							end
						end
					end
					local targetCF = CFrame.new(posOffset) * rotCF
					motor.Transform = if weight >= 0.999 then targetCF else motor.Transform:Lerp(targetCF, weight)
				end
				walkCurveFolder(ch)
			end
		end
		walkCurveFolder(clip)
	elseif clip:IsA("KeyframeSequence") then
		local kfs: { Keyframe } = {}
		for _, ch in ipairs(clip:GetChildren()) do
			if ch:IsA("Keyframe") then
				table.insert(kfs, ch)
			end
		end
		if #kfs == 0 then return end
		table.sort(kfs, function(a, b) return a.Time < b.Time end)
		local k1, k2 = kfs[1], kfs[#kfs]
		if sampleT <= k1.Time then
			k2 = k1
		elseif sampleT >= k2.Time then
			k1 = k2
		else
			for i = 1, #kfs - 1 do
				if sampleT >= kfs[i].Time and sampleT <= kfs[i + 1].Time then
					k1 = kfs[i]
					k2 = kfs[i + 1]
					break
				end
			end
		end
		local alpha = if k2.Time > k1.Time then clamp((sampleT - k1.Time) / (k2.Time - k1.Time), 0, 1) else 0
		local poses1: { [string]: CFrame } = {}
		for _, d in ipairs(k1:GetDescendants()) do
			if d:IsA("Pose") and d.Weight > 0 then
				poses1[d.Name] = d.CFrame
			end
		end
		local poses2: { [string]: CFrame } = {}
		for _, d in ipairs(k2:GetDescendants()) do
			if d:IsA("Pose") and d.Weight > 0 then
				poses2[d.Name] = d.CFrame
			end
		end
		for partName, motor in pairs(motors) do
			local cf1 = poses1[partName]
			local cf2 = poses2[partName]
			if cf1 or cf2 then
				local targetCF = (cf1 or CFrame.identity):Lerp(cf2 or cf1 or CFrame.identity, alpha)
				motor.Transform = if weight >= 0.999 then targetCF else motor.Transform:Lerp(targetCF, weight)
			end
		end
	end
end

function Engine.evalAnimationClip(rec: RigRecord, clip: AnimationClip, localT: number, opts: {
	loop: boolean?,
	weight: number?,
	directSample: boolean?,
}?): AnimationTrack?
	local o = opts or {}
	local w = clamp(if o.weight == nil then 1.0 else o.weight, 0, 1)

	if o.directSample then
		local dur = 1.0
		if clip:IsA("KeyframeSequence") then
			for _, ch in ipairs(clip:GetChildren()) do
				if ch:IsA("Keyframe") and ch.Time > dur then
					dur = ch.Time
				end
			end
		end
		local sampleT = if o.loop and dur > 1e-4 then (localT % dur) else math.max(0, localT)
		sampleClipDirectToMotors(rec.model, clip, sampleT, w)
		return nil
	end

	local trackMap: { [AnimationClip]: AnimationTrack } = rec.clipTracks or {}
	rec.clipTracks = trackMap
	local track = trackMap[clip]
	if not track then
		local contentId = Engine.registerClip(clip)
		if contentId then
			local animator = rec.hum:FindFirstChildOfClass("Animator")
			if not animator then
				local newAnim = Instance.new("Animator")
				newAnim.Parent = rec.hum
				animator = newAnim
			end
			local animObj = Instance.new("Animation")
			animObj.AnimationId = contentId
			local ok, loaded = pcall(function()
				return (animator :: Animator):LoadAnimation(animObj)
			end)
			animObj:Destroy()
			if ok and loaded then
				track = loaded
				trackMap[clip] = loaded
			end
		end
	end

	if track then
		local len = track.Length
		local sampleT = if o.loop and len > 1e-4 then (localT % len) else math.max(0, localT)
		Engine.scrubTrack(track, sampleT, w)
		return track
	end

	sampleClipDirectToMotors(rec.model, clip, math.max(0, localT), w)
	return nil
end

-- `t3ssel8r` Second-Order Dynamics with fixed 1/120s sub-stepping, stability clamping, & overlap-cut warmup
function Engine.createSecondOrder(f: number, z: number, r: number, x0: number): SecondOrderSolver
	local safeF = math.max(f, 0.05)
	local safeZ = math.max(z, 0.01)
	local pi = math.pi
	local k1 = safeZ / (pi * safeF)
	local k2 = 1 / ((2 * pi * safeF) * (2 * pi * safeF))
	local k3 = (r * safeZ) / (2 * pi * safeF)
	local STEP = 1 / 120

	local solver: SecondOrderSolver = {
		f = safeF,
		z = safeZ,
		r = r,
		k1 = k1,
		k2 = k2,
		k3 = k3,
		xp = x0,
		y = x0,
		yd = 0,
		accum = 0,
		lastT = nil,
		lastShotId = nil,
		reset = function(self: SecondOrderSolver, newX0: number)
			self.xp = newX0
			self.y = newX0
			self.yd = 0
			self.accum = 0
		end,
		step = function(self: SecondOrderSolver, dt: number, x: number, xd: number?): number
			if dt <= 0 then
				return self.y
			end
			local clampedDt = math.min(dt, 0.5)
			local vel = xd or ((x - self.xp) / math.max(1e-6, clampedDt))
			self.accum += clampedDt
			local iters = 0
			while self.accum >= STEP and iters < 240 do
				self.accum -= STEP
				iters += 1
				local k2Stable = math.max(self.k2, STEP * STEP * 0.5 + STEP * self.k1 * 0.5, STEP * self.k1)
				self.y = self.y + STEP * self.yd
				self.yd = self.yd + STEP * (x + self.k3 * vel - self.y - self.k1 * self.yd) / k2Stable
			end
			self.xp = x
			return self.y
		end,
		eval = function(self: SecondOrderSolver, actionT: number, x: number, shotId: string?, targetCurve: ((number) -> number)?): number
			local needReset = (self.lastT == nil)
				or (shotId ~= nil and self.lastShotId ~= shotId)
				or (self.lastT ~= nil and actionT < (self.lastT :: number) - 1e-5)

			if needReset then
				self.lastShotId = shotId
				if targetCurve then
					local warmStart = math.max(0, actionT - 0.25)
					self:reset(targetCurve(warmStart))
					local warmSpan = actionT - warmStart
					if warmSpan > 1e-5 then
						local sub = warmSpan / 30
						for i = 1, 30 do
							local sampleT = warmStart + i * sub
							self:step(sub, targetCurve(sampleT), nil)
						end
					end
				else
					self:reset(x)
				end
				self.lastT = actionT
				return self.y
			end

			local dt = actionT - (self.lastT :: number)
			self.lastT = actionT
			return self:step(dt, x, nil)
		end,
	}
	return solver
end

-- Sakurai Hitstop + Strike-Axis Micro-Jitter + Spider-Verse Stepped Frames
function Engine.evalCombatClocks(evalT: number, shot: {
	hitstops: { HitstopWindow }?,
	stepFps: number?,
	actorStepFps: { [string]: number }?,
}?, actorName: string?): (number, number, Vector3)
	if not shot then
		return evalT, 0, Vector3.zero
	end

	local actorT = evalT
	local hitWeight = 0
	local hitJitter = Vector3.zero

	if shot.hitstops and #shot.hitstops > 0 then
		local windows: { HitstopWindow } = {}
		for _, hs in ipairs(shot.hitstops) do
			local applies = true
			if hs.actors and actorName then
				applies = false
				for _, aName in ipairs(hs.actors) do
					if aName == actorName then
						applies = true
						break
					end
				end
			end
			if applies then
				table.insert(windows, hs)
			end
		end
		table.sort(windows, function(a, b) return a.t < b.t end)

		local completedDur = 0
		for _, hs in ipairs(windows) do
			local dur = math.max(0, hs.dur)
			if evalT >= hs.t and evalT < hs.t + dur then
				actorT = hs.t - completedDur
				local hU = clamp((evalT - hs.t) / math.max(1e-4, dur), 0, 1)
				hitWeight = 1 - hU
				local vib = math.sin(hU * math.pi * 9) * (1 - hU) * (hs.jitterAmp or 0.09)
				local axis = if hs.axis and hs.axis.Magnitude > 1e-4 then hs.axis.Unit else Vector3.new(1, 0.25, 0).Unit
				hitJitter = axis * vib
				break
			elseif evalT >= hs.t + dur then
				completedDur += dur
			end
		end
		if hitWeight == 0 then
			actorT = evalT - completedDur
		end
	end

	local stepFps = if actorName and shot.actorStepFps and shot.actorStepFps[actorName]
		then shot.actorStepFps[actorName]
		else shot.stepFps
	if stepFps and stepFps > 0 then
		actorT = math.floor(actorT * stepFps) / stepFps
	end

	return actorT, hitWeight, hitJitter
end

-- Cascadeur Analytic Ballistic Arc: returns parabolic position + instantaneous velocity vector
function Engine.evalBallisticArc(p0: Vector3, p1: Vector3, apexH: number, u: number): (Vector3, Vector3)
	local cu = clamp(u, 0, 1)
	local pos = p0:Lerp(p1, cu) + Vector3.new(0, 4 * apexH * cu * (1 - cu), 0)
	local vel = (p1 - p0) + Vector3.new(0, 4 * apexH * (1 - 2 * cu), 0)
	return pos, vel
end

-- Closed-Form 2-Bone Analytical IK (Law of Cosines, O(1), 100% deterministic)
function Engine.solveTwoBoneIK(rootPos: Vector3, targetPos: Vector3, poleDir: Vector3, len1: number, len2: number): (CFrame, CFrame)
	local toTarget = targetPos - rootPos
	local rawDist = toTarget.Magnitude
	local dir = if rawDist > 1e-4 then toTarget.Unit else Vector3.new(0, -1, 0)

	local minReach = math.abs(len1 - len2) + 1e-3
	local maxReach = (len1 + len2) - 1e-3
	local dist = clamp(rawDist, minReach, maxReach)

	local orthoPole = poleDir - dir * poleDir:Dot(dir)
	if orthoPole.Magnitude < 1e-4 then
		local fallback = if math.abs(dir.Z) < 0.9 then Vector3.new(0, 0, 1) else Vector3.new(1, 0, 0)
		orthoPole = fallback - dir * fallback:Dot(dir)
	end
	local bendDir = orthoPole.Unit
	local side = dir:Cross(bendDir)
	if side.Magnitude < 1e-4 then
		side = Vector3.new(1, 0, 0)
	else
		side = side.Unit
	end

	local cosAlpha = clamp((len1 * len1 + dist * dist - len2 * len2) / math.max(1e-5, 2 * len1 * dist), -1, 1)
	local sinAlpha = math.sqrt(math.max(0, 1 - cosAlpha * cosAlpha))

	local midPos = rootPos + dir * (len1 * cosAlpha) + bendDir * (len1 * sinAlpha)
	local endPos = rootPos + dir * dist

	local upperDown = (midPos - rootPos).Unit
	local lowerDown = (endPos - midPos).Unit
	local upperCF = CFrame.fromMatrix(rootPos, side, -upperDown)
	local lowerCF = CFrame.fromMatrix(midPos, side, -lowerDown)
	return upperCF, lowerCF
end

-- Convenience helper: applies closed-form 2-Bone Analytical IK directly to an R15 limb chain via Motor6D.Transform
function Engine.applyTwoBoneIK(
	rec: RigRecord,
	chain: "LeftArm" | "RightArm" | "LeftLeg" | "RightLeg",
	worldTarget: Vector3,
	poleWorldDir: Vector3?,
	weight: number?
)
	if not isRigR15(rec.model) then
		return
	end
	local w = clamp(if weight == nil then 1.0 else weight, 0, 1)
	local rig = rec.model

	local upperName, lowerName, endName, upperMotorName, lowerMotorName, parentName, defaultPole
	if chain == "LeftArm" then
		upperName, lowerName, endName = "LeftUpperArm", "LeftLowerArm", "LeftHand"
		upperMotorName, lowerMotorName, parentName = "LeftShoulder", "LeftElbow", "UpperTorso"
		defaultPole = rec.hrp.CFrame.LookVector * -0.7 - rec.hrp.CFrame.RightVector * 0.5
	elseif chain == "RightArm" then
		upperName, lowerName, endName = "RightUpperArm", "RightLowerArm", "RightHand"
		upperMotorName, lowerMotorName, parentName = "RightShoulder", "RightElbow", "UpperTorso"
		defaultPole = rec.hrp.CFrame.LookVector * -0.7 + rec.hrp.CFrame.RightVector * 0.5
	elseif chain == "LeftLeg" then
		upperName, lowerName, endName = "LeftUpperLeg", "LeftLowerLeg", "LeftFoot"
		upperMotorName, lowerMotorName, parentName = "LeftHip", "LeftKnee", "LowerTorso"
		defaultPole = rec.hrp.CFrame.LookVector
	else
		upperName, lowerName, endName = "RightUpperLeg", "RightLowerLeg", "RightFoot"
		upperMotorName, lowerMotorName, parentName = "RightHip", "RightKnee", "LowerTorso"
		defaultPole = rec.hrp.CFrame.LookVector
	end

	local parentPart = rig:FindFirstChild(parentName)
	local upperPart = rig:FindFirstChild(upperName)
	local lowerPart = rig:FindFirstChild(lowerName)
	local endPart = rig:FindFirstChild(endName)
	if not (parentPart and parentPart:IsA("BasePart")
		and upperPart and upperPart:IsA("BasePart")
		and lowerPart and lowerPart:IsA("BasePart")
		and endPart and endPart:IsA("BasePart")) then
		return
	end

	local mUpper = upperPart:FindFirstChild(upperMotorName)
	local mLower = lowerPart:FindFirstChild(lowerMotorName)
	if not (mUpper and mUpper:IsA("Motor6D") and mLower and mLower:IsA("Motor6D")) then
		return
	end

	local rootWorldPos = (parentPart.CFrame * mUpper.C0).Position
	local len1 = math.max(0.2, upperPart.Size.Y * 0.9)
	local len2 = math.max(0.2, lowerPart.Size.Y * 0.9)
	local pole = poleWorldDir or defaultPole

	local upperCF, lowerCF = Engine.solveTwoBoneIK(rootWorldPos, worldTarget, pole, len1, len2)
	local desiredUpperTransform = (parentPart.CFrame * mUpper.C0):ToObjectSpace(upperCF * mUpper.C1)
	local desiredLowerTransform = (upperCF * mLower.C0):ToObjectSpace(lowerCF * mLower.C1)

	mUpper.Transform = if w >= 0.999 then desiredUpperTransform else mUpper.Transform:Lerp(desiredUpperTransform, w)
	mLower.Transform = if w >= 0.999 then desiredLowerTransform else mLower.Transform:Lerp(desiredLowerTransform, w)
end

-- Compute joint delta CFrames for R6 or R15 (supporting distributed 40/40/20 R15 spine + 6-DOF Root + 3-DOF Hips + Weapon BodyAttach)
local function computeJointDeltas(
	rec: RigRecord,
	v: PoseVec,
	isSeated: boolean?,
	isR15: boolean,
	hitJitter: Vector3?
): { [string]: CFrame }
	local out: { [string]: CFrame } = {}
	local j = hitJitter or Vector3.zero

	if isR15 then
		local rootPitch = v.tF * 0.40 + nz(v.rPitch)
		local rootRoll = v.tS * 0.40 + nz(v.rRoll)
		local rootYaw = v.tY * 0.40 + nz(v.rYaw)

		local waistPitch = v.tF * 0.40 + nz(v.waistF)
		local waistRoll = v.tS * 0.40 + nz(v.waistS)
		local waistYaw = v.tY * 0.40 + nz(v.waistY)

		local neckPitch = v.nF + v.tF * 0.20
		local neckRoll = v.nS + v.tS * 0.20
		local neckYaw = v.nY + v.tY * 0.20

		out.Root = CFrame.new(nz(v.xOff) * rec.sc + j.X, v.yOff * rec.sc + j.Y, nz(v.zOff) * rec.sc + j.Z)
			* CFrame.Angles(0, math.rad(rootYaw), 0)
			* CFrame.Angles(-math.rad(rootPitch), 0, math.rad(rootRoll))
		out.Waist = CFrame.Angles(0, math.rad(waistYaw), 0)
			* CFrame.Angles(-math.rad(waistPitch), 0, math.rad(waistRoll))
		out.Neck = CFrame.Angles(0, math.rad(neckYaw), 0)
			* CFrame.Angles(-math.rad(neckPitch), 0, math.rad(neckRoll))

		out.LA = CFrame.Angles(0, math.rad(v.laY), 0) * CFrame.Angles(math.rad(v.laF), 0, math.rad(v.laA))
		out.LE = CFrame.Angles(math.rad(nz(v.lElbow)), 0, 0)
		out.LW = CFrame.Angles(math.rad(nz(v.lWrist)), 0, 0)

		out.RA = CFrame.Angles(0, math.rad(v.raY), 0) * CFrame.Angles(math.rad(v.raF), 0, math.rad(v.raA))
		out.RE = CFrame.Angles(math.rad(nz(v.rElbow)), 0, 0)
		out.RW = CFrame.Angles(math.rad(nz(v.rWrist)), 0, 0)

		local hipLL = if isSeated then v.llF else (v.llF + rootPitch)
		local hipRL = if isSeated then v.rlF else (v.rlF + rootPitch)
		out.LH = CFrame.Angles(0, math.rad(nz(v.llY)), 0) * CFrame.Angles(math.rad(hipLL), 0, math.rad(nz(v.llA)))
		out.LK = CFrame.Angles(-math.rad(nz(v.lKnee)), 0, 0)
		out.LAk = CFrame.identity

		out.RH = CFrame.Angles(0, math.rad(nz(v.rlY)), 0) * CFrame.Angles(math.rad(hipRL), 0, math.rad(nz(v.rlA)))
		out.RK = CFrame.Angles(-math.rad(nz(v.rKnee)), 0, 0)
		out.RAk = CFrame.identity
	else
		out.Root = CFrame.new(-nz(v.xOff) * rec.sc - j.X, nz(v.zOff) * rec.sc + j.Z, v.yOff * rec.sc + j.Y)
			* CFrame.Angles(math.rad(v.tF + nz(v.rPitch)), math.rad(v.tS + nz(v.rRoll)), math.rad(v.tY + nz(v.rYaw)))
		out.Neck = CFrame.Angles(math.rad(v.nF), math.rad(v.nS), math.rad(v.nY))
		out.LA = CFrame.Angles(0, 0, -math.rad(v.laF)) * CFrame.Angles(math.rad(v.laA), math.rad(v.laY), 0)
		out.RA = CFrame.Angles(0, 0, math.rad(v.raF)) * CFrame.Angles(-math.rad(v.raA), -math.rad(v.raY), 0)

		local hipLL = if isSeated then v.llF else (v.llF + v.tF)
		local hipRL = if isSeated then v.rlF else (v.rlF + v.tF)
		out.LH = CFrame.Angles(0, 0, -math.rad(hipLL)) * CFrame.Angles(math.rad(nz(v.llA)), math.rad(nz(v.llY)), 0)
		out.RH = CFrame.Angles(0, 0, math.rad(hipRL)) * CFrame.Angles(-math.rad(nz(v.rlA)), -math.rad(nz(v.rlY)), 0)
	end

	out.Weapon = CFrame.new(nz(v.wX) * rec.sc + j.X * 0.5, nz(v.wY) * rec.sc + j.Y * 0.5, nz(v.wZ) * rec.sc + j.Z * 0.5)
		* CFrame.Angles(0, math.rad(nz(v.wYaw)), 0)
		* CFrame.Angles(math.rad(nz(v.wPitch)), 0, math.rad(nz(v.wRoll)))

	return out
end

local function applyMotorDelta(motor: Motor6D?, baseC0: CFrame?, deltaCF: CFrame?, useTransform: boolean, additive: boolean)
	if not (motor and deltaCF) then
		return
	end
	if useTransform then
		if baseC0 then
			motor.C0 = baseC0
		end
		if additive then
			motor.Transform = motor.Transform * deltaCF
		else
			motor.Transform = deltaCF
		end
	else
		if baseC0 then
			motor.C0 = baseC0 * deltaCF
		end
		motor.Transform = CFrame.identity
	end
end

local function applyJointDeltas(
	rec: RigRecord,
	deltas: { [string]: CFrame },
	isR15: boolean,
	useTransform: boolean,
	additiveTransform: boolean
)
	local rig = rec.model
	local bases = rec.bases or Engine.bindBases(rig)
	rec.bases = bases

	local function getM(parentName: string, mName: string): Motor6D?
		local p = rig:FindFirstChild(parentName)
		local m = p and p:FindFirstChild(mName)
		return if m and m:IsA("Motor6D") then m else nil
	end

	if isR15 then
		applyMotorDelta(getM("LowerTorso", "Root"), bases.Root, deltas.Root, useTransform, additiveTransform)
		applyMotorDelta(getM("UpperTorso", "Waist"), bases.Waist, deltas.Waist, useTransform, additiveTransform)
		applyMotorDelta(getM("Head", "Neck"), bases.Neck, deltas.Neck, useTransform, additiveTransform)
		applyMotorDelta(getM("LeftUpperArm", "LeftShoulder"), bases.LA, deltas.LA, useTransform, additiveTransform)
		applyMotorDelta(getM("LeftLowerArm", "LeftElbow"), bases.LE, deltas.LE, useTransform, additiveTransform)
		applyMotorDelta(getM("LeftHand", "LeftWrist"), bases.LW, deltas.LW, useTransform, additiveTransform)
		applyMotorDelta(getM("RightUpperArm", "RightShoulder"), bases.RA, deltas.RA, useTransform, additiveTransform)
		applyMotorDelta(getM("RightLowerArm", "RightElbow"), bases.RE, deltas.RE, useTransform, additiveTransform)
		applyMotorDelta(getM("RightHand", "RightWrist"), bases.RW, deltas.RW, useTransform, additiveTransform)
		applyMotorDelta(getM("LeftUpperLeg", "LeftHip"), bases.LH, deltas.LH, useTransform, additiveTransform)
		applyMotorDelta(getM("LeftLowerLeg", "LeftKnee"), bases.LK, deltas.LK, useTransform, additiveTransform)
		applyMotorDelta(getM("LeftFoot", "LeftAnkle"), bases.LAk, deltas.LAk, useTransform, additiveTransform)
		applyMotorDelta(getM("RightUpperLeg", "RightHip"), bases.RH, deltas.RH, useTransform, additiveTransform)
		applyMotorDelta(getM("RightLowerLeg", "RightKnee"), bases.RK, deltas.RK, useTransform, additiveTransform)
		applyMotorDelta(getM("RightFoot", "RightAnkle"), bases.RAk, deltas.RAk, useTransform, additiveTransform)
	else
		applyMotorDelta(getM("HumanoidRootPart", "RootJoint"), bases.Root, deltas.Root, useTransform, additiveTransform)
		applyMotorDelta(getM("Torso", "Neck"), bases.Neck, deltas.Neck, useTransform, additiveTransform)
		applyMotorDelta(getM("Torso", "Left Shoulder"), bases.LA, deltas.LA, useTransform, additiveTransform)
		applyMotorDelta(getM("Torso", "Right Shoulder"), bases.RA, deltas.RA, useTransform, additiveTransform)
		applyMotorDelta(getM("Torso", "Left Hip"), bases.LH, deltas.LH, useTransform, additiveTransform)
		applyMotorDelta(getM("Torso", "Right Hip"), bases.RH, deltas.RH, useTransform, additiveTransform)
	end

	local wm = rec.weaponMotor or findWeaponMotor(rig)
	if wm then
		rec.weaponMotor = wm
		if not bases.Weapon then
			bases.Weapon = wm.C0
		end
		applyMotorDelta(wm, bases.Weapon, deltas.Weapon, useTransform, additiveTransform)
	end
end

-- Seated non-clipping variants
local SIT_VARIANTS: { PoseVec } = {
	{ yOff = -0.78, tF = 5, tS = 0, tY = 0, nF = -3, nS = 0, nY = 0, laF = 34, laA = -8, laY = -22, raF = 34, raA = 8, raY = 22, llF = 88, rlF = 88, lElbow = 48, rElbow = 48, lKnee = 86, rKnee = 86 },
	{ yOff = -0.78, tF = 9, tS = -3, tY = 4, nF = -6, nS = 3, nY = -5, laF = 44, laA = -6, laY = -26, raF = 24, raA = 4, raY = 14, llF = 88, rlF = 88, lElbow = 54, rElbow = 42, lKnee = 86, rKnee = 86 },
	{ yOff = -0.78, tF = 2, tS = 4, tY = -5, nF = 2, nS = -3, nY = 6, laF = 22, laA = -4, laY = -12, raF = 46, raA = 8, raY = 28, llF = 88, rlF = 88, lElbow = 40, rElbow = 58, lKnee = 86, rKnee = 86 },
	{ yOff = -0.78, tF = 7, tS = 0, tY = 2, nF = -2, nS = 2, nY = -3, laF = 38, laA = -10, laY = -28, raF = 38, raA = 10, raY = 28, llF = 88, rlF = 88, lElbow = 50, rElbow = 50, lKnee = 86, rKnee = 86 },
}

-- Asymmetric fallback frozen silhouettes if actor spawned directly into `frozen` without prior shot
local FROZEN_PRESETS: { PoseVec } = {
	{ yOff = 0, tF = -8, tS = -4, tY = 14, nF = 4, nS = 3, nY = -18, laF = 58, laA = -24, laY = -8, raF = 28, raA = 14, raY = 6, llF = 10, rlF = -8, lElbow = 38, rElbow = 26, lKnee = 16, rKnee = 12 },
	{ yOff = -0.78, tF = 10, tS = -6, tY = 22, nF = -4, nS = 4, nY = 32, laF = 40, laA = -10, laY = -18, raF = 32, raA = 8, raY = 14, llF = 88, rlF = 88, lElbow = 44, rElbow = 36, lKnee = 84, rKnee = 84 },
	{ yOff = 0, tF = -12, tS = 6, tY = -16, nF = 6, nS = -4, nY = 12, laF = 82, laA = -18, laY = 0, raF = 76, raA = 22, raY = 0, llF = -8, rlF = 12, lElbow = 42, rElbow = 48, lKnee = 18, rKnee = 14 },
	{ yOff = -0.78, tF = 14, tS = 3, tY = -18, nF = -6, nS = 0, nY = -28, laF = 26, laA = -6, laY = -14, raF = 84, raA = 10, raY = 8, llF = 88, rlF = 88, lElbow = 36, rElbow = 40, lKnee = 84, rKnee = 84 },
	{ yOff = 0, tF = 6, tS = -5, tY = 8, nF = -8, nS = 5, nY = -10, laF = 18, laA = -8, laY = 0, raF = 94, raA = 18, raY = 4, llF = 16, rlF = -14, lElbow = 24, rElbow = 32, lKnee = 20, rKnee = 14 },
}

export type PoseEvalFn = (u: number, evalT: number, profile: ActorProfile, opts: PoseSolveOpts) -> PoseVec

-- 7-Category Universal Pose Registry (accessible both directly via Engine.POSES[name] and via Engine.solvePose)
local POSES: { [string]: PoseEvalFn } = {}

-- === CATEGORY 1: SOCIAL & DIALOGUE ===
POSES.idle = function(_cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local legSign = if profile.yawBias >= 0 then 1 else -1
	local v = zeroVec()
	v.tF = sway * 1.4
	v.tS = math.sin(evalT * 0.72 + profile.phase) * 1.8 * legSign
	v.nF = -sway * 0.7
	v.nY = math.sin(evalT * 0.92 + profile.phase) * 3.8
	v.laF = 5 + sway * 1.8; v.laA = -4.5; v.lElbow = 10 + sway * 1.5
	v.raF = 5 - sway * 1.8; v.raA = 4.5; v.rElbow = 10 - sway * 1.5
	v.llF = 4 * legSign + sway * 0.5; v.rlF = -4 * legSign - sway * 0.5
	v.lKnee = 6; v.rKnee = 6
	return v
end

POSES.idle_chat = function(_cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local legSign = if profile.yawBias >= 0 then 1 else -1
	local v = zeroVec()
	v.tF = 2 + sway * 1.6
	v.tY = profile.yawBias * 0.65
	v.nY = -profile.yawBias * 0.5 + math.sin(evalT * 2.1 + profile.phase) * 5.5
	v.nF = math.sin(evalT * 3.1 + profile.phase) * 3.4
	local g = math.max(0, math.sin(evalT * 2.8 + profile.phase))
	v.raF = 26 + g * 24; v.raA = 8; v.raY = 14; v.rElbow = 38 + g * 26
	v.laF = 8 + sway * 2; v.laA = -5; v.lElbow = 16
	v.llF = 5 * legSign; v.rlF = -5 * legSign; v.lKnee = 8; v.rKnee = 8
	return v
end

POSES.listen_nod = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local legSign = if profile.yawBias >= 0 then 1 else -1
	local v = zeroVec()
	local nodK = if cu < 0.22 then sm(cu / 0.22)
		elseif cu < 0.58 then 1.0 - sm((cu - 0.22) / 0.36) * 0.55
		else 0.45
	v.nF = 26 * nodK
	v.tF = 5 * nodK + sway * 1.1
	v.laF = 6; v.laA = -4; v.raF = 6; v.raA = 4; v.lElbow = 12; v.rElbow = 12
	v.llF = 4 * legSign; v.rlF = -4 * legSign; v.lKnee = 6; v.rKnee = 6
	return v
end

POSES.shrug_doubt = function(cu: number, _evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local legSign = if profile.yawBias >= 0 then 1 else -1
	local v = zeroVec()
	local k = easeOutBack(clamp(cu / 0.32, 0, 1), 1.35)
	v.tS = lerp(0, 5 * legSign, k); v.nS = lerp(0, -10 * legSign, k)
	v.laF = lerp(8, 42, k); v.laA = lerp(-5, -28, k); v.laY = -20 * k; v.lElbow = lerp(12, 68, k)
	v.raF = lerp(8, 42, k); v.raA = lerp(5, 28, k); v.raY = 20 * k; v.rElbow = lerp(12, 68, k)
	v.llF = 5 * legSign; v.rlF = -5 * legSign; v.lKnee = 8; v.rKnee = 8
	return v
end

POSES.whisper_lean = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local legSign = if profile.yawBias >= 0 then 1 else -1
	local v = zeroVec()
	local k = easeOutCubic(clamp(cu / 0.32, 0, 1))
	v.tF = lerp(0, 16, k) + sway * 0.9; v.tY = lerp(0, 14 * legSign, k)
	v.nY = lerp(0, -12 * legSign, k); v.nF = lerp(0, -5, k)
	v.raF = lerp(8, 62, k); v.raA = lerp(4, -10, k); v.raY = -24 * k; v.rElbow = lerp(12, 86, k)
	v.laF = 10; v.laA = -6; v.lElbow = 16
	v.llF = 8; v.rlF = -6; v.lKnee = 12; v.rKnee = 10
	return v
end

POSES.laugh_hard = function(_cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local v = zeroVec()
	local ph = evalT * 8.5 * profile.speedScale + profile.phase
	v.yOff = math.abs(math.sin(ph)) * 0.08
	v.tF = -8 + math.sin(ph) * 6
	v.nF = -14 + math.sin(ph) * 5
	v.laF = 34 + math.sin(ph) * 8; v.laA = -10; v.laY = -22; v.lElbow = 58
	v.raF = 38 + math.cos(ph) * 8; v.raA = 10; v.raY = 22; v.rElbow = 64
	v.llF = 7; v.rlF = -7; v.lKnee = 10; v.rKnee = 10
	return v
end

POSES.wave_greet = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	local lift = easeOutBack(clamp(cu / 0.25, 0, 1), 1.4)
	local waveSwing = math.sin(evalT * 9.5 + profile.phase) * 18 * clamp((cu - 0.15) / 0.20, 0, 1)
	v.tS = -4 * lift + sway * 1.2; v.nS = 4 * lift
	v.raF = lerp(8, 128, lift); v.raA = lerp(4, 24, lift) + waveSwing; v.rElbow = lerp(10, 28, lift)
	v.laF = 6 + sway * 1.5; v.laA = -5; v.lElbow = 10
	v.llF = 5 * lift; v.rlF = -5 * lift; v.lKnee = 6; v.rKnee = 6
	return v
end

POSES.point_alert = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	if cu < 0.16 then
		local k = sm(cu / 0.16)
		v.tY = lerp(0, -10, k); v.raF = lerp(8, 34, k); v.raA = lerp(4, 16, k); v.rElbow = lerp(12, 48, k)
	elseif cu < 0.34 then
		local k = easeOutCubic((cu - 0.16) / 0.18)
		v.tF = lerp(0, 8, k); v.tY = lerp(-10, 10, k); v.raF = lerp(34, 108, k); v.raA = lerp(16, 4, k); v.rElbow = lerp(48, 8, k)
	elseif cu < 0.50 then
		local k = sm((cu - 0.34) / 0.16)
		v.tF = lerp(8, 5, k); v.tY = 10; v.raF = lerp(108, 90, k); v.raA = 4; v.rElbow = 10
	else
		v.tF = 5 + sway * 1.2; v.tY = 10; v.raF = 90 + sway * 1.5; v.raA = 4; v.rElbow = 10
	end
	v.laF = 10 + sway * 1.4; v.laA = -6; v.lElbow = 16; v.llF = 7; v.rlF = -7; v.lKnee = 10; v.rKnee = 10
	return v
end

-- === CATEGORY 2: EMOTIONAL & REACTION ===
POSES.heroic_resolve = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	local k = easeOutBack(clamp((cu - 0.10) / 0.40, 0, 1), 1.25)
	v.tF = lerp(2, -4, k) + sway * 0.8; v.nF = lerp(4, -5, k)
	v.laF = lerp(8, 24, k); v.laA = lerp(-6, -22, k); v.lElbow = lerp(12, 34, k)
	v.raF = lerp(8, 24, k); v.raA = lerp(6, 22, k); v.rElbow = lerp(12, 34, k)
	v.llF = lerp(4, 9, k); v.rlF = lerp(-4, -9, k); v.lKnee = 12; v.rKnee = 10
	return v
end

POSES.recoil_shock = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	local k = easeOutBack(clamp(cu / 0.26, 0, 1), 1.4)
	v.yOff = lerp(0, -0.10, k)
	v.tF = lerp(0, -11, k) + sway * 1.1; v.nF = lerp(0, 8, k)
	v.laF = lerp(10, 64, k); v.laA = lerp(-6, -26, k); v.lElbow = lerp(12, 54, k)
	v.raF = lerp(10, 56, k); v.raA = lerp(6, 22, k); v.rElbow = lerp(12, 50, k)
	v.llF = lerp(4, -10, k); v.rlF = lerp(-4, 12, k); v.lKnee = 18 * k; v.rKnee = 20 * k
	return v
end

POSES.cower_shield = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	local k = easeOutCubic(clamp(cu / 0.24, 0, 1))
	v.yOff = lerp(0, -0.24, k)
	v.tF = lerp(0, 18, k) + sway * 1.0; v.nF = lerp(0, 12, k)
	v.laF = lerp(10, 108, k); v.laA = lerp(-6, -12, k); v.laY = -32 * k; v.lElbow = lerp(12, 92, k)
	v.raF = lerp(10, 102, k); v.raA = lerp(6, 12, k); v.raY = 32 * k; v.rElbow = lerp(12, 92, k)
	v.llF = lerp(4, 14, k); v.rlF = lerp(-4, -12, k); v.lKnee = 36 * k; v.rKnee = 32 * k
	return v
end

POSES.slump_defeat = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	local k = sm(clamp(cu / 0.40, 0, 1))
	v.yOff = lerp(0, -0.14, k)
	v.tF = lerp(2, 16, k) + sway * 0.7; v.nF = lerp(0, 22, k)
	v.laF = lerp(6, 14, k); v.laA = -3; v.raF = lerp(6, 14, k); v.raA = 3
	v.lElbow = 16; v.rElbow = 16
	v.llF = 4; v.rlF = -4; v.lKnee = 22 * k; v.rKnee = 20 * k
	return v
end

POSES.shiver_fear = function(_cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local v = zeroVec()
	local sh = math.sin(evalT * 24.0 + profile.phase) * 2.2
	v.tF = 10 + sh * 0.4; v.tS = sh * 0.7; v.nS = -sh * 0.6
	v.laF = 44; v.laA = -8; v.laY = -28; v.lElbow = 78
	v.raF = 44; v.raA = 8; v.raY = 28; v.rElbow = 78
	v.llF = 6; v.rlF = -6; v.lKnee = 14; v.rKnee = 14
	return v
end

POSES.whip_turn = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	local headK = easeOutBack(clamp(cu / 0.24, 0, 1), 1.5)
	local bodyK = sm(clamp((cu - 0.08) / 0.34, 0, 1))
	v.tY = lerp(-22, 26, bodyK)
	v.nY = lerp(-26, 32, headK) - v.tY * 0.35
	v.laF = 18 + sway; v.laA = -12; v.lElbow = 26
	v.raF = lerp(16, 42, bodyK); v.raA = 10; v.rElbow = 32
	v.llF = lerp(-5, 8, bodyK); v.rlF = lerp(5, -8, bodyK); v.lKnee = 12; v.rKnee = 12
	return v
end

POSES.cheer = function(_cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local v = zeroVec()
	local ph = evalT * 6.8 * profile.speedScale + profile.phase
	local bounce = math.max(0, math.sin(ph))
	v.yOff = bounce * 0.22
	v.tF = -4 + math.sin(ph) * 5; v.tY = profile.yawBias * 0.8
	v.laF = 112 + math.sin(ph + 0.5) * 26 * profile.ampScale; v.laA = -16 - (profile.hash % 14); v.lElbow = 22
	v.raF = 118 + math.cos(ph) * 24 * profile.ampScale; v.raA = 16 + (profile.hash % 12); v.rElbow = 22
	v.llF = bounce * 10; v.rlF = -bounce * 8; v.lKnee = bounce * 18; v.rKnee = bounce * 14
	return v
end

-- === CATEGORY 3: OBJECT INTERACTION ===
POSES.inspect_low = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	local k = easeOutCubic(clamp(cu / 0.35, 0, 1))
	v.tF = lerp(0, 10, k) + sway * 0.8; v.nF = lerp(0, 11, k)
	v.raF = lerp(10, 68, k) + sway * 1.1; v.raA = lerp(4, -8, k); v.raY = -12; v.rElbow = lerp(12, 24, k)
	v.laF = lerp(8, 14, k) + sway * 0.8; v.laA = -6; v.lElbow = 16
	v.llF = lerp(4, 7, k); v.rlF = lerp(-4, -7, k); v.lKnee = 12; v.rKnee = 10
	return v
end

POSES.reach_grab = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	local k = easeOutCubic(clamp(cu / 0.32, 0, 1))
	v.tF = lerp(0, 8, k) + sway * 0.8; v.tY = lerp(0, -10, k)
	v.nY = lerp(0, 10, k); v.nF = -3
	v.raF = lerp(10, 76, k); v.raA = lerp(4, 12, k); v.raY = -10; v.rElbow = lerp(14, 16, k)
	v.laF = 8 + sway; v.laA = -6; v.lElbow = 14
	v.llF = 6; v.rlF = -6; v.lKnee = 10; v.rKnee = 10
	return v
end

POSES.hold_object_chest = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local legSign = if profile.yawBias >= 0 then 1 else -1
	local v = zeroVec()
	local k = easeOutCubic(clamp(cu / 0.30, 0, 1))
	v.tF = lerp(0, 6, k) + sway * 0.9; v.nF = lerp(0, 14, k)
	v.laF = lerp(10, 64, k); v.laA = lerp(-6, -14, k); v.laY = -24; v.lElbow = lerp(12, 62, k)
	v.raF = lerp(10, 64, k); v.raA = lerp(6, 14, k); v.raY = 24; v.rElbow = lerp(12, 62, k)
	v.llF = 5 * legSign; v.rlF = -5 * legSign; v.lKnee = 8; v.rKnee = 8
	return v
end

POSES.push_heavy = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	if cu < 0.22 then
		local k = sm(cu / 0.22)
		v.tF = lerp(0, -6, k)
		v.laF = lerp(10, 36, k); v.laA = -6; v.lElbow = lerp(12, 74, k)
		v.raF = lerp(10, 36, k); v.raA = 6; v.rElbow = lerp(12, 74, k)
		v.llF = -8; v.rlF = 8; v.lKnee = 26; v.rKnee = 18
	elseif cu < 0.52 then
		local k = easeOutCubic((cu - 0.22) / 0.30)
		v.tF = lerp(-6, 18, k); v.nF = lerp(0, -6, k)
		v.laF = lerp(36, 94, k); v.laA = lerp(-6, -10, k); v.lElbow = lerp(74, 16, k)
		v.raF = lerp(36, 94, k); v.raA = lerp(6, 10, k); v.rElbow = lerp(74, 16, k)
		v.llF = lerp(-8, 18, k); v.rlF = lerp(8, -16, k); v.lKnee = 30; v.rKnee = 16
	else
		v.tF = 14 + sway * 1.0; v.nF = -4
		v.laF = 88; v.laA = -10; v.lElbow = 18; v.raF = 88; v.raA = 10; v.rElbow = 18
		v.llF = 16; v.rlF = -14; v.lKnee = 24; v.rKnee = 14
	end
	return v
end

POSES.pull_heavy = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	if cu < 0.28 then
		local k = sm(cu / 0.28)
		v.tF = lerp(0, 14, k); v.laF = lerp(10, 88, k); v.raF = lerp(10, 88, k)
		v.lElbow = lerp(12, 22, k); v.rElbow = lerp(12, 22, k)
		v.llF = 12; v.rlF = -10; v.lKnee = 22; v.rKnee = 14
	else
		local k = easeOutBack(clamp((cu - 0.28) / 0.36, 0, 1), 1.35)
		v.yOff = lerp(0, -0.12, k)
		v.tF = lerp(14, -14, k) + sway; v.laF = lerp(88, 42, k); v.raF = lerp(88, 42, k)
		v.lElbow = lerp(22, 84, k); v.rElbow = lerp(22, 84, k)
		v.llF = lerp(12, -16, k); v.rlF = lerp(-10, 16, k); v.lKnee = 28; v.rKnee = 24
	end
	return v
end

POSES.reach_knot = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	local k = easeOutCubic(clamp(cu / 0.35, 0, 1))
	v.tF = lerp(0, 6, k) + sway * 0.8; v.nF = lerp(0, -10, k)
	v.laF = lerp(12, 118, k); v.laA = lerp(-6, -24, k); v.laY = -30; v.lElbow = lerp(14, 48, k)
	v.raF = lerp(12, 118, k); v.raA = lerp(6, 24, k); v.raY = 30; v.rElbow = lerp(14, 48, k)
	v.llF = 6; v.rlF = -6; v.lKnee = 10; v.rKnee = 10
	return v
end

POSES.yank_bandage = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	if cu < 0.28 then
		v.tF = 4; v.nF = -6
		v.laF = 114; v.laA = -22; v.laY = -28; v.lElbow = 48
		v.raF = 116; v.raA = 22; v.raY = 28; v.rElbow = 48
	elseif cu < 0.56 then
		local k = easeOutBack((cu - 0.28) / 0.28, 1.5)
		v.tF = lerp(4, -5, k); v.tY = lerp(0, -16, k)
		v.laF = lerp(114, 14, k); v.laA = lerp(-22, -8, k); v.laY = lerp(-28, 0, k); v.lElbow = lerp(48, 20, k)
		v.raF = lerp(116, 48, k); v.raA = lerp(22, 54, k); v.raY = lerp(28, 10, k); v.rElbow = lerp(48, 24, k)
	else
		local k = sm((cu - 0.56) / 0.44)
		v.tF = lerp(-5, 0, k) + sway * 0.8; v.tY = lerp(-16, -4, k)
		v.laF = 12; v.laA = -6; v.lElbow = 16; v.raF = lerp(48, 18, k); v.raA = lerp(54, 14, k); v.rElbow = 20
	end
	v.llF = 6; v.rlF = -6; v.lKnee = 10; v.rKnee = 10
	return v
end

-- === CATEGORY 4: ACTION & COMBAT (v1.5.0 + v2.0.0) ===
POSES.melee_ready = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	local k = easeOutCubic(clamp(cu / 0.25, 0, 1))
	v.tF = lerp(0, 10, k) + sway * 1.1; v.tY = lerp(0, -18, k)
	v.nY = lerp(0, 16, k); v.nF = -4
	v.raF = lerp(10, 56, k); v.raA = lerp(4, 22, k); v.raY = 12; v.rElbow = lerp(12, 64, k)
	v.laF = lerp(10, 44, k); v.laA = lerp(-4, -18, k); v.laY = -16; v.lElbow = lerp(12, 72, k)
	v.llF = lerp(4, 14, k); v.rlF = lerp(-4, -12, k)
	v.llA = -8 * k; v.rlA = 8 * k; v.lKnee = 20 * k; v.rKnee = 16 * k
	return v
end

POSES.melee_strike = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	if cu < 0.22 then
		local k = sm(cu / 0.22)
		v.tF = lerp(6, -6, k); v.tY = lerp(-12, 26, k)
		v.raF = lerp(56, 132, k); v.raA = lerp(18, 28, k); v.rElbow = lerp(60, 82, k)
	elseif cu < 0.48 then
		local k = easeOutCubic((cu - 0.22) / 0.26)
		v.tF = lerp(-6, 18, k); v.tY = lerp(26, -24, k)
		v.raF = lerp(132, 32, k); v.raA = lerp(28, -14, k); v.raY = lerp(12, -24, k); v.rElbow = lerp(82, 16, k)
	else
		local k = sm(clamp((cu - 0.48) / 0.30, 0, 1))
		v.tF = lerp(18, 10, k) + sway; v.tY = lerp(-24, -14, k)
		v.raF = lerp(32, 54, k); v.raA = lerp(-14, 14, k); v.rElbow = lerp(16, 48, k)
	end
	v.nY = -v.tY * 0.5; v.laF = 36; v.laA = -16; v.lElbow = 64
	v.llF = 16; v.rlF = -14; v.llA = -10; v.rlA = 10; v.lKnee = 24; v.rKnee = 18
	return v
end

POSES.melee_flurry = function(cu: number, _evalT: number, _profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local v = zeroVec()
	local cyc = if cu < 0.16 then -sm(cu / 0.16)
		elseif cu < 0.82 then math.sin(((cu - 0.16) / 0.66) * math.pi * 4.0)
		else lerp(0, 0.35, sm((cu - 0.82) / 0.18))
	v.tF = 12 + math.abs(cyc) * 4; v.tY = -12 + cyc * 24
	v.nY = -v.tY * 0.45; v.nF = -4
	v.raF = 76 + cyc * 34; v.raA = 16 - cyc * 20; v.raY = 18; v.rElbow = 42 + cyc * 34
	v.laF = 42 - cyc * 14; v.laA = -16; v.laY = -12; v.lElbow = 62
	v.llF = 16; v.rlF = -14; v.llA = -10; v.rlA = 10; v.lKnee = 22; v.rKnee = 18
	return v
end

POSES.cast_power = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	if cu < 0.18 then
		local k = sm(cu / 0.18)
		v.tF = lerp(0, 6, k); v.tY = lerp(0, -10, k); v.raF = lerp(8, -14, k); v.raA = lerp(4, 14, k); v.rElbow = lerp(12, 54, k)
		v.llF = lerp(4, 10, k); v.rlF = lerp(-4, -8, k); v.lKnee = 16 * k; v.rKnee = 12 * k
	elseif cu < 0.45 then
		local k = easeOutCubic((cu - 0.18) / 0.27)
		v.tF = lerp(6, -11, k); v.tS = lerp(0, -7, k); v.tY = lerp(-10, 14, k)
		v.raF = lerp(-14, 130, k); v.raA = lerp(14, 24, k); v.rElbow = lerp(54, 12, k)
		v.laF = lerp(6, -12, k); v.laA = -12; v.lElbow = 26
		v.llF = lerp(10, 14, k); v.rlF = lerp(-8, -12, k); v.lKnee = 22; v.rKnee = 16
	elseif cu < 0.60 then
		local k = sm((cu - 0.45) / 0.15)
		v.tF = lerp(-11, -5, k); v.tS = lerp(-7, -3, k); v.tY = lerp(14, 8, k)
		v.raF = lerp(130, 110, k); v.raA = lerp(24, 14, k); v.rElbow = 16
		v.laF = lerp(-12, 8, k); v.laA = -8; v.lElbow = 20
		v.llF = 12; v.rlF = -10; v.lKnee = 18; v.rKnee = 14
	else
		v.tF = -5 + sway * 1.4; v.tS = -3; v.tY = 8; v.raF = 110 + sway * 2.5; v.raA = 14; v.rElbow = 16
		v.laF = 8 + sway * 1.5; v.laA = -8; v.lElbow = 18; v.llF = 12; v.rlF = -10; v.lKnee = 16; v.rKnee = 12
	end
	return v
end

POSES.throw_power = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	if cu < 0.25 then
		local k = sm(cu / 0.25)
		v.tF = lerp(0, -8, k); v.tY = lerp(0, 32, k); v.raF = lerp(90, -42, k); v.raA = lerp(10, 26, k); v.rElbow = lerp(24, 72, k)
		v.laF = lerp(10, 48, k); v.lElbow = 38; v.nY = lerp(0, -28, k); v.llF = lerp(4, -10, k); v.rlF = lerp(-4, 10, k)
		v.lKnee = 18; v.rKnee = 22
	elseif cu < 0.48 then
		local k = easeOutCubic((cu - 0.25) / 0.23)
		v.tF = lerp(-8, 18, k); v.tY = lerp(32, -26, k); v.raF = lerp(-42, 122, k); v.raA = lerp(26, 8, k); v.rElbow = lerp(72, 10, k)
		v.laF = lerp(48, -22, k); v.lElbow = 24; v.nY = lerp(-28, 24, k); v.llF = lerp(-10, 18, k); v.rlF = lerp(10, -16, k)
		v.lKnee = 28; v.rKnee = 16
	else
		local k = sm(clamp((cu - 0.48) / 0.20, 0, 1))
		v.tF = lerp(18, 12, k) + sway * 1.2; v.tY = lerp(-26, -18, k); v.raF = lerp(122, 96, k); v.raA = 8; v.rElbow = 16
		v.laF = lerp(-22, -14, k); v.lElbow = 20; v.nY = lerp(24, 16, k); v.llF = lerp(18, 14, k); v.rlF = lerp(-16, -12, k)
		v.lKnee = 22; v.rKnee = 14
	end
	return v
end

POSES.dodge_lean = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local legSign = if profile.yawBias >= 0 then 1 else -1
	local v = zeroVec()
	if cu < 0.22 then
		v.tF = sway; v.laF = 8; v.raF = 8; v.llF = 4 * legSign; v.rlF = -4 * legSign; v.lKnee = 10; v.rKnee = 10
	elseif cu < 0.50 then
		local k = easeOutBack((cu - 0.22) / 0.28, 1.4)
		v.tS = lerp(0, 22, k); v.tY = lerp(0, -16, k); v.nS = lerp(0, -12, k)
		v.laF = lerp(8, 38, k); v.laA = lerp(-4, -30, k); v.lElbow = lerp(14, 58, k)
		v.raF = lerp(8, -16, k); v.raA = lerp(4, 24, k); v.rElbow = lerp(14, 42, k)
		v.llF = lerp(4, 12, k); v.rlF = lerp(-4, -10, k); v.lKnee = 26 * k; v.rKnee = 20 * k
	else
		local k = sm(clamp((cu - 0.50) / 0.35, 0, 1))
		v.tS = lerp(22, 4, k); v.tY = lerp(-16, 0, k); v.nS = lerp(-12, 0, k)
		v.laF = lerp(38, 10, k); v.laA = lerp(-30, -6, k); v.lElbow = lerp(58, 16, k)
		v.raF = lerp(-16, 10, k); v.raA = lerp(24, 6, k); v.rElbow = lerp(42, 16, k)
		v.llF = lerp(12, 5, k); v.rlF = lerp(-10, -5, k); v.lKnee = 14; v.rKnee = 12
	end
	return v
end

POSES.heal_hands = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	local k = easeOutCubic(clamp(cu / 0.32, 0, 1))
	v.tF = lerp(0, 14, k) + sway * 1.2; v.nF = lerp(0, -8, k)
	v.laF = lerp(8, 58, k); v.laA = lerp(-6, -12, k); v.laY = -16; v.lElbow = lerp(14, 38, k)
	v.raF = lerp(8, 62, k); v.raA = lerp(6, 12, k); v.raY = 16; v.rElbow = lerp(14, 38, k)
	v.llF = 8; v.rlF = -6; v.lKnee = 12; v.rKnee = 10
	return v
end

POSES.telekinesis = function(_cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local legSign = if profile.yawBias >= 0 then 1 else -1
	local v = zeroVec()
	v.tF = sway * 1.2; v.laF = 8 + sway * 1.5; v.laA = -6; v.lElbow = 18
	v.raF = 24 + sway * 2.0; v.raA = 8; v.rElbow = 28
	v.llF = 5 * legSign; v.rlF = -5 * legSign; v.lKnee = 8; v.rKnee = 8
	return v
end

-- === v2.0.0 UNIVERSAL COMBAT POSES (11 New Rich R15 + Graceful R6 Poses) ===
POSES.sword_ready = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local k = easeOutCubic(clamp(cu / 0.24, 0, 1))
	local v = zeroVec()
	v.yOff = lerp(0, -0.14, k)
	v.tF = lerp(0, 14, k) + sway * 1.1; v.tY = lerp(0, -24, k); v.waistY = -10 * k
	v.nY = lerp(0, 22, k); v.nF = -6 * k
	v.raF = lerp(10, 62, k); v.raA = lerp(4, 22, k); v.raY = 14 * k; v.rElbow = lerp(12, 68, k); v.rWrist = -12 * k
	v.laF = lerp(10, 54, k); v.laA = lerp(-4, -14, k); v.laY = -20 * k; v.lElbow = lerp(12, 82, k); v.lWrist = 10 * k
	v.llF = lerp(4, 20, k); v.llA = -11 * k; v.llY = 8 * k; v.lKnee = 26 * k
	v.rlF = lerp(-4, -18, k); v.rlA = 11 * k; v.rlY = -12 * k; v.rKnee = 20 * k
	v.wPitch = -26 * k + sway * 1.5; v.wYaw = 14 * k; v.wRoll = -12 * k
	return v
end

POSES.sword_slash_horiz = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	if cu < 0.20 then
		-- Anticipation windup: coil torso & blade far right-back
		local k = sm(cu / 0.20)
		v.yOff = lerp(-0.10, -0.24, k)
		v.zOff = lerp(0, 0.25, k)
		v.tF = lerp(10, 4, k); v.tY = lerp(-18, -42, k); v.waistY = lerp(-8, -26, k)
		v.raF = lerp(60, 88, k); v.raA = lerp(18, 56, k); v.raY = lerp(12, -24, k); v.rElbow = lerp(64, 88, k); v.rWrist = -18 * k
		v.laF = lerp(50, 74, k); v.laA = lerp(-14, -22, k); v.lElbow = 72
		v.llF = 18; v.llA = -14; v.lKnee = 30; v.rlF = -18; v.rlA = 14; v.rKnee = 24
		v.wPitch = lerp(-20, -14, k); v.wYaw = lerp(12, -68, k); v.wRoll = lerp(-12, -78, k)
	elseif cu < 0.44 then
		-- Explosive horizontal sweep across chest
		local k = easeOutCubic((cu - 0.20) / 0.24)
		v.yOff = lerp(-0.24, -0.18, k)
		v.zOff = lerp(0.25, -0.35, k)
		v.tF = lerp(4, 20, k); v.tY = lerp(-42, 38, k); v.waistF = 10 * k; v.waistY = lerp(-26, 28, k)
		v.raF = lerp(88, 72, k); v.raA = lerp(56, -24, k); v.raY = lerp(-24, 42, k); v.rElbow = lerp(88, 12, k); v.rWrist = lerp(-18, 22, k)
		v.laF = lerp(74, 24, k); v.laA = lerp(-22, -38, k); v.lElbow = lerp(72, 34, k)
		v.llF = lerp(18, 28, k); v.llA = -16; v.lKnee = lerp(30, 36, k)
		v.rlF = lerp(-18, -26, k); v.rlA = 16; v.rKnee = 18
		v.wPitch = lerp(-14, 18, k); v.wYaw = lerp(-68, 82, k); v.wRoll = lerp(-78, -88, k)
	else
		-- Follow-through settle
		local k = sm(clamp((cu - 0.44) / 0.34, 0, 1))
		v.yOff = lerp(-0.18, -0.14, k)
		v.zOff = lerp(-0.35, -0.18, k)
		v.tF = lerp(20, 14, k) + sway; v.tY = lerp(38, 22, k); v.waistF = lerp(10, 4, k); v.waistY = lerp(28, 14, k)
		v.raF = lerp(72, 58, k); v.raA = lerp(-24, -10, k); v.raY = lerp(42, 26, k); v.rElbow = lerp(12, 36, k); v.rWrist = lerp(22, 8, k)
		v.laF = 28; v.laA = -24; v.lElbow = 48
		v.llF = 22; v.llA = -14; v.lKnee = 28; v.rlF = -20; v.rlA = 14; v.rKnee = 18
		v.wPitch = lerp(18, 6, k); v.wYaw = lerp(82, 58, k); v.wRoll = lerp(-88, -68, k)
	end
	v.nY = -v.tY * 0.65; v.nF = -4
	return v
end

POSES.sword_deflect_recoil = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	local k = if cu < 0.25 then easeOutBack(cu / 0.25, 1.6) else lerp(1.0, 0.72, sm((cu - 0.25) / 0.75))
	v.yOff = -0.16 * k
	v.zOff = 0.34 * k
	v.tF = -16 * k + sway * 0.8; v.tS = -8 * k; v.tY = 26 * k
	v.waistF = -12 * k; v.waistY = 18 * k
	v.nF = 10 * k; v.nY = -20 * k
	v.raF = lerp(64, 98, k); v.raA = lerp(16, 52, k); v.raY = -18 * k; v.rElbow = lerp(48, 26, k); v.rWrist = -34 * k
	v.laF = lerp(42, 68, k); v.laA = lerp(-14, -44, k); v.lElbow = 44
	v.llF = -16 * k; v.llA = -14; v.lKnee = 34 * k
	v.rlF = 14 * k; v.rlA = 14; v.rKnee = 22 * k
	v.wPitch = -58 * k; v.wYaw = 44 * k; v.wRoll = 36 * k
	return v
end

POSES.sword_flurry = function(cu: number, _evalT: number, _profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local v = zeroVec()
	local cyc = if cu < 0.14 then -sm(cu / 0.14)
		elseif cu < 0.84 then math.sin(((cu - 0.14) / 0.70) * math.pi * 5.0)
		else lerp(0, 0.30, sm((cu - 0.84) / 0.16))
	local cyc2 = math.cos(((cu - 0.14) / 0.70) * math.pi * 2.5)
	v.yOff = -0.16 - math.abs(cyc) * 0.06
	v.tF = 16 + math.abs(cyc) * 6; v.tY = cyc * 32; v.waistY = cyc * 24; v.waistF = 8
	v.nY = -v.tY * 0.55; v.nF = -6
	v.raF = 78 + cyc * 38; v.raA = 20 - cyc * 28; v.raY = cyc2 * 24; v.rElbow = 38 + cyc * 38; v.rWrist = cyc * 24
	v.laF = 48 - cyc * 18; v.laA = -22; v.laY = -16; v.lElbow = 68
	v.llF = 20; v.llA = -14; v.lKnee = 28; v.rlF = -18; v.rlA = 14; v.rKnee = 22
	v.wPitch = -14 + cyc2 * 28; v.wYaw = cyc * 62; v.wRoll = -58 + cyc * 38
	return v
end

POSES.gauntlet_windup = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local k = easeOutCubic(clamp(cu / 0.35, 0, 1))
	local v = zeroVec()
	v.yOff = lerp(0, -0.38, k)
	v.zOff = lerp(0, 0.28, k)
	v.tF = lerp(0, 16, k) + sway * 0.7; v.tY = lerp(0, -38, k); v.waistY = -26 * k; v.waistF = 10 * k
	v.nY = lerp(0, 34, k); v.nF = -10 * k
	v.raF = lerp(10, -34, k); v.raA = lerp(6, 32, k); v.raY = -16 * k; v.rElbow = lerp(14, 104, k); v.rWrist = 14 * k
	v.laF = lerp(10, 84, k); v.laA = lerp(-6, -10, k); v.laY = -12 * k; v.lElbow = lerp(14, 18, k)
	v.llF = lerp(4, 28, k); v.llA = -14 * k; v.lKnee = 46 * k
	v.rlF = lerp(-4, -24, k); v.rlA = 14 * k; v.rKnee = 42 * k
	return v
end

POSES.gauntlet_punch = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	if cu < 0.16 then
		local k = sm(cu / 0.16)
		v.yOff = lerp(-0.20, -0.36, k); v.zOff = 0.24 * k
		v.tF = 14; v.tY = lerp(-24, -40, k); v.waistY = -24 * k
		v.raF = -30; v.raA = 28; v.rElbow = 102
		v.laF = 78; v.lElbow = 20
		v.llF = 24; v.lKnee = 42; v.rlF = -22; v.rKnee = 36
	elseif cu < 0.40 then
		local k = easeOutCubic((cu - 0.16) / 0.24)
		v.yOff = lerp(-0.36, -0.30, k); v.zOff = lerp(0.24, -0.42, k)
		v.tF = lerp(14, 24, k); v.tY = lerp(-40, 38, k); v.waistF = 14 * k; v.waistY = lerp(-24, 26, k)
		v.raF = lerp(-30, 108, k); v.raA = lerp(28, -8, k); v.rElbow = lerp(102, 8, k); v.rWrist = 10 * k
		v.laF = lerp(78, -22, k); v.laA = -16; v.lElbow = lerp(20, 96, k)
		v.llF = lerp(24, 34, k); v.llA = -14; v.lKnee = lerp(42, 48, k)
		v.rlF = lerp(-22, -34, k); v.rlA = 14; v.rKnee = lerp(36, 14, k)
	else
		local k = sm(clamp((cu - 0.40) / 0.40, 0, 1))
		v.yOff = lerp(-0.30, -0.22, k); v.zOff = lerp(-0.42, -0.25, k)
		v.tF = lerp(24, 18, k) + sway; v.tY = lerp(38, 28, k); v.waistF = 10; v.waistY = 18
		v.raF = lerp(108, 96, k); v.raA = -6; v.rElbow = lerp(8, 16, k)
		v.laF = -18; v.laA = -16; v.lElbow = 88
		v.llF = 30; v.llA = -14; v.lKnee = 42; v.rlF = -28; v.rlA = 14; v.rKnee = 16
	end
	v.nY = -v.tY * 0.65; v.nF = -8
	return v
end

POSES.gut_punch_fold = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local k = if cu < 0.22 then easeOutBack(cu / 0.22, 1.35) else 1.0
	local v = zeroVec()
	v.yOff = -0.44 * k
	v.zOff = 0.46 * k
	v.tF = 56 * k + sway * 0.8; v.waistF = 48 * k; v.nF = 24 * k; v.nS = 6 * k
	v.laF = 68 * k; v.laA = 14 * k; v.laY = -28 * k; v.lElbow = 112 * k
	v.raF = 68 * k; v.raA = -14 * k; v.raY = 28 * k; v.rElbow = 112 * k
	v.llF = 28 * k; v.llA = -10 * k; v.lKnee = 62 * k
	v.rlF = 24 * k; v.rlA = 10 * k; v.rKnee = 58 * k
	return v
end

POSES.wall_slam_back = function(cu: number, _evalT: number, _profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local impact = if cu < 0.18 then easeOutBack(cu / 0.18, 1.5) else 1.0
	local vib = if cu < 0.45 then math.sin(cu * 48) * (1 - cu / 0.45) * 3.0 else 0
	local v = zeroVec()
	v.yOff = 0.08 * impact
	v.zOff = 0.35 * impact
	v.tF = -24 * impact + vib; v.waistF = -16 * impact; v.nF = -26 * impact
	v.laF = 22 * impact; v.laA = -68 * impact; v.lElbow = 24 * impact
	v.raF = 22 * impact; v.raA = 68 * impact; v.rElbow = 24 * impact
	v.llF = 18 * impact; v.llA = -22 * impact; v.lKnee = 34 * impact
	v.rlF = 14 * impact; v.rlA = 22 * impact; v.rKnee = 38 * impact
	return v
end

POSES.wall_slide_down = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local k = sm(clamp(cu / 0.55, 0, 1))
	local v = zeroVec()
	v.yOff = lerp(-0.18, -0.78, k)
	v.tF = lerp(4, 26, k) + sway * 0.7; v.waistF = lerp(2, 18, k); v.nF = lerp(8, 34, k)
	v.laF = lerp(34, 54, k); v.laA = -24; v.lElbow = lerp(30, 48, k)
	v.raF = lerp(28, 48, k); v.raA = 28; v.rElbow = lerp(34, 54, k)
	v.llF = lerp(24, 74, k); v.llA = -14; v.lKnee = lerp(42, 96, k)
	v.rlF = lerp(20, 66, k); v.rlA = 14; v.rKnee = lerp(38, 88, k)
	return v
end

POSES.limp_spike_slide = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * 1.4, profile.phase)
	local roll = math.sin(cu * math.pi * 2.2 + profile.phase) * 10
	local v = zeroVec()
	v.yOff = -0.45
	v.rPitch = -76; v.rRoll = roll
	v.tF = -14 + sway * 3; v.tS = sway * 5; v.waistF = -18 + sway * 4; v.nF = 18; v.nS = -12 + sway * 4
	v.laF = 118 + sway * 10; v.laA = -28; v.lElbow = 38 + sway * 8
	v.raF = 142 - sway * 8; v.raA = 22; v.rElbow = 24 - sway * 6
	v.llF = 26 + sway * 6; v.llA = -16; v.lKnee = 64 + sway * 8
	v.rlF = -14 - sway * 6; v.rlA = 18; v.rKnee = 42 - sway * 6
	return v
end

POSES.chasm_dive = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local flutter = math.sin(evalT * 14 + profile.phase) * 4.5
	local k = easeOutCubic(clamp(cu / 0.28, 0, 1))
	local v = zeroVec()
	v.tF = lerp(20, 74, k) + flutter * 0.3; v.waistF = 22 * k; v.nF = -44 * k
	v.raF = lerp(60, 152, k) + flutter * 0.5; v.raA = 12; v.rElbow = 14
	v.laF = lerp(20, -34, k) - flutter; v.laA = -26; v.lElbow = 32
	v.llF = -28 * k + flutter; v.llA = -10; v.lKnee = 22 + flutter
	v.rlF = -44 * k - flutter; v.rlA = 10; v.rKnee = 48 - flutter
	return v
end

-- === CATEGORY 5: LOCOMOTION (ZERO-SLIDE STRIDE-LOCKED) ===
local function solveLocomotion(poseName: string, _cu: number, evalT: number, profile: ActorProfile, o: PoseSolveOpts): PoseVec
	local v = zeroVec()
	local isRun = (poseName == "run")
	local isSneak = (poseName == "sneak")
	local mScale = clamp(if o.motionScale == nil then 1.0 else o.motionScale, 0, 1)
	local wp = o.walkPhase or (evalT * (if isRun then 9.5 elseif isSneak then 4.8 else 6.4) * profile.speedScale + profile.phase)
	local sw = math.sin(wp) * mScale
	local ampLeg = if isRun then 38 elseif isSneak then 18 else 24
	local ampArm = if isRun then 32 elseif isSneak then 10 else 18
	v.yOff = (if isSneak then -0.22 else 0) + math.abs(math.cos(wp)) * (if isRun then 0.18 else 0.10) * mScale
	v.tF = (if isRun then 10 elseif isSneak then 16 else 4) * mScale + math.abs(sw) * 2
	v.tS = (o.bankDeg or 0)
	v.tY = sw * 4
	v.llF = sw * ampLeg; v.rlF = -sw * ampLeg
	v.lKnee = math.max(0, -sw) * (if isRun then 48 else 26) + 8 * mScale
	v.rKnee = math.max(0, sw) * (if isRun then 48 else 26) + 8 * mScale
	v.laF = if o.holdLeftArm then 72 elseif isSneak then 28 - sw * ampArm else -sw * ampArm
	v.laA = if o.holdLeftArm then -4 else -5
	v.lElbow = if o.holdLeftArm then 52 elseif isRun then 64 else 18
	v.raF = if (o.holdRightArm or poseName == "umbrella_walk") then 72 elseif isSneak then 28 + sw * ampArm else sw * ampArm
	v.raA = if (o.holdRightArm or poseName == "umbrella_walk") then 4 else 5
	v.rElbow = if (o.holdRightArm or poseName == "umbrella_walk") then 52 elseif isRun then 64 else 18
	return v
end

POSES.walk = function(cu, evalT, profile, o) return solveLocomotion("walk", cu, evalT, profile, o) end
POSES.walk_hold_prop = function(cu, evalT, profile, o) return solveLocomotion("walk_hold_prop", cu, evalT, profile, o) end
POSES.run = function(cu, evalT, profile, o) return solveLocomotion("run", cu, evalT, profile, o) end
POSES.sneak = function(cu, evalT, profile, o) return solveLocomotion("sneak", cu, evalT, profile, o) end
POSES.umbrella_walk = function(cu, evalT, profile, o) return solveLocomotion("umbrella_walk", cu, evalT, profile, o) end

POSES.stumble_back = function(cu: number, _evalT: number, _profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local v = zeroVec()
	local k = easeOutBack(clamp(cu / 0.35, 0, 1), 1.35)
	local step = math.sin(cu * math.pi * 3.0) * (1 - cu * 0.5)
	v.yOff = -0.10 * k
	v.tF = lerp(0, -14, k) + step * 4; v.nF = 10 * k
	v.laF = 48 + step * 20; v.laA = -24; v.lElbow = 42
	v.raF = 44 - step * 18; v.raA = 22; v.rElbow = 42
	v.llF = -14 + step * 18; v.rlF = 14 - step * 18
	v.lKnee = 24; v.rKnee = 24
	return v
end

-- === CATEGORY 6: SEATED / KNEELING ===
POSES.kneel_tend = function(cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = zeroVec()
	local k = sm(clamp(cu / 0.28, 0, 1))
	v.yOff = lerp(0, -0.34, k); v.tF = lerp(8, 32, k) + sway * 1.1; v.nF = lerp(-4, -14, k)
	v.laF = lerp(18, 68, k); v.laA = lerp(-12, -16, k); v.laY = -20; v.lElbow = lerp(18, 42, k)
	v.raF = lerp(18, 68, k); v.raA = lerp(12, 16, k); v.raY = 20; v.rElbow = lerp(18, 42, k)
	v.llF = lerp(4, 18, k); v.rlF = lerp(-4, -14, k); v.lKnee = 54 * k; v.rKnee = 72 * k
	return v
end

POSES.sit_desk = function(_cu: number, evalT: number, profile: ActorProfile, _o: PoseSolveOpts): PoseVec
	local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
	local v = copyVec(SIT_VARIANTS[profile.sitVariant] or SIT_VARIANTS[1])
	v.tF += sway * 1.2
	v.nY += math.sin(evalT * 1.2 + profile.phase) * 4.0
	return v
end

Engine.POSES = POSES

local POSE_ALIASES: { [string]: string } = {
	nod_promise = "listen_nod",
	raise_arms_reveal = "heroic_resolve",
	shock_hands = "recoil_shock",
	book_touch = "inspect_low",
	hand_inspect = "reach_grab",
	book_hold_open = "hold_object_chest",
	carry_two_hands = "hold_object_chest",
	door_slam_push = "push_heavy",
	knife_ready = "melee_ready",
	knife_flurry = "melee_flurry",
	cast_fire = "cast_power",
	throw_fireball = "throw_power",
	kneel_comfort = "kneel_tend",
	comfort_lean = "kneel_tend",
	sit_variant = "sit_desk",
	sit = "sit_desk",
}

-- Universal Pose Evaluator (R6 + R15)
function Engine.solvePose(poseName: string, u: number, evalT: number, profile: ActorProfile, opts: PoseSolveOpts?): PoseVec
	local p = string.lower(poseName or "idle")
	local canonical = POSE_ALIASES[p] or p
	local o: PoseSolveOpts = opts or {}
	local cu = clamp(u, 0, 1)

	local fn = POSES[canonical]
	local v: PoseVec
	if fn then
		v = fn(cu, evalT, profile, o)
	else
		local sway = organicSway(evalT * profile.speedScale, profile.phase) * profile.ampScale
		local legSign = if profile.yawBias >= 0 then 1 else -1
		v = zeroVec()
		v.tF = sway * 1.3; v.laF = 4; v.laA = -4; v.raF = 4; v.raA = 4
		v.llF = 4 * legSign; v.rlF = -4 * legSign
	end

	if o.torsoYawBias then v.tY += o.torsoYawBias end
	if o.headYawOffset then v.nY += clamp(o.headYawOffset, -48, 48) end
	if o.headPitchOffset then v.nF += clamp(o.headPitchOffset, -32, 32) end

	return v
end

-- Helper: blend two joint CFrame tables using quaternion CFrame:Lerp (Slerp)
local function slerpJointDeltas(a: { [string]: CFrame }, b: { [string]: CFrame }, alpha: number): { [string]: CFrame }
	local u = clamp(alpha, 0, 1)
	local out: { [string]: CFrame } = {}
	for k, cfB in pairs(b) do
		local cfA = a[k]
		out[k] = if cfA then cfA:Lerp(cfB, u) else cfB
	end
	return out
end

-- Master per-frame rig evaluator (supports R6 + Seamless R15, Motor6D.Transform, Scrubbed Clips, Hitstop, Dynamics, Upper/Lower Layering, 3D World-Space Gaze, Custom Keyframes, beats[], stride lock, & Time-Freeze!)
function Engine.evalActor(rec: RigRecord, spec: {
	shotId: string,
	shotT0: number,
	shotT1: number,
	evalT: number,
	pose: string?,
	lowerPose: string?,
	upperPose: string?,
	upperWeight: number?,
	keyframes: { PartialPoseKeyframe }?,
	beats: { { u: number?, t: number?, pose: string, upperPose: string?, lowerPose: string?, blend: number? } }?,
	blendInSec: number?,
	walkDistStuds: number?,
	strideStuds: number?,
	motionScale: number?,
	bankDeg: number?,
	holdRightArm: boolean?,
	holdLeftArm: boolean?,
	lookAtWorldPos: Vector3?,
	headYawOffset: number?,
	headPitchOffset: number?,
	torsoYawBias: number?,
	-- v2.0.0 optional combat fields
	useTransform: boolean?,
	additiveTransform: boolean?,
	useQuaternionBlend: boolean?,
	clip: AnimationClip?,
	clipLoop: boolean?,
	clipWeight: number?,
	clipDirectSample: boolean?,
	hitstops: { HitstopWindow }?,
	hitJitter: Vector3?,
	stepFps: number?,
	dynamics: { f: number?, z: number?, r: number? }?,
})
	if not spec.clip then
		Engine.stopRobloxAnimator(rec.hum)
	end

	local isR15 = if rec.isR15 ~= nil then rec.isR15 else isRigR15(rec.model)
	rec.isR15 = isR15

	if rec.lastShotId ~= spec.shotId then
		rec.prevShotEndAngles = if rec.lastAngles then copyVec(rec.lastAngles) else nil
		rec.prevShotJointCFs = rec.lastJointCFs
		rec.lastShotId = spec.shotId
		if string.lower(spec.pose or "") ~= "frozen" then
			rec.frozenAngles = nil
		end
	end

	-- Apply hitstop & stepped quantization if provided
	local clockT = spec.evalT
	local clockJitter = spec.hitJitter or Vector3.zero
	if spec.hitstops or spec.stepFps then
		local ct, _hw, hj = Engine.evalCombatClocks(spec.evalT, {
			hitstops = spec.hitstops,
			stepFps = spec.stepFps,
		}, rec.model.Name)
		clockT = ct
		clockJitter += hj
	end

	-- Optional deterministic AnimationClip scrubber (can run alone OR under additive procedural layering)
	if spec.clip then
		local clipLocalT = math.max(0, clockT - spec.shotT0)
		Engine.evalAnimationClip(rec, spec.clip, clipLocalT, {
			loop = spec.clipLoop,
			weight = spec.clipWeight,
			directSample = spec.clipDirectSample,
		})
		if not spec.pose and not spec.upperPose and not spec.keyframes and not spec.lookAtWorldPos then
			rec.prevActionT = clockT
			return
		end
	end

	local shotDur = math.max(0.01, spec.shotT1 - spec.shotT0)
	local shotElapsed = math.max(0, clockT - spec.shotT0)
	local rawU = clamp(shotElapsed / shotDur, 0, 1)

	local activePose = spec.pose or "idle"
	local activeLower = spec.lowerPose
	local activeUpper = spec.upperPose
	local localU = rawU
	local prevBeatPose: string? = nil
	local beatElapsedSec = 0
	local beatBlendSec = 0.12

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
		activeLower = spec.beats[chosen].lowerPose or activeLower
		activeUpper = spec.beats[chosen].upperPose or activeUpper
		localU = clamp((rawU - bStart) / math.max(0.01, bEnd - bStart), 0, 1)
		if chosen > 1 then
			prevBeatPose = spec.beats[chosen - 1].pose or spec.pose or "idle"
			beatElapsedSec = math.max(0, (rawU - bStart) * shotDur)
			beatBlendSec = spec.beats[chosen].blend or 0.12
		end
	end

	local extraHeadYaw = spec.headYawOffset or 0
	local extraHeadPitch = spec.headPitchOffset or 0
	local extraTorsoYaw = spec.torsoYawBias or 0
	if spec.lookAtWorldPos and rec.hrp then
		local gy, gp, gt = Engine.computeWorldGaze(rec.hrp.CFrame, spec.lookAtWorldPos)
		extraHeadYaw += gy
		extraHeadPitch += gp
		extraTorsoYaw += gt
	end

	local targetVec: PoseVec
	if string.lower(activePose) == "frozen" then
		if not rec.frozenAngles then
			rec.frozenAngles = if rec.lastAngles then copyVec(rec.lastAngles) else copyVec(FROZEN_PRESETS[(rec.profile.hash % #FROZEN_PRESETS) + 1])
		end
		targetVec = rec.frozenAngles :: PoseVec
	else
		local wp: number? = nil
		if spec.walkDistStuds and spec.walkDistStuds > 0.05 then
			local locoPose = string.lower(activeLower or activePose)
			local isRunPose = (locoPose == "run")
			local stride = spec.strideStuds or (if isRunPose then 2.65 else 2.25)
			wp = (spec.walkDistStuds / stride) * math.pi * 2 + rec.profile.phase * 0.25
		end
		local poseOpts: PoseSolveOpts = {
			walkPhase = wp,
			motionScale = spec.motionScale,
			bankDeg = spec.bankDeg,
			holdRightArm = spec.holdRightArm,
			holdLeftArm = spec.holdLeftArm,
			headYawOffset = extraHeadYaw,
			headPitchOffset = extraHeadPitch,
			torsoYawBias = extraTorsoYaw,
		}

		if spec.keyframes and #spec.keyframes > 0 then
			local baseVec = Engine.solvePose(activeLower or activePose, localU, clockT, rec.profile, poseOpts)
			targetVec = Engine.composeKeyframes(spec.keyframes, localU, baseVec)
			if extraHeadYaw ~= 0 then targetVec.nY = clamp(targetVec.nY + extraHeadYaw, -48, 48) end
			if extraHeadPitch ~= 0 then targetVec.nF = clamp(targetVec.nF + extraHeadPitch, -32, 32) end
			if extraTorsoYaw ~= 0 then targetVec.tY += extraTorsoYaw end
		elseif activeLower and activeUpper then
			local lowerVec = Engine.solvePose(activeLower, localU, clockT, rec.profile, {
				walkPhase = wp, motionScale = spec.motionScale, bankDeg = spec.bankDeg,
			})
			local upperVec = Engine.solvePose(activeUpper, localU, clockT, rec.profile, poseOpts)
			targetVec = Engine.layerUpperOverLower(lowerVec, upperVec, spec.upperWeight)
		else
			targetVec = Engine.solvePose(activePose, localU, clockT, rec.profile, poseOpts)
		end

		if prevBeatPose and beatBlendSec > 0.005 and beatElapsedSec < beatBlendSec then
			local prevVec: PoseVec
			if string.lower(prevBeatPose) == "frozen" then
				prevVec = if rec.frozenAngles then rec.frozenAngles else copyVec(FROZEN_PRESETS[(rec.profile.hash % #FROZEN_PRESETS) + 1])
			else
				prevVec = Engine.solvePose(prevBeatPose, 1.0, clockT, rec.profile, poseOpts)
			end
			targetVec = blendVec(prevVec, targetVec, sm(beatElapsedSec / beatBlendSec))
		end
	end

	-- Optional Second-Order Dynamics filter on pose angles
	if spec.dynamics then
		local dynState = rec.dynamicsState
		if not dynState then
			dynState = {}
			rec.dynamicsState = dynState
		end
		local df = spec.dynamics.f or 4.2
		local dz = spec.dynamics.z or 0.55
		local dr = spec.dynamics.r or -1.2
		local channels = {
			"yOff", "tF", "tS", "tY", "nF", "nS", "nY",
			"laF", "laA", "laY", "raF", "raA", "raY",
			"llF", "rlF", "lElbow", "rElbow", "lKnee", "rKnee",
			"waistF", "waistS", "waistY", "wPitch", "wYaw", "wRoll",
		}
		local tvAny = (targetVec :: any) :: { [string]: any }
		for _, ch in ipairs(channels) do
			local val = tvAny[ch] :: number?
			if val ~= nil then
				local solver = dynState[ch]
				if not solver then
					solver = Engine.createSecondOrder(df, dz, dr, val)
					dynState[ch] = solver
				end
				tvAny[ch] = solver:eval(clockT, val, spec.shotId, nil)
			end
		end
	end

	local lowerPose = string.lower(activeLower or activePose)
	local isSeated = (lowerPose == "sit_desk" or lowerPose == "sit_variant" or lowerPose == "sit")

	local bIn = spec.blendInSec or 0.12
	local isBlendingShot = (rec.prevShotEndAngles ~= nil and bIn > 0.005 and shotElapsed < bIn and string.lower(activePose) ~= "frozen")
	local shotBlendAlpha = if isBlendingShot then sm(shotElapsed / bIn) else 1.0

	local outVec = if isBlendingShot and rec.prevShotEndAngles
		then blendVec(rec.prevShotEndAngles, targetVec, shotBlendAlpha)
		else targetVec

	-- Compute joint CFrames & apply quaternion CFrame:Lerp during shot crossfades to eliminate Euler gimbal wobble
	local targetDeltas = computeJointDeltas(rec, targetVec, isSeated, isR15, clockJitter)
	local outDeltas = targetDeltas
	if isBlendingShot and spec.useQuaternionBlend ~= false and rec.prevShotJointCFs then
		outDeltas = slerpJointDeltas(rec.prevShotJointCFs, targetDeltas, shotBlendAlpha)
	elseif isBlendingShot and rec.prevShotEndAngles then
		outDeltas = computeJointDeltas(rec, outVec, isSeated, isR15, clockJitter)
	end

	local useTransform = (spec.useTransform == true) or (spec.clip ~= nil)
	local additiveTransform = (spec.additiveTransform == true) or (spec.clip ~= nil)

	rec.lastAngles = copyVec(outVec)
	rec.lastJointCFs = outDeltas
	rec.prevActionT = clockT

	applyJointDeltas(rec, outDeltas, isR15, useTransform, additiveTransform)
end

return Engine
