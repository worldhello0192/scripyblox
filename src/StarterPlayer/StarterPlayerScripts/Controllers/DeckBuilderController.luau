--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local IllustrationCatalog = require(ReplicatedStorage.Shared.Configs.IllustrationCatalog)
local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)

local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local CardView = require(script.Parent.CardView)
local GamepadController = require(script.Parent.GamepadController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type CardViewHandle = CardView.CardViewHandle

export type DraftCard = {
	attack: number,
	health: number,
	bloodCost: number,
	illustrationId: string?,
}

local DeckBuilderController = {}

local TOTAL_BUDGET = 10
local ATTACK_COST = 2
local HEALTH_COST = 1
local MIN_BLOOD_COST = 0
local MAX_BLOOD_COST = 4

local _gui: ScreenGui? = nil
local _root: Frame? = nil
local _drafts: { DraftCard } = {}
local _cardViews: { CardViewHandle } = {}
local _offeredPool: { string } = {}
local _budgetLabel: TextLabel? = nil
local _confirmButton: TextButton? = nil
local _pickerModal: Frame? = nil
local _pickerGrid: Frame? = nil
local _activeSlotForPicker: number? = nil
local _pendingIllSelection: string? = nil
local _onConfirm: ({ DraftCard }) -> ()
local _onBack: () -> ()

local function getBloodPointDelta(bloodCost: number): number
	if bloodCost == 0 then
		return 2 -- Free card costs 2 build points
	elseif bloodCost >= 1 then
		return -(bloodCost - 1) -- Each blood above 1 grants +1 build point
	end
	return 0
end

local function computeSpentPoints(): number
	local total = 0
	for _, d in _drafts do
		total += d.attack * ATTACK_COST + d.health * HEALTH_COST + getBloodPointDelta(d.bloodCost)
	end
	return total
end

local function allIllustrationsChosen(): boolean
	for _, d in _drafts do
		if not d.illustrationId then
			return false
		end
	end
	return true
end

local function refreshUI()
	local spent = computeSpentPoints()
	local remaining = TOTAL_BUDGET - spent

	if _budgetLabel then
		_budgetLabel.Text = `Pontos disponíveis: {remaining} / {TOTAL_BUDGET}   (Atq=2 | Vida=1 | Grátis=-2 | +🩸=+1)`
		_budgetLabel.TextColor3 = if remaining == 0
			then ThemeConfig.Colors.CandleAmber
			else ThemeConfig.Colors.BoneWhite
	end

	for i, view in _cardViews do
		local d = _drafts[i]
		view.setData({
			name = if d.illustrationId then nil else `Carta {i}`,
			illustrationId = d.illustrationId,
			attack = d.attack,
			health = d.health,
			cost = d.bloodCost,
			resourceType = if d.bloodCost == 0 then "Free" else "Blood",
			sigils = {},
		})
	end

	if _confirmButton then
		local ready = (remaining == 0) and allIllustrationsChosen()
		_confirmButton.BackgroundTransparency = if ready then 0.05 else 0.65
		_confirmButton.TextColor3 = if ready then ThemeConfig.Colors.CandleAmber else ThemeConfig.Colors.MutedAsh
	end
end

local function openIllustrationPicker(slotIndex: number)
	if not _pickerModal or not _pickerGrid then
		return
	end
	_activeSlotForPicker = slotIndex
	_pendingIllSelection = _drafts[slotIndex].illustrationId

	_pickerGrid:ClearAllChildren()
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.3, 0, 0.44, 0)
	gridLayout.CellPadding = UDim2.new(0.03, 0, 0.05, 0)
	gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	gridLayout.Parent = _pickerGrid

	local firstPickItem: TextButton? = nil
	for _, illId in _offeredPool do
		local ill = IllustrationCatalog.Get(illId)
		if ill then
			local item = Instance.new("TextButton")
			item.Name = "Pick_" .. illId
			item.BackgroundColor3 = ThemeConfig.Colors.DarkWood
			item.BorderSizePixel = 0
			item.Text = ""
			item.AutoButtonColor = false
			item.Parent = _pickerGrid
			Instance.new("UICorner", item).CornerRadius = UDim.new(0, 4)
			if not firstPickItem then
				firstPickItem = item
			end

			local stroke = Instance.new("UIStroke")
			stroke.Color = if _pendingIllSelection == illId then ThemeConfig.Colors.CandleAmber else ill.accentColor
			stroke.Thickness = if _pendingIllSelection == illId then 3 else 1.5
			stroke.Parent = item

			local label = Instance.new("TextLabel")
			label.Size = UDim2.new(1, -12, 0.55, 0)
			label.Position = UDim2.new(0.5, 0, 0.15, 0)
			label.AnchorPoint = Vector2.new(0.5, 0)
			label.BackgroundTransparency = 1
			label.Font = ThemeConfig.Fonts.Title
			label.TextWrapped = true
			label.Text = ill.name
			label.TextColor3 = ThemeConfig.Colors.BoneWhite
			label.TextScaled = true
			label.Parent = item

			local species = Instance.new("TextLabel")
			species.Size = UDim2.new(1, -12, 0.22, 0)
			species.Position = UDim2.new(0.5, 0, 0.72, 0)
			species.AnchorPoint = Vector2.new(0.5, 0)
			species.BackgroundTransparency = 1
			species.Font = ThemeConfig.Fonts.Mono
			species.Text = ill.species
			species.TextColor3 = ill.accentColor
			species.TextScaled = true
			species.Parent = item

			local defaultThick = if _pendingIllSelection == illId then 3 else 1.5
			local defaultCol = if _pendingIllSelection == illId then ThemeConfig.Colors.CandleAmber else ill.accentColor
			item.SelectionGained:Connect(function()
				stroke.Color = ThemeConfig.Colors.CandleAmber
				stroke.Thickness = 3.2
				AudioController.PlaySFX("Hover", 1.04, 0.16)
			end)
			item.SelectionLost:Connect(function()
				stroke.Color = defaultCol
				stroke.Thickness = defaultThick
			end)
			item.Activated:Connect(function()
				if _activeSlotForPicker then
					local slotIdx = _activeSlotForPicker
					_drafts[slotIdx].illustrationId = illId
					AudioController.PlaySFX("Confirm", 1.05, 0.4)
					if _pickerModal then
						_pickerModal.Visible = false
					end
					refreshUI()
					if _root and _cardViews[slotIdx] then
						GamepadController.FocusFirst(_root, _cardViews[slotIdx].artButton)
					end
				end
			end)
		end
	end

	_pickerModal.Visible = true
	GamepadController.FocusFirst(_pickerModal, firstPickItem)
