--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local CardView = require(script.Parent.CardView)
local DialogueController = require(script.Parent.DialogueController)
local SeloJournalController = require(script.Parent.SeloJournalController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot
type CardInstance = GameTypes.CardInstance

local RomeoJuliet3DView = {}

local PINK_LIGHT = Color3.fromRGB(255, 128, 214)
local PINK_DEEP = Color3.fromRGB(168, 28, 102)
local PURPLE_LIGHT = Color3.fromRGB(204, 104, 255)
local PURPLE_DEEP = Color3.fromRGB(88, 20, 148)
local FIREFLY_RED = Color3.fromRGB(255, 48, 68)
local HEART_ALTAR_BASE = Color3.fromRGB(64, 24, 42)
local HEART_ALTAR_VELVET = Color3.fromRGB(118, 26, 62)
local ARROW_BASE_Y = 4.86

local _pickingMode = false
local _uidA: string? = nil
local _uidB: string? = nil
local _busy = false

local _partA: Part? = nil
local _rootA: Frame? = nil
local _partB: Part? = nil
local _rootB: Frame? = nil

local _keyConn: RBXScriptConnection? = nil
local _clickConn: RBXScriptConnection? = nil
local _animConn: RBXScriptConnection? = nil
local _elapsed = 0

local _fireflies: { { part: Part, light: PointLight, basePos: Vector3, phase: number, radiusX: number, radiusZ: number } } = {}

local function isEligibleCard(c: CardInstance): boolean
	if c.rarity == "SinCapital" or c.race == "Pecado Capital" or string.sub(c.definitionId or "", 1, 4) == "Sin_" then
		return false
	end
	if c.definitionId == "Squirrel" or c.definitionId == "CopySquirrel" or c.species == "Esquilo" or c.race == "Sacrifício" then
		return false
	end
	if
		c.definitionId == "Stone"
		or c.definitionId == "GreedStone"
		or c.definitionId == "MineStone"
		or c.definitionId == "GoldBoulder"
		or c.definitionId == "GoldStatue"
		or c.definitionId == "Starvation"
		or c.species == "Pedra"
		or (c.race :: string) == "Objeto"
		or c.race == "Fome"
	then
		return false
	end
	return true
end

local function ensureRomeoJulietModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end

	local existing = room:FindFirstChild("RomeoJulietDiorama3D")
	if existing and existing:IsA("Model") then
		return existing
	end

	table.clear(_fireflies)

	local model = Instance.new("Model")
	model.Name = "RomeoJulietDiorama3D"
	model.Parent = room

	local function makePart(name: string, size: Vector3, cf: CFrame, col: Color3, mat: Enum.Material, shape: Enum.PartType?, trans: number?, parentInst: Instance?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Size = size
		p.CFrame = cf
		p.Color = col
		p.Material = mat
		p.Shape = shape or Enum.PartType.Block
		p.Transparency = trans or 0
		p:SetAttribute("ShownTransparency", trans or 0)
		p.Parent = parentInst or model
		return p
	end

	-- 1. Forest mossy twilight ground cover
	local mossDark = Color3.fromRGB(28, 20, 32)
	local mossViolet = Color3.fromRGB(48, 26, 46)
	makePart("RJForestFloor", Vector3.new(8.6, 0.08, 6.4), CFrame.new(0, 3.50, -0.15), mossDark, Enum.Material.Grass)
	makePart("RJMossTrim", Vector3.new(6.8, 0.05, 4.9), CFrame.new(0, 3.53, -0.05), mossViolet, Enum.Material.Grass)

	-- 2. Surrounding Forest Trees with soft pink-tinted dark foliage
	local trunkCol = Color3.fromRGB(36, 22, 26)
	local crownDark = Color3.fromRGB(54, 24, 48)
	local crownPink = Color3.fromRGB(88, 32, 68)
	local treeSpecs = {
		{ x = -3.05, z = -2.05, h = 1.65, r = 0.72 },
		{ x = -2.25, z = -2.35, h = 1.95, r = 0.84 },
		{ x = -1.25, z = -2.55, h = 1.75, r = 0.76 },
		{ x = 0.0, z = -2.75, h = 2.05, r = 0.88 },
		{ x = 1.30, z = -2.52, h = 1.72, r = 0.74 },
		{ x = 2.30, z = -2.30, h = 1.92, r = 0.82 },
		{ x = 3.05, z = -2.02, h = 1.62, r = 0.70 },
		{ x = -3.10, z = -0.85, h = 1.78, r = 0.74 },
		{ x = -2.95, z = 0.45, h = 1.55, r = 0.68 },
		{ x = 3.10, z = -0.80, h = 1.80, r = 0.75 },
		{ x = 2.95, z = 0.48, h = 1.52, r = 0.66 },
		{ x = -2.55, z = 1.45, h = 1.42, r = 0.60 },
		{ x = 2.55, z = 1.45, h = 1.42, r = 0.60 },
	}
	for i, ts in treeSpecs do
		local tCF = CFrame.new(ts.x, 3.52 + ts.h * 0.5, ts.z) * CFrame.Angles(0, 0, math.rad(90))
		makePart(`RJTreeTrunk_{i}`, Vector3.new(ts.h, 0.24, 0.24), tCF, trunkCol, Enum.Material.Wood, Enum.PartType.Cylinder)
		makePart(
			`RJTreeCrownA_{i}`,
			Vector3.new(ts.r * 1.45, ts.h * 0.52, ts.r * 1.45),
			CFrame.new(ts.x, 3.52 + ts.h * 0.86, ts.z),
			if i % 2 == 0 then crownPink else crownDark,
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
		makePart(
			`RJTreeCrownB_{i}`,
			Vector3.new(ts.r * 1.05, ts.h * 0.42, ts.r * 1.05),
			CFrame.new(ts.x, 3.52 + ts.h * 1.12, ts.z),
			if i % 2 == 0 then crownDark else crownPink,
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
	end

	-- 3. Glowing Red Fireflies (vagalumes) drifting around the forest
	local fireflyAnchors = {
		Vector3.new(-2.15, 4.35, -1.45),
		Vector3.new(-1.45, 4.75, -1.75),
		Vector3.new(-0.45, 4.90, -1.85),
		Vector3.new(0.62, 4.82, -1.80),
		Vector3.new(1.55, 4.68, -1.65),
		Vector3.new(2.25, 4.38, -1.35),
		Vector3.new(-2.10, 4.25, 0.15),
		Vector3.new(2.10, 4.28, 0.20),
		Vector3.new(-1.75, 4.55, 0.92),
		Vector3.new(1.78, 4.52, 0.95),
	}
	for i, pos in fireflyAnchors do
		local fPart = makePart(`RJFirefly_{i}`, Vector3.new(0.09, 0.09, 0.09), CFrame.new(pos), FIREFLY_RED, Enum.Material.Neon, Enum.PartType.Ball)
		local fLight = Instance.new("PointLight")
		fLight.Name = "FireflyGlow"
		fLight.Color = FIREFLY_RED
		fLight.Range = 2.8
		fLight.Brightness = 1.15
		fLight.Enabled = false
		fLight.Parent = fPart
		table.insert(_fireflies, {
			part = fPart,
			light = fLight,
			basePos = pos,
			phase = i * 0.95,
			radiusX = 0.16 + (i % 3) * 0.06,
			radiusZ = 0.14 + (i % 2) * 0.06,
		})
	end

	-- 4. Sculpted Heart Altar Pedestal in the Center (fits 2 flat lying cards)
	local lobeSize = Vector3.new(1.88, 0.24, 1.88)
	local tipSize = Vector3.new(2.16, 0.24, 2.16)
	makePart("HeartAltarLobeL", lobeSize, CFrame.new(-0.62, 3.63, -0.34) * CFrame.Angles(0, 0, math.rad(90)), HEART_ALTAR_BASE, Enum.Material.Marble, Enum.PartType.Cylinder)
	-- Note Cylinder height axis is X! So rotate Z=90 makes disc vertical? Wait: rotate Z=90 makes Cylinder axis along Y!
	-- Wait: size of Cylinder with Z=90 rotation: X = height (0.24), Y = diameter (1.88), Z = diameter (1.88)! Let's fix axis properly!
	local existingLobeL = model:FindFirstChild("HeartAltarLobeL")
	if existingLobeL then
		existingLobeL:Destroy()
	end
	makePart("HeartAltarLobeL", Vector3.new(0.24, 1.92, 1.92), CFrame.new(-0.64, 3.63, -0.30) * CFrame.Angles(0, 0, math.rad(90)), HEART_ALTAR_BASE, Enum.Material.Marble, Enum.PartType.Cylinder)
	makePart("HeartAltarLobeR", Vector3.new(0.24, 1.92, 1.92), CFrame.new(0.64, 3.63, -0.30) * CFrame.Angles(0, 0, math.rad(90)), HEART_ALTAR_BASE, Enum.Material.Marble, Enum.PartType.Cylinder)
	makePart("HeartAltarPoint", tipSize, CFrame.new(0, 3.63, 0.34) * CFrame.Angles(0, math.rad(45), 0), HEART_ALTAR_BASE, Enum.Material.Marble, Enum.PartType.Block)

	-- Inner glowing velvet heart surface
	makePart("HeartVelvetL", Vector3.new(0.06, 1.66, 1.66), CFrame.new(-0.64, 3.74, -0.30) * CFrame.Angles(0, 0, math.rad(90)), HEART_ALTAR_VELVET, Enum.Material.Fabric, Enum.PartType.Cylinder)
	makePart("HeartVelvetR", Vector3.new(0.06, 1.66, 1.66), CFrame.new(0.64, 3.74, -0.30) * CFrame.Angles(0, 0, math.rad(90)), HEART_ALTAR_VELVET, Enum.Material.Fabric, Enum.PartType.Cylinder)
	makePart("HeartVelvetPoint", Vector3.new(1.88, 0.06, 1.88), CFrame.new(0, 3.74, 0.32) * CFrame.Angles(0, math.rad(45), 0), HEART_ALTAR_VELVET, Enum.Material.Fabric, Enum.PartType.Block)

	-- Two lying card pedestals
	makePart("RJSlotBedLeft", Vector3.new(1.04, 0.06, 1.44), CFrame.new(-0.58, 3.78, 0.04), Color3.fromRGB(44, 18, 32), Enum.Material.Slate)
	makePart("RJSlotRimLeft", Vector3.new(1.12, 0.02, 1.52), CFrame.new(-0.58, 3.77, 0.04), PINK_LIGHT, Enum.Material.Neon, Enum.PartType.Block, 0.45)
	makePart("RJSlotBedRight", Vector3.new(1.04, 0.06, 1.44), CFrame.new(0.58, 3.78, 0.04), Color3.fromRGB(44, 18, 32), Enum.Material.Slate)
	makePart("RJSlotRimRight", Vector3.new(1.12, 0.02, 1.52), CFrame.new(0.58, 3.77, 0.04), PURPLE_LIGHT, Enum.Material.Neon, Enum.PartType.Block, 0.45)

	-- Click hitbox covering the heart altar
	local clickHit = makePart("RJAltarClickHit", Vector3.new(3.2, 0.55, 2.5), CFrame.new(0, 3.92, 0.04), PINK_LIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	clickHit.CanQuery = true

	-- Pink atmospheric key & rim lights
	local keyHost = makePart("RJLightHost", Vector3.new(0.1, 0.1, 0.1), CFrame.new(0, 5.85, 0.45), PINK_LIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	local keyLight = Instance.new("PointLight")
	keyLight.Name = "RJPinkKeyLight"
	keyLight.Color = Color3.fromRGB(255, 134, 206)
	keyLight.Range = 16
	keyLight.Brightness = 2.1
	keyLight.Shadows = true
	keyLight.Enabled = false
	keyLight.Parent = keyHost

	local mistEmitter = Instance.new("ParticleEmitter")
	mistEmitter.Name = "RJForestSparks"
	mistEmitter.Enabled = false
	mistEmitter.LightEmission = 0.75
	mistEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, PINK_LIGHT),
		ColorSequenceKeypoint.new(0.6, FIREFLY_RED),
		ColorSequenceKeypoint.new(1, PURPLE_LIGHT),
	})
	mistEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.5, 0.09),
		NumberSequenceKeypoint.new(1, 0.02),
	})
	mistEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.4, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	mistEmitter.Lifetime = NumberRange.new(2.2, 4.0)
	mistEmitter.Rate = 10
	mistEmitter.Speed = NumberRange.new(0.15, 0.45)
	mistEmitter.EmissionDirection = Enum.NormalId.Top
	mistEmitter.SpreadAngle = Vector2.new(75, 75)
	mistEmitter.Parent = makePart("RJMistHost", Vector3.new(6.0, 0.1, 4.5), CFrame.new(0, 3.65, -0.4), PINK_LIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)

	-- Pink explosion particle burst for the uniting ceremony
	local burstHost = makePart("RJBurstHost", Vector3.new(1.8, 0.2, 1.4), CFrame.new(0, 4.02, 0.04), PINK_LIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	local pinkBurst = Instance.new("ParticleEmitter")
	pinkBurst.Name = "RJPinkExplosion"
	pinkBurst.Enabled = false
	pinkBurst.LightEmission = 0.85
	pinkBurst.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 224, 244)),
		ColorSequenceKeypoint.new(0.4, PINK_LIGHT),
		ColorSequenceKeypoint.new(1, PURPLE_LIGHT),
	})
	pinkBurst.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(0.35, 0.26),
		NumberSequenceKeypoint.new(1, 0.03),
	})
	pinkBurst.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	pinkBurst.Lifetime = NumberRange.new(0.6, 1.15)
	pinkBurst.Rate = 0
	pinkBurst.Speed = NumberRange.new(3.2, 6.8)
	pinkBurst.EmissionDirection = Enum.NormalId.Top
	pinkBurst.SpreadAngle = Vector2.new(85, 85)
	pinkBurst.Acceleration = Vector3.new(0, -3.8, 0)
	pinkBurst.Parent = burstHost

	-- 5. Two gradient arrows: Left = Pink -> Dark Pink, Right = Purple -> Dark Purple
	local function buildGradientArrow(arrowName: string, anchorPos: Vector3, topCol: Color3, midCol: Color3, tipCol: Color3)
		local arrow = Instance.new("Model")
		arrow.Name = arrowName
		arrow.Parent = model

		local parts = {
			{ name = "ArrowShaftTop", size = Vector3.new(0.10, 0.20, 0.10), offset = CFrame.new(0, 0.28, 0), col = topCol },
			{ name = "ArrowShaftBot", size = Vector3.new(0.10, 0.20, 0.10), offset = CFrame.new(0, 0.10, 0), col = midCol },
			{ name = "ArrowWingL", size = Vector3.new(0.24, 0.09, 0.10), offset = CFrame.new(-0.09, 0.03, 0) * CFrame.Angles(0, 0, math.rad(-42)), col = tipCol },
			{ name = "ArrowWingR", size = Vector3.new(0.24, 0.09, 0.10), offset = CFrame.new(0.09, 0.03, 0) * CFrame.Angles(0, 0, math.rad(42)), col = tipCol },
			{ name = "ArrowTip", size = Vector3.new(0.14, 0.14, 0.10), offset = CFrame.new(0, -0.05, 0) * CFrame.Angles(0, 0, math.rad(45)), col = tipCol },
		}
		local anchorCF = CFrame.new(anchorPos)
		for idx, spec in parts do
			local p = makePart(spec.name, spec.size, anchorCF * spec.offset, spec.col, Enum.Material.Neon, Enum.PartType.Block, 0, arrow)
			p:SetAttribute("ArrowOffset", spec.offset)
			p:SetAttribute("BaseX", anchorPos.X)
			p:SetAttribute("BaseZ", anchorPos.Z)
			if idx == 1 then
				local aLight = Instance.new("PointLight")
				aLight.Name = "ArrowGlow"
				aLight.Color = topCol
				aLight.Range = 4.5
				aLight.Brightness = 1.4
				aLight.Enabled = false
				aLight.Parent = p
			end
		end
	end

	buildGradientArrow("RJArrowPinkLeft", Vector3.new(-0.58, ARROW_BASE_Y, 0.04), PINK_LIGHT, PINK_LIGHT:Lerp(PINK_DEEP, 0.5), PINK_DEEP)
	buildGradientArrow("RJArrowPurpleRight", Vector3.new(0.58, ARROW_BASE_Y, 0.04), PURPLE_LIGHT, PURPLE_LIGHT:Lerp(PURPLE_DEEP, 0.5), PURPLE_DEEP)

	local cardsFolder = Instance.new("Folder")
	cardsFolder.Name = "RJCards3D"
	cardsFolder.Parent = model

	local crestsFolder = Instance.new("Folder")
	crestsFolder.Name = "RJHeartCrests3D"
	crestsFolder.Parent = model

	return model
