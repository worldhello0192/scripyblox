--!strict

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)

local AudioController = require(script.Parent.AudioController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

local DialogueController = {}

local _gui: ScreenGui? = nil
local _box: Frame? = nil
local _stroke: UIStroke? = nil
local _speakerLabel: TextLabel? = nil
local _bodyLabel: TextLabel? = nil
local _hintLabel: TextLabel? = nil

local _waitingAdvance = false
local _skipTypewriter = false
local _advanceSignal: BindableEvent? = nil

function DialogueController.Init()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensDialogueGui", 25, false)
	gui.Enabled = false

	local box = Instance.new("TextButton")
	box.Name = "DialogueBox"
	box.Size = UDim2.new(0.72, 0, 0.22, 0)
	box.Position = UDim2.new(0.5, 0, 0.84, 0)
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Text = ""
	box.AutoButtonColor = false
	box.Parent = gui
	UIStyleUtil.StyleParchmentPanel(box :: any, ThemeConfig.Colors.CandleAmber)
	_box = box :: any
	_stroke = box:FindFirstChildOfClass("UIStroke")

	local speaker = Instance.new("TextLabel")
	speaker.Size = UDim2.new(0.6, 0, 0, 30)
	speaker.Position = UDim2.new(0.03, 0, 0.08, 0)
	speaker.BackgroundTransparency = 1
	speaker.Font = ThemeConfig.Fonts.Title
	speaker.TextXAlignment = Enum.TextXAlignment.Left
	speaker.TextScaled = true
	speaker.Parent = box
	_speakerLabel = speaker

	local body = Instance.new("TextLabel")
	body.Size = UDim2.new(0.94, 0, 0.52, 0)
	body.Position = UDim2.new(0.03, 0, 0.34, 0)
	body.BackgroundTransparency = 1
	body.Font = ThemeConfig.Fonts.Body
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.TextWrapped = true
	body.TextColor3 = ThemeConfig.Colors.BoneWhite
	body.TextSize = 22
	body.Parent = box
	_bodyLabel = body

	local hint = Instance.new("TextLabel")
	hint.Size = UDim2.new(0.45, 0, 0, 20)
	hint.Position = UDim2.new(0.97, 0, 0.92, 0)
	hint.AnchorPoint = Vector2.new(1, 1)
	hint.BackgroundTransparency = 1
	hint.Font = ThemeConfig.Fonts.Mono
	hint.TextXAlignment = Enum.TextXAlignment.Right
	hint.Text = "[Clique ou Espaço para avançar]"
	hint.TextColor3 = ThemeConfig.Colors.MutedAsh
	hint.TextScaled = true
	hint.Parent = box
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

	box.Activated:Connect(triggerAdvance)
	UserInputService.InputBegan:Connect(function(input, processed)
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

function DialogueController.PlaySequence(speakerName: string, accentColor: Color3, lines: { string })
	if not _gui or not _speakerLabel or not _bodyLabel or not _stroke or not _advanceSignal then
		return
	end
	if #lines == 0 then
		return
	end

	_speakerLabel.Text = speakerName
	_speakerLabel.TextColor3 = accentColor
	_stroke.Color = accentColor
	_gui.Enabled = true

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		TweenService:Create(cc, TweenInfo.new(0.3), { TintColor = accentColor }):Play()
	end

	for _, line in lines do
		_waitingAdvance = false
		_skipTypewriter = false
		_bodyLabel.Text = ""

		local len = utf8.len(line) or #line
		local i = 0
		for _, codepoint in utf8.codes(line) do
			if _skipTypewriter then
				_bodyLabel.Text = line
				break
			end
			i += 1
			_bodyLabel.Text = _bodyLabel.Text .. utf8.char(codepoint)
			if i % 3 == 1 then
				AudioController.PlaySFX("Hover", 0.72 + math.random() * 0.12, 0.16)
			end
			task.wait(0.024)
		end

		_waitingAdvance = true
		_advanceSignal.Event:Wait()
		AudioController.PlaySFX("Confirm", 0.95, 0.25)
	end

	_gui.Enabled = false
	if cc then
		TweenService:Create(cc, TweenInfo.new(0.4), { TintColor = Color3.fromRGB(240, 232, 222) }):Play()
	end
end

return DialogueController
