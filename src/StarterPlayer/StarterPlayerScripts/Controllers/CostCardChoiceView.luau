--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local CardView = require(script.Parent.CardView)
local DialogueController = require(script.Parent.DialogueController)
local GamepadController = require(script.Parent.GamepadController)
local PickThreeCardsView = require(script.Parent.PickThreeCardsView)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot
type CardInstance = GameTypes.CardInstance
type CostSlotOffer = GameTypes.CostSlotOffer

local CostCardChoiceView = {}

local BLOOD_ACCENT = ThemeConfig.Colors.BloodCrimson

local _runToken = 0
local _busy = false
local _animConn: RBXScriptConnection? = nil

local function buildCostOnlyBack(parent: Instance, offer: CostSlotOffer): Frame
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(24, 18, 18)
	back.BorderSizePixel = 0
	back.ZIndex = 10
	back.Parent = parent
	Instance.new("UICorner", back).CornerRadius = UDim.new(0, 6)

	local bStroke = Instance.new("UIStroke")
	bStroke.Color = if offer.resourceType == "Blood" then BLOOD_ACCENT else Color3.fromRGB(218, 206, 178)
	bStroke.Thickness = 2.6
	bStroke.Parent = back

	local inner = Instance.new("Frame")
	inner.Size = UDim2.fromScale(0.84, 0.88)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.BackgroundColor3 = Color3.fromRGB(32, 24, 24)
	inner.BorderSizePixel = 0
	inner.ZIndex = 11
	inner.Parent = back
	Instance.new("UICorner", inner).CornerRadius = UDim.new(0, 4)

	local symLabel = Instance.new("TextLabel")
	symLabel.Size = UDim2.fromScale(0.86, 0.36)
	symLabel.Position = UDim2.fromScale(0.5, 0.40)
	symLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	symLabel.BackgroundTransparency = 1
	symLabel.Font = ThemeConfig.Fonts.Title
	if offer.resourceType == "Blood" then
		symLabel.Text = string.rep("🩸", math.max(1, offer.cost))
		symLabel.TextColor3 = Color3.fromRGB(224, 42, 48)
	else
		symLabel.Text = "🦴"
		symLabel.TextColor3 = Color3.fromRGB(238, 226, 200)
	end
	symLabel.TextScaled = true
	symLabel.ZIndex = 12
	symLabel.Parent = inner

	local costTxt = Instance.new("TextLabel")
	costTxt.Size = UDim2.fromScale(0.88, 0.18)
	costTxt.Position = UDim2.fromScale(0.5, 0.72)
	costTxt.AnchorPoint = Vector2.new(0.5, 0.5)
	costTxt.BackgroundTransparency = 1
	costTxt.Font = ThemeConfig.Fonts.Mono
	costTxt.Text = string.upper(offer.label)
	costTxt.TextColor3 = if offer.resourceType == "Blood" then Color3.fromRGB(255, 134, 134) else ThemeConfig.Colors.BoneWhite
	costTxt.TextScaled = true
	costTxt.ZIndex = 12
	costTxt.Parent = inner

	return back
end

function CostCardChoiceView.Cleanup()
	_runToken += 1
	_busy = false
	if _animConn then
		_animConn:Disconnect()
		_animConn = nil
	end
	DialogueController.HidePromptBanner()
	DialogueController.SetRestingTint(nil)
	PickThreeCardsView.SetCandleSceneVisible(false)
end

