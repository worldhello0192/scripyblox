--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local CardView = require(script.Parent.CardView)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type CardInstance = GameTypes.CardInstance
type CombatSnapshot = GameTypes.CombatSnapshot

type HandCardVisual = {
	uid: string,
	cardRoot: Frame,
	basePosition: UDim2,
	hovered: boolean,
	phase: number,
}

local CombatController = {}

local _gui: ScreenGui? = nil
local _snapshot: CombatSnapshot? = nil
local _selectedCardUid: string? = nil
local _sacrificeMode = false

local _queueSlots: { Frame } = {}
local _enemySlots: { Frame } = {}
local _playerSlots: { Frame } = {}
local _handVisuals: { HandCardVisual } = {}
local _floatConn: RBXScriptConnection? = nil
local _elapsed = 0

local _handRow: Frame? = nil
local _scaleBeam: Frame? = nil
local _scaleLabel: TextLabel? = nil
local _resourceLabel: TextLabel? = nil
local _statusLabel: TextLabel? = nil
local _drawDeckBtn: TextButton? = nil
local _drawSquirrelBtn: TextButton? = nil
local _sacrificeBtn: TextButton? = nil
local _endTurnBtn: TextButton? = nil
local _resultModal: Frame? = nil
local _resultLabel: TextLabel? = nil
local _onExitCombat: (boolean) -> ()

local function renderCardInSlot(slot: Frame, card: CardInstance?, isQueue: boolean?)
	for _, ch in slot:GetChildren() do
		if ch:IsA("Frame") and ch.Name == "CardFrame" then
			ch:Destroy()
		end
	end
	if not card then
		return
	end

	local v = CardView.Create(slot, UDim2.fromScale(0.92, 0.94), UDim2.fromScale(0.5, 0.5), false)
	v.setData({
		name = card.name,
		species = card.species,
		illustrationId = card.illustrationId,
		attack = card.attack,
		health = card.currentHealth,
		cost = card.cost,
		resourceType = card.resourceType,
		sigils = card.sigils,
	})
	if isQueue then
		v.root.BackgroundTransparency = 0.25
	end
end

