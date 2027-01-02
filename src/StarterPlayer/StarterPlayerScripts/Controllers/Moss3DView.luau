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

local Moss3DView = {}

local SLOTH_COLOR = ThemeConfig.SinColors.Sloth
local MOSS_ARROW_COLOR = Color3.fromRGB(22, 138, 62) -- Dark neon green
local MOSS_ARROW_HOVER = Color3.fromRGB(52, 212, 102)
local MOSS_AMBIENT_TINT = Color3.fromRGB(142, 224, 166)
local DEFAULT_LIGHTING_TINT = Color3.fromRGB(240, 232, 222)
local ARROW_BASE_Y = 4.96

local _dialoguePlayed = false
local _busy = false
local _clickConn: RBXScriptConnection? = nil
local _animConn: RBXScriptConnection? = nil
local _elapsed = 0

local function ensureMossModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end

	local existing = room:FindFirstChild("MossDiorama3D")
	if existing and existing:IsA("Model") then
		return existing
	end

	local model = Instance.new("Model")
	model.Name = "MossDiorama3D"
	model.Parent = room

	local mossDark = Color3.fromRGB(28, 56, 32)
	local mossRich = Color3.fromRGB(46, 104, 52)
	local mossBright = Color3.fromRGB(68, 146, 72)
	local barkColor = Color3.fromRGB(66, 44, 28)
	local woodCutColor = Color3.fromRGB(142, 114, 78)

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

	-- 1. Forest moss floor covering the tabletop
	makePart("MossGroundBlanket", Vector3.new(8.85, 0.14, 5.35), CFrame.new(0, 3.56, 0), mossDark, Enum.Material.Grass)

	local mounds = {
		{ pos = Vector3.new(-2.80, 3.12, -0.35), size = Vector3.new(3.90, 1.44, 1.44), rot = Vector3.new(0, 80, 0), col = mossRich },
		{ pos = Vector3.new(2.85, 3.10, -0.25), size = Vector3.new(4.10, 1.50, 1.50), rot = Vector3.new(0, -76, 0), col = mossRich },
		{ pos = Vector3.new(0.05, 3.06, -1.80), size = Vector3.new(6.80, 1.58, 1.58), rot = Vector3.new(0, 2, 0), col = mossDark },
		{ pos = Vector3.new(-1.95, 3.20, 1.55), size = Vector3.new(3.20, 1.18, 1.18), rot = Vector3.new(0, -16, 0), col = mossRich },
		{ pos = Vector3.new(2.05, 3.18, 1.52), size = Vector3.new(3.20, 1.22, 1.22), rot = Vector3.new(0, 14, 0), col = mossDark },
	}
	for i, d in mounds do
		local cf = CFrame.new(d.pos) * CFrame.Angles(math.rad(d.rot.X), math.rad(d.rot.Y), math.rad(d.rot.Z))
		makePart(`MossTerrainRidge_{i}`, d.size, cf, d.col, Enum.Material.Grass, Enum.PartType.Cylinder)
	end

	-- Small flower meadow tufts around the mossy ground
	local flowerSpecs = {
		{ pos = Vector3.new(-1.65, 3.66, 0.72), col = Color3.fromRGB(246, 214, 72) },
		{ pos = Vector3.new(-1.32, 3.65, 1.05), col = Color3.fromRGB(238, 92, 92) },
		{ pos = Vector3.new(1.52, 3.66, 0.85), col = Color3.fromRGB(246, 238, 198) },
		{ pos = Vector3.new(1.88, 3.67, 0.42), col = Color3.fromRGB(246, 214, 72) },
		{ pos = Vector3.new(-1.45, 3.68, -0.95), col = Color3.fromRGB(246, 238, 198) },
		{ pos = Vector3.new(1.60, 3.68, -1.02), col = Color3.fromRGB(238, 92, 92) },
	}
	for i, fl in flowerSpecs do
		makePart(`MossFlowerStem_{i}`, Vector3.new(0.03, 0.14, 0.03), CFrame.new(fl.pos), mossBright, Enum.Material.Grass)
		makePart(`MossFlowerPetal_{i}`, Vector3.new(0.11, 0.04, 0.11), CFrame.new(fl.pos + Vector3.new(0, 0.08, 0)), fl.col, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
	end

	-- Background tree saplings around the back & corners
	local saplingSpots = {
		Vector3.new(-3.2, 3.60, -2.05),
		Vector3.new(3.25, 3.60, -2.00),
		Vector3.new(-3.65, 3.60, -0.45),
		Vector3.new(3.65, 3.60, -0.40),
	}
	for i, sp in saplingSpots do
		local trunkCF = CFrame.new(sp + Vector3.new(0, 0.52, 0)) * CFrame.Angles(0, 0, math.rad(90))
		makePart(`MossSaplingTrunk_{i}`, Vector3.new(1.05, 0.16, 0.16), trunkCF, barkColor, Enum.Material.Wood, Enum.PartType.Cylinder)
		makePart(`MossSaplingCrownA_{i}`, Vector3.new(0.82, 0.82, 0.82), CFrame.new(sp + Vector3.new(0, 1.15, 0)), mossRich, Enum.Material.Grass, Enum.PartType.Ball)
		makePart(`MossSaplingCrownB_{i}`, Vector3.new(0.58, 0.58, 0.58), CFrame.new(sp + Vector3.new(0.18, 1.48, -0.06)), mossBright, Enum.Material.Grass, Enum.PartType.Ball)
	end

	-- 2. Central Mossy Fallen Tree Log (clicking it rests!)
	local logCF = CFrame.new(0, 3.92, 0.08) * CFrame.Angles(0, math.rad(6), 0)
	makePart("MossCentralLog", Vector3.new(2.55, 0.92, 0.92), logCF, barkColor, Enum.Material.Wood, Enum.PartType.Cylinder)
	makePart("MossLogCutEndL", Vector3.new(2.58, 0.74, 0.74), logCF, woodCutColor, Enum.Material.WoodPlanks, Enum.PartType.Cylinder)

	-- Soft lush moss cushions draped on top of the central log
	for i, xOff in { -0.58, 0.02, 0.62 } do
		makePart(`MossCushion_{i}`, Vector3.new(0.76, 0.34, 0.78), logCF * CFrame.new(xOff, 0.34, 0), mossBright, Enum.Material.Grass, Enum.PartType.Ball)
	end
	makePart("MossLogClickHit", Vector3.new(2.75, 1.15, 1.18), CFrame.new(0, 4.02, 0.08), mossBright, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)

	-- Burst emitters inside the log for colorful spore explosion (yellow, green, red)
	local burstHost = makePart("MossBurstHost", Vector3.new(1.8, 0.2, 0.6), CFrame.new(0, 4.35, 0.08), mossBright, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	local burstSpecs = {
		{ name = "SporeBurstYellow", color = Color3.fromRGB(250, 224, 62) },
		{ name = "SporeBurstGreen", color = Color3.fromRGB(74, 236, 102) },
		{ name = "SporeBurstRed", color = Color3.fromRGB(234, 72, 72) },
	}
	for _, bs in burstSpecs do
		local pe = Instance.new("ParticleEmitter")
		pe.Name = bs.name
		pe.Enabled = false
		pe.LightEmission = 0.75
		pe.Color = ColorSequence.new(bs.color)
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.06),
			NumberSequenceKeypoint.new(0.35, 0.14),
			NumberSequenceKeypoint.new(1, 0.02),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.75, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Lifetime = NumberRange.new(0.9, 1.55)
		pe.Rate = 0
		pe.Speed = NumberRange.new(2.2, 4.6)
		pe.EmissionDirection = Enum.NormalId.Top
		pe.SpreadAngle = Vector2.new(68, 68)
		pe.Acceleration = Vector3.new(0, -2.6, 0)
		pe.Parent = burstHost
	end

	-- 3. Falling green spores overhead
	local sporeHost = makePart("MossSporesCeiling", Vector3.new(9.2, 0.2, 6.2), CFrame.new(0, 7.25, -0.15), mossBright, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	local fallingPe = Instance.new("ParticleEmitter")
	fallingPe.Name = "MossFallingSpores"
	fallingPe.Enabled = false
	fallingPe.LightEmission = 0.65
	fallingPe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(118, 244, 134)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(48, 178, 92)),
	})
	fallingPe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.045),
		NumberSequenceKeypoint.new(0.5, 0.085),
		NumberSequenceKeypoint.new(1, 0.03),
	})
	fallingPe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.15),
		NumberSequenceKeypoint.new(0.85, 0.28),
		NumberSequenceKeypoint.new(1, 1),
	})
	fallingPe.Lifetime = NumberRange.new(2.8, 4.2)
	fallingPe.Rate = 38
	fallingPe.Speed = NumberRange.new(0.65, 1.35)
	fallingPe.EmissionDirection = Enum.NormalId.Bottom
	fallingPe.SpreadAngle = Vector2.new(18, 18)
	fallingPe.Acceleration = Vector3.new(0.18, -0.35, 0.08)
	fallingPe.Parent = sporeHost

	-- Green ambient light over the mossy trunk
	local lightHost = makePart("MossLightHost", Vector3.new(0.1, 0.1, 0.1), CFrame.new(0, 5.85, 0.55), mossBright, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	local greenLight = Instance.new("PointLight")
	greenLight.Name = "MossGreenLight"
	greenLight.Color = Color3.fromRGB(116, 224, 146)
	greenLight.Range = 15
	greenLight.Brightness = 2.0
	greenLight.Shadows = true
	greenLight.Enabled = false
	greenLight.Parent = lightHost

	-- 4. Dark neon green arrow pointing to click the mossy trunk
	local arrowModel = Instance.new("Model")
	arrowModel.Name = "MossArrow3D"
	arrowModel.Parent = model

	local arrowParts: { { name: string, size: Vector3, offset: CFrame } } = {
		{ name = "ArrowShaft", size = Vector3.new(0.11, 0.42, 0.11), offset = CFrame.new(0, 0.22, 0) },
		{ name = "ArrowTip", size = Vector3.new(0.16, 0.16, 0.12), offset = CFrame.new(0, -0.05, 0) * CFrame.Angles(0, 0, math.rad(45)) },
		{ name = "ArrowWingL", size = Vector3.new(0.28, 0.10, 0.11), offset = CFrame.new(-0.11, 0.04, 0) * CFrame.Angles(0, 0, math.rad(-42)) },
		{ name = "ArrowWingR", size = Vector3.new(0.28, 0.10, 0.11), offset = CFrame.new(0.11, 0.04, 0) * CFrame.Angles(0, 0, math.rad(42)) },
	}
	local arrowAnchor = CFrame.new(0, ARROW_BASE_Y, 0.08)
	for idx, spec in arrowParts do
		local p = makePart(spec.name, spec.size, arrowAnchor * spec.offset, MOSS_ARROW_COLOR, Enum.Material.Neon, Enum.PartType.Block, 0, arrowModel)
		p:SetAttribute("ArrowOffset", spec.offset)
		if idx == 1 then
			local aLight = Instance.new("PointLight")
			aLight.Name = "MossArrowGlow"
			aLight.Color = MOSS_ARROW_COLOR
			aLight.Range = 7
			aLight.Brightness = 1.6
			aLight.Enabled = false
			aLight.Parent = p

			local bbg = Instance.new("BillboardGui")
			bbg.Name = "MossArrowGui"
			bbg.Size = UDim2.fromOffset(162, 28)
			bbg.StudsOffset = Vector3.new(0, 0.48, 0)
			bbg.AlwaysOnTop = true
			bbg.Enabled = false
			bbg.Parent = p

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.BackgroundColor3 = ThemeConfig.Colors.AbyssBlack
			lbl.BackgroundTransparency = 0.25
			lbl.Font = ThemeConfig.Fonts.Title
			lbl.Text = "CLIQUE NO TRONCO"
			lbl.TextColor3 = Color3.fromRGB(118, 238, 152)
			lbl.TextStrokeTransparency = 0.2
			lbl.TextScaled = true
			lbl.Parent = bbg
			Instance.new("UICorner", lbl).CornerRadius = UDim.new(0, 5)
			local st = Instance.new("UIStroke")
			st.Color = MOSS_ARROW_COLOR
			st.Thickness = 1.5
			st.Parent = lbl
		end
	end

	return model
end

function Moss3DView.SetDioramaVisible(visible: boolean)
	local model = ensureMossModel()
	if not model then
		return
	end
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local shownTrans = desc:GetAttribute("ShownTransparency")
			local targetTrans = if type(shownTrans) == "number" then shownTrans else 0
			desc.Transparency = if visible then targetTrans else 1
			if desc.Name == "MossLogClickHit"
				or desc.Name == "MossCentralLog"
				or string.sub(desc.Name, 1, 12) == "MossCushion_"
				or string.sub(desc.Name, 1, 5) == "Arrow"
			then
				desc.CanQuery = visible
			end
		elseif desc:IsA("BillboardGui") then
			desc.Enabled = visible
		elseif desc:IsA("PointLight") then
			desc.Enabled = visible
		elseif desc:IsA("ParticleEmitter") then
			if desc.Name == "MossFallingSpores" then
				desc.Enabled = visible
			end
		end
	end

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		local targetTint = if visible then MOSS_AMBIENT_TINT else DEFAULT_LIGHTING_TINT
		TweenService:Create(cc, TweenInfo.new(0.45), { TintColor = targetTint }):Play()
	end
	DialogueController.SetRestingTint(if visible then MOSS_AMBIENT_TINT else nil)
end

local function setArrowVisible(visible: boolean)
	local model = ensureMossModel()
	local arrow = if model then model:FindFirstChild("MossArrow3D") else nil
	if not arrow then
		return
	end
	for _, desc in arrow:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Transparency = if visible then 0 else 1
			desc.CanQuery = visible
		elseif desc:IsA("PointLight") or desc:IsA("BillboardGui") then
			desc.Enabled = visible
		end
	end
end

local function emitSporeBurst()
	local model = ensureMossModel()
	local burstHost = if model then model:FindFirstChild("MossBurstHost") else nil
	if not burstHost then
		return
	end
	for _, ch in burstHost:GetChildren() do
		if ch:IsA("ParticleEmitter") then
			ch:Emit(24)
		end
	end
end

local function raycastLogOrArrow(screenPos: Vector2): boolean
	local model = ensureMossModel()
	local cam = Workspace.CurrentCamera
	if not model or not cam then
		return false
	end

	local targets: { Instance } = {}
	for _, ch in model:GetDescendants() do
		if ch:IsA("BasePart") and (ch.Name == "MossLogClickHit"
			or ch.Name == "MossCentralLog"
			or string.sub(ch.Name, 1, 12) == "MossCushion_"
			or string.sub(ch.Name, 1, 5) == "Arrow")
		then
			table.insert(targets, ch)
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
	if _clickConn then _clickConn:Disconnect(); _clickConn = nil end
	if _animConn then _animConn:Disconnect(); _animConn = nil end
end

function Moss3DView.Cleanup()
	disconnectConns()
	_dialoguePlayed = false
	_busy = false
	Moss3DView.SetDioramaVisible(false)
end

function Moss3DView.ResetState()
	_dialoguePlayed = false
	_busy = false
end

function Moss3DView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	disconnectConns()
	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	Moss3DView.SetDioramaVisible(true)
	CameraController.SetMode("MossFocus")

	local header = Instance.new("Frame")
	header.Name = "MossHeader"
	header.Size = UDim2.new(0.76, 0, 0, 52)
	header.Position = UDim2.new(0.5, 0, 0.025, 0)
	header.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(header, SLOTH_COLOR)
	header.BackgroundTransparency = 0.16
	header.Parent = stageContainer

	local hText = Instance.new("TextLabel")
	hText.Size = UDim2.new(0.95, 0, 0.85, 0)
	hText.Position = UDim2.fromScale(0.5, 0.5)
	hText.AnchorPoint = Vector2.new(0.5, 0.5)
	hText.BackgroundTransparency = 1
	hText.Font = ThemeConfig.Fonts.Title
	hText.TextScaled = true
	hText.TextColor3 = Color3.fromRGB(132, 232, 168)
	hText.Parent = header

	if snap.completed then
		setArrowVisible(false)
		hText.Text = snap.resultMessage or "Você descansou sobre o musgo."
		UIStyleUtil.CreateActionButton(stageContainer, "VOLTAR AO MAPA", UDim2.new(0, 220, 0, 44), UDim2.new(0.5, 0, 0.88, 0), {
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				Moss3DView.Cleanup()
				onExitDone()
			end,
		})
		return
	end

	setArrowVisible(true)
	hText.Text = "BANCO DE MUSGO — Clique no tronco central para descansar e recuperar as forças"

	local restBtn = UIStyleUtil.CreateActionButton(stageContainer, "DESCANSAR NO TRONCO", UDim2.new(0, 235, 0, 42), UDim2.new(0.5, 0, 0.92, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 0.92, 0.25) end,
	})

	local function triggerRest()
		if _busy or snap.completed then
			return
		end
		_busy = true
		setArrowVisible(false)
		restBtn.Visible = false
		AudioController.PlaySFX("CardSelect", 1.05, 0.45)
		emitSporeBurst()
		CameraController.Shake(0.08, 0.22)

		local nextSnap = sendAction({ action = "Rest" })
		if not nextSnap then
			_busy = false
			setArrowVisible(true)
			restBtn.Visible = true
			return
		end

		local cardName = nextSnap.rewardCardName or "uma criatura"
		task.wait(0.45)
		header.Visible = false
		DialogueController.PlaySequence("A Preguiça", SLOTH_COLOR, {
			`Foi um belo descanso, não? Você ganhou +5 moedas e sua carta {cardName} ganhou +1 de vida... sem custo nenhum para pesar sua mão.`,
		})

		-- Rise the randomly upgraded card from the deck, pulse its heart with glowing green & +1 HP, then return it
		local upgradedCard = nextSnap.rewardCard
		if upgradedCard then
			local preHp = math.max(1, upgradedCard.maxHealth - 1)
			local cardView = CardView.Create(stageContainer, UDim2.fromOffset(194, 268), UDim2.new(0.5, 0, 1.32, 0), false)
			cardView.root.ZIndex = 12
			cardView.setData({
				name = upgradedCard.name,
				species = upgradedCard.species,
				race = upgradedCard.race,
				illustrationId = upgradedCard.illustrationId,
				attack = upgradedCard.attack,
				health = preHp,
				cost = upgradedCard.cost,
				resourceType = upgradedCard.resourceType,
				sigils = upgradedCard.sigils,
				isMerged = upgradedCard.permanentModifiers ~= nil and table.find(upgradedCard.permanentModifiers, "Merged") ~= nil,
			})

			AudioController.PlaySFX("CardSelect", 0.92, 0.42)
			local riseTw = TweenService:Create(
				cardView.root,
				TweenInfo.new(0.85, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
				{ Position = UDim2.new(0.5, 0, 0.42, 0) }
			)
			riseTw:Play()
			riseTw.Completed:Wait()

			local hpLabel = cardView.root:FindFirstChild("HealthLabel") :: TextLabel?
			if hpLabel then
				local hpScale = hpLabel:FindFirstChildOfClass("UIScale")
				if not hpScale then
					hpScale = Instance.new("UIScale")
					hpScale.Scale = 1
					hpScale.Parent = hpLabel
				end

				local greenGlow = Instance.new("Frame")
				greenGlow.Name = "MossHeartGreenGlow"
				greenGlow.Size = UDim2.new(1, 18, 1, 18)
				greenGlow.Position = UDim2.fromScale(0.5, 0.5)
				greenGlow.AnchorPoint = Vector2.new(0.5, 0.5)
				greenGlow.BackgroundColor3 = Color3.fromRGB(54, 246, 114)
				greenGlow.BackgroundTransparency = 1
				greenGlow.BorderSizePixel = 0
				greenGlow.ZIndex = hpLabel.ZIndex + 1
				greenGlow.Parent = hpLabel
				Instance.new("UICorner", greenGlow).CornerRadius = UDim.new(0, 8)

				local hpStroke = Instance.new("UIStroke")
				hpStroke.Color = Color3.fromRGB(82, 255, 138)
				hpStroke.Thickness = 2.8
				hpStroke.Transparency = 1
				hpStroke.Parent = hpLabel

				local plusOne = Instance.new("TextLabel")
				plusOne.Size = UDim2.fromOffset(72, 28)
				plusOne.Position = UDim2.new(0.5, 0, 0, -8)
				plusOne.AnchorPoint = Vector2.new(0.5, 1)
				plusOne.BackgroundTransparency = 1
				plusOne.Font = ThemeConfig.Fonts.Title
				plusOne.Text = "+1 ♥"
				plusOne.TextColor3 = Color3.fromRGB(92, 255, 138)
				plusOne.TextStrokeTransparency = 0.15
				plusOne.TextTransparency = 1
				plusOne.TextScaled = true
				plusOne.ZIndex = hpLabel.ZIndex + 4
				plusOne.Parent = hpLabel

				-- Pulse heart bigger & smaller with bright neon green glow, then increment HP +1
				TweenService:Create(greenGlow, TweenInfo.new(0.25), { BackgroundTransparency = 0.35 }):Play()
				TweenService:Create(hpStroke, TweenInfo.new(0.25), { Transparency = 0 }):Play()

				local p1 = TweenService:Create(hpScale :: UIScale, TweenInfo.new(0.22, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Scale = 1.36 })
				p1:Play(); p1.Completed:Wait()
				local p2 = TweenService:Create(hpScale :: UIScale, TweenInfo.new(0.18, Enum.EasingStyle.Sine, Enum.EasingDirection.In), { Scale = 0.96 })
				p2:Play(); p2.Completed:Wait()
				local p3 = TweenService:Create(hpScale :: UIScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.46 })
				p3:Play(); p3.Completed:Wait()

				AudioController.PlaySFX("Confirm", 1.22, 0.45)
				hpLabel.Text = `♥ {upgradedCard.maxHealth}`
				hpLabel.BackgroundColor3 = Color3.fromRGB(48, 206, 94)
				plusOne.TextTransparency = 0
				TweenService:Create(plusOne, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Position = UDim2.new(0.5, 0, 0, -34),
					TextTransparency = 1,
				}):Play()

				local p4 = TweenService:Create(hpScale :: UIScale, TweenInfo.new(0.26, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 })
				p4:Play(); p4.Completed:Wait()
				TweenService:Create(hpLabel, TweenInfo.new(0.35), { BackgroundColor3 = ThemeConfig.Colors.BloodCrimson }):Play()
				TweenService:Create(greenGlow, TweenInfo.new(0.38), { BackgroundTransparency = 1 }):Play()
				TweenService:Create(hpStroke, TweenInfo.new(0.38), { Transparency = 1 }):Play()
				task.wait(0.45)
			else
				task.wait(0.5)
			end

			AudioController.PlaySFX("CardSelect", 0.78, 0.36)
			local downTw = TweenService:Create(
				cardView.root,
				TweenInfo.new(0.82, Enum.EasingStyle.Sine, Enum.EasingDirection.In),
				{ Position = UDim2.new(0.5, 0, 1.32, 0) }
			)
			downTw:Play()
			downTw.Completed:Wait()
		end

		_busy = false
		Moss3DView.Cleanup()
		onExitDone()
	end

	restBtn.Activated:Connect(function()
		task.spawn(triggerRest)
	end)

	_animConn = RunService.RenderStepped:Connect(function(dt: number)
		_elapsed += dt
		local model = ensureMossModel()
		if not model or not stageContainer.Visible then
			return
		end
		local arrow = model:FindFirstChild("MossArrow3D")
		local hovering = (not _busy) and (not snap.completed) and raycastLogOrArrow(UserInputService:GetMouseLocation())
		if arrow and not snap.completed and not _busy then
			local bobY = ARROW_BASE_Y + math.sin(_elapsed * 3.1) * 0.08
			local anchorCF = CFrame.new(0, bobY, 0.08)
			local arrowColor = if hovering then MOSS_ARROW_HOVER else MOSS_ARROW_COLOR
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
		for _, ch in model:GetChildren() do
			if string.sub(ch.Name, 1, 12) == "MossCushion_" and ch:IsA("BasePart") then
				ch.Color = if hovering then Color3.fromRGB(92, 188, 96) else Color3.fromRGB(68, 146, 72)
			end
		end
	end)

	_clickConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if not stageContainer.Visible or _busy or snap.completed then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonA and not gameProcessed then
			task.spawn(triggerRest)
			return
		end
		if gameProcessed or SeloJournalController.IsBlockingClick() then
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
		if raycastLogOrArrow(pos) then
			task.spawn(triggerRest)
		end
	end)

	-- Sloth interrupts once when entering the Moss Bank event
	if not _dialoguePlayed and not snap.completed then
		_dialoguePlayed = true
		_busy = true
		header.Visible = false
		restBtn.Visible = false
		task.spawn(function()
			task.wait(0.28)
			DialogueController.PlaySequence("A Preguiça", SLOTH_COLOR, {
				"Bocejo... você corre rápido demais. Parece que precisa descansar um pouco...",
				"Sente no tronco coberto de musgo diante de você e relaxe um pouco... não há pressa alguma aqui.",
			})
			if header.Parent then header.Visible = true end
			if restBtn.Parent then restBtn.Visible = true end
			_busy = false
			GamepadController.FocusFirst(stageContainer, restBtn)
		end)
	elseif not snap.completed then
		GamepadController.FocusFirst(stageContainer, restBtn)
	end
end

return Moss3DView