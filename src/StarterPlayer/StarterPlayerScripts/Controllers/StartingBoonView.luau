--!strict

-- Starting boon: before the first map opens, 3 random COMMON cards descend face-down, the player flips
-- them one by one, then clicks anywhere to confirm and add them to the deck.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CardView = require(script.Parent.CardView)
local DialogueController = require(script.Parent.DialogueController)
local GamepadController = require(script.Parent.GamepadController)
local SeloJournalController = require(script.Parent.SeloJournalController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type CardInstance = GameTypes.CardInstance

local StartingBoonView = {}

local BLUE_LIGHT = Color3.fromRGB(96, 178, 255)
local BLUE_DARK = Color3.fromRGB(14, 40, 150)
local VOICE_COLOR = Color3.fromRGB(178, 132, 255)
local CARD_W, CARD_H = 172, 246

local _playing = false

local function blueSequence(): ColorSequence
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, BLUE_LIGHT),
		ColorSequenceKeypoint.new(0.5, BLUE_DARK),
		ColorSequenceKeypoint.new(1, BLUE_LIGHT),
	})
end

local function createMysteryBack(parent: Instance): Frame
	local back = Instance.new("Frame")
	back.Name = "MysteryBack"
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(14, 16, 34)
	back.BorderSizePixel = 0
	back.ZIndex = 10
	back.Parent = parent
	Instance.new("UICorner", back).CornerRadius = UDim.new(0, 6)

	local bStroke = Instance.new("UIStroke")
	bStroke.Color = Color3.fromRGB(110, 150, 230)
	bStroke.Thickness = 2.4
	bStroke.Parent = back

	local inner = Instance.new("Frame")
	inner.Size = UDim2.fromScale(0.84, 0.88)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.BackgroundColor3 = Color3.fromRGB(22, 24, 52)
	inner.BorderSizePixel = 0
	inner.ZIndex = 11
	inner.Parent = back
	Instance.new("UICorner", inner).CornerRadius = UDim.new(0, 4)

	local inStroke = Instance.new("UIStroke")
	inStroke.Color = Color3.fromRGB(70, 96, 170)
	inStroke.Thickness = 1.4
	inStroke.Parent = inner

	local emblem = Instance.new("TextLabel")
	emblem.Size = UDim2.fromScale(0.8, 0.45)
	emblem.Position = UDim2.fromScale(0.5, 0.48)
	emblem.AnchorPoint = Vector2.new(0.5, 0.5)
	emblem.BackgroundTransparency = 1
	emblem.Font = ThemeConfig.Fonts.Title
	emblem.Text = "?"
	emblem.TextColor3 = Color3.fromRGB(150, 196, 255)
	emblem.TextScaled = true
	emblem.ZIndex = 12
	emblem.Parent = inner

	return back
end

type Slot = {
	btn: TextButton,
	scale: UIScale,
	glowGrad: UIGradient,
	ringGrad: UIGradient,
	baseX: number,
	phase: number,
	ready: boolean,
	revealed: boolean,
	card: CardInstance,
}

