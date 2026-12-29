--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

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
	baseRotation: number,
	phase: number,
}

type BoardCard3D = {
	part: Part,
	cardRoot: Frame,
	baseCFrame: CFrame,
}

local CombatController = {}

local _gui: ScreenGui? = nil
local _snapshot: CombatSnapshot? = nil
local _selectedCardUid: string? = nil
local _sacrificeMode = false
local _animating = false
local _boardBound = false

local _queueSlotParts: { BasePart } = {}
local _enemySlotParts: { BasePart } = {}
local _playerSlotParts: { BasePart } = {}

local _queueCards3D: { [number]: BoardCard3D? } = {}
local _enemyCards3D: { [number]: BoardCard3D? } = {}
local _playerCards3D: { [number]: BoardCard3D? } = {}

local _handVisuals: { HandCardVisual } = {}
local _floatConn: RBXScriptConnection? = nil
local _elapsed = 0

local _handRow: Frame? = nil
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

local function getRoom(): Instance?
	return Workspace:FindFirstChild("DarkOmensRoom")
end

local function setOpponentEyesVisible(visible: boolean)
	local room = getRoom()
	local oppEyes = if room then room:FindFirstChild("OpponentEyes3D") else nil
	if not oppEyes then
		return
	end
	for _, d in oppEyes:GetDescendants() do
		if d:IsA("BasePart") then
			d.Transparency = if visible then 0 else 1
		end
	end
end

local function sync3DLifeCandles(activeCandles: number, maxCandles: number)
	local room = getRoom()
	local lc = if room then room:FindFirstChild("LifeCandles3D") else nil
	if not lc then
		return
	end
	for i = 1, 3 do
		local cMod = lc:FindFirstChild(`LifeCandle_{i}`)
		if cMod then
			local existsForDifficulty = (i <= maxCandles)
			local isLit = (i <= activeCandles) and existsForDifficulty
			for _, d in cMod:GetDescendants() do
				if d:IsA("BasePart") then
					if d.Name == "Flame" then
						d.Transparency = if isLit then 0 else 1
					else
						d.Transparency = if existsForDifficulty then 0 else 1
					end
				elseif d:IsA("PointLight") then
					d.Enabled = isLit
				end
			end
		end
	end
end

