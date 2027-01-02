--!strict

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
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
local GamepadController = require(script.Parent.GamepadController)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot
type BlessingId = GameTypes.BlessingId
type BlessingInfo = GameTypes.BlessingInfo
type CardInstance = GameTypes.CardInstance
type MagicCaveChallenge = GameTypes.MagicCaveChallenge

local MagicCave3DView = {}

local CAVE_BLUE_LIGHT = Color3.fromRGB(92, 224, 255)
local CAVE_BLUE_DARK = Color3.fromRGB(22, 92, 214)
local DEFAULT_TINT = Color3.fromRGB(240, 232, 222)
local CAVE_ANCHOR = Vector3.new(0, 3.50, -1.15)

local _runToken = 0
local _busy = false
local _animConn: RBXScriptConnection? = nil
local _clickConn: RBXScriptConnection? = nil

local function isMergedCard(card: CardInstance): boolean
	return card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil
end

local function ensureCaveModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end
	local existing = room:FindFirstChild("MagicCaveDiorama3D")
	if existing and existing:IsA("Model") then
		return existing
	end

	local model = Instance.new("Model")
	model.Name = "MagicCaveDiorama3D"
	model.Parent = room

	local stoneDark = Color3.fromRGB(28, 32, 42)
	local stoneMid = Color3.fromRGB(44, 50, 62)

	local function makePart(name: string, size: Vector3, offsetCF: CFrame, col: Color3, mat: Enum.Material, shape: Enum.PartType?, shownTr: number?)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Size = size
		p.CFrame = CFrame.new(CAVE_ANCHOR) * offsetCF
		p.Color = col
		p.Material = mat
		p.Shape = shape or Enum.PartType.Block
		p.Transparency = 1
		p:SetAttribute("ShownTr", shownTr or 0)
		p:SetAttribute("BaseCF", p.CFrame)
		p.Parent = model
		return p
	end

	-- Rocky cavern mouth & dark interior backing
	makePart("CaveVoid", Vector3.new(3.8, 2.7, 0.4), CFrame.new(0, 1.35, -0.75), Color3.fromRGB(6, 7, 10), Enum.Material.SmoothPlastic)
	makePart("CavePillarL", Vector3.new(1.15, 2.8, 1.1), CFrame.new(-1.95, 1.4, -0.30) * CFrame.Angles(0, math.rad(14), 0), stoneDark, Enum.Material.Slate)
	makePart("CavePillarR", Vector3.new(1.15, 2.8, 1.1), CFrame.new(1.95, 1.4, -0.30) * CFrame.Angles(0, math.rad(-14), 0), stoneDark, Enum.Material.Slate)
	makePart("CaveArchTop", Vector3.new(4.4, 0.95, 1.1), CFrame.new(0, 2.75, -0.30), stoneMid, Enum.Material.Slate)

	-- 2 glowing Neon Blue eyes peering from inside the cave
	local eyeL = makePart("CaveBlueEyeL", Vector3.new(0.24, 0.16, 0.14), CFrame.new(-0.38, 1.72, -0.42), CAVE_BLUE_LIGHT, Enum.Material.Neon, Enum.PartType.Ball)
	local eyeR = makePart("CaveBlueEyeR", Vector3.new(0.24, 0.16, 0.14), CFrame.new(0.38, 1.72, -0.42), CAVE_BLUE_LIGHT, Enum.Material.Neon, Enum.PartType.Ball)

	local cLight = Instance.new("PointLight")
	cLight.Name = "CaveBlueEyeLight"
	cLight.Color = CAVE_BLUE_LIGHT
	cLight.Brightness = 1.8
	cLight.Range = 7.5
	cLight.Enabled = false
	cLight.Parent = eyeL

	return model
end

function MagicCave3DView.SetDioramaVisible(visible: boolean)
	local model = ensureCaveModel()
	if model then
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				local s = d:GetAttribute("ShownTr")
				d.Transparency = if visible then (if type(s) == "number" then s else 0) else 1
			elseif d:IsA("PointLight") then
				d.Enabled = visible
			end
		end
	end

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		local tint = if visible then Color3.fromRGB(162, 194, 224) else DEFAULT_TINT
		TweenService:Create(cc, TweenInfo.new(0.45), { TintColor = tint }):Play()
	end
end

