--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CardView = require(script.Parent.CardView)
local GamepadController = require(script.Parent.GamepadController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type CardInstance = GameTypes.CardInstance

local HandDeckController = {}

local _gui: ScreenGui? = nil
local _handRow: Frame? = nil
local _deckCounter: TextLabel? = nil
local _startBtn: TextButton? = nil
local _onBackToMenu: () -> ()
local _onStartCombat: () -> ()

function HandDeckController.Init(callbacks: { onBackToMenu: () -> (), onStartCombat: () -> () })
	_onBackToMenu = callbacks.onBackToMenu
	_onStartCombat = callbacks.onStartCombat

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensHandGui", 11, false)
	gui.Enabled = false

	local banner = Instance.new("TextLabel")
	banner.Size = UDim2.new(0.7, 0, 0, 34)
	banner.Position = UDim2.new(0.5, 0, 0.05, 0)
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.BackgroundTransparency = 1
	banner.Font = ThemeConfig.Fonts.Title
	banner.Text = "BARALHO FORJADO — PRONTO PARA O COMBATE (ETAPA 3)"
	banner.TextColor3 = ThemeConfig.Colors.CandleAmber
	banner.TextScaled = true
	banner.Parent = gui

	local deckBadge = Instance.new("TextLabel")
	deckBadge.Size = UDim2.new(0, 210, 0, 40)
	deckBadge.Position = UDim2.new(0.95, 0, 0.9, 0)
	deckBadge.AnchorPoint = Vector2.new(1, 1)
	deckBadge.BackgroundColor3 = ThemeConfig.Colors.DarkWood
	deckBadge.Font = ThemeConfig.Fonts.Mono
	deckBadge.TextColor3 = ThemeConfig.Colors.BoneWhite
	deckBadge.TextScaled = true
	deckBadge.Text = "Baralho: 0"
	deckBadge.Parent = gui
	Instance.new("UICorner", deckBadge).CornerRadius = UDim.new(0, 4)
	_deckCounter = deckBadge

	local handRow = Instance.new("Frame")
	handRow.Name = "HandRow"
	handRow.Size = UDim2.new(0.78, 0, 0.4, 0)
	handRow.Position = UDim2.new(0.45, 0, 0.74, 0)
	handRow.AnchorPoint = Vector2.new(0.5, 0.5)
	handRow.BackgroundTransparency = 1
	handRow.Parent = gui
	_handRow = handRow

	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 14)
	list.Parent = handRow

	UIStyleUtil.CreateActionButton(
		gui,
		"MENU PRINCIPAL",
		UDim2.new(0, 190, 0, 40),
		UDim2.new(0.14, 0, 0.9, 0),
		{
			onHover = function() AudioController.PlaySFX("Hover", 1.0, 0.25) end,
			onClick = function()
				AudioController.PlaySFX("Cancel", 1.0, 0.4)
				HandDeckController.Hide()
				_onBackToMenu()
			end,
		}
	)

	_startBtn = UIStyleUtil.CreateActionButton(
		gui,
		"INICIAR COMBATE",
		UDim2.new(0, 220, 0, 44),
		UDim2.new(0.5, 0, 0.22, 0),
		{
			onHover = function() AudioController.PlaySFX("Hover", 1.05, 0.25) end,
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.0, 0.45)
				HandDeckController.Hide()
				_onStartCombat()
			end,
		}
	)

	UserInputService.InputBegan:Connect(function(input: InputObject)
		if gui.Enabled and (input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Escape) then
			AudioController.PlaySFX("Cancel", 1.0, 0.4)
			HandDeckController.Hide()
			_onBackToMenu()
		end
	end)

	gui.Parent = playerGui
	_gui = gui
end

function HandDeckController.Show(hand: { CardInstance }, drawPileCount: number)
	if not _gui or not _handRow then
		return
	end

	for _, child in _handRow:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	for _, card in hand do
		local view = CardView.Create(_handRow, UDim2.new(0, 148, 0, 210), UDim2.fromScale(0.5, 0.5))
		view.setData({
			name = card.name,
			species = card.species,
			race = card.race,
			illustrationId = card.illustrationId,
			attack = card.attack,
			health = card.currentHealth,
			cost = card.cost,
			resourceType = card.resourceType,
			sigils = card.sigils,
			isMerged = card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil,
		})
	end

	if _deckCounter then
		_deckCounter.Text = `Monte: {drawPileCount} carta(s)`
	end

	_gui.Enabled = true
	GamepadController.FocusFirst(_gui, _startBtn)
end

function HandDeckController.Hide()
	if _gui then
		_gui.Enabled = false
	end
end

return HandDeckController
