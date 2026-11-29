--!nocheck
-- LiveFaceRig.luau (v3.1 — Canonical Cheek-Hugging Animated Eyes + Scale-Aware + EyeColor Power + RANDOM Crowd Hybrid)
-- Place at ReplicatedStorage.FacePack.LiveFaceRig
-- Features:
--   - Crisp black-outlined white U-shaped sclera hugging the curved R6 Head (radius = 0.602 * scale, angle = ±16°)
--   - Solid matte-black (or custom eye-power colored!) moving capsule pupils (lookAt X/Y + pupilScale + setEyeColor)
--   - Smooth real-time upper eyelid + bold lash bar (natural blinking, chill half-lids, wide shock)
--   - Dynamic expressive bold eyebrows (height + independent tilt per brow)
--   - Clean minimalist cartoon mouth system + lip-sync states
--   - Full RigScale support (works cleanly on 1.0x adults/teens AND 0.72x young kids without clipping!)

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LiveFaceRig = {}

-- SurfaceGui Rotation (clockwise = +):
--   EyeR (viewer's LEFT side):  Angry '\' = +deg,  Sad/Worried/Chill '/' = -deg
--   EyeL (viewer's RIGHT side): Angry '/' = -deg,  Sad/Worried/Chill '\' = +deg
LiveFaceRig.Moods = {
	binh_thuong = {
		topLidR = 0.24, topLidL = 0.24, botLidR = 0.0, botLidL = 0.0,
		browYR = -0.01, browYL = -0.01, browRotR = -7, browRotL = 7,
		gazeX = 0, gazeY = -0.05, pupilScale = 1.0,
		mouth = "smile", happySquint = false, blush = 0,
	},
	vui_tuoi = {
		topLidR = 0.08, topLidL = 0.08, botLidR = 0.0, botLidL = 0.0,
		browYR = -0.06, browYL = -0.06, browRotR = -6, browRotL = 6,
		gazeX = 0, gazeY = 0, pupilScale = 1.04,
		mouth = "smile_big", happySquint = false, blush = 0.25,
	},
	vui_nhe = {
		topLidR = 0.10, topLidL = 0.10, botLidR = 0.0, botLidL = 0.0,
		browYR = -0.05, browYL = -0.05, browRotR = -6, browRotL = 6,
		gazeX = 0, gazeY = 0, pupilScale = 1.04,
		mouth = "smile_big", happySquint = false, blush = 0.2,
	},
	hao_huc = {
		topLidR = 0.0, topLidL = 0.0, botLidR = 0.0, botLidL = 0.0,
		browYR = -0.09, browYL = -0.09, browRotR = -8, browRotL = 8,
		gazeX = 0, gazeY = 0, pupilScale = 1.08,
		mouth = "open_smile", happySquint = false, blush = 0.3,
	},
	cuoi_tit = {
		topLidR = 1.0, topLidL = 1.0, botLidR = 0.0, botLidL = 0.0,
		browYR = -0.06, browYL = -0.06, browRotR = -8, browRotL = 8,
		gazeX = 0, gazeY = 0, pupilScale = 1.0,
		mouth = "open_smile", happySquint = true, blush = 0.35,
	},
	dac_y_nhe = {
		topLidR = 0.36, topLidL = 0.32, botLidR = 0.10, botLidL = 0.10,
		browYR = 0.02, browYL = -0.06, browRotR = 8, browRotL = 6,
		gazeX = 0.50, gazeY = -0.04, pupilScale = 0.96,
		mouth = "smirk", happySquint = false, blush = 0,
	},
	nghi_ngo = {
		topLidR = 0.44, topLidL = 0.26, botLidR = 0.14, botLidL = 0.10,
		browYR = 0.05, browYL = -0.07, browRotR = 12, browRotL = 5,
		gazeX = 0.65, gazeY = 0, pupilScale = 0.94,
		mouth = "flat", happySquint = false, blush = 0,
	},
	tuc_nhe = {
		topLidR = 0.34, topLidL = 0.34, botLidR = 0.08, botLidL = 0.08,
		browYR = 0.06, browYL = 0.06, browRotR = 18, browRotL = -18,
		gazeX = 0, gazeY = 0, pupilScale = 0.92,
		mouth = "frown", happySquint = false, blush = 0,
	},
	buon_nhe = {
		topLidR = 0.30, topLidL = 0.30, botLidR = 0.0, botLidL = 0.0,
		browYR = -0.01, browYL = -0.01, browRotR = -16, browRotL = 16,
		gazeX = 0, gazeY = 0.30, pupilScale = 1.0,
		mouth = "frown", happySquint = false, blush = 0.12,
	},
	lo_lang_nhe = {
		topLidR = 0.06, topLidL = 0.06, botLidR = 0.08, botLidL = 0.08,
		browYR = -0.05, browYL = -0.05, browRotR = -18, browRotL = 18,
		gazeX = -0.45, gazeY = 0.06, pupilScale = 0.80,
		mouth = "worry", happySquint = false, blush = 0.22,
	},
	ngac_nhien_nhe = {
		topLidR = 0.0, topLidL = 0.0, botLidR = 0.0, botLidL = 0.0,
		browYR = -0.10, browYL = -0.10, browRotR = -9, browRotL = 9,
		gazeX = 0, gazeY = 0.04, pupilScale = 0.72,
		mouth = "o", happySquint = false, blush = 0,
	},
	mat_do = {
		topLidR = 0.46, topLidL = 0.46, botLidR = 0.0, botLidL = 0.0,
		browYR = 0.04, browYL = 0.04, browRotR = 0, browRotL = 0,
		gazeX = 0, gazeY = 0, pupilScale = 0.94,
		mouth = "flat", happySquint = false, blush = 0,
	},
	nham_mat = {
		topLidR = 1.0, topLidL = 1.0, botLidR = 0.0, botLidL = 0.0,
		browYR = 0.02, browYL = 0.02, browRotR = -4, browRotL = 4,
		gazeX = 0, gazeY = 0, pupilScale = 1.0,
		mouth = "flat", happySquint = false, blush = 0,
	},
	run_so = {
		topLidR = 0.0, topLidL = 0.0, botLidR = 0.08, botLidL = 0.08,
		browYR = -0.07, browYL = -0.07, browRotR = -20, browRotL = 20,
		gazeX = 0, gazeY = 0.04, pupilScale = 0.70,
		mouth = "worry_wave", happySquint = false, blush = 0.14,
	},
	quyet_tam = {
		topLidR = 0.28, topLidL = 0.28, botLidR = 0.10, botLidL = 0.10,
		browYR = 0.05, browYL = 0.05, browRotR = 16, browRotL = -16,
		gazeX = 0, gazeY = 0, pupilScale = 0.94,
		mouth = "grit_teeth", happySquint = false, blush = 0,
	},
}

local CANVAS_W = 200
local CANVAS_H = 260
local EYE_W = 148
local EYE_H = 128
local EYE_TOP_OPEN = 84
local EYE_BOT_OPEN = EYE_TOP_OPEN + EYE_H
local STROKE_PX = 6

local function makeCorner(parent, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = r
	c.Parent = parent
end

local function makePlate(head, name, size, offsetCF, canvasSize)
	local plate = Instance.new("Part")
	plate.Name = name
	plate.Size = size
	plate.Transparency = 1
	plate.CanCollide = false
	plate.CanQuery = false
	plate.CanTouch = false
	plate.CastShadow = false
	plate.Massless = true
	plate.Anchored = false
	plate.CFrame = head.CFrame * offsetCF

	local weld = Instance.new("Weld")
	weld.Name = name .. "_Weld"
	weld.Part0 = head
	weld.Part1 = plate
	weld.C0 = offsetCF
	weld.C1 = CFrame.new()
	weld.Parent = plate

	local gui = Instance.new("SurfaceGui")
	gui.Name = "Gui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = canvasSize
	gui.LightInfluence = 0.65
	gui.Brightness = 1
	gui.MaxDistance = 500
	gui.AlwaysOnTop = false
	gui.ClipsDescendants = false
	gui.Parent = plate

	local root = Instance.new("Frame")
	root.Name = "Root"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Parent = gui

	-- Optional dedicated Bloom-layer SurfaceGui on the exact same curved plate so ONLY the colored iris glows under Future Bloom (zero sclera blowout, zero misalignment!)
	if name == "EyeRPlate" or name == "EyeLPlate" then
		local glowGui = Instance.new("SurfaceGui")
		glowGui.Name = "GlowGui"
		glowGui.Face = Enum.NormalId.Front
		glowGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		glowGui.CanvasSize = canvasSize
		glowGui.LightInfluence = 0
		glowGui.Brightness = 2.9
		glowGui.MaxDistance = 500
		glowGui.AlwaysOnTop = false
		glowGui.ClipsDescendants = false
		glowGui.Enabled = false
		pcall(function() glowGui.ZOffset = 0.004 end)
		glowGui.Parent = plate

		local gRoot = Instance.new("Frame")
		gRoot.Name = "Root"
		gRoot.Size = UDim2.fromScale(1, 1)
		gRoot.BackgroundTransparency = 1
		gRoot.Parent = glowGui

		local gClip = Instance.new("Frame")
		gClip.Name = "EyeClip"
		gClip.AnchorPoint = Vector2.new(0.5, 0)
		gClip.Position = UDim2.fromOffset(CANVAS_W * 0.5, EYE_TOP_OPEN)
		gClip.Size = UDim2.fromOffset(EYE_W + STROKE_PX * 2 + 8, EYE_H + STROKE_PX)
		gClip.BackgroundTransparency = 1
		gClip.ClipsDescendants = true
		gClip.Parent = gRoot

		local gSclera = Instance.new("Frame")
		gSclera.Name = "Sclera"
		gSclera.AnchorPoint = Vector2.new(0.5, 1)
		gSclera.Position = UDim2.new(0.5, 0, 1, -STROKE_PX)
		gSclera.Size = UDim2.fromOffset(EYE_W, EYE_H)
		gSclera.BackgroundTransparency = 1
		gSclera.ClipsDescendants = true
		gSclera.Parent = gClip
		makeCorner(gSclera, UDim.new(0, 50))

		local gPupil = Instance.new("Frame")
		gPupil.Name = "GlowPupil"
		gPupil.AnchorPoint = Vector2.new(0.5, 0.5)
		gPupil.Position = UDim2.fromScale(0.5, 0.44)
		gPupil.Size = UDim2.fromOffset(66, 100)
		gPupil.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		gPupil.BackgroundTransparency = 0.48
		gPupil.BorderSizePixel = 0
		makeCorner(gPupil, UDim.new(1, 0))
		local gStroke = Instance.new("UIStroke")
		gStroke.Name = "GlowRing"
		gStroke.Color = Color3.fromRGB(255, 255, 255)
		gStroke.Thickness = 5
		gStroke.Transparency = 0.15
		gStroke.Parent = gPupil
		gPupil.Parent = gSclera
	end

	return plate, root
end

local function buildSingleEye(root, isViewerLeft, style)
	local outlineCol = style.outlineColor or Color3.fromRGB(18, 18, 20)
	local pupilCol = style.pupilColor or Color3.fromRGB(16, 16, 18)
	local scleraCol = style.scleraColor or Color3.fromRGB(252, 252, 254)
	local browCol = style.browColor or Color3.fromRGB(18, 18, 20)

	local blush = Instance.new("Frame")
	blush.Name = "Blush"
	blush.AnchorPoint = Vector2.new(0.5, 0.5)
	blush.Position = UDim2.fromOffset(CANVAS_W * 0.5, EYE_BOT_OPEN + 22)
	blush.Size = UDim2.fromOffset(116, 30)
	blush.BackgroundColor3 = Color3.fromRGB(255, 138, 152)
	blush.BackgroundTransparency = 1
	blush.BorderSizePixel = 0
	makeCorner(blush, UDim.new(1, 0))
	blush.Parent = root

	local eyeClip = Instance.new("Frame")
	eyeClip.Name = "EyeClip"
	eyeClip.AnchorPoint = Vector2.new(0.5, 0)
	eyeClip.Position = UDim2.fromOffset(CANVAS_W * 0.5, EYE_TOP_OPEN)
	eyeClip.Size = UDim2.fromOffset(EYE_W + STROKE_PX * 2 + 8, EYE_H + STROKE_PX)
	eyeClip.BackgroundTransparency = 1
	eyeClip.ClipsDescendants = true
	eyeClip.ZIndex = 2
	eyeClip.Parent = root

	local scleraOutline = Instance.new("Frame")
	scleraOutline.Name = "ScleraOutline"
	scleraOutline.AnchorPoint = Vector2.new(0.5, 1)
	scleraOutline.Position = UDim2.new(0.5, 0, 1, 0)
	scleraOutline.Size = UDim2.fromOffset(EYE_W + STROKE_PX * 2, EYE_H + STROKE_PX * 2)
	scleraOutline.BackgroundColor3 = outlineCol
	scleraOutline.BorderSizePixel = 0
	scleraOutline.ZIndex = 2
	makeCorner(scleraOutline, UDim.new(0, 56))
	scleraOutline.Parent = eyeClip

	local sclera = Instance.new("Frame")
	sclera.Name = "Sclera"
	sclera.AnchorPoint = Vector2.new(0.5, 0.5)
	sclera.Position = UDim2.fromScale(0.5, 0.5)
	sclera.Size = UDim2.fromOffset(EYE_W, EYE_H)
	sclera.BackgroundColor3 = scleraCol
	sclera.BorderSizePixel = 0
	sclera.ClipsDescendants = true
	sclera.ZIndex = 3
	makeCorner(sclera, UDim.new(0, 50))
	sclera.Parent = scleraOutline

	local pupil = Instance.new("Frame")
	pupil.Name = "Pupil"
	pupil.AnchorPoint = Vector2.new(0.5, 0.5)
	pupil.Position = UDim2.fromScale(0.5, 0.44)
	pupil.Size = UDim2.fromOffset(62, 96)
	pupil.BackgroundColor3 = pupilCol
	pupil.BorderSizePixel = 0
	pupil.ZIndex = 4
	makeCorner(pupil, UDim.new(1, 0))
	local pStroke = Instance.new("UIStroke")
	pStroke.Name = "PupilRim"
	pStroke.Color = outlineCol
	pStroke.Thickness = style.eyePowerColor and 5 or 0
	pStroke.Parent = pupil

	-- Luminous glowing iris core + subtle focused inner pupil + crisp specular glint (zero misalignment on any mood!)
	local irisCore = Instance.new("Frame")
	irisCore.Name = "IrisCore"
	irisCore.AnchorPoint = Vector2.new(0.5, 0.5)
	irisCore.Position = UDim2.fromScale(0.5, 0.52)
	irisCore.Size = UDim2.fromScale(0.76, 0.74)
	irisCore.BackgroundColor3 = pupilCol
	irisCore.BorderSizePixel = 0
	irisCore.Visible = style.eyePowerColor ~= nil
	irisCore.ZIndex = 5
	makeCorner(irisCore, UDim.new(1, 0))
	irisCore.Parent = pupil

	local innerDot = Instance.new("Frame")
	innerDot.Name = "InnerPupil"
	innerDot.AnchorPoint = Vector2.new(0.5, 0.5)
	innerDot.Position = UDim2.fromScale(0.5, 0.48)
	innerDot.Size = UDim2.fromScale(0.36, 0.42)
	innerDot.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
	innerDot.BackgroundTransparency = 0.25
	innerDot.BorderSizePixel = 0
	innerDot.Visible = style.eyePowerColor ~= nil
	innerDot.ZIndex = 6
	makeCorner(innerDot, UDim.new(1, 0))
	innerDot.Parent = pupil

	local glint = Instance.new("Frame")
	glint.Name = "EyeGlint"
	glint.AnchorPoint = Vector2.new(0.5, 0.5)
	glint.Position = UDim2.fromScale(0.32, 0.26)
	glint.Size = UDim2.fromScale(0.28, 0.22)
	glint.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	glint.BorderSizePixel = 0
	glint.Visible = style.eyePowerColor ~= nil
	glint.ZIndex = 7
	makeCorner(glint, UDim.new(1, 0))
	glint.Parent = pupil

	pupil.Parent = sclera

	local upperBar = Instance.new("Frame")
	upperBar.Name = "UpperLashBar"
	upperBar.AnchorPoint = Vector2.new(0.5, 0.5)
	upperBar.Position = UDim2.fromOffset(CANVAS_W * 0.5, EYE_TOP_OPEN)
	upperBar.Size = UDim2.fromOffset(EYE_W + STROKE_PX * 2 + (style.lashes and 24 or 14), style.lashes and 13 or 10)
	upperBar.BackgroundColor3 = outlineCol
	upperBar.BorderSizePixel = 0
	upperBar.ZIndex = 6
	makeCorner(upperBar, UDim.new(0, 4))
	upperBar.Parent = root

	local lowerBar = Instance.new("Frame")
	lowerBar.Name = "LowerLashBar"
	lowerBar.AnchorPoint = Vector2.new(0.5, 0.5)
	lowerBar.Position = UDim2.fromOffset(CANVAS_W * 0.5, EYE_BOT_OPEN)
	lowerBar.Size = UDim2.fromOffset(EYE_W + 4, 6)
	lowerBar.BackgroundColor3 = outlineCol
	lowerBar.BorderSizePixel = 0
	lowerBar.Visible = false
	lowerBar.ZIndex = 6
	makeCorner(lowerBar, UDim.new(1, 0))
	lowerBar.Parent = root

	local closedLine = Instance.new("Frame")
	closedLine.Name = "ClosedLine"
	closedLine.AnchorPoint = Vector2.new(0.5, 0.5)
	closedLine.Position = UDim2.fromOffset(CANVAS_W * 0.5, EYE_TOP_OPEN + EYE_H * 0.55)
	closedLine.Size = UDim2.fromOffset(EYE_W + 10, 10)
	closedLine.BackgroundColor3 = outlineCol
	closedLine.BorderSizePixel = 0
	closedLine.Visible = false
	closedLine.ZIndex = 7
	makeCorner(closedLine, UDim.new(1, 0))
	closedLine.Parent = root

	local happyClip = Instance.new("Frame")
	happyClip.Name = "HappyArcClip"
	happyClip.AnchorPoint = Vector2.new(0.5, 0.5)
	happyClip.Position = UDim2.fromOffset(CANVAS_W * 0.5, EYE_TOP_OPEN + EYE_H * 0.48)
	happyClip.Size = UDim2.fromOffset(EYE_W + 10, 56)
	happyClip.BackgroundTransparency = 1
	happyClip.ClipsDescendants = true
	happyClip.Visible = false
	happyClip.ZIndex = 7
	local happyRing = Instance.new("Frame")
	happyRing.Name = "Ring"
	happyRing.AnchorPoint = Vector2.new(0.5, 0)
	happyRing.Position = UDim2.fromOffset((EYE_W + 10) * 0.5, 8)
	happyRing.Size = UDim2.fromOffset(EYE_W - 8, 120)
	happyRing.BackgroundTransparency = 1
	makeCorner(happyRing, UDim.new(1, 0))
	local hStroke = Instance.new("UIStroke")
	hStroke.Color = outlineCol
	hStroke.Thickness = 11
	hStroke.Parent = happyRing
	happyRing.Parent = happyClip
	happyClip.Parent = root

	if style.lashes then
		local flick = Instance.new("Frame")
		flick.Name = "LashFlick"
		flick.AnchorPoint = Vector2.new(0.5, 0.5)
		flick.Position = UDim2.fromOffset(isViewerLeft and 18 or (CANVAS_W - 18), EYE_TOP_OPEN + 18)
		flick.Size = UDim2.fromOffset(26, 10)
		flick.Rotation = isViewerLeft and 26 or -26
		flick.BackgroundColor3 = outlineCol
		flick.BorderSizePixel = 0
		makeCorner(flick, UDim.new(1, 0))
		flick.ZIndex = 7
		flick.Parent = root
	end

	local brow = Instance.new("Frame")
	brow.Name = "Brow"
	brow.AnchorPoint = Vector2.new(0.5, 0.5)
	brow.Position = UDim2.fromOffset(CANVAS_W * 0.5, 50)
	brow.Size = UDim2.fromOffset(142, 22)
	brow.BackgroundColor3 = browCol
	brow.BorderSizePixel = 0
	brow.ZIndex = 8
	makeCorner(brow, UDim.new(0, 5))
	brow.Parent = root
end

local function buildMouth(root, outlineCol)
	local bar = Instance.new("Frame")
	bar.Name = "MouthBar"
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.fromScale(0.5, 0.50)
	bar.Size = UDim2.fromScale(0.42, 0.11)
	bar.BackgroundColor3 = outlineCol
	bar.BorderSizePixel = 0
	bar.Visible = false
	makeCorner(bar, UDim.new(1, 0))
	bar.Parent = root

	local arcClip = Instance.new("Frame")
	arcClip.Name = "SmileArcClip"
	arcClip.BackgroundTransparency = 1
	arcClip.ClipsDescendants = true
	arcClip.AnchorPoint = Vector2.new(0.5, 0.5)
	arcClip.Position = UDim2.fromScale(0.5, 0.48)
	arcClip.Size = UDim2.fromScale(0.46, 0.28)
	arcClip.Parent = root

	local arcRing = Instance.new("Frame")
	arcRing.Name = "Ring"
	arcRing.BackgroundTransparency = 1
	arcRing.AnchorPoint = Vector2.new(0.5, 1)
	arcRing.Position = UDim2.fromScale(0.5, 0.82)
	arcRing.Size = UDim2.fromScale(1.0, 2.8)
	makeCorner(arcRing, UDim.new(1, 0))
	local stroke = Instance.new("UIStroke")
	stroke.Color = outlineCol
	stroke.Thickness = 10
	stroke.Parent = arcRing
	arcRing.Parent = arcClip

	local openM = Instance.new("Frame")
	openM.Name = "MouthOpen"
	openM.AnchorPoint = Vector2.new(0.5, 0.5)
	openM.Position = UDim2.fromScale(0.5, 0.52)
	openM.Size = UDim2.fromScale(0.24, 0.46)
	openM.BackgroundColor3 = Color3.fromRGB(46, 22, 28)
	openM.BorderSizePixel = 0
	openM.Visible = false
	makeCorner(openM, UDim.new(0.5, 0))
	local oStroke = Instance.new("UIStroke")
	oStroke.Color = outlineCol
	oStroke.Thickness = 6
	oStroke.Parent = openM
	local tongue = Instance.new("Frame")
	tongue.Name = "Tongue"
	tongue.AnchorPoint = Vector2.new(0.5, 1)
	tongue.Position = UDim2.fromScale(0.5, 0.94)
	tongue.Size = UDim2.fromScale(0.66, 0.40)
	tongue.BackgroundColor3 = Color3.fromRGB(224, 108, 124)
	tongue.BorderSizePixel = 0
	makeCorner(tongue, UDim.new(1, 0))
	tongue.Parent = openM
	openM.Parent = root

	local dClip = Instance.new("Frame")
	dClip.Name = "OpenSmileClip"
	dClip.AnchorPoint = Vector2.new(0.5, 0.5)
	dClip.Position = UDim2.fromScale(0.5, 0.50)
	dClip.Size = UDim2.fromScale(0.54, 0.46)
	dClip.BackgroundTransparency = 1
	dClip.ClipsDescendants = true
	dClip.Visible = false
	local dBody = Instance.new("Frame")
	dBody.Name = "DBody"
	dBody.AnchorPoint = Vector2.new(0.5, 1)
	dBody.Position = UDim2.fromScale(0.5, 0.92)
	dBody.Size = UDim2.fromScale(0.92, 1.65)
	dBody.BackgroundColor3 = Color3.fromRGB(52, 24, 30)
	dBody.BorderSizePixel = 0
	makeCorner(dBody, UDim.new(1, 0))
	local dStroke = Instance.new("UIStroke")
	dStroke.Color = outlineCol
	dStroke.Thickness = 6
	dStroke.Parent = dBody
	local dTongue = Instance.new("Frame")
	dTongue.AnchorPoint = Vector2.new(0.5, 1)
	dTongue.Position = UDim2.fromScale(0.5, 0.96)
	dTongue.Size = UDim2.fromScale(0.62, 0.30)
	dTongue.BackgroundColor3 = Color3.fromRGB(226, 112, 128)
	dTongue.BorderSizePixel = 0
	makeCorner(dTongue, UDim.new(1, 0))
	dTongue.Parent = dBody
	local dTopBar = Instance.new("Frame")
	dTopBar.AnchorPoint = Vector2.new(0.5, 0)
	dTopBar.Position = UDim2.fromScale(0.5, 0)
	dTopBar.Size = UDim2.fromScale(0.96, 0.14)
	dTopBar.BackgroundColor3 = outlineCol
	dTopBar.BorderSizePixel = 0
	dTopBar.ZIndex = 4
	makeCorner(dTopBar, UDim.new(1, 0))
	dTopBar.Parent = dClip
	dBody.Parent = dClip
	dClip.Parent = root

	-- Trembling squiggly mouth '~' (`worry_wave`) for horror/whisper beats
	local waveM = Instance.new("Frame")
	waveM.Name = "WaveMouth"
	waveM.AnchorPoint = Vector2.new(0.5, 0.5)
	waveM.Position = UDim2.fromScale(0.5, 0.52)
	waveM.Size = UDim2.fromScale(0.52, 0.22)
	waveM.BackgroundTransparency = 1
	waveM.Visible = false
	local waveCfg = {
		{ x = 0.18, y = 0.56, r = -22 },
		{ x = 0.39, y = 0.44, r = 22 },
		{ x = 0.61, y = 0.56, r = -22 },
		{ x = 0.82, y = 0.44, r = 22 },
	}
	for idx, wc in ipairs(waveCfg) do
		local seg = Instance.new("Frame")
		seg.Name = "S" .. tostring(idx)
		seg.AnchorPoint = Vector2.new(0.5, 0.5)
		seg.Position = UDim2.fromScale(wc.x, wc.y)
		seg.Size = UDim2.fromScale(0.28, 0.34)
		seg.Rotation = wc.r
		seg.BackgroundColor3 = outlineCol
		seg.BorderSizePixel = 0
		makeCorner(seg, UDim.new(1, 0))
		seg.Parent = waveM
	end
	waveM.Parent = root

	-- Clenched determined teeth (`grit_teeth`)
	local gritM = Instance.new("Frame")
	gritM.Name = "GritTeeth"
	gritM.AnchorPoint = Vector2.new(0.5, 0.5)
	gritM.Position = UDim2.fromScale(0.5, 0.52)
	gritM.Size = UDim2.fromScale(0.46, 0.24)
	gritM.BackgroundColor3 = Color3.fromRGB(246, 246, 250)
	gritM.BorderSizePixel = 0
	gritM.Visible = false
	makeCorner(gritM, UDim.new(0.35, 0))
	local gStroke = Instance.new("UIStroke")
	gStroke.Color = outlineCol
	gStroke.Thickness = 6
	gStroke.Parent = gritM
	local gLine = Instance.new("Frame")
	gLine.AnchorPoint = Vector2.new(0.5, 0.5)
	gLine.Position = UDim2.fromScale(0.5, 0.5)
	gLine.Size = UDim2.fromScale(0.92, 0.18)
	gLine.BackgroundColor3 = outlineCol
	gLine.BorderSizePixel = 0
	gLine.Parent = gritM
	gritM.Parent = root
end

function LiveFaceRig.attach(character, style)
	local head = character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then return nil end

	for _, stale in ipairs({ "LiveFaceGroup", "LiveFacePlate", "SharpFaceCard" }) do
		local old = character:FindFirstChild(stale)
		if old then old:Destroy() end
	end

	local origFace = head:FindFirstChild("face")
	if origFace and origFace:IsA("Decal") then
		origFace.Transparency = 1
	end

	local grp = Instance.new("Folder")
	grp.Name = "LiveFaceGroup"
	grp.Parent = character

	local st = style or {}
	local s = character:GetAttribute("RigScale") or 1
	local outlineCol = st.outlineColor or Color3.fromRGB(18, 18, 20)

	-- Scale-aware curved cheek-hug plates strictly outside the 0.625*s R6 Head radius (radius = 0.630 * s, angle = ±16°) — zero oblique-angle Head occlusion!
	local angle = math.rad(16)
	local radius = 0.630 * s
	local ex = radius * math.sin(angle)
	local ez = -radius * math.cos(angle)
	local eyeY = 0.06 * s

	local plateR, rootR = makePlate(head, "EyeRPlate", Vector3.new(0.36 * s, 0.47 * s, 0.01),
		CFrame.new(ex, eyeY, ez) * CFrame.Angles(0, -angle, 0), Vector2.new(CANVAS_W, CANVAS_H))
	plateR.Parent = grp
	buildSingleEye(rootR, true, st)

	local plateL, rootL = makePlate(head, "EyeLPlate", Vector3.new(0.36 * s, 0.47 * s, 0.01),
		CFrame.new(-ex, eyeY, ez) * CFrame.Angles(0, angle, 0), Vector2.new(CANVAS_W, CANVAS_H))
	plateL.Parent = grp
	buildSingleEye(rootL, false, st)

	local plateM, rootM = makePlate(head, "MouthPlate", Vector3.new(0.42 * s, 0.24 * s, 0.01),
		CFrame.new(0, -0.25 * s, -0.632 * s), Vector2.new(210, 120))
	plateM.Parent = grp
	buildMouth(rootM, outlineCol)

	if st.eyePowerColor then
		LiveFaceRig.setEyeColor(character, st.eyePowerColor, st.eyeGlowBrightness or 0)
	end

	LiveFaceRig.setMood(character, st.mood or "binh_thuong", 0)
	return grp
end
LiveFaceRig.Apply = LiveFaceRig.attach

-- Dynamic eye-power pupil color & glow controller (e.g. Red/Green/Purple/Yellow/BLUE eyes!)
function LiveFaceRig.setEyeColor(character, color3OrNil, glowBrightness)
	if not character then return end
	local grp = character:FindFirstChild("LiveFaceGroup")
	local head = character:FindFirstChild("Head")
	local isPowered = color3OrNil ~= nil
	local pCol = color3OrNil or Color3.fromRGB(16, 16, 18)
	local lvl = tonumber(glowBrightness) or (isPowered and 0.65 or 0)
	local coreCol = pCol:Lerp(Color3.fromRGB(255, 255, 255), 0.16)
	local darkCol = pCol:Lerp(Color3.fromRGB(8, 8, 14), 0.74)

	if grp then
		local hideEyes = character:GetAttribute("LiveFaceHideEyes") == true
		for _, pn in ipairs({ "EyeRPlate", "EyeLPlate" }) do
			local p = grp:FindFirstChild(pn)
			local g = p and p:FindFirstChild("Gui")
			local root = g and g:FindFirstChild("Root")
			local pupil = root and root:FindFirstChild("EyeClip") and root.EyeClip.ScleraOutline.Sclera:FindFirstChild("Pupil")
			if pupil and pupil:IsA("Frame") then
				pupil.BackgroundColor3 = pCol
				local rim = pupil:FindFirstChild("PupilRim")
				if rim and rim:IsA("UIStroke") then
					rim.Thickness = isPowered and 5 or 0
					rim.Color = isPowered and darkCol or Color3.fromRGB(18, 18, 20)
				end
				local core = pupil:FindFirstChild("IrisCore")
				if core and core:IsA("Frame") then
					core.Visible = isPowered
					core.BackgroundColor3 = coreCol
				end
				local inner = pupil:FindFirstChild("InnerPupil")
				if inner and inner:IsA("Frame") then
					inner.Visible = isPowered
					inner.BackgroundColor3 = darkCol
				end
				local glint = pupil:FindFirstChild("EyeGlint")
				if glint and glint:IsA("Frame") then
					glint.Visible = isPowered
				end
			end
			if g and g:IsA("SurfaceGui") then
				-- Keep sclera crisp & unblown-out while GlowGui drives the real Future Bloom halo strictly on the iris!
				g.LightInfluence = isPowered and 0.25 or 0.65
				g.Brightness = isPowered and 1.15 or 1.0
			end
			local gg = p and p:FindFirstChild("GlowGui")
			if gg and gg:IsA("SurfaceGui") then
				gg.Enabled = isPowered and (not hideEyes)
				gg.Brightness = math.clamp(2.35 + lvl * 0.95, 2.35, 3.6)
				local gRoot = gg:FindFirstChild("Root")
				local gp = gRoot and gRoot:FindFirstChild("EyeClip") and gRoot.EyeClip:FindFirstChild("Sclera") and gRoot.EyeClip.Sclera:FindFirstChild("GlowPupil")
				if gp and gp:IsA("Frame") then
					gp.BackgroundColor3 = pCol
					gp.BackgroundTransparency = math.clamp(0.68 - lvl * 0.14, 0.42, 0.68)
					local gr = gp:FindFirstChild("GlowRing")
					if gr and gr:IsA("UIStroke") then
						gr.Color = pCol
						gr.Thickness = 7
						gr.Transparency = math.clamp(0.18 - lvl * 0.08, 0.04, 0.22)
					end
				end
			end
		end
	end

	if head and head:IsA("BasePart") then
		local pl = head:FindFirstChild("EyePowerLight")
		if isPowered and lvl > 0.05 then
			if not (pl and pl:IsA("PointLight")) then
				pl = Instance.new("PointLight")
				pl.Name = "EyePowerLight"
				pl.Shadows = false
				pl.Parent = head
			end
			pl.Color = pCol
			-- Bounded floor-safe EyePowerLight (<= 1.4 brightness & <= 8.5 range prevents neon puddles on carpets/floors!)
			pl.Brightness = math.clamp(lvl * 0.65, 0.25, 1.40)
			pl.Range = math.clamp(3.8 + lvl * 2.4, 3.8, 8.5)
			pl.Enabled = not (character:GetAttribute("LiveFaceHideEyes") == true)
		elseif pl and pl:IsA("PointLight") then
			pl.Enabled = false
			pl.Brightness = 0
		end
	end
	character:SetAttribute("EyePowerActive", isPowered)
	if isPowered then
		character:SetAttribute("EyePowerColor", pCol)
	end
end

function LiveFaceRig.setBandage(character, visible)
	if not character then return false end
	local bf = character:FindFirstChild("WhiteBandage")
	if not bf then return false end
	for _, d in ipairs(bf:GetDescendants()) do
		if d:IsA("BasePart") then d.Transparency = visible and 0 or 1 end
	end
	character:SetAttribute("BandageVisible", visible == true)
	character:SetAttribute("LiveFaceHideEyes", visible == true)
	local grp = character:FindFirstChild("LiveFaceGroup")
	if grp then
		for _, pn in ipairs({ "EyeRPlate", "EyeLPlate" }) do
			local p = grp:FindFirstChild(pn)
			local g = p and p:FindFirstChild("Gui")
			if g and g:IsA("SurfaceGui") then
				g.Enabled = not visible
			end
			local gg = p and p:FindFirstChild("GlowGui")
			if gg and gg:IsA("SurfaceGui") then
				gg.Enabled = (not visible) and (character:GetAttribute("EyePowerActive") == true)
			end
		end
	end
	local head = character:FindFirstChild("Head")
	local pl = head and head:FindFirstChild("EyePowerLight")
	if pl and pl:IsA("PointLight") then
		pl.Enabled = (not visible) and (character:GetAttribute("EyePowerActive") == true)
	end
	return true
end

local function setGroupEnabled(character, enabled)
	local grp = character:FindFirstChild("LiveFaceGroup")
	if not grp then return end
	local hideEyes = character:GetAttribute("LiveFaceHideEyes") == true
	local isPowered = character:GetAttribute("EyePowerActive") == true
	for _, p in ipairs(grp:GetChildren()) do
		local isEye = (p.Name == "EyeRPlate" or p.Name == "EyeLPlate")
		local g = p:FindFirstChild("Gui")
		if g and g:IsA("SurfaceGui") then
			g.Enabled = (not (hideEyes and isEye)) and enabled
		end
		local gg = p:FindFirstChild("GlowGui")
		if gg and gg:IsA("SurfaceGui") then
			gg.Enabled = isPowered and (not (hideEyes and isEye)) and enabled
		end
	end
end

local function applyMouth(root, kind)
	local bar = root:FindFirstChild("MouthBar")
	local clip = root:FindFirstChild("SmileArcClip")
	local ring = clip:FindFirstChild("Ring")
	local openM = root:FindFirstChild("MouthOpen")
	local dClip = root:FindFirstChild("OpenSmileClip")
	local waveM = root:FindFirstChild("WaveMouth")
	local gritM = root:FindFirstChild("GritTeeth")

	bar.Visible = false; clip.Visible = false; openM.Visible = false
	if dClip then dClip.Visible = false end
	if waveM then waveM.Visible = false end
	if gritM then gritM.Visible = false end

	if kind == "smile" then
		clip.Visible = true; clip.Position = UDim2.fromScale(0.5, 0.48); clip.Size = UDim2.fromScale(0.42, 0.26)
		ring.AnchorPoint = Vector2.new(0.5, 1); ring.Position = UDim2.fromScale(0.5, 0.80); ring.Size = UDim2.fromScale(1.0, 2.8); ring.Rotation = 0
	elseif kind == "smile_big" then
		clip.Visible = true; clip.Position = UDim2.fromScale(0.5, 0.48); clip.Size = UDim2.fromScale(0.60, 0.36)
		ring.AnchorPoint = Vector2.new(0.5, 1); ring.Position = UDim2.fromScale(0.5, 0.86); ring.Size = UDim2.fromScale(1.0, 2.3); ring.Rotation = 0
	elseif kind == "open_smile" and dClip then
		dClip.Visible = true
	elseif kind == "worry_wave" and waveM then
		waveM.Visible = true
	elseif kind == "grit_teeth" and gritM then
		gritM.Visible = true
	elseif kind == "frown" or kind == "worry" then
		clip.Visible = true; clip.Position = UDim2.fromScale(0.5, 0.56); clip.Size = UDim2.fromScale(kind == "worry" and 0.40 or 0.48, 0.28)
		ring.AnchorPoint = Vector2.new(0.5, 0); ring.Position = UDim2.fromScale(0.5, 0.20); ring.Size = UDim2.fromScale(1.0, 2.9); ring.Rotation = 0
	elseif kind == "smirk" then
		clip.Visible = true; clip.Position = UDim2.fromScale(0.54, 0.48); clip.Size = UDim2.fromScale(0.48, 0.28)
		ring.AnchorPoint = Vector2.new(0.5, 1); ring.Position = UDim2.fromScale(0.5, 0.82); ring.Size = UDim2.fromScale(1.05, 3.0); ring.Rotation = -12
	elseif kind == "flat" then
		bar.Visible = true; bar.Size = UDim2.fromScale(0.42, 0.10); bar.Rotation = 0
	elseif kind == "o" then
		openM.Visible = true; openM.Size = UDim2.fromScale(0.24, 0.44)
	elseif kind == "talk" or kind == "talk_a" then
		openM.Visible = true; openM.Size = UDim2.fromScale(0.42, 0.48)
	elseif kind == "talk_e" then
		openM.Visible = true; openM.Size = UDim2.fromScale(0.48, 0.28)
	end
end

function LiveFaceRig.setMouth(character, mouthKind)
	local grp = character:FindFirstChild("LiveFaceGroup")
	if not grp then return end
	local mp = grp:FindFirstChild("MouthPlate")
	local mRoot = mp and mp:FindFirstChild("Gui") and mp.Gui:FindFirstChild("Root")
	if mRoot then applyMouth(mRoot, mouthKind) end
end

local function computeLidLayout(topC, botC)
	local tc = math.clamp(topC, 0, 0.96)
	local bc = math.clamp(botC, 0, 0.45)
	local topY = EYE_TOP_OPEN + tc * EYE_H
	local botY = EYE_BOT_OPEN - bc * EYE_H
	local clipH = math.max(4, botY - topY + STROKE_PX)
	return topY, botY, clipH
end

function LiveFaceRig.setMood(character, moodName, duration)
	if not character or character:GetAttribute("HasFunnyCrowdFace") == true then return end
	local grp = character:FindFirstChild("LiveFaceGroup")
	if not grp then grp = LiveFaceRig.attach(character) end
	if not grp then return end

	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		local origFace = head:FindFirstChild("face")
		if origFace and origFace:IsA("Decal") then origFace.Transparency = 1 end
	end

	setGroupEnabled(character, true)
	local spec = LiveFaceRig.Moods[moodName] or LiveFaceRig.Moods.binh_thuong
	local dur = duration or 0.15

	local function updateEyePlate(plateName, topC, botC, browY, browR)
		local p = grp:FindFirstChild(plateName)
		local root = p and p:FindFirstChild("Gui") and p.Gui:FindFirstChild("Root")
		if not root then return end

		local eyeClip = root:FindFirstChild("EyeClip")
		local scleraOutline = eyeClip:FindFirstChild("ScleraOutline")
		local sclera = scleraOutline:FindFirstChild("Sclera")
		local pupil = sclera:FindFirstChild("Pupil")
		local upperBar = root:FindFirstChild("UpperLashBar")
		local lowerBar = root:FindFirstChild("LowerLashBar")
		local closedLine = root:FindFirstChild("ClosedLine")
		local happyClip = root:FindFirstChild("HappyArcClip")
		local brow = root:FindFirstChild("Brow")
		local blush = root:FindFirstChild("Blush")

		local fullyClosed = (topC >= 0.98)
		local isHappySquint = (spec.happySquint == true)

		eyeClip.Visible = not fullyClosed
		upperBar.Visible = not fullyClosed
		lowerBar.Visible = (not fullyClosed) and (botC > 0.04)
		closedLine.Visible = fullyClosed and (not isHappySquint)
		if happyClip then happyClip.Visible = fullyClosed and isHappySquint end

		local topY, botY, clipH = computeLidLayout(topC, botC)
		local gx = math.clamp(spec.gazeX, -1, 1)
		local gy = math.clamp(spec.gazeY, -1, 1)

		local targetClipPos = UDim2.fromOffset(CANVAS_W * 0.5, topY)
		local targetClipSize = UDim2.fromOffset(EYE_W + STROKE_PX * 2 + 8, clipH)
		local botShift = botC * EYE_H
		local targetOutlinePos = UDim2.new(0.5, 0, 1, botShift)
		local targetUpperPos = UDim2.fromOffset(CANVAS_W * 0.5, topY + 2)
		local targetLowerPos = UDim2.fromOffset(CANVAS_W * 0.5, botY + STROKE_PX * 0.5)

		local ps = spec.pupilScale or 1.0
		local targetPupilPos = UDim2.fromScale(0.5 + gx * 0.24, 0.44 + gy * 0.20 + topC * 0.14)
		local targetPupilSize = UDim2.fromOffset(math.round(62 * ps), math.round(96 * ps))
		local targetGlowSize = UDim2.fromOffset(math.round(66 * ps), math.round(100 * ps))
		local targetBrowPos = UDim2.fromOffset(CANVAS_W * 0.5, 52 + browY * 180)
		local targetBlushT = 1 - math.clamp(spec.blush or 0, 0, 1) * 0.65

		local gg = p and p:FindFirstChild("GlowGui")
		local gRoot = gg and gg:FindFirstChild("Root")
		local gClip = gRoot and gRoot:FindFirstChild("EyeClip")
		local gSclera = gClip and gClip:FindFirstChild("Sclera")
		local gPupil = gSclera and gSclera:FindFirstChild("GlowPupil")
		if gClip then gClip.Visible = not fullyClosed end

		root:SetAttribute("RestTopC", topC)
		root:SetAttribute("RestBotC", botC)

		if dur <= 0 then
			eyeClip.Position = targetClipPos; eyeClip.Size = targetClipSize
			scleraOutline.Position = targetOutlinePos
			upperBar.Position = targetUpperPos; lowerBar.Position = targetLowerPos
			pupil.Position = targetPupilPos; pupil.Size = targetPupilSize
			brow.Position = targetBrowPos; brow.Rotation = browR
			blush.BackgroundTransparency = targetBlushT
			if gClip and gSclera and gPupil then
				gClip.Position = targetClipPos; gClip.Size = targetClipSize
				gSclera.Position = UDim2.new(0.5, 0, 1, botShift - STROKE_PX)
				gPupil.Position = targetPupilPos; gPupil.Size = targetGlowSize
			end
		else
			local ti = TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			TweenService:Create(eyeClip, ti, { Position = targetClipPos, Size = targetClipSize }):Play()
			TweenService:Create(scleraOutline, ti, { Position = targetOutlinePos }):Play()
			TweenService:Create(upperBar, ti, { Position = targetUpperPos }):Play()
			TweenService:Create(lowerBar, ti, { Position = targetLowerPos }):Play()
			TweenService:Create(pupil, ti, { Position = targetPupilPos, Size = targetPupilSize }):Play()
			TweenService:Create(brow, ti, { Position = targetBrowPos, Rotation = browR }):Play()
			TweenService:Create(blush, ti, { BackgroundTransparency = targetBlushT }):Play()
			if gClip and gSclera and gPupil then
				TweenService:Create(gClip, ti, { Position = targetClipPos, Size = targetClipSize }):Play()
				TweenService:Create(gSclera, ti, { Position = UDim2.new(0.5, 0, 1, botShift - STROKE_PX) }):Play()
				TweenService:Create(gPupil, ti, { Position = targetPupilPos, Size = targetGlowSize }):Play()
			end
		end
	end

	updateEyePlate("EyeRPlate", spec.topLidR, spec.botLidR, spec.browYR, spec.browRotR)
	updateEyePlate("EyeLPlate", spec.topLidL, spec.botLidL, spec.browYL, spec.browRotL)

	local mp = grp:FindFirstChild("MouthPlate")
	local mRoot = mp and mp:FindFirstChild("Gui") and mp.Gui:FindFirstChild("Root")
	if mRoot then applyMouth(mRoot, spec.mouth) end
	character:SetAttribute("CurrentMood", moodName)
end
LiveFaceRig.SetExpression = LiveFaceRig.setMood

function LiveFaceRig.blink(character, closeTime, openTime)
	if not character or character:GetAttribute("HasFunnyCrowdFace") == true or character:GetAttribute("LiveFaceHideEyes") == true then return end
	local grp = character:FindFirstChild("LiveFaceGroup")
	if not grp then return end
	local ct, ot = closeTime or 0.06, openTime or 0.09
	local saved = {}
	for _, pn in ipairs({ "EyeRPlate", "EyeLPlate" }) do
		local p = grp:FindFirstChild(pn)
		local root = p and p:FindFirstChild("Gui") and p.Gui:FindFirstChild("Root")
		if root then
			local eyeClip = root:FindFirstChild("EyeClip")
			local upperBar = root:FindFirstChild("UpperLashBar")
			local closedLine = root:FindFirstChild("ClosedLine")
			local gRoot = p and p:FindFirstChild("GlowGui") and p.GlowGui:FindFirstChild("Root")
			local gClip = gRoot and gRoot:FindFirstChild("EyeClip")
			if eyeClip and eyeClip.Visible then
				local topC = root:GetAttribute("RestTopC") or 0.24
				local botC = root:GetAttribute("RestBotC") or 0.0
				local restTopY, restBotY, restClipH = computeLidLayout(topC, botC)
				local midY = (restTopY + restBotY) * 0.55
				saved[pn] = {
					eyeClip = eyeClip, upperBar = upperBar, closedLine = closedLine, gClip = gClip,
					restClipPos = UDim2.fromOffset(CANVAS_W * 0.5, restTopY),
					restClipSize = UDim2.fromOffset(EYE_W + STROKE_PX * 2 + 8, restClipH),
					restUpperPos = UDim2.fromOffset(CANVAS_W * 0.5, restTopY + 2),
				}
				local tiIn = TweenInfo.new(ct, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				TweenService:Create(eyeClip, tiIn, { Position = UDim2.fromOffset(CANVAS_W * 0.5, midY), Size = UDim2.fromOffset(EYE_W + STROKE_PX * 2 + 8, 6) }):Play()
				TweenService:Create(upperBar, tiIn, { Position = UDim2.fromOffset(CANVAS_W * 0.5, midY) }):Play()
				if gClip then TweenService:Create(gClip, tiIn, { Position = UDim2.fromOffset(CANVAS_W * 0.5, midY), Size = UDim2.fromOffset(EYE_W + STROKE_PX * 2 + 8, 6) }):Play() end
			end
		end
	end
	task.wait(ct)
	for _, info in pairs(saved) do info.eyeClip.Visible = false; info.upperBar.Visible = false; info.closedLine.Visible = true; if info.gClip then info.gClip.Visible = false end end
	task.wait(0.03)
	for _, info in pairs(saved) do
		info.eyeClip.Visible = true; info.upperBar.Visible = true; info.closedLine.Visible = false
		local tiOut = TweenInfo.new(ot, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(info.eyeClip, tiOut, { Position = info.restClipPos, Size = info.restClipSize }):Play()
		TweenService:Create(info.upperBar, tiOut, { Position = info.restUpperPos }):Play()
		if info.gClip then
			info.gClip.Visible = true
			TweenService:Create(info.gClip, tiOut, { Position = info.restClipPos, Size = info.restClipSize }):Play()
		end
	end
end

function LiveFaceRig.lookAt(character, gazeX, gazeY, duration)
	if not character or character:GetAttribute("HasFunnyCrowdFace") == true or character:GetAttribute("LiveFaceHideEyes") == true then return end
	local grp = character:FindFirstChild("LiveFaceGroup")
	if not grp then return end
	local gx, gy, dur = math.clamp(gazeX, -1, 1), math.clamp(gazeY, -1, 1), duration or 0.14
	for _, pn in ipairs({ "EyeRPlate", "EyeLPlate" }) do
		local p = grp:FindFirstChild(pn)
		local root = p and p:FindFirstChild("Gui") and p.Gui:FindFirstChild("Root")
		local pupil = root and root:FindFirstChild("EyeClip") and root.EyeClip.ScleraOutline.Sclera:FindFirstChild("Pupil")
		if pupil and pupil:IsA("Frame") then
			local topC = root:GetAttribute("RestTopC") or 0.24
			local target = UDim2.fromScale(0.5 + gx * 0.24, 0.44 + gy * 0.20 + topC * 0.14)
			local gPupil = p and p:FindFirstChild("GlowGui") and p.GlowGui:FindFirstChild("Root") and p.GlowGui.Root:FindFirstChild("EyeClip") and p.GlowGui.Root.EyeClip:FindFirstChild("Sclera") and p.GlowGui.Root.EyeClip.Sclera:FindFirstChild("GlowPupil")
			if dur <= 0 then
				pupil.Position = target
				if gPupil then gPupil.Position = target end
			else
				local ti = TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				TweenService:Create(pupil, ti, { Position = target }):Play()
				if gPupil then TweenService:Create(gPupil, ti, { Position = target }):Play() end
			end
		end
	end
end

function LiveFaceRig.startAutoBlink(character, minInterval, maxInterval)
	character:SetAttribute("LiveFace_AutoBlink", true)
	local lo, hi = minInterval or 2.4, maxInterval or 4.8
	task.spawn(function()
		while character.Parent and character:GetAttribute("LiveFace_AutoBlink") == true do
			task.wait(lo + math.random() * math.max(0.2, hi - lo))
			if not character.Parent or character:GetAttribute("LiveFace_AutoBlink") ~= true then break end
			local grp = character:FindFirstChild("LiveFaceGroup")
			if grp then
				local p = grp:FindFirstChild("EyeRPlate")
				local g = p and p:FindFirstChild("Gui")
				if g and g:IsA("SurfaceGui") and g.Enabled then LiveFaceRig.blink(character) end
			end
		end
	end)
end

function LiveFaceRig.stopAutoBlink(character)
	character:SetAttribute("LiveFace_AutoBlink", false)
end

-- Deterministic slow-mo-safe facial evaluator (`evalT` driven: zero TweenService drift under FilmTimeScale!)
local function hashActorName(name)
	local h = 2166136261
	for i = 1, #name do
		h = (h * 16777619 + string.byte(name, i)) % 2147483647
	end
	return h
end

local function lerpSpecField(a, b, alpha)
	return a + (b - a) * alpha
end

function LiveFaceRig.evalFaceAtTime(character, evalT, cfg)
	if not character or character:GetAttribute("HasFunnyCrowdFace") == true then return end
	local grp = character:FindFirstChild("LiveFaceGroup")
	if not grp then grp = LiveFaceRig.attach(character) end
	if not grp then return end

	setGroupEnabled(character, true)
	local c = cfg or {}
	local t0 = c.t0 or 0
	local baseMoodName = c.mood or "binh_thuong"
	local moodBeats = c.mood_beats

	local specA = LiveFaceRig.Moods[baseMoodName] or LiveFaceRig.Moods.binh_thuong
	local specB = specA
	local alpha = 1
	local activeMouth = c.mouthOverride or specA.mouth
	local activeHappy = specA.happySquint == true

	if moodBeats and #moodBeats > 0 then
		local chosen = 1
		for i = 1, #moodBeats do
			if evalT >= (moodBeats[i].t or t0) then
				chosen = i
			end
		end
		local bCur = moodBeats[chosen]
		local bPrev = moodBeats[math.max(1, chosen - 1)]
		specA = LiveFaceRig.Moods[bPrev.mood or baseMoodName] or specA
		specB = LiveFaceRig.Moods[bCur.mood or baseMoodName] or specB
		local durBlend = math.max(0.001, bCur.blend or 0.14)
		local elapsed = math.max(0, evalT - (bCur.t or t0))
		alpha = math.clamp(elapsed / durBlend, 0, 1)
		alpha = alpha * alpha * (3 - 2 * alpha)
		activeMouth = c.mouthOverride or (bCur.mouthOverride or specB.mouth)
		activeHappy = specB.happySquint == true
	end

	-- Optional deterministic eye blink (skipped when eyes closed, hidden, or frozen)
	local blinkAdd = 0
	if c.enableBlink ~= false and c.frozen ~= true and character:GetAttribute("LiveFaceHideEyes") ~= true then
		local h = hashActorName(character.Name or "Actor")
		local period = 2.8 + (h % 13) * 0.11
		local phase = ((h % 97) / 97) * period
		local inCycle = (evalT + phase) % period
		if inCycle < 0.06 then
			blinkAdd = inCycle / 0.06
		elseif inCycle < 0.09 then
			blinkAdd = 1.0
		elseif inCycle < 0.17 then
			blinkAdd = 1.0 - (inCycle - 0.09) / 0.08
		end
	end

	-- Optional word-locked lip-sync (`wordsInShot = { { s = ..., e = ... }, ... }` or `isSpeaking = true`)
	if c.holdExpression ~= true then
		local speakingNow = false
		if c.wordsInShot and #c.wordsInShot > 0 then
			for _, w in ipairs(c.wordsInShot) do
				if evalT >= w.s and evalT <= w.e then
					speakingNow = true
					break
				end
			end
		elseif c.speaking == true then
			speakingNow = true
		end
		if speakingNow then
			local phaseMouth = math.floor(evalT * 9.5) % 4
			if phaseMouth == 0 then
				activeMouth = "talk_a"
			elseif phaseMouth == 1 then
				activeMouth = "talk_e"
			elseif phaseMouth == 2 then
				activeMouth = "o"
			end
		end
	end

	-- Optional Eye-Power reveal glow pulse (`revealT`: ramps bright on eyes at reveal moment -> settles)
	if c.revealT and c.eyeColor then
		if evalT >= c.revealT then
			local dtRev = evalT - c.revealT
			local glowLvl
			if dtRev < 0.13 then
				glowLvl = 0.6 + (dtRev / 0.13) * (c.peakGlow or 1.4)
			elseif dtRev < 0.55 then
				local u = (dtRev - 0.13) / 0.42
				glowLvl = lerpSpecField(0.6 + (c.peakGlow or 1.4), c.sustainGlow or 0.75, u)
			else
				glowLvl = c.sustainGlow or 0.75
			end
			LiveFaceRig.setEyeColor(character, c.eyeColor, glowLvl)
		end
	end

	local topR = math.clamp(math.max(lerpSpecField(specA.topLidR, specB.topLidR, alpha), blinkAdd), 0, 1)
	local topL = math.clamp(math.max(lerpSpecField(specA.topLidL, specB.topLidL, alpha), blinkAdd), 0, 1)
	local botR = lerpSpecField(specA.botLidR, specB.botLidR, alpha)
	local botL = lerpSpecField(specA.botLidL, specB.botLidL, alpha)
	local browYR = lerpSpecField(specA.browYR, specB.browYR, alpha)
	local browYL = lerpSpecField(specA.browYL, specB.browYL, alpha)
	local browRotR = lerpSpecField(specA.browRotR, specB.browRotR, alpha)
	local browRotL = lerpSpecField(specA.browRotL, specB.browRotL, alpha)
	local gx = math.clamp(c.gazeX or lerpSpecField(specA.gazeX, specB.gazeX, alpha), -1, 1)
	local gy = math.clamp(c.gazeY or lerpSpecField(specA.gazeY, specB.gazeY, alpha), -1, 1)
	local ps = lerpSpecField(specA.pupilScale or 1.0, specB.pupilScale or 1.0, alpha)
	local blush = lerpSpecField(specA.blush or 0, specB.blush or 0, alpha)

	local function setPlateDirect(plateName, topC, botC, browY, browR)
		local p = grp:FindFirstChild(plateName)
		local root = p and p:FindFirstChild("Gui") and p.Gui:FindFirstChild("Root")
		if not root then return end
		local eyeClip = root:FindFirstChild("EyeClip")
		local scleraOutline = eyeClip:FindFirstChild("ScleraOutline")
		local sclera = scleraOutline:FindFirstChild("Sclera")
		local pupil = sclera:FindFirstChild("Pupil")
		local upperBar = root:FindFirstChild("UpperLashBar")
		local lowerBar = root:FindFirstChild("LowerLashBar")
		local closedLine = root:FindFirstChild("ClosedLine")
		local happyClip = root:FindFirstChild("HappyArcClip")
		local brow = root:FindFirstChild("Brow")
		local blushF = root:FindFirstChild("Blush")

		local fullyClosed = (topC >= 0.96)
		eyeClip.Visible = not fullyClosed
		upperBar.Visible = not fullyClosed
		lowerBar.Visible = (not fullyClosed) and (botC > 0.04)
		closedLine.Visible = fullyClosed and (not activeHappy)
		if happyClip then happyClip.Visible = fullyClosed and activeHappy end

		local topY, botY, clipH = computeLidLayout(topC, botC)
		local botShift = botC * EYE_H
		eyeClip.Position = UDim2.fromOffset(CANVAS_W * 0.5, topY)
		eyeClip.Size = UDim2.fromOffset(EYE_W + STROKE_PX * 2 + 8, clipH)
		scleraOutline.Position = UDim2.new(0.5, 0, 1, botShift)
		upperBar.Position = UDim2.fromOffset(CANVAS_W * 0.5, topY + 2)
		lowerBar.Position = UDim2.fromOffset(CANVAS_W * 0.5, botY + STROKE_PX * 0.5)
		pupil.Position = UDim2.fromScale(0.5 + gx * 0.24, 0.44 + gy * 0.20 + topC * 0.14)
		pupil.Size = UDim2.fromOffset(math.round(62 * ps), math.round(96 * ps))
		brow.Position = UDim2.fromOffset(CANVAS_W * 0.5, 52 + browY * 180)
		brow.Rotation = browR
		blushF.BackgroundTransparency = 1 - math.clamp(blush, 0, 1) * 0.65

		local gg = p and p:FindFirstChild("GlowGui")
		local gRoot = gg and gg:FindFirstChild("Root")
		local gClip = gRoot and gRoot:FindFirstChild("EyeClip")
		local gSclera = gClip and gClip:FindFirstChild("Sclera")
		local gPupil = gSclera and gSclera:FindFirstChild("GlowPupil")
		if gClip then
			gClip.Visible = not fullyClosed
			gClip.Position = UDim2.fromOffset(CANVAS_W * 0.5, topY)
			gClip.Size = UDim2.fromOffset(EYE_W + STROKE_PX * 2 + 8, clipH)
			if gSclera then gSclera.Position = UDim2.new(0.5, 0, 1, botShift - STROKE_PX) end
			if gPupil then
				gPupil.Position = pupil.Position
				gPupil.Size = UDim2.fromOffset(math.round(66 * ps), math.round(100 * ps))
			end
		end
	end

	setPlateDirect("EyeRPlate", topR, botR, browYR, browRotR)
	setPlateDirect("EyeLPlate", topL, botL, browYL, browRotL)

	local mp = grp:FindFirstChild("MouthPlate")
	local mRoot = mp and mp:FindFirstChild("Gui") and mp.Gui:FindFirstChild("Root")
	if mRoot then
		applyMouth(mRoot, activeMouth)
		if activeMouth == "worry_wave" then
			local wm = mRoot:FindFirstChild("WaveMouth")
			if wm and wm:IsA("Frame") then
				wm.Position = UDim2.fromScale(0.5 + math.sin(evalT * 38) * 0.015, 0.52 + math.cos(evalT * 29) * 0.015)
			end
		end
	end
end

return LiveFaceRig