local function applySnapshotToUI(snap: CombatSnapshot)
	_snapshot = snap

	if _scaleBeam then
		local clamped = math.clamp(snap.balance, -5, 5)
		local targetRot = -clamped * 4.5
		TweenService:Create(
			_scaleBeam,
			TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Rotation = targetRot }
		):Play()
	end
	if _scaleLabel then
		local prefix = if snap.balance > 0 then "+" else ""
		_scaleLabel.Text = `Balança: {prefix}{snap.balance} / ±5`
		_scaleLabel.TextColor3 = if snap.balance > 0
			then ThemeConfig.Colors.CandleAmber
			elseif snap.balance < 0
			then ThemeConfig.Colors.BloodCrimson
			else ThemeConfig.Colors.BoneWhite
	end

	if _resourceLabel then
		_resourceLabel.Text = `🩸 Sangue: {snap.blood}   |   🦴 Ossos: {snap.bones}   |   Turno {snap.turn}`
	end

	if _statusLabel then
		if snap.phase == "Draw" then
			_statusLabel.Text = "Fase de Compra: Compre 1 carta do monte ou pegue 1 Esquilo."
		elseif _sacrificeMode then
			_statusLabel.Text = "Modo Sacrifício: Clique em uma criatura aliada no tabuleiro."
		elseif _selectedCardUid then
			_statusLabel.Text = "Carta preparada! Clique em uma coluna vazia do seu lado para invocar."
		else
			_statusLabel.Text = "Passe o mouse nas cartas, clique para preparar ou toque o sino."
		end
	end

	for lane = 1, 4 do
		local key = tostring(lane)
		renderCardInSlot(_queueSlots[lane], snap.enemyQueue and (snap.enemyQueue[key] or snap.enemyQueue[lane]) or nil, true)
		renderCardInSlot(_enemySlots[lane], snap.enemyLanes[key] or snap.enemyLanes[lane], false)
		renderCardInSlot(_playerSlots[lane], snap.playerLanes[key] or snap.playerLanes[lane], false)
	end

	table.clear(_handVisuals)
	if _handRow then
		for _, ch in _handRow:GetChildren() do
			if ch:IsA("TextButton") and ch.Name == "HandCardWrapper" then
				ch:Destroy()
			end
		end

		for idx, card in snap.hand do
			local wrapper = Instance.new("TextButton")
			wrapper.Name = "HandCardWrapper"
			wrapper.Size = UDim2.new(0, 118, 0, 162)
			wrapper.BackgroundTransparency = 1
			wrapper.Text = ""
			wrapper.AutoButtonColor = false
			wrapper.Parent = _handRow

			local v = CardView.Create(wrapper, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
			v.setData({
				name = card.name,
				species = card.species,
				illustrationId = card.illustrationId,
				attack = card.attack,
				health = card.currentHealth,
				cost = card.cost,
				resourceType = card.resourceType,
				sigils = card.sigils,
			})

			local isSelected = (_selectedCardUid == card.uid)
			local stroke = v.root:FindFirstChildOfClass("UIStroke")
			if stroke and isSelected then
				stroke.Color = ThemeConfig.Colors.CandleAmber
				stroke.Thickness = 3.5
			end

			local visual: HandCardVisual = {
				uid = card.uid,
				cardRoot = v.root,
				basePosition = UDim2.fromScale(0.5, 0.5),
				hovered = false,
				phase = idx * 1.1,
			}
			table.insert(_handVisuals, visual)

			wrapper.MouseEnter:Connect(function()
				visual.hovered = true
				if _selectedCardUid ~= card.uid then
					TweenService:Create(
						v.root,
						TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ Position = UDim2.new(0.5, 0, 0.5, -16) }
					):Play()
				end
				AudioController.PlaySFX("Hover", 1.05 + idx * 0.03, 0.22)
			end)

			wrapper.MouseLeave:Connect(function()
				visual.hovered = false
				if _selectedCardUid ~= card.uid then
					TweenService:Create(
						v.root,
						TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ Position = visual.basePosition, Rotation = 0 }
					):Play()
				end
			end)

			wrapper.Activated:Connect(function()
				if not _snapshot or _snapshot.phase ~= "Action" then
					return
				end
				_sacrificeMode = false
				if _selectedCardUid == card.uid then
					_selectedCardUid = nil
				else
					_selectedCardUid = card.uid
					-- Helpful hint if Blood is needed and player has creatures to sacrifice
					if card.resourceType == "Blood" and _snapshot.blood < card.cost then
						local hasAlly = false
						for l = 1, 4 do
							if (_snapshot.playerLanes[tostring(l)] or _snapshot.playerLanes[l]) ~= nil then
								hasAlly = true
								break
							end
						end
						if hasAlly then
							_sacrificeMode = true
						end
					end
				end
				AudioController.PlaySFX("Confirm", 1.1, 0.35)
				applySnapshotToUI(_snapshot)
			end)
		end
	end

	local isDraw = snap.phase == "Draw"
	local isAction = snap.phase == "Action"
	if _drawDeckBtn then
		_drawDeckBtn.Visible = isDraw and snap.drawPileCount > 0
		_drawDeckBtn.Text = `COMPRAR ({snap.drawPileCount})`
	end
	if _drawSquirrelBtn then
		_drawSquirrelBtn.Visible = isDraw
	end
	if _sacrificeBtn then
		_sacrificeBtn.Visible = isAction
		_sacrificeBtn.Text = if _sacrificeMode then "CANCELAR SACRIF." else "SACRIFICAR"
	end
	if _endTurnBtn then
		_endTurnBtn.Visible = isAction
	end

	for _, ev in snap.events do
		if ev.kind == "Attack" or ev.kind == "Scale" then
			AudioController.PlaySFX("CardSelect", 0.9, 0.35)
			CameraController.Shake(0.06, 0.16)
		elseif ev.kind == "Death" or ev.kind == "Sacrifice" then
			AudioController.PlaySFX("Cancel", 0.85, 0.35)
		elseif ev.kind == "Play" then
			AudioController.PlaySFX("Confirm", 1.0, 0.35)
		end
	end

	if _resultModal and _resultLabel then
		if snap.phase == "Victory" then
			_resultLabel.Text = "VITÓRIA!\nA balança pendeu ao seu favor."
			_resultLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
			_resultModal.Visible = true
		elseif snap.phase == "Defeat" then
			_resultLabel.Text = "DERROTA...\nAs sombras reclamaram a mesa."
			_resultLabel.TextColor3 = ThemeConfig.Colors.BloodCrimson
			_resultModal.Visible = true
		else
			_resultModal.Visible = false
		end
	end
