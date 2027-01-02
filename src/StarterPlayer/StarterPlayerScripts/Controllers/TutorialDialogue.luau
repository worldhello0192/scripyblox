--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type TutorialStepState = GameTypes.TutorialStepState

type FloatingChar = {
	label: TextLabel,
	basePos: UDim2,
	phase: number,
}

local TutorialDialogue = {}

local _gui: ScreenGui? = nil
local _hudPanel: Frame? = nil
local _stepTitleLbl: TextLabel? = nil
local _instructionLbl: TextLabel? = nil

-- Boss-style bottom vignette for Observer intro lines
local _introBackdrop: TextButton? = nil
local _introSpeakerLbl: TextLabel? = nil
local _introCharContainer: Frame? = nil
local _introHintLbl: TextLabel? = nil

-- Non-blocking top-mid reaction strip (well below StepBanner, zero overlap)
local _reactionStrip: Frame? = nil
local _reactionCharContainer: Frame? = nil

local _ackBtn: TextButton? = nil
local _confirmExitModal: Frame? = nil
local _conclusionModal: Frame? = nil
local _conclusionBody: TextLabel? = nil

local _floatingIntroChars: { FloatingChar } = {}
local _floatingReactChars: { FloatingChar } = {}
local _floatConn: RBXScriptConnection? = nil
local _elapsed = 0

local _waitingClick = false
local _skipTyping = false
local _introToken = 0
local _reactionToken = 0
local _advanceEvent: BindableEvent? = nil
local _onRepeatRequested: (() -> ())? = nil
local _onAcknowledge: (() -> ())? = nil
local _onConfirmExit: (() -> ())? = nil
local _onConclusionMenu: (() -> ())? = nil
local _onConclusionCampaign: (() -> ())? = nil

local function buildColorSequence(accent: Color3): ColorSequence
	local topCol = accent:Lerp(Color3.new(1, 1, 1), 0.34)
	local botCol = accent:Lerp(Color3.fromRGB(18, 10, 8), 0.45)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, topCol),
		ColorSequenceKeypoint.new(0.55, accent),
		ColorSequenceKeypoint.new(1, botCol),
	})
end

local function buildFloatingText(
	container: Frame,
	store: { FloatingChar },
	line: string,
	accentColor: Color3,
	fontSize: number,
	slotHeight: number
): { TextLabel }
	table.clear(store)
	container:ClearAllChildren()

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Wraps = true
	layout.Padding = UDim.new(0, if fontSize >= 28 then 10 else 7)
	layout.Parent = container

	local gradSeq = buildColorSequence(accentColor)
	local orderedLabels: { TextLabel } = {}
	local upperLine = string.upper(line)
	local charIndex = 0
	local charW = math.round(fontSize * 0.62)
	local punctW = math.round(fontSize * 0.34)

	for word in string.gmatch(upperLine, "%S+") do
		local wordFrame = Instance.new("Frame")
		wordFrame.Name = "Word"
		wordFrame.BackgroundTransparency = 1
		wordFrame.AutomaticSize = Enum.AutomaticSize.X
		wordFrame.Size = UDim2.new(0, 0, 0, slotHeight)
		wordFrame.ZIndex = container.ZIndex + 1
		wordFrame.Parent = container

		local wordList = Instance.new("UIListLayout")
		wordList.FillDirection = Enum.FillDirection.Horizontal
		wordList.HorizontalAlignment = Enum.HorizontalAlignment.Left
		wordList.VerticalAlignment = Enum.VerticalAlignment.Center
		wordList.Padding = UDim.new(0, 1)
		wordList.Parent = wordFrame

		for _, codepoint in utf8.codes(word) do
			charIndex += 1
			local ch = utf8.char(codepoint)
			local isPunct = (ch == "." or ch == "," or ch == "!" or ch == "?" or ch == ":" or ch == "—")

			local slot = Instance.new("Frame")
			slot.Name = "CharSlot"
			slot.BackgroundTransparency = 1
			slot.Size = UDim2.new(0, if isPunct then punctW else charW, 0, slotHeight)
			slot.ZIndex = container.ZIndex + 1
			slot.Parent = wordFrame

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.Position = UDim2.fromScale(0.5, 0.5)
			lbl.AnchorPoint = Vector2.new(0.5, 0.5)
			lbl.BackgroundTransparency = 1
			lbl.Font = ThemeConfig.Fonts.Title
			lbl.Text = ch
			lbl.TextColor3 = Color3.new(1, 1, 1)
			lbl.TextStrokeColor3 = Color3.fromRGB(10, 6, 6)
			lbl.TextStrokeTransparency = 1
			lbl.TextTransparency = 1
			lbl.TextSize = fontSize
			lbl.ZIndex = container.ZIndex + 2
			lbl.Parent = slot

			local grad = Instance.new("UIGradient")
			grad.Rotation = 90
			grad.Color = gradSeq
			grad.Parent = lbl

			table.insert(orderedLabels, lbl)
			table.insert(store, {
				label = lbl,
				basePos = UDim2.fromScale(0.5, 0.5),
				phase = charIndex * 0.45,
			})
		end
	end

	return orderedLabels
