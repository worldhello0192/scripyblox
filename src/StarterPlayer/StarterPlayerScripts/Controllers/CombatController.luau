--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BossConfig = require(ReplicatedStorage.Shared.Configs.BossConfig)
local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local BossVisualController = require(script.Parent.BossVisualController)
local CameraController = require(script.Parent.CameraController)
local CardView = require(script.Parent.CardView)
local DialogueController = require(script.Parent.DialogueController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type CardInstance = GameTypes.CardInstance
type CombatSnapshot = GameTypes.CombatSnapshot

type HandCardVisual = {
	uid: string,
	cardRoot: Frame,
	wrapper: TextButton,
	basePosition: UDim2,
	phase: number,
}

local CombatController = {}

local _gui: ScreenGui? = nil
local _snapshot: CombatSnapshot? = nil
local _selectedCardUid: string? = nil
local _selectedCardStartPos: Vector2? = nil
local _sacrificeMode = false
local _animating = false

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
local _candlesLabel: TextLabel? = nil
local _statusLabel: TextLabel? = nil
local _damageFlash: Frame? = nil
local _drawDeckBtn: TextButton? = nil
local _drawSquirrelBtn: TextButton? = nil
local _sacrificeBtn: TextButton? = nil
local _endTurnBtn: TextButton? = nil
local _resultModal: Frame? = nil
local _resultLabel: TextLabel? = nil
local _onExitCombat: (boolean) -> ()

local function getLaneCard(map: { [any]: CardInstance? }?, lane: number): CardInstance?
	if not map then
		return nil
	end
	return map[tostring(lane)] or map[lane]
end

local function flashScreenDamage()
	if not _damageFlash then
		return
	end
	_damageFlash.BackgroundTransparency = 0.55
	TweenService:Create(
		_damageFlash,
		TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	):Play()
end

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

local function animateCardTravelToSlot(card: CardInstance, fromScreenPos: Vector2, targetSlot: Frame)
	if not _gui then
		return
	end
	local destCenter = targetSlot.AbsolutePosition + targetSlot.AbsoluteSize * 0.5
	local ghost = CardView.Create(_gui, UDim2.fromOffset(118, 162), UDim2.fromOffset(fromScreenPos.X, fromScreenPos.Y), false)
	ghost.setData({
		name = card.name,
		species = card.species,
		illustrationId = card.illustrationId,
		attack = card.attack,
		health = card.currentHealth,
		cost = card.cost,
		resourceType = card.resourceType,
		sigils = card.sigils,
	})
	ghost.root.ZIndex = 25

	local tw = TweenService:Create(
		ghost.root,
		TweenInfo.new(0.24, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
		{
			Position = UDim2.fromOffset(destCenter.X, destCenter.Y),
			Size = UDim2.fromOffset(targetSlot.AbsoluteSize.X * 0.9, targetSlot.AbsoluteSize.Y * 0.9),
		}
	)
	tw:Play()
	tw.Completed:Wait()
	ghost.root:Destroy()
	CameraController.Shake(0.04, 0.1)
end

local function spawnScalePopup(text: string, color: Color3)
	if not _scaleLabel or not _scaleLabel.Parent then
		return
	end
	local popup = Instance.new("TextLabel")
	popup.Size = UDim2.new(1, 0, 0, 24)
	popup.Position = UDim2.new(0.5, 0, 1.05, 0)
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.BackgroundTransparency = 1
	popup.Font = ThemeConfig.Fonts.Title
	popup.Text = text
	popup.TextColor3 = color
	popup.TextStrokeTransparency = 0.25
	popup.TextScaled = true
	popup.ZIndex = 26
	popup.Parent = _scaleLabel.Parent

	local tw = TweenService:Create(
		popup,
		TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.new(0.5, 0, 1.85, 0), TextTransparency = 1, TextStrokeTransparency = 1 }
	)
	tw:Play()
	tw.Completed:Connect(function()
		if popup.Parent then popup:Destroy() end
	end)
end

local function updateBalanceVisual(balance: number)
	if _scaleBeam then
		local clamped = math.clamp(balance, -5, 5)
		local targetRot = -clamped * 4.5
		TweenService:Create(
			_scaleBeam,
			TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Rotation = targetRot }
		):Play()
	end
	if _scaleLabel then
		local prefix = if balance > 0 then "+" else ""
		_scaleLabel.Text = `Balança: {prefix}{balance} / ±5`
		_scaleLabel.TextColor3 = if balance > 0
			then ThemeConfig.Colors.CandleAmber
			elseif balance < 0
			then ThemeConfig.Colors.BloodCrimson
			else ThemeConfig.Colors.BoneWhite
	end
