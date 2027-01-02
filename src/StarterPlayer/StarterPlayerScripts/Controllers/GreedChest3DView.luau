--!strict

local GuiService = game:GetService("GuiService")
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
local GamepadController = require(script.Parent.GamepadController)
local SeloJournalController = require(script.Parent.SeloJournalController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot
type CardInstance = GameTypes.CardInstance

local GreedChest3DView = {}

local GREED_COLOR = ThemeConfig.SinColors.Greed
local DEFAULT_LIGHTING_TINT = Color3.fromRGB(240, 232, 222)
local CHEST_BASE_POS = Vector3.new(0, 3.50, -0.28)
local HINGE_OFFSET = CFrame.new(0, 0.72, -0.56)

local _runToken = 0
local _busy = false
local _canClickChest = false
local _lidPivotAngle = 0
local _chestHopY = 0
local _chestRockDeg = 0
local _keyActive = false
local _padlockDetached = false
local _chestSigilProvider: (() -> { string })? = nil
local _clickConn: RBXScriptConnection? = nil
local _animConn: RBXScriptConnection? = nil

local function isMergedCard(card: CardInstance): boolean
	return card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil
end

local function isRareCard(card: CardInstance): boolean
	return card.rarity == "Rare" or card.race == "Rara" or (card.race :: any) == "Raro"
end

local function isEligibleChestOffering(card: CardInstance): boolean
	local isSinCap = (card.rarity == "SinCapital" or card.race == "Pecado Capital" or string.sub(card.definitionId or "", 1, 4) == "Sin_")
	local isStone = (card.definitionId == "Stone" or card.definitionId == "GreedStone" or card.definitionId == "MineStone" or card.species == "Pedra")
	local isSquirrel = (card.definitionId == "Squirrel" or card.definitionId == "CopySquirrel" or card.species == "Esquilo")
	local isRare = isRareCard(card)
	local hasValue = (card.resourceType == "Blood" or card.resourceType == "Bones" or card.resourceType == "Gold") and card.cost >= 1
	return not isSinCap and not isStone and not isSquirrel and not isRare and hasValue
end

local function ensureChestModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end

	local existing = room:FindFirstChild("GreedChestDiorama3D")
	if existing and existing:IsA("Model") then
		return existing
	end

	local model = Instance.new("Model")
	model.Name = "GreedChestDiorama3D"
	model.Parent = room

	local woodDark = Color3.fromRGB(52, 30, 18)
	local woodMid = Color3.fromRGB(76, 44, 24)
	local ironDark = Color3.fromRGB(36, 36, 42)
	local goldBrass = Color3.fromRGB(224, 178, 58)
	local goldGlow = Color3.fromRGB(255, 224, 88)

	local function makePart(
		name: string,
		size: Vector3,
		offsetCF: CFrame,
		color: Color3,
		mat: Enum.Material,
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
		p.CFrame = CFrame.new(CHEST_BASE_POS) * offsetCF
		p.Color = color
		p.Material = mat
		p.Transparency = 1
		p:SetAttribute("ShownTransparency", shownTr or 0)
		p:SetAttribute("LocalOffset", offsetCF)
		p.Parent = parentObj or model
		return p
	end

	local bodyGroup = Instance.new("Model")
	bodyGroup.Name = "ChestBodyGroup"
	bodyGroup.Parent = model

	-- Main chest box + dark interior cavity + golden treasure glow
	makePart("ChestBase", Vector3.new(1.76, 0.72, 1.12), CFrame.new(0, 0.36, 0), woodDark, Enum.Material.Wood, 0, bodyGroup)
	makePart("ChestVoid", Vector3.new(1.52, 0.14, 0.90), CFrame.new(0, 0.68, 0), Color3.fromRGB(16, 12, 10), Enum.Material.SmoothPlastic, 0, bodyGroup)
	local innerGlow = makePart("ChestInnerTreasure", Vector3.new(1.42, 0.12, 0.80), CFrame.new(0, 0.64, 0), goldGlow, Enum.Material.Neon, 1, bodyGroup)
	local innerLight = Instance.new("PointLight")
	innerLight.Name = "ChestTreasureLight"
	innerLight.Color = goldGlow
	innerLight.Brightness = 0
	innerLight.Range = 5.5
	innerLight.Enabled = false
	innerLight.Parent = innerGlow

	-- Iron & Brass reinforcement straps
	for _, xOff in { -0.78, -0.34, 0.34, 0.78 } do
		makePart(`Strap_{xOff}`, Vector3.new(0.11, 0.75, 1.16), CFrame.new(xOff, 0.37, 0), ironDark, Enum.Material.Metal, 0, bodyGroup)
	end
	local frontBand = makePart("RimBandFront", Vector3.new(1.80, 0.09, 0.08), CFrame.new(0, 0.68, 0.56), goldBrass, Enum.Material.Metal, 0, bodyGroup)
	local frontLight = Instance.new("PointLight")
	frontLight.Name = "ChestShowcaseLight"
	frontLight.Color = Color3.fromRGB(255, 206, 118)
	frontLight.Brightness = 1.45
	frontLight.Range = 6.5
	frontLight.Enabled = false
	frontLight.Parent = frontBand
	makePart("LockPlate", Vector3.new(0.32, 0.38, 0.08), CFrame.new(0, 0.56, 0.58), goldBrass, Enum.Material.Metal, 0, bodyGroup)

	-- Detachable Padlock (front center)
	local padlock = Instance.new("Model")
	padlock.Name = "ChestPadlock"
	padlock.Parent = model
	makePart("PadlockBody", Vector3.new(0.24, 0.24, 0.10), CFrame.new(0, 0.42, 0.64), goldBrass, Enum.Material.Metal, 0, padlock)
	makePart("PadlockShackle", Vector3.new(0.16, 0.14, 0.06), CFrame.new(0, 0.57, 0.64), ironDark, Enum.Material.Metal, 0, padlock)
	makePart("PadlockKeyhole", Vector3.new(0.05, 0.10, 0.03), CFrame.new(0, 0.41, 0.69), Color3.fromRGB(12, 10, 12), Enum.Material.SmoothPlastic, 0, padlock)

	-- Hinged Chest Lid (rotates around rear rim HINGE_OFFSET)
	local lidGroup = Instance.new("Model")
	lidGroup.Name = "ChestLidGroup"
	lidGroup.Parent = model
	local function makeLidPart(name: string, size: Vector3, relFromHinge: CFrame, color: Color3, mat: Enum.Material)
		local p = makePart(name, size, HINGE_OFFSET * relFromHinge, color, mat, 0, lidGroup)
		p:SetAttribute("HingeOffset", relFromHinge)
		return p
	end
	makeLidPart("LidLower", Vector3.new(1.78, 0.24, 1.14), CFrame.new(0, 0.12, 0.56), woodMid, Enum.Material.Wood)
	makeLidPart("LidTopArch", Vector3.new(1.72, 0.18, 0.86), CFrame.new(0, 0.30, 0.56), woodDark, Enum.Material.Wood)
	makeLidPart("LidCrown", Vector3.new(1.66, 0.10, 0.54), CFrame.new(0, 0.41, 0.56), woodMid, Enum.Material.Wood)
	for _, xOff in { -0.78, -0.34, 0.34, 0.78 } do
		makeLidPart(`LidStrap_{xOff}`, Vector3.new(0.11, 0.34, 1.17), CFrame.new(xOff, 0.18, 0.56), ironDark, Enum.Material.Metal)
	end
	makeLidPart("LidGoldClasp", Vector3.new(0.28, 0.16, 0.08), CFrame.new(0, 0.08, 1.14), goldBrass, Enum.Material.Metal)

	-- Click hitbox covering chest
	makePart("GreedChestClickHit", Vector3.new(2.05, 1.35, 1.45), CFrame.new(0, 0.62, 0), goldBrass, Enum.Material.SmoothPlastic, 1, bodyGroup)

	-- Flying 3D Golden Key (hidden until revealed from torn card)
	local keyGroup = Instance.new("Model")
	keyGroup.Name = "FlyingGoldenKey3D"
	keyGroup.Parent = model
	local kBow = makePart("KeyBow", Vector3.new(0.18, 0.18, 0.05), CFrame.new(0, 0.90, 1.35), goldGlow, Enum.Material.Neon, 1, keyGroup)
	kBow.Shape = Enum.PartType.Cylinder
	makePart("KeyShaft", Vector3.new(0.06, 0.06, 0.34), CFrame.new(0, 0.90, 1.14), goldBrass, Enum.Material.Metal, 1, keyGroup)
	makePart("KeyTooth1", Vector3.new(0.04, 0.09, 0.05), CFrame.new(0, 0.85, 1.00), goldBrass, Enum.Material.Metal, 1, keyGroup)
	makePart("KeyTooth2", Vector3.new(0.04, 0.07, 0.04), CFrame.new(0, 0.86, 1.07), goldBrass, Enum.Material.Metal, 1, keyGroup)

	return model
end

local function applyChestTransforms(model: Model)
	local rootCF = CFrame.new(CHEST_BASE_POS + Vector3.new(0, _chestHopY, 0)) * CFrame.Angles(0, 0, math.rad(_chestRockDeg))

	local bodyGroup = model:FindFirstChild("ChestBodyGroup")
	if bodyGroup then
		for _, p in bodyGroup:GetChildren() do
			if p:IsA("BasePart") then
				local off = p:GetAttribute("LocalOffset")
				if typeof(off) == "CFrame" then
					p.CFrame = rootCF * off
				end
			end
		end
	end

	local lidGroup = model:FindFirstChild("ChestLidGroup")
	if lidGroup then
		local hingeCF = rootCF * HINGE_OFFSET * CFrame.Angles(math.rad(-_lidPivotAngle), 0, 0)
		for _, p in lidGroup:GetChildren() do
			if p:IsA("BasePart") then
				local rel = p:GetAttribute("HingeOffset")
				if typeof(rel) == "CFrame" then
					p.CFrame = hingeCF * rel
				end
			end
		end
	end

	if not _padlockDetached then
		local padlock = model:FindFirstChild("ChestPadlock")
		if padlock then
			for _, p in padlock:GetChildren() do
				if p:IsA("BasePart") then
					local off = p:GetAttribute("LocalOffset")
					if typeof(off) == "CFrame" then
						p.CFrame = rootCF * off
					end
				end
			end
		end
	end
end

function GreedChest3DView.SetDioramaVisible(visible: boolean)
	local model = ensureChestModel()
	if not model then
		return
	end

	if not visible then
		_keyActive = false
	end

	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			if desc.Parent and desc.Parent.Name == "FlyingGoldenKey3D" then
				desc.Transparency = 1
			elseif desc.Name == "ChestInnerTreasure" then
				desc.Transparency = 1
			else
				local shownTr = desc:GetAttribute("ShownTransparency")
				local t = if type(shownTr) == "number" then shownTr else 0
				desc.Transparency = if visible then t else 1
			end
			if desc.Name == "GreedChestClickHit" then
				desc.CanQuery = visible
			end
		elseif desc:IsA("PointLight") then
			desc.Enabled = if desc.Name == "ChestShowcaseLight" then visible else false
		end
	end

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		local tint = if visible then Color3.fromRGB(205, 182, 138) else DEFAULT_LIGHTING_TINT
		TweenService:Create(cc, TweenInfo.new(0.45), { TintColor = tint }):Play()
	end
end

local function raycastChestClick(screenPos: Vector2): boolean
	local model = ensureChestModel()
	local cam = Workspace.CurrentCamera
	if not model or not cam then
		return false
	end
	local targets: { Instance } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and (d.Name == "GreedChestClickHit" or d.Name == "ChestBase" or d.Name == "LidLower" or d.Name == "PadlockBody") then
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

local function spawnDustBurst(parentLayer: Frame, cx: number, cy: number, count: number?)
	local n = count or 18
	for i = 1, n do
		local ang = ((i - 1) / n) * math.pi * 2 + (math.random() - 0.5) * 0.45
		local dist = math.random(45, 145)
		local sz = math.random(8, 22)
		local puff = Instance.new("Frame")
		puff.Size = UDim2.fromOffset(sz, sz)
		puff.Position = UDim2.fromScale(cx, cy)
		puff.AnchorPoint = Vector2.new(0.5, 0.5)
		puff.BackgroundColor3 = if i % 3 == 0 then Color3.fromRGB(218, 186, 118) else Color3.fromRGB(142, 126, 102)
		puff.BackgroundTransparency = 0.25
		puff.BorderSizePixel = 0
		puff.ZIndex = 12
		puff.Parent = parentLayer
		Instance.new("UICorner", puff).CornerRadius = UDim.new(1, 0)

		local dx = math.cos(ang) * dist
		local dy = math.sin(ang) * dist * 0.45 - math.random(8, 28)
		local dur = 0.48 + math.random() * 0.35
		TweenService:Create(puff, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(cx, math.floor(dx + 0.5), cy, math.floor(dy + 0.5)),
			Size = UDim2.fromOffset(sz + 14, sz + 14),
			BackgroundTransparency = 1,
		}):Play()
		task.delay(dur + 0.05, function()
			if puff.Parent then
				puff:Destroy()
			end
		end)
	end
end

local function spawnPaperAndGoldBurst(parentLayer: Frame, cx: number, cy: number, burstCount: number, neonIntensity: number)
	for i = 1, burstCount do
		local ang = ((i - 1) / burstCount) * math.pi * 2 + (math.random() - 0.5) * 0.5
		local dist = math.random(48, math.floor(110 + neonIntensity * 120))
		local w = math.random(6, 16)
		local h = math.random(4, 12)
		local shred = Instance.new("Frame")
		shred.Size = UDim2.fromOffset(w, h)
		shred.Position = UDim2.fromScale(cx, cy)
		shred.AnchorPoint = Vector2.new(0.5, 0.5)
		shred.Rotation = math.random(0, 359)
		if i % 3 == 0 or neonIntensity > 0.75 then
			shred.BackgroundColor3 = Color3.fromRGB(255, 224, 68)
		else
			shred.BackgroundColor3 = Color3.fromRGB(206, 174, 128)
		end
		shred.BackgroundTransparency = 0.05
		shred.BorderSizePixel = 0
		shred.ZIndex = 18
		shred.Parent = parentLayer

		local dx = math.cos(ang) * dist
		local dy = math.sin(ang) * dist
		local dur = 0.42 + math.random() * 0.35
		TweenService:Create(shred, TweenInfo.new(dur, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
			Position = UDim2.new(cx, math.floor(dx + 0.5), cy, math.floor(dy + 0.5)),
			Rotation = shred.Rotation + math.random(-180, 180),
			BackgroundTransparency = 1,
		}):Play()
		task.delay(dur + 0.05, function()
			if shred.Parent then
				shred:Destroy()
			end
		end)
	end
end

local function build2DGoldenKey(parent: Instance): Frame
	local keyRoot = Instance.new("Frame")
	keyRoot.Name = "RevealedGoldenKey2D"
	keyRoot.Size = UDim2.fromOffset(120, 62)
	keyRoot.Position = UDim2.fromScale(0.5, 0.43)
	keyRoot.AnchorPoint = Vector2.new(0.5, 0.5)
	keyRoot.BackgroundTransparency = 1
	keyRoot.ZIndex = 20
	keyRoot.Parent = parent

	local glowAura = Instance.new("Frame")
	glowAura.Size = UDim2.fromOffset(118, 74)
	glowAura.Position = UDim2.fromScale(0.5, 0.5)
	glowAura.AnchorPoint = Vector2.new(0.5, 0.5)
	glowAura.BackgroundColor3 = Color3.fromRGB(255, 220, 66)
	glowAura.BackgroundTransparency = 0.58
	glowAura.BorderSizePixel = 0
	glowAura.ZIndex = 19
	glowAura.Parent = keyRoot
	Instance.new("UICorner", glowAura).CornerRadius = UDim.new(1, 0)

	local ring = Instance.new("Frame")
	ring.Size = UDim2.fromOffset(36, 36)
	ring.Position = UDim2.fromOffset(14, 13)
	ring.BackgroundColor3 = Color3.fromRGB(255, 212, 62)
	ring.BorderSizePixel = 0
	ring.ZIndex = 21
	ring.Parent = keyRoot
	Instance.new("UICorner", ring).CornerRadius = UDim.new(1, 0)
	local rHole = Instance.new("Frame")
	rHole.Size = UDim2.fromOffset(14, 14)
	rHole.Position = UDim2.fromScale(0.5, 0.5)
	rHole.AnchorPoint = Vector2.new(0.5, 0.5)
	rHole.BackgroundColor3 = Color3.fromRGB(32, 24, 14)
	rHole.ZIndex = 22
	rHole.Parent = ring
	Instance.new("UICorner", rHole).CornerRadius = UDim.new(1, 0)

	local shaft = Instance.new("Frame")
	shaft.Size = UDim2.fromOffset(58, 10)
	shaft.Position = UDim2.fromOffset(46, 26)
	shaft.BackgroundColor3 = Color3.fromRGB(255, 224, 92)
	shaft.BorderSizePixel = 0
	shaft.ZIndex = 21
	shaft.Parent = keyRoot
	Instance.new("UICorner", shaft).CornerRadius = UDim.new(0, 3)

	local toothA = Instance.new("Frame")
	toothA.Size = UDim2.fromOffset(9, 14)
	toothA.Position = UDim2.fromOffset(82, 34)
	toothA.BackgroundColor3 = Color3.fromRGB(242, 186, 48)
	toothA.BorderSizePixel = 0
	toothA.ZIndex = 21
	toothA.Parent = keyRoot

	local toothB = Instance.new("Frame")
	toothB.Size = UDim2.fromOffset(8, 10)
	toothB.Position = UDim2.fromOffset(95, 34)
	toothB.BackgroundColor3 = Color3.fromRGB(242, 186, 48)
	toothB.BorderSizePixel = 0
	toothB.ZIndex = 21
	toothB.Parent = keyRoot

	return keyRoot
end

local function disconnectConns()
	if _clickConn then _clickConn:Disconnect(); _clickConn = nil end
	if _animConn then _animConn:Disconnect(); _animConn = nil end
end

function GreedChest3DView.Cleanup()
	_runToken += 1
	disconnectConns()
	_busy = false
	_canClickChest = false
	_lidPivotAngle = 0
	_chestHopY = 0
	_chestRockDeg = 0
	_keyActive = false
	_padlockDetached = false
	if _chestSigilProvider then
		GamepadController.ClearExternalSigilsProvider(_chestSigilProvider)
		_chestSigilProvider = nil
	end
	DialogueController.SetRestingTint(nil)
	GreedChest3DView.SetDioramaVisible(false)
end

function GreedChest3DView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	GreedChest3DView.Cleanup()
	_runToken += 1
	local token = _runToken
	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	_busy = false
	_canClickChest = false
	_lidPivotAngle = 0
	_chestRockDeg = 0
	_chestHopY = 1.25
	_padlockDetached = false
	_keyActive = false

	CameraController.SetMode("GreedChestFocus")
	GreedChest3DView.SetDioramaVisible(true)
	DialogueController.SetRestingTint(GREED_COLOR)

	local model = ensureChestModel()
	if model then
		applyChestTransforms(model)
	end

	local root = Instance.new("Frame")
	root.Name = "GreedChestOverlay"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.ZIndex = 5
	root.Parent = stageContainer

	local fxLayer = Instance.new("Frame")
	fxLayer.Name = "GreedChestFXLayer"
	fxLayer.Size = UDim2.fromScale(1, 1)
	fxLayer.BackgroundTransparency = 1
	fxLayer.ZIndex = 12
	fxLayer.Parent = root

	-- Yellow-to-Orange gradient prompt arrow pointing straight to the chest
	local arrowPrompt = Instance.new("Frame")
	arrowPrompt.Name = "ChestGradientArrowPrompt"
	arrowPrompt.Size = UDim2.fromOffset(330, 86)
	arrowPrompt.Position = UDim2.fromScale(0.5, 0.23)
	arrowPrompt.AnchorPoint = Vector2.new(0.5, 0.5)
	arrowPrompt.BackgroundTransparency = 1
	arrowPrompt.Visible = false
	arrowPrompt.ZIndex = 10
	arrowPrompt.Parent = root

	local arrowLbl = Instance.new("TextLabel")
	arrowLbl.Size = UDim2.new(1, 0, 0, 26)
	arrowLbl.BackgroundTransparency = 1
	arrowLbl.Font = ThemeConfig.Fonts.Title
	arrowLbl.Text = "CLIQUE NO BAÚ TRANCADO"
	arrowLbl.TextColor3 = Color3.fromRGB(255, 224, 92)
	arrowLbl.TextScaled = true
	arrowLbl.ZIndex = 10
	arrowLbl.Parent = arrowPrompt
	local lblGrad = Instance.new("UIGradient")
	lblGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 228, 74)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(246, 126, 26)),
	})
	lblGrad.Parent = arrowLbl

	local arrowHead = Instance.new("Frame")
	arrowHead.Name = "GradientArrowIcon"
	arrowHead.Size = UDim2.fromOffset(28, 28)
	arrowHead.Position = UDim2.fromScale(0.5, 0.68)
	arrowHead.AnchorPoint = Vector2.new(0.5, 0.5)
	arrowHead.Rotation = 45
	arrowHead.BackgroundColor3 = Color3.fromRGB(255, 214, 72)
	arrowHead.BorderSizePixel = 0
	arrowHead.ZIndex = 10
	arrowHead.Parent = arrowPrompt
	local arrGrad = Instance.new("UIGradient")
	arrGrad.Rotation = 45
	arrGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 232, 68)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(242, 114, 24)),
	})
	arrGrad.Parent = arrowHead
	local arrStroke = Instance.new("UIStroke")
	arrStroke.Color = Color3.fromRGB(255, 242, 148)
	arrStroke.Thickness = 2
	arrStroke.Parent = arrowHead

	-- Refuse button (visible while deciding)
	local refuseBtn: TextButton? = nil
	local function hideRefuseBtn()
		if refuseBtn and refuseBtn.Parent then
			refuseBtn.Visible = false
		end
	end

	local function handleDecline()
		if _busy or token ~= _runToken then
			return
		end
		_busy = true
		_canClickChest = false
		arrowPrompt.Visible = false
		hideRefuseBtn()

		sendAction({ action = "DeclineChest" })
		DialogueController.PlaySequence("A Avareza", GREED_COLOR, {
			"Medo de perder é o caminho mais curto para ficar sem nada.",
		}, {
			voicePitch = 0.72,
		})
		if token ~= _runToken then return end
		GreedChest3DView.Cleanup()
		onExitDone()
	end

	refuseBtn = UIStyleUtil.CreateActionButton(root, "RECUSAR", UDim2.fromOffset(170, 42), UDim2.new(0.5, 0, 0.88, 0), {
		onClick = handleDecline,
		onHover = function()
			AudioController.PlaySFX("Hover", 0.9, 0.2)
		end,
	})
	if refuseBtn then
		refuseBtn.AnchorPoint = Vector2.new(0.5, 0.5)
		refuseBtn.Visible = false
		refuseBtn.ZIndex = 12
	end

	local function playSacrificeAndUnlockSequence(chosenCard: CardInstance)
		if token ~= _runToken then return end
		_busy = true
		_canClickChest = false
		arrowPrompt.Visible = false
		hideRefuseBtn()
		CameraController.SetMode("GreedChestFocus")

		local res = sendAction({ action = "OpenChest", cardUid = chosenCard.uid })
		if token ~= _runToken then return end
		if not res then
			GreedChest3DView.Cleanup()
			onExitDone()
			return
		end

		-- 1) Spawn offered card at deck bottom and glide gradually to center
		local cardWrap = Instance.new("Frame")
		cardWrap.Size = UDim2.fromOffset(186, 266)
		cardWrap.Position = UDim2.new(0.5, 0, 1.24, 0)
		cardWrap.AnchorPoint = Vector2.new(0.5, 0.5)
		cardWrap.BackgroundTransparency = 1
		cardWrap.ZIndex = 16
		cardWrap.Parent = fxLayer

		local cardScale = Instance.new("UIScale")
		cardScale.Scale = 0.85
		cardScale.Parent = cardWrap

		local cardGlow = Instance.new("Frame")
		cardGlow.Size = UDim2.fromScale(1.14, 1.12)
		cardGlow.Position = UDim2.fromScale(0.5, 0.5)
		cardGlow.AnchorPoint = Vector2.new(0.5, 0.5)
		cardGlow.BackgroundColor3 = Color3.fromRGB(255, 224, 62)
		cardGlow.BackgroundTransparency = 1
		cardGlow.BorderSizePixel = 0
		cardGlow.ZIndex = 15
		cardGlow.Parent = cardWrap
		Instance.new("UICorner", cardGlow).CornerRadius = UDim.new(0, 12)

		local cView = CardView.Create(cardWrap, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
		cView.setData({
			name = chosenCard.name,
			species = chosenCard.species,
			race = chosenCard.race,
			illustrationId = chosenCard.illustrationId,
			attack = chosenCard.attack,
			health = chosenCard.maxHealth,
			cost = chosenCard.cost,
			resourceType = chosenCard.resourceType,
			sigils = chosenCard.sigils,
			isMerged = isMergedCard(chosenCard),
		})

		AudioController.PlaySFX("CardSelect", 0.95, 0.4)
		TweenService:Create(cardScale, TweenInfo.new(0.72, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
			Scale = 1.04,
		}):Play()
		local glide = TweenService:Create(cardWrap, TweenInfo.new(0.72, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, 0, 0.44, 0),
		})
		glide:Play()
		glide.Completed:Wait()
		if token ~= _runToken then return end

		-- 2) Screen trembles & jagged yellow neon tears rip across the card + paper explosion particles
		local tearSpecs = {
			{ pos = UDim2.fromScale(0.46, 0.34), rot = -34, len = 148 },
			{ pos = UDim2.fromScale(0.54, 0.54), rot = 42, len = 164 },
			{ pos = UDim2.fromScale(0.50, 0.48), rot = -12, len = 196 },
			{ pos = UDim2.fromScale(0.50, 0.45), rot = 78, len = 175 },
		}
		local tearStrokes: { UIStroke } = {}
		local baseCenter = UDim2.new(0.5, 0, 0.44, 0)

		for idx, spec in tearSpecs do
			if token ~= _runToken then return end
			local intensity = idx / #tearSpecs
			CameraController.Shake(0.08 + intensity * 0.22, 0.26)
			AudioController.PlaySFX("Hit", 0.85 + intensity * 0.45, 0.35)

			local tear = Instance.new("Frame")
			tear.Size = UDim2.fromOffset(0, 5 + idx)
			tear.Position = spec.pos
			tear.AnchorPoint = Vector2.new(0.5, 0.5)
			tear.Rotation = spec.rot
			tear.BackgroundColor3 = Color3.fromRGB(255, 244, 128)
			tear.BorderSizePixel = 0
			tear.ZIndex = 18
			tear.Parent = cardWrap
			Instance.new("UICorner", tear).CornerRadius = UDim.new(1, 0)

			local tStroke = Instance.new("UIStroke")
			tStroke.Color = Color3.fromRGB(255, 212, 42)
			tStroke.Thickness = 2 + idx * 1.4
			tStroke.Transparency = 0.1
			tStroke.Parent = tear
			table.insert(tearStrokes, tStroke)

			TweenService:Create(tear, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = UDim2.fromOffset(spec.len, 6 + idx * 2),
			}):Play()

			-- Make existing tears glow brighter yellow neon
			for _, st in tearStrokes do
				TweenService:Create(st, TweenInfo.new(0.18), {
					Color = Color3.fromRGB(255, 242, 92),
					Thickness = st.Thickness + 2.2,
				}):Play()
			end
			TweenService:Create(cardGlow, TweenInfo.new(0.22), {
				BackgroundTransparency = math.max(0.12, 0.85 - intensity * 0.72),
			}):Play()

			spawnPaperAndGoldBurst(fxLayer, 0.5, 0.44, 12 + idx * 4, intensity)

			for shakeTick = 1, 4 do
				if token ~= _runToken then return end
				local jx = math.random(-6 - idx * 3, 6 + idx * 3)
				local jy = math.random(-5 - idx * 2, 5 + idx * 2)
				cardWrap.Position = UDim2.new(baseCenter.X.Scale, jx, baseCenter.Y.Scale, jy)
				cardWrap.Rotation = math.random(-4 - idx * 2, 4 + idx * 2)
				task.wait(0.055)
			end
		end

		cardWrap.Position = baseCenter
		cardWrap.Rotation = 0
		if token ~= _runToken then return end

		-- Final paper explosion consuming the card and revealing the Golden Key inside
		CameraController.Shake(0.32, 0.35)
		AudioController.PlaySFX("Confirm", 1.25, 0.55)
		spawnPaperAndGoldBurst(fxLayer, 0.5, 0.44, 34, 1.0)
		cardWrap:Destroy()

		local key2D = build2DGoldenKey(fxLayer)
		local keySc = Instance.new("UIScale")
		keySc.Scale = 0.25
		keySc.Parent = key2D
		TweenService:Create(keySc, TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1.15,
		}):Play()
		task.wait(0.65)
		if token ~= _runToken then return end

		-- 3) Key flies straight toward the chest's padlock & unlocks it
		_keyActive = true
		TweenService:Create(key2D, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.fromScale(0.5, 0.57),
			Rotation = -18,
		}):Play()
		local shrinkKey = TweenService:Create(keySc, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Scale = 0.38,
		})
		shrinkKey:Play()
		shrinkKey.Completed:Wait()
		if token ~= _runToken then return end
		key2D:Destroy()

		-- Unlock spark + padlock drop + lid swings open
		AudioController.PlaySFX("Confirm", 1.38, 0.5)
		spawnDustBurst(fxLayer, 0.5, 0.55, 22)
		_padlockDetached = true
		if model then
			local padlock = model:FindFirstChild("ChestPadlock")
			if padlock then
				for _, p in padlock:GetChildren() do
					if p:IsA("BasePart") then
						TweenService:Create(p, TweenInfo.new(0.36, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
							CFrame = p.CFrame * CFrame.new(0.18, -0.42, 0.35) * CFrame.Angles(math.rad(65), 0, math.rad(25)),
							Transparency = 1,
						}):Play()
					end
				end
			end
			local innerT = model:FindFirstChild("ChestInnerTreasure", true)
			if innerT and innerT:IsA("BasePart") then
				innerT.Transparency = if res.rewardCard then 0.05 else 0.72
				local pL = innerT:FindFirstChildOfClass("PointLight")
				if pL then
					pL.Enabled = res.rewardCard ~= nil
					pL.Brightness = if res.rewardCard then 2.8 else 0
				end
			end
		end

		local startT = os.clock()
		while os.clock() - startT < 0.55 do
			if token ~= _runToken then return end
			local alpha = math.clamp((os.clock() - startT) / 0.55, 0, 1)
			local eased = 1 - (1 - alpha) ^ 3
			_lidPivotAngle = eased * 72
			if model then
				applyChestTransforms(model)
			end
			RunService.RenderStepped:Wait()
		end
		if token ~= _runToken then return end

		-- 4) 50% Empty roast vs 50% Random Rare Card reward
		if res.rewardCard then
			local rewardCard = res.rewardCard
			spawnPaperAndGoldBurst(fxLayer, 0.5, 0.48, 28, 1.0)
			AudioController.PlaySFX("Victory", 1.12, 0.45)

			local rewardWrap = Instance.new("Frame")
			rewardWrap.Size = UDim2.fromOffset(194, 276)
			rewardWrap.Position = UDim2.new(0.5, 0, 0.56, 0)
			rewardWrap.AnchorPoint = Vector2.new(0.5, 0.5)
			rewardWrap.BackgroundTransparency = 1
			rewardWrap.ZIndex = 20
			rewardWrap.Parent = fxLayer

			local rSc = Instance.new("UIScale")
			rSc.Scale = 0.35
			rSc.Parent = rewardWrap

			-- Matching Mandíbula Trituradora signature yellow neon halos for Rare reward cards
			local glowOuter = Instance.new("Frame")
			glowOuter.Name = "YellowNeonOuter"
			glowOuter.Size = UDim2.new(1, 56, 1, 56)
			glowOuter.Position = UDim2.fromScale(0.5, 0.5)
			glowOuter.AnchorPoint = Vector2.new(0.5, 0.5)
			glowOuter.BackgroundColor3 = Color3.fromRGB(255, 224, 36)
			glowOuter.BackgroundTransparency = 0.70
			glowOuter.BorderSizePixel = 0
			glowOuter.ZIndex = 18
			glowOuter.Parent = rewardWrap
			Instance.new("UICorner", glowOuter).CornerRadius = UDim.new(0, 26)

			local glowInner = Instance.new("Frame")
			glowInner.Name = "YellowNeonInner"
			glowInner.Size = UDim2.new(1, 24, 1, 24)
			glowInner.Position = UDim2.fromScale(0.5, 0.5)
			glowInner.AnchorPoint = Vector2.new(0.5, 0.5)
			glowInner.BackgroundColor3 = Color3.fromRGB(255, 234, 58)
			glowInner.BackgroundTransparency = 0.42
			glowInner.BorderSizePixel = 0
			glowInner.ZIndex = 19
			glowInner.Parent = rewardWrap
			Instance.new("UICorner", glowInner).CornerRadius = UDim.new(0, 14)

			TweenService:Create(glowOuter, TweenInfo.new(0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
				BackgroundTransparency = 0.48,
			}):Play()
			TweenService:Create(glowInner, TweenInfo.new(0.65, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
				BackgroundTransparency = 0.18,
			}):Play()

			local rView = CardView.Create(rewardWrap, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
			rView.root.ZIndex = 20
			rView.setData({
				name = rewardCard.name,
				species = rewardCard.species,
				race = rewardCard.race,
				illustrationId = rewardCard.illustrationId,
				attack = rewardCard.attack,
				health = rewardCard.maxHealth,
				cost = rewardCard.cost,
				resourceType = rewardCard.resourceType,
				sigils = rewardCard.sigils,
				isMerged = isMergedCard(rewardCard),
			})
			local rStroke = rView.root:FindFirstChildOfClass("UIStroke")
			if rStroke then
				rStroke.Color = Color3.fromRGB(255, 232, 54)
				rStroke.Thickness = 3.2
			end

			TweenService:Create(rewardWrap, TweenInfo.new(0.58, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Position = UDim2.new(0.5, 0, 0.40, 0),
			}):Play()
			TweenService:Create(rSc, TweenInfo.new(0.58, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1.06,
			}):Play()
			task.wait(0.62)
			if token ~= _runToken then return end

			DialogueController.PlaySequence("A Avareza", GREED_COLOR, {
				`Hmph... {rewardCard.name}. Um bom negócio... dessa vez.`,
			}, {
				voicePitch = 0.72,
			})
			if token ~= _runToken then return end

			-- Require explicit player click / ButtonA on the revealed Rare card so fast clicks never skip seeing it
			local pickPrompt = Instance.new("TextLabel")
			pickPrompt.Name = "ClaimRarePrompt"
			pickPrompt.Size = UDim2.new(0, 520, 0, 34)
			pickPrompt.Position = UDim2.new(0.5, 0, 0.72, 0)
			pickPrompt.AnchorPoint = Vector2.new(0.5, 0.5)
			pickPrompt.BackgroundColor3 = Color3.fromRGB(22, 16, 10)
			pickPrompt.BackgroundTransparency = 0.12
			pickPrompt.Font = ThemeConfig.Fonts.Mono
			pickPrompt.Text = "✦ CLIQUE NA CARTA / [A] PARA PEGAR  •  SELO / [R2] PARA LER ✦"
			pickPrompt.TextColor3 = Color3.fromRGB(255, 228, 76)
			pickPrompt.TextSize = 13
			pickPrompt.ZIndex = 28
			pickPrompt.Parent = fxLayer
			Instance.new("UICorner", pickPrompt).CornerRadius = UDim.new(0, 6)
			local ppStroke = Instance.new("UIStroke")
			ppStroke.Color = Color3.fromRGB(255, 228, 76)
			ppStroke.Thickness = 1.6
			ppStroke.Parent = pickPrompt

			-- Place claimBtn BEHIND rView.root (22 < 26) so mouse hover & clicks hit SigilBadge (ZIndex 59) first!
			rView.root.ZIndex = 26
			local claimBtn = Instance.new("TextButton")
			claimBtn.Name = "ClaimRareCardBtn"
			claimBtn.Size = UDim2.fromScale(1, 1)
			claimBtn.BackgroundTransparency = 1
			claimBtn.Text = ""
			claimBtn.AutoButtonColor = false
			claimBtn.Active = true
			claimBtn.Selectable = true
			claimBtn.ZIndex = 22
			claimBtn.Parent = rewardWrap
			if rewardCard.sigils and #rewardCard.sigils > 0 then
				claimBtn:SetAttribute("CardSigils", table.concat(rewardCard.sigils, "|"))
				local providerFn = function(): { string }
					return rewardCard.sigils
				end
				_chestSigilProvider = providerFn
				GamepadController.SetExternalSigilsProvider(providerFn)
			end

			local claimOpenedAt = os.clock()
			local claimed = false
			local claimConn: RBXScriptConnection? = nil
			local function claimRare()
				if claimed then return end
				claimed = true
				if claimConn then
					claimConn:Disconnect()
					claimConn = nil
				end
				if _chestSigilProvider then
					GamepadController.ClearExternalSigilsProvider(_chestSigilProvider)
					_chestSigilProvider = nil
				end
			end
			claimBtn.Activated:Connect(function()
				if (os.clock() - claimOpenedAt) < 0.25 or CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then
					return
				end
				claimRare()
			end)
			claimConn = UserInputService.InputBegan:Connect(function(inp: InputObject)
				if token ~= _runToken then
					claimRare()
					return
				end
				if (os.clock() - claimOpenedAt) < 0.25 or SeloJournalController.IsOpen() or SeloJournalController.IsBlockingClick() then
					return
				end
				if inp.KeyCode == Enum.KeyCode.ButtonA or inp.KeyCode == Enum.KeyCode.Space or inp.KeyCode == Enum.KeyCode.Return then
					claimRare()
				end
			end)
			local gp = require(script.Parent.GamepadController)
			gp.EnsureGroup(fxLayer)
			gp.FocusFirst(fxLayer, claimBtn)

			local tPrompt = 0
			while not claimed and token == _runToken do
				tPrompt += 0.03
				if pickPrompt.Parent then
					ppStroke.Transparency = 0.1 + 0.45 * (0.5 + 0.5 * math.sin(tPrompt * 5))
				end
				task.wait(0.03)
			end
			if claimConn then claimConn:Disconnect() end
			if pickPrompt.Parent then pickPrompt:Destroy() end
			if token ~= _runToken then return end

			AudioController.PlaySFX("CardSelect", 0.95, 0.42)
			local tuck = TweenService:Create(rewardWrap, TweenInfo.new(0.54, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
				Position = UDim2.new(0.5, 0, 1.30, 0),
			})
			tuck:Play()
			tuck.Completed:Wait()
		else
			AudioController.PlaySFX("Hover", 0.55, 0.4)
			spawnDustBurst(fxLayer, 0.5, 0.50, 20)
			task.wait(0.42)
			if token ~= _runToken then return end

			DialogueController.PlaySequence("A Avareza", GREED_COLOR, {
				"Nem tudo que reluz é ouro... mas tudo que reluz é meu. Obrigado pela criatura.",
			}, {
				voicePitch = 0.72,
			})
		end

		if token ~= _runToken then return end
		GreedChest3DView.Cleanup()
		onExitDone()
	end

	local function openCardSacrificePicker()
		if _busy or token ~= _runToken then
			return
		end
		_canClickChest = false
		arrowPrompt.Visible = false
		CameraController.SetMode("GreedChestDeckPick")

		local eligible: { CardInstance } = {}
		local blocked: { CardInstance } = {}
		for _, c in snap.deck do
			if isEligibleChestOffering(c) then
				table.insert(eligible, c)
			else
				table.insert(blocked, c)
			end
		end

		if #eligible == 0 or #snap.deck <= 1 then
			DialogueController.PlaySequence("A Avareza", GREED_COLOR, {
				"Nenhuma criatura de valor para entregar ao baú? Que pobreza...",
			}, {
				voicePitch = 0.72,
			})
			if token ~= _runToken then return end
			sendAction({ action = "NoChestTargets" })
			GreedChest3DView.Cleanup()
			onExitDone()
			return
		end

		local pickHeader = Instance.new("TextLabel")
		pickHeader.Size = UDim2.new(0.76, 0, 0, 34)
		pickHeader.Position = UDim2.new(0.5, 0, 0.14, 0)
		pickHeader.AnchorPoint = Vector2.new(0.5, 0.5)
		pickHeader.BackgroundColor3 = Color3.fromRGB(16, 12, 8)
		pickHeader.BackgroundTransparency = 0.22
		pickHeader.Font = ThemeConfig.Fonts.Title
		pickHeader.Text = "SACRIFIQUE UMA CRIATURA DE VALOR (MIN. 1 SANGUE OU 1 OSSO)"
		pickHeader.TextColor3 = GREED_COLOR
		pickHeader.TextScaled = true
		pickHeader.ZIndex = 13
		pickHeader.Parent = root
		Instance.new("UICorner", pickHeader).CornerRadius = UDim.new(0, 6)

		local tray = Instance.new("ScrollingFrame")
		tray.Name = "ChestOfferTray"
		tray.Size = UDim2.new(0.90, 0, 0, 274)
		tray.Position = UDim2.new(0.5, 0, 0.54, 0)
		tray.AnchorPoint = Vector2.new(0.5, 0.5)
		tray.BackgroundColor3 = Color3.fromRGB(12, 10, 8)
		tray.BackgroundTransparency = 0.28
		tray.BorderSizePixel = 0
		tray.ScrollingDirection = Enum.ScrollingDirection.X
		tray.ScrollBarThickness = 6
		tray.AutomaticCanvasSize = Enum.AutomaticSize.X
		tray.CanvasSize = UDim2.new(0, 0, 0, 0)
		tray.ZIndex = 12
		tray.Parent = root
		Instance.new("UICorner", tray).CornerRadius = UDim.new(0, 8)

		local trayPad = Instance.new("UIPadding")
		trayPad.PaddingLeft = UDim.new(0, 18)
		trayPad.PaddingRight = UDim.new(0, 18)
		trayPad.PaddingTop = UDim.new(0, 16)
		trayPad.Parent = tray

		local trayLayout = Instance.new("UIListLayout")
		trayLayout.FillDirection = Enum.FillDirection.Horizontal
		trayLayout.Padding = UDim.new(0, 16)
		trayLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		trayLayout.Parent = tray

		local ordered: { { card: CardInstance, canPick: boolean } } = {}
		for _, c in eligible do
			table.insert(ordered, { card = c, canPick = true })
		end
		for _, c in blocked do
			table.insert(ordered, { card = c, canPick = false })
		end

		local firstSlot: TextButton? = nil
		for _, entry in ordered do
			local card = entry.card
			local slot = Instance.new("TextButton")
			slot.Size = UDim2.fromOffset(164, 238)
			slot.BackgroundTransparency = 1
			slot.Text = ""
			slot.AutoButtonColor = false
			slot.Active = entry.canPick
			slot.Selectable = entry.canPick
			slot.ZIndex = 13
			slot.Parent = tray
			if card.sigils and #card.sigils > 0 then
				slot:SetAttribute("CardSigils", table.concat(card.sigils, "|"))
			end
			if entry.canPick and not firstSlot then
				firstSlot = slot
			end

			local sc = Instance.new("UIScale")
			sc.Scale = 1
			sc.Parent = slot

			local cv = CardView.Create(slot, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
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

			if entry.canPick then
				local function focusSlot()
					TweenService:Create(sc, TweenInfo.new(0.14), { Scale = 1.07 }):Play()
					AudioController.PlaySFX("Hover", 1.05, 0.16)
				end
				local function unfocusSlot()
					TweenService:Create(sc, TweenInfo.new(0.14), { Scale = 1.0 }):Play()
				end
				slot.MouseEnter:Connect(focusSlot)
				slot.SelectionGained:Connect(focusSlot)
				slot.MouseLeave:Connect(unfocusSlot)
				slot.SelectionLost:Connect(unfocusSlot)
				slot.Activated:Connect(function()
					if _busy or CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then
						return
					end
					pickHeader:Destroy()
					tray:Destroy()
					task.spawn(function()
						playSacrificeAndUnlockSequence(card)
					end)
				end)
			else
				slot.Selectable = false
				local veil = Instance.new("Frame")
				veil.Size = UDim2.fromScale(1, 1)
				veil.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
				veil.BackgroundTransparency = 0.45
				veil.ZIndex = 20
				veil.Parent = slot
				local tag = Instance.new("TextLabel")
				tag.Size = UDim2.new(0.92, 0, 0, 28)
				tag.Position = UDim2.fromScale(0.5, 0.5)
				tag.AnchorPoint = Vector2.new(0.5, 0.5)
				tag.BackgroundColor3 = Color3.fromRGB(28, 14, 14)
				tag.Font = ThemeConfig.Fonts.Mono
				local isSinCap = (card.rarity == "SinCapital" or card.race == "Pecado Capital" or string.sub(card.definitionId or "", 1, 4) == "Sin_")
				tag.Text = if isSinCap then "PROTEGIDA" elseif isRareCard(card) then "CARTA RARA" else "SEM VALOR"
				tag.TextColor3 = if isRareCard(card) then Color3.fromRGB(255, 214, 84) else Color3.fromRGB(218, 118, 118)
				tag.TextScaled = true
				tag.ZIndex = 21
				tag.Parent = veil
			end
		end
		require(script.Parent.GamepadController).EnsureGroup(tray)
		require(script.Parent.GamepadController).FocusFirst(tray, firstSlot)
	end

	-- Intro drop + hop animation + dust burst, followed by A Avareza dialogue
	local animElapsed = 0
	_animConn = RunService.RenderStepped:Connect(function(dt: number)
		animElapsed += dt
		if arrowPrompt.Visible then
			local bob = math.sin(animElapsed * 3.8) * 7
			arrowPrompt.Position = UDim2.new(0.5, 0, 0.23, math.floor(bob))
			arrowHead.BackgroundColor3 = if math.sin(animElapsed * 6) > 0 then Color3.fromRGB(255, 224, 68) else Color3.fromRGB(246, 134, 34)
		end
	end)

	task.spawn(function()
		task.wait(0.18)
		if token ~= _runToken then return end

		-- Hop sequence onto empty table
		local hops: { { peak: number, dur: number, rock: number } } = {
			{ peak = 0.0, dur = 0.26, rock = -4 },
			{ peak = 0.36, dur = 0.34, rock = 5 },
			{ peak = 0.14, dur = 0.24, rock = -2.5 },
			{ peak = 0.0, dur = 0.14, rock = 0 },
		}
		local startY = _chestHopY
		for idx, h in hops do
			local t0 = os.clock()
			while os.clock() - t0 < h.dur do
				if token ~= _runToken then return end
				local u = math.clamp((os.clock() - t0) / h.dur, 0, 1)
				if idx == 1 then
					_chestHopY = startY * (1 - u ^ 2)
					_chestRockDeg = u * h.rock
				elseif idx == #hops then
					_chestHopY = 0
					_chestRockDeg = h.rock * (1 - u)
				else
					_chestHopY = math.sin(u * math.pi) * h.peak
					_chestRockDeg = math.sin(u * math.pi) * h.rock
				end
				if model then
					applyChestTransforms(model)
				end
				RunService.RenderStepped:Wait()
			end
			if idx < #hops then
				AudioController.PlaySFX("Hit", 0.65 + idx * 0.08, 0.35)
				spawnDustBurst(fxLayer, 0.5, 0.62, 16)
			end
		end
		_chestHopY = 0
		_chestRockDeg = 0
		if model then applyChestTransforms(model) end

		task.wait(0.20)
		if token ~= _runToken then return end

		DialogueController.PlaySequence("A Avareza", GREED_COLOR, {
			"Tão apegado ao que você carrega? Entregue uma criatura de valor ao meu baú.",
			"Se a sorte lhe sorrir, sairá com uma relíquia exuberante... se não, bom, ficará com um peso a menos no baralho.",
		}, {
			voicePitch = 0.72,
		})
		if token ~= _runToken then return end

		_canClickChest = true
		arrowPrompt.Visible = true
		if refuseBtn then
			refuseBtn.Visible = true
			require(script.Parent.GamepadController).EnsureGroup(root)
		end
	end)

	_clickConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if token ~= _runToken or _busy or not _canClickChest then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonA then
			AudioController.PlaySFX("Confirm", 1.05, 0.38)
			openCardSacrificePicker()
			return
		elseif input.KeyCode == Enum.KeyCode.ButtonB and refuseBtn and refuseBtn.Visible then
			AudioController.PlaySFX("Cancel", 1.0, 0.38)
			_canClickChest = false
			_busy = true
			arrowPrompt.Visible = false
			refuseBtn.Visible = false
			task.spawn(function()
				sendAction({ action = "DeclineChest" })
				DialogueController.PlaySequence("A Avareza", GREED_COLOR, {
					"Medo de perder é o caminho mais curto para ficar sem nada.",
				}, { voicePitch = 0.72 })
				GreedChest3DView.Cleanup()
				onExitDone()
			end)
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
		if raycastChestClick(pos) then
			AudioController.PlaySFX("Confirm", 1.05, 0.38)
			openCardSacrificePicker()
		end
	end)
end

return GreedChest3DView
