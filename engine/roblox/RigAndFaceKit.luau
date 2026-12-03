--!strict
-- RigAndFaceKit.luau (v2.0.0 — Unified R6/Seamless-R15 Catalog Cast, Joint Bridge Caps, Layered Clothing, Safe FaceCard Folder & Sanitizer)
-- Backwards-compatible with all v1.5.0 R6 calls while adding seamless blocky R15 combat support.

local Players = game:GetService("Players")
local InsertService = game:GetService("InsertService")

local Kit = {}

export type JointColors = {
	elbow: Color3?,
	knee: Color3?,
	waist: Color3?,
	wrist: Color3?,
}

export type BodyScaleSpec = {
	width: number?,
	depth: number?,
	height: number?,
	head: number?,
}

export type CastSpec = {
	name: string,
	rigType: ("R6" | "R15")?,
	skinColor: Color3?,
	shirtId: number?,
	pantsId: number?,
	hairIds: { number }?,
	hatIds: { number }?,
	defaultFaceAsset: string?,
	layeredClothingIds: { number }?,
	seamlessJointCaps: boolean?,
	jointColors: JointColors?,
	bodyScale: BodyScaleSpec?,
}

local function getOrCreateFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

-- 1. Sanitize any Creator Store model before parenting to Workspace (WD-07)
function Kit.sanitizeCreatorStoreModel(model: Instance): number
	local removed = 0
	for _, d in ipairs(model:GetDescendants()) do
		if
			d:IsA("LuaSourceContainer")
			or d:IsA("ClickDetector")
			or d:IsA("ProximityPrompt")
			or d:IsA("Sound")
			or d:IsA("Tool")
			or d:IsA("RemoteEvent")
			or d:IsA("RemoteFunction")
		then
			d:Destroy()
			removed += 1
		elseif d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	return removed
end

-- 2. Enforce authentic cylindrical Roblox Head (`SpecialMesh` Head) on both R6 & R15 (WD-03)
function Kit.ensureClassicCylindricalHead(rig: Model): BasePart?
	local head = rig:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return nil
	end

	local hum = rig:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.BreakJointsOnDeath = false
		pcall(function()
			hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
		end)
	end

	-- On R15 with BodyTypeScale=0, native MeshPart Head often carries a Dynamic Head 3D mouth/chin crease (`FaceControls`).
	-- Destroying Head breaks Neck Motor6D & kills Humanoid, so keep native R15 Head invisible (`Transparency = 1`) and weld a
	-- 100% smooth classic cylindrical `VisualHead` (`SpecialMesh` Head, Scale 1.25) for zero chin crease & exact LiveFaceRig curve!
	if head:IsA("MeshPart") then
		for _, d in ipairs(head:GetChildren()) do
			if d:IsA("Decal") or d:IsA("Texture") or d:IsA("SurfaceAppearance") or d:IsA("FaceControls") then
				d:Destroy()
			end
		end
		pcall(function()
			head.TextureID = ""
		end)
		local oldVis = head:FindFirstChild("VisualHead")
		if oldVis then
			oldVis:Destroy()
		end
		head.Transparency = 1
		head.CastShadow = false

		local vHead = Instance.new("Part")
		vHead.Name = "VisualHead"
		vHead.Size = Vector3.new(2, 1, 1)
		vHead.Color = head.Color
		vHead.Material = Enum.Material.SmoothPlastic
		vHead.TopSurface = Enum.SurfaceType.Smooth
		vHead.BottomSurface = Enum.SurfaceType.Smooth
		vHead.CanCollide = false
		vHead.CanQuery = false
		vHead.CanTouch = false
		vHead.Massless = true
		vHead.CastShadow = true
		vHead.Anchored = false
		vHead.CFrame = head.CFrame
		vHead.Parent = head

		local sm = Instance.new("SpecialMesh")
		sm.MeshType = Enum.MeshType.Head
		sm.Scale = Vector3.new(1.25, 1.25, 1.25)
		sm.Parent = vHead

		local w = Instance.new("Weld")
		w.Name = "VisualHeadWeld"
		w.Part0 = head
		w.Part1 = vHead
		w.C0 = CFrame.new()
		w.C1 = CFrame.new()
		w.Parent = vHead

		rig:SetAttribute("RigScale", 1.0)
		return head
	end

	local existing = head:FindFirstChildOfClass("SpecialMesh")
	if not existing then
		local sm = Instance.new("SpecialMesh")
		sm.MeshType = Enum.MeshType.Head
		sm.Scale = Vector3.new(1.25, 1.25, 1.25)
		sm.Parent = head
	end
	for _, d in ipairs(head:GetChildren()) do
		if d:IsA("Decal") then
			d.Transparency = 1 -- Replaced by razor-sharp 400 PPS SurfaceGui card
		end
	end
	return head
