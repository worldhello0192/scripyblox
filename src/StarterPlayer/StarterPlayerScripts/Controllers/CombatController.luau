--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BossConfig = require(ReplicatedStorage.Shared.Configs.BossConfig)
local SigilConfig = require(ReplicatedStorage.Shared.Configs.SigilConfig)
local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local AmbushSceneryController = require(script.Parent.AmbushSceneryController)
local BossVisualController = require(script.Parent.BossVisualController)
local CameraController = require(script.Parent.CameraController)
local CardView = require(script.Parent.CardView)
local DesertSceneryController = require(script.Parent.DesertSceneryController)
local DialogueController = require(script.Parent.DialogueController)
local GamepadController = require(script.Parent.GamepadController)
local GreedSceneryController = require(script.Parent.GreedSceneryController)
local SeloJournalController = require(script.Parent.SeloJournalController)
local SlothSceneryController = require(script.Parent.SlothSceneryController)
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
	rareGlow: Frame?,
}

local function isRareCard(card: CardInstance): boolean
	return card.rarity == "Rare" or card.race == "Rara" or (card.race :: any) == "Raro"
end

local SIN_CARD_GLOW_COLORS: { [string]: { light: Color3, dark: Color3 } } = {
	Sin_Sloth = { light = Color3.fromRGB(112, 238, 142), dark = Color3.fromRGB(18, 80, 40) },
	Sin_Gluttony = { light = Color3.fromRGB(253, 230, 98), dark = Color3.fromRGB(106, 75, 8) },
	Sin_Envy = { light = Color3.fromRGB(198, 130, 255), dark = Color3.fromRGB(54, 16, 88) },
	Sin_Greed = { light = Color3.fromRGB(255, 240, 116), dark = Color3.fromRGB(154, 104, 4) },
}

local function getSinCardGlowColors(card: CardInstance): { light: Color3, dark: Color3 }?
	local sinCol = SIN_CARD_GLOW_COLORS[card.illustrationId or ""] or SIN_CARD_GLOW_COLORS[card.definitionId or ""]
	if sinCol then
		return sinCol
	end
	if card.sigils ~= nil and table.find(card.sigils, "Romeu e Julieta") ~= nil then
		return { light = Color3.fromRGB(255, 118, 212), dark = Color3.fromRGB(154, 42, 224) }
	elseif card.sigils ~= nil and table.find(card.sigils, "Chamariz") ~= nil then
		return { light = Color3.fromRGB(255, 232, 62), dark = Color3.fromRGB(255, 118, 22) }
	end
	return nil
end

local function isUnresolvedEnvy(card: CardInstance): boolean
	local isEnvy = (card.definitionId == "Sin_Envy" or card.illustrationId == "Sin_Envy")
	return isEnvy and (card.permanentModifiers == nil or table.find(card.permanentModifiers, "EnvyResolved") == nil)
end

local function spawnRareYellowExplosion3D(worldPos: Vector3, customColors: { light: Color3, dark: Color3 }?)
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	local board = if room then room:FindFirstChild("CombatBoard3D") else nil
	local fxParent: Instance = board or Workspace

	local mainColor = if customColors then customColors.light else Color3.fromRGB(255, 226, 54)
	local accentDark = if customColors then customColors.dark else Color3.fromRGB(255, 198, 34)
	local accentHot = mainColor:Lerp(Color3.new(1, 1, 1), 0.38)

	local flash = Instance.new("Part")
	flash.Name = "RarePlayFlash"
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.Shape = Enum.PartType.Ball
	flash.Material = Enum.Material.Neon
	flash.Color = mainColor
	flash.Size = Vector3.new(0.22, 0.22, 0.22)
	flash.CFrame = CFrame.new(worldPos)
	flash.Transparency = 0.08
	flash.Parent = fxParent

	TweenService:Create(flash, TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(1.85, 1.85, 1.85),
		Transparency = 1,
	}):Play()
	task.delay(0.42, function()
		if flash.Parent then flash:Destroy() end
	end)

	local sparkColors = {
		mainColor,
		accentDark,
		accentHot,
	}
	for i = 1, 18 do
		local ang = ((i - 1) / 18) * math.pi * 2 + (math.random() - 0.5) * 0.35
		local dist = 0.55 + math.random() * 0.85
		local spark = Instance.new("Part")
		spark.Name = "RareYellowSpark"
		spark.Anchored = true
		spark.CanCollide = false
		spark.CanQuery = false
		spark.Shape = Enum.PartType.Ball
		spark.Material = Enum.Material.Neon
		spark.Color = sparkColors[((i - 1) % #sparkColors) + 1]
		spark.Size = Vector3.new(0.11, 0.11, 0.11)
		spark.CFrame = CFrame.new(worldPos)
		spark.Parent = fxParent

		local destPos = Vector3.new(
			worldPos.X + math.cos(ang) * dist,
			worldPos.Y + 0.35 + math.random() * 0.65,
			worldPos.Z + math.sin(ang) * dist
		)
		local tw = TweenService:Create(spark, TweenInfo.new(0.45 + math.random() * 0.2, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(destPos),
			Size = Vector3.new(0.02, 0.02, 0.02),
			Transparency = 1,
		})
		tw:Play()
		tw.Completed:Connect(function()
			if spark.Parent then spark:Destroy() end
		end)
	end

	AudioController.PlaySFX("Confirm", 1.25, 0.44)
end

type BoardCard3D = {
	part: Part,
	cardRoot: Frame,
	baseCFrame: CFrame,
	lane: number,
	hasShield: boolean?,
	isBurrowed: boolean?,
	hasInvest: boolean?,
	isAttacking: boolean?,
	shieldHalo: Part?,
	investHalo: Part?,
	rjHalo: Part?,
}

local CombatController = {}

local _gui: ScreenGui? = nil
local _snapshot: CombatSnapshot? = nil
local _selectedCardUid: string? = nil
local _sacrificeMode = false
local _animating = false
local _boardBound = false
local _hoveredLane: number? = nil
local _hoveredBell = false
local _hoveredZoomKind: string? = nil
local _lastDisplayedBalance = 0
local _stickCooldown = 0
local _openDeckPickerFn: ((drawPileCards: { CardInstance }, titleText: string?, drawSource: ("Deck" | "Tutor")?) -> ())? = nil
local _openInvestModalFn: ((card: CardInstance, lane: number) -> ())? = nil
local _openCardZoomFn: ((card: CardInstance, isQueue: boolean, lane: number) -> ())? = nil

local _queueSlotParts: { BasePart } = {}
local _enemySlotParts: { BasePart } = {}
local _playerSlotParts: { BasePart } = {}
local _bellParts: { BasePart } = {}

local _queueCards3D: { [number]: BoardCard3D? } = {}
local _enemyCards3D: { [number]: BoardCard3D? } = {}
local _playerCards3D: { [number]: BoardCard3D? } = {}

local _handVisuals: { HandCardVisual } = {}
local _floatConn: RBXScriptConnection? = nil
local _inputConn: RBXScriptConnection? = nil
local _elapsed = 0
local _blinkTimer = 3.2

local _handRow: Frame? = nil
local _scaleLabel: TextLabel? = nil
local _coinHudBadge: Frame? = nil
local _coinHudLabel: TextLabel? = nil
local _spoilsPlayed = false
local _bossDefeatSpoke = false
local _bossIntroPlaying = false
local _greedUiBusy = false
local _openGreedTollFn: ((offer: GameTypes.GreedTollOffer) -> ())? = nil
local _openGreedSaleFn: ((sale: GameTypes.GreedSaleOffer) -> ())? = nil
local _openEnvyCopyModalFn: ((offer: GameTypes.EnvyCopyOffer) -> ())? = nil
local _flyCoinsFn: ((amount: number, originScale: Vector2) -> ())? = nil
local _goldStatueGrads: { UIGradient } = {}
local _spoilsLayer: Frame? = nil
local _resourceLabel: TextLabel? = nil
local _candlesLabel: TextLabel? = nil
local _statusLabel: TextLabel? = nil
local _damageFlash: Frame? = nil
local _drawDeckBtn: TextButton? = nil
local _drawSquirrelBtn: TextButton? = nil
local _sacrificeBtn: TextButton? = nil
local _endTurnBtn: TextButton? = nil
local _camToggleLabel: TextLabel? = nil
local _resultModal: Frame? = nil
local _resultLabel: TextLabel? = nil
export type TutorialHooks = {
	onSelectCard: (card: CardInstance) -> boolean,
	onDraw: (source: "Deck" | "Squirrel") -> (),
	onSacrifice: (lane: number) -> (),
	onPlay: (cardUid: string, lane: number) -> (),
	onEndTurn: () -> (),
	onCardActionError: ((reason: string) -> ())?,
}

local _tutorialHooks: TutorialHooks? = nil
local _onExitCombat: (boolean) -> ()
local _triggerBellAction: (() -> ())? = nil
local _triggerLaneClickAction: ((lane: number) -> ())? = nil

-- QoL state: number-key hotkeys, gamepad cursor and hand-card activation shared by mouse/keyboard/gamepad
local _qol: {
	activateHand: ((card: CardInstance) -> ())?,
	drawDeck: (() -> ())?,
	drawSquirrel: (() -> ())?,
	toggleSacrifice: (() -> ())?,
	padLane: number,
	padHandIdx: number,
} = {
	activateHand = nil,
	drawDeck = nil,
	drawSquirrel = nil,
	toggleSacrifice = nil,
	padLane = 1,
	padHandIdx = 1,
}

local _drawPromptBanner: Frame? = nil
local _drawPromptText: TextLabel? = nil
local _drawPromptGlyphs: Frame? = nil
local _pendingPadConfirmLane: number? = nil
local _openPadPlaceConfirmFn: ((card: CardInstance, lane: number) -> ())? = nil
local _combatSigilsProvider: (() -> { string })? = nil
local _sacrificeTargetMarker: BillboardGui? = nil
local _sacrificeTargetLabel: TextLabel? = nil

local NUMBER_KEY_SLOTS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
	[Enum.KeyCode.KeypadOne] = 1,
	[Enum.KeyCode.KeypadTwo] = 2,
	[Enum.KeyCode.KeypadThree] = 3,
	[Enum.KeyCode.KeypadFour] = 4,
	[Enum.KeyCode.KeypadFive] = 5,
	[Enum.KeyCode.KeypadSix] = 6,
	[Enum.KeyCode.KeypadSeven] = 7,
	[Enum.KeyCode.KeypadEight] = 8,
	[Enum.KeyCode.KeypadNine] = 9,
}

local HAND_HOVER_SCALE = 1.18
local HAND_SELECTED_SCALE = 1.12

local function isGamepadActive(): boolean
	return GamepadController.IsGamepadActive()
end

local function getLaneCard(map: { [any]: CardInstance? }?, lane: number): CardInstance?
	if not map then
		return nil
	end
	return map[tostring(lane)] or map[lane]
end

local function getRoom(): Instance?
	return Workspace:FindFirstChild("DarkOmensRoom")
end

local function setOpponentEyesVisible(visible: boolean, isRedAmbush: boolean?)
	local room = getRoom()
	local oppEyes = if room then room:FindFirstChild("OpponentEyes3D") else nil
	if not oppEyes then
		return
	end
	local eyeCol = if isRedAmbush then Color3.fromRGB(255, 34, 42) else Color3.fromRGB(245, 245, 245)
	for _, d in oppEyes:GetDescendants() do
		if d:IsA("BasePart") then
			d.Transparency = if visible then 0 else 1
			if string.sub(d.Name, 1, 9) == "EyeSclera" then
				d.Color = eyeCol
				d.Material = if isRedAmbush then Enum.Material.Neon else Enum.Material.SmoothPlastic
				local glow = d:FindFirstChild("AmbushEyeRedGlow") :: PointLight?
				if visible and isRedAmbush then
					if not glow then
						glow = Instance.new("PointLight")
						glow.Name = "AmbushEyeRedGlow"
						glow.Range = 5.0
						glow.Brightness = 1.25
						glow.Color = Color3.fromRGB(255, 38, 42)
						glow.Parent = d
					end
					glow.Enabled = true
				elseif glow then
					glow.Enabled = false
				end
			end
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

-- Interactive 3D Brass Balance Scale: tilts dramatically toward whichever side is losing and drops gleaming teeth weights!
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
	local prevClamped = math.clamp(_lastDisplayedBalance, -5, 5)
	_lastDisplayedBalance = balance

	-- Positive balance = Player advantage -> EnemyPan (left, -X) weighs down; Negative = PlayerPan (right, +X) weighs down
	local tiltRad = math.rad(clamped * 5.2)
	local sx, sy, sz = -2.55, 3.50, -0.55
	local pivotCF = CFrame.new(sx, sy + 2.02, sz) * CFrame.Angles(0, math.rad(14), 0) * CFrame.Angles(0, 0, tiltRad)
	local tweenInfo = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

	TweenService:Create(beam, tweenInfo, { CFrame = pivotCF }):Play()

	local eyeBoss = scaleModel:FindFirstChild("BeamEyeBoss") :: BasePart?
	if eyeBoss then
		TweenService:Create(eyeBoss, tweenInfo, { CFrame = pivotCF * CFrame.new(0, 0, 0.04) }):Play()
	end
	local eyePupil = scaleModel:FindFirstChild("BeamEyePupil") :: BasePart?
	if eyePupil then
		TweenService:Create(eyePupil, tweenInfo, { CFrame = pivotCF * CFrame.new(0, 0, 0.08) }):Play()
	end

	for _, sgn in { -1, 1 } do
		for k = 1, 3 do
			local wing = scaleModel:FindFirstChild(`WingScroll_{sgn}_{k}`) :: BasePart?
			if wing then
				TweenService:Create(wing, tweenInfo, {
					CFrame = pivotCF * CFrame.new(sgn * (0.24 + k * 0.20), 0.07 - k * 0.015, 0) * CFrame.Angles(0, 0, math.rad(sgn * (22 - k * 5))),
				}):Play()
			end
		end
	end

	for _, sideInfo in {
		{ name = "EnemyPan", xOff = -0.94, teethCount = math.max(0, clamped), prevCount = math.max(0, prevClamped) },
		{ name = "PlayerPan", xOff = 0.94, teethCount = math.max(0, -clamped), prevCount = math.max(0, -prevClamped) },
	} do
		local panFolder = scaleModel:FindFirstChild(sideInfo.name)
		if panFolder then
			local hookWorld = (pivotCF * CFrame.new(sideInfo.xOff, 0, 0)).Position
			local dishPos = hookWorld + Vector3.new(0, -0.92, 0)
			local dish = panFolder:FindFirstChild("Dish") :: BasePart?
			if dish then
				TweenService:Create(dish, tweenInfo, {
					CFrame = CFrame.new(dishPos) * CFrame.Angles(0, 0, math.rad(90)),
				}):Play()
			end
			for c = 1, 3 do
				local ch = panFolder:FindFirstChild(`Chain_{c}`) :: BasePart?
				if ch then
					local cAng = math.rad(c * 120 + 30)
					local rimPt = dishPos + Vector3.new(math.cos(cAng) * 0.28, 0.02, math.sin(cAng) * 0.28)
					local mid = (hookWorld + rimPt) * 0.5
					TweenService:Create(ch, tweenInfo, {
						CFrame = CFrame.lookAt(mid, hookWorld),
					}):Play()
				end
			end

			-- Rebuild/tween teeth inside the pan cleanly, dropping newly added teeth from above!
			for _, oldT in panFolder:GetChildren() do
				if string.sub(oldT.Name, 1, 6) == "Tooth_" then
					oldT:Destroy()
				end
			end
			for t = 1, sideInfo.teethCount do
				local tAng = math.rad(t * 72 + 15)
				local radius = if t <= 5 then 0.13 else 0.06
				local finalCF = CFrame.new(dishPos + Vector3.new(math.cos(tAng) * radius, 0.10, math.sin(tAng) * radius))
					* CFrame.Angles(math.rad(12 * (t % 2)), tAng, 0)
				local tooth = Instance.new("Part")
				tooth.Name = `Tooth_{t}`
				tooth.Anchored = true
				tooth.CanCollide = false
				tooth.CanQuery = false
				tooth.Material = Enum.Material.SmoothPlastic
				tooth.Color = Color3.fromRGB(244, 224, 174)
				tooth.Size = Vector3.new(0.13, 0.15, 0.13)
				if t > sideInfo.prevCount then
					tooth.CFrame = finalCF + Vector3.new(0, 0.55, 0)
					tooth.Parent = panFolder
					TweenService:Create(tooth, TweenInfo.new(0.24, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out), {
						CFrame = finalCF,
					}):Play()
				else
					tooth.CFrame = finalCF
					tooth.Parent = panFolder
				end
			end
		end
	end
end

local function set3DBellHighlight(hovered: boolean)
	local room = getRoom()
	local bell = if room then room:FindFirstChild("CombatBell3D") else nil
	if not bell then
		return
	end
	local dome = bell:FindFirstChild("BellDome") :: BasePart?
	local plunger = bell:FindFirstChild("BellPlunger") :: BasePart?
	if dome then
		dome.Color = if hovered then Color3.fromRGB(245, 198, 92) else Color3.fromRGB(198, 146, 64)
	end
	if plunger then
		plunger.Color = if hovered then Color3.fromRGB(255, 240, 185) else Color3.fromRGB(214, 198, 166)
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
		CFrame = orig * CFrame.new(0, -0.09, 0),
	})
	down:Play()
	down.Completed:Connect(function()
		TweenService:Create(plunger, TweenInfo.new(0.2, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out), {
			CFrame = orig,
		}):Play()
	end)
end

local function isCardExhaustedSacrifice(snap: CombatSnapshot?, card: CardInstance?): boolean
	if not snap or not card then
		return false
	end
	if snap.exhaustedSacrificeUids ~= nil and snap.exhaustedSacrificeUids[card.uid] == true then
		return true
	end
	-- Anti-farming: once any Black Cat supplied its 1 restricted blood this turn, lock ALL Black Cats until next turn
	if (snap.catBlood or 0) >= 1 and card.sigils and table.find(card.sigils, "Sacrifício Infinito") ~= nil then
		return true
	end
	return false
end

local function isLaneSacrificeable(snap: CombatSnapshot?, lane: number): boolean
	if not snap then
		return false
	end
	local card = getLaneCard(snap.playerLanes, lane)
	if not card or card.definitionId == "GoldBoulder" then
		return false
	end
	return not isCardExhaustedSacrifice(snap, card)
end

local function hideSacrificeTargetMarker()
	if _sacrificeTargetMarker then
		_sacrificeTargetMarker.Enabled = false
		_sacrificeTargetMarker.Adornee = nil
	end
end

local function showSacrificeTargetMarker(slotPart: BasePart?)
	if not slotPart then
		hideSacrificeTargetMarker()
		return
	end
	if not _sacrificeTargetMarker or not _sacrificeTargetMarker.Parent then
		local bb = Instance.new("BillboardGui")
		bb.Name = "SacrificeTargetMarker"
		bb.Size = UDim2.fromOffset(180, 52)
		bb.StudsOffset = Vector3.new(0, 1.35, 0)
		bb.AlwaysOnTop = true
		bb.LightInfluence = 0
		bb.Parent = _gui or slotPart

		local lbl = Instance.new("TextLabel")
		lbl.Name = "MarkerText"
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(160, 18, 18)
		lbl.BackgroundTransparency = 0.08
		lbl.Font = ThemeConfig.Fonts.Title
		lbl.TextColor3 = Color3.fromRGB(255, 232, 92)
		lbl.TextStrokeColor3 = Color3.fromRGB(18, 4, 4)
		lbl.TextStrokeTransparency = 0
		lbl.TextScaled = true
		lbl.Parent = bb
		Instance.new("UICorner", lbl).CornerRadius = UDim.new(0, 8)
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(255, 224, 68)
		st.Thickness = 2.6
		st.Parent = lbl

		_sacrificeTargetMarker = bb
		_sacrificeTargetLabel = lbl
	end
	if _sacrificeTargetLabel then
		_sacrificeTargetLabel.Text = if isGamepadActive() then "▼ SACRIFICAR [A]" else "▼ SACRIFICAR"
	end
	_sacrificeTargetMarker.Adornee = slotPart
	_sacrificeTargetMarker.Enabled = true
end

local function set3DSlotHighlight(slotPart: BasePart?, mode: "Normal" | "Ready" | "PlaceHover" | "SacrificeHover" | "SacrificeReady")
	if not slotPart then
		return
	end
	local sgui = slotPart:FindFirstChild("SlotArtGui") :: SurfaceGui?
	local border = if sgui then sgui:FindFirstChild("BorderFrame") :: Frame? else nil
	if not border then
		return
	end

	local col = if mode == "PlaceHover"
		then Color3.fromRGB(255, 224, 68) -- Bright unmistakable yellow hover indicator
		elseif mode == "Ready"
		then Color3.fromRGB(242, 178, 56)
		elseif mode == "SacrificeHover"
		then Color3.fromRGB(255, 58, 32) -- High-contrast neon crimson-orange target glow
		elseif mode == "SacrificeReady"
		then Color3.fromRGB(255, 168, 42)
		else Color3.fromRGB(224, 102, 26)

	border.BackgroundColor3 = col
	border.BackgroundTransparency = if mode == "PlaceHover"
		then 0.42
		elseif mode == "SacrificeHover"
		then 0.18
		elseif mode == "SacrificeReady"
		then 0.70
		elseif mode == "Ready"
		then 0.84
		else 1

	for _, ch in border:GetChildren() do
		if ch:IsA("Frame") then
			ch.BackgroundColor3 = col
			if mode == "SacrificeHover" then
				ch.BackgroundTransparency = 0
			else
				ch.BackgroundTransparency = if mode == "Normal" then 0.15 else 0
			end
		end
	end
end

local function refreshPlayerLaneHighlights()
	local isAction = (_snapshot ~= nil and _snapshot.phase == "Action" and not _animating)
	local hoveredSacPart: BasePart? = nil
	for lane = 1, 4 do
		local pPart = _playerSlotParts[lane]
		local pCard3D = _playerCards3D[lane]
		if pPart then
			if not isAction or not _snapshot then
				set3DSlotHighlight(pPart, "Normal")
			else
				local laneCard = getLaneCard(_snapshot.playerLanes, lane)
				local canSac = isLaneSacrificeable(_snapshot, lane)
				if _hoveredLane == lane then
					if _sacrificeMode and canSac then
						set3DSlotHighlight(pPart, "SacrificeHover")
						hoveredSacPart = pPart
					elseif _selectedCardUid and not _sacrificeMode and laneCard == nil then
						set3DSlotHighlight(pPart, "PlaceHover")
					else
						set3DSlotHighlight(pPart, "Normal")
					end
				elseif _selectedCardUid and not _sacrificeMode and laneCard == nil then
					set3DSlotHighlight(pPart, "Ready")
				elseif _sacrificeMode and canSac then
					set3DSlotHighlight(pPart, "SacrificeReady")
				else
					set3DSlotHighlight(pPart, "Normal")
				end
				-- Subtle lift on the currently targeted sacrifice card for extra clarity
				if pCard3D and pCard3D.part.Parent and not pCard3D.hasShield then
					local isSacTarget = (_sacrificeMode and _hoveredLane == lane and canSac)
					local targetCF = if isSacTarget then pCard3D.baseCFrame + Vector3.new(0, 0.24, 0) else pCard3D.baseCFrame
					pCard3D.part.CFrame = targetCF
				end
			end
		end
	end
	if hoveredSacPart then
		showSacrificeTargetMarker(hoveredSacPart)
	else
		hideSacrificeTargetMarker()
	end
end

local function isPadLaneValid(snap: CombatSnapshot, lane: number, sacMode: boolean, hasCardSelected: boolean): boolean
	local occ = getLaneCard(snap.playerLanes, lane)
	if sacMode then
		return isLaneSacrificeable(snap, lane)
	elseif hasCardSelected then
		return occ == nil
	end
	return true
end

local function stepPadLane(snap: CombatSnapshot, currentLane: number, dir: number, sacMode: boolean, hasCardSelected: boolean): number
	for step = 1, 4 do
		local cand = ((currentLane - 1 + dir * step) % 4) + 1
		if isPadLaneValid(snap, cand, sacMode, hasCardSelected) then
			return cand
		end
	end
	return currentLane
end

local function snapPadLaneToValid(snap: CombatSnapshot, sacMode: boolean, hasCardSelected: boolean)
	if isPadLaneValid(snap, _qol.padLane, sacMode, hasCardSelected) then
		return
	end
	for lane = 1, 4 do
		if isPadLaneValid(snap, lane, sacMode, hasCardSelected) then
			_qol.padLane = lane
			return
		end
	end
end

local function syncPadCombatHelpContext(snap: CombatSnapshot?)
	if not snap then
		GamepadController.SetManualContext(nil)
		return
	end
	if snap.phase == "Draw" then
		GamepadController.SetManualContext("CombatDraw")
	elseif _sacrificeMode then
		GamepadController.SetManualContext("CombatSacrifice")
	else
		GamepadController.SetManualContext("CombatAction")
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

local function spawn3DFloatingPopup(worldPos: Vector3, text: string, color: Color3)
	local room = getRoom()
	local board = if room then room:FindFirstChild("CombatBoard3D") else nil
	local cardsFolder = if board then board:FindFirstChild("Cards3D") else nil
	if not cardsFolder then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "PopupAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(worldPos)
	anchor.Parent = cardsFolder

	local bbg = Instance.new("BillboardGui")
	bbg.Size = UDim2.fromOffset(160, 42)
	bbg.AlwaysOnTop = true
	bbg.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = ThemeConfig.Fonts.Title
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.TextStrokeTransparency = 0.15
	lbl.TextScaled = true
	lbl.Parent = bbg

	TweenService:Create(anchor, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = CFrame.new(worldPos + Vector3.new(0, 0.85, 0)),
	}):Play()
	local tw = TweenService:Create(lbl, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	tw:Play()
	tw.Completed:Connect(function()
		if anchor.Parent then anchor:Destroy() end
	end)
end

local function render3DCardAtSlot(
	store: { [number]: BoardCard3D? },
	lane: number,
	slotPart: BasePart?,
	card: CardInstance?,
	isQueue: boolean,
	isSleeping: boolean?,
	isBleeding: boolean?,
	poisonCount: number?,
	isShielded: boolean?,
	isBurrowed: boolean?,
	isExhaustedSacrifice: boolean?
)
	local prev = store[lane]
	if prev then
		if prev.shieldHalo and prev.shieldHalo.Parent then
			prev.shieldHalo:Destroy()
		end
		if prev.investHalo and prev.investHalo.Parent then
			prev.investHalo:Destroy()
		end
		if prev.rjHalo and prev.rjHalo.Parent then
			prev.rjHalo:Destroy()
		end
		if prev.part.Parent then
			prev.part:Destroy()
		end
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
	part.CanQuery = true
	part.CastShadow = true
	part.Material = Enum.Material.Cardboard
	part.Color = if isBurrowed
		then Color3.fromRGB(166, 134, 92)
		elseif isQueue
		then Color3.fromRGB(122, 96, 66)
		else Color3.fromRGB(172, 136, 92)
	part.Transparency = 0
	-- 2.5D/3D thick beveled parchment card proportions matching DarkOmens_Card3D.glb
	part.Size = Vector3.new(1.26, 0.068, 0.94)
	part:SetAttribute("PlayerLane", if store == _playerCards3D then lane else nil)
	part:SetAttribute("CardZoomSide", if isQueue then "EnemyQueue" elseif store == _enemyCards3D then "Enemy" else "Player")
	part:SetAttribute("CardZoomLane", lane)

	-- All cards lie flat on the wooden board; burrowed Mole sits slightly closer and flips onto its mystic back face upright
	local yOff = if isBurrowed then 0.044 else 0.066
	local baseCF = slotPart.CFrame + Vector3.new(0, yOff, 0)
	part.CFrame = baseCF
	part.Parent = cardsFolder

	-- Double-sided Inscryption mystic woodcut card back face
	local backGui = Instance.new("SurfaceGui")
	backGui.Name = "CardBackGui"
	backGui.Face = Enum.NormalId.Bottom
	backGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	backGui.CanvasSize = Vector2.new(236, 316)
	backGui.LightInfluence = 0.20
	backGui.Parent = part
	local backFrame = Instance.new("Frame")
	backFrame.Size = UDim2.fromScale(1, 1)
	backFrame.Parent = backGui
	CardView.BuildMysticCardBack(backFrame, 2, nil)

	local rjHalo: Part? = nil
	local hasRJ = card.sigils ~= nil and table.find(card.sigils, "Romeu e Julieta") ~= nil
	local hasChamariz = card.sigils ~= nil and table.find(card.sigils, "Chamariz") ~= nil
	if hasRJ or hasChamariz then
		local halo = Instance.new("Part")
		halo.Name = `CardAuraHalo_{lane}`
		halo.Anchored = false
		halo.Massless = true
		halo.CanCollide = false
		halo.CanQuery = false
		halo.Material = Enum.Material.Neon
		halo.Color = if hasRJ then Color3.fromRGB(255, 102, 212) else Color3.fromRGB(255, 224, 58)
		halo.Transparency = 0.44
		halo.Size = part.Size + Vector3.new(0.08, -0.024, 0.08)
		halo.CFrame = baseCF
		halo.Parent = part

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = part
		weld.Part1 = halo
		weld.Parent = halo
		rjHalo = halo
	end

	local shieldHalo: Part? = nil
	if isShielded then
		local halo = Instance.new("Part")
		halo.Name = `SafetyShieldHalo_{lane}`
		halo.Anchored = true
		halo.CanCollide = false
		halo.CanQuery = false
		halo.Material = Enum.Material.Neon
		halo.Color = Color3.fromRGB(42, 158, 255)
		halo.Transparency = 0.42
		halo.Size = Vector3.new(1.36, 0.032, 1.08)
		halo.CFrame = baseCF - Vector3.new(0, 0.015, 0)
		halo.Parent = cardsFolder
		shieldHalo = halo
	end

	local sgui = Instance.new("SurfaceGui")
	sgui.Name = "CardFaceGui"
	sgui.Face = Enum.NormalId.Top
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sgui.CanvasSize = Vector2.new(236, 316)
	sgui.ZOffset = 0.08
	sgui.LightInfluence = 0.06
	sgui.Brightness = 1.05
	sgui.Parent = part

	local v = CardView.Create(sgui, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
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
		unobtainable = (card.definitionId == "Starvation" or card.race == "Fome" or card.definitionId == "GoldStatue" or card.definitionId == "GoldBoulder"),
		isMerged = card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil,
		isBurrowed = isBurrowed == true,
		isShielded = isShielded == true,
		unresolvedEnvy = isUnresolvedEnvy(card),
	})
	CardView.Register3DCard(part, sgui, v.root)
	if card.permanentModifiers and table.find(card.permanentModifiers, "EnvyAnomaly") ~= nil then
		part.Color = Color3.fromRGB(96, 128, 108)
		local anomGlow = Instance.new("Frame")
		anomGlow.Name = "EnvyAnomalyGlow"
		anomGlow.Size = UDim2.new(1, 10, 1, 10)
		anomGlow.Position = UDim2.fromScale(0.5, 0.5)
		anomGlow.AnchorPoint = Vector2.new(0.5, 0.5)
		anomGlow.BackgroundTransparency = 1
		anomGlow.BorderSizePixel = 0
		anomGlow.ZIndex = 1
		anomGlow.Parent = v.root
		Instance.new("UICorner", anomGlow).CornerRadius = UDim.new(0, 8)
		local agStroke = Instance.new("UIStroke")
		agStroke.Color = Color3.fromRGB(92, 238, 162)
		agStroke.Thickness = 4.5
		agStroke.Transparency = 0.22
		agStroke.Parent = anomGlow

		local rootStroke = v.root:FindFirstChildOfClass("UIStroke")
		if rootStroke then
			rootStroke.Color = Color3.fromRGB(162, 62, 255)
			rootStroke.Thickness = 3.2
		end

		local anomTag = Instance.new("TextLabel")
		anomTag.Name = "EnvyAnomalyTag"
		anomTag.Size = UDim2.new(0.86, 0, 0, 20)
		anomTag.Position = UDim2.new(0.5, 0, 0.16, 0)
		anomTag.AnchorPoint = Vector2.new(0.5, 0)
		anomTag.BackgroundColor3 = Color3.fromRGB(18, 36, 28)
		anomTag.BackgroundTransparency = 0.10
		anomTag.Font = ThemeConfig.Fonts.Mono
		anomTag.Text = "👁 ANOMALIA"
		anomTag.TextColor3 = Color3.fromRGB(128, 255, 184)
		anomTag.TextScaled = true
		anomTag.ZIndex = 12
		anomTag.Parent = v.root
	elseif card.permanentModifiers and table.find(card.permanentModifiers, "EnvyMirrored") ~= nil then
		part.Color = Color3.fromRGB(148, 106, 182)
		local envyGlow = Instance.new("Frame")
		envyGlow.Name = "EnvyMirroredGlow"
		envyGlow.Size = UDim2.new(1, 10, 1, 10)
		envyGlow.Position = UDim2.fromScale(0.5, 0.5)
		envyGlow.AnchorPoint = Vector2.new(0.5, 0.5)
		envyGlow.BackgroundTransparency = 1
		envyGlow.BorderSizePixel = 0
		envyGlow.ZIndex = 1
		envyGlow.Parent = v.root
		Instance.new("UICorner", envyGlow).CornerRadius = UDim.new(0, 8)
		local egStroke = Instance.new("UIStroke")
		egStroke.Color = Color3.fromRGB(182, 54, 255)
		egStroke.Thickness = 5
		egStroke.Transparency = 0.20
		egStroke.Parent = envyGlow

		local rootStroke = v.root:FindFirstChildOfClass("UIStroke")
		if rootStroke then
			rootStroke.Color = Color3.fromRGB(188, 72, 255)
			rootStroke.Thickness = 3.2
		end

		local mirrorTag = Instance.new("TextLabel")
		mirrorTag.Name = "EnvyMirroredTag"
		mirrorTag.Size = UDim2.new(0.84, 0, 0, 20)
		mirrorTag.Position = UDim2.new(0.5, 0, 0.16, 0)
		mirrorTag.AnchorPoint = Vector2.new(0.5, 0)
		mirrorTag.BackgroundColor3 = Color3.fromRGB(36, 12, 54)
		mirrorTag.BackgroundTransparency = 0.12
		mirrorTag.Font = ThemeConfig.Fonts.Mono
		mirrorTag.Text = "🪞 REFLEXO"
		mirrorTag.TextColor3 = Color3.fromRGB(208, 118, 255)
		mirrorTag.TextScaled = true
		mirrorTag.ZIndex = 12
		mirrorTag.Parent = v.root
	end
	if card.definitionId == "Starvation" then
		v.root.BackgroundColor3 = Color3.fromRGB(168, 134, 92)
		local starvTag = Instance.new("TextLabel")
		starvTag.Name = "StarvationTag"
		starvTag.Size = UDim2.new(0.92, 0, 0, 20)
		starvTag.Position = UDim2.new(0.5, 0, 0.16, 0)
		starvTag.AnchorPoint = Vector2.new(0.5, 0)
		starvTag.BackgroundColor3 = Color3.fromRGB(22, 12, 10)
		starvTag.BackgroundTransparency = 0.15
		starvTag.Font = ThemeConfig.Fonts.Mono
		starvTag.Text = "FOME (+1⚔/TURNO)"
		starvTag.TextColor3 = ThemeConfig.SinColors.Gluttony
		starvTag.TextScaled = true
		starvTag.ZIndex = 11
		starvTag.Parent = v.root
	elseif card.definitionId == "GoldBoulder" then
		local gbTag = Instance.new("TextLabel")
		gbTag.Name = "GoldBoulderTag"
		gbTag.Size = UDim2.new(0.92, 0, 0, 20)
		gbTag.Position = UDim2.new(0.5, 0, 0.16, 0)
		gbTag.AnchorPoint = Vector2.new(0.5, 0)
		gbTag.BackgroundColor3 = Color3.fromRGB(28, 20, 8)
		gbTag.BackgroundTransparency = 0.12
		gbTag.Font = ThemeConfig.Fonts.Mono
		gbTag.Text = "+10 🪙 AO QUEBRAR"
		gbTag.TextColor3 = Color3.fromRGB(255, 224, 92)
		gbTag.TextScaled = true
		gbTag.ZIndex = 11
		gbTag.Parent = v.root
	elseif card.definitionId == "GoldStatue" then
		part.Color = Color3.fromRGB(255, 212, 54)
		local statueGlow = Instance.new("Frame")
		statueGlow.Name = "GoldStatueNeonHalo"
		statueGlow.Size = UDim2.new(1, 10, 1, 10)
		statueGlow.Position = UDim2.fromScale(0.5, 0.5)
		statueGlow.AnchorPoint = Vector2.new(0.5, 0.5)
		statueGlow.BackgroundTransparency = 0.72
		statueGlow.BackgroundColor3 = Color3.fromRGB(255, 232, 64)
		statueGlow.BorderSizePixel = 0
		statueGlow.ZIndex = 1
		statueGlow.Parent = v.root
		Instance.new("UICorner", statueGlow).CornerRadius = UDim.new(0, 8)
		local sgGrad = Instance.new("UIGradient")
		sgGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 246, 84)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(232, 168, 22)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(118, 72, 4)),
		})
		sgGrad.Rotation = 115
		sgGrad.Parent = statueGlow
		table.insert(_goldStatueGrads, sgGrad)
		local sgStroke = Instance.new("UIStroke")
		sgStroke.Color = Color3.fromRGB(255, 234, 72)
		sgStroke.Thickness = 4.6
		sgStroke.Transparency = 0.14
		sgStroke.Parent = statueGlow

		local existingCardGrad = v.root:FindFirstChild("GoldStatueGradient")
		if existingCardGrad and existingCardGrad:IsA("UIGradient") then
			table.insert(_goldStatueGrads, existingCardGrad)
		end
	end
	if isQueue then
		v.root.BackgroundTransparency = 0.15
		local previewTag = Instance.new("TextLabel")
		previewTag.Size = UDim2.new(1, 0, 0, 22)
		previewTag.Position = UDim2.new(0.5, 0, 0, -2)
		previewTag.AnchorPoint = Vector2.new(0.5, 1)
		previewTag.BackgroundColor3 = Color3.fromRGB(28, 16, 10)
		previewTag.Font = ThemeConfig.Fonts.Mono
		previewTag.Text = "PRÓXIMO TURNO ↓"
		previewTag.TextColor3 = ThemeConfig.Colors.CandleAmber
		previewTag.TextScaled = true
		previewTag.Parent = v.root
	elseif isSleeping then
		v.root.BackgroundColor3 = Color3.fromRGB(132, 164, 170)
		local sleepTag = Instance.new("TextLabel")
		sleepTag.Name = "SleepTag"
		sleepTag.Size = UDim2.new(0.92, 0, 0, 24)
		sleepTag.Position = UDim2.new(0.5, 0, 0.5, 0)
		sleepTag.AnchorPoint = Vector2.new(0.5, 0.5)
		sleepTag.BackgroundColor3 = Color3.fromRGB(18, 38, 42)
		sleepTag.BackgroundTransparency = 0.12
		sleepTag.Font = ThemeConfig.Fonts.Title
		sleepTag.Text = "💤 DORMINDO"
		sleepTag.TextColor3 = ThemeConfig.SinColors.Sloth:Lerp(Color3.new(1, 1, 1), 0.35)
		sleepTag.TextScaled = true
		sleepTag.ZIndex = 12
		sleepTag.Parent = v.root
		Instance.new("UICorner", sleepTag).CornerRadius = UDim.new(0, 4)
	elseif isBleeding then
		local bleedTag = Instance.new("TextLabel")
		bleedTag.Name = "BleedTag"
		bleedTag.Size = UDim2.new(0.92, 0, 0, 22)
		bleedTag.Position = UDim2.new(0.5, 0, 0.52, 0)
		bleedTag.AnchorPoint = Vector2.new(0.5, 0.5)
		bleedTag.BackgroundColor3 = Color3.fromRGB(58, 10, 12)
		bleedTag.BackgroundTransparency = 0.15
		bleedTag.Font = ThemeConfig.Fonts.Title
		bleedTag.Text = "🩸 SANGRANDO"
		bleedTag.TextColor3 = Color3.fromRGB(255, 118, 118)
		bleedTag.TextScaled = true
		bleedTag.ZIndex = 12
		bleedTag.Parent = v.root
		Instance.new("UICorner", bleedTag).CornerRadius = UDim.new(0, 4)
	end
	if (poisonCount or 0) > 0 then
		local poisonTag = Instance.new("TextLabel")
		poisonTag.Name = "PoisonTag"
		poisonTag.Size = UDim2.new(0.92, 0, 0, 22)
		poisonTag.Position = UDim2.new(0.5, 0, if isBleeding then 0.64 else 0.52, 0)
		poisonTag.AnchorPoint = Vector2.new(0.5, 0.5)
		poisonTag.BackgroundColor3 = Color3.fromRGB(22, 46, 18)
		poisonTag.BackgroundTransparency = 0.12
		poisonTag.Font = ThemeConfig.Fonts.Title
		poisonTag.Text = `🧪 VENENO x{poisonCount}`
		poisonTag.TextColor3 = Color3.fromRGB(142, 255, 108)
		poisonTag.TextScaled = true
		poisonTag.ZIndex = 12
		poisonTag.Parent = v.root
		Instance.new("UICorner", poisonTag).CornerRadius = UDim.new(0, 4)
	end
	if isExhaustedSacrifice then
		v.root.BackgroundColor3 = Color3.fromRGB(132, 122, 128)
		local exhTag = Instance.new("TextLabel")
		exhTag.Name = "ExhaustedSacrificeTag"
		exhTag.Size = UDim2.new(0.94, 0, 0, 24)
		exhTag.Position = UDim2.new(0.5, 0, 0.34, 0)
		exhTag.AnchorPoint = Vector2.new(0.5, 0.5)
		exhTag.BackgroundColor3 = Color3.fromRGB(34, 18, 22)
		exhTag.BackgroundTransparency = 0.08
		exhTag.Font = ThemeConfig.Fonts.Mono
		exhTag.Text = "USADO (1/TURNO)"
		exhTag.TextColor3 = Color3.fromRGB(255, 168, 128)
		exhTag.TextScaled = true
		exhTag.ZIndex = 13
		exhTag.Parent = v.root
		Instance.new("UICorner", exhTag).CornerRadius = UDim.new(0, 4)
		local exhSt = Instance.new("UIStroke")
		exhSt.Color = Color3.fromRGB(218, 92, 72)
		exhSt.Thickness = 1.4
		exhSt.Parent = exhTag
	end

	local investHalo: Part? = nil
	local hasInvest = (store == _playerCards3D and not isQueue and card.sigils ~= nil and table.find(card.sigils, "Investimento") ~= nil)
	if hasInvest then
		local iHalo = Instance.new("Part")
		iHalo.Name = `InvestNeonHalo_{lane}`
		iHalo.Anchored = true
		iHalo.CanCollide = false
		iHalo.CanQuery = false
		iHalo.Material = Enum.Material.Neon
		iHalo.Color = Color3.fromRGB(255, 232, 64)
		iHalo.Transparency = 0.28
		iHalo.Size = Vector3.new(1.38, 0.032, 1.08)
		iHalo.CFrame = baseCF - Vector3.new(0, 0.016, 0)
		iHalo.Parent = cardsFolder
		investHalo = iHalo
	end

	store[lane] = {
		part = part,
		cardRoot = v.root,
		baseCFrame = baseCF,
		lane = lane,
		hasShield = isShielded == true,
		isBurrowed = isBurrowed == true,
		hasInvest = hasInvest,
		shieldHalo = shieldHalo,
		investHalo = investHalo,
		rjHalo = rjHalo,
	}
end

local function animate3DCardFlyIn(card: CardInstance, slotPart: BasePart)
	local room = getRoom()
	local board = if room then room:FindFirstChild("CombatBoard3D") else nil
	local cardsFolder = if board then board:FindFirstChild("Cards3D") else nil
	if not cardsFolder then
		return
	end

	local startCF = CFrame.new(0.25, 4.75, 3.15) * CFrame.Angles(0, math.rad(-90), math.rad(28))
	local apexCF = slotPart.CFrame + Vector3.new(0, 0.44, 0.15)
	local destCF = slotPart.CFrame + Vector3.new(0, 0.055, 0)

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
		race = card.race,
		illustrationId = card.illustrationId,
		attack = card.attack,
		health = card.currentHealth,
		cost = card.cost,
		resourceType = card.resourceType,
		sigils = card.sigils,
		isMerged = card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil,
		unresolvedEnvy = isUnresolvedEnvy(card),
	})

	local tw1 = TweenService:Create(ghost, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = apexCF,
	})
	tw1:Play()
	tw1.Completed:Wait()

	local tw2 = TweenService:Create(ghost, TweenInfo.new(0.11, Enum.EasingStyle.Cubic, Enum.EasingDirection.In), {
		CFrame = destCF,
	})
	tw2:Play()
	tw2.Completed:Wait()

	ghost:Destroy()
	CameraController.Shake(0.05, 0.12)
end

local function animate3DSlotAttack(card3D: BoardCard3D?, dirZ: number, isDirect: boolean?, targetSlotPart: BasePart?)
	if not card3D or not card3D.part.Parent then
		return
	end
	card3D.isAttacking = true
	local orig = card3D.baseCFrame
	local origRot = orig - orig.Position
	local dz = if isDirect then dirZ * 1.48 else dirZ
	local deltaX = 0
	local yawRad = 0
	if targetSlotPart then
		local dxRaw = targetSlotPart.Position.X - orig.Position.X
		if math.abs(dxRaw) > 0.25 then
			deltaX = dxRaw * (if isDirect then 0.85 else 0.72)
			local steer = math.clamp(math.atan2(dxRaw, math.abs(dz)), math.rad(-34), math.rad(34))
			yawRad = if dirZ < 0 then -steer else steer
		end
	end

	-- Clear windup lift + directional rotation + strike lunge!
	local pitchSign = if dirZ < 0 then 1 else -1
	local windupPos = orig.Position + Vector3.new(-deltaX * 0.14, 0.28, -dirZ * 0.22)
	local strikePos = orig.Position + Vector3.new(deltaX, 0.18, dz)
	local windupCF = CFrame.new(windupPos) * CFrame.Angles(0, yawRad * 0.7, 0) * origRot * CFrame.Angles(0, 0, math.rad(pitchSign * -12))
	local strikeCF = CFrame.new(strikePos) * CFrame.Angles(0, yawRad, 0) * origRot * CFrame.Angles(0, 0, math.rad(pitchSign * 14))

	local wind = TweenService:Create(card3D.part, TweenInfo.new(0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = windupCF,
	})
	wind:Play()
	wind.Completed:Wait()

	local lunge = TweenService:Create(card3D.part, TweenInfo.new(0.10, Enum.EasingStyle.Cubic, Enum.EasingDirection.In), {
		CFrame = strikeCF,
	})
	lunge:Play()
	lunge.Completed:Wait()

	task.wait(0.05)
	local ret = TweenService:Create(card3D.part, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = orig,
	})
	ret:Play()
	ret.Completed:Wait()
	card3D.isAttacking = false
end

local function animate3DCardBurn(card3D: BoardCard3D?, isSacrifice: boolean?, bloodAmount: number?)
	if not card3D or not card3D.part.Parent then
		return
	end
	if card3D.shieldHalo and card3D.shieldHalo.Parent then
		card3D.shieldHalo:Destroy()
	end
	if card3D.rjHalo and card3D.rjHalo.Parent then
		card3D.rjHalo:Destroy()
	end
	local part = card3D.part
	part.CanQuery = false
	if isSacrifice then
		local amt = bloodAmount or 1
		spawn3DFloatingPopup(part.Position + Vector3.new(0, 0.25, 0), `+{amt} 🩸 Sangue`, Color3.fromRGB(228, 52, 52))
		local lift = TweenService:Create(part, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = card3D.baseCFrame + Vector3.new(0, 0.34, 0),
			Color = Color3.fromRGB(168, 28, 28),
		})
		lift:Play()
		lift.Completed:Wait()
	end

	-- Rising 3D glowing ember cubes + charcoal shrink
	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 162, 48), Color3.fromRGB(185, 32, 20))
	sparks.Size = NumberSequence.new(0.12, 0.02)
	sparks.Lifetime = NumberRange.new(0.35, 0.6)
	sparks.Speed = NumberRange.new(1.2, 2.5)
	sparks.Rate = 40
	sparks.Parent = part

	TweenService:Create(part, TweenInfo.new(0.36, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Color = Color3.fromRGB(12, 9, 9),
		Size = Vector3.new(0.18, 0.02, 0.14),
		Transparency = 1,
	}):Play()

	CardView.AnimateBurnDeath(card3D.cardRoot)
	if part.Parent then
		part:Destroy()
	end
end

local function animate3DCardDevour(card3D: BoardCard3D?, feederSlotPart: BasePart?)
	if not card3D or not card3D.part.Parent then
		return
	end
	if card3D.shieldHalo and card3D.shieldHalo.Parent then
		card3D.shieldHalo:Destroy()
	end
	if card3D.rjHalo and card3D.rjHalo.Parent then
		card3D.rjHalo:Destroy()
	end
	local part = card3D.part
	part.CanQuery = false
	local startPos = part.Position
	local feederPos = if feederSlotPart then feederSlotPart.Position else startPos

	-- Tear/shake the prey briefly before pulling it underneath the Gluttony card
	spawn3DFloatingPopup(startPos + Vector3.new(0, 0.34, 0), "🍖 DEVORADA!", ThemeConfig.SinColors.Gluttony)
	for _, dx in { -0.09, 0.09, -0.06, 0.05 } do
		if part.Parent then
			part.CFrame = card3D.baseCFrame * CFrame.Angles(0, math.rad(dx * 80), 0) + Vector3.new(dx, 0.14, 0)
			part.Color = Color3.fromRGB(148, 86, 46)
		end
		task.wait(0.04)
	end

	-- Slide enemy card smoothly underneath the Gluttony card & shrink as it is devoured
	local underCF = CFrame.new(feederPos.X, math.max(0.02, feederPos.Y - 0.02), feederPos.Z) * CFrame.Angles(0, math.rad(28), 0)
	local pullTw = TweenService:Create(part, TweenInfo.new(0.24, Enum.EasingStyle.Cubic, Enum.EasingDirection.In), {
		CFrame = underCF,
		Size = Vector3.new(0.32, 0.02, 0.24),
		Color = Color3.fromRGB(48, 28, 16),
		Transparency = 0.55,
	})
	pullTw:Play()
	pullTw.Completed:Wait()

	-- Mini paper shred + golden-yellow gluttony burst at devour point
	local fxParent = part.Parent or Workspace
	for i = 1, 14 do
		local ang = ((i - 1) / 14) * math.pi * 2 + (math.random() - 0.5) * 0.4
		local dist = 0.42 + math.random() * 0.58
		local chip = Instance.new("Part")
		chip.Name = "GluttonyPaperShred"
		chip.Anchored = true
		chip.CanCollide = false
		chip.CanQuery = false
		chip.Material = Enum.Material.Cardboard
		chip.Color = if i % 3 == 0 then ThemeConfig.SinColors.Gluttony else ThemeConfig.Colors.AgedPaper
		chip.Size = Vector3.new(math.random(8, 16) * 0.014, 0.02, math.random(8, 16) * 0.014)
		chip.CFrame = CFrame.new(feederPos + Vector3.new(0, 0.12, 0)) * CFrame.Angles(math.random(), math.random(), math.random())
		chip.Parent = fxParent

		local dest = Vector3.new(feederPos.X + math.cos(ang) * dist, feederPos.Y + 0.28 + math.random() * 0.45, feederPos.Z + math.sin(ang) * dist)
		local cTw = TweenService:Create(chip, TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(dest) * CFrame.Angles(math.random() * 4, math.random() * 4, 0),
			Transparency = 1,
		})
		cTw:Play()
		cTw.Completed:Connect(function()
			if chip.Parent then chip:Destroy() end
		end)
	end
	spawn3DFloatingPopup(feederPos + Vector3.new(0, 0.42, 0), "+1 🦴 Osso", Color3.fromRGB(255, 228, 108))
	CameraController.Shake(0.08, 0.16)
	AudioController.PlaySFX("Confirm", 0.92, 0.42)
	if part.Parent then
		part:Destroy()
	end
end

local function animate3DFierceBite(targetSlotPart: BasePart?, dmg: number)
	if not targetSlotPart then
		return
	end
	local room = getRoom()
	local board = if room then room:FindFirstChild("CombatBoard3D") else nil
	local fxParent: Instance = if board then board else Workspace
	local hitPos = targetSlotPart.Position + Vector3.new(0, 0.18, 0)

	local jawParts: { Part } = {}
	local function makeJaw(name: string, zOffset: number, yOffset: number, pitchDeg: number, fangSign: number): Part
		local bar = Instance.new("Part")
		bar.Name = name
		bar.Anchored = true
		bar.CanCollide = false
		bar.CanQuery = false
		bar.Material = Enum.Material.SmoothPlastic
		bar.Color = Color3.fromRGB(58, 14, 16)
		bar.Size = Vector3.new(1.08, 0.16, 0.22)
		bar.CFrame = CFrame.new(hitPos + Vector3.new(0, yOffset, zOffset)) * CFrame.Angles(math.rad(pitchDeg), 0, 0)
		bar.Parent = fxParent
		table.insert(jawParts, bar)

		for _, fx in { -0.38, -0.19, 0, 0.19, 0.38 } do
			local fang = Instance.new("Part")
			fang.Name = "Fang"
			fang.Anchored = true
			fang.CanCollide = false
			fang.CanQuery = false
			fang.Material = Enum.Material.Neon
			fang.Color = Color3.fromRGB(248, 240, 224)
			fang.Size = Vector3.new(0.08, 0.26, 0.08)
			fang.CFrame = bar.CFrame * CFrame.new(fx, fangSign * 0.16, 0)
			fang.Parent = fxParent
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = bar
			weld.Part1 = fang
			weld.Parent = bar
			fang.Anchored = false
			table.insert(jawParts, fang)
		end
		return bar
	end

	local upperJaw = makeJaw("FierceUpperJaw", -0.32, 0.62, 28, -1)
	local lowerJaw = makeJaw("FierceLowerJaw", 0.32, 0.30, -28, 1)

	local snapUp = TweenService:Create(upperJaw, TweenInfo.new(0.10, Enum.EasingStyle.Exponential, Enum.EasingDirection.In), {
		CFrame = CFrame.new(hitPos + Vector3.new(0, 0.20, -0.08)),
	})
	local snapLow = TweenService:Create(lowerJaw, TweenInfo.new(0.10, Enum.EasingStyle.Exponential, Enum.EasingDirection.In), {
		CFrame = CFrame.new(hitPos + Vector3.new(0, 0.14, 0.08)),
	})
	snapUp:Play()
	snapLow:Play()
	snapUp.Completed:Wait()

	-- Bite closed: red blood & spark burst explosion around struck card
	AudioController.PlaySFX("Cancel", 0.65, 0.55)
	CameraController.Shake(0.18, 0.28)
	spawn3DFloatingPopup(hitPos + Vector3.new(0, 0.42, 0), `🐺 MORDIDA FEROZ! -{dmg}♥`, Color3.fromRGB(255, 58, 58))
	for i = 1, 18 do
		local ang = ((i - 1) / 18) * math.pi * 2 + (math.random() - 0.5) * 0.35
		local dist = 0.48 + math.random() * 0.66
		local shard = Instance.new("Part")
		shard.Name = "FierceBiteBurst"
		shard.Anchored = true
		shard.CanCollide = false
		shard.CanQuery = false
		shard.Material = if i % 2 == 0 then Enum.Material.Neon else Enum.Material.Cardboard
		shard.Color = if i % 3 == 0 then Color3.fromRGB(255, 118, 72) elseif i % 2 == 0 then Color3.fromRGB(224, 24, 32) else ThemeConfig.Colors.AgedPaper
		shard.Size = Vector3.new(math.random(10, 18) * 0.014, 0.06, math.random(10, 18) * 0.014)
		shard.CFrame = CFrame.new(hitPos) * CFrame.Angles(math.random(), math.random(), math.random())
		shard.Parent = fxParent
		local dest = Vector3.new(hitPos.X + math.cos(ang) * dist, hitPos.Y + 0.34 + math.random() * 0.52, hitPos.Z + math.sin(ang) * dist)
		local sTw = TweenService:Create(shard, TweenInfo.new(0.40, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(dest) * CFrame.Angles(math.random() * 5, math.random() * 5, 0),
			Transparency = 1,
		})
		sTw:Play()
		sTw.Completed:Connect(function()
			if shard.Parent then shard:Destroy() end
		end)
	end
	task.wait(0.14)
	for _, jp in jawParts do
		if jp.Parent then
			jp:Destroy()
		end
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
		local adv = if balance > 0 then `Você +{balance}` elseif balance < 0 then `Oponente +{math.abs(balance)}` else "Equilibrada (0)"
		_scaleLabel.Text = `⚖ {adv} / 5`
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
		local catB = snap.catBlood or 0
		if catB > 0 then
			_resourceLabel.Text = `🩸 {snap.blood} (+{catB} Gato)   🦴 {snap.bones}   •   Turno {snap.turn}`
		else
			_resourceLabel.Text = `🩸 {snap.blood}   🦴 {snap.bones}   •   Turno {snap.turn}`
		end
	end
	if _candlesLabel then
		local icons = string.rep("🕯", curCandles) .. string.rep("✕", math.max(0, maxC - curCandles))
		if snap.isBoss then
			if snap.bossSinId == "Greed" and (snap.bossPhase or 1) >= 2 then
				_candlesLabel.Text = `Velas: {icons}   •   Avareza (Fase 2) • Cofre {snap.greedVaultPoints or 0}/3`
			else
				_candlesLabel.Text = `Velas: {icons}   •   {snap.bossName or "Chefe"} (Fase {snap.bossPhase or 1}/2)`
			end
		elseif snap.isAmbush and snap.totemName and snap.totemSigil then
			_candlesLabel.Text = `Velas: {icons}   •   ⚠ {snap.totemName} ({snap.totemSigil})`
		else
			_candlesLabel.Text = `Velas: {icons}`
		end
		_candlesLabel.TextColor3 = if curCandles <= 1 or snap.isAmbush then ThemeConfig.Colors.BloodCrimson else ThemeConfig.Colors.CandleAmber
	end
	if snap.isBoss and snap.bossSinId == "Greed" then
		GreedSceneryController.SetState(snap.bossPhase or 1, snap.greedVaultPoints or 0)
	end

	if _statusLabel then
		_statusLabel.Visible = (_tutorialHooks == nil)
		if snap.phase == "Draw" then
			_statusLabel.Text = "Compre 1 carta do monte ou pegue 1 Esquilo."
		elseif _sacrificeMode then
			_statusLabel.Text = if isGamepadActive()
				then "Sacrifício Contínuo: Escolha sua criatura ([A] Sacrificar • [B] Sair)."
				else "Sacrifício Contínuo: Clique em criaturas suas ou em CANCELAR."
		elseif _selectedCardUid then
			_statusLabel.Text = if isGamepadActive()
				then "Escolha um espaço vazio (◀/▶) e aperte [A] para confirmar."
				else "Passe o mouse nos espaços frontais e clique para invocar."
		else
			_statusLabel.Text = "Escolha uma carta da mão ou clique no Sino na mesa."
		end
	end
	syncPadCombatHelpContext(snap)
	snapPadLaneToValid(snap, _sacrificeMode, _selectedCardUid ~= nil)

	for lane = 1, 4 do
		local pCard = getLaneCard(snap.playerLanes, lane)
		local eCard = getLaneCard(snap.enemyLanes, lane)
		local isSleeping = pCard ~= nil and snap.sleepingUids ~= nil and snap.sleepingUids[pCard.uid] == true
		local isEnemySleeping = eCard ~= nil and snap.sleepingUids ~= nil and snap.sleepingUids[eCard.uid] == true
		local pBleeding = pCard ~= nil and snap.bleedingUids ~= nil and snap.bleedingUids[pCard.uid] == true
		local eBleeding = eCard ~= nil and snap.bleedingUids ~= nil and snap.bleedingUids[eCard.uid] == true
		local pPoison = if pCard and snap.poisonStacks then (snap.poisonStacks[pCard.uid] or 0) else 0
		local ePoison = if eCard and snap.poisonStacks then (snap.poisonStacks[eCard.uid] or 0) else 0
		local pShielded = pCard ~= nil and snap.shieldedUids ~= nil and snap.shieldedUids[pCard.uid] == true
		local eShielded = eCard ~= nil and snap.shieldedUids ~= nil and snap.shieldedUids[eCard.uid] == true
		local pBurrowed = pCard ~= nil and snap.burrowedUids ~= nil and snap.burrowedUids[pCard.uid] == true
		local eBurrowed = eCard ~= nil and snap.burrowedUids ~= nil and snap.burrowedUids[eCard.uid] == true
		local pExhaustedSac = isCardExhaustedSacrifice(snap, pCard)
		render3DCardAtSlot(_queueCards3D, lane, _queueSlotParts[lane], getLaneCard(snap.enemyQueue, lane), true, false, false, 0, false, false, false)
		render3DCardAtSlot(_enemyCards3D, lane, _enemySlotParts[lane], eCard, false, isEnemySleeping, eBleeding, ePoison, eShielded, eBurrowed, false)
		render3DCardAtSlot(_playerCards3D, lane, _playerSlotParts[lane], pCard, false, isSleeping, pBleeding, pPoison, pShielded, pBurrowed, pExhaustedSac)
	end
	refreshPlayerLaneHighlights()
	if snap.pendingEnvyCopy and _openEnvyCopyModalFn and _gui and _gui.Enabled and not _bossIntroPlaying and not _animating and not _gui:FindFirstChild("EnvyCopyModal") then
		_openEnvyCopyModalFn(snap.pendingEnvyCopy)
	elseif snap.pendingTutorPick and snap.drawPilePreview and #snap.drawPilePreview > 0 and _openDeckPickerFn and _gui and not _gui:FindFirstChild("TricksterDrawModal") then
		_openDeckPickerFn(snap.drawPilePreview, "VASCULHAR (PEGA-RABUDA) — ESCOLHA UMA CARTA DO MONTE", "Tutor")
	elseif not _bossIntroPlaying and not _greedUiBusy and not _animating and _gui and _gui.Enabled then
		if snap.pendingGreedSale and _openGreedSaleFn and not _gui:FindFirstChild("GreedSaleModal") then
			_openGreedSaleFn(snap.pendingGreedSale)
		elseif snap.pendingGreedToll and _openGreedTollFn and not _gui:FindFirstChild("GreedTollModal") then
			_openGreedTollFn(snap.pendingGreedToll)
		elseif not _gui:FindFirstChild("EnvyCopyModal") and not _gui:FindFirstChild("TricksterDrawModal") and not _gui:FindFirstChild("CardZoomModal") and not _gui:FindFirstChild("GreedTollModal") and not _gui:FindFirstChild("GreedSaleModal") and not (_resultModal and _resultModal.Visible) then
			GamepadController.ClearFocus()
		end
	elseif _gui and not _gui:FindFirstChild("EnvyCopyModal") and not _gui:FindFirstChild("TricksterDrawModal") and not _gui:FindFirstChild("CardZoomModal") and not _gui:FindFirstChild("GreedTollModal") and not _gui:FindFirstChild("GreedSaleModal") and not (_resultModal and _resultModal.Visible) then
		GamepadController.ClearFocus()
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
			v.root.ClipsDescendants = false

			-- Hover/selection highlight: the card grows a little and rises above its neighbours
			local hoverScale = Instance.new("UIScale")
			hoverScale.Name = "HandHoverScale"
			hoverScale.Scale = if _selectedCardUid == card.uid then HAND_SELECTED_SCALE else 1
			hoverScale.Parent = v.root
			wrapper.ZIndex = if _selectedCardUid == card.uid then 90 else idx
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
				unresolvedEnvy = isUnresolvedEnvy(card),
			})

			if idx <= 9 then
				local keyBadge = Instance.new("TextLabel")
				keyBadge.Name = "HotkeyBadge"
				keyBadge.Size = UDim2.fromOffset(20, 20)
				keyBadge.AnchorPoint = Vector2.new(0.5, 1)
				keyBadge.Position = UDim2.new(0.5, 0, 0, -3)
				keyBadge.BackgroundColor3 = ThemeConfig.Colors.DarkWood
				keyBadge.BackgroundTransparency = 0.1
				keyBadge.BorderSizePixel = 0
				keyBadge.Font = ThemeConfig.Fonts.Mono
				keyBadge.Text = tostring(idx)
				keyBadge.TextColor3 = ThemeConfig.Colors.CandleAmber
				keyBadge.TextSize = 14
				keyBadge.ZIndex = 60
				Instance.new("UICorner", keyBadge).CornerRadius = UDim.new(1, 0)
				local badgeStroke = Instance.new("UIStroke")
				badgeStroke.Color = ThemeConfig.Colors.CandleAmber
				badgeStroke.Thickness = 1
				badgeStroke.Transparency = 0.35
				badgeStroke.Parent = keyBadge
				keyBadge.Parent = v.root
			end

			local isRare = isRareCard(card)
			local sinGlowCols = getSinCardGlowColors(card)
			local isSelected = (_selectedCardUid == card.uid)
			local rareGlow: Frame? = nil
			if isRare or sinGlowCols then
				local rg = Instance.new("Frame")
				rg.Name = "RareHandGlow"
				rg.Size = UDim2.new(1, 8, 1, 8)
				rg.Position = UDim2.fromScale(0.5, 0.5)
				rg.AnchorPoint = Vector2.new(0.5, 0.5)
				rg.BackgroundTransparency = 1
				rg.BorderSizePixel = 0
				rg.ZIndex = 1
				rg.Parent = v.root
				Instance.new("UICorner", rg).CornerRadius = UDim.new(0, 8)
				local rgStroke = Instance.new("UIStroke")
				rgStroke.Name = "RareGlowStroke"
				rgStroke.Color = if sinGlowCols then sinGlowCols.light else Color3.fromRGB(255, 226, 48)
				rgStroke.Thickness = if sinGlowCols then 5.0 else 4.5
				rgStroke.Transparency = 0.28
				rgStroke.Parent = rg
				if sinGlowCols then
					local sGrad = Instance.new("UIGradient")
					sGrad.Name = "SinGlowGradient"
					sGrad.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, sinGlowCols.light),
						ColorSequenceKeypoint.new(0.5, sinGlowCols.dark),
						ColorSequenceKeypoint.new(1, sinGlowCols.light),
					})
					sGrad.Parent = rgStroke
				end
				rareGlow = rg
			end

			local stroke = v.root:FindFirstChildOfClass("UIStroke")
			if stroke and isSelected then
				stroke.Color = ThemeConfig.Colors.CandleAmber
				stroke.Thickness = 3.5
			elseif stroke and sinGlowCols then
				stroke.Color = sinGlowCols.light
				stroke.Thickness = 2.8
			elseif stroke and isRare then
				stroke.Color = Color3.fromRGB(255, 228, 68)
				stroke.Thickness = 2.6
			end

			local visual: HandCardVisual = {
				uid = card.uid,
				cardRoot = v.root,
				wrapper = wrapper,
				basePosition = UDim2.new(0.5, 0, 0.5, archY),
				baseRotation = baseRot,
				phase = idx * 1.1,
				rareGlow = rareGlow,
			}
			table.insert(_handVisuals, visual)

			wrapper.MouseEnter:Connect(function()
				wrapper.ZIndex = 80
				if _selectedCardUid ~= card.uid then
					TweenService:Create(
						v.root,
						TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ Position = UDim2.new(0.5, 0, 0.5, archY - 34), Rotation = baseRot * 0.2 }
					):Play()
				end
				TweenService:Create(
					hoverScale,
					TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Scale = HAND_HOVER_SCALE }
				):Play()
				AudioController.PlaySFX("Hover", 1.05 + idx * 0.03, 0.22)
			end)

			wrapper.MouseLeave:Connect(function()
				local selectedNow = (_selectedCardUid == card.uid)
				wrapper.ZIndex = if selectedNow then 90 else idx
				TweenService:Create(
					hoverScale,
					TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Scale = if selectedNow then HAND_SELECTED_SCALE else 1 }
				):Play()
				if not selectedNow then
					TweenService:Create(
						v.root,
						TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ Position = visual.basePosition, Rotation = visual.baseRotation }
					):Play()
				end
			end)

			wrapper.Activated:Connect(function()
				if CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then
					return
				end
				if _qol.activateHand then
					_qol.activateHand(card)
				end
			end)
		end
	end

	_qol.activateHand = function(card: CardInstance)
		if _animating or not _snapshot or _snapshot.phase ~= "Action" then
			if _tutorialHooks and _snapshot and _snapshot.phase == "Draw" then
				_tutorialHooks.onSelectCard(card)
			end
			return
		end
		if _tutorialHooks and not _tutorialHooks.onSelectCard(card) then
			AudioController.PlaySFX("Cancel", 0.85, 0.3)
			return
		end
		_sacrificeMode = false
		if _selectedCardUid == card.uid then
			_selectedCardUid = nil
		else
			_selectedCardUid = card.uid
			if card.resourceType == "Blood" and (_snapshot.blood + (_snapshot.catBlood or 0)) < card.cost then
				local hasAlly = false
				for l = 1, 4 do
					if isLaneSacrificeable(_snapshot, l) then
						hasAlly = true
						break
					end
				end
				if hasAlly then
					_sacrificeMode = true
				end
			end
		end
		snapPadLaneToValid(_snapshot, _sacrificeMode, _selectedCardUid ~= nil)
		AudioController.PlaySFX("Confirm", 1.1, 0.35)
		applySnapshotToUI(_snapshot)
	end

	if #snap.hand > 0 then
		_qol.padHandIdx = math.clamp(_qol.padHandIdx, 1, #snap.hand)
	else
		_qol.padHandIdx = 1
	end

	local isDraw = snap.phase == "Draw"
	local isAction = snap.phase == "Action"
	local padOn = isGamepadActive()
	if _drawDeckBtn then
		_drawDeckBtn.Visible = isDraw and snap.drawPileCount > 0
		_drawDeckBtn.Text = if padOn then `[A] MONTE ({snap.drawPileCount})` else `MONTE ({snap.drawPileCount})`
	end
	if _drawSquirrelBtn then
		_drawSquirrelBtn.Visible = isDraw
		_drawSquirrelBtn.Text = if padOn then "[X] ESQUILO" else "ESQUILO"
	end
	if _drawPromptBanner and _drawPromptText then
		_drawPromptBanner.Visible = isDraw and (_tutorialHooks == nil)
		_drawPromptBanner.Size = if padOn then UDim2.new(0, 560, 0, 74) else UDim2.new(0, 520, 0, 42)
		if isDraw then
			if padOn then
				_drawPromptText.Text = if snap.drawPileCount > 0
					then "FASE DE COMPRA:   [A] Comprar do MONTE   •   [X] Pegar ESQUILO"
					else "MONTE VAZIO:   Aperte [X] ou [A] para pegar um ESQUILO"
			else
				_drawPromptText.Text = if snap.drawPileCount > 0
					then "FASE DE COMPRA: Clique em MONTE ou ESQUILO à direita"
					else "MONTE VAZIO: Clique em ESQUILO à direita"
			end
			if _drawPromptGlyphs then
				for _, ch in _drawPromptGlyphs:GetChildren() do
					if not ch:IsA("UIListLayout") then
						ch:Destroy()
					end
				end
				_drawPromptGlyphs.Visible = padOn
				if padOn then
					local function addPromptChip(kc: Enum.KeyCode, lblTxt: string)
						local chip = Instance.new("Frame")
						chip.Size = UDim2.fromOffset(146, 26)
						chip.BackgroundColor3 = Color3.fromRGB(36, 24, 16)
						chip.BorderSizePixel = 0
						chip.Parent = _drawPromptGlyphs
						Instance.new("UICorner", chip).CornerRadius = UDim.new(0, 5)
						local cs = Instance.new("UIStroke")
						cs.Color = ThemeConfig.Colors.CandleAmber
						cs.Thickness = 1.2
						cs.Parent = chip
						local okImg, img = pcall(function() return UserInputService:GetImageForKeyCode(kc) end)
						if okImg and type(img) == "string" and img ~= "" then
							local ic = Instance.new("ImageLabel")
							ic.Size = UDim2.fromOffset(22, 22)
							ic.Position = UDim2.new(0, 6, 0.5, 0)
							ic.AnchorPoint = Vector2.new(0, 0.5)
							ic.BackgroundTransparency = 1
							ic.Image = img
							ic.Parent = chip
						end
						local tl = Instance.new("TextLabel")
						tl.Size = UDim2.new(1, -34, 1, 0)
						tl.Position = UDim2.fromOffset(32, 0)
						tl.BackgroundTransparency = 1
						tl.Font = ThemeConfig.Fonts.Mono
						tl.Text = lblTxt
						tl.TextColor3 = ThemeConfig.Colors.CandleAmber
						tl.TextSize = 13
						tl.TextXAlignment = Enum.TextXAlignment.Left
						tl.Parent = chip
					end
					if snap.drawPileCount > 0 then
						addPromptChip(Enum.KeyCode.ButtonA, "MONTE")
					end
					addPromptChip(Enum.KeyCode.ButtonX, "ESQUILO")
				end
			end
		end
	end
	if _sacrificeBtn then
		_sacrificeBtn.Visible = isAction
		_sacrificeBtn.Text = if _sacrificeMode then "CANCELAR" else "SACRIFICAR"
	end
	if _endTurnBtn then
		_endTurnBtn.Visible = isAction
	end

	if _coinHudBadge and _coinHudLabel then
		local isTut = (_tutorialHooks ~= nil)
		_coinHudBadge.Visible = not isTut
		if not isTut and not _spoilsPlayed then
			local g = snap.gold or 0
			local aw = if snap.phase == "Victory" then (snap.goldAwarded or 0) else 0
			_coinHudLabel.Text = tostring(math.max(0, g - aw))
		end
	end

	if _resultModal and _resultLabel then
		if _tutorialHooks then
			_resultModal.Visible = false
		elseif snap.phase == "Victory" then
			local awarded = snap.goldAwarded or 0
			local finalGold = snap.gold or 0
			if not _spoilsPlayed and (awarded > 0 or (snap.isBoss and snap.bossSinId and not _bossDefeatSpoke)) then
				_spoilsPlayed = true
				_resultModal.Visible = false
				task.spawn(function()
					task.wait()
					if snap.isBoss and snap.bossSinId and not _bossDefeatSpoke then
						_bossDefeatSpoke = true
						local bDef = BossConfig.Get(snap.bossSinId)
						if bDef and #bDef.defeatLines > 0 then
							DialogueController.PlaySequence(bDef.name, bDef.color, bDef.defeatLines)
						end
					end
					if awarded > 0 and _spoilsLayer and _gui and _gui.Enabled then
						_spoilsLayer:ClearAllChildren()
						local startGold = math.max(0, finalGold - awarded)
						if _coinHudLabel then
							_coinHudLabel.Text = tostring(startGold)
						end

						local banner = Instance.new("Frame")
						banner.Size = UDim2.new(0, 350, 0, 114)
						banner.Position = UDim2.fromScale(0.5, 0.44)
						banner.AnchorPoint = Vector2.new(0.5, 0.5)
						banner.ZIndex = 36
						UIStyleUtil.StyleParchmentPanel(banner, ThemeConfig.Colors.CandleAmber)
						banner.Parent = _spoilsLayer

						local bScale = Instance.new("UIScale")
						bScale.Scale = 0.72
						bScale.Parent = banner
						TweenService:Create(bScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

						local bTitle = Instance.new("TextLabel")
						bTitle.Size = UDim2.new(0.92, 0, 0, 32)
						bTitle.Position = UDim2.new(0.5, 0, 0.14, 0)
						bTitle.AnchorPoint = Vector2.new(0.5, 0)
						bTitle.BackgroundTransparency = 1
						bTitle.Font = ThemeConfig.Fonts.Title
						bTitle.Text = "ESPÓLIOS DA VITÓRIA"
						bTitle.TextColor3 = ThemeConfig.Colors.CandleAmber
						bTitle.TextScaled = true
						bTitle.ZIndex = 37
						bTitle.Parent = banner

						local bAmt = Instance.new("TextLabel")
						bAmt.Size = UDim2.new(0.92, 0, 0, 44)
						bAmt.Position = UDim2.new(0.5, 0, 0.48, 0)
						bAmt.AnchorPoint = Vector2.new(0.5, 0)
						bAmt.BackgroundTransparency = 1
						bAmt.Font = ThemeConfig.Fonts.Mono
						bAmt.Text = `🪙 +{awarded} Moedas de Ouro`
						bAmt.TextColor3 = Color3.fromRGB(255, 224, 112)
						bAmt.TextScaled = true
						bAmt.ZIndex = 37
						bAmt.Parent = banner

						AudioController.PlaySFX("Confirm", 1.15, 0.45)

						local layerAbs = _spoilsLayer.AbsolutePosition
						local layerSize = _spoilsLayer.AbsoluteSize
						local targetCenter = if _coinHudBadge
							then (_coinHudBadge.AbsolutePosition + _coinHudBadge.AbsoluteSize * 0.5) - layerAbs
							else Vector2.new(layerSize.X - 70, 28)

						local coinCount = math.clamp(awarded, 5, 10)
						for i = 1, coinCount do
							local coin = Instance.new("Frame")
							coin.Size = UDim2.new(0, 30, 0, 30)
							local angle = ((i - 1) / coinCount) * math.pi * 2
							local startX = layerSize.X * 0.5 + math.cos(angle) * 68
							local startY = layerSize.Y * 0.44 + 48 + math.sin(angle) * 26
							coin.Position = UDim2.fromOffset(startX, startY)
							coin.AnchorPoint = Vector2.new(0.5, 0.5)
							coin.BackgroundColor3 = Color3.fromRGB(246, 198, 72)
							coin.BorderSizePixel = 0
							coin.ZIndex = 38
							coin.Parent = _spoilsLayer
							Instance.new("UICorner", coin).CornerRadius = UDim.new(1, 0)
							local cStroke = Instance.new("UIStroke")
							cStroke.Color = Color3.fromRGB(255, 240, 170)
							cStroke.Thickness = 2
							cStroke.Parent = coin
							local cLbl = Instance.new("TextLabel")
							cLbl.Size = UDim2.fromScale(1, 1)
							cLbl.BackgroundTransparency = 1
							cLbl.Font = ThemeConfig.Fonts.Title
							cLbl.Text = "🪙"
							cLbl.TextScaled = true
							cLbl.ZIndex = 39
							cLbl.Parent = coin

							local cScale = Instance.new("UIScale")
							cScale.Scale = 0.2
							cScale.Parent = coin
							TweenService:Create(cScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

							task.delay(0.45 + (i - 1) * 0.065, function()
								if not coin.Parent then
									return
								end
								local flyTw = TweenService:Create(coin, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
									Position = UDim2.fromOffset(targetCenter.X, targetCenter.Y),
									Size = UDim2.new(0, 18, 0, 18),
									Rotation = 180,
								})
								flyTw:Play()
								flyTw.Completed:Connect(function()
									if coin.Parent then
										coin:Destroy()
									end
									if _coinHudLabel then
										local frac = i / coinCount
										_coinHudLabel.Text = tostring(math.round(startGold + awarded * frac))
									end
									if _coinHudBadge then
										local badgeScale = _coinHudBadge:FindFirstChildOfClass("UIScale") or Instance.new("UIScale", _coinHudBadge)
										badgeScale.Scale = 1.18
										TweenService:Create(badgeScale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
									end
									AudioController.PlaySFX("Hover", 1.25 + i * 0.03, 0.22)
								end)
							end)
						end

						task.wait(0.45 + coinCount * 0.065 + 0.50)
						if _spoilsLayer then
							_spoilsLayer:ClearAllChildren()
						end
					end
					if _resultModal and _resultLabel and _gui and _gui.Enabled and _snapshot and _snapshot.phase == "Victory" then
						_resultLabel.Text = `VITÓRIA!\nEspólios recolhidos: +{awarded} Ouro\nA balança pendeu ao seu favor.`
						_resultLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
						_resultModal.Visible = true
						local exBtn = _resultModal:FindFirstChild("CONTINUARButton") :: GuiObject?
						GamepadController.FocusFirst(_resultModal, exBtn)
					end
				end)
			else
				_resultLabel.Text = if awarded > 0
					then `VITÓRIA!\nEspólios recolhidos: +{awarded} Ouro\nA balança pendeu ao seu favor.`
					else "VITÓRIA!\nA balança pendeu ao seu favor."
				_resultLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
				_resultModal.Visible = true
				local exBtn = _resultModal:FindFirstChild("CONTINUARButton") :: GuiObject?
				GamepadController.FocusFirst(_resultModal, exBtn)
			end
		elseif snap.phase == "Defeat" then
			if curCandles > 1 then
				_resultLabel.Text = `VELA APAGADA!\nVocê perdeu 1 vela (restam {curCandles - 1}), mas o ritual continua.`
				_resultLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
			else
				_resultLabel.Text = "TODAS AS VELAS SE APAGARAM...\nAs sombras reclamaram a mesa."
				_resultLabel.TextColor3 = ThemeConfig.Colors.BloodCrimson
			end
			_resultModal.Visible = true
			local exBtn = _resultModal:FindFirstChild("CONTINUARButton") :: GuiObject?
			GamepadController.FocusFirst(_resultModal, exBtn)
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
	refreshPlayerLaneHighlights()

	local ok, err = pcall(function()
		for idx, ev in nextSnap.events do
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
					local targetPart = if ev.targetLane then _enemySlotParts[ev.targetLane] else nil
					animate3DSlotAttack(_playerCards3D[ev.lane], -0.95, isDirect, targetPart)
					if isDirect and dmg > 0 then
						shownBalance += dmg
						updateBalanceVisual(shownBalance)
						spawnScalePopup(`+{dmg} Balança!`, ThemeConfig.Colors.CandleAmber)
						CameraController.Shake(0.05, 0.14)
						task.wait(0.22)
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
					local targetPart = if ev.targetLane then _playerSlotParts[ev.targetLane] else nil
					animate3DSlotAttack(_enemyCards3D[ev.lane], 0.95, isDirect, targetPart)
					if isDirect and dmg > 0 then
						shownBalance -= dmg
						updateBalanceVisual(shownBalance)
						spawnScalePopup(`-{dmg} Balança!`, ThemeConfig.Colors.BloodCrimson)
						CameraController.Shake(0.09, 0.2)
						flashScreenDamage()
						task.wait(0.22)
					end
				end
			elseif ev.kind == "Damage" and ev.lane then
				local c3d = if ev.side == "Enemy" then _enemyCards3D[ev.lane] else _playerCards3D[ev.lane]
				if c3d and c3d.part.Parent then
					local orig = c3d.baseCFrame
					spawn3DFloatingPopup(c3d.part.Position + Vector3.new(0, 0.3, 0), `-{ev.amount or 0} ♥`, Color3.fromRGB(255, 85, 85))
					task.spawn(function()
						for _, step in { { dx = -0.10, r = -7 }, { dx = 0.10, r = 7 }, { dx = -0.05, r = -4 }, { dx = 0, r = 0 } } do
							if c3d.part.Parent then
								c3d.part.CFrame = (orig + Vector3.new(step.dx, 0.04, 0)) * CFrame.Angles(math.rad(step.r), 0, 0)
							end
							task.wait(0.05)
						end
					end)
					CardView.AnimateTakeDamage(c3d.cardRoot, ev.amount or 0, ev.remainingHealth or 0)
					task.wait(0.12)
				end
			elseif (ev.kind == "Death" or ev.kind == "Sacrifice") and ev.lane then
				AudioController.PlaySFX("Cancel", 0.85, 0.35)
				local store = if ev.side == "Player" then _playerCards3D else _enemyCards3D
				local c3d = store[ev.lane]
				store[ev.lane] = nil
				if c3d then
					local devouredByLane: number? = nil
					if ev.kind == "Death" and ev.side == "Enemy" then
						for scanIdx = idx + 1, math.min(#nextSnap.events, idx + 4) do
							local nxt = nextSnap.events[scanIdx]
							if nxt.kind == "Sigil" and nxt.sigil == "Pecado da Gula" and nxt.targetLane == ev.lane and nxt.lane then
								devouredByLane = nxt.lane
								break
							end
						end
					end
					if devouredByLane then
						animate3DCardDevour(c3d, _playerSlotParts[devouredByLane])
					else
						animate3DCardBurn(c3d, ev.kind == "Sacrifice")
					end
				end
			elseif ev.kind == "Play" then
				AudioController.PlaySFX("Confirm", 1.0, 0.3)
				if ev.side == "Enemy" and ev.lane then
					local advancedCard = getLaneCard(nextSnap.enemyLanes, ev.lane)
					local q3d = _queueCards3D[ev.lane]
					local targetPart = _enemySlotParts[ev.lane]
					if q3d and q3d.part.Parent and targetPart then
						_queueCards3D[ev.lane] = nil
						local destCF = targetPart.CFrame + Vector3.new(0, 0.055, 0)
						local slideTw = TweenService:Create(
							q3d.part,
							TweenInfo.new(0.22, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
							{ CFrame = destCF }
						)
						slideTw:Play()
						slideTw.Completed:Wait()
						if advancedCard then
							q3d.part:Destroy()
							render3DCardAtSlot(_enemyCards3D, ev.lane, targetPart, advancedCard, false)
						else
							-- Card died later in the same turn (e.g. Frágil / Espinhos): keep it in _enemyCards3D until its Attack/Death events play!
							q3d.baseCFrame = destCF
							_enemyCards3D[ev.lane] = q3d
						end
						task.wait(0.08)
					elseif advancedCard and targetPart then
						render3DCardAtSlot(_enemyCards3D, ev.lane, targetPart, advancedCard, false)
						task.wait(0.08)
					end
				end
			elseif ev.kind == "BossDialogue" and ev.text then
				if ev.lane then
					local isSloth = (nextSnap.bossSinId == "Sloth")
					local isEnvy = (nextSnap.bossSinId == "Envy")
					local c3d = if isSloth then _playerCards3D[ev.lane] else _enemyCards3D[ev.lane]
					if c3d and c3d.part.Parent then
						spawn3DFloatingPopup(
							c3d.part.Position + Vector3.new(0, 0.34, 0),
							if isSloth then "💤 Dormiu!" elseif isEnvy then "🪞 Reflexo!" else "🍖 Banquete!",
							if isSloth
								then ThemeConfig.SinColors.Sloth
								elseif isEnvy
								then Color3.fromRGB(186, 72, 255)
								else ThemeConfig.SinColors.Gluttony
						)
					end
				end
				if nextSnap.bossSinId then
					local bDef = BossConfig.Get(nextSnap.bossSinId)
					if bDef then
						DialogueController.PlaySequence(bDef.name, bDef.color, { ev.text })
					end
				end
			elseif ev.kind == "Scale" and (ev.amount or 0) == 0 then
				shownBalance = 0
				updateBalanceVisual(0)
				spawnScalePopup("Fase 2 do Chefe!", ThemeConfig.Colors.CandleAmber)
				CameraController.Shake(0.14, 0.25)
				task.wait(0.28)
			elseif ev.kind == "Sigil" and ev.sigil == "Emboscada Feroz" and ev.targetLane then
				local targetSlotPart = if ev.side == "Player" then _enemySlotParts[ev.targetLane] else _playerSlotParts[ev.targetLane]
				animate3DFierceBite(targetSlotPart, ev.amount or 0)
			elseif ev.kind == "Sigil" and ev.lane and ev.sigil then
				local store = if ev.side == "Player" then _playerCards3D else _enemyCards3D
				local c3d = store[ev.lane]
				if c3d and c3d.part.Parent then
					local popCol = if ev.sigil == "Segurança"
						then Color3.fromRGB(72, 208, 255)
						elseif ev.sigil == "Cavar"
						then Color3.fromRGB(224, 178, 114)
						elseif ev.sigil == "Morte Instantânea"
						then Color3.fromRGB(232, 54, 128)
						elseif ev.sigil == "Veneno"
						then Color3.fromRGB(132, 248, 86)
						elseif ev.sigil == "Usurpar"
						then Color3.fromRGB(182, 108, 255)
						elseif ev.sigil == "Atrapalhão"
						then Color3.fromRGB(246, 196, 78)
						elseif ev.sigil == "Ganância" or ev.sigil == "Renda" or ev.sigil == "Vasculhador" or ev.sigil == "Quebra-nozes" or ev.sigil == "Bolsa de Moedas" or ev.sigil == "Investimento"
						then Color3.fromRGB(255, 224, 68)
						elseif ev.sigil == "Romeu e Julieta"
						then Color3.fromRGB(255, 112, 214)
						elseif ev.sigil == "Chamariz"
						then Color3.fromRGB(255, 218, 56)
						else ThemeConfig.Colors.CandleAmber
					spawn3DFloatingPopup(c3d.part.Position + Vector3.new(0, 0.28, 0), ev.sigil .. "!", popCol)
					if (ev.sigil == "Quebra-nozes" or ev.sigil == "Renda" or ev.sigil == "Vasculhador" or ev.sigil == "Bolsa de Moedas") and (ev.amount or 0) > 0 and ev.side == "Player" then
						spawn3DFloatingPopup(c3d.part.Position + Vector3.new(0, 0.44, 0), `+{ev.amount} 🪙 Ouro!`, Color3.fromRGB(255, 224, 72))
						if _flyCoinsFn then
							_flyCoinsFn(ev.amount or 1, Vector2.new(0.50, 0.62))
						end
					end
					if ev.sigil == "Cavar" and string.find(ev.text or "", "escondeu") then
						c3d.isBurrowed = true
						task.spawn(function()
							if c3d.part.Parent then
								local flipOut = TweenService:Create(c3d.part, TweenInfo.new(0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
									CFrame = c3d.baseCFrame * CFrame.Angles(0, 0, math.rad(90)) + Vector3.new(0, 0.28, 0),
								})
								flipOut:Play()
								flipOut.Completed:Wait()
							end
							if c3d.part.Parent then
								CardView.SetBurrowedVisual(c3d.cardRoot, true)
								c3d.part.Color = Color3.fromRGB(166, 134, 92)
								c3d.part.CFrame = c3d.baseCFrame * CFrame.Angles(0, 0, math.rad(-90)) + Vector3.new(0, 0.28, 0)
								TweenService:Create(c3d.part, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
									CFrame = c3d.baseCFrame - Vector3.new(0, 0.02, 0),
								}):Play()
							end
						end)
					elseif ev.sigil == "Atrapalhão" then
						local pNew = getLaneCard(nextSnap.playerLanes, ev.lane)
						local eNew = getLaneCard(nextSnap.enemyLanes, ev.lane)
						render3DCardAtSlot(_playerCards3D, ev.lane, _playerSlotParts[ev.lane], pNew, false)
						render3DCardAtSlot(_enemyCards3D, ev.lane, _enemySlotParts[ev.lane], eNew, false)
						CameraController.Shake(0.08, 0.16)
						task.wait(0.16)
					elseif ev.sigil == "Segurança" and string.find(ev.text or "", "anulou") then
						c3d.hasShield = false
						if c3d.shieldHalo and c3d.shieldHalo.Parent then
							c3d.shieldHalo:Destroy()
							c3d.shieldHalo = nil
						end
					end
				elseif ev.sigil == "Toque de Midas" and (ev.amount or 0) > 0 then
					local eSlot = _enemySlotParts[ev.lane]
					if eSlot then
						spawnRareYellowExplosion3D(eSlot.Position + Vector3.new(0, 0.14, 0))
						spawn3DFloatingPopup(eSlot.Position + Vector3.new(0, 0.42, 0), `💀 +{ev.amount} 🪙 OURO!`, Color3.fromRGB(255, 224, 72))
					end
					if _flyCoinsFn then
						_flyCoinsFn(ev.amount or 25, Vector2.new(0.50, 0.38))
					end
				elseif ev.sigil == "Pecado da Avareza" and (ev.amount or 0) > 0 then
					local pSlot = _playerSlotParts[ev.lane]
					if pSlot then
						spawn3DFloatingPopup(pSlot.Position + Vector3.new(0, 0.38, 0), `+{ev.amount} 🦴 +{ev.amount} 🪙`, Color3.fromRGB(255, 224, 72))
					end
					if _flyCoinsFn then
						_flyCoinsFn(ev.amount or 1, Vector2.new(0.50, 0.62))
					end
				elseif ev.sigil == "Ouro" and (ev.amount or 0) > 0 then
					local slotP = _playerSlotParts[ev.lane]
					if slotP then
						spawn3DFloatingPopup(slotP.Position + Vector3.new(0, 0.35, 0), `+{ev.amount} 🪙 Ouro!`, Color3.fromRGB(255, 224, 72))
					end
					if _flyCoinsFn then
						_flyCoinsFn(ev.amount or 10, Vector2.new(0.50, 0.62))
					end
				elseif ev.sigil == "Bolsa de Moedas" and (ev.amount or 0) > 0 then
					local slotP = _playerSlotParts[ev.lane]
					if slotP then
						spawnRareYellowExplosion3D(slotP.Position + Vector3.new(0, 0.14, 0))
						spawn3DFloatingPopup(slotP.Position + Vector3.new(0, 0.38, 0), `+{ev.amount} 🪙 Bolsa de Moedas!`, Color3.fromRGB(255, 224, 72))
					end
					if _flyCoinsFn then
						_flyCoinsFn(ev.amount or 10, Vector2.new(0.50, 0.62))
					end
				elseif ev.sigil == "Estátua de Ouro" then
					local eSlot = _enemySlotParts[ev.lane]
					if eSlot then
						spawnRareYellowExplosion3D(eSlot.Position + Vector3.new(0, 0.14, 0))
						spawn3DFloatingPopup(eSlot.Position + Vector3.new(0, 0.38, 0), "🗿 ESTÁTUA DE OURO!", Color3.fromRGB(255, 224, 62))
					end
					GreedSceneryController.PlayVaultDepositAnimation(ev.amount or 0, true)
					CameraController.Shake(0.14, 0.25)
					task.wait(0.28)
				end
			elseif ev.kind == "Sigil" and ev.sigil == "Cofre" then
				GreedSceneryController.PlayVaultDepositAnimation(ev.amount or 0, false)
				AudioController.PlaySFX("Hover", 1.1, 0.3)
				if _statusLabel and ev.text then
					_statusLabel.Text = ev.text
				end
				task.wait(0.32)
			elseif ev.kind == "Turn" and ev.side == "Enemy" and ev.lane then
				local queuedCard = getLaneCard(nextSnap.enemyQueue, ev.lane)
				if queuedCard then
					render3DCardAtSlot(_queueCards3D, ev.lane, _queueSlotParts[ev.lane], queuedCard, true)
					task.wait(0.06)
				end
			end
		end
	end)
	if not ok then
		warn("[CombatController] Turn sequence error:", err)
	end

	_animating = false
	applySnapshotToUI(nextSnap)

	if nextSnap.isBoss and nextSnap.bossSinId and (nextSnap.bossPhase or 1) > prevBossPhase and nextSnap.phase ~= "Victory" and nextSnap.phase ~= "Defeat" then
		_bossIntroPlaying = true
		BossVisualController.TriggerPhase2()
		if nextSnap.bossSinId == "Greed" then
			GreedSceneryController.SetState(2, nextSnap.greedVaultPoints or 0)
		end
		local bDef = BossConfig.Get(nextSnap.bossSinId)
		if bDef then
			if nextSnap.bossSinId == "Envy" then
				DialogueController.PlaySequence(bDef.name, bDef.color, bDef.phase2Lines, {
					angryShakeFromLine = 2,
					cameraShake = true,
					voicePitch = 0.58,
				})
			else
				DialogueController.PlaySequence(bDef.name, bDef.color, bDef.phase2Lines)
			end
		end
		_bossIntroPlaying = false
		_animating = false
		applySnapshotToUI(nextSnap)
	end

	_animating = false
	refreshPlayerLaneHighlights()
end

local function isPointerOverCombatButton(pos: Vector2): boolean
	if not _gui or not _gui.Enabled then
		return false
	end
	if _resultModal and _resultModal.Visible then
		return true
	end
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return false
	end
	local inset = GuiService:GetGuiInset()
	local objs = playerGui:GetGuiObjectsAtPosition(pos.X - inset.X, pos.Y - inset.Y)
	for _, obj in objs do
		if obj:IsDescendantOf(_gui) and obj:IsA("GuiButton") and obj.Visible then
			return true
		end
	end
	return false
end

local function raycastBoardTarget(screenPos: Vector2): ("Bell" | "Lane" | "EnemyZoom" | "QueueZoom", number?)
	local camera = Workspace.CurrentCamera
	if not camera then
		return "Bell", nil
	end

	local filterList: { Instance } = {}
	for i = 1, 4 do
		if _playerSlotParts[i] then
			table.insert(filterList, _playerSlotParts[i])
		end
		local pCard = _playerCards3D[i]
		if pCard and pCard.part.Parent then
			table.insert(filterList, pCard.part)
		end
		local eCard = _enemyCards3D[i]
		if eCard and eCard.part.Parent then
			table.insert(filterList, eCard.part)
		end
		local qCard = _queueCards3D[i]
		if qCard and qCard.part.Parent then
			table.insert(filterList, qCard.part)
		end
	end
	for _, bp in _bellParts do
		table.insert(filterList, bp)
	end

	if #filterList == 0 then
		return "Bell", nil
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = filterList
	params.IgnoreWater = true

	local ray = camera:ViewportPointToRay(screenPos.X, screenPos.Y)
	local res = Workspace:Raycast(ray.Origin, ray.Direction * 45, params)
	if not res or not res.Instance then
		return "Lane", nil
	end

	local hit = res.Instance
	for _, bp in _bellParts do
		if hit == bp then
			return "Bell", nil
		end
	end

	local zoomSide = hit:GetAttribute("CardZoomSide")
	local zoomLane = hit:GetAttribute("CardZoomLane")
	if zoomSide == "Enemy" and type(zoomLane) == "number" then
		return "EnemyZoom", zoomLane
	elseif zoomSide == "EnemyQueue" and type(zoomLane) == "number" then
		return "QueueZoom", zoomLane
	end

	local attrLane = hit:GetAttribute("PlayerLane")
	if type(attrLane) == "number" then
		return "Lane", attrLane
	end

	for i = 1, 4 do
		if hit == _playerSlotParts[i] then
			return "Lane", i
		end
	end
	return "Lane", nil
end

local function bind3DBoardInteractions(
	sacrificeFn: RemoteFunction,
	playFn: RemoteFunction,
	endTurnFn: RemoteFunction
)
	local room = getRoom()
	local board = if room then room:FindFirstChild("CombatBoard3D") else nil
	local bell = if room then room:FindFirstChild("CombatBell3D") else nil

	-- Always refresh slot/bell part references and ensure CanQuery = true so raycast always hits cleanly
	table.clear(_queueSlotParts)
	table.clear(_enemySlotParts)
	table.clear(_playerSlotParts)
	table.clear(_bellParts)

	if board then
		for lane = 1, 4 do
			local qPart = board:FindFirstChild(`EnemyQueue_{lane}`) :: BasePart?
			local ePart = board:FindFirstChild(`EnemyLane_{lane}`) :: BasePart?
			local pPart = board:FindFirstChild(`PlayerLane_{lane}`) :: BasePart?
			if qPart then _queueSlotParts[lane] = qPart end
			if ePart then _enemySlotParts[lane] = ePart end
			if pPart then
				pPart.CanQuery = true
				_playerSlotParts[lane] = pPart
			end
		end
	end
	if bell then
		for _, d in bell:GetDescendants() do
			if d:IsA("BasePart") then
				d.CanQuery = true
				table.insert(_bellParts, d)
			end
		end
	end

	_triggerBellAction = function()
		if not _gui or not _gui.Enabled or _animating or not _snapshot or _snapshot.phase ~= "Action" then
			return
		end
		_selectedCardUid = nil
		_sacrificeMode = false
		animate3DBellPress()
		AudioController.PlaySFX("Confirm", 0.85, 0.45)
		if _tutorialHooks then
			_tutorialHooks.onEndTurn()
			return
		end
		local res = endTurnFn:InvokeServer()
		if res and res.ok and res.snapshot then
			task.spawn(function()
				playTurnResolutionSequence(res.snapshot)
			end)
		end
	end

	_triggerLaneClickAction = function(lane: number)
		if not _gui or not _gui.Enabled or _animating or not _snapshot or _snapshot.phase ~= "Action" then
			return
		end
		local pPart = _playerSlotParts[lane]
		if not pPart then
			return
		end

		if _tutorialHooks then
			if _sacrificeMode then
				_sacrificeMode = false
				_tutorialHooks.onSacrifice(lane)
			elseif _selectedCardUid then
				local uid = _selectedCardUid
				_selectedCardUid = nil
				_tutorialHooks.onPlay(uid, lane)
			end
			return
		end

		if _sacrificeMode then
			if not isLaneSacrificeable(_snapshot, lane) then
				AudioController.PlaySFX("Cancel", 0.85, 0.35)
				if _statusLabel then
					local blockedCard = getLaneCard(_snapshot.playerLanes, lane)
					if isCardExhaustedSacrifice(_snapshot, blockedCard) then
						_statusLabel.Text = `{blockedCard and blockedCard.name or "Gato Preto"} já forneceu 1 de Sangue neste turno!`
					end
				end
				return
			end
			local victim3D = _playerCards3D[lane]
			local res = sacrificeFn:InvokeServer(lane)
			if res and res.ok and res.snapshot then
				_animating = true
				local survivedSacrifice = (getLaneCard(res.snapshot.playerLanes, lane) ~= nil)
				if survivedSacrifice then
					AudioController.PlaySFX("Confirm", 1.15, 0.45)
					if victim3D and victim3D.part.Parent then
						spawn3DFloatingPopup(victim3D.part.Position + Vector3.new(0, 0.28, 0), "+1 🩸 (1/turno!)", Color3.fromRGB(238, 72, 72))
						local orig = victim3D.baseCFrame
						local up = TweenService:Create(victim3D.part, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
							CFrame = orig + Vector3.new(0, 0.28, 0),
						})
						up:Play()
						up.Completed:Wait()
						TweenService:Create(victim3D.part, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
							CFrame = orig,
						}):Play()
					end
				else
					AudioController.PlaySFX("Cancel", 0.9, 0.4)
					_playerCards3D[lane] = nil
					if victim3D then
						local bloodAmt = 1
						for _, ev in res.snapshot.events do
							if ev.kind == "Sacrifice" and ev.lane == lane and ev.amount then
								bloodAmt = ev.amount
								break
							end
						end
						animate3DCardBurn(victim3D, true, bloodAmt)
					end
				end
				-- Auto-exit Sacrifice mode when the selected card's blood cost is already met, OR when sacrificing Black Cat for a 1-cost card
				local totalNow = res.snapshot.blood + (res.snapshot.catBlood or 0)
				local selectedCardObj: CardInstance? = nil
				if _selectedCardUid then
					for _, hc in res.snapshot.hand do
						if hc.uid == _selectedCardUid then
							selectedCardObj = hc
							break
						end
					end
				end
				local satisfiedSelected = selectedCardObj ~= nil and selectedCardObj.resourceType == "Blood" and totalNow >= selectedCardObj.cost
				if satisfiedSelected or (survivedSacrifice and (selectedCardObj == nil or selectedCardObj.cost <= 1)) then
					_sacrificeMode = false
				else
					local hasRemainingAlly = false
					for l = 1, 4 do
						if isLaneSacrificeable(res.snapshot, l) then
							hasRemainingAlly = true
							break
						end
					end
					_sacrificeMode = hasRemainingAlly
				end
				snapPadLaneToValid(res.snapshot, _sacrificeMode, _selectedCardUid ~= nil)
				applySnapshotToUI(res.snapshot)
				_animating = false
				refreshPlayerLaneHighlights()
			else
				_sacrificeMode = false
				AudioController.PlaySFX("Cancel", 0.85, 0.3)
				if res and type(res.reason) == "string" and _statusLabel then
					_statusLabel.Text = res.reason
				end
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
				if res.snapshot.pendingGreedToll ~= nil then
					applySnapshotToUI(res.snapshot)
				else
					_animating = true
					if chosenCard then
						animate3DCardFlyIn(chosenCard, pPart)
						local burstCols = getSinCardGlowColors(chosenCard)
						if isRareCard(chosenCard) or burstCols then
							spawnRareYellowExplosion3D(pPart.Position + Vector3.new(0, 0.14, 0), burstCols)
						end
					end
					AudioController.PlaySFX("Confirm", 1.0, 0.4)
					if res.snapshot.pendingEnvyCopy ~= nil then
						local placed = getLaneCard(res.snapshot.playerLanes, lane) or chosenCard
						render3DCardAtSlot(_playerCards3D, lane, pPart, placed, false)
						_animating = false
						applySnapshotToUI(res.snapshot)
					elseif #res.snapshot.events > 1 then
						render3DCardAtSlot(_playerCards3D, lane, pPart, chosenCard, false)
						playTurnResolutionSequence(res.snapshot)
					else
						_animating = false
						applySnapshotToUI(res.snapshot)
					end
					_animating = false
				end
			else
				AudioController.PlaySFX("Cancel", 0.85, 0.35)
				if _statusLabel and res and res.reason then
					_statusLabel.Text = tostring(res.reason)
				end
				if _snapshot then applySnapshotToUI(_snapshot) end
			end
		else
			local occCard = getLaneCard(_snapshot.playerLanes, lane)
			if occCard and occCard.sigils and table.find(occCard.sigils, "Investimento") ~= nil and _openInvestModalFn then
				_openInvestModalFn(occCard, lane)
			elseif occCard and (occCard.definitionId == "Hamster" or occCard.definitionId == "Enemy_Hamster") then
				SeloJournalController.Open("Ataque da Balança")
			end
		end
	end

	if _boardBound then
		return
	end
	_boardBound = true

	_inputConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if not _gui or not _gui.Enabled then
			return
		end
		local padConfirmModal = _gui:FindFirstChild("PadPlaceConfirmModal")
		if padConfirmModal then
			if input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Escape then
				padConfirmModal:Destroy()
				_pendingPadConfirmLane = nil
				GamepadController.ClearFocus()
				AudioController.PlaySFX("Cancel", 1.0, 0.3)
			elseif input.KeyCode == Enum.KeyCode.ButtonA then
				local targetLane = _pendingPadConfirmLane
				padConfirmModal:Destroy()
				_pendingPadConfirmLane = nil
				GamepadController.ClearFocus()
				if targetLane and _triggerLaneClickAction then
					_triggerLaneClickAction(targetLane)
				end
			end
			return
		end
		local zoomModal = _gui:FindFirstChild("CardZoomModal")
		if zoomModal then
			if input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.ButtonA or input.KeyCode == Enum.KeyCode.Escape then
				zoomModal:Destroy()
				GamepadController.ClearFocus()
				AudioController.PlaySFX("Cancel", 1.0, 0.3)
			end
			return
		end
		local trickModal = _gui:FindFirstChild("TricksterDrawModal")
		if trickModal then
			if input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Escape then
				trickModal:Destroy()
				GamepadController.ClearFocus()
				AudioController.PlaySFX("Cancel", 1.0, 0.3)
			end
			return
		end
		if _gui:FindFirstChild("GreedTollModal") or _gui:FindFirstChild("GreedSaleModal") then
			return
		end
		local investModal = _gui:FindFirstChild("DesertInvestModal")
		if investModal then
			if input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Escape then
				investModal:Destroy()
				GamepadController.ClearFocus()
				AudioController.PlaySFX("Cancel", 1.0, 0.3)
			end
			return
		end
		if _resultModal and _resultModal.Visible then
			if input.KeyCode == Enum.KeyCode.ButtonA or input.KeyCode == Enum.KeyCode.Return then
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				local won = _snapshot ~= nil and _snapshot.phase == "Victory"
				GamepadController.ClearFocus()
				CombatController.Hide()
				_onExitCombat(won)
			end
			return
		end
		if SeloJournalController.IsOpen() then
			return
		end
		-- W once = Top-down full board view; W twice = Closer zoom on enemy cards; S = Normal hand/front table view
		local kc = input.KeyCode
		local isGamepadBtn = (kc == Enum.KeyCode.DPadUp or kc == Enum.KeyCode.DPadDown or kc == Enum.KeyCode.DPadLeft or kc == Enum.KeyCode.DPadRight
			or kc == Enum.KeyCode.ButtonA or kc == Enum.KeyCode.ButtonB or kc == Enum.KeyCode.ButtonX or kc == Enum.KeyCode.ButtonY
			or kc == Enum.KeyCode.ButtonL1 or kc == Enum.KeyCode.ButtonR1)
		if kc == Enum.KeyCode.DPadUp then
			kc = Enum.KeyCode.W
		elseif kc == Enum.KeyCode.DPadDown then
			kc = Enum.KeyCode.S
		end
		if not gameProcessed or isGamepadBtn then
			if kc == Enum.KeyCode.W then
				local curMode = CameraController.GetMode()
				if curMode == "CombatBoardTopDown" then
					CameraController.SetMode("CombatBoardEnemyZoom")
					if _camToggleLabel then
						_camToggleLabel.Text = "[W] Zoom Cartas Inimigas (Ativo)  •  [S] Visão Mão"
					end
				else
					CameraController.SetMode("CombatBoardTopDown")
					if _camToggleLabel then
						_camToggleLabel.Text = "[W] Visão Tabuleiro (Ativa • Wx2 = Zoom Inimigo)  •  [S] Visão Mão"
					end
				end
				return
			elseif kc == Enum.KeyCode.S then
				CameraController.SetMode("TableCombat")
				if _camToggleLabel then
					_camToggleLabel.Text = "[W] Visão Tabuleiro (Wx2 Zoom Inimigo)  •  [S] Visão Mão (Ativa)"
				end
				return
			end
		end

		-- Number keys (1-9) select the matching hand slot; gamepad buttons drive the whole turn (never gated by ControlModule gameProcessed!)
		if _snapshot and not _animating and (not gameProcessed or isGamepadBtn) then
			local snap = _snapshot
			local slot = NUMBER_KEY_SLOTS[input.KeyCode]
			if slot and snap.phase == "Action" then
				local slotCard = snap.hand[slot]
				if slotCard and _qol.activateHand then
					_qol.activateHand(slotCard)
				end
				return
			end

			local code = input.KeyCode
			local isAction = snap.phase == "Action"
			local isDrawPhase = snap.phase == "Draw"
			if code == Enum.KeyCode.ButtonA then
				if isDrawPhase then
					if snap.drawPileCount > 0 and _qol.drawDeck then
						_qol.drawDeck()
					elseif _qol.drawSquirrel then
						_qol.drawSquirrel()
					end
				elseif isAction then
					if _selectedCardUid and not _sacrificeMode then
						local chosenCard: CardInstance? = nil
						for _, c in snap.hand do
							if c.uid == _selectedCardUid then
								chosenCard = c
								break
							end
						end
						local occ = getLaneCard(snap.playerLanes, _qol.padLane)
						if chosenCard and occ == nil and _openPadPlaceConfirmFn then
							_openPadPlaceConfirmFn(chosenCard, _qol.padLane)
						else
							AudioController.PlaySFX("Cancel", 0.85, 0.3)
						end
					elseif _sacrificeMode and _triggerLaneClickAction then
						if isLaneSacrificeable(snap, _qol.padLane) then
							_triggerLaneClickAction(_qol.padLane)
						else
							AudioController.PlaySFX("Cancel", 0.85, 0.3)
						end
					elseif #snap.hand > 0 and _qol.activateHand then
						_qol.padHandIdx = math.clamp(_qol.padHandIdx, 1, #snap.hand)
						_qol.activateHand(snap.hand[_qol.padHandIdx])
					end
				end
				return
			elseif code == Enum.KeyCode.ButtonX then
				if isDrawPhase and _qol.drawSquirrel then
					_qol.drawSquirrel()
				elseif isAction and _qol.toggleSacrifice then
					_qol.toggleSacrifice()
				end
				return
			elseif code == Enum.KeyCode.ButtonY then
				if isAction and _triggerBellAction then
					_triggerBellAction()
				end
				return
			elseif code == Enum.KeyCode.ButtonB then
				if isAction and (_selectedCardUid or _sacrificeMode) then
					_selectedCardUid = nil
					_sacrificeMode = false
					AudioController.PlaySFX("Cancel", 1.0, 0.3)
					applySnapshotToUI(snap)
				end
				return
			elseif code == Enum.KeyCode.DPadLeft or code == Enum.KeyCode.DPadRight then
				local step = if code == Enum.KeyCode.DPadLeft then -1 else 1
				_qol.padLane = stepPadLane(snap, _qol.padLane, step, _sacrificeMode, _selectedCardUid ~= nil)
				AudioController.PlaySFX("Hover", 1.05, 0.18)
				refreshPlayerLaneHighlights()
				return
			elseif code == Enum.KeyCode.ButtonL1 or code == Enum.KeyCode.ButtonR1 then
				if isAction and #snap.hand > 0 and _qol.activateHand then
					local step = if code == Enum.KeyCode.ButtonL1 then -1 else 1
					local curIdx = _qol.padHandIdx
					for i, c in snap.hand do
						if c.uid == _selectedCardUid then
							curIdx = i
							break
						end
					end
					local nextIdx = ((curIdx - 1 + step) % #snap.hand) + 1
					_qol.padHandIdx = nextIdx
					local target = snap.hand[nextIdx]
					if target.uid ~= _selectedCardUid then
						_qol.activateHand(target)
					end
				end
				return
			end
		end

		if _animating or not _snapshot then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if SeloJournalController.IsBlockingClick() or CardView.HasHoveredSelo() then
			return
		end
		local pos = UserInputService:GetMouseLocation()
		if gameProcessed or isPointerOverCombatButton(pos) then
			return
		end
		local targetKind, hitLane = raycastBoardTarget(pos)
		if (targetKind == "EnemyZoom" or targetKind == "QueueZoom") and hitLane and _openCardZoomFn then
			local isQ = (targetKind == "QueueZoom")
			local card = if isQ then getLaneCard(_snapshot.enemyQueue, hitLane) else getLaneCard(_snapshot.enemyLanes, hitLane)
			if card then
				_openCardZoomFn(card, isQ, hitLane)
				return
			end
		end
		if _snapshot.phase ~= "Action" then
			return
		end
		if targetKind == "Bell" and _triggerBellAction then
			_triggerBellAction()
		elseif targetKind == "Lane" and hitLane and _triggerLaneClickAction then
			_triggerLaneClickAction(hitLane)
		end
	end)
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
	local combatBossFn = RemoteRegistry.GetFunction("CombatBossAction")

	bind3DBoardInteractions(sacrificeFn, playFn, endTurnFn)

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
	resLabel.Font = ThemeConfig.Fonts.Numbers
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
	scaleHolder.Size = UDim2.new(0.24, 0, 1, 0)
	scaleHolder.Position = UDim2.new(0.73, 0, 0.5, 0)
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

	local coinBadge = Instance.new("Frame")
	coinBadge.Name = "CoinHudBadge"
	coinBadge.Size = UDim2.new(0, 118, 0, 30)
	coinBadge.Position = UDim2.new(0.99, 0, 0.5, 0)
	coinBadge.AnchorPoint = Vector2.new(1, 0.5)
	coinBadge.BackgroundColor3 = ThemeConfig.Colors.DarkWood
	coinBadge.BorderSizePixel = 0
	coinBadge.Parent = hudStrip
	Instance.new("UICorner", coinBadge).CornerRadius = UDim.new(0, 6)
	local coinStroke = Instance.new("UIStroke")
	coinStroke.Color = ThemeConfig.Colors.CandleAmber
	coinStroke.Thickness = 1.6
	coinStroke.Parent = coinBadge
	local coinIcon = Instance.new("TextLabel")
	coinIcon.Size = UDim2.new(0, 26, 1, 0)
	coinIcon.Position = UDim2.new(0.06, 0, 0, 0)
	coinIcon.BackgroundTransparency = 1
	coinIcon.Text = "🪙"
	coinIcon.TextScaled = true
	coinIcon.Parent = coinBadge
	local coinLbl = Instance.new("TextLabel")
	coinLbl.Name = "GoldAmount"
	coinLbl.Size = UDim2.new(0.64, 0, 0.9, 0)
	coinLbl.Position = UDim2.new(0.32, 0, 0.05, 0)
	coinLbl.BackgroundTransparency = 1
	coinLbl.Font = ThemeConfig.Fonts.Numbers
	coinLbl.TextXAlignment = Enum.TextXAlignment.Right
	coinLbl.TextColor3 = Color3.fromRGB(255, 224, 115)
	coinLbl.Text = "0"
	coinLbl.TextScaled = true
	coinLbl.Parent = coinBadge
	_coinHudBadge = coinBadge
	_coinHudLabel = coinLbl

	local spoilsLayer = Instance.new("Frame")
	spoilsLayer.Name = "SpoilsOverlay"
	spoilsLayer.Size = UDim2.fromScale(1, 1)
	spoilsLayer.BackgroundTransparency = 1
	spoilsLayer.ZIndex = 35
	spoilsLayer.Parent = gui
	_spoilsLayer = spoilsLayer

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

	local camHint = Instance.new("TextLabel")
	camHint.Name = "CameraHintLabel"
	camHint.Size = UDim2.new(0.45, 0, 0, 18)
	camHint.Position = UDim2.new(0.02, 0, 0.965, 0)
	camHint.AnchorPoint = Vector2.new(0, 1)
	camHint.BackgroundTransparency = 1
	camHint.Font = ThemeConfig.Fonts.Mono
	camHint.TextXAlignment = Enum.TextXAlignment.Left
	camHint.Text = "[W] Visão Tabuleiro (Wx2 Zoom Inimigo)  •  [S] Visão Mão (Ativa)"
	camHint.TextColor3 = ThemeConfig.Colors.AgedPaperDark
	camHint.TextStrokeTransparency = 0.5
	camHint.TextScaled = true
	camHint.Parent = gui
	_camToggleLabel = camHint

	local controls = Instance.new("Frame")
	controls.Size = UDim2.new(0.14, 0, 0.34, 0)
	controls.Position = UDim2.new(0.92, 0, 0.78, 0)
	controls.AnchorPoint = Vector2.new(0.5, 0.5)
	controls.BackgroundTransparency = 1
	controls.Parent = gui

	local function openCardZoomModal(card: CardInstance, isQueue: boolean, lane: number)
		local old = gui:FindFirstChild("CardZoomModal")
		if old then
			old:Destroy()
		end
		AudioController.PlaySFX("CardSelect", 1.15, 0.35)

		local modalBg = Instance.new("TextButton")
		modalBg.Name = "CardZoomModal"
		modalBg.Size = UDim2.fromScale(1, 1)
		modalBg.BackgroundColor3 = Color3.fromRGB(6, 5, 8)
		modalBg.BackgroundTransparency = 1
		modalBg.Text = ""
		modalBg.AutoButtonColor = false
		modalBg.Selectable = false
		modalBg.ZIndex = 44
		modalBg.Parent = gui

		TweenService:Create(modalBg, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 0.20,
		}):Play()

		local panel = Instance.new("Frame")
		panel.Name = "ZoomPanel"
		panel.Size = UDim2.new(0, 816, 0, 496)
		panel.Position = UDim2.fromScale(0.5, 0.5)
		panel.AnchorPoint = Vector2.new(0.5, 0.5)
		panel.Active = true
		panel.Visible = false
		panel.ZIndex = 45
		UIStyleUtil.StyleParchmentPanel(panel, ThemeConfig.Colors.CandleAmber)
		panel.Parent = modalBg

		local zoomCardHolder = Instance.new("Frame")
		zoomCardHolder.Size = UDim2.fromOffset(272, 376)
		zoomCardHolder.Position = UDim2.new(0, 26, 0.5, 0)
		zoomCardHolder.AnchorPoint = Vector2.new(0, 0.5)
		zoomCardHolder.BackgroundTransparency = 1
		zoomCardHolder.ZIndex = 46
		zoomCardHolder.Parent = panel

		local isBur = _snapshot ~= nil and _snapshot.burrowedUids ~= nil and _snapshot.burrowedUids[card.uid] == true
		local isSh = _snapshot ~= nil and _snapshot.shieldedUids ~= nil and _snapshot.shieldedUids[card.uid] == true
		local zoomData = {
			name = card.name,
			species = card.species,
			race = card.race,
			illustrationId = card.illustrationId,
			attack = card.attack,
			health = card.currentHealth,
			cost = card.cost,
			resourceType = card.resourceType,
			sigils = card.sigils,
			unobtainable = (card.definitionId == "Starvation" or card.race == "Fome" or card.definitionId == "GoldStatue" or card.definitionId == "GoldBoulder"),
			isMerged = card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil,
			isBurrowed = isBur,
			isShielded = isSh,
			unresolvedEnvy = isUnresolvedEnvy(card),
		}
		local zCard = CardView.Create(zoomCardHolder, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
		zCard.root.ZIndex = 47
		zCard.setData(zoomData)

		local infoCol = Instance.new("Frame")
		infoCol.Size = UDim2.new(1, -338, 1, -44)
		infoCol.Position = UDim2.new(0, 316, 0, 22)
		infoCol.BackgroundTransparency = 1
		infoCol.ZIndex = 46
		infoCol.Parent = panel

		local badgeLbl = Instance.new("TextLabel")
		badgeLbl.Size = UDim2.new(1, 0, 0, 26)
		badgeLbl.BackgroundTransparency = 1
		badgeLbl.Font = ThemeConfig.Fonts.Heavyweight
		badgeLbl.TextXAlignment = Enum.TextXAlignment.Left
		badgeLbl.Text = if isQueue then `ZOOM DA CARTA • PREPARAÇÃO (COLUNA {lane})` else `ZOOM DA CARTA • OPONENTE (COLUNA {lane})`
		badgeLbl.TextColor3 = ThemeConfig.Colors.CandleAmber
		badgeLbl.TextSize = 16
		badgeLbl.ZIndex = 47
		badgeLbl.Parent = infoCol

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(1, 0, 0, 44)
		nameLbl.Position = UDim2.new(0, 0, 0, 28)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = ThemeConfig.Fonts.Heavyweight
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.Text = string.upper(card.name)
		nameLbl.TextColor3 = ThemeConfig.Colors.BoneWhite
		nameLbl.TextScaled = true
		nameLbl.ZIndex = 47
		nameLbl.Parent = infoCol

		local costStr = if card.resourceType == "Blood" then `{card.cost} Sangue` elseif card.resourceType == "Bones" then `{card.cost} Ossos` elseif card.resourceType == "Gold" then `{card.cost} Ouro` else "Grátis"
		local raceStr = card.race or "Desconhecida"
		local atkStr = if isUnresolvedEnvy(card) then "?" else tostring(card.attack)
		local hpStr = if isUnresolvedEnvy(card) then "?" else `{card.currentHealth}/{card.maxHealth}`
		local statsLbl = Instance.new("TextLabel")
		statsLbl.Size = UDim2.new(1, 0, 0, 36)
		statsLbl.Position = UDim2.new(0, 0, 0, 74)
		statsLbl.BackgroundTransparency = 1
		statsLbl.Font = ThemeConfig.Fonts.Heavyweight
		statsLbl.TextXAlignment = Enum.TextXAlignment.Left
		statsLbl.Text = `⚔ Ataque: {atkStr}  •  ♥ Vida: {hpStr}  •  Custo: {costStr}  •  {raceStr}`
		statsLbl.TextColor3 = ThemeConfig.Colors.AgedPaper
		statsLbl.TextScaled = true
		statsLbl.ZIndex = 47
		statsLbl.Parent = infoCol

		local condParts: { string } = {}
		if isSh then table.insert(condParts, "🛡️ Escudo de Segurança Ativo") end
		if isBur then table.insert(condParts, "⛏ Enterrada (Cavar)") end
		if _snapshot and _snapshot.bleedingUids and _snapshot.bleedingUids[card.uid] then table.insert(condParts, "🩸 Sangrando (-1♥/turno)") end
		local pStk = if _snapshot and _snapshot.poisonStacks then (_snapshot.poisonStacks[card.uid] or 0) else 0
		if pStk > 0 then table.insert(condParts, `🧪 Envenenado ({pStk}♥/turno antes de atacar)`) end
		if card.sigils and table.find(card.sigils, "Investimento") ~= nil then
			local invCount = if _snapshot and _snapshot.investCounts then (_snapshot.investCounts[card.uid] or 0) else 0
			table.insert(condParts, `💰 Investimento: +{invCount}⚔ (Próx: {5 * (invCount + 1)}🪙)`)
		end
		if card.definitionId == "Hamster" or card.definitionId == "Enemy_Hamster" then
			table.insert(condParts, "⚖ Ataque da Balança (clique no ataque laranja/vermelho)")
		end
		if card.definitionId == "Starvation" then table.insert(condParts, "💀 Fome (+1⚔/turno)") end
		if card.permanentModifiers and table.find(card.permanentModifiers, "EnvyMirrored") then table.insert(condParts, "🪞 Reflexo Roubado") end

		local descLbl = Instance.new("TextLabel")
		descLbl.Size = UDim2.new(1, 0, 0, 68)
		descLbl.Position = UDim2.new(0, 0, 0, 112)
		descLbl.BackgroundTransparency = 1
		descLbl.Font = ThemeConfig.Fonts.Heavyweight
		descLbl.RichText = true
		descLbl.TextWrapped = true
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.TextYAlignment = Enum.TextYAlignment.Top
		local rawDesc = card.description .. (if #condParts > 0 then `\nEstado atual: {table.concat(condParts, " | ")}` else "")
		descLbl.Text = UIStyleUtil.FormatHeavyweightRichText(rawDesc, 23, "#FFE694")
		descLbl.TextColor3 = ThemeConfig.Colors.BoneWhite
		descLbl.TextSize = 20
		descLbl.ZIndex = 47
		descLbl.Parent = infoCol

		local selosScroll = Instance.new("ScrollingFrame")
		selosScroll.Size = UDim2.new(1, 0, 1, -236)
		selosScroll.Position = UDim2.new(0, 0, 0, 184)
		selosScroll.BackgroundTransparency = 1
		selosScroll.BorderSizePixel = 0
		selosScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		selosScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
		selosScroll.ZIndex = 47
		selosScroll.Parent = infoCol

		local sLayout = Instance.new("UIListLayout")
		sLayout.Padding = UDim.new(0, 8)
		sLayout.SortOrder = Enum.SortOrder.LayoutOrder
		sLayout.Parent = selosScroll

		if #card.sigils == 0 then
			local noSelo = Instance.new("TextLabel")
			noSelo.Size = UDim2.new(1, 0, 0, 34)
			noSelo.BackgroundTransparency = 1
			noSelo.Font = ThemeConfig.Fonts.Body
			noSelo.TextXAlignment = Enum.TextXAlignment.Left
			noSelo.Text = "Esta criatura não possui selos especiais."
			noSelo.TextColor3 = ThemeConfig.Colors.MutedAsh
			noSelo.TextSize = 20
			noSelo.ZIndex = 48
			noSelo.Parent = selosScroll
		else
			for idx, sId in card.sigils do
				local sDef = SigilConfig.Get(sId)
				local sRow = Instance.new("Frame")
				sRow.Size = UDim2.new(1, -6, 0, 0)
				sRow.AutomaticSize = Enum.AutomaticSize.Y
				sRow.BackgroundColor3 = ThemeConfig.Colors.DarkWood
				sRow.BackgroundTransparency = 0.20
				sRow.BorderSizePixel = 0
				sRow.LayoutOrder = idx
				sRow.ZIndex = 48
				sRow.Parent = selosScroll
				Instance.new("UICorner", sRow).CornerRadius = UDim.new(0, 6)
				local rPad = Instance.new("UIPadding")
				rPad.PaddingTop = UDim.new(0, 7)
				rPad.PaddingBottom = UDim.new(0, 7)
				rPad.PaddingLeft = UDim.new(0, 10)
				rPad.PaddingRight = UDim.new(0, 10)
				rPad.Parent = sRow
				local rList = Instance.new("UIListLayout")
				rList.SortOrder = Enum.SortOrder.LayoutOrder
				rList.Padding = UDim.new(0, 3)
				rList.Parent = sRow

				local sTitle = Instance.new("TextLabel")
				sTitle.Size = UDim2.new(1, 0, 0, 26)
				sTitle.BackgroundTransparency = 1
				sTitle.Font = ThemeConfig.Fonts.Heavyweight
				sTitle.TextXAlignment = Enum.TextXAlignment.Left
				sTitle.Text = `✦ {string.upper(if sDef then sDef.name else sId)}`
				sTitle.TextColor3 = ThemeConfig.Colors.CandleAmber
				sTitle.TextSize = 18
				sTitle.LayoutOrder = 1
				sTitle.ZIndex = 49
				sTitle.Parent = sRow

				local sBody = Instance.new("TextLabel")
				sBody.Size = UDim2.new(1, 0, 0, 0)
				sBody.AutomaticSize = Enum.AutomaticSize.Y
				sBody.BackgroundTransparency = 1
				sBody.Font = ThemeConfig.Fonts.Heavyweight
				sBody.RichText = true
				sBody.TextWrapped = true
				sBody.TextXAlignment = Enum.TextXAlignment.Left
				sBody.TextYAlignment = Enum.TextYAlignment.Top
				sBody.Text = UIStyleUtil.FormatHeavyweightRichText(if sDef then sDef.description else "Habilidade especial.", 22, "#FFE694")
				sBody.TextColor3 = ThemeConfig.Colors.BoneWhite
				sBody.TextSize = 18
				sBody.LayoutOrder = 2
				sBody.ZIndex = 49
				sBody.Parent = sRow
			end
		end

		local closeZoomBtn = UIStyleUtil.CreateActionButton(infoCol, "FECHAR ZOOM", UDim2.new(0, 190, 0, 40), UDim2.new(0.5, 0, 1, -20), {
			onClick = function()
				modalBg:Destroy()
				GamepadController.ClearFocus()
				AudioController.PlaySFX("Cancel", 1.0, 0.3)
			end,
		})
		closeZoomBtn.ZIndex = 49
		modalBg.Activated:Connect(function()
			modalBg:Destroy()
			GamepadController.ClearFocus()
			AudioController.PlaySFX("Cancel", 1.0, 0.3)
		end)

		-- Animate the card emerging smoothly from its 3D board position to the zoom modal center-left, then slide the info UI in
		task.spawn(function()
			local cam = Workspace.CurrentCamera
			local vp = if cam and cam.ViewportSize.X > 0 then cam.ViewportSize else Vector2.new(1280, 720)
			local startPx = Vector2.new(vp.X * 0.5, vp.Y * 0.32)
			local src3D = if isQueue then _queueCards3D[lane] else _enemyCards3D[lane]
			if cam and src3D and src3D.part.Parent then
				local vPos, onScreen = cam:WorldToViewportPoint(src3D.part.Position)
				if onScreen then
					local inset = GuiService:GetGuiInset()
					startPx = Vector2.new(vPos.X - inset.X, vPos.Y - inset.Y)
				end
			end
			local targetCenterX = modalBg.AbsoluteSize.X * 0.5 - 246
			local targetCenterY = modalBg.AbsoluteSize.Y * 0.5

			local flyCard = CardView.Create(modalBg, UDim2.fromOffset(272, 376), UDim2.fromOffset(startPx.X, startPx.Y), false)
			flyCard.root.ZIndex = 50
			flyCard.root.Rotation = 9
			flyCard.setData(zoomData)
			local fScale = Instance.new("UIScale")
			fScale.Scale = 0.42
			fScale.Parent = flyCard.root

			TweenService:Create(flyCard.root, TweenInfo.new(0.32, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
				Position = UDim2.fromOffset(targetCenterX, targetCenterY),
				Rotation = 0,
			}):Play()
			local fTw = TweenService:Create(fScale, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1,
			})
			fTw:Play()
			fTw.Completed:Wait()

			if not modalBg.Parent then
				return
			end
			if flyCard.root.Parent then
				flyCard.root:Destroy()
			end
			panel.Visible = true
			local pScale = Instance.new("UIScale")
			pScale.Scale = 0.96
			pScale.Parent = panel
			infoCol.Position = UDim2.new(0, 344, 0, 22)
			TweenService:Create(pScale, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			TweenService:Create(infoCol, TweenInfo.new(0.26, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
				Position = UDim2.new(0, 316, 0, 22),
			}):Play()

			GamepadController.EnsureGroup(panel)
			GamepadController.FocusFirst(panel, closeZoomBtn)
		end)
	end
	_openCardZoomFn = openCardZoomModal

	local function openDesertInvestModal(card: CardInstance, lane: number)
		if not _snapshot or _snapshot.phase ~= "Action" or _animating then
			return
		end
		local old = gui:FindFirstChild("DesertInvestModal")
		if old then
			old:Destroy()
		end
		local times = if _snapshot.investCounts then (_snapshot.investCounts[card.uid] or 0) else 0
		local nextCost = 5 * (times + 1)

		local modalBg = Instance.new("Frame")
		modalBg.Name = "DesertInvestModal"
		modalBg.Size = UDim2.fromScale(1, 1)
		modalBg.BackgroundColor3 = Color3.fromRGB(8, 7, 10)
		modalBg.BackgroundTransparency = 0.28
		modalBg.ZIndex = 46
		modalBg.Active = true
		modalBg.Parent = gui

		local box = Instance.new("Frame")
		box.Size = UDim2.new(0, 500, 0, 290)
		box.Position = UDim2.fromScale(0.5, 0.5)
		box.AnchorPoint = Vector2.new(0.5, 0.5)
		box.ZIndex = 47
		UIStyleUtil.StyleParchmentPanel(box, Color3.fromRGB(255, 224, 62))
		box.Parent = modalBg

		local hdr = Instance.new("TextLabel")
		hdr.Size = UDim2.new(0.92, 0, 0, 38)
		hdr.Position = UDim2.new(0.5, 0, 0, 16)
		hdr.AnchorPoint = Vector2.new(0.5, 0)
		hdr.BackgroundTransparency = 1
		hdr.Font = ThemeConfig.Fonts.Title
		hdr.Text = "🪙 INVESTIMENTO — FENECO-DO-DESERTO"
		hdr.TextColor3 = Color3.fromRGB(255, 232, 96)
		hdr.TextScaled = true
		hdr.ZIndex = 48
		hdr.Parent = box

		local body = Instance.new("TextLabel")
		body.Size = UDim2.new(0.90, 0, 0, 128)
		body.Position = UDim2.new(0.5, 0, 0, 64)
		body.AnchorPoint = Vector2.new(0.5, 0)
		body.BackgroundTransparency = 1
		body.Font = ThemeConfig.Fonts.Heavyweight
		body.RichText = true
		body.TextWrapped = true
		body.TextColor3 = ThemeConfig.Colors.BoneWhite
		body.TextSize = 20
		body.Text = UIStyleUtil.FormatHeavyweightRichText(
			`Ataque atual: {card.attack} (Investido: +{times})\nDeseja investir {nextCost} moedas para aumentar +1 de dano?\n(Próximo investimento custará {nextCost + 5} moedas. O bônus zera se a carta morrer ou a batalha acabar.)`,
			24,
			"#FFE694"
		)
		body.ZIndex = 48
		body.Parent = box

		local errLbl = Instance.new("TextLabel")
		errLbl.Size = UDim2.new(0.90, 0, 0, 22)
		errLbl.Position = UDim2.new(0.5, 0, 0, 198)
		errLbl.AnchorPoint = Vector2.new(0.5, 0)
		errLbl.BackgroundTransparency = 1
		errLbl.Font = ThemeConfig.Fonts.Body
		errLbl.TextColor3 = Color3.fromRGB(255, 118, 118)
		errLbl.TextScaled = true
		errLbl.Text = ""
		errLbl.ZIndex = 48
		errLbl.Parent = box

		local buyBtn = UIStyleUtil.CreateActionButton(box, `COMPRAR +1⚔ ({nextCost} 🪙)`, UDim2.new(0, 236, 0, 44), UDim2.new(0.30, 0, 0.85, 0), {
			onClick = function()
				local res = combatBossFn:InvokeServer({ action = "InvestDesertFennec", lane = lane })
				if res and res.ok and res.snapshot then
					modalBg:Destroy()
					GamepadController.ClearFocus()
					AudioController.PlaySFX("Confirm", 1.22, 0.45)
					local pSlot = _playerSlotParts[lane]
					if pSlot then
						spawnRareYellowExplosion3D(pSlot.Position + Vector3.new(0, 0.14, 0))
						spawn3DFloatingPopup(pSlot.Position + Vector3.new(0, 0.42, 0), `+1⚔ (-{nextCost}🪙)`, Color3.fromRGB(255, 236, 82))
					end
					applySnapshotToUI(res.snapshot)
				else
					AudioController.PlaySFX("Cancel", 0.85, 0.35)
					errLbl.Text = tostring(res and res.reason or "Ouro insuficiente.")
				end
			end,
		})
		buyBtn.ZIndex = 48

		local cancelBtn = UIStyleUtil.CreateActionButton(box, "CANCELAR", UDim2.new(0, 150, 0, 44), UDim2.new(0.76, 0, 0.85, 0), {
			onClick = function()
				modalBg:Destroy()
				GamepadController.ClearFocus()
				AudioController.PlaySFX("Cancel", 0.95, 0.3)
			end,
		})
		cancelBtn.ZIndex = 48

		GamepadController.EnsureGroup(box)
		GamepadController.FocusFirst(box, buyBtn)
	end
	_openInvestModalFn = openDesertInvestModal

	local function openTricksterPicker(drawPileCards: { CardInstance }, titleText: string?, drawSource: ("Deck" | "Tutor")?)
		local old = gui:FindFirstChild("TricksterDrawModal")
		if old then
			old:Destroy()
		end
		local activeSource = drawSource or "Deck"
		local modalBg = Instance.new("Frame")
		modalBg.Name = "TricksterDrawModal"
		modalBg.Size = UDim2.fromScale(1, 1)
		modalBg.BackgroundColor3 = Color3.fromRGB(8, 7, 10)
		modalBg.BackgroundTransparency = 0.25
		modalBg.ZIndex = 45
		modalBg.Active = true
		modalBg.Parent = gui

		local box = Instance.new("Frame")
		box.Size = UDim2.new(0.84, 0, 0.72, 0)
		box.Position = UDim2.fromScale(0.5, 0.5)
		box.AnchorPoint = Vector2.new(0.5, 0.5)
		box.ZIndex = 46
		UIStyleUtil.StyleParchmentPanel(box, ThemeConfig.Colors.CandleAmber)
		box.Parent = modalBg

		local tHdr = Instance.new("TextLabel")
		tHdr.Size = UDim2.new(0.92, 0, 0, 34)
		tHdr.Position = UDim2.new(0.5, 0, 0, 14)
		tHdr.AnchorPoint = Vector2.new(0.5, 0)
		tHdr.BackgroundTransparency = 1
		tHdr.Font = ThemeConfig.Fonts.Title
		tHdr.Text = titleText or "BÊNÇÃO DO TRAPACEIRO — ESCOLHA QUAL CARTA COMPRAR DO MONTE"
		tHdr.TextColor3 = Color3.fromRGB(255, 224, 96)
		tHdr.TextScaled = true
		tHdr.ZIndex = 47
		tHdr.Parent = box

		local scroll = Instance.new("ScrollingFrame")
		scroll.Size = UDim2.new(0.94, 0, 0.70, 0)
		scroll.Position = UDim2.new(0.5, 0, 0.14, 0)
		scroll.AnchorPoint = Vector2.new(0.5, 0)
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
		scroll.ZIndex = 47
		scroll.Parent = box

		local grid = Instance.new("UIGridLayout")
		grid.CellSize = UDim2.fromOffset(146, 204)
		grid.CellPadding = UDim2.fromOffset(12, 12)
		grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
		grid.Parent = scroll

		local firstPickBtn: TextButton? = nil
		for _, card in drawPileCards do
			local btn = Instance.new("TextButton")
			btn.Size = UDim2.fromOffset(146, 204)
			btn.BackgroundTransparency = 1
			btn.Text = ""
			btn.ZIndex = 48
			btn.Parent = scroll
			if not firstPickBtn then
				firstPickBtn = btn
			end

			local cv = CardView.Create(btn, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
			cv.root.ZIndex = 49
			cv.setData({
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
				unresolvedEnvy = isUnresolvedEnvy(card),
			})

			btn.Activated:Connect(function()
				if CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then
					return
				end
				modalBg:Destroy()
				GamepadController.ClearFocus()
				local res = drawFn:InvokeServer(activeSource, card.uid)
				if res and res.ok and res.snapshot then
					AudioController.PlaySFX("Confirm", 1.12, 0.35)
					applySnapshotToUI(res.snapshot)
				end
			end)
		end

		local cancelBtn = UIStyleUtil.CreateActionButton(box, "CANCELAR", UDim2.fromOffset(160, 38), UDim2.new(0.5, 0, 0.91, 0), {
			onClick = function()
				modalBg:Destroy()
				GamepadController.ClearFocus()
			end,
		})
		cancelBtn.ZIndex = 48
		GamepadController.EnsureGroup(box)
		GamepadController.FocusFirst(box, firstPickBtn or cancelBtn)
	end
	_openDeckPickerFn = openTricksterPicker

	local function animateDrawnCardRise(prevSnap: CombatSnapshot?, nextSnap: CombatSnapshot)
		local drawnCard: CardInstance? = nil
		local seen: { [string]: boolean } = {}
		if prevSnap then
			for _, c in prevSnap.hand do
				seen[c.uid] = true
			end
		end
		for _, c in nextSnap.hand do
			if not seen[c.uid] then
				drawnCard = c
				break
			end
		end
		if not drawnCard then
			_animating = false
			applySnapshotToUI(nextSnap)
			return
		end

		_animating = true
		local flyCard = CardView.Create(gui, UDim2.fromOffset(146, 202), UDim2.new(0.5, 0, 1.24, 0), false)
		flyCard.root.ZIndex = 42
		flyCard.root.Rotation = -4
		flyCard.setData({
			name = drawnCard.name,
			species = drawnCard.species,
			race = drawnCard.race,
			illustrationId = drawnCard.illustrationId,
			attack = drawnCard.attack,
			health = drawnCard.currentHealth,
			cost = drawnCard.cost,
			resourceType = drawnCard.resourceType,
			sigils = drawnCard.sigils,
			isMerged = drawnCard.permanentModifiers ~= nil and table.find(drawnCard.permanentModifiers, "Merged") ~= nil,
			unresolvedEnvy = isUnresolvedEnvy(drawnCard),
		})
		local fScale = Instance.new("UIScale")
		fScale.Scale = 1.15
		fScale.Parent = flyCard.root

		local riseTw = TweenService:Create(flyCard.root, TweenInfo.new(0.32, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, 0, 0.70, 0),
			Rotation = 0,
		})
		riseTw:Play()
		riseTw.Completed:Wait()
		task.wait(0.10)

		TweenService:Create(fScale, TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.88 }):Play()
		local tuckTw = TweenService:Create(flyCard.root, TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(0.5, 0, 0.90, 0),
		})
		tuckTw:Play()
		tuckTw.Completed:Wait()

		if flyCard.root.Parent then
			flyCard.root:Destroy()
		end
		_animating = false
		applySnapshotToUI(nextSnap)
	end

	_openPadPlaceConfirmFn = function(card: CardInstance, lane: number)
		local old = gui:FindFirstChild("PadPlaceConfirmModal")
		if old then old:Destroy() end
		_pendingPadConfirmLane = lane
		AudioController.PlaySFX("Hover", 1.15, 0.25)

		local modal = Instance.new("Frame")
		modal.Name = "PadPlaceConfirmModal"
		modal.Size = UDim2.fromOffset(396, 152)
		modal.Position = UDim2.new(0.5, 0, 0.56, 0)
		modal.AnchorPoint = Vector2.new(0.5, 0.5)
		modal.Active = true
		modal.ZIndex = 43
		UIStyleUtil.StyleParchmentPanel(modal, ThemeConfig.Colors.CandleAmber)
		modal.Parent = gui

		local mScale = Instance.new("UIScale")
		mScale.Scale = 0.88
		mScale.Parent = modal
		TweenService:Create(mScale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

		local hdr = Instance.new("TextLabel")
		hdr.Size = UDim2.new(1, -24, 0, 26)
		hdr.Position = UDim2.new(0.5, 0, 0, 12)
		hdr.AnchorPoint = Vector2.new(0.5, 0)
		hdr.BackgroundTransparency = 1
		hdr.Font = ThemeConfig.Fonts.Mono
		hdr.Text = "CONFIRMAR POSICIONAMENTO"
		hdr.TextColor3 = ThemeConfig.Colors.CandleAmber
		hdr.TextSize = 15
		hdr.ZIndex = 44
		hdr.Parent = modal

		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, -24, 0, 34)
		sub.Position = UDim2.new(0.5, 0, 0, 42)
		sub.AnchorPoint = Vector2.new(0.5, 0)
		sub.BackgroundTransparency = 1
		sub.Font = ThemeConfig.Fonts.Title
		sub.Text = `Invocar {card.name} no Espaço {lane}?`
		sub.TextColor3 = ThemeConfig.Colors.BoneWhite
		sub.TextScaled = true
		sub.ZIndex = 44
		sub.Parent = modal

		local function makePadChoiceBtn(label: string, kc: Enum.KeyCode, xPos: number, bgCol: Color3, strokeCol: Color3, onAct: () -> ())
			local btn = Instance.new("TextButton")
			btn.Size = UDim2.fromOffset(164, 42)
			btn.Position = UDim2.new(xPos, 0, 1, -30)
			btn.AnchorPoint = Vector2.new(0.5, 0.5)
			btn.BackgroundColor3 = bgCol
			btn.Text = ""
			btn.AutoButtonColor = false
			btn.Selectable = false
			btn.ZIndex = 44
			btn.Parent = modal
			Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
			local bs = Instance.new("UIStroke")
			bs.Color = strokeCol
			bs.Thickness = 2
			bs.Parent = btn

			local okImg, img = pcall(function() return UserInputService:GetImageForKeyCode(kc) end)
			if okImg and type(img) == "string" and img ~= "" then
				local ic = Instance.new("ImageLabel")
				ic.Size = UDim2.fromOffset(26, 26)
				ic.Position = UDim2.new(0, 12, 0.5, 0)
				ic.AnchorPoint = Vector2.new(0, 0.5)
				ic.BackgroundTransparency = 1
				ic.Image = img
				ic.ZIndex = 45
				ic.Parent = btn
			else
				local fb = Instance.new("TextLabel")
				fb.Size = UDim2.fromOffset(24, 24)
				fb.Position = UDim2.new(0, 12, 0.5, 0)
				fb.AnchorPoint = Vector2.new(0, 0.5)
				fb.BackgroundColor3 = ThemeConfig.Colors.Obsidian
				fb.Font = ThemeConfig.Fonts.Mono
				fb.Text = if kc == Enum.KeyCode.ButtonA then "A" else "B"
				fb.TextColor3 = strokeCol
				fb.TextSize = 14
				fb.ZIndex = 45
				fb.Parent = btn
				Instance.new("UICorner", fb).CornerRadius = UDim.new(1, 0)
			end

			local txt = Instance.new("TextLabel")
			txt.Size = UDim2.new(1, -44, 1, 0)
			txt.Position = UDim2.fromOffset(40, 0)
			txt.BackgroundTransparency = 1
			txt.Font = ThemeConfig.Fonts.Mono
			txt.Text = label
			txt.TextColor3 = ThemeConfig.Colors.BoneWhite
			txt.TextSize = 16
			txt.ZIndex = 45
			txt.Parent = btn

			btn.Activated:Connect(onAct)
		end

		makePadChoiceBtn("SIM", Enum.KeyCode.ButtonA, 0.28, Color3.fromRGB(28, 44, 24), ThemeConfig.Colors.CandleAmber, function()
			local tLane = _pendingPadConfirmLane
			if modal.Parent then modal:Destroy() end
			_pendingPadConfirmLane = nil
			if tLane and _triggerLaneClickAction then
				_triggerLaneClickAction(tLane)
			end
		end)
		makePadChoiceBtn("CANCELAR", Enum.KeyCode.ButtonB, 0.72, Color3.fromRGB(48, 20, 20), ThemeConfig.Colors.BloodCrimson, function()
			if modal.Parent then modal:Destroy() end
			_pendingPadConfirmLane = nil
			AudioController.PlaySFX("Cancel", 1.0, 0.3)
		end)
	end

	_flyCoinsFn = function(amount: number, originScale: Vector2)
		if not _spoilsLayer or not gui.Enabled or amount <= 0 then
			return
		end
		local layerAbs = _spoilsLayer.AbsolutePosition
		local layerSize = _spoilsLayer.AbsoluteSize
		local targetCenter = if _coinHudBadge
			then (_coinHudBadge.AbsolutePosition + _coinHudBadge.AbsoluteSize * 0.5) - layerAbs
			else Vector2.new(layerSize.X - 70, 28)
		local targetGold = if _snapshot and _snapshot.gold then _snapshot.gold else (tonumber(_coinHudLabel and _coinHudLabel.Text) or 0) + amount
		local startGold = math.max(0, targetGold - amount)
		if _coinHudLabel then
			_coinHudLabel.Text = tostring(startGold)
		end

		local coinCount = math.clamp(amount, 4, 10)
		for i = 1, coinCount do
			local coin = Instance.new("Frame")
			coin.Size = UDim2.new(0, 28, 0, 28)
			local angle = ((i - 1) / coinCount) * math.pi * 2
			local startX = layerSize.X * originScale.X + math.cos(angle) * 44
			local startY = layerSize.Y * originScale.Y + math.sin(angle) * 24
			coin.Position = UDim2.fromOffset(startX, startY)
			coin.AnchorPoint = Vector2.new(0.5, 0.5)
			coin.BackgroundColor3 = Color3.fromRGB(246, 198, 72)
			coin.BorderSizePixel = 0
			coin.ZIndex = 48
			coin.Parent = _spoilsLayer
			Instance.new("UICorner", coin).CornerRadius = UDim.new(1, 0)
			local cStroke = Instance.new("UIStroke")
			cStroke.Color = Color3.fromRGB(255, 240, 170)
			cStroke.Thickness = 2
			cStroke.Parent = coin
			local cLbl = Instance.new("TextLabel")
			cLbl.Size = UDim2.fromScale(1, 1)
			cLbl.BackgroundTransparency = 1
			cLbl.Font = ThemeConfig.Fonts.Title
			cLbl.Text = "🪙"
			cLbl.TextScaled = true
			cLbl.ZIndex = 49
			cLbl.Parent = coin

			local cScale = Instance.new("UIScale")
			cScale.Scale = 0.25
			cScale.Parent = coin
			TweenService:Create(cScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

			task.delay(0.22 + (i - 1) * 0.055, function()
				if not coin.Parent then
					return
				end
				local flyTw = TweenService:Create(coin, TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Position = UDim2.fromOffset(targetCenter.X, targetCenter.Y),
					Size = UDim2.new(0, 16, 0, 16),
					Rotation = 180,
				})
				flyTw:Play()
				flyTw.Completed:Connect(function()
					if coin.Parent then coin:Destroy() end
					if _coinHudLabel then
						local frac = i / coinCount
						_coinHudLabel.Text = tostring(math.round(startGold + amount * frac))
					end
					if _coinHudBadge then
						local badgeScale = _coinHudBadge:FindFirstChildOfClass("UIScale") or Instance.new("UIScale", _coinHudBadge)
						badgeScale.Scale = 1.18
						TweenService:Create(badgeScale, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
					end
					AudioController.PlaySFX("Hover", 1.25 + i * 0.03, 0.2)
				end)
			end)
		end
	end

	_openGreedTollFn = function(offer: GameTypes.GreedTollOffer)
		if gui:FindFirstChild("GreedTollModal") or _greedUiBusy then
			return
		end
		_greedUiBusy = true

		local overlay = Instance.new("Frame")
		overlay.Name = "GreedTollModal"
		overlay.Size = UDim2.fromScale(1, 1)
		overlay.BackgroundColor3 = Color3.fromRGB(6, 4, 2)
		overlay.BackgroundTransparency = 0.42
		overlay.BorderSizePixel = 0
		overlay.Active = true
		overlay.ZIndex = 44
		overlay.Parent = gui

		local modal = Instance.new("Frame")
		modal.Size = UDim2.fromOffset(500, 274)
		modal.Position = UDim2.fromScale(0.5, 0.48)
		modal.AnchorPoint = Vector2.new(0.5, 0.5)
		modal.Active = true
		modal.ZIndex = 45
		UIStyleUtil.StyleParchmentPanel(modal, ThemeConfig.SinColors.Greed)
		modal.Parent = overlay

		local mScale = Instance.new("UIScale")
		mScale.Scale = 0.86
		mScale.Parent = modal
		TweenService:Create(mScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

		local hdr = Instance.new("TextLabel")
		hdr.Size = UDim2.new(1, -28, 0, 32)
		hdr.Position = UDim2.new(0.5, 0, 0, 14)
		hdr.AnchorPoint = Vector2.new(0.5, 0)
		hdr.BackgroundTransparency = 1
		hdr.Font = ThemeConfig.Fonts.Title
		hdr.Text = "A AVAREZA EXIGE TRIBUTO"
		hdr.TextColor3 = ThemeConfig.SinColors.Greed
		hdr.TextScaled = true
		hdr.ZIndex = 46
		hdr.Parent = modal

		local desc = Instance.new("TextLabel")
		desc.Size = UDim2.new(1, -36, 0, 60)
		desc.Position = UDim2.new(0.5, 0, 0, 52)
		desc.AnchorPoint = Vector2.new(0.5, 0)
		desc.BackgroundTransparency = 1
		desc.Font = ThemeConfig.Fonts.Body
		desc.TextWrapped = true
		desc.Text = if offer.reason == "BloodCard" and offer.cardName
			then `Para invocar {offer.cardName} (2+ de Sangue), pague {offer.goldCost} moedas ou {offer.boneCost} Ossos.\nCaso recuse, uma Pedra de Ouro (0⚔/5♥) bloqueará um espaço seu!`
			else `Tributo da Avareza: pague {offer.goldCost} moedas ou {offer.boneCost} Ossos neste turno.\nCaso recuse ou não tenha, uma Pedra de Ouro (0⚔/5♥) bloqueará seu campo!`
		desc.TextColor3 = ThemeConfig.Colors.BoneWhite
		desc.TextSize = 18
		desc.ZIndex = 46
		desc.Parent = modal

		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -32, 0, 118)
		row.Position = UDim2.new(0.5, 0, 1, -20)
		row.AnchorPoint = Vector2.new(0.5, 1)
		row.BackgroundTransparency = 1
		row.ZIndex = 46
		row.Parent = modal

		local list = Instance.new("UIListLayout")
		list.FillDirection = Enum.FillDirection.Horizontal
		list.HorizontalAlignment = Enum.HorizontalAlignment.Center
		list.VerticalAlignment = Enum.VerticalAlignment.Center
		list.Padding = UDim.new(0, 10)
		list.Parent = row

		local resolving = false
		local function submitChoice(choice: "Gold" | "Bones" | "Refuse")
			if resolving then return end
			resolving = true
			local res = combatBossFn:InvokeServer({ action = "ResolveGreedToll", choice = choice })
			if overlay.Parent then overlay:Destroy() end
			_greedUiBusy = false
			if res and res.ok and res.snapshot then
				AudioController.PlaySFX(if choice == "Refuse" then "Cancel" else "Confirm", 1.0, 0.4)
				if offer.reason == "BloodCard" and offer.lane then
					local played = getLaneCard(res.snapshot.playerLanes, offer.lane)
					local pPart = _playerSlotParts[offer.lane]
					if played and pPart and played.definitionId ~= "GoldBoulder" then
						_animating = true
						animate3DCardFlyIn(played, pPart)
						local burstCols = getSinCardGlowColors(played)
						if isRareCard(played) or burstCols then
							spawnRareYellowExplosion3D(pPart.Position + Vector3.new(0, 0.14, 0), burstCols)
						end
						_animating = false
					end
				end
				applySnapshotToUI(res.snapshot)
			else
				AudioController.PlaySFX("Cancel", 0.85, 0.3)
				if _snapshot then applySnapshotToUI(_snapshot) end
			end
		end

		local function makeTollBtn(titleTxt: string, subTxt: string, enabled: boolean, accent: Color3, onAct: () -> ()): TextButton
			local btn = Instance.new("TextButton")
			btn.Size = UDim2.fromOffset(146, 98)
			btn.BackgroundColor3 = if enabled then Color3.fromRGB(32, 24, 16) else Color3.fromRGB(20, 16, 14)
			btn.Text = ""
			btn.AutoButtonColor = false
			btn.Active = enabled
			btn.ZIndex = 47
			btn.Parent = row
			Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
			local bs = Instance.new("UIStroke")
			bs.Color = if enabled then accent else Color3.fromRGB(72, 62, 54)
			bs.Thickness = if enabled then 2.2 else 1.2
			bs.Parent = btn

			local t1 = Instance.new("TextLabel")
			t1.Size = UDim2.new(1, -10, 0, 42)
			t1.Position = UDim2.new(0.5, 0, 0, 12)
			t1.AnchorPoint = Vector2.new(0.5, 0)
			t1.BackgroundTransparency = 1
			t1.Font = ThemeConfig.Fonts.Title
			t1.Text = titleTxt
			t1.TextColor3 = if enabled then accent else ThemeConfig.Colors.MutedAsh
			t1.TextScaled = true
			t1.ZIndex = 48
			t1.Parent = btn

			local t2 = Instance.new("TextLabel")
			t2.Size = UDim2.new(1, -10, 0, 32)
			t2.Position = UDim2.new(0.5, 0, 1, -10)
			t2.AnchorPoint = Vector2.new(0.5, 1)
			t2.BackgroundTransparency = 1
			t2.Font = ThemeConfig.Fonts.Mono
			t2.Text = subTxt
			t2.TextColor3 = if enabled then ThemeConfig.Colors.AgedPaper else Color3.fromRGB(110, 96, 86)
			t2.TextScaled = true
			t2.ZIndex = 48
			t2.Parent = btn

			if enabled then
				btn.MouseEnter:Connect(function()
					AudioController.PlaySFX("Hover", 1.12, 0.2)
					bs.Thickness = 3.2
				end)
				btn.MouseLeave:Connect(function()
					bs.Thickness = 2.2
				end)
				btn.Activated:Connect(onAct)
			end
			return btn
		end

		local firstBtn = makeTollBtn(
			`🪙 {offer.goldCost} MOEDAS`,
			if offer.canPayGold then "Pagar em Ouro" else "Ouro insuficiente",
			offer.canPayGold,
			ThemeConfig.SinColors.Greed,
			function() submitChoice("Gold") end
		)
		local boneBtn = makeTollBtn(
			`🦴 {offer.boneCost} OSSOS`,
			if offer.canPayBones then "Pagar em Ossos" else "Ossos insuficientes",
			offer.canPayBones,
			ThemeConfig.Colors.BoneWhite,
			function() submitChoice("Bones") end
		)
		local refBtn = makeTollBtn(
			"🪨 RECUSAR",
			"Pedra de Ouro 0/5",
			true,
			ThemeConfig.Colors.BloodCrimson,
			function() submitChoice("Refuse") end
		)
		GamepadController.FocusFirst(modal, if offer.canPayGold then firstBtn elseif offer.canPayBones then boneBtn else refBtn)
	end

	_openGreedSaleFn = function(sale: GameTypes.GreedSaleOffer)
		if gui:FindFirstChild("GreedSaleModal") or _greedUiBusy then
			return
		end
		_greedUiBusy = true

		local overlay = Instance.new("Frame")
		overlay.Name = "GreedSaleModal"
		overlay.Size = UDim2.fromScale(1, 1)
		overlay.BackgroundColor3 = Color3.fromRGB(8, 6, 3)
		overlay.BackgroundTransparency = 0.28
		overlay.BorderSizePixel = 0
		overlay.Active = true
		overlay.ZIndex = 44
		overlay.Parent = gui

		-- Initial offer box ("Aceitar" / "Recusar")
		local offerBox = Instance.new("Frame")
		offerBox.Size = UDim2.fromOffset(540, 232)
		offerBox.Position = UDim2.fromScale(0.5, 0.5)
		offerBox.AnchorPoint = Vector2.new(0.5, 0.5)
		offerBox.Active = true
		offerBox.ZIndex = 45
		UIStyleUtil.StyleParchmentPanel(offerBox, ThemeConfig.SinColors.Greed)
		offerBox.Parent = overlay

		local obScale = Instance.new("UIScale")
		obScale.Scale = 0.86
		obScale.Parent = offerBox
		TweenService:Create(obScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

		local obTitle = Instance.new("TextLabel")
		obTitle.Size = UDim2.new(1, -28, 0, 32)
		obTitle.Position = UDim2.new(0.5, 0, 0, 14)
		obTitle.AnchorPoint = Vector2.new(0.5, 0)
		obTitle.BackgroundTransparency = 1
		obTitle.Font = ThemeConfig.Fonts.Title
		obTitle.Text = "A AVAREZA — PROPOSTA DE COMPRA"
		obTitle.TextColor3 = ThemeConfig.SinColors.Greed
		obTitle.TextScaled = true
		obTitle.ZIndex = 46
		obTitle.Parent = offerBox

		local obPrompt = Instance.new("TextLabel")
		obPrompt.Size = UDim2.new(1, -36, 0, 74)
		obPrompt.Position = UDim2.new(0.5, 0, 0, 56)
		obPrompt.AnchorPoint = Vector2.new(0.5, 0)
		obPrompt.BackgroundTransparency = 1
		obPrompt.Font = ThemeConfig.Fonts.Body
		obPrompt.TextWrapped = true
		obPrompt.Text = `"{sale.promptText}"`
		obPrompt.TextColor3 = ThemeConfig.Colors.BoneWhite
		obPrompt.TextSize = 22
		obPrompt.ZIndex = 46
		obPrompt.Parent = offerBox

		local function handleRefuseSale()
			offerBox.Visible = false
			local res = combatBossFn:InvokeServer({ action = "RefuseGreedSale" })
			DialogueController.PlaySequence("A Avareza", ThemeConfig.SinColors.Greed, {
				"Ganância de tolo... segura suas migalhas como se fossem tesouros. Pois bem, meu cofre cobrará tudo com juros!",
			})
			if overlay.Parent then overlay:Destroy() end
			_greedUiBusy = false
			if res and res.ok and res.snapshot then
				applySnapshotToUI(res.snapshot)
			end
		end

		local acceptBtn = UIStyleUtil.CreateActionButton(offerBox, "ACEITAR", UDim2.fromOffset(180, 44), UDim2.new(0.30, 0, 1, -24), {
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.1, 0.4)
				offerBox.Visible = false

				-- Full Deck Sale Browser (includes hand, un-drawn drawPile, and active cards)
				local deckBox = Instance.new("Frame")
				deckBox.Size = UDim2.new(0.84, 0, 0.78, 0)
				deckBox.Position = UDim2.fromScale(0.5, 0.5)
				deckBox.AnchorPoint = Vector2.new(0.5, 0.5)
				deckBox.Active = true
				deckBox.ZIndex = 45
				UIStyleUtil.StyleParchmentPanel(deckBox, ThemeConfig.SinColors.Greed)
				deckBox.Parent = overlay

				local hdr = Instance.new("TextLabel")
				hdr.Size = UDim2.new(1, -30, 0, 34)
				hdr.Position = UDim2.new(0.5, 0, 0, 12)
				hdr.AnchorPoint = Vector2.new(0.5, 0)
				hdr.BackgroundTransparency = 1
				hdr.Font = ThemeConfig.Fonts.Title
				hdr.Text = "VENDA UMA CARTA DO SEU BARALHO COMPLETO (MÃO + MONTE)"
				hdr.TextColor3 = ThemeConfig.SinColors.Greed
				hdr.TextScaled = true
				hdr.ZIndex = 46
				hdr.Parent = deckBox

				local sub = Instance.new("TextLabel")
				sub.Size = UDim2.new(1, -30, 0, 20)
				sub.Position = UDim2.new(0.5, 0, 0, 46)
				sub.AnchorPoint = Vector2.new(0.5, 0)
				sub.BackgroundTransparency = 1
				sub.Font = ThemeConfig.Fonts.Mono
				sub.Text = "Clique na carta para vendê-la por ouro  •  Clique em um selo para ler"
				sub.TextColor3 = ThemeConfig.Colors.AgedPaper
				sub.TextScaled = true
				sub.ZIndex = 46
				sub.Parent = deckBox

				local scroll = Instance.new("ScrollingFrame")
				scroll.Size = UDim2.new(1, -32, 1, -138)
				scroll.Position = UDim2.new(0.5, 0, 0, 74)
				scroll.AnchorPoint = Vector2.new(0.5, 0)
				scroll.BackgroundTransparency = 1
				scroll.BorderSizePixel = 0
				scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
				scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
				scroll.ZIndex = 46
				scroll.Parent = deckBox

				local grid = Instance.new("UIGridLayout")
				grid.CellSize = UDim2.fromOffset(148, 246)
				grid.CellPadding = UDim2.fromOffset(14, 14)
				grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
				grid.SortOrder = Enum.SortOrder.LayoutOrder
				grid.Parent = scroll

				local sellingNow = false
				for idx, item in sale.items do
					local slot = Instance.new("TextButton")
					slot.Name = "SaleCardSlot_" .. idx
					slot.Size = UDim2.fromOffset(148, 246)
					slot.BackgroundTransparency = 1
					slot.Text = ""
					slot.AutoButtonColor = false
					slot.ZIndex = 47
					slot.LayoutOrder = idx
					slot.Parent = scroll

					local cv = CardView.Create(slot, UDim2.fromOffset(144, 198), UDim2.new(0.5, 0, 0, 102), false)
					cv.root.ZIndex = 48
					cv.setData({
						name = item.card.name,
						species = item.card.species,
						race = item.card.race,
						illustrationId = item.card.illustrationId,
						attack = item.card.attack,
						health = item.card.currentHealth,
						cost = item.card.cost,
						resourceType = item.card.resourceType,
						sigils = item.card.sigils,
						isMerged = item.card.permanentModifiers ~= nil and table.find(item.card.permanentModifiers, "Merged") ~= nil,
					})

					local priceTag = Instance.new("TextLabel")
					priceTag.Size = UDim2.new(0.92, 0, 0, 34)
					priceTag.Position = UDim2.new(0.5, 0, 1, -2)
					priceTag.AnchorPoint = Vector2.new(0.5, 1)
					priceTag.BackgroundColor3 = Color3.fromRGB(36, 26, 12)
					priceTag.Font = ThemeConfig.Fonts.Numbers
					priceTag.Text = `🪙 Vender: {item.price}`
					priceTag.TextColor3 = Color3.fromRGB(255, 224, 72)
					priceTag.TextScaled = true
					priceTag.ZIndex = 49
					priceTag.Parent = slot
					Instance.new("UICorner", priceTag).CornerRadius = UDim.new(0, 6)
					local pStroke = Instance.new("UIStroke")
					pStroke.Color = ThemeConfig.SinColors.Greed
					pStroke.Thickness = 1.6
					pStroke.Parent = priceTag

					slot.Activated:Connect(function()
						if sellingNow or CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then
							return
						end
						sellingNow = true
						local res = combatBossFn:InvokeServer({ action = "SellGreedCard", uid = item.uid })
						if not res or not res.ok or not res.snapshot then
							sellingNow = false
							AudioController.PlaySFX("Cancel", 0.85, 0.3)
							return
						end

						deckBox:Destroy()
						-- Keep coin badge showing pre-sale gold until coins fly in
						if _coinHudLabel then
							_coinHudLabel.Text = tostring(math.max(0, (res.snapshot.gold or 0) - item.price))
						end

						-- Cinematic sell VFX: flash -> escalating neon-yellow glow -> paper explosion -> coin reveal & flight!
						local fxWrap = Instance.new("Frame")
						fxWrap.Size = UDim2.fromOffset(186, 266)
						fxWrap.Position = UDim2.fromScale(0.5, 0.48)
						fxWrap.AnchorPoint = Vector2.new(0.5, 0.5)
						fxWrap.BackgroundTransparency = 1
						fxWrap.ZIndex = 50
						fxWrap.Parent = overlay

						local flashRing = Instance.new("Frame")
						flashRing.Size = UDim2.fromOffset(220, 300)
						flashRing.Position = UDim2.fromScale(0.5, 0.48)
						flashRing.AnchorPoint = Vector2.new(0.5, 0.5)
						flashRing.BackgroundColor3 = Color3.fromRGB(255, 242, 112)
						flashRing.BackgroundTransparency = 0.88
						flashRing.BorderSizePixel = 0
						flashRing.ZIndex = 49
						flashRing.Parent = overlay
						Instance.new("UICorner", flashRing).CornerRadius = UDim.new(0, 14)

						local soldCv = CardView.Create(fxWrap, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
						soldCv.root.ZIndex = 51
						soldCv.setData({
							name = item.card.name,
							species = item.card.species,
							race = item.card.race,
							illustrationId = item.card.illustrationId,
							attack = item.card.attack,
							health = item.card.currentHealth,
							cost = item.card.cost,
							resourceType = item.card.resourceType,
							sigils = item.card.sigils,
						})

						local neonOv = Instance.new("Frame")
						neonOv.Size = UDim2.fromScale(1, 1)
						neonOv.BackgroundColor3 = Color3.fromRGB(255, 232, 64)
						neonOv.BackgroundTransparency = 0.92
						neonOv.BorderSizePixel = 0
						neonOv.ZIndex = 55
						neonOv.Parent = soldCv.root
						Instance.new("UICorner", neonOv).CornerRadius = UDim.new(0, 6)

						AudioController.PlaySFX("CardSelect", 1.15, 0.45)
						TweenService:Create(flashRing, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
							Size = UDim2.fromOffset(310, 410),
							BackgroundTransparency = 0.12,
						}):Play()
						TweenService:Create(neonOv, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
							BackgroundTransparency = 0.05,
						}):Play()

						for tick = 1, 8 do
							CameraController.Shake(0.04 + tick * 0.02, 0.08)
							fxWrap.Position = UDim2.new(0.5, math.random(-5, 5), 0.48, math.random(-4, 4))
							task.wait(0.075)
						end

						-- Paper explosion + bright gold coin burst from inside the card
						CameraController.Shake(0.28, 0.30)
						AudioController.PlaySFX("Confirm", 1.32, 0.55)
						fxWrap:Destroy()
						TweenService:Create(flashRing, TweenInfo.new(0.28), { Size = UDim2.fromOffset(420, 420), BackgroundTransparency = 1 }):Play()

						for s = 1, 26 do
							local ang = (s / 26) * math.pi * 2 + (math.random() - 0.5) * 0.35
							local dist = 90 + math.random() * 145
							local shard = Instance.new("Frame")
							shard.Size = UDim2.fromOffset(math.random(8, 16), math.random(6, 12))
							shard.Position = UDim2.fromScale(0.5, 0.48)
							shard.AnchorPoint = Vector2.new(0.5, 0.5)
							shard.Rotation = math.random(0, 360)
							shard.BackgroundColor3 = if s % 3 == 0 then Color3.fromRGB(255, 224, 68) else ThemeConfig.Colors.AgedPaper
							shard.BorderSizePixel = 0
							shard.ZIndex = 54
							shard.Parent = overlay
							TweenService:Create(shard, TweenInfo.new(0.52, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
								Position = UDim2.new(0.5, math.cos(ang) * dist, 0.48, math.sin(ang) * dist + 45),
								Rotation = shard.Rotation + math.random(-140, 140),
								BackgroundTransparency = 1,
							}):Play()
							task.delay(0.55, function()
								if shard.Parent then shard:Destroy() end
							end)
						end

						local coinBurst = Instance.new("TextLabel")
						coinBurst.Size = UDim2.fromOffset(300, 74)
						coinBurst.Position = UDim2.fromScale(0.5, 0.48)
						coinBurst.AnchorPoint = Vector2.new(0.5, 0.5)
						coinBurst.BackgroundColor3 = Color3.fromRGB(24, 18, 8)
						coinBurst.Font = ThemeConfig.Fonts.Numbers
						coinBurst.Text = `🪙 +{item.price} OURO`
						coinBurst.TextColor3 = Color3.fromRGB(255, 232, 88)
						coinBurst.TextScaled = true
						coinBurst.ZIndex = 56
						coinBurst.Parent = overlay
						Instance.new("UICorner", coinBurst).CornerRadius = UDim.new(0, 10)
						local cbStroke = Instance.new("UIStroke")
						cbStroke.Color = Color3.fromRGB(255, 224, 64)
						cbStroke.Thickness = 2.6
						cbStroke.Parent = coinBurst

						if _flyCoinsFn then
							_snapshot = res.snapshot
							_flyCoinsFn(item.price, Vector2.new(0.5, 0.48))
						end
						task.wait(0.95)
						DialogueController.PlaySequence("A Avareza", ThemeConfig.SinColors.Greed, {
							`Um negócio brilhante! {item.price} moedas em ouro valem muito mais do que carne perecível.`,
						})
						if overlay.Parent then overlay:Destroy() end
						_greedUiBusy = false
						applySnapshotToUI(res.snapshot)
					end)
				end

				local backBtn = UIStyleUtil.CreateActionButton(deckBox, "RECUSAR E VOLTAR", UDim2.fromOffset(220, 40), UDim2.new(0.5, 0, 1, -18), {
					onClick = function()
						deckBox:Destroy()
						handleRefuseSale()
					end,
				})
				backBtn.AnchorPoint = Vector2.new(0.5, 1)
				backBtn.ZIndex = 48
			end,
		})
		acceptBtn.AnchorPoint = Vector2.new(0.5, 1)
		acceptBtn.ZIndex = 47

		local declineBtn = UIStyleUtil.CreateActionButton(offerBox, "RECUSAR", UDim2.fromOffset(180, 44), UDim2.new(0.70, 0, 1, -24), {
			onClick = function()
				AudioController.PlaySFX("Cancel", 0.9, 0.3)
				handleRefuseSale()
			end,
		})
		declineBtn.AnchorPoint = Vector2.new(0.5, 1)
		declineBtn.ZIndex = 47
		GamepadController.FocusFirst(offerBox, acceptBtn)
	end

	_openEnvyCopyModalFn = function(offer: GameTypes.EnvyCopyOffer)
		if gui:FindFirstChild("EnvyCopyModal") then
			return
		end
		local overlay = Instance.new("Frame")
		overlay.Name = "EnvyCopyModal"
		overlay.Size = UDim2.fromScale(1, 1)
		overlay.BackgroundColor3 = Color3.fromRGB(10, 4, 18)
		overlay.BackgroundTransparency = 0.28
		overlay.ZIndex = 44
		overlay.Active = true
		overlay.Parent = gui

		local box = Instance.new("Frame")
		box.Size = UDim2.fromOffset(510, 268)
		box.Position = UDim2.fromScale(0.5, 0.5)
		box.AnchorPoint = Vector2.new(0.5, 0.5)
		box.ZIndex = 45
		box.BackgroundColor3 = Color3.fromRGB(20, 10, 32)
		box.Parent = overlay
		Instance.new("UICorner", box).CornerRadius = UDim.new(0, 12)
		local bgGrad = Instance.new("UIGradient")
		bgGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(48, 16, 78)),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(22, 10, 36)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 6, 20)),
		})
		bgGrad.Rotation = 135
		bgGrad.Parent = box
		local bStroke = Instance.new("UIStroke")
		bStroke.Color = ThemeConfig.SinColors.Envy
		bStroke.Thickness = 3
		bStroke.Parent = box

		local bScale = Instance.new("UIScale")
		bScale.Scale = 0.85
		bScale.Parent = box
		TweenService:Create(bScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

		local speakerLbl = Instance.new("TextLabel")
		speakerLbl.Size = UDim2.new(1, -28, 0, 28)
		speakerLbl.Position = UDim2.new(0.5, 0, 0, 14)
		speakerLbl.AnchorPoint = Vector2.new(0.5, 0)
		speakerLbl.BackgroundTransparency = 1
		speakerLbl.Font = ThemeConfig.Fonts.Title
		speakerLbl.Text = "🪞 [Inveja:]"
		speakerLbl.TextColor3 = Color3.fromRGB(218, 146, 255)
		speakerLbl.TextScaled = true
		speakerLbl.ZIndex = 46
		speakerLbl.Parent = box

		local msgLbl = Instance.new("TextLabel")
		msgLbl.Size = UDim2.new(1, -36, 0, 56)
		msgLbl.Position = UDim2.new(0.5, 0, 0, 44)
		msgLbl.AnchorPoint = Vector2.new(0.5, 0)
		msgLbl.BackgroundTransparency = 1
		msgLbl.Font = ThemeConfig.Fonts.Title
		msgLbl.TextWrapped = true
		msgLbl.Text = "Devo copiar o selo dessa carta?"
		msgLbl.TextColor3 = Color3.fromRGB(246, 232, 255)
		msgLbl.TextScaled = true
		msgLbl.ZIndex = 46
		msgLbl.Parent = box

		local targetLbl = Instance.new("TextLabel")
		targetLbl.Size = UDim2.new(1, -36, 0, 32)
		targetLbl.Position = UDim2.new(0.5, 0, 0, 108)
		targetLbl.AnchorPoint = Vector2.new(0.5, 0)
		targetLbl.BackgroundTransparency = 1
		targetLbl.Font = ThemeConfig.Fonts.Mono
		targetLbl.TextWrapped = true
		targetLbl.Text = `Alvo: {offer.targetName}  •  Selo(s): {table.concat(offer.sigils, ", ")}`
		targetLbl.TextColor3 = Color3.fromRGB(198, 130, 255)
		targetLbl.TextScaled = true
		targetLbl.ZIndex = 46
		targetLbl.Parent = box

		local alive = true
		task.spawn(function()
			local t = 0
			while alive and overlay.Parent do
				t += 0.05
				msgLbl.Position = UDim2.new(0.5, math.sin(t * 2.2) * 2, 0, 44 + math.sin(t * 3.1) * 3)
				task.wait(0.03)
			end
		end)

		local busy = false
		local function submitEnvy(accept: boolean)
			if busy then return end
			busy = true
			alive = false
			local res = combatBossFn:InvokeServer({ action = "ResolveEnvyCopy", accept = accept })
			if overlay.Parent then overlay:Destroy() end
			GamepadController.ClearFocus()
			if res and res.ok and res.snapshot then
				AudioController.PlaySFX(if accept then "Confirm" else "Cancel", 1.15, 0.42)
				applySnapshotToUI(res.snapshot)
			elseif _snapshot then
				applySnapshotToUI(_snapshot)
			end
		end

		local simBtn = UIStyleUtil.CreateActionButton(box, "SIM", UDim2.fromOffset(170, 46), UDim2.new(0.30, 0, 1, -24), {
			onClick = function() submitEnvy(true) end,
		})
		simBtn.AnchorPoint = Vector2.new(0.5, 1)
		simBtn.ZIndex = 47

		local naoBtn = UIStyleUtil.CreateActionButton(box, "NÃO", UDim2.fromOffset(170, 46), UDim2.new(0.70, 0, 1, -24), {
			onClick = function() submitEnvy(false) end,
		})
		naoBtn.AnchorPoint = Vector2.new(0.5, 1)
		naoBtn.ZIndex = 47
		GamepadController.EnsureGroup(box)
		GamepadController.FocusFirst(box, simBtn)
	end

	local drawPrompt = Instance.new("Frame")
	drawPrompt.Name = "DrawPromptBanner"
	drawPrompt.Size = UDim2.new(0, 560, 0, 74)
	drawPrompt.Position = UDim2.new(0.48, 0, 0.69, 0)
	drawPrompt.AnchorPoint = Vector2.new(0.5, 0.5)
	drawPrompt.BackgroundColor3 = Color3.fromRGB(14, 12, 18)
	drawPrompt.BackgroundTransparency = 0.14
	drawPrompt.Visible = false
	drawPrompt.ZIndex = 16
	drawPrompt.Parent = gui
	Instance.new("UICorner", drawPrompt).CornerRadius = UDim.new(0, 8)
	local dpStroke = Instance.new("UIStroke")
	dpStroke.Color = ThemeConfig.Colors.CandleAmber
	dpStroke.Thickness = 1.8
	dpStroke.Parent = drawPrompt
	local dpText = Instance.new("TextLabel")
	dpText.Size = UDim2.new(1, -20, 0, 26)
	dpText.Position = UDim2.new(0.5, 0, 0, 8)
	dpText.AnchorPoint = Vector2.new(0.5, 0)
	dpText.BackgroundTransparency = 1
	dpText.Font = ThemeConfig.Fonts.Mono
	dpText.Text = "FASE DE COMPRA"
	dpText.TextColor3 = ThemeConfig.Colors.BoneWhite
	dpText.TextSize = 14
	dpText.ZIndex = 17
	dpText.Parent = drawPrompt
	local dpGlyphs = Instance.new("Frame")
	dpGlyphs.Size = UDim2.new(1, -20, 0, 30)
	dpGlyphs.Position = UDim2.new(0.5, 0, 0, 36)
	dpGlyphs.AnchorPoint = Vector2.new(0.5, 0)
	dpGlyphs.BackgroundTransparency = 1
	dpGlyphs.ZIndex = 17
	dpGlyphs.Parent = drawPrompt
	local dpgLayout = Instance.new("UIListLayout")
	dpgLayout.FillDirection = Enum.FillDirection.Horizontal
	dpgLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	dpgLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	dpgLayout.Padding = UDim.new(0, 14)
	dpgLayout.Parent = dpGlyphs
	_drawPromptBanner = drawPrompt
	_drawPromptText = dpText
	_drawPromptGlyphs = dpGlyphs

	local drawDeckCallbacks = {
		onHover = function() AudioController.PlaySFX("Hover", 1.0, 0.25) end,
		onClick = function()
			if _animating then return end
			if _tutorialHooks then
				_tutorialHooks.onDraw("Deck")
				return
			end
			if _snapshot and _snapshot.blessings and table.find(_snapshot.blessings, "TricksterBlessing") ~= nil and _snapshot.drawPilePreview and #_snapshot.drawPilePreview > 0 then
				openTricksterPicker(_snapshot.drawPilePreview)
				return
			end
			_animating = true
			local prevSnap = _snapshot
			local res = drawFn:InvokeServer("Deck")
			if res and res.ok and res.snapshot then
				AudioController.PlaySFX("Confirm", 1.05, 0.3)
				task.spawn(function()
					animateDrawnCardRise(prevSnap, res.snapshot)
				end)
			else
				_animating = false
			end
		end,
	}
	_drawDeckBtn = UIStyleUtil.CreateActionButton(controls, "MONTE", UDim2.new(1, 0, 0, 38), UDim2.new(0.5, 0, 0.24, 0), drawDeckCallbacks)
	_drawDeckBtn.Selectable = false
	_qol.drawDeck = drawDeckCallbacks.onClick

	local drawSquirrelCallbacks = {
		onHover = function() AudioController.PlaySFX("Hover", 1.0, 0.25) end,
		onClick = function()
			if _animating then return end
			if _tutorialHooks then
				_tutorialHooks.onDraw("Squirrel")
				return
			end
			_animating = true
			local prevSnap = _snapshot
			local res = drawFn:InvokeServer("Squirrel")
			if res and res.ok and res.snapshot then
				AudioController.PlaySFX("Confirm", 1.05, 0.3)
				task.spawn(function()
					animateDrawnCardRise(prevSnap, res.snapshot)
				end)
			else
				_animating = false
			end
		end,
	}
	_drawSquirrelBtn = UIStyleUtil.CreateActionButton(controls, "ESQUILO", UDim2.new(1, 0, 0, 38), UDim2.new(0.5, 0, 0.58, 0), drawSquirrelCallbacks)
	_drawSquirrelBtn.Selectable = false
	_qol.drawSquirrel = drawSquirrelCallbacks.onClick

	local sacrificeCallbacks = {
		onHover = function() AudioController.PlaySFX("Hover", 0.95, 0.25) end,
		onClick = function()
			if _animating then return end
			_selectedCardUid = nil
			_sacrificeMode = not _sacrificeMode
			if _snapshot then applySnapshotToUI(_snapshot) end
		end,
	}
	_sacrificeBtn = UIStyleUtil.CreateActionButton(controls, "SACRIFICAR", UDim2.new(1, 0, 0, 36), UDim2.new(0.5, 0, 0.35, 0), sacrificeCallbacks)
	_sacrificeBtn.Selectable = false
	_qol.toggleSacrifice = sacrificeCallbacks.onClick

	_endTurnBtn = UIStyleUtil.CreateActionButton(controls, "🔔 SINO", UDim2.new(1, 0, 0, 40), UDim2.new(0.5, 0, 0.72, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 1.05, 0.25) end,
		onClick = function()
			if _triggerBellAction then _triggerBellAction() end
		end,
	})
	_endTurnBtn.Selectable = false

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
	list.Padding = UDim.new(0, -14)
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
	_spoilsPlayed = false
	_bossDefeatSpoke = false
	if _spoilsLayer then
		_spoilsLayer:ClearAllChildren()
	end
	_hoveredLane = nil
	_hoveredBell = false
	_lastDisplayedBalance = snapshot.balance
	CameraController.SetMode("TableCombat")
	if _camToggleLabel then
		_camToggleLabel.Text = "[W] Visão Tabuleiro (Wx2 Zoom Inimigo)  •  [S] Visão Mão (Ativa)"
	end
	_gui.Enabled = true
	_combatSigilsProvider = function(): { string }
		if not _gui or not _gui.Enabled or not _snapshot then
			return {}
		end
		if _sacrificeMode then
			local pCard = getLaneCard(_snapshot.playerLanes, _qol.padLane)
			if pCard and pCard.sigils and #pCard.sigils > 0 then
				return pCard.sigils
			end
		end
		if _selectedCardUid then
			for _, c in _snapshot.hand do
				if c.uid == _selectedCardUid and c.sigils and #c.sigils > 0 then
					return c.sigils
				end
			end
		end
		local handCard = _snapshot.hand[_qol.padHandIdx]
		if handCard and handCard.sigils and #handCard.sigils > 0 then
			return handCard.sigils
		end
		local laneCard = getLaneCard(_snapshot.playerLanes, _qol.padLane) or getLaneCard(_snapshot.enemyLanes, _qol.padLane)
		if laneCard and laneCard.sigils and #laneCard.sigils > 0 then
			return laneCard.sigils
		end
		return {}
	end
	GamepadController.SetExternalSigilsProvider(_combatSigilsProvider)
	local activeSin = snapshot.mapSinId or snapshot.bossSinId
	DesertSceneryController.SetActive(activeSin == "Gluttony")
	SlothSceneryController.SetActive(activeSin == "Sloth")
	GreedSceneryController.SetActive(snapshot.isBoss == true and snapshot.bossSinId == "Greed", snapshot.bossPhase or 1, snapshot.greedVaultPoints or 0)
	AmbushSceneryController.SetActive(
		snapshot.isAmbush == true and not snapshot.isBoss,
		snapshot.totemKind :: any,
		snapshot.totemSigil
	)
	_bossIntroPlaying = false
	_greedUiBusy = false
	table.clear(_goldStatueGrads)

	if snapshot.isBoss and snapshot.bossSinId then
		setOpponentEyesVisible(false, false)
		BossVisualController.Show(snapshot.bossSinId)
		local bDef = BossConfig.Get(snapshot.bossSinId)
		if bDef then
			_bossIntroPlaying = true
			applySnapshotToUI(snapshot)
			task.spawn(function()
				DialogueController.PlaySequence(bDef.name, bDef.color, bDef.introLines)
				_bossIntroPlaying = false
				if _snapshot and _gui and _gui.Enabled then
					applySnapshotToUI(_snapshot)
				end
			end)
		else
			applySnapshotToUI(snapshot)
		end
	else
		BossVisualController.Hide()
		setOpponentEyesVisible(true, snapshot.isAmbush == true)
		applySnapshotToUI(snapshot)
	end

	if not _floatConn then
		_floatConn = RunService.RenderStepped:Connect(function(dt: number)
			_elapsed += dt
			_blinkTimer -= dt
			local blinkScaleY = 1
			if _blinkTimer <= 0 then
				if _blinkTimer > -0.14 then
					blinkScaleY = 0.14
				else
					_blinkTimer = 3.2 + math.random() * 2.5
				end
			end

			-- Selected hand card hover float & Rare / Sin Capital neon hand glow pulse
			for _, hv in _handVisuals do
				if hv.rareGlow and hv.rareGlow.Parent then
					local gs = hv.rareGlow:FindFirstChild("RareGlowStroke") :: UIStroke?
					if gs then
						gs.Transparency = 0.22 + 0.28 * math.sin(_elapsed * 4.2 + hv.phase)
						local sg = gs:FindFirstChild("SinGlowGradient") :: UIGradient?
						if sg then
							sg.Rotation = (_elapsed * 65 + hv.phase * 40) % 360
						end
					end
				end
				if _selectedCardUid == hv.uid and hv.cardRoot.Parent then
					local bobY = -38 + math.sin(_elapsed * 4.2 + hv.phase) * 5
					local rot = math.sin(_elapsed * 2.8 + hv.phase) * 2.0
					hv.cardRoot.Position = UDim2.new(0.5, 0, 0.5, bobY)
					hv.cardRoot.Rotation = rot
				end
			end

			-- Armadillo Safety Shield: trembling neon blue/dark-blue aura on 3D board cards
			for _, store in { _playerCards3D, _enemyCards3D } do
				for _, bCard in store do
					if bCard and bCard.part.Parent and bCard.hasShield and not bCard.isAttacking then
						local trembleX = math.sin(_elapsed * 32 + bCard.lane) * 0.018
						local trembleZ = math.cos(_elapsed * 26 + bCard.lane) * 0.012
						bCard.part.CFrame = bCard.baseCFrame + Vector3.new(trembleX, 0.015, trembleZ)
						if bCard.shieldHalo and bCard.shieldHalo.Parent then
							local pulse = 0.5 + 0.5 * math.sin(_elapsed * 5.2 + bCard.lane)
							bCard.shieldHalo.Color = Color3.fromRGB(16, 62, 186):Lerp(Color3.fromRGB(84, 214, 255), pulse)
							bCard.shieldHalo.Transparency = 0.28 + pulse * 0.22
							bCard.shieldHalo.CFrame = (bCard.baseCFrame - Vector3.new(0, 0.012, 0)) + Vector3.new(trembleX * 0.6, 0, trembleZ * 0.6)
						end
					end
					if bCard and bCard.part.Parent and bCard.investHalo and bCard.investHalo.Parent then
						local canInteract = (_snapshot ~= nil and _snapshot.phase == "Action" and not _animating)
						if canInteract then
							local pulse = 0.5 + 0.5 * math.sin(_elapsed * 4.8 + bCard.lane)
							bCard.investHalo.Color = Color3.fromRGB(255, 212, 24):Lerp(Color3.fromRGB(255, 252, 178), pulse)
							bCard.investHalo.Transparency = 0.18 + pulse * 0.22
						else
							bCard.investHalo.Transparency = 1
						end
					end
				end
			end

			-- GoldStatue animated yellow/dark-yellow neon gradient sweep
			for idx = #_goldStatueGrads, 1, -1 do
				local gg = _goldStatueGrads[idx]
				if not gg.Parent then
					table.remove(_goldStatueGrads, idx)
				else
					gg.Rotation = 115 + math.sin(_elapsed * 2.6) * 45
					gg.Offset = Vector2.new(math.sin(_elapsed * 2.2) * 0.18, math.cos(_elapsed * 2.2) * 0.12)
				end
			end

			-- Real-time 3D Board & Bell hover detection + Gamepad Thumbstick1 board navigation
			local mousePos = UserInputService:GetMouseLocation()
			local padMode = isGamepadActive()
			local modalOpen = (_gui ~= nil and (_gui:FindFirstChild("CardZoomModal") ~= nil or _gui:FindFirstChild("TricksterDrawModal") ~= nil or _gui:FindFirstChild("PadPlaceConfirmModal") ~= nil or _gui:FindFirstChild("GreedTollModal") ~= nil or _gui:FindFirstChild("GreedSaleModal") ~= nil or _gui:FindFirstChild("DesertInvestModal") ~= nil or (_resultModal ~= nil and _resultModal.Visible)))
			if padMode and _gui and _gui.Enabled and not _animating and _snapshot and not modalOpen then
				local now = os.clock()
				if now >= _stickCooldown then
					for _, gp in UserInputService:GetConnectedGamepads() do
						for _, st in UserInputService:GetGamepadState(gp) do
							if st.KeyCode == Enum.KeyCode.Thumbstick1 then
								local sx, sy = st.Position.X, st.Position.Y
								if math.abs(sx) > 0.62 and math.abs(sx) >= math.abs(sy) then
									_qol.padLane = stepPadLane(_snapshot, _qol.padLane, if sx < 0 then -1 else 1, _sacrificeMode, _selectedCardUid ~= nil)
									AudioController.PlaySFX("Hover", 1.05, 0.18)
									refreshPlayerLaneHighlights()
									_stickCooldown = now + 0.24
								elseif math.abs(sy) > 0.68 and math.abs(sy) > math.abs(sx) then
									if sy > 0 then
										local curMode = CameraController.GetMode()
										CameraController.SetMode(if curMode == "CombatBoardTopDown" then "CombatBoardEnemyZoom" else "CombatBoardTopDown")
									else
										CameraController.SetMode("TableCombat")
									end
									_stickCooldown = now + 0.28
								end
								break
							end
						end
					end
				end
			end
			if _gui and _gui.Enabled and not _animating and _snapshot and not modalOpen and (padMode or not isPointerOverCombatButton(mousePos)) then
				local targetKind: string
				local hitLane: number?
				if padMode then
					targetKind = "Lane"
					hitLane = _qol.padLane
				else
					targetKind, hitLane = raycastBoardTarget(mousePos)
				end
				local isEnemyHover = (targetKind == "EnemyZoom" or targetKind == "QueueZoom")
				if _statusLabel and _tutorialHooks == nil and not padMode then
					if isEnemyHover then
						_statusLabel.Text = "🔍 Clique na carta do oponente para dar Zoom"
					elseif _hoveredZoomKind ~= nil then
						if _snapshot.phase == "Draw" then
							_statusLabel.Text = "Compre 1 carta do monte ou pegue 1 Esquilo."
						elseif _sacrificeMode then
							_statusLabel.Text = "Sacrifício: Clique em uma criatura sua na mesa."
						elseif _selectedCardUid then
							_statusLabel.Text = "Passe o mouse nos espaços frontais e clique para invocar."
						else
							_statusLabel.Text = "Escolha uma carta da mão ou clique no Sino na mesa."
						end
					end
				end
				_hoveredZoomKind = if isEnemyHover then targetKind else nil
				local newBell = (_snapshot.phase == "Action" and targetKind == "Bell")
				local newLane = if (_snapshot.phase == "Action" and targetKind == "Lane") then hitLane else nil
				if newBell ~= _hoveredBell then
					_hoveredBell = newBell
					set3DBellHighlight(newBell)
					if newBell then AudioController.PlaySFX("Hover", 1.15, 0.18) end
				end
				if newLane ~= _hoveredLane then
					_hoveredLane = newLane
					refreshPlayerLaneHighlights()
					if newLane then AudioController.PlaySFX("Hover", 1.05, 0.15) end
				end
			else
				_hoveredZoomKind = nil
				if _hoveredBell then _hoveredBell = false; set3DBellHighlight(false) end
				if _hoveredLane ~= nil then _hoveredLane = nil; refreshPlayerLaneHighlights() end
			end

			-- Living Opponent Eyes: float organically, blink, and actively track player's cursor!
			if _sacrificeTargetMarker and _sacrificeTargetMarker.Enabled then
				_sacrificeTargetMarker.StudsOffset = Vector3.new(0, 1.32 + math.sin(_elapsed * 7.5) * 0.14, 0)
			end
			local room = getRoom()
			local oppEyes = if room then room:FindFirstChild("OpponentEyes3D") else nil
			if oppEyes then
				local cam = Workspace.CurrentCamera
				local vp = if cam and cam.ViewportSize.X > 0 then cam.ViewportSize else Vector2.new(1280, 720)
				local nx = math.clamp((mousePos.X / vp.X) * 2 - 1, -1, 1)
				local ny = math.clamp((mousePos.Y / vp.Y) * 2 - 1, -1, 1)

				local floatX = math.sin(_elapsed * 1.35) * 0.16 + nx * 0.08
				local floatY = math.cos(_elapsed * 1.95) * 0.10 - ny * 0.05
				for idx, xOff in { -0.22, 0.22 } do
					local sc = oppEyes:FindFirstChild(`EyeSclera_{idx}`) :: BasePart?
					local pu = oppEyes:FindFirstChild(`EyePupil_{idx}`) :: BasePart?
					if sc then
						sc.Size = Vector3.new(0.24, 0.16 * blinkScaleY, 0.12)
						sc.CFrame = CFrame.new(0.45 + xOff + floatX, 5.38 + floatY, -3.55)
					end
					if pu then
						pu.Size = Vector3.new(0.09, 0.09 * blinkScaleY, 0.08)
						pu.CFrame = CFrame.new(0.45 + xOff + floatX + nx * 0.065, 5.37 + floatY - ny * 0.042, -3.47)
					end
				end
			end
		end)
	end
end

function CombatController.SetTutorialHooks(hooks: TutorialHooks?)
	_tutorialHooks = hooks
end

function CombatController.ClearTutorialSelection()
	_selectedCardUid = nil
	_sacrificeMode = false
	if _snapshot then
		applySnapshotToUI(_snapshot)
	end
end

function CombatController.ApplyTutorialSnapshot(snapshot: CombatSnapshot, animateEvents: boolean?)
	if animateEvents and #snapshot.events > 0 then
		task.spawn(function()
			playTurnResolutionSequence(snapshot)
		end)
	else
		applySnapshotToUI(snapshot)
	end
end

function CombatController.PlayAdminSnapshot(snapshot: CombatSnapshot)
	if not _animating then
		task.spawn(function()
			playTurnResolutionSequence(snapshot)
		end)
	end
end

function CombatController.GetTutorialRefs()
	return {
		gui = _gui,
		drawDeckBtn = _drawDeckBtn,
		drawSquirrelBtn = _drawSquirrelBtn,
		sacrificeBtn = _sacrificeBtn,
		endTurnBtn = _endTurnBtn,
		handRow = _handRow,
		handVisuals = _handVisuals,
		playerSlotParts = _playerSlotParts,
		enemyCards3D = _enemyCards3D,
		updateBalanceVisual = updateBalanceVisual,
		setSlotHighlight = set3DSlotHighlight,
	}
end

function CombatController.Hide()
	_tutorialHooks = nil
	_spoilsPlayed = false
	_bossDefeatSpoke = false
	_pendingPadConfirmLane = nil
	GamepadController.ClearExternalSigilsProvider(_combatSigilsProvider)
	hideSacrificeTargetMarker()
	GamepadController.SetManualContext(nil)
	DesertSceneryController.SetActive(false)
	SlothSceneryController.SetActive(false)
	GreedSceneryController.SetActive(false)
	AmbushSceneryController.SetActive(false)
	_bossIntroPlaying = false
	_greedUiBusy = false
	table.clear(_goldStatueGrads)
	if _spoilsLayer then
		_spoilsLayer:ClearAllChildren()
	end
	BossVisualController.Hide()
	setOpponentEyesVisible(false, false)
	clearAll3DBoardCards()
	CameraController.SetMode("TableCombat")
	_hoveredLane = nil
	_hoveredBell = false
	set3DBellHighlight(false)
	if _gui then
		for _, mName in { "CardZoomModal", "PadPlaceConfirmModal", "TricksterDrawModal", "GreedTollModal", "GreedSaleModal" } do
			local m = _gui:FindFirstChild(mName)
			if m then
				m:Destroy()
			end
		end
		_gui.Enabled = false
	end
	if _floatConn then
		_floatConn:Disconnect()
		_floatConn = nil
	end
end

return CombatController
