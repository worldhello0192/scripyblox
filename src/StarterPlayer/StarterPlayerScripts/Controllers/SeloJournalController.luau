--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local SigilConfig = require(ReplicatedStorage.Shared.Configs.SigilConfig)
local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)

local AudioController = require(script.Parent.AudioController)
local SeloIconRenderer = require(script.Parent.SeloIconRenderer)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

local SeloJournalController = {}

local _gui: ScreenGui? = nil
local _panel: Frame? = nil
local _titleLabel: TextLabel? = nil
local _descLabel: TextLabel? = nil
local _iconPatch: Frame? = nil
local _activeSeloId: string? = nil
local _activeSeloList: { string } = {}
local _activeSeloIndex = 1
local _openedAt = 0
local _closedAt = 0

local INK_CHARCOAL = Color3.fromRGB(22, 14, 10)
local PARCHMENT_OCHRE = Color3.fromRGB(196, 124, 46)
local PARCHMENT_BORDER = Color3.fromRGB(30, 18, 12)

local function buildOrnamentFlourish(parent: Frame)
	-- Minimal hand-drawn ink corner flourish matching Inscryption Rulebook right edge
	local rightCol = Instance.new("Frame")
	rightCol.Size = UDim2.new(0, 72, 0.88, 0)
	rightCol.Position = UDim2.new(0.975, 0, 0.5, 0)
	rightCol.AnchorPoint = Vector2.new(1, 0.5)
	rightCol.BackgroundTransparency = 1
	rightCol.ZIndex = 93
	rightCol.Parent = parent

	local stem = Instance.new("Frame")
	stem.Size = UDim2.new(0, 3, 0.72, 0)
	stem.Position = UDim2.fromScale(0.55, 0.52)
	stem.AnchorPoint = Vector2.new(0.5, 0.5)
	stem.BackgroundColor3 = INK_CHARCOAL
	stem.BorderSizePixel = 0
	stem.ZIndex = 94
	stem.Parent = rightCol

	local petals = {
		{ UDim2.fromScale(0.32, 0.16), UDim2.fromScale(0.34, 0.34), -32 },
		{ UDim2.fromScale(0.32, 0.16), UDim2.fromScale(0.74, 0.30), 28 },
		{ UDim2.fromScale(0.28, 0.14), UDim2.fromScale(0.36, 0.56), -24 },
		{ UDim2.fromScale(0.28, 0.14), UDim2.fromScale(0.72, 0.54), 24 },
		{ UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.55, 0.20), 45 },
	}
	for _, p in petals do
		local f = Instance.new("Frame")
		f.Size = p[1]
		f.Position = p[2]
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Rotation = p[3]
		f.BackgroundColor3 = INK_CHARCOAL
		f.BorderSizePixel = 0
		f.ZIndex = 94
		f.Parent = rightCol
		Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
	end
end

