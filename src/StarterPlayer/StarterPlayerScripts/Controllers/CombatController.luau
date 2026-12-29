--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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

local CombatController = {}

local _gui: ScreenGui? = nil
local _snapshot: CombatSnapshot? = nil
local _selectedCardUid: string? = nil
local _sacrificeMode = false

local _enemySlots: { Frame } = {}
local _playerSlots: { Frame } = {}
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
local _onExitCombat: () -> ()

local function applySnapshotToUI(snap: CombatSnapshot)
	_snapshot = snap

	-- Update Scale (tilt + balance readout)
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
			_statusLabel.Text = "Escolha uma coluna vazia do seu lado para invocar."
		else
			_statusLabel.Text = "Selecione uma carta da mão, sacrifique ou toque o sino."
		end
	end

	-- Render Enemy & Player Lanes
	for lane = 1, 4 do
		local eSlot = _enemySlots[lane]
		for _, ch in eSlot:GetChildren() do
			if ch:IsA("Frame") and ch.Name == "CardFrame" then
				ch:Destroy()
			end
		end
		local eCard = snap.enemyLanes[lane]
		if eCard then
			local v = CardView.Create(eSlot, UDim2.fromScale(0.92, 0.94), UDim2.fromScale(0.5, 0.5))
			v.setData({
				name = eCard.name,
				species = eCard.species,
				illustrationId = eCard.illustrationId,
				attack = eCard.attack,
				health = eCard.currentHealth,
				cost = eCard.cost,
				resourceType = eCard.resourceType,
				sigils = eCard.sigils,
			})
		end

		local pSlot = _playerSlots[lane]
		for _, ch in pSlot:GetChildren() do
			if ch:IsA("Frame") and ch.Name == "CardFrame" then
				ch:Destroy()
			end
		end
		local pCard = snap.playerLanes[lane]
		if pCard then
			local v = CardView.Create(pSlot, UDim2.fromScale(0.92, 0.94), UDim2.fromScale(0.5, 0.5))
			v.setData({
				name = pCard.name,
				species = pCard.species,
				illustrationId = pCard.illustrationId,
				attack = pCard.attack,
				health = pCard.currentHealth,
				cost = pCard.cost,
				resourceType = pCard.resourceType,
				sigils = pCard.sigils,
			})
		end
	end

	-- Render Hand
	if _handRow then
		for _, ch in _handRow:GetChildren() do
			if ch:IsA("TextButton") and ch.Name == "HandCardWrapper" then
				ch:Destroy()
			end
		end

		for _, card in snap.hand do
			local wrapper = Instance.new("TextButton")
			wrapper.Name = "HandCardWrapper"
			wrapper.Size = UDim2.new(0, 120, 0, 166)
			wrapper.BackgroundTransparency = 1
			wrapper.Text = ""
			wrapper.Parent = _handRow

			local v = CardView.Create(wrapper, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5))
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

			local stroke = v.root:FindFirstChildOfClass("UIStroke")
			if stroke and _selectedCardUid == card.uid then
				stroke.Color = ThemeConfig.Colors.CandleAmber
				stroke.Thickness = 3.5
			end

			wrapper.Activated:Connect(function()
				if not _snapshot or _snapshot.phase ~= "Action" then
					return
				end
				_sacrificeMode = false
				_selectedCardUid = if _selectedCardUid == card.uid then nil else card.uid
				AudioController.PlaySFX("Hover", 1.1, 0.3)
				applySnapshotToUI(_snapshot)
			end)
		end
	end

	-- Toggle phase button states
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

	-- Play event feedback (audio + camera shake)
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

function CombatController.Init(callbacks: { onExit: () -> () })
	_onExitCombat = callbacks.onExit

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensCombatGui", 12, false)
	gui.Enabled = false

	local drawFn = RemoteRegistry.GetFunction("DrawCard")
	local sacrificeFn = RemoteRegistry.GetFunction("SacrificeLane")
	local playFn = RemoteRegistry.GetFunction("PlayCard")
	local endTurnFn = RemoteRegistry.GetFunction("EndTurn")

	-- Top bar: resources + scale
	local topBar = Instance.new("Frame")
	topBar.Size = UDim2.new(0.94, 0, 0, 52)
	topBar.Position = UDim2.new(0.5, 0, 0.02, 0)
	topBar.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(topBar, ThemeConfig.Colors.AgedPaperDark)
	topBar.Parent = gui

	local resLabel = Instance.new("TextLabel")
	resLabel.Size = UDim2.new(0.45, 0, 1, 0)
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
	status.Size = UDim2.new(0.86, 0, 0, 24)
	status.Position = UDim2.new(0.5, 0, 0.11, 0)
	status.AnchorPoint = Vector2.new(0.5, 0)
	status.BackgroundTransparency = 1
	status.Font = ThemeConfig.Fonts.Body
	status.TextColor3 = ThemeConfig.Colors.AgedPaper
	status.TextScaled = true
	status.Parent = gui
	_statusLabel = status

	-- 4x2 Board
	local board = Instance.new("Frame")
	board.Size = UDim2.new(0.68, 0, 0.48, 0)
	board.Position = UDim2.new(0.46, 0, 0.41, 0)
	board.AnchorPoint = Vector2.new(0.5, 0.5)
	board.BackgroundTransparency = 1
	board.Parent = gui

	table.clear(_enemySlots)
	table.clear(_playerSlots)

	for lane = 1, 4 do
		local xPos = 0.13 + (lane - 1) * 0.245

		local eSlot = Instance.new("Frame")
		eSlot.Name = "EnemyLane_" .. tostring(lane)
		eSlot.Size = UDim2.new(0.22, 0, 0.47, 0)
		eSlot.Position = UDim2.new(xPos, 0, 0.24, 0)
		eSlot.AnchorPoint = Vector2.new(0.5, 0.5)
		UIStyleUtil.StyleParchmentPanel(eSlot, ThemeConfig.Colors.BloodCrimson)
		eSlot.Parent = board
		table.insert(_enemySlots, eSlot)

		local pSlotBtn = Instance.new("TextButton")
		pSlotBtn.Name = "PlayerLane_" .. tostring(lane)
		pSlotBtn.Size = UDim2.new(0.22, 0, 0.47, 0)
		pSlotBtn.Position = UDim2.new(xPos, 0, 0.76, 0)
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

	-- Right side action controls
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

	-- Bottom Hand
	local handRow = Instance.new("Frame")
	handRow.Size = UDim2.new(0.92, 0, 0.29, 0)
	handRow.Position = UDim2.new(0.5, 0, 0.83, 0)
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

	-- Result Modal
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
			CombatController.Hide()
			_onExitCombat()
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
	applySnapshotToUI(snapshot)
	_gui.Enabled = true
end

function CombatController.Hide()
	if _gui then
		_gui.Enabled = false
	end
end

return CombatController
