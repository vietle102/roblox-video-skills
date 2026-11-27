--!strict
-- RigAndFaceKit.luau
-- Unified R6/R15 Catalog Cast, Creator Store Sanitizer, Sharp SurfaceGui Face Card & Crowd Kit.
-- Synthesizes laSenu/roblox-in-this-town + Zubairxuba/Kit.lua + HitanshG07/roblox-characters.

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
-- Strips scripts, viruses, ClickDetectors, ProximityPrompts, Tools, and unlicensed Sounds.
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

-- 2. Enforce authentic cylindrical Roblox Head (`SpecialMesh` Head) so DynamicHeads never deform faces (WD-03)
function Kit.ensureClassicCylindricalHead(rig: Model): BasePart?
	local head = rig:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then return nil end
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
-- NEVER use WeldConstraint (draws glowing green debug square in Studio Edit captures!).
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

	-- Classic Weld 0.62 studs in front of Head center (-Z is forward in Roblox CFrame)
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

-- 4. Build authentic R6/R15 character via HumanoidDescription (ZERO Enum.Material.Fabric 3D box clothes! WD-04)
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
	local rig = Players:CreateHumanoidModelFromDescription(desc, rType)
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

-- 5. Raycast Foot-Grounding (prevents floating above sidewalks/roads or landing on roof overhangs)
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

	-- Cast from +6 studs (not +25) so indoor ceilings / awnings are never mistaken for floors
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
