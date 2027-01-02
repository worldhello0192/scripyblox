--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)
local AudioController = require(script.Parent.AudioController)
local GamepadController = require(script.Parent.GamepadController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type PlayerSettings = GameTypes.PlayerSettings

local SettingsController = {}

local _gui: ScreenGui? = nil
local _panel: Frame? = nil
local _currentSettings: PlayerSettings
local _onChange: (PlayerSettings) -> ()
local _onBack: () -> ()
local _refreshRows: { () -> () } = {}

local function cloneSettings(src: PlayerSettings): PlayerSettings
	return {
		masterVolume = src.masterVolume,
		musicVolume = src.musicVolume,
		sfxVolume = src.sfxVolume,
		graphicsQuality = src.graphicsQuality,
		cameraSensitivity = src.cameraSensitivity,
		extraVisualEffects = src.extraVisualEffects,
	}
end

local function createStepperRow(
	parent: Instance,
	order: number,
	labelText: string,
	getValueText: () -> string,
	onStep: (delta: number) -> ()
)
	local row = Instance.new("Frame")
	row.Name = "SettingRow_" .. tostring(order)
	row.Size = UDim2.new(1, 0, 0, 44)
	row.LayoutOrder = order
	row.BackgroundColor3 = ThemeConfig.Colors.DarkWood
	row.BackgroundTransparency = 0.55
	row.BorderSizePixel = 0

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 3)
	corner.Parent = row

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(0.55, -16, 1, 0)
	label.Position = UDim2.new(0, 14, 0, 0)
	label.BackgroundTransparency = 1
	label.Font = ThemeConfig.Fonts.Body
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = labelText
	label.TextColor3 = ThemeConfig.Colors.BoneWhite
	label.TextSize = 20
	label.Parent = row

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Size = UDim2.new(0, 96, 1, 0)
	valueLabel.Position = UDim2.new(1, -158, 0, 0)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Font = ThemeConfig.Fonts.Mono
	valueLabel.Text = getValueText()
	valueLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
	valueLabel.TextSize = 18
	valueLabel.Parent = row

	local function refresh()
		valueLabel.Text = getValueText()
	end
	table.insert(_refreshRows, refresh)

	UIStyleUtil.CreateActionButton(
		row,
		"-",
		UDim2.new(0, 36, 0, 32),
		UDim2.new(1, -184, 0.5, 0),
		{
			onHover = function()
				AudioController.PlaySFX("Hover", 0.95, 0.2)
			end,
			onClick = function()
				AudioController.PlaySFX("Confirm", 0.9, 0.3)
				onStep(-1)
				refresh()
			end,
		}
	)

	UIStyleUtil.CreateActionButton(
		row,
		"+",
		UDim2.new(0, 36, 0, 32),
		UDim2.new(1, -34, 0.5, 0),
		{
			onHover = function()
				AudioController.PlaySFX("Hover", 1.05, 0.2)
			end,
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.05, 0.3)
				onStep(1)
				refresh()
			end,
		}
	)

	row.Parent = parent
end

local function createToggleRow(
	parent: Instance,
	order: number,
	labelText: string,
	getState: () -> boolean,
	onToggle: () -> ()
)
	local row = Instance.new("Frame")
	row.Name = "SettingRow_" .. tostring(order)
	row.Size = UDim2.new(1, 0, 0, 44)
	row.LayoutOrder = order
	row.BackgroundColor3 = ThemeConfig.Colors.DarkWood
	row.BackgroundTransparency = 0.55
	row.BorderSizePixel = 0

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 3)
	corner.Parent = row

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(0.62, -16, 1, 0)
	label.Position = UDim2.new(0, 14, 0, 0)
	label.BackgroundTransparency = 1
	label.Font = ThemeConfig.Fonts.Body
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = labelText
	label.TextColor3 = ThemeConfig.Colors.BoneWhite
	label.TextSize = 20
	label.Parent = row

	local toggleButton: TextButton
	local function refresh()
		local enabled = getState()
		toggleButton.Text = if enabled then "ATIVADO" else "DESATIVADO"
		toggleButton.TextColor3 = if enabled then ThemeConfig.Colors.CandleAmber else ThemeConfig.Colors.MutedAsh
	end

	toggleButton = UIStyleUtil.CreateActionButton(
		row,
		"ATIVADO",
		UDim2.new(0, 136, 0, 32),
		UDim2.new(1, -82, 0.5, 0),
		{
			onHover = function()
				AudioController.PlaySFX("Hover", 1.0, 0.2)
			end,
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.0, 0.35)
				onToggle()
				refresh()
			end,
		}
	)
	refresh()
	table.insert(_refreshRows, refresh)

	row.Parent = parent
end

