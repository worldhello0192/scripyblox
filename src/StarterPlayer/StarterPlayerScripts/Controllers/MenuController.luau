--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local AudioController = require(script.Parent.AudioController)
local DesertSceneryController = require(script.Parent.DesertSceneryController)
local GamepadController = require(script.Parent.GamepadController)
local SlothSceneryController = require(script.Parent.SlothSceneryController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

local MenuController = {}

local _gui: ScreenGui? = nil
local _root: Frame? = nil
local _creditsModal: Frame? = nil
local _playBtn: TextButton? = nil
local _creditsBtn: TextButton? = nil
local _creditsCloseBtn: TextButton? = nil
local _callbacks: {
	onPlay: () -> (),
	onTutorial: () -> (),
	onSettings: () -> (),
}

local function buildCreditsModal(parent: Frame)
	local modal = Instance.new("Frame")
	modal.Name = "CreditsModal"
	modal.Size = UDim2.fromScale(0.48, 0.56)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Visible = false
	modal.Active = true
	modal.ZIndex = 20
	UIStyleUtil.StyleParchmentPanel(modal, ThemeConfig.Colors.CandleAmber)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -40, 0, 44)
	title.Position = UDim2.new(0.5, 0, 0, 24)
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.BackgroundTransparency = 1
	title.Font = ThemeConfig.Fonts.Title
	title.Text = "CRÉDITOS"
	title.TextColor3 = ThemeConfig.Colors.CandleAmber
	title.TextScaled = true
	title.ZIndex = 21
	title.Parent = modal

	local body = Instance.new("TextLabel")
	body.Size = UDim2.new(1, -56, 1, -140)
	body.Position = UDim2.new(0.5, 0, 0, 82)
	body.AnchorPoint = Vector2.new(0.5, 0)
	body.BackgroundTransparency = 1
	body.Font = Enum.Font.GothamMedium
	body.TextWrapped = true
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.TextSize = 21
	body.TextColor3 = ThemeConfig.Colors.BoneWhite
	body.Text = "DARK OMENS\n\nUm roguelike de cartas em primeira pessoa sobre escolhas irreversíveis diante dos Sete Pecados Capitais.\n\nDesign, Arquitetura Luau & Arte Procedural: Equipe scripyblox\nInspiração conceitual: Jogos físicos de cartas e gravuras sombrias originais."
	body.ZIndex = 21
	body.Parent = modal

	local closeBtn = UIStyleUtil.CreateActionButton(
		modal,
		"FECHAR",
		UDim2.new(0, 170, 0, 42),
		UDim2.new(0.5, 0, 1, -38),
		{
			onHover = function()
				AudioController.PlaySFX("Hover", 1.05, 0.25)
			end,
			onClick = function()
				AudioController.PlaySFX("Cancel", 1.0, 0.35)
				modal.Visible = false
				if _root then
					GamepadController.FocusFirst(_root, _creditsBtn)
				end
			end,
		}
	)
	closeBtn.ZIndex = 22
	_creditsCloseBtn = closeBtn

	GamepadController.EnsureGroup(modal)
	modal.Parent = parent
	_creditsModal = modal
end