-- Physically tilts the 3D Brass Balance Scale & updates hanging pans + golden tooth weights on the table!
local function update3DBalanceScale(balance: number)
	local room = getRoom()
	local scaleModel = if room then room:FindFirstChild("BalanceScale3D") else nil
	if not scaleModel then
		return
	end

	local beam = scaleModel:FindFirstChild("ScaleBeam") :: BasePart?
	if not beam then
		return
	end

	local clamped = math.clamp(balance, -5, 5)
	-- Positive balance = Player winning -> EnemyPan (left, -X) drops down with gold teeth!
	local tiltRad = math.rad(clamped * 3.8)
	local sx, sy, sz = -2.55, 3.50, -0.55
	local pivotCF = CFrame.new(sx, sy + 2.02, sz) * CFrame.Angles(0, math.rad(14), 0) * CFrame.Angles(0, 0, tiltRad)

	TweenService:Create(beam, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		CFrame = pivotCF,
	}):Play()

	local eyeBoss = scaleModel:FindFirstChild("BeamEyeBoss") :: BasePart?
	if eyeBoss then
		TweenService:Create(eyeBoss, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			CFrame = pivotCF * CFrame.new(0, 0, 0.04),
		}):Play()
	end
	local eyePupil = scaleModel:FindFirstChild("BeamEyePupil") :: BasePart?
	if eyePupil then
		TweenService:Create(eyePupil, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			CFrame = pivotCF * CFrame.new(0, 0, 0.08),
		}):Play()
	end

	for _, sgn in { -1, 1 } do
		for k = 1, 3 do
			local wing = scaleModel:FindFirstChild(`WingScroll_{sgn}_{k}`) :: BasePart?
			if wing then
				TweenService:Create(wing, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					CFrame = pivotCF * CFrame.new(sgn * (0.24 + k * 0.20), 0.07 - k * 0.015, 0) * CFrame.Angles(0, 0, math.rad(sgn * (22 - k * 5))),
				}):Play()
			end
		end
	end

	for _, sideInfo in { { name = "EnemyPan", xOff = -0.94, teethCount = math.max(0, clamped) }, { name = "PlayerPan", xOff = 0.94, teethCount = math.max(0, -clamped) } } do
		local panFolder = scaleModel:FindFirstChild(sideInfo.name)
		if panFolder then
			local hookWorld = (pivotCF * CFrame.new(sideInfo.xOff, 0, 0)).Position
			local dishPos = hookWorld + Vector3.new(0, -0.92, 0)
			local dish = panFolder:FindFirstChild("Dish") :: BasePart?
			if dish then
				TweenService:Create(dish, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					CFrame = CFrame.new(dishPos) * CFrame.Angles(0, 0, math.rad(90)),
				}):Play()
			end
			for c = 1, 3 do
				local ch = panFolder:FindFirstChild(`Chain_{c}`) :: BasePart?
				if ch then
					local cAng = math.rad(c * 120 + 30)
					local rimPt = dishPos + Vector3.new(math.cos(cAng) * 0.28, 0.02, math.sin(cAng) * 0.28)
					local mid = (hookWorld + rimPt) * 0.5
					TweenService:Create(ch, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
						CFrame = CFrame.lookAt(mid, hookWorld),
					}):Play()
				end
			end

			-- Physical golden teeth weights sitting on the pan!
			for _, oldT in panFolder:GetChildren() do
				if string.sub(oldT.Name, 1, 6) == "Tooth_" then
					oldT:Destroy()
				end
			end
			for t = 1, sideInfo.teethCount do
				local tAng = math.rad(t * 72)
				local tooth = Instance.new("Part")
				tooth.Name = `Tooth_{t}`
				tooth.Anchored = true
				tooth.CanCollide = false
				tooth.CanQuery = false
				tooth.Material = Enum.Material.Metal
				tooth.Color = Color3.fromRGB(242, 198, 78)
				tooth.Size = Vector3.new(0.09, 0.11, 0.09)
				tooth.CFrame = CFrame.new(dishPos + Vector3.new(math.cos(tAng) * 0.12, 0.08, math.sin(tAng) * 0.12))
				tooth.Parent = panFolder
			end
		end
	end
end

local function animate3DBellPress()
	local room = getRoom()
	local bell = if room then room:FindFirstChild("CombatBell3D") else nil
	local plunger = if bell then bell:FindFirstChild("BellPlunger") :: BasePart? else nil
	if not plunger then
		return
	end
	local orig = CFrame.new(-2.18, 3.50 + 0.64, 1.18)
	local down = TweenService:Create(plunger, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = orig * CFrame.new(0, -0.07, 0),
	})
	down:Play()
	down.Completed:Connect(function()
		TweenService:Create(plunger, TweenInfo.new(0.18, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out), {
			CFrame = orig,
		}):Play()
	end)
end

local function set3DSlotHighlight(slotPart: BasePart?, mode: "Normal" | "PlaceHover" | "SacrificeHover")
	if not slotPart then
		return
	end
	local sgui = slotPart:FindFirstChild("SlotArtGui") :: SurfaceGui?
	local border = if sgui then sgui:FindFirstChild("BorderFrame") :: Frame? else nil
	if not border then
		return
	end

	local col = if mode == "PlaceHover"
		then Color3.fromRGB(255, 214, 92)
		elseif mode == "SacrificeHover"
		then Color3.fromRGB(245, 48, 48)
		else Color3.fromRGB(224, 102, 26)

	border.BackgroundColor3 = col
	border.BackgroundTransparency = if mode == "Normal" then 1 else 0.78
	for _, ch in border:GetChildren() do
		if ch:IsA("Frame") then
			ch.BackgroundColor3 = col
		end
	end
end

local function clearAll3DBoardCards()
	local room = getRoom()
	local board = if room then room:FindFirstChild("CombatBoard3D") else nil
	local cardsFolder = if board then board:FindFirstChild("Cards3D") else nil
	if cardsFolder then
		cardsFolder:ClearAllChildren()
	end
	table.clear(_queueCards3D)
	table.clear(_enemyCards3D)
	table.clear(_playerCards3D)
end

