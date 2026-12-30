--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local CardView = require(script.Parent.CardView)
local DialogueController = require(script.Parent.DialogueController)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot
type CardInstance = GameTypes.CardInstance

local NegativeSigilView = {}

local MYSTERY_ACCENT = Color3.fromRGB(185, 24, 30)
local TEXT_STROKE_DARK = Color3.fromRGB(28, 6, 8)
local CARD_CENTER_POS = UDim2.new(0.5, 0, 0.41, 0)
local CARD_DECK_POS = UDim2.new(0.5, 0, 1.32, 0)
local SIGIL_REL_Y = 0.875

local _backdrop: Frame? = nil
local _trembleConn: RBXScriptConnection? = nil
local _pulseConn: RBXScriptConnection? = nil
local _runToken = 0

local function findCardByUid(deck: { CardInstance }, uid: string?): CardInstance?
	if uid then
		for _, c in deck do
			if c.uid == uid then
				return c
			end
		end
	end
	return deck[1]
end

local function buildSigilsWithoutOne(sigils: { string }, removeSigil: string?): { string }
	local result: { string } = {}
	local removed = false
	for _, s in sigils do
		if not removed and removeSigil and s == removeSigil then
			removed = true
		else
			table.insert(result, s)
		end
	end
	return result
end

