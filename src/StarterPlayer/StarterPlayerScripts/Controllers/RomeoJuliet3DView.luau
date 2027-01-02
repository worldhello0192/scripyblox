--!strict

local GuiService = game:GetService("GuiService")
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
local ARROW_BASE_Y = 5.55

local CARD_A_CF = CFrame.new(-0.66, 4.44, 0.04) * CFrame.Angles(0, math.rad(10), 0)
local CARD_B_CF = CFrame.new(0.66, 4.44, 0.04) * CFrame.Angles(0, math.rad(-10), 0)

local _pickingMode = false
local _uidA: string? = nil
local _uidB: string? = nil
local _busy = false
local _introPlayed = false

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

	-- 4. Sculpted Heart Altar Pedestal holding two standing cards upright
	local tipSize = Vector3.new(2.16, 0.24, 2.16)
	makePart("HeartAltarLobeL", Vector3.new(0.24, 1.92, 1.92), CFrame.new(-0.64, 3.63, -0.30) * CFrame.Angles(0, 0, math.rad(90)), HEART_ALTAR_BASE, Enum.Material.Marble, Enum.PartType.Cylinder)
	makePart("HeartAltarLobeR", Vector3.new(0.24, 1.92, 1.92), CFrame.new(0.64, 3.63, -0.30) * CFrame.Angles(0, 0, math.rad(90)), HEART_ALTAR_BASE, Enum.Material.Marble, Enum.PartType.Cylinder)
	makePart("HeartAltarPoint", tipSize, CFrame.new(0, 3.63, 0.34) * CFrame.Angles(0, math.rad(45), 0), HEART_ALTAR_BASE, Enum.Material.Marble, Enum.PartType.Block)

	makePart("HeartVelvetL", Vector3.new(0.06, 1.66, 1.66), CFrame.new(-0.64, 3.74, -0.30) * CFrame.Angles(0, 0, math.rad(90)), HEART_ALTAR_VELVET, Enum.Material.Fabric, Enum.PartType.Cylinder)
	makePart("HeartVelvetR", Vector3.new(0.06, 1.66, 1.66), CFrame.new(0.64, 3.74, -0.30) * CFrame.Angles(0, 0, math.rad(90)), HEART_ALTAR_VELVET, Enum.Material.Fabric, Enum.PartType.Cylinder)
	makePart("HeartVelvetPoint", Vector3.new(1.88, 0.06, 1.88), CFrame.new(0, 3.74, 0.32) * CFrame.Angles(0, math.rad(45), 0), HEART_ALTAR_VELVET, Enum.Material.Fabric, Enum.PartType.Block)

	-- Narrow upright card stand grooves on the heart altar
	makePart("RJSlotBedLeft", Vector3.new(1.06, 0.06, 0.24), CFrame.new(-0.66, 3.78, 0.04) * CFrame.Angles(0, math.rad(10), 0), Color3.fromRGB(44, 18, 32), Enum.Material.Slate)
	makePart("RJSlotRimLeft", Vector3.new(1.14, 0.03, 0.30), CFrame.new(-0.66, 3.77, 0.04) * CFrame.Angles(0, math.rad(10), 0), PINK_LIGHT, Enum.Material.Neon, Enum.PartType.Block, 0.35)
	makePart("RJSlotBedRight", Vector3.new(1.06, 0.06, 0.24), CFrame.new(0.66, 3.78, 0.04) * CFrame.Angles(0, math.rad(-10), 0), Color3.fromRGB(44, 18, 32), Enum.Material.Slate)
	makePart("RJSlotRimRight", Vector3.new(1.14, 0.03, 0.30), CFrame.new(0.66, 3.77, 0.04) * CFrame.Angles(0, math.rad(-10), 0), PURPLE_LIGHT, Enum.Material.Neon, Enum.PartType.Block, 0.35)

	-- Click hitbox covering the heart altar & standing space
	local clickHit = makePart("RJAltarClickHit", Vector3.new(3.4, 1.65, 2.5), CFrame.new(0, 4.45, 0.04), PINK_LIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	clickHit.CanQuery = true

	-- Pink atmospheric key light
	local keyHost = makePart("RJLightHost", Vector3.new(0.1, 0.1, 0.1), CFrame.new(0, 5.95, 0.75), PINK_LIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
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
	mistEmitter.Rate = 12
	mistEmitter.Speed = NumberRange.new(0.18, 0.48)
	mistEmitter.EmissionDirection = Enum.NormalId.Top
	mistEmitter.SpreadAngle = Vector2.new(75, 75)
	mistEmitter.Parent = makePart("RJMistHost", Vector3.new(6.0, 0.1, 4.5), CFrame.new(0, 3.65, -0.4), PINK_LIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)

	-- Rising pink particles around both cards during bonding
	for _, slotSide in { { n = "Left", pos = Vector3.new(-0.66, 3.92, 0.04) }, { n = "Right", pos = Vector3.new(0.66, 3.92, 0.04) } } do
		local host = makePart(`RJRisingHost_{slotSide.n}`, Vector3.new(1.0, 0.1, 0.4), CFrame.new(slotSide.pos), PINK_LIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
		local rising = Instance.new("ParticleEmitter")
		rising.Name = "RJRisingSparks"
		rising.Enabled = false
		rising.LightEmission = 0.95
		rising.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 224, 248)),
			ColorSequenceKeypoint.new(0.5, PINK_LIGHT),
			ColorSequenceKeypoint.new(1, PURPLE_LIGHT),
		})
		rising.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.07),
			NumberSequenceKeypoint.new(0.45, 0.16),
			NumberSequenceKeypoint.new(1, 0.03),
		})
		rising.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.7, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		rising.Lifetime = NumberRange.new(0.9, 1.7)
		rising.Rate = 28
		rising.Speed = NumberRange.new(1.1, 2.2)
		rising.EmissionDirection = Enum.NormalId.Top
		rising.SpreadAngle = Vector2.new(25, 25)
		rising.Parent = host

		-- Large purple-gradient explosion spores bursting above each card at climax!
		local sporeHost = makePart(`RJBigSporeHost_{slotSide.n}`, Vector3.new(0.95, 0.2, 0.5), CFrame.new(slotSide.pos + Vector3.new(0, 1.05, 0)), PURPLE_LIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
		local bigSpores = Instance.new("ParticleEmitter")
		bigSpores.Name = "RJPurpleBigSpores"
		bigSpores.Enabled = false
		bigSpores.LightEmission = 0.90
		bigSpores.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(238, 178, 255)),
			ColorSequenceKeypoint.new(0.45, PURPLE_LIGHT),
			ColorSequenceKeypoint.new(0.85, PINK_LIGHT),
			ColorSequenceKeypoint.new(1, PURPLE_DEEP),
		})
		bigSpores.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.18),
			NumberSequenceKeypoint.new(0.45, 0.44),
			NumberSequenceKeypoint.new(1, 0.10),
		})
		bigSpores.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.7, 0.22),
			NumberSequenceKeypoint.new(1, 1),
		})
		bigSpores.Lifetime = NumberRange.new(0.9, 1.75)
		bigSpores.Rate = 0
		bigSpores.Speed = NumberRange.new(2.2, 5.2)
		bigSpores.EmissionDirection = Enum.NormalId.Top
		bigSpores.SpreadAngle = Vector2.new(68, 68)
		bigSpores.Acceleration = Vector3.new(0, -1.6, 0)
		bigSpores.Parent = sporeHost
	end

	-- Pink explosion particle burst for the heart crest impacts
	local burstHost = makePart("RJBurstHost", Vector3.new(1.8, 0.2, 1.4), CFrame.new(0, 4.65, 0.04), PINK_LIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	local pinkBurst = Instance.new("ParticleEmitter")
	pinkBurst.Name = "RJPinkExplosion"
	pinkBurst.Enabled = false
	pinkBurst.LightEmission = 0.90
	pinkBurst.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 224, 244)),
		ColorSequenceKeypoint.new(0.4, PINK_LIGHT),
		ColorSequenceKeypoint.new(1, PURPLE_LIGHT),
	})
	pinkBurst.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.10),
		NumberSequenceKeypoint.new(0.35, 0.28),
		NumberSequenceKeypoint.new(1, 0.04),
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

	buildGradientArrow("RJArrowPinkLeft", Vector3.new(-0.66, ARROW_BASE_Y, 0.04), PINK_LIGHT, PINK_LIGHT:Lerp(PINK_DEEP, 0.5), PINK_DEEP)
	buildGradientArrow("RJArrowPurpleRight", Vector3.new(0.66, ARROW_BASE_Y, 0.04), PURPLE_LIGHT, PURPLE_LIGHT:Lerp(PURPLE_DEEP, 0.5), PURPLE_DEEP)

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

