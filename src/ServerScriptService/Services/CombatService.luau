--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AntiLuckConfig = require(ReplicatedStorage.Shared.Configs.AntiLuckConfig)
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
	catBlood: number,
	catBloodThisTurn: number,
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
	isAmbush: boolean,
	totemKind: ("Wolf" | "Bird" | "Bear" | "Rare")?,
	totemName: string?,
	totemSigil: string?,
	mapSinId: string?,
	sleepingPlayerUids: { [string]: boolean },
	sleepingPlayerTurns: { [string]: number },
	sleepingEnemyUids: { [string]: boolean },
	sleepingEnemyTurns: { [string]: number },
	envyCopyPending: GameTypes.EnvyCopyOffer?,
	exhaustedSacrificeUids: { [string]: boolean },
	bleedingUids: { [string]: boolean },
	poisonStacks: { [string]: number },
	shieldedUids: { [string]: boolean },
	burrowedUids: { [string]: boolean },
	usedInstantDeathUids: { [string]: boolean },
	usedFierceAmbushUids: { [string]: boolean },
	scavengedUids: { [string]: boolean },
	pendingTutorPick: boolean,
	killedThisTurnUids: { [string]: boolean },
	dryTurnsUids: { [string]: number },
	bloodthirstPenalizedUids: { [string]: boolean },
	leaderHpBonus: { [string]: number },
	greedGrowthStacks: { [string]: number },
	investCounts: { [string]: number },
	gluttonyFirstDevourSpoken: boolean,
	gluttonyReserveBones: number,
	gluttonyLastBalance: number,
	boardTurns: { [string]: number },
	evolvedUids: { [string]: boolean },
	envyMirroredQueue: { CardInstance },
	envyQuoteCounter: number,
	blessings: { GameTypes.BlessingId },
	skipFirstAttackUids: { [string]: boolean },
	ownerUserId: number?,
	greedVaultPoints: number,
	greedTollPending: GameTypes.GreedTollOffer?,
	greedSalePending: boolean,
	greedSaleItems: { GameTypes.GreedSaleItem },
	greedSalePromptText: string?,
	rewardGranted: boolean,
	goldAwarded: number,
	currentGold: number,
	drawPityMisses: number,
	recentDrawnDefIds: { string },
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
		sourceUid = card.sourceUid or card.uid,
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
		bondGroupId = card.bondGroupId,
		permanentModifiers = table.clone(card.permanentModifiers),
		temporaryModifiers = {},
	}
end

local function createStarvationCard(state: CombatState): CardInstance
	local st = CardCatalog.StarvationToken
	local bonus = if state.bossPhase >= 2 then 0 else 0
	return {
		uid = HttpService:GenerateGUID(false),
		definitionId = st.id,
		name = st.name,
		species = st.species,
		race = st.race,
		category = st.category,
		illustrationId = st.illustrationId,
		attack = st.attack + bonus,
		maxHealth = st.maxHealth,
		currentHealth = st.maxHealth,
		cost = st.cost,
		resourceType = st.resourceType,
		sigils = {},
		rarity = st.rarity,
		description = st.description,
		permanentModifiers = {},
		temporaryModifiers = {},
	}
end

local function createGoldBoulderCard(): CardInstance
	local gb = CardCatalog.GoldBoulderToken
	return {
		uid = HttpService:GenerateGUID(false),
		definitionId = gb.id,
		name = gb.name,
		species = gb.species,
		race = gb.race,
		category = gb.category,
		illustrationId = gb.illustrationId,
		attack = gb.attack,
		maxHealth = gb.maxHealth,
		currentHealth = gb.maxHealth,
		cost = gb.cost,
		resourceType = gb.resourceType,
		sigils = {},
		rarity = gb.rarity,
		description = gb.description,
		permanentModifiers = {},
		temporaryModifiers = {},
	}
end

local function createGoldStatueCard(): CardInstance
	local gs = CardCatalog.GoldStatueToken
	return {
		uid = HttpService:GenerateGUID(false),
		definitionId = gs.id,
		name = gs.name,
		species = gs.species,
		race = gs.race,
		category = gs.category,
		illustrationId = gs.illustrationId,
		attack = gs.attack,
		maxHealth = gs.maxHealth,
		currentHealth = gs.maxHealth,
		cost = gs.cost,
		resourceType = gs.resourceType,
		sigils = {},
		rarity = gs.rarity,
		description = gs.description,
		permanentModifiers = { "GoldStatue" },
		temporaryModifiers = {},
	}
end

local function getOwnerPlayer(state: CombatState): Player?
	if not state.ownerUserId then
		return nil
	end
	return Players:GetPlayerByUserId(state.ownerUserId)
end

local function buildGreedTollOffer(
	state: CombatState,
	reason: "TurnTax" | "BloodCard",
	cardName: string?,
	cardUid: string?,
	lane: number?
): GameTypes.GreedTollOffer
	local owner = getOwnerPlayer(state)
	local deck = if owner then DeckService.GetDeckState(owner) else nil
	local goldNow = if deck then deck.gold else state.currentGold
	state.currentGold = goldNow
	return {
		reason = reason,
		cardName = cardName,
		cardUid = cardUid,
		lane = lane,
		goldCost = 5,
		boneCost = 2,
		canPayGold = goldNow >= 5,
		canPayBones = state.bones >= 2,
	}
end

local function isGreedSaleToken(card: CardInstance): boolean
	return DeckService.IsSinCapitalCard(card)
		or card.definitionId == "Squirrel"
		or card.definitionId == "CopySquirrel"
		or card.definitionId == "GoldBoulder"
		or card.definitionId == "GoldStatue"
		or card.definitionId == "Starvation"
		or card.definitionId == "Stone"
		or card.definitionId == "MineStone"
		or card.species == "Esquilo"
		or card.species == "Pedra"
end

local function computeGreedSalePrice(card: CardInstance): number
	if card.rarity == "Rare" or card.race == "Rara" or (card.race :: any) == "Raro" then
		return math.random(20, 30)
	end
	if card.resourceType == "Blood" then
		if card.cost == 3 then
			return 12
		elseif card.cost == 1 or card.cost == 2 then
			return math.random(5, 8)
		end
	end
	return math.random(4, 6)
end

local function buildGreedSaleItems(state: CombatState): { GameTypes.GreedSaleItem }
	local items: { GameTypes.GreedSaleItem } = {}
	local owner = getOwnerPlayer(state)
	local deck = if owner then DeckService.GetDeckState(owner) else nil
	local inHandBySource: { [string]: boolean } = {}
	local inDrawBySource: { [string]: boolean } = {}
	local inBoardBySource: { [string]: boolean } = {}
	for _, hc in state.hand do
		inHandBySource[hc.sourceUid or hc.uid] = true
	end
	for _, dc in state.drawPile do
		inDrawBySource[dc.sourceUid or dc.uid] = true
	end
	for l = 1, LANE_COUNT do
		local pc = state.playerLanes[l]
		if pc then
			inBoardBySource[pc.sourceUid or pc.uid] = true
		end
	end

	if deck then
		for _, dc in deck.cards do
			if not isGreedSaleToken(dc) then
				local src: "Hand" | "DrawPile" | "Board" | "Deck" = if inHandBySource[dc.uid]
					then "Hand"
					elseif inDrawBySource[dc.uid]
					then "DrawPile"
					elseif inBoardBySource[dc.uid]
					then "Board"
					else "Deck"
				table.insert(items, {
					uid = dc.uid,
					card = dc,
					price = computeGreedSalePrice(dc),
					source = src,
				})
			end
		end
	end
	return items
end

local AMBUSH_TOTEM_SIGILS = {
	"Aéreo",
	"Bifurcado",
	"Arranhão",
	"Fome",
	"Segurança",
	"Conforto",
	"Medo",
	"Coragem",
	"Rivalidade",
	"Carniça",
	"Perfuração Máxima",
}