end

-- Helper to locate a rig's SharpFaceCard even after reparenting to workspace.FaceCards
function Kit.getSharpFaceCard(rig: Model): Part?
	local ref = rig:FindFirstChild("SharpFaceCardRef")
	if ref and ref:IsA("ObjectValue") and ref.Value and ref.Value:IsA("Part") then
		return ref.Value
	end
	local direct = rig:FindFirstChild("SharpFaceCard")
	if direct and direct:IsA("Part") then
		return direct
	end
	local faceCards = workspace:FindFirstChild("FaceCards")
	if faceCards then
		local byName = faceCards:FindFirstChild(rig.Name .. "_SharpFaceCard")
		if byName and byName:IsA("Part") then
			return byName
		end
		for _, ch in ipairs(faceCards:GetChildren()) do
			if ch:IsA("Part") and ch:GetAttribute("RigName") == rig.Name then
				return ch
			end
		end
	end
	return nil
end

-- 3. Attach razor-sharp 400 PixelsPerStud SurfaceGui Face Card using classic `Weld` (WD-05, WD-06)
-- Safely reparented into `workspace.FaceCards` (still welded to Head) so Highlight silhouette Impact Frames
-- on character Models never render a flat square box over the face!
function Kit.attachSharpFaceCard(rig: Model, initialEyeAsset: string, initialMouthAsset: string?): Part?
	local head = Kit.ensureClassicCylindricalHead(rig)
	if not head then
		return nil
	end

	local old = Kit.getSharpFaceCard(rig)
	if old then
		old:Destroy()
	end
	local oldRef = rig:FindFirstChild("SharpFaceCardRef")
	if oldRef then
		oldRef:Destroy()
	end

	local faceCardsFolder = getOrCreateFolder(workspace, "FaceCards")

	local card = Instance.new("Part")
	card.Name = rig.Name .. "_SharpFaceCard"
	card:SetAttribute("RigName", rig.Name)
	card.Size = Vector3.new(1.15, 1.15, 0.05)
	card.Transparency = 1
	card.CanCollide = false
	card.CanQuery = false
	card.CanTouch = false
	card.CastShadow = false
	card.Massless = true
	card.Anchored = false
	card.CFrame = head.CFrame * CFrame.new(0, 0.02, -0.62) * CFrame.Angles(0, math.pi, 0)
	card.Parent = faceCardsFolder

	local weld = Instance.new("Weld")
	weld.Name = "FaceCardWeld"
	weld.Part0 = head
	weld.Part1 = card
	weld.C0 = CFrame.new(0, 0.02, -0.62) * CFrame.Angles(0, math.pi, 0)
	weld.Parent = card

	local sgui = Instance.new("SurfaceGui")
	sgui.Name = "FaceSurface"
	sgui.Face = Enum.NormalId.Front
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sgui.PixelsPerStud = 400
	sgui.LightInfluence = 0.25
	sgui.AlwaysOnTop = false
	sgui.Parent = card

	local eyes = Instance.new("ImageLabel")
	eyes.Name = "EyeLayer"
	eyes.Size = UDim2.fromScale(1, 1)
	eyes.BackgroundTransparency = 1
	eyes.Image = initialEyeAsset
	eyes.Parent = sgui

	local mouth = Instance.new("ImageLabel")
	mouth.Name = "MouthLayer"
	mouth.Size = UDim2.fromScale(1, 1)
	mouth.BackgroundTransparency = 1
	mouth.Image = initialMouthAsset or ""
	mouth.Visible = (initialMouthAsset ~= nil and initialMouthAsset ~= "")
	mouth.Parent = sgui

	local ref = Instance.new("ObjectValue")
	ref.Name = "SharpFaceCardRef"
	ref.Value = card
	ref.Parent = rig

	rig.Destroying:Connect(function()
		if card.Parent then
			card:Destroy()
		end
	end)

	return card