end

local function ensureFloatLoop()
	if _floatConn then
		return
	end
	_floatConn = RunService.RenderStepped:Connect(function(dt: number)
		_elapsed += dt
		for _, fc in _floatingIntroChars do
			if fc.label.Parent then
				local dy = math.sin(_elapsed * 3.1 + fc.phase) * 3.0
				local rot = math.cos(_elapsed * 2.3 + fc.phase * 0.8) * 1.4
				fc.label.Position = UDim2.new(fc.basePos.X.Scale, fc.basePos.X.Offset, fc.basePos.Y.Scale, dy)
				fc.label.Rotation = rot
			end
		end
		for _, fc in _floatingReactChars do
			if fc.label.Parent then
				local dy = math.sin(_elapsed * 3.4 + fc.phase) * 2.0
				local rot = math.cos(_elapsed * 2.5 + fc.phase * 0.7) * 1.1
				fc.label.Position = UDim2.new(fc.basePos.X.Scale, fc.basePos.X.Offset, fc.basePos.Y.Scale, dy)
				fc.label.Rotation = rot
			end
		end
	end)
end

function TutorialDialogue.Init(callbacks: {
	onRepeat: () -> (),
	onAcknowledge: () -> (),
	onExitConfirmed: () -> (),
	onGoMenu: () -> (),
	onGoCampaign: () -> (),
})
	_onRepeatRequested = callbacks.onRepeat
	_onAcknowledge = callbacks.onAcknowledge
	_onConfirmExit = callbacks.onExitConfirmed
	_onConclusionMenu = callbacks.onGoMenu
	_onConclusionCampaign = callbacks.onGoCampaign

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensTutorialGui", 22, false)
	gui.Enabled = false

	-- Top-left Exit Tutorial button
	local exitBtn = UIStyleUtil.CreateActionButton(gui, "SAIR DO TUTORIAL", UDim2.new(0, 152, 0, 30), UDim2.new(0.015, 76, 0.085, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 0.95, 0.2) end,
		onClick = function()
			AudioController.PlaySFX("Cancel", 1.0, 0.3)
			if _confirmExitModal then
				_confirmExitModal.Visible = true
			end
		end,
	})
	exitBtn.ZIndex = 30

	-- Clean top-center Objective / Step Banner (below Combat top HUD, zero overlap)
	local hud = Instance.new("Frame")
	hud.Name = "TutorialStepBanner"
	hud.Size = UDim2.new(0.56, 0, 0, 56)
	hud.Position = UDim2.new(0.5, 0, 0.088, 0)
	hud.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(hud, ThemeConfig.Colors.CandleAmber)
	hud.BackgroundTransparency = 0.14
	hud.ZIndex = 23
	hud.Parent = gui
	_hudPanel = hud

	local stepTitle = Instance.new("TextLabel")
	stepTitle.Name = "StepTitle"
	stepTitle.Size = UDim2.new(0.76, 0, 0, 20)
	stepTitle.Position = UDim2.new(0.025, 0, 0, 5)
	stepTitle.BackgroundTransparency = 1
	stepTitle.Font = ThemeConfig.Fonts.Title
	stepTitle.TextXAlignment = Enum.TextXAlignment.Left
	stepTitle.TextColor3 = ThemeConfig.Colors.CandleAmber
	stepTitle.TextSize = 18
	stepTitle.TextScaled = true
	stepTitle.ZIndex = 24
	stepTitle.Parent = hud
	_stepTitleLbl = stepTitle

	local instr = Instance.new("TextLabel")
	instr.Name = "StepInstruction"
	instr.Size = UDim2.new(0.76, 0, 0, 30)
	instr.Position = UDim2.new(0.025, 0, 0, 27)
	instr.BackgroundTransparency = 1
	instr.Font = ThemeConfig.Fonts.Body
	instr.TextXAlignment = Enum.TextXAlignment.Left
	instr.TextWrapped = true
	instr.TextColor3 = ThemeConfig.Colors.BoneWhite
	instr.TextSize = 17
	instr.TextScaled = true
	instr.ZIndex = 24
	instr.Parent = hud
	local instrConstraint = Instance.new("UITextSizeConstraint")
	instrConstraint.MinTextSize = 12
	instrConstraint.MaxTextSize = 19
	instrConstraint.Parent = instr
	_instructionLbl = instr

	local repBtn = UIStyleUtil.CreateActionButton(hud, "REPETIR", UDim2.new(0, 88, 0, 34), UDim2.new(0.97, -44, 0.5, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 1.05, 0.2) end,
		onClick = function()
			AudioController.PlaySFX("Confirm", 1.0, 0.3)
			if _onRepeatRequested then
				_onRepeatRequested()
			end
		end,
	})
	repBtn.ZIndex = 25

	-- Non-blocking top-mid reaction strip cleanly below TutorialStepBanner (Boss floating Title font + gradient)
	local reactStrip = Instance.new("Frame")
	reactStrip.Name = "EntityReactionStrip"
	reactStrip.Size = UDim2.new(0.68, 0, 0, 52)
	reactStrip.Position = UDim2.new(0.5, 0, 0.172, 0)
	reactStrip.AnchorPoint = Vector2.new(0.5, 0)
	reactStrip.BackgroundColor3 = Color3.fromRGB(6, 4, 5)
	reactStrip.BackgroundTransparency = 0.28
	reactStrip.BorderSizePixel = 0
	reactStrip.Visible = false
	reactStrip.ZIndex = 23
	reactStrip.Parent = gui
	Instance.new("UICorner", reactStrip).CornerRadius = UDim.new(0, 6)
	local rStroke = Instance.new("UIStroke")
	rStroke.Color = TutorialConfig.EntityColor
	rStroke.Thickness = 1.6
	rStroke.Parent = reactStrip
	_reactionStrip = reactStrip

	local reactChars = Instance.new("Frame")
	reactChars.Name = "ReactionChars"
	reactChars.Size = UDim2.new(0.94, 0, 0.84, 0)
	reactChars.Position = UDim2.fromScale(0.5, 0.5)
	reactChars.AnchorPoint = Vector2.new(0.5, 0.5)
	reactChars.BackgroundTransparency = 1
	reactChars.ZIndex = 24
	reactChars.Parent = reactStrip
	_reactionCharContainer = reactChars

	-- Boss-Style Full-Screen Bottom Vignette Dialogue for PlayIntroLines
	local introCatcher = Instance.new("TextButton")
	introCatcher.Name = "IntroDialogueClickCatcher"
	introCatcher.Size = UDim2.fromScale(1, 1)
	introCatcher.BackgroundTransparency = 1
	introCatcher.Text = ""
	introCatcher.AutoButtonColor = false
	introCatcher.Visible = false
	introCatcher.ZIndex = 28
	introCatcher.Parent = gui
	_introBackdrop = introCatcher

	local vignette = Instance.new("Frame")
	vignette.Name = "ObserverVignette"
	vignette.Size = UDim2.new(0.86, 0, 0, 152)
	vignette.Position = UDim2.new(0.5, 0, 0.605, 0)
	vignette.AnchorPoint = Vector2.new(0.5, 0.5)
	vignette.BackgroundColor3 = Color3.fromRGB(5, 4, 6)
	vignette.BackgroundTransparency = 0.22
	vignette.BorderSizePixel = 0
	vignette.ZIndex = 28
	vignette.Parent = introCatcher
	Instance.new("UICorner", vignette).CornerRadius = UDim.new(0, 8)
	local vigStroke = Instance.new("UIStroke")
	vigStroke.Color = TutorialConfig.EntityColor
	vigStroke.Thickness = 1.6
	vigStroke.Transparency = 0.45
	vigStroke.Parent = vignette

	local spkName = Instance.new("TextLabel")
	spkName.Name = "SpeakerLabel"
	spkName.Size = UDim2.new(0.6, 0, 0, 22)
	spkName.Position = UDim2.new(0.5, 0, 0.14, 0)
	spkName.AnchorPoint = Vector2.new(0.5, 0.5)
	spkName.BackgroundTransparency = 1
	spkName.Font = ThemeConfig.Fonts.Mono
	spkName.Text = "O OBSERVADOR"
	spkName.TextColor3 = TutorialConfig.EntityColor:Lerp(Color3.new(1, 1, 1), 0.25)
	spkName.TextStrokeColor3 = Color3.fromRGB(8, 5, 5)
	spkName.TextStrokeTransparency = 0.2
	spkName.TextScaled = true
	spkName.ZIndex = 29
	spkName.Parent = vignette
	_introSpeakerLbl = spkName

	local introContainer = Instance.new("Frame")
	introContainer.Name = "IntroFloatingTextContainer"
	introContainer.Size = UDim2.new(0.92, 0, 0, 84)
	introContainer.Position = UDim2.new(0.5, 0, 0.53, 0)
	introContainer.AnchorPoint = Vector2.new(0.5, 0.5)
	introContainer.BackgroundTransparency = 1
	introContainer.ZIndex = 29
	introContainer.Parent = vignette
	_introCharContainer = introContainer

	local advHint = Instance.new("TextLabel")
	advHint.Name = "AdvanceHint"
	advHint.Size = UDim2.new(0.55, 0, 0, 18)
	advHint.Position = UDim2.new(0.5, 0, 0.92, 0)
	advHint.AnchorPoint = Vector2.new(0.5, 1)
	advHint.BackgroundTransparency = 1
	advHint.Font = ThemeConfig.Fonts.Mono
	advHint.Text = "[Clique na tela ou Espaço para continuar]"
	advHint.TextColor3 = ThemeConfig.Colors.MutedAsh
	advHint.TextStrokeTransparency = 0.35
	advHint.TextScaled = true
	advHint.Visible = false
	advHint.ZIndex = 29
	advHint.Parent = vignette
	_introHintLbl = advHint

	-- Acknowledge button for observation-only steps (Step 3 Scale)
	local ackBtn = UIStyleUtil.CreateActionButton(gui, "ENTENDIDO →", UDim2.new(0, 175, 0, 38), UDim2.new(0.5, 0, 0.255, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 1.05, 0.25) end,
		onClick = function()
			AudioController.PlaySFX("Confirm", 1.05, 0.35)
			if _onAcknowledge then
				_onAcknowledge()
			end
		end,
	})
	ackBtn.Visible = false
	ackBtn.ZIndex = 26
	_ackBtn = ackBtn

	-- Confirm Exit Modal
	local exitModal = Instance.new("Frame")
	exitModal.Name = "ConfirmExitModal"
	exitModal.Size = UDim2.new(0.42, 0, 0.28, 0)
	exitModal.Position = UDim2.fromScale(0.5, 0.5)
	exitModal.AnchorPoint = Vector2.new(0.5, 0.5)
	exitModal.Visible = false
	exitModal.Active = true
	exitModal.ZIndex = 40
	UIStyleUtil.StyleParchmentPanel(exitModal, ThemeConfig.Colors.BloodCrimson)
	exitModal.Parent = gui
	_confirmExitModal = exitModal

	local exLbl = Instance.new("TextLabel")
	exLbl.Size = UDim2.new(0.9, 0, 0.45, 0)
	exLbl.Position = UDim2.new(0.5, 0, 0.14, 0)
	exLbl.AnchorPoint = Vector2.new(0.5, 0)
	exLbl.BackgroundTransparency = 1
	exLbl.Font = ThemeConfig.Fonts.Body
	exLbl.TextWrapped = true
	exLbl.TextColor3 = ThemeConfig.Colors.BoneWhite
	exLbl.TextScaled = true
	exLbl.Text = "Deseja sair do tutorial agora?\nSeu progresso na campanha principal não será alterado."
	exLbl.ZIndex = 41
	exLbl.Parent = exitModal

	UIStyleUtil.CreateActionButton(exitModal, "CONTINUAR", UDim2.new(0, 140, 0, 38), UDim2.new(0.30, 0, 0.78, 0), {
		onClick = function()
			exitModal.Visible = false
		end,
	}).ZIndex = 42
	UIStyleUtil.CreateActionButton(exitModal, "SIM, SAIR", UDim2.new(0, 140, 0, 38), UDim2.new(0.70, 0, 0.78, 0), {
		onClick = function()
			exitModal.Visible = false
			if _onConfirmExit then
				_onConfirmExit()
			end
		end,
	}).ZIndex = 42

	-- Conclusion Modal
	local concModal = Instance.new("Frame")
	concModal.Name = "TutorialConclusionModal"
	concModal.Size = UDim2.new(0.52, 0, 0.38, 0)
	concModal.Position = UDim2.fromScale(0.5, 0.5)
	concModal.AnchorPoint = Vector2.new(0.5, 0.5)
	concModal.Visible = false
	concModal.Active = true
	concModal.ZIndex = 45
	UIStyleUtil.StyleParchmentPanel(concModal, ThemeConfig.Colors.CandleAmber)
	concModal.Parent = gui
	_conclusionModal = concModal

	local cTitle = Instance.new("TextLabel")
	cTitle.Size = UDim2.new(0.9, 0, 0, 36)
	cTitle.Position = UDim2.new(0.5, 0, 0.08, 0)
	cTitle.AnchorPoint = Vector2.new(0.5, 0)
	cTitle.BackgroundTransparency = 1
	cTitle.Font = ThemeConfig.Fonts.Title
	cTitle.Text = "TUTORIAL CONCLUÍDO"
	cTitle.TextColor3 = ThemeConfig.Colors.CandleAmber
	cTitle.TextScaled = true
	cTitle.ZIndex = 46
	cTitle.Parent = concModal

	local cBody = Instance.new("TextLabel")
	cBody.Size = UDim2.new(0.88, 0, 0.42, 0)
	cBody.Position = UDim2.new(0.5, 0, 0.28, 0)
	cBody.AnchorPoint = Vector2.new(0.5, 0)
	cBody.BackgroundTransparency = 1
	cBody.Font = ThemeConfig.Fonts.Body
	cBody.TextWrapped = true
	cBody.TextColor3 = ThemeConfig.Colors.BoneWhite
	cBody.TextScaled = true
	cBody.Text = "Você dominou as cartas, sacrifícios, ossos, selos e a balança.\nAs portas da mesa real estão abertas."
	cBody.ZIndex = 46
	cBody.Parent = concModal
	_conclusionBody = cBody

	UIStyleUtil.CreateActionButton(concModal, "MENU PRINCIPAL", UDim2.new(0, 175, 0, 42), UDim2.new(0.30, 0, 0.82, 0), {
		onClick = function()
			concModal.Visible = false
			if _onConclusionMenu then
				_onConclusionMenu()
			end
		end,
	}).ZIndex = 47
	UIStyleUtil.CreateActionButton(concModal, "INICIAR CAMPANHA", UDim2.new(0, 195, 0, 42), UDim2.new(0.70, 0, 0.82, 0), {
		onClick = function()
			concModal.Visible = false
			if _onConclusionCampaign then
				_onConclusionCampaign()
			end
		end,
	}).ZIndex = 47

	local sig = Instance.new("BindableEvent")
	_advanceEvent = sig

	local function tryAdvance()
		if not gui.Enabled or not introCatcher.Visible then
			return
		end
		if not _waitingClick then
			_skipTyping = true
		elseif _advanceEvent then
			_advanceEvent:Fire()
		end
	end

	introCatcher.Activated:Connect(tryAdvance)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not gui.Enabled then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonA and introCatcher.Visible then
			tryAdvance()
			return
		end
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Return then
			tryAdvance()
		end
	end)

	gui.Parent = playerGui
	_gui = gui
