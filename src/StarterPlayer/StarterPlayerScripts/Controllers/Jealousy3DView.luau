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

local Jealousy3DView = {}

local MAGENTA_BRIGHT = Color3.fromRGB(236, 42, 164)
local MAGENTA_DARK = Color3.fromRGB(98, 12, 74)
local GOLD_CROWN = Color3.fromRGB(255, 212, 48)
local ORANGE_HEAT = Color3.fromRGB(255, 118, 24)
local PINK_SPORE = Color3.fromRGB(255, 132, 212)

local CROWN_BASE_Y = 5.26
local CENTER_TARGET_CF = CFrame.new(0, 4.38, -0.05)

local _pickingMode = false
local _selectedUid: string? = nil
local _glidePlayedForUid: string? = nil
local _busy = false
local _introPlayed = false

local _keyConn: RBXScriptConnection? = nil
local _clickConn: RBXScriptConnection? = nil
local _animConn: RBXScriptConnection? = nil
local _elapsed = 0

local _crownParts: { { part: Part, offset: CFrame } } = {}
local _activeCardPart: Part? = nil
local _activeCardRoot: Frame? = nil
local _activeHeatLight: PointLight? = nil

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

local function ensureJealousyModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end
	local existing = room:FindFirstChild("JealousyDiorama3D")
	if existing and existing:IsA("Model") then
		return existing
	end

	table.clear(_crownParts)

	local model = Instance.new("Model")
	model.Name = "JealousyDiorama3D"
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

	makePart("JealousyFloor", Vector3.new(8.6, 0.08, 6.4), CFrame.new(0, 3.50, -0.10), Color3.fromRGB(14, 8, 22), Enum.Material.Slate)
	makePart("JealousyPedestal", Vector3.new(0.14, 2.35, 2.35), CFrame.new(0, 3.58, -0.05) * CFrame.Angles(0, 0, math.rad(90)), MAGENTA_DARK, Enum.Material.Marble, Enum.PartType.Cylinder)
	makePart("JealousySingleSlot", Vector3.new(1.16, 0.06, 0.34), CFrame.new(0, 3.68, -0.05), MAGENTA_BRIGHT, Enum.Material.Neon, Enum.PartType.Block, 0.25)

	local crownModel = Instance.new("Model")
	crownModel.Name = "MagentaCrownModel"
	crownModel.Parent = model

	local function addCrownPart(name: string, size: Vector3, offset: CFrame, col: Color3, mat: Enum.Material, shape: Enum.PartType?)
		local cp = makePart(name, size, CFrame.new(0, CROWN_BASE_Y, -0.05) * offset, col, mat, shape or Enum.PartType.Block, 0, crownModel)
		table.insert(_crownParts, { part = cp, offset = offset })
	end

	addCrownPart("CrownRingBack", Vector3.new(1.38, 0.20, 0.14), CFrame.new(0, 0, -0.45), MAGENTA_BRIGHT, Enum.Material.Neon)
	addCrownPart("CrownRingLeft", Vector3.new(0.14, 0.20, 0.96), CFrame.new(-0.62, 0, 0), MAGENTA_BRIGHT, Enum.Material.Neon)
	addCrownPart("CrownRingRight", Vector3.new(0.14, 0.20, 0.96), CFrame.new(0.62, 0, 0), MAGENTA_BRIGHT, Enum.Material.Neon)
	addCrownPart("CrownRingFront", Vector3.new(1.38, 0.20, 0.14), CFrame.new(0, 0, 0.45), MAGENTA_BRIGHT, Enum.Material.Neon)
	addCrownPart("CrownFrontGem", Vector3.new(0.22, 0.22, 0.10), CFrame.new(0, 0, 0.52) * CFrame.Angles(0, 0, math.rad(45)), GOLD_CROWN, Enum.Material.Neon)

	local spireOffsets = {
		{ x = -0.58, z = 0.42, rot = -10 },
		{ x = 0.0, z = 0.44, rot = 0 },
		{ x = 0.58, z = 0.42, rot = 10 },
		{ x = -0.58, z = -0.42, rot = -10 },
		{ x = 0.0, z = -0.44, rot = 0 },
		{ x = 0.58, z = -0.42, rot = 10 },
	}
	for i, sp in spireOffsets do
		addCrownPart(`CrownSpire_{i}`, Vector3.new(0.16, 0.44, 0.14), CFrame.new(sp.x, 0.28, sp.z) * CFrame.Angles(0, 0, math.rad(sp.rot)), MAGENTA_BRIGHT, Enum.Material.Neon)
		addCrownPart(`CrownOrb_{i}`, Vector3.new(0.14, 0.14, 0.14), CFrame.new(sp.x * 1.04, 0.53, sp.z), GOLD_CROWN, Enum.Material.Neon, Enum.PartType.Ball)
	end

	local clickHit = makePart("JealousyClickHit", Vector3.new(2.2, 2.2, 1.8), CFrame.new(0, 4.65, -0.05), MAGENTA_BRIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	clickHit.CanQuery = true

	local crownLight = Instance.new("PointLight")
	crownLight.Name = "MagentaCrownLight"
	crownLight.Color = PINK_SPORE
	crownLight.Range = 14
	crownLight.Brightness = 2.0
	crownLight.Shadows = true
	crownLight.Enabled = false
	crownLight.Parent = makePart("JealousyLightHost", Vector3.new(0.1, 0.1, 0.1), CFrame.new(0, 5.85, 0.75), MAGENTA_BRIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)

	local windHost = makePart("JealousyWindHost", Vector3.new(7.0, 2.6, 5.0), CFrame.new(0, 4.60, -0.15), PINK_SPORE, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	local windSpores = Instance.new("ParticleEmitter")
	windSpores.Name = "JealousyWindSpores"
	windSpores.Enabled = false
	windSpores.LightEmission = 0.85
	windSpores.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, PINK_SPORE),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(224, 62, 178)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(132, 34, 186)),
	})
	windSpores.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.04),
		NumberSequenceKeypoint.new(0.5, 0.09),
		NumberSequenceKeypoint.new(1, 0.02),
	})
	windSpores.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.85),
		NumberSequenceKeypoint.new(0.35, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	windSpores.Lifetime = NumberRange.new(2.2, 4.2)
	windSpores.Rate = 22
	windSpores.Speed = NumberRange.new(0.8, 1.8)
	windSpores.EmissionDirection = Enum.NormalId.Right
	windSpores.SpreadAngle = Vector2.new(30, 35)
	windSpores.Acceleration = Vector3.new(1.15, 0.35, 0.2)
	windSpores.Parent = windHost

	local burstHost = makePart("JealousyBurstHost", Vector3.new(0.8, 0.8, 0.8), CFrame.new(0, 4.45, -0.05), GOLD_CROWN, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	local yellowBurst = Instance.new("ParticleEmitter")
	yellowBurst.Name = "JealousyYellowBurst"
	yellowBurst.Enabled = false
	yellowBurst.LightEmission = 1.0
	yellowBurst.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 232)),
		ColorSequenceKeypoint.new(0.4, GOLD_CROWN),
		ColorSequenceKeypoint.new(1, ORANGE_HEAT),
	})
	yellowBurst.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.14),
		NumberSequenceKeypoint.new(0.4, 0.42),
		NumberSequenceKeypoint.new(1, 0.06),
	})
	yellowBurst.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.65, 0.18),
		NumberSequenceKeypoint.new(1, 1),
	})
	yellowBurst.Lifetime = NumberRange.new(0.65, 1.2)
	yellowBurst.Rate = 0
	yellowBurst.Speed = NumberRange.new(3.5, 7.8)
	yellowBurst.EmissionDirection = Enum.NormalId.Top
	yellowBurst.SpreadAngle = Vector2.new(120, 120)
	yellowBurst.Parent = burstHost

	local cardFolder = Instance.new("Folder")
	cardFolder.Name = "JealousyCards3D"
	cardFolder.Parent = model

	return model
