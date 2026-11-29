--!strict
-- Camera90DegDirector.client.luau (v1.3.0 — 90° Roll, Catmull-Rom/Orbit/WhipPan, Off-Axis Distance-Aware CamFill & Optional Subject DOF)
-- Place in StarterPlayerScripts.
-- Combines:
--   1. Simply Azan (ovra.pro/roblox): 90-degree camera roll `CFrame.lookAt(pos, target) * CFrame.Angles(0, 0, math.rad(90 + dutch))`
--      so landscape 1920x1080 Studio captures native full-res 1080x1920 vertical 60 FPS video in real time!
--   2. laSenu/roblox-in-this-town: Catmull-Rom position spline + shortest-arc yaw/pitch interpolation + player-camera defaults.
--   3. Off-axis distance-scaled CamFill (never blasts daylight or close-up chests) + white sync-flash at t=[-0.5..-0.4s] + FaceKeep preloader.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local ContentProvider = game:GetService("ContentProvider")

export type CameraKeyframe = {
	t: number,
	pos: Vector3,
	lookAt: Vector3,
	fov: number?,
	dutchDeg: number?, -- e.g. 5 or -5 on tension shots; 0 default
	cut: boolean?,     -- true = hard cut at t; false = smooth interpolated glide
	moveMode: string?, -- "catmull_glide" | "push_in" | "pull_back" | "orbit" | "whip_pan" | "static"
	shakeAmp: number?, -- optional handheld / impact impulse amplitude in studs
	dofBlur: number?,  -- optional distant bokeh strength (0 = crisp full depth; 0.12..0.28 = shallow focus)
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
	-- Close-ups & narrow FOV scale fill down so chests/skins never flash-clip; >12 studs stays fuller for night streets
	local distScale = math.clamp(dist / 12.0, 0.20, 1.0)
	local fovScale = math.clamp(fov / 60.0, 0.65, 1.05)
	local eff = fillNum * distScale * fovScale
	if eff <= 0.02 then
		camFillLight.Enabled = false
		camFillLight.Brightness = 0
	else
		camFillLight.Enabled = true
		camFillLight.Brightness = eff
		-- +X on +90° Z-rolled camera = portrait UP; -Y = portrait RIGHT -> 35° off-axis upper-right fill instead of flat nose flash
		camFillPart.CFrame = cf * CFrame.new(2.2, -1.6, -2.4)
	end
end

-- 3. Sync-Flash Overlay (Black pre-roll -> 100ms pure white flash at [-0.50, -0.40] -> transparent at t=0.00)
-- Allows `capture_90deg_win.py finish` to auto-trim to the exact millisecond of t=0.00!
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
		img.Position = UDim2.new(0, -10, 0, -10 - i * 3) -- off-screen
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

-- 5. Helper for overhead rule tags ("70%", "$2,003", "3'0\"") compensated for the 90° camera roll!
local function attachRolledHeadTag(head: BasePart, text: string, textColor: Color3?): BillboardGui
	local bb = Instance.new("BillboardGui")
	bb.Name = "RuleTag90"
	bb.Adornee = head
	bb.MaxDistance = 300
	bb.AlwaysOnTop = false -- CRITICAL: true makes background crowd tags bleed through foreground faces!
	bb.ClipsDescendants = false
	bb.Size = UDim2.fromScale(2.2, 4.4)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 2.8, 0)

	local lbl = Instance.new("TextLabel")
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.Position = UDim2.fromScale(0.5, 0.5)
	-- Wide 4.4 x 2.2 pre-rotation layout box becomes upright 2.2 x 4.4 after +90 deg CW rotation!
	lbl.Size = UDim2.fromScale(2.0, 0.5)
	lbl.BackgroundTransparency = 1
	lbl.Rotation = 90 -- Compensates for +90° Z-rolled camera so text stands upright after FFmpeg transpose=2!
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

