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

local Banquet3DView = {}

local GLUTTONY_COLOR = ThemeConfig.SinColors.Gluttony
local ARROW_BASE_Y = 4.92

local _pickingMode = false
local _foodUid: string? = nil
local _eaterUid: string? = nil
local _dialoguePlayed = false
local _busy = false

local _foodPart: Part? = nil
local _foodRoot: Frame? = nil
local _eaterPart: Part? = nil
local _eaterRoot: Frame? = nil

local _keyConn: RBXScriptConnection? = nil
local _clickConn: RBXScriptConnection? = nil
local _animConn: RBXScriptConnection? = nil
local _elapsed = 0

local function isLivingCreatureForBanquet(card: CardInstance): boolean
	if card.rarity == "SinCapital" or card.race == "Pecado Capital" or string.sub(card.definitionId or "", 1, 4) == "Sin_" then
		return false
	end
	if card.definitionId == "Squirrel" or card.definitionId == "CopySquirrel" or card.definitionId == "Stone" or card.definitionId == "GreedStone" then
		return false
	end
	if card.species == "Esquilo" or card.species == "Pedra" then
		return false
	end
	if card.race == "Sacrifício" or (card.race :: string) == "Objeto" or (card.race :: string) == "Fome" then
		return false
	end
	return true
end

