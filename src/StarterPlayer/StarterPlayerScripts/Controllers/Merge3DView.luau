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

local Merge3DView = {}

local ARROW_YELLOW = Color3.fromRGB(255, 224, 58)
local ARROW_GOLD = Color3.fromRGB(248, 174, 38)
local ARROW_ORANGE = Color3.fromRGB(242, 108, 22)
local ARROW_BASE_Y = 4.86

local _pickingMode = false
local _uidA: string? = nil
local _uidB: string? = nil
local _busy = false

local _partA: Part? = nil
local _rootA: Frame? = nil
local _partB: Part? = nil
local _rootB: Frame? = nil
local _partMerged: Part? = nil
local _rootMerged: Frame? = nil

local _keyConn: RBXScriptConnection? = nil
local _clickConn: RBXScriptConnection? = nil
local _animConn: RBXScriptConnection? = nil
local _elapsed = 0

local function isMergedCard(card: CardInstance): boolean
	return card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil
end

local function hasDuplicateSpecies(deck: { CardInstance }): boolean
	local counts: { [string]: number } = {}
	for _, c in deck do
		counts[c.species] = (counts[c.species] or 0) + 1
		if counts[c.species] >= 2 then
			return true
		end
	end
	return false
end

local function ensureMergeModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end

	local existing = room:FindFirstChild("MergeDiorama3D")
	if existing and existing:IsA("Model") then
		return existing
	end

	local model = Instance.new("Model")
	model.Name = "MergeDiorama3D"
	model.Parent = room

	local stoneMain = Color3.fromRGB(64, 62, 58)
	local stoneDark = Color3.fromRGB(44, 42, 40)
	local bloodColor = Color3.fromRGB(108, 16, 16)
	local rustColor = Color3.fromRGB(118, 52, 22)
	local mushStem = Color3.fromRGB(172, 152, 118)
	local mushCap = Color3.fromRGB(218, 164, 88)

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

	-- 1. Octagonal-feel Stone Fusion Altar on the wooden table (TableTop top is Y = 3.50)
	makePart("MergeAltarBase", Vector3.new(2.85, 0.24, 2.25), CFrame.new(0, 3.62, 0.04), stoneDark, Enum.Material.Slate)
	makePart("MergeAltarTop", Vector3.new(2.58, 0.16, 1.98), CFrame.new(0, 3.80, 0.04), stoneMain, Enum.Material.Slate)
	makePart("MergeAltarBevel", Vector3.new(2.15, 0.16, 2.15), CFrame.new(0, 3.79, 0.04) * CFrame.Angles(0, math.rad(45), 0), stoneMain, Enum.Material.Slate)
	makePart("MergeAltarClickHit", Vector3.new(2.75, 0.45, 2.15), CFrame.new(0, 3.92, 0.04), stoneMain, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)

	-- Blood & Rust Stains on the stone altar (irregular circular dried splatters)
	local stains = {
		{ pos = Vector3.new(-0.78, 3.884, 0.44), r = 0.42, col = bloodColor },
		{ pos = Vector3.new(-0.52, 3.884, 0.56), r = 0.24, col = bloodColor },
		{ pos = Vector3.new(-0.94, 3.884, 0.24), r = 0.16, col = bloodColor },
		{ pos = Vector3.new(0.70, 3.884, -0.36), r = 0.44, col = rustColor },
		{ pos = Vector3.new(0.46, 3.884, -0.52), r = 0.26, col = rustColor },
		{ pos = Vector3.new(0.18, 3.884, 0.62), r = 0.34, col = bloodColor },
		{ pos = Vector3.new(-0.36, 3.884, -0.58), r = 0.36, col = rustColor },
		{ pos = Vector3.new(0.02, 3.885, 0.04), r = 0.30, col = bloodColor },
		{ pos = Vector3.new(-0.14, 3.885, -0.14), r = 0.20, col = rustColor },
	}
	for i, s in stains do
		makePart(
			`MergeStain_{i}`,
			Vector3.new(0.012, s.r, s.r),
			CFrame.new(s.pos) * CFrame.Angles(0, 0, math.rad(90)),
			s.col,
			Enum.Material.Slate,
			Enum.PartType.Cylinder,
			0.26
		)
	end

	-- Glow Pads behind/under the 2 card slots (fade in during pre-merge anticipation)
	local padL = makePart("MergeBackGlowL", Vector3.new(1.22, 0.02, 0.94), CFrame.new(-0.58, 3.91, 0.04) * CFrame.Angles(0, math.rad(-90), 0), ARROW_ORANGE, Enum.Material.Neon, Enum.PartType.Block, 1)
	padL:SetAttribute("ShownTransparency", 1)
	local padR = makePart("MergeBackGlowR", Vector3.new(1.22, 0.02, 0.94), CFrame.new(0.58, 3.91, 0.04) * CFrame.Angles(0, math.rad(-90), 0), ARROW_ORANGE, Enum.Material.Neon, Enum.PartType.Block, 1)
	padR:SetAttribute("ShownTransparency", 1)

	local glowLight = Instance.new("PointLight")
	glowLight.Name = "MergeSurgeLight"
	glowLight.Color = Color3.fromRGB(255, 132, 42)
	glowLight.Range = 9
	glowLight.Brightness = 0
	glowLight.Enabled = false
	glowLight.Parent = padL

	-- 2. Eerie Glowing Mushrooms surrounding the stone altar (matching Mycologists reference!)
	local mushrooms = {
		{ pos = Vector3.new(-1.85, 3.50, 0.65), h = 0.48, cap = 0.42 },
		{ pos = Vector3.new(-2.15, 3.50, 1.05), h = 0.28, cap = 0.26 },
		{ pos = Vector3.new(-1.72, 3.50, -0.95), h = 0.36, cap = 0.30 },
		{ pos = Vector3.new(-2.45, 3.50, -0.25), h = 0.40, cap = 0.34 },
		{ pos = Vector3.new(1.92, 3.50, 0.58), h = 0.52, cap = 0.46 },
		{ pos = Vector3.new(1.62, 3.50, 1.02), h = 0.30, cap = 0.28 },
		{ pos = Vector3.new(1.85, 3.50, -0.88), h = 0.38, cap = 0.32 },
		{ pos = Vector3.new(2.42, 3.50, -0.18), h = 0.42, cap = 0.34 },
		{ pos = Vector3.new(-0.92, 3.50, -1.42), h = 0.34, cap = 0.28 },
		{ pos = Vector3.new(0.95, 3.50, -1.38), h = 0.36, cap = 0.30 },
	}
	for i, m in mushrooms do
		local stemCF = CFrame.new(m.pos + Vector3.new(0, m.h * 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
		makePart(`MergeMushStem_{i}`, Vector3.new(m.h, m.cap * 0.24, m.cap * 0.24), stemCF, mushStem, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		local capDiscCF = CFrame.new(m.pos + Vector3.new(0, m.h + 0.03, 0)) * CFrame.Angles(0, 0, math.rad(90))
		local capP = makePart(`MergeMushCap_{i}`, Vector3.new(0.12, m.cap * 1.12, m.cap * 1.12), capDiscCF, mushCap, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		makePart(`MergeMushCapTop_{i}`, Vector3.new(0.10, m.cap * 0.72, m.cap * 0.72), CFrame.new(m.pos + Vector3.new(0, m.h + 0.10, 0)) * CFrame.Angles(0, 0, math.rad(90)), mushCap, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		if i == 1 or i == 5 then
			local mLight = Instance.new("PointLight")
			mLight.Name = "MushGlow"
			mLight.Color = Color3.fromRGB(238, 178, 96)
			mLight.Range = 6
			mLight.Brightness = 0.85
			mLight.Enabled = false
			mLight.Parent = capP
		end
	end

	-- Warm altar light
	local altarLightHost = makePart("MergeLightHost", Vector3.new(0.1, 0.1, 0.1), CFrame.new(0, 5.65, 0.45), ARROW_GOLD, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	local altarLight = Instance.new("PointLight")
	altarLight.Name = "MergeAltarLight"
	altarLight.Color = Color3.fromRGB(255, 198, 128)
	altarLight.Range = 14
	altarLight.Brightness = 1.9
	altarLight.Shadows = true
	altarLight.Enabled = false
	altarLight.Parent = altarLightHost

	-- 3. Red Explosion Burst Emitter at altar center
	local burstHost = makePart("MergeBurstHost", Vector3.new(1.5, 0.2, 1.0), CFrame.new(0, 4.05, 0.04), bloodColor, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	local redBurst = Instance.new("ParticleEmitter")
	redBurst.Name = "MergeRedExplosion"
	redBurst.Enabled = false
	redBurst.LightEmission = 0.72
	redBurst.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 72, 48)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(212, 24, 24)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(90, 8, 8)),
	})
	redBurst.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.10),
		NumberSequenceKeypoint.new(0.35, 0.26),
		NumberSequenceKeypoint.new(1, 0.04),
	})
	redBurst.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	redBurst.Lifetime = NumberRange.new(0.55, 1.05)
	redBurst.Rate = 0
	redBurst.Speed = NumberRange.new(3.5, 7.2)
	redBurst.EmissionDirection = Enum.NormalId.Top
	redBurst.SpreadAngle = Vector2.new(82, 82)
	redBurst.Acceleration = Vector3.new(0, -4.5, 0)
	redBurst.Parent = burstHost

	-- 4. Two Yellow-to-Orange Gradient Arrows pointing to the 2 card slots
	local function buildGradientArrow(arrowName: string, anchorPos: Vector3)
		local arrow = Instance.new("Model")
		arrow.Name = arrowName
		arrow.Parent = model

		local parts: { { name: string, size: Vector3, offset: CFrame, col: Color3 } } = {
			{ name = "ArrowShaftTop", size = Vector3.new(0.10, 0.20, 0.10), offset = CFrame.new(0, 0.28, 0), col = ARROW_YELLOW },
			{ name = "ArrowShaftBot", size = Vector3.new(0.10, 0.20, 0.10), offset = CFrame.new(0, 0.10, 0), col = ARROW_GOLD },
			{ name = "ArrowWingL", size = Vector3.new(0.24, 0.09, 0.10), offset = CFrame.new(-0.09, 0.03, 0) * CFrame.Angles(0, 0, math.rad(-42)), col = ARROW_ORANGE },
			{ name = "ArrowWingR", size = Vector3.new(0.24, 0.09, 0.10), offset = CFrame.new(0.09, 0.03, 0) * CFrame.Angles(0, 0, math.rad(42)), col = ARROW_ORANGE },
			{ name = "ArrowTip", size = Vector3.new(0.14, 0.14, 0.10), offset = CFrame.new(0, -0.05, 0) * CFrame.Angles(0, 0, math.rad(45)), col = ARROW_ORANGE },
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
				aLight.Color = ARROW_GOLD
				aLight.Range = 5
				aLight.Brightness = 1.4
				aLight.Enabled = false
				aLight.Parent = p
			end
		end
	end

	buildGradientArrow("MergeArrowLeft", Vector3.new(-0.58, ARROW_BASE_Y, 0.04))
	buildGradientArrow("MergeArrowRight", Vector3.new(0.58, ARROW_BASE_Y, 0.04))

	local cardsFolder = Instance.new("Folder")
	cardsFolder.Name = "MergeCards3D"
	cardsFolder.Parent = model

	local shardsFolder = Instance.new("Folder")
	shardsFolder.Name = "MergeTornShards"
	shardsFolder.Parent = model

	return model
end

function Merge3DView.SetDioramaVisible(visible: boolean)
	local model = ensureMergeModel()
	if not model then
		return
	end
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local shownTrans = desc:GetAttribute("ShownTransparency")
			local targetTrans = if type(shownTrans) == "number" then shownTrans else 0
			desc.Transparency = if visible then targetTrans else 1
			if desc.Name == "MergeAltarClickHit" or string.sub(desc.Name, 1, 5) == "Arrow" then
				desc.CanQuery = visible
			end
		elseif desc:IsA("PointLight") then
			if desc.Name == "MergeSurgeLight" then
				desc.Enabled = false
				desc.Brightness = 0
			else
				desc.Enabled = visible
			end
		end
	end
end

local function setArrowVisible(arrowName: string, visible: boolean)
	local model = ensureMergeModel()
	local arrow = if model then model:FindFirstChild(arrowName) else nil
	if not arrow then
		return
	end
	for _, desc in arrow:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Transparency = if visible then 0 else 1
			desc.CanQuery = visible
		elseif desc:IsA("PointLight") then
			desc.Enabled = visible
		end
	end
end

local function clear3DCards()
	if _partA and _partA.Parent then _partA:Destroy() end
	if _partB and _partB.Parent then _partB:Destroy() end
	if _partMerged and _partMerged.Parent then _partMerged:Destroy() end
	_partA = nil
	_rootA = nil
	_partB = nil
	_rootB = nil
	_partMerged = nil
	_rootMerged = nil
	local model = ensureMergeModel()
	local folder = if model then model:FindFirstChild("MergeCards3D") else nil
	if folder then folder:ClearAllChildren() end
	local shards = if model then model:FindFirstChild("MergeTornShards") else nil
	if shards then shards:ClearAllChildren() end
end

local function spawnCard3D(name: string, card: CardInstance, pos: Vector3): (Part?, Frame?)
	local model = ensureMergeModel()
	local folder = if model then model:FindFirstChild("MergeCards3D") else nil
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
	part.CFrame = CFrame.new(pos) * CFrame.Angles(0, math.rad(-90), 0)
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
		isMerged = isMergedCard(card),
	})

	CardView.Register3DCard(part, sgui, v.root)
	return part, v.root
end

local function playRedTearExplosionAndShake()
	local model = ensureMergeModel()
	if not model then
		return
	end
	local burstHost = model:FindFirstChild("MergeBurstHost")
	if burstHost then
		local pe = burstHost:FindFirstChild("MergeRedExplosion") :: ParticleEmitter?
		if pe then
			pe:Emit(55)
		end
	end

	local shardsFolder = model:FindFirstChild("MergeTornShards")
	if shardsFolder then
		for i = 1, 12 do
			local shard = Instance.new("Part")
			shard.Name = `MergeTornShard_{i}`
			shard.Anchored = true
			shard.CanCollide = false
			shard.CanQuery = false
			shard.Material = Enum.Material.SmoothPlastic
			shard.Color = if i % 3 == 0 then Color3.fromRGB(148, 22, 22) else Color3.fromRGB(204, 168, 122)
			shard.Size = Vector3.new(0.18 + math.random() * 0.14, 0.015, 0.14 + math.random() * 0.14)
			local startCF = CFrame.new((math.random() - 0.5) * 0.4, 4.02, (math.random() - 0.5) * 0.3)
			shard.CFrame = startCF
			shard.Parent = shardsFolder

			local angle = (i / 12) * math.pi * 2 + math.random() * 0.35
			local dist = 0.85 + math.random() * 0.85
			local endCF = CFrame.new(
				math.cos(angle) * dist,
				3.90,
				math.sin(angle) * dist
			) * CFrame.Angles(math.rad(math.random(-25, 25)), math.rad(math.random(0, 360)), math.rad(math.random(-25, 25)))
			local apexCF = CFrame.new(
				math.cos(angle) * dist * 0.5,
				4.55 + math.random() * 0.35,
				math.sin(angle) * dist * 0.5
			) * CFrame.Angles(math.rad(math.random(-120, 120)), math.rad(math.random(0, 360)), math.rad(math.random(-120, 120)))

			task.spawn(function()
				local tw1 = TweenService:Create(shard, TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = apexCF })
				tw1:Play()
				tw1.Completed:Wait()
				local tw2 = TweenService:Create(shard, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = endCF, Transparency = 1 })
				tw2:Play()
				tw2.Completed:Wait()
				if shard.Parent then shard:Destroy() end
			end)
		end
	end

	CameraController.Shake(0.28, 0.44)
	AudioController.PlaySFX("Cancel", 0.58, 0.6)