end

-- Helper: find pivot position in `part` local space from a Motor6D (`motorName`) or RigAttachment (`attachName`)
local function resolveLocalPivot(part: BasePart, motorOwner: Instance?, motorName: string, attachName: string, fallbackOffset: Vector3): Vector3
	local att = part:FindFirstChild(attachName)
	if att and att:IsA("Attachment") then
		return att.Position
	end
	if motorOwner then
		local motor = motorOwner:FindFirstChild(motorName)
		if motor and motor:IsA("Motor6D") then
			if motor.Part1 == part then
				return motor.C1.Position
			elseif motor.Part0 == part then
				return motor.C0.Position
			end
		end
	end
	return fallbackOffset
end

local function makeBridgeCapPart(
	parentFolder: Instance,
	name: string,
	hostPart: BasePart,
	localPos: Vector3,
	size: Vector3,
	color: Color3,
	shape: Enum.PartType,
	useSphereMesh: boolean
): Part
	local cap = Instance.new("Part")
	cap.Name = name
	cap.Shape = shape
	cap.Size = size
	cap.Color = color
	cap.Material = Enum.Material.SmoothPlastic
	cap.TopSurface = Enum.SurfaceType.Smooth
	cap.BottomSurface = Enum.SurfaceType.Smooth
	cap.CanCollide = false
	cap.CanQuery = false
	cap.CanTouch = false
	cap.Massless = true
	cap.CastShadow = true
	cap.Anchored = false
	cap.CFrame = hostPart.CFrame * CFrame.new(localPos)
	cap.Parent = parentFolder

	if useSphereMesh then
		local sm = Instance.new("SpecialMesh")
		sm.MeshType = Enum.MeshType.Sphere
		sm.Parent = cap
	end

	local weld = Instance.new("Weld")
	weld.Name = name .. "_Weld"
	weld.Part0 = hostPart
	weld.Part1 = cap
	weld.C0 = CFrame.new(localPos)
	weld.Parent = cap

	return cap
end

