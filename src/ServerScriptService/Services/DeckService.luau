--!strict

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AntiLuckConfig = require(ReplicatedStorage.Shared.Configs.AntiLuckConfig)
local CardCatalog = require(ReplicatedStorage.Shared.Configs.CardCatalog)
local IllustrationCatalog = require(ReplicatedStorage.Shared.Configs.IllustrationCatalog)
local MapConfig = require(ReplicatedStorage.Shared.Configs.MapConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type CardDefinition = GameTypes.CardDefinition
type CardInstance = GameTypes.CardInstance

export type PlayerDeckState = {
	cards: { CardInstance },
	hand: { CardInstance },
	drawPile: { CardInstance },
	gold: number,
	trophyCards: { CardInstance },
	envyMirroredCards: { CardInstance },
	cardUsageCount: { [string]: number },
	blessings: { GameTypes.BlessingId },
	starterConfirmed: boolean,
}

local DeckService = {}

local STARTER_CARD_COUNT = 3
local TOTAL_BUILD_POINTS = 10
local ATTACK_POINT_COST = 2
local HEALTH_POINT_COST = 1
local MIN_BLOOD_COST = 0
local MAX_BLOOD_COST = 4

local function getBloodPointDelta(bloodCost: number): number
	if bloodCost == 0 then
		return 2 -- Free card costs 2 build points
	elseif bloodCost >= 1 then
		return -(bloodCost - 1) -- Each blood above 1 grants +1 build point
	end
	return 0
end

local _offeredIllustrations: { [number]: { [string]: boolean } } = {}
local _playerDecks: { [number]: PlayerDeckState } = {}
local _startingBoon: { [number]: { cards: { CardInstance }, confirmed: boolean } } = {}
local _sinStarterPack: { [number]: { sinId: string, cards: { CardInstance }, confirmed: boolean } } = {}

local function createCardInstanceFromDef(def: CardDefinition): CardInstance
	return {
		uid = HttpService:GenerateGUID(false),
		definitionId = def.id,
		name = def.name,
		species = def.species,
		race = def.race,
		category = def.category,
		illustrationId = def.illustrationId,
		attack = def.attack,
		maxHealth = def.maxHealth,
		currentHealth = def.maxHealth,
		cost = def.cost,
		resourceType = def.resourceType,
		sigils = table.clone(def.sigils),
		rarity = def.rarity,
		description = def.description,
		permanentModifiers = {},
		temporaryModifiers = {},
	}
end

function DeckService.GenerateStarterIllustrationPool(player: Player): { string }
	local pool = table.clone(IllustrationCatalog.StarterPool)
	for i = #pool, 2, -1 do
		local j = math.random(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end

	local offered = {}
	local allowedMap: { [string]: boolean } = {}
	local count = math.min(6, #pool)
	for i = 1, count do
		local id = pool[i]
		table.insert(offered, id)
		allowedMap[id] = true
	end

	_offeredIllustrations[player.UserId] = allowedMap
	return offered
end

function DeckService.ConfirmStarterDeck(player: Player, rawCards: any): (boolean, PlayerDeckState | string)
	if type(rawCards) ~= "table" or #rawCards ~= STARTER_CARD_COUNT then
		return false, "É necessário enviar exatamente 3 cartas iniciais."
	end

	local allowed = _offeredIllustrations[player.UserId]
	if not allowed then
		return false, "Pool de ilustrações não inicializado."
	end

	local spentPoints = 0
	local createdCards: { CardInstance } = {}

	for index = 1, STARTER_CARD_COUNT do
		local entry = rawCards[index]
		if type(entry) ~= "table" then
			return false, `Carta {index} inválida.`
		end

		local atk = entry.attack
		local hp = entry.health
		local bloodCost = if entry.bloodCost ~= nil then entry.bloodCost else 1
		local illId = entry.illustrationId

		if type(atk) ~= "number" or atk ~= math.floor(atk) or atk < 0 or atk > 8 then
			return false, `Ataque inválido na carta {index}.`
		end
		if type(hp) ~= "number" or hp ~= math.floor(hp) or hp < 1 or hp > 14 then
			return false, `Vida inválida na carta {index} (mínimo 1).`
		end
		if type(bloodCost) ~= "number" or bloodCost ~= math.floor(bloodCost) or bloodCost < MIN_BLOOD_COST or bloodCost > MAX_BLOOD_COST then
			return false, `Custo de sangue inválido na carta {index}.`
		end
		if type(illId) ~= "string" or not allowed[illId] then
			return false, `Ilustração inválida na carta {index}.`
		end

		local ill = IllustrationCatalog.Get(illId)
		if not ill then
			return false, `Ilustração desconhecida na carta {index}.`
		end

		spentPoints += (atk * ATTACK_POINT_COST) + (hp * HEALTH_POINT_COST) + getBloodPointDelta(bloodCost)

		local card: CardInstance = {
			uid = HttpService:GenerateGUID(false),
			definitionId = `Starter_{ill.id}`,
			name = ill.name,
			species = ill.species,
			race = ill.race,
			category = ill.category,
			illustrationId = ill.id,
			attack = atk,
			maxHealth = hp,
			currentHealth = hp,
			cost = bloodCost,
			resourceType = if bloodCost == 0 then "Free" else "Blood",
			sigils = {},
			rarity = "Common",
			description = "Criatura forjada no início da jornada.",
			permanentModifiers = {},
			temporaryModifiers = {},
		}
		table.insert(createdCards, card)
	end

	if spentPoints ~= TOTAL_BUILD_POINTS then
		return false, `Distribua exatamente {TOTAL_BUILD_POINTS} pontos (atual: {spentPoints}).`
	end

	local squirrelDef = CardCatalog.Get("Squirrel")
	local fullDeck = table.clone(createdCards)
	if squirrelDef then
		table.insert(fullDeck, createCardInstanceFromDef(squirrelDef))
		table.insert(fullDeck, createCardInstanceFromDef(squirrelDef))
	end

	local hand: { CardInstance } = {}
	local drawPile: { CardInstance } = {}
	for i, card in fullDeck do
		if i <= 4 then
			table.insert(hand, card)
		else
			table.insert(drawPile, card)
		end
	end

	local state: PlayerDeckState = {
		cards = fullDeck,
		hand = hand,
		drawPile = drawPile,
		gold = 10,
		trophyCards = {},
		envyMirroredCards = {},
		cardUsageCount = {},
		blessings = {},
		starterConfirmed = true,
	}
	_playerDecks[player.UserId] = state
	_startingBoon[player.UserId] = nil
	_sinStarterPack[player.UserId] = nil
	return true, state
end

-- Initializes a clean starter deck base (2 Squirrels, 10 gold) when skipping custom deck forging
function DeckService.InitStarterDeckBase(player: Player): PlayerDeckState
	local squirrelDef = CardCatalog.Get("Squirrel")
	local fullDeck: { CardInstance } = {}
	if squirrelDef then
		table.insert(fullDeck, createCardInstanceFromDef(squirrelDef))
		table.insert(fullDeck, createCardInstanceFromDef(squirrelDef))
	end

	local state: PlayerDeckState = {
		cards = fullDeck,
		hand = table.clone(fullDeck),
		drawPile = {},
		gold = 10,
		trophyCards = {},
		envyMirroredCards = {},
		cardUsageCount = {},
		blessings = {},
		starterConfirmed = true,
	}
	_playerDecks[player.UserId] = state
	_startingBoon[player.UserId] = nil
	_sinStarterPack[player.UserId] = nil
	return state
end

function DeckService.RebuildHandAndDrawPile(state: PlayerDeckState)
	table.clear(state.hand)
	table.clear(state.drawPile)
	for i, card in state.cards do
		if i <= 4 then
			table.insert(state.hand, card)
		else
			table.insert(state.drawPile, card)
		end
	end
end

function DeckService.AddGold(player: Player, amount: number): number
	local state = _playerDecks[player.UserId]
	if not state then
		return 0
	end
	state.gold = math.max(0, state.gold + math.floor(amount))
	return state.gold
end

function DeckService.AddCardFromDef(player: Player, def: CardDefinition): CardInstance?
	local state = _playerDecks[player.UserId]
	if not state then
		return nil
	end
	local inst = createCardInstanceFromDef(def)
	table.insert(state.cards, inst)
	DeckService.RebuildHandAndDrawPile(state)
	return inst
end

function DeckService.FindCard(player: Player, uid: string): (CardInstance?, number?)
	local state = _playerDecks[player.UserId]
	if not state then
		return nil, nil
	end
	for i, c in state.cards do
		if c.uid == uid then
			return c, i
		end
	end
	return nil, nil
end

function DeckService.IsSinCapitalCard(card: CardInstance?): boolean
	if not card then
		return false
	end
	return card.rarity == "SinCapital"
		or card.race == "Pecado Capital"
		or string.sub(card.definitionId or "", 1, 4) == "Sin_"
end

function DeckService.RemoveCard(player: Player, uid: string): CardInstance?
	local state = _playerDecks[player.UserId]
	if not state or #state.cards <= 1 then
		return nil
	end
	local card, idx = DeckService.FindCard(player, uid)
	if card and idx then
		if DeckService.IsSinCapitalCard(card) then
			return nil
		end
		table.remove(state.cards, idx)
		DeckService.RebuildHandAndDrawPile(state)
		return card
	end
	return nil
end

function DeckService.GetDeckState(player: Player): PlayerDeckState?
	return _playerDecks[player.UserId]
end

function DeckService.RecordCardUsed(player: Player, cardUid: string?)
	local state = _playerDecks[player.UserId]
	if not state or type(cardUid) ~= "string" then
		return
	end
	if not state.cardUsageCount then
		state.cardUsageCount = {}
	end
	state.cardUsageCount[cardUid] = (state.cardUsageCount[cardUid] or 0) + 1
end

function DeckService.GetMostUsedEligibleCard(player: Player, includeSquirrels: boolean, excludeStones: boolean): CardInstance?
	local state = _playerDecks[player.UserId]
	if not state then
		return nil
	end
	local function isTurn12Playable(c: CardInstance): boolean
		if c.resourceType == "Free" or c.cost == 0 then
			return true
		elseif c.resourceType == "Blood" then
			return c.cost <= AntiLuckConfig.OpeningHand.MaxTurn12BloodCost
		elseif c.resourceType == "Gold" then
			return c.cost <= state.gold
		elseif c.resourceType == "Bones" then
			return c.cost <= AntiLuckConfig.OpeningHand.MaxTurn12BoneCost
		end
		return false
	end

	local playableCount = 0
	for _, c in state.cards do
		if not DeckService.IsSinCapitalCard(c) and c.definitionId ~= "Stone" and isTurn12Playable(c) then
			playableCount += 1
		end
	end

	local eligible: { CardInstance } = {}
	local safeFallback: { CardInstance } = {}
	for _, c in state.cards do
		local isStone = (c.definitionId == "Stone" or c.definitionId == "GreedStone" or c.definitionId == "MineStone" or c.species == "Pedra" or (c.race :: any) == "Objeto")
		local isSq = (c.definitionId == "Squirrel" or c.definitionId == "CopySquirrel" or c.species == "Esquilo")
		local isSin = DeckService.IsSinCapitalCard(c)
		if not isSin and (not excludeStones or not isStone) and (includeSquirrels or not isSq) then
			table.insert(safeFallback, c)
			if not (AntiLuckConfig.Protection.ProtectMinimumPlayableDeckCard and playableCount <= 1 and isTurn12Playable(c) and not isSq) then
				table.insert(eligible, c)
			end
		end
	end
	if #eligible == 0 then
		eligible = safeFallback
	end
	if #eligible == 0 then
		return nil
	end

	-- Shuffle first so tied usage counts distribute fairly across the top 4
	for i = #eligible, 2, -1 do
		local j = math.random(1, i)
		eligible[i], eligible[j] = eligible[j], eligible[i]
	end

	local usage = state.cardUsageCount or {}
	table.sort(eligible, function(a, b)
		return (usage[a.uid] or 0) > (usage[b.uid] or 0)
	end)

	local topCount = math.min(4, #eligible)
	return eligible[math.random(1, topCount)]
end

function DeckService.AddBlessing(player: Player, blessingId: GameTypes.BlessingId)
	local state = _playerDecks[player.UserId]
	if not state then
		return
	end
	if not state.blessings then
		state.blessings = {}
	end
	-- BoneLordBlessing & TricksterBlessing never stack if rolled again
	if blessingId == "BoneLordBlessing" or blessingId == "TricksterBlessing" or blessingId == "GoatBloodBlessing" or blessingId == "SquirrelBlessing" then
		if table.find(state.blessings, blessingId) ~= nil then
			return
		end
	end
	table.insert(state.blessings, blessingId)
end

function DeckService.GetBlessings(player: Player): { GameTypes.BlessingId }
	local state = _playerDecks[player.UserId]
	if not state or not state.blessings then
		return {}
	end
	return table.clone(state.blessings)
end

function DeckService.ClearBlessings(player: Player)
	local state = _playerDecks[player.UserId]
	if state then
		state.blessings = {}
	end
end

-- Starting boon: 3 random COMMON cards (never squirrels, boss tokens or map-exclusive cards)
function DeckService.RollStartingBoon(player: Player): { CardInstance }?
	local state = _playerDecks[player.UserId]
	if not state then
		return nil
	end
	local existing = _startingBoon[player.UserId]
	if existing then
		if existing.confirmed then
			return nil
		end
		return existing.cards
	end

	local pool: { CardDefinition } = {}
	for _, def in CardCatalog.GetCommonPool() do
		if def.rarity == "Common" and def.category ~= "Sacrifice" and def.species ~= "Esquilo" and def.id ~= "Squirrel" then
			table.insert(pool, def)
		end
	end
	for i = #pool, 2, -1 do
		local j = math.random(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end

	local cards: { CardInstance } = {}
	for i = 1, math.min(3, #pool) do
		table.insert(cards, createCardInstanceFromDef(pool[i]))
	end
	if #cards == 0 then
		return nil
	end
	_startingBoon[player.UserId] = { cards = cards, confirmed = false }
	return cards
end

function DeckService.ConfirmStartingBoon(player: Player): boolean
	local state = _playerDecks[player.UserId]
	local boon = _startingBoon[player.UserId]
	if not state or not boon or boon.confirmed then
		return false
	end
	boon.confirmed = true
	for _, card in boon.cards do
		table.insert(state.cards, card)
	end
	DeckService.RebuildHandAndDrawPile(state)
	return true
end

local function hasSigil(def: CardDefinition, sigilName: string): boolean
	for _, s in def.sigils do
		if s == sigilName then
			return true
		end
	end
	return false
end

-- Rolls unique random NON-RARE cards from the chosen Sin's map pool (max 12).
-- Never includes Rare cards at game start; Gluttony grants 12 unique cards + Quebra Ossos guarantee.
function DeckService.RollSinStarterPack(player: Player, sinId: any): (boolean, { CardInstance } | string)
	local state = _playerDecks[player.UserId]
	if not state then
		state = DeckService.InitStarterDeckBase(player)
	end
	if not MapConfig.IsSinUnlocked(sinId) then
		return false, "Este pecado ainda está bloqueado (baralho incompleto)."
	end
	local existing = _sinStarterPack[player.UserId]
	if existing then
		if existing.confirmed then
			return false, "Pecado inicial já escolhido nesta run."
		end
		if existing.sinId == sinId then
			return true, existing.cards
		end
	end

	local sinKey = sinId :: string
	local sourcePool = CardCatalog.GetPoolForMap(sinKey, false)
	local pool: { CardDefinition } = {}
	for _, def in sourcePool do
		if
			def.rarity ~= "Rare"
			and def.rarity ~= "BossToken"
			and def.race ~= "Rara"
			and (def.race :: any) ~= "Raro"
			and def.id ~= "Squirrel"
		then
			table.insert(pool, def)
		end
	end
	if #pool == 0 then
		return false, "Pool de cartas do pecado vazio."
	end

	for i = #pool, 2, -1 do
		local j = math.random(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end

	local targetCount = if sinKey == "Gluttony"
		then math.min(12, #pool)
		elseif sinKey == "Envy"
		then math.min(10, #pool)
		else math.min(12, math.max(4, math.floor(#pool * 0.75)))
	local grantCount = math.min(#pool, targetCount)
	local pickedDefs: { CardDefinition } = {}
	local pickedIds: { [string]: boolean } = {}
	local hasBoneDigger = false

	for i = 1, grantCount do
		local def = pool[i]
		if not pickedIds[def.id] then
			pickedIds[def.id] = true
			table.insert(pickedDefs, def)
			if hasSigil(def, "Quebra Ossos") then
				hasBoneDigger = true
			end
		end
	end

	-- Guarantee at least 1 Quebra Ossos card for Gluttony (via Guaxinim if not in Gluttony's pool)
	if sinKey == "Gluttony" and not hasBoneDigger then
		local raccoonDef = CardCatalog.Get("Raccoon")
		if raccoonDef and #pickedDefs > 0 then
			pickedDefs[math.random(1, #pickedDefs)] = raccoonDef
		end
	end

	local cards: { CardInstance } = {}
	for _, def in pickedDefs do
		table.insert(cards, createCardInstanceFromDef(def))
	end

	_sinStarterPack[player.UserId] = {
		sinId = sinKey,
		cards = cards,
		confirmed = false,
	}
	return true, cards
end

function DeckService.ConfirmSinStarterPack(player: Player): (boolean, string?)
	local state = _playerDecks[player.UserId]
	local pack = _sinStarterPack[player.UserId]
	if not state or not pack or pack.confirmed then
		return false, nil
	end
	pack.confirmed = true
	for _, card in pack.cards do
		table.insert(state.cards, card)
	end
	-- Attach the fixed Pecado Capital champion card permanently to this run (never in random pool)
	local sinDef = CardCatalog.GetSinCapital(pack.sinId)
	if sinDef then
		local champInst = createCardInstanceFromDef(sinDef)
		table.insert(state.cards, champInst)
	end
	DeckService.RebuildHandAndDrawPile(state)
	return true, pack.sinId
end

function DeckService.ClearPlayer(player: Player)
	_offeredIllustrations[player.UserId] = nil
	_startingBoon[player.UserId] = nil
	_sinStarterPack[player.UserId] = nil
	_playerDecks[player.UserId] = nil
end

return DeckService
