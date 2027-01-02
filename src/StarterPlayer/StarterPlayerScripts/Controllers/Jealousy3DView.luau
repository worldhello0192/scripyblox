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

local CROWN_BASE_Y = 5.38

local _pickingMode = false
local _busy = false

local _keyConn: RBXScriptConnection? = nil
local _clickConn: RBXScriptConnection? = nil
local _animConn: RBXScriptConnection? = nil
local _elapsed = 0

local _crownParts: { { part: Part, offset: CFrame } } = {}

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

	-- 1. Dark violet-black atmospheric base + central single card pedestal right beneath the crown
	makePart("JealousyFloor", Vector3.new(8.6, 0.08, 6.4), CFrame.new(0, 3.50, -0.10), Color3.fromRGB(14, 8, 22), Enum.Material.Slate)
	makePart("JealousyPedestal", Vector3.new(0.14, 2.35, 2.35), CFrame.new(0, 3.58, -0.05) * CFrame.Angles(0, 0, math.rad(90)), MAGENTA_DARK, Enum.Material.Marble, Enum.PartType.Cylinder)
	makePart("JealousySingleSlot", Vector3.new(1.16, 0.06, 0.34), CFrame.new(0, 3.68, -0.05), MAGENTA_BRIGHT, Enum.Material.Neon, Enum.PartType.Block, 0.25)

	-- 2. Sculpted Magenta Crown directly hovering above the 1 central slot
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
		addCrownPart(`CrownSpire_{i}`, Vector3.new(0.16, 0.48, 0.14), CFrame.new(sp.x, 0.30, sp.z) * CFrame.Angles(0, 0, math.rad(sp.rot)), MAGENTA_BRIGHT, Enum.Material.Neon)
		addCrownPart(`CrownOrb_{i}`, Vector3.new(0.15, 0.15, 0.15), CFrame.new(sp.x * 1.04, 0.58, sp.z), GOLD_CROWN, Enum.Material.Neon, Enum.PartType.Ball)
	end

	-- 3. Click hitbox over center slot & crown
	local clickHit = makePart("JealousyClickHit", Vector3.new(2.2, 2.2, 1.8), CFrame.new(0, 4.65, -0.05), MAGENTA_BRIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	clickHit.CanQuery = true

	-- 4. Black-to-Purple mood + Pink wind spores + Magenta crown light
	local crownLight = Instance.new("PointLight")
	crownLight.Name = "MagentaCrownLight"
	crownLight.Color = PINK_SPORE
	crownLight.Range = 14
	crownLight.Brightness = 2.0
	crownLight.Shadows = true
	crownLight.Enabled = false
	crownLight.Parent = makePart("JealousyLightHost", Vector3.new(0.1, 0.1, 0.1), CFrame.new(0, 5.85, 0.65), MAGENTA_BRIGHT, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)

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

	-- Yellow light explosion burst host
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
	if not model then
		return
	end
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
	local model = ensureJealousyModel()
	if not model then return end
	local folder = model:FindFirstChild("JealousyCards3D")
	if folder then
		folder:ClearAllChildren()
	end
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

	local sgui = Instance.new("SurfaceGui")
	sgui.Name = "CardFaceGui"
	sgui.Face = Enum.NormalId.Front
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sgui.CanvasSize = Vector2.new(236, 316)
	sgui.ZOffset = 0.08
	sgui.LightInfluence = 0.04
	sgui.Brightness = 1.08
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
	_busy = false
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

	-- Full-screen black-to-purple gradient vignette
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
		if isEligibleCard(c) then
			table.insert(eligible, c)
		end
	end

	if not snap.completed and #eligible < 1 then
		CameraController.SetMode("JealousyFocus")
		_busy = true
		task.spawn(function()
			task.wait(0.30)
			DialogueController.PlaySequence(
				"Voz do Ciúme",
				MAGENTA_BRIGHT,
				{ "Sem nenhuma criatura digna, nem mesmo a coroa tem o que invejar." },
				{ darkGradient = true, voicePitch = 0.90 }
			)
			sendAction({ action = "NoTargetLeave" })
			_busy = false
			Jealousy3DView.Cleanup()
			onExitDone()
		end)
		return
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
			spawnUprightCard3D("JealousyCrowned", crowned, CFrame.new(0, 4.38, -0.05))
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

	hText.Text = if _pickingMode
		then "CIÚME — Escolha 1 criatura para se erguer sob a Coroa Magenta"
		else "CIÚME — Clique na Coroa Magenta (ou [S]) para coroar 1 carta com Chamariz"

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

	local function executeCrownSequence(chosen: CardInstance)
		if _busy then return end
		_busy = true
		_pickingMode = false
		deckSpread.Visible = false
		CameraController.SetMode("JealousyFocus")
		hText.Text = `{chosen.name} se ergue diante da Coroa do Ciúme...`

		task.spawn(function()
			local model = ensureJealousyModel()
			local deckOriginCF = CFrame.new(-1.85, 3.85, 1.45) * CFrame.Angles(0, math.rad(16), 0)
			local centerTargetCF = CFrame.new(0, 4.38, -0.05)

			-- 1. Smooth braking movement sliding out of the deck into center under the crown
			local cardPart, cardRoot, heatLight = spawnUprightCard3D("JealousyTransformCard", chosen, deckOriginCF)
			if cardPart then
				AudioController.PlaySFX("CardSelect", 0.96, 0.45)
				local glide = TweenService:Create(cardPart, TweenInfo.new(0.85, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
					CFrame = centerTargetCF,
				})
				glide:Play()
				glide.Completed:Wait()
			end

			-- Forming crown symbol hovering on the card mixing white + yellow-to-orange gradient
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

			-- 2. Floating + gentle trembling while yellow glow heats up into orange + gentle shake & zoom
			local cam = Workspace.CurrentCamera
			local startFov = if cam then cam.FieldOfView else 52
			local t0 = os.clock()
			local dur = 1.60
			while os.clock() - t0 < dur do
				local prog = (os.clock() - t0) / dur
				if cardPart and cardPart.Parent then
					local floatY = math.sin(prog * math.pi * 2) * 0.08 + prog * 0.06
					local trembleX = math.sin(os.clock() * 28) * (0.012 + prog * 0.015)
					cardPart.CFrame = centerTargetCF + Vector3.new(trembleX, floatY, 0)
				end
				if heatLight then
					heatLight.Color = GOLD_CROWN:Lerp(ORANGE_HEAT, prog)
					heatLight.Brightness = 0.8 + prog * 3.8
				end
				if symOverlay then
					symOverlay.BackgroundTransparency = 0.85 - prog * 0.65
					local lbl = symOverlay:FindFirstChildOfClass("TextLabel")
					if lbl then
						lbl.TextTransparency = 0.85 - prog * 0.80
					end
					local g = symOverlay:FindFirstChildOfClass("UIGradient")
					if g then
						g.Rotation = (prog * 180) % 360
					end
				end
				CameraController.Shake(0.02 + prog * 0.075, 0.09)
				if cam then
					cam.FieldOfView = startFov - (11 * prog)
				end
				task.wait(0.03)
			end

			-- 3. Yellow light explosion burst + camera returns to normal
			if symOverlay then
				symOverlay:Destroy()
			end
			local burstHost = if model then model:FindFirstChild("JealousyBurstHost") :: Part? else nil
			if burstHost then
				local em = burstHost:FindFirstChild("JealousyYellowBurst") :: ParticleEmitter?
				if em then
					em:Emit(54)
				end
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
				executeCrownSequence(card)
			end)
		end
	end

	if _pickingMode then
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
	end)
end

return Jealousy3DView