-- 6. Catmull-Rom + Shortest-Arc Yaw/Pitch Math (prevents sky/floor camera flip during wide turns)
local function catmullRom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u: number): Vector3
	local u2 = u * u
	local u3 = u2 * u
	return 0.5 * (
		(2 * p1)
		+ (-p0 + p2) * u
		+ (2 * p0 - 5 * p1 + 4 * p2 - p3) * u2
		+ (-p0 + 3 * p1 - 3 * p2 + p3) * u3
	)
end

local function dirToYawPitch(dir: Vector3): (number, number)
	local unit = dir.Magnitude > 1e-4 and dir.Unit or Vector3.new(0, 0, -1)
	local yaw = math.atan2(-unit.X, -unit.Z)
	local pitch = math.asin(math.clamp(unit.Y, -0.999, 0.999))
	return yaw, pitch
end

local function lerpAngleShortest(a: number, b: number, u: number): number
	local diff = (b - a + math.pi) % (2 * math.pi) - math.pi
	return a + diff * u
end

local function smoothstep(u: number): number
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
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

local function evalCamera90(keys: { CameraKeyframe }, t: number, roll90: boolean): (CFrame, number, Vector3, number)
	local n = #keys
	if n == 0 then
		local l0 = Vector3.new(0, 4, 0)
		return CFrame.lookAt(Vector3.new(0, 10, 14), l0) * CFrame.Angles(0, 0, roll90 and math.rad(90) or 0), 62, l0, 0
	end
	if n == 1 or t <= keys[1].t then
		local k = keys[1]
		local roll = (roll90 and 90 or 0) + (k.dutchDeg or 0)
		return CFrame.lookAt(k.pos, k.lookAt) * CFrame.Angles(0, 0, math.rad(roll)), k.fov or 62, k.lookAt, k.dofBlur or 0
	end
	if t >= keys[n].t then
		local k = keys[n]
		local roll = (roll90 and 90 or 0) + (k.dutchDeg or 0)
		return CFrame.lookAt(k.pos, k.lookAt) * CFrame.Angles(0, 0, math.rad(roll)), k.fov or 62, k.lookAt, k.dofBlur or 0
	end

	local idx = 1
	for i = 1, n - 1 do
		if t >= keys[i].t and t < keys[i + 1].t then
			idx = i
			break
		end
	end

	local k1, k2 = keys[idx], keys[idx + 1]
	if k2.cut then
		local roll = (roll90 and 90 or 0) + (k1.dutchDeg or 0)
		return CFrame.lookAt(k1.pos, k1.lookAt) * CFrame.Angles(0, 0, math.rad(roll)), k1.fov or 62, k1.lookAt, k1.dofBlur or 0
	end

	local rawU = math.clamp((t - k1.t) / math.max(k2.t - k1.t, 1e-4), 0, 1)
	local mode = k1.moveMode or "catmull_glide"
	local u = if mode == "whip_pan" then easeInOutQuint(rawU) elseif mode == "static" then 0 else smoothstep(rawU)

	local pos: Vector3
	if mode == "orbit" then
		pos = orbitLerp(k1.pos, k2.pos, k1.lookAt, k2.lookAt, u)
	elseif mode == "catmull_glide" then
		local p0 = (idx > 1 and not k1.cut) and keys[idx - 1].pos or k1.pos
		local p3 = (idx + 2 <= n and not keys[idx + 2].cut) and keys[idx + 2].pos or k2.pos
		pos = catmullRom(p0, k1.pos, k2.pos, p3, u)
	else
		pos = k1.pos:Lerp(k2.pos, u)
	end

	-- Optional deterministic handheld breath / impact shake (strictly driven by t, safe under FilmTimeScale)
	local sAmp = k1.shakeAmp or 0
	if sAmp > 1e-4 then
		pos += Vector3.new(
			math.sin(t * 23.0) * sAmp * 0.6,
			math.cos(t * 17.3) * sAmp * 0.5,
			math.sin(t * 31.1 + 1.2) * sAmp * 0.35
		)
	end

	local lookPos = k1.lookAt:Lerp(k2.lookAt, u)
	local yaw1, pitch1 = dirToYawPitch(k1.lookAt - k1.pos)
	local yaw2, pitch2 = dirToYawPitch(k2.lookAt - k2.pos)
	local yaw = lerpAngleShortest(yaw1, yaw2, u)
	local pitch = pitch1 + (pitch2 - pitch1) * u

	local fov = (k1.fov or 62) + ((k2.fov or 62) - (k1.fov or 62)) * u
	local dutch = (k1.dutchDeg or 0) + ((k2.dutchDeg or 0) - (k1.dutchDeg or 0)) * u
	local rollRad = math.rad((roll90 and 90 or 0) + dutch)
	local dof = (k1.dofBlur or 0) + ((k2.dofBlur or 0) - (k1.dofBlur or 0)) * u

	local baseCF = CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
	return baseCF * CFrame.Angles(0, 0, rollRad), fov, lookPos, dof