end

function Jealousy3DView.SetDioramaVisible(visible: boolean)
	local model = ensureJealousyModel()
	if not model then return end
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local st = desc:GetAttribute("ShownTransparency")
			desc.Transparency = if visible then (if type(st) == "number" then st else 0) else 1
			if desc.Name == "JealousyClickHit" then
				desc.CanQuery = visible
			end
		elseif desc:IsA("PointLight") then
			desc.Enabled = visible
		elseif desc:IsA("ParticleEmitter") then
			if desc.Name == "JealousyWindSpores" then
				desc.Enabled = visible
			else
				desc.Enabled = false
			end
		end
	end
end

local function clearCard3D()
	_activeCardPart = nil
	_activeCardRoot = nil
	_activeHeatLight = nil
	local model = ensureJealousyModel()
	if not model then return end
	local folder = model:FindFirstChild("JealousyCards3D")
	if folder then folder:ClearAllChildren() end
end

local function spawnUprightCard3D(name: string, card: CardInstance, worldCF: CFrame): (Part?, Frame?, PointLight?)
	local model = ensureJealousyModel()
	if not model then return nil, nil, nil end
	local folder = model:FindFirstChild("JealousyCards3D")
	if not folder then return nil, nil, nil end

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

	-- Card front faces camera (+Z = NormalId.Back)
	local sgui = Instance.new("SurfaceGui")
	sgui.Name = "CardFaceGui"
	sgui.Face = Enum.NormalId.Back
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sgui.CanvasSize = Vector2.new(236, 316)
	sgui.ZOffset = 0.08
	sgui.LightInfluence = 0.04
	sgui.Brightness = 1.08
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

	local heatLight = Instance.new("PointLight")
	heatLight.Name = "JealousyHeatLight"
	heatLight.Color = GOLD_CROWN
	heatLight.Range = 5.5
	heatLight.Brightness = 0
	heatLight.Parent = part

	return part, v.root, heatLight