end

function RomeoJuliet3DView.SetDioramaVisible(visible: boolean)
	local model = ensureRomeoJulietModel()
	if not model then
		return
	end
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local shownTrans = desc:GetAttribute("ShownTransparency")
			local targetTrans = if type(shownTrans) == "number" then shownTrans else 0
			desc.Transparency = if visible then targetTrans else 1
			if desc.Name == "RJAltarClickHit" or (desc.Parent and string.sub(desc.Parent.Name, 1, 7) == "RJArrow") then
				desc.CanQuery = visible
			end
		elseif desc:IsA("PointLight") then
			desc.Enabled = visible
		elseif desc:IsA("ParticleEmitter") then
			if desc.Name == "RJForestSparks" then
				desc.Enabled = visible
			else
				desc.Enabled = false
			end
		end
	end
end

local function clear3DCardsAndCrests()
	_partA, _rootA = nil, nil
	_partB, _rootB = nil, nil
	local model = ensureRomeoJulietModel()
	if not model then
		return
	end
	local cf = model:FindFirstChild("RJCards3D")
	if cf then
		cf:ClearAllChildren()
	end
	local crests = model:FindFirstChild("RJHeartCrests3D")
	if crests then
		crests:ClearAllChildren()
	end
end

local function setArrowVisible(arrowName: string, visible: boolean)
	local model = ensureRomeoJulietModel()
	if not model then
		return
	end
	local arrow = model:FindFirstChild(arrowName)
	if not arrow then
		return
	end
	for _, ch in arrow:GetDescendants() do
		if ch:IsA("BasePart") then
			ch.Transparency = if visible then 0 else 1
			ch.CanQuery = visible
		elseif ch:IsA("PointLight") then
			ch.Enabled = visible
		end
	end
