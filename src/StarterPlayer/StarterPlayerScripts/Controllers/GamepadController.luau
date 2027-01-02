--!strict

-- Controller (Xbox / PlayStation / generic gamepad) support:
-- 1) Displays a contextual help panel on the right edge whenever a gamepad is connected.
-- 2) Engine-driven button glyphs adapt automatically to Xbox (A/B/X/Y, LB/RB) or PlayStation (✕/○/□/△, L1/R1).
-- 3) Provides centralized SelectionGroup containment & GuiService.SelectedObject focus helpers for all UI screens.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)

local CardView = require(script.Parent.CardView)
local DialogueController = require(script.Parent.DialogueController)
local SeloJournalController = require(script.Parent.SeloJournalController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

local GamepadController = {}

type HelpRow = { keys: { Enum.KeyCode }, text: string, highlight: boolean? }
type HelpContext = { title: string, rows: { HelpRow } }

local CONTEXTS: { [string]: HelpContext } = {
	Menu = {
		title = "MENU PRINCIPAL",
		rows = {
			{ keys = { Enum.KeyCode.Thumbstick1 }, text = "Navegar pelos botões" },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Confirmar" },
			{ keys = { Enum.KeyCode.ButtonB }, text = "Fechar créditos" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	Settings = {
		title = "CONFIGURAÇÕES",
		rows = {
			{ keys = { Enum.KeyCode.Thumbstick1 }, text = "Ajustar opções" },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Alterar / confirmar" },
			{ keys = { Enum.KeyCode.ButtonB }, text = "Voltar ao menu" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	Difficulty = {
		title = "DIFICULDADE",
		rows = {
			{ keys = { Enum.KeyCode.Thumbstick1 }, text = "Escolher presságio" },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Selecionar dificuldade" },
			{ keys = { Enum.KeyCode.ButtonB }, text = "Voltar ao menu" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	DeckBuilder = {
		title = "FORJAR BARALHO",
		rows = {
			{ keys = { Enum.KeyCode.Thumbstick1 }, text = "Navegar cartas e pontos" },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Ajustar / gravura / confirmar" },
			{ keys = { Enum.KeyCode.ButtonB }, text = "Fechar / voltar" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	HandDeck = {
		title = "BARALHO PRONTO",
		rows = {
			{ keys = { Enum.KeyCode.Thumbstick1 }, text = "Selecionar botão" },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Iniciar jornada" },
			{ keys = { Enum.KeyCode.ButtonB }, text = "Voltar ao menu" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	Boon = {
		title = "VANTAGEM INICIAL",
		rows = {
			{ keys = { Enum.KeyCode.Thumbstick1 }, text = "Selecionar carta" },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Revelar carta / confirmar" },
			{ keys = { Enum.KeyCode.ButtonR2 }, text = "Ler selo(s) da carta" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	Map = {
		title = "MAPA",
		rows = {
			{ keys = { Enum.KeyCode.Thumbstick1 }, text = "Escolher próximo caminho" },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Avançar no mapa" },
			{ keys = { Enum.KeyCode.ButtonY }, text = "Ver baralho completo" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	MapDeck = {
		title = "SEU BARALHO",
		rows = {
			{ keys = { Enum.KeyCode.Thumbstick1 }, text = "Inspecionar cartas" },
			{ keys = { Enum.KeyCode.ButtonR2 }, text = "Ler selo(s) da carta", highlight = true },
			{ keys = { Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonB }, text = "Voltar ao mapa" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	Shop = {
		title = "VENDEDORA",
		rows = {
			{ keys = { Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight }, text = "Escolher carta à venda" },
			{ keys = { Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown }, text = "Trocar fileira da mesa" },
			{ keys = { Enum.KeyCode.ButtonR2 }, text = "Ler selo(s) da carta", highlight = true },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Comprar carta" },
			{ keys = { Enum.KeyCode.ButtonB }, text = "Sair da loja" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	Campfire = {
		title = "FOGUEIRA",
		rows = {
			{ keys = { Enum.KeyCode.DPadDown, Enum.KeyCode.DPadUp }, text = "Alternar baralho / fogueira" },
			{ keys = { Enum.KeyCode.Thumbstick1 }, text = "Escolher carta / atributo" },
			{ keys = { Enum.KeyCode.ButtonR2 }, text = "Ler selo(s) da carta" },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Aquecer / confirmar" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	Event = {
		title = "EVENTO",
		rows = {
			{ keys = { Enum.KeyCode.Thumbstick1 }, text = "Navegar opções / cartas" },
			{ keys = { Enum.KeyCode.DPadDown, Enum.KeyCode.DPadUp }, text = "Alternar baralho / altar" },
			{ keys = { Enum.KeyCode.ButtonR2 }, text = "Ler selo(s) da carta" },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Interagir / confirmar" },
			{ keys = { Enum.KeyCode.ButtonB }, text = "Recusar / voltar" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	Journal = {
		title = "DIÁRIO DE SELOS",
		rows = {
			{ keys = { Enum.KeyCode.ButtonR2 }, text = "Próximo selo (se houver +1)" },
			{ keys = { Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonB }, text = "Fechar página do diário" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	Dialogue = {
		title = "DIÁLOGO",
		rows = {
			{ keys = { Enum.KeyCode.ButtonA }, text = "Avançar texto" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	Tutorial = {
		title = "TUTORIAL",
		rows = {
			{ keys = { Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1 }, text = "Trocar carta da mão" },
			{ keys = { Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight }, text = "Escolher espaço" },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Selecionar / jogar / avançar" },
			{ keys = { Enum.KeyCode.ButtonX }, text = "Sacrificar / Esquilo" },
			{ keys = { Enum.KeyCode.ButtonY }, text = "Tocar Sino" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
	CombatDraw = {
		title = "COMBATE • COMPRAR",
		rows = {
			{ keys = { Enum.KeyCode.ButtonA }, text = "Comprar do MONTE", highlight = true },
			{ keys = { Enum.KeyCode.ButtonX }, text = "Pegar ESQUILO", highlight = true },
			{ keys = { Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown }, text = "Câmera: tabuleiro / mão" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Ocultar / mostrar ajuda" },
		},
	},
	CombatSacrifice = {
		title = "COMBATE • SACRIFÍCIO",
		rows = {
			{ keys = { Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight }, text = "Escolher criatura sua", highlight = true },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Sacrificar criatura", highlight = true },
			{ keys = { Enum.KeyCode.ButtonR2 }, text = "Ler selo(s) da carta" },
			{ keys = { Enum.KeyCode.ButtonB }, text = "Cancelar sacrifício" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Ocultar / mostrar ajuda" },
		},
	},
	CombatAction = {
		title = "COMBATE • AÇÃO",
		rows = {
			{ keys = { Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1 }, text = "Trocar carta da mão" },
			{ keys = { Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight }, text = "Escolher espaço vazio" },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Selecionar / Invocar", highlight = true },
			{ keys = { Enum.KeyCode.ButtonR2 }, text = "Ler selo(s) da carta", highlight = true },
			{ keys = { Enum.KeyCode.ButtonX }, text = "Modo Sacrifício" },
			{ keys = { Enum.KeyCode.ButtonY }, text = "Tocar o Sino (fim turno)", highlight = true },
			{ keys = { Enum.KeyCode.ButtonB }, text = "Cancelar" },
			{ keys = { Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown }, text = "Câmera: tabuleiro / mão" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Ocultar / mostrar ajuda" },
		},
	},
	Combat = {
		title = "COMBATE",
		rows = {
			{ keys = { Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1 }, text = "Trocar carta da mão" },
			{ keys = { Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight }, text = "Escolher espaço vazio" },
			{ keys = { Enum.KeyCode.ButtonA }, text = "Selecionar / jogar / comprar" },
			{ keys = { Enum.KeyCode.ButtonR2 }, text = "Ler selo(s) da carta" },
			{ keys = { Enum.KeyCode.ButtonX }, text = "Sacrificar / pegar Esquilo" },
			{ keys = { Enum.KeyCode.ButtonY }, text = "Tocar o Sino (fim do turno)" },
			{ keys = { Enum.KeyCode.ButtonB }, text = "Cancelar seleção" },
			{ keys = { Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown }, text = "Câmera: tabuleiro / mão" },
			{ keys = { Enum.KeyCode.ButtonSelect }, text = "Mostrar / ocultar ajuda" },
		},
	},
}

local _gui: ScreenGui? = nil
local _panel: Frame? = nil
local _rowsHolder: Frame? = nil
local _titleLabel: TextLabel? = nil
local _pill: TextButton? = nil
local _context = "Menu"
local _manualContext: string? = nil
local _collapsed = false
local _connected = false
local _gamepadMode = false
local _externalSigilsProvider: (() -> { string })? = nil

function GamepadController.SetExternalSigilsProvider(provider: (() -> { string })?)
	_externalSigilsProvider = provider
end

function GamepadController.ClearExternalSigilsProvider(provider: (() -> { string })?)
	if not provider or _externalSigilsProvider == provider then
		_externalSigilsProvider = nil
	end
end

local function tryOpenFocusedCardSigils(): boolean
	if SeloJournalController.IsOpen() then
		return false
	end
	local selected = GuiService.SelectedObject
	if selected then
		local selSigils = CardView.GetSigilsFromInstance(selected)
		if #selSigils > 0 then
			SeloJournalController.OpenForList(selSigils)
			return true
		end
	end
	if _externalSigilsProvider then
		local extSigils = _externalSigilsProvider()
		if extSigils and #extSigils > 0 then
			SeloJournalController.OpenForList(extSigils)
			return true
		end
	end
	return false
end

local function isGamepadInputType(ut: Enum.UserInputType): boolean
	return string.sub(ut.Name, 1, 7) == "Gamepad"
end

local function isGamepadLast(): boolean
	return _gamepadMode or isGamepadInputType(UserInputService:GetLastInputType())
end

function GamepadController.IsConnected(): boolean
	return _connected or (#UserInputService:GetConnectedGamepads() > 0)
end

function GamepadController.IsGamepadActive(): boolean
	return GamepadController.IsConnected() and (_gamepadMode or isGamepadInputType(UserInputService:GetLastInputType()) or GuiService.SelectedObject ~= nil or not UserInputService.MouseEnabled)
end

function GamepadController.EnsureGroup(container: GuiObject?)
	if not container then
		return
	end
	pcall(function()
		container.SelectionGroup = true
		container.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
		container.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
		container.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
		container.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
	end)
end

local function isButtonVisibleInTree(btn: GuiObject, root: Instance?): boolean
	local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not pg or not btn:IsDescendantOf(pg) then
		return false
	end
	if not btn.Visible or not btn.Selectable or not btn.Active then
		return false
	end
	local cur: Instance? = btn.Parent
	while cur and cur ~= root do
		if cur:IsA("GuiObject") and not cur.Visible then
			return false
		elseif cur:IsA("ScreenGui") then
			if not cur.Enabled or cur.Name == "DarkOmensAdminGui" then
				return false
			end
			break
		end
		cur = cur.Parent
	end
	return true
end

function GamepadController.FocusFirst(root: Instance?, preferred: GuiObject?)
	if not GamepadController.IsConnected() then
		return
	end
	if not (_gamepadMode or isGamepadInputType(UserInputService:GetLastInputType()) or GuiService.SelectedObject ~= nil or not UserInputService.MouseEnabled) then
		return
	end
	task.defer(function()
		if not GamepadController.IsConnected() then
			return
		end
		if preferred and preferred.Parent and isButtonVisibleInTree(preferred, root) then
			GuiService.SelectedObject = preferred
			return
		end
		if not root then
			return
		end
		for _, desc in root:GetDescendants() do
			if desc:IsA("GuiButton") and isButtonVisibleInTree(desc, root) then
				GuiService.SelectedObject = desc
				return
			end
		end
	end)
end

function GamepadController.ClearFocus()
	GuiService.SelectedObject = nil
end

function GamepadController.SetManualContext(ctx: string?)
	_manualContext = ctx
end

local function buildGlyph(parent: Instance, key: Enum.KeyCode, order: number)
	local image = ""
	local okImg, result = pcall(function()
		return UserInputService:GetImageForKeyCode(key)
	end)
	if okImg and type(result) == "string" then
		image = result
	end

	if image ~= "" then
		local icon = Instance.new("ImageLabel")
		icon.Size = UDim2.fromOffset(25, 25)
		icon.BackgroundTransparency = 1
		icon.Image = image
		icon.LayoutOrder = order
		icon.Parent = parent
		return
	end

	local okStr, label = pcall(function()
		return UserInputService:GetStringForKeyCode(key)
	end)
	local pill = Instance.new("TextLabel")
	pill.Size = UDim2.fromOffset(36, 22)
	pill.BackgroundColor3 = ThemeConfig.Colors.DarkWood
	pill.BorderSizePixel = 0
	pill.Font = ThemeConfig.Fonts.Mono
	pill.Text = if okStr and type(label) == "string" and label ~= "" then label else key.Name
	pill.TextColor3 = ThemeConfig.Colors.CandleAmber
	pill.TextSize = 12
	pill.TextScaled = false
	pill.LayoutOrder = order
	pill.Parent = parent
	Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 4)
end

local _highlightRows: { { frame: Frame, stroke: UIStroke } } = {}

local function rebuildRows()
	if not _rowsHolder or not _titleLabel then
		return
	end
	table.clear(_highlightRows)
	local ctx = CONTEXTS[_context] or CONTEXTS.Menu
	_titleLabel.Text = `🎮 {ctx.title}`
	for _, child in _rowsHolder:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	for idx, row in ctx.rows do
		local rowFrame = Instance.new("Frame")
		rowFrame.Name = "Row"
		rowFrame.Size = UDim2.new(1, 0, 0, 24)
		rowFrame.BackgroundColor3 = if row.highlight then Color3.fromRGB(48, 32, 18) else Color3.fromRGB(20, 17, 24)
		rowFrame.BackgroundTransparency = if row.highlight then 0.25 else 0.72
		rowFrame.BorderSizePixel = 0
		rowFrame.LayoutOrder = idx
		rowFrame.Parent = _rowsHolder
		Instance.new("UICorner", rowFrame).CornerRadius = UDim.new(0, 5)

		if row.highlight then
			local hs = Instance.new("UIStroke")
			hs.Color = ThemeConfig.Colors.CandleAmber
			hs.Thickness = 1.2
			hs.Transparency = 0.25
			hs.Parent = rowFrame
			table.insert(_highlightRows, { frame = rowFrame, stroke = hs })
		end

		local glyphs = Instance.new("Frame")
		glyphs.Size = UDim2.new(0, 72, 1, 0)
		glyphs.Position = UDim2.fromOffset(4, 0)
		glyphs.BackgroundTransparency = 1
		glyphs.Parent = rowFrame
		local gl = Instance.new("UIListLayout")
		gl.FillDirection = Enum.FillDirection.Horizontal
		gl.VerticalAlignment = Enum.VerticalAlignment.Center
		gl.Padding = UDim.new(0, 3)
		gl.SortOrder = Enum.SortOrder.LayoutOrder
		gl.Parent = glyphs
		for kIdx, key in row.keys do
			buildGlyph(glyphs, key, kIdx)
		end

		local txt = Instance.new("TextLabel")
		txt.Size = UDim2.new(1, -82, 1, 0)
		txt.Position = UDim2.fromOffset(78, 0)
		txt.BackgroundTransparency = 1
		txt.Font = ThemeConfig.Fonts.Mono
		txt.Text = row.text
		txt.TextColor3 = if row.highlight then ThemeConfig.Colors.CandleAmber else ThemeConfig.Colors.BoneWhite
		txt.TextSize = 13
		txt.TextWrapped = true
		txt.TextXAlignment = Enum.TextXAlignment.Left
		txt.Parent = rowFrame
	end
end

local function applyVisibility()
	if not _panel or not _pill then
		return
	end
	local show = _connected
	_panel.Visible = show and not _collapsed
	_pill.Visible = show and _collapsed
end

local function detectContext(): string
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return "Menu"
	end
	local function isOn(name: string): boolean
		local g = playerGui:FindFirstChild(name)
		return g ~= nil and g:IsA("ScreenGui") and g.Enabled
	end
	if isOn("DarkOmensSeloJournalGui") then
		return "Journal"
	end
	if isOn("DarkOmensDialogueGui") and not DialogueController.IsBannerOnly() then
		return "Dialogue"
	end
	if playerGui:FindFirstChild("SinSelectionGui") then
		return "Boon"
	end
	if playerGui:FindFirstChild("DarkOmensStartingBoonGui") then
		return "Boon"
	end
	if isOn("DarkOmensTutorialGui") then
		return "Tutorial"
	end
	if isOn("DarkOmensCombatGui") then
		if _manualContext == "CombatDraw" or _manualContext == "CombatSacrifice" or _manualContext == "CombatAction" then
			return _manualContext
		end
		return "Combat"
	end
	if isOn("DarkOmensEventGui") then
		if _manualContext == "Shop" or _manualContext == "Campfire" or _manualContext == "Event" then
			return _manualContext
		end
		local evGui = playerGui:FindFirstChild("DarkOmensEventGui")
		local campStage = if evGui then evGui:FindFirstChild("CampfireStage") else nil
		if campStage and campStage:IsA("GuiObject") and campStage.Visible then
			return "Campfire"
		end
		return "Event"
	end
	if isOn("DarkOmensMapGui") then
		local mapGui = playerGui:FindFirstChild("DarkOmensMapGui")
		local deckOv = if mapGui then mapGui:FindFirstChild("MapDeckViewOverlay") else nil
		if deckOv and deckOv:IsA("GuiObject") and deckOv.Visible then
			return "MapDeck"
		end
		return "Map"
	end
	if isOn("DarkOmensHandGui") then
		return "HandDeck"
	end
	if isOn("DarkOmensDeckBuilderGui") then
		return "DeckBuilder"
	end
	if isOn("DarkOmensDifficultyGui") then
		return "Difficulty"
	end
	if isOn("DarkOmensSettingsGui") then
		return "Settings"
	end
	return "Menu"
end

function GamepadController.SetCollapsed(collapsed: boolean)
	_collapsed = collapsed
	applyVisibility()
end

local function bindConnectedGamepadsForNav()
	for _, gp in UserInputService:GetConnectedGamepads() do
		pcall(function()
			UserInputService:SetNavigationGamepad(gp, true)
		end)
	end
end

local function focusCurrentVisibleScreen()
	if not GamepadController.IsConnected() or not _gamepadMode then
		return
	end
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	-- Combat & Dialogue own custom direct gamepad inputs without GuiService selection hijacking
	local dlg = playerGui:FindFirstChild("DarkOmensDialogueGui")
	if dlg and dlg:IsA("ScreenGui") and dlg.Enabled and not DialogueController.IsBannerOnly() then
		return
	end
	local combat = playerGui:FindFirstChild("DarkOmensCombatGui")
	if combat and combat:IsA("ScreenGui") and combat.Enabled then
		local trick = combat:FindFirstChild("TricksterDrawModal")
		local zoom = combat:FindFirstChild("CardZoomModal")
		if trick and trick:IsA("GuiObject") and trick.Visible then
			GamepadController.FocusFirst(trick)
		elseif zoom and zoom:IsA("GuiObject") and zoom.Visible then
			GamepadController.FocusFirst(zoom)
		end
		return
	end

	local order = {
		"DarkOmensSeloJournalGui",
		"SinSelectionGui",
		"DarkOmensStartingBoonGui",
		"DarkOmensEventGui",
		"DarkOmensMapGui",
		"DarkOmensHandGui",
		"DarkOmensDeckBuilderGui",
		"DarkOmensDifficultyGui",
		"DarkOmensSettingsGui",
		"DarkOmensMenuGui",
	}
	for _, guiName in order do
		local sg = playerGui:FindFirstChild(guiName)
		if sg and sg:IsA("ScreenGui") and sg.Enabled then
			if guiName == "DarkOmensEventGui" and _manualContext == "Shop" then
				return -- Shop uses direct DPad/Stick + A/B over 3D cards
			end
			if guiName == "DarkOmensMapGui" then
				local ov = sg:FindFirstChild("MapDeckViewOverlay")
				if ov and ov:IsA("GuiObject") and ov.Visible then
					GamepadController.FocusFirst(ov)
					return
				end
			end
			if not (GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(sg) and isButtonVisibleInTree(GuiService.SelectedObject, sg)) then
				GamepadController.FocusFirst(sg)
			end
			return
		end
	end
end

local function refreshConnection(forceGamepadMode: boolean?)
	local wasConnected = _connected
	local gamepads = UserInputService:GetConnectedGamepads()
	_connected = #gamepads > 0 or (forceGamepadMode == true)
	bindConnectedGamepadsForNav()
	if _connected and (not wasConnected or forceGamepadMode) then
		_gamepadMode = true
		_collapsed = false
		rebuildRows()
		if _panel and not wasConnected then
			_panel.Position = UDim2.new(1.2, 0, 0.085, 0)
			TweenService:Create(_panel, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.new(1, -10, 0.085, 0),
			}):Play()
		end
		focusCurrentVisibleScreen()
	elseif not _connected then
		_gamepadMode = false
		GuiService.SelectedObject = nil
	end
	applyVisibility()
end

local function disableCharacterControllerSteal()
	local lp = Players.LocalPlayer
	local function lockChar(char: Model)
		task.spawn(function()
			local hum = char:WaitForChild("Humanoid", 10)
			if hum and hum:IsA("Humanoid") then
				hum.WalkSpeed = 0
				hum.JumpPower = 0
				hum.UseJumpPower = true
				hum.AutoRotate = false
				pcall(function()
					hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
					hum:SetStateEnabled(Enum.HumanoidStateType.Freefall, false)
				end)
			end
		end)
	end
	lp.CharacterAdded:Connect(lockChar)
	if lp.Character then
		lockChar(lp.Character)
	end
end

function GamepadController.Init()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	pcall(function()
		GuiService.GuiNavigationEnabled = true
		GuiService.AutoSelectGuiEnabled = true
	end)
	pcall(function()
		local selOutline = Instance.new("Frame")
		selOutline.Name = "DarkOmensGamepadSelection"
		selOutline.Size = UDim2.fromScale(1, 1)
		selOutline.Position = UDim2.fromScale(0, 0)
		selOutline.AnchorPoint = Vector2.new(0, 0)
		selOutline.BackgroundTransparency = 1
		selOutline.BorderSizePixel = 0
		Instance.new("UICorner", selOutline).CornerRadius = UDim.new(0, 6)
		local selStroke = Instance.new("UIStroke")
		selStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		selStroke.Color = ThemeConfig.Colors.CandleAmber
		selStroke.Thickness = 3.2
		selStroke.Parent = selOutline
		playerGui.SelectionImageObject = selOutline
	end)
	disableCharacterControllerSteal()
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensGamepadHud", 80, false)

	local panel = Instance.new("Frame")
	panel.Name = "GamepadHelpPanel"
	panel.Size = UDim2.fromOffset(286, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Position = UDim2.new(1, -10, 0.085, 0)
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.BackgroundColor3 = Color3.fromRGB(11, 9, 14)
	panel.BackgroundTransparency = 0.08
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = gui
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 8)
	local stroke = Instance.new("UIStroke")
	stroke.Color = ThemeConfig.Colors.CandleAmber
	stroke.Thickness = 1.8
	stroke.Transparency = 0.2
	stroke.Parent = panel
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = panel
	local vlist = Instance.new("UIListLayout")
	vlist.SortOrder = Enum.SortOrder.LayoutOrder
	vlist.Padding = UDim.new(0, 3)
	vlist.Parent = panel

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 24)
	title.BackgroundTransparency = 1
	title.Font = ThemeConfig.Fonts.Mono
	title.TextColor3 = ThemeConfig.Colors.CandleAmber
	title.TextSize = 14
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.LayoutOrder = 0
	title.Parent = panel
	_titleLabel = title

	local rows = Instance.new("Frame")
	rows.Size = UDim2.new(1, 0, 0, 0)
	rows.AutomaticSize = Enum.AutomaticSize.Y
	rows.BackgroundTransparency = 1
	rows.LayoutOrder = 1
	rows.Parent = panel
	local rlist = Instance.new("UIListLayout")
	rlist.SortOrder = Enum.SortOrder.LayoutOrder
	rlist.Padding = UDim.new(0, 2)
	rlist.Parent = rows
	_rowsHolder = rows

	local pill = Instance.new("TextButton")
	pill.Name = "GamepadHelpPill"
	pill.Size = UDim2.fromOffset(124, 26)
	pill.Position = UDim2.new(1, -10, 0.085, 0)
	pill.AnchorPoint = Vector2.new(1, 0)
	pill.BackgroundColor3 = ThemeConfig.Colors.Obsidian
	pill.BackgroundTransparency = 0.25
	pill.BorderSizePixel = 0
	pill.Font = ThemeConfig.Fonts.Mono
	pill.Text = "🎮 Ajuda [Select]"
	pill.TextColor3 = ThemeConfig.Colors.CandleAmber
	pill.TextSize = 12
	pill.AutoButtonColor = false
	pill.Selectable = false
	pill.Visible = false
	pill.Parent = gui
	Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 6)
	pill.Activated:Connect(function()
		GamepadController.SetCollapsed(false)
	end)
	_pill = pill

	gui.Parent = playerGui
	_gui = gui
	_panel = panel

	UserInputService.GamepadConnected:Connect(function()
		refreshConnection(true)
	end)
	UserInputService.GamepadDisconnected:Connect(function()
		refreshConnection(false)
	end)
	UserInputService.LastInputTypeChanged:Connect(function(lastType: Enum.UserInputType)
		if isGamepadInputType(lastType) then
			if not _connected or not _gamepadMode then
				refreshConnection(true)
			else
				rebuildRows()
			end
			if GuiService.SelectedObject == nil then
				focusCurrentVisibleScreen()
			end
		elseif lastType == Enum.UserInputType.Keyboard or lastType == Enum.UserInputType.MouseButton1 or lastType == Enum.UserInputType.MouseButton2 or lastType == Enum.UserInputType.Touch then
			_gamepadMode = false
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, _processed: boolean)
		if isGamepadInputType(input.UserInputType) then
			pcall(function()
				UserInputService:SetNavigationGamepad(input.UserInputType, true)
			end)
			if not _connected or not _gamepadMode then
				refreshConnection(true)
			end
			if input.KeyCode == Enum.KeyCode.ButtonSelect then
				GamepadController.SetCollapsed(not _collapsed)
			elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
				tryOpenFocusedCardSigils()
			elseif GuiService.SelectedObject == nil and (input.KeyCode == Enum.KeyCode.DPadUp or input.KeyCode == Enum.KeyCode.DPadDown or input.KeyCode == Enum.KeyCode.DPadLeft or input.KeyCode == Enum.KeyCode.DPadRight or input.KeyCode == Enum.KeyCode.ButtonA) then
				focusCurrentVisibleScreen()
			end
		end
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject, _processed: boolean)
		if isGamepadInputType(input.UserInputType) and (input.KeyCode == Enum.KeyCode.Thumbstick1 or input.KeyCode == Enum.KeyCode.Thumbstick2) then
			if Vector2.new(input.Position.X, input.Position.Y).Magnitude > 0.32 then
				pcall(function()
					UserInputService:SetNavigationGamepad(input.UserInputType, true)
				end)
				if not _connected or not _gamepadMode then
					refreshConnection(true)
				elseif GuiService.SelectedObject == nil then
					focusCurrentVisibleScreen()
				end
			end
		end
	end)

	-- Context follows whichever game screen is open & pulses highlighted rows subtly
	task.spawn(function()
		local t = 0
		while gui.Parent do
			t += 0.20
			local ctx = detectContext()
			if ctx ~= _context then
				_context = ctx
				rebuildRows()
				if _connected and _gamepadMode and GuiService.SelectedObject == nil then
					focusCurrentVisibleScreen()
				end
			end
			if _panel then
				local target = if isGamepadLast() then 0.08 else 0.34
				_panel.BackgroundTransparency += (target - _panel.BackgroundTransparency) * 0.5
			end
			local pulse = 0.5 + 0.5 * math.sin(t * 4.5)
			for _, hr in _highlightRows do
				if hr.frame.Parent and hr.stroke.Parent then
					hr.frame.BackgroundTransparency = 0.14 + pulse * 0.22
					hr.stroke.Transparency = 0.05 + pulse * 0.45
				end
			end
			task.wait(0.20)
		end
	end)

	rebuildRows()
	refreshConnection(#UserInputService:GetConnectedGamepads() > 0)
end

return GamepadController