local function rollAmbushTotem(): ("Wolf" | "Bird" | "Bear" | "Rare", string, string)
	local r = math.random()
	local kind: "Wolf" | "Bird" | "Bear" | "Rare"
	local name: string
	if r < 0.35 then
		kind = "Wolf"
		name = "Totem do Lobo"
	elseif r < 0.67 then
		kind = "Bird"
		name = "Totem das Aves"
	elseif r < 0.88 then
		kind = "Rare"
		name = "Totem das Raras"
	else
		kind = "Bear" -- Rarest (12%): Blood cost 3 predators
		name = "Totem do Urso (Sangue III)"
	end
	local sigil = AMBUSH_TOTEM_SIGILS[math.random(1, #AMBUSH_TOTEM_SIGILS)]
	return kind, name, sigil
end

local function createEnemyCard(state: CombatState, _player: Player?): CardInstance
	local sinFilter = state.bossSinId or state.mapSinId

	local rawPool = EnemyCatalog.GetPoolForMap(sinFilter)
	local filtered: { GameTypes.CardDefinition } = {}

	if state.isAmbush and not state.isBoss and state.totemKind then
		local allPools = { EnemyCatalog.Pool, EnemyCatalog.GluttonyPool, EnemyCatalog.EnvyPool, EnemyCatalog.GreedPool }
		local tk = state.totemKind
		for _, poolRef in allPools do
			for _, entry in poolRef do
				if tk == "Wolf" then
					if entry.id == "Enemy_Wolf" or entry.id == "Enemy_WolfCub" or entry.id == "Enemy_Fox" or entry.id == "Enemy_Fennec"
						or entry.id == "Enemy_GreyJackal" or entry.id == "Enemy_SpottedHyena" then
						table.insert(filtered, entry)
						-- Bias primary wolf/canine family frequency even higher
						if entry.id == "Enemy_Wolf" or entry.id == "Enemy_WolfCub" or entry.id == "Enemy_Fox" then
							table.insert(filtered, entry)
						end
					end
				elseif tk == "Bird" then
					if entry.race == "Ave" and entry.id ~= "Enemy_Magpie" then
						table.insert(filtered, entry)
					end
				elseif tk == "Bear" then
					-- Balanced Blood-3 pool so Bear totem doesn't flood exclusively with 4/6 Bears
					if entry.resourceType == "Blood" and entry.cost == 3 then
						table.insert(filtered, entry)
						if entry.id ~= "Enemy_Bear" then
							table.insert(filtered, entry)
						end
					end
				elseif tk == "Rare" then
					if entry.rarity == "Rare" or entry.race == "Raro" or (entry.race :: any) == "Rara" then
						table.insert(filtered, entry)
					end
				end
			end
		end
	else
		for _, entry in rawPool do
			-- Keep normal early encounters fair by avoiding heavy rare/apex predators outside boss fights
			if sinFilter == "Gluttony" then
				if state.isBoss or entry.id ~= "Enemy_Pig" then
					table.insert(filtered, entry)
				end
			elseif sinFilter == "Envy" then
				if state.isBoss or entry.id ~= "Enemy_Peacock" then
					table.insert(filtered, entry)
				end
			elseif sinFilter == "Greed" then
				if state.isBoss or (entry.id ~= "Enemy_TreasureRat" and entry.id ~= "Enemy_VaultToad" and entry.id ~= "Enemy_KomodoDragon") then
					table.insert(filtered, entry)
				end
			elseif state.difficultyId == "Easy" or state.difficultyId == "Medium" then
				-- Easy & Medium balance ONLY (Hard/Insane left untouched):
				-- Prevent Sloth/early Boss from immediately throwing Bear (and heavy Blood-3 predators on Turn 1)
				local isHeavyPredator = (entry.id == "Enemy_Bear" or entry.id == "Enemy_Lion" or entry.id == "Enemy_Hawk")
				if not state.isBoss and state.mapIndex <= 1 and isHeavyPredator then
					-- keep Map 1 normal encounters gentle
				elseif state.isBoss and state.difficultyId == "Easy" and state.bossPhase == 1 and (
					(state.turn <= 4 and entry.id == "Enemy_Bear")
					or (state.turn <= 2 and isHeavyPredator)
				) then
					-- delay Bear / heavy predators in Easy Boss Phase 1
				elseif state.isBoss and state.difficultyId == "Medium" and state.bossPhase == 1 and (
					(state.turn <= 3 and entry.id == "Enemy_Bear")
					or (state.turn <= 1 and isHeavyPredator)
				) then
					-- delay Bear / opening Lion/Hawk in Medium Boss Phase 1
				else
					table.insert(filtered, entry)
				end
			elseif not (state.mapIndex <= 1 and not state.isBoss and (entry.id == "Enemy_Bear" or entry.id == "Enemy_Lion" or entry.id == "Enemy_Hawk")) then
				table.insert(filtered, entry)
			end
		end
	end

	local pool = if #filtered > 0 then filtered else rawPool
	local def = pool[math.random(1, #pool)]
	local mapScale = 0.78 + (math.max(1, state.mapIndex) - 1) * 0.05
	local hp = math.max(1, math.round(def.maxHealth * state.enemyHealthMult * mapScale))
	local atk = if def.attack > 0 then math.max(1, math.round(def.attack * state.enemyAttackMult * mapScale)) else 0

	local sigils = table.clone(def.sigils)
	local tempMods: { string } = {}
	if state.isAmbush and not state.isBoss and state.totemSigil then
		if not table.find(sigils, state.totemSigil) then
			table.insert(sigils, state.totemSigil)
		end
		table.insert(tempMods, "TotemSigil")
	end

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
		sigils = sigils,
		rarity = def.rarity,
		description = def.description,
		permanentModifiers = {},
		temporaryModifiers = tempMods,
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

	local atk: number
	if SigilSystem.HasSigil(card, "Pecado da Avareza") then
		atk = math.floor(math.max(0, state.currentGold) / 10)
	elseif card.definitionId == "Hamster" or card.definitionId == "Enemy_Hamster" then
		atk = if side == "Player" then math.max(0, state.balance) else math.max(0, -state.balance)
	else
		atk = card.attack
	end
	for _, offset in { -1, 1 } do
		local adj = lane + offset
		if adj >= 1 and adj <= LANE_COUNT then
			local ally = ownLanes[adj]
			if ally then
				atk += SigilSystem.CountSigil(ally, "Coragem")
				atk -= SigilSystem.CountSigil(ally, "Chamariz")
			end
		end
	end

	local opp = oppLanes[lane]
	if opp then
		atk -= SigilSystem.CountSigil(opp, "Medo")
		atk -= SigilSystem.CountSigil(opp, "Fedorento")
	end

	-- Líder (Lobo Alfa): grants +1 attack to the ally immediately to its LEFT (lane - 1 -> leader is at lane + 1)
	if lane + 1 <= LANE_COUNT then
		local rightAlly = ownLanes[lane + 1]
		if rightAlly then
			atk += SigilSystem.CountSigil(rightAlly, "Líder")
		end
	end

	return math.max(0, atk)
end

-- Synchronizes Líder (Lobo Alfa) temporary +1 HP aura onto the ally immediately to its RIGHT (lane + 1)
local function syncLeaderHealthAuras(state: CombatState)
	local desired: { [string]: number } = {}
	for _, lanes in { state.playerLanes, state.enemyLanes } do
		for lane = 1, LANE_COUNT - 1 do
			local leader = lanes[lane]
			local rightAlly = lanes[lane + 1]
			if leader and rightAlly then
				local stacks = SigilSystem.CountSigil(leader, "Líder")
				if stacks > 0 then
					desired[rightAlly.uid] = (desired[rightAlly.uid] or 0) + stacks
				end
			end
		end
	end

	local function applySide(lanes: { [number]: CardInstance? })
		for lane = 1, LANE_COUNT do
			local card = lanes[lane]
			if card then
				local prev = state.leaderHpBonus[card.uid] or 0
				local nextBonus = desired[card.uid] or 0
				if nextBonus ~= prev then
					local delta = nextBonus - prev
					card.maxHealth = math.max(1, card.maxHealth + delta)
					if delta > 0 then
						card.currentHealth += delta
					else
						card.currentHealth = math.clamp(card.currentHealth, 1, card.maxHealth)
					end
					if nextBonus > 0 then
						state.leaderHpBonus[card.uid] = nextBonus
					else
						state.leaderHpBonus[card.uid] = nil
					end
				end
			end
		end
	end

	applySide(state.playerLanes)
	applySide(state.enemyLanes)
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

local function getEffectiveCardCost(state: CombatState, card: CardInstance): number
	if card.resourceType ~= "Bones" or card.cost <= 1 then
		return card.cost
	end
	local discount = 0
	for l = 1, LANE_COUNT do
		local pc = state.playerLanes[l]
		if pc then
			discount += SigilSystem.CountSigil(pc, "Custo-Benefício")
		end
	end
	if discount <= 0 then
		return card.cost
	end
	return math.max(1, card.cost - discount)
end

local function tryRollSafetyShield(state: CombatState, side: "Player" | "Enemy", lane: number, card: CardInstance)
	if SigilSystem.HasSigil(card, "Segurança") and not state.shieldedUids[card.uid] then
		if math.random() < 0.25 then
			state.shieldedUids[card.uid] = true
			pushEvent(state, {
				kind = "Sigil",
				side = side,
				lane = lane,
				sigil = "Segurança",
				text = `{card.name} ativou Escudo de Segurança!`,
			})
		end
	end
end

local function buildSnapshot(state: CombatState): CombatSnapshot
	syncLeaderHealthAuras(state)
	local pLanes: { [any]: CardInstance? } = {}
	local eLanes: { [any]: CardInstance? } = {}
	local eQueue: { [any]: CardInstance? } = {}
	for i = 1, LANE_COUNT do
		local key = tostring(i)
		pLanes[key] = cloneWithEffectiveAttack(state.playerLanes[i], getEffectiveAttack(state, "Player", i))
		eLanes[key] = cloneWithEffectiveAttack(state.enemyLanes[i], getEffectiveAttack(state, "Enemy", i))
		eQueue[key] = state.enemyQueue[i]
	end
	local handView: { CardInstance } = {}
	for _, c in state.hand do
		local effCost = getEffectiveCardCost(state, c)
		local isGreedSin = SigilSystem.HasSigil(c, "Pecado da Avareza")
		local isHamster = (c.definitionId == "Hamster")
		local dynAtk = if isGreedSin
			then math.floor(math.max(0, state.currentGold) / 10)
			elseif isHamster
			then math.max(0, state.balance)
			else c.attack
		if effCost ~= c.cost or dynAtk ~= c.attack then
			local copy = table.clone(c)
			copy.cost = effCost
			copy.attack = dynAtk
			table.insert(handView, copy)
		else
			table.insert(handView, c)
		end
	end
	local allSleeping = table.clone(state.sleepingPlayerUids)
	for uid, val in state.sleepingEnemyUids do
		if val then
			allSleeping[uid] = true
		end
	end
	local bossDef = if state.isBoss and state.bossSinId then BossConfig.Get(state.bossSinId) else nil
	local showDrawPile = state.pendingTutorPick or (table.find(state.blessings, "TricksterBlessing") ~= nil)
	local tollView: GameTypes.GreedTollOffer? = nil
	if state.greedTollPending then
		local t = state.greedTollPending
		tollView = buildGreedTollOffer(state, t.reason, t.cardName, t.cardUid, t.lane)
		state.greedTollPending = tollView
	end
	local saleView: GameTypes.GreedSaleOffer? = nil
	if state.greedSalePending and #state.greedSaleItems > 0 then
		saleView = {
			promptText = state.greedSalePromptText or "Está disposto a vender alguma de suas cartas para mim em troca de ouro?",
			items = state.greedSaleItems,
		}
	end
	return {
		turn = state.turn,
		phase = state.phase,
		balance = state.balance,
		blood = state.blood,
		catBlood = state.catBlood,
		bones = state.bones,
		candles = state.candles,
		maxCandles = state.maxCandles,
		hasDrawnThisTurn = state.hasDrawnThisTurn,
		drawPileCount = #state.drawPile,
		hand = handView,
		playerLanes = pLanes,
		enemyLanes = eLanes,
		enemyQueue = eQueue,
		isBoss = state.isBoss,
		bossSinId = state.bossSinId,
		bossName = if bossDef then bossDef.name else nil,
		bossPhase = state.bossPhase,
		isAmbush = state.isAmbush,
		totemKind = state.totemKind,
		totemName = state.totemName,
		totemSigil = state.totemSigil,
		mapSinId = state.mapSinId,
		sleepingUids = allSleeping,
		exhaustedSacrificeUids = table.clone(state.exhaustedSacrificeUids),
		bleedingUids = table.clone(state.bleedingUids),
		poisonStacks = table.clone(state.poisonStacks),
		investCounts = table.clone(state.investCounts),
		shieldedUids = table.clone(state.shieldedUids),
		burrowedUids = table.clone(state.burrowedUids),
		pendingTutorPick = state.pendingTutorPick,
		pendingEnvyCopy = state.envyCopyPending,
		gold = state.currentGold,
		goldAwarded = state.goldAwarded,
		greedVaultPoints = state.greedVaultPoints,
		pendingGreedToll = tollView,
		pendingGreedSale = saleView,
		blessings = table.clone(state.blessings),
		drawPilePreview = if showDrawPile then state.drawPile else nil,
		events = state.events,
	}
end

local ENVY_AMALGAM_VARIANTS = {
	{ id = "EnvyAmalgam1", name = "Amálgama" },
	{ id = "EnvyAmalgam2", name = "Quimera" },
	{ id = "EnvyAmalgam3", name = "Distorção" },
	{ id = "EnvyAmalgam4", name = "Aberração" },
}

local function findStrongestBoardCardForEnvy(state: CombatState): CardInstance?
	local bestAtkCard: CardInstance? = nil
	local bestHpCard: CardInstance? = nil
	for l = 1, LANE_COUNT do
		local pc = state.playerLanes[l]
		if pc then
			if not bestAtkCard or pc.attack > bestAtkCard.attack then
				bestAtkCard = pc
			end
			if not bestHpCard or pc.maxHealth > bestHpCard.maxHealth then
				bestHpCard = pc
			end
		end
	end
	if not bestAtkCard and not bestHpCard then
		return nil
	end
	if bestAtkCard and bestHpCard and bestAtkCard ~= bestHpCard then
		return if math.random() < 0.5 then bestAtkCard else bestHpCard
	end
	return bestAtkCard or bestHpCard
end

local function createEnvyBoardMimicCard(state: CombatState): CardInstance
	local strongest = findStrongestBoardCardForEnvy(state)
	if strongest then
		local hp = math.max(1, strongest.maxHealth)
		return {
			uid = HttpService:GenerateGUID(false),
			definitionId = "Enemy_EnvyMimic",
			name = `Reflexo de {strongest.name}`,
			species = strongest.species,
			race = strongest.race,
			category = strongest.category,
			illustrationId = strongest.illustrationId,
			attack = math.max(0, strongest.attack),
			maxHealth = hp,
			currentHealth = hp,
			cost = strongest.cost,
			resourceType = strongest.resourceType,
			sigils = {},
			rarity = "Common",
			description = "Cópia viva da sua carta mais forte em campo.",
			permanentModifiers = {},
			temporaryModifiers = {},
		}
	end

	-- No player cards on board yet: Envy plays simple weak creatures from the Envy map (preserving their sigils!)
	local envyPool = EnemyCatalog.GetPoolForMap("Envy")
	local simpleEnvy: { CardDefinition } = {}
	for _, entry in envyPool do
		if entry.rarity ~= "Rare" and entry.attack <= 2 and entry.maxHealth <= 2 then
			table.insert(simpleEnvy, entry)
		end
	end
	local chosen = if #simpleEnvy > 0 then simpleEnvy[math.random(1, #simpleEnvy)] else envyPool[1]
	local hp = math.clamp(chosen.maxHealth, 1, 2)
	local atk = math.min(2, chosen.attack)
	return {
		uid = HttpService:GenerateGUID(false),
		definitionId = chosen.id,
		name = chosen.name,
		species = chosen.species,
		race = chosen.race,
		category = chosen.category,
		illustrationId = chosen.illustrationId,
		attack = atk,
		maxHealth = hp,
		currentHealth = hp,
		cost = chosen.cost,
		resourceType = chosen.resourceType,
		sigils = table.clone(chosen.sigils),
		rarity = chosen.rarity,
		description = chosen.description,
		permanentModifiers = {},
		temporaryModifiers = {},
	}
end

local function gatherEnvyPhase2StatsAndSigilPool(state: CombatState): (number, number, { { card: CardInstance, boardLane: number? } })
	local maxAtk = 1
	local maxHp = 1
	local owners: { { card: CardInstance, boardLane: number? } } = {}

	local function scanCard(c: CardInstance, boardLane: number?)
		if c.attack > maxAtk then
			maxAtk = c.attack
		end
		if c.maxHealth > maxHp then
			maxHp = c.maxHealth
		end
		if #c.sigils > 0 then
			table.insert(owners, { card = c, boardLane = boardLane })
		end
	end

	for l = 1, LANE_COUNT do
		local pc = state.playerLanes[l]
		if pc then
			scanCard(pc, l)
		end
	end
	for _, hc in state.hand do
		scanCard(hc, nil)
	end
	for _, dc in state.drawPile do
		scanCard(dc, nil)
	end

	return maxAtk, maxHp, owners
end

local function createEnvyAnomalyCard(maxAtk: number, maxHp: number, stolenSigils: { string }, variantIdx: number): CardInstance
	local variant = ENVY_AMALGAM_VARIANTS[((variantIdx - 1) % #ENVY_AMALGAM_VARIANTS) + 1]
	return {
		uid = HttpService:GenerateGUID(false),
		definitionId = "Enemy_" .. variant.id,
		name = variant.name,
		species = "Anomalia",
		race = "Anomalia",
		category = "Predator",
		illustrationId = variant.id,
		attack = maxAtk,
		maxHealth = maxHp,
		currentHealth = maxHp,
		cost = 2,
		resourceType = "Blood",
		sigils = stolenSigils,
		rarity = "Rare",
		description = "Anomalia invejosa moldada dos seus atributos mais altos e selos roubados.",
		permanentModifiers = { "EnvyAnomaly" },
		temporaryModifiers = {},
	}
end

local function triggerBossPhase2(state: CombatState)
	state.bossPhase = 2
	state.balance = 0
	state.turn = 1
	state.blood = 0
	state.catBlood = 0
	state.catBloodThisTurn = 0
	state.hasDrawnThisTurn = false
	state.phase = "Draw"
	table.clear(state.exhaustedSacrificeUids)
	state.greedTollPending = nil
	pushEvent(state, {
		kind = "Scale",
		side = "Player",
		amount = 0,
		text = "O chefe perdeu sua 1ª vida e resistiu! Balança e turno reiniciados (Fase 2).",
	})
	pushEvent(state, {
		kind = "Turn",
		side = "Enemy",
		text = "FASE 2 DO CHEFE!",
	})

	-- Sloth Phase 2 (triggered ONLY ONCE when Sloth loses its 1st life): all player cards on board sleep for 2 full turns
	if state.bossSinId == "Sloth" then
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
	elseif state.bossSinId == "Envy" then
		-- Envy Phase 2: fills ONLY empty frontline enemy lanes with randomized Amalgam Anomalies
		-- copying highest ATK & highest HP across player's board/hand/deck and stealing random player sigils
		local maxAtk, maxHp, owners = gatherEnvyPhase2StatsAndSigilPool(state)
		local stolenBackup: { string } = {}
		local variantOrder = { 1, 2, 3, 4 }
		shuffleList(variantOrder)

		for l = 1, LANE_COUNT do
			if state.enemyLanes[l] == nil then
				local cardSigils: { string } = {}
				-- Try stealing 1 random sigil from player's remaining sigil-bearing cards
				local validOwners: { number } = {}
				for idx, o in owners do
					if #o.card.sigils > 0 then
						table.insert(validOwners, idx)
					end
				end
				if #validOwners > 0 then
					local pickOwner = owners[validOwners[math.random(1, #validOwners)]]
					local sIdx = math.random(1, #pickOwner.card.sigils)
					local stolen = table.remove(pickOwner.card.sigils, sIdx) :: string
					table.insert(cardSigils, stolen)
					table.insert(stolenBackup, stolen)
					if pickOwner.boardLane then
						pushEvent(state, {
							kind = "Sigil",
							side = "Player",
							lane = pickOwner.boardLane,
							sigil = "Selo Roubado",
							text = `A Inveja arrancou o selo {stolen} de {pickOwner.card.name}!`,
						})
					end
				elseif #stolenBackup > 0 then
					table.insert(cardSigils, stolenBackup[math.random(1, #stolenBackup)])
				end

				local anom = createEnvyAnomalyCard(maxAtk, maxHp, cardSigils, variantOrder[l])
				state.enemyLanes[l] = anom
				state.boardTurns[anom.uid] = 0
				state.skipFirstAttackUids[anom.uid] = true
				pushEvent(state, {
					kind = "Play",
					side = "Enemy",
					lane = l,
					text = `A Inveja invocou {anom.name} ({maxAtk}⚔/{maxHp}♥) na coluna {l}!`,
				})
			end
		end
	elseif state.bossSinId == "Greed" then
		state.greedVaultPoints = 0
		state.greedSaleItems = buildGreedSaleItems(state)
		state.greedSalePending = (#state.greedSaleItems > 0)
		state.greedSalePromptText = "Está disposto a vender alguma de suas cartas para mim em troca de ouro?"
	end
end

local function checkVictoryOrDefeat(state: CombatState): boolean
	if state.balance >= WIN_BALANCE then
		if state.isBoss and state.bossPhase == 1 then
			triggerBossPhase2(state)
			return false
		end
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

local function applyRivalidadeOnEnter(state: CombatState, side: "Player" | "Enemy", lane: number, card: CardInstance)
	local stacks = SigilSystem.CountSigil(card, "Rivalidade")
	if stacks <= 0 then
		return
	end
	local playerFieldCount = 0
	local enemyFieldCount = 0
	local enemyQueueCount = 0
	for l = 1, LANE_COUNT do
		if state.playerLanes[l] ~= nil then playerFieldCount += 1 end
		if state.enemyLanes[l] ~= nil then enemyFieldCount += 1 end
		if state.enemyQueue[l] ~= nil then enemyQueueCount += 1 end
	end

	local bonus = false
	if side == "Player" then
		local enemyPresence = math.max(enemyFieldCount, enemyFieldCount + enemyQueueCount)
		if playerFieldCount < enemyFieldCount or #state.hand < enemyPresence then
			bonus = true
		end
	else
		if enemyFieldCount < playerFieldCount then
			bonus = true
		end
	end

	if bonus then
		card.attack += stacks
		pushEvent(state, {
			kind = "Sigil",
			side = side,
			lane = lane,
			sigil = "Rivalidade",
			amount = stacks,
			text = `{card.name} ativou Rivalidade (+{stacks}⚔)!`,
		})
	end
end

local function handleDeath(state: CombatState, side: "Player" | "Enemy", lane: number, depth: number)
	local lanes = if side == "Player" then state.playerLanes else state.enemyLanes
	local card = lanes[lane]
	if not card then
		return
	end

	local auraBonus = state.leaderHpBonus[card.uid] or 0
	local greedGrowthBonus = state.greedGrowthStacks[card.uid] or 0
	local investBonus = state.investCounts[card.uid] or 0
	lanes[lane] = nil
	state.sleepingPlayerUids[card.uid] = nil
	state.sleepingPlayerTurns[card.uid] = nil
	state.sleepingEnemyUids[card.uid] = nil
	state.sleepingEnemyTurns[card.uid] = nil
	state.exhaustedSacrificeUids[card.uid] = nil
	state.bleedingUids[card.uid] = nil
	state.poisonStacks[card.uid] = nil
	state.shieldedUids[card.uid] = nil
	state.burrowedUids[card.uid] = nil
	state.usedInstantDeathUids[card.uid] = nil
	state.usedFierceAmbushUids[card.uid] = nil
	state.killedThisTurnUids[card.uid] = nil
	state.dryTurnsUids[card.uid] = nil
	state.bloodthirstPenalizedUids[card.uid] = nil
	state.leaderHpBonus[card.uid] = nil
	state.greedGrowthStacks[card.uid] = nil
	state.investCounts[card.uid] = nil
	pushEvent(state, {
		kind = "Death",
		side = side,
		lane = lane,
		text = `{card.name} morreu.`,
	})

	if side == "Player" then
		if card.definitionId == "GoldBoulder" then
			local owner = getOwnerPlayer(state)
			if owner then
				state.currentGold = DeckService.AddGold(owner, 10)
			else
				state.currentGold += 10
			end
			pushEvent(state, {
				kind = "Sigil",
				side = "Player",
				lane = lane,
				sigil = "Ouro",
				amount = 10,
				text = "Pedra de Ouro quebrada! +10 moedas de ouro!",
			})
		elseif SigilSystem.HasSigil(card, "Sacrifício") then
			state.bones += 6
			pushEvent(state, {
				kind = "Sigil",
				side = "Player",
				lane = lane,
				sigil = "Sacrifício",
				amount = 6,
				text = `{card.name} concedeu 6 Ossos ao morrer!`,
			})
		else
			state.bones += 1
		end

		if SigilSystem.HasSigil(card, "Bolsa de Moedas") then
			local owner = getOwnerPlayer(state)
			if owner then
				state.currentGold = DeckService.AddGold(owner, 10)
			else
				state.currentGold += 10
			end
			pushEvent(state, {
				kind = "Sigil",
				side = "Player",
				lane = lane,
				sigil = "Bolsa de Moedas",
				amount = 10,
				text = `{card.name} derramou Bolsa de Moedas (+10 moedas)!`,
			})
		end

		-- Imortal (Barata): always returns intact to player's hand upon dying on the battlefield
		if SigilSystem.HasSigil(card, "Imortal") then
			local returned = cloneCard(card)
			if auraBonus > 0 then
				returned.maxHealth = math.max(1, returned.maxHealth - auraBonus)
			end
			if greedGrowthBonus + investBonus > 0 then
				returned.attack = math.max(0, returned.attack - greedGrowthBonus - investBonus)
			end
			returned.currentHealth = returned.maxHealth
			returned.temporaryModifiers = {}
			table.insert(state.hand, returned)
			pushEvent(state, {
				kind = "Sigil",
				side = "Player",
				lane = lane,
				sigil = "Imortal",
				text = `{card.name} retornou imortal para a sua mão!`,
			})
		end

		-- Romeu e Julieta: paired death across board, hand, and drawPile (battle-scoped only)
		if card.bondGroupId and card.bondGroupId ~= "" and depth <= 4 then
			local sourceKey = card.sourceUid or card.uid
			local bondId = card.bondGroupId

			for pLane = 1, LANE_COUNT do
				local partner = state.playerLanes[pLane]
				if partner and partner.bondGroupId == bondId and (partner.sourceUid or partner.uid) ~= sourceKey then
					pushEvent(state, {
						kind = "Sigil",
						side = "Player",
						lane = pLane,
						sigil = "Romeu e Julieta",
						text = `Romeu e Julieta: {partner.name} morreu em campo junto com {card.name}!`,
					})
					handleDeath(state, "Player", pLane, depth + 1)
				end
			end

			for i = #state.hand, 1, -1 do
				local hCard = state.hand[i]
				if hCard.bondGroupId == bondId and (hCard.sourceUid or hCard.uid) ~= sourceKey then
					table.remove(state.hand, i)
					pushEvent(state, {
						kind = "Sigil",
						side = "Player",
						lane = lane,
						sigil = "Romeu e Julieta",
						text = `Romeu e Julieta: {hCard.name} na sua mão morreu junto com {card.name}!`,
					})
				end
			end

			for i = #state.drawPile, 1, -1 do
				local dCard = state.drawPile[i]
				if dCard.bondGroupId == bondId and (dCard.sourceUid or dCard.uid) ~= sourceKey then
					table.remove(state.drawPile, i)
					pushEvent(state, {
						kind = "Sigil",
						side = "Player",
						lane = lane,
						sigil = "Romeu e Julieta",
						text = `Romeu e Julieta: {dCard.name} no monte morreu junto com {card.name}!`,
					})
				end
			end
		end
	else
		-- Enemy died: check Toque de Midas (+25 Ouro)
		if SigilSystem.HasSigil(card, "Toque de Midas") then
			local owner = getOwnerPlayer(state)
			if owner then
				state.currentGold = DeckService.AddGold(owner, 25)
			else
				state.currentGold += 25
			end
			pushEvent(state, {
				kind = "Sigil",
				side = "Enemy",
				lane = lane,
				sigil = "Toque de Midas",
				amount = 25,
				text = `Toque de Midas! {card.name} dropou +25 moedas de ouro ao morrer!`,
			})
		end
	end
	syncLeaderHealthAuras(state)

	-- Carniça (Corvo): opposing cards with Carniça gain +1 temporary max/current HP whenever an enemy card dies
	local oppSide: "Player" | "Enemy" = if side == "Player" then "Enemy" else "Player"
	local oppLanes = if oppSide == "Player" then state.playerLanes else state.enemyLanes
	for ol = 1, LANE_COUNT do
		local watcher = oppLanes[ol]
		if watcher then
			local carnStacks = SigilSystem.CountSigil(watcher, "Carniça")
			if carnStacks > 0 then
				watcher.maxHealth += carnStacks
				watcher.currentHealth += carnStacks
				pushEvent(state, {
					kind = "Sigil",
					side = oppSide,
					lane = ol,
					sigil = "Carniça",
					amount = carnStacks,
					text = `{watcher.name} absorveu a morte de {card.name} (+{carnStacks}♥)!`,
				})
			end
		end
	end

	-- Gluttony consumes fallen creatures' remains (bones + Phase 1 opportunistic feast on fallen enemy)
	if state.isBoss and state.bossSinId == "Gluttony" then
		state.gluttonyReserveBones += 1
		if side == "Enemy" and depth == 1 then
			local recipientLane: number? = nil
			local recipient: CardInstance? = nil
			for l = 1, LANE_COUNT do
				local ally = state.enemyLanes[l]
				if ally and (not recipient or ally.attack > recipient.attack) then
					recipient = ally
					recipientLane = l
				end
			end
			if recipient and recipientLane then
				recipient.attack += 1
				recipient.maxHealth += 1
				recipient.currentHealth += 1
				pushEvent(state, {
					kind = "Sigil",
					side = "Enemy",
					lane = recipientLane,
					sigil = "Fome",
					text = `Gula absorveu os restos de {card.name} em {recipient.name} (+1⚔/+1♥)!`,
				})
				if not state.gluttonyFirstDevourSpoken then
					state.gluttonyFirstDevourSpoken = true
					pushEvent(state, {
						kind = "BossDialogue",
						side = "Enemy",
						lane = recipientLane,
						text = "Ah... sentiu esse gosto? Nada se perde na minha mesa! Quando minhas criaturas tombam ou sobram, eu devoro a carne para engordar as sobreviventes — ou puxar a balança para o meu prato.",
					})
				end
			end
		end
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

local function trySideUsurp(state: CombatState, usurperSide: "Player" | "Enemy", lane: number, usurper: CardInstance, victim: CardInstance)
	if not SigilSystem.HasSigil(usurper, "Usurpar") or #victim.sigils == 0 then
		return
	end
	local stolen: { string } = {}
	usurper.sigils = table.clone(usurper.sigils)
	for _, s in victim.sigils do
		if s ~= "" then
			table.insert(stolen, s)
			if s == "Segurança" then
				state.shieldedUids[victim.uid] = nil
			end
			if not SigilSystem.HasSigil(usurper, s) then
				table.insert(usurper.sigils, s)
			end
		end
	end
	victim.sigils = {}
	if #stolen > 0 then
		if table.find(stolen, "Segurança") then
			tryRollSafetyShield(state, usurperSide, lane, usurper)
		end
		syncLeaderHealthAuras(state)
		pushEvent(state, {
			kind = "Sigil",
			side = usurperSide,
			lane = lane,
			targetLane = lane,
			sigil = "Usurpar",
			text = `{usurper.name} usurpou os selos de {victim.name}: {table.concat(stolen, ", ")}!`,
		})
	end
end

local function applyUsurpForLane(state: CombatState, enteredSide: "Player" | "Enemy", lane: number)
	local pCard = state.playerLanes[lane]
	local eCard = state.enemyLanes[lane]
	if not pCard or not eCard then
		return
	end
	if enteredSide == "Player" then
		trySideUsurp(state, "Enemy", lane, eCard, pCard)
		trySideUsurp(state, "Player", lane, pCard, eCard)
	else
		trySideUsurp(state, "Player", lane, pCard, eCard)
		trySideUsurp(state, "Enemy", lane, eCard, pCard)
	end
end

local function resolveAtrapalhaoOnPlay(state: CombatState, side: "Player" | "Enemy", lane: number, card: CardInstance): boolean
	if not SigilSystem.HasSigil(card, "Atrapalhão") then
		return false
	end
	local oppSide: "Player" | "Enemy" = if side == "Player" then "Enemy" else "Player"
	local myLanes = if side == "Player" then state.playerLanes else state.enemyLanes
	local oppLanes = if side == "Player" then state.enemyLanes else state.playerLanes
	local opp = oppLanes[lane]
	if myLanes[lane] ~= card or not opp then
		return false
	end
	myLanes[lane] = opp
	oppLanes[lane] = card
	state.boardTurns[card.uid] = 0
	state.boardTurns[opp.uid] = 0
	-- Migrate side-keyed sleep state cleanly across the lane swap
	local mySleep = if side == "Player" then state.sleepingPlayerUids else state.sleepingEnemyUids
	local oppSleep = if side == "Player" then state.sleepingEnemyUids else state.sleepingPlayerUids
	local mySleepT = if side == "Player" then state.sleepingPlayerTurns else state.sleepingEnemyTurns
	local oppSleepT = if side == "Player" then state.sleepingEnemyTurns else state.sleepingPlayerTurns
	if oppSleep[opp.uid] then
		mySleep[opp.uid] = true
		mySleepT[opp.uid] = oppSleepT[opp.uid]
		oppSleep[opp.uid] = nil
		oppSleepT[opp.uid] = nil
	end
	syncLeaderHealthAuras(state)
	pushEvent(state, {
		kind = "Sigil",
		side = side,
		lane = lane,
		targetLane = lane,
		sigil = "Atrapalhão",
		text = `{card.name} ativou Atrapalhão e trocou de lado com {opp.name}!`,
	})
	return true
end

local function tickPoisonBeforeAttack(state: CombatState, side: "Player" | "Enemy", lane: number): boolean
	local lanes = if side == "Player" then state.playerLanes else state.enemyLanes
	local card = lanes[lane]
	if not card then
		return false
	end
	local stacks = state.poisonStacks[card.uid] or 0
	if stacks <= 0 then
		return true
	end
	card.currentHealth -= stacks
	pushEvent(state, {
		kind = "Sigil",
		side = side,
		lane = lane,
		sigil = "Veneno",
		amount = stacks,
		text = `{card.name} sofreu {stacks} de dano de Veneno antes de atacar!`,
	})
	pushEvent(state, {
		kind = "Damage",
		side = side,
		lane = lane,
		amount = stacks,
		remainingHealth = math.max(0, card.currentHealth),
	})
	if card.currentHealth <= 0 then
		handleDeath(state, side, lane, 1)
		return false
	end
	return true
end

local function applyNutcrackerForLane(state: CombatState, side: "Player" | "Enemy", lane: number, card: CardInstance)
	if not SigilSystem.HasSigil(card, "Quebra-nozes") then
		return
	end
	local oppLanes = if side == "Player" then state.enemyLanes else state.playerLanes
	local opp = oppLanes[lane]
	if not opp or #opp.sigils == 0 then
		return
	end
	local broken = 0
	for _, s in opp.sigils do
		if s ~= "" then
			broken += 1
		end
	end
	if broken <= 0 then
		return
	end
	opp.sigils = {}
	state.shieldedUids[opp.uid] = nil
	syncLeaderHealthAuras(state)
	local goldGain = broken * 8
	if side == "Player" then
		local owner = getOwnerPlayer(state)
		if owner then
			state.currentGold = DeckService.AddGold(owner, goldGain)
		else
			state.currentGold += goldGain
		end
		state.bones += broken
	end
	pushEvent(state, {
		kind = "Sigil",
		side = side,
		lane = lane,
		targetLane = lane,
		sigil = "Quebra-nozes",
		amount = if side == "Player" then goldGain else broken,
		text = if side == "Player"
			then `{card.name} quebrou {broken} selo(s) de {opp.name} (+{goldGain}🪙 e +{broken}🦴)!`
			else `{card.name} quebrou {broken} selo(s) de {opp.name}!`,
	})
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
	local isDouble = SigilSystem.HasSigil(attacker, "Bifurcado")
	local targets: { number } = if isDouble then { lane - 1, lane + 1 } else { lane }

	for _, tLane in targets do
		if tLane < 1 or tLane > LANE_COUNT or atkLanes[lane] ~= attacker or state.phase == "Victory" or state.phase == "Defeat" then
			continue
		end

		if tLane == lane then
			applyNutcrackerForLane(state, attackerSide, lane, attacker)
		end

		local rawDef = defLanes[tLane]
		local isBurrowedDef = rawDef ~= nil and state.burrowedUids[rawDef.uid] == true
		local blockedByAntiAir = (isFlying and rawDef ~= nil and not isBurrowedDef and SigilSystem.HasSigil(rawDef, "Bloqueio Aéreo"))
		local defender = if isBurrowedDef then nil elseif (isFlying and not blockedByAntiAir) then nil else rawDef
		local actualTargetLane: number? = if defender then tLane else nil

		if isBurrowedDef and rawDef then
			pushEvent(state, {
				kind = "Sigil",
				side = defSide,
				lane = tLane,
				sigil = "Cavar",
				text = `{rawDef.name} está enterrada — o ataque passou direto para a balança!`,
			})
		elseif blockedByAntiAir and actualTargetLane and rawDef then
			pushEvent(state, {
				kind = "Sigil",
				side = defSide,
				lane = actualTargetLane,
				sigil = "Bloqueio Aéreo",
				text = `{rawDef.name} bloqueou o ataque aéreo!`,
			})
		end

		pushEvent(state, {
			kind = "Attack",
			side = attackerSide,
			lane = lane,
			targetKind = if defender and actualTargetLane then "Card" else "Direct",
			targetLane = tLane,
			amount = dmgAmount,
			text = `{attacker.name} ataca ({dmgAmount})`,
		})

		if defender and actualTargetLane then
			if state.shieldedUids[defender.uid] then
				state.shieldedUids[defender.uid] = nil
				pushEvent(state, {
					kind = "Sigil",
					side = defSide,
					lane = actualTargetLane,
					sigil = "Segurança",
					text = `Escudo de Segurança de {defender.name} anulou todo o dano e se dissipou!`,
				})
			else
				local hpBefore = math.max(0, defender.currentHealth)
				local strikeDmg = dmgAmount
				if strikeDmg > 0 and SigilSystem.HasSigil(attacker, "Morte Instantânea") and not state.usedInstantDeathUids[attacker.uid] then
					state.usedInstantDeathUids[attacker.uid] = true
					strikeDmg = math.max(strikeDmg, hpBefore)
					pushEvent(state, {
						kind = "Sigil",
						side = attackerSide,
						lane = lane,
						targetLane = actualTargetLane,
						sigil = "Morte Instantânea",
						amount = strikeDmg,
						text = `{attacker.name} desferiu Morte Instantânea em {defender.name}!`,
					})
				end
				defender.currentHealth -= strikeDmg
				pushEvent(state, {
					kind = "Damage",
					side = defSide,
					lane = actualTargetLane,
					amount = strikeDmg,
					remainingHealth = math.max(0, defender.currentHealth),
				})

				-- Veneno (Jararaca): inflicts cumulative poison stacks on hit
				if defender.currentHealth > 0 and strikeDmg > 0 then
					local venomStacks = SigilSystem.CountSigil(attacker, "Veneno")
					if venomStacks > 0 then
						local totalVenom = (state.poisonStacks[defender.uid] or 0) + venomStacks
						state.poisonStacks[defender.uid] = totalVenom
						pushEvent(state, {
							kind = "Sigil",
							side = defSide,
							lane = actualTargetLane,
							sigil = "Veneno",
							amount = venomStacks,
							text = `{defender.name} foi envenenado (+{venomStacks}, total {totalVenom})!`,
						})
					end
				end

				-- Drenar (Sanguessuga): gains +1 temporary max/current HP when dealing >0 damage
				if strikeDmg > 0 and atkLanes[lane] == attacker then
					local drainStacks = SigilSystem.CountSigil(attacker, "Drenar")
					if drainStacks > 0 then
						attacker.maxHealth += drainStacks
						attacker.currentHealth += drainStacks
						pushEvent(state, {
							kind = "Sigil",
							side = attackerSide,
							lane = lane,
							sigil = "Drenar",
							amount = drainStacks,
							text = `{attacker.name} drenou +{drainStacks}♥ temporária!`,
						})
					end
				end

				-- Arranhão (Wolverine): inflicts bleeding (-1 HP/turn until death or end of battle)
				if defender.currentHealth > 0 and strikeDmg > 0 and SigilSystem.HasSigil(attacker, "Arranhão") then
					state.bleedingUids[defender.uid] = true
					pushEvent(state, {
						kind = "Sigil",
						side = defSide,
						lane = actualTargetLane,
						sigil = "Arranhão",
						text = `{defender.name} sofreu Arranhão e está sangrando (-1♥/turno)!`,
					})
				end

				if defSide == "Enemy" and state.isBoss and state.bossSinId == "Wrath" and defender.currentHealth > 0 and strikeDmg > 0 then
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
					-- Emboscada Feroz (Lobo-guará): 1x per battle, on fatal damage before dying, bites attacker back for 2x damage received
					if strikeDmg > 0 and SigilSystem.HasSigil(defender, "Emboscada Feroz") and not state.usedFierceAmbushUids[defender.uid] then
						state.usedFierceAmbushUids[defender.uid] = true
						local retDmg = strikeDmg * 2
						pushEvent(state, {
							kind = "Sigil",
							side = defSide,
							lane = actualTargetLane,
							targetLane = lane,
							sigil = "Emboscada Feroz",
							amount = retDmg,
							text = `{defender.name} ativou Emboscada Feroz e mordeu {attacker.name} causando {retDmg} de dano!`,
						})
						if atkLanes[lane] == attacker then
							if state.shieldedUids[attacker.uid] then
								state.shieldedUids[attacker.uid] = nil
								pushEvent(state, {
									kind = "Sigil",
									side = attackerSide,
									lane = lane,
									sigil = "Segurança",
									text = `Escudo de Segurança de {attacker.name} anulou a Emboscada Feroz!`,
								})
							else
								attacker.currentHealth -= retDmg
								pushEvent(state, {
									kind = "Damage",
									side = attackerSide,
									lane = lane,
									amount = retDmg,
									remainingHealth = math.max(0, attacker.currentHealth),
								})
								if attacker.currentHealth <= 0 then
									handleDeath(state, attackerSide, lane, depth + 1)
								end
							end
						end
					end

					state.killedThisTurnUids[attacker.uid] = true
					handleDeath(state, defSide, actualTargetLane, depth + 1)
					-- Cobrança (Dragão-de-komodo): +1 extra bone per kill
					if atkLanes[lane] == attacker and attackerSide == "Player" then
						local bounty = SigilSystem.CountSigil(attacker, "Cobrança")
						if bounty > 0 then
							state.bones += bounty
							pushEvent(state, {
								kind = "Sigil",
								side = "Player",
								lane = lane,
								sigil = "Cobrança",
								amount = bounty,
								text = `{attacker.name} cobrou +{bounty} Osso pelo abate!`,
							})
						end
					end
					-- Pecado da Gula: devours the slain enemy (+1 Bone) with special tear-and-devour animation
					if atkLanes[lane] == attacker and attackerSide == "Player" and SigilSystem.HasSigil(attacker, "Pecado da Gula") then
						state.bones += 1
						pushEvent(state, {
							kind = "Sigil",
							side = "Player",
							lane = lane,
							targetLane = actualTargetLane,
							sigil = "Pecado da Gula",
							amount = 1,
							text = `{attacker.name} devorou {defender.name} (+1 Osso)!`,
						})
					end
					-- Pecado da Avareza: +1 Osso e +1 Ouro ao abater criatura inimiga
					if atkLanes[lane] == attacker and attackerSide == "Player" and SigilSystem.HasSigil(attacker, "Pecado da Avareza") then
						state.bones += 1
						local owner = getOwnerPlayer(state)
						if owner then
							state.currentGold = DeckService.AddGold(owner, 1)
						else
							state.currentGold += 1
						end
						pushEvent(state, {
							kind = "Sigil",
							side = "Player",
							lane = lane,
							sigil = "Pecado da Avareza",
							amount = 1,
							text = `{attacker.name} lucrou com o abate (+1 Osso e +1 Ouro)!`,
						})
					end
					-- Perfuração Máxima (Pavão-real): overkill damage beyond defender's remaining HP hits opposing scale directly
					if atkLanes[lane] == attacker and SigilSystem.HasSigil(attacker, "Perfuração Máxima") and strikeDmg > hpBefore then
						local overkill = strikeDmg - hpBefore
						applyBalanceDamage(state, defSide, overkill)
						pushEvent(state, {
							kind = "Sigil",
							side = attackerSide,
							lane = lane,
							sigil = "Perfuração Máxima",
							amount = overkill,
							text = `{attacker.name} perfurou e causou +{overkill} na balança!`,
						})
					end
					-- Fome (Pig): heals all lost HP when killing the creature in front
					if atkLanes[lane] == attacker and SigilSystem.HasSigil(attacker, "Fome") and attacker.currentHealth < attacker.maxHealth then
						attacker.currentHealth = attacker.maxHealth
						pushEvent(state, {
							kind = "Sigil",
							side = attackerSide,
							lane = lane,
							sigil = "Fome",
							text = `{attacker.name} devorou o abatido e recuperou toda a vida!`,
						})
					end
				end
			end
		else
			applyBalanceDamage(state, defSide, dmgAmount)
			-- Drenar (Sanguessuga): also triggers on direct balance damage
			if dmgAmount > 0 and atkLanes[lane] == attacker then
				local drainStacks = SigilSystem.CountSigil(attacker, "Drenar")
				if drainStacks > 0 then
					attacker.maxHealth += drainStacks
					attacker.currentHealth += drainStacks
					pushEvent(state, {
						kind = "Sigil",
						side = attackerSide,
						lane = lane,
						sigil = "Drenar",
						amount = drainStacks,
						text = `{attacker.name} drenou +{drainStacks}♥ temporária!`,
					})
				end
			end
			-- Pecado da Avareza: +1 Osso e +1 Ouro em ataque direto
			if dmgAmount > 0 and atkLanes[lane] == attacker and attackerSide == "Player" and SigilSystem.HasSigil(attacker, "Pecado da Avareza") then
				state.bones += 1
				local owner = getOwnerPlayer(state)
				if owner then
					state.currentGold = DeckService.AddGold(owner, 1)
				else
					state.currentGold += 1
				end
				pushEvent(state, {
					kind = "Sigil",
					side = "Player",
					lane = lane,
					sigil = "Pecado da Avareza",
					amount = 1,
					text = `{attacker.name} saqueou o oponente (+1 Osso e +1 Ouro)!`,
				})
			end
		end

		if checkVictoryOrDefeat(state) then
			return
		end
	end

	-- Cavar (Toupeira-da-mina): after attacking, burrows underground until next turn
	if atkLanes[lane] == attacker and SigilSystem.HasSigil(attacker, "Cavar") and not state.burrowedUids[attacker.uid] then
		state.burrowedUids[attacker.uid] = true
		pushEvent(state, {
			kind = "Sigil",
			side = attackerSide,
			lane = lane,
			sigil = "Cavar",
			text = `{attacker.name} cavou e se escondeu após o ataque!`,
		})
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

local function tryTriggerSlothSin(state: CombatState, side: "Player" | "Enemy", _lane: number, card: CardInstance)
	if side ~= "Player" or not SigilSystem.HasSigil(card, "Pecado da Preguiça") then
		return
	end
	local awake: { { lane: number, card: CardInstance } } = {}
	for el = 1, LANE_COUNT do
		local ec = state.enemyLanes[el]
		if ec and not state.sleepingEnemyUids[ec.uid] then
			table.insert(awake, { lane = el, card = ec })
		end
	end
	if #awake > 0 and math.random() < 0.15 then
		local pick = awake[math.random(1, #awake)]
		state.sleepingEnemyUids[pick.card.uid] = true
		state.sleepingEnemyTurns[pick.card.uid] = 2
		pushEvent(state, {
			kind = "Sigil",
			side = "Enemy",
			lane = pick.lane,
			sigil = "Pecado da Preguiça",
			text = `{card.name} adormeceu {pick.card.name} por 2 turnos!`,
		})
	end
end

local function tryTriggerGreedMidas(state: CombatState, side: "Player" | "Enemy", _lane: number, card: CardInstance)
	if side ~= "Player" or not SigilSystem.HasSigil(card, "Pecado da Avareza") then
		return
	end
	local unmarked: { { lane: number, card: CardInstance } } = {}
	for el = 1, LANE_COUNT do
		local ec = state.enemyLanes[el]
		if ec and not SigilSystem.HasSigil(ec, "Toque de Midas") then
			table.insert(unmarked, { lane = el, card = ec })
		end
	end
	if #unmarked > 0 and math.random() < 0.25 then
		local pick = unmarked[math.random(1, #unmarked)]
		table.insert(pick.card.sigils, "Toque de Midas")
		pushEvent(state, {
			kind = "Sigil",
			side = "Enemy",
			lane = pick.lane,
			sigil = "Toque de Midas",
			text = `Toque de Midas marcou {pick.card.name} (+25 Ouro ao morrer)!`,
		})
	end
end

local function applyTurnStartBoardSigils(state: CombatState, side: "Player" | "Enemy")
	local ownLanes = if side == "Player" then state.playerLanes else state.enemyLanes
	local oppLanes = if side == "Player" then state.enemyLanes else state.playerLanes

	for lane = 1, LANE_COUNT do
		local card = ownLanes[lane]
		if card then
			-- Toupeira-da-mina emerges at the start of its owner's turn
			if state.burrowedUids[card.uid] then
				state.burrowedUids[card.uid] = nil
				pushEvent(state, {
					kind = "Sigil",
					side = side,
					lane = lane,
					sigil = "Cavar",
					text = `{card.name} emergiu do subsolo!`,
				})
			end
			-- Tatu-bola 25% chance to raise Safety Shield
			tryRollSafetyShield(state, side, lane, card)
			if side == "Player" then
				tryTriggerSlothSin(state, "Player", lane, card)
				tryTriggerGreedMidas(state, "Player", lane, card)
			end

			-- Track board survival turns for Evolução (2 turns on board -> +1 ATK, +2 HP once) and Ganância (+1 ATK/turn up to +6)
			state.boardTurns[card.uid] = (state.boardTurns[card.uid] or 0) + 1
			if SigilSystem.HasSigil(card, "Ganância") then
				local curBonus = state.greedGrowthStacks[card.uid] or 0
				if curBonus < 6 then
					state.greedGrowthStacks[card.uid] = curBonus + 1
					card.attack += 1
					pushEvent(state, {
						kind = "Sigil",
						side = side,
						lane = lane,
						sigil = "Ganância",
						amount = curBonus + 1,
						text = `{card.name} acumulou +1⚔ pela Ganância ({curBonus + 1}/6)!`,
					})
				end
			end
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

			-- Starvation (Fome): grows +1 attack each turn it stays on the board
			if side == "Enemy" and card.definitionId == "Starvation" then
				card.attack += 1
				pushEvent(state, {
					kind = "Sigil",
					side = "Enemy",
					lane = lane,
					sigil = "Fome",
					text = `A Fome cresceu (+1⚔)!`,
				})
			end

			-- Arranhão bleeding tick: -1 HP per turn until death or combat end
			if state.bleedingUids[card.uid] and ownLanes[lane] == card then
				if state.shieldedUids[card.uid] then
					state.shieldedUids[card.uid] = nil
					pushEvent(state, {
						kind = "Sigil",
						side = side,
						lane = lane,
						sigil = "Segurança",
						text = `Escudo de {card.name} absorveu o sangramento!`,
					})
				else
					card.currentHealth -= 1
					pushEvent(state, {
						kind = "Damage",
						side = side,
						lane = lane,
						amount = 1,
						remainingHealth = math.max(0, card.currentHealth),
						text = `{card.name} perdeu 1♥ por sangramento!`,
					})
					if card.currentHealth <= 0 then
						handleDeath(state, side, lane, 1)
						if checkVictoryOrDefeat(state) then
							return
						end
					end
				end
			end
		end
	end
end

local function applyBossTurnMechanics(state: CombatState)
	if not state.isBoss or not state.bossSinId then
		return
	end

	local sin = state.bossSinId

	if sin == "Sloth" then
		-- Decrement remaining sleep turns after each full turn cycle (2-turn mass sleep triggers only once on Phase 1 -> 2 transition)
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
		return
	end

	table.clear(state.sleepingPlayerUids)
	table.clear(state.sleepingPlayerTurns)

	if sin == "Gluttony" then
		-- Phase 1 & ongoing Feast: Boss devours one of its own board cards to transfer ATK/HP to another ally OR pull scale
		local mealLane: number? = nil
		local mealCard: CardInstance? = nil
		local allyCount = 0
		for l = 1, LANE_COUNT do
			local ec = state.enemyLanes[l]
			if ec and ec.definitionId ~= "Starvation" then
				allyCount += 1
				if not mealCard or ec.currentHealth < mealCard.currentHealth then
					mealCard = ec
					mealLane = l
				end
			end
		end

		if mealCard and mealLane and (allyCount >= 2 or mealCard.currentHealth <= 2) then
			state.enemyLanes[mealLane] = nil
			state.bleedingUids[mealCard.uid] = nil
			state.gluttonyReserveBones += 1

			local bestAllyLane: number? = nil
			local bestAlly: CardInstance? = nil
			for al = 1, LANE_COUNT do
				local ally = state.enemyLanes[al]
				if ally and (not bestAlly or ally.attack > bestAlly.attack) then
					bestAlly = ally
					bestAllyLane = al
				end
			end

			if bestAlly and bestAllyLane then
				local atkGain = math.max(1, math.floor(mealCard.attack * 0.5))
				local hpGain = math.max(1, math.ceil(mealCard.currentHealth * 0.5))
				bestAlly.attack += atkGain
				bestAlly.maxHealth += hpGain
				bestAlly.currentHealth += hpGain
				pushEvent(state, {
					kind = "Sacrifice",
					side = "Enemy",
					lane = mealLane,
					text = `Gula devorou {mealCard.name} para fortalecer {bestAlly.name} (+{atkGain}⚔/+{hpGain}♥)!`,
				})
				pushEvent(state, {
					kind = "Sigil",
					side = "Enemy",
					lane = bestAllyLane,
					sigil = "Fome",
					text = `{bestAlly.name} devorou os restos (+{atkGain}⚔/+{hpGain}♥)!`,
				})
			else
				applyBalanceDamage(state, "Player", 1)
				pushEvent(state, {
					kind = "Sacrifice",
					side = "Enemy",
					lane = mealLane,
					text = `Gula devorou {mealCard.name} e puxou a balança (-1)!`,
				})
			end

			if not state.gluttonyFirstDevourSpoken then
				state.gluttonyFirstDevourSpoken = true
				pushEvent(state, {
					kind = "BossDialogue",
					side = "Enemy",
					lane = bestAllyLane or mealLane,
					text = "Ah... sentiu esse gosto? Nada se perde na minha mesa! Quando minhas criaturas tombam ou sobram, eu devoro a carne para engordar as outras — ou para puxar a balança para o meu prato.",
				})
			end
		end

		-- Phase 2: Consume bones/reserves every turn to spawn Starvation threats + punish passive stalling without direct scale damage
		if state.bossPhase >= 2 then
			state.gluttonyReserveBones += 1

			local starvationSlot: number? = nil
			local intoQueue = false
			for l = 1, LANE_COUNT do
				if state.enemyLanes[l] == nil then
					starvationSlot = l
					break
				end
			end
			if not starvationSlot then
				for l = 1, LANE_COUNT do
					if state.enemyQueue[l] == nil then
						starvationSlot = l
						intoQueue = true
						break
					end
				end
			end

			if starvationSlot then
				local starv = createStarvationCard(state)
				if intoQueue then
					state.enemyQueue[starvationSlot] = starv
					pushEvent(state, {
						kind = "Turn",
						side = "Enemy",
						lane = starvationSlot,
						text = `A Gula convocou Fome na preparação (coluna {starvationSlot})!`,
					})
				else
					state.enemyLanes[starvationSlot] = starv
					state.boardTurns[starv.uid] = 0
					pushEvent(state, {
						kind = "Play",
						side = "Enemy",
						lane = starvationSlot,
						text = `Uma ameaça de Fome rastejou para a coluna {starvationSlot}!`,
					})
				end
			end

			local playerPushedScale = (state.balance > state.gluttonyLastBalance)
			if not playerPushedScale and state.gluttonyReserveBones >= 1 then
				state.gluttonyReserveBones -= 1
				for al = 1, LANE_COUNT do
					local ec = state.enemyLanes[al]
					if ec then
						ec.attack += 1
						ec.maxHealth += 1
						ec.currentHealth += 1
						pushEvent(state, {
							kind = "Sigil",
							side = "Enemy",
							lane = al,
							sigil = "Fome",
							text = `Luta arrastada alimentou {ec.name} (+1⚔/+1♥)!`,
						})
					end
				end
			end
		end

		state.gluttonyLastBalance = state.balance
	elseif sin == "Greed" and state.bossPhase >= 2 then
		local owner = getOwnerPlayer(state)
		local deck = if owner then DeckService.GetDeckState(owner) else nil
		local curGold = if deck then deck.gold else state.currentGold
		local takenText: string? = nil

		if state.bones >= 1 then
			state.bones -= 1
			takenText = "1 Osso"
		elseif curGold >= 1 then
			if owner then
				state.currentGold = DeckService.AddGold(owner, -1)
			else
				state.currentGold -= 1
			end
			takenText = "1 Moeda"
		end

		if takenText then
			state.greedVaultPoints += 1
			pushEvent(state, {
				kind = "Sigil",
				side = "Enemy",
				sigil = "Cofre",
				amount = state.greedVaultPoints,
				text = `A Avareza confiscou {takenText} para o Cofre ({state.greedVaultPoints}/3)!`,
			})
		end

		if state.greedVaultPoints >= 3 then
			local emptyLanes: { number } = {}
			for l = 1, LANE_COUNT do
				if state.enemyLanes[l] == nil then
					table.insert(emptyLanes, l)
				end
			end
			if #emptyLanes > 0 then
				state.greedVaultPoints -= 3
				local spawnLane = emptyLanes[math.random(1, #emptyLanes)]
				local statue = createGoldStatueCard()
				state.enemyLanes[spawnLane] = statue
				state.boardTurns[statue.uid] = 0
				pushEvent(state, {
					kind = "Play",
					side = "Enemy",
					lane = spawnLane,
					text = `O Cofre abriu e invocou Estátua de Ouro (3⚔/4♥) na coluna {spawnLane}!`,
				})
				pushEvent(state, {
					kind = "Sigil",
					side = "Enemy",
					lane = spawnLane,
					sigil = "Estátua de Ouro",
					amount = state.greedVaultPoints,
					text = `Estátua de Ouro invocada pelo Cofre!`,
				})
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
	local ENVY_MIRROR_QUOTES = {
		"Lembra dessa %s que você me emprestou no espelho? Agora ela obedece apenas a mim...",
		"Que criatura familiar! Sua querida %s brilha muito melhor lutando contra você.",
		"Não me olhe assim... você mesmo deixou o reflexo de %s escapar pelo espelho d'água.",
		"Dói ver a própria %s voltar as garras contra seu dono? Que delícia de ironia.",
		"Guardei este reflexo só para este momento... diga olá à minha %s!",
	}
	for lane = 1, LANE_COUNT do
		local queued = state.enemyQueue[lane]
		if queued and state.enemyLanes[lane] == nil then
			state.enemyQueue[lane] = nil
			state.enemyLanes[lane] = queued
			state.boardTurns[queued.uid] = 0
			tryRollSafetyShield(state, "Enemy", lane, queued)
			pushEvent(state, {
				kind = "Play",
				side = "Enemy",
				lane = lane,
				text = `{queued.name} avançou para a coluna {lane}!`,
			})
			applyRivalidadeOnEnter(state, "Enemy", lane, queued)
			resolveAtrapalhaoOnPlay(state, "Enemy", lane, queued)
			applyUsurpForLane(state, "Enemy", lane)
			applyNutcrackerForLane(state, "Enemy", lane, queued)
			if state.isBoss and state.bossSinId == "Envy" and queued.permanentModifiers and table.find(queued.permanentModifiers, "EnvyMirrored") ~= nil then
				state.envyQuoteCounter += 1
				local quoteFmt = ENVY_MIRROR_QUOTES[((state.envyQuoteCounter - 1) % #ENVY_MIRROR_QUOTES) + 1]
				pushEvent(state, {
					kind = "BossDialogue",
					side = "Enemy",
					lane = lane,
					text = string.format(quoteFmt, queued.name),
				})
			end
		end
	end

	if checkVictoryOrDefeat(state) then
		return
	end

	-- 2. Active enemy lanes attack
	for lane = 1, LANE_COUNT do
		local atk = state.enemyLanes[lane]
		if atk ~= nil then
			if state.skipFirstAttackUids[atk.uid] then
				state.skipFirstAttackUids[atk.uid] = nil
				pushEvent(state, {
					kind = "Sigil",
					side = "Enemy",
					lane = lane,
					sigil = "Atraso",
					text = `{atk.name} ainda está tomando forma e não ataca neste turno.`,
				})
			elseif state.sleepingEnemyUids[atk.uid] then
				local rem = (state.sleepingEnemyTurns[atk.uid] or 1) - 1
				if rem <= 0 then
					state.sleepingEnemyTurns[atk.uid] = nil
					state.sleepingEnemyUids[atk.uid] = nil
				else
					state.sleepingEnemyTurns[atk.uid] = rem
				end
				pushEvent(state, {
					kind = "Sigil",
					side = "Enemy",
					lane = lane,
					sigil = "Pecado da Preguiça",
					text = `{atk.name} está dormindo e não atacou!`,
				})
			else
				if tickPoisonBeforeAttack(state, "Enemy", lane) then
					resolveSingleAttack(state, "Enemy", lane, 1)
				end
				if checkVictoryOrDefeat(state) then
					return
				end
			end
		end
	end

	-- Enemy Sede de Sangue check after enemy attacks
	for lane = 1, LANE_COUNT do
		local ec = state.enemyLanes[lane]
		if ec and SigilSystem.HasSigil(ec, "Sede de Sangue") then
			if state.killedThisTurnUids[ec.uid] then
				state.dryTurnsUids[ec.uid] = 0
			else
				state.dryTurnsUids[ec.uid] = (state.dryTurnsUids[ec.uid] or 0) + 1
				if state.dryTurnsUids[ec.uid] > 1 and not state.bloodthirstPenalizedUids[ec.uid] then
					state.bloodthirstPenalizedUids[ec.uid] = true
					ec.attack = math.max(0, ec.attack - 2)
					pushEvent(state, {
						kind = "Sigil",
						side = "Enemy",
						lane = lane,
						sigil = "Sede de Sangue",
						text = `{ec.name} perdeu -2⚔ por falta de abates!`,
					})
				end
			end
			state.killedThisTurnUids[ec.uid] = nil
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
		local enemyCard: CardInstance
		if state.isBoss and state.bossSinId == "Envy" then
			if state.bossPhase >= 2 then
				local maxAtk, maxHp, owners = gatherEnvyPhase2StatsAndSigilPool(state)
				local sigs: { string } = {}
				if #owners > 0 then
					local pickOwner = owners[math.random(1, #owners)]
					local stolen = table.remove(pickOwner.card.sigils, math.random(1, #pickOwner.card.sigils))
					if stolen then
						table.insert(sigs, stolen)
					end
				end
				enemyCard = createEnvyAnomalyCard(maxAtk, maxHp, sigs, math.random(1, #ENVY_AMALGAM_VARIANTS))
			elseif #state.envyMirroredQueue > 0 and (next(state.playerLanes) == nil or state.turn % 2 == 1) then
				enemyCard = table.remove(state.envyMirroredQueue, 1) :: CardInstance
			elseif next(state.playerLanes) ~= nil then
				enemyCard = createEnvyBoardMimicCard(state)
			else
				enemyCard = createEnvyBoardMimicCard(state)
			end
		else
			enemyCard = createEnemyCard(state, player)
		end
		state.enemyQueue[chosenLane] = enemyCard
		pushEvent(state, {
			kind = "Turn",
			side = "Enemy",
			lane = chosenLane,
			text = `Oponente preparou {enemyCard.name} na coluna {chosenLane}.`,
		})

		-- In Envy Phase 1, also pair the board-copied mimic with an Envy-map creature or vice versa when slots allow
		if state.isBoss and state.bossSinId == "Envy" and state.bossPhase == 1 and next(state.playerLanes) ~= nil then
			local remQueueLanes: { number } = {}
			for _, ql in emptyQueueLanes do
				if ql ~= chosenLane then
					table.insert(remQueueLanes, ql)
				end
			end
			if #remQueueLanes > 0 and (totalEnemies + 1) < cap then
				local mimicLane = remQueueLanes[math.random(1, #remQueueLanes)]
				local isMirrored = enemyCard.permanentModifiers ~= nil and table.find(enemyCard.permanentModifiers, "EnvyMirrored") ~= nil
				local extraCard = if isMirrored then createEnvyBoardMimicCard(state) else createEnemyCard(state, player)
				state.enemyQueue[mimicLane] = extraCard
				pushEvent(state, {
					kind = "Turn",
					side = "Enemy",
					lane = mimicLane,
					text = `Inveja preparou {extraCard.name} na coluna {mimicLane}.`,
				})
			end
		end
	end
end

function CombatService.StartCombat(
	player: Player,
	isBoss: boolean?,
	bossSinId: string?,
	mapIndex: number?,
	candles: number?,
	maxCandles: number?,
	isAmbush: boolean?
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

	-- Opening hand: ALWAYS 2 Squirrels + 1 Sin Capital champion + 2 random deck cards
	local sinCapitalCard: CardInstance? = nil
	local otherPool: { CardInstance } = {}
	for _, c in deck.cards do
		if DeckService.IsSinCapitalCard(c) then
			if not sinCapitalCard then
				sinCapitalCard = cloneCard(c)
			end
		elseif c.definitionId ~= "Squirrel" then
			table.insert(otherPool, cloneCard(c))
		end
	end
	if not sinCapitalCard and deck.chosenSin then
		local sinDef = CardCatalog.GetSinCapital(deck.chosenSin)
		if sinDef then
			sinCapitalCard = cloneCard({
				uid = "",
				definitionId = sinDef.id,
				name = sinDef.name,
				species = sinDef.species,
				race = sinDef.race,
				category = sinDef.category,
				illustrationId = sinDef.illustrationId,
				attack = sinDef.attack,
				maxHealth = sinDef.maxHealth,
				currentHealth = sinDef.maxHealth,
				cost = sinDef.cost,
				resourceType = sinDef.resourceType,
				sigils = sinDef.sigils,
				rarity = sinDef.rarity,
				description = sinDef.description,
				permanentModifiers = {},
				temporaryModifiers = {},
			})
		end
	end
	shuffleList(otherPool)

	local handCopy: { CardInstance } = {}
	local sqDefOpen = CardCatalog.Get("Squirrel")
	if sqDefOpen then
		for _ = 1, 2 do
			table.insert(handCopy, cloneCard({
				uid = "",
				definitionId = sqDefOpen.id,
				name = sqDefOpen.name,
				species = sqDefOpen.species,
				race = sqDefOpen.race,
				category = sqDefOpen.category,
				illustrationId = sqDefOpen.illustrationId,
				attack = sqDefOpen.attack,
				maxHealth = sqDefOpen.maxHealth,
				currentHealth = sqDefOpen.maxHealth,
				cost = sqDefOpen.cost,
				resourceType = sqDefOpen.resourceType,
				sigils = sqDefOpen.sigils,
				rarity = sqDefOpen.rarity,
				description = sqDefOpen.description,
				permanentModifiers = {},
				temporaryModifiers = {},
			}))
		end
	end
	if sinCapitalCard then
		table.insert(handCopy, sinCapitalCard)
	end

	local activeBlessings = DeckService.GetBlessings(player)
	local startBones = if table.find(activeBlessings, "BoneLordBlessing") ~= nil then 8 else 0

	-- Anti-Azar: Garantia de jogabilidade inicial nos turnos 1-2 entre as 2 cartas aleatórias
	local function isTurn12Playable(card: CardInstance): boolean
		if card.resourceType == "Free" or card.cost == 0 then
			return true
		elseif card.resourceType == "Blood" then
			return card.cost <= AntiLuckConfig.OpeningHand.MaxTurn12BloodCost
		elseif card.resourceType == "Gold" then
			return card.cost <= deck.gold
		elseif card.resourceType == "Bones" then
			return card.cost <= (startBones + AntiLuckConfig.OpeningHand.MaxTurn12BoneCost)
		end
		return false
	end

	local drawCopy: { CardInstance } = {}
	local randomHandStartIdx = #handCopy + 1
	for i, c in otherPool do
		if i <= 2 then
			table.insert(handCopy, c)
		else
			table.insert(drawCopy, c)
		end
	end

	local playableRandomCount = 0
	for idx = randomHandStartIdx, #handCopy do
		if isTurn12Playable(handCopy[idx]) then
			playableRandomCount += 1
		end
	end
	if playableRandomCount < AntiLuckConfig.OpeningHand.MinGuaranteedPlayableRandomCards and #drawCopy > 0 and #handCopy >= randomHandStartIdx then
		local swapDrawIdx: number? = nil
		for dIdx, dc in drawCopy do
			if isTurn12Playable(dc) then
				swapDrawIdx = dIdx
				break
			end
		end
		if swapDrawIdx then
			local replaceHandIdx = math.random(randomHandStartIdx, #handCopy)
			handCopy[replaceHandIdx], drawCopy[swapDrawIdx] = drawCopy[swapDrawIdx], handCopy[replaceHandIdx]
			shuffleList(drawCopy)
		end
	end

	local mirroredPool: { CardInstance } = {}
	if isBoss and bossSinId == "Envy" and deck.envyMirroredCards then
		for _, mc in deck.envyMirroredCards do
			local cCopy = cloneCard(mc)
			if not table.find(cCopy.permanentModifiers, "EnvyMirrored") then
				table.insert(cCopy.permanentModifiers, "EnvyMirrored")
			end
			table.insert(mirroredPool, cCopy)
		end
	end

	if table.find(activeBlessings, "SquirrelBlessing") ~= nil then
		local sqDef = CardCatalog.Get("Squirrel")
		if sqDef then
			for _ = 1, 2 do
				table.insert(handCopy, cloneCard({
					uid = "",
					definitionId = sqDef.id,
					name = sqDef.name,
					species = sqDef.species,
					race = sqDef.race,
					category = sqDef.category,
					illustrationId = sqDef.illustrationId,
					attack = sqDef.attack,
					maxHealth = sqDef.maxHealth,
					currentHealth = sqDef.maxHealth,
					cost = sqDef.cost,
					resourceType = sqDef.resourceType,
					sigils = sqDef.sigils,
					rarity = sqDef.rarity,
					description = sqDef.description,
					permanentModifiers = {},
					temporaryModifiers = {},
				}))
			end
		end
	end

	local startPlayerLanes: { [number]: CardInstance? } = {}
	local startBoardTurns: { [string]: number } = {}
	if table.find(activeBlessings, "GoatBloodBlessing") ~= nil then
		local goatDef = CardCatalog.Get("BlackGoat")
		if goatDef then
			local goatInst = cloneCard({
				uid = "",
				definitionId = goatDef.id,
				name = goatDef.name,
				species = goatDef.species,
				race = goatDef.race,
				category = goatDef.category,
				illustrationId = goatDef.illustrationId,
				attack = goatDef.attack,
				maxHealth = goatDef.maxHealth,
				currentHealth = goatDef.maxHealth,
				cost = goatDef.cost,
				resourceType = goatDef.resourceType,
				sigils = goatDef.sigils,
				rarity = goatDef.rarity,
				description = goatDef.description,
				permanentModifiers = {},
				temporaryModifiers = {},
			})
			startPlayerLanes[1] = goatInst
			startBoardTurns[goatInst.uid] = 0
		end
	end

	local activeAmbush = (isAmbush == true) and not isBoss
	local totemKind: ("Wolf" | "Bird" | "Bear" | "Rare")? = nil
	local totemName: string? = nil
	local totemSigil: string? = nil
	if activeAmbush then
		totemKind, totemName, totemSigil = rollAmbushTotem()
	end

	local state: CombatState = {
		turn = 1,
		phase = "Action", -- Turn 1 starts with randomized 4 cards already in hand
		balance = 0,
		blood = 0,
		catBlood = 0,
		catBloodThisTurn = 0,
		bones = startBones,
		hasDrawnThisTurn = true,
		hand = handCopy,
		drawPile = drawCopy,
		playerLanes = startPlayerLanes,
		enemyLanes = {},
		enemyQueue = {},
		enemyHealthMult = hpMult,
		enemyAttackMult = atkMult,
		difficultyId = diffId,
		mapIndex = mapIndex or 1,
		candles = candles or 2,
		maxCandles = maxCandles or 2,
		isBoss = if isBoss then true else false,
		bossSinId = if isBoss then bossSinId else nil,
		bossPhase = 1,
		isAmbush = activeAmbush,
		totemKind = totemKind,
		totemName = totemName,
		totemSigil = totemSigil,
		mapSinId = bossSinId,
		sleepingPlayerUids = {},
		sleepingPlayerTurns = {},
		sleepingEnemyUids = {},
		sleepingEnemyTurns = {},
		envyCopyPending = nil,
		exhaustedSacrificeUids = {},
		bleedingUids = {},
		poisonStacks = {},
		shieldedUids = {},
		burrowedUids = {},
		usedInstantDeathUids = {},
		usedFierceAmbushUids = {},
		scavengedUids = {},
		pendingTutorPick = false,
		killedThisTurnUids = {},
		dryTurnsUids = {},
		bloodthirstPenalizedUids = {},
		leaderHpBonus = {},
		greedGrowthStacks = {},
		investCounts = {},
		gluttonyFirstDevourSpoken = false,
		gluttonyReserveBones = 0,
		gluttonyLastBalance = 0,
		boardTurns = startBoardTurns,
		evolvedUids = {},
		envyMirroredQueue = mirroredPool,
		envyQuoteCounter = 0,
		blessings = activeBlessings,
		skipFirstAttackUids = {},
		ownerUserId = player.UserId,
		greedVaultPoints = 0,
		greedTollPending = nil,
		greedSalePending = false,
		greedSaleItems = {},
		greedSalePromptText = nil,
		rewardGranted = false,
		goldAwarded = 0,
		currentGold = deck.gold,
		drawPityMisses = 0,
		recentDrawnDefIds = {},
		events = {},
	}

	if state.isBoss and state.bossSinId == "Greed" then
		state.greedTollPending = buildGreedTollOffer(state, "TurnTax", nil, nil, nil)
	end

	-- Opening telegraphing: Easy/Medium normal fights start with 1 queued enemy so Turn 1 isn't overwhelming
	local startLane = math.random(1, LANE_COUNT)
	if state.isBoss and state.bossSinId == "Envy" then
		-- Envy Phase 1 starts with simple presence + any WaterMirror reflection queued in preparation arrows
		state.enemyLanes[startLane] = createEnvyBoardMimicCard(state)
		local prepLane = (startLane % LANE_COUNT) + 1
		if #state.envyMirroredQueue > 0 then
			state.enemyQueue[prepLane] = table.remove(state.envyMirroredQueue, 1)
		else
			state.enemyQueue[prepLane] = createEnvyBoardMimicCard(state)
		end
	elseif state.isBoss or ((state.difficultyId == "Hard" or state.difficultyId == "Insane") and state.totemKind ~= "Bear") then
		local firstEnemy = createEnemyCard(state, player)
		state.enemyLanes[startLane] = firstEnemy
		tryRollSafetyShield(state, "Enemy", startLane, firstEnemy)
		local prepLane = (startLane % LANE_COUNT) + 1
		state.enemyQueue[prepLane] = createEnemyCard(state, player)
	else
		state.enemyQueue[startLane] = createEnemyCard(state, player)
	end
	pushEvent(state, {
		kind = "Turn",
		side = "Enemy",
		lane = startLane,
		text = if state.isAmbush and state.totemName and state.totemSigil
			then `⚠ EMBOSCADA! {state.totemName} concedeu o selo "{state.totemSigil}" aos inimigos!`
			else "O combate começou!",
	})

	_combats[player.UserId] = state
	return true, buildSnapshot(state)
end

function CombatService.DrawCard(player: Player, source: any, chosenCardUid: any): (boolean, CombatSnapshot | string)
	local state = _combats[player.UserId]
	if not state then
		return false, "Nenhum combate ativo."
	end
	state.events = {}

	if source == "Tutor" then
		if not state.pendingTutorPick then
			return false, "Nenhuma busca de carta pendente."
		end
		state.pendingTutorPick = false
		if #state.drawPile == 0 then
			return true, buildSnapshot(state)
		end
		local pickIdx = 1
		if type(chosenCardUid) == "string" then
			for i, c in state.drawPile do
				if c.uid == chosenCardUid then
					pickIdx = i
					break
				end
			end
		end
		local drawn = table.remove(state.drawPile, pickIdx) :: CardInstance
		table.insert(state.hand, drawn)
		pushEvent(state, {
			kind = "Turn",
			side = "Player",
			text = `{drawn.name} adicionada à mão (Vasculhar).`,
		})
		return true, buildSnapshot(state)
	end

	if state.greedTollPending or state.greedSalePending or state.envyCopyPending then
		return false, if state.envyCopyPending then "Responda à Inveja antes de continuar." else "Responda à Avareza antes de continuar."
	end
	if state.phase ~= "Draw" or state.hasDrawnThisTurn then
		return false, "Compra indisponível neste momento."
	end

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
		local pickIdx = 1
		local explicitTutor = table.find(state.blessings, "TricksterBlessing") ~= nil and type(chosenCardUid) == "string"
		local function isLowCostOrPlayableDraw(c: CardInstance): boolean
			if c.resourceType == "Free" or c.cost == 0 then
				return true
			elseif c.resourceType == "Blood" then
				return c.cost <= AntiLuckConfig.CombatDraw.LowCostMaxBlood
			elseif c.resourceType == "Gold" then
				return c.cost <= state.currentGold
			elseif c.resourceType == "Bones" then
				return c.cost <= (state.bones + AntiLuckConfig.CombatDraw.LowCostMaxBonesBuffer)
			end
			return false
		end
		local function hasSynergyWithHandOrBoard(c: CardInstance): boolean
			local activeRaces: { [string]: boolean } = {}
			local needsBones = false
			local needsHeavyBlood = false
			local hasAllies = false
			for _, hc in state.hand do
				if hc.race and hc.race ~= "Sacrifício" then activeRaces[hc.race] = true end
				if hc.resourceType == "Bones" then needsBones = true end
				if hc.resourceType == "Blood" and hc.cost >= 2 then needsHeavyBlood = true end
			end
			for l = 1, LANE_COUNT do
				local pc = state.playerLanes[l]
				if pc then
					hasAllies = true
					if pc.race and pc.race ~= "Sacrifício" then activeRaces[pc.race] = true end
				end
			end
			if c.race and activeRaces[c.race] then return true end
			if needsBones and (SigilSystem.HasSigil(c, "Quebra Ossos") or SigilSystem.HasSigil(c, "Mutilador de Ossos") or SigilSystem.HasSigil(c, "Banquete") or SigilSystem.HasSigil(c, "Sacrifício")) then
				return true
			end
			if needsHeavyBlood and (SigilSystem.HasSigil(c, "Sacrifício Digno") or SigilSystem.HasSigil(c, "Sacrifício Infinito")) then
				return true
			end
			if hasAllies and (SigilSystem.HasSigil(c, "Coragem") or SigilSystem.HasSigil(c, "Líder")) then
				return true
			end
			return false
		end

		if explicitTutor then
			for i, c in state.drawPile do
				if c.uid == chosenCardUid then
					pickIdx = i
					break
				end
			end
		elseif #state.drawPile > 1 then
			-- Anti-Azar: Pity ponderado + controle de repetição
			local distinctDefs: { [string]: boolean } = {}
			local distinctCount = 0
			for _, dc in state.drawPile do
				if not distinctDefs[dc.definitionId] then
					distinctDefs[dc.definitionId] = true
					distinctCount += 1
				end
			end
			local pityActive = state.drawPityMisses >= AntiLuckConfig.CombatDraw.PityThreshold
			local weights: { number } = {}
			local totalW = 0
			for i, dc in state.drawPile do
				local w = 1.0
				if distinctCount > 1 and table.find(state.recentDrawnDefIds, dc.definitionId) ~= nil then
					w *= AntiLuckConfig.CombatDraw.RepeatPenaltyMultiplier
				end
				if pityActive then
					if isLowCostOrPlayableDraw(dc) then
						w *= AntiLuckConfig.CombatDraw.PlayableWeightBoost
					end
					if hasSynergyWithHandOrBoard(dc) then
						w *= AntiLuckConfig.CombatDraw.SynergyWeightBoost
					end
				end
				weights[i] = w
				totalW += w
			end
			local roll = math.random() * totalW
			local acc = 0
			for i, w in weights do
				acc += w
				if roll <= acc then
					pickIdx = i
					break
				end
			end
		end
		local drawn = table.remove(state.drawPile, pickIdx) :: CardInstance
		table.insert(state.hand, drawn)
		if isLowCostOrPlayableDraw(drawn) or hasSynergyWithHandOrBoard(drawn) then
			state.drawPityMisses = 0
		else
			state.drawPityMisses += 1
		end
		table.insert(state.recentDrawnDefIds, drawn.definitionId)
		while #state.recentDrawnDefIds > AntiLuckConfig.CombatDraw.RecentRepeatWindow do
			table.remove(state.recentDrawnDefIds, 1)
		end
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
	if state.isBoss and state.bossSinId == "Greed" and state.bossPhase == 1 then
		state.greedTollPending = buildGreedTollOffer(state, "TurnTax", nil, nil, nil)
	end
	return true, buildSnapshot(state)
end

function CombatService.SacrificeLane(player: Player, laneRaw: any): (boolean, CombatSnapshot | string)
	local state = _combats[player.UserId]
	if not state then
		return false, "Nenhum combate ativo."
	end
	if state.greedTollPending or state.greedSalePending or state.envyCopyPending then
		return false, if state.envyCopyPending then "Responda à Inveja antes de continuar." else "Responda à Avareza antes de continuar."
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
	if card.definitionId == "GoldBoulder" then
		return false, "Pedra de Ouro não pode ser sacrificada."
	end
	if state.exhaustedSacrificeUids[card.uid] then
		return false, `{card.name} já forneceu 1 de Sangue neste turno. Aguarde o próximo turno.`
	end

	state.events = {}
	local bloodGain = if SigilSystem.HasSigil(card, "Sacrifício Digno") then 3 else 1
	local immortalSacrifice = SigilSystem.HasSigil(card, "Sacrifício Infinito")

	if immortalSacrifice then
		-- Strict anti-farming lock: max 1 restricted Cat Blood per turn across ALL Black Cats combined
		if state.catBloodThisTurn >= 1 or state.catBlood >= 1 then
			return false, "Limite do Gato Preto atingido: máximo 1 de Sangue reservado por turno (sem acúmulo)."
		end
		state.exhaustedSacrificeUids[card.uid] = true
		state.catBloodThisTurn = 1
		state.catBlood = 1 -- NEVER mixed into state.blood so it cannot stack or pay 2+ costs alone
		pushEvent(state, {
			kind = "Sacrifice",
			side = "Player",
			lane = lane,
			amount = 1,
			sigil = "Sacrifício Infinito",
			text = `{card.name} resistiu ao sacrifício (+1 Sangue reservado • máx 1/turno).`,
		})
	else
		local feastBonus = SigilSystem.CountSigil(card, "Banquete")
		state.blood += bloodGain
		if feastBonus > 0 then
			state.bones += feastBonus
			pushEvent(state, {
				kind = "Sigil",
				side = "Player",
				lane = lane,
				sigil = "Banquete",
				amount = feastBonus,
				text = `{card.name} ativou Banquete (+{feastBonus} Osso extra ao ser sacrificada)!`,
			})
		end
		pushEvent(state, {
			kind = "Sacrifice",
			side = "Player",
			lane = lane,
			amount = bloodGain,
			sigil = if bloodGain > 1 then "Sacrifício Digno" else nil,
			text = `{card.name} sacrificado (+{bloodGain} Sangue, +{1 + feastBonus} Osso(s)).`,
		})
		handleDeath(state, "Player", lane, 1)
		checkVictoryOrDefeat(state)
	end

	return true, buildSnapshot(state)
end

local function executeCardPlay(state: CombatState, player: Player, handIndex: number, card: CardInstance, lane: number)
	local effectiveCost = getEffectiveCardCost(state, card)
	if card.resourceType == "Blood" then
		local normalUsed = math.min(state.blood, card.cost)
		local catUsed = math.min(state.catBlood, card.cost - normalUsed)
		state.blood -= normalUsed
		state.catBlood -= catUsed
	elseif card.resourceType == "Bones" then
		state.bones -= effectiveCost
	elseif card.resourceType == "Gold" then
		state.currentGold = DeckService.AddGold(player, -effectiveCost)
	end

	table.remove(state.hand, handIndex)
	DeckService.RecordCardUsed(player, card.sourceUid or card.uid)
	state.playerLanes[lane] = card
	state.boardTurns[card.uid] = 0

	pushEvent(state, {
		kind = "Play",
		side = "Player",
		lane = lane,
		text = `{card.name} entrou na coluna {lane}.`,
	})
	applyRivalidadeOnEnter(state, "Player", lane, card)
	syncLeaderHealthAuras(state)
	tryRollSafetyShield(state, "Player", lane, card)
	tryTriggerSlothSin(state, "Player", lane, card)
	tryTriggerGreedMidas(state, "Player", lane, card)

	-- Pecado da Inveja: resolves ? / ? to opposing enemy's ATK/HP and optionally prompts to copy its sigils
	if SigilSystem.HasSigil(card, "Pecado da Inveja") then
		if not table.find(card.permanentModifiers, "EnvyResolved") then
			table.insert(card.permanentModifiers, "EnvyResolved")
		end
		local opp = state.enemyLanes[lane]
		if opp then
			local copiedAtk = math.max(0, opp.attack)
			local copiedHp = math.max(1, opp.currentHealth)
			card.attack = copiedAtk
			card.maxHealth = copiedHp
			card.currentHealth = copiedHp

			local copySigils: { string } = {}
			for _, s in opp.sigils do
				if s ~= "Pecado da Inveja" and not table.find(card.sigils, s) and not table.find(copySigils, s) then
					table.insert(copySigils, s)
				end
			end
			if #copySigils > 0 then
				state.envyCopyPending = {
					lane = lane,
					cardUid = card.uid,
					cardName = card.name,
					targetName = opp.name,
					sigils = copySigils,
				}
			end
			pushEvent(state, {
				kind = "Sigil",
				side = "Player",
				lane = lane,
				sigil = "Pecado da Inveja",
				text = `{card.name} assumiu a forma de {opp.name} ({copiedAtk}⚔ / {copiedHp}♥)!`,
			})
		else
			card.attack = 1
			card.maxHealth = 1
			card.currentHealth = 1
			pushEvent(state, {
				kind = "Sigil",
				side = "Player",
				lane = lane,
				sigil = "Pecado da Inveja",
				text = `{card.name} não encontrou alvo à frente e manifestou-se com 1⚔ / 1♥.`,
			})
		end
	end

	-- Acumular (Rato-do-tesouro): +1 bone immediately when entering play
	local hoardCount = SigilSystem.CountSigil(card, "Acumular")
	if hoardCount > 0 then
		state.bones += hoardCount
		pushEvent(state, {
			kind = "Sigil",
			side = "Player",
			lane = lane,
			sigil = "Acumular",
			amount = hoardCount,
			text = `{card.name} acumulou +{hoardCount} Osso imediatamente!`,
		})
	end

	-- Vasculhar (Pega-rabuda): pick any card from draw pile once on enter
	if SigilSystem.HasSigil(card, "Vasculhar") and not state.scavengedUids[card.uid] then
		state.scavengedUids[card.uid] = true
		if #state.drawPile > 0 then
			state.pendingTutorPick = true
			pushEvent(state, {
				kind = "Sigil",
				side = "Player",
				lane = lane,
				sigil = "Vasculhar",
				text = `{card.name} permite escolher uma carta do monte!`,
			})
		end
	end

	-- Selo Cópia (Fecundity): puts a copy into hand without the Cópia sigil (does not alter permanent deck)
	if SigilSystem.HasSigil(card, "Cópia") then
		local handCopy = cloneCard(card)
		for idx = #handCopy.sigils, 1, -1 do
			if handCopy.sigils[idx] == "Cópia" then
				table.remove(handCopy.sigils, idx)
			end
		end
		table.insert(state.hand, handCopy)
		pushEvent(state, {
			kind = "Sigil",
			side = "Player",
			lane = lane,
			sigil = "Cópia",
			text = `{card.name} gerou uma cópia na sua mão (sem Cópia)!`,
		})
	end

	resolveAtrapalhaoOnPlay(state, "Player", lane, card)
	applyUsurpForLane(state, "Player", lane)
	if state.playerLanes[lane] == card then
		applyNutcrackerForLane(state, "Player", lane, card)
	end

	if checkVictoryOrDefeat(state) then
		grantVictoryRewardsIfNeeded(state, player)
	end
end

function CombatService.PlayCard(player: Player, cardUid: any, laneRaw: any): (boolean, CombatSnapshot | string)
	local state = _combats[player.UserId]
	if not state then
		return false, "Nenhum combate ativo."
	end
	if state.greedTollPending or state.greedSalePending or state.envyCopyPending then
		return false, if state.envyCopyPending then "Responda à Inveja antes de jogar." else "Responda à Avareza antes de jogar."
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

	-- Strict server-side resource validation (with Sapo-cofre Custo-Benefício bone discount)
	local effectiveCost = getEffectiveCardCost(state, card)
	if card.resourceType == "Blood" then
		local totalBlood = state.blood + state.catBlood
		local maxCatContribution = math.min(1, state.catBlood)
		local requiredRealBlood = math.max(0, card.cost - maxCatContribution)
		if totalBlood < card.cost or state.blood < requiredRealBlood then
			if state.catBlood > 0 and card.cost >= 2 then
				return false, `O Gato Preto só alivia 1 de Sangue! Para custo {card.cost}, sacrifique mais {card.cost - 1 - state.blood} criatura(s) real(is).`
			end
			return false, `Sangue insuficiente (precisa {card.cost}, tem {totalBlood}).`
		end
	elseif card.resourceType == "Bones" then
		if state.bones < effectiveCost then
			return false, `Ossos insuficientes (precisa {effectiveCost}, tem {state.bones}).`
		end
	elseif card.resourceType == "Gold" then
		if state.currentGold < effectiveCost then
			return false, `Ouro insuficiente (precisa {effectiveCost}, tem {state.currentGold}).`
		end
	end

	state.events = {}
	if state.isBoss and state.bossSinId == "Greed" and state.bossPhase == 1 and card.resourceType == "Blood" and card.cost >= 2 then
		state.greedTollPending = buildGreedTollOffer(state, "BloodCard", card.name, card.uid, lane)
		pushEvent(state, {
			kind = "Turn",
			side = "Enemy",
			text = `A Avareza exige 5 moedas ou 2 Ossos para invocar {card.name}!`,
		})
		return true, buildSnapshot(state)
	end

	executeCardPlay(state, player, handIndex, card, lane)
	return true, buildSnapshot(state)
end

function CombatService.HandleBossAction(player: Player, payload: any): (boolean, CombatSnapshot | string, { [string]: any }?)
	local state = _combats[player.UserId]
	if not state then
		return false, "Nenhum combate ativo."
	end
	if type(payload) ~= "table" or type(payload.action) ~= "string" then
		return false, "Ação inválida."
	end
	state.events = {}

	local action = payload.action
	if action == "ResolveGreedToll" then
		local toll = state.greedTollPending
		if not toll then
			return false, "Nenhuma cobrança ativa."
		end
		local choice = tostring(payload.choice or "Refuse")
		local paid = false
		if choice == "Gold" then
			local deck = DeckService.GetDeckState(player)
			if not deck or deck.gold < toll.goldCost then
				return false, "Ouro insuficiente para o tributo."
			end
			state.currentGold = DeckService.AddGold(player, -toll.goldCost)
			paid = true
			pushEvent(state, {
				kind = "Turn",
				side = "Player",
				text = `Pagou {toll.goldCost} moedas de ouro à Avareza.`,
			})
		elseif choice == "Bones" then
			if state.bones < toll.boneCost then
				return false, "Ossos insuficientes para o tributo."
			end
			state.bones -= toll.boneCost
			paid = true
			pushEvent(state, {
				kind = "Turn",
				side = "Player",
				text = `Pagou {toll.boneCost} Ossos à Avareza.`,
			})
		elseif choice == "Refuse" then
			paid = false
		else
			return false, "Escolha inválida."
		end

		state.greedTollPending = nil

		if not paid then
			-- Anti-Azar: nunca bloquear o último espaço livre do jogador com Pedra de Ouro
			local openLaneCount = 0
			for l = 1, LANE_COUNT do
				if state.playerLanes[l] == nil then
					openLaneCount += 1
				end
			end
			if openLaneCount - 1 < AntiLuckConfig.Protection.MinOpenPlayerLanesAfterObstacle then
				pushEvent(state, {
					kind = "Turn",
					side = "Player",
					text = "A Avareza poupou seu último espaço livre para evitar bloqueio total.",
				})
			else
				-- Place Pedra de Ouro (0/5, +10 gold when broken) blocking an empty player lane
				local blockLane: number? = nil
				for l = 1, LANE_COUNT do
					if l ~= toll.lane and state.playerLanes[l] == nil then
						blockLane = l
						break
					end
				end
				if not blockLane and toll.lane and state.playerLanes[toll.lane] == nil then
					blockLane = toll.lane
				end
				if blockLane then
					local boulder = createGoldBoulderCard()
					state.playerLanes[blockLane] = boulder
					state.boardTurns[boulder.uid] = 0
					pushEvent(state, {
						kind = "Play",
						side = "Player",
						lane = blockLane,
						text = `A Avareza bloqueou a coluna {blockLane} com Pedra de Ouro (0⚔/5♥)!`,
					})
				end
			end
		end

		if toll.reason == "BloodCard" and toll.cardUid and toll.lane then
			local lane = toll.lane
			if state.playerLanes[lane] == nil then
				for i, c in state.hand do
					if c.uid == toll.cardUid then
						local effCost = getEffectiveCardCost(state, c)
						local canAfford = if c.resourceType == "Blood" then (state.blood >= c.cost) elseif c.resourceType == "Bones" then (state.bones >= effCost) else true
						if canAfford then
							executeCardPlay(state, player, i, c, lane)
						end
						break
					end
				end
			else
				pushEvent(state, {
					kind = "Turn",
					side = "Player",
					text = "A Pedra de Ouro bloqueou o espaço da invocação!",
				})
			end
		end

		return true, buildSnapshot(state)
	elseif action == "RefuseGreedSale" then
		state.greedSalePending = false
		state.greedSaleItems = {}
		pushEvent(state, {
			kind = "Turn",
			side = "Player",
			text = "Proposta recusada. Compre uma carta para iniciar a Fase 2!",
		})
		return true, buildSnapshot(state)
	elseif action == "SellGreedCard" then
		if not state.greedSalePending then
			return false, "Nenhuma proposta de venda ativa."
		end
		local targetUid = tostring(payload.uid or "")
		local soldItem: GameTypes.GreedSaleItem? = nil
		for _, item in state.greedSaleItems do
			if item.uid == targetUid then
				soldItem = item
				break
			end
		end
		if not soldItem then
			return false, "Carta não disponível para venda."
		end

		-- Check at least 1 card remains in deck
		local deck = DeckService.GetDeckState(player)
		if deck and #deck.cards <= 1 then
			return false, "Você precisa manter ao menos 1 carta no baralho."
		end

		DeckService.RemoveCard(player, soldItem.uid)
		-- Also remove from active combat hand / drawPile / board if present
		for idx = #state.hand, 1, -1 do
			local hc = state.hand[idx]
			if (hc.sourceUid or hc.uid) == soldItem.uid then
				table.remove(state.hand, idx)
				break
			end
		end
		for idx = #state.drawPile, 1, -1 do
			local dc = state.drawPile[idx]
			if (dc.sourceUid or dc.uid) == soldItem.uid then
				table.remove(state.drawPile, idx)
				break
			end
		end
		for l = 1, LANE_COUNT do
			local pc = state.playerLanes[l]
			if pc and (pc.sourceUid or pc.uid) == soldItem.uid then
				state.playerLanes[l] = nil
				break
			end
		end

		state.currentGold = DeckService.AddGold(player, soldItem.price)
		state.greedSalePending = false
		state.greedSaleItems = {}
		pushEvent(state, {
			kind = "Turn",
			side = "Player",
			amount = soldItem.price,
			text = `Você vendeu {soldItem.card.name} por +{soldItem.price} moedas de ouro!`,
		})
		return true, buildSnapshot(state), {
			soldCard = soldItem.card,
			soldPrice = soldItem.price,
		}
	elseif action == "ResolveEnvyCopy" then
		local offer = state.envyCopyPending
		if not offer then
			return false, "Nenhuma cópia da Inveja pendente."
		end
		state.envyCopyPending = nil
		if payload.accept == true then
			local card = state.playerLanes[offer.lane]
			if card and card.uid == offer.cardUid then
				for _, s in offer.sigils do
					if not table.find(card.sigils, s) then
						table.insert(card.sigils, s)
					end
				end
				applyRivalidadeOnEnter(state, "Player", offer.lane, card)
				applyUsurpForLane(state, "Player", offer.lane)
				applyNutcrackerForLane(state, "Player", offer.lane, card)
				syncLeaderHealthAuras(state)
				tryRollSafetyShield(state, "Player", offer.lane, card)
				pushEvent(state, {
					kind = "Sigil",
					side = "Player",
					lane = offer.lane,
					sigil = "Pecado da Inveja",
					text = `{card.name} copiou o(s) selo(s) de {offer.targetName}: {table.concat(offer.sigils, ", ")}!`,
				})
			end
		else
			pushEvent(state, {
				kind = "Sigil",
				side = "Player",
				lane = offer.lane,
				sigil = "Pecado da Inveja",
				text = `A Inveja recusou copiar o selo de {offer.targetName}.`,
			})
		end
		return true, buildSnapshot(state)
	elseif action == "InvestDesertFennec" then
		if state.phase ~= "Action" or state.greedTollPending or state.greedSalePending or state.envyCopyPending then
			return false, "Só é possível investir antes de iniciar o combate."
		end
		local lane = tonumber(payload.lane)
		if not lane or lane ~= math.floor(lane) or lane < 1 or lane > LANE_COUNT then
			return false, "Coluna inválida."
		end
		local card = state.playerLanes[lane]
		if not card or not SigilSystem.HasSigil(card, "Investimento") then
			return false, "Carta com Investimento não encontrada nessa coluna."
		end
		local times = state.investCounts[card.uid] or 0
		local cost = 5 * (times + 1)
		if state.currentGold < cost then
			return false, `Ouro insuficiente (precisa de {cost} moedas).`
		end
		state.currentGold = DeckService.AddGold(player, -cost)
		state.investCounts[card.uid] = times + 1
		card.attack += 1
		pushEvent(state, {
			kind = "Sigil",
			side = "Player",
			lane = lane,
			sigil = "Investimento",
			amount = cost,
			text = `{card.name} recebeu +1⚔ por {cost} moedas!`,
		})
		return true, buildSnapshot(state)
	end

	return false, "Ação desconhecida."
end

function CombatService.EndTurn(player: Player): (boolean, CombatSnapshot | string)
	local state = _combats[player.UserId]
	if not state then
		return false, "Nenhum combate ativo."
	end
	if state.greedTollPending or state.greedSalePending or state.envyCopyPending then
		return false, if state.envyCopyPending then "Responda à Inveja antes de passar o turno." else "Responda à Avareza antes de passar o turno."
	end
	if state.phase ~= "Action" then
		return false, "Não é possível encerrar o turno agora."
	end

	state.events = {}
	state.pendingTutorPick = false
	state.phase = "Resolving"
	state.blood = 0 -- Unused blood dissipates at end of turn
	state.catBlood = 0

	-- Sloth: 10% chance per turn in Phase 1 (and ongoing) that an awake attacking player card falls asleep before attacking
	if state.isBoss and state.bossSinId == "Sloth" then
		local awakeAttackers: { { lane: number, card: CardInstance } } = {}
		for lane = 1, LANE_COUNT do
			local pc = state.playerLanes[lane]
			if pc and not state.sleepingPlayerUids[pc.uid] and getEffectiveAttack(state, "Player", lane) > 0 then
				table.insert(awakeAttackers, { lane = lane, card = pc })
			end
		end
		if #awakeAttackers > 0 and math.random() < 0.10 then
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

	-- Player lanes attack 1 -> 4 (stop immediately if Boss loses 1st life and transitions to Phase 2)
	local phaseBeforePlayerAttack = state.bossPhase
	for lane = 1, LANE_COUNT do
		if state.playerLanes[lane] ~= nil then
			if tickPoisonBeforeAttack(state, "Player", lane) then
				resolveSingleAttack(state, "Player", lane, 1)
			end
			if checkVictoryOrDefeat(state) then
				grantVictoryRewardsIfNeeded(state, player)
				return true, buildSnapshot(state)
			end
			if state.bossPhase ~= phaseBeforePlayerAttack then
				table.clear(state.killedThisTurnUids)
				pushEvent(state, {
					kind = "Turn",
					side = "Player",
					text = "Fase 2 do Chefe! Os turnos foram reiniciados — comece comprando.",
				})
				return true, buildSnapshot(state)
			end
		end
	end

	-- Quebra Ossos (+1 Bone) & Mutilador de Ossos (+3 Bones) & Sede de Sangue check at end of turn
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
			local bm = SigilSystem.CountSigil(pCard, "Mutilador de Ossos")
			if bm > 0 then
				local gain = bm * 3
				state.bones += gain
				pushEvent(state, {
					kind = "Sigil",
					side = "Player",
					lane = lane,
					sigil = "Mutilador de Ossos",
					amount = gain,
					text = `{pCard.name} gerou +{gain} Ossos (Mutilador de Ossos)!`,
				})
			end
			local incomeStacks = SigilSystem.CountSigil(pCard, "Renda")
			if incomeStacks > 0 then
				state.currentGold = DeckService.AddGold(player, incomeStacks)
				pushEvent(state, {
					kind = "Sigil",
					side = "Player",
					lane = lane,
					sigil = "Renda",
					amount = incomeStacks,
					text = `{pCard.name} gerou +{incomeStacks} moeda(s) (Renda)!`,
				})
			end
			local scavCount = SigilSystem.CountSigil(pCard, "Vasculhador")
			if scavCount > 0 and state.currentGold > 0 then
				local pctGain = math.max(1, math.floor(state.currentGold * 0.05 * scavCount))
				state.currentGold = DeckService.AddGold(player, pctGain)
				pushEvent(state, {
					kind = "Sigil",
					side = "Player",
					lane = lane,
					sigil = "Vasculhador",
					amount = pctGain,
					text = `{pCard.name} rendeu +5% (+{pctGain}🪙 Vasculhador)!`,
				})
			end
			if SigilSystem.HasSigil(pCard, "Sede de Sangue") then
				if state.killedThisTurnUids[pCard.uid] then
					state.dryTurnsUids[pCard.uid] = 0
				else
					state.dryTurnsUids[pCard.uid] = (state.dryTurnsUids[pCard.uid] or 0) + 1
					if state.dryTurnsUids[pCard.uid] > 1 and not state.bloodthirstPenalizedUids[pCard.uid] then
						state.bloodthirstPenalizedUids[pCard.uid] = true
						pCard.attack = math.max(0, pCard.attack - 2)
						pushEvent(state, {
							kind = "Sigil",
							side = "Player",
							lane = lane,
							sigil = "Sede de Sangue",
							text = `{pCard.name} ficou sem abates e perdeu -2 de ataque!`,
						})
					end
				end
				state.killedThisTurnUids[pCard.uid] = nil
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
	state.catBlood = 0
	state.catBloodThisTurn = 0
	table.clear(state.exhaustedSacrificeUids)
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
	if state.isBoss then
		state.bossPhase = 2
	end
	state.balance = WIN_BALANCE
	state.events = {}
	if checkVictoryOrDefeat(state) then
		grantVictoryRewardsIfNeeded(state, player)
	end
	return true, buildSnapshot(state)
end

function CombatService.AdminTriggerBossPhase2(player: Player): (boolean, CombatSnapshot | string)
	local state = _combats[player.UserId]
	if not state then
		return false, "Nenhum combate ativo."
	end
	if not state.isBoss then
		return false, "Apenas disponível em luta de chefe."
	end
	if state.bossPhase >= 2 then
		return false, "Chefe já está na Fase 2."
	end
	state.balance = WIN_BALANCE
	state.events = {}
	checkVictoryOrDefeat(state)
	return true, buildSnapshot(state)
end

return CombatService