end

local function createStatControlRow(
	parent: Frame,
	labelText: string,
	yPos: number,
	onDelta: (delta: number) -> ()
)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 32)
	row.Position = UDim2.new(0.5, 0, yPos, 0)
	row.AnchorPoint = Vector2.new(0.5, 0.5)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.46, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = ThemeConfig.Fonts.Body
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = labelText
	lbl.TextColor3 = ThemeConfig.Colors.BoneWhite
	lbl.TextScaled = true
	lbl.Parent = row

	UIStyleUtil.CreateActionButton(row, "-", UDim2.new(0, 36, 0, 28), UDim2.new(0.64, 0, 0.5, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 0.95, 0.2) end,
		onClick = function() onDelta(-1) end,
	})

	UIStyleUtil.CreateActionButton(row, "+", UDim2.new(0, 36, 0, 28), UDim2.new(0.86, 0, 0.5, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 1.05, 0.2) end,
		onClick = function() onDelta(1) end,
	})
end

function DeckBuilderController.Init(callbacks: { onConfirm: ({ DraftCard }) -> (), onBack: () -> () })
	_onConfirm = callbacks.onConfirm
	_onBack = callbacks.onBack

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensDeckBuilderGui", 13, false)
	gui.Enabled = false

	local root = Instance.new("Frame")
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = ThemeConfig.Colors.AbyssBlack
	root.BackgroundTransparency = 0.85
	root.BorderSizePixel = 0
	root.Parent = gui
	GamepadController.EnsureGroup(root)
	_root = root

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.8, 0, 0, 36)
	title.Position = UDim2.new(0.5, 0, 0.04, 0)
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.BackgroundTransparency = 1
	title.Font = ThemeConfig.Fonts.Title
	title.Text = "FORJE SEU BARALHO INICIAL"
	title.TextColor3 = ThemeConfig.Colors.BoneWhite
	title.TextScaled = true
	title.Parent = root

	local budget = Instance.new("TextLabel")
	budget.Size = UDim2.new(0.92, 0, 0, 30)
	budget.Position = UDim2.new(0.5, 0, 0.105, 0)
	budget.AnchorPoint = Vector2.new(0.5, 0)
	budget.BackgroundTransparency = 1
	budget.Font = ThemeConfig.Fonts.Numbers
	budget.TextColor3 = ThemeConfig.Colors.BoneWhite
	budget.TextScaled = true
	budget.Parent = root
	_budgetLabel = budget

	table.clear(_cardViews)
	for i = 1, 3 do
		local col = Instance.new("Frame")
		col.Name = "CardSlot_" .. tostring(i)
		col.Size = UDim2.new(0.26, 0, 0.66, 0)
		col.Position = UDim2.new(0.19 + (i - 1) * 0.31, 0, 0.51, 0)
		col.AnchorPoint = Vector2.new(0.5, 0.5)
		col.BackgroundTransparency = 1
		col.Parent = root

		local view = CardView.Create(col, UDim2.new(0.9, 0, 0.72, 0), UDim2.new(0.5, 0, 0.38, 0), true)
		view.artButton.Activated:Connect(function()
			AudioController.PlaySFX("Confirm", 1.0, 0.35)
			openIllustrationPicker(i)
		end)
		table.insert(_cardViews, view)

		local controls = Instance.new("Frame")
		controls.Size = UDim2.new(0.9, 0, 0.24, 0)
		controls.Position = UDim2.new(0.5, 0, 0.88, 0)
		controls.AnchorPoint = Vector2.new(0.5, 0.5)
		controls.BackgroundTransparency = 1
		controls.Parent = col

		createStatControlRow(controls, "Ataque (2pt)", 0.16, function(delta: number)
			local d = _drafts[i]
			local nextAtk = d.attack + delta
			local nextSpent = computeSpentPoints() + delta * ATTACK_COST
			if nextAtk < 0 or nextSpent > TOTAL_BUDGET then
				AudioController.PlaySFX("Cancel", 0.85, 0.3)
				return
			end
			d.attack = nextAtk
			AudioController.PlaySFX("Confirm", 1.0, 0.3)
			refreshUI()
		end)

		createStatControlRow(controls, "Vida (1pt)", 0.50, function(delta: number)
			local d = _drafts[i]
			local nextHp = d.health + delta
			local nextSpent = computeSpentPoints() + delta * HEALTH_COST
			if nextHp < 1 or nextSpent > TOTAL_BUDGET then
				AudioController.PlaySFX("Cancel", 0.85, 0.3)
				return
			end
			d.health = nextHp
			AudioController.PlaySFX("Confirm", 1.0, 0.3)
			refreshUI()
		end)

		createStatControlRow(controls, "Sangue (0=-2/+1)", 0.84, function(delta: number)
			local d = _drafts[i]
			local nextBlood = d.bloodCost + delta
			if nextBlood < MIN_BLOOD_COST or nextBlood > MAX_BLOOD_COST then
				AudioController.PlaySFX("Cancel", 0.85, 0.3)
				return
			end
			local pointsDiff = getBloodPointDelta(nextBlood) - getBloodPointDelta(d.bloodCost)
			if computeSpentPoints() + pointsDiff > TOTAL_BUDGET then
				AudioController.PlaySFX("Cancel", 0.85, 0.3)
				return
			end
			d.bloodCost = nextBlood
			AudioController.PlaySFX("Confirm", 1.0, 0.3)
			refreshUI()
		end)
	end

	_confirmButton = UIStyleUtil.CreateActionButton(
		root,
		"CONFIRMAR BARALHO",
		UDim2.new(0, 232, 0, 44),
		UDim2.new(0.64, 0, 0.92, 0),
		{
			onHover = function() AudioController.PlaySFX("Hover", 1.05, 0.25) end,
			onClick = function()
				if computeSpentPoints() ~= TOTAL_BUDGET or not allIllustrationsChosen() then
					AudioController.PlaySFX("Cancel", 0.85, 0.4)
					return
				end
				AudioController.PlaySFX("CardSelect", 1.0, 0.55)
				CameraController.Shake(0.08, 0.2)
				for _, view in _cardViews do
					TweenService:Create(view.root, TweenInfo.new(0.28, Enum.EasingStyle.Back), {
						Position = UDim2.new(0.5, 0, 0.32, 0),
					}):Play()
				end
				task.delay(0.32, function()
					_onConfirm(_drafts)
				end)
			end,
		}
	)

	UIStyleUtil.CreateActionButton(
		root,
		"VOLTAR",
		UDim2.new(0, 160, 0, 44),
		UDim2.new(0.36, 0, 0.92, 0),
		{
			onHover = function() AudioController.PlaySFX("Hover", 0.95, 0.25) end,
			onClick = function()
				AudioController.PlaySFX("Cancel", 1.0, 0.4)
				_onBack()
			end,
		}
	)

	-- Illustration Picker Modal
	local modal = Instance.new("Frame")
	modal.Name = "IllustrationPickerModal"
	modal.Size = UDim2.new(0.68, 0, 0.72, 0)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Visible = false
	modal.Active = true
	modal.ZIndex = 30
	UIStyleUtil.StyleParchmentPanel(modal, ThemeConfig.Colors.CandleAmber)
	GamepadController.EnsureGroup(modal)
	modal.Parent = root
	_pickerModal = modal

	local mTitle = Instance.new("TextLabel")
	mTitle.Size = UDim2.new(1, -40, 0, 38)
	mTitle.Position = UDim2.new(0.5, 0, 0, 16)
	mTitle.AnchorPoint = Vector2.new(0.5, 0)
	mTitle.BackgroundTransparency = 1
	mTitle.Font = ThemeConfig.Fonts.Title
	mTitle.Text = "ESCOLHA A GRAVURA DA CRIATURA"
	mTitle.TextColor3 = ThemeConfig.Colors.CandleAmber
	mTitle.TextScaled = true
	mTitle.ZIndex = 31
	mTitle.Parent = modal

	local grid = Instance.new("Frame")
	grid.Size = UDim2.new(1, -44, 1, -126)
	grid.Position = UDim2.new(0.5, 0, 0, 64)
	grid.AnchorPoint = Vector2.new(0.5, 0)
	grid.BackgroundTransparency = 1
	grid.ZIndex = 31
	grid.Parent = modal
	_pickerGrid = grid

	local cancelPick = UIStyleUtil.CreateActionButton(
		modal,
		"RETORNAR",
		UDim2.new(0, 180, 0, 40),
		UDim2.new(0.5, 0, 1, -34),
		{
			onHover = function() AudioController.PlaySFX("Hover", 0.95, 0.25) end,
			onClick = function()
				AudioController.PlaySFX("Cancel", 1.0, 0.35)
				modal.Visible = false
				if _root and _activeSlotForPicker and _cardViews[_activeSlotForPicker] then
					GamepadController.FocusFirst(_root, _cardViews[_activeSlotForPicker].artButton)
				end
			end,
		}
	)
	cancelPick.ZIndex = 32

	UserInputService.InputBegan:Connect(function(input: InputObject)
		if not gui.Enabled then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Escape then
			AudioController.PlaySFX("Cancel", 1.0, 0.38)
			if modal.Visible then
				modal.Visible = false
				if _root and _activeSlotForPicker and _cardViews[_activeSlotForPicker] then
					GamepadController.FocusFirst(_root, _cardViews[_activeSlotForPicker].artButton)
				end
			else
				_onBack()
			end
		end
	end)

	gui.Parent = playerGui
	_gui = gui
end

function DeckBuilderController.Show(offeredPool: { string })
	if not _gui then
		return
	end
	_offeredPool = table.clone(offeredPool)
	_drafts = {
		{ attack = 0, health = 1, bloodCost = 1, illustrationId = nil },
		{ attack = 0, health = 1, bloodCost = 1, illustrationId = nil },
		{ attack = 0, health = 1, bloodCost = 1, illustrationId = nil },
	}
	for _, view in _cardViews do
		view.root.Position = UDim2.new(0.5, 0, 0.38, 0)
	end
	if _pickerModal then
		_pickerModal.Visible = false
	end
	refreshUI()
	_gui.Enabled = true
	if _root then
		GamepadController.FocusFirst(_root, _cardViews[1] and _cardViews[1].artButton or nil)
	end
end

function DeckBuilderController.Hide()
	if _gui then
		_gui.Enabled = false
	end
end

return DeckBuilderController