-- Spawns an upright standing 3D card on the heart altar with a glowing pink aura light
local function spawnCard3D(name: string, card: CardInstance, worldCF: CFrame): (Part?, Frame?)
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
	part.Size = Vector3.new(0.92, 1.30, 0.046)
	part.CFrame = worldCF
	part.Parent = folder

	local cardLight = Instance.new("PointLight")
	cardLight.Name = "CardPinkGlowLight"
	cardLight.Color = PINK_LIGHT
	cardLight.Range = 5.2
	cardLight.Brightness = 0.85
	cardLight.Parent = part

	local sgui = Instance.new("SurfaceGui")
	sgui.Name = "CardFaceGui"
	sgui.Face = Enum.NormalId.Back
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sgui.CanvasSize = Vector2.new(236, 316)
	sgui.ZOffset = 0.08
	sgui.LightInfluence = 0.04
	sgui.Brightness = 1.10
	sgui.Parent = part

	local backGui = Instance.new("SurfaceGui")
	backGui.Name = "CardBackGui"
	backGui.Face = Enum.NormalId.Front
	backGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	backGui.CanvasSize = Vector2.new(236, 316)
	backGui.LightInfluence = 0.20
	backGui.Parent = part
	local backFrame = Instance.new("Frame")
	backFrame.Size = UDim2.fromScale(1, 1)
	backFrame.Parent = backGui
	CardView.BuildMysticCardBack(backFrame, 2, nil)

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

