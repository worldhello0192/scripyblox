--!strict

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CardCatalog = require(ReplicatedStorage.Shared.Configs.CardCatalog)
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

local Shred3DView = {}

local NEON_ORANGE = Color3.fromRGB(255, 134, 24)
local NEON_RED = Color3.fromRGB(245, 28, 32)
local NEON_YELLOW = Color3.fromRGB(255, 232, 48)
local VOICE_ACCENT = Color3.fromRGB(232, 92, 34)
local DEFAULT_LIGHTING_TINT = Color3.fromRGB(240, 232, 222)
local ARROW_BASE_Y = 4.68

local _runToken = 0
local _pickingMode = false
local _busy = false
local _canClickAltar = false
local _elapsed = 0

local _offeredPart: Part? = nil
local _offeredRoot: Frame? = nil
local _keyConn: RBXScriptConnection? = nil
local _clickConn: RBXScriptConnection? = nil
local _animConn: RBXScriptConnection? = nil

local function isEligibleOffering(card: CardInstance): boolean
	if card.rarity == "SinCapital" or card.race == "Pecado Capital" or string.sub(card.definitionId or "", 1, 4) == "Sin_" then
		return false
	end
	if card.definitionId == "Squirrel" or card.definitionId == "Stone" then
		return false
	end
	if card.species == "Esquilo" or card.species == "Pedra" then
		return false
	end
	if card.race == "Sacrifício" or (card.race :: string) == "Objeto" then
		return false
	end
	return card.resourceType == "Blood" and card.cost >= 1
end

local function isMergedCard(card: CardInstance): boolean
	return card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil
end