local function spawnBlueExplosionBurst(parentLayer: Frame, cx: number, cy: number, count: number)
	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromOffset(22, 22)
	flash.Position = UDim2.fromScale(cx, cy)
	flash.AnchorPoint = Vector2.new(0.5, 0.5)
	flash.BackgroundColor3 = CAVE_BLUE_LIGHT
	flash.BackgroundTransparency = 0.05
	flash.BorderSizePixel = 0
	flash.ZIndex = 24
	flash.Parent = parentLayer
	Instance.new("UICorner", flash).CornerRadius = UDim.new(1, 0)
	TweenService:Create(flash, TweenInfo.new(0.48, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(210, 210),
		BackgroundTransparency = 1,
	}):Play()
	task.delay(0.5, function()
		if flash.Parent then flash:Destroy() end
	end)

	for i = 1, count do
		local ang = ((i - 1) / count) * math.pi * 2 + (math.random() - 0.5) * 0.4
		local dist = math.random(45, 165)
		local sz = math.random(6, 14)
		local p = Instance.new("Frame")
		p.Size = UDim2.fromOffset(sz, sz)
		p.Position = UDim2.fromScale(cx, cy)
		p.AnchorPoint = Vector2.new(0.5, 0.5)
		p.BackgroundColor3 = if i % 2 == 0 then CAVE_BLUE_LIGHT else CAVE_BLUE_DARK
		p.BorderSizePixel = 0
		p.ZIndex = 23
		p.Parent = parentLayer
		Instance.new("UICorner", p).CornerRadius = UDim.new(1, 0)
		local dx = math.cos(ang) * dist
		local dy = math.sin(ang) * dist
		TweenService:Create(p, TweenInfo.new(0.52, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
			Position = UDim2.new(cx, math.floor(dx + 0.5), cy, math.floor(dy + 0.5)),
			Size = UDim2.fromOffset(2, 2),
			BackgroundTransparency = 1,
		}):Play()
		task.delay(0.56, function()
			if p.Parent then p:Destroy() end
		end)
	end
end