end

local function spawnCard3D(name: string, card: CardInstance, worldPos: Vector3): (Part?, Frame?)
	local model = ensureRomeoJulietModel()
	if not model then
		return nil, nil
	end
	local folder = model:FindFirstChild("RJCards3D")
	if not folder then
		return nil, nil
	end

	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = true
	part.Material = Enum.Material.Cardboard
	part.Color = Color3.fromRGB(224, 198, 152)
	part.Size = Vector3.new(0.92, 0.036, 1.28)
	part.CFrame = CFrame.new(worldPos)
	part.Parent = folder

	local sgui = Instance.new("SurfaceGui")
	sgui.Name = "CardFaceGui"
	sgui.Face = Enum.NormalId.Top
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sgui.CanvasSize = Vector2.new(236, 316)
	sgui.ZOffset = 0.08
	sgui.LightInfluence = 0.05
	sgui.Brightness = 1.05
	sgui.Parent = part

	local v = CardView.Create(sgui, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
	v.setData({
		name = card.name,
		species = card.species,
		race = card.race,
		illustrationId = card.illustrationId,
		attack = card.attack,
		health = card.currentHealth,
		cost = card.cost,
		resourceType = card.resourceType,
		sigils = card.sigils,
		rarity = card.rarity,
		isMerged = card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil,
	})
	CardView.Register3DCard(part, sgui, v.root)
	return part, v.root
end

-- Spawns a hand-crafted 2.5D/3D beveled Heart Crest on the upper-right corner of a lying card
local function spawn25DHeartCrestOnCard(folder: Instance, cardPos: Vector3, crestName: string, outerCol: Color3, innerCol: Color3): { { part: Part, baseCF: CFrame } }
	local cornerCenter = cardPos + Vector3.new(0.32, 0.045, -0.44)
	local specs = {
		{ name = "BevelRimL", sz = Vector3.new(0.19, 0.042, 0.19), off = CFrame.new(-0.075, 0, -0.04), col = innerCol, shape = Enum.PartType.Cylinder, zRot = 90 },
		{ name = "BevelRimR", sz = Vector3.new(0.19, 0.042, 0.19), off = CFrame.new(0.075, 0, -0.04), col = innerCol, shape = Enum.PartType.Cylinder, zRot = 90 },
		{ name = "BevelRimTip", sz = Vector3.new(0.22, 0.042, 0.22), off = CFrame.new(0, 0, 0.045) * CFrame.Angles(0, math.rad(45), 0), col = innerCol, shape = Enum.PartType.Block, zRot = 0 },
		{ name = "TopLobeL", sz = Vector3.new(0.048, 0.15, 0.15), off = CFrame.new(-0.072, 0.025, -0.04), col = outerCol, shape = Enum.PartType.Cylinder, zRot = 90 },
		{ name = "TopLobeR", sz = Vector3.new(0.048, 0.15, 0.15), off = CFrame.new(0.072, 0.025, -0.04), col = outerCol, shape = Enum.PartType.Cylinder, zRot = 90 },
		{ name = "TopTip", sz = Vector3.new(0.175, 0.048, 0.175), off = CFrame.new(0, 0.025, 0.042) * CFrame.Angles(0, math.rad(45), 0), col = outerCol, shape = Enum.PartType.Block, zRot = 0 },
		{ name = "InnerGem", sz = Vector3.new(0.075, 0.056, 0.075), off = CFrame.new(0, 0.038, -0.005) * CFrame.Angles(0, math.rad(45), 0), col = Color3.fromRGB(255, 224, 246), shape = Enum.PartType.Block, zRot = 0 },
	}
	local created: { { part: Part, baseCF: CFrame } } = {}
	for i, sp in specs do
		local p = Instance.new("Part")
		p.Name = `{crestName}_{sp.name}`
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Material = Enum.Material.Neon
		p.Color = sp.col
		p.Shape = sp.shape
		if sp.shape == Enum.PartType.Cylinder and sp.zRot == 90 then
			-- For Cylinder: X is height! First 3 bevel parts had sz ordered differently; normalize:
			if i <= 2 then
				p.Size = Vector3.new(0.042, 0.19, 0.19)
			else
				p.Size = sp.sz
			end
			p.CFrame = CFrame.new(cornerCenter) * sp.off * CFrame.Angles(0, 0, math.rad(90))
		else
			p.Size = sp.sz
			p.CFrame = CFrame.new(cornerCenter) * sp.off
		end
		local baseCF = p.CFrame
		p.Parent = folder
		-- Start lifted & overscaled for spring drop animation
		p.Size = p.Size * 1.45
		p.CFrame = baseCF + Vector3.new(0, 0.42, 0)
		TweenService:Create(p, TweenInfo.new(0.56, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), {
			Size = (if i <= 2 then Vector3.new(0.042, 0.19, 0.19) else sp.sz),
			CFrame = baseCF,
		}):Play()
		table.insert(created, { part = p, baseCF = baseCF })
	end

	local cLight = Instance.new("PointLight")
	cLight.Color = outerCol
	cLight.Range = 3.5
	cLight.Brightness = 1.6
	cLight.Parent = created[4].part
	return created
end

local function triggerPinkExplosionAt(worldPos: Vector3)
	local model = ensureRomeoJulietModel()
	if not model then
		return
	end
	local burstHost = model:FindFirstChild("RJBurstHost") :: Part?
	if burstHost then
		burstHost.CFrame = CFrame.new(worldPos)
		local em = burstHost:FindFirstChild("RJPinkExplosion") :: ParticleEmitter?
		if em then
			em:Emit(48)
		end
	end
end

local function disconnectConns()
	if _keyConn then _keyConn:Disconnect(); _keyConn = nil end
	if _clickConn then _clickConn:Disconnect(); _clickConn = nil end
	if _animConn then _animConn:Disconnect(); _animConn = nil end
end

function RomeoJuliet3DView.Cleanup()
	disconnectConns()
	_pickingMode = false
	_uidA = nil
	_uidB = nil
	_busy = false
	clear3DCardsAndCrests()
	RomeoJuliet3DView.SetDioramaVisible(false)
end

function RomeoJuliet3DView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	disconnectConns()
	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	RomeoJuliet3DView.SetDioramaVisible(true)

	-- Gather eligible cards
	local eligible: { CardInstance } = {}
	for _, c in snap.deck do
		if isEligibleCard(c) then
			table.insert(eligible, c)
		end
	end

	if not snap.completed and #eligible < 2 then
		setArrowVisible("RJArrowPinkLeft", false)
		setArrowVisible("RJArrowPurpleRight", false)
		CameraController.SetMode("RomeoJulietFocus")
		_busy = true
		task.spawn(function()
			task.wait(0.30)
			DialogueController.PlaySequence(
				"Voz da Floresta Rosada",
				PINK_LIGHT,
				{ "Duas almas precisam caminhar contigo para selar este juramento... volte quando tiver mais criaturas." },
				{ darkGradient = true, voicePitch = 0.88 }
			)
			sendAction({ action = "NoTargetLeave" })
			_busy = false
			RomeoJuliet3DView.Cleanup()
			onExitDone()
		end)
		return
	end

	local cardA: CardInstance? = nil
	local cardB: CardInstance? = nil
	for _, c in snap.deck do
		if c.uid == _uidA then cardA = c end
		if c.uid == _uidB then cardB = c end
	end
	if not cardA then _uidA = nil end
	if not cardB then _uidB = nil end

	clear3DCardsAndCrests()
	if not snap.completed then
		if cardA then
			_partA, _rootA = spawnCard3D("RJSlotCardA", cardA, Vector3.new(-0.58, 3.84, 0.04))
		end
		if cardB then
			_partB, _rootB = spawnCard3D("RJSlotCardB", cardB, Vector3.new(0.58, 3.84, 0.04))
		end
	end

	local header = Instance.new("Frame")
	header.Name = "RJHeader"
	header.Size = UDim2.new(0.78, 0, 0, 52)
	header.Position = UDim2.new(0.5, 0, 0.025, 0)
	header.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(header, PINK_LIGHT)
	header.BackgroundTransparency = 0.16
	header.Parent = stageContainer

	local hText = Instance.new("TextLabel")
	hText.Size = UDim2.new(0.95, 0, 0.85, 0)
	hText.Position = UDim2.fromScale(0.5, 0.5)
	hText.AnchorPoint = Vector2.new(0.5, 0.5)
	hText.BackgroundTransparency = 1
	hText.Font = ThemeConfig.Fonts.Title
	hText.TextScaled = true
	hText.TextColor3 = PINK_LIGHT
	hText.Parent = header

	if snap.completed then
		setArrowVisible("RJArrowPinkLeft", false)
		setArrowVisible("RJArrowPurpleRight", false)
		CameraController.SetMode("RomeoJulietFocus")
		hText.Text = snap.resultMessage or "Juramento de Romeu e Julieta selado!"

		-- Keep bonded cards displayed on the heart altar if available
		local bonded: { CardInstance } = {}
		for _, c in snap.deck do
			if c.sigils and table.find(c.sigils, "Romeu e Julieta") ~= nil then
				table.insert(bonded, c)
			end
		end
		if #bonded >= 2 then
			spawnCard3D("RJCompletedA", bonded[#bonded - 1], Vector3.new(-0.58, 3.84, 0.04))
			spawnCard3D("RJCompletedB", bonded[#bonded], Vector3.new(0.58, 3.84, 0.04))
		end

		UIStyleUtil.CreateActionButton(stageContainer, "VOLTAR AO MAPA", UDim2.new(0, 220, 0, 44), UDim2.new(0.5, 0, 0.88, 0), {
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				RomeoJuliet3DView.Cleanup()
				onExitDone()
			end,
		})
		return
	end

	setArrowVisible("RJArrowPinkLeft", not _pickingMode and cardA == nil)
	setArrowVisible("RJArrowPurpleRight", not _pickingMode and cardB == nil)

	if not cardA then
		hText.Text = if _pickingMode
			then "1/2 — ESCOLHA A PRIMEIRA CRIATURA (QUALQUER RAÇA, EXCETO ESQUILO/PECADO)"
			else "ROMEU E JULIETA — Clique no altar (ou [S]) para posicionar 2 cartas (-1 Custo, +1 ATQ/+1 VIDA)"
	elseif not cardB then
		hText.Text = if _pickingMode
			then `2/2 — ESCOLHA O PAR DE "{string.upper(cardA.name)}" PARA UNIR`
			else `1/2: {cardA.name} posicionada! Clique no altar (ou [S]) para escolher a segunda carta`
	else
		hText.Text = `{cardA.name} e {cardB.name} repousam no altar de coração...`
	end

	-- Deck pick grid overlay (cannot be refused!)
	local deckSpread = Instance.new("Frame")
	deckSpread.Name = "RJDeckSpread"
	deckSpread.Size = UDim2.new(0.88, 0, 0.56, 0)
	deckSpread.Position = UDim2.new(0.5, 0, 0.55, 0)
	deckSpread.AnchorPoint = Vector2.new(0.5, 0.5)
	deckSpread.BackgroundColor3 = Color3.fromRGB(24, 12, 22)
	deckSpread.BackgroundTransparency = 0.18
	deckSpread.BorderSizePixel = 0
	deckSpread.Visible = _pickingMode
	deckSpread.Parent = stageContainer
	Instance.new("UICorner", deckSpread).CornerRadius = UDim.new(0, 6)
	local spStroke = Instance.new("UIStroke")
	spStroke.Color = PINK_LIGHT
	spStroke.Thickness = 2.2
	spStroke.Parent = deckSpread

	local gridScroll = Instance.new("ScrollingFrame")
	gridScroll.Size = UDim2.new(1, -24, 1, -20)
	gridScroll.Position = UDim2.fromScale(0.5, 0.5)
	gridScroll.AnchorPoint = Vector2.new(0.5, 0.5)
	gridScroll.BackgroundTransparency = 1
	gridScroll.BorderSizePixel = 0
	gridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	gridScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	gridScroll.Parent = deckSpread

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0, 120, 0, 166)
	grid.CellPadding = UDim2.new(0, 10, 0, 10)
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.Parent = gridScroll

	-- Heartbeat button "Uni-los para sempre?" when both cards are placed on the heart altar
	local uniteBtn: TextButton? = nil
	local uniteScale: UIScale? = nil
	local uniteStroke: UIStroke? = nil

	local function executeUniteAnimation(pickedA: CardInstance, pickedB: CardInstance)
		if _busy then
			return
		end
		_busy = true
		_pickingMode = false
		deckSpread.Visible = false
		if uniteBtn then
			uniteBtn.Visible = false
		end
		setArrowVisible("RJArrowPinkLeft", false)
		setArrowVisible("RJArrowPurpleRight", false)
		CameraController.SetMode("RomeoJulietFocus")
		hText.Text = "Entrelaçando seus destinos..."

		task.spawn(function()
			local model = ensureRomeoJulietModel()
			local crestsFolder = if model then model:FindFirstChild("RJHeartCrests3D") else nil
			local leftPos = Vector3.new(-0.58, 3.84, 0.04)
			local rightPos = Vector3.new(0.58, 3.84, 0.04)

			task.wait(0.25)

			-- 1. Spring 2.5D/3D Heart crests onto the upper-right corners of BOTH cards + pink bursts
			if crestsFolder then
				spawn25DHeartCrestOnCard(crestsFolder, leftPos, "HeartCrestA", PINK_LIGHT, PINK_DEEP)
				triggerPinkExplosionAt(leftPos + Vector3.new(0.32, 0.08, -0.44))
				AudioController.PlaySFX("Confirm", 1.15, 0.55)
				task.wait(0.18)
				spawn25DHeartCrestOnCard(crestsFolder, rightPos, "HeartCrestB", PURPLE_LIGHT, PURPLE_DEEP)
				triggerPinkExplosionAt(rightPos + Vector3.new(0.32, 0.08, -0.44))
				AudioController.PlaySFX("Confirm", 1.28, 0.55)
			end

			task.wait(0.22)

			-- 2. Escalating screen shake + smooth camera zoom into the paired cards for ~1.5s
			local cam = Workspace.CurrentCamera
			local startFov = if cam then cam.FieldOfView else 52
			local t0 = os.clock()
			while os.clock() - t0 < 1.50 do
				local progress = (os.clock() - t0) / 1.50
				CameraController.Shake(0.06 + progress * 0.28, 0.12)
				if cam then
					cam.FieldOfView = startFov - (13 * progress)
				end
				task.wait(0.04)
			end

			-- Snap back to normal focus FOV
			if cam then
				TweenService:Create(cam, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					FieldOfView = 52,
				}):Play()
			end
			CameraController.SetMode("RomeoJulietFocus")
			triggerPinkExplosionAt(Vector3.new(0, 4.02, 0.04))
			AudioController.PlaySFX("BossDefeat", 1.25, 0.55)

			-- 3. Commit server action
			local nextSnap = sendAction({
				action = "BindRomeoJuliet",
				uidA = pickedA.uid,
				uidB = pickedB.uid,
			})
			_uidA = nil
			_uidB = nil
			_busy = false
			if nextSnap then
				RomeoJuliet3DView.Render(stageContainer, nextSnap, sendAction, onExitDone)
			end
		end)
	end

	for _, card in snap.deck do
		if isEligibleCard(card) then
			local slot = Instance.new("TextButton")
			slot.Size = UDim2.new(0, 120, 0, 166)
			slot.BackgroundTransparency = 1
			slot.Text = ""
			slot.ZIndex = 30
			slot.Parent = gridScroll

			local cv = CardView.Create(slot, UDim2.fromScale(0.95, 0.95), UDim2.fromScale(0.5, 0.5), false)
			cv.setData({
				name = card.name,
				species = card.species,
				race = card.race,
				illustrationId = card.illustrationId,
				attack = card.attack,
				health = card.currentHealth,
				cost = card.cost,
				resourceType = card.resourceType,
				sigils = card.sigils,
				rarity = card.rarity,
				isMerged = card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil,
			})

			local alreadyChosen = (_uidA == card.uid or _uidB == card.uid)
			if alreadyChosen then
				cv.root.BackgroundTransparency = 0.45
			end

			slot.Activated:Connect(function()
				if _busy or alreadyChosen then
					return
				end
				AudioController.PlaySFX("CardSelect", 1.12, 0.45)
				if not _uidA then
					_uidA = card.uid
				elseif not _uidB then
					_uidB = card.uid
				end
				if _uidA and _uidB then
					_pickingMode = false
				end
				RomeoJuliet3DView.Render(stageContainer, snap, sendAction, onExitDone)
			end)
		end
	end

	if cardA and cardB and not _pickingMode then
		local btn = Instance.new("TextButton")
		btn.Name = "UniteForeverBtn"
		btn.Size = UDim2.new(0, 290, 0, 56)
		btn.Position = UDim2.new(0.5, 0, 0.80, 0)
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.BackgroundColor3 = Color3.fromRGB(48, 12, 34)
		btn.BackgroundTransparency = 0.12
		btn.Font = ThemeConfig.Fonts.Title
		btn.Text = "♥  Uni-los para sempre?  ♥"
		btn.TextColor3 = PINK_LIGHT
		btn.TextScaled = true
		btn.AutoButtonColor = false
		btn.ZIndex = 36
		btn.Parent = stageContainer
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 10)

		local bPad = Instance.new("UIPadding")
		bPad.PaddingLeft = UDim.new(0, 14)
		bPad.PaddingRight = UDim.new(0, 14)
		bPad.PaddingTop = UDim.new(0, 6)
		bPad.PaddingBottom = UDim.new(0, 6)
		bPad.Parent = btn

		local bGrad = Instance.new("UIGradient")
		bGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 118, 198)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(224, 68, 142)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 56, 224)),
		})
		bGrad.Parent = btn

		local bStroke = Instance.new("UIStroke")
		bStroke.Color = PINK_LIGHT
		bStroke.Thickness = 2.6
		bStroke.Parent = btn

		local bScale = Instance.new("UIScale")
		bScale.Scale = 1
		bScale.Parent = btn

		uniteBtn = btn
		uniteScale = bScale
		uniteStroke = bStroke

		btn.Activated:Connect(function()
			executeUniteAnimation(cardA, cardB)
		end)

		UIStyleUtil.CreateActionButton(stageContainer, "TROCAR CARTAS", UDim2.new(0, 165, 0, 36), UDim2.new(0.5, 0, 0.90, 0), {
			onClick = function()
				if _busy then return end
				AudioController.PlaySFX("Hover", 0.92, 0.35)
				_uidA = nil
				_uidB = nil
				_pickingMode = true
				RomeoJuliet3DView.Render(stageContainer, snap, sendAction, onExitDone)
			end,
		})
	elseif _pickingMode then
		UIStyleUtil.CreateActionButton(stageContainer, "[W] VER ALTAR", UDim2.new(0, 175, 0, 38), UDim2.new(0.5, 0, 0.89, 0), {
			onClick = function()
				if _busy then return end
				AudioController.PlaySFX("Hover", 1.0, 0.3)
				_pickingMode = false
				RomeoJuliet3DView.Render(stageContainer, snap, sendAction, onExitDone)
			end,
		})
	else
		UIStyleUtil.CreateActionButton(stageContainer, "[S] ESCOLHER CARTAS", UDim2.new(0, 210, 0, 42), UDim2.new(0.5, 0, 0.87, 0), {
			onClick = function()
				if _busy then return end
				AudioController.PlaySFX("CardSelect", 1.05, 0.35)
				_pickingMode = true
				RomeoJuliet3DView.Render(stageContainer, snap, sendAction, onExitDone)
			end,
		})
	end

	CameraController.SetMode(if _pickingMode then "RomeoJulietDeckPick" else "RomeoJulietFocus")

	local function togglePicking(pick: boolean)
		if _busy or snap.completed then return end
		if _pickingMode ~= pick then
			_pickingMode = pick
			AudioController.PlaySFX("Hover", if pick then 1.1 else 0.95, 0.35)
			RomeoJuliet3DView.Render(stageContainer, snap, sendAction, onExitDone)
		end
	end

	_keyConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or _busy or snap.completed or SeloJournalController.IsOpen() then
			return
		end
		local kc = input.KeyCode
		if kc == Enum.KeyCode.S then
			togglePicking(true)
		elseif kc == Enum.KeyCode.W then
			togglePicking(false)
		end
	end)

	_clickConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or _busy or _pickingMode or snap.completed or SeloJournalController.IsOpen() then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local cam = Workspace.CurrentCamera
		local model = ensureRomeoJulietModel()
		if not cam or not model then return end
		local mPos = UserInputService:GetMouseLocation()
		local inset = GuiService:GetGuiInset()
		local ray = cam:ViewportPointToRay(mPos.X - inset.X, mPos.Y - inset.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { model }
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * 40, params)
		if hit and hit.Instance then
			local n = hit.Instance.Name
			local pName = hit.Instance.Parent and hit.Instance.Parent.Name or ""
			if n == "RJAltarClickHit" or string.sub(pName, 1, 7) == "RJArrow" then
				togglePicking(true)
			end
		end
	end)

	_animConn = RunService.RenderStepped:Connect(function(dt: number)
		_elapsed += dt
		local model = ensureRomeoJulietModel()
		if model then
			for _, arrowName in { "RJArrowPinkLeft", "RJArrowPurpleRight" } do
				local arrow = model:FindFirstChild(arrowName)
				if arrow then
					local offsetPhase = if arrowName == "RJArrowPinkLeft" then 0 else 1.4
					local bobY = math.sin(_elapsed * 3.8 + offsetPhase) * 0.14
					for _, part in arrow:GetChildren() do
						if part:IsA("BasePart") then
							local off = part:GetAttribute("ArrowOffset")
							local bx = part:GetAttribute("BaseX")
							local bz = part:GetAttribute("BaseZ")
							if typeof(off) == "CFrame" and type(bx) == "number" and type(bz) == "number" then
								part.CFrame = CFrame.new(bx, ARROW_BASE_Y + bobY, bz) * off
							end
						end
					end
				end
			end

			for _, ff in _fireflies do
				if ff.part.Parent then
					local nx = ff.basePos.X + math.sin(_elapsed * 1.15 + ff.phase) * ff.radiusX
					local ny = ff.basePos.Y + math.sin(_elapsed * 2.25 + ff.phase * 1.4) * 0.12
					local nz = ff.basePos.Z + math.cos(_elapsed * 0.95 + ff.phase) * ff.radiusZ
					ff.part.CFrame = CFrame.new(nx, ny, nz)
					local flick = 0.5 + 0.5 * math.sin(_elapsed * 5.2 + ff.phase * 2.0)
					ff.light.Brightness = 0.75 + flick * 0.85
				end
			end
		end

		-- Rhythmic double-lub-dub heartbeat pulse + fade-out/in on "Uni-los para sempre?" button
		if uniteBtn and uniteBtn.Parent and uniteScale and uniteStroke then
			local cycle = (_elapsed * 1.25) % 1
			local beat = 0
			if cycle < 0.14 then
				beat = math.sin((cycle / 0.14) * math.pi)
			elseif cycle >= 0.22 and cycle < 0.36 then
				beat = math.sin(((cycle - 0.22) / 0.14) * math.pi) * 0.72
			end
			uniteScale.Scale = 1 + beat * 0.085
			uniteBtn.TextTransparency = 0.05 + (1 - beat) * 0.42
			uniteBtn.BackgroundTransparency = 0.08 + (1 - beat) * 0.26
			uniteStroke.Transparency = 0.08 + (1 - beat) * 0.45
		end
	end)
end

return RomeoJuliet3DView
