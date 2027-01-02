--!strict

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)

local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

local DialogueController = {}

type FloatingChar = {
	label: TextLabel,
	basePos: UDim2,
	phase: number,
}

local _gui: ScreenGui? = nil
local _advanceBtn: TextButton? = nil
local _speakerLabel: TextLabel? = nil
local _textContainer: Frame? = nil
local _hintLabel: TextLabel? = nil

local _waitingAdvance = false
local _skipTypewriter = false
local _advanceSignal: BindableEvent? = nil
local _floatingChars: { FloatingChar } = {}
local _floatConn: RBXScriptConnection? = nil
local _elapsed = 0
local DEFAULT_RESTING_TINT = Color3.fromRGB(240, 232, 222)
local _restingTint: Color3 = DEFAULT_RESTING_TINT
local _onLineStarted: ((speakerName: string, line: string, isAngry: boolean) -> ())? = nil
local _onSequenceEnded: (() -> ())? = nil

local function buildColorSequence(accentColor: Color3, darkGradient: boolean?): ColorSequence
	if darkGradient then
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(168, 168, 174)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(82, 82, 88)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(18, 18, 20)),
		})
	end
	local topCol = accentColor:Lerp(Color3.new(1, 1, 1), 0.34)
	local botCol = accentColor:Lerp(Color3.fromRGB(16, 8, 6), 0.45)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, topCol),
		ColorSequenceKeypoint.new(0.55, accentColor),
		ColorSequenceKeypoint.new(1, botCol),
	})
end

local function clearFloatingChars()
	table.clear(_floatingChars)
	if _textContainer then
		_textContainer:ClearAllChildren()
	end
end

local function buildFloatingWordContainers(
	line: string,
	accentColor: Color3,
	darkGradient: boolean?,
	textStrokeCol: Color3?,
	opts: DialogueOptions?
): { TextLabel }
	clearFloatingChars()
	if not _textContainer then
		return {}
	end

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Wraps = true
	layout.Padding = UDim.new(0, 12)
	layout.Parent = _textContainer

	local gradSeq = if opts and opts.customGradient then opts.customGradient else buildColorSequence(accentColor, darkGradient)
	local fontChoice = if opts and opts.font then opts.font else ThemeConfig.Fonts.Title
	local fontPx = if opts and opts.textSize then opts.textSize else 36
	local slotH = math.max(44, math.round(fontPx * 1.24))
	local outlineCol = if opts then opts.textOutlineColor else nil
	local outlineThick = if opts and opts.textOutlineThickness then opts.textOutlineThickness else 2.4
	local orderedLabels: { TextLabel } = {}
	local upperLine = string.upper(line)
	local charIndex = 0

	for word in string.gmatch(upperLine, "%S+") do
		local wordFrame = Instance.new("Frame")
		wordFrame.Name = "Word"
		wordFrame.BackgroundTransparency = 1
		wordFrame.AutomaticSize = Enum.AutomaticSize.X
		wordFrame.Size = UDim2.new(0, 0, 0, slotH)
		wordFrame.Parent = _textContainer

		local wordList = Instance.new("UIListLayout")
		wordList.FillDirection = Enum.FillDirection.Horizontal
		wordList.HorizontalAlignment = Enum.HorizontalAlignment.Left
		wordList.VerticalAlignment = Enum.VerticalAlignment.Center
		wordList.Padding = UDim.new(0, 1)
		wordList.Parent = wordFrame

		for _, codepoint in utf8.codes(word) do
			charIndex += 1
			local ch = utf8.char(codepoint)

			local slot = Instance.new("Frame")
			slot.Name = "CharSlot"
			slot.BackgroundTransparency = 1
			local isPunct = (ch == "." or ch == "," or ch == "!" or ch == "?" or ch == ":")
			slot.Size = UDim2.new(0, if isPunct then math.round(fontPx * 0.34) else math.round(fontPx * 0.62), 0, slotH)
			slot.Parent = wordFrame

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.Position = UDim2.fromScale(0.5, 0.5)
			lbl.AnchorPoint = Vector2.new(0.5, 0.5)
			lbl.BackgroundTransparency = 1
			lbl.Font = fontChoice
			lbl.Text = ch
			lbl.TextColor3 = Color3.new(1, 1, 1)
			lbl.TextStrokeColor3 = textStrokeCol or Color3.fromRGB(10, 6, 6)
			lbl.TextStrokeTransparency = 1
			lbl.TextTransparency = 1
			lbl.TextSize = fontPx
			lbl.Parent = slot

			if outlineCol then
				local charOutline = Instance.new("UIStroke")
				charOutline.Name = "CharOutlineStroke"
				charOutline.Color = outlineCol
				charOutline.Thickness = outlineThick
				charOutline.Transparency = 1
				charOutline.Parent = lbl
			end

			local grad = Instance.new("UIGradient")
			grad.Rotation = 90
			grad.Color = gradSeq
			grad.Parent = lbl

			table.insert(orderedLabels, lbl)
			table.insert(_floatingChars, {
				label = lbl,
				basePos = UDim2.fromScale(0.5, 0.5),
				phase = charIndex * 0.45,
			})
		end
	end

	return orderedLabels
