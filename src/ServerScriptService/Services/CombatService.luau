--!strict

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardCatalog = require(ReplicatedStorage.Shared.Configs.CardCatalog)
local DifficultyConfig = require(ReplicatedStorage.Shared.Configs.DifficultyConfig)
local EnemyCatalog = require(ReplicatedStorage.Shared.Configs.EnemyCatalog)
local BossConfig = require(ReplicatedStorage.Shared.Configs.BossConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local DeckService = require(script.Parent.DeckService)
local DifficultyService = require(script.Parent.DifficultyService)
local SigilSystem = require(script.Parent.SigilSystem)

type CardInstance = GameTypes.CardInstance
type CombatEvent = GameTypes.CombatEvent
type CombatPhase = GameTypes.CombatPhase
type CombatSnapshot = GameTypes.CombatSnapshot

export type CombatState = {
	turn: number,
	phase: CombatPhase,
	balance: number,
	blood: number,
	bones: number,
	hasDrawnThisTurn: boolean,
	hand: { CardInstance },
	drawPile: { CardInstance },
	playerLanes: { [number]: CardInstance? },
	enemyLanes: { [number]: CardInstance? },
	enemyQueue: { [number]: CardInstance? },
	enemyHealthMult: number,
	enemyAttackMult: number,
	difficultyId: string,
	mapIndex: number,
	candles: number,
	maxCandles: number,
	isBoss: boolean,
	bossSinId: string?,
	bossPhase: number,
	sleepingPlayerUids: { [string]: boolean },
	sleepingPlayerTurns: { [string]: number },
	boardTurns: { [string]: number },
	evolvedUids: { [string]: boolean },
	rewardGranted: boolean,
	goldAwarded: number,
	currentGold: number,
	events: { CombatEvent },
}

local CombatService = {}

local LANE_COUNT = 4
local WIN_BALANCE = 5
local MAX_TRIGGER_DEPTH = 3

local _combats: { [number]: CombatState } = {}

local function pushEvent(state: CombatState, event: CombatEvent)
	table.insert(state.events, event)
end

local function shuffleList<T>(list: { T })
	for i = #list, 2, -1 do
		local j = math.random(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

local function grantVictoryRewardsIfNeeded(state: CombatState, player: Player?)
	if state.phase ~= "Victory" or state.rewardGranted then
		return
	end
	state.rewardGranted = true
	state.goldAwarded = if state.isBoss then math.random(12, 20) else math.random(5, 15)
	if player then
		state.currentGold = DeckService.AddGold(player, state.goldAwarded)
		if state.isBoss then
			local strongList = { "Bear", "Lion", "Hawk", "Turtle" }
			local rDef = CardCatalog.Get(strongList[math.random(1, #strongList)])
			if rDef then
				DeckService.AddCardFromDef(player, rDef)
			end
		end
	else
		state.currentGold += state.goldAwarded
	end
	pushEvent(state, {
		kind = "Turn",
		side = "Player",
		amount = state.goldAwarded,
		text = `Você recebeu {state.goldAwarded} moedas de ouro!`,
	})
end

local function cloneCard(card: CardInstance): CardInstance
	return {
		uid = HttpService:GenerateGUID(false),
		definitionId = card.definitionId,
		name = card.name,
		species = card.species,
		race = card.race,
		category = card.category,
		illustrationId = card.illustrationId,
		attack = card.attack,
		maxHealth = card.maxHealth,
		currentHealth = card.currentHealth,
		cost = card.cost,
		resourceType = card.resourceType,
		sigils = table.clone(card.sigils),
		rarity = card.rarity,
		description = card.description,
		permanentModifiers = table.clone(card.permanentModifiers),
		temporaryModifiers = {},
	}
end

local function createEnemyCard(state: CombatState, player: Player?): CardInstance
	-- Occasionally deploy a stolen trophy card back against the player!
	if player then
		local deck = DeckService.GetDeckState(player)
		if deck and #deck.trophyCards > 0 and math.random() < 0.25 then
			local trophy = deck.trophyCards[math.random(1, #deck.trophyCards)]
			local copy = cloneCard(trophy)
			copy.name = trophy.name .. " (Troféu)"
			return copy
		end
	end

	local filtered = {}
	for _, entry in EnemyCatalog.Pool do
		-- Keep Map 1 normal encounters fair by avoiding heavy Bear/Lion/Hawk early
		if not (state.mapIndex <= 1 and not state.isBoss and (entry.id == "Enemy_Bear" or entry.id == "Enemy_Lion" or entry.id == "Enemy_Hawk")) then
			table.insert(filtered, entry)
		end
	end
	local pool = if #filtered > 0 then filtered else EnemyCatalog.Pool
	local def = pool[math.random(1, #pool)]
	local mapScale = 0.78 + (math.max(1, state.mapIndex) - 1) * 0.05
	local hp = math.max(1, math.round(def.maxHealth * state.enemyHealthMult * mapScale))
	local atk = if def.attack > 0 then math.max(1, math.round(def.attack * state.enemyAttackMult * mapScale)) else 0

	return {
		uid = HttpService:GenerateGUID(false),
		definitionId = def.id,
		name = def.name,
		species = def.species,
		race = def.race,
		category = def.category,
		illustrationId = def.illustrationId,
		attack = atk,
		maxHealth = hp,
		currentHealth = hp,
		cost = def.cost,
		resourceType = def.resourceType,
		sigils = table.clone(def.sigils),
		rarity = def.rarity,
		description = def.description,
		permanentModifiers = {},
		temporaryModifiers = {},
	}
end

-- Computes dynamic combat attack including Coragem (+1 from adjacent allies) and Medo (-1 from opposing enemy)
local function getEffectiveAttack(state: CombatState, side: "Player" | "Enemy", lane: number): number
	local ownLanes = if side == "Player" then state.playerLanes else state.enemyLanes
	local oppLanes = if side == "Player" then state.enemyLanes else state.playerLanes
	local card = ownLanes[lane]
	if not card then
		return 0
	end

	local atk = card.attack
	for _, offset in { -1, 1 } do
		local adj = lane + offset
		if adj >= 1 and adj <= LANE_COUNT then
			local ally = ownLanes[adj]
			if ally then
				atk += SigilSystem.CountSigil(ally, "Coragem")
			end
		end
	end

	local opp = oppLanes[lane]
	if opp then
		atk -= SigilSystem.CountSigil(opp, "Medo")
	end

	return math.max(0, atk)
end

local function cloneWithEffectiveAttack(card: CardInstance?, effectiveAtk: number): CardInstance?
	if not card then
		return nil
	end
	if card.attack == effectiveAtk then
		return card
	end
	local copy = table.clone(card)
	copy.attack = effectiveAtk
	return copy
end

local function buildSnapshot(state: CombatState): CombatSnapshot
	local pLanes: { [any]: CardInstance? } = {}
	local eLanes: { [any]: CardInstance? } = {}
	local eQueue: { [any]: CardInstance? } = {}
	for i = 1, LANE_COUNT do
		local key = tostring(i)
		pLanes[key] = cloneWithEffectiveAttack(state.playerLanes[i], getEffectiveAttack(state, "Player", i))
		eLanes[key] = cloneWithEffectiveAttack(state.enemyLanes[i], getEffectiveAttack(state, "Enemy", i))
		eQueue[key] = state.enemyQueue[i]
	end
	local bossDef = if state.isBoss and state.bossSinId then BossConfig.Get(state.bossSinId) else nil
	return {
		turn = state.turn,
		phase = state.phase,
		balance = state.balance,
		blood = state.blood,
		bones = state.bones,
		candles = state.candles,
		maxCandles = state.maxCandles,
		hasDrawnThisTurn = state.hasDrawnThisTurn,
		drawPileCount = #state.drawPile,
		hand = state.hand,
		playerLanes = pLanes,
		enemyLanes = eLanes,
		enemyQueue = eQueue,
		isBoss = state.isBoss,
		bossSinId = state.bossSinId,
		bossName = if bossDef then bossDef.name else nil,
		bossPhase = state.bossPhase,
		sleepingUids = table.clone(state.sleepingPlayerUids),
		gold = state.currentGold,
		goldAwarded = state.goldAwarded,
		events = state.events,
	}
end

local function checkVictoryOrDefeat(state: CombatState): boolean
	if state.balance >= WIN_BALANCE then
		state.phase = "Victory"
		return true
	elseif state.balance <= -WIN_BALANCE then
		state.phase = "Defeat"
		return true
	end
	return false
end

local function applyBalanceDamage(state: CombatState, targetSide: "Player" | "Enemy", amount: number)
	if amount <= 0 then
		return
	end
	if targetSide == "Enemy" then
		state.balance += amount
	else
		state.balance -= amount
	end
	pushEvent(state, {
		kind = "Scale",
		side = targetSide,
		amount = amount,
		text = `Balança: {state.balance}`,
	})
end

local function handleDeath(state: CombatState, side: "Player" | "Enemy", lane: number, depth: number)
	local lanes = if side == "Player" then state.playerLanes else state.enemyLanes
	local card = lanes[lane]
	if not card then
		return
	end

	lanes[lane] = nil
	state.sleepingPlayerUids[card.uid] = nil
	state.sleepingPlayerTurns[card.uid] = nil
	pushEvent(state, {
		kind = "Death",
		side = side,
		lane = lane,
		text = `{card.name} morreu.`,
	})

	if side == "Player" then
		state.bones += 1
	end

	-- Maldita: deals 1 damage to own scale on death
	local cursedStacks = SigilSystem.CountSigil(card, "Maldita")
	if cursedStacks > 0 then
		applyBalanceDamage(state, side, cursedStacks)
		pushEvent(state, {
			kind = "Sigil",
			side = side,
			lane = lane,
			sigil = "Maldita",
			text = `{card.name} ativou Maldita (-{cursedStacks} balança).`,
		})
	end
end

local function resolveSingleAttack(state: CombatState, attackerSide: "Player" | "Enemy", lane: number, depth: number)
	if depth > MAX_TRIGGER_DEPTH or state.phase == "Victory" or state.phase == "Defeat" then
		return
	end

	local atkLanes = if attackerSide == "Player" then state.playerLanes else state.enemyLanes
	local defSide: "Player" | "Enemy" = if attackerSide == "Player" then "Enemy" else "Player"
	local defLanes = if defSide == "Player" then state.playerLanes else state.enemyLanes

	local attacker = atkLanes[lane]
	if not attacker then
		return
	end
	if attackerSide == "Player" and state.sleepingPlayerUids[attacker.uid] then
		pushEvent(state, {
			kind = "Sigil",
			side = "Player",
			lane = lane,
			text = `{attacker.name} está adormecido e não atacou!`,
		})
		return
	end

	local baseEffective = getEffectiveAttack(state, attackerSide, lane)
	if baseEffective <= 0 then
		return
	end

	local dmgAmount = baseEffective
	-- Pride boss mechanic: cost 0 or 1 cards deal reduced damage
	if attackerSide == "Player" and state.isBoss and state.bossSinId == "Pride" and attacker.cost <= 1 then
		dmgAmount = math.max(1, math.floor(dmgAmount * 0.5))
	end

	local isFlying = SigilSystem.HasSigil(attacker, "Aéreo")
	local isDouble = SigilSystem.HasSigil(attacker, "Ataque Duplo")
	local targets: { number } = if isDouble then { lane - 1, lane + 1 } else { lane }

	for _, tLane in targets do
		if tLane < 1 or tLane > LANE_COUNT or atkLanes[lane] ~= attacker or state.phase == "Victory" or state.phase == "Defeat" then
			continue
		end

		local defender = if isFlying then nil else defLanes[tLane]
		local actualTargetLane: number? = if defender then tLane else nil

		pushEvent(state, {
			kind = "Attack",
			side = attackerSide,
			lane = lane,
			targetKind = if defender and actualTargetLane then "Card" else "Direct",
			targetLane = actualTargetLane,
			amount = dmgAmount,
			text = `{attacker.name} ataca ({dmgAmount})`,
		})

		if defender and actualTargetLane then
			defender.currentHealth -= dmgAmount
			pushEvent(state, {
				kind = "Damage",
				side = defSide,
				lane = actualTargetLane,
				amount = dmgAmount,
				remainingHealth = math.max(0, defender.currentHealth),
			})

			if defSide == "Enemy" and state.isBoss and state.bossSinId == "Wrath" and defender.currentHealth > 0 and dmgAmount > 0 then
				local rageGain = if state.bossPhase >= 2 then 2 else 1
				defender.attack += rageGain
				pushEvent(state, {
					kind = "Sigil",
					side = "Enemy",
					lane = actualTargetLane,
					text = `Ira fortaleceu {defender.name} (+{rageGain} ATQ)!`,
				})
			end

			if defender.currentHealth <= 0 then
				handleDeath(state, defSide, actualTargetLane, depth + 1)
			end
		else
			applyBalanceDamage(state, defSide, dmgAmount)
		end

		if checkVictoryOrDefeat(state) then
			return
		end
	end

	-- Frágil: dies after performing an attack
	if atkLanes[lane] == attacker and SigilSystem.HasSigil(attacker, "Frágil") then
		pushEvent(state, {
			kind = "Sigil",
			side = attackerSide,
			lane = lane,
			sigil = "Frágil",
			text = `{attacker.name} se despedaçou (Frágil).`,
		})
		handleDeath(state, attackerSide, lane, depth + 1)
	end
end

local function applyTurnStartBoardSigils(state: CombatState, side: "Player" | "Enemy")
	local ownLanes = if side == "Player" then state.playerLanes else state.enemyLanes
	local oppLanes = if side == "Player" then state.enemyLanes else state.playerLanes

	for lane = 1, LANE_COUNT do
		local card = ownLanes[lane]
		if card then
			-- Track board survival turns for Evolução (2 turns on board -> +1 ATK, +2 HP once)
			state.boardTurns[card.uid] = (state.boardTurns[card.uid] or 0) + 1
			if state.boardTurns[card.uid] >= 2 and SigilSystem.HasSigil(card, "Evolução") and not state.evolvedUids[card.uid] then
				state.evolvedUids[card.uid] = true
				card.attack += 1
				card.maxHealth += 2
				card.currentHealth += 2
				for idx = #card.sigils, 1, -1 do
					if card.sigils[idx] == "Evolução" then
						table.remove(card.sigils, idx)
					end
				end
				if card.definitionId == "WolfCub" or card.name == "Lobo filhote" then
					card.name = "Lobo Crescido"
				end
				pushEvent(state, {
					kind = "Sigil",
					side = side,
					lane = lane,
					sigil = "Evolução",
					text = `{card.name} evoluiu (+1⚔ / +2♥)!`,
				})
			end

			-- Conforto: if opposing lane has no card, gain +1 temporary HP in battle
			local comfortStacks = SigilSystem.CountSigil(card, "Conforto")
			if comfortStacks > 0 and oppLanes[lane] == nil then
				card.maxHealth += comfortStacks
				card.currentHealth += comfortStacks
				pushEvent(state, {
					kind = "Sigil",
					side = side,
					lane = lane,
					sigil = "Conforto",
					amount = comfortStacks,
					text = `{card.name} ganhou +{comfortStacks}♥ (Conforto)!`,
				})
			end
		end
	end
end

local function applyBossTurnMechanics(state: CombatState)
	if not state.isBoss or not state.bossSinId then
		return
	end

	local sin = state.bossSinId
	local justEnteredSlothPhase2 = false

	-- Only Sloth has Phase 2 implemented for now: starts as a normal battle in Phase 1
	if sin == "Sloth" and state.bossPhase == 1 and (state.turn >= 3 or state.balance >= 2) then
		state.bossPhase = 2
		justEnteredSlothPhase2 = true
		pushEvent(state, {
			kind = "Turn",
			side = "Enemy",
			text = "FASE 2 DO CHEFE!",
		})
	end

	if sin == "Sloth" then
		if justEnteredSlothPhase2 then
			table.clear(state.sleepingPlayerTurns)
			table.clear(state.sleepingPlayerUids)
			for l = 1, LANE_COUNT do
				local pc = state.playerLanes[l]
				if pc then
					state.sleepingPlayerTurns[pc.uid] = 2
					state.sleepingPlayerUids[pc.uid] = true
					pushEvent(state, {
						kind = "Sigil",
						side = "Player",
						lane = l,
						sigil = "Sono",
						text = `{pc.name} adormeceu por 2 turnos!`,
					})
				end
			end
		else
			-- Decrement remaining sleep turns after each full turn cycle
			for uid, rem in table.clone(state.sleepingPlayerTurns) do
				local nextRem = rem - 1
				if nextRem <= 0 then
					state.sleepingPlayerTurns[uid] = nil
					state.sleepingPlayerUids[uid] = nil
				else
					state.sleepingPlayerTurns[uid] = nextRem
					state.sleepingPlayerUids[uid] = true
				end
			end
		end
		return
	end

	table.clear(state.sleepingPlayerUids)
	table.clear(state.sleepingPlayerTurns)

	if sin == "Gluttony" then
		for l = 1, LANE_COUNT do
			local ec = state.enemyLanes[l]
			if ec and ec.currentHealth <= 2 then
				state.enemyLanes[l] = nil
				applyBalanceDamage(state, "Player", 1)
				pushEvent(state, { kind = "Sacrifice", side = "Enemy", lane = l, text = `Gula devorou {ec.name} (-1 balança)!` })
				if state.bossPhase >= 2 then
					for al = 1, LANE_COUNT do
						if state.enemyLanes[al] then
							state.enemyLanes[al].attack += 1
						end
					end
				end
				break
			end
		end
	elseif sin == "Envy" then
		local strongest: CardInstance? = nil
		for l = 1, LANE_COUNT do
			local pc = state.playerLanes[l]
			if pc and (not strongest or pc.attack > strongest.attack) then
				strongest = pc
			end
		end
		if strongest then
			for l = 1, LANE_COUNT do
				if state.enemyQueue[l] == nil then
					local mirror = cloneCard(strongest)
					mirror.name = `Reflexo de {strongest.name}`
					state.enemyQueue[l] = mirror
					pushEvent(state, { kind = "Play", side = "Enemy", lane = l, text = `Inveja espelhou {strongest.name}!` })
					break
				end
			end
		end
	elseif sin == "Lust" then
		-- Swap two adjacent player cards
		for l = 1, LANE_COUNT - 1 do
			if state.playerLanes[l] ~= nil or state.playerLanes[l + 1] ~= nil then
				if state.playerLanes[l] ~= nil and state.playerLanes[l + 1] ~= nil then
					state.playerLanes[l], state.playerLanes[l + 1] = state.playerLanes[l + 1], state.playerLanes[l]
					pushEvent(state, { kind = "Sigil", side = "Enemy", lane = l, text = "Luxúria trocou posições das suas cartas!" })
					break
				end
			end
		end
	end
end

local function runEnemyAITurn(state: CombatState, player: Player?)
	applyTurnStartBoardSigils(state, "Enemy")
	applyBossTurnMechanics(state)

	-- 1. Advance queued cards into active enemyLanes if the lane is free
	for lane = 1, LANE_COUNT do
		local queued = state.enemyQueue[lane]
		if queued and state.enemyLanes[lane] == nil then
			state.enemyQueue[lane] = nil
			state.enemyLanes[lane] = queued
			state.boardTurns[queued.uid] = 0
			pushEvent(state, {
				kind = "Play",
				side = "Enemy",
				lane = lane,
				text = `{queued.name} avançou para a coluna {lane}!`,
			})
		end
	end

	if checkVictoryOrDefeat(state) then
		return
	end

	-- 2. Active enemy lanes attack
	for lane = 1, LANE_COUNT do
		if state.enemyLanes[lane] ~= nil then
			resolveSingleAttack(state, "Enemy", lane, 1)
			if checkVictoryOrDefeat(state) then
				return
			end
		end
	end

	-- 3. Queue next turn's enemy card in enemyQueue (1 turn telegraph!)
	local emptyQueueLanes: { number } = {}
	local priorityBlockLane: number? = nil
	local highestThreat = 0

	for lane = 1, LANE_COUNT do
		if state.enemyQueue[lane] == nil and state.enemyLanes[lane] == nil then
			table.insert(emptyQueueLanes, lane)
			local pCard = state.playerLanes[lane]
			if pCard and pCard.attack > highestThreat then
				highestThreat = pCard.attack
				priorityBlockLane = lane
			end
		end
	end

	local cap = if state.isBoss
		then (if state.bossPhase >= 2 then 4 else 3)
		elseif state.mapIndex <= 2 or state.difficultyId == "Easy"
		then 2
		else 3
	local skipSpawn = (state.difficultyId == "Easy" and not state.isBoss and state.turn % 3 == 0)

	local totalEnemies = 0
	for lane = 1, LANE_COUNT do
		if state.enemyLanes[lane] ~= nil then totalEnemies += 1 end
		if state.enemyQueue[lane] ~= nil then totalEnemies += 1 end
	end

	if #emptyQueueLanes > 0 and totalEnemies < cap and not skipSpawn then
		local chosenLane = priorityBlockLane or emptyQueueLanes[math.random(1, #emptyQueueLanes)]
		local enemyCard = createEnemyCard(state, player)
		state.enemyQueue[chosenLane] = enemyCard
		pushEvent(state, {
			kind = "Turn",
			side = "Enemy",
			lane = chosenLane,
			text = `Oponente preparou {enemyCard.name} na coluna {chosenLane}.`,
		})
	end
end

function CombatService.StartCombat(
	player: Player,
	isBoss: boolean?,
	bossSinId: string?,
	mapIndex: number?,
	candles: number?,
	maxCandles: number?
): (boolean, CombatSnapshot | string)
	local deck = DeckService.GetDeckState(player)
	if not deck or not deck.starterConfirmed then
		return false, "Baralho inicial não confirmado."
	end

	local diffSession = DifficultyService.GetSession(player)
	local diffId = if diffSession then diffSession.difficultyId else "Medium"
	local diffDef = DifficultyConfig.Get(diffId)
	local hpMult = if diffDef then diffDef.modifiers.enemyHealthMultiplier else 1.0
	local atkMult = if diffDef then diffDef.modifiers.enemyAttackMultiplier else 1.0

	-- Shuffle the full deck randomly at the start of every battle so opening hands cannot be farmed deterministically
	local combined: { CardInstance } = {}
	for _, c in deck.cards do
		table.insert(combined, cloneCard(c))
	end
	shuffleList(combined)

	local handCopy: { CardInstance } = {}
	local drawCopy: { CardInstance } = {}
	for i, c in combined do
		if i <= 4 then
			table.insert(handCopy, c)
		else
			table.insert(drawCopy, c)
		end
	end

	-- Keep randomized hands playable if the deck owns any 0-cost/Free creature
	local hasFree = false
	for _, c in handCopy do
		if c.resourceType == "Free" or c.cost == 0 then
			hasFree = true
			break
		end
	end
	if not hasFree and #handCopy > 0 and #drawCopy > 0 then
		local freeIndices: { number } = {}
		for idx, c in drawCopy do
			if c.resourceType == "Free" or c.cost == 0 then
				table.insert(freeIndices, idx)
			end
		end
		if #freeIndices > 0 then
			local pickDrawIdx = freeIndices[math.random(1, #freeIndices)]
			local swapHandIdx = math.random(1, #handCopy)
			handCopy[swapHandIdx], drawCopy[pickDrawIdx] = drawCopy[pickDrawIdx], handCopy[swapHandIdx]
			shuffleList(drawCopy)
		end
	end

	local state: CombatState = {
		turn = 1,
		phase = "Action", -- Turn 1 starts with randomized 4 cards already in hand
		balance = 0,
		blood = 0,
		bones = 0,
		hasDrawnThisTurn = true,
		hand = handCopy,
		drawPile = drawCopy,
		playerLanes = {},
		enemyLanes = {},
		enemyQueue = {},
		enemyHealthMult = hpMult,
		enemyAttackMult = atkMult,
		difficultyId = diffId,
		mapIndex = mapIndex or 1,
		candles = candles or 2,
		maxCandles = maxCandles or 2,
		isBoss = if isBoss then true else false,
		bossSinId = bossSinId,
		bossPhase = 1,
		sleepingPlayerUids = {},
		sleepingPlayerTurns = {},
		boardTurns = {},
		evolvedUids = {},
		rewardGranted = false,
		goldAwarded = 0,
		currentGold = deck.gold,
		events = {},
	}

	-- Opening telegraphing: Easy/Medium normal fights start with 1 queued enemy so Turn 1 isn't overwhelming
	local startLane = math.random(1, LANE_COUNT)
	if state.isBoss or state.difficultyId == "Hard" or state.difficultyId == "Insane" then
		state.enemyLanes[startLane] = createEnemyCard(state, player)
		local prepLane = (startLane % LANE_COUNT) + 1
		state.enemyQueue[prepLane] = createEnemyCard(state, player)
	else
		state.enemyQueue[startLane] = createEnemyCard(state, player)
	end
	pushEvent(state, {
		kind = "Turn",
		side = "Enemy",
		lane = startLane,
		text = "O combate começou!",
	})

	_combats[player.UserId] = state
	return true, buildSnapshot(state)
end

function CombatService.DrawCard(player: Player, source: any): (boolean, CombatSnapshot | string)
	local state = _combats[player.UserId]
	if not state then
		return false, "Nenhum combate ativo."
	end
	if state.phase ~= "Draw" or state.hasDrawnThisTurn then
		return false, "Compra indisponível neste momento."
	end

	state.events = {}

	if source == "Squirrel" then
		local sq = CardCatalog.Get("Squirrel")
		if not sq then
			return false, "Carta Esquilo indisponível."
		end
		table.insert(state.hand, cloneCard({
			uid = "",
			definitionId = sq.id,
			name = sq.name,
			species = sq.species,
			category = sq.category,
			illustrationId = sq.illustrationId,
			attack = sq.attack,
			maxHealth = sq.maxHealth,
			currentHealth = sq.maxHealth,
			cost = sq.cost,
			resourceType = sq.resourceType,
			sigils = sq.sigils,
			rarity = sq.rarity,
			description = sq.description,
			permanentModifiers = {},
			temporaryModifiers = {},
		}))
	elseif source == "Deck" then
		if #state.drawPile == 0 then
			return false, "Monte de compras vazio."
		end
		local drawn = table.remove(state.drawPile, 1) :: CardInstance
		table.insert(state.hand, drawn)
	else
		return false, "Fonte de compra inválida."
	end

	state.hasDrawnThisTurn = true
	state.phase = "Action"
	pushEvent(state, {
		kind = "Turn",
		side = "Player",
		text = "Carta adicionada à mão.",
	})
	return true, buildSnapshot(state)
end

function CombatService.SacrificeLane(player: Player, laneRaw: any): (boolean, CombatSnapshot | string)
	local state = _combats[player.UserId]
	if not state then
		return false, "Nenhum combate ativo."
	end
	if state.phase ~= "Action" then
		return false, "Só é possível sacrificar na fase de ação."
	end
	if type(laneRaw) ~= "number" or laneRaw ~= math.floor(laneRaw) or laneRaw < 1 or laneRaw > LANE_COUNT then
		return false, "Coluna inválida."
	end

	local lane = laneRaw :: number
	local card = state.playerLanes[lane]
	if not card then
		return false, "Nenhuma criatura nessa coluna para sacrificar."
	end

	state.events = {}
	state.blood += 1
	pushEvent(state, {
		kind = "Sacrifice",
		side = "Player",
		lane = lane,
		amount = 1,
		text = `{card.name} sacrificado (+1 Sangue, +1 Osso).`,
	})
	handleDeath(state, "Player", lane, 1)
	checkVictoryOrDefeat(state)

	return true, buildSnapshot(state)
end

function CombatService.PlayCard(player: Player, cardUid: any, laneRaw: any): (boolean, CombatSnapshot | string)
	local state = _combats[player.UserId]
	if not state then
		return false, "Nenhum combate ativo."
	end
	if state.phase ~= "Action" then
		return false, "Finalize a compra antes de jogar."
	end
	if type(cardUid) ~= "string" then
		return false, "Carta inválida."
	end
	if type(laneRaw) ~= "number" or laneRaw ~= math.floor(laneRaw) or laneRaw < 1 or laneRaw > LANE_COUNT then
		return false, "Coluna inválida."
	end

	local lane = laneRaw :: number
	if state.playerLanes[lane] ~= nil then
		return false, "Coluna ocupada."
	end

	local handIndex: number? = nil
	local card: CardInstance? = nil
	for i, c in state.hand do
		if c.uid == cardUid then
			handIndex = i
			card = c
			break
		end
	end
	if not handIndex or not card then
		return false, "Carta não encontrada na mão."
	end

	-- Strict server-side resource validation
	if card.resourceType == "Blood" then
		if state.blood < card.cost then
			return false, `Sangue insuficiente (precisa {card.cost}, tem {state.blood}).`
		end
		state.blood -= card.cost
	elseif card.resourceType == "Bones" then
		if state.bones < card.cost then
			return false, `Ossos insuficientes (precisa {card.cost}, tem {state.bones}).`
		end
		state.bones -= card.cost
	end

	-- Greed boss tax: cost >= 2 cards demand 1 Bone tax, else spawn a 0/4 Stone blocking another player lane
	local greedPenaltyLane: number? = nil
	if state.isBoss and state.bossSinId == "Greed" and card.cost >= 2 then
		if state.bones >= 1 then
			state.bones -= 1
		else
			for l = 1, LANE_COUNT do
				if l ~= lane and state.playerLanes[l] == nil then
					greedPenaltyLane = l
					break
				end
			end
		end
	end

	table.remove(state.hand, handIndex)
	state.playerLanes[lane] = card
	state.boardTurns[card.uid] = 0
	if greedPenaltyLane then
		state.playerLanes[greedPenaltyLane] = {
			uid = HttpService:GenerateGUID(false),
			definitionId = "GreedStone",
			name = "Pedra de Tributo",
			species = "Pedra",
			race = "Selvagem",
			category = "Defender",
			illustrationId = "Turtle",
			attack = 0,
			maxHealth = 4,
			currentHealth = 4,
			cost = 0,
			resourceType = "Free",
			sigils = {},
			rarity = "Common",
			description = "Bloqueio imposto pela Avareza.",
			permanentModifiers = {},
			temporaryModifiers = {},
		}
	end
	state.events = {}

	pushEvent(state, {
		kind = "Play",
		side = "Player",
		lane = lane,
		text = `{card.name} entrou na coluna {lane}.`,
	})

	if checkVictoryOrDefeat(state) then
		grantVictoryRewardsIfNeeded(state, player)
	end

	return true, buildSnapshot(state)
end

function CombatService.EndTurn(player: Player): (boolean, CombatSnapshot | string)
	local state = _combats[player.UserId]
	if not state then
		return false, "Nenhum combate ativo."
	end
	if state.phase ~= "Action" then
		return false, "Não é possível encerrar o turno agora."
	end

	state.events = {}
	state.phase = "Resolving"
	state.blood = 0 -- Unused blood dissipates at end of turn

	-- Sloth Phase 2: 40% chance per turn that an awake attacking player card falls asleep before attacking
	if state.isBoss and state.bossSinId == "Sloth" and state.bossPhase >= 2 then
		local awakeAttackers: { { lane: number, card: CardInstance } } = {}
		for lane = 1, LANE_COUNT do
			local pc = state.playerLanes[lane]
			if pc and not state.sleepingPlayerUids[pc.uid] and getEffectiveAttack(state, "Player", lane) > 0 then
				table.insert(awakeAttackers, { lane = lane, card = pc })
			end
		end
		if #awakeAttackers > 0 and math.random() < 0.40 then
			local picked = awakeAttackers[math.random(1, #awakeAttackers)]
			state.sleepingPlayerUids[picked.card.uid] = true
			state.sleepingPlayerTurns[picked.card.uid] = 1
			pushEvent(state, {
				kind = "BossDialogue",
				side = "Enemy",
				lane = picked.lane,
				text = `Oh, que pena, parece que sua carta {picked.card.name} dormiu, bons sonhos!`,
			})
		end
	end

	-- Player lanes attack 1 -> 4
	for lane = 1, LANE_COUNT do
		if state.playerLanes[lane] ~= nil then
			resolveSingleAttack(state, "Player", lane, 1)
			if checkVictoryOrDefeat(state) then
				grantVictoryRewardsIfNeeded(state, player)
				return true, buildSnapshot(state)
			end
		end
	end

	-- Quebra Ossos: surviving player creatures with Bone Digger generate +1 Bone at end of turn
	for lane = 1, LANE_COUNT do
		local pCard = state.playerLanes[lane]
		if pCard then
			local bd = SigilSystem.CountSigil(pCard, "Quebra Ossos")
			if bd > 0 then
				state.bones += bd
				pushEvent(state, {
					kind = "Sigil",
					side = "Player",
					lane = lane,
					sigil = "Quebra Ossos",
					amount = bd,
					text = `{pCard.name} gerou +{bd} Osso (Quebra Ossos)!`,
				})
			end
		end
	end

	-- Enemy turn + AI
	runEnemyAITurn(state, player)
	if checkVictoryOrDefeat(state) then
		grantVictoryRewardsIfNeeded(state, player)
		return true, buildSnapshot(state)
	end

	-- Next player turn
	state.turn += 1
	state.hasDrawnThisTurn = false
	state.phase = "Draw"
	applyTurnStartBoardSigils(state, "Player")
	pushEvent(state, {
		kind = "Turn",
		side = "Player",
		text = `Turno {state.turn} — Escolha comprar do baralho ou pegar 1 Esquilo.`,
	})

	return true, buildSnapshot(state)
end

function CombatService.ClearPlayer(player: Player)
	_combats[player.UserId] = nil
end

function CombatService.AdminForceVictory(player: Player): (boolean, CombatSnapshot | string)
	local state = _combats[player.UserId]
	if not state then
		return false, "Nenhum combate ativo."
	end
	state.balance = WIN_BALANCE
	state.events = {}
	if checkVictoryOrDefeat(state) then
		grantVictoryRewardsIfNeeded(state, player)
	end
	return true, buildSnapshot(state)
end

return CombatService