local function render3DCardAtSlot(
	store: { [number]: BoardCard3D? },
	lane: number,
	slotPart: BasePart?,
	card: CardInstance?,
	isQueue: boolean
)
	local prev = store[lane]
	if prev and prev.part.Parent then
		prev.part:Destroy()
	end
	store[lane] = nil

	if not card or not slotPart then
		return
	end

	local room = getRoom()
	local board = if room then room:FindFirstChild("CombatBoard3D") else nil
	local cardsFolder = if board then board:FindFirstChild("Cards3D") else nil
	if not cardsFolder then
		return
	end

	local part = Instance.new("Part")
	part.Name = `Card3D_{card.name}_{lane}`
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CastShadow = true
	part.Material = Enum.Material.SmoothPlastic
	part.Color = if isQueue then Color3.fromRGB(145, 118, 86) else Color3.fromRGB(196, 162, 116)
	part.Transparency = if isQueue then 0.25 else 0
	part.Size = Vector3.new(1.24, 0.036, 0.96)
	local baseCF = slotPart.CFrame + Vector3.new(0, 0.032, 0)
	part.CFrame = baseCF
	part.Parent = cardsFolder

	local sgui = Instance.new("SurfaceGui")
	sgui.Name = "CardFaceGui"
	sgui.Face = Enum.NormalId.Top
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sgui.CanvasSize = Vector2.new(236, 316)
	sgui.LightInfluence = 0.06
	sgui.Brightness = 1.05
	sgui.Parent = part

	local v = CardView.Create(sgui, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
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
		v.root.BackgroundTransparency = 0.22
	end

	store[lane] = {
		part = part,
		cardRoot = v.root,
		baseCFrame = baseCF,
	}
end

local function animate3DCardFlyIn(card: CardInstance, slotPart: BasePart)
	local room = getRoom()
	local board = if room then room:FindFirstChild("CombatBoard3D") else nil
	local cardsFolder = if board then board:FindFirstChild("Cards3D") else nil
	if not cardsFolder then
		return
	end

	local startCF = CFrame.new(0.25, 4.65, 3.05) * CFrame.Angles(math.rad(-24), math.rad(-90), 0)
	local destCF = slotPart.CFrame + Vector3.new(0, 0.032, 0)

	local ghost = Instance.new("Part")
	ghost.Name = "FlyingCard3D"
	ghost.Anchored = true
	ghost.CanCollide = false
	ghost.CanQuery = false
	ghost.Material = Enum.Material.SmoothPlastic
	ghost.Color = Color3.fromRGB(196, 162, 116)
	ghost.Size = Vector3.new(1.24, 0.036, 0.96)
	ghost.CFrame = startCF
	ghost.Parent = cardsFolder

	local sgui = Instance.new("SurfaceGui")
	sgui.Face = Enum.NormalId.Top
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sgui.CanvasSize = Vector2.new(236, 316)
	sgui.LightInfluence = 0.06
	sgui.Parent = ghost

	local v = CardView.Create(sgui, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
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

	local tw = TweenService:Create(ghost, TweenInfo.new(0.22, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
		CFrame = destCF,
	})
	tw:Play()
	tw.Completed:Wait()
	ghost:Destroy()
	CameraController.Shake(0.04, 0.1)
end

local function animate3DSlotAttack(card3D: BoardCard3D?, worldDeltaZ: number, isDirect: boolean?)
	if not card3D or not card3D.part.Parent then
		return
	end
	local orig = card3D.baseCFrame
	local dz = if isDirect then worldDeltaZ * 1.45 else worldDeltaZ
	local lungeCF = orig + Vector3.new(0, 0.14, dz)

	local lunge = TweenService:Create(card3D.part, TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = lungeCF,
	})
	lunge:Play()
	lunge.Completed:Wait()

	local ret = TweenService:Create(card3D.part, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		CFrame = orig,
	})
	ret:Play()
	ret.Completed:Wait()
end

local function animate3DCardBurn(card3D: BoardCard3D?)
	if not card3D or not card3D.part.Parent then
		return
	end
	TweenService:Create(card3D.part, TweenInfo.new(0.32, Enum.EasingStyle.Quad), {
		Color = Color3.fromRGB(10, 8, 8),
		Size = Vector3.new(0.2, 0.02, 0.15),
		Transparency = 1,
	}):Play()
	CardView.AnimateBurnDeath(card3D.cardRoot)
	if card3D.part.Parent then
		card3D.part:Destroy()
	end