-- 4. Attach smooth color-matched R15 joint-bridge caps to eliminate gap seams even at 100° combat bends
function Kit.attachJointBridgeCaps(rig: Model, colors: JointColors?): { BasePart }
	local created: { BasePart } = {}
	local hum = rig:FindFirstChildOfClass("Humanoid")
	if not hum or hum.RigType ~= Enum.HumanoidRigType.R15 then
		return created
	end

	local oldFolder = rig:FindFirstChild("JointBridgeCaps")
	if oldFolder then
		oldFolder:Destroy()
	end

	local capFolder = Instance.new("Folder")
	capFolder.Name = "JointBridgeCaps"
	capFolder.Parent = rig

	local cMap: JointColors = colors or {}

	-- Elbows (cylinder along X axis welded to LeftLowerArm / RightLowerArm)
	for _, side in ipairs({ "Left", "Right" }) do
		local lowerArm = rig:FindFirstChild(side .. "LowerArm")
		local upperArm = rig:FindFirstChild(side .. "UpperArm")
		if lowerArm and lowerArm:IsA("BasePart") then
			local pivot = resolveLocalPivot(
				lowerArm,
				lowerArm,
				side .. "Elbow",
				side .. "ElbowRigAttachment",
				Vector3.new(0, lowerArm.Size.Y * 0.5, 0)
			)
			local diam = math.min(lowerArm.Size.X, lowerArm.Size.Z) * 0.94
			local col = cMap.elbow or (if upperArm and upperArm:IsA("BasePart") then upperArm.Color else lowerArm.Color)
			local cap = makeBridgeCapPart(
				capFolder,
				side .. "ElbowCap",
				lowerArm,
				pivot,
				Vector3.new(lowerArm.Size.X * 0.96, diam, diam),
				col,
				Enum.PartType.Cylinder,
				false
			)
			table.insert(created, cap)
		end
	end

	-- Knees (cylinder along X axis welded to LeftLowerLeg / RightLowerLeg)
	for _, side in ipairs({ "Left", "Right" }) do
		local lowerLeg = rig:FindFirstChild(side .. "LowerLeg")
		local upperLeg = rig:FindFirstChild(side .. "UpperLeg")
		if lowerLeg and lowerLeg:IsA("BasePart") then
			local pivot = resolveLocalPivot(
				lowerLeg,
				lowerLeg,
				side .. "Knee",
				side .. "KneeRigAttachment",
				Vector3.new(0, lowerLeg.Size.Y * 0.5, 0)
			)
			local diam = math.min(lowerLeg.Size.X, lowerLeg.Size.Z) * 0.94
			local col = cMap.knee or (if upperLeg and upperLeg:IsA("BasePart") then upperLeg.Color else lowerLeg.Color)
			local cap = makeBridgeCapPart(
				capFolder,
				side .. "KneeCap",
				lowerLeg,
				pivot,
				Vector3.new(lowerLeg.Size.X * 0.96, diam, diam),
				col,
				Enum.PartType.Cylinder,
				false
			)
			table.insert(created, cap)
		end
	end

	-- Waist (smooth ellipsoid sphere bridge welded to LowerTorso at Waist pivot)
	local lowerTorso = rig:FindFirstChild("LowerTorso")
	local upperTorso = rig:FindFirstChild("UpperTorso")
	if lowerTorso and lowerTorso:IsA("BasePart") then
		local pivot = resolveLocalPivot(
			lowerTorso,
			upperTorso,
			"Waist",
			"WaistRigAttachment",
			Vector3.new(0, lowerTorso.Size.Y * 0.5, 0)
		)
		local col = cMap.waist or (if upperTorso and upperTorso:IsA("BasePart") then upperTorso.Color else lowerTorso.Color)
		local waistDepth = math.min(lowerTorso.Size.X, lowerTorso.Size.Z)
		local cap = makeBridgeCapPart(
			capFolder,
			"WaistCap",
			lowerTorso,
			pivot,
			Vector3.new(lowerTorso.Size.X * 0.95, waistDepth * 0.78, lowerTorso.Size.Z * 0.95),
			col,
			Enum.PartType.Block,
			true
		)
		table.insert(created, cap)
	end

	-- Wrists (flush rectangular seam-eraser across LeftWrist / RightWrist + subtle 0.025-stud flush overlap)
	for _, side in ipairs({ "Left", "Right" }) do
		local hand = rig:FindFirstChild(side .. "Hand")
		local lowerArm = rig:FindFirstChild(side .. "LowerArm")
		if hand and hand:IsA("BasePart") then
			local wristMotor = hand:FindFirstChild(side .. "Wrist")
			if wristMotor and wristMotor:IsA("Motor6D") and not wristMotor:GetAttribute("FlushOverlapApplied") then
				wristMotor.C0 = wristMotor.C0 * CFrame.new(0, 0.025, 0)
				wristMotor:SetAttribute("FlushOverlapApplied", true)
			end
			local pivot = resolveLocalPivot(
				hand,
				hand,
				side .. "Wrist",
				side .. "WristRigAttachment",
				Vector3.new(0, hand.Size.Y * 0.5, 0)
			)
			local refX = if lowerArm and lowerArm:IsA("BasePart") then math.min(lowerArm.Size.X, hand.Size.X) else hand.Size.X
			local refZ = if lowerArm and lowerArm:IsA("BasePart") then math.min(lowerArm.Size.Z, hand.Size.Z) else hand.Size.Z
			local col = cMap.wrist or hand.Color
			local cap = makeBridgeCapPart(
				capFolder,
				side .. "WristCap",
				hand,
				pivot,
				Vector3.new(refX * 0.992, 0.16, refZ * 0.992),
				col,
				Enum.PartType.Block,
				false
			)
			table.insert(created, cap)
		end
	end

	-- Ankles (flush rectangular seam-eraser across LeftAnkle / RightAnkle + subtle 0.025-stud flush overlap)
	for _, side in ipairs({ "Left", "Right" }) do
		local foot = rig:FindFirstChild(side .. "Foot")
		local lowerLeg = rig:FindFirstChild(side .. "LowerLeg")
		if foot and foot:IsA("BasePart") then
			local ankleMotor = foot:FindFirstChild(side .. "Ankle")
			if ankleMotor and ankleMotor:IsA("Motor6D") and not ankleMotor:GetAttribute("FlushOverlapApplied") then
				ankleMotor.C0 = ankleMotor.C0 * CFrame.new(0, 0.025, 0)
				ankleMotor:SetAttribute("FlushOverlapApplied", true)
			end
			local pivot = resolveLocalPivot(
				foot,
				foot,
				side .. "Ankle",
				side .. "AnkleRigAttachment",
				Vector3.new(0, foot.Size.Y * 0.5, 0)
			)
			local refX = if lowerLeg and lowerLeg:IsA("BasePart") then math.min(lowerLeg.Size.X, foot.Size.X) else foot.Size.X
			local refZ = if lowerLeg and lowerLeg:IsA("BasePart") then math.min(lowerLeg.Size.Z, foot.Size.Z) else foot.Size.Z
			local col = (cMap :: any).ankle or cMap.knee or foot.Color
			local cap = makeBridgeCapPart(
				capFolder,
				side .. "AnkleCap",
				foot,
				pivot,
				Vector3.new(refX * 0.992, 0.16, refZ * 0.992),
				col,
				Enum.PartType.Block,
				false
			)
			table.insert(created, cap)
		end
	end

	return created
