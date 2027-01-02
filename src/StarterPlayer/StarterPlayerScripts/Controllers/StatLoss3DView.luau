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
local SeloJournalController = require(script.Parent.SeloJournalController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot
type CardInstance = GameTypes.CardInstance

local StatLoss3DView = {}

local PURPLE_NEON = Color3.fromRGB(168, 48, 255)
local PURPLE_HOVER = Color3.fromRGB(208, 108, 255)
local VOICE_ACCENT = Color3.fromRGB(168, 56, 245)
local DEFAULT_LIGHTING_TINT = Color3.fromRGB(240, 232, 222)
local ARROW_BASE_Y = 4.62

local _runToken = 0
local _busy = false
local _canClickTomb = false
local _elapsed = 0
local _clickConn: RBXScriptConnection? = nil
local _animConn: RBXScriptConnection? = nil
local _cardWobbleConn: RBXScriptConnection? = nil
local _floatBtnConn: RBXScriptConnection? = nil

local function isLivingCreature(card: CardInstance): boolean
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

local function isMergedCard(card: CardInstance): boolean
	return card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil
end

local function ensureGraveyardModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end

	local existing = room:FindFirstChild("StatLossDiorama3D")
	if existing and existing:IsA("Model") then
		return existing
	end

	local model = Instance.new("Model")
	model.Name = "StatLossDiorama3D"
	model.Parent = room

	local dirtColor = Color3.fromRGB(48, 36, 28)
	local stoneColor = Color3.fromRGB(78, 80, 84)
	local stoneDark = Color3.fromRGB(52, 54, 58)
	local woodCross = Color3.fromRGB(58, 40, 26)
	local boneColor = Color3.fromRGB(204, 190, 160)
	local grassColor = Color3.fromRGB(36, 78, 34)
	local bloodColor = Color3.fromRGB(116, 12, 16)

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

	-- 1. Central Earthen Grave Mound + Stone Tomb Slab (TableTop surface is Y = 3.50)
	makePart("StatLossGraveSoil", Vector3.new(1.72, 0.16, 2.20), CFrame.new(0, 3.58, 0.06), dirtColor, Enum.Material.Ground)
	makePart("StatLossTombCover", Vector3.new(1.36, 0.14, 1.64), CFrame.new(0, 3.70, 0.14), stoneColor, Enum.Material.Slate)
	makePart("StatLossTombHeadstone", Vector3.new(1.24, 1.18, 0.24), CFrame.new(0, 4.22, -0.78), stoneDark, Enum.Material.Slate)
	makePart("StatLossTombHit", Vector3.new(1.75, 1.45, 2.20), CFrame.new(0, 4.18, -0.10), stoneColor, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)

	-- 2. Main Cross at the Tomb + Surrounding Cemetery Crosses
	local function addCross(name: string, basePos: Vector3, scale: number, tiltDeg: Vector3, color: Color3, mat: Enum.Material)
		local baseCF = CFrame.new(basePos) * CFrame.Angles(math.rad(tiltDeg.X), math.rad(tiltDeg.Y), math.rad(tiltDeg.Z))
		makePart(`{name}_Vert`, Vector3.new(0.15 * scale, 1.12 * scale, 0.11 * scale), baseCF * CFrame.new(0, 0.56 * scale, 0), color, mat)
		makePart(`{name}_Horiz`, Vector3.new(0.66 * scale, 0.14 * scale, 0.11 * scale), baseCF * CFrame.new(0, 0.78 * scale, 0), color, mat)
	end

	addCross("StatLossCenterCross", Vector3.new(0, 3.76, -0.58), 1.08, Vector3.new(0, 0, 0), stoneColor, Enum.Material.Slate)
	addCross("StatLossSideCross_1", Vector3.new(-1.82, 3.50, -0.52), 0.88, Vector3.new(4, -12, 10), woodCross, Enum.Material.Wood)
	addCross("StatLossSideCross_2", Vector3.new(-2.48, 3.50, 0.54), 0.72, Vector3.new(-5, 14, -12), woodCross, Enum.Material.Wood)
	addCross("StatLossSideCross_3", Vector3.new(1.86, 3.50, -0.44), 0.92, Vector3.new(3, 15, -9), woodCross, Enum.Material.Wood)
	addCross("StatLossSideCross_4", Vector3.new(2.42, 3.50, 0.68), 0.74, Vector3.new(-6, -10, 14), woodCross, Enum.Material.Wood)

	-- 3. Scattered Bones across the tabletop around the grave
	local bones = {
		{ pos = Vector3.new(-1.18, 3.54, 0.42), yaw = 32, sc = 0.95 },
		{ pos = Vector3.new(-1.46, 3.54, -0.18), yaw = -48, sc = 0.86 },
		{ pos = Vector3.new(1.20, 3.54, 0.34), yaw = -28, sc = 0.98 },
		{ pos = Vector3.new(1.52, 3.54, 0.92), yaw = 62, sc = 0.84 },
		{ pos = Vector3.new(-0.68, 3.54, 1.24), yaw = 14, sc = 0.90 },
		{ pos = Vector3.new(0.74, 3.54, 1.18), yaw = -22, sc = 0.88 },
	}
	for i, b in bones do
		local cf = CFrame.new(b.pos) * CFrame.Angles(0, math.rad(b.yaw), 0)
		makePart(`StatLossBoneShaft_{i}`, Vector3.new(0.52 * b.sc, 0.06 * b.sc, 0.06 * b.sc), cf, boneColor, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		for _, sx in { -0.24 * b.sc, 0.24 * b.sc } do
			for _, sz in { -0.036 * b.sc, 0.036 * b.sc } do
				makePart(`StatLossBoneEnd_{i}`, Vector3.new(0.08 * b.sc, 0.08 * b.sc, 0.08 * b.sc), cf * CFrame.new(sx, 0, sz), boneColor, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			end
		end
	end

	-- 4. Scattered Grass Tufts across the table
	local grassSpots = {
		Vector3.new(-1.12, 3.50, -0.96), Vector3.new(-1.62, 3.50, 0.22), Vector3.new(-2.12, 3.50, -0.15),
		Vector3.new(-2.18, 3.50, 0.95), Vector3.new(-1.15, 3.50, 1.12), Vector3.new(-0.88, 3.50, -0.45),
		Vector3.new(1.14, 3.50, -0.92), Vector3.new(1.64, 3.50, 0.16), Vector3.new(2.14, 3.50, -0.10),
		Vector3.new(2.12, 3.50, 1.02), Vector3.new(1.18, 3.50, 1.08), Vector3.new(0.92, 3.50, -0.35),
	}
	for gi, gpos in grassSpots do
		for bi = 1, 3 do
			local bx = (bi - 2) * 0.055
			local h = 0.14 + (bi % 2) * 0.07
			local cf = CFrame.new(gpos + Vector3.new(bx, h * 0.5, (bi % 3 - 1) * 0.04))
				* CFrame.Angles(math.rad((bi - 2) * 12), math.rad(gi * 25), math.rad((bi - 2) * 14))
			makePart(`StatLossGrass_{gi}_{bi}`, Vector3.new(0.038, h, 0.038), cf, grassColor, Enum.Material.Grass)
		end
	end

	-- 5. Blood stains on the tomb slab and around crosses
	local bloodSpots = {
		{ pos = Vector3.new(0.0, 3.776, 0.14), rx = 0.52, rz = 0.44 },
		{ pos = Vector3.new(-0.34, 3.776, 0.44), rx = 0.32, rz = 0.28 },
		{ pos = Vector3.new(0.36, 3.776, -0.10), rx = 0.28, rz = 0.34 },
		{ pos = Vector3.new(-1.35, 3.508, 0.72), rx = 0.48, rz = 0.42 },
		{ pos = Vector3.new(1.32, 3.508, 0.58), rx = 0.44, rz = 0.38 },
	}
	for i, bl in bloodSpots do
		makePart(
			`StatLossBlood_{i}`,
			Vector3.new(0.012, bl.rx, bl.rz),
			CFrame.new(bl.pos) * CFrame.Angles(0, 0, math.rad(90)),
			bloodColor,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder,
			0.14
		)
	end

	-- 6. Atmospheric eerie graveyard light
	local lightHost = makePart("StatLossLightHost", Vector3.new(0.1, 0.1, 0.1), CFrame.new(-0.4, 5.75, 0.45), PURPLE_NEON, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	local graveLight = Instance.new("PointLight")
	graveLight.Name = "StatLossMoonLight"
	graveLight.Color = Color3.fromRGB(168, 134, 212)
	graveLight.Range = 14
	graveLight.Brightness = 1.65
	graveLight.Shadows = true
	graveLight.Enabled = false
	graveLight.Parent = lightHost

	-- 7. Purple Neon Arrow centered inside the Tomb Cross pointing down at the Tomb
	local arrowModel = Instance.new("Model")
	arrowModel.Name = "StatLossArrow3D"
	arrowModel.Parent = model

	local arrowParts: { { name: string, size: Vector3, offset: CFrame } } = {
		{ name = "ArrowShaft", size = Vector3.new(0.11, 0.38, 0.11), offset = CFrame.new(0, 0.21, 0) },
		{ name = "ArrowTip", size = Vector3.new(0.16, 0.16, 0.12), offset = CFrame.new(0, -0.05, 0) * CFrame.Angles(0, 0, math.rad(45)) },
		{ name = "ArrowWingL", size = Vector3.new(0.26, 0.095, 0.11), offset = CFrame.new(-0.10, 0.04, 0) * CFrame.Angles(0, 0, math.rad(-42)) },
		{ name = "ArrowWingR", size = Vector3.new(0.26, 0.095, 0.11), offset = CFrame.new(0.10, 0.04, 0) * CFrame.Angles(0, 0, math.rad(42)) },
	}
	local arrowAnchor = CFrame.new(0, ARROW_BASE_Y, -0.44)
	for idx, spec in arrowParts do
		local p = makePart(spec.name, spec.size, arrowAnchor * spec.offset, PURPLE_NEON, Enum.Material.Neon, Enum.PartType.Block, 0, arrowModel)
		p:SetAttribute("ArrowOffset", spec.offset)
		if idx == 1 then
			local aLight = Instance.new("PointLight")
			aLight.Name = "StatLossArrowGlow"
			aLight.Color = PURPLE_NEON
			aLight.Range = 6.5
			aLight.Brightness = 1.85
			aLight.Enabled = false
			aLight.Parent = p
		end
	end

	return model
end

function StatLoss3DView.SetDioramaVisible(visible: boolean)
	local model = ensureGraveyardModel()
	if not model then
		return
	end
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local shownTrans = desc:GetAttribute("ShownTransparency")
			local targetTrans = if type(shownTrans) == "number" then shownTrans else 0
			desc.Transparency = if visible then targetTrans else 1
			if desc.Name == "StatLossTombHit"
				or desc.Name == "StatLossTombCover"
				or desc.Name == "StatLossTombHeadstone"
				or string.sub(desc.Name, 1, 19) == "StatLossCenterCross"
				or string.sub(desc.Name, 1, 5) == "Arrow"
			then
				desc.CanQuery = visible
			end
		elseif desc:IsA("PointLight") then
			desc.Enabled = visible
		end
	end

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		local tint = if visible then Color3.fromRGB(186, 174, 214) else DEFAULT_LIGHTING_TINT
		TweenService:Create(cc, TweenInfo.new(0.45), { TintColor = tint }):Play()
	end
end

local function setArrowVisible(visible: boolean)
	local model = ensureGraveyardModel()
	local arrow = if model then model:FindFirstChild("StatLossArrow3D") else nil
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

local function raycastTombClick(screenPos: Vector2): boolean
	local model = ensureGraveyardModel()
	local cam = Workspace.CurrentCamera
	if not model or not cam then
		return false
	end

	local targets: { Instance } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and (
			d.Name == "StatLossTombHit"
			or d.Name == "StatLossTombCover"
			or d.Name == "StatLossTombHeadstone"
			or string.sub(d.Name, 1, 19) == "StatLossCenterCross"
			or string.sub(d.Name, 1, 5) == "Arrow"
		) then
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

local function spawnLeavesExplosion(parentLayer: Frame, originX: number, originY: number)
	local leafColors = {
		Color3.fromRGB(76, 128, 52),
		Color3.fromRGB(112, 146, 56),
		Color3.fromRGB(142, 94, 44),
		Color3.fromRGB(148, 52, 186),
		Color3.fromRGB(52, 86, 42),
	}

	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromOffset(20, 20)
	flash.Position = UDim2.fromScale(originX, originY)
	flash.AnchorPoint = Vector2.new(0.5, 0.5)
	flash.BackgroundColor3 = Color3.fromRGB(178, 86, 255)
	flash.BackgroundTransparency = 0.08
	flash.BorderSizePixel = 0
	flash.ZIndex = 16
	flash.Parent = parentLayer
	Instance.new("UICorner", flash).CornerRadius = UDim.new(1, 0)
	TweenService:Create(flash, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(180, 180),
		BackgroundTransparency = 1,
	}):Play()
	task.delay(0.48, function()
		if flash.Parent then flash:Destroy() end
	end)

	for i = 1, 28 do
		local ang = ((i - 1) / 28) * math.pi * 2 + (math.random() - 0.5) * 0.4
		local dist = math.random(75, 240)
		local leaf = Instance.new("Frame")
		leaf.Size = UDim2.fromOffset(math.random(10, 18), math.random(5, 10))
		leaf.Position = UDim2.fromScale(originX, originY)
		leaf.AnchorPoint = Vector2.new(0.5, 0.5)
		leaf.BackgroundColor3 = leafColors[((i - 1) % #leafColors) + 1]
		leaf.BackgroundTransparency = 0.05
		leaf.BorderSizePixel = 0
		leaf.Rotation = math.random(0, 360)
		leaf.ZIndex = 15
		leaf.Parent = parentLayer
		Instance.new("UICorner", leaf).CornerRadius = UDim.new(1, 0)

		local dx = math.cos(ang) * dist
		local dy = math.sin(ang) * dist - math.random(-15, 35)
		local dur = 0.55 + math.random() * 0.35
		TweenService:Create(leaf, TweenInfo.new(dur, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
			Position = UDim2.new(originX, math.floor(dx + 0.5), originY, math.floor(dy + 0.5)),
			Rotation = leaf.Rotation + math.random(-260, 260),
			BackgroundTransparency = 1,
		}):Play()
		task.delay(dur + 0.05, function()
			if leaf.Parent then leaf:Destroy() end
		end)
	end
end

local function createFloatingGradientChoice(
	parent: Frame,
	textStr: string,
	subTextStr: string,
	pos: UDim2,
	gradTop: Color3,
	gradBot: Color3,
	glowColor: Color3
): (TextButton, UIScale)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(230, 96)
	btn.Position = pos
	btn.AnchorPoint = Vector2.new(0.5, 0.5)
	btn.BackgroundTransparency = 1
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.ZIndex = 12
	btn.Parent = parent

	local sc = Instance.new("UIScale")
	sc.Scale = 1
	sc.Parent = btn

	local mainLbl = Instance.new("TextLabel")
	mainLbl.Size = UDim2.new(1, 0, 0.68, 0)
	mainLbl.Position = UDim2.fromScale(0.5, 0.38)
	mainLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	mainLbl.BackgroundTransparency = 1
	mainLbl.Font = ThemeConfig.Fonts.Title
	mainLbl.Text = string.upper(textStr)
	mainLbl.TextColor3 = Color3.new(1, 1, 1)
	mainLbl.TextStrokeColor3 = Color3.fromRGB(10, 8, 14)
	mainLbl.TextStrokeTransparency = 0.15
	mainLbl.TextScaled = true
	mainLbl.ZIndex = 13
	mainLbl.Parent = btn

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, gradTop),
		ColorSequenceKeypoint.new(1, gradBot),
	})
	grad.Parent = mainLbl

	local subLbl = Instance.new("TextLabel")
	subLbl.Size = UDim2.new(0.9, 0, 0.28, 0)
	subLbl.Position = UDim2.fromScale(0.5, 0.84)
	subLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = ThemeConfig.Fonts.Mono
	subLbl.Text = subTextStr
	subLbl.TextColor3 = glowColor
	subLbl.TextStrokeTransparency = 0.25
	subLbl.TextScaled = true
	subLbl.ZIndex = 13
	subLbl.Parent = btn

	btn.MouseEnter:Connect(function()
		TweenService:Create(sc, TweenInfo.new(0.14, Enum.EasingStyle.Quad), { Scale = 1.14 }):Play()
		AudioController.PlaySFX("Hover", 1.08, 0.22)
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(sc, TweenInfo.new(0.14, Enum.EasingStyle.Quad), { Scale = 1.0 }):Play()
	end)

	return btn, sc
end

local function disconnectConns()
	if _clickConn then _clickConn:Disconnect(); _clickConn = nil end
	if _animConn then _animConn:Disconnect(); _animConn = nil end
	if _cardWobbleConn then _cardWobbleConn:Disconnect(); _cardWobbleConn = nil end
	if _floatBtnConn then _floatBtnConn:Disconnect(); _floatBtnConn = nil end
end

function StatLoss3DView.Cleanup()
	_runToken += 1
	disconnectConns()
	_busy = false
	_canClickTomb = false
	DialogueController.SetRestingTint(nil)
	StatLoss3DView.SetDioramaVisible(false)
end

function StatLoss3DView.ResetState()
	_busy = false
	_canClickTomb = false
end

function StatLoss3DView.Render(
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
	_busy = false
	_canClickTomb = false
	StatLoss3DView.SetDioramaVisible(true)
	CameraController.SetMode("StatLossFocus")
	DialogueController.SetRestingTint(Color3.fromRGB(196, 180, 224))

	if snap.completed then
		setArrowVisible(false)
		UIStyleUtil.CreateActionButton(stageContainer, "VOLTAR AO MAPA", UDim2.new(0, 220, 0, 44), UDim2.new(0.5, 0, 0.88, 0), {
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				StatLoss3DView.Cleanup()
				onExitDone()
			end,
		})
		return
	end

	local livingCount = 0
	for _, c in snap.deck do
		if isLivingCreature(c) then
			livingCount += 1
		end
	end

	setArrowVisible(true)

	-- Bobbing purple neon arrow centered in the tomb cross
	_elapsed = 0
	_animConn = RunService.RenderStepped:Connect(function(dt: number)
		if token ~= _runToken then
			return
		end
		_elapsed += dt
		local model = ensureGraveyardModel()
		if not model then
			return
		end
		local arrow = model:FindFirstChild("StatLossArrow3D")
		local hovering = _canClickTomb and (not _busy) and raycastTombClick(UserInputService:GetMouseLocation())
		if arrow then
			local bob = math.sin(_elapsed * 3.5) * 0.08
			local col = if hovering then PURPLE_HOVER else PURPLE_NEON
			for _, p in arrow:GetChildren() do
				if p:IsA("BasePart") then
					local off = p:GetAttribute("ArrowOffset")
					if typeof(off) == "CFrame" then
						p.CFrame = CFrame.new(0, ARROW_BASE_Y + bob, -0.44) * off
					end
					p.Color = col
				end
			end
		end
	end)

	local header = Instance.new("Frame")
	header.Name = "StatLossHeader"
	header.Size = UDim2.new(0.70, 0, 0, 46)
	header.Position = UDim2.new(0.5, 0, 0.025, 0)
	header.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(header, PURPLE_NEON)
	header.BackgroundTransparency = 0.20
	header.Visible = false
	header.Parent = stageContainer

	local hText = Instance.new("TextLabel")
	hText.Size = UDim2.new(0.94, 0, 0.85, 0)
	hText.Position = UDim2.fromScale(0.5, 0.5)
	hText.AnchorPoint = Vector2.new(0.5, 0.5)
	hText.BackgroundTransparency = 1
	hText.Font = ThemeConfig.Fonts.Title
	hText.TextColor3 = PURPLE_HOVER
	hText.TextScaled = true
	hText.Text = "PESO DA MALDIÇÃO — Clique na tumba apontada pela seta roxa"
	hText.Parent = header

	local function runTombSequence()
		if _busy or not _canClickTomb or token ~= _runToken then
			return
		end
		_busy = true
		_canClickTomb = false
		header.Visible = false
		setArrowVisible(false)

		local pickedSnap = sendAction({ action = "PickStatLossCard" })
		if token ~= _runToken then
			return
		end

		local workingSnap = pickedSnap or snap
		local targetUid = workingSnap.statLossCardUid
		local targetCard: CardInstance? = nil
		for _, c in workingSnap.deck do
			if c.uid == targetUid then
				targetCard = c
				break
			end
		end

		if not targetCard then
			DialogueController.PlaySequence("Criatura Misteriosa", VOICE_ACCENT, {
				"Não há criaturas vivas para carregar esta maldição...",
			}, { darkGradient = true, voicePitch = 0.48 })
			sendAction({ action = "NoStatLossTarget" })
			StatLoss3DView.Cleanup()
			onExitDone()
			return
		end

		-- Fade out the 3D graveyard scene into black-top / purple-bottom backdrop
		local backdrop = Instance.new("Frame")
		backdrop.Name = "StatLossCurseBackdrop"
		backdrop.Size = UDim2.new(1, 0, 1, 76)
		backdrop.Position = UDim2.new(0, 0, 0, -68)
		backdrop.BackgroundColor3 = Color3.new(1, 1, 1)
		backdrop.BackgroundTransparency = 1
		backdrop.BorderSizePixel = 0
		backdrop.ZIndex = 4
		backdrop.Parent = stageContainer

		local bgGrad = Instance.new("UIGradient")
		bgGrad.Rotation = 90
		bgGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0.0, Color3.fromRGB(4, 3, 6)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(16, 6, 26)),
			ColorSequenceKeypoint.new(1.0, Color3.fromRGB(92, 24, 146)),
		})
		bgGrad.Parent = backdrop

		TweenService:Create(backdrop, TweenInfo.new(0.85, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
			BackgroundTransparency = 0,
		}):Play()
		task.delay(0.55, function()
			if token == _runToken then
				StatLoss3DView.SetDioramaVisible(false)
			end
		end)

		local viewportLayer = Instance.new("Frame")
		viewportLayer.Size = UDim2.new(1, 0, 1, -76)
		viewportLayer.Position = UDim2.new(0, 0, 0, 68)
		viewportLayer.BackgroundTransparency = 1
		viewportLayer.ZIndex = 6
		viewportLayer.Parent = backdrop

		-- Drawn card rises from below wobbling & trembling
		local cardView = CardView.Create(viewportLayer, UDim2.fromOffset(200, 276), UDim2.new(0.5, 0, 1.32, 0), false)
		cardView.root.ZIndex = 10
		cardView.setData({
			name = targetCard.name,
			species = targetCard.species,
			race = targetCard.race,
			illustrationId = targetCard.illustrationId,
			attack = targetCard.attack,
			health = targetCard.maxHealth,
			cost = targetCard.cost,
			resourceType = targetCard.resourceType,
			sigils = targetCard.sigils,
			isMerged = isMergedCard(targetCard),
		})

		local cardScale = Instance.new("UIScale")
		cardScale.Scale = 1
		cardScale.Parent = cardView.root

		AudioController.PlaySFX("CardSelect", 0.78, 0.42)
		local riseY = 1.32
		local targetY = 0.44
		local riseStart = os.clock()
		local riseDur = 1.10
		local trembleMultiplier = 1.0
		local activeCard = true

		_cardWobbleConn = RunService.RenderStepped:Connect(function()
			if token ~= _runToken or not activeCard or not cardView.root.Parent then
				return
			end
			local t = os.clock() - riseStart
			local p = math.clamp(t / riseDur, 0, 1)
			local eased = 1 - math.pow(1 - p, 2.2)
			local curY = riseY + (targetY - riseY) * eased
			local swayX = math.sin(t * 4.2) * 14 * trembleMultiplier
			local swayRot = math.sin(t * 3.4) * 5.0 * trembleMultiplier
			local jx = (math.random() - 0.5) * 6.5 * trembleMultiplier
			local jy = (math.random() - 0.5) * 6.5 * trembleMultiplier
			cardView.root.Position = UDim2.new(0.5, math.floor(swayX + jx + 0.5), curY, math.floor(jy + 0.5))
			cardView.root.Rotation = swayRot + (math.random() - 0.5) * 2.4 * trembleMultiplier
		end)

		task.wait(riseDur + 0.15)
		if token ~= _runToken then
			return
		end

		-- Left: ATAQUE (blue -> dark blue gradient) | Right: VIDA (orange -> red gradient)
		local atkBtn = createFloatingGradientChoice(
			viewportLayer,
			"Ataque",
			`(-1 ⚔  •  Atual: {targetCard.attack})`,
			UDim2.new(0.20, 0, 0.44, 0),
			Color3.fromRGB(94, 202, 255),
			Color3.fromRGB(16, 48, 148),
			Color3.fromRGB(122, 212, 255)
		)
		local hpBtn = createFloatingGradientChoice(
			viewportLayer,
			"Vida",
			`(-1 ♥  •  Atual: {targetCard.maxHealth})`,
			UDim2.new(0.80, 0, 0.44, 0),
			Color3.fromRGB(255, 168, 34),
			Color3.fromRGB(218, 24, 30),
			Color3.fromRGB(255, 174, 86)
		)

		local choiceT = 0
		require(script.Parent.GamepadController).EnsureGroup(viewportLayer)
		require(script.Parent.GamepadController).FocusFirst(viewportLayer, atkBtn)
		_floatBtnConn = RunService.RenderStepped:Connect(function(dt: number)
			if token ~= _runToken then
				return
			end
			choiceT += dt
			if atkBtn.Parent then
				atkBtn.Position = UDim2.new(0.20, 0, 0.44, math.floor(math.sin(choiceT * 2.8) * 7))
			end
			if hpBtn.Parent then
				hpBtn.Position = UDim2.new(0.80, 0, 0.44, math.floor(math.cos(choiceT * 2.8) * 7))
			end
		end)

		local resolved = false
		local function handleStatChoice(stat: "Attack" | "Health")
			if resolved or token ~= _runToken then
				return
			end
			resolved = true
			if _floatBtnConn then
				_floatBtnConn:Disconnect()
				_floatBtnConn = nil
			end
			atkBtn:Destroy()
			hpBtn:Destroy()

			local willDie = (stat == "Health" and (targetCard :: CardInstance).maxHealth <= 1)

			if willDie then
				-- Lethal -1 HP on 1 HP card: camera zoom, heavier shake, cracks, leaf explosion, "Você é tão cruel quanto eu"
				trembleMultiplier = 2.6
				CameraController.SetMode("StatLossZoom")
				TweenService:Create(cardScale, TweenInfo.new(1.45, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
					Scale = 1.42,
				}):Play()

				-- Progressive jagged cracks appearing across the card
				local crackSpecs = {
					{ x = 0.34, y = 0.28, w = 0.04, h = 0.34, r = 24 },
					{ x = 0.44, y = 0.46, w = 0.04, h = 0.36, r = -28 },
					{ x = 0.62, y = 0.36, w = 0.04, h = 0.32, r = 36 },
					{ x = 0.52, y = 0.58, w = 0.38, h = 0.04, r = -14 },
					{ x = 0.46, y = 0.72, w = 0.04, h = 0.30, r = 18 },
					{ x = 0.64, y = 0.64, w = 0.04, h = 0.28, r = -42 },
				}
				for idx, cs in crackSpecs do
					if token ~= _runToken then return end
					local crack = Instance.new("Frame")
					crack.Size = UDim2.fromScale(cs.w, cs.h)
					crack.Position = UDim2.fromScale(cs.x, cs.y)
					crack.AnchorPoint = Vector2.new(0.5, 0.5)
					crack.Rotation = cs.r
					crack.BackgroundColor3 = Color3.fromRGB(24, 12, 32)
					crack.BorderSizePixel = 0
					crack.ZIndex = 24
					crack.Parent = cardView.root
					local csStroke = Instance.new("UIStroke")
					csStroke.Color = PURPLE_NEON
					csStroke.Thickness = 1.6
					csStroke.Parent = crack
					AudioController.PlaySFX("Hover", 0.52 + idx * 0.05, 0.34)
					CameraController.Shake(0.05 + idx * 0.025, 0.16)
					task.wait(0.22)
				end

				if token ~= _runToken then return end
				activeCard = false
				if _cardWobbleConn then _cardWobbleConn:Disconnect(); _cardWobbleConn = nil end

				sendAction({ action = "ApplyLoss", cardUid = (targetCard :: CardInstance).uid, stat = "Health" })

				cardView.root.Visible = false
				spawnLeavesExplosion(viewportLayer, 0.5, targetY)
				CameraController.Shake(0.26, 0.40)
				AudioController.PlaySFX("Cancel", 0.56, 0.62)
				CameraController.SetMode("StatLossFocus")

				task.wait(0.68)
				if token ~= _runToken then return end

				DialogueController.PlaySequence("Criatura Misteriosa", VOICE_ACCENT, {
					"Você é tão cruel quanto eu.",
				}, {
					darkGradient = true,
					voicePitch = 0.45,
				})
				if token ~= _runToken then return end
				StatLoss3DView.Cleanup()
				onExitDone()
			else
				-- Non-lethal -1 stat curse: purple death glow on Attack/Health badge + red number drops down, then card returns smoothly
				local nextSnap = sendAction({ action = "ApplyLoss", cardUid = (targetCard :: CardInstance).uid, stat = stat })
				activeCard = false
				if _cardWobbleConn then _cardWobbleConn:Disconnect(); _cardWobbleConn = nil end
				TweenService:Create(cardView.root, TweenInfo.new(0.25), {
					Position = UDim2.new(0.5, 0, targetY, 0),
					Rotation = 0,
				}):Play()

				local targetLbl = cardView.root:FindFirstChild(if stat == "Attack" then "AttackLabel" else "HealthLabel") :: TextLabel?
				if targetLbl then
					local deathAura = Instance.new("Frame")
					deathAura.Size = UDim2.new(1, 20, 1, 20)
					deathAura.Position = UDim2.fromScale(0.5, 0.5)
					deathAura.AnchorPoint = Vector2.new(0.5, 0.5)
					deathAura.BackgroundColor3 = PURPLE_NEON
					deathAura.BackgroundTransparency = 1
					deathAura.BorderSizePixel = 0
					deathAura.ZIndex = targetLbl.ZIndex + 1
					deathAura.Parent = targetLbl
					Instance.new("UICorner", deathAura).CornerRadius = UDim.new(0, 8)

					local dStroke = Instance.new("UIStroke")
					dStroke.Color = Color3.fromRGB(205, 92, 255)
					dStroke.Thickness = 2.8
					dStroke.Transparency = 1
					dStroke.Parent = targetLbl

					TweenService:Create(deathAura, TweenInfo.new(0.25), { BackgroundTransparency = 0.25 }):Play()
					TweenService:Create(dStroke, TweenInfo.new(0.25), { Transparency = 0 }):Play()

					-- Purple/black death smoke wisps rising from the stat seal
					for wi = 1, 8 do
						local wisp = Instance.new("Frame")
						wisp.Size = UDim2.fromOffset(12, 12)
						wisp.Position = UDim2.fromScale(0.5, 0.4)
						wisp.AnchorPoint = Vector2.new(0.5, 0.5)
						wisp.BackgroundColor3 = if wi % 2 == 0 then PURPLE_NEON else Color3.fromRGB(22, 12, 28)
						wisp.BackgroundTransparency = 0.15
						wisp.BorderSizePixel = 0
						wisp.ZIndex = targetLbl.ZIndex + 3
						wisp.Parent = targetLbl
						Instance.new("UICorner", wisp).CornerRadius = UDim.new(1, 0)
						TweenService:Create(wisp, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
							Position = UDim2.new(0.5, math.random(-26, 26), 0, math.random(-48, -18)),
							Size = UDim2.fromOffset(3, 3),
							BackgroundTransparency = 1,
						}):Play()
					end

					-- Red number drops down while updating stat
					AudioController.PlaySFX("Cancel", 0.72, 0.48)
					local dropNum = Instance.new("TextLabel")
					dropNum.Size = UDim2.fromOffset(60, 28)
					dropNum.Position = UDim2.fromScale(0.5, 0.5)
					dropNum.AnchorPoint = Vector2.new(0.5, 0.5)
					dropNum.BackgroundTransparency = 1
					dropNum.Font = ThemeConfig.Fonts.Title
					dropNum.Text = "-1"
					dropNum.TextColor3 = Color3.fromRGB(255, 42, 46)
					dropNum.TextStrokeTransparency = 0.1
					dropNum.TextScaled = true
					dropNum.ZIndex = targetLbl.ZIndex + 5
					dropNum.Parent = targetLbl

					local newAtk = math.max(0, (targetCard :: CardInstance).attack - (if stat == "Attack" then 1 else 0))
					local newHp = math.max(1, (targetCard :: CardInstance).maxHealth - (if stat == "Health" then 1 else 0))
					if nextSnap then
						for _, c in nextSnap.deck do
							if c.uid == (targetCard :: CardInstance).uid then
								newAtk = c.attack
								newHp = c.maxHealth
								break
							end
						end
					end

					local origCol = targetLbl.TextColor3
					local origPos = targetLbl.Position
					targetLbl.TextColor3 = Color3.fromRGB(255, 52, 58)
					targetLbl.Text = if stat == "Attack" then `⚔ {newAtk}` else `♥ {newHp}`

					TweenService:Create(targetLbl, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
						Position = origPos + UDim2.fromOffset(0, 8),
					}):Play()
					TweenService:Create(dropNum, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
						Position = UDim2.new(0.5, 0, 1.85, 18),
						TextTransparency = 1,
					}):Play()
					task.wait(0.30)
					TweenService:Create(targetLbl, TweenInfo.new(0.28, Enum.EasingStyle.Quad), {
						Position = origPos,
						TextColor3 = origCol,
					}):Play()
					TweenService:Create(deathAura, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
					TweenService:Create(dStroke, TweenInfo.new(0.35), { Transparency = 1 }):Play()
				end

				task.wait(0.55)
				if token ~= _runToken then return end

				-- Smoothly return card back to player's hand/deck, then return to map
				AudioController.PlaySFX("CardSelect", 0.72, 0.36)
				local downTw = TweenService:Create(
					cardView.root,
					TweenInfo.new(0.90, Enum.EasingStyle.Sine, Enum.EasingDirection.In),
					{ Position = UDim2.new(0.5, 0, 1.32, 0) }
				)
				downTw:Play()
				downTw.Completed:Wait()

				if token ~= _runToken then return end
				StatLoss3DView.Cleanup()
				onExitDone()
			end
		end

		atkBtn.Activated:Connect(function()
			handleStatChoice("Attack")
		end)
		hpBtn.Activated:Connect(function()
			handleStatChoice("Health")
		end)
	end

	-- Intro dialogue upon entering Graveyard
	task.spawn(function()
		task.wait(0.30)
		if token ~= _runToken then
			return
		end
		DialogueController.PlaySequence("Criatura Misteriosa", VOICE_ACCENT, {
			"Para ganhar algo, precisamos perder algo, não é esse o ditado?",
		}, {
			darkGradient = true,
			voicePitch = 0.48,
		})
		if token ~= _runToken then
			return
		end

		if livingCount == 0 then
			setArrowVisible(false)
			DialogueController.PlaySequence("Criatura Misteriosa", VOICE_ACCENT, {
				"Não há criaturas vivas para carregar esta maldição...",
			}, { darkGradient = true, voicePitch = 0.48 })
			sendAction({ action = "NoStatLossTarget" })
			StatLoss3DView.Cleanup()
			onExitDone()
			return
		end

		_canClickTomb = true
		header.Visible = true
	end)

	_clickConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if token ~= _runToken or _busy or not _canClickTomb then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonA and not gameProcessed then
			AudioController.PlaySFX("Confirm", 0.95, 0.4)
			task.spawn(runTombSequence)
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
		if raycastTombClick(pos) then
			AudioController.PlaySFX("Confirm", 0.95, 0.4)
			task.spawn(runTombSequence)
		end
	end)
end

return StatLoss3DView