end

local function flashScreenDamage()
	if not _damageFlash then
		return
	end
	_damageFlash.BackgroundTransparency = 0.58
	TweenService:Create(
		_damageFlash,
		TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	):Play()
end

local function spawnScalePopup(text: string, color: Color3)
	if not _scaleLabel or not _scaleLabel.Parent then
		return
	end
	local popup = Instance.new("TextLabel")
	popup.Size = UDim2.new(1, 0, 0, 26)
	popup.Position = UDim2.new(0.5, 0, 1.15, 0)
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.BackgroundTransparency = 1
	popup.Font = ThemeConfig.Fonts.Title
	popup.Text = text
	popup.TextColor3 = color
	popup.TextStrokeTransparency = 0.2
	popup.TextScaled = true
	popup.ZIndex = 26
	popup.Parent = _scaleLabel.Parent

	local tw = TweenService:Create(
		popup,
		TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.new(0.5, 0, 2.0, 0), TextTransparency = 1, TextStrokeTransparency = 1 }
	)
	tw:Play()
	tw.Completed:Connect(function()
		if popup.Parent then popup:Destroy() end
	end)
end

local function updateBalanceVisual(balance: number)
	update3DBalanceScale(balance)
	if _scaleLabel then
		local prefix = if balance > 0 then "+" else ""
		_scaleLabel.Text = `⚖ {prefix}{balance} / 5`
		_scaleLabel.TextColor3 = if balance > 0
			then ThemeConfig.Colors.CandleAmber
			elseif balance < 0
			then ThemeConfig.Colors.BloodCrimson
			else ThemeConfig.Colors.BoneWhite
	end
end

