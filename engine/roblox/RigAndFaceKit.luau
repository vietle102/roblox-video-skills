--!strict
-- RigAndFaceKit.luau
-- Unified R6/R15 Catalog Cast, Creator Store Sanitizer, Sharp SurfaceGui Face Card & Crowd Kit.

local Players = game:GetService("Players")

local Kit = {}

export type CastSpec = {
	name: string,
	rigType: ("R6" | "R15")?,
	skinColor: Color3?,
	shirtId: number?,
	pantsId: number?,
	hairIds: { number }?,
	hatIds: { number }?,
	defaultFaceAsset: string?,
}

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
	if not (head and head:IsA("BasePart")) then return nil end

	-- R15 spawns MeshPart Head which ignores SpecialMesh children -> swap to classic Part + SpecialMesh(Head)
	if head:IsA("MeshPart") then
		local classic = Instance.new("Part")
		classic.Name = "Head"
		classic.Size = Vector3.new(2, 1, 1)
		classic.Color = head.Color
		classic.CFrame = head.CFrame
		classic.TopSurface = Enum.SurfaceType.Smooth
		classic.BottomSurface = Enum.SurfaceType.Smooth
		classic.CanCollide = false
		classic.Parent = rig
		for _, ch in ipairs(head:GetChildren()) do
			if ch:IsA("Motor6D") or ch:IsA("Attachment") then
				ch.Parent = classic
			end
		end
		for _, m in ipairs(rig:GetDescendants()) do
			if m:IsA("Motor6D") then
				if m.Part0 == head then m.Part0 = classic end
				if m.Part1 == head then m.Part1 = classic end
			end
		end
		head:Destroy()
		head = classic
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

-- 3. Attach razor-sharp 400 PixelsPerStud SurfaceGui Face Card using classic `Weld` (WD-05, WD-06)
function Kit.attachSharpFaceCard(rig: Model, initialEyeAsset: string, initialMouthAsset: string?): Part?
	local head = Kit.ensureClassicCylindricalHead(rig)
	if not head then return nil end

	local old = rig:FindFirstChild("SharpFaceCard")
	if old then old:Destroy() end

	local card = Instance.new("Part")
	card.Name = "SharpFaceCard"
	card.Size = Vector3.new(1.15, 1.15, 0.05)
	card.Transparency = 1
	card.CanCollide = false
	card.CanQuery = false
	card.CanTouch = false
	card.CastShadow = false
	card.Massless = true
	card.Parent = rig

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

	return card
end

-- 4. Build authentic R6/R15 character via HumanoidDescription with pcall fallback (WD-04)
function Kit.spawnCatalogActor(spec: CastSpec): Model
	local desc = Instance.new("HumanoidDescription")
	local skin = spec.skinColor or Color3.fromRGB(234, 184, 146)
	desc.HeadColor = skin
	desc.TorsoColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.LeftLegColor = skin
	desc.RightLegColor = skin

	if spec.shirtId then desc.Shirt = spec.shirtId end
	if spec.pantsId then desc.Pants = spec.pantsId end
	if spec.hairIds and #spec.hairIds > 0 then
		local strs = {}
		for _, id in ipairs(spec.hairIds) do table.insert(strs, tostring(id)) end
		desc.HairAccessory = table.concat(strs, ",")
	end
	if spec.hatIds and #spec.hatIds > 0 then
		local strs = {}
		for _, id in ipairs(spec.hatIds) do table.insert(strs, tostring(id)) end
		desc.HatAccessory = table.concat(strs, ",")
	end

	local rType = if spec.rigType == "R15" then Enum.HumanoidRigType.R15 else Enum.HumanoidRigType.R6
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
		rig = Players:CreateHumanoidModelFromDescription(fallbackDesc, Enum.HumanoidRigType.R6)
	end
	rig.Name = spec.name

	local animScript = rig:FindFirstChild("Animate")
	if animScript then animScript:Destroy() end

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
	return rig
end

-- 5. Raycast Foot-Grounding (+6 studs origin avoids roof/awning landings)
function Kit.placeGrounded(rig: Model, targetPos: Vector3, lookAtPos: Vector3)
	local hrp = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = rig:FindFirstChildOfClass("Humanoid")
	if not (hrp and hum) then return end

	local rp = RaycastParams.new()
	local exclude = { rig }
	local castFolder = workspace:FindFirstChild("Cast")
	if castFolder then table.insert(exclude, castFolder) end
	local fxFolder = workspace:FindFirstChild("FX")
	if fxFolder then table.insert(exclude, fxFolder) end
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
