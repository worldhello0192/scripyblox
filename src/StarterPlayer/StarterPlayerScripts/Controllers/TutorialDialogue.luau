--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type TutorialStepState = GameTypes.TutorialStepState

local TutorialDialogue = {}

local _gui: ScreenGui? = nil
local _hudPanel: Frame? = nil
local _stepTitleLbl: TextLabel? = nil
local _instructionLbl: TextLabel? = nil
local _speechStrip: Frame? = nil
local _speechClickBtn: TextButton? = nil
local _speechTextLbl: TextLabel? = nil
local _advanceHintLbl: TextLabel? = nil
local _ackBtn: TextButton? = nil
local _confirmExitModal: Frame? = nil
local _conclusionModal: Frame? = nil
local _conclusionBody: TextLabel? = nil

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

local function buildGradient(parent: GuiObject, accent: Color3)
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, accent:Lerp(Color3.new(1, 1, 1), 0.35)),
		ColorSequenceKeypoint.new(0.6, accent),
		ColorSequenceKeypoint.new(1, accent:Lerp(Color3.fromRGB(36, 20, 12), 0.4)),
	})
	grad.Parent = parent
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

	-- Subtle top-left Exit Tutorial button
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

	-- Discreet top-center Objective / Step tracker + Repeat button
	local hud = Instance.new("Frame")
	hud.Name = "TutorialStepBanner"
	hud.Size = UDim2.new(0.56, 0, 0, 52)
	hud.Position = UDim2.new(0.5, 0, 0.118, 0)
	hud.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(hud, ThemeConfig.Colors.CandleAmber)
	hud.BackgroundTransparency = 0.18
	hud.Parent = gui
	_hudPanel = hud

	local stepTitle = Instance.new("TextLabel")
	stepTitle.Size = UDim2.new(0.76, 0, 0, 20)
	stepTitle.Position = UDim2.new(0.03, 0, 0.10, 0)
	stepTitle.BackgroundTransparency = 1
	stepTitle.Font = ThemeConfig.Fonts.Title
	stepTitle.TextXAlignment = Enum.TextXAlignment.Left
	stepTitle.TextColor3 = ThemeConfig.Colors.CandleAmber
	stepTitle.TextScaled = true
	stepTitle.Parent = hud
	_stepTitleLbl = stepTitle

	local instr = Instance.new("TextLabel")
	instr.Size = UDim2.new(0.78, 0, 0, 24)
	instr.Position = UDim2.new(0.03, 0, 0.50, 0)
	instr.BackgroundTransparency = 1
	instr.Font = ThemeConfig.Fonts.Body
	instr.TextXAlignment = Enum.TextXAlignment.Left
	instr.TextColor3 = ThemeConfig.Colors.BoneWhite
	instr.TextScaled = true
	instr.Parent = hud
	_instructionLbl = instr

	UIStyleUtil.CreateActionButton(hud, "REPETIR", UDim2.new(0, 88, 0, 32), UDim2.new(0.97, -44, 0.5, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 1.05, 0.2) end,
		onClick = function()
			AudioController.PlaySFX("Confirm", 1.0, 0.3)
			if _onRepeatRequested then
				_onRepeatRequested()
			end
		end,
	})

	-- Non-blocking Entity Dialogue Strip seated cleanly under the top banner / Observer eyes
	local speech = Instance.new("Frame")
	speech.Name = "EntitySpeechStrip"
	speech.Size = UDim2.new(0.64, 0, 0, 64)
	speech.Position = UDim2.new(0.5, 0, 0.215, 0)
	speech.AnchorPoint = Vector2.new(0.5, 0.5)
	speech.Active = false
	speech.Visible = false
	speech.ZIndex = 24
	UIStyleUtil.StyleParchmentPanel(speech, TutorialConfig.EntityColor)
	speech.BackgroundTransparency = 0.14
	speech.Parent = gui
	_speechStrip = speech

	local clickBtn = Instance.new("TextButton")
	clickBtn.Name = "ClickAdvanceOverlay"
	clickBtn.Size = UDim2.fromScale(1, 1)
	clickBtn.BackgroundTransparency = 1
	clickBtn.Text = ""
	clickBtn.AutoButtonColor = false
	clickBtn.Visible = false
	clickBtn.ZIndex = 27
	clickBtn.Parent = speech
	_speechClickBtn = clickBtn

	local spkName = Instance.new("TextLabel")
	spkName.Size = UDim2.new(0.4, 0, 0, 18)
	spkName.Position = UDim2.new(0.03, 0, 0.08, 0)
	spkName.BackgroundTransparency = 1
	spkName.Font = ThemeConfig.Fonts.Mono
	spkName.TextXAlignment = Enum.TextXAlignment.Left
	spkName.Text = "O OBSERVADOR"
	spkName.TextColor3 = TutorialConfig.EntityColor
	spkName.TextScaled = true
	spkName.ZIndex = 25
	spkName.Parent = speech

	local sBody = Instance.new("TextLabel")
	sBody.Size = UDim2.new(0.94, 0, 0.58, 0)
	sBody.Position = UDim2.new(0.03, 0, 0.34, 0)
	sBody.BackgroundTransparency = 1
	sBody.Font = ThemeConfig.Fonts.Body
	sBody.TextXAlignment = Enum.TextXAlignment.Left
	sBody.TextWrapped = true
	sBody.TextColor3 = Color3.new(1, 1, 1)
	sBody.TextScaled = true
	sBody.ZIndex = 25
	sBody.Parent = speech
	buildGradient(sBody, TutorialConfig.EntityColor)
	_speechTextLbl = sBody

	local advHint = Instance.new("TextLabel")
	advHint.Size = UDim2.new(0.36, 0, 0, 16)
	advHint.Position = UDim2.new(0.97, 0, 0.08, 0)
	advHint.AnchorPoint = Vector2.new(1, 0)
	advHint.BackgroundTransparency = 1
	advHint.Font = ThemeConfig.Fonts.Mono
	advHint.TextXAlignment = Enum.TextXAlignment.Right
	advHint.Text = "[Clique ou Espaço]"
	advHint.TextColor3 = ThemeConfig.Colors.MutedAsh
	advHint.TextScaled = true
	advHint.Visible = false
	advHint.ZIndex = 25
	advHint.Parent = speech
	_advanceHintLbl = advHint

	-- Acknowledge button for observation-only steps (Step 3 Scale)
	local ackBtn = UIStyleUtil.CreateActionButton(gui, "ENTENDIDO →", UDim2.new(0, 175, 0, 38), UDim2.new(0.5, 0, 0.295, 0), {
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
	cBody.Text = "Você dominou as cartas, sacrifícios, ossos, sigilos e a balança.\nAs portas da mesa real estão abertas."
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
		if not gui.Enabled or not speech.Visible or not clickBtn.Visible then
			return
		end
		if not _waitingClick then
			_skipTyping = true
		elseif _advanceEvent then
			_advanceEvent:Fire()
		end
	end

	clickBtn.Activated:Connect(tryAdvance)
	UserInputService.InputBegan:Connect(function(input, processed)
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
	if _confirmExitModal then _confirmExitModal.Visible = false end
	if _conclusionModal then _conclusionModal.Visible = false end
	if _ackBtn then _ackBtn.Visible = false end
	if _speechClickBtn then _speechClickBtn.Visible = false end
	if _speechStrip then _speechStrip.Visible = false end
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
	if not _speechStrip or not _speechTextLbl or not _advanceEvent or #lines == 0 then
		return
	end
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
	local stroke = _speechStrip:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = TutorialConfig.EntityColor
	end
	_speechStrip.Position = UDim2.new(0.5, 0, 0.215, 0)
	_speechStrip.Visible = true
	if _speechClickBtn then _speechClickBtn.Visible = true end
	for _, line in lines do
		if _introToken ~= myToken then
			return
		end
		_waitingClick = false
		_skipTyping = false
		if _advanceHintLbl then _advanceHintLbl.Visible = true end
		_speechTextLbl.Text = ""
		local i = 0
		for _, cp in utf8.codes(line) do
			if _introToken ~= myToken then
				return
			end
			if _skipTyping then
				_speechTextLbl.Text = line
				break
			end
			i += 1
			_speechTextLbl.Text ..= utf8.char(cp)
			if i % 4 == 1 then
				AudioController.PlaySFX("Hover", 0.78 + math.random() * 0.1, 0.12)
			end
			task.wait(0.018)
		end
		if _introToken ~= myToken then
			return
		end
		_waitingClick = true
		_advanceEvent.Event:Wait()
		if _introToken ~= myToken then
			return
		end
		AudioController.PlaySFX("Confirm", 0.95, 0.22)
	end
	_waitingClick = false
	if _advanceHintLbl then _advanceHintLbl.Visible = false end
	if _speechClickBtn then _speechClickBtn.Visible = false end
	_speechStrip.Visible = false
end

function TutorialDialogue.ShowReaction(kind: string, text: string)
	if not _speechStrip or not _speechTextLbl then
		return
	end
	_reactionToken += 1
	local myReaction = _reactionToken
	if _advanceHintLbl then _advanceHintLbl.Visible = false end
	if _speechClickBtn then _speechClickBtn.Visible = false end
	_speechStrip.Visible = true
	local col = if kind == "Error"
		then ThemeConfig.Colors.BloodCrimson
		elseif kind == "Hint"
		then Color3.fromRGB(190, 215, 255)
		else TutorialConfig.EntityColor
	local stroke = _speechStrip:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = col
	end
	_speechTextLbl.Text = text
	_speechStrip.Position = UDim2.new(0.5, 0, 0.22, 0)
	TweenService:Create(_speechStrip, TweenInfo.new(0.18, Enum.EasingStyle.Back), {
		Position = UDim2.new(0.5, 0, 0.212, 0),
	}):Play()

	if kind == "Error" then
		AudioController.PlaySFX("Cancel", 0.85, 0.3)
	else
		AudioController.PlaySFX("Hover", 0.92, 0.2)
	end

	task.delay(3.8, function()
		if _reactionToken == myReaction and _speechStrip and (not _speechClickBtn or not _speechClickBtn.Visible) then
			_speechStrip.Visible = false
		end
	end)
end

function TutorialDialogue.ShowConclusion()
	if _conclusionModal then
		_conclusionModal.Visible = true
	end
end

return TutorialDialogue