local function run(cards: { CardInstance }, bgGui: ScreenGui, bg: Frame, bgGrad: UIGradient, uiGui: ScreenGui)
	local fn = RemoteRegistry.GetFunction("StartingBoon")
	local total = #cards
	local xs = if total >= 3 then { 0.27, 0.50, 0.73 } elseif total == 2 then { 0.38, 0.62 } else { 0.50 }

	local slots: { Slot } = {}
	local canReveal = false
	local confirmReady = false
	local confirmed = false
	local finished = false
	local revealedCount = 0
	local elapsed = 0

	local catcher = Instance.new("TextButton")
	catcher.Name = "ConfirmCatcher"
	catcher.Size = UDim2.fromScale(1, 1)
	catcher.BackgroundTransparency = 1
	catcher.Text = ""
	catcher.AutoButtonColor = false
	catcher.Selectable = false
	catcher.ZIndex = 1
	catcher.Visible = false
	catcher.Parent = uiGui

	local hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.Size = UDim2.new(0.7, 0, 0, 30)
	hint.Position = UDim2.fromScale(0.5, 0.16)
	hint.AnchorPoint = Vector2.new(0.5, 0.5)
	hint.BackgroundTransparency = 1
	hint.Font = ThemeConfig.Fonts.Title
	hint.TextColor3 = Color3.fromRGB(214, 200, 255)
	hint.TextStrokeTransparency = 0.4
	hint.TextScaled = true
	hint.Text = ""
	hint.ZIndex = 5
	hint.Parent = uiGui

	for i, card in cards do
		local btn = Instance.new("TextButton")
		btn.Name = `BoonCardSlot_{i}`
		btn.Size = UDim2.fromOffset(CARD_W, CARD_H)
		btn.Position = UDim2.fromScale(xs[i], -0.35)
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ZIndex = 10
		btn.Parent = uiGui

		local sc = Instance.new("UIScale")
		sc.Scale = 1
		sc.Parent = btn

		-- Blue / dark-blue gradient circling around the card
		local glow = Instance.new("Frame")
		glow.Name = "Glow"
		glow.Size = UDim2.new(1, 30, 1, 30)
		glow.Position = UDim2.fromScale(0.5, 0.5)
		glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.BackgroundColor3 = Color3.new(1, 1, 1)
		glow.BackgroundTransparency = 0.45
		glow.BorderSizePixel = 0
		glow.ZIndex = 8
		glow.Parent = btn
		Instance.new("UICorner", glow).CornerRadius = UDim.new(0, 16)
		local glowGrad = Instance.new("UIGradient")
		glowGrad.Color = blueSequence()
		glowGrad.Parent = glow

		local ring = Instance.new("Frame")
		ring.Name = "Ring"
		ring.Size = UDim2.new(1, 12, 1, 12)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.BackgroundTransparency = 1
		ring.ZIndex = 9
		ring.Parent = btn
		Instance.new("UICorner", ring).CornerRadius = UDim.new(0, 10)
		local ringStroke = Instance.new("UIStroke")
		ringStroke.Color = Color3.new(1, 1, 1)
		ringStroke.Thickness = 4
		ringStroke.Parent = ring
		local ringGrad = Instance.new("UIGradient")
		ringGrad.Color = blueSequence()
		ringGrad.Parent = ringStroke

		createMysteryBack(btn)

		local slot: Slot = {
			btn = btn,
			scale = sc,
			glowGrad = glowGrad,
			ringGrad = ringGrad,
			baseX = xs[i],
			phase = i * 1.4,
			ready = false,
			revealed = false,
			card = card,
		}
		table.insert(slots, slot)

		local function onHover()
			if canReveal and not slot.revealed then
				TweenService:Create(sc, TweenInfo.new(0.14), { Scale = 1.08 }):Play()
				AudioController.PlaySFX("Hover", 1.02 + i * 0.04, 0.16)
			end
		end
		local function onUnhover()
			if canReveal and not slot.revealed then
				TweenService:Create(sc, TweenInfo.new(0.14), { Scale = 1 }):Play()
			end
		end
		btn.MouseEnter:Connect(onHover)
		btn.SelectionGained:Connect(onHover)
		btn.MouseLeave:Connect(onUnhover)
		btn.SelectionLost:Connect(onUnhover)

		btn.Activated:Connect(function()
			if not canReveal or slot.revealed or confirmed then
				return
			end
			slot.revealed = true
			btn.Selectable = false
			btn.Active = false
			revealedCount += 1
			AudioController.PlaySFX("CardSelect", 0.95 + i * 0.06, 0.4)

			TweenService:Create(sc, TweenInfo.new(0.12), { Scale = 1 }):Play()
			local squash = TweenService:Create(btn, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Size = UDim2.fromOffset(0, CARD_H),
			})
			squash:Play()
			squash.Completed:Wait()

			local back = btn:FindFirstChild("MysteryBack")
			if back then
				back:Destroy()
			end
			local cv = CardView.Create(btn, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
			cv.root.ZIndex = 12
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
			})
			local expand = TweenService:Create(btn, TweenInfo.new(0.30, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Size = UDim2.fromOffset(CARD_W, CARD_H),
			})
			expand:Play()
			expand.Completed:Wait()

			if revealedCount >= #slots and not confirmReady then
				task.wait(0.5)
				hint.Text = if GamepadController.IsConnected()
					then "Pressione A/✕ ou clique na tela para confirmar"
					else "Clique em qualquer lugar da tela para confirmar"
				catcher.Visible = true
				confirmReady = true
				GamepadController.ClearFocus()
				DialogueController.ShowPromptBanner("Voz Misteriosa", VOICE_COLOR, "Elas são suas agora. Use-as com sabedoria.", {
					voicePitch = 0.54,
				})
			elseif revealedCount < #slots and GamepadController.IsGamepadActive() then
				for _, s in slots do
					if not s.revealed then
						GamepadController.FocusFirst(uiGui, s.btn)
						break
					end
				end
			end
		end)
	end

	local animConn = RunService.RenderStepped:Connect(function(dt: number)
		elapsed += dt
		bgGrad.Rotation = 62 + math.sin(elapsed * 0.35) * 28
		bgGrad.Offset = Vector2.new(math.sin(elapsed * 0.22) * 0.12, math.cos(elapsed * 0.18) * 0.12)
		for _, s in slots do
			s.glowGrad.Rotation = (elapsed * 140 + s.phase * 40) % 360
			s.ringGrad.Rotation = (elapsed * 210 + s.phase * 40) % 360
			if s.ready and s.btn.Parent and not confirmed then
				s.btn.Position = UDim2.fromScale(s.baseX, 0.5 + math.sin(elapsed * 2.2 + s.phase) * 0.014)
			end
		end
		if confirmReady and not confirmed then
			hint.TextTransparency = 0.12 + (math.sin(elapsed * 3.4) + 1) * 0.18
		end
	end)

	local function confirm()
		if not confirmReady or confirmed or CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then
			return
		end
		confirmed = true
		hint.Text = ""
		catcher.Visible = false
		DialogueController.HidePromptBanner()
		AudioController.PlaySFX("Confirm", 1.1, 0.45)
		fn:InvokeServer({ action = "Confirm" })

		for idx, s in slots do
			TweenService:Create(s.btn, TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
				Position = UDim2.fromScale(0.5, 1.3),
			}):Play()
			TweenService:Create(s.scale, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Scale = 0.4,
			}):Play()
			task.wait(0.08 * idx)
		end
		task.wait(0.55)
		TweenService:Create(bg, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
		task.wait(0.65)
		finished = true
	end

	local catcherConn = catcher.Activated:Connect(confirm)
	local keyConn = UserInputService.InputBegan:Connect(function(input: InputObject, _processed: boolean)
		if not confirmReady or confirmed or SeloJournalController.IsBlockingClick() then
			return
		end
		if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			confirm()
		end
	end)

	-- Fade in the black/purple background, then descend the 3 face-down cards smoothly
	TweenService:Create(bg, TweenInfo.new(0.8), { BackgroundTransparency = 0 }):Play()
	task.wait(0.9)
	for idx, s in slots do
		AudioController.PlaySFX("CardSelect", 0.92 + idx * 0.06, 0.3)
		TweenService:Create(s.btn, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
			Position = UDim2.fromScale(s.baseX, 0.5),
		}):Play()
		task.delay(0.92, function()
			s.ready = true
		end)
		task.wait(0.2)
	end
	task.wait(1.0)

	DialogueController.PlaySequence("Voz Misteriosa", VOICE_COLOR, {
		"Aqui está uma pequena vantagem para ajudá-lo a sobreviver.",
	}, {
		voicePitch = 0.54,
	})

	canReveal = true
	hint.Text = "Clique em cada carta para revelá-la"
	hint.TextTransparency = 0.1
	GamepadController.FocusFirst(uiGui, slots[1] and slots[1].btn or nil)

	-- Wait until the player has revealed everything and confirmed
	while not finished do
		task.wait(0.1)
		if not uiGui.Parent then
			break
		end
	end

	catcherConn:Disconnect()
	keyConn:Disconnect()
	animConn:Disconnect()
