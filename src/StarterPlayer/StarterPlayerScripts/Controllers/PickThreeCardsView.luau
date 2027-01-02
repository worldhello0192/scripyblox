--!strict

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
local SeloJournalController = require(script.Parent.SeloJournalController)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot
type CardInstance = GameTypes.CardInstance

local PickThreeCardsView = {}

local VOICE_COLOR = ThemeConfig.Colors.CandleAmber
local DEFAULT_TINT = Color3.fromRGB(240, 232, 222)

local _runToken = 0
local _busy = false
local _animConn: RBXScriptConnection? = nil

local function ensureSoloCandleModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end
	local existing = room:FindFirstChild("SoloEventCandle3D")
	if existing and existing:IsA("Model") then
		return existing
	end

	local model = Instance.new("Model")
	model.Name = "SoloEventCandle3D"
	model.Parent = room

	local wax = Instance.new("Part")
	wax.Name = "CandleWax"
	wax.Anchored = true
	wax.CanCollide = false
	wax.CanQuery = false
	wax.Shape = Enum.PartType.Cylinder
	wax.Material = Enum.Material.SmoothPlastic
	wax.Color = Color3.fromRGB(224, 210, 182)
	wax.Size = Vector3.new(0.62, 0.24, 0.24)
	wax.CFrame = CFrame.new(-1.05, 3.81, -1.25) * CFrame.Angles(0, 0, math.rad(90))
	wax.Transparency = 1
	wax:SetAttribute("ShownTr", 0)
	wax.Parent = model

	local holder = Instance.new("Part")
	holder.Name = "CandleBrassDish"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.Shape = Enum.PartType.Cylinder
	holder.Material = Enum.Material.Metal
	holder.Color = Color3.fromRGB(118, 92, 46)
	holder.Size = Vector3.new(0.06, 0.56, 0.56)
	holder.CFrame = CFrame.new(-1.05, 3.53, -1.25) * CFrame.Angles(0, 0, math.rad(90))
	holder.Transparency = 1
	holder:SetAttribute("ShownTr", 0)
	holder.Parent = model

	local flame = Instance.new("Part")
	flame.Name = "CandleFlame"
	flame.Anchored = true
	flame.CanCollide = false
	flame.CanQuery = false
	flame.Shape = Enum.PartType.Ball
	flame.Material = Enum.Material.Neon
	flame.Color = Color3.fromRGB(255, 196, 86)
	flame.Size = Vector3.new(0.11, 0.20, 0.11)
	flame.CFrame = CFrame.new(-1.05, 4.22, -1.25)
	flame.Transparency = 1
	flame:SetAttribute("ShownTr", 0)
	flame.Parent = model

	local light = Instance.new("PointLight")
	light.Name = "SoloCandleLight"
	light.Color = Color3.fromRGB(255, 178, 84)
	light.Brightness = 1.9
	light.Range = 9.0
	light.Enabled = false
	light.Parent = flame

	return model
end

function PickThreeCardsView.SetCandleSceneVisible(visible: boolean)
	local model = ensureSoloCandleModel()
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

	-- Fade room lights so only the single candle illuminates the dark table
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if room then
		for _, l in room:GetDescendants() do
			if l:IsA("PointLight") and (not model or not l:IsDescendantOf(model)) then
				if visible then
					if l:GetAttribute("PreCandleEnabled") == nil then
						l:SetAttribute("PreCandleEnabled", l.Enabled)
					end
					l.Enabled = false
				else
					local prev = l:GetAttribute("PreCandleEnabled")
					if prev ~= nil then
						l.Enabled = prev == true
					end
				end
			end
		end
	end

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		local tint = if visible then Color3.fromRGB(168, 152, 132) else DEFAULT_TINT
		TweenService:Create(cc, TweenInfo.new(0.45), { TintColor = tint }):Play()
	end
end

