--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)

local AudioController = require(script.Parent.AudioController)
local CombatController = require(script.Parent.CombatController)
local DeckBuilderController = require(script.Parent.DeckBuilderController)
local DifficultyController = require(script.Parent.DifficultyController)
local EventController = require(script.Parent.EventController)
local HandDeckController = require(script.Parent.HandDeckController)
local MapController = require(script.Parent.MapController)
local MenuController = require(script.Parent.MenuController)
local SettingsController = require(script.Parent.SettingsController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

local AdminController = {}

local _gui: ScreenGui? = nil
local _panel: Frame? = nil
local _statusLabel: TextLabel? = nil

local SINS = {
	{ id = "Sloth", label = "1. Preguiça" },
	{ id = "Gluttony", label = "2. Gula" },
	{ id = "Envy", label = "3. Inveja" },
	{ id = "Greed", label = "4. Avareza" },
	{ id = "Lust", label = "5. Luxúria" },
	{ id = "Pride", label = "6. Orgulho" },
	{ id = "Wrath", label = "7. Ira" },
}

local EVENTS = {
	{ id = "Campfire", label = "Fogueira" },
	{ id = "Shop", label = "Vendedora" },
	{ id = "SacrificeSigil", label = "Altar Sacrifício" },
	{ id = "Merge", label = "Fusão" },
	{ id = "RomeoJuliet", label = "Romeu e Julieta" },
	{ id = "Jealousy", label = "Ciúme" },
	{ id = "Shred", label = "Trituradora" },
	{ id = "StatLoss", label = "Perda Atributo" },
	{ id = "NegativeSigil", label = "Marca Sombria" },
	{ id = "MossBank", label = "Musgo (Preguiça)" },
	{ id = "BanquetTable", label = "Banquete (Gula)" },
	{ id = "WaterMirror", label = "Espelho (Inveja)" },
	{ id = "GreedChest", label = "Baú (Avareza)" },
	{ id = "MinerToll", label = "Pedágio (Avareza)" },
	{ id = "PickThreeCards", label = "3 Cartas" },
	{ id = "CostCardChoice", label = "Sangue (Custo)" },
	{ id = "MagicCave", label = "Caverna Mágica" },
	{ id = "VineGreenhouse", label = "Vinhas (Luxúria)" },
	{ id = "JudgmentAltar", label = "Altar (Orgulho)" },
	{ id = "EmberForge", label = "Forja (Ira)" },
}

local function hideAllGameScreens()
	MenuController.Hide()
	SettingsController.Hide()
	DifficultyController.Hide()
	DeckBuilderController.Hide()
	HandDeckController.Hide()
	MapController.Hide()
	CombatController.Hide()
	EventController.Hide()
end

local function invokeAdmin(payload: { [string]: any })
	local fn = RemoteRegistry.GetFunction("AdminAction")
	local res = fn:InvokeServer(payload)
	if not res or not res.ok then
		if _statusLabel then
			_statusLabel.Text = tostring(res and res.reason or "Erro ao executar ação.")
		end
		AudioController.PlaySFX("Cancel", 0.9, 0.3)
		return
	end

	AudioController.PlaySFX("Confirm", 1.05, 0.35)
	if res.kind == "Map" and res.state then
		hideAllGameScreens()
		if _panel then _panel.Visible = false end
		MapController.Show(res.state)
	elseif res.kind == "Combat" and res.snapshot then
		hideAllGameScreens()
		if _panel then _panel.Visible = false end
		CombatController.Show(res.snapshot)
	elseif res.kind == "CombatTransition" and res.snapshot then
		if _panel then _panel.Visible = false end
		CombatController.PlayAdminSnapshot(res.snapshot)
	elseif res.kind == "Event" and res.event then
		hideAllGameScreens()
		if _panel then _panel.Visible = false end
		EventController.Show(res.event)
	elseif res.kind == "Info" and _statusLabel then
		_statusLabel.Text = tostring(res.message or "OK")
	end
end

local function addSectionHeader(parent: Instance, text: string, order: number)
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 0, 22)
	lbl.BackgroundTransparency = 1
	lbl.Font = ThemeConfig.Fonts.Title
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = text
	lbl.TextColor3 = ThemeConfig.Colors.CandleAmber
	lbl.TextScaled = true
	lbl.LayoutOrder = order
	lbl.Parent = parent
end

local function addButtonGrid(parent: Instance, items: { { label: string, onClick: () -> () } }, order: number)
	local wrap = Instance.new("Frame")
	wrap.Size = UDim2.new(1, 0, 0, 0)
	wrap.AutomaticSize = Enum.AutomaticSize.Y
	wrap.BackgroundTransparency = 1
	wrap.LayoutOrder = order
	wrap.Parent = parent

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0, 146, 0, 32)
	grid.CellPadding = UDim2.new(0, 6, 0, 6)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = wrap

	for idx, item in items do
		local btn = UIStyleUtil.CreateActionButton(wrap, item.label, UDim2.new(0, 146, 0, 32), UDim2.new(), {
			onClick = item.onClick,
		})
		btn.Selectable = false
		btn.LayoutOrder = idx
	end
end