end

-- 7. Stage Shot 1 immediately on load & bind to RenderStepped right after Roblox camera priority
local planMod = ReplicatedStorage:FindFirstChild("ShotPlan")
local plan = if planMod and planMod:IsA("ModuleScript") then require(planMod) else { keys = {}, duration = 0, roll90 = true }
if plan.faceAssets then
	preloadFaceTextures(plan.faceAssets)
end

do
	local initT = if #plan.keys > 0 then plan.keys[1].t else 0
	local cf0, fov0, look0 = evalCamera90(plan.keys, initT, plan.roll90 ~= false)
	cam.FieldOfView = fov0
	cam.CFrame = cf0
	updateOffAxisFill(cf0, look0, fov0)
end

RunService:BindToRenderStep("GneefDirectorCam90", Enum.RenderPriority.Camera.Value + 1, function()
	local goTime = workspace:GetAttribute("FilmGoServerTime") :: number?
	if not goTime then return end
	local t = workspace:GetServerTimeNow() - goTime
	local ts = workspace:GetAttribute("FilmTimeScale")
	local evalT = if type(ts) == "number" and ts > 0 then t * ts else t

	if t < -0.50 then
		syncFrame.BackgroundColor3 = Color3.new(0, 0, 0)
		syncFrame.BackgroundTransparency = 0
		return
	elseif t < -0.40 then
		syncFrame.BackgroundColor3 = Color3.new(1, 1, 1)
		syncFrame.BackgroundTransparency = 0
		return
	elseif t < 0.0 then
		syncFrame.BackgroundColor3 = Color3.new(0, 0, 0)
		syncFrame.BackgroundTransparency = 0
		return
	else
		syncFrame.BackgroundTransparency = 1
	end

	local cf, fov, lookPos, dofBlur = evalCamera90(plan.keys, evalT, plan.roll90 ~= false)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = fov
	cam.CFrame = cf
	updateOffAxisFill(cf, lookPos, fov)

	local dof = Lighting:FindFirstChild("GneefDOF") :: DepthOfFieldEffect?
	if dofBlur > 0.01 then
		if not dof then
			dof = Instance.new("DepthOfFieldEffect")
			dof.Name = "GneefDOF"
			dof.Parent = Lighting
		end
		dof.FocusDistance = math.max(1.5, (cf.Position - lookPos).Magnitude)
		dof.InFocusRadius = math.max(4.5, dof.FocusDistance * 0.45)
		dof.FarIntensity = math.clamp(dofBlur, 0, 0.45)
		dof.NearIntensity = 0
		dof.Enabled = true
	elseif dof and Lighting:GetAttribute("ManualDOFOverride") ~= true then
		dof.Enabled = false
	end
end)

return {
	attachRolledHeadTag = attachRolledHeadTag,
	preloadFaceTextures = preloadFaceTextures,
	evalCamera90 = evalCamera90,
	updateOffAxisFill = updateOffAxisFill,
}