local function ensureShredModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end

	local existing = room:FindFirstChild("ShredDiorama3D")
	if existing and existing:IsA("Model") then
		return existing
	end

	local model = Instance.new("Model")
	model.Name = "ShredDiorama3D"
	model.Parent = room

	local stoneMain = Color3.fromRGB(72, 74, 66)
	local stoneDark = Color3.fromRGB(48, 50, 44)
	local stoneCarve = Color3.fromRGB(22, 20, 18)
	local bloodStain = Color3.fromRGB(108, 18, 16)
	local brassDark = Color3.fromRGB(48, 42, 34)
	local waxColor = Color3.fromRGB(218, 208, 186)

	local function makePart(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?,
		shownTr: number?,
		parentObj: Instance?
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = true
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = mat
		p.Shape = shape or Enum.PartType.Block
		p.Transparency = 1
		p:SetAttribute("ShownTransparency", shownTr or 0)
		p.Parent = parentObj or model
		return p
	end

	-- 1. Sculpted Stepped Octagonal Stone Slab with Aged Brass Inlay & Iron Jaw-Fangs (TableTop surface Y = 3.50)
	local ironDark = Color3.fromRGB(34, 32, 38)
	local agedBrass = Color3.fromRGB(168, 126, 48)
	makePart("ShredSlabBase", Vector3.new(2.75, 0.22, 2.02), CFrame.new(0, 3.61, 0.08), stoneDark, Enum.Material.Slate)
	makePart("ShredSlabTop", Vector3.new(2.48, 0.16, 1.76), CFrame.new(0, 3.76, 0.08), stoneMain, Enum.Material.Slate)
	makePart(
		"ShredSlabChamfer",
		Vector3.new(1.88, 0.16, 1.88),
		CFrame.new(0, 3.75, 0.08) * CFrame.Angles(0, math.rad(45), 0),
		stoneMain,
		Enum.Material.Slate
	)
	-- Aged brass inlay frame framing the offering slot
	for _, bSpec in {
		{ name = "BrassTop", sz = Vector3.new(1.16, 0.025, 0.045), cf = CFrame.new(0, 3.845, -0.52) },
		{ name = "BrassBot", sz = Vector3.new(1.16, 0.025, 0.045), cf = CFrame.new(0, 3.845, 0.68) },
		{ name = "BrassL", sz = Vector3.new(0.045, 0.025, 1.24), cf = CFrame.new(-0.56, 3.845, 0.08) },
		{ name = "BrassR", sz = Vector3.new(0.045, 0.025, 1.24), cf = CFrame.new(0.56, 3.845, 0.08) },
	} do
		makePart(bSpec.name, bSpec.sz, bSpec.cf, agedBrass, Enum.Material.Metal)
	end
	-- Sculpted Wrought-Iron Mandibles / Fangs flanking the slab slot
	for _, sgn in { -1, 1 } do
		for fIdx = -1, 1 do
			local fz = 0.08 + fIdx * 0.34
			makePart(
				`ShredIronFangBase_{sgn}_{fIdx}`,
				Vector3.new(0.11, 0.16, 0.11),
				CFrame.new(sgn * 0.88, 3.88, fz) * CFrame.Angles(0, 0, sgn * math.rad(46)),
				ironDark,
				Enum.Material.Metal
			)
			makePart(
				`ShredIronFangTip_{sgn}_{fIdx}`,
				Vector3.new(0.06, 0.24, 0.07),
				CFrame.new(sgn * 0.74, 3.99, fz) * CFrame.Angles(0, 0, sgn * math.rad(58)),
				Color3.fromRGB(64, 62, 68),
				Enum.Material.Metal
			)
		end
	end
	makePart(
		"ShredSlabClickHit",
		Vector3.new(2.55, 0.55, 1.95),
		CFrame.new(0, 3.92, 0.08),
		stoneMain,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		1
	)

	-- Crimson ritual stains & engraved tablet frame on top of horizontal stone slab
	makePart("ShredSlabCarveBorder", Vector3.new(1.62, 0.012, 1.12), CFrame.new(0, 3.842, 0.08), stoneCarve, Enum.Material.Slate, Enum.PartType.Block, 0.28)
	makePart("ShredSlabCarveInner", Vector3.new(1.48, 0.014, 0.98), CFrame.new(0, 3.844, 0.08), stoneMain, Enum.Material.Slate)
	makePart(
		"ShredBloodSmudge1",
		Vector3.new(0.012, 0.72, 0.58),
		CFrame.new(-0.22, 3.852, 0.24) * CFrame.Angles(0, 0, math.rad(90)),
		bloodStain,
		Enum.Material.Slate,
		Enum.PartType.Cylinder,
		0.35
	)
	makePart(
		"ShredBloodSmudge2",
		Vector3.new(0.012, 0.52, 0.44),
		CFrame.new(0.32, 3.852, -0.10) * CFrame.Angles(0, 0, math.rad(90)),
		bloodStain,
		Enum.Material.Slate,
		Enum.PartType.Cylinder,
		0.40
	)

	-- 2. Upright Monolith Stone Slab behind the altar with engraved geometric sigil (matching reference image)
	makePart("ShredMonolithBody", Vector3.new(1.66, 1.56, 0.34), CFrame.new(0, 4.46, -0.84), stoneMain, Enum.Material.Slate)
	makePart(
		"ShredMonolithCrown",
		Vector3.new(1.18, 0.48, 0.34),
		CFrame.new(0, 5.18, -0.84) * CFrame.Angles(0, 0, math.rad(14)),
		stoneMain,
		Enum.Material.Slate
	)
	makePart(
		"ShredMonolithCrownR",
		Vector3.new(1.18, 0.48, 0.34),
		CFrame.new(0, 5.18, -0.84) * CFrame.Angles(0, 0, math.rad(-14)),
		stoneMain,
		Enum.Material.Slate
	)
	-- Carved geometric sigil on monolith front face (Z = -0.665)
	makePart("ShredMonolithRectFrame", Vector3.new(0.92, 1.24, 0.02), CFrame.new(0, 4.52, -0.665), stoneCarve, Enum.Material.Slate, Enum.PartType.Block, 0.15)
	makePart("ShredMonolithInnerStone", Vector3.new(0.84, 1.16, 0.024), CFrame.new(0, 4.52, -0.662), stoneMain, Enum.Material.Slate)
	-- Inverted triangle top + vertical bar + crossbar
	makePart("SigilTopBar", Vector3.new(0.36, 0.045, 0.03), CFrame.new(0, 4.94, -0.648), stoneCarve, Enum.Material.Slate)
	makePart("SigilTriL", Vector3.new(0.042, 0.34, 0.03), CFrame.new(-0.09, 4.79, -0.648) * CFrame.Angles(0, 0, math.rad(28)), stoneCarve, Enum.Material.Slate)
	makePart("SigilTriR", Vector3.new(0.042, 0.34, 0.03), CFrame.new(0.09, 4.79, -0.648) * CFrame.Angles(0, 0, math.rad(-28)), stoneCarve, Enum.Material.Slate)
	makePart("SigilStem", Vector3.new(0.048, 0.62, 0.03), CFrame.new(0, 4.46, -0.648), stoneCarve, Enum.Material.Slate)
	makePart("SigilCrossbar", Vector3.new(0.42, 0.045, 0.03), CFrame.new(0, 4.52, -0.648), stoneCarve, Enum.Material.Slate)
	makePart("SigilLegL", Vector3.new(0.035, 0.24, 0.03), CFrame.new(-0.11, 4.41, -0.648), stoneCarve, Enum.Material.Slate)
	makePart("SigilLegR", Vector3.new(0.035, 0.24, 0.03), CFrame.new(0.11, 4.41, -0.648), stoneCarve, Enum.Material.Slate)

	-- 3. Four Sculpted Iron-Banded Obelisk Pillars (replacing stacked blocky cubes)
	local pillars = {
		{ name = "LOuter", x = -2.24, z = -0.32, h = 1.12, w = 0.44 },
		{ name = "LInner", x = -1.48, z = -0.78, h = 1.72, w = 0.52 },
		{ name = "RInner", x = 1.48, z = -0.78, h = 1.78, w = 0.54 },
		{ name = "ROuter", x = 2.26, z = -0.28, h = 1.24, w = 0.46 },
	}
	for _, pl in pillars do
		-- Plinth base
		makePart(`ShredPillarBase_{pl.name}`, Vector3.new(pl.w * 1.18, 0.16, pl.w * 1.18), CFrame.new(pl.x, 3.58, pl.z), stoneDark, Enum.Material.Slate)
		-- Main octagonal-feel column shaft
		makePart(
			`ShredPillarShaft_{pl.name}`,
			Vector3.new(pl.h, pl.w * 0.88, pl.w * 0.88),
			CFrame.new(pl.x, 3.66 + pl.h * 0.5, pl.z) * CFrame.Angles(0, 0, math.rad(90)),
			stoneMain,
			Enum.Material.Slate,
			Enum.PartType.Cylinder
		)
		-- Twin wrought-iron collar bands
		for _, frac in { 0.28, 0.76 } do
			makePart(
				`ShredPillarBand_{pl.name}_{frac}`,
				Vector3.new(0.08, pl.w * 0.96, pl.w * 0.96),
				CFrame.new(pl.x, 3.66 + pl.h * frac, pl.z) * CFrame.Angles(0, 0, math.rad(90)),
				ironDark,
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
		end
		-- Beveled stone capital + upright centered pyramid cap + tiny aged-brass finial
		local capY = 3.66 + pl.h
		makePart(`ShredPillarCollarCap_{pl.name}`, Vector3.new(pl.w * 1.06, 0.10, pl.w * 1.06), CFrame.new(pl.x, capY + 0.05, pl.z), stoneDark, Enum.Material.Slate)
		makePart(`ShredPillarCapStep_{pl.name}`, Vector3.new(pl.w * 0.78, 0.10, pl.w * 0.78), CFrame.new(pl.x, capY + 0.15, pl.z) * CFrame.Angles(0, math.rad(45), 0), stoneMain, Enum.Material.Slate)
		makePart(`ShredPillarCapTop_{pl.name}`, Vector3.new(pl.w * 0.44, 0.08, pl.w * 0.44), CFrame.new(pl.x, capY + 0.24, pl.z), stoneDark, Enum.Material.Slate)
		makePart(`ShredPillarFinial_{pl.name}`, Vector3.new(0.11, 0.11, 0.11), CFrame.new(pl.x, capY + 0.31, pl.z), agedBrass, Enum.Material.Metal, Enum.PartType.Ball)
	end

	-- 4. Peering Orange-Red Entity Eyes just behind the top of the monolith
	for _, eyeSpec in { { name = "ShredEyeL", x = -0.22 }, { name = "ShredEyeR", x = 0.22 } } do
		local eyeOrb = makePart(
			eyeSpec.name,
			Vector3.new(0.11, 0.08, 0.08),
			CFrame.new(eyeSpec.x, 5.56, -1.12),
			Color3.fromRGB(248, 92, 24),
			Enum.Material.Neon,
			Enum.PartType.Ball,
			0.05
		)
		eyeOrb:SetAttribute("BaseY", 5.56)
		eyeOrb:SetAttribute("BaseX", eyeSpec.x)
		local pupil = makePart(
			eyeSpec.name .. "_Pupil",
			Vector3.new(0.045, 0.045, 0.045),
			CFrame.new(eyeSpec.x, 5.56, -1.08),
			Color3.fromRGB(255, 210, 120),
			Enum.Material.Neon,
			Enum.PartType.Ball,
			0
		)
		pupil:SetAttribute("BaseY", 5.56)
		pupil:SetAttribute("BaseX", eyeSpec.x)
	end

	-- 5. Back-right Iron Candelabrum with 2 Tall Candles (matching uploaded photo)
	local candX, candZ = 2.45, -1.15
	makePart("ShredCandBase", Vector3.new(0.36, 0.08, 0.36), CFrame.new(candX, 3.54, candZ), brassDark, Enum.Material.Metal, Enum.PartType.Cylinder)
	makePart("ShredCandStem", Vector3.new(0.06, 0.85, 0.06), CFrame.new(candX, 3.98, candZ), brassDark, Enum.Material.Metal)
	makePart("ShredCandArm", Vector3.new(0.46, 0.045, 0.05), CFrame.new(candX, 4.38, candZ), brassDark, Enum.Material.Metal)
	for idx, dx in { -0.18, 0.16 } do
		local cH = if idx == 1 then 0.56 else 0.72
		makePart(`ShredWax_{idx}`, Vector3.new(0.075, cH, 0.075), CFrame.new(candX + dx, 4.40 + cH * 0.5, candZ), waxColor, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		local flame = makePart(`ShredFlame_{idx}`, Vector3.new(0.055, 0.12, 0.055), CFrame.new(candX + dx, 4.42 + cH + 0.07, candZ), Color3.fromRGB(255, 198, 72), Enum.Material.Neon, Enum.PartType.Ball)
		if idx == 1 then
			local cLight = Instance.new("PointLight")
			cLight.Name = "ShredCandleLight"
			cLight.Color = Color3.fromRGB(255, 168, 86)
			cLight.Range = 13
			cLight.Brightness = 1.65
			cLight.Shadows = true
			cLight.Enabled = false
			cLight.Parent = flame
		end
	end

	-- 6. Front-right Card Stack resting on the wooden table (matching uploaded photo)
	for sIdx = 1, 5 do
		makePart(
			`ShredTableDeckCard_{sIdx}`,
			Vector3.new(0.84, 0.018, 1.16),
			CFrame.new(2.28 + (sIdx % 2) * 0.02, 3.51 + (sIdx - 1) * 0.02, 0.96) * CFrame.Angles(0, math.rad(14 + (sIdx - 3) * 4), 0),
			Color3.fromRGB(168, 128, 86),
			Enum.Material.SmoothPlastic
		)
	end

	-- 7. Card Silhouette Outline ("Semblante de Carta") on top of the Stone Slab alternating Neon Orange <-> Red
	local outlineModel = Instance.new("Model")
	outlineModel.Name = "ShredCardOutline3D"
	outlineModel.Parent = model

	local slotY = 3.856
	local slotZ = 0.08
	local cardW = 0.86
	local cardD = 1.14
	local thick = 0.045
	local borderSpecs = {
		{ name = "OutlineTop", size = Vector3.new(cardW, 0.016, thick), cf = CFrame.new(0, slotY, slotZ - cardD * 0.5) },
		{ name = "OutlineBot", size = Vector3.new(cardW, 0.016, thick), cf = CFrame.new(0, slotY, slotZ + cardD * 0.5) },
		{ name = "OutlineLeft", size = Vector3.new(thick, 0.016, cardD + thick), cf = CFrame.new(-cardW * 0.5, slotY, slotZ) },
		{ name = "OutlineRight", size = Vector3.new(thick, 0.016, cardD + thick), cf = CFrame.new(cardW * 0.5, slotY, slotZ) },
		{ name = "OutlineCenterMark", size = Vector3.new(0.24, 0.012, 0.32), cf = CFrame.new(0, slotY, slotZ), tr = 0.45 },
	}
	for idx, bs in borderSpecs do
		local p = makePart(bs.name, bs.size, bs.cf, NEON_RED, Enum.Material.Neon, Enum.PartType.Block, bs.tr or 0.05, outlineModel)
		if idx == 1 then
			local oLight = Instance.new("PointLight")
			oLight.Name = "OutlinePulseLight"
			oLight.Color = NEON_ORANGE
			oLight.Range = 5.5
			oLight.Brightness = 1.3
			oLight.Enabled = false
			oLight.Parent = p
		end
	end

	-- 8. Red Neon Pointing Arrow above the Card Outline
	local arrowModel = Instance.new("Model")
	arrowModel.Name = "ShredArrow3D"
	arrowModel.Parent = model

	local arrowParts: { { name: string, size: Vector3, offset: CFrame } } = {
		{ name = "ArrowShaft", size = Vector3.new(0.11, 0.38, 0.11), offset = CFrame.new(0, 0.21, 0) },
		{ name = "ArrowTip", size = Vector3.new(0.16, 0.16, 0.12), offset = CFrame.new(0, -0.05, 0) * CFrame.Angles(0, 0, math.rad(45)) },
		{ name = "ArrowWingL", size = Vector3.new(0.26, 0.095, 0.11), offset = CFrame.new(-0.10, 0.04, 0) * CFrame.Angles(0, 0, math.rad(-42)) },
		{ name = "ArrowWingR", size = Vector3.new(0.26, 0.095, 0.11), offset = CFrame.new(0.10, 0.04, 0) * CFrame.Angles(0, 0, math.rad(42)) },
	}
	local arrowAnchor = CFrame.new(0, ARROW_BASE_Y, slotZ)
	for idx, spec in arrowParts do
		local p = makePart(spec.name, spec.size, arrowAnchor * spec.offset, NEON_RED, Enum.Material.Neon, Enum.PartType.Block, 0, arrowModel)
		p:SetAttribute("ArrowOffset", spec.offset)
		if idx == 1 then
			local aLight = Instance.new("PointLight")
			aLight.Name = "ShredArrowGlow"
			aLight.Color = NEON_RED
			aLight.Range = 6
			aLight.Brightness = 1.6
			aLight.Enabled = false
			aLight.Parent = p
		end
	end

	-- 9. Glow pad + Surge light beneath offered card during sacrifice climax
	local surgePad = makePart("ShredSurgeGlowPad", Vector3.new(0.96, 0.02, 1.26), CFrame.new(0, 3.86, slotZ), Color3.fromRGB(255, 190, 72), Enum.Material.Neon, Enum.PartType.Block, 1)
	surgePad:SetAttribute("ShownTransparency", 1)
	local surgeLight = Instance.new("PointLight")
	surgeLight.Name = "ShredSurgeLight"
	surgeLight.Color = Color3.fromRGB(255, 195, 80)
	surgeLight.Range = 9
	surgeLight.Brightness = 0
	surgeLight.Enabled = false
	surgeLight.Parent = surgePad

	local fxFolder = Instance.new("Folder")
	fxFolder.Name = "ShredFX3D"
	fxFolder.Parent = model

	local cardsFolder = Instance.new("Folder")
	cardsFolder.Name = "ShredCards3D"
	cardsFolder.Parent = model

	return model
end

local function setArrowAndOutlineVisible(visible: boolean)
	local model = ensureShredModel()
	if not model then
		return
	end
	for _, groupName in { "ShredCardOutline3D", "ShredArrow3D" } do
		local grp = model:FindFirstChild(groupName)
		if grp then
			for _, desc in grp:GetDescendants() do
				if desc:IsA("BasePart") then
					local st = desc:GetAttribute("ShownTransparency")
					desc.Transparency = if visible then (if type(st) == "number" then st else 0) else 1
					desc.CanQuery = visible
				elseif desc:IsA("PointLight") then
					desc.Enabled = visible
				end
			end
		end
	end
end

function Shred3DView.SetDioramaVisible(visible: boolean)
	local model = ensureShredModel()
	if not model then
		return
	end
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local shownTrans = desc:GetAttribute("ShownTransparency")
			local targetTrans = if type(shownTrans) == "number" then shownTrans else 0
			desc.Transparency = if visible then targetTrans else 1
			if desc.Name == "ShredSlabClickHit"
				or string.sub(desc.Name, 1, 7) == "Outline"
				or string.sub(desc.Name, 1, 5) == "Arrow"
			then
				desc.CanQuery = visible
			end
		elseif desc:IsA("PointLight") then
			if desc.Name == "ShredSurgeLight" then
				desc.Enabled = false
			else
				desc.Enabled = visible
			end
		elseif desc:IsA("SurfaceGui") then
			desc.Enabled = visible
		end
	end

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		local tint = if visible then Color3.fromRGB(224, 198, 178) else DEFAULT_LIGHTING_TINT
		TweenService:Create(cc, TweenInfo.new(0.4), { TintColor = tint }):Play()
	end
end

local function clear3DCards()
	if _offeredPart and _offeredPart.Parent then
		_offeredPart:Destroy()
	end
	_offeredPart = nil
	_offeredRoot = nil
	local model = ensureShredModel()
	local folder = if model then model:FindFirstChild("ShredCards3D") else nil
	if folder then
		folder:ClearAllChildren()
	end
end

local function spawnOfferedCard3D(card: CardInstance): (Part?, Frame?)
	clear3DCards()
	local model = ensureShredModel()
	local folder = if model then model:FindFirstChild("ShredCards3D") else nil
	if not folder then
		return nil, nil
	end

	local part = Instance.new("Part")
	part.Name = "ShredOfferedCard3D"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CastShadow = true
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(214, 180, 134)
	part.Size = Vector3.new(1.16, 0.04, 0.86)
	part.CFrame = CFrame.new(0, 3.88, 0.08) * CFrame.Angles(0, math.rad(-90), 0)
	part.Parent = folder

	local sgui = Instance.new("SurfaceGui")
	sgui.Face = Enum.NormalId.Top
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sgui.CanvasSize = Vector2.new(236, 316)
	sgui.LightInfluence = 0.04
	sgui.Brightness = 1.25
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
		isMerged = isMergedCard(card),
	})

	CardView.Register3DCard(part, sgui, v.root)
	_offeredPart = part
	_offeredRoot = v.root
	return part, v.root
end

local function spawnPaperExplosion3D(originPos: Vector3)
	local model = ensureShredModel()
	local fxFolder = if model then model:FindFirstChild("ShredFX3D") else nil
	if not fxFolder then
		return
	end

	-- Bright paper-burn flash orb
	local flash = Instance.new("Part")
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.Shape = Enum.PartType.Ball
	flash.Material = Enum.Material.Neon
	flash.Color = Color3.fromRGB(255, 224, 152)
	flash.Size = Vector3.new(0.25, 0.25, 0.25)
	flash.CFrame = CFrame.new(originPos)
	flash.Transparency = 0.1
	flash.Parent = fxFolder
	TweenService:Create(flash, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(2.1, 2.1, 2.1),
		Transparency = 1,
	}):Play()
	task.delay(0.35, function()
		if flash.Parent then flash:Destroy() end
	end)

	local paperShades = {
		Color3.fromRGB(224, 198, 152),
		Color3.fromRGB(205, 174, 128),
		Color3.fromRGB(242, 224, 186),
		Color3.fromRGB(146, 118, 84),
	}

	-- 28 flying torn parchment paper fragments
	for i = 1, 28 do
		local ang = ((i - 1) / 28) * math.pi * 2 + (math.random() - 0.5) * 0.45
		local shard = Instance.new("Part")
		shard.Anchored = true
		shard.CanCollide = false
		shard.CanQuery = false
		shard.Material = Enum.Material.SmoothPlastic
		shard.Color = paperShades[((i - 1) % #paperShades) + 1]
		shard.Size = Vector3.new(math.random(12, 26) / 100, 0.014, math.random(14, 30) / 100)
		shard.CFrame = CFrame.new(originPos) * CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3)
		shard.Parent = fxFolder

		local dist = 0.8 + math.random() * 1.45
		local peakY = originPos.Y + 0.55 + math.random() * 0.95
		local endPos = Vector3.new(
			originPos.X + math.cos(ang) * dist,
			peakY,
			originPos.Z + math.sin(ang) * dist
		)
		local tw = TweenService:Create(shard, TweenInfo.new(0.45 + math.random() * 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(endPos) * CFrame.Angles(math.random(-6, 6), math.random(-6, 6), math.random(-6, 6)),
			Transparency = 0.2,
		})
		tw:Play()
		task.spawn(function()
			tw.Completed:Wait()
			if not shard.Parent then return end
			local tw2 = TweenService:Create(shard, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				CFrame = CFrame.new(endPos.X, 3.55, endPos.Z) * CFrame.Angles(0, math.random(-4, 4), 0),
				Transparency = 1,
			})
			tw2:Play()
			tw2.Completed:Wait()
			if shard.Parent then shard:Destroy() end
		end)
	end

	CameraController.Shake(0.26, 0.42)
	AudioController.PlaySFX("Cancel", 0.62, 0.58)