end

function TutorialDialogue.Show()
	ensureFloatLoop()
	if _gui then
		_gui.Enabled = true
	end
end

function TutorialDialogue.Hide()
	_introToken += 1
	_reactionToken += 1
	if _waitingClick and _advanceEvent then
		_advanceEvent:Fire()
	end
	table.clear(_floatingIntroChars)
	table.clear(_floatingReactChars)
	if _introCharContainer then _introCharContainer:ClearAllChildren() end
	if _reactionCharContainer then _reactionCharContainer:ClearAllChildren() end
	if _floatConn then
		_floatConn:Disconnect()
		_floatConn = nil
	end
	if _confirmExitModal then _confirmExitModal.Visible = false end
	if _conclusionModal then _conclusionModal.Visible = false end
	if _ackBtn then _ackBtn.Visible = false end
	if _introBackdrop then _introBackdrop.Visible = false end
	if _reactionStrip then _reactionStrip.Visible = false end
	if _gui then
		_gui.Enabled = false
	end
end

function TutorialDialogue.UpdateStepBanner(state: TutorialStepState)
	if _stepTitleLbl then
		_stepTitleLbl.Text = `{state.title} ({state.stepIndex}/{math.max(1, state.totalSteps - 1)})`
	end
	if _instructionLbl then
		_instructionLbl.Text = state.instructionText
	end
	if _ackBtn then
		_ackBtn.Visible = false
	end