local function ensureGui()
	if _gui and _gui.Parent then
		return
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensSeloJournalGui", 60, true)
	gui.Enabled = false

	-- Full-screen click-to-close backdrop (blocks underlying board/card clicks while journal is open)
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "JournalCloseCatcher"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(4, 3, 4)
	backdrop.BackgroundTransparency = 0.55
	backdrop.Text = ""
	backdrop.AutoButtonColor = false
	backdrop.Modal = true
	backdrop.ZIndex = 90
	backdrop.Parent = gui

	local panel = Instance.new("Frame")
	panel.Name = "RulebookStrip"
	panel.Size = UDim2.new(0.70, 0, 0, 198)
	panel.Position = UDim2.fromScale(0.5, 0.48)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.BackgroundColor3 = PARCHMENT_OCHRE
	panel.BorderSizePixel = 0
	panel.ZIndex = 91
	panel.Parent = backdrop
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 4)

	local outerStroke = Instance.new("UIStroke")
	outerStroke.Color = PARCHMENT_BORDER
	outerStroke.Thickness = 3.8
	outerStroke.Parent = panel

	local innerLine = Instance.new("Frame")
	innerLine.Size = UDim2.new(1, -12, 1, -12)
	innerLine.Position = UDim2.fromScale(0.5, 0.5)
	innerLine.AnchorPoint = Vector2.new(0.5, 0.5)
	innerLine.BackgroundTransparency = 1
	innerLine.ZIndex = 92
	innerLine.Parent = panel
	local inStroke = Instance.new("UIStroke")
	inStroke.Color = INK_CHARCOAL
	inStroke.Thickness = 1.8
	inStroke.Parent = innerLine

	local pScale = Instance.new("UIScale")
	pScale.Scale = 1
	pScale.Parent = panel

	local header = Instance.new("TextLabel")
	header.Name = "AppendixHeader"
	header.Size = UDim2.new(0.72, 0, 0, 20)
	header.Position = UDim2.new(0.5, 0, 0.05, 0)
	header.AnchorPoint = Vector2.new(0.5, 0)
	header.BackgroundTransparency = 1
	header.Font = ThemeConfig.Fonts.Heavyweight
	header.Text = "APÊNDICE — DICIONÁRIO DE SELOS"
	header.TextColor3 = INK_CHARCOAL
	header.TextScaled = true
	header.ZIndex = 94
	header.Parent = panel

	-- Left stitched dark leather icon patch
	local iconPatch = Instance.new("Frame")
	iconPatch.Name = "JournalSeloPatch"
	iconPatch.Size = UDim2.new(0, 102, 0, 102)
	iconPatch.Position = UDim2.new(0.035, 0, 0.52, 0)
	iconPatch.AnchorPoint = Vector2.new(0, 0.5)
	iconPatch.BackgroundColor3 = Color3.fromRGB(36, 22, 16)
	iconPatch.BorderSizePixel = 0
	iconPatch.ZIndex = 94
	iconPatch.Parent = panel
	_iconPatch = iconPatch

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Name = "SeloTitle"
	titleLbl.Size = UDim2.new(0.63, 0, 0, 42)
	titleLbl.Position = UDim2.new(0.205, 0, 0.19, 0)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = ThemeConfig.Fonts.Heavyweight
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.TextColor3 = INK_CHARCOAL
	titleLbl.Text = "SELO"
	titleLbl.TextScaled = true
	titleLbl.ZIndex = 94
	titleLbl.Parent = panel
	_titleLabel = titleLbl

	local descLbl = Instance.new("TextLabel")
	descLbl.Name = "SeloDescription"
	descLbl.Size = UDim2.new(0.64, 0, 0, 84)
	descLbl.Position = UDim2.new(0.205, 0, 0.43, 0)
	descLbl.BackgroundTransparency = 1
	descLbl.Font = ThemeConfig.Fonts.Heavyweight
	descLbl.RichText = true
	descLbl.TextXAlignment = Enum.TextXAlignment.Left
	descLbl.TextYAlignment = Enum.TextYAlignment.Top
	descLbl.TextWrapped = true
	descLbl.TextColor3 = Color3.fromRGB(24, 15, 10)
	descLbl.Text = ""
	descLbl.TextSize = 20
	descLbl.ZIndex = 94
	descLbl.Parent = panel
	local tc = Instance.new("UITextSizeConstraint")
	tc.MinTextSize = 15
	tc.MaxTextSize = 26
	tc.Parent = descLbl
	_descLabel = descLbl

	buildOrnamentFlourish(panel)

	local closeHint = Instance.new("TextLabel")
	closeHint.Name = "CloseHint"
	closeHint.Size = UDim2.new(0.70, 0, 0, 17)
	closeHint.Position = UDim2.new(0.5, 0, 0.94, 0)
	closeHint.AnchorPoint = Vector2.new(0.5, 1)
	closeHint.BackgroundTransparency = 1
	closeHint.Font = ThemeConfig.Fonts.Heavyweight
	closeHint.Text = "[Clique em qualquer lugar ou pressione A/B para fechar]"
	closeHint.TextColor3 = Color3.fromRGB(48, 28, 16)
	closeHint.TextScaled = true
	closeHint.ZIndex = 94
	closeHint.Parent = panel

	backdrop.Activated:Connect(function()
		if (os.clock() - _openedAt) < 0.25 then
			return
		end
		SeloJournalController.Close()
	end)

	UserInputService.InputBegan:Connect(function(input, _processed)
		if not gui.Enabled or (os.clock() - _openedAt) < 0.20 then
			return
		end
		if
			input.KeyCode == Enum.KeyCode.Escape
			or input.KeyCode == Enum.KeyCode.Space
			or input.KeyCode == Enum.KeyCode.Return
			or input.KeyCode == Enum.KeyCode.ButtonA
			or input.KeyCode == Enum.KeyCode.ButtonB
		then
			SeloJournalController.Close()
		elseif input.KeyCode == Enum.KeyCode.ButtonR2 and #_activeSeloList > 1 then
			SeloJournalController.CycleNext()
		end
	end)

	gui.Parent = playerGui
	_gui = gui
	_panel = panel