end

-- Helper: gracefully load 3D WrapLayer layered clothing accessories via pcall
local function attachLayeredClothing(rig: Model, hum: Humanoid, ids: { number })
	for _, assetId in ipairs(ids) do
		local ok, loaded = pcall(function()
			return InsertService:LoadAsset(assetId)
		end)
		if ok and loaded then
			for _, desc in ipairs(loaded:GetDescendants()) do
				if desc:IsA("Accessory") then
					local clone = desc:Clone()
					for _, sub in ipairs(clone:GetDescendants()) do
						if sub:IsA("LuaSourceContainer") or sub:IsA("Sound") then
							sub:Destroy()
						elseif sub:IsA("BasePart") then
							sub.Anchored = false
							sub.CanCollide = false
							sub.Massless = true
						end
					end
					pcall(function()
						hum:AddAccessory(clone)
					end)
				end
			end
			loaded:Destroy()
		else
			warn(string.format("[RigAndFaceKit] Failed to load layeredClothingId %d cleanly; skipping.", assetId))
		end
	end
end

-- 5. Build authentic R6/R15 character via HumanoidDescription with pcall fallback (WD-04)
function Kit.spawnCatalogActor(spec: CastSpec): Model
	local isR15 = (spec.rigType == "R15")
	local desc = Instance.new("HumanoidDescription")
	local skin = spec.skinColor or Color3.fromRGB(234, 184, 146)
	desc.HeadColor = skin
	desc.TorsoColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.LeftLegColor = skin
	desc.RightLegColor = skin

	if isR15 then
		-- Preserve classic blocky silhouette matching Part 1
		desc.BodyTypeScale = 0
		desc.ProportionScale = 0
	end
	if spec.bodyScale then
		if spec.bodyScale.width then desc.WidthScale = spec.bodyScale.width end
		if spec.bodyScale.depth then desc.DepthScale = spec.bodyScale.depth end
		if spec.bodyScale.height then desc.HeightScale = spec.bodyScale.height end
		if spec.bodyScale.head then desc.HeadScale = spec.bodyScale.head end
	end

	if spec.shirtId then desc.Shirt = spec.shirtId end
	if spec.pantsId then desc.Pants = spec.pantsId end
	if spec.hairIds and #spec.hairIds > 0 then
		local strs = {}
		for _, id in ipairs(spec.hairIds) do
			table.insert(strs, tostring(id))
		end
		desc.HairAccessory = table.concat(strs, ",")
	end
	if spec.hatIds and #spec.hatIds > 0 then
		local strs = {}
		for _, id in ipairs(spec.hatIds) do
			table.insert(strs, tostring(id))
		end
		desc.HatAccessory = table.concat(strs, ",")
	end

	local rType = if isR15 then Enum.HumanoidRigType.R15 else Enum.HumanoidRigType.R6
	local ok, rigOrErr = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, rType)
	end)
	local rig: Model
	if ok and rigOrErr then
		rig = rigOrErr
	else
		local fallbackDesc = Instance.new("HumanoidDescription")
		fallbackDesc.HeadColor = skin
		fallbackDesc.TorsoColor = skin
		fallbackDesc.LeftArmColor = skin
		fallbackDesc.RightArmColor = skin
		fallbackDesc.LeftLegColor = skin
		fallbackDesc.RightLegColor = skin
		if isR15 then
			fallbackDesc.BodyTypeScale = 0
			fallbackDesc.ProportionScale = 0
		end
		rig = Players:CreateHumanoidModelFromDescription(fallbackDesc, rType)
	end
	rig.Name = spec.name

	local animScript = rig:FindFirstChild("Animate")
	if animScript then
		animScript:Destroy()
	end

	local hum = rig:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
		hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	end

	local castFolder = workspace:FindFirstChild("Cast") or workspace
	rig.Parent = castFolder

	if spec.defaultFaceAsset then
		Kit.attachSharpFaceCard(rig, spec.defaultFaceAsset, nil)
	else
		Kit.ensureClassicCylindricalHead(rig)
	end

	if isR15 then
		-- Convert Roblox AvatarJointUpgrade AnimationConstraints + BallSocketConstraints into canonical R15 Motor6Ds
		-- so ActionPoseEngine always has all 15 deterministic Motor6Ds regardless of place AvatarJointUpgrade setting.
		local motorCount = 0
		for _, d in ipairs(rig:GetDescendants()) do
			if d:IsA("Motor6D") then
				motorCount += 1
			end
		end
		if motorCount < 15 then
			local constraints = {}
			for _, d in ipairs(rig:GetDescendants()) do
				if d:IsA("AnimationConstraint") then
					table.insert(constraints, d)
				end
			end
			for _, ac in ipairs(constraints) do
				local a0 = ac.Attachment0
				local a1 = ac.Attachment1
				if a0 and a1 and a0.Parent and a1.Parent and a0.Parent:IsA("BasePart") and a1.Parent:IsA("BasePart") then
					local m = Instance.new("Motor6D")
					m.Name = ac.Name
					m.Part0 = a0.Parent
					m.Part1 = a1.Parent
					m.C0 = a0.CFrame
					m.C1 = a1.CFrame
					m.Parent = a1.Parent
				end
				ac:Destroy()
			end
			for _, d in ipairs(rig:GetDescendants()) do
				if d:IsA("BallSocketConstraint") or d:IsA("NoCollisionConstraint") then
					d:Destroy()
				end
			end
		end
	end

	if isR15 and spec.seamlessJointCaps ~= false then
		Kit.attachJointBridgeCaps(rig, spec.jointColors)
	end

	if spec.layeredClothingIds and #spec.layeredClothingIds > 0 and hum then
		attachLayeredClothing(rig, hum, spec.layeredClothingIds)
	end

	return rig