-- Spawns a hand-crafted 2.5D/3D beveled Heart Crest on the upper-right FRONT corner of an upright card
local function spawn25DHeartCrestOnCard(folder: Instance, cardCF: CFrame, crestName: string, outerCol: Color3, innerCol: Color3)
	local cornerCF = cardCF * CFrame.new(0.32, 0.44, 0.042)
	local specs = {
		{ name = "BevelRimL", sz = Vector3.new(0.18, 0.18, 0.042), off = CFrame.new(-0.068, 0.036, 0), col = innerCol, shape = Enum.PartType.Cylinder, xRot = 0, yRot = 90 },
		{ name = "BevelRimR", sz = Vector3.new(0.18, 0.18, 0.042), off = CFrame.new(0.068, 0.036, 0), col = innerCol, shape = Enum.PartType.Cylinder, xRot = 0, yRot = 90 },
		{ name = "BevelRimTip", sz = Vector3.new(0.21, 0.21, 0.042), off = CFrame.new(0, -0.042, 0) * CFrame.Angles(0, 0, math.rad(45)), col = innerCol, shape = Enum.PartType.Block, xRot = 0, yRot = 0 },
		{ name = "TopLobeL", sz = Vector3.new(0.145, 0.145, 0.048), off = CFrame.new(-0.065, 0.036, 0.022), col = outerCol, shape = Enum.PartType.Cylinder, xRot = 0, yRot = 90 },
		{ name = "TopLobeR", sz = Vector3.new(0.145, 0.145, 0.048), off = CFrame.new(0.065, 0.036, 0.022), col = outerCol, shape = Enum.PartType.Cylinder, xRot = 0, yRot = 90 },
		{ name = "TopTip", sz = Vector3.new(0.17, 0.17, 0.048), off = CFrame.new(0, -0.040, 0.022) * CFrame.Angles(0, 0, math.rad(45)), col = outerCol, shape = Enum.PartType.Block, xRot = 0, yRot = 0 },
		{ name = "InnerGem", sz = Vector3.new(0.075, 0.075, 0.056), off = CFrame.new(0, 0.004, 0.036) * CFrame.Angles(0, 0, math.rad(45)), col = Color3.fromRGB(255, 224, 246), shape = Enum.PartType.Block, xRot = 0, yRot = 0 },
	}
	local createdTop: Part? = nil
	for i, sp in specs do
		local p = Instance.new("Part")
		p.Name = `{crestName}_{sp.name}`
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Material = Enum.Material.Neon
		p.Color = sp.col
		p.Shape = sp.shape
		local finalSz = sp.sz
		if sp.shape == Enum.PartType.Cylinder and sp.yRot == 90 then
			-- Cylinder X axis = thickness along Z when rotated Y=90!
			finalSz = Vector3.new(sp.sz.Z, sp.sz.Y, sp.sz.X)
			p.CFrame = cornerCF * sp.off * CFrame.Angles(0, math.rad(90), 0)
		else
			p.CFrame = cornerCF * sp.off
		end
		local baseCF = p.CFrame
		p.Parent = folder
		-- Spring pop in from front-upward into upright corner
		p.Size = finalSz * 1.48
		p.CFrame = baseCF * CFrame.new(0, 0, 0.35)
		TweenService:Create(p, TweenInfo.new(0.56, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), {
			Size = finalSz,
			CFrame = baseCF,
		}):Play()
		if i == 4 then
			createdTop = p
		end
	end

	if createdTop then
		local cLight = Instance.new("PointLight")
		cLight.Color = outerCol
		cLight.Range = 3.8
		cLight.Brightness = 1.8
		cLight.Parent = createdTop
	end