local function ensureBanquetModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end

	local existing = room:FindFirstChild("BanquetDiorama3D")
	if existing and existing:IsA("Model") then
		return existing
	end

	local model = Instance.new("Model")
	model.Name = "BanquetDiorama3D"
	model.Parent = room

	local sandMain = Color3.fromRGB(136, 100, 52)
	local sandDark = Color3.fromRGB(110, 80, 42)
	local boneColor = Color3.fromRGB(204, 188, 154)
	local woodColor = Color3.fromRGB(46, 28, 18)
	local clothColor = Color3.fromRGB(92, 36, 24)
	local plateWhite = Color3.fromRGB(224, 212, 186)
	local plateInner = Color3.fromRGB(200, 186, 156)
	local plateRing = Color3.fromRGB(122, 82, 46)
	local metalColor = Color3.fromRGB(130, 124, 118)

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

	-- 1. Thick desert sand mound blanket covering the main wooden table (TableTop top is Y = 3.50)
	makePart("BanquetSandBlanket", Vector3.new(8.85, 0.14, 5.35), CFrame.new(0, 3.56, 0), sandMain, Enum.Material.Sand)

	-- Smooth horizontal rolling sand ridges (Cylinder axis along X -> circular arc rises smoothly above the blanket)
	local dunes = {
		{ pos = Vector3.new(-2.85, 3.10, -0.35), size = Vector3.new(3.95, 1.48, 1.48), rot = Vector3.new(0, 82, 0), col = sandDark },
		{ pos = Vector3.new(2.85, 3.08, -0.25), size = Vector3.new(4.10, 1.56, 1.56), rot = Vector3.new(0, -78, 0), col = sandDark },
		{ pos = Vector3.new(0.05, 3.05, -1.78), size = Vector3.new(6.80, 1.60, 1.60), rot = Vector3.new(0, 3, 0), col = sandMain },
		{ pos = Vector3.new(-2.05, 3.16, 1.55), size = Vector3.new(3.40, 1.24, 1.24), rot = Vector3.new(0, -18, 0), col = sandMain },
		{ pos = Vector3.new(2.10, 3.14, 1.52), size = Vector3.new(3.30, 1.28, 1.28), rot = Vector3.new(0, 16, 0), col = sandDark },
		{ pos = Vector3.new(0, 3.22, 2.05), size = Vector3.new(4.60, 1.08, 1.08), rot = Vector3.new(0, 0, 0), col = sandMain },
	}
	for i, d in dunes do
		local cf = CFrame.new(d.pos) * CFrame.Angles(math.rad(d.rot.X), math.rad(d.rot.Y), math.rad(d.rot.Z))
		makePart(`BanquetSandDune_{i}`, d.size, cf, d.col, Enum.Material.Sand, Enum.PartType.Cylinder)
	end

	-- Partially buried desert bones around the sand dunes + blowing sand wind
	local function addSandBone(idx: number, pos: Vector3, yawDeg: number)
		local cf = CFrame.new(pos) * CFrame.Angles(math.rad(4), math.rad(yawDeg), math.rad(5))
		makePart(`BanquetBoneShaft_{idx}`, Vector3.new(0.54, 0.06, 0.06), cf, boneColor, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		for _, sx in { -0.25, 0.25 } do
			makePart(`BanquetBoneEnd_{idx}`, Vector3.new(0.085, 0.085, 0.085), cf * CFrame.new(sx, 0, 0), boneColor, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
		end
	end
	addSandBone(1, Vector3.new(-2.15, 3.66, 0.75), 32)
	addSandBone(2, Vector3.new(2.35, 3.68, -0.55), -44)
	addSandBone(3, Vector3.new(-1.55, 3.67, -1.55), 18)

	local windHost = makePart("BanquetSandWind", Vector3.new(0.2, 0.4, 3.2), CFrame.new(-3.2, 3.88, 0.1), sandMain, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "BanquetSandParticles"
	pe.Enabled = false
	pe.LightEmission = 0.35
	pe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(238, 198, 126)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(184, 138, 76)),
	})
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.04),
		NumberSequenceKeypoint.new(0.5, 0.08),
		NumberSequenceKeypoint.new(1, 0.025),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.22),
		NumberSequenceKeypoint.new(0.85, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Lifetime = NumberRange.new(1.6, 2.5)
	pe.Rate = 34
	pe.Speed = NumberRange.new(2.2, 3.4)
	pe.EmissionDirection = Enum.NormalId.Right
	pe.SpreadAngle = Vector2.new(8, 12)
	pe.Acceleration = Vector3.new(1.4, -0.15, 0.1)
	pe.Parent = windHost

	-- 2. Center Feast Table rising out of the sand
	for _, lx in { -1.12, 1.12 } do
		for _, lz in { -0.72, 0.72 } do
			makePart(`BanquetLeg_{lx}_{lz}`, Vector3.new(0.14, 0.38, 0.14), CFrame.new(lx, 3.74, 0.06 + lz), woodColor, Enum.Material.Wood)
		end
	end
	makePart("BanquetTableSlab", Vector3.new(2.68, 0.10, 1.78), CFrame.new(0, 3.94, 0.06), woodColor, Enum.Material.Wood)
	makePart("BanquetTableCloth", Vector3.new(1.52, 0.015, 1.80), CFrame.new(0, 3.996, 0.06), clothColor, Enum.Material.Fabric)

	-- 3. Empty Porcelain Plate + Cutlery
	local platePos = Vector3.new(0, 4.025, 0.04)
	makePart("BanquetPlateRim", Vector3.new(0.04, 1.38, 1.38), CFrame.new(platePos) * CFrame.Angles(0, 0, math.rad(90)), plateWhite, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	makePart("BanquetPlateRing", Vector3.new(0.044, 1.24, 1.24), CFrame.new(platePos) * CFrame.Angles(0, 0, math.rad(90)), plateRing, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	makePart("BanquetPlateCenter", Vector3.new(0.048, 1.08, 1.08), CFrame.new(platePos) * CFrame.Angles(0, 0, math.rad(90)), plateInner, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	makePart("BanquetPlateClickHit", Vector3.new(1.56, 0.24, 1.56), CFrame.new(platePos + Vector3.new(0, 0.08, 0)), plateWhite, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)

	-- Fork (left) and Knife (right)
	makePart("BanquetForkHandle", Vector3.new(0.055, 0.024, 0.56), CFrame.new(-0.88, 4.016, 0.16), metalColor, Enum.Material.Metal)
	makePart("BanquetForkNeck", Vector3.new(0.14, 0.024, 0.06), CFrame.new(-0.88, 4.016, -0.13), metalColor, Enum.Material.Metal)
	for _, tx in { -0.05, 0, 0.05 } do
		makePart("BanquetForkTine", Vector3.new(0.022, 0.022, 0.18), CFrame.new(-0.88 + tx, 4.016, -0.24), metalColor, Enum.Material.Metal)
	end
	makePart("BanquetKnifeHandle", Vector3.new(0.06, 0.026, 0.34), CFrame.new(0.88, 4.016, 0.26), woodColor, Enum.Material.Wood)
	makePart("BanquetKnifeBlade", Vector3.new(0.08, 0.018, 0.44), CFrame.new(0.88, 4.016, -0.12), metalColor, Enum.Material.Metal)

	-- Warm feast illumination above the plate
	local feastLightHost = makePart("BanquetLightHost", Vector3.new(0.1, 0.1, 0.1), CFrame.new(0, 5.65, 0.45), GLUTTONY_COLOR, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	local feastLight = Instance.new("PointLight")
	feastLight.Name = "BanquetWarmLight"
	feastLight.Color = Color3.fromRGB(244, 172, 86)
	feastLight.Range = 12
	feastLight.Brightness = 1.45
	feastLight.Shadows = true
	feastLight.Enabled = false
	feastLight.Parent = feastLightHost

	-- 4. Glowing 3D Arrow pointing down to click the plate
	local arrowFolder = Instance.new("Model")
	arrowFolder.Name = "BanquetArrow3D"
	arrowFolder.Parent = model

	local arrowParts: { { name: string, size: Vector3, offset: CFrame } } = {
		{ name = "ArrowShaft", size = Vector3.new(0.11, 0.42, 0.11), offset = CFrame.new(0, 0.22, 0) },
		{ name = "ArrowTip", size = Vector3.new(0.16, 0.16, 0.12), offset = CFrame.new(0, -0.05, 0) * CFrame.Angles(0, 0, math.rad(45)) },
		{ name = "ArrowWingL", size = Vector3.new(0.28, 0.10, 0.11), offset = CFrame.new(-0.11, 0.04, 0) * CFrame.Angles(0, 0, math.rad(-42)) },
		{ name = "ArrowWingR", size = Vector3.new(0.28, 0.10, 0.11), offset = CFrame.new(0.11, 0.04, 0) * CFrame.Angles(0, 0, math.rad(42)) },
	}
	local arrowAnchorCF = CFrame.new(0, ARROW_BASE_Y, 0.04)
	for idx, spec in arrowParts do
		local p = makePart(spec.name, spec.size, arrowAnchorCF * spec.offset, GLUTTONY_COLOR, Enum.Material.Neon, Enum.PartType.Block, 0, arrowFolder)
		p:SetAttribute("ArrowOffset", spec.offset)
		if idx == 1 then
			local aLight = Instance.new("PointLight")
			aLight.Name = "ArrowGlowLight"
			aLight.Color = GLUTTONY_COLOR
			aLight.Range = 7
			aLight.Brightness = 1.8
			aLight.Enabled = false
			aLight.Parent = p

			local bbg = Instance.new("BillboardGui")
			bbg.Name = "ArrowPromptGui"
			bbg.Size = UDim2.fromOffset(154, 28)
			bbg.StudsOffset = Vector3.new(0, 0.48, 0)
			bbg.AlwaysOnTop = true
			bbg.Enabled = false
			bbg.Parent = p

			local lbl = Instance.new("TextLabel")
			lbl.Name = "ArrowPromptLabel"
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.BackgroundColor3 = ThemeConfig.Colors.AbyssBlack
			lbl.BackgroundTransparency = 0.25
			lbl.Font = ThemeConfig.Fonts.Title
			lbl.Text = "CLIQUE NO PRATO"
			lbl.TextColor3 = Color3.fromRGB(255, 214, 118)
			lbl.TextStrokeTransparency = 0.2
			lbl.TextScaled = true
			lbl.Parent = bbg
			Instance.new("UICorner", lbl).CornerRadius = UDim.new(0, 5)
			local st = Instance.new("UIStroke")
			st.Color = GLUTTONY_COLOR
			st.Thickness = 1.5
			st.Parent = lbl
		end
	end

	-- 5. Container for 3D cards placed on / next to the plate
	local cardsFolder = Instance.new("Folder")
	cardsFolder.Name = "BanquetCards3D"
	cardsFolder.Parent = model

	return model
end

function Banquet3DView.SetDioramaVisible(visible: boolean)
	local model = ensureBanquetModel()
	if not model then
		return
	end
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local shownTrans = desc:GetAttribute("ShownTransparency")
			local targetTrans = if type(shownTrans) == "number" then shownTrans else 0
			desc.Transparency = if visible then targetTrans else 1
			if desc.Name == "BanquetPlateClickHit"
				or desc.Name == "BanquetPlateCenter"
				or desc.Name == "BanquetPlateRim"
				or string.sub(desc.Name, 1, 5) == "Arrow"
			then
				desc.CanQuery = visible
			end
		elseif desc:IsA("BillboardGui") or desc:IsA("SurfaceGui") then
			desc.Enabled = visible
		elseif desc:IsA("PointLight") then
			desc.Enabled = visible
		elseif desc:IsA("ParticleEmitter") then
			desc.Enabled = visible
		end
	end
end

local function setArrowVisible(visible: boolean, promptText: string?)
	local model = ensureBanquetModel()
	local arrow = if model then model:FindFirstChild("BanquetArrow3D") else nil
	if not arrow then
		return
	end
	for _, desc in arrow:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Transparency = if visible then 0 else 1
			desc.CanQuery = visible
		elseif desc:IsA("PointLight") then
			desc.Enabled = visible
		elseif desc:IsA("BillboardGui") then
			desc.Enabled = visible
			local lbl = desc:FindFirstChild("ArrowPromptLabel") :: TextLabel?
			if lbl and promptText then
				lbl.Text = promptText
			end
		end
	end
end

local function clear3DCards()
	if _foodPart and _foodPart.Parent then _foodPart:Destroy() end
	if _eaterPart and _eaterPart.Parent then _eaterPart:Destroy() end
	_foodPart = nil
	_foodRoot = nil
	_eaterPart = nil
	_eaterRoot = nil
	local model = ensureBanquetModel()
	local folder = if model then model:FindFirstChild("BanquetCards3D") else nil
	if folder then
		folder:ClearAllChildren()
	end
end

local function spawnCard3D(name: string, card: CardInstance, cframe: CFrame, onPlateTint: boolean): (Part?, Frame?)
	local model = ensureBanquetModel()
	local folder = if model then model:FindFirstChild("BanquetCards3D") else nil
	if not folder then
		return nil, nil
	end

	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CastShadow = true
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(204, 168, 122)
	part.Size = Vector3.new(1.12, 0.036, 0.84)
	part.CFrame = cframe * CFrame.Angles(0, math.rad(-90), 0)
	part.Parent = folder

	local sgui = Instance.new("SurfaceGui")
	sgui.Face = Enum.NormalId.Top
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sgui.CanvasSize = Vector2.new(236, 316)
	sgui.LightInfluence = 0.05
	sgui.Brightness = 1.2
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
		isMerged = card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil,
	})

	if onPlateTint then
		local plateBadge = Instance.new("TextLabel")
		plateBadge.Size = UDim2.new(0.82, 0, 0, 22)
		plateBadge.Position = UDim2.new(0.5, 0, 0.04, 0)
		plateBadge.AnchorPoint = Vector2.new(0.5, 0)
		plateBadge.BackgroundColor3 = ThemeConfig.Colors.BloodCrimson
		plateBadge.BackgroundTransparency = 0.15
		plateBadge.Font = ThemeConfig.Fonts.Title
		plateBadge.Text = "NO PRATO"
		plateBadge.TextColor3 = ThemeConfig.Colors.BoneWhite
		plateBadge.TextScaled = true
		plateBadge.ZIndex = 11
		plateBadge.Parent = v.root
		Instance.new("UICorner", plateBadge).CornerRadius = UDim.new(0, 4)
	end

	CardView.Register3DCard(part, sgui, v.root)
	return part, v.root
end

local function render3DCards(foodCard: CardInstance?, eaterCard: CardInstance?)
	clear3DCards()
	if foodCard then
		local p, r = spawnCard3D(
			"BanquetFoodCard3D",
			foodCard,
			CFrame.new(0, 4.076, 0.04) * CFrame.Angles(0, math.rad(-4), 0),
			true
		)
		_foodPart = p
		_foodRoot = r
	end
	if eaterCard then
		local p, r = spawnCard3D(
			"BanquetEaterCard3D",
			eaterCard,
			CFrame.new(0, 4.08, 0.96),
			false
		)
		_eaterPart = p
		_eaterRoot = r
	end
end

local function raycastPlateOrArrow(screenPos: Vector2): boolean
	local model = ensureBanquetModel()
	local cam = Workspace.CurrentCamera
	if not model or not cam then
		return false
	end

	local targets: { Instance } = {}
	for _, name in { "BanquetPlateClickHit", "BanquetPlateCenter", "BanquetPlateRim" } do
		local obj = model:FindFirstChild(name)
		if obj and obj:IsA("BasePart") then
			table.insert(targets, obj)
		end
	end
	local arrow = model:FindFirstChild("BanquetArrow3D")
	if arrow then
		for _, ch in arrow:GetChildren() do
			if ch:IsA("BasePart") then
				table.insert(targets, ch)
			end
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

function Banquet3DView.Cleanup()
	disconnectConns()
	_pickingMode = false
	_foodUid = nil
	_eaterUid = nil
	_dialoguePlayed = false
	_busy = false
	clear3DCards()
	Banquet3DView.SetDioramaVisible(false)
end

function Banquet3DView.ResetSelections()
	_foodUid = nil
	_eaterUid = nil
	_pickingMode = false
	_dialoguePlayed = false
	_busy = false
	clear3DCards()
end

function Banquet3DView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	disconnectConns()
	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	Banquet3DView.SetDioramaVisible(true)

	local foodCard: CardInstance? = nil
	local eaterCard: CardInstance? = nil
	for _, c in snap.deck do
		if c.uid == _foodUid then foodCard = c end
		if c.uid == _eaterUid then eaterCard = c end
	end
	if not foodCard then _foodUid = nil end
	if not eaterCard then _eaterUid = nil end

	render3DCards(foodCard, eaterCard)

	local header = Instance.new("Frame")
	header.Name = "BanquetHeader"
	header.Size = UDim2.new(0.76, 0, 0, 52)
	header.Position = UDim2.new(0.5, 0, 0.025, 0)
	header.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(header, GLUTTONY_COLOR)
	header.BackgroundTransparency = 0.16
	header.Parent = stageContainer

	local hText = Instance.new("TextLabel")
	hText.Size = UDim2.new(0.95, 0, 0.85, 0)
	hText.Position = UDim2.fromScale(0.5, 0.5)
	hText.AnchorPoint = Vector2.new(0.5, 0.5)
	hText.BackgroundTransparency = 1
	hText.Font = ThemeConfig.Fonts.Title
	hText.TextScaled = true
	hText.Parent = header

	if snap.completed then
		setArrowVisible(false)
		CameraController.SetMode("BanquetFocus")
		hText.Text = snap.resultMessage or "O banquete foi servido."
		hText.TextColor3 = GLUTTONY_COLOR
		UIStyleUtil.CreateActionButton(stageContainer, "VOLTAR AO MAPA", UDim2.new(0, 220, 0, 44), UDim2.new(0.5, 0, 0.88, 0), {
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				Banquet3DView.Cleanup()
				onExitDone()
			end,
		})
		return
	end

	local livingCount = 0
	for _, c in snap.deck do
		if isLivingCreatureForBanquet(c) then
			livingCount += 1
		end
	end
	local hasEnoughCards = livingCount >= 2
	if not hasEnoughCards then
		setArrowVisible(false)
		hText.Text = "MESA DO BANQUETE — Você precisa de ao menos 2 cartas para realizar o banquete."
		hText.TextColor3 = Color3.fromRGB(235, 165, 120)
	elseif not foodCard then
		setArrowVisible(not _pickingMode, "CLIQUE NO PRATO")
		hText.Text = if _pickingMode
			then "1/2 — ESCOLHA A CARTA QUE SERÁ DEVORADA (O ALIMENTO)"
			else "MESA DO BANQUETE — Clique no prato vazio para escolher a carta que será devorada"
		hText.TextColor3 = GLUTTONY_COLOR
	elseif not eaterCard then
		setArrowVisible(not _pickingMode, "ESCOLHA A DEVORADORA")
		hText.Text = if _pickingMode
			then `2/2 — ESCOLHA QUAL CARTA VAI DEVORAR {string.upper(foodCard.name)}`
			else `{foodCard.name} está no prato! Clique no prato para escolher a carta que a devorará`
		hText.TextColor3 = Color3.fromRGB(255, 206, 108)
	end

	-- Deck Spread overlay when choosing the food or eater card
	local deckSpread = Instance.new("Frame")
	deckSpread.Name = "BanquetDeckSpread"
	deckSpread.Size = UDim2.new(0.88, 0, 0.56, 0)
	deckSpread.Position = UDim2.new(0.5, 0, 0.55, 0)
	deckSpread.AnchorPoint = Vector2.new(0.5, 0.5)
	deckSpread.BackgroundColor3 = ThemeConfig.Colors.DarkWood
	deckSpread.BackgroundTransparency = 0.22
	deckSpread.BorderSizePixel = 0
	deckSpread.Visible = _pickingMode
	deckSpread.Parent = stageContainer
	Instance.new("UICorner", deckSpread).CornerRadius = UDim.new(0, 6)
	local spStroke = Instance.new("UIStroke")
	spStroke.Color = GLUTTONY_COLOR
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

	local function executeDevour(pickedEater: CardInstance)
		if _busy or not foodCard then
			return
		end
		_busy = true
		_eaterUid = pickedEater.uid
		_pickingMode = false
		deckSpread.Visible = false
		setArrowVisible(false)
		CameraController.SetMode("BanquetFocus")
		render3DCards(foodCard, pickedEater)

		hText.Text = `{pickedEater.name} avança sobre {foodCard.name}...`
		task.wait(0.32)

		if _eaterPart then
			local orig = _eaterPart.CFrame
			local lunge = TweenService:Create(_eaterPart, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				CFrame = CFrame.new(0, 4.14, 0.16) * CFrame.Angles(0, math.rad(-90), 0),
			})
			lunge:Play()
			lunge.Completed:Wait()
			CameraController.Shake(0.16, 0.30)
			AudioController.PlaySFX("Cancel", 0.78, 0.5)
			if _foodRoot and _foodPart then
				TweenService:Create(_foodPart, TweenInfo.new(0.32), {
					Color = Color3.fromRGB(14, 8, 8),
					Transparency = 1,
				}):Play()
				CardView.AnimateBurnDeath(_foodRoot)
			end
			TweenService:Create(_eaterPart, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				CFrame = orig,
			}):Play()
		end
		task.wait(0.32)

		local nextSnap = sendAction({ action = "Devour", eaterUid = pickedEater.uid, foodUid = foodCard.uid })
		if nextSnap then
			AudioController.PlaySFX("CardSelect", 1.18, 0.45)
			-- Show updated eater card glowing with gained stats
			local updatedEater: CardInstance? = nil
			for _, c in nextSnap.deck do
				if c.uid == pickedEater.uid then
					updatedEater = c
					break
				end
			end
			_foodUid = nil
			render3DCards(nil, updatedEater)
			if _eaterRoot then
				CardView.AnimateGoldUpgrade(_eaterRoot)
			end
			_busy = false
			-- Keep the upgraded eater visible on table when rendering completed screen
			disconnectConns()
			stageContainer:ClearAllChildren()
			local doneHeader = Instance.new("Frame")
			doneHeader.Size = UDim2.new(0.76, 0, 0, 52)
			doneHeader.Position = UDim2.new(0.5, 0, 0.025, 0)
			doneHeader.AnchorPoint = Vector2.new(0.5, 0)
			UIStyleUtil.StyleParchmentPanel(doneHeader, GLUTTONY_COLOR)
			doneHeader.BackgroundTransparency = 0.16
			doneHeader.Parent = stageContainer

			local doneTxt = Instance.new("TextLabel")
			doneTxt.Size = UDim2.new(0.95, 0, 0.85, 0)
			doneTxt.Position = UDim2.fromScale(0.5, 0.5)
			doneTxt.AnchorPoint = Vector2.new(0.5, 0.5)
			doneTxt.BackgroundTransparency = 1
			doneTxt.Font = ThemeConfig.Fonts.Title
			doneTxt.TextScaled = true
			doneTxt.TextColor3 = GLUTTONY_COLOR
			doneTxt.Text = nextSnap.resultMessage or `{pickedEater.name} devorou {foodCard.name}!`
			doneTxt.Parent = doneHeader

			UIStyleUtil.CreateActionButton(stageContainer, "VOLTAR AO MAPA", UDim2.new(0, 220, 0, 44), UDim2.new(0.5, 0, 0.88, 0), {
				onClick = function()
					AudioController.PlaySFX("Confirm", 1.0, 0.4)
					Banquet3DView.Cleanup()
					onExitDone()
				end,
			})
		else
			_busy = false
			Banquet3DView.Render(stageContainer, snap, sendAction, onExitDone)
		end
	end

	for idx, card in snap.deck do
		local isChoosingFood = (foodCard == nil)
		local isLiving = isLivingCreatureForBanquet(card)
		local eligible = isLiving and (if isChoosingFood then true else (card.uid ~= _foodUid))

		local wrapper = Instance.new("TextButton")
		wrapper.Name = `BanquetPickCard_{idx}`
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
			isMerged = card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil,
		})

		if not eligible then
			local dim = Instance.new("Frame")
			dim.Size = UDim2.fromScale(1, 1)
			dim.BackgroundColor3 = Color3.new(0, 0, 0)
			dim.BackgroundTransparency = 0.55
			dim.BorderSizePixel = 0
			dim.ZIndex = 10
			dim.Parent = v.root

			local tag = Instance.new("TextLabel")
			tag.Size = UDim2.new(0.86, 0, 0, 24)
			tag.Position = UDim2.fromScale(0.5, 0.5)
			tag.AnchorPoint = Vector2.new(0.5, 0.5)
			tag.BackgroundColor3 = if not isLiving then Color3.fromRGB(48, 44, 42) else ThemeConfig.Colors.BloodCrimson
			tag.Font = ThemeConfig.Fonts.Title
			tag.Text = if not isLiving then "NÃO ACEITA" else "NO PRATO"
			tag.TextColor3 = ThemeConfig.Colors.BoneWhite
			tag.TextScaled = true
			tag.ZIndex = 11
			tag.Parent = v.root
			Instance.new("UICorner", tag).CornerRadius = UDim.new(0, 4)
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
			if _busy or CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then
				return
			end
			if not eligible then
				AudioController.PlaySFX("Cancel", 0.85, 0.3)
				return
			end
			if isChoosingFood then
				_foodUid = card.uid
				AudioController.PlaySFX("Confirm", 1.08, 0.38)
				-- Brief reveal placing the meal onto the plate, then immediately prompt the devourer card!
				_pickingMode = false
				deckSpread.Visible = false
				setArrowVisible(false)
				CameraController.SetMode("BanquetFocus")
				render3DCards(card, nil)
				hText.Text = `{card.name} foi posta no prato... Agora escolha a carta que vai devorá-la!`
				_busy = true
				task.wait(0.65)
				_busy = false
				if stageContainer.Visible then
					_pickingMode = true
					Banquet3DView.Render(stageContainer, snap, sendAction, onExitDone)
				end
			else
				AudioController.PlaySFX("Confirm", 1.15, 0.42)
				task.spawn(function()
					executeDevour(card)
				end)
			end
		end)
	end

	CameraController.SetMode(if _pickingMode then "BanquetDeckPick" else "BanquetFocus")

	-- Bottom Control Strip
	local ctrl = Instance.new("Frame")
	ctrl.Size = UDim2.new(0.76, 0, 0, 44)
	ctrl.Position = UDim2.new(0.5, 0, 0.945, 0)
	ctrl.AnchorPoint = Vector2.new(0.5, 0.5)
	ctrl.BackgroundTransparency = 1
	ctrl.Parent = stageContainer

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 14)
	layout.Parent = ctrl

	if hasEnoughCards then
		UIStyleUtil.CreateActionButton(
			ctrl,
			if _pickingMode then "[W] VER PRATO" else "[S] ABRIR BARALHO",
			UDim2.new(0, 195, 0, 42),
			UDim2.new(0, 0, 0, 0),
			{
				onClick = function()
					if _busy then return end
					_pickingMode = not _pickingMode
					Banquet3DView.Render(stageContainer, snap, sendAction, onExitDone)
				end,
			}
		)
	end

	if foodCard then
		UIStyleUtil.CreateActionButton(ctrl, "TROCAR PRATO", UDim2.new(0, 155, 0, 42), UDim2.new(0, 0, 0, 0), {
			onClick = function()
				if _busy then return end
				_foodUid = nil
				_pickingMode = true
				Banquet3DView.Render(stageContainer, snap, sendAction, onExitDone)
			end,
		})
	end

	if not hasEnoughCards then
		UIStyleUtil.CreateActionButton(ctrl, "SAIR (SEM CARTAS)", UDim2.new(0, 190, 0, 42), UDim2.new(0, 0, 0, 0), {
			onHover = function() AudioController.PlaySFX("Hover", 0.92, 0.2) end,
			onClick = function()
				if _busy then return end
				AudioController.PlaySFX("Cancel", 1.0, 0.35)
				sendAction({ action = "Leave" })
				Banquet3DView.Cleanup()
				onExitDone()
			end,
		})
	end

	-- Animate bobbing 3D arrow + hover highlight on the plate
	_animConn = RunService.RenderStepped:Connect(function(dt: number)
		_elapsed += dt
		local model = ensureBanquetModel()
		if not model or not stageContainer.Visible then
			return
		end
		local arrow = model:FindFirstChild("BanquetArrow3D")
		local hovering = (not _pickingMode) and (not _busy) and raycastPlateOrArrow(UserInputService:GetMouseLocation())
		if arrow and not _pickingMode then
			local bobY = ARROW_BASE_Y + math.sin(_elapsed * 3.8) * 0.08
			local anchorCF = CFrame.new(0, bobY, 0.04)
			local arrowColor = if hovering then Color3.fromRGB(255, 224, 128) else GLUTTONY_COLOR
			for _, part in arrow:GetChildren() do
				if part:IsA("BasePart") then
					local off = part:GetAttribute("ArrowOffset")
					if typeof(off) == "CFrame" then
						part.CFrame = anchorCF * off
					end
					part.Color = arrowColor
				end
			end
		end
		local plateCenter = model:FindFirstChild("BanquetPlateCenter") :: BasePart?
		if plateCenter then
			plateCenter.Color = if hovering then Color3.fromRGB(238, 218, 178) else Color3.fromRGB(200, 186, 156)
		end
	end)

	local GamepadController = require(script.Parent.GamepadController)
	GamepadController.EnsureGroup(stageContainer)

	_keyConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if not stageContainer.Visible or snap.completed or _busy then
			return
		end
		local kc = input.KeyCode
		if kc == Enum.KeyCode.DPadDown then kc = Enum.KeyCode.S elseif kc == Enum.KeyCode.DPadUp then kc = Enum.KeyCode.W end
		if kc == Enum.KeyCode.ButtonB and _pickingMode then
			_pickingMode = false
			Banquet3DView.Render(stageContainer, snap, sendAction, onExitDone)
			return
		end
		if gameProcessed and kc ~= Enum.KeyCode.W and kc ~= Enum.KeyCode.S then
			return
		end
		if kc == Enum.KeyCode.S and hasEnoughCards then
			_pickingMode = true
			Banquet3DView.Render(stageContainer, snap, sendAction, onExitDone)
		elseif kc == Enum.KeyCode.W then
			_pickingMode = false
			Banquet3DView.Render(stageContainer, snap, sendAction, onExitDone)
		end
	end)

	_clickConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if not stageContainer.Visible or _pickingMode or _busy or not hasEnoughCards then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonA then
			AudioController.PlaySFX("Confirm", 1.05, 0.35)
			_pickingMode = true
			Banquet3DView.Render(stageContainer, snap, sendAction, onExitDone)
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
		if raycastPlateOrArrow(pos) then
			AudioController.PlaySFX("Confirm", 1.05, 0.35)
			_pickingMode = true
			Banquet3DView.Render(stageContainer, snap, sendAction, onExitDone)
		end
	end)

	-- Gluttony intro dialogue (spoken once upon entering the Banquet Table)
	if not _dialoguePlayed and not snap.completed then
		_dialoguePlayed = true
		_busy = true
		header.Visible = false
		ctrl.Visible = false
		task.spawn(function()
			task.wait(0.25)
			DialogueController.PlaySequence("A Gula", GLUTTONY_COLOR, {
				"Quando a fome aperta de verdade, uma criatura devora até a própria carne para calar o vazio...",
				"Veja o prato vazio diante de você. Escolha primeiro a pobre criatura que será servida... e logo em seguida, aquela que irá devorá-la!",
			})
			if header.Parent then header.Visible = true end
			if ctrl.Parent then ctrl.Visible = true end
			_busy = false
			GamepadController.FocusFirst(stageContainer)
		end)
	else
		GamepadController.FocusFirst(stageContainer)
	end
end

return Banquet3DView