end

function SeloJournalController.Init()
	ensureGui()
end

function SeloJournalController.IsOpen(): boolean
	return _gui ~= nil and _gui.Enabled
end

function SeloJournalController.IsBlockingClick(): boolean
	return SeloJournalController.IsOpen() or (os.clock() - _openedAt) < 0.30 or (os.clock() - _closedAt) < 0.18
end

local function renderActiveSelo()
	if not _gui or not _panel or not _titleLabel or not _descLabel or not _iconPatch or not _activeSeloId then
		return
	end
	local seloId = _activeSeloId
	local def = SigilConfig.Get(seloId)
	local titleText = if def then string.upper(def.name) else string.upper(seloId)
	if #_activeSeloList > 1 then
		titleText = `{titleText}  ({_activeSeloIndex}/{#_activeSeloList})`
	end
	local descText = if def then string.upper(def.description) else "HABILIDADE ESPECIAL DE CRIATURA."

	_titleLabel.Text = titleText
	_descLabel.Text = UIStyleUtil.FormatHeavyweightRichText(descText, 24)
	local closeHint = _panel:FindFirstChild("CloseHint")
	if closeHint and closeHint:IsA("TextLabel") then
		closeHint.Text = if #_activeSeloList > 1
			then "[R2: Próximo selo  •  Clique ou A/B para fechar]"
			else "[Clique em qualquer lugar ou pressione A/B para fechar]"
	end

	SeloIconRenderer.DrawIcon(_iconPatch, seloId)
	SeloIconRenderer.UpdatePatchVisual(_iconPatch, seloId, false, 0, 0)
end

function SeloJournalController.Open(seloId: string)
	ensureGui()
	if not _gui or not _panel then
		return
	end
	_activeSeloList = { seloId }
	_activeSeloIndex = 1
	_activeSeloId = seloId
	_openedAt = os.clock()
	renderActiveSelo()

	_gui.Enabled = true
	AudioController.PlaySFX("Confirm", 1.12, 0.35)

	local sc = _panel:FindFirstChildOfClass("UIScale")
	if sc then
		sc.Scale = 0.88
		TweenService:Create(sc, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end

function SeloJournalController.OpenForList(seloIds: { string })
	if not seloIds or #seloIds == 0 then
		return
	end
	ensureGui()
	if not _gui or not _panel then
		return
	end
	_activeSeloList = table.clone(seloIds)
	_activeSeloIndex = 1
	_activeSeloId = _activeSeloList[1]
	_openedAt = os.clock()
	renderActiveSelo()

	_gui.Enabled = true
	AudioController.PlaySFX("Confirm", 1.12, 0.35)

	local sc = _panel:FindFirstChildOfClass("UIScale")
	if sc then
		sc.Scale = 0.88
		TweenService:Create(sc, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end

function SeloJournalController.CycleNext()
	if #_activeSeloList <= 1 then
		return
	end
	_activeSeloIndex = (_activeSeloIndex % #_activeSeloList) + 1
	_activeSeloId = _activeSeloList[_activeSeloIndex]
	_openedAt = os.clock()
	renderActiveSelo()
	AudioController.PlaySFX("Hover", 1.18, 0.3)
end

function SeloJournalController.Close()
	if not _gui or not _gui.Enabled then
		return
	end
	_activeSeloId = nil
	table.clear(_activeSeloList)
	_activeSeloIndex = 1
	_closedAt = os.clock()
	_gui.Enabled = false
	AudioController.PlaySFX("Cancel", 0.96, 0.24)
end

return SeloJournalController