end

local function disconnectConns()
	if _keyConn then _keyConn:Disconnect(); _keyConn = nil end
	if _clickConn then _clickConn:Disconnect(); _clickConn = nil end
	if _animConn then _animConn:Disconnect(); _animConn = nil end
end

function Jealousy3DView.Cleanup()
	disconnectConns()
	_pickingMode = false
	_selectedUid = nil
	_glidePlayedForUid = nil
	_busy = false
	_introPlayed = false
	clearCard3D()
	Jealousy3DView.SetDioramaVisible(false)
end

function Jealousy3DView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	disconnectConns()
	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	Jealousy3DView.SetDioramaVisible(true)

	local bgGradFrame = Instance.new("Frame")
	bgGradFrame.Name = "JealousyAtmosphereGrad"
	bgGradFrame.Size = UDim2.fromScale(1, 1)
	bgGradFrame.BackgroundColor3 = Color3.new(1, 1, 1)
	bgGradFrame.BackgroundTransparency = 0.56
	bgGradFrame.BorderSizePixel = 0
	bgGradFrame.ZIndex = 1
	bgGradFrame.Parent = stageContainer
	local bgGrad = Instance.new("UIGradient")
	bgGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(6, 2, 10)),
		ColorSequenceKeypoint.new(0.65, Color3.fromRGB(28, 8, 40)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(118, 22, 134)),
	})
	bgGrad.Rotation = 90
	bgGrad.Parent = bgGradFrame

	local eligible: { CardInstance } = {}
	for _, c in snap.deck do
		if isEligibleCard(c) then table.insert(eligible, c) end
	end

	if not snap.completed and #eligible < 1 then
		CameraController.SetMode("JealousyFocus")
		_busy = true
		task.spawn(function()
			task.wait(0.30)
			DialogueController.PlaySequence(
				"A Luxúria",
				ThemeConfig.SinColors.Lust,
				{ "Sem nenhuma criatura digna para ostentar, nem mesmo a minha coroa tem o que invejar." },
				{ darkGradient = true, voicePitch = 1.06 }
			)
			sendAction({ action = "NoTargetLeave" })
			_busy = false
			Jealousy3DView.Cleanup()
			onExitDone()
		end)
		return
	end

	local chosenCard: CardInstance? = nil
	for _, c in snap.deck do
		if c.uid == _selectedUid then
			chosenCard = c
			break
		end
	end
	if not chosenCard then
		_selectedUid = nil
		_glidePlayedForUid = nil
	end

	clearCard3D()

	local header = Instance.new("Frame")
	header.Name = "JealousyHeader"
	header.Size = UDim2.new(0.76, 0, 0, 52)
	header.Position = UDim2.new(0.5, 0, 0.025, 0)
	header.AnchorPoint = Vector2.new(0.5, 0)
	header.ZIndex = 10
	UIStyleUtil.StyleParchmentPanel(header, MAGENTA_BRIGHT)
	header.BackgroundTransparency = 0.16
	header.Parent = stageContainer

	local hText = Instance.new("TextLabel")
	hText.Size = UDim2.new(0.95, 0, 0.85, 0)
	hText.Position = UDim2.fromScale(0.5, 0.5)
	hText.AnchorPoint = Vector2.new(0.5, 0.5)
	hText.BackgroundTransparency = 1
	hText.Font = ThemeConfig.Fonts.Title
	hText.TextScaled = true
	hText.TextColor3 = PINK_SPORE
	hText.ZIndex = 11
	hText.Parent = header

	if snap.completed then
		CameraController.SetMode("JealousyFocus")
		hText.Text = snap.resultMessage or "Coroa de Chamariz selada!"

		local crowned: CardInstance? = nil
		for _, c in snap.deck do
			if c.sigils and table.find(c.sigils, "Chamariz") ~= nil then
				crowned = c
			end
		end
		if crowned then
			spawnUprightCard3D("JealousyCrowned", crowned, CENTER_TARGET_CF)
		end

		UIStyleUtil.CreateActionButton(stageContainer, "VOLTAR AO MAPA", UDim2.new(0, 220, 0, 44), UDim2.new(0.5, 0, 0.88, 0), {
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				Jealousy3DView.Cleanup()
				onExitDone()
			end,
		})
		return
	end

	-- Play Luxúria explanatory / revisit dialogue once on opening this event
	if not _introPlayed then
		_introPlayed = true
		task.spawn(function()
			task.wait(0.28)
			local lustCol = ThemeConfig.SinColors.Lust
			if snap.jealousyVisitedBefore then
				DialogueController.PlaySequence(
					"A Luxúria",
					lustCol,
					{ "Outra vez buscando o brilho só para si, meu bem? Coloque sua escolhida sob a coroa... adoro ver o ciúme consumir quem fica ao lado." },
					{ darkGradient = true, voicePitch = 1.06 }
				)
			else
				DialogueController.PlaySequence(
					"A Luxúria",
					lustCol,
					{
						"Ora, ora... Não basta desejar, é preciso ser adorada acima de todas, não concorda?",
						"Coloque uma criatura sob a minha coroa magenta para receber o selo Chamariz: ela ganhará +1 de Ataque e +2 de Vida permanentes para brilhar no centro.",
						"Só não espere generosidade das vizinhas: as cartas aliadas ao lado dela sentem inveja e perdem -1 de Ataque enquanto estiverem à sombra dela.",
					},
					{ darkGradient = true, voicePitch = 1.06 }
				)
			end
		end)
	end

	if chosenCard and not _pickingMode then
		local startCF = if _glidePlayedForUid ~= chosenCard.uid
			then (CFrame.new(-1.85, 3.85, 1.45) * CFrame.Angles(0, math.rad(16), 0))
			else CENTER_TARGET_CF
		_activeCardPart, _activeCardRoot, _activeHeatLight = spawnUprightCard3D("JealousySelectedCard", chosenCard, startCF)
		if _activeCardPart and _glidePlayedForUid ~= chosenCard.uid then
			_glidePlayedForUid = chosenCard.uid
			AudioController.PlaySFX("CardSelect", 0.96, 0.45)
			TweenService:Create(_activeCardPart, TweenInfo.new(0.85, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				CFrame = CENTER_TARGET_CF,
			}):Play()
		end
	end

	if chosenCard and not _pickingMode then
		hText.Text = `{chosenCard.name} aguarda sob a Coroa Magenta — confirmar coroação?`
	elseif _pickingMode then
		hText.Text = "CIÚME — Escolha 1 criatura para posicionar sob a Coroa Magenta"
	else
		hText.Text = "CIÚME — Clique na Coroa Magenta (ou [S]) para colocar 1 carta"
	end

	local deckSpread = Instance.new("Frame")
	deckSpread.Name = "JealousyDeckSpread"
	deckSpread.Size = UDim2.new(0.88, 0, 0.56, 0)
	deckSpread.Position = UDim2.new(0.5, 0, 0.55, 0)
	deckSpread.AnchorPoint = Vector2.new(0.5, 0.5)
	deckSpread.BackgroundColor3 = Color3.fromRGB(22, 10, 26)
	deckSpread.BackgroundTransparency = 0.16
	deckSpread.BorderSizePixel = 0
	deckSpread.Visible = _pickingMode
	deckSpread.ZIndex = 20
	deckSpread.Parent = stageContainer
	Instance.new("UICorner", deckSpread).CornerRadius = UDim.new(0, 6)
	local spStroke = Instance.new("UIStroke")
	spStroke.Color = MAGENTA_BRIGHT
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
	gridScroll.ZIndex = 21
	gridScroll.Parent = deckSpread

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0, 120, 0, 166)
	grid.CellPadding = UDim2.new(0, 10, 0, 10)
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.Parent = gridScroll

	local confirmBtn: TextButton? = nil
	local confirmScale: UIScale? = nil
	local confirmStroke: UIStroke? = nil

	local function executeCrownSequence(chosen: CardInstance)
		if _busy then return end
		_busy = true
		_pickingMode = false
		deckSpread.Visible = false
		if confirmBtn then confirmBtn.Visible = false end
		CameraController.SetMode("JealousyFocus")
		hText.Text = `{chosen.name} está sendo coroada com Chamariz...`

		task.spawn(function()
			local model = ensureJealousyModel()
			local cardPart = _activeCardPart
			local cardRoot = _activeCardRoot
			local heatLight = _activeHeatLight
			if not cardPart or not cardPart.Parent then
				cardPart, cardRoot, heatLight = spawnUprightCard3D("JealousyTransformCard", chosen, CENTER_TARGET_CF)
			end

			local symOverlay: Frame? = nil
			if cardRoot then
				local sy = Instance.new("Frame")
				sy.Name = "FormingChamarizSymbol"
				sy.Size = UDim2.fromScale(0.54, 0.38)
				sy.Position = UDim2.fromScale(0.5, 0.45)
				sy.AnchorPoint = Vector2.new(0.5, 0.5)
				sy.BackgroundColor3 = Color3.new(1, 1, 1)
				sy.BackgroundTransparency = 0.85
				sy.ZIndex = 16
				sy.Parent = cardRoot
				Instance.new("UICorner", sy).CornerRadius = UDim.new(0.25, 0)
				local sg = Instance.new("UIGradient")
				sg.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 248)),
					ColorSequenceKeypoint.new(0.5, GOLD_CROWN),
					ColorSequenceKeypoint.new(1, ORANGE_HEAT),
				})
				sg.Rotation = 45
				sg.Parent = sy
				local st = Instance.new("TextLabel")
				st.Size = UDim2.fromScale(0.9, 0.9)
				st.Position = UDim2.fromScale(0.5, 0.5)
				st.AnchorPoint = Vector2.new(0.5, 0.5)
				st.BackgroundTransparency = 1
				st.Font = ThemeConfig.Fonts.Title
				st.Text = "👑"
				st.TextScaled = true
				st.TextTransparency = 0.85
				st.ZIndex = 17
				st.Parent = sy
				symOverlay = sy
			end

			local cam = Workspace.CurrentCamera
			local startFov = if cam then cam.FieldOfView else 52
			local t0 = os.clock()
			local dur = 1.60
			while os.clock() - t0 < dur do
				local prog = (os.clock() - t0) / dur
				if cardPart and cardPart.Parent then
					local floatY = math.sin(prog * math.pi * 2) * 0.08 + prog * 0.06
					local trembleX = math.sin(os.clock() * 28) * (0.012 + prog * 0.015)
					cardPart.CFrame = CENTER_TARGET_CF + Vector3.new(trembleX, floatY, 0)
				end
				if heatLight then
					heatLight.Color = GOLD_CROWN:Lerp(ORANGE_HEAT, prog)
					heatLight.Brightness = 0.8 + prog * 3.8
				end
				if symOverlay then
					symOverlay.BackgroundTransparency = 0.85 - prog * 0.65
					local lbl = symOverlay:FindFirstChildOfClass("TextLabel")
					if lbl then lbl.TextTransparency = 0.85 - prog * 0.80 end
					local g = symOverlay:FindFirstChildOfClass("UIGradient")
					if g then g.Rotation = (prog * 180) % 360 end
				end
				CameraController.Shake(0.02 + prog * 0.075, 0.09)
				if cam then cam.FieldOfView = startFov - (11 * prog) end
				task.wait(0.03)
			end

			if symOverlay then symOverlay:Destroy() end
			local burstHost = if model then model:FindFirstChild("JealousyBurstHost") :: Part? else nil
			if burstHost then
				local em = burstHost:FindFirstChild("JealousyYellowBurst") :: ParticleEmitter?
				if em then em:Emit(54) end
			end
			AudioController.PlaySFX("BossDefeat", 1.32, 0.55)
			if cam then
				TweenService:Create(cam, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					FieldOfView = 52,
				}):Play()
			end
			CameraController.SetMode("JealousyFocus")

			local nextSnap = sendAction({
				action = "ApplyJealousy",
				cardUid = chosen.uid,
			})
			_selectedUid = nil
			_glidePlayedForUid = nil
			_busy = false
			if nextSnap then
				Jealousy3DView.Render(stageContainer, nextSnap, sendAction, onExitDone)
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

			slot.Activated:Connect(function()
				if _busy then return end
				AudioController.PlaySFX("CardSelect", 1.12, 0.45)
				_selectedUid = card.uid
				_glidePlayedForUid = nil
				_pickingMode = false
				Jealousy3DView.Render(stageContainer, snap, sendAction, onExitDone)
			end)
		end
	end

	if chosenCard and not _pickingMode then
		local btn = Instance.new("TextButton")
		btn.Name = "ConfirmJealousyCrownBtn"
		btn.Size = UDim2.new(0, 290, 0, 56)
		btn.Position = UDim2.new(0.5, 0, 0.79, 0)
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.BackgroundColor3 = Color3.fromRGB(48, 14, 42)
		btn.BackgroundTransparency = 0.10
		btn.Font = ThemeConfig.Fonts.Title
		btn.Text = "👑  Coroar com Chamariz?  👑"
		btn.TextColor3 = GOLD_CROWN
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
			ColorSequenceKeypoint.new(0, GOLD_CROWN),
			ColorSequenceKeypoint.new(0.5, MAGENTA_BRIGHT),
			ColorSequenceKeypoint.new(1, ORANGE_HEAT),
		})
		bGrad.Parent = btn

		local bStroke = Instance.new("UIStroke")
		bStroke.Color = GOLD_CROWN
		bStroke.Thickness = 2.6
		bStroke.Parent = btn

		local bScale = Instance.new("UIScale")
		bScale.Scale = 1
		bScale.Parent = btn

		confirmBtn = btn
		confirmScale = bScale
		confirmStroke = bStroke

		btn.Activated:Connect(function()
			executeCrownSequence(chosenCard)
		end)

		UIStyleUtil.CreateActionButton(stageContainer, "TROCAR CARTA", UDim2.new(0, 165, 0, 36), UDim2.new(0.5, 0, 0.89, 0), {
			onClick = function()
				if _busy then return end
				AudioController.PlaySFX("Hover", 0.92, 0.35)
				_selectedUid = nil
				_glidePlayedForUid = nil
				_pickingMode = true
				Jealousy3DView.Render(stageContainer, snap, sendAction, onExitDone)
			end,
		})
	elseif _pickingMode then
		UIStyleUtil.CreateActionButton(stageContainer, "[W] VER COROA", UDim2.new(0, 175, 0, 38), UDim2.new(0.5, 0, 0.89, 0), {
			onClick = function()
				if _busy then return end
				AudioController.PlaySFX("Hover", 1.0, 0.3)
				_pickingMode = false
				Jealousy3DView.Render(stageContainer, snap, sendAction, onExitDone)
			end,
		})
	else
		UIStyleUtil.CreateActionButton(stageContainer, "[S] ESCOLHER CARTA", UDim2.new(0, 215, 0, 42), UDim2.new(0.5, 0, 0.87, 0), {
			onClick = function()
				if _busy then return end
				AudioController.PlaySFX("CardSelect", 1.05, 0.35)
				_pickingMode = true
				Jealousy3DView.Render(stageContainer, snap, sendAction, onExitDone)
			end,
		})
	end

	CameraController.SetMode(if _pickingMode then "JealousyDeckPick" else "JealousyFocus")

	local function togglePicking(pick: boolean)
		if _busy or snap.completed then return end
		if _pickingMode ~= pick then
			_pickingMode = pick
			AudioController.PlaySFX("Hover", if pick then 1.1 else 0.95, 0.35)
			Jealousy3DView.Render(stageContainer, snap, sendAction, onExitDone)
		end
	end

	_keyConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or _busy or snap.completed or SeloJournalController.IsOpen() then
			return
		end
		if input.KeyCode == Enum.KeyCode.S then
			togglePicking(true)
		elseif input.KeyCode == Enum.KeyCode.W then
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
		local model = ensureJealousyModel()
		if not cam or not model then return end
		local mPos = UserInputService:GetMouseLocation()
		local inset = GuiService:GetGuiInset()
		local ray = cam:ViewportPointToRay(mPos.X - inset.X, mPos.Y - inset.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { model }
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * 40, params)
		if hit and hit.Instance and hit.Instance.Name == "JealousyClickHit" then
			togglePicking(true)
		end
	end)

	_animConn = RunService.RenderStepped:Connect(function(dt: number)
		_elapsed += dt
		local bobY = math.sin(_elapsed * 2.4) * 0.08
		local rotY = math.sin(_elapsed * 1.1) * 0.14
		local baseCF = CFrame.new(0, CROWN_BASE_Y + bobY, -0.05) * CFrame.Angles(0, rotY, 0)
		for _, cp in _crownParts do
			if cp.part.Parent then
				cp.part.CFrame = baseCF * cp.offset
			end
		end

		if confirmBtn and confirmBtn.Parent and confirmScale and confirmStroke then
			local pulse = 0.5 + 0.5 * math.sin(_elapsed * 4.0)
			confirmScale.Scale = 1 + pulse * 0.055
			confirmStroke.Transparency = 0.10 + (1 - pulse) * 0.35
		end
	end)
end

return Jealousy3DView