end

function DialogueController.Init()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensDialogueGui", 25, false)
	gui.Enabled = false

	-- Container for vignette + floating text (never blocks center clicks during banner mode)
	local clickCatcher = Instance.new("Frame")
	clickCatcher.Name = "DialogueScreenOverlay"
	clickCatcher.Size = UDim2.fromScale(1, 1)
	clickCatcher.BackgroundTransparency = 1
	clickCatcher.ZIndex = 2
	clickCatcher.Parent = gui

	-- Full-screen click catcher used only during PlaySequence
	local advanceBtn = Instance.new("TextButton")
	advanceBtn.Name = "DialogueScreenClickCatcher"
	advanceBtn.Size = UDim2.fromScale(1, 1)
	advanceBtn.BackgroundTransparency = 1
	advanceBtn.Text = ""
	advanceBtn.AutoButtonColor = false
	advanceBtn.ZIndex = 1
	advanceBtn.Parent = gui
	_advanceBtn = advanceBtn

	-- Subtle dark bottom vignette without any boxy frame
	local vignette = Instance.new("Frame")
	vignette.Name = "DialogueVignette"
	vignette.Size = UDim2.new(1, 0, 0.34, 0)
	vignette.Position = UDim2.new(0.5, 0, 1, 0)
	vignette.AnchorPoint = Vector2.new(0.5, 1)
	vignette.BackgroundColor3 = Color3.fromRGB(4, 3, 4)
	vignette.BackgroundTransparency = 0.25
	vignette.BorderSizePixel = 0
	vignette.Parent = clickCatcher

	local vGrad = Instance.new("UIGradient")
	vGrad.Rotation = 90
	vGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.45, 0.45),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	vGrad.Parent = vignette

	local speaker = Instance.new("TextLabel")
	speaker.Name = "SpeakerLabel"
	speaker.Size = UDim2.new(0.6, 0, 0, 30)
	speaker.Position = UDim2.new(0.5, 0, 0.71, 0)
	speaker.AnchorPoint = Vector2.new(0.5, 0.5)
	speaker.BackgroundTransparency = 1
	speaker.Font = ThemeConfig.Fonts.Mono
	speaker.TextStrokeColor3 = Color3.fromRGB(8, 5, 5)
	speaker.TextStrokeTransparency = 0.2
	speaker.TextScaled = true
	speaker.ZIndex = 5
	speaker.Parent = clickCatcher
	_speakerLabel = speaker

	local container = Instance.new("Frame")
	container.Name = "FloatingTextContainer"
	container.Size = UDim2.new(0.86, 0, 0.20, 0)
	container.Position = UDim2.new(0.5, 0, 0.84, 0)
	container.AnchorPoint = Vector2.new(0.5, 0.5)
	container.BackgroundTransparency = 1
	container.ZIndex = 5
	container.Parent = clickCatcher
	_textContainer = container

	local hint = Instance.new("TextLabel")
	hint.Name = "AdvanceHint"
	hint.Size = UDim2.new(0.45, 0, 0, 18)
	hint.Position = UDim2.new(0.5, 0, 0.96, 0)
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.BackgroundTransparency = 1
	hint.Font = ThemeConfig.Fonts.Mono
	hint.Text = "[Clique na tela para continuar]"
	hint.TextColor3 = ThemeConfig.Colors.MutedAsh
	hint.TextStrokeTransparency = 0.35
	hint.TextScaled = true
	hint.ZIndex = 5
	hint.Parent = clickCatcher
	_hintLabel = hint

	local sig = Instance.new("BindableEvent")
	_advanceSignal = sig

	local function triggerAdvance()
		if not gui.Enabled then
			return
		end
		if not _waitingAdvance then
			_skipTypewriter = true
		elseif _advanceSignal then
			_advanceSignal:Fire()
		end
	end

	advanceBtn.Activated:Connect(triggerAdvance)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not gui.Enabled or not advanceBtn.Visible then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonA then
			triggerAdvance()
			return
		end
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Return then
			triggerAdvance()
		end
	end)

	gui.Parent = playerGui
	_gui = gui