end

function TutorialDialogue.SetAcknowledgeVisible(visible: boolean)
	if _ackBtn then
		_ackBtn.Visible = visible
	end
end

function TutorialDialogue.PlayIntroLines(lines: { string })
	if not _introBackdrop or not _introCharContainer or not _advanceEvent or #lines == 0 then
		return
	end
	ensureFloatLoop()
	_introToken += 1
	_reactionToken += 1
	local myToken = _introToken
	if _waitingClick then
		_advanceEvent:Fire()
		task.wait()
	end
	if _introToken ~= myToken then
		return
	end

	if _reactionStrip then _reactionStrip.Visible = false end
	_introBackdrop.Visible = true

	for _, line in lines do
		if _introToken ~= myToken then
			return
		end
		_waitingClick = false
		_skipTyping = false
		if _introHintLbl then _introHintLbl.Visible = false end

		local labels = buildFloatingText(_introCharContainer, _floatingIntroChars, line, TutorialConfig.EntityColor, 30, 38)
		for idx, lbl in labels do
			if _introToken ~= myToken then
				return
			end
			if _skipTyping then
				for _, rest in labels do
					rest.TextTransparency = 0
					rest.TextStrokeTransparency = 0.15
				end
				break
			end
			lbl.TextTransparency = 0
			lbl.TextStrokeTransparency = 0.15
			if idx % 3 == 1 then
				AudioController.PlaySFX("Hover", 0.72 + math.random() * 0.12, 0.15)
			end
			task.wait(0.020)
		end

		if _introToken ~= myToken then
			return
		end
		_waitingClick = true
		if _introHintLbl then _introHintLbl.Visible = true end
		_advanceEvent.Event:Wait()
		if _introToken ~= myToken then
			return
		end
		AudioController.PlaySFX("Confirm", 0.95, 0.24)
	end

	_waitingClick = false
	table.clear(_floatingIntroChars)
	if _introCharContainer then _introCharContainer:ClearAllChildren() end
	if _introHintLbl then _introHintLbl.Visible = false end
	_introBackdrop.Visible = false