end

local function triggerPinkExplosionAt(worldPos: Vector3)
	local model = ensureRomeoJulietModel()
	if not model then return end
	local burstHost = model:FindFirstChild("RJBurstHost") :: Part?
	if burstHost then
		burstHost.CFrame = CFrame.new(worldPos)
		local em = burstHost:FindFirstChild("RJPinkExplosion") :: ParticleEmitter?
		if em then
			em:Emit(42)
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
	_introPlayed = false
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
			_partA, _rootA = spawnCard3D("RJSlotCardA", cardA, CARD_A_CF)
		end
		if cardB then
			_partB, _rootB = spawnCard3D("RJSlotCardB", cardB, CARD_B_CF)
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

		local bonded: { CardInstance } = {}
		for _, c in snap.deck do
			if c.sigils and table.find(c.sigils, "Romeu e Julieta") ~= nil then
				table.insert(bonded, c)
			end
		end
		if #bonded >= 2 then
			spawnCard3D("RJCompletedA", bonded[#bonded - 1], CARD_A_CF)
			spawnCard3D("RJCompletedB", bonded[#bonded], CARD_B_CF)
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

	if not snap.completed and not _introPlayed then
		_introPlayed = true
		task.spawn(function()
			task.wait(0.28)
			local lustCol = ThemeConfig.SinColors.Lust
			if snap.romeoJulietVisitedBefore then
				DialogueController.PlaySequence(
					"A Luxúria",
					lustCol,
					{ "Voltou para outro juramento proibido, meu bem? Escolha duas criaturas — você já conhece o preço desse prazer." },
					{ darkGradient = true, voicePitch = 1.06 }
				)
			else
				DialogueController.PlaySequence(
					"A Luxúria",
					lustCol,
					{
						"Ah, mais um coração apressado... Chegue perto. Eu sou a Luxúria, e adoro ver criaturas se entregarem sem medo do amanhã.",
						"Coloque duas cartas no meu altar: diminuirei o custo delas em 1 Sangue ou Osso — ou 4 de Ouro — e darei +1 de Ataque e +1 de Vida para ambas.",
						"Mas amor demais sempre cobra seu preço: se uma delas morrer em campo, a outra tomba no mesmo instante — no tabuleiro, na mão ou no monte.",
					},
					{ darkGradient = true, voicePitch = 1.06 }
				)
			end
		end)
	end

	setArrowVisible("RJArrowPinkLeft", not _pickingMode and cardA == nil)
	setArrowVisible("RJArrowPurpleRight", not _pickingMode and cardB == nil)

	if not cardA then
		hText.Text = if _pickingMode
			then "1/2 — ESCOLHA A PRIMEIRA CRIATURA (QUALQUER RAÇA, EXCETO ESQUILO/PECADO)"
			else "ROMEU E JULIETA — Clique no altar (ou [S]) para posicionar 2 cartas (-1 Sangue/Osso ou -4 Ouro, +1/+1)"
	elseif not cardB then
		hText.Text = if _pickingMode
			then `2/2 — ESCOLHA O PAR DE "{string.upper(cardA.name)}" PARA UNIR`
			else `1/2: {cardA.name} de pé no altar! Clique no altar (ou [S]) para escolher a segunda carta`
	else
		hText.Text = `{cardA.name} e {cardB.name} se erguem no altar de coração...`
	end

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

	local uniteBtn: TextButton? = nil
	local uniteScale: UIScale? = nil
	local uniteStroke: UIStroke? = nil

	local function executeUniteAnimation(pickedA: CardInstance, pickedB: CardInstance)
		if _busy then return end
		_busy = true
		_pickingMode = false
		deckSpread.Visible = false
		if uniteBtn then uniteBtn.Visible = false end
		setArrowVisible("RJArrowPinkLeft", false)
		setArrowVisible("RJArrowPurpleRight", false)
		CameraController.SetMode("RomeoJulietFocus")
		hText.Text = "Entrelaçando seus destinos..."

		task.spawn(function()
			local model = ensureRomeoJulietModel()
			local crestsFolder = if model then model:FindFirstChild("RJHeartCrests3D") else nil
			local risingL = if model and model:FindFirstChild("RJRisingHost_Left") then model:FindFirstChild("RJRisingHost_Left"):FindFirstChild("RJRisingSparks") :: ParticleEmitter? else nil
			local risingR = if model and model:FindFirstChild("RJRisingHost_Right") then model:FindFirstChild("RJRisingHost_Right"):FindFirstChild("RJRisingSparks") :: ParticleEmitter? else nil
			local bigSporesL = if model and model:FindFirstChild("RJBigSporeHost_Left") then model:FindFirstChild("RJBigSporeHost_Left"):FindFirstChild("RJPurpleBigSpores") :: ParticleEmitter? else nil
			local bigSporesR = if model and model:FindFirstChild("RJBigSporeHost_Right") then model:FindFirstChild("RJBigSporeHost_Right"):FindFirstChild("RJPurpleBigSpores") :: ParticleEmitter? else nil

			task.wait(0.22)

			-- 1. Spring 2.5D/3D Heart crests onto the upper-right FRONT corners of BOTH standing cards + pink sparks rising
			if risingL then risingL.Enabled = true end
			if risingR then risingR.Enabled = true end
			if crestsFolder then
				spawn25DHeartCrestOnCard(crestsFolder, CARD_A_CF, "HeartCrestA", PINK_LIGHT, PINK_DEEP)
				triggerPinkExplosionAt((CARD_A_CF * CFrame.new(0.32, 0.44, 0.12)).Position)
				AudioController.PlaySFX("Confirm", 1.15, 0.55)
				task.wait(0.18)
				spawn25DHeartCrestOnCard(crestsFolder, CARD_B_CF, "HeartCrestB", PURPLE_LIGHT, PURPLE_DEEP)
				triggerPinkExplosionAt((CARD_B_CF * CFrame.new(0.32, 0.44, 0.12)).Position)
				AudioController.PlaySFX("Confirm", 1.28, 0.55)
			end

			-- Brighten standing cards' neon pink glow progressively while gentle reduced shake & zoom run (~1.5s)
			local lightA = if _partA then _partA:FindFirstChild("CardPinkGlowLight") :: PointLight? else nil
			local lightB = if _partB then _partB:FindFirstChild("CardPinkGlowLight") :: PointLight? else nil
			local cam = Workspace.CurrentCamera
			local startFov = if cam then cam.FieldOfView else 52
			local t0 = os.clock()
			while os.clock() - t0 < 1.50 do
				local progress = (os.clock() - t0) / 1.50
				CameraController.Shake(0.02 + progress * 0.065, 0.10)
				if cam then
					cam.FieldOfView = startFov - (10 * progress)
				end
				if lightA then lightA.Brightness = 1.0 + progress * 3.6; lightA.Range = 5.5 + progress * 3.5 end
				if lightB then lightB.Brightness = 1.0 + progress * 3.6; lightB.Range = 5.5 + progress * 3.5 end
				task.wait(0.04)
			end

			if risingL then risingL.Enabled = false end
			if risingR then risingR.Enabled = false end

			-- 2. Climax explosion: large purple-gradient spores surge above BOTH standing cards!
			if bigSporesL then bigSporesL:Emit(44) end
			if bigSporesR then bigSporesR:Emit(44) end
			triggerPinkExplosionAt(Vector3.new(0, 4.95, 0.04))
			AudioController.PlaySFX("BossDefeat", 1.25, 0.55)

			if cam then
				TweenService:Create(cam, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					FieldOfView = 52,
				}):Play()
			end
			CameraController.SetMode("RomeoJulietFocus")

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
				if _busy or alreadyChosen then return end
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