end

-- 6. Raycast Foot-Grounding (+6 studs origin avoids roof/awning landings)
function Kit.placeGrounded(rig: Model, targetPos: Vector3, lookAtPos: Vector3)
	local hrp = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = rig:FindFirstChildOfClass("Humanoid")
	if not (hrp and hum) then
		return
	end

	local rp = RaycastParams.new()
	local exclude: { Instance } = { rig }
	local castFolder = workspace:FindFirstChild("Cast")
	if castFolder then
		table.insert(exclude, castFolder)
	end
	local fxFolder = workspace:FindFirstChild("FX")
	if fxFolder then
		table.insert(exclude, fxFolder)
	end
	local faceCards = workspace:FindFirstChild("FaceCards")
	if faceCards then
		table.insert(exclude, faceCards)
	end
	rp.FilterDescendantsInstances = exclude
	rp.FilterType = Enum.RaycastFilterType.Exclude

	local hit = workspace:Raycast(targetPos + Vector3.new(0, 6, 0), Vector3.new(0, -50, 0), rp)
	local groundY = if hit then hit.Position.Y else targetPos.Y
	local rootY = groundY + hum.HipHeight + hrp.Size.Y * 0.5
	if hum.RigType == Enum.HumanoidRigType.R6 and hum.HipHeight == 0 then
		rootY = groundY + 3.0
	end

	local rootAt = Vector3.new(targetPos.X, rootY, targetPos.Z)
	local flatLook = Vector3.new(lookAtPos.X, rootY, lookAtPos.Z)
	if (flatLook - rootAt).Magnitude < 0.01 then
		flatLook = rootAt + Vector3.new(0, 0, -1)
	end
	rig:PivotTo(CFrame.lookAt(rootAt, flatLook) * hrp.CFrame:ToObjectSpace(rig:GetPivot()))
end

return Kit