end

local function raycastAltarClick(screenPos: Vector2): boolean
	local model = ensureShredModel()
	local cam = Workspace.CurrentCamera
	if not model or not cam then
		return false
	end

	local targets: { Instance } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and (d.Name == "ShredSlabClickHit" or string.sub(d.Name, 1, 7) == "Outline" or string.sub(d.Name, 1, 5) == "Arrow") then
			table.insert(targets, d)
		end
	end
	if #targets == 0 then
		return false
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = targets
	params.IgnoreWater = true
	local ray = cam:ViewportPointToRay(screenPos.X, screenPos.Y)
	return Workspace:Raycast(ray.Origin, ray.Direction * 36, params) ~= nil
end

local function disconnectConns()
	if _keyConn then _keyConn:Disconnect(); _keyConn = nil end
	if _clickConn then _clickConn:Disconnect(); _clickConn = nil end
	if _animConn then _animConn:Disconnect(); _animConn = nil end
end

function Shred3DView.Cleanup()
	_runToken += 1
	disconnectConns()
	_pickingMode = false
	_busy = false
	_canClickAltar = false
	clear3DCards()
	DialogueController.HidePromptBanner()
	DialogueController.SetRestingTint(nil)
	Shred3DView.SetDioramaVisible(false)
end

function Shred3DView.ResetState()
	_pickingMode = false
	_busy = false
	_canClickAltar = false
	clear3DCards()