end

function TutorialDialogue.ShowReaction(kind: string, text: string)
	if not _reactionStrip or not _reactionCharContainer then
		return
	end
	ensureFloatLoop()
	_reactionToken += 1
	local myReaction = _reactionToken
	local col = if kind == "Error"
		then ThemeConfig.Colors.BloodCrimson
		elseif kind == "Hint"
		then Color3.fromRGB(165, 212, 255)
		else TutorialConfig.EntityColor

	local rStroke = _reactionStrip:FindFirstChildOfClass("UIStroke")
	if rStroke then
		rStroke.Color = col
	end

	local labels = buildFloatingText(_reactionCharContainer, _floatingReactChars, text, col, 20, 26)
	for _, lbl in labels do
		lbl.TextTransparency = 0
		lbl.TextStrokeTransparency = 0.2
	end

	_reactionStrip.Visible = true
	_reactionStrip.Position = UDim2.new(0.5, 0, 0.178, 0)
	TweenService:Create(_reactionStrip, TweenInfo.new(0.18, Enum.EasingStyle.Back), {
		Position = UDim2.new(0.5, 0, 0.172, 0),
	}):Play()

	if kind == "Error" then
		AudioController.PlaySFX("Cancel", 0.85, 0.3)
	else
		AudioController.PlaySFX("Hover", 0.92, 0.2)
	end

	task.delay(4.0, function()
		if _reactionToken == myReaction and _reactionStrip then
			_reactionStrip.Visible = false
			table.clear(_floatingReactChars)
			if _reactionCharContainer then _reactionCharContainer:ClearAllChildren() end
		end
	end)
end

function TutorialDialogue.ShowConclusion()
	if _conclusionModal then
		_conclusionModal.Visible = true
		local campBtn = _conclusionModal:FindFirstChild("INICIAR CAMPANHAButton") :: GuiObject?
		if campBtn and campBtn:IsA("GuiButton") then
			game:GetService("GuiService").SelectedObject = campBtn
		end
	end
end

return TutorialDialogue