local function emitChange()
	_onChange(cloneSettings(_currentSettings))
end

function SettingsController.Init(
	initialSettings: PlayerSettings,
	callbacks: { onChange: (PlayerSettings) -> (), onBack: () -> () }
)
	_currentSettings = cloneSettings(initialSettings)
	_onChange = callbacks.onChange
	_onBack = callbacks.onBack

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensSettingsGui", 15, false)
	gui.Enabled = false

	local panel = Instance.new("Frame")
	panel.Name = "SettingsPanel"
	panel.Size = UDim2.new(0.62, 0, 0.78, 0)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Active = true
	UIStyleUtil.StyleParchmentPanel(panel, ThemeConfig.Colors.AgedPaperDark)
	GamepadController.EnsureGroup(panel)
	panel.Parent = gui
	_panel = panel

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -40, 0, 44)
	title.Position = UDim2.new(0.5, 0, 0, 18)
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.BackgroundTransparency = 1
	title.Font = ThemeConfig.Fonts.Title
	title.Text = "CONFIGURAÇÕES"
	title.TextColor3 = ThemeConfig.Colors.BoneWhite
	title.TextScaled = true
	title.Parent = panel

	local list = Instance.new("ScrollingFrame")
	list.Size = UDim2.new(1, -48, 1, -140)
	list.Position = UDim2.new(0.5, 0, 0, 74)
	list.AnchorPoint = Vector2.new(0.5, 0)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 5
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.Parent = list

	createStepperRow(list, 1, "Volume Geral", function()
		return `{math.round(_currentSettings.masterVolume * 100)}%`
	end, function(delta: number)
		_currentSettings.masterVolume = math.clamp(math.round((_currentSettings.masterVolume + delta * 0.1) * 10) / 10, 0, 1)
		emitChange()
	end)

	createStepperRow(list, 2, "Volume da Música", function()
		return `{math.round(_currentSettings.musicVolume * 100)}%`
	end, function(delta: number)
		_currentSettings.musicVolume = math.clamp(math.round((_currentSettings.musicVolume + delta * 0.1) * 10) / 10, 0, 1)
		emitChange()
	end)

	createStepperRow(list, 3, "Volume dos Efeitos", function()
		return `{math.round(_currentSettings.sfxVolume * 100)}%`
	end, function(delta: number)
		_currentSettings.sfxVolume = math.clamp(math.round((_currentSettings.sfxVolume + delta * 0.1) * 10) / 10, 0, 1)
		emitChange()
	end)

	local QUALITY_NAMES = { "Baixa", "Média", "Alta" }
	createStepperRow(list, 4, "Qualidade Gráfica", function()
		return QUALITY_NAMES[_currentSettings.graphicsQuality] or "Média"
	end, function(delta: number)
		_currentSettings.graphicsQuality = math.clamp(_currentSettings.graphicsQuality + delta, 1, 3)
		emitChange()
	end)

	createStepperRow(list, 5, "Sensibilidade da Câmera", function()
		return string.format("%.2fx", _currentSettings.cameraSensitivity)
	end, function(delta: number)
		_currentSettings.cameraSensitivity = math.clamp(math.round((_currentSettings.cameraSensitivity + delta * 0.25) * 100) / 100, 0.25, 2.0)
		emitChange()
	end)

	createToggleRow(list, 6, "Efeitos Visuais Adicionais", function()
		return _currentSettings.extraVisualEffects
	end, function()
		_currentSettings.extraVisualEffects = not _currentSettings.extraVisualEffects
		emitChange()
	end)

	UIStyleUtil.CreateActionButton(
		panel,
		"VOLTAR",
		UDim2.new(0, 190, 0, 44),
		UDim2.new(0.5, 0, 1, -36),
		{
			onHover = function()
				AudioController.PlaySFX("Hover", 0.95, 0.25)
			end,
			onClick = function()
				AudioController.PlaySFX("Cancel", 1.0, 0.4)
				_onBack()
			end,
		}
	)

	UserInputService.InputBegan:Connect(function(input: InputObject)
		if gui.Enabled and (input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Escape) then
			AudioController.PlaySFX("Cancel", 1.0, 0.4)
			_onBack()
		end
	end)

	gui.Parent = playerGui
	_gui = gui
end

function SettingsController.SetSettings(settings: PlayerSettings)
	_currentSettings = cloneSettings(settings)
	for _, refresh in _refreshRows do
		refresh()
	end
end

function SettingsController.Show()
	if _gui then
		_gui.Enabled = true
		if _panel then
			GamepadController.FocusFirst(_panel)
		end
	end
end

function SettingsController.Hide()
	if _gui then
		_gui.Enabled = false
	end
end

return SettingsController