local function spawnRainbowDissolveBurst(parentLayer: Frame, cx: number, cy: number)
	local rainbowCols = {
		Color3.fromRGB(255, 68, 92),
		Color3.fromRGB(255, 178, 52),
		Color3.fromRGB(255, 242, 72),
		Color3.fromRGB(78, 242, 132),
		Color3.fromRGB(68, 212, 255),
		Color3.fromRGB(186, 86, 255),
	}
	for i = 1, 44 do
		local rx = cx + (math.random() - 0.5) * 0.42
		local ry = cy + (math.random() - 0.5) * 0.18
		local sz = math.random(6, 15)
		local speck = Instance.new("Frame")
		speck.Size = UDim2.fromOffset(sz, sz)
		speck.Position = UDim2.fromScale(rx, ry)
		speck.AnchorPoint = Vector2.new(0.5, 0.5)
		speck.BackgroundColor3 = rainbowCols[((i - 1) % #rainbowCols) + 1]
		speck.BorderSizePixel = 0
		speck.ZIndex = 28
		speck.Parent = parentLayer
		Instance.new("UICorner", speck).CornerRadius = UDim.new(1, 0)

		local targetX = 0.5 + (math.random() - 0.5) * 0.24
		local dur = 0.65 + math.random() * 0.35
		TweenService:Create(speck, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), {
			Position = UDim2.fromScale(targetX, 1.18),
			Size = UDim2.fromOffset(2, 2),
			BackgroundTransparency = 1,
		}):Play()
		task.delay(dur + 0.05, function()
			if speck.Parent then speck:Destroy() end
		end)
	end
end

local function buildBlessingSymbol(parent: Instance, id: BlessingId): Frame
	local box = Instance.new("Frame")
	box.Size = UDim2.fromOffset(108, 108)
	box.Position = UDim2.fromScale(0.5, 0.29)
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.BackgroundColor3 = Color3.fromRGB(14, 16, 24)
	box.BorderSizePixel = 0
	box.ZIndex = 25
	box.Parent = parent
	Instance.new("UICorner", box).CornerRadius = UDim.new(1, 0)

	local bStroke = Instance.new("UIStroke")
	bStroke.Color = Color3.fromRGB(120, 232, 255)
	bStroke.Thickness = 3.2
	bStroke.Parent = box

	local function part(sz: UDim2, pos: UDim2, rot: number, col: Color3, round: boolean?)
		local f = Instance.new("Frame")
		f.Size = sz
		f.Position = pos
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Rotation = rot
		f.BackgroundColor3 = col
		f.BorderSizePixel = 0
		f.ZIndex = 26
		f.Parent = box
		if round then
			Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
		end
		return f
	end

	if id == "SquirrelBlessing" then
		-- Twin golden squirrels + radiant tail silhouette
		part(UDim2.fromScale(0.28, 0.36), UDim2.fromScale(0.36, 0.54), -10, Color3.fromRGB(255, 212, 92), true)
		part(UDim2.fromScale(0.22, 0.44), UDim2.fromScale(0.24, 0.42), -24, Color3.fromRGB(255, 178, 62), true)
		part(UDim2.fromScale(0.28, 0.36), UDim2.fromScale(0.64, 0.54), 10, Color3.fromRGB(118, 242, 255), true)
		part(UDim2.fromScale(0.22, 0.44), UDim2.fromScale(0.76, 0.42), 24, Color3.fromRGB(118, 212, 255), true)
	elseif id == "TricksterBlessing" then
		-- Mystical Deck Eye & Card Diamond
		part(UDim2.fromScale(0.68, 0.40), UDim2.fromScale(0.5, 0.5), 0, Color3.fromRGB(128, 232, 255), true)
		part(UDim2.fromScale(0.26, 0.26), UDim2.fromScale(0.5, 0.5), 45, Color3.fromRGB(24, 16, 42), false)
		part(UDim2.fromScale(0.14, 0.14), UDim2.fromScale(0.5, 0.5), 0, Color3.fromRGB(255, 108, 224), true)
	elseif id == "GoatBloodBlessing" then
		-- Horned Goat Crest & Crimson Drop
		part(UDim2.fromScale(0.18, 0.42), UDim2.fromScale(0.32, 0.34), -32, Color3.fromRGB(255, 92, 112), false)
		part(UDim2.fromScale(0.18, 0.42), UDim2.fromScale(0.68, 0.34), 32, Color3.fromRGB(255, 92, 112), false)
		part(UDim2.fromScale(0.38, 0.42), UDim2.fromScale(0.5, 0.58), 0, Color3.fromRGB(214, 34, 48), true)
		part(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.5, 0.44), 45, Color3.fromRGB(214, 34, 48), false)
	else
		-- BoneLord: Crowned Skull & Crossed Bones
		part(UDim2.fromScale(0.64, 0.12), UDim2.fromScale(0.5, 0.64), 34, Color3.fromRGB(244, 236, 212), false)
		part(UDim2.fromScale(0.64, 0.12), UDim2.fromScale(0.5, 0.64), -34, Color3.fromRGB(244, 236, 212), false)
		part(UDim2.fromScale(0.42, 0.38), UDim2.fromScale(0.5, 0.46), 0, Color3.fromRGB(248, 240, 218), true)
		part(UDim2.fromScale(0.44, 0.14), UDim2.fromScale(0.5, 0.22), 0, Color3.fromRGB(255, 212, 68), false)
	end

	return box
end