end

function DialogueController.SetRestingTint(color: Color3?)
	_restingTint = color or DEFAULT_RESTING_TINT
end

function DialogueController.SetOnLineEvent(
	onLineStarted: ((speakerName: string, line: string, isAngry: boolean) -> ())?,
	onSequenceEnded: (() -> ())?
)
	_onLineStarted = onLineStarted
	_onSequenceEnded = onSequenceEnded
end

export type DialogueOptions = {
	voicePitch: number?,
	darkGradient: boolean?,
	customGradient: ColorSequence?,
	textStrokeColor: Color3?,
	textOutlineColor: Color3?,
	textOutlineThickness: number?,
	font: Enum.Font?,
	textSize: number?,
	speakerColor: Color3?,
	speakerOutlineColor: Color3?,
	angryShake: boolean?,
	angryShakeFromLine: number?,
	cameraShake: boolean?,
}

function DialogueController.GetLustOptions(): DialogueOptions
	return {
		voicePitch = 1.06,
		font = ThemeConfig.Fonts.Heavyweight,
		textSize = 44,
		customGradient = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 178, 232)),
			ColorSequenceKeypoint.new(0.52, Color3.fromRGB(246, 82, 176)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(162, 54, 234)),
		}),
		textStrokeColor = Color3.fromRGB(48, 8, 58),
		textOutlineColor = Color3.fromRGB(192, 40, 158),
		textOutlineThickness = 2.6,
		speakerColor = Color3.fromRGB(255, 158, 226),
		speakerOutlineColor = Color3.fromRGB(98, 14, 118),
	}
end

local function applySpeakerStyling(speakerName: string, accentColor: Color3, isDarkGrad: boolean, options: DialogueOptions?)
	if not _speakerLabel then
		return
	end
	_speakerLabel.Text = string.upper(speakerName)
	_speakerLabel.Font = if options and options.font then options.font else ThemeConfig.Fonts.Mono
	_speakerLabel.TextColor3 = if options and options.speakerColor
		then options.speakerColor
		elseif isDarkGrad
		then Color3.fromRGB(145, 145, 152)
		else accentColor:Lerp(Color3.new(1, 1, 1), 0.25)
	_speakerLabel.TextStrokeColor3 = if options and options.speakerOutlineColor then options.speakerOutlineColor else Color3.fromRGB(8, 5, 5)
	local oldSpkSt = _speakerLabel:FindFirstChildOfClass("UIStroke")
	if oldSpkSt then
		oldSpkSt:Destroy()
	end
	if options and options.speakerOutlineColor then
		local st = Instance.new("UIStroke")
		st.Color = options.speakerOutlineColor
		st.Thickness = 2.0
		st.Transparency = 0.12
		st.Parent = _speakerLabel
	end
end

