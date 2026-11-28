--!strict
-- Camera90DegDirector.client.luau
-- Place in StarterPlayerScripts.
-- Combines:
--   1. Simply Azan (ovra.pro/roblox): 90-degree camera roll `CFrame.lookAt(pos, target) * CFrame.Angles(0, 0, math.rad(90 + dutch))`
--      so landscape 1920x1080 Studio captures native full-res 1080x1920 vertical 60 FPS video in real time!
--   2. laSenu/roblox-in-this-town: Catmull-Rom position spline + shortest-arc yaw/pitch interpolation + player-camera defaults.
--   3. Zubairxuba/DirectorCam.client.lua: CoreGui/Topbar/Mouse hide + CamFill face bounce light + white sync-flash at t=[-0.5..-0.4s] + FaceKeep preloader.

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
	dutchDeg: number?, -- e.g. 5 or -5 on 1-in-7 tension shots; 0 default
	cut: boolean?,     -- true = hard cut at t; false = smooth Catmull-Rom glide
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

-- 2. Soft Camera Bounce Fill Light (keeps faces readable in dark @Gneef night scenes without washing out shadows)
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
camFillLight.Range = 14
camFillLight.Brightness = 0.45
camFillLight.Color = Color3.fromRGB(255, 220, 192)
camFillLight.Shadows = false
camFillLight.Parent = camFillPart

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

local function evalCamera90(keys: { CameraKeyframe }, t: number, roll90: boolean): (CFrame, number)
	local n = #keys
	if n == 0 then
		return CFrame.new(0, 10, 14) * CFrame.Angles(0, 0, roll90 and math.rad(90) or 0), 62
	end
	if n == 1 or t <= keys[1].t then
		local k = keys[1]
		local roll = (roll90 and 90 or 0) + (k.dutchDeg or 0)
		return CFrame.lookAt(k.pos, k.lookAt) * CFrame.Angles(0, 0, math.rad(roll)), k.fov or 62
	end
	if t >= keys[n].t then
		local k = keys[n]
		local roll = (roll90 and 90 or 0) + (k.dutchDeg or 0)
		return CFrame.lookAt(k.pos, k.lookAt) * CFrame.Angles(0, 0, math.rad(roll)), k.fov or 62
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
		return CFrame.lookAt(k1.pos, k1.lookAt) * CFrame.Angles(0, 0, math.rad(roll)), k1.fov or 62
	end

	local rawU = (t - k1.t) / math.max(k2.t - k1.t, 1e-4)
	local u = smoothstep(rawU)

	local p0 = (idx > 1 and not k1.cut) and keys[idx - 1].pos or k1.pos
	local p3 = (idx + 2 <= n and not keys[idx + 2].cut) and keys[idx + 2].pos or k2.pos
	local pos = catmullRom(p0, k1.pos, k2.pos, p3, u)

	local yaw1, pitch1 = dirToYawPitch(k1.lookAt - k1.pos)
	local yaw2, pitch2 = dirToYawPitch(k2.lookAt - k2.pos)
	local yaw = lerpAngleShortest(yaw1, yaw2, u)
	local pitch = pitch1 + (pitch2 - pitch1) * u

	local fov = (k1.fov or 62) + ((k2.fov or 62) - (k1.fov or 62)) * u
	local dutch = (k1.dutchDeg or 0) + ((k2.dutchDeg or 0) - (k1.dutchDeg or 0)) * u
	local rollRad = math.rad((roll90 and 90 or 0) + dutch)

	local baseCF = CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
	return baseCF * CFrame.Angles(0, 0, rollRad), fov
end

-- 7. Stage Shot 1 immediately on load & bind to RenderStepped right after Roblox camera priority
local planMod = ReplicatedStorage:FindFirstChild("ShotPlan")
local plan = if planMod and planMod:IsA("ModuleScript") then require(planMod) else { keys = {}, duration = 0, roll90 = true }
if plan.faceAssets then
	preloadFaceTextures(plan.faceAssets)
end

do
	local initT = if #plan.keys > 0 then plan.keys[1].t else 0
	local cf0, fov0 = evalCamera90(plan.keys, initT, plan.roll90 ~= false)
	cam.FieldOfView = fov0
	cam.CFrame = cf0
	camFillPart.CFrame = cf0 * CFrame.new(1.2, 0, -1.5) -- +X on +90° Z-rolled CFrame = portrait UP!
end

RunService:BindToRenderStep("GneefDirectorCam90", Enum.RenderPriority.Camera.Value + 1, function()
	local goTime = workspace:GetAttribute("FilmGoServerTime") :: number?
	if not goTime then return end
	local t = workspace:GetServerTimeNow() - goTime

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

	local cf, fov = evalCamera90(plan.keys, t, plan.roll90 ~= false)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = fov
	cam.CFrame = cf

	-- On +90° Z-rolled camera CFrame, local +X points toward World +Y (portrait UP above lens)
	camFillPart.CFrame = cf * CFrame.new(1.2, 0, -1.5)
	local targetFill = Lighting:GetAttribute("CamFillBrightness")
	if type(targetFill) == "number" then
		camFillLight.Brightness = targetFill
	end
end)

return {
	attachRolledHeadTag = attachRolledHeadTag,
	preloadFaceTextures = preloadFaceTextures,
	evalCamera90 = evalCamera90,
}