function MenuController.Init(callbacks: { onPlay: () -> (), onTutorial: () -> (), onSettings: () -> () })
	_callbacks = callbacks
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local gui = UIStyleUtil.CreateScreenGui("DarkOmensMenuGui", 10, false)
	gui.Enabled = false

	local root = Instance.new("Frame")
	root.Name = "MenuRoot"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Parent = gui

	local leftPanel = Instance.new("Frame")
	leftPanel.Name = "LeftMenuPanel"
	leftPanel.Size = UDim2.new(0, 340, 0, 468)
	leftPanel.Position = UDim2.new(0.06, 0, 0.5, 0)
	leftPanel.AnchorPoint = Vector2.new(0, 0.5)
	UIStyleUtil.StyleParchmentPanel(leftPanel, ThemeConfig.Colors.AgedPaperDark)
	GamepadController.EnsureGroup(leftPanel)
	leftPanel.Parent = root

	local title = Instance.new("TextLabel")
	title.Name = "GameTitle"
	title.Size = UDim2.new(1, -32, 0, 62)
	title.Position = UDim2.new(0.5, 0, 0, 26)
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.BackgroundTransparency = 1
	title.Font = ThemeConfig.Fonts.Title
	title.Text = "DARK OMENS"
	title.TextColor3 = ThemeConfig.Colors.BoneWhite
	title.TextScaled = true
	title.Parent = leftPanel

	local subtitle = Instance.new("TextLabel")
	subtitle.Name = "Subtitle"
	subtitle.Size = UDim2.new(1, -28, 0, 34)
	subtitle.Position = UDim2.new(0.5, 0, 0, 88)
	subtitle.AnchorPoint = Vector2.new(0.5, 0)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.GothamMedium
	subtitle.Text = "Sente-se à mesa. Escolha seu destino."
	subtitle.TextColor3 = ThemeConfig.Colors.BoneWhite
	subtitle.TextScaled = true
	subtitle.Parent = leftPanel

	local divider = Instance.new("Frame")
	divider.Size = UDim2.new(0.8, 0, 0, 1)
	divider.Position = UDim2.new(0.5, 0, 0, 130)
	divider.AnchorPoint = Vector2.new(0.5, 0)
	divider.BackgroundColor3 = ThemeConfig.Colors.AgedPaperDark
	divider.BackgroundTransparency = 0.45
	divider.BorderSizePixel = 0
	divider.Parent = leftPanel

	_playBtn = UIStyleUtil.CreateActionButton(
		leftPanel,
		"JOGAR",
		UDim2.new(0.78, 0, 0, 50),
		UDim2.new(0.5, 0, 0, 178),
		{
			onHover = function()
				AudioController.PlaySFX("Hover", 1.0, 0.25)
			end,
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.0, 0.45)
				_callbacks.onPlay()
			end,
		}
	)

	local tutBtn = UIStyleUtil.CreateActionButton(
		leftPanel,
		"TUTORIAL",
		UDim2.new(0.78, 0, 0, 50),
		UDim2.new(0.5, 0, 0, 242),
		{
			onHover = function()
				AudioController.PlaySFX("Hover", 1.08, 0.25)
			end,
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.12, 0.45)
				_callbacks.onTutorial()
			end,
		}
	)
	local tutStroke = tutBtn:FindFirstChildOfClass("UIStroke")
	if tutStroke then
		tutStroke.Color = ThemeConfig.Colors.CandleAmber
	end

	UIStyleUtil.CreateActionButton(
		leftPanel,
		"CONFIGURAÇÕES",
		UDim2.new(0.78, 0, 0, 50),
		UDim2.new(0.5, 0, 0, 306),
		{
			onHover = function()
				AudioController.PlaySFX("Hover", 0.96, 0.25)
			end,
			onClick = function()
				AudioController.PlaySFX("Confirm", 0.95, 0.4)
				_callbacks.onSettings()
			end,
		}
	)

	_creditsBtn = UIStyleUtil.CreateActionButton(
		leftPanel,
		"CRÉDITOS",
		UDim2.new(0.78, 0, 0, 50),
		UDim2.new(0.5, 0, 0, 370),
		{
			onHover = function()
				AudioController.PlaySFX("Hover", 0.92, 0.25)
			end,
			onClick = function()
				AudioController.PlaySFX("Confirm", 0.9, 0.4)
				if _creditsModal then
					_creditsModal.Visible = not _creditsModal.Visible
					if _creditsModal.Visible then
						GamepadController.FocusFirst(_creditsModal, _creditsCloseBtn)
					else
						GamepadController.FocusFirst(leftPanel, _creditsBtn)
					end
				end
			end,
		}
	)

	buildCreditsModal(root)

	UserInputService.InputBegan:Connect(function(input: InputObject)
		if not gui.Enabled then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonB and _creditsModal and _creditsModal.Visible then
			AudioController.PlaySFX("Cancel", 1.0, 0.35)
			_creditsModal.Visible = false
			GamepadController.FocusFirst(leftPanel, _creditsBtn)
		end
	end)

	gui.Parent = playerGui
	_gui = gui
	_root = root
end

function MenuController.Show()
	DesertSceneryController.SetActive(false)
	SlothSceneryController.SetActive(false)
	if not _gui or not _root then
		return
	end
	if _creditsModal then
		_creditsModal.Visible = false
	end

	_gui.Enabled = true
	local panel = _root:FindFirstChild("LeftMenuPanel")
	if panel and panel:IsA("Frame") then
		panel.Position = UDim2.new(-0.35, 0, 0.5, 0)
		TweenService:Create(
			panel,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Position = UDim2.new(0.06, 0, 0.5, 0) }
		):Play()
		GamepadController.FocusFirst(panel, _playBtn)
	end
end

function MenuController.Hide()
	if _gui then
		_gui.Enabled = false
	end
end

return MenuController