function AdminController.Init()
	local fn = RemoteRegistry.GetFunction("AdminAction")
	local authRes = fn:InvokeServer({ action = "CheckAuth" })
	if not (authRes and authRes.ok and authRes.authorized) then
		return
	end

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensAdminGui", 90, false)
	gui.Enabled = true

	local toggleBtn = UIStyleUtil.CreateActionButton(
		gui,
		"⚙ ADMIN [F8]",
		UDim2.new(0, 136, 0, 30),
		-- Bottom-right corner: keeps the top-left HUD (blood/resources) fully visible
		UDim2.new(1, -76, 1, -22),
		{
			onClick = function()
				if _panel then
					_panel.Visible = not _panel.Visible
				end
			end,
		}
	)
	toggleBtn.Selectable = false
	toggleBtn.ZIndex = 95

	local panel = Instance.new("Frame")
	panel.Name = "AdminPanel"
	panel.Size = UDim2.new(0.74, 0, 0.80, 0)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Visible = false
	panel.Active = true
	panel.Selectable = false
	panel.SelectionGroup = false
	panel.ZIndex = 91
	UIStyleUtil.StyleParchmentPanel(panel, ThemeConfig.Colors.CandleAmber)
	panel.Parent = gui
	_panel = panel

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.7, 0, 0, 32)
	title.Position = UDim2.new(0.03, 0, 0.025, 0)
	title.BackgroundTransparency = 1
	title.Font = ThemeConfig.Fonts.Title
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "PAINEL DE ADMIN / QA — DARK OMENS"
	title.TextColor3 = ThemeConfig.Colors.CandleAmber
	title.TextScaled = true
	title.ZIndex = 92
	title.Parent = panel

	local closeBtn = UIStyleUtil.CreateActionButton(panel, "FECHAR", UDim2.new(0, 96, 0, 30), UDim2.new(0.97, -48, 0.045, 0), {
		onClick = function()
			panel.Visible = false
		end,
	})
	closeBtn.Selectable = false
	closeBtn.ZIndex = 92

	local status = Instance.new("TextLabel")
	status.Size = UDim2.new(0.94, 0, 0, 22)
	status.Position = UDim2.new(0.5, 0, 0.96, 0)
	status.AnchorPoint = Vector2.new(0.5, 1)
	status.BackgroundTransparency = 1
	status.Font = ThemeConfig.Fonts.Mono
	status.Text = "Pronto para testar qualquer fase, chefe ou evento."
	status.TextColor3 = ThemeConfig.Colors.AgedPaper
	status.TextScaled = true
	status.ZIndex = 92
	status.Parent = panel
	_statusLabel = status

	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(0.94, 0, 0.82, 0)
	scroll.Position = UDim2.new(0.5, 0, 0.51, 0)
	scroll.AnchorPoint = Vector2.new(0.5, 0.5)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.Selectable = false
	scroll.ZIndex = 92
	scroll.Parent = panel

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 10)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = scroll

	addSectionHeader(scroll, "PULAR PARA MAPA (1–7)", 1)
	local mapItems = {}
	for _, s in SINS do
		table.insert(mapItems, {
			label = s.label,
			onClick = function()
				invokeAdmin({ action = "JumpMap", sinId = s.id })
			end,
		})
	end
	addButtonGrid(scroll, mapItems, 2)

	addSectionHeader(scroll, "ENFRENTAR CHEFE DIRETO (BOSS)", 3)
	local bossItems = {}
	for _, s in SINS do
		table.insert(bossItems, {
			label = "Chefe: " .. s.label,
			onClick = function()
				invokeAdmin({ action = "StartBoss", sinId = s.id })
			end,
		})
	end
	addButtonGrid(scroll, bossItems, 4)

	addSectionHeader(scroll, "COMBATES & RECURSOS QA", 5)
	addButtonGrid(scroll, {
		{ label = "Combate Normal", onClick = function() invokeAdmin({ action = "StartCombat", isModified = false }) end },
		{ label = "Emboscada", onClick = function() invokeAdmin({ action = "StartCombat", isModified = true }) end },
		{ label = "Vencer Luta Atual", onClick = function() invokeAdmin({ action = "WinCombat" }) end },
		{ label = "Fase 2 do Chefe", onClick = function() invokeAdmin({ action = "BossPhase2" }) end },
		{ label = "+50 Ouro", onClick = function() invokeAdmin({ action = "AddGold", amount = 50 }) end },
		{ label = "+1 Vela", onClick = function() invokeAdmin({ action = "AddCandle" }) end },
		{ label = "+Carta Aleatória", onClick = function() invokeAdmin({ action = "AddRandomCard" }) end },
	}, 6)

	addSectionHeader(scroll, "TESTAR QUALQUER EVENTO", 7)
	local evItems = {}
	for _, ev in EVENTS do
		table.insert(evItems, {
			label = ev.label,
			onClick = function()
				invokeAdmin({ action = "StartEvent", eventKind = ev.id })
			end,
		})
	end
	addButtonGrid(scroll, evItems, 8)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.F8 then
			panel.Visible = not panel.Visible
		end
	end)

	gui.Parent = playerGui
	_gui = gui
end

return AdminController