local function createChallengeCard(parent: Instance, trial: MagicCaveChallenge, titleText: string, glyphText: string, subText: string): (TextButton, UIScale, Frame, UIStroke)
	local btn = Instance.new("TextButton")
	btn.Name = `CaveTrial_{trial}`
	btn.Size = UDim2.fromOffset(176, 250)
	btn.Position = UDim2.fromScale(0.5, -0.35)
	btn.AnchorPoint = Vector2.new(0.5, 0.5)
	btn.BackgroundTransparency = 1
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.ZIndex = 12
	btn.Parent = parent

	local sc = Instance.new("UIScale")
	sc.Scale = 1
	sc.Parent = btn

	local aura = Instance.new("Frame")
	aura.Size = UDim2.new(1, 20, 1, 20)
	aura.Position = UDim2.fromScale(0.5, 0.5)
	aura.AnchorPoint = Vector2.new(0.5, 0.5)
	aura.BackgroundColor3 = CAVE_BLUE_LIGHT
	aura.BackgroundTransparency = 0.48
	aura.BorderSizePixel = 0
	aura.ZIndex = 10
	aura.Parent = btn
	Instance.new("UICorner", aura).CornerRadius = UDim.new(0, 12)
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, CAVE_BLUE_LIGHT),
		ColorSequenceKeypoint.new(1, CAVE_BLUE_DARK),
	})
	grad.Parent = aura

	local card = Instance.new("Frame")
	card.Size = UDim2.fromScale(1, 1)
	card.BackgroundColor3 = Color3.fromRGB(14, 22, 34)
	card.BorderSizePixel = 0
	card.ZIndex = 12
	card.Parent = btn
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 6)

	local stroke = Instance.new("UIStroke")
	stroke.Color = CAVE_BLUE_LIGHT
	stroke.Thickness = 2.6
	stroke.Parent = card

	local hdr = Instance.new("TextLabel")
	hdr.Size = UDim2.new(0.9, 0, 0, 32)
	hdr.Position = UDim2.fromScale(0.5, 0.12)
	hdr.AnchorPoint = Vector2.new(0.5, 0.5)
	hdr.BackgroundTransparency = 1
	hdr.Font = ThemeConfig.Fonts.Title
	hdr.Text = titleText
	hdr.TextColor3 = Color3.fromRGB(178, 236, 255)
	hdr.TextScaled = true
	hdr.ZIndex = 13
	hdr.Parent = card

	if trial == "Sigil" then
		-- Vector Selo emblem (diamond rune + concentric glow core) so no Unicode font box appears
		local rune = Instance.new("Frame")
		rune.Size = UDim2.fromOffset(66, 66)
		rune.Position = UDim2.fromScale(0.5, 0.48)
		rune.AnchorPoint = Vector2.new(0.5, 0.5)
		rune.Rotation = 45
		rune.BackgroundColor3 = Color3.fromRGB(20, 48, 86)
		rune.BorderSizePixel = 0
		rune.ZIndex = 13
		rune.Parent = card
		local rStroke = Instance.new("UIStroke")
		rStroke.Color = CAVE_BLUE_LIGHT
		rStroke.Thickness = 3
		rStroke.Parent = rune

		local ring = Instance.new("Frame")
		ring.Size = UDim2.fromScale(0.62, 0.62)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.BackgroundColor3 = CAVE_BLUE_LIGHT
		ring.BorderSizePixel = 0
		ring.ZIndex = 14
		ring.Parent = rune
		Instance.new("UICorner", ring).CornerRadius = UDim.new(1, 0)

		local core = Instance.new("Frame")
		core.Size = UDim2.fromScale(0.42, 0.42)
		core.Position = UDim2.fromScale(0.5, 0.5)
		core.AnchorPoint = Vector2.new(0.5, 0.5)
		core.BackgroundColor3 = Color3.fromRGB(14, 22, 34)
		core.BorderSizePixel = 0
		core.ZIndex = 15
		core.Parent = ring
		Instance.new("UICorner", core).CornerRadius = UDim.new(1, 0)
	else
		local glyph = Instance.new("TextLabel")
		glyph.Size = UDim2.fromScale(0.76, 0.36)
		glyph.Position = UDim2.fromScale(0.5, 0.48)
		glyph.AnchorPoint = Vector2.new(0.5, 0.5)
		glyph.BackgroundTransparency = 1
		glyph.Font = ThemeConfig.Fonts.Title
		glyph.Text = glyphText
		glyph.TextColor3 = CAVE_BLUE_LIGHT
		glyph.TextScaled = true
		glyph.ZIndex = 13
		glyph.Parent = card
	end

	local sub = Instance.new("TextLabel")
	sub.Size = UDim2.new(0.86, 0, 0, 44)
	sub.Position = UDim2.fromScale(0.5, 0.80)
	sub.AnchorPoint = Vector2.new(0.5, 0.5)
	sub.BackgroundTransparency = 1
	sub.Font = ThemeConfig.Fonts.Body
	sub.Text = subText
	sub.TextWrapped = true
	sub.TextColor3 = Color3.fromRGB(162, 210, 238)
	sub.TextScaled = true
	sub.ZIndex = 13
	sub.Parent = card

	return btn, sc, aura, stroke
end

function MagicCave3DView.Cleanup()
	_runToken += 1
	_busy = false
	if _animConn then _animConn:Disconnect(); _animConn = nil end
	if _clickConn then _clickConn:Disconnect(); _clickConn = nil end
	DialogueController.HidePromptBanner()
	DialogueController.SetRestingTint(nil)
	MagicCave3DView.SetDioramaVisible(false)
end