local function createMysteryBack(parent: Instance): Frame
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(24, 20, 18)
	back.BorderSizePixel = 0
	back.ZIndex = 10
	back.Parent = parent
	Instance.new("UICorner", back).CornerRadius = UDim.new(0, 6)

	local bStroke = Instance.new("UIStroke")
	bStroke.Color = Color3.fromRGB(178, 146, 94)
	bStroke.Thickness = 2.4
	bStroke.Parent = back

	local inner = Instance.new("Frame")
	inner.Size = UDim2.fromScale(0.84, 0.88)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.BackgroundColor3 = Color3.fromRGB(34, 26, 22)
	inner.BorderSizePixel = 0
	inner.ZIndex = 11
	inner.Parent = back
	Instance.new("UICorner", inner).CornerRadius = UDim.new(0, 4)

	local inStroke = Instance.new("UIStroke")
	inStroke.Color = Color3.fromRGB(118, 92, 60)
	inStroke.Thickness = 1.4
	inStroke.Parent = inner

	local emblem = Instance.new("TextLabel")
	emblem.Size = UDim2.fromScale(0.8, 0.45)
	emblem.Position = UDim2.fromScale(0.5, 0.48)
	emblem.AnchorPoint = Vector2.new(0.5, 0.5)
	emblem.BackgroundTransparency = 1
	emblem.Font = ThemeConfig.Fonts.Title
	emblem.Text = "?"
	emblem.TextColor3 = Color3.fromRGB(224, 182, 108)
	emblem.TextScaled = true
	emblem.ZIndex = 12
	emblem.Parent = inner

	return back
end

function PickThreeCardsView.Cleanup()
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