end

function Shred3DView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	disconnectConns()
	_runToken += 1
	local token = _runToken

	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	_pickingMode = false
	_busy = false
	_canClickAltar = false
	clear3DCards()
	Shred3DView.SetDioramaVisible(true)
	CameraController.SetMode("ShredFocus")
	DialogueController.SetRestingTint(Color3.fromRGB(224, 198, 178))

	-- Count eligible offerings (Blood cost >= 1; excludes Squirrels / non-living Stones)
	local eligibleCount = 0
	for _, c in snap.deck do
		if isEligibleOffering(c) then
			eligibleCount += 1
		end
	end

	-- Already completed fallback
	if snap.completed then
		setArrowAndOutlineVisible(false)
		UIStyleUtil.CreateActionButton(stageContainer, "VOLTAR AO MAPA", UDim2.new(0, 220, 0, 44), UDim2.new(0.5, 0, 0.88, 0), {
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				Shred3DView.Cleanup()
				onExitDone()
			end,
		})
		return
	end

	setArrowAndOutlineVisible(true)

	-- Animate 3D red arrow bobbing, orange <-> red neon card outline cycling, flickering candle & peering eyes
	_elapsed = 0
	_animConn = RunService.RenderStepped:Connect(function(dt: number)
		if token ~= _runToken then
			return
		end
		_elapsed += dt
		local model = ensureShredModel()
		if not model then
			return
		end

		local cycle = (math.sin(_elapsed * 4.4) + 1) * 0.5
		local slotCol = NEON_ORANGE:Lerp(NEON_RED, cycle)

		local outlineGrp = model:FindFirstChild("ShredCardOutline3D")
		if outlineGrp then
			for _, p in outlineGrp:GetChildren() do
				if p:IsA("BasePart") then
					p.Color = slotCol
					local l = p:FindFirstChildOfClass("PointLight")
					if l then
						l.Color = slotCol
						l.Brightness = 0.9 + cycle * 0.9
					end
				end
			end
		end

		local arrow = model:FindFirstChild("ShredArrow3D")
		if arrow then
			local bob = math.sin(_elapsed * 3.8) * 0.10
			for _, p in arrow:GetChildren() do
				if p:IsA("BasePart") then
					local off = p:GetAttribute("ArrowOffset")
					if typeof(off) == "CFrame" then
						p.CFrame = CFrame.new(0, ARROW_BASE_Y + bob, 0.08) * off
					end
				end
			end
		end

		for _, eyeName in { "ShredEyeL", "ShredEyeR" } do
			local eye = model:FindFirstChild(eyeName)
			local pup = model:FindFirstChild(eyeName .. "_Pupil")
			if eye and eye:IsA("BasePart") then
				local by = eye:GetAttribute("BaseY") :: number? or 5.56
				local bx = eye:GetAttribute("BaseX") :: number? or 0
				local dy = math.sin(_elapsed * 1.9 + bx) * 0.025
				eye.CFrame = CFrame.new(bx, by + dy, -1.12)
				if pup and pup:IsA("BasePart") then
					pup.CFrame = CFrame.new(bx + math.sin(_elapsed * 1.1) * 0.015, by + dy, -1.08)
				end
			end
		end

		local flame1 = model:FindFirstChild("ShredFlame_1")
		if flame1 and flame1:IsA("BasePart") then
			local l = flame1:FindFirstChildOfClass("PointLight")
			if l then
				l.Brightness = 1.45 + math.sin(_elapsed * 9.3) * 0.25
			end
		end
	end)

	local header = Instance.new("Frame")
	header.Name = "ShredHeader"
	header.Size = UDim2.new(0.76, 0, 0, 50)
	header.Position = UDim2.new(0.5, 0, 0.025, 0)
	header.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(header, NEON_RED)
	header.BackgroundTransparency = 0.2
	header.Visible = false
	header.Parent = stageContainer

	local hText = Instance.new("TextLabel")
	hText.Size = UDim2.new(0.94, 0, 0.85, 0)
	hText.Position = UDim2.fromScale(0.5, 0.5)
	hText.AnchorPoint = Vector2.new(0.5, 0.5)
	hText.BackgroundTransparency = 1
	hText.Font = ThemeConfig.Fonts.Title
	hText.TextColor3 = Color3.fromRGB(255, 198, 128)
	hText.TextScaled = true
	hText.Text = "MANDÍBULA TRITURADORA — Clique na marca do altar (ou [S]) para ofertar uma carta (1+ 🩸)"
	hText.Parent = header

	-- Deck picking overlay
	local deckSpread = Instance.new("Frame")
	deckSpread.Name = "ShredDeckSpread"
	deckSpread.Size = UDim2.new(0.88, 0, 0.56, 0)
	deckSpread.Position = UDim2.new(0.5, 0, 0.55, 0)
	deckSpread.AnchorPoint = Vector2.new(0.5, 0.5)
	deckSpread.BackgroundColor3 = ThemeConfig.Colors.DarkWood
	deckSpread.BackgroundTransparency = 0.20
	deckSpread.BorderSizePixel = 0
	deckSpread.Visible = false
	deckSpread.Parent = stageContainer
	Instance.new("UICorner", deckSpread).CornerRadius = UDim.new(0, 6)
	local spStroke = Instance.new("UIStroke")
	spStroke.Color = NEON_ORANGE
	spStroke.Thickness = 2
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

	local toggleBtn = UIStyleUtil.CreateActionButton(stageContainer, "[S] ABRIR BARALHO", UDim2.new(0, 210, 0, 42), UDim2.new(0.5, 0, 0.94, 0), {
		onClick = function()
			if _busy or not _canClickAltar then
				return
			end
			_pickingMode = not _pickingMode
			deckSpread.Visible = _pickingMode
			CameraController.SetMode(if _pickingMode then "ShredDeckPick" else "ShredFocus")
			hText.Text = if _pickingMode
				then "ESCOLHA UMA CRIATURA DE SANGUE (1+ 🩸) PARA A OFERENDA — Esquilos e Pedras não são aceitos"
				else "MANDÍBULA TRITURADORA — Clique na marca do altar (ou [S]) para ofertar uma carta (1+ 🩸)"
		end,
	})
	toggleBtn.Visible = false

	local function executeOfferingRitual(pickedCard: CardInstance)
		if _busy or token ~= _runToken then
			return
		end
		_busy = true
		_canClickAltar = false
		_pickingMode = false
		deckSpread.Visible = false
		header.Visible = false
		toggleBtn.Visible = false
		setArrowAndOutlineVisible(false)

		-- Spawn the offered card on the altar stone slab and perform slow zoom + glow + tremble + screen shake
		local cardPart, cardRoot = spawnOfferedCard3D(pickedCard)
		CameraController.SetMode("ShredZoom")

		local model = ensureShredModel()
		local surgePad = if model then model:FindFirstChild("ShredSurgeGlowPad") :: BasePart? else nil
		local surgeLight = if surgePad then surgePad:FindFirstChild("ShredSurgeLight") :: PointLight? else nil
		if surgePad then
			surgePad.Transparency = 0.92
			TweenService:Create(surgePad, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Transparency = 0.05,
				Color = Color3.fromRGB(255, 224, 118),
			}):Play()
		end
		if surgeLight then
			surgeLight.Enabled = true
			surgeLight.Brightness = 0.2
			TweenService:Create(surgeLight, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Brightness = 5.0,
			}):Play()
		end

		if cardRoot then
			local glowOv = Instance.new("Frame")
			glowOv.Size = UDim2.fromScale(1, 1)
			glowOv.BackgroundColor3 = Color3.fromRGB(255, 212, 110)
			glowOv.BackgroundTransparency = 1
			glowOv.BorderSizePixel = 0
			glowOv.ZIndex = 20
			glowOv.Parent = cardRoot
			TweenService:Create(glowOv, TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				BackgroundTransparency = 0.18,
			}):Play()
		end

		AudioController.PlaySFX("Hover", 0.50, 0.45)
		local baseCF = if cardPart then cardPart.CFrame else CFrame.new(0, 3.88, 0.08)
		local dur = 1.65
		local tStart = os.clock()
		local nextShakeAt = 0.25

		while os.clock() - tStart < dur do
			if token ~= _runToken then
				return
			end
			local elapsedT = os.clock() - tStart
			local alpha = elapsedT / dur
			local mag = 0.008 + alpha * 0.048
			if cardPart and cardPart.Parent then
				cardPart.CFrame = (baseCF + Vector3.new((math.random() - 0.5) * mag, alpha * 0.04, (math.random() - 0.5) * mag))
					* CFrame.Angles(0, 0, math.rad((math.random() - 0.5) * 4.5 * alpha))
			end
			if elapsedT >= nextShakeAt then
				CameraController.Shake(0.03 + alpha * 0.08, 0.20)
				nextShakeAt += 0.20
			end
			RunService.RenderStepped:Wait()
		end

		if token ~= _runToken then
			return
		end

		-- Paper explosion + card vanishes
		if surgePad then surgePad.Transparency = 1 end
		if surgeLight then surgeLight.Enabled = false; surgeLight.Brightness = 0 end
		clear3DCards()
		spawnPaperExplosion3D(Vector3.new(0, 3.92, 0.08))

		local nextSnap = sendAction({ action = "SacrificeShred", cardUid = pickedCard.uid })
		if token ~= _runToken then
			return
		end

		task.wait(0.62)
		if token ~= _runToken then
			return
		end

		-- Ease camera back to focus while the altar reward card descends from above with neon yellow light!
		CameraController.SetMode("ShredFocus")

		local rewardCard = if nextSnap and nextSnap.rewardCard then nextSnap.rewardCard else nil
		local fallbackDef = CardCatalog.CopySquirrelToken
		local rName = if rewardCard then rewardCard.name else fallbackDef.name
		local rSpecies = if rewardCard then rewardCard.species else fallbackDef.species
		local rRace = if rewardCard then rewardCard.race else fallbackDef.race
		local rIllId = if rewardCard then rewardCard.illustrationId else fallbackDef.illustrationId
		local rAtk = if rewardCard then rewardCard.attack else fallbackDef.attack
		local rHp = if rewardCard then rewardCard.maxHealth else fallbackDef.maxHealth
		local rCost = if rewardCard then rewardCard.cost else fallbackDef.cost
		local rRes = if rewardCard then rewardCard.resourceType else fallbackDef.resourceType
		local rSigils = if rewardCard then rewardCard.sigils else fallbackDef.sigils
		local rDefId = if rewardCard then rewardCard.definitionId else fallbackDef.id

		local squirrelWrap = Instance.new("TextButton")
		squirrelWrap.Name = "ShredSquirrelRewardBtn"
		squirrelWrap.Size = UDim2.fromOffset(204, 282)
		squirrelWrap.Position = UDim2.new(0.5, 0, -0.35, 0)
		squirrelWrap.AnchorPoint = Vector2.new(0.5, 0.5)
		squirrelWrap.BackgroundTransparency = 1
		squirrelWrap.Text = ""
		squirrelWrap.AutoButtonColor = false
		squirrelWrap.Active = false
		squirrelWrap.ZIndex = 12
		squirrelWrap.Parent = stageContainer

		-- Yellow neon glow halos around the rewarded card
		local glowOuter = Instance.new("Frame")
		glowOuter.Name = "YellowNeonOuter"
		glowOuter.Size = UDim2.new(1, 56, 1, 56)
		glowOuter.Position = UDim2.fromScale(0.5, 0.5)
		glowOuter.AnchorPoint = Vector2.new(0.5, 0.5)
		glowOuter.BackgroundColor3 = Color3.fromRGB(255, 224, 36)
		glowOuter.BackgroundTransparency = 0.72
		glowOuter.BorderSizePixel = 0
		glowOuter.ZIndex = 10
		glowOuter.Parent = squirrelWrap
		Instance.new("UICorner", glowOuter).CornerRadius = UDim.new(0, 26)

		local glowInner = Instance.new("Frame")
		glowInner.Name = "YellowNeonInner"
		glowInner.Size = UDim2.new(1, 24, 1, 24)
		glowInner.Position = UDim2.fromScale(0.5, 0.5)
		glowInner.AnchorPoint = Vector2.new(0.5, 0.5)
		glowInner.BackgroundColor3 = NEON_YELLOW
		glowInner.BackgroundTransparency = 0.45
		glowInner.BorderSizePixel = 0
		glowInner.ZIndex = 11
		glowInner.Parent = squirrelWrap
		Instance.new("UICorner", glowInner).CornerRadius = UDim.new(0, 14)

		local sqCard = CardView.Create(squirrelWrap, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
		sqCard.root.ZIndex = 13
		sqCard.setData({
			name = rName,
			species = rSpecies,
			race = rRace,
			illustrationId = rIllId,
			attack = rAtk,
			health = rHp,
			cost = rCost,
			resourceType = rRes,
			sigils = rSigils,
		})
		local sqStroke = sqCard.root:FindFirstChildOfClass("UIStroke")
		if sqStroke then
			sqStroke.Color = NEON_YELLOW
			sqStroke.Thickness = 3.2
		end

		local pickHint = Instance.new("TextLabel")
		pickHint.Size = UDim2.new(2.0, 0, 0, 22)
		pickHint.Position = UDim2.new(0.5, 0, 1, 20)
		pickHint.AnchorPoint = Vector2.new(0.5, 0)
		pickHint.BackgroundTransparency = 1
		pickHint.Font = ThemeConfig.Fonts.Mono
		pickHint.Text = `[Clique na carta {rName} para continuar]`
		pickHint.TextColor3 = NEON_YELLOW
		pickHint.TextStrokeTransparency = 0.25
		pickHint.TextScaled = true
		pickHint.ZIndex = 14
		pickHint.Visible = false
		pickHint.Parent = squirrelWrap

		local rewardDialogue = if rDefId == "BlackGoat"
			then "Uma cabra negra... seu sangue vale por três sacrifícios."
			elseif rDefId == "BlackCat"
			then "Um gato preto... mesmo sacrificado, ele se recusa a partir."
			else "É só um esquilo, você esperava algo mais especial?"

		DialogueController.ShowPromptBanner("Voz Misteriosa", VOICE_ACCENT, rewardDialogue, {
			darkGradient = true,
			voicePitch = 0.50,
		})

		AudioController.PlaySFX("CardSelect", 0.92, 0.42)
		local descent = TweenService:Create(
			squirrelWrap,
			TweenInfo.new(1.15, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			{ Position = UDim2.new(0.5, 0, 0.41, 0) }
		)
		descent:Play()
		descent.Completed:Wait()

		if token ~= _runToken then
			return
		end

		squirrelWrap.Active = true
		squirrelWrap.Selectable = true
		squirrelWrap.ZIndex = 20
		if rSigils and #rSigils > 0 then
			squirrelWrap:SetAttribute("CardSigils", table.concat(rSigils, "|"))
		end
		pickHint.Text = `[A / Clique para pegar {rName}` .. (if rSigils and #rSigils > 0 then " • R2: Ler selo]" else "]")
		pickHint.Visible = true

		-- Gentle pulse on the yellow neon light until player clicks or presses A on the reward card
		local pulseConn: RBXScriptConnection? = nil
		pulseConn = RunService.RenderStepped:Connect(function()
			if token ~= _runToken or not glowOuter.Parent then
				if pulseConn then pulseConn:Disconnect() end
				return
			end
			local p = (math.sin(os.clock() * 4.5) + 1) * 0.5
			glowOuter.BackgroundTransparency = 0.65 + p * 0.14
			glowInner.BackgroundTransparency = 0.36 + p * 0.18
		end)

		local claimOpenedAt = os.clock()
		local clicked = false
		local claimKeyConn: RBXScriptConnection? = nil
		local function claimReward()
			if clicked or token ~= _runToken then
				return
			end
			clicked = true
			if claimKeyConn then
				claimKeyConn:Disconnect()
				claimKeyConn = nil
			end
			if pulseConn then
				pulseConn:Disconnect()
				pulseConn = nil
			end
			AudioController.PlaySFX("Confirm", 1.05, 0.42)
			AudioController.PlaySFX("CardSelect", 0.85, 0.38)
			pickHint.Visible = false
			local takeTw = TweenService:Create(
				squirrelWrap,
				TweenInfo.new(0.42, Enum.EasingStyle.Sine, Enum.EasingDirection.In),
				{ Position = UDim2.new(0.5, 0, 1.28, 0) }
			)
			takeTw:Play()
			takeTw.Completed:Wait()
			DialogueController.HidePromptBanner()
			Shred3DView.Cleanup()
			onExitDone()
		end

		squirrelWrap.MouseEnter:Connect(function()
			if clicked then return end
			TweenService:Create(squirrelWrap, TweenInfo.new(0.14), { Size = UDim2.fromOffset(218, 300) }):Play()
			AudioController.PlaySFX("Hover", 1.15, 0.2)
		end)
		squirrelWrap.MouseLeave:Connect(function()
			if clicked then return end
			TweenService:Create(squirrelWrap, TweenInfo.new(0.14), { Size = UDim2.fromOffset(204, 282) }):Play()
		end)
		squirrelWrap.Activated:Connect(function()
			if (os.clock() - claimOpenedAt) < 0.25 or CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then
				return
			end
			claimReward()
		end)
		claimKeyConn = UserInputService.InputBegan:Connect(function(inp: InputObject)
			if token ~= _runToken then
				if claimKeyConn then claimKeyConn:Disconnect(); claimKeyConn = nil end
				return
			end
			if (os.clock() - claimOpenedAt) < 0.25 or SeloJournalController.IsOpen() or SeloJournalController.IsBlockingClick() then
				return
			end
			if inp.KeyCode == Enum.KeyCode.ButtonA or inp.KeyCode == Enum.KeyCode.Space or inp.KeyCode == Enum.KeyCode.Return then
				claimReward()
			end
		end)
		local GamepadController = require(script.Parent.GamepadController)
		GamepadController.SetManualContext("Event")
		GamepadController.EnsureGroup(stageContainer)
		GamepadController.FocusFirst(stageContainer, squirrelWrap)
	end

	-- Populate deck cards in DeckSpread
	for idx, card in snap.deck do
		local eligible = isEligibleOffering(card)
		local wrapper = Instance.new("TextButton")
		wrapper.Name = `ShredPickCard_{idx}`
		wrapper.Size = UDim2.new(0, 120, 0, 166)
		wrapper.BackgroundTransparency = 1
		wrapper.Text = ""
		wrapper.AutoButtonColor = false
		wrapper.Parent = gridScroll

		local v = CardView.Create(wrapper, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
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
			isMerged = isMergedCard(card),
		})

		if not eligible then
			local dim = Instance.new("Frame")
			dim.Size = UDim2.fromScale(1, 1)
			dim.BackgroundColor3 = Color3.new(0, 0, 0)
			dim.BackgroundTransparency = 0.62
			dim.BorderSizePixel = 0
			dim.ZIndex = 11
			dim.Parent = v.root
		end

		wrapper.MouseEnter:Connect(function()
			if eligible and not _busy then
				TweenService:Create(v.root, TweenInfo.new(0.14), { Position = UDim2.new(0.5, 0, 0.5, -14) }):Play()
				AudioController.PlaySFX("Hover", 1.05, 0.18)
			end
		end)
		wrapper.MouseLeave:Connect(function()
			TweenService:Create(v.root, TweenInfo.new(0.14), { Position = UDim2.fromScale(0.5, 0.5) }):Play()
		end)
		wrapper.Activated:Connect(function()
			if _busy or token ~= _runToken then
				return
			end
			if CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then
				return
			end
			if not eligible then
				AudioController.PlaySFX("Cancel", 0.85, 0.3)
				hText.Text = `"{card.name}" não pode ser ofertada! Precisa ser criatura de 1+ Sangue.`
				return
			end
			AudioController.PlaySFX("Confirm", 1.08, 0.4)
			task.spawn(executeOfferingRitual, card)
		end)
	end

	-- Opening sequence in coroutine
	task.spawn(function()
		task.wait(0.32)
		if token ~= _runToken then
			return
		end

		DialogueController.PlaySequence("Voz Misteriosa", VOICE_ACCENT, {
			"Dizem que se ganha força através de oferendas, não é?",
		}, {
			darkGradient = true,
			voicePitch = 0.50,
		})
		if token ~= _runToken then
			return
		end

		if eligibleCount == 0 then
			setArrowAndOutlineVisible(false)
			DialogueController.PlaySequence("Voz Misteriosa", VOICE_ACCENT, {
				"Que pena, eu esperava mais...",
			}, {
				darkGradient = true,
				voicePitch = 0.46,
			})
			if token ~= _runToken then
				return
			end
			sendAction({ action = "NoOfferingLeave" })
			Shred3DView.Cleanup()
			onExitDone()
			return
		end

		-- Eligible offerings exist: allow clicking the altar card outline / red arrow (or [S])
		_canClickAltar = true
		header.Visible = true
		toggleBtn.Visible = true
		local GamepadController = require(script.Parent.GamepadController)
		GamepadController.EnsureGroup(stageContainer)
		GamepadController.FocusFirst(stageContainer, toggleBtn)
	end)

	_keyConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if token ~= _runToken or _busy or not _canClickAltar then
			return
		end
		local kc = input.KeyCode
		if kc == Enum.KeyCode.DPadDown then kc = Enum.KeyCode.S elseif kc == Enum.KeyCode.DPadUp then kc = Enum.KeyCode.W end
		if kc == Enum.KeyCode.ButtonB and _pickingMode then
			kc = Enum.KeyCode.W
		end
		if gameProcessed and kc ~= Enum.KeyCode.W and kc ~= Enum.KeyCode.S then
			return
		end
		if kc == Enum.KeyCode.S then
			_pickingMode = true
			deckSpread.Visible = true
			CameraController.SetMode("ShredDeckPick")
			toggleBtn.Text = "[W] VER ALTAR"
			hText.Text = "ESCOLHA UMA CRIATURA DE SANGUE (1+ 🩸) PARA A OFERENDA — Esquilos e Pedras não são aceitos"
			require(script.Parent.GamepadController).FocusFirst(deckSpread)
		elseif kc == Enum.KeyCode.W then
			_pickingMode = false
			deckSpread.Visible = false
			CameraController.SetMode("ShredFocus")
			toggleBtn.Text = "[S] ABRIR BARALHO"
			hText.Text = "MANDÍBULA TRITURADORA — Clique na marca do altar (ou [S]) para ofertar uma carta (1+ 🩸)"
			require(script.Parent.GamepadController).FocusFirst(stageContainer, toggleBtn)
		end
	end)

	_clickConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if token ~= _runToken or _pickingMode or _busy or not _canClickAltar then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonA then
			AudioController.PlaySFX("Confirm", 1.0, 0.35)
			_pickingMode = true
			deckSpread.Visible = true
			CameraController.SetMode("ShredDeckPick")
			toggleBtn.Text = "[W] VER ALTAR"
			hText.Text = "ESCOLHA UMA CRIATURA DE SANGUE (1+ 🩸) PARA A OFERENDA — Esquilos e Pedras não são aceitos"
			require(script.Parent.GamepadController).FocusFirst(deckSpread)
			return
		end
		if gameProcessed or SeloJournalController.IsBlockingClick() or CardView.HasHoveredSelo() then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local pos = UserInputService:GetMouseLocation()
		local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if pg then
			local inset = GuiService:GetGuiInset()
			for _, obj in pg:GetGuiObjectsAtPosition(pos.X - inset.X, pos.Y - inset.Y) do
				if obj:IsDescendantOf(stageContainer) and obj:IsA("GuiButton") and obj.Visible then
					return
				end
			end
		end
		if raycastAltarClick(pos) then
			AudioController.PlaySFX("Confirm", 1.0, 0.35)
			_pickingMode = true
			deckSpread.Visible = true
			CameraController.SetMode("ShredDeckPick")
			toggleBtn.Text = "[W] VER ALTAR"
			hText.Text = "ESCOLHA UMA CRIATURA DE SANGUE (1+ 🩸) PARA A OFERENDA — Esquilos e Pedras não são aceitos"
		end
	end)
end

return Shred3DView