end

function CombatController.Init(callbacks: { onExit: (won: boolean) -> () })
	_onExitCombat = callbacks.onExit

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensCombatGui", 12, false)
	gui.Enabled = false

	local drawFn = RemoteRegistry.GetFunction("DrawCard")
	local sacrificeFn = RemoteRegistry.GetFunction("SacrificeLane")
	local playFn = RemoteRegistry.GetFunction("PlayCard")
	local endTurnFn = RemoteRegistry.GetFunction("EndTurn")

	local topBar = Instance.new("Frame")
	topBar.Size = UDim2.new(0.94, 0, 0, 48)
	topBar.Position = UDim2.new(0.5, 0, 0.015, 0)
	topBar.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(topBar, ThemeConfig.Colors.AgedPaperDark)
	topBar.Parent = gui

	local resLabel = Instance.new("TextLabel")
	resLabel.Size = UDim2.new(0.46, 0, 1, 0)
	resLabel.Position = UDim2.new(0.02, 0, 0, 0)
	resLabel.BackgroundTransparency = 1
	resLabel.Font = ThemeConfig.Fonts.Mono
	resLabel.TextXAlignment = Enum.TextXAlignment.Left
	resLabel.TextColor3 = ThemeConfig.Colors.BoneWhite
	resLabel.TextScaled = true
	resLabel.Parent = topBar
	_resourceLabel = resLabel

	local scaleHolder = Instance.new("Frame")
	scaleHolder.Size = UDim2.new(0.32, 0, 0.85, 0)
	scaleHolder.Position = UDim2.new(0.76, 0, 0.5, 0)
	scaleHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	scaleHolder.BackgroundTransparency = 1
	scaleHolder.Parent = topBar

	local beam = Instance.new("Frame")
	beam.Size = UDim2.new(0.75, 0, 0, 4)
	beam.Position = UDim2.new(0.5, 0, 0.78, 0)
	beam.AnchorPoint = Vector2.new(0.5, 0.5)
	beam.BackgroundColor3 = ThemeConfig.Colors.CandleAmber
	beam.BorderSizePixel = 0
	beam.Parent = scaleHolder
	_scaleBeam = beam

	local sLabel = Instance.new("TextLabel")
	sLabel.Size = UDim2.new(1, 0, 0.6, 0)
	sLabel.BackgroundTransparency = 1
	sLabel.Font = ThemeConfig.Fonts.Title
	sLabel.TextColor3 = ThemeConfig.Colors.BoneWhite
	sLabel.TextScaled = true
	sLabel.Parent = scaleHolder
	_scaleLabel = sLabel

	local status = Instance.new("TextLabel")
	status.Size = UDim2.new(0.86, 0, 0, 22)
	status.Position = UDim2.new(0.5, 0, 0.1, 0)
	status.AnchorPoint = Vector2.new(0.5, 0)
	status.BackgroundTransparency = 1
	status.Font = ThemeConfig.Fonts.Body
	status.TextColor3 = ThemeConfig.Colors.AgedPaper
	status.TextScaled = true
	status.Parent = gui
	_statusLabel = status

	-- 4x3 Board: Enemy Prep Queue (top), Enemy Active (mid), Player Active (bottom)
	local board = Instance.new("Frame")
	board.Size = UDim2.new(0.68, 0, 0.55, 0)
	board.Position = UDim2.new(0.46, 0, 0.43, 0)
	board.AnchorPoint = Vector2.new(0.5, 0.5)
	board.BackgroundTransparency = 1
	board.Parent = gui

	table.clear(_queueSlots)
	table.clear(_enemySlots)
	table.clear(_playerSlots)

	for lane = 1, 4 do
		local xPos = 0.13 + (lane - 1) * 0.245

		local qSlot = Instance.new("Frame")
		qSlot.Name = "EnemyQueue_" .. tostring(lane)
		qSlot.Size = UDim2.new(0.22, 0, 0.28, 0)
		qSlot.Position = UDim2.new(xPos, 0, 0.15, 0)
		qSlot.AnchorPoint = Vector2.new(0.5, 0.5)
		UIStyleUtil.StyleParchmentPanel(qSlot, ThemeConfig.Colors.MutedAsh)
		qSlot.BackgroundTransparency = 0.45
		qSlot.Parent = board
		table.insert(_queueSlots, qSlot)

		local eSlot = Instance.new("Frame")
		eSlot.Name = "EnemyLane_" .. tostring(lane)
		eSlot.Size = UDim2.new(0.22, 0, 0.33, 0)
		eSlot.Position = UDim2.new(xPos, 0, 0.47, 0)
		eSlot.AnchorPoint = Vector2.new(0.5, 0.5)
		UIStyleUtil.StyleParchmentPanel(eSlot, ThemeConfig.Colors.BloodCrimson)
		eSlot.Parent = board
		table.insert(_enemySlots, eSlot)

		local pSlotBtn = Instance.new("TextButton")
		pSlotBtn.Name = "PlayerLane_" .. tostring(lane)
		pSlotBtn.Size = UDim2.new(0.22, 0, 0.33, 0)
		pSlotBtn.Position = UDim2.new(xPos, 0, 0.83, 0)
		pSlotBtn.AnchorPoint = Vector2.new(0.5, 0.5)
		pSlotBtn.Text = ""
		pSlotBtn.AutoButtonColor = false
		UIStyleUtil.StyleParchmentPanel(pSlotBtn :: any, ThemeConfig.Colors.AgedPaperDark)
		pSlotBtn.Parent = board
		table.insert(_playerSlots, pSlotBtn :: any)

		pSlotBtn.Activated:Connect(function()
			if not _snapshot or _snapshot.phase ~= "Action" then
				return
			end
			if _sacrificeMode then
				local res = sacrificeFn:InvokeServer(lane)
				_sacrificeMode = false
				if res and res.ok and res.snapshot then
					applySnapshotToUI(res.snapshot)
				else
					AudioController.PlaySFX("Cancel", 0.85, 0.3)
					if _snapshot then applySnapshotToUI(_snapshot) end
				end
			elseif _selectedCardUid then
				local uid = _selectedCardUid
				_selectedCardUid = nil
				local res = playFn:InvokeServer(uid, lane)
				if res and res.ok and res.snapshot then
					applySnapshotToUI(res.snapshot)
				else
					AudioController.PlaySFX("Cancel", 0.85, 0.35)
					if _statusLabel and res and res.reason then
						_statusLabel.Text = tostring(res.reason)
					end
				end
			end
		end)
	end

	local controls = Instance.new("Frame")
	controls.Size = UDim2.new(0.16, 0, 0.45, 0)
	controls.Position = UDim2.new(0.9, 0, 0.42, 0)
	controls.AnchorPoint = Vector2.new(0.5, 0.5)
	controls.BackgroundTransparency = 1
	controls.Parent = gui

	_drawDeckBtn = UIStyleUtil.CreateActionButton(controls, "COMPRAR", UDim2.new(1, 0, 0, 44), UDim2.new(0.5, 0, 0.2, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 1.0, 0.25) end,
		onClick = function()
			local res = drawFn:InvokeServer("Deck")
			if res and res.ok and res.snapshot then
				applySnapshotToUI(res.snapshot)
			end
		end,
	})

	_drawSquirrelBtn = UIStyleUtil.CreateActionButton(controls, "ESQUILO", UDim2.new(1, 0, 0, 44), UDim2.new(0.5, 0, 0.5, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 1.0, 0.25) end,
		onClick = function()
			local res = drawFn:InvokeServer("Squirrel")
			if res and res.ok and res.snapshot then
				applySnapshotToUI(res.snapshot)
			end
		end,
	})

	_sacrificeBtn = UIStyleUtil.CreateActionButton(controls, "SACRIFICAR", UDim2.new(1, 0, 0, 44), UDim2.new(0.5, 0, 0.32, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 0.95, 0.25) end,
		onClick = function()
			_selectedCardUid = nil
			_sacrificeMode = not _sacrificeMode
			if _snapshot then applySnapshotToUI(_snapshot) end
		end,
	})

	_endTurnBtn = UIStyleUtil.CreateActionButton(controls, "TOCAR SINO", UDim2.new(1, 0, 0, 48), UDim2.new(0.5, 0, 0.72, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 1.05, 0.25) end,
		onClick = function()
			_selectedCardUid = nil
			_sacrificeMode = false
			local res = endTurnFn:InvokeServer()
			if res and res.ok and res.snapshot then
				applySnapshotToUI(res.snapshot)
			end
		end,
	})

	local handRow = Instance.new("Frame")
	handRow.Size = UDim2.new(0.92, 0, 0.26, 0)
	handRow.Position = UDim2.new(0.5, 0, 0.86, 0)
	handRow.AnchorPoint = Vector2.new(0.5, 0.5)
	handRow.BackgroundTransparency = 1
	handRow.Parent = gui
	_handRow = handRow

	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 10)
	list.Parent = handRow

	local modal = Instance.new("Frame")
	modal.Size = UDim2.new(0.46, 0, 0.36, 0)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Visible = false
	modal.Active = true
	modal.ZIndex = 30
	UIStyleUtil.StyleParchmentPanel(modal, ThemeConfig.Colors.CandleAmber)
	modal.Parent = gui
	_resultModal = modal

	local rLabel = Instance.new("TextLabel")
	rLabel.Size = UDim2.new(1, -32, 0.55, 0)
	rLabel.Position = UDim2.new(0.5, 0, 0.12, 0)
	rLabel.AnchorPoint = Vector2.new(0.5, 0)
	rLabel.BackgroundTransparency = 1
	rLabel.Font = ThemeConfig.Fonts.Title
	rLabel.TextWrapped = true
	rLabel.TextScaled = true
	rLabel.ZIndex = 31
	rLabel.Parent = modal
	_resultLabel = rLabel

	local exitBtn = UIStyleUtil.CreateActionButton(modal, "CONTINUAR", UDim2.new(0, 190, 0, 42), UDim2.new(0.5, 0, 0.8, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 1.0, 0.25) end,
		onClick = function()
			AudioController.PlaySFX("Confirm", 1.0, 0.4)
			local won = _snapshot ~= nil and _snapshot.phase == "Victory"
			CombatController.Hide()
			_onExitCombat(won)
		end,
	})
	exitBtn.ZIndex = 32

	gui.Parent = playerGui
	_gui = gui
end

function CombatController.Show(snapshot: CombatSnapshot)
	if not _gui then
		return
	end
	_selectedCardUid = nil
	_sacrificeMode = false
	CameraController.SetMode("TableCombat")
	applySnapshotToUI(snapshot)
	_gui.Enabled = true

	if not _floatConn then
		_floatConn = RunService.RenderStepped:Connect(function(dt: number)
			_elapsed += dt
			for _, hv in _handVisuals do
				if _selectedCardUid == hv.uid and hv.cardRoot.Parent then
					local bobY = -26 + math.sin(_elapsed * 4.2 + hv.phase) * 5
					local rot = math.sin(_elapsed * 2.8 + hv.phase) * 2.2
					hv.cardRoot.Position = UDim2.new(0.5, 0, 0.5, bobY)
					hv.cardRoot.Rotation = rot
				end
			end
		end)
	end
end

function CombatController.Hide()
	CameraController.SetMode("Seated")
	if _gui then
		_gui.Enabled = false
	end
	if _floatConn then
		_floatConn:Disconnect()
		_floatConn = nil
	end
end

return CombatController