end

local function animateSlotAttack(slot: Frame, dirY: number, isDirect: boolean?)
	local cardFrame = slot:FindFirstChild("CardFrame")
	if not (cardFrame and cardFrame:IsA("Frame")) then
		return
	end
	local orig = cardFrame.Position
	local lungeDist = if isDirect then math.round(dirY * 1.45) else dirY
	local lunge = TweenService:Create(
		cardFrame,
		TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.new(orig.X.Scale, orig.X.Offset, orig.Y.Scale, orig.Y.Offset + lungeDist) }
	)
	lunge:Play()
	lunge.Completed:Wait()
	local ret = TweenService:Create(
		cardFrame,
		TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Position = orig }
	)
	ret:Play()
	ret.Completed:Wait()
end

local function applySnapshotToUI(snap: CombatSnapshot)
	_snapshot = snap

	updateBalanceVisual(snap.balance)

	if _resourceLabel then
		_resourceLabel.Text = `🩸 Sangue: {snap.blood}   |   🦴 Ossos: {snap.bones}   |   Turno {snap.turn}`
	end

	if _candlesLabel then
		local curCandles = snap.candles or 2
		local maxC = snap.maxCandles or curCandles
		local icons = string.rep("🕯", curCandles) .. string.rep("✕", math.max(0, maxC - curCandles))
		_candlesLabel.Text = `Velas: {icons} ({curCandles}/{maxC})`
		_candlesLabel.TextColor3 = if curCandles <= 1 then ThemeConfig.Colors.BloodCrimson else ThemeConfig.Colors.CandleAmber
	end

	if _statusLabel then
		if snap.phase == "Draw" then
			_statusLabel.Text = "Fase de Compra: Compre 1 carta do monte ou pegue 1 Esquilo."
		elseif _sacrificeMode then
			_statusLabel.Text = "Modo Sacrifício: Clique em uma criatura aliada no tabuleiro."
		elseif _selectedCardUid then
			_statusLabel.Text = "Carta preparada! Passe o mouse e clique em uma coluna vazia do seu lado."
		else
			_statusLabel.Text = "Passe o mouse nas cartas, clique para preparar ou toque o sino."
		end
	end

	for lane = 1, 4 do
		renderCardInSlot(_queueSlots[lane], getLaneCard(snap.enemyQueue, lane), true)
		renderCardInSlot(_enemySlots[lane], getLaneCard(snap.enemyLanes, lane), false)
		renderCardInSlot(_playerSlots[lane], getLaneCard(snap.playerLanes, lane), false)

		local pSlot = _playerSlots[lane]
		local pStroke = pSlot:FindFirstChildOfClass("UIStroke")
		if pStroke then
			pStroke.Color = ThemeConfig.Colors.AgedPaperDark
			pStroke.Thickness = 1.5
		end
		pSlot.BackgroundColor3 = ThemeConfig.Colors.Obsidian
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
				wrapper = wrapper,
				basePosition = UDim2.fromScale(0.5, 0.5),
				phase = idx * 1.1,
			}
			table.insert(_handVisuals, visual)

			wrapper.MouseEnter:Connect(function()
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
				if _selectedCardUid ~= card.uid then
					TweenService:Create(
						v.root,
						TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ Position = visual.basePosition, Rotation = 0 }
					):Play()
				end
			end)

			wrapper.Activated:Connect(function()
				if _animating or not _snapshot or _snapshot.phase ~= "Action" then
					return
				end
				_sacrificeMode = false
				if _selectedCardUid == card.uid then
					_selectedCardUid = nil
					_selectedCardStartPos = nil
				else
					_selectedCardUid = card.uid
					_selectedCardStartPos = wrapper.AbsolutePosition + wrapper.AbsoluteSize * 0.5
					if card.resourceType == "Blood" and _snapshot.blood < card.cost then
						local hasAlly = false
						for l = 1, 4 do
							if getLaneCard(_snapshot.playerLanes, l) ~= nil then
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

	if _resultModal and _resultLabel then
		if snap.phase == "Victory" then
			_resultLabel.Text = "VITÓRIA!\nA balança pendeu ao seu favor."
			_resultLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
			_resultModal.Visible = true
		elseif snap.phase == "Defeat" then
			local curCandles = snap.candles or 1
			if curCandles > 1 then
				_resultLabel.Text = `VELA APAGADA!\nVocê perdeu 1 vela (restam {curCandles - 1}), mas o ritual continua.`
				_resultLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
			else
				_resultLabel.Text = "TODAS AS VELAS SE APAGARAM...\nAs sombras reclamaram a mesa."
				_resultLabel.TextColor3 = ThemeConfig.Colors.BloodCrimson
			end
			_resultModal.Visible = true
		else
			_resultModal.Visible = false
		end
	end
end

local function playTurnResolutionSequence(nextSnap: CombatSnapshot)
	local prevBossPhase = if _snapshot then (_snapshot.bossPhase or 1) else 1
	local shownBalance = if _snapshot then _snapshot.balance else 0
	local shownEnemyPhaseBanner = false
	_animating = true

	for _, ev in nextSnap.events do
		if ev.kind == "Attack" and ev.lane then
			local isDirect = (ev.targetKind == "Direct")
			local dmg = ev.amount or 0

			if ev.side == "Player" then
				if _statusLabel then
					_statusLabel.Text = if isDirect
						then `Ataque direto no oponente (+{dmg} na balança)!`
						else `Sua carta ataca a criatura inimiga ({dmg} de dano)!`
				end
				AudioController.PlaySFX("CardSelect", 1.08, 0.4)
				animateSlotAttack(_playerSlots[ev.lane], -28, isDirect)
				if isDirect and dmg > 0 then
					shownBalance += dmg
					updateBalanceVisual(shownBalance)
					spawnScalePopup(`+{dmg} Balança!`, ThemeConfig.Colors.CandleAmber)
					CameraController.Shake(0.05, 0.14)
					task.wait(0.18)
				end
			else
				if not shownEnemyPhaseBanner then
					shownEnemyPhaseBanner = true
					if _statusLabel then
						_statusLabel.Text = "Turno do Oponente — Prepare-se!"
					end
					task.wait(0.24)
				end
				AudioController.PlaySFX("CardSelect", 0.8, 0.45)
				animateSlotAttack(_enemySlots[ev.lane], 28, isDirect)
				if isDirect and dmg > 0 then
					shownBalance -= dmg
					updateBalanceVisual(shownBalance)
					spawnScalePopup(`-{dmg} Balança!`, ThemeConfig.Colors.BloodCrimson)
					CameraController.Shake(0.09, 0.2)
					flashScreenDamage()
					task.wait(0.18)
				end
			end
		elseif ev.kind == "Damage" and ev.lane then
			local slot = if ev.side == "Enemy" then _enemySlots[ev.lane] else _playerSlots[ev.lane]
			local cardFrame = if slot then slot:FindFirstChild("CardFrame") else nil
			if cardFrame and cardFrame:IsA("Frame") then
				CardView.AnimateTakeDamage(cardFrame, ev.amount or 0, ev.remainingHealth or 0)
				task.wait(0.1)
			end
		elseif (ev.kind == "Death" or ev.kind == "Sacrifice") and ev.lane then
			AudioController.PlaySFX("Cancel", 0.85, 0.35)
			local slot = if ev.side == "Player" then _playerSlots[ev.lane] else _enemySlots[ev.lane]
			local cardFrame = if slot then slot:FindFirstChild("CardFrame") else nil
			if cardFrame and cardFrame:IsA("Frame") then
				CardView.AnimateBurnDeath(cardFrame)
			end
		elseif ev.kind == "Play" then
			AudioController.PlaySFX("Confirm", 1.0, 0.3)
			if ev.side == "Enemy" and ev.lane then
				local advancedCard = getLaneCard(nextSnap.enemyLanes, ev.lane)
				if advancedCard then
					renderCardInSlot(_queueSlots[ev.lane], nil, true)
					renderCardInSlot(_enemySlots[ev.lane], advancedCard, false)
					task.wait(0.12)
				end
			end
		end
	end
	applySnapshotToUI(nextSnap)

	if nextSnap.isBoss and nextSnap.bossSinId and (nextSnap.bossPhase or 1) > prevBossPhase then
		BossVisualController.TriggerPhase2()
		local bDef = BossConfig.Get(nextSnap.bossSinId)
		if bDef then
			DialogueController.PlaySequence(bDef.name, bDef.color, bDef.phase2Lines)
		end
	end

	_animating = false
end

function CombatController.Init(callbacks: { onExit: (won: boolean) -> () })
	_onExitCombat = callbacks.onExit

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensCombatGui", 12, false)
	gui.Enabled = false

	-- Screen-edge damage vignette flash
	local dmgFlash = Instance.new("Frame")
	dmgFlash.Name = "DamageFlash"
	dmgFlash.Size = UDim2.fromScale(1, 1)
	dmgFlash.BackgroundColor3 = ThemeConfig.Colors.BloodCrimson
	dmgFlash.BackgroundTransparency = 1
	dmgFlash.BorderSizePixel = 0
	dmgFlash.ZIndex = 40
	dmgFlash.Parent = gui
	_damageFlash = dmgFlash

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
	resLabel.Size = UDim2.new(0.4, 0, 1, 0)
	resLabel.Position = UDim2.new(0.02, 0, 0, 0)
	resLabel.BackgroundTransparency = 1
	resLabel.Font = ThemeConfig.Fonts.Mono
	resLabel.TextXAlignment = Enum.TextXAlignment.Left
	resLabel.TextColor3 = ThemeConfig.Colors.BoneWhite
	resLabel.TextScaled = true
	resLabel.Parent = topBar
	_resourceLabel = resLabel

	local candlesLabel = Instance.new("TextLabel")
	candlesLabel.Name = "CandlesLabel"
	candlesLabel.Size = UDim2.new(0.2, 0, 1, 0)
	candlesLabel.Position = UDim2.new(0.44, 0, 0, 0)
	candlesLabel.BackgroundTransparency = 1
	candlesLabel.Font = ThemeConfig.Fonts.Title
	candlesLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
	candlesLabel.TextScaled = true
	candlesLabel.Text = "Velas: 🕯🕯"
	candlesLabel.Parent = topBar
	_candlesLabel = candlesLabel

	local scaleHolder = Instance.new("Frame")
	scaleHolder.Size = UDim2.new(0.3, 0, 0.85, 0)
	scaleHolder.Position = UDim2.new(0.81, 0, 0.5, 0)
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

		local pStroke = pSlotBtn:FindFirstChildOfClass("UIStroke")

		pSlotBtn.MouseEnter:Connect(function()
			if not _snapshot or _snapshot.phase ~= "Action" then
				return
			end
			local laneCard = getLaneCard(_snapshot.playerLanes, lane)
			if _selectedCardUid and not _sacrificeMode and laneCard == nil then
				TweenService:Create(pSlotBtn, TweenInfo.new(0.12), { BackgroundColor3 = ThemeConfig.Colors.WarmWood }):Play()
				if pStroke then
					TweenService:Create(pStroke, TweenInfo.new(0.12), { Color = ThemeConfig.Colors.CandleAmber, Thickness = 3 }):Play()
				end
			elseif _sacrificeMode and laneCard ~= nil then
				TweenService:Create(pSlotBtn, TweenInfo.new(0.12), { BackgroundColor3 = ThemeConfig.Colors.BloodCrimson }):Play()
				if pStroke then
					TweenService:Create(pStroke, TweenInfo.new(0.12), { Color = ThemeConfig.Colors.BoneWhite, Thickness = 3 }):Play()
				end
			end
		end)

		pSlotBtn.MouseLeave:Connect(function()
			TweenService:Create(pSlotBtn, TweenInfo.new(0.12), { BackgroundColor3 = ThemeConfig.Colors.Obsidian }):Play()
			if pStroke then
				TweenService:Create(pStroke, TweenInfo.new(0.12), { Color = ThemeConfig.Colors.AgedPaperDark, Thickness = 1.5 }):Play()
			end
		end)

		pSlotBtn.Activated:Connect(function()
			if _animating or not _snapshot or _snapshot.phase ~= "Action" then
				return
			end
			if _sacrificeMode then
				local pSlot = _playerSlots[lane]
				local victimFrame = if pSlot then pSlot:FindFirstChild("CardFrame") else nil
				local res = sacrificeFn:InvokeServer(lane)
				_sacrificeMode = false
				if res and res.ok and res.snapshot then
					_animating = true
					AudioController.PlaySFX("Cancel", 0.9, 0.4)
					if victimFrame and victimFrame:IsA("Frame") then
						CardView.AnimateBurnDeath(victimFrame)
					end
					applySnapshotToUI(res.snapshot)
					_animating = false
				else
					AudioController.PlaySFX("Cancel", 0.85, 0.3)
					if _snapshot then applySnapshotToUI(_snapshot) end
				end
			elseif _selectedCardUid then
				local uid = _selectedCardUid
				local startPos = _selectedCardStartPos
				local chosenCard: CardInstance? = nil
				for _, c in _snapshot.hand do
					if c.uid == uid then
						chosenCard = c
						break
					end
				end

				_selectedCardUid = nil
				_selectedCardStartPos = nil
				local res = playFn:InvokeServer(uid, lane)
				if res and res.ok and res.snapshot then
					_animating = true
					if chosenCard and startPos then
						animateCardTravelToSlot(chosenCard, startPos, pSlotBtn :: any)
					end
					AudioController.PlaySFX("Confirm", 1.0, 0.4)
					if #res.snapshot.events > 1 then
						renderCardInSlot(pSlotBtn :: any, chosenCard, false)
						playTurnResolutionSequence(res.snapshot)
					else
						applySnapshotToUI(res.snapshot)
					end
					_animating = false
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
			if _animating then return end
			local res = drawFn:InvokeServer("Deck")
			if res and res.ok and res.snapshot then
				AudioController.PlaySFX("Confirm", 1.05, 0.3)
				applySnapshotToUI(res.snapshot)
			end
		end,
	})

	_drawSquirrelBtn = UIStyleUtil.CreateActionButton(controls, "ESQUILO", UDim2.new(1, 0, 0, 44), UDim2.new(0.5, 0, 0.5, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 1.0, 0.25) end,
		onClick = function()
			if _animating then return end
			local res = drawFn:InvokeServer("Squirrel")
			if res and res.ok and res.snapshot then
				AudioController.PlaySFX("Confirm", 1.05, 0.3)
				applySnapshotToUI(res.snapshot)
			end
		end,
	})

	_sacrificeBtn = UIStyleUtil.CreateActionButton(controls, "SACRIFICAR", UDim2.new(1, 0, 0, 44), UDim2.new(0.5, 0, 0.32, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 0.95, 0.25) end,
		onClick = function()
			if _animating then return end
			_selectedCardUid = nil
			_sacrificeMode = not _sacrificeMode
			if _snapshot then applySnapshotToUI(_snapshot) end
		end,
	})

	_endTurnBtn = UIStyleUtil.CreateActionButton(controls, "TOCAR SINO", UDim2.new(1, 0, 0, 48), UDim2.new(0.5, 0, 0.72, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 1.05, 0.25) end,
		onClick = function()
			if _animating then return end
			_selectedCardUid = nil
			_sacrificeMode = false
			local res = endTurnFn:InvokeServer()
			if res and res.ok and res.snapshot then
				task.spawn(function()
					playTurnResolutionSequence(res.snapshot)
				end)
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
	_selectedCardStartPos = nil
	_sacrificeMode = false
	_animating = false
	CameraController.SetMode("TableCombat")
	applySnapshotToUI(snapshot)
	_gui.Enabled = true

	if snapshot.isBoss and snapshot.bossSinId then
		BossVisualController.Show(snapshot.bossSinId)
		local bDef = BossConfig.Get(snapshot.bossSinId)
		if bDef then
			task.spawn(function()
				DialogueController.PlaySequence(bDef.name, bDef.color, bDef.introLines)
			end)
		end
	else
		BossVisualController.Hide()
	end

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
			-- Gentle idle breathing on board cards when not mid-lunge
			if not _animating then
				for lane = 1, 4 do
					local pCard = _playerSlots[lane]:FindFirstChild("CardFrame")
					if pCard and pCard:IsA("Frame") then
						pCard.Position = UDim2.new(0.5, 0, 0.5, math.sin(_elapsed * 2.4 + lane) * 2)
					end
					local eCard = _enemySlots[lane]:FindFirstChild("CardFrame")
					if eCard and eCard:IsA("Frame") then
						eCard.Position = UDim2.new(0.5, 0, 0.5, math.sin(_elapsed * 2.4 + lane + 1.5) * 2)
					end
				end
			end
		end)
	end
end

function CombatController.Hide()
	BossVisualController.Hide()
	CameraController.SetMode("TableCombat")
	if _gui then
		_gui.Enabled = false
	end
	if _floatConn then
		_floatConn:Disconnect()
		_floatConn = nil
	end
end

return CombatController