local function applySnapshotToUI(snap: CombatSnapshot)
	_snapshot = snap

	updateBalanceVisual(snap.balance)

	local curCandles = snap.candles or 2
	local maxC = snap.maxCandles or curCandles
	sync3DLifeCandles(curCandles, maxC)

	if _resourceLabel then
		_resourceLabel.Text = `🩸 {snap.blood}   🦴 {snap.bones}   •   Turno {snap.turn}`
	end
	if _candlesLabel then
		local icons = string.rep("🕯", curCandles) .. string.rep("✕", math.max(0, maxC - curCandles))
		_candlesLabel.Text = `Velas: {icons}`
		_candlesLabel.TextColor3 = if curCandles <= 1 then ThemeConfig.Colors.BloodCrimson else ThemeConfig.Colors.CandleAmber
	end

	if _statusLabel then
		if snap.phase == "Draw" then
			_statusLabel.Text = "Compre 1 carta do monte ou pegue 1 Esquilo."
		elseif _sacrificeMode then
			_statusLabel.Text = "Sacrifício: Clique em uma criatura sua na mesa."
		elseif _selectedCardUid then
			_statusLabel.Text = "Clique em um espaço de pata iluminado na mesa para invocar."
		else
			_statusLabel.Text = "Escolha uma carta da mão ou toque o Sino na mesa."
		end
	end

	for lane = 1, 4 do
		render3DCardAtSlot(_queueCards3D, lane, _queueSlotParts[lane], getLaneCard(snap.enemyQueue, lane), true)
		render3DCardAtSlot(_enemyCards3D, lane, _enemySlotParts[lane], getLaneCard(snap.enemyLanes, lane), false)
		render3DCardAtSlot(_playerCards3D, lane, _playerSlotParts[lane], getLaneCard(snap.playerLanes, lane), false)
		set3DSlotHighlight(_playerSlotParts[lane], "Normal")
	end

	table.clear(_handVisuals)
	if _handRow then
		for _, ch in _handRow:GetChildren() do
			if ch:IsA("TextButton") and ch.Name == "HandCardWrapper" then
				ch:Destroy()
			end
		end

		local totalHand = #snap.hand
		local mid = (totalHand + 1) * 0.5

		for idx, card in snap.hand do
			local fanOffset = idx - mid
			local baseRot = math.clamp(fanOffset * 3.2, -11, 11)
			local archY = math.abs(fanOffset) * 5

			local wrapper = Instance.new("TextButton")
			wrapper.Name = "HandCardWrapper"
			wrapper.Size = UDim2.new(0, 128, 0, 176)
			wrapper.BackgroundTransparency = 1
			wrapper.Text = ""
			wrapper.AutoButtonColor = false
			wrapper.Parent = _handRow

			local v = CardView.Create(wrapper, UDim2.fromScale(1, 1), UDim2.new(0.5, 0, 0.5, archY), false)
			v.root.Rotation = baseRot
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
				basePosition = UDim2.new(0.5, 0, 0.5, archY),
				baseRotation = baseRot,
				phase = idx * 1.1,
			}
			table.insert(_handVisuals, visual)

			wrapper.MouseEnter:Connect(function()
				if _selectedCardUid ~= card.uid then
					TweenService:Create(
						v.root,
						TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ Position = UDim2.new(0.5, 0, 0.5, archY - 22), Rotation = baseRot * 0.35 }
					):Play()
				end
				AudioController.PlaySFX("Hover", 1.05 + idx * 0.03, 0.22)
			end)

			wrapper.MouseLeave:Connect(function()
				if _selectedCardUid ~= card.uid then
					TweenService:Create(
						v.root,
						TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ Position = visual.basePosition, Rotation = visual.baseRotation }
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
				else
					_selectedCardUid = card.uid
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
		_drawDeckBtn.Text = `MONTE ({snap.drawPileCount})`
	end
	if _drawSquirrelBtn then
		_drawSquirrelBtn.Visible = isDraw
	end
	if _sacrificeBtn then
		_sacrificeBtn.Visible = isAction
		_sacrificeBtn.Text = if _sacrificeMode then "CANCELAR" else "SACRIFICAR"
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
						then `Ataque direto (+{dmg} na balança)!`
						else `Sua criatura ataca ({dmg} de dano)!`
				end
				AudioController.PlaySFX("CardSelect", 1.08, 0.4)
				animate3DSlotAttack(_playerCards3D[ev.lane], -0.52, isDirect)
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
						_statusLabel.Text = "Turno do Oponente..."
					end
					task.wait(0.24)
				end
				AudioController.PlaySFX("CardSelect", 0.8, 0.45)
				animate3DSlotAttack(_enemyCards3D[ev.lane], 0.52, isDirect)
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
			local c3d = if ev.side == "Enemy" then _enemyCards3D[ev.lane] else _playerCards3D[ev.lane]
			if c3d and c3d.part.Parent then
				-- Physical 3D shudder on the wood table + red flash & HP fade on the card face!
				local orig = c3d.baseCFrame
				task.spawn(function()
					for _, dx in { -0.07, 0.07, -0.04, 0 } do
						if c3d.part.Parent then
							c3d.part.CFrame = orig + Vector3.new(dx, 0, 0)
						end
						task.wait(0.05)
					end
				end)
				CardView.AnimateTakeDamage(c3d.cardRoot, ev.amount or 0, ev.remainingHealth or 0)
				task.wait(0.1)
			end
		elseif (ev.kind == "Death" or ev.kind == "Sacrifice") and ev.lane then
			AudioController.PlaySFX("Cancel", 0.85, 0.35)
			local store = if ev.side == "Player" then _playerCards3D else _enemyCards3D
			local c3d = store[ev.lane]
			store[ev.lane] = nil
			if c3d then
				animate3DCardBurn(c3d)
			end
		elseif ev.kind == "Play" then
			AudioController.PlaySFX("Confirm", 1.0, 0.3)
			if ev.side == "Enemy" and ev.lane then
				local advancedCard = getLaneCard(nextSnap.enemyLanes, ev.lane)
				if advancedCard then
					render3DCardAtSlot(_queueCards3D, ev.lane, _queueSlotParts[ev.lane], nil, true)
					render3DCardAtSlot(_enemyCards3D, ev.lane, _enemySlotParts[ev.lane], advancedCard, false)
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

local function bind3DBoardInteractions(
	sacrificeFn: RemoteFunction,
	playFn: RemoteFunction,
	endTurnFn: RemoteFunction
)
	if _boardBound then
		return
	end
	local room = getRoom()
	local board = if room then room:FindFirstChild("CombatBoard3D") else nil
	if not board then
		return
	end
	_boardBound = true

	table.clear(_queueSlotParts)
	table.clear(_enemySlotParts)
	table.clear(_playerSlotParts)

	for lane = 1, 4 do
		local qPart = board:FindFirstChild(`EnemyQueue_{lane}`) :: BasePart?
		local ePart = board:FindFirstChild(`EnemyLane_{lane}`) :: BasePart?
		local pPart = board:FindFirstChild(`PlayerLane_{lane}`) :: BasePart?
		if qPart then _queueSlotParts[lane] = qPart end
		if ePart then _enemySlotParts[lane] = ePart end
		if pPart then
			_playerSlotParts[lane] = pPart
			local cd = pPart:FindFirstChild("SlotClick") :: ClickDetector?
			if cd then
				cd.MouseHoverEnter:Connect(function()
					if not _gui or not _gui.Enabled or not _snapshot or _snapshot.phase ~= "Action" then
						return
					end
					local laneCard = getLaneCard(_snapshot.playerLanes, lane)
					if _selectedCardUid and not _sacrificeMode and laneCard == nil then
						set3DSlotHighlight(pPart, "PlaceHover")
					elseif _sacrificeMode and laneCard ~= nil then
						set3DSlotHighlight(pPart, "SacrificeHover")
					end
				end)

				cd.MouseHoverLeave:Connect(function()
					set3DSlotHighlight(pPart, "Normal")
				end)

				cd.MouseClick:Connect(function()
					if not _gui or not _gui.Enabled or _animating or not _snapshot or _snapshot.phase ~= "Action" then
						return
					end
					if _sacrificeMode then
						local victim3D = _playerCards3D[lane]
						local res = sacrificeFn:InvokeServer(lane)
						_sacrificeMode = false
						if res and res.ok and res.snapshot then
							_animating = true
							AudioController.PlaySFX("Cancel", 0.9, 0.4)
							_playerCards3D[lane] = nil
							if victim3D then
								animate3DCardBurn(victim3D)
							end
							applySnapshotToUI(res.snapshot)
							_animating = false
						else
							AudioController.PlaySFX("Cancel", 0.85, 0.3)
							if _snapshot then applySnapshotToUI(_snapshot) end
						end
					elseif _selectedCardUid then
						local uid = _selectedCardUid
						local chosenCard: CardInstance? = nil
						for _, c in _snapshot.hand do
							if c.uid == uid then
								chosenCard = c
								break
							end
						end
						_selectedCardUid = nil
						local res = playFn:InvokeServer(uid, lane)
						if res and res.ok and res.snapshot then
							_animating = true
							if chosenCard then
								animate3DCardFlyIn(chosenCard, pPart)
							end
							AudioController.PlaySFX("Confirm", 1.0, 0.4)
							if #res.snapshot.events > 1 then
								render3DCardAtSlot(_playerCards3D, lane, pPart, chosenCard, false)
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
		end
	end

	-- Bind Physical 3D Combat Bell on the left of the table!
	local bell = if room then room:FindFirstChild("CombatBell3D") else nil
	if bell then
		local function triggerBellEndTurn()
			if not _gui or not _gui.Enabled or _animating or not _snapshot or _snapshot.phase ~= "Action" then
				return
			end
			_selectedCardUid = nil
			_sacrificeMode = false
			animate3DBellPress()
			AudioController.PlaySFX("Confirm", 0.85, 0.45)
			local res = endTurnFn:InvokeServer()
			if res and res.ok and res.snapshot then
				task.spawn(function()
					playTurnResolutionSequence(res.snapshot)
				end)
			end
		end

		for _, d in bell:GetDescendants() do
			if d:IsA("ClickDetector") and d.Name == "BellClick" then
				d.MouseClick:Connect(triggerBellEndTurn)
			end
		end
	end
end

function CombatController.Init(callbacks: { onExit: (won: boolean) -> () })
	_onExitCombat = callbacks.onExit

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensCombatGui", 12, false)
	gui.Enabled = false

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

	bind3DBoardInteractions(sacrificeFn, playFn, endTurnFn)

	-- Minimal, non-intrusive top-left/right whispers so the center 3D table stays 100% unobstructed like Image 1!
	local hudStrip = Instance.new("Frame")
	hudStrip.Size = UDim2.new(0.96, 0, 0, 32)
	hudStrip.Position = UDim2.new(0.5, 0, 0.015, 0)
	hudStrip.AnchorPoint = Vector2.new(0.5, 0)
	hudStrip.BackgroundTransparency = 1
	hudStrip.Parent = gui

	local resLabel = Instance.new("TextLabel")
	resLabel.Size = UDim2.new(0.36, 0, 1, 0)
	resLabel.Position = UDim2.new(0.01, 0, 0, 0)
	resLabel.BackgroundTransparency = 1
	resLabel.Font = ThemeConfig.Fonts.Mono
	resLabel.TextXAlignment = Enum.TextXAlignment.Left
	resLabel.TextColor3 = ThemeConfig.Colors.AgedPaper
	resLabel.TextStrokeTransparency = 0.35
	resLabel.TextScaled = true
	resLabel.Parent = hudStrip
	_resourceLabel = resLabel

	local candlesLabel = Instance.new("TextLabel")
	candlesLabel.Name = "CandlesLabel"
	candlesLabel.Size = UDim2.new(0.22, 0, 1, 0)
	candlesLabel.Position = UDim2.new(0.39, 0, 0, 0)
	candlesLabel.BackgroundTransparency = 1
	candlesLabel.Font = ThemeConfig.Fonts.Title
	candlesLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
	candlesLabel.TextStrokeTransparency = 0.35
	candlesLabel.TextScaled = true
	candlesLabel.Text = "Velas: 🕯🕯"
	candlesLabel.Parent = hudStrip
	_candlesLabel = candlesLabel

	local scaleHolder = Instance.new("Frame")
	scaleHolder.Size = UDim2.new(0.26, 0, 1, 0)
	scaleHolder.Position = UDim2.new(0.86, 0, 0.5, 0)
	scaleHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	scaleHolder.BackgroundTransparency = 1
	scaleHolder.Parent = hudStrip

	local sLabel = Instance.new("TextLabel")
	sLabel.Size = UDim2.fromScale(1, 1)
	sLabel.BackgroundTransparency = 1
	sLabel.Font = ThemeConfig.Fonts.Title
	sLabel.TextXAlignment = Enum.TextXAlignment.Right
	sLabel.TextColor3 = ThemeConfig.Colors.BoneWhite
	sLabel.TextStrokeTransparency = 0.35
	sLabel.TextScaled = true
	sLabel.Parent = scaleHolder
	_scaleLabel = sLabel

	local status = Instance.new("TextLabel")
	status.Size = UDim2.new(0.7, 0, 0, 20)
	status.Position = UDim2.new(0.5, 0, 0.06, 0)
	status.AnchorPoint = Vector2.new(0.5, 0)
	status.BackgroundTransparency = 1
	status.Font = ThemeConfig.Fonts.Body
	status.TextColor3 = ThemeConfig.Colors.MutedAsh
	status.TextStrokeTransparency = 0.45
	status.TextScaled = true
	status.Parent = gui
	_statusLabel = status

	-- Compact edge action buttons on far bottom-right so mobile/mouse always have deck/squirrel/sacrifice/bell access
	local controls = Instance.new("Frame")
	controls.Size = UDim2.new(0.14, 0, 0.34, 0)
	controls.Position = UDim2.new(0.92, 0, 0.78, 0)
	controls.AnchorPoint = Vector2.new(0.5, 0.5)
	controls.BackgroundTransparency = 1
	controls.Parent = gui

	_drawDeckBtn = UIStyleUtil.CreateActionButton(controls, "MONTE", UDim2.new(1, 0, 0, 38), UDim2.new(0.5, 0, 0.24, 0), {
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

	_drawSquirrelBtn = UIStyleUtil.CreateActionButton(controls, "ESQUILO", UDim2.new(1, 0, 0, 38), UDim2.new(0.5, 0, 0.58, 0), {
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

	_sacrificeBtn = UIStyleUtil.CreateActionButton(controls, "SACRIFICAR", UDim2.new(1, 0, 0, 36), UDim2.new(0.5, 0, 0.35, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 0.95, 0.25) end,
		onClick = function()
			if _animating then return end
			_selectedCardUid = nil
			_sacrificeMode = not _sacrificeMode
			if _snapshot then applySnapshotToUI(_snapshot) end
		end,
	})

	_endTurnBtn = UIStyleUtil.CreateActionButton(controls, "🔔 SINO", UDim2.new(1, 0, 0, 40), UDim2.new(0.5, 0, 0.72, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 1.05, 0.25) end,
		onClick = function()
			if _animating then return end
			_selectedCardUid = nil
			_sacrificeMode = false
			animate3DBellPress()
			local res = endTurnFn:InvokeServer()
			if res and res.ok and res.snapshot then
				task.spawn(function()
					playTurnResolutionSequence(res.snapshot)
				end)
			end
		end,
	})

	-- Foreground Held Hand of Cards (fanned at bottom center like Image 1!)
	local handRow = Instance.new("Frame")
	handRow.Size = UDim2.new(0.72, 0, 0.25, 0)
	handRow.Position = UDim2.new(0.48, 0, 0.89, 0)
	handRow.AnchorPoint = Vector2.new(0.5, 0.5)
	handRow.BackgroundTransparency = 1
	handRow.Parent = gui
	_handRow = handRow

	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, -14) -- Slight card overlap like held cards in Image 1!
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
	local sacrificeFn = RemoteRegistry.GetFunction("SacrificeLane")
	local playFn = RemoteRegistry.GetFunction("PlayCard")
	local endTurnFn = RemoteRegistry.GetFunction("EndTurn")
	bind3DBoardInteractions(sacrificeFn, playFn, endTurnFn)

	_selectedCardUid = nil
	_sacrificeMode = false
	_animating = false
	CameraController.SetMode("TableCombat")
	applySnapshotToUI(snapshot)
	_gui.Enabled = true

	if snapshot.isBoss and snapshot.bossSinId then
		setOpponentEyesVisible(false)
		BossVisualController.Show(snapshot.bossSinId)
		local bDef = BossConfig.Get(snapshot.bossSinId)
		if bDef then
			task.spawn(function()
				DialogueController.PlaySequence(bDef.name, bDef.color, bDef.introLines)
			end)
		end
	else
		BossVisualController.Hide()
		setOpponentEyesVisible(true)
	end

	if not _floatConn then
		_floatConn = RunService.RenderStepped:Connect(function(dt: number)
			_elapsed += dt
			for _, hv in _handVisuals do
				if _selectedCardUid == hv.uid and hv.cardRoot.Parent then
					local bobY = -28 + math.sin(_elapsed * 4.2 + hv.phase) * 5
					local rot = math.sin(_elapsed * 2.8 + hv.phase) * 2.0
					hv.cardRoot.Position = UDim2.new(0.5, 0, 0.5, bobY)
					hv.cardRoot.Rotation = rot
				end
			end

			-- Subtle eerie idle sway on the opponent's eyes peering from the darkness (Image 1!)
			local room = getRoom()
			local oppEyes = if room then room:FindFirstChild("OpponentEyes3D") else nil
			if oppEyes then
				local swayX = math.sin(_elapsed * 1.1) * 0.04
				local swayY = math.cos(_elapsed * 1.7) * 0.025
				for idx, xOff in { -0.21, 0.21 } do
					local sc = oppEyes:FindFirstChild(`EyeSclera_{idx}`) :: BasePart?
					local pu = oppEyes:FindFirstChild(`EyePupil_{idx}`) :: BasePart?
					if sc then
						sc.CFrame = CFrame.new(0.45 + xOff + swayX, 5.38 + swayY, -3.55)
					end
					if pu then
						pu.CFrame = CFrame.new(0.45 + xOff + swayX * 1.35, 5.37 + swayY * 1.2, -3.48)
					end
				end
			end
		end)
	end
end

function CombatController.Hide()
	BossVisualController.Hide()
	setOpponentEyesVisible(false)
	clearAll3DBoardCards()
	if _gui then
		_gui.Enabled = false
	end
	if _floatConn then
		_floatConn:Disconnect()
		_floatConn = nil
	end
end

return CombatController