end

-- Blocks (yields) until the whole event finishes. Safe to call: any failure just skips the event.
function StartingBoonView.Play()
	if _playing then
		return
	end
	_playing = true

	local fn = RemoteRegistry.GetFunction("StartingBoon")
	local res = fn:InvokeServer({ action = "Roll" })
	if not (res and res.ok and type(res.cards) == "table" and #res.cards > 0) then
		_playing = false
		return
	end

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	-- Black -> purple gradient background (the room comes back once the event is over)
	local bgGui = UIStyleUtil.CreateScreenGui("DarkOmensStartingBoonBg", 20, true)
	local bg = Instance.new("Frame")
	bg.Name = "BoonBackground"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.new(1, 1, 1)
	bg.BackgroundTransparency = 1
	bg.BorderSizePixel = 0
	bg.Active = true
	bg.Parent = bgGui
	local bgGrad = Instance.new("UIGradient")
	bgGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(4, 2, 8)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(70, 26, 118)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(3, 1, 6)),
	})
	bgGrad.Rotation = 62
	bgGrad.Parent = bg
	bgGui.Parent = playerGui

	local uiGui = UIStyleUtil.CreateScreenGui("DarkOmensStartingBoonGui", 26, true)
	uiGui.Parent = playerGui

	local ok, err = pcall(run, res.cards :: { CardInstance }, bgGui, bg, bgGrad, uiGui)
	if not ok then
		warn("[StartingBoonView] failed:", err)
		-- Never lose the reward because of a UI hiccup
		pcall(function()
			fn:InvokeServer({ action = "Confirm" })
		end)
	end

	DialogueController.HidePromptBanner()
	bgGui:Destroy()
	uiGui:Destroy()
	_playing = false
end

return StartingBoonView