function DialogueController.PlaySequence(speakerName: string, accentColor: Color3, lines: { string }, options: DialogueOptions?)
	if not _gui or not _speakerLabel or not _textContainer or not _advanceSignal then
		return
	end
	if #lines == 0 then
		return
	end

	local isDarkGrad = options ~= nil and options.darkGradient == true
	local voicePitchBase = if options and options.voicePitch then options.voicePitch else 0.72
	local strokeCol = if options and options.textStrokeColor then options.textStrokeColor elseif isDarkGrad then Color3.fromRGB(72, 72, 78) else nil
	local currentRageAmount = 0

	local prevSelected = GuiService.SelectedObject
	GuiService.SelectedObject = nil
	applySpeakerStyling(speakerName, accentColor, isDarkGrad, options)
	if _advanceBtn then
		_advanceBtn.Visible = true
		_advanceBtn.Active = true
	end
	_gui.Enabled = true

	if _floatConn then
		_floatConn:Disconnect()
		_floatConn = nil
	end
	_floatConn = RunService.RenderStepped:Connect(function(dt: number)
		_elapsed += dt
		for _, fc in _floatingChars do
			if fc.label.Parent then
				if currentRageAmount > 0 then
					local jitter = currentRageAmount * 5.2
					local dx = (math.random() - 0.5) * jitter * 2
					local dy = (math.random() - 0.5) * jitter * 2
					local rot = (math.random() - 0.5) * (currentRageAmount * 14)
					fc.label.Position = UDim2.new(fc.basePos.X.Scale, fc.basePos.X.Offset + dx, fc.basePos.Y.Scale, dy)
					fc.label.Rotation = rot
				else
					local dy = math.sin(_elapsed * 3.1 + fc.phase) * 3.2
					local rot = math.cos(_elapsed * 2.3 + fc.phase * 0.8) * 1.4
					fc.label.Position = UDim2.new(fc.basePos.X.Scale, fc.basePos.X.Offset, fc.basePos.Y.Scale, dy)
					fc.label.Rotation = rot
				end
			end
		end
	end)

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		TweenService:Create(cc, TweenInfo.new(0.3), { TintColor = accentColor }):Play()
	end

	for lineIdx, line in lines do
		_waitingAdvance = false
		_skipTypewriter = false
		if _hintLabel then
			_hintLabel.Visible = false
		end

		if options and options.angryShake then
			currentRageAmount = 1
		elseif options and options.angryShakeFromLine then
			if lineIdx >= options.angryShakeFromLine then
				currentRageAmount = 1
			else
				currentRageAmount = 0.28
			end
		else
			currentRageAmount = 0
		end

		local lineAlive = true
		if _onLineStarted then
			_onLineStarted(speakerName, line, currentRageAmount >= 0.8)
		end
		if currentRageAmount > 0 and options and options.cameraShake then
			local camInt = if currentRageAmount >= 0.8 then 0.11 else 0.045
			CameraController.Shake(camInt, 0.45)
			task.spawn(function()
				while lineAlive do
					task.wait(0.36)
					if lineAlive and currentRageAmount >= 0.8 then
						CameraController.Shake(0.085, 0.28)
					end
				end
			end)
		end

		local charLabels = buildFloatingWordContainers(line, accentColor, isDarkGrad, strokeCol, options)
		for idx, lbl in charLabels do
			if _skipTypewriter then
				for _, rest in charLabels do
					rest.TextTransparency = 0
					rest.TextStrokeTransparency = 0.10
					local ol = rest:FindFirstChild("CharOutlineStroke")
					if ol and ol:IsA("UIStroke") then
						ol.Transparency = 0.08
					end
				end
				break
			end
			lbl.TextTransparency = 0
			lbl.TextStrokeTransparency = 0.10
			local ol = lbl:FindFirstChild("CharOutlineStroke")
			if ol and ol:IsA("UIStroke") then
				ol.Transparency = 0.08
			end
			if idx % 3 == 1 then
				AudioController.PlaySFX("Hover", voicePitchBase + math.random() * 0.08, if isDarkGrad then 0.24 else 0.16)
			end
			task.wait(0.022)
		end

		_waitingAdvance = true
		if _hintLabel then
			_hintLabel.Visible = true
		end
		_advanceSignal.Event:Wait()
		lineAlive = false
		AudioController.PlaySFX("Confirm", 0.95, 0.25)
	end

	clearFloatingChars()
	if _floatConn then
		_floatConn:Disconnect()
		_floatConn = nil
	end
	_gui.Enabled = false
	if prevSelected and prevSelected.Parent and prevSelected.Visible and prevSelected.Selectable then
		local sg = prevSelected:FindFirstAncestorOfClass("ScreenGui")
		if sg and sg.Enabled and sg.Name ~= "DarkOmensAdminGui" then
			GuiService.SelectedObject = prevSelected
		end
	end
	if cc then
		TweenService:Create(cc, TweenInfo.new(0.4), { TintColor = _restingTint }):Play()
	end
	if _onSequenceEnded then
		_onSequenceEnded()
	end
