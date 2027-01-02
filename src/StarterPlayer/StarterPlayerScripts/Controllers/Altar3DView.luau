--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local CardView = require(script.Parent.CardView)
local SeloJournalController = require(script.Parent.SeloJournalController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot
type CardInstance = GameTypes.CardInstance

local Altar3DView = {}

local _pickingMode = false
local _donorUid: string? = nil
local _targetUid: string? = nil
local _donorPart: Part? = nil
local _donorRoot: Frame? = nil
local _targetPart: Part? = nil
local _targetRoot: Frame? = nil
local _keyConn: RBXScriptConnection? = nil
local _clickConn: RBXScriptConnection? = nil
local _hoverConn: RBXScriptConnection? = nil
local _busy = false

local function getAltarModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	local altar = if room then room:FindFirstChild("SacrificeAltar3D") else nil
	return if altar and altar:IsA("Model") then altar else nil
end

function Altar3DView.SetDioramaVisible(visible: boolean)
	local altar = getAltarModel()
	if not altar then
		return
	end
	for _, desc in altar:GetDescendants() do
		if desc:IsA("BasePart") then
			local shownTrans = desc:GetAttribute("ShownTransparency")
			local targetTrans = if type(shownTrans) == "number" then shownTrans else 0
			desc.Transparency = if visible then targetTrans else 1
			if desc.Name == "AltarDaggerStone" then
				desc.CanQuery = visible
			end
		elseif desc:IsA("SurfaceGui") then
			desc.Enabled = visible
		elseif desc:IsA("PointLight") then
			desc.Enabled = visible
		end
	end
end

local function clear3DCards()
	if _donorPart and _donorPart.Parent then _donorPart:Destroy() end
	if _targetPart and _targetPart.Parent then _targetPart:Destroy() end
	_donorPart = nil
	_donorRoot = nil
	_targetPart = nil
	_targetRoot = nil
	local altar = getAltarModel()
	local folder = if altar then altar:FindFirstChild("AltarCards3D") else nil
	if folder then folder:ClearAllChildren() end
end

local function renderAltar3DCards(donor: CardInstance?, target: CardInstance?)
	clear3DCards()
	local altar = getAltarModel()
	local folder = if altar then altar:FindFirstChild("AltarCards3D") else nil
	if not altar or not folder then
		return
	end

	-- 1. Sacrificed Donor Card lies flat on AltarSacrificeSlot with glowing crimson sigil mark
	local sacSlot = altar:FindFirstChild("AltarSacrificeSlot") :: BasePart?
	if donor and sacSlot then
		local part = Instance.new("Part")
		part.Name = "AltarDonorCard3D"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = Color3.fromRGB(204, 168, 122)
		part.Size = Vector3.new(1.04, 0.04, 1.38)
		part.CFrame = sacSlot.CFrame + Vector3.new(0, 0.035, 0)
		part.Parent = folder

		local sgui = Instance.new("SurfaceGui")
		sgui.Face = Enum.NormalId.Top
		sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		sgui.CanvasSize = Vector2.new(236, 316)
		sgui.LightInfluence = 0.05
		sgui.Brightness = 1.15
		sgui.Parent = part

		local v = CardView.Create(sgui, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
		v.setData({
			name = donor.name,
			species = donor.species,
			race = donor.race,
			illustrationId = donor.illustrationId,
			attack = donor.attack,
			health = donor.currentHealth,
			cost = donor.cost,
			resourceType = donor.resourceType,
			sigils = donor.sigils,
			isMerged = donor.permanentModifiers ~= nil and table.find(donor.permanentModifiers, "Merged") ~= nil,
		})

		-- Purple/crimson glowing ritual cross mark over the sacrificed card (matches Image 1)
		local markA = Instance.new("Frame")
		markA.Size = UDim2.fromScale(0.55, 0.08)
		markA.Position = UDim2.fromScale(0.5, 0.52)
		markA.AnchorPoint = Vector2.new(0.5, 0.5)
		markA.Rotation = 35
		markA.BackgroundColor3 = Color3.fromRGB(178, 28, 92)
		markA.BackgroundTransparency = 0.15
		markA.BorderSizePixel = 0
		markA.ZIndex = 12
		markA.Parent = v.root
		local markB = Instance.new("Frame")
		markB.Size = UDim2.fromScale(0.55, 0.08)
		markB.Position = UDim2.fromScale(0.5, 0.52)
		markB.AnchorPoint = Vector2.new(0.5, 0.5)
		markB.Rotation = -35
		markB.BackgroundColor3 = Color3.fromRGB(178, 28, 92)
		markB.BackgroundTransparency = 0.15
		markB.BorderSizePixel = 0
		markB.ZIndex = 12
		markB.Parent = v.root

		_donorPart = part
		_donorRoot = v.root
		CardView.Register3DCard(part, sgui, v.root)
	end

	-- 2. Beneficiary Card stands upright on AltarBeneficiarySlot on the monolith
	local beneSlot = altar:FindFirstChild("AltarBeneficiarySlot") :: BasePart?
	if target and beneSlot then
		local part = Instance.new("Part")
		part.Name = "AltarBeneficiaryCard3D"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = Color3.fromRGB(204, 168, 122)
		part.Size = Vector3.new(1.02, 1.38, 0.04)
		part.CFrame = beneSlot.CFrame * CFrame.new(0, 0, 0.04)
		part.Parent = folder

		local sgui = Instance.new("SurfaceGui")
		sgui.Face = Enum.NormalId.Back
		sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		sgui.CanvasSize = Vector2.new(236, 316)
		sgui.LightInfluence = 0.05
		sgui.Brightness = 1.2
		sgui.Parent = part

		local v = CardView.Create(sgui, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
		v.setData({
			name = target.name,
			species = target.species,
			race = target.race,
			illustrationId = target.illustrationId,
			attack = target.attack,
			health = target.currentHealth,
			cost = target.cost,
			resourceType = target.resourceType,
			sigils = target.sigils,
			isMerged = target.permanentModifiers ~= nil and table.find(target.permanentModifiers, "Merged") ~= nil,
		})

		_targetPart = part
		_targetRoot = v.root
		CardView.Register3DCard(part, sgui, v.root)
	end
end

local function raycastDaggerStone(screenPos: Vector2): boolean
	local altar = getAltarModel()
	local cam = Workspace.CurrentCamera
	local dagger = if altar then altar:FindFirstChild("AltarDaggerStone") :: BasePart? else nil
	if not cam or not dagger then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { dagger }
	params.IgnoreWater = true
	local ray = cam:ViewportPointToRay(screenPos.X, screenPos.Y)
	local res = Workspace:Raycast(ray.Origin, ray.Direction * 35, params)
	return res ~= nil and res.Instance == dagger
end

function Altar3DView.Cleanup()
	if _keyConn then _keyConn:Disconnect(); _keyConn = nil end
	if _clickConn then _clickConn:Disconnect(); _clickConn = nil end
	if _hoverConn then _hoverConn:Disconnect(); _hoverConn = nil end
	_pickingMode = false
	_donorUid = nil
	_targetUid = nil
	_busy = false
	clear3DCards()
	Altar3DView.SetDioramaVisible(false)
end

function Altar3DView.ResetSelections()
	_donorUid = nil
	_targetUid = nil
	_pickingMode = false
	clear3DCards()
end

function Altar3DView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	if _keyConn then _keyConn:Disconnect(); _keyConn = nil end
	if _clickConn then _clickConn:Disconnect(); _clickConn = nil end
	if _hoverConn then _hoverConn:Disconnect(); _hoverConn = nil end

	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	Altar3DView.SetDioramaVisible(true)

	-- Validate eligible donor cards (must have >= 1 sigil)
	local eligibleDonors: { CardInstance } = {}
	local donorCard: CardInstance? = nil
	local targetCard: CardInstance? = nil
	for _, c in snap.deck do
		local isSinCap = (c.rarity == "SinCapital" or c.race == "Pecado Capital" or string.sub(c.definitionId or "", 1, 4) == "Sin_")
		if #c.sigils > 0 and not isSinCap then
			table.insert(eligibleDonors, c)
		end
		if c.uid == _donorUid then donorCard = c end
		if c.uid == _targetUid then targetCard = c end
	end
	if not donorCard then _donorUid = nil end
	if not targetCard then _targetUid = nil end

	renderAltar3DCards(donorCard, targetCard)

	local header = Instance.new("Frame")
	header.Size = UDim2.new(0.74, 0, 0, 52)
	header.Position = UDim2.new(0.5, 0, 0.025, 0)
	header.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(header, ThemeConfig.Colors.CandleAmber)
	header.BackgroundTransparency = 0.16
	header.Parent = stageContainer

	local hText = Instance.new("TextLabel")
	hText.Size = UDim2.new(0.95, 0, 0.85, 0)
	hText.Position = UDim2.fromScale(0.5, 0.5)
	hText.AnchorPoint = Vector2.new(0.5, 0.5)
	hText.BackgroundTransparency = 1
	hText.Font = ThemeConfig.Fonts.Title
	hText.TextScaled = true
	hText.Parent = header

	if snap.completed then
		CameraController.SetMode("AltarFocus")
		hText.Text = snap.resultMessage or "Ritual no Altar concluído."
		hText.TextColor3 = ThemeConfig.Colors.CandleAmber
		UIStyleUtil.CreateActionButton(stageContainer, "VOLTAR AO MAPA", UDim2.new(0, 220, 0, 44), UDim2.new(0.5, 0, 0.86, 0), {
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				Altar3DView.Cleanup()
				onExitDone()
			end,
		})
		return
	end

	local hasEligible = #eligibleDonors > 0 and #snap.deck >= 2
	if not hasEligible then
		hText.Text = "ALTAR DO SACRIFÍCIO — Nenhuma carta com selos disponível para sacrificar. Você pode sair livremente."
		hText.TextColor3 = Color3.fromRGB(235, 165, 120)
	elseif not donorCard then
		hText.Text = "ALTAR DO SACRIFÍCIO — 1) Pressione [S] ou clique em ABRIR BARALHO para escolher a carta com selo a sacrificar"
		hText.TextColor3 = ThemeConfig.Colors.CandleAmber
	elseif not targetCard then
		hText.Text = `1/2: {donorCard.name} sobre a pedra!  •  2) Escolha a carta BENEFICIÁRIA no baralho [S]`
		hText.TextColor3 = ThemeConfig.Colors.CandleAmber
	else
		hText.Text = `PRONTO! Clique na ADAGA BRILHANTE na pedra (ou em SACRIFICAR) para transferir os selos de {donorCard.name} para {targetCard.name}.`
		hText.TextColor3 = Color3.fromRGB(108, 245, 195)
	end

	-- Deck Pick Spread (shown when _pickingMode == true)
	local deckSpread = Instance.new("Frame")
	deckSpread.Name = "AltarDeckSpread"
	deckSpread.Size = UDim2.new(0.88, 0, 0.56, 0)
	deckSpread.Position = UDim2.new(0.5, 0, 0.55, 0)
	deckSpread.AnchorPoint = Vector2.new(0.5, 0.5)
	deckSpread.BackgroundColor3 = ThemeConfig.Colors.DarkWood
	deckSpread.BackgroundTransparency = 0.22
	deckSpread.BorderSizePixel = 0
	deckSpread.Visible = _pickingMode
	deckSpread.Parent = stageContainer
	Instance.new("UICorner", deckSpread).CornerRadius = UDim.new(0, 6)
	local spStroke = Instance.new("UIStroke")
	spStroke.Color = ThemeConfig.Colors.CandleAmber
	spStroke.Thickness = 2
	spStroke.Parent = deckSpread

	local gridScroll = Instance.new("ScrollingFrame")
	gridScroll.Size = UDim2.new(1, -24, 1, -20)
	gridScroll.Position = UDim2.fromScale(0.5, 0.5)
	gridScroll.AnchorPoint = Vector2.new(0.5, 0.5)
	gridScroll.BackgroundTransparency = 1
	gridScroll.BorderSizePixel = 0
	gridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	gridScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	gridScroll.Parent = deckSpread

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0, 120, 0, 166)
	grid.CellPadding = UDim2.new(0, 10, 0, 10)
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.Parent = gridScroll

	for idx, card in snap.deck do
		local isChoosingDonor = (donorCard == nil)
		local isSinCap = (card.rarity == "SinCapital" or card.race == "Pecado Capital" or string.sub(card.definitionId or "", 1, 4) == "Sin_")
		local eligible = if isChoosingDonor then (#card.sigils > 0 and not isSinCap) else (card.uid ~= _donorUid)

		local wrapper = Instance.new("TextButton")
		wrapper.Name = `AltarPickCard_{idx}`
		wrapper.Size = UDim2.new(0, 120, 0, 166)
		wrapper.BackgroundTransparency = 1
		wrapper.Text = ""
		wrapper.AutoButtonColor = false
		wrapper.Parent = gridScroll

		local v = CardView.Create(wrapper, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
		v.setData({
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

		if not eligible then
			local dim = Instance.new("Frame")
			dim.Size = UDim2.fromScale(1, 1)
			dim.BackgroundColor3 = Color3.new(0, 0, 0)
			dim.BackgroundTransparency = 0.58
			dim.BorderSizePixel = 0
			dim.ZIndex = 10
			dim.Parent = v.root
		end

		wrapper.MouseEnter:Connect(function()
			if eligible then
				TweenService:Create(v.root, TweenInfo.new(0.14), { Position = UDim2.new(0.5, 0, 0.5, -14) }):Play()
				AudioController.PlaySFX("Hover", 1.05, 0.18)
			end
		end)
		wrapper.MouseLeave:Connect(function()
			TweenService:Create(v.root, TweenInfo.new(0.14), { Position = UDim2.fromScale(0.5, 0.5) }):Play()
		end)
		wrapper.Activated:Connect(function()
			if CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then
				return
			end
			if not eligible then
				AudioController.PlaySFX("Cancel", 0.85, 0.3)
				return
			end
			if isChoosingDonor then
				_donorUid = card.uid
			else
				_targetUid = card.uid
				_pickingMode = false
			end
			AudioController.PlaySFX("Confirm", 1.1, 0.35)
			Altar3DView.Render(stageContainer, snap, sendAction, onExitDone)
		end)
	end

	CameraController.SetMode(if _pickingMode then "AltarDeckPick" else "AltarFocus")

	local function executeSacrifice()
		if _busy or not donorCard or not targetCard then
			return
		end
		_busy = true
		AudioController.PlaySFX("Cancel", 0.82, 0.5)
		if _donorRoot and _donorPart then
			TweenService:Create(_donorPart, TweenInfo.new(0.35), { Color = Color3.fromRGB(16, 10, 10), Transparency = 1 }):Play()
			CardView.AnimateBurnDeath(_donorRoot)
		end
		task.wait(0.28)
		local nextSnap = sendAction({ action = "Transfer", donorUid = donorCard.uid, targetUid = targetCard.uid })
		if nextSnap then
			if _targetRoot then
				CardView.AnimateGoldUpgrade(_targetRoot)
			end
			AudioController.PlaySFX("CardSelect", 1.15, 0.45)
			_busy = false
			Altar3DView.Render(stageContainer, nextSnap, sendAction, onExitDone)
		else
			_busy = false
		end
	end

	-- Bottom Control Strip (always includes SAIR DO ALTAR so player never gets trapped!)
	local ctrl = Instance.new("Frame")
	ctrl.Size = UDim2.new(0.76, 0, 0, 44)
	ctrl.Position = UDim2.new(0.5, 0, 0.945, 0)
	ctrl.AnchorPoint = Vector2.new(0.5, 0.5)
	ctrl.BackgroundTransparency = 1
	ctrl.Parent = stageContainer

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 14)
	layout.Parent = ctrl

	if hasEligible then
		UIStyleUtil.CreateActionButton(
			ctrl,
			if _pickingMode then "[W] VER ALTAR" else "[S] ABRIR BARALHO",
			UDim2.new(0, 195, 0, 42),
			UDim2.new(0, 0, 0, 0),
			{
				onClick = function()
					_pickingMode = not _pickingMode
					Altar3DView.Render(stageContainer, snap, sendAction, onExitDone)
				end,
			}
		)
	end

	if donorCard or targetCard then
		UIStyleUtil.CreateActionButton(ctrl, "LIMPAR", UDim2.new(0, 130, 0, 42), UDim2.new(0, 0, 0, 0), {
			onClick = function()
				_donorUid = nil
				_targetUid = nil
				_pickingMode = true
				Altar3DView.Render(stageContainer, snap, sendAction, onExitDone)
			end,
		})
	end

	if donorCard and targetCard then
		local sacBtn = UIStyleUtil.CreateActionButton(ctrl, "🗡 SACRIFICAR", UDim2.new(0, 180, 0, 42), UDim2.new(0, 0, 0, 0), {
			onClick = executeSacrifice,
		})
		local st = sacBtn:FindFirstChildOfClass("UIStroke")
		if st then st.Color = Color3.fromRGB(64, 245, 188) end
	end

	local leaveBtn = UIStyleUtil.CreateActionButton(ctrl, "SAIR DO ALTAR", UDim2.new(0, 165, 0, 42), UDim2.new(0, 0, 0, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 0.92, 0.2) end,
		onClick = function()
			AudioController.PlaySFX("Cancel", 1.0, 0.35)
			sendAction({ action = "Leave" })
			Altar3DView.Cleanup()
			onExitDone()
		end,
	})

	local GamepadController = require(script.Parent.GamepadController)
	GamepadController.EnsureGroup(stageContainer)
	if _pickingMode then
		GamepadController.FocusFirst(stageContainer)
	else
		local preferred = ctrl:FindFirstChild("🗡 SACRIFICARButton") :: GuiObject? or ctrl:FindFirstChildOfClass("TextButton") or leaveBtn
		GamepadController.FocusFirst(stageContainer, preferred)
	end

	_keyConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if not stageContainer.Visible or snap.completed or _busy then
			return
		end
		local kc = input.KeyCode
		if kc == Enum.KeyCode.DPadDown then kc = Enum.KeyCode.S elseif kc == Enum.KeyCode.DPadUp then kc = Enum.KeyCode.W end
		if kc == Enum.KeyCode.ButtonB then
			if _pickingMode then
				_pickingMode = false
				Altar3DView.Render(stageContainer, snap, sendAction, onExitDone)
			elseif _donorUid or _targetUid then
				_donorUid = nil
				_targetUid = nil
				_pickingMode = true
				Altar3DView.Render(stageContainer, snap, sendAction, onExitDone)
			else
				AudioController.PlaySFX("Cancel", 1.0, 0.35)
				sendAction({ action = "Leave" })
				Altar3DView.Cleanup()
				onExitDone()
			end
			return
		end
		if gameProcessed and kc ~= Enum.KeyCode.W and kc ~= Enum.KeyCode.S then
			return
		end
		if kc == Enum.KeyCode.S and hasEligible then
			_pickingMode = true
			Altar3DView.Render(stageContainer, snap, sendAction, onExitDone)
		elseif kc == Enum.KeyCode.W then
			_pickingMode = false
			Altar3DView.Render(stageContainer, snap, sendAction, onExitDone)
		end
	end)

	_hoverConn = RunService.RenderStepped:Connect(function()
		if not stageContainer.Visible or _pickingMode or not donorCard or not targetCard then
			return
		end
		local altar = getAltarModel()
		local dag = if altar then altar:FindFirstChild("AltarDaggerStone") :: BasePart? else nil
		if dag then
			local hov = raycastDaggerStone(UserInputService:GetMouseLocation())
			dag.Color = if hov then Color3.fromRGB(78, 92, 86) else Color3.fromRGB(54, 50, 46)
		end
	end)

	_clickConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or not stageContainer.Visible or _pickingMode or _busy then
			return
		end
		if SeloJournalController.IsBlockingClick() or CardView.HasHoveredSelo() then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local pos = UserInputService:GetMouseLocation()
		local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if pg then
			local inset = GuiService:GetGuiInset()
			for _, obj in pg:GetGuiObjectsAtPosition(pos.X - inset.X, pos.Y - inset.Y) do
				if obj:IsDescendantOf(stageContainer) and obj:IsA("GuiButton") and obj.Visible then
					return
				end
			end
		end
		if donorCard and targetCard and raycastDaggerStone(pos) then
			executeSacrifice()
		end
	end)
end

return Altar3DView