function PickThreeCardsView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	PickThreeCardsView.Cleanup()
	_runToken += 1
	local token = _runToken
	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	_busy = false

	CameraController.SetMode("CandleEventFocus")
	PickThreeCardsView.SetCandleSceneVisible(true)
	DialogueController.SetRestingTint(VOICE_COLOR)

	local root = Instance.new("Frame")
	root.Name = "PickThreeCardsOverlay"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.ZIndex = 6
	root.Parent = stageContainer

	local xPositions = { 0.27, 0.50, 0.73 }
	local slots: { { btn: TextButton, scale: UIScale, baseX: number, phase: number, ready: boolean } } = {}
	local canSelect = false

	for i = 1, 3 do
		local btn = Instance.new("TextButton")
		btn.Name = `MysteryCardSlot_{i}`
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

		createMysteryBack(btn)

		local entry = { btn = btn, scale = sc, baseX = xPositions[i], phase = i * 1.4, ready = false }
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
				local res = sendAction({ action = "PickCard", slot = i })
				if token ~= _runToken then return end
				local reward: CardInstance? = if res then res.rewardCard else nil

				-- Dissolve the other 2 unselected cards
				for j, other in slots do
					if j ~= i then
						other.ready = false
						TweenService:Create(other.scale, TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
							Scale = 0.02,
						}):Play()
						task.delay(0.4, function()
							if other.btn.Parent then
								other.btn.Visible = false
							end
						end)
					end
				end

				-- Flip chosen card & reveal the card from across the maps
				AudioController.PlaySFX("CardSelect", 1.08, 0.45)
				local sqOut = TweenService:Create(sc, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Scale = 0.12,
				})
				sqOut:Play()
				sqOut.Completed:Wait()
				if token ~= _runToken then return end

				btn:ClearAllChildren()
				local revealSc = Instance.new("UIScale")
				revealSc.Scale = 0.12
				revealSc.Parent = btn

				if reward then
					btn.Active = false
					local cv = CardView.Create(btn, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
					cv.root.ZIndex = 16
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

				TweenService:Create(btn, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Position = UDim2.fromScale(0.50, 0.43),
				}):Play()
				local sqIn = TweenService:Create(revealSc, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					Scale = 1.08,
				})
				sqIn:Play()
				sqIn.Completed:Wait()
				if token ~= _runToken then return end

				local msg = if reward then `{reward.name} agora faz parte do seu baralho.` else "Carta recolhida."
				DialogueController.PlaySequence("Voz Misteriosa", VOICE_COLOR, { msg }, {
					voicePitch = 0.54,
				})
				if token ~= _runToken then return end

				if reward and reward.sigils and #reward.sigils > 0 then
					local pickPrompt = Instance.new("TextLabel")
					pickPrompt.Size = UDim2.new(0, 446, 0, 34)
					pickPrompt.Position = UDim2.new(0.5, 0, 0.72, 0)
					pickPrompt.AnchorPoint = Vector2.new(0.5, 0.5)
					pickPrompt.BackgroundColor3 = Color3.fromRGB(20, 16, 12)
					pickPrompt.BackgroundTransparency = 0.14
					pickPrompt.Font = ThemeConfig.Fonts.Mono
					pickPrompt.Text = "✦ CLIQUE NA CARTA PARA GUARDAR (OU NO SELO PARA LER) ✦"
					pickPrompt.TextColor3 = ThemeConfig.Colors.CandleAmber
					pickPrompt.TextSize = 14
					pickPrompt.ZIndex = 24
					pickPrompt.Parent = root
					Instance.new("UICorner", pickPrompt).CornerRadius = UDim.new(0, 6)

					local claimBtn = Instance.new("TextButton")
					claimBtn.Size = UDim2.fromScale(1, 1)
					claimBtn.BackgroundTransparency = 1
					claimBtn.Text = ""
					claimBtn.AutoButtonColor = false
					claimBtn.ZIndex = 12
					claimBtn.Parent = btn

					local doneClaim = false
					local claimConn: RBXScriptConnection? = nil
					local function finishClaim()
						if doneClaim then return end
						doneClaim = true
						if claimConn then claimConn:Disconnect(); claimConn = nil end
					end
					claimBtn.Activated:Connect(function()
						if CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then return end
						finishClaim()
					end)
					claimConn = UserInputService.InputBegan:Connect(function(inp: InputObject)
						if token ~= _runToken or SeloJournalController.IsBlockingClick() then return end
						if inp.KeyCode == Enum.KeyCode.ButtonA or inp.KeyCode == Enum.KeyCode.Space or inp.KeyCode == Enum.KeyCode.Return then
							finishClaim()
						end
					end)
					while not doneClaim and token == _runToken do
						task.wait(0.05)
					end
					if claimConn then claimConn:Disconnect() end
					if pickPrompt.Parent then pickPrompt:Destroy() end
					if token ~= _runToken then return end
				end

				AudioController.PlaySFX("CardSelect", 0.85, 0.35)
				local tuck = TweenService:Create(btn, TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
					Position = UDim2.fromScale(0.50, 1.30),
				})
				tuck:Play()
				tuck.Completed:Wait()
				if token ~= _runToken then return end

				PickThreeCardsView.Cleanup()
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
				local f = math.sin(elapsed * 8.5) * 0.015
				flame.CFrame = CFrame.new(-1.05 + f, 4.22 + math.sin(elapsed * 11) * 0.012, -1.25)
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

	-- Descend 3 floating cards from top to Left, Center, Right + intro voice
	task.spawn(function()
		task.wait(0.25)
		if token ~= _runToken then return end
		for idx, s in slots do
			AudioController.PlaySFX("CardSelect", 0.92 + idx * 0.06, 0.3)
			local tw = TweenService:Create(s.btn, TweenInfo.new(0.68, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
				Position = UDim2.fromScale(s.baseX, 0.45),
			})
			tw:Play()
			task.delay(0.70, function()
				s.ready = true
			end)
			task.wait(0.16)
			if token ~= _runToken then return end
		end
		task.wait(0.55)
		if token ~= _runToken then return end

		DialogueController.ShowPromptBanner("Voz Misteriosa", VOICE_COLOR, "É um jogo interessante... por que não tentar a sorte?", {
			voicePitch = 0.54,
		})
		if token ~= _runToken then return end
		canSelect = true
		GamepadController.EnsureGroup(root)
		GamepadController.FocusFirst(root, slots[1] and slots[1].btn or nil)
	end)
end

return PickThreeCardsView