end

-- Non-blocking prompt banner (allows clicking cards in center while entity speaks)
function DialogueController.ShowPromptBanner(speakerName: string, accentColor: Color3, line: string, options: DialogueOptions?)
	if not _gui or not _speakerLabel or not _textContainer then
		return
	end
	local isDarkGrad = options ~= nil and options.darkGradient == true
	local voicePitchBase = if options and options.voicePitch then options.voicePitch else 0.72
	local strokeCol = if options and options.textStrokeColor then options.textStrokeColor elseif isDarkGrad then Color3.fromRGB(72, 72, 78) else nil

	_waitingAdvance = false
	_skipTypewriter = false
	if _advanceBtn then
		_advanceBtn.Visible = false
		_advanceBtn.Active = false
	end
	if _hintLabel then
		_hintLabel.Visible = false
	end

	local prevSelected = GuiService.SelectedObject
	GuiService.SelectedObject = nil
	applySpeakerStyling(speakerName, accentColor, isDarkGrad, options)
	_gui.Enabled = true

	if not _floatConn then
		_floatConn = RunService.RenderStepped:Connect(function(dt: number)
			_elapsed += dt
			for _, fc in _floatingChars do
				if fc.label.Parent then
					local dy = math.sin(_elapsed * 3.1 + fc.phase) * 3.2
					local rot = math.cos(_elapsed * 2.3 + fc.phase * 0.8) * 1.4
					fc.label.Position = UDim2.new(fc.basePos.X.Scale, fc.basePos.X.Offset, fc.basePos.Y.Scale, dy)
					fc.label.Rotation = rot
				end
			end
		end)
	end

	local charLabels = buildFloatingWordContainers(line, accentColor, isDarkGrad, strokeCol, options)
	if _onLineStarted then
		_onLineStarted(speakerName, line, options ~= nil and options.angryShake == true)
	end
	task.spawn(function()
		for idx, lbl in charLabels do
			if not lbl.Parent then
				break
			end
			lbl.TextTransparency = 0
			lbl.TextStrokeTransparency = 0.10
			local ol = lbl:FindFirstChild("CharOutlineStroke")
			if ol and ol:IsA("UIStroke") then
				ol.Transparency = 0.08
			end
			if idx % 3 == 1 then
				AudioController.PlaySFX("Hover", voicePitchBase + math.random() * 0.08, if isDarkGrad then 0.24 else 0.16)
			end
			task.wait(0.022)
		end
	end)
end

function DialogueController.IsBannerOnly(): boolean
	return _gui ~= nil and _gui.Enabled and _advanceBtn ~= nil and not _advanceBtn.Visible
end

function DialogueController.HidePromptBanner()
	clearFloatingChars()
	if _floatConn then
		_floatConn:Disconnect()
		_floatConn = nil
	end
	if _advanceBtn then
		_advanceBtn.Visible = true
		_advanceBtn.Active = true
	end
	if _gui then
		_gui.Enabled = false
	end
	if _onSequenceEnded then
		_onSequenceEnded()
	end
end

return DialogueController