function MagicCave3DView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	MagicCave3DView.Cleanup()
	_runToken += 1
	local token = _runToken
	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	_busy = false

	CameraController.SetMode("MagicCaveFocus")
	MagicCave3DView.SetDioramaVisible(true)
	DialogueController.SetRestingTint(CAVE_BLUE_LIGHT)

	local root = Instance.new("Frame")
	root.Name = "MagicCaveOverlay"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.ZIndex = 6
	root.Parent = stageContainer

	local fxLayer = Instance.new("Frame")
	fxLayer.Size = UDim2.fromScale(1, 1)
	fxLayer.BackgroundTransparency = 1
	fxLayer.ZIndex = 22
	fxLayer.Parent = root

	local trials: { { id: MagicCaveChallenge, title: string, glyph: string, sub: string, x: number } } = {
		{ id = "Blood", title = "SANGUE", glyph = "🩸", sub = "3 cartas de custo em Sangue", x = 0.27 },
		{ id = "Sigil", title = "SELO", glyph = "✦", sub = "3 cartas que possuam Selo", x = 0.50 },
		{ id = "Bones", title = "OSSOS", glyph = "🦴", sub = "3 cartas de custo em Ossos", x = 0.73 },
	}

	local challengeEntries: { { btn: TextButton, sc: UIScale, aura: Frame, stroke: UIStroke, x: number, phase: number, ready: boolean } } = {}
	local canSelect = false

	local function playTrialSequence(chosenId: MagicCaveChallenge)
		if token ~= _runToken then return end
		_busy = true
		canSelect = false
		DialogueController.HidePromptBanner()

		-- Remove all 3 challenge cards, leaving only the empty cavern table
		for _, ce in challengeEntries do
			if ce.btn.Parent then
				ce.btn:Destroy()
			end
		end
		table.clear(challengeEntries)

		local res = sendAction({ action = "ChooseCaveTrial", trial = chosenId })
		if token ~= _runToken or not res then
			MagicCave3DView.Cleanup()
			onExitDone()
			return
		end

		local drawn: { CardInstance } = res.caveDrawnCards or {}
		local xCols = { 0.27, 0.50, 0.73 }
		local drawnWraps: { Frame } = {}

		-- Smoothly descend 3 cards from top to bottom from the player's deck
		for idx, card in drawn do
			if token ~= _runToken then return end
			local wrap = Instance.new("Frame")
			wrap.Size = UDim2.fromOffset(172, 246)
			wrap.Position = UDim2.fromScale(xCols[idx] or 0.5, -0.35)
			wrap.AnchorPoint = Vector2.new(0.5, 0.5)
			wrap.BackgroundTransparency = 1
			wrap.ZIndex = 16
			wrap.Parent = root

			local aura = Instance.new("Frame")
			aura.Name = "TrialResultAura"
			aura.Size = UDim2.new(1, 18, 1, 18)
			aura.Position = UDim2.fromScale(0.5, 0.5)
			aura.AnchorPoint = Vector2.new(0.5, 0.5)
			aura.BackgroundColor3 = CAVE_BLUE_LIGHT
			aura.BackgroundTransparency = 1
			aura.BorderSizePixel = 0
			aura.ZIndex = 15
			aura.Parent = wrap
			Instance.new("UICorner", aura).CornerRadius = UDim.new(0, 10)

			local cv = CardView.Create(wrap, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
			cv.root.ZIndex = 17
			cv.setData({
				name = card.name,
				species = card.species,
				race = card.race,
				illustrationId = card.illustrationId,
				attack = card.attack,
				health = card.maxHealth,
				cost = card.cost,
				resourceType = card.resourceType,
				sigils = card.sigils,
				isMerged = isMergedCard(card),
			})
			table.insert(drawnWraps, wrap)

			AudioController.PlaySFX("CardSelect", 0.92 + idx * 0.06, 0.35)
			TweenService:Create(wrap, TweenInfo.new(0.68, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
				Position = UDim2.fromScale(xCols[idx] or 0.5, 0.46),
			}):Play()
			task.wait(0.24)
		end

		task.wait(0.65)
		if token ~= _runToken then return end

		if not res.cavePassed then
			-- Highlight failing card(s) and expel to map
			AudioController.PlaySFX("Cancel", 0.65, 0.45)
			local failReason = if chosenId == "Blood"
				then "Nem todas as cartas exigiam Sangue"
				elseif chosenId == "Sigil"
				then "Nem todas as cartas possuíam um Selo"
				else "Nem todas as cartas exigiam Ossos"
			DialogueController.PlaySequence("Voz Misteriosa", CAVE_BLUE_LIGHT, {
				"Você falhou...",
				failReason .. ". Eu avisei que seria simples, e ainda assim... patético.",
				"Volte quando tiver um baralho digno da minha atenção.",
			}, {
				voicePitch = 0.52,
			})
			if token ~= _runToken then return end
			MagicCave3DView.Cleanup()
			onExitDone()
			return
		end

		-- All 3 passed! Electric blue glow -> blue explosions on all 3 -> flash converging visually into 1
		AudioController.PlaySFX("Confirm", 1.15, 0.45)
		for _, w in drawnWraps do
			local aura = w:FindFirstChild("TrialResultAura") :: Frame?
			if aura then
				TweenService:Create(aura, TweenInfo.new(0.45), { BackgroundTransparency = 0.16 }):Play()
			end
		end
		task.wait(0.55)
		if token ~= _runToken then return end

		AudioController.PlaySFX("Victory", 1.05, 0.5)
		for idx, w in drawnWraps do
			spawnBlueExplosionBurst(fxLayer, xCols[idx] or 0.5, 0.46, 18)
			TweenService:Create(w, TweenInfo.new(0.48, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = UDim2.fromScale(0.50, 0.46),
			}):Play()
		end
		task.wait(0.48)
		if token ~= _runToken then return end

		spawnBlueExplosionBurst(fxLayer, 0.50, 0.46, 36)
		for _, w in drawnWraps do
			w:Destroy()
		end
		task.wait(0.32)
		if token ~= _runToken then return end

		if res.blessingsExhausted or not res.grantedBlessing then
			DialogueController.PlaySequence("Voz Misteriosa", CAVE_BLUE_LIGHT, {
				"Olha só, garoto. Parece que você esgotou todos os meus estoques de bênção. É um ser muito abençoado mesmo...",
			}, {
				voicePitch = 0.52,
			})
			if token ~= _runToken then return end
			MagicCave3DView.Cleanup()
			onExitDone()
			return
		end

		local blessing: BlessingInfo = res.grantedBlessing

		local rewardGroup = Instance.new("Frame")
		rewardGroup.Name = "BlessingRewardGroup"
		rewardGroup.Size = UDim2.fromScale(1, 1)
		rewardGroup.BackgroundTransparency = 1
		rewardGroup.ZIndex = 24
		rewardGroup.Parent = root

		local symBox = buildBlessingSymbol(rewardGroup, blessing.id)
		local symSc = Instance.new("UIScale")
		symSc.Scale = 0.2
		symSc.Parent = symBox
		TweenService:Create(symSc, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.05 }):Play()

		local rTitle = Instance.new("TextLabel")
		rTitle.Size = UDim2.new(0.84, 0, 0, 56)
		rTitle.Position = UDim2.fromScale(0.5, 0.50)
		rTitle.AnchorPoint = Vector2.new(0.5, 0.5)
		rTitle.BackgroundTransparency = 1
		rTitle.Font = ThemeConfig.Fonts.Title
		rTitle.Text = string.upper(blessing.name)
		rTitle.TextColor3 = Color3.new(1, 1, 1)
		rTitle.TextStrokeColor3 = Color3.fromRGB(16, 12, 22)
		rTitle.TextStrokeTransparency = 0.1
		rTitle.TextScaled = true
		rTitle.ZIndex = 26
		rTitle.Parent = rewardGroup

		local rainbowGrad = Instance.new("UIGradient")
		rainbowGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 72, 92)),
			ColorSequenceKeypoint.new(0.20, Color3.fromRGB(255, 194, 58)),
			ColorSequenceKeypoint.new(0.40, Color3.fromRGB(108, 255, 122)),
			ColorSequenceKeypoint.new(0.60, Color3.fromRGB(68, 228, 255)),
			ColorSequenceKeypoint.new(0.80, Color3.fromRGB(184, 92, 255)),
			ColorSequenceKeypoint.new(1.00, Color3.fromRGB(255, 72, 92)),
		})
		rainbowGrad.Parent = rTitle

		local rDesc = Instance.new("TextLabel")
		rDesc.Size = UDim2.new(0.76, 0, 0, 44)
		rDesc.Position = UDim2.fromScale(0.5, 0.61)
		rDesc.AnchorPoint = Vector2.new(0.5, 0.5)
		rDesc.BackgroundTransparency = 1
		rDesc.Font = ThemeConfig.Fonts.Body
		rDesc.Text = blessing.description
		rDesc.TextWrapped = true
		rDesc.TextColor3 = Color3.fromRGB(238, 246, 255)
		rDesc.TextScaled = true
		rDesc.ZIndex = 26
		rDesc.Parent = rewardGroup

		local absorbHint = Instance.new("TextLabel")
		absorbHint.Size = UDim2.new(0.65, 0, 0, 24)
		absorbHint.Position = UDim2.fromScale(0.5, 0.74)
		absorbHint.AnchorPoint = Vector2.new(0.5, 0.5)
		absorbHint.BackgroundTransparency = 1
		absorbHint.Font = ThemeConfig.Fonts.Mono
		absorbHint.Text = if GamepadController.IsConnected()
			then "[Pressione A/✕ ou clique para absorver a bênção]"
			else "[Clique na tela para absorver a bênção]"
		absorbHint.TextColor3 = CAVE_BLUE_LIGHT
		absorbHint.TextScaled = true
		absorbHint.ZIndex = 26
		absorbHint.Parent = rewardGroup

		local waitingClick = true
		local rainbowT = 0
		local rbConn: RBXScriptConnection? = nil
		rbConn = RunService.RenderStepped:Connect(function(dt: number)
			if token ~= _runToken or not rewardGroup.Parent then
				if rbConn then rbConn:Disconnect() end
				return
			end
			rainbowT += dt
			rainbowGrad.Offset = Vector2.new((rainbowT * 0.65) % 1 - 0.5, 0)
			rTitle.Position = UDim2.new(0.5, math.sin(rainbowT * 5.2) * 3, 0.50, math.cos(rainbowT * 4.4) * 5)
			rTitle.Rotation = math.sin(rainbowT * 3.1) * 1.6
			symBox.Rotation = math.sin(rainbowT * 2.2) * 4.0
		end)

		local function absorbBlessing()
			if not waitingClick or token ~= _runToken then
				return
			end
			waitingClick = false
			if rbConn then rbConn:Disconnect() end
			AudioController.PlaySFX("Confirm", 1.24, 0.5)
			spawnRainbowDissolveBurst(fxLayer, 0.5, 0.52)
			TweenService:Create(rTitle, TweenInfo.new(0.32), { TextTransparency = 1 }):Play()
			TweenService:Create(rDesc, TweenInfo.new(0.32), { TextTransparency = 1 }):Play()
			TweenService:Create(absorbHint, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
			TweenService:Create(symSc, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.02 }):Play()
			task.wait(0.72)
			if token ~= _runToken then return end
			DialogueController.PlaySequence("Voz Misteriosa", CAVE_BLUE_LIGHT, {
				"Hmpf... a sorte sorriu para você desta vez. Não se acostume.",
			}, {
				voicePitch = 0.52,
			})
			if token ~= _runToken then return end
			MagicCave3DView.Cleanup()
			onExitDone()
		end

		_clickConn = UserInputService.InputBegan:Connect(function(input: InputObject, _gameProcessed: boolean)
			if not waitingClick or token ~= _runToken then
				return
			end
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
				or input.KeyCode == Enum.KeyCode.ButtonA
				or input.KeyCode == Enum.KeyCode.Space
				or input.KeyCode == Enum.KeyCode.Return
			then
				absorbBlessing()
			end
		end)
	end

	for i, tr in trials do
		local btn, sc, aura, stroke = createChallengeCard(root, tr.id, tr.title, tr.glyph, tr.sub)
		local entry = { btn = btn, sc = sc, aura = aura, stroke = stroke, x = tr.x, phase = i * 1.3, ready = false }
		table.insert(challengeEntries, entry)

		btn.MouseEnter:Connect(function()
			if not canSelect or _busy then return end
			TweenService:Create(sc, TweenInfo.new(0.14), { Scale = 1.08 }):Play()
			AudioController.PlaySFX("Hover", 1.04 + i * 0.05, 0.16)
		end)
		btn.SelectionGained:Connect(function()
			if not canSelect or _busy then return end
			TweenService:Create(sc, TweenInfo.new(0.14), { Scale = 1.08 }):Play()
			AudioController.PlaySFX("Hover", 1.04 + i * 0.05, 0.16)
		end)
		btn.MouseLeave:Connect(function()
			if not canSelect or _busy then return end
			TweenService:Create(sc, TweenInfo.new(0.14), { Scale = 1.0 }):Play()
		end)
		btn.SelectionLost:Connect(function()
			if not canSelect or _busy then return end
			TweenService:Create(sc, TweenInfo.new(0.14), { Scale = 1.0 }):Play()
		end)
		btn.Activated:Connect(function()
			if not canSelect or _busy or token ~= _runToken then return end
			AudioController.PlaySFX("Confirm", 1.1, 0.4)
			task.spawn(function()
				playTrialSequence(tr.id)
			end)
		end)
	end

	-- Animate cave eyes + alternating light/dark blue neon gradient glow & gentle float
	local elapsed = 0
	_animConn = RunService.RenderStepped:Connect(function(dt: number)
		elapsed += dt
		local blend = (math.sin(elapsed * 3.6) + 1) * 0.5
		local curBlue = CAVE_BLUE_DARK:Lerp(CAVE_BLUE_LIGHT, blend)
		for _, ce in challengeEntries do
			if ce.btn.Parent then
				ce.aura.BackgroundColor3 = curBlue
				ce.stroke.Color = curBlue
				if ce.ready and not _busy then
					ce.btn.Position = UDim2.fromScale(ce.x, 0.46 + math.sin(elapsed * 2.3 + ce.phase) * 0.018)
				end
			end
		end
	end)

	task.spawn(function()
		task.wait(0.24)
		if token ~= _runToken then return end
		for idx, ce in challengeEntries do
			AudioController.PlaySFX("CardSelect", 0.94 + idx * 0.05, 0.3)
			TweenService:Create(ce.btn, TweenInfo.new(0.66, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
				Position = UDim2.fromScale(ce.x, 0.46),
			}):Play()
			task.delay(0.68, function()
				ce.ready = true
			end)
			task.wait(0.16)
			if token ~= _runToken then return end
		end
		task.wait(0.50)
		if token ~= _runToken then return end

		if snap.blessingsExhausted then
			for _, ce in challengeEntries do
				ce.ready = false
				if ce.btn.Parent then
					ce.btn.Visible = false
				end
			end
			DialogueController.PlaySequence("Voz Misteriosa", CAVE_BLUE_LIGHT, {
				"Olha só, garoto. Parece que você esgotou todos os meus estoques de bênção. É um ser muito abençoado mesmo...",
			}, {
				voicePitch = 0.52,
			})
			if token ~= _runToken then return end
			MagicCave3DView.Cleanup()
			onExitDone()
			return
		end

		if snap.magicCaveVisitedBefore then
			DialogueController.PlaySequence("Voz Misteriosa", CAVE_BLUE_LIGHT, {
				"Você de novo... Não vou desperdiçar meu fôlego explicando as regras outra vez.",
				"Sangue, Selo ou Ossos: 3 cartas aleatórias do seu baralho. Todas precisam corresponder. Escolha.",
			}, {
				voicePitch = 0.52,
			})
		else
			DialogueController.PlaySequence("Voz Misteriosa", CAVE_BLUE_LIGHT, {
				"Ora, ora... mais um mortal tropeçando na minha caverna. Que ousadia.",
				"Ouça com atenção, pois não vou me repetir: aqui você escolhe UMA marca. Sangue, Selo ou Ossos.",
				"Depois que escolher, eu puxarei 3 cartas do SEU baralho. Você não escolhe quais. O destino faz isso por você.",
				"Se as três carregarem a marca que você apontou, a caverna lhe concederá uma bênção. Uma só carta fora do padrão e você sai de mãos vazias.",
				"Sangue: custo em Sangue. Selo: qualquer carta com Selo. Ossos: custo em Ossos. Simples, não? Até para você.",
				"Escolha bem. Ou não... será divertido de qualquer jeito.",
			}, {
				voicePitch = 0.52,
			})
		end
		if token ~= _runToken then return end

		DialogueController.ShowPromptBanner("Voz Misteriosa", CAVE_BLUE_LIGHT, "Escolha sua marca, mortal: Sangue, Selo ou Ossos.", {
			voicePitch = 0.54,
		})
		if token ~= _runToken then return end
		canSelect = true
		GamepadController.EnsureGroup(root)
		GamepadController.FocusFirst(root, challengeEntries[1] and challengeEntries[1].btn or nil)
	end)
end

return MagicCave3DView