function CostCardChoiceView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	CostCardChoiceView.Cleanup()
	_runToken += 1
	local token = _runToken
	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	_busy = false

	CameraController.SetMode("CandleEventFocus")
	PickThreeCardsView.SetCandleSceneVisible(true)
	DialogueController.SetRestingTint(BLOOD_ACCENT)

	local offers: { CostSlotOffer } = snap.costCardSlots or {
		{ cost = 1, resourceType = "Blood", label = "1 Sangue" },
		{ cost = 2, resourceType = "Blood", label = "2 Sangue" },
		{ cost = 0, resourceType = "Bones", label = "Ossos" },
	}

	local root = Instance.new("Frame")
	root.Name = "CostCardChoiceOverlay"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.ZIndex = 6
	root.Parent = stageContainer

	local xPositions = { 0.27, 0.50, 0.73 }
	local slots: { { btn: TextButton, scale: UIScale, baseX: number, phase: number, ready: boolean } } = {}
	local canSelect = false

	for i = 1, math.min(3, #offers) do
		local offer = offers[i]
		local btn = Instance.new("TextButton")
		btn.Name = `CostCardSlot_{i}`
		btn.Size = UDim2.fromOffset(172, 246)
		btn.Position = UDim2.fromScale(xPositions[i], -0.35)
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ZIndex = 10
		btn.Parent = root

		local sc = Instance.new("UIScale")
		sc.Scale = 1
		sc.Parent = btn

		buildCostOnlyBack(btn, offer)

		local entry = { btn = btn, scale = sc, baseX = xPositions[i], phase = i * 1.35, ready = false }
		table.insert(slots, entry)

		local function focusSlot()
			if not canSelect or _busy then return end
			TweenService:Create(sc, TweenInfo.new(0.14), { Scale = 1.08 }):Play()
			AudioController.PlaySFX("Hover", 1.02 + i * 0.04, 0.16)
		end
		local function unfocusSlot()
			if not canSelect or _busy then return end
			TweenService:Create(sc, TweenInfo.new(0.14), { Scale = 1.0 }):Play()
		end
		btn.MouseEnter:Connect(focusSlot)
		btn.SelectionGained:Connect(focusSlot)
		btn.MouseLeave:Connect(unfocusSlot)
		btn.SelectionLost:Connect(unfocusSlot)

		btn.Activated:Connect(function()
			if not canSelect or _busy or token ~= _runToken then
				return
			end
			_busy = true
			canSelect = false
			DialogueController.HidePromptBanner()

			task.spawn(function()
				local res = sendAction({ action = "PickCostSlot", slot = i })
				if token ~= _runToken then return end
				local reward: CardInstance? = if res then res.rewardCard else nil

				-- Unchosen cost cards glide slowly upward and disappear
				for j, other in slots do
					if j ~= i then
						other.ready = false
						TweenService:Create(other.btn, TweenInfo.new(0.68, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
							Position = UDim2.fromScale(other.baseX, -0.38),
						}):Play()
					end
				end

				-- Chosen card centers & flips to reveal the matching card
				AudioController.PlaySFX("CardSelect", 1.06, 0.45)
				TweenService:Create(btn, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Position = UDim2.fromScale(0.50, 0.45),
				}):Play()

				local flipOut = TweenService:Create(sc, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Scale = 0.10,
				})
				flipOut:Play()
				flipOut.Completed:Wait()
				if token ~= _runToken then return end

				btn:ClearAllChildren()
				local revSc = Instance.new("UIScale")
				revSc.Scale = 0.10
				revSc.Parent = btn

				if reward then
					local cv = CardView.Create(btn, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
					cv.setData({
						name = reward.name,
						species = reward.species,
						race = reward.race,
						illustrationId = reward.illustrationId,
						attack = reward.attack,
						health = reward.maxHealth,
						cost = reward.cost,
						resourceType = reward.resourceType,
						sigils = reward.sigils,
					})
				end

				local flipIn = TweenService:Create(revSc, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					Scale = 1.08,
				})
				flipIn:Play()
				flipIn.Completed:Wait()
				if token ~= _runToken then return end

				local cardName = if reward then reward.name else "Criatura"
				DialogueController.PlaySequence("Voz Misteriosa", BLOOD_ACCENT, {
					`É a carta {cardName}. O que você esperava?`,
				}, {
					voicePitch = 0.54,
				})
				if token ~= _runToken then return end

				AudioController.PlaySFX("CardSelect", 0.85, 0.35)
				local tuck = TweenService:Create(btn, TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
					Position = UDim2.fromScale(0.50, 1.30),
				})
				tuck:Play()
				tuck.Completed:Wait()
				if token ~= _runToken then return end

				CostCardChoiceView.Cleanup()
				onExitDone()
			end)
		end)
	end

	local elapsed = 0
	_animConn = RunService.RenderStepped:Connect(function(dt: number)
		elapsed += dt
		local candle = Workspace:FindFirstChild("DarkOmensRoom") and Workspace.DarkOmensRoom:FindFirstChild("SoloEventCandle3D")
		if candle then
			local flame = candle:FindFirstChild("CandleFlame") :: BasePart?
			local flLight = flame and flame:FindFirstChildOfClass("PointLight")
			if flame then
				flame.CFrame = CFrame.new(-1.05 + math.sin(elapsed * 8.5) * 0.015, 4.22 + math.sin(elapsed * 11) * 0.012, -1.25)
			end
			if flLight then
				flLight.Brightness = 1.85 + math.sin(elapsed * 7.2) * 0.25
			end
		end

		if not _busy then
			for _, s in slots do
				if s.ready and s.btn.Parent then
					local bob = math.sin(elapsed * 2.2 + s.phase) * 0.018
					s.btn.Position = UDim2.fromScale(s.baseX, 0.45 + bob)
				end
			end
		end
	end)

	task.spawn(function()
		task.wait(0.25)
		if token ~= _runToken then return end
		for idx, s in slots do
			AudioController.PlaySFX("CardSelect", 0.92 + idx * 0.06, 0.3)
			TweenService:Create(s.btn, TweenInfo.new(0.68, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
				Position = UDim2.fromScale(s.baseX, 0.45),
			}):Play()
			task.delay(0.70, function()
				s.ready = true
			end)
			task.wait(0.16)
			if token ~= _runToken then return end
		end
		task.wait(0.55)
		if token ~= _runToken then return end

		DialogueController.ShowPromptBanner("Voz Misteriosa", BLOOD_ACCENT, "Escolha entre essas 3 cartas... agora você decidirá apenas pelo custo delas.", {
			voicePitch = 0.54,
		})
		if token ~= _runToken then return end
		canSelect = true
		GamepadController.EnsureGroup(root)
		GamepadController.FocusFirst(root, slots[1] and slots[1].btn or nil)
	end)
end

return CostCardChoiceView
