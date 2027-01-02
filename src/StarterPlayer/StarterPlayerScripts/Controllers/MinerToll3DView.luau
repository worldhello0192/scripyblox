--!strict

local Lighting = game:GetService("Lighting")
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
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot
type CardInstance = GameTypes.CardInstance

local MinerToll3DView = {}

local GREED_COLOR = ThemeConfig.SinColors.Greed
local ORANGE_NEON = Color3.fromRGB(255, 118, 28)
local GOLD_NEON = Color3.fromRGB(255, 214, 62)
local CRIMSON_EYE = Color3.fromRGB(255, 24, 34)
local DEFAULT_LIGHTING_TINT = Color3.fromRGB(240, 232, 222)
local MINE_ANCHOR = Vector3.new(0, 3.50, -0.85)

local _runToken = 0
local _busy = false
local _animConn: RBXScriptConnection? = nil
local _leftEye: Part? = nil
local _rightEye: Part? = nil
local _eyeLight: PointLight? = nil

local function isMergedCard(card: CardInstance): boolean
	return card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil
end

local function ensureMinerDiorama(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end

	local existing = room:FindFirstChild("MinerTollDiorama3D")
	if existing and existing:IsA("Model") then
		_leftEye = existing:FindFirstChild("GunslingerEyeL", true) :: Part?
		_rightEye = existing:FindFirstChild("GunslingerEyeR", true) :: Part?
		_eyeLight = existing:FindFirstChild("GunslingerEyeLight", true) :: PointLight?
		return existing
	end

	local model = Instance.new("Model")
	model.Name = "MinerTollDiorama3D"
	model.Parent = room

	local rockDark = Color3.fromRGB(46, 42, 40)
	local rockMid = Color3.fromRGB(64, 58, 54)
	local timberDark = Color3.fromRGB(54, 34, 20)
	local railIron = Color3.fromRGB(82, 86, 94)
	local goldOre = Color3.fromRGB(244, 192, 52)
	local boneTone = Color3.fromRGB(224, 212, 186)
	local hatDark = Color3.fromRGB(26, 20, 18)
	local ponchoRed = Color3.fromRGB(124, 24, 24)
	local gunSteel = Color3.fromRGB(52, 56, 62)

	local function makePart(
		name: string,
		size: Vector3,
		offsetCF: CFrame,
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
		p.CFrame = CFrame.new(MINE_ANCHOR) * offsetCF
		p.Color = color
		p.Material = mat
		p.Shape = shape or Enum.PartType.Block
		p.Transparency = 1
		p:SetAttribute("ShownTransparency", shownTr or 0)
		p:SetAttribute("BaseOffset", offsetCF)
		p.Parent = parentObj or model
		return p
	end

	-- Mine cavern bed, timber arches & iron rails extending toward player
	makePart("MineFloorSlab", Vector3.new(6.8, 0.14, 4.4), CFrame.new(0, 0.06, 0.35), rockDark, Enum.Material.Slate)
	makePart("MineWallBack", Vector3.new(7.2, 4.2, 0.48), CFrame.new(0, 2.1, -1.75), rockDark, Enum.Material.Slate)
	makePart("MineWallL", Vector3.new(0.55, 4.0, 4.4), CFrame.new(-3.2, 2.0, 0.35), rockDark, Enum.Material.Slate)
	makePart("MineWallR", Vector3.new(0.55, 4.0, 4.4), CFrame.new(3.2, 2.0, 0.35), rockDark, Enum.Material.Slate)
	makePart("MineRoof", Vector3.new(7.2, 0.45, 4.4), CFrame.new(0, 4.05, 0.35), rockDark, Enum.Material.Slate)

	for _, zPost in { -1.2, 0.25 } do
		makePart(`TimberPostL_{zPost}`, Vector3.new(0.28, 3.6, 0.28), CFrame.new(-2.15, 1.8, zPost), timberDark, Enum.Material.Wood)
		makePart(`TimberPostR_{zPost}`, Vector3.new(0.28, 3.6, 0.28), CFrame.new(2.15, 1.8, zPost), timberDark, Enum.Material.Wood)
		makePart(`TimberBeam_{zPost}`, Vector3.new(4.7, 0.30, 0.28), CFrame.new(0, 3.5, zPost), timberDark, Enum.Material.Wood)
	end

	makePart("MineRailL", Vector3.new(0.10, 0.08, 3.4), CFrame.new(-0.52, 0.16, 0.65), railIron, Enum.Material.Metal)
	makePart("MineRailR", Vector3.new(0.10, 0.08, 3.4), CFrame.new(0.52, 0.16, 0.65), railIron, Enum.Material.Metal)
	for ti = 0, 5 do
		makePart(`RailTie_{ti}`, Vector3.new(1.38, 0.06, 0.16), CFrame.new(0, 0.13, -0.8 + ti * 0.52), timberDark, Enum.Material.Wood)
	end

	-- Clusters of mine boulders studded with glowing Gold Ore veins
	local rockClusters: { { pos: Vector3, sz: Vector3, yaw: number, nuggets: { Vector3 } } } = {
		{
			pos = Vector3.new(-1.58, 0.55, -0.35),
			sz = Vector3.new(1.15, 0.95, 1.05),
			yaw = 22,
			nuggets = { Vector3.new(0.38, 0.26, 0.32), Vector3.new(-0.22, 0.42, 0.18), Vector3.new(0.45, -0.05, -0.15) },
		},
		{
			pos = Vector3.new(-2.15, 0.88, -0.95),
			sz = Vector3.new(1.25, 1.45, 1.10),
			yaw = -18,
			nuggets = { Vector3.new(0.46, 0.30, 0.36), Vector3.new(0.28, -0.22, 0.45) },
		},
		{
			pos = Vector3.new(1.62, 0.52, -0.28),
			sz = Vector3.new(1.18, 0.88, 1.08),
			yaw = -28,
			nuggets = { Vector3.new(-0.36, 0.24, 0.32), Vector3.new(0.18, 0.40, 0.16), Vector3.new(-0.44, -0.10, -0.10) },
		},
		{
			pos = Vector3.new(2.18, 0.94, -0.92),
			sz = Vector3.new(1.30, 1.50, 1.12),
			yaw = 15,
			nuggets = { Vector3.new(-0.45, 0.35, 0.36), Vector3.new(-0.25, -0.18, 0.46) },
		},
		{
			pos = Vector3.new(-1.22, 0.30, 0.52),
			sz = Vector3.new(0.68, 0.48, 0.62),
			yaw = 35,
			nuggets = { Vector3.new(0.18, 0.22, 0.18) },
		},
		{
			pos = Vector3.new(1.24, 0.28, 0.48),
			sz = Vector3.new(0.64, 0.44, 0.58),
			yaw = -40,
			nuggets = { Vector3.new(-0.18, 0.20, 0.16) },
		},
	}

	for ci, rc in rockClusters do
		makePart(`MineBoulder_{ci}`, rc.sz, CFrame.new(rc.pos) * CFrame.Angles(0, math.rad(rc.yaw), 0), if ci % 2 == 0 then rockMid else rockDark, Enum.Material.Slate)
		for ni, nOff in rc.nuggets do
			local ore = makePart(
				`GoldOre_{ci}_{ni}`,
				Vector3.new(0.24, 0.20, 0.22),
				CFrame.new(rc.pos + nOff) * CFrame.Angles(math.rad(25 * ni), math.rad(38 * ci), 0),
				goldOre,
				Enum.Material.Neon
			)
			ore.Color = goldOre
		end
	end

	-- Warm mine lantern overhead casting dramatic golden highlights
	local lantern = makePart("MineLanternGlow", Vector3.new(0.22, 0.26, 0.22), CFrame.new(0, 3.22, -0.25), Color3.fromRGB(255, 194, 86), Enum.Material.Neon)
	local lLight = Instance.new("PointLight")
	lLight.Name = "MineLanternLight"
	lLight.Color = Color3.fromRGB(255, 186, 78)
	lLight.Brightness = 1.65
	lLight.Range = 9.5
	lLight.Enabled = false
	lLight.Parent = lantern

	-- Central Skeleton Gunslinger staring directly at the player with Neon Red Eyes
	local skeleton = Instance.new("Model")
	skeleton.Name = "SkeletonGunslinger"
	skeleton.Parent = model

	-- Ribcage + Poncho + Spine + Pelvis
	makePart("SkelPelvis", Vector3.new(0.56, 0.22, 0.34), CFrame.new(0, 0.24, -0.22), boneTone, Enum.Material.SmoothPlastic, nil, 0, skeleton)
	makePart("SkelSpine", Vector3.new(0.16, 0.85, 0.16), CFrame.new(0, 0.68, -0.24), boneTone, Enum.Material.SmoothPlastic, nil, 0, skeleton)
	makePart("SkelPonchoUpper", Vector3.new(1.06, 0.56, 0.64), CFrame.new(0, 0.94, -0.20) * CFrame.Angles(math.rad(6), 0, 0), ponchoRed, Enum.Material.Fabric, nil, 0, skeleton)
	makePart("SkelPonchoFringe", Vector3.new(1.12, 0.12, 0.68), CFrame.new(0, 0.64, -0.20), Color3.fromRGB(88, 16, 16), Enum.Material.Fabric, nil, 0, skeleton)
	makePart("SkelRib1", Vector3.new(0.58, 0.08, 0.36), CFrame.new(0, 0.78, -0.18), boneTone, Enum.Material.SmoothPlastic, nil, 0, skeleton)
	makePart("SkelRib2", Vector3.new(0.52, 0.08, 0.34), CFrame.new(0, 0.62, -0.18), boneTone, Enum.Material.SmoothPlastic, nil, 0, skeleton)

	-- Head & Jaw staring forward
	makePart("SkelSkull", Vector3.new(0.46, 0.44, 0.46), CFrame.new(0, 1.46, -0.16), boneTone, Enum.Material.SmoothPlastic, Enum.PartType.Ball, 0, skeleton)
	makePart("SkelJaw", Vector3.new(0.32, 0.16, 0.28), CFrame.new(0, 1.24, -0.04), boneTone, Enum.Material.SmoothPlastic, nil, 0, skeleton)
	makePart("SkelEyeSocketL", Vector3.new(0.12, 0.11, 0.08), CFrame.new(-0.11, 1.48, 0.04), Color3.fromRGB(10, 6, 8), Enum.Material.SmoothPlastic, Enum.PartType.Ball, 0, skeleton)
	makePart("SkelEyeSocketR", Vector3.new(0.12, 0.11, 0.08), CFrame.new(0.11, 1.48, 0.04), Color3.fromRGB(10, 6, 8), Enum.Material.SmoothPlastic, Enum.PartType.Ball, 0, skeleton)

	-- Intense Neon Red glowing eyes
	local eyeL = makePart("GunslingerEyeL", Vector3.new(0.075, 0.075, 0.075), CFrame.new(-0.11, 1.48, 0.075), CRIMSON_EYE, Enum.Material.Neon, Enum.PartType.Ball, 0, skeleton)
	local eyeR = makePart("GunslingerEyeR", Vector3.new(0.075, 0.075, 0.075), CFrame.new(0.11, 1.48, 0.075), CRIMSON_EYE, Enum.Material.Neon, Enum.PartType.Ball, 0, skeleton)
	local eLight = Instance.new("PointLight")
	eLight.Name = "GunslingerEyeLight"
	eLight.Color = CRIMSON_EYE
	eLight.Brightness = 1.6
	eLight.Range = 3.5
	eLight.Enabled = false
	eLight.Parent = eyeL

	-- Wide-brimmed Outlaw / Miner Hat
	makePart("OutlawHatBrim", Vector3.new(1.06, 0.06, 1.04), CFrame.new(0, 1.68, -0.16) * CFrame.Angles(math.rad(-7), 0, math.rad(3)), hatDark, Enum.Material.Fabric, nil, 0, skeleton)
	makePart("OutlawHatCrown", Vector3.new(0.54, 0.34, 0.56), CFrame.new(0, 1.84, -0.18) * CFrame.Angles(math.rad(-7), 0, math.rad(3)), hatDark, Enum.Material.Fabric, nil, 0, skeleton)
	makePart("OutlawHatBand", Vector3.new(0.56, 0.07, 0.58), CFrame.new(0, 1.72, -0.17) * CFrame.Angles(math.rad(-7), 0, math.rad(3)), goldOre, Enum.Material.Metal, nil, 0, skeleton)

	-- Bone Left Arm resting & Right Arm raising Revolver toward the player
	makePart("SkelArmL", Vector3.new(0.12, 0.58, 0.12), CFrame.new(-0.56, 0.78, -0.12) * CFrame.Angles(0, 0, math.rad(14)), boneTone, Enum.Material.SmoothPlastic, nil, 0, skeleton)
	makePart("SkelArmR", Vector3.new(0.12, 0.54, 0.12), CFrame.new(0.54, 0.86, 0.04) * CFrame.Angles(math.rad(-68), math.rad(12), math.rad(-8)), boneTone, Enum.Material.SmoothPlastic, nil, 0, skeleton)
	makePart("RevolverGrip", Vector3.new(0.08, 0.22, 0.12), CFrame.new(0.48, 0.96, 0.34) * CFrame.Angles(math.rad(18), math.rad(10), 0), timberDark, Enum.Material.Wood, nil, 0, skeleton)
	makePart("RevolverCylinder", Vector3.new(0.12, 0.12, 0.18), CFrame.new(0.46, 1.07, 0.42) * CFrame.Angles(0, math.rad(10), 0), gunSteel, Enum.Material.Metal, nil, 0, skeleton)
	makePart("RevolverBarrel", Vector3.new(0.07, 0.08, 0.48), CFrame.new(0.42, 1.09, 0.68) * CFrame.Angles(0, math.rad(10), 0), gunSteel, Enum.Material.Metal, nil, 0, skeleton)

	_leftEye = eyeL
	_rightEye = eyeR
	_eyeLight = eLight
	return model
end

function MinerToll3DView.SetDioramaVisible(visible: boolean)
	local model = ensureMinerDiorama()
	if not model then
		return
	end

	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local shownTr = desc:GetAttribute("ShownTransparency")
			local t = if type(shownTr) == "number" then shownTr else 0
			desc.Transparency = if visible then t else 1
		elseif desc:IsA("PointLight") then
			desc.Enabled = visible
		end
	end

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		local tint = if visible then Color3.fromRGB(204, 174, 132) else DEFAULT_LIGHTING_TINT
		TweenService:Create(cc, TweenInfo.new(0.45), { TintColor = tint }):Play()
	end
end

local function spawnRedSpores(parentLayer: Frame, originX: number, originY: number, count: number)
	for i = 1, count do
		local spore = Instance.new("Frame")
		local sz = math.random(5, 11)
		local startX = originX + (math.random() - 0.5) * 0.16
		local startY = originY + (math.random() - 0.5) * 0.10
		spore.Size = UDim2.fromOffset(sz, sz)
		spore.Position = UDim2.fromScale(startX, startY)
		spore.AnchorPoint = Vector2.new(0.5, 0.5)
		spore.BackgroundColor3 = if i % 3 == 0 then Color3.fromRGB(255, 68, 42) else Color3.fromRGB(232, 26, 36)
		spore.BackgroundTransparency = 0.08
		spore.BorderSizePixel = 0
		spore.ZIndex = 22
		spore.Parent = parentLayer
		Instance.new("UICorner", spore).CornerRadius = UDim.new(1, 0)

		local driftX = (math.random() - 0.5) * 0.14
		local driftY = -math.random(12, 26) / 100
		local dur = 0.85 + math.random() * 0.65
		TweenService:Create(spore, TweenInfo.new(dur, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
			Position = UDim2.fromScale(startX + driftX, startY + driftY),
			Size = UDim2.fromOffset(2, 2),
			BackgroundTransparency = 1,
		}):Play()
		task.delay(dur + 0.05, function()
			if spore.Parent then
				spore:Destroy()
			end
		end)
	end
end

local function disconnectConns()
	if _animConn then
		_animConn:Disconnect()
		_animConn = nil
	end
end

function MinerToll3DView.Cleanup()
	_runToken += 1
	disconnectConns()
	_busy = false
	DialogueController.SetRestingTint(nil)
	MinerToll3DView.SetDioramaVisible(false)
end

function MinerToll3DView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	MinerToll3DView.Cleanup()
	_runToken += 1
	local token = _runToken
	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	_busy = false

	CameraController.SetMode("MinerTollFocus")
	MinerToll3DView.SetDioramaVisible(true)
	DialogueController.SetRestingTint(GREED_COLOR)

	local model = ensureMinerDiorama()

	local root = Instance.new("Frame")
	root.Name = "MinerTollOverlay"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.ZIndex = 5
	root.Parent = stageContainer

	local fxLayer = Instance.new("Frame")
	fxLayer.Name = "MinerTollFXLayer"
	fxLayer.Size = UDim2.fromScale(1, 1)
	fxLayer.BackgroundTransparency = 1
	fxLayer.ZIndex = 14
	fxLayer.Parent = root

	local tollAmount = snap.minerTollAmount or math.max(1, math.floor(snap.gold * 0.85))
	local canAfford = snap.gold >= tollAmount and tollAmount > 0

	-- Choice panel at bottom center facing the skeleton gunslinger
	local choicePanel = Instance.new("Frame")
	choicePanel.Name = "MinerTollChoicePanel"
	choicePanel.Size = UDim2.fromOffset(470, 152)
	choicePanel.Position = UDim2.new(0.5, 0, 0.80, 0)
	choicePanel.AnchorPoint = Vector2.new(0.5, 0.5)
	choicePanel.BackgroundColor3 = Color3.fromRGB(16, 12, 10)
	choicePanel.BackgroundTransparency = 0.12
	choicePanel.BorderSizePixel = 0
	choicePanel.Visible = false
	choicePanel.ZIndex = 10
	choicePanel.Parent = root
	Instance.new("UICorner", choicePanel).CornerRadius = UDim.new(0, 8)
	local pStroke = Instance.new("UIStroke")
	pStroke.Color = GREED_COLOR
	pStroke.Thickness = 2
	pStroke.Parent = choicePanel

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(0.94, 0, 0, 26)
	titleLbl.Position = UDim2.new(0.5, 0, 0, 12)
	titleLbl.AnchorPoint = Vector2.new(0.5, 0)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = ThemeConfig.Fonts.Title
	titleLbl.Text = "O PEDÁGIO DO MINEIRO"
	titleLbl.TextColor3 = GREED_COLOR
	titleLbl.TextScaled = true
	titleLbl.ZIndex = 11
	titleLbl.Parent = choicePanel

	local infoLbl = Instance.new("TextLabel")
	infoLbl.Size = UDim2.new(0.94, 0, 0, 32)
	infoLbl.Position = UDim2.new(0.5, 0, 0, 42)
	infoLbl.AnchorPoint = Vector2.new(0.5, 0)
	infoLbl.BackgroundTransparency = 1
	infoLbl.Font = ThemeConfig.Fonts.Body
	infoLbl.Text = `Pedágio exigido: {tollAmount} ouros   |   Seu ouro: {snap.gold}`
	infoLbl.TextColor3 = if canAfford then ThemeConfig.Colors.BoneWhite else Color3.fromRGB(244, 118, 98)
	infoLbl.TextScaled = true
	infoLbl.ZIndex = 11
	infoLbl.Parent = choicePanel

	local payLabel = if canAfford then `PAGAR PEDÁGIO ({tollAmount})` else `OURO INSUFICIENTE ({tollAmount})`
	local payBtn = UIStyleUtil.CreateActionButton(choicePanel, payLabel, UDim2.fromOffset(206, 44), UDim2.new(0.27, 0, 0.77, 0), {
		onClick = function()
			if _busy or token ~= _runToken or not canAfford then
				return
			end
			_busy = true
			choicePanel.Visible = false
			local res = sendAction({ action = "PayToll" })
			if token ~= _runToken then return end
			AudioController.PlaySFX("Confirm", 1.18, 0.45)

			DialogueController.PlaySequence("A Avareza", GREED_COLOR, {
				if res and res.resultMessage then res.resultMessage else "Ouro compra passagem... por enquanto.",
			}, {
				voicePitch = 0.72,
			})
			if token ~= _runToken then return end
			MinerToll3DView.Cleanup()
			onExitDone()
		end,
		onHover = function()
			if canAfford then
				AudioController.PlaySFX("Hover", 1.05, 0.16)
			end
		end,
	})
	payBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	payBtn.ZIndex = 12
	if not canAfford then
		payBtn.AutoButtonColor = false
		payBtn.BackgroundColor3 = Color3.fromRGB(26, 20, 20)
		payBtn.TextColor3 = Color3.fromRGB(130, 110, 108)
	end

	local refuseBtn = UIStyleUtil.CreateActionButton(choicePanel, "RECUSAR PAGAMENTO", UDim2.fromOffset(206, 44), UDim2.new(0.73, 0, 0.77, 0), {
		onClick = function()
			if _busy or token ~= _runToken then
				return
			end
			_busy = true
			choicePanel.Visible = false

			task.spawn(function()
				local res = sendAction({ action = "RefuseToll" })
				if token ~= _runToken then return end
				if not res or not res.cursedCardUid then
					DialogueController.PlaySequence("A Avareza", GREED_COLOR, {
						if res and res.resultMessage then res.resultMessage else "Não há cartas elegíveis para cobrar o pedágio.",
					}, {
						voicePitch = 0.72,
					})
					if token ~= _runToken then return end
					MinerToll3DView.Cleanup()
					onExitDone()
					return
				end

				local cursedCard: CardInstance? = nil
				for _, c in res.deck do
					if c.uid == res.cursedCardUid then
						cursedCard = c
						break
					end
				end
				if not cursedCard then
					MinerToll3DView.Cleanup()
					onExitDone()
					return
				end

				if _eyeLight then
					_eyeLight.Brightness = 3.2
					_eyeLight.Range = 5.0
				end
				AudioController.PlaySFX("Hit", 0.55, 0.45)

				DialogueController.PlaySequence("A Avareza", GREED_COLOR, {
					"Não quer pagar com ouro? Então o mineiro cobrará diretamente de uma das suas cartas mais fiéis!",
				}, {
					voicePitch = 0.72,
				})
				if token ~= _runToken then return end

				-- Pre-curse visual snapshot (strip final Pedágio and show cost - 1 before gradual reveal)
				local preSigils: { string } = {}
				local strippedPedagio = false
				for _, s in cursedCard.sigils do
					if s == "Pedágio" and not strippedPedagio then
						strippedPedagio = true
					else
						table.insert(preSigils, s)
					end
				end
				local preCost = math.max(0, cursedCard.cost - 1)
				local preResource = if preCost == 0 and cursedCard.resourceType == "Bones" then "Free" else cursedCard.resourceType

				local cardWrap = Instance.new("Frame")
				cardWrap.Size = UDim2.fromOffset(188, 268)
				cardWrap.Position = UDim2.new(0.5, 0, 1.26, 0)
				cardWrap.AnchorPoint = Vector2.new(0.5, 0.5)
				cardWrap.BackgroundTransparency = 1
				cardWrap.ZIndex = 16
				cardWrap.Parent = fxLayer

				local cardSc = Instance.new("UIScale")
				cardSc.Scale = 0.88
				cardSc.Parent = cardWrap

				-- Neon Orange-to-Golden Gradient aura behind the card
				local neonAura = Instance.new("Frame")
				neonAura.Size = UDim2.fromScale(1.16, 1.13)
				neonAura.Position = UDim2.fromScale(0.5, 0.5)
				neonAura.AnchorPoint = Vector2.new(0.5, 0.5)
				neonAura.BackgroundColor3 = ORANGE_NEON
				neonAura.BackgroundTransparency = 1
				neonAura.BorderSizePixel = 0
				neonAura.ZIndex = 15
				neonAura.Parent = cardWrap
				Instance.new("UICorner", neonAura).CornerRadius = UDim.new(0, 12)

				local auraGrad = Instance.new("UIGradient")
				auraGrad.Rotation = 90
				auraGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, GOLD_NEON),
					ColorSequenceKeypoint.new(0.5, ORANGE_NEON),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(224, 58, 20)),
				})
				auraGrad.Parent = neonAura

				local auraStroke = Instance.new("UIStroke")
				auraStroke.Color = ORANGE_NEON
				auraStroke.Thickness = 4
				auraStroke.Transparency = 1
				auraStroke.Parent = neonAura

				local cView = CardView.Create(cardWrap, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
				cView.setData({
					name = cursedCard.name,
					species = cursedCard.species,
					race = cursedCard.race,
					illustrationId = cursedCard.illustrationId,
					attack = cursedCard.attack,
					health = cursedCard.maxHealth,
					cost = preCost,
					resourceType = preResource,
					sigils = preSigils,
					isMerged = isMergedCard(cursedCard),
				})

				-- 1) Card rises smoothly from deck to center
				AudioController.PlaySFX("CardSelect", 0.92, 0.4)
				TweenService:Create(cardSc, TweenInfo.new(0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
					Scale = 1.04,
				}):Play()
				local riseTween = TweenService:Create(cardWrap, TweenInfo.new(0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
					Position = UDim2.new(0.5, 0, 0.44, 0),
				})
				riseTween:Play()
				riseTween.Completed:Wait()
				if token ~= _runToken then return end

				-- 2) Orange-to-gold neon glow + red spores rising above card + Camera Zoom + intensifying tremble
				TweenService:Create(neonAura, TweenInfo.new(0.55), { BackgroundTransparency = 0.34 }):Play()
				TweenService:Create(auraStroke, TweenInfo.new(0.55), { Transparency = 0.08 }):Play()
				CameraController.SetMode("MinerTollZoom")

				local centerPos = UDim2.new(0.5, 0, 0.44, 0)
				local curseStart = os.clock()
				local nextSporeT = 0.0
				while os.clock() - curseStart < 1.35 do
					if token ~= _runToken then return end
					local u = math.clamp((os.clock() - curseStart) / 1.35, 0, 1)
					local amp = 3 + u * 11
					cardWrap.Position = UDim2.new(centerPos.X.Scale, math.random(-math.floor(amp), math.floor(amp)), centerPos.Y.Scale, math.random(-math.floor(amp * 0.65), math.floor(amp * 0.65)))
					cardWrap.Rotation = math.random(-math.floor(2 + u * 6), math.floor(2 + u * 6))
					cardSc.Scale = 1.04 + u * 0.14
					if os.clock() >= nextSporeT then
						nextSporeT = os.clock() + 0.16
						spawnRedSpores(fxLayer, 0.5, 0.36, 7)
					end
					RunService.RenderStepped:Wait()
				end

				cardWrap.Position = centerPos
				cardWrap.Rotation = 0
				if token ~= _runToken then return end

				-- 3) Heavy camera shake + return camera to standard MinerTollFocus
				CameraController.Shake(0.45, 0.55)
				AudioController.PlaySFX("Hit", 0.58, 0.6)
				spawnRedSpores(fxLayer, 0.5, 0.44, 24)
				CameraController.SetMode("MinerTollFocus")
				TweenService:Create(cardSc, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					Scale = 1.04,
				}):Play()

				-- 4) Gradually reveal Pedágio sigil & updated +1 cost on the card
				cView.setData({
					name = cursedCard.name,
					species = cursedCard.species,
					race = cursedCard.race,
					illustrationId = cursedCard.illustrationId,
					attack = cursedCard.attack,
					health = cursedCard.maxHealth,
					cost = cursedCard.cost,
					resourceType = cursedCard.resourceType,
					sigils = cursedCard.sigils,
					isMerged = isMergedCard(cursedCard),
				})
				local sigRow = cView.root:FindFirstChild("SigilsRow")
				if sigRow then
					for _, badge in sigRow:GetChildren() do
						if badge:IsA("TextButton") then
							local bSc = badge:FindFirstChildOfClass("UIScale") or Instance.new("UIScale", badge)
							bSc.Scale = 0.05
							TweenService:Create(bSc, TweenInfo.new(0.65, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
								Scale = 1.15,
							}):Play()
							task.delay(0.68, function()
								if bSc.Parent then
									TweenService:Create(bSc, TweenInfo.new(0.25), { Scale = 1.0 }):Play()
								end
							end)
						end
					end
				end

				TweenService:Create(neonAura, TweenInfo.new(0.65), { BackgroundTransparency = 0.85 }):Play()
				TweenService:Create(auraStroke, TweenInfo.new(0.65), { Transparency = 0.55 }):Play()
				task.wait(0.85)
				if token ~= _runToken then return end

				DialogueController.PlaySequence("A Avareza", GREED_COLOR, {
					`{cursedCard.name} agora carrega o selo Pedágio (+1 de custo). Quem recusa pagar em ouro, paga no sangue e nos ossos.`,
				}, {
					voicePitch = 0.72,
				})
				if token ~= _runToken then return end

				AudioController.PlaySFX("CardSelect", 0.76, 0.38)
				local retTween = TweenService:Create(cardWrap, TweenInfo.new(0.62, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
					Position = UDim2.new(0.5, 0, 1.32, 0),
				})
				retTween:Play()
				retTween.Completed:Wait()
				if token ~= _runToken then return end

				MinerToll3DView.Cleanup()
				onExitDone()
			end)
		end,
		onHover = function()
			AudioController.PlaySFX("Hover", 0.85, 0.2)
		end,
	})
	refuseBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	refuseBtn.ZIndex = 12

	-- Live subtle tracking & ominous red eye flare while staring at player
	local tElapsed = 0
	_animConn = RunService.RenderStepped:Connect(function(dt: number)
		tElapsed += dt
		if _eyeLight then
			local baseB = if _busy then 2.4 else 1.55
			_eyeLight.Brightness = baseB + math.sin(tElapsed * 4.5) * 0.22
		end
		if _leftEye and _rightEye and model then
			local mp = UserInputService:GetMouseLocation()
			local vp = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
			local nx = math.clamp((mp.X / math.max(1, vp.X) - 0.5) * 0.036, -0.02, 0.02)
			local ny = math.clamp(-(mp.Y / math.max(1, vp.Y) - 0.5) * 0.024, -0.015, 0.015)
			local lOff = _leftEye:GetAttribute("BaseOffset")
			local rOff = _rightEye:GetAttribute("BaseOffset")
			if typeof(lOff) == "CFrame" then
				_leftEye.CFrame = CFrame.new(MINE_ANCHOR) * lOff * CFrame.new(nx, ny, 0)
			end
			if typeof(rOff) == "CFrame" then
				_rightEye.CFrame = CFrame.new(MINE_ANCHOR) * rOff * CFrame.new(nx, ny, 0)
			end
		end
	end)

	-- Opening dialogue
	task.spawn(function()
		task.wait(0.35)
		if token ~= _runToken then return end
		DialogueController.PlaySequence("A Avareza", GREED_COLOR, {
			"Nenhum viajante atravessa estas galerias sem deixar algo para trás.",
			`O pistoleiro da mina exige {tollAmount} ouros de pedágio. Pague... ou veja sua criatura mais fiel pagar por você.`,
		}, {
			voicePitch = 0.72,
		})
		if token ~= _runToken then return end
		choicePanel.Visible = true
		local GamepadController = require(script.Parent.GamepadController)
		GamepadController.EnsureGroup(choicePanel)
		GamepadController.FocusFirst(choicePanel, if canAfford then payBtn else refuseBtn)
	end)
end

return MinerToll3DView