end

local function raycastAltar(screenPos: Vector2): boolean
	local model = ensureMergeModel()
	local cam = Workspace.CurrentCamera
	if not model or not cam then
		return false
	end

	local targets: { Instance } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and (d.Name == "MergeAltarClickHit" or string.sub(d.Name, 1, 5) == "Arrow") then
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

function Merge3DView.Cleanup()
	disconnectConns()
	_pickingMode = false
	_uidA = nil
	_uidB = nil
	_busy = false
	clear3DCards()
	Merge3DView.SetDioramaVisible(false)
end

function Merge3DView.ResetSelections()
	_uidA = nil
	_uidB = nil
	_pickingMode = false
	_busy = false
	clear3DCards()
end

function Merge3DView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	disconnectConns()
	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	Merge3DView.SetDioramaVisible(true)

	-- If no two cards share a species and event isn't completed: dark black/gray grave-toned entity kicks the player out automatically!
	if not snap.completed and not hasDuplicateSpecies(snap.deck) then
		setArrowVisible("MergeArrowLeft", false)
		setArrowVisible("MergeArrowRight", false)
		CameraController.SetMode("MergeFocus")
		_busy = true
		task.spawn(function()
			task.wait(0.30)
			DialogueController.PlaySequence(
				"Entidade Misteriosa",
				Color3.fromRGB(76, 76, 84),
				{ "Que pena, parece que não poderemos nos divertir." },
				{ darkGradient = true, voicePitch = 0.44 }
			)
			sendAction({ action = "Leave" })
			_busy = false
			Merge3DView.Cleanup()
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

	clear3DCards()
	if not snap.completed then
		if cardA then
			_partA, _rootA = spawnCard3D("MergeSlotCardA", cardA, Vector3.new(-0.58, 3.92, 0.04))
		end
		if cardB then
			_partB, _rootB = spawnCard3D("MergeSlotCardB", cardB, Vector3.new(0.58, 3.92, 0.04))
		end
	end

	local header = Instance.new("Frame")
	header.Name = "MergeHeader"
	header.Size = UDim2.new(0.76, 0, 0, 52)
	header.Position = UDim2.new(0.5, 0, 0.025, 0)
	header.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(header, ARROW_ORANGE)
	header.BackgroundTransparency = 0.16
	header.Parent = stageContainer

	local hText = Instance.new("TextLabel")
	hText.Size = UDim2.new(0.95, 0, 0.85, 0)
	hText.Position = UDim2.fromScale(0.5, 0.5)
	hText.AnchorPoint = Vector2.new(0.5, 0.5)
	hText.BackgroundTransparency = 1
	hText.Font = ThemeConfig.Fonts.Title
	hText.TextScaled = true
	hText.TextColor3 = ARROW_YELLOW
	hText.Parent = header

	if snap.completed then
		setArrowVisible("MergeArrowLeft", false)
		setArrowVisible("MergeArrowRight", false)
		CameraController.SetMode("MergeFocus")
		hText.Text = snap.resultMessage or "Fusão concluída!"
		UIStyleUtil.CreateActionButton(stageContainer, "VOLTAR AO MAPA", UDim2.new(0, 220, 0, 44), UDim2.new(0.5, 0, 0.88, 0), {
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				Merge3DView.Cleanup()
				onExitDone()
			end,
		})
		return
	end

	setArrowVisible("MergeArrowLeft", not _pickingMode and cardA == nil)
	setArrowVisible("MergeArrowRight", not _pickingMode and cardB == nil)

	if not cardA then
		hText.Text = if _pickingMode
			then "1/2 — ESCOLHA A PRIMEIRA CARTA (PRECISA TER OUTRA DA MESMA ESPÉCIE)"
			else "ALTAR DA FUSÃO — Clique no altar (ou [S]) para posicionar 2 cartas da mesma espécie"
	elseif not cardB then
		hText.Text = if _pickingMode
			then `2/2 — ESCOLHA OUTRA CARTA DA ESPÉCIE "{string.upper(cardA.species)}" PARA FUNDIR`
			else `1/2: {cardA.name} posicionada! Clique no altar (ou [S]) para escolher outra {cardA.species}`
	end

	-- Deck pick grid overlay
	local deckSpread = Instance.new("Frame")
	deckSpread.Name = "MergeDeckSpread"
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
	spStroke.Color = ARROW_ORANGE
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

	local speciesCount: { [string]: number } = {}
	for _, c in snap.deck do
		local isSinCap = (c.rarity == "SinCapital" or c.race == "Pecado Capital" or string.sub(c.definitionId or "", 1, 4) == "Sin_")
		if not isSinCap then
			speciesCount[c.species] = (speciesCount[c.species] or 0) + 1
		end
	end

	local function executeMergeAnimation(pickedA: CardInstance, pickedB: CardInstance)
		if _busy then
			return
		end
		_busy = true
		_pickingMode = false
		deckSpread.Visible = false
		setArrowVisible("MergeArrowLeft", false)
		setArrowVisible("MergeArrowRight", false)
		CameraController.SetMode("MergeFocus")

		clear3DCards()
		_partA, _rootA = spawnCard3D("MergeSlotCardA", pickedA, Vector3.new(-0.58, 3.92, 0.04))
		_partB, _rootB = spawnCard3D("MergeSlotCardB", pickedB, Vector3.new(0.58, 3.92, 0.04))
		hText.Text = `Fundindo {pickedA.name} e {pickedB.name}...`

		-- Pre-fusion tremble + bright backlight fade-in behind both cards
		local model = ensureMergeModel()
		local padL = if model then model:FindFirstChild("MergeBackGlowL") :: BasePart? else nil
		local padR = if model then model:FindFirstChild("MergeBackGlowR") :: BasePart? else nil
		local surgeLight = if padL then padL:FindFirstChild("MergeSurgeLight") :: PointLight? else nil
		if padL then
			padL.Transparency = 0.95
			TweenService:Create(padL, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 0.05 }):Play()
		end
		if padR then
			padR.Transparency = 0.95
			TweenService:Create(padR, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 0.05 }):Play()
		end
		if surgeLight then
			surgeLight.Enabled = true
			surgeLight.Brightness = 0
			TweenService:Create(surgeLight, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Brightness = 4.2 }):Play()
		end

		local origA = if _partA then _partA.CFrame else CFrame.new(-0.58, 3.92, 0.04)
		local origB = if _partB then _partB.CFrame else CFrame.new(0.58, 3.92, 0.04)
		local tStart = os.clock()
		local duration = 0.95
		AudioController.PlaySFX("Hover", 0.55, 0.45)

		while os.clock() - tStart < duration do
			local alpha = (os.clock() - tStart) / duration
			local mag = 0.012 + alpha * 0.055
			local pullX = alpha * 0.32
			if _partA then
				_partA.CFrame = (origA + Vector3.new(pullX + (math.random() - 0.5) * mag, alpha * 0.05, (math.random() - 0.5) * mag))
					* CFrame.Angles(0, 0, math.rad((math.random() - 0.5) * 6 * alpha))
			end
			if _partB then
				_partB.CFrame = (origB + Vector3.new(-pullX + (math.random() - 0.5) * mag, alpha * 0.05, (math.random() - 0.5) * mag))
					* CFrame.Angles(0, 0, math.rad((math.random() - 0.5) * 6 * alpha))
			end
			RunService.RenderStepped:Wait()
		end

		-- Red explosion + torn paper shards + screen shake
		if padL then padL.Transparency = 1 end
		if padR then padR.Transparency = 1 end
		if surgeLight then surgeLight.Enabled = false; surgeLight.Brightness = 0 end
		if _partA then _partA:Destroy(); _partA = nil end
		if _partB then _partB:Destroy(); _partB = nil end

		playRedTearExplosionAndShake()

		local nextSnap = sendAction({ action = "MergeCards", uidA = pickedA.uid, uidB = pickedB.uid })
		task.wait(0.28)
		if nextSnap then
			local fusedCard: CardInstance? = nil
			for _, c in nextSnap.deck do
				if c.uid == pickedA.uid then
					fusedCard = c
					break
				end
			end
			if fusedCard then
				_partMerged, _rootMerged = spawnCard3D("MergeResultCard3D", fusedCard, Vector3.new(0, 3.94, 0.04))
				if _rootMerged then
					CardView.AnimateGoldUpgrade(_rootMerged)
				end
			end
			AudioController.PlaySFX("CardSelect", 1.15, 0.48)
			_busy = false
			disconnectConns()
			stageContainer:ClearAllChildren()

			local doneHeader = Instance.new("Frame")
			doneHeader.Size = UDim2.new(0.76, 0, 0, 52)
			doneHeader.Position = UDim2.new(0.5, 0, 0.025, 0)
			doneHeader.AnchorPoint = Vector2.new(0.5, 0)
			UIStyleUtil.StyleParchmentPanel(doneHeader, ARROW_ORANGE)
			doneHeader.BackgroundTransparency = 0.16
			doneHeader.Parent = stageContainer

			local doneTxt = Instance.new("TextLabel")
			doneTxt.Size = UDim2.new(0.95, 0, 0.85, 0)
			doneTxt.Position = UDim2.fromScale(0.5, 0.5)
			doneTxt.AnchorPoint = Vector2.new(0.5, 0.5)
			doneTxt.BackgroundTransparency = 1
			doneTxt.Font = ThemeConfig.Fonts.Title
			doneTxt.TextScaled = true
			doneTxt.TextColor3 = ARROW_YELLOW
			doneTxt.Text = nextSnap.resultMessage or "Fusão concluída!"
			doneTxt.Parent = doneHeader

			UIStyleUtil.CreateActionButton(stageContainer, "VOLTAR AO MAPA", UDim2.new(0, 220, 0, 44), UDim2.new(0.5, 0, 0.88, 0), {
				onClick = function()
					AudioController.PlaySFX("Confirm", 1.0, 0.4)
					Merge3DView.Cleanup()
					onExitDone()
				end,
			})
		else
			_busy = false
			Merge3DView.Render(stageContainer, snap, sendAction, onExitDone)
		end
	end

	for idx, card in snap.deck do
		local isChoosingA = (cardA == nil)
		local isSinCap = (card.rarity == "SinCapital" or card.race == "Pecado Capital" or string.sub(card.definitionId or "", 1, 4) == "Sin_")
		local eligible = if isSinCap
			then false
			elseif isChoosingA
			then ((speciesCount[card.species] or 0) >= 2)
			else (card.uid ~= _uidA and card.species == (cardA :: CardInstance).species)

		local wrapper = Instance.new("TextButton")
		wrapper.Name = `MergePickCard_{idx}`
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
			dim.BackgroundTransparency = 0.58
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
			if _busy or CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then
				return
			end
			if not eligible then
				AudioController.PlaySFX("Cancel", 0.85, 0.3)
				return
			end
			if isChoosingA then
				_uidA = card.uid
				AudioController.PlaySFX("Confirm", 1.08, 0.38)
				Merge3DView.Render(stageContainer, snap, sendAction, onExitDone)
			else
				_uidB = card.uid
				AudioController.PlaySFX("Confirm", 1.15, 0.42)
				task.spawn(function()
					executeMergeAnimation(cardA :: CardInstance, card)
				end)
			end
		end)
	end

	CameraController.SetMode(if _pickingMode then "MergeDeckPick" else "MergeFocus")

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

	UIStyleUtil.CreateActionButton(
		ctrl,
		if _pickingMode then "[W] VER ALTAR" else "[S] ABRIR BARALHO",
		UDim2.new(0, 195, 0, 42),
		UDim2.new(0, 0, 0, 0),
		{
			onClick = function()
				if _busy then return end
				_pickingMode = not _pickingMode
				Merge3DView.Render(stageContainer, snap, sendAction, onExitDone)
			end,
		}
	)

	if cardA then
		UIStyleUtil.CreateActionButton(ctrl, "TROCAR 1ª CARTA", UDim2.new(0, 165, 0, 42), UDim2.new(0, 0, 0, 0), {
			onClick = function()
				if _busy then return end
				_uidA = nil
				_uidB = nil
				_pickingMode = true
				Merge3DView.Render(stageContainer, snap, sendAction, onExitDone)
			end,
		})
	end

	_animConn = RunService.RenderStepped:Connect(function(dt: number)
		_elapsed += dt
		local model = ensureMergeModel()
		if not model or not stageContainer.Visible or _busy or _pickingMode then
			return
		end
		for _, arrowName in { "MergeArrowLeft", "MergeArrowRight" } do
			local arrow = model:FindFirstChild(arrowName)
			if arrow then
				local phase = if arrowName == "MergeArrowLeft" then 0 else 0.7
				local bobY = ARROW_BASE_Y + math.sin(_elapsed * 3.6 + phase) * 0.08
				for _, part in arrow:GetChildren() do
					if part:IsA("BasePart") then
						local off = part:GetAttribute("ArrowOffset")
						local bx = part:GetAttribute("BaseX")
						local bz = part:GetAttribute("BaseZ")
						if typeof(off) == "CFrame" and type(bx) == "number" and type(bz) == "number" then
							part.CFrame = CFrame.new(bx, bobY, bz) * off
						end
					end
				end
			end
		end
	end)

	local GamepadController = require(script.Parent.GamepadController)
	GamepadController.EnsureGroup(stageContainer)
	GamepadController.FocusFirst(stageContainer)

	_keyConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if not stageContainer.Visible or snap.completed or _busy then
			return
		end
		local kc = input.KeyCode
		if kc == Enum.KeyCode.DPadDown then kc = Enum.KeyCode.S elseif kc == Enum.KeyCode.DPadUp then kc = Enum.KeyCode.W end
		if kc == Enum.KeyCode.ButtonB and _pickingMode then
			_pickingMode = false
			Merge3DView.Render(stageContainer, snap, sendAction, onExitDone)
			return
		end
		if gameProcessed and kc ~= Enum.KeyCode.W and kc ~= Enum.KeyCode.S then
			return
		end
		if kc == Enum.KeyCode.S then
			_pickingMode = true
			Merge3DView.Render(stageContainer, snap, sendAction, onExitDone)
		elseif kc == Enum.KeyCode.W then
			_pickingMode = false
			Merge3DView.Render(stageContainer, snap, sendAction, onExitDone)
		end
	end)

	_clickConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if not stageContainer.Visible or _pickingMode or _busy then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonA and not gameProcessed then
			AudioController.PlaySFX("Confirm", 1.05, 0.35)
			_pickingMode = true
			Merge3DView.Render(stageContainer, snap, sendAction, onExitDone)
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
		if raycastAltar(pos) then
			AudioController.PlaySFX("Confirm", 1.05, 0.35)
			_pickingMode = true
			Merge3DView.Render(stageContainer, snap, sendAction, onExitDone)
		end
	end)
end

return Merge3DView