local function spawnRedSporeExplosion(parentLayer: Frame, originXScale: number, originYScale: number)
	local sporeColors = {
		Color3.fromRGB(255, 42, 48),
		Color3.fromRGB(220, 18, 28),
		Color3.fromRGB(255, 96, 68),
		Color3.fromRGB(190, 26, 130),
		Color3.fromRGB(255, 165, 120),
	}

	-- Central bright flash ring
	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromOffset(18, 18)
	flash.Position = UDim2.fromScale(originXScale, originYScale)
	flash.AnchorPoint = Vector2.new(0.5, 0.5)
	flash.BackgroundColor3 = Color3.fromRGB(255, 65, 65)
	flash.BackgroundTransparency = 0.05
	flash.BorderSizePixel = 0
	flash.ZIndex = 12
	flash.Parent = parentLayer
	Instance.new("UICorner", flash).CornerRadius = UDim.new(1, 0)

	TweenService:Create(
		flash,
		TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.fromOffset(150, 150), BackgroundTransparency = 1 }
	):Play()

	for i = 1, 28 do
		local angle = ((i - 1) / 28) * math.pi * 2 + (math.random() - 0.5) * 0.35
		local dist = math.random(52, 175)
		local sz = math.random(5, 13)
		local p = Instance.new("Frame")
		p.Size = UDim2.fromOffset(sz, sz)
		p.Position = UDim2.fromScale(originXScale, originYScale)
		p.AnchorPoint = Vector2.new(0.5, 0.5)
		p.BackgroundColor3 = sporeColors[((i - 1) % #sporeColors) + 1]
		p.BackgroundTransparency = 0.05
		p.BorderSizePixel = 0
		p.Rotation = math.random(0, 360)
		p.ZIndex = 11
		p.Parent = parentLayer

		if i % 3 ~= 0 then
			Instance.new("UICorner", p).CornerRadius = UDim.new(1, 0)
		end

		local dx = math.cos(angle) * dist
		local dy = math.sin(angle) * dist - math.random(4, 24)
		local dur = 0.42 + math.random() * 0.38
		TweenService:Create(
			p,
			TweenInfo.new(dur, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
			{
				Position = UDim2.new(originXScale, math.floor(dx + 0.5), originYScale, math.floor(dy + 0.5)),
				Size = UDim2.fromOffset(2, 2),
				BackgroundTransparency = 1,
				Rotation = p.Rotation + math.random(-90, 90),
			}
		):Play()

		task.delay(dur + 0.05, function()
			if p.Parent then
				p:Destroy()
			end
		end)
	end

	task.delay(0.5, function()
		if flash.Parent then
			flash:Destroy()
		end
	end)
end

function NegativeSigilView.Cleanup()
	_runToken += 1
	if _trembleConn then
		_trembleConn:Disconnect()
		_trembleConn = nil
	end
	if _pulseConn then
		_pulseConn:Disconnect()
		_pulseConn = nil
	end
	if _backdrop then
		_backdrop:Destroy()
		_backdrop = nil
	end
	DialogueController.SetRestingTint(nil)
end

function NegativeSigilView.Render(
	dioramaStage: Frame,
	snap: ActiveEventSnapshot,
	sendAction: ({ [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	NegativeSigilView.Cleanup()
	local token = _runToken

	dioramaStage.Visible = true
	DialogueController.SetRestingTint(Color3.fromRGB(235, 196, 200))

	-- Full dark screen backdrop with top red gradient ("tela escura com degradê vermelho na parte de cima")
	local backdrop = Instance.new("Frame")
	backdrop.Name = "NegativeSigilBackdrop"
	backdrop.Size = UDim2.new(1, 0, 1, 76)
	backdrop.Position = UDim2.new(0, 0, 0, -68)
	backdrop.BackgroundColor3 = Color3.fromRGB(5, 4, 6)
	backdrop.BackgroundTransparency = 0
	backdrop.BorderSizePixel = 0
	backdrop.ZIndex = 1
	backdrop.Parent = dioramaStage
	_backdrop = backdrop

	local redTopGrad = Instance.new("Frame")
	redTopGrad.Name = "RedTopGradient"
	redTopGrad.Size = UDim2.fromScale(1, 0.58)
	redTopGrad.Position = UDim2.fromScale(0, 0)
	redTopGrad.BackgroundColor3 = Color3.fromRGB(168, 14, 18)
	redTopGrad.BackgroundTransparency = 0
	redTopGrad.BorderSizePixel = 0
	redTopGrad.ZIndex = 2
	redTopGrad.Parent = backdrop

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 0.08),
		NumberSequenceKeypoint.new(0.32, 0.36),
		NumberSequenceKeypoint.new(0.68, 0.78),
		NumberSequenceKeypoint.new(1.0, 1.0),
	})
	grad.Parent = redTopGrad

	-- Subtle deck silhouette at the bottom edge so the card rises straight from the deck
	local deckBase = Instance.new("Frame")
	deckBase.Name = "PlayerDeckSilhouette"
	deckBase.Size = UDim2.fromOffset(172, 34)
	deckBase.Position = UDim2.new(0.5, 0, 0.99, 0)
	deckBase.AnchorPoint = Vector2.new(0.5, 1)
	deckBase.BackgroundColor3 = Color3.fromRGB(28, 20, 18)
	deckBase.BackgroundTransparency = 0.35
	deckBase.BorderSizePixel = 0
	deckBase.ZIndex = 3
	deckBase.Parent = backdrop
	Instance.new("UICorner", deckBase).CornerRadius = UDim.new(0, 5)
	local deckStroke = Instance.new("UIStroke")
	deckStroke.Color = Color3.fromRGB(84, 34, 36)
	deckStroke.Thickness = 1.5
	deckStroke.Transparency = 0.35
	deckStroke.Parent = deckBase

	local cardStage = Instance.new("Frame")
	cardStage.Name = "CurseCardStage"
	cardStage.Size = UDim2.fromScale(1, 1)
	cardStage.Position = UDim2.fromOffset(0, 68)
	cardStage.BackgroundTransparency = 1
	cardStage.ZIndex = 5
	cardStage.Parent = backdrop

	local origDeckSize = UDim2.fromScale(1, 1)
	cardStage.Size = origDeckSize
	cardStage.Position = UDim2.fromOffset(0, 0)

	-- Inner container aligned to exact screen coordinates inside backdrop
	local viewportLayer = Instance.new("Frame")
	viewportLayer.Name = "ViewportLayer"
	viewportLayer.Size = UDim2.new(1, 0, 1, -76)
	viewportLayer.Position = UDim2.new(0, 0, 0, 68)
	viewportLayer.BackgroundTransparency = 1
	viewportLayer.ZIndex = 5
	viewportLayer.Parent = backdrop

	-- Apply the curse on server first so we know exact card & sigil while concealing the new sigil until explosion
	task.spawn(function()
		local nextSnap = if snap.completed then snap else sendAction({ action = "AcceptCurse" })
		if token ~= _runToken then
			return
		end

		local workingSnap = nextSnap or snap
		local targetCard = findCardByUid(workingSnap.deck, workingSnap.cursedCardUid)
		local cursedSigil = workingSnap.cursedSigilName or "Maldita"
		if not targetCard then
			DialogueController.PlaySequence("Criatura Misteriosa", MYSTERY_ACCENT, {
				"Achou mesmo que seria tão fácil? Não. Eu quero mais entretenimento de seu sofrimento.",
			}, {
				darkGradient = true,
				voicePitch = 0.56,
				textStrokeColor = TEXT_STROKE_DARK,
			})
			if token == _runToken then
				NegativeSigilView.Cleanup()
				onExitDone()
			end
			return
		end

		local beforeSigils = buildSigilsWithoutOne(targetCard.sigils, cursedSigil)
		local afterSigils = table.clone(targetCard.sigils)
		if #afterSigils == #beforeSigils then
			table.insert(afterSigils, cursedSigil)
		end

		-- Create purple ambient glow halos behind the card (hidden initially)
		local purpleOuter = Instance.new("Frame")
		purpleOuter.Name = "PurpleGlowOuter"
		purpleOuter.Size = UDim2.fromOffset(296, 376)
		purpleOuter.Position = CARD_CENTER_POS
		purpleOuter.AnchorPoint = Vector2.new(0.5, 0.5)
		purpleOuter.BackgroundColor3 = Color3.fromRGB(132, 42, 220)
		purpleOuter.BackgroundTransparency = 1
		purpleOuter.BorderSizePixel = 0
		purpleOuter.ZIndex = 3
		purpleOuter.Parent = viewportLayer
		Instance.new("UICorner", purpleOuter).CornerRadius = UDim.new(0, 48)

		local purpleInner = Instance.new("Frame")
		purpleInner.Name = "PurpleGlowInner"
		purpleInner.Size = UDim2.fromOffset(234, 310)
		purpleInner.Position = CARD_CENTER_POS
		purpleInner.AnchorPoint = Vector2.new(0.5, 0.5)
		purpleInner.BackgroundColor3 = Color3.fromRGB(186, 82, 255)
		purpleInner.BackgroundTransparency = 1
		purpleInner.BorderSizePixel = 0
		purpleInner.ZIndex = 4
		purpleInner.Parent = viewportLayer
		Instance.new("UICorner", purpleInner).CornerRadius = UDim.new(0, 26)

		-- Create the cursed card off-screen at the bottom deck position (without the new curse sigil yet)
		local cardView = CardView.Create(viewportLayer, UDim2.fromOffset(188, 260), CARD_DECK_POS, false)
		cardView.root.ZIndex = 6
		cardView.setData({
			uid = targetCard.uid,
			name = targetCard.name,
			species = targetCard.species,
			race = targetCard.race,
			illustrationId = targetCard.illustrationId,
			attack = targetCard.attack,
			health = targetCard.maxHealth,
			maxHealth = targetCard.maxHealth,
			cost = targetCard.cost,
			resourceType = targetCard.resourceType,
			sigils = beforeSigils,
			isMerged = targetCard.isMerged,
		})

		-- Neon red square right over the sigil slot center on the card
		local neonOuter = Instance.new("Frame")
		neonOuter.Name = "RedNeonSquareOuter"
		neonOuter.Size = UDim2.fromOffset(48, 48)
		neonOuter.Position = UDim2.fromScale(0.5, SIGIL_REL_Y)
		neonOuter.AnchorPoint = Vector2.new(0.5, 0.5)
		neonOuter.BackgroundColor3 = Color3.fromRGB(255, 22, 30)
		neonOuter.BackgroundTransparency = 1
		neonOuter.BorderSizePixel = 0
		neonOuter.ZIndex = 23
		neonOuter.Parent = cardView.root
		Instance.new("UICorner", neonOuter).CornerRadius = UDim.new(0, 4)

		local neonSquare = Instance.new("Frame")
		neonSquare.Name = "RedNeonSquare"
		neonSquare.Size = UDim2.fromOffset(18, 18)
		neonSquare.Position = UDim2.fromScale(0.5, SIGIL_REL_Y)
		neonSquare.AnchorPoint = Vector2.new(0.5, 0.5)
		neonSquare.BackgroundColor3 = Color3.fromRGB(255, 58, 62)
		neonSquare.BackgroundTransparency = 1
		neonSquare.BorderSizePixel = 0
		neonSquare.ZIndex = 24
		neonSquare.Parent = cardView.root
		local neonStroke = Instance.new("UIStroke")
		neonStroke.Color = Color3.fromRGB(255, 130, 130)
		neonStroke.Thickness = 2.5
		neonStroke.Transparency = 1
		neonStroke.Parent = neonSquare

		task.wait(0.28)
		if token ~= _runToken then
			return
		end

		-- Step 1: First mysterious creature dialogue (click to advance)
		DialogueController.PlaySequence("Criatura Misteriosa", MYSTERY_ACCENT, {
			"Achou mesmo que seria tão fácil? Não. Eu quero mais entretenimento de seu sofrimento.",
		}, {
			darkGradient = true,
			voicePitch = 0.56,
			textStrokeColor = TEXT_STROKE_DARK,
		})
		if token ~= _runToken then
			return
		end

		-- Step 2: Card slowly rises from the bottom deck to center while creature announces the curse
		local riseFinished = false
		task.spawn(function()
			AudioController.PlaySFX("CardSelect", 0.76, 0.42)
			local riseTween = TweenService:Create(
				cardView.root,
				TweenInfo.new(1.25, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
				{ Position = CARD_CENTER_POS }
			)
			riseTween:Play()
			riseTween.Completed:Wait()
			riseFinished = true
		end)

		DialogueController.PlaySequence("Criatura Misteriosa", MYSTERY_ACCENT, {
			`Sua carta {targetCard.name} receberá um selo amaldiçoado.`,
		}, {
			darkGradient = true,
			voicePitch = 0.56,
			textStrokeColor = TEXT_STROKE_DARK,
		})
		if token ~= _runToken then
			return
		end

		while not riseFinished and token == _runToken do
			task.wait(0.05)
		end
		if token ~= _runToken then
			return
		end

		-- Step 3: Card trembles gently + purple glow radiates + red neon square intensifies at the sigil center
		AudioController.PlaySFX("Hover", 0.52, 0.35)
		TweenService:Create(
			purpleOuter,
			TweenInfo.new(0.85, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 0.76 }
		):Play()
		TweenService:Create(
			purpleInner,
			TweenInfo.new(0.85, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 0.62 }
		):Play()
		TweenService:Create(
			neonOuter,
			TweenInfo.new(1.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ BackgroundTransparency = 0.38, Size = UDim2.fromOffset(58, 58) }
		):Play()
		TweenService:Create(
			neonSquare,
			TweenInfo.new(1.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ BackgroundTransparency = 0.08, Size = UDim2.fromOffset(36, 36) }
		):Play()
		TweenService:Create(
			neonStroke,
			TweenInfo.new(1.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Transparency = 0 }
		):Play()

		local ritualStart = os.clock()
		local ritualDuration = 1.45
		_trembleConn = RunService.RenderStepped:Connect(function()
			if token ~= _runToken or not cardView.root.Parent then
				return
			end
			local t = os.clock() - ritualStart
			local intensity = math.clamp(t / ritualDuration, 0.15, 1.0)
			local jitterX = (math.random() - 0.5) * 9 * intensity
			local jitterY = (math.random() - 0.5) * 9 * intensity
			local rot = (math.random() - 0.5) * 4.2 * intensity
			cardView.root.Position = UDim2.new(0.5, math.floor(jitterX + 0.5), 0.41, math.floor(jitterY + 0.5))
			cardView.root.Rotation = rot

			local pulse = 1 + math.sin(t * 7.5) * 0.05 * intensity
			purpleOuter.Size = UDim2.fromOffset(math.floor(296 * pulse), math.floor(376 * pulse))
			purpleInner.Size = UDim2.fromOffset(math.floor(234 * pulse), math.floor(310 * pulse))
			purpleOuter.Position = cardView.root.Position
			purpleInner.Position = cardView.root.Position
		end)

		task.wait(ritualDuration)
		if token ~= _runToken then
			return
		end

		if _trembleConn then
			_trembleConn:Disconnect()
			_trembleConn = nil
		end
		cardView.root.Position = CARD_CENTER_POS
		cardView.root.Rotation = 0
		purpleOuter.Position = CARD_CENTER_POS
		purpleInner.Position = CARD_CENTER_POS

		-- Step 4: Red spore explosion burst right over the sigil spot + apply new cursed sigil visually
		local sigilScreenY = 0.41 - (260 * (0.5 - SIGIL_REL_Y)) / math.max(360, viewportLayer.AbsoluteSize.Y)
		spawnRedSporeExplosion(viewportLayer, 0.5, sigilScreenY)
		CameraController.Shake(0.14, 0.28)
		AudioController.PlaySFX("Cancel", 0.54, 0.55)

		cardView.setData({
			uid = targetCard.uid,
			name = targetCard.name,
			species = targetCard.species,
			race = targetCard.race,
			illustrationId = targetCard.illustrationId,
			attack = targetCard.attack,
			health = targetCard.maxHealth,
			maxHealth = targetCard.maxHealth,
			cost = targetCard.cost,
			resourceType = targetCard.resourceType,
			sigils = afterSigils,
			isMerged = targetCard.isMerged,
		})

		TweenService:Create(
			neonSquare,
			TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1, Size = UDim2.fromOffset(52, 52) }
		):Play()
		TweenService:Create(
			neonOuter,
			TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1, Size = UDim2.fromOffset(72, 72) }
		):Play()
		TweenService:Create(
			neonStroke,
			TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Transparency = 1 }
		):Play()

		task.wait(0.55)
		if token ~= _runToken then
			return
		end

		-- Step 5: Creature confirms what curse was bestowed (click to advance)
		DialogueController.PlaySequence("Criatura Misteriosa", MYSTERY_ACCENT, {
			`{targetCard.name} recebeu {cursedSigil}.`,
		}, {
			darkGradient = true,
			voicePitch = 0.56,
			textStrokeColor = TEXT_STROKE_DARK,
		})
		if token ~= _runToken then
			return
		end

		-- Step 6: Card slowly returns down into the player's deck, then return automatically to the map
		AudioController.PlaySFX("CardSelect", 0.68, 0.36)
		TweenService:Create(purpleOuter, TweenInfo.new(0.65, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(purpleInner, TweenInfo.new(0.65, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
		local returnTween = TweenService:Create(
			cardView.root,
			TweenInfo.new(1.05, Enum.EasingStyle.Sine, Enum.EasingDirection.In),
			{ Position = CARD_DECK_POS }
		)
		returnTween:Play()
		returnTween.Completed:Wait()

		if token ~= _runToken then
			return
		end

		task.wait(0.15)
		if token == _runToken then
			NegativeSigilView.Cleanup()
			onExitDone()
		end
	end)
end

return NegativeSigilView
