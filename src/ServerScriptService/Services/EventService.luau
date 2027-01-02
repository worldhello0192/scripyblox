--!strict

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AntiLuckConfig = require(ReplicatedStorage.Shared.Configs.AntiLuckConfig)
local CardCatalog = require(ReplicatedStorage.Shared.Configs.CardCatalog)
local DifficultyConfig = require(ReplicatedStorage.Shared.Configs.DifficultyConfig)
local EventConfig = require(ReplicatedStorage.Shared.Configs.EventConfig)
local SigilConfig = require(ReplicatedStorage.Shared.Configs.SigilConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local DeckService = require(script.Parent.DeckService)
local DifficultyService = require(script.Parent.DifficultyService)
local MapService = require(script.Parent.MapService)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot
type BlessingId = GameTypes.BlessingId
type BlessingInfo = GameTypes.BlessingInfo
type CardDefinition = GameTypes.CardDefinition
type CardInstance = GameTypes.CardInstance
type CostSlotOffer = GameTypes.CostSlotOffer
type EventKind = GameTypes.EventKind
type MagicCaveChallenge = GameTypes.MagicCaveChallenge
type ShopOffer = GameTypes.ShopOffer

export type ActiveEventState = {
	kind: EventKind,
	title: string,
	description: string,
	campfireAttempt: number,
	campfireCardUid: string?,
	shopOffers: { ShopOffer },
	completed: boolean,
	resultMessage: string?,
	rewardCardName: string?,
	rewardCard: CardInstance?,
	cursedCardUid: string?,
	cursedSigilName: string?,
	statLossCardUid: string?,
	statLossDestroyed: boolean?,
	waterMirrorChoices: { CardInstance }?,
	minerTollAmount: number?,
	pickThreeChoices: { CardDefinition }?,
	costCardSlots: { CostSlotOffer }?,
	caveChallenge: MagicCaveChallenge?,
	caveDrawnCards: { CardInstance }?,
	cavePassed: boolean?,
	grantedBlessing: BlessingInfo?,
	magicCaveVisitedBefore: boolean?,
	blessingsExhausted: boolean?,
	romeoJulietVisitedBefore: boolean?,
	jealousyVisitedBefore: boolean?,
}

local EventService = {}

local _activeEvents: { [number]: ActiveEventState } = {}
local _lastNegativeCount: { [number]: number } = {}
local _badLuckStreak: { [number]: number } = {}
local _recentOfferIds: { [number]: { string } } = {}
local _visitedMagicCave: { [number]: boolean } = {}
local _visitedRomeoJuliet: { [number]: boolean } = {}
local _visitedJealousy: { [number]: boolean } = {}

local function getStreak(player: Player): number
	return _badLuckStreak[player.UserId] or 0
end

local function bumpBadLuckStreak(player: Player)
	_badLuckStreak[player.UserId] = (_badLuckStreak[player.UserId] or 0) + 1
end

local function resetBadLuckStreak(player: Player)
	_badLuckStreak[player.UserId] = 0
end

local function recordRecentOfferId(player: Player, defId: string)
	local hist = _recentOfferIds[player.UserId]
	if not hist then
		hist = {}
		_recentOfferIds[player.UserId] = hist
	end
	table.insert(hist, defId)
	while #hist > AntiLuckConfig.Events.RecentCardOfferWindow do
		table.remove(hist, 1)
	end
end

local EVENT_META: { [EventKind]: { title: string, description: string } } = {
	Campfire = {
		title = "Fogueira dos Sobreviventes",
		description = "Aqueça uma criatura nas chamas para fortalecê-la. Cada tentativa aumenta o risco de perdê-la para sempre.",
	},
	Shop = {
		title = "Vendedora de Espólios",
		description = "Criaturas e relíquias recolhidas de viajantes caídos. Escolha com sabedoria.",
	},
	SacrificeSigil = {
		title = "Altar do Sacrifício",
		description = "Sacrifique uma criatura com selos para transferir seus poderes a outra carta do baralho.",
	},
	Merge = {
		title = "Fusão de Sangue",
		description = "Una duas criaturas da mesma espécie em uma única entidade mais poderosa.",
	},
	Shred = {
		title = "Mandíbula Trituradora",
		description = "Uma criatura aleatória será destruída, deixando apenas uma oferenda menor em seu lugar.",
	},
	StatLoss = {
		title = "Peso da Maldição",
		description = "Escolha uma criatura para perder permanentemente 1 de Ataque ou 1 de Vida.",
	},
	NegativeSigil = {
		title = "Marca Sombria",
		description = "Uma criatura do seu baralho receberá um selo negativo permanente nesta run.",
	},
	MossBank = {
		title = "Banco de Musgo (Preguiça)",
		description = "Descanse sobre o tronco coberto de musgo: ganhe +5 moedas e uma carta aleatória recebe +1 de Vida (sem aumentar o custo).",
	},
	BanquetTable = {
		title = "Mesa do Banquete (Gula)",
		description = "Escolha uma criatura para devorar outra do baralho, herdando metade de seus atributos (+1 de custo).",
	},
	WaterMirror = {
		title = "Espelho d'Água (Inveja)",
		description = "Copie perfeitamente uma carta do seu baralho — mas o reflexo também servirá ao chefe.",
	},
	MinerAuction = {
		title = "Leilão do Mineiro (Avareza)",
		description = "Três cartas estão viradas: duas são Pedras (0/4) e uma é Rara. Escolha apenas uma.",
	},
	GreedChest = {
		title = "Baú Trancado (Avareza)",
		description = "Entregue uma criatura de valor para forjar a chave do baú — 50% de ouro raro ou nada além de vazio.",
	},
	MinerToll = {
		title = "Pedágio do Mineiro (Avareza)",
		description = "Pague o pedágio exigido pelo pistoleiro da mina ou deixe sua carta mais usada marcada com Pedágio (+1 de custo).",
	},
	PickThreeCards = {
		title = "Escolha 3 Cartas",
		description = "Três cartas ocultas de todos os mapas flutuam sob uma única vela. Escolha uma e fique com ela.",
	},
	CostCardChoice = {
		title = "Evento de Sangue",
		description = "Escolha entre três cartas ocultas revelando apenas o custo (1, 2, 3 Sangue ou Ossos).",
	},
	MagicCave = {
		title = "Caverna Mágica",
		description = "Escolha uma prova (Sangue, Selo ou Ossos): se as 3 cartas puxadas do seu baralho passarem, receba uma bênção.",
	},
	VineGreenhouse = {
		title = "Estufa de Vinhas (Luxúria)",
		description = "Entrelace duas criaturas com vinhas vermelhas: ambas ganham +1 Ataque e +1 Vida.",
	},
	JudgmentAltar = {
		title = "Altar do Julgamento (Orgulho)",
		description = "Sacrifique uma carta comum para conceder um selo raro a uma carta nobre.",
	},
	EmberForge = {
		title = "Forja em Brasas (Ira)",
		description = "Aumente o ataque de uma carta em +2 permanentemente, mas ela receberá o selo Frágil.",
	},
	RomeoJuliet = {
		title = "Romeu e Julieta",
		description = "Entrelace duas criaturas de qualquer raça sob a floresta rosada (-1 Sangue/Osso ou -4 Ouro, +1 ATQ/+1 VIDA), mas a morte de uma sela o destino da outra.",
	},
	Jealousy = {
		title = "Ciúme",
		description = "Coroe uma criatura sob a coroa magenta com o selo Chamariz (+1 ATQ, +2 VIDA), despertando inveja (-1 ATQ) nas aliadas adjacentes.",
	},
}

local function buildSnapshot(player: Player, state: ActiveEventState): ActiveEventSnapshot
	local deck = DeckService.GetDeckState(player)
	local nextAttempt = state.campfireAttempt + 1
	local risk = EventConfig.CampfireRiskByAttempt[math.min(6, nextAttempt)] or 90
	return {
		kind = state.kind,
		title = state.title,
		description = state.description,
		gold = if deck then deck.gold else 0,
		deck = if deck then deck.cards else {},
		campfireAttempt = state.campfireAttempt,
		campfireRiskPercent = risk,
		shopOffers = state.shopOffers,
		completed = state.completed,
		resultMessage = state.resultMessage,
		rewardCardName = state.rewardCardName,
		rewardCard = state.rewardCard,
		cursedCardUid = state.cursedCardUid,
		cursedSigilName = state.cursedSigilName,
		statLossCardUid = state.statLossCardUid,
		statLossDestroyed = state.statLossDestroyed,
		waterMirrorChoices = state.waterMirrorChoices,
		minerTollAmount = state.minerTollAmount,
		costCardSlots = state.costCardSlots,
		caveChallenge = state.caveChallenge,
		caveDrawnCards = state.caveDrawnCards,
		cavePassed = state.cavePassed,
		grantedBlessing = state.grantedBlessing,
		magicCaveVisitedBefore = state.magicCaveVisitedBefore,
		blessingsExhausted = state.blessingsExhausted,
		romeoJulietVisitedBefore = state.romeoJulietVisitedBefore,
		jealousyVisitedBefore = state.jealousyVisitedBefore,
	}
end

local function generateShopOffers(mapIndex: number, resourceMult: number, sinId: string?, playerGold: number?): { ShopOffer }
	local pool = table.clone(CardCatalog.GetPoolForMap(sinId, true))
	for i = #pool, 2, -1 do
		local j = math.random(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end

	local offers: { ShopOffer } = {}
	local count = math.min(8, #pool)
	local rarityBase = { Common = 10, Uncommon = 16, Rare = 26, Mythic = 36 }
	local goldShareByRarity = { Common = 0.28, Uncommon = 0.42, Rare = 0.58, Mythic = 0.74 }
	local discountFactor = if resourceMult > 1 then 0.9 elseif resourceMult < 1 then 1.2 else 1.0
	local gold = math.max(0, playerGold or 10)
	local surplusGold = math.max(0, gold - 14)

	for i = 1, count do
		local def = pool[i]
		local base = rarityBase[def.rarity] or 12
		local statPower = def.attack * 2 + def.maxHealth + #def.sigils * 3
		local mapScaling = (mapIndex - 1) * 5
		local goldScaling = math.floor(surplusGold * (goldShareByRarity[def.rarity] or 0.35))
		local rawPrice = (base + math.floor(statPower * 0.65) + mapScaling) * discountFactor + goldScaling
		local scaled = math.max(8, math.round(rawPrice))
		table.insert(offers, {
			offerId = HttpService:GenerateGUID(false),
			card = def,
			price = scaled,
			purchased = false,
		})
	end
	return offers
end

local function isEligibleRomeoJulietCard(c: CardInstance): boolean
	if DeckService.IsSinCapitalCard(c) then
		return false
	end
	if c.definitionId == "Squirrel" or c.definitionId == "CopySquirrel" or c.species == "Esquilo" or c.race == "Sacrifício" then
		return false
	end
	if
		c.definitionId == "Stone"
		or c.definitionId == "GreedStone"
		or c.definitionId == "MineStone"
		or c.definitionId == "GoldBoulder"
		or c.definitionId == "GoldStatue"
		or c.definitionId == "Starvation"
		or c.species == "Pedra"
		or (c.race :: string) == "Objeto"
		or c.race == "Fome"
	then
		return false
	end
	return true
end

local function pickGeneralEventKind(player: Player): EventKind
	local deck = DeckService.GetDeckState(player)
	local diffSession = DifficultyService.GetSession(player)
	local diffDef = if diffSession then DifficultyConfig.Get(diffSession.difficultyId) else nil
	local negWeight = if diffDef then diffDef.modifiers.negativeEventWeight else 1.0

	local consecutiveNeg = _lastNegativeCount[player.UserId] or 0
	local canOfferMerge = false
	local eligibleRJCount = 0
	if deck then
		local speciesCount: { [string]: number } = {}
		for _, c in deck.cards do
			if not DeckService.IsSinCapitalCard(c) then
				speciesCount[c.species] = (speciesCount[c.species] or 0) + 1
				if speciesCount[c.species] >= 2 then
					canOfferMerge = true
				end
			end
			if isEligibleRomeoJulietCard(c) then
				eligibleRJCount += 1
			end
		end
	end

	local candidates: { { kind: EventKind, weight: number } } = {
		{ kind = "SacrificeSigil", weight = 25 },
		{ kind = "PickThreeCards", weight = 20 },
		{ kind = "CostCardChoice", weight = 20 },
	}
	if #DeckService.GetBlessings(player) < 4 then
		table.insert(candidates, { kind = "MagicCave", weight = 18 })
	end
	if canOfferMerge then
		table.insert(candidates, { kind = "Merge", weight = 25 })
	end
	if eligibleRJCount >= 2 then
		table.insert(candidates, { kind = "RomeoJuliet", weight = 20 })
	end
	if eligibleRJCount >= 1 then
		table.insert(candidates, { kind = "Jealousy", weight = 20 })
	end

	-- Prevent back-to-back negative events (bad luck protection)
	if consecutiveNeg < AntiLuckConfig.Events.MaxConsecutiveNegativeEvents then
		local w = math.round(14 * negWeight)
		table.insert(candidates, { kind = "Shred", weight = w })
		table.insert(candidates, { kind = "StatLoss", weight = w })
		table.insert(candidates, { kind = "NegativeSigil", weight = w })
	end

	local total = 0
	for _, entry in candidates do
		total += entry.weight
	end
	local roll = math.random() * total
	local acc = 0
	for _, entry in candidates do
		acc += entry.weight
		if roll <= acc then
			return entry.kind
		end
	end
	return "SacrificeSigil"
end

local SIN_EXCLUSIVE_EVENT: { [string]: EventKind } = {
	Sloth = "MossBank",
	Gluttony = "BanquetTable",
	Envy = "WaterMirror",
	Greed = "MinerToll",
	Lust = "VineGreenhouse",
	Pride = "JudgmentAltar",
	Wrath = "EmberForge",
}

local SIN_EXCLUSIVE_BY_LABEL: { [string]: EventKind } = {
	["Altar de Sacrifício"] = "SacrificeSigil",
	["Altar do Sacrifício"] = "SacrificeSigil",
	["Fusão"] = "Merge",
	["Mandíbula Trituradora"] = "Shred",
	["Prova da Tumba"] = "StatLoss",
	["Marca Sombria"] = "NegativeSigil",
	["Banco de Musgo"] = "MossBank",
	["Mesa do Banquete"] = "BanquetTable",
	["Espelho d'Água"] = "WaterMirror",
	["Leilão do Mineiro"] = "MinerAuction",
	["Baú Trancado"] = "GreedChest",
	["Pedágio do Mineiro"] = "MinerToll",
	["Escolha 3 Cartas"] = "PickThreeCards",
	["Evento de Sangue"] = "CostCardChoice",
	["Caverna Mágica"] = "MagicCave",
	["Estufa de Vinhas"] = "VineGreenhouse",
	["Altar do Julgamento"] = "JudgmentAltar",
	["Forja em Brasas"] = "EmberForge",
	["Romeu e Julieta"] = "RomeoJuliet",
	["Ciúme"] = "Jealousy",
}

local CAVE_BLESSINGS: { BlessingInfo } = {
	{
		id = "SquirrelBlessing",
		name = "Bênção dos Esquilos",
		description = "Você sempre começará com 2 Esquilos extras no início de cada batalha.",
	},
	{
		id = "TricksterBlessing",
		name = "Bênção do Trapaceiro",
		description = "Sempre que comprar do seu baralho principal, escolha exatamente qual carta puxar.",
	},
	{
		id = "GoatBloodBlessing",
		name = "Bênção do Sangue de Bode",
		description = "Comece toda batalha com uma Cabra Preta já posicionada no seu tabuleiro.",
	},
	{
		id = "BoneLordBlessing",
		name = "Bênção do Senhor dos Ossos",
		description = "Comece toda batalha com 8 Ossos extras (não acumula).",
	},
}

local function buildPickThreePool(player: Player?): { CardDefinition }
	local rawPool = CardCatalog.GetAllNonRareCards()
	local recent = if player then _recentOfferIds[player.UserId] else nil
	local pool: { CardDefinition } = {}
	if recent and #recent > 0 then
		for _, def in rawPool do
			if table.find(recent, def.id) == nil then
				table.insert(pool, def)
			end
		end
	end
	if #pool < 3 then
		pool = table.clone(rawPool)
	end
	for i = #pool, 2, -1 do
		local j = math.random(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end
	local out: { CardDefinition } = {}
	for i = 1, math.min(3, #pool) do
		table.insert(out, pool[i])
		if player then
			recordRecentOfferId(player, pool[i].id)
		end
	end
	return out
end

local function buildCostCardSlots(): { CostSlotOffer }
	local candidates: { CostSlotOffer } = {
		{ cost = 1, resourceType = "Blood", label = "1 Sangue" },
		{ cost = 2, resourceType = "Blood", label = "2 Sangue" },
		{ cost = 3, resourceType = "Blood", label = "3 Sangue" },
		{ cost = 0, resourceType = "Bones", label = "Ossos" },
	}
	for i = #candidates, 2, -1 do
		local j = math.random(1, i)
		candidates[i], candidates[j] = candidates[j], candidates[i]
	end
	return { candidates[1], candidates[2], candidates[3] }
end

local function computeProportionalToll(gold: number): number
	if gold <= 0 then
		return 5
	elseif gold <= 4 then
		return gold
	end
	return math.max(3, math.round(gold * 0.85))
end

function EventService.StartEvent(player: Player, nodeKind: string, sinId: string?, nodeLabel: string?): (boolean, ActiveEventSnapshot | string)
	local kind: EventKind
	if nodeKind == "Campfire" then
		kind = "Campfire"
	elseif nodeKind == "Shop" then
		kind = "Shop"
	elseif nodeLabel and SIN_EXCLUSIVE_BY_LABEL[nodeLabel] then
		kind = SIN_EXCLUSIVE_BY_LABEL[nodeLabel]
	elseif sinId and SIN_EXCLUSIVE_EVENT[sinId] and math.random() < 0.5 then
		if sinId == "Greed" then
			kind = if math.random() < 0.5 then "GreedChest" else "MinerToll"
		else
			kind = SIN_EXCLUSIVE_EVENT[sinId]
		end
	else
		kind = pickGeneralEventKind(player)
	end

	if EventConfig.Categories[kind] == "Negative" then
		_lastNegativeCount[player.UserId] = (_lastNegativeCount[player.UserId] or 0) + 1
	else
		_lastNegativeCount[player.UserId] = 0
	end

	local mapState = MapService.GetState(player)
	local mapIndex = if mapState then mapState.currentMapIndex else 1
	local activeSinId = sinId or (if mapState then mapState.currentMap.sinId else nil)
	local diffSession = DifficultyService.GetSession(player)
	local diffDef = if diffSession then DifficultyConfig.Get(diffSession.difficultyId) else nil
	local resMult = if diffDef then diffDef.modifiers.resourceMultiplier else 1.0

	local caveVisitedBefore = (_visitedMagicCave[player.UserId] == true)
	local caveExhausted = (kind == "MagicCave") and (#DeckService.GetBlessings(player) >= #CAVE_BLESSINGS)
	if kind == "MagicCave" then
		_visitedMagicCave[player.UserId] = true
	end
	local rjVisitedBefore = (_visitedRomeoJuliet[player.UserId] == true)
	if kind == "RomeoJuliet" then
		_visitedRomeoJuliet[player.UserId] = true
	end
	local jealousyVisitedBefore = (_visitedJealousy[player.UserId] == true)
	if kind == "Jealousy" then
		_visitedJealousy[player.UserId] = true
	end

	local deck = DeckService.GetDeckState(player)
	local playerGold = if deck then deck.gold else 10
	local meta = EVENT_META[kind]
	local state: ActiveEventState = {
		kind = kind,
		title = meta.title,
		description = meta.description,
		campfireAttempt = 0,
		campfireCardUid = nil,
		shopOffers = if kind == "Shop" then generateShopOffers(mapIndex, resMult, activeSinId, playerGold) else {},
		completed = caveExhausted,
		resultMessage = if caveExhausted then "Olha só, garoto. Parece que você esgotou todos os meus estoques de bênção. É um ser muito abençoado mesmo..." else nil,
		minerTollAmount = if kind == "MinerToll" then computeProportionalToll(playerGold) else nil,
		pickThreeChoices = if kind == "PickThreeCards" then buildPickThreePool(player) else nil,
		costCardSlots = if kind == "CostCardChoice" then buildCostCardSlots() else nil,
		magicCaveVisitedBefore = if kind == "MagicCave" then caveVisitedBefore else nil,
		blessingsExhausted = if caveExhausted then true else nil,
		romeoJulietVisitedBefore = if kind == "RomeoJuliet" then rjVisitedBefore else nil,
		jealousyVisitedBefore = if kind == "Jealousy" then jealousyVisitedBefore else nil,
	}

	_activeEvents[player.UserId] = state
	return true, buildSnapshot(player, state)
end

function EventService.StartExactEvent(player: Player, exactKind: EventKind): (boolean, ActiveEventSnapshot | string)
	local meta = EVENT_META[exactKind]
	if not meta then
		return false, "Evento desconhecido."
	end
	local mapState = MapService.GetState(player)
	local mapIndex = if mapState then mapState.currentMapIndex else 1
	local activeSinId = if mapState then mapState.currentMap.sinId else nil
	local diffSession = DifficultyService.GetSession(player)
	local diffDef = if diffSession then DifficultyConfig.Get(diffSession.difficultyId) else nil
	local resMult = if diffDef then diffDef.modifiers.resourceMultiplier else 1.0

	local caveVisitedBefore = (_visitedMagicCave[player.UserId] == true)
	local caveExhausted = (exactKind == "MagicCave") and (#DeckService.GetBlessings(player) >= #CAVE_BLESSINGS)
	if exactKind == "MagicCave" then
		_visitedMagicCave[player.UserId] = true
	end
	local rjVisitedBefore = (_visitedRomeoJuliet[player.UserId] == true)
	if exactKind == "RomeoJuliet" then
		_visitedRomeoJuliet[player.UserId] = true
	end
	local jealousyVisitedBefore = (_visitedJealousy[player.UserId] == true)
	if exactKind == "Jealousy" then
		_visitedJealousy[player.UserId] = true
	end

	local deck = DeckService.GetDeckState(player)
	local playerGold = if deck then deck.gold else 10
	local state: ActiveEventState = {
		kind = exactKind,
		title = meta.title,
		description = meta.description,
		campfireAttempt = 0,
		campfireCardUid = nil,
		shopOffers = if exactKind == "Shop" then generateShopOffers(mapIndex, resMult, activeSinId, playerGold) else {},
		completed = caveExhausted,
		resultMessage = if caveExhausted then "Olha só, garoto. Parece que você esgotou todos os meus estoques de bênção. É um ser muito abençoado mesmo..." else nil,
		minerTollAmount = if exactKind == "MinerToll" then computeProportionalToll(playerGold) else nil,
		pickThreeChoices = if exactKind == "PickThreeCards" then buildPickThreePool(player) else nil,
		costCardSlots = if exactKind == "CostCardChoice" then buildCostCardSlots() else nil,
		magicCaveVisitedBefore = if exactKind == "MagicCave" then caveVisitedBefore else nil,
		blessingsExhausted = if caveExhausted then true else nil,
		romeoJulietVisitedBefore = if exactKind == "RomeoJuliet" then rjVisitedBefore else nil,
		jealousyVisitedBefore = if exactKind == "Jealousy" then jealousyVisitedBefore else nil,
	}

	_activeEvents[player.UserId] = state
	return true, buildSnapshot(player, state)
end

function EventService.PerformAction(player: Player, payload: any): (boolean, ActiveEventSnapshot | string)
	local state = _activeEvents[player.UserId]
	local deck = DeckService.GetDeckState(player)
	if not state or not deck then
		return false, "Nenhum evento ativo."
	end
	if type(payload) ~= "table" then
		return false, "Ação inválida."
	end

	local action = payload.action
	if action == "Finish" then
		state.completed = true
		return true, buildSnapshot(player, state)
	end

	if state.completed then
		return false, "Este evento já foi concluído."
	end

	if state.kind == "Campfire" then
		if action == "Warm" then
			local uid = state.campfireCardUid or payload.cardUid
			if type(uid) ~= "string" then
				return false, "Selecione uma carta."
			end
			local card = DeckService.FindCard(player, uid)
			if not card then
				return false, "Carta não encontrada."
			end
			if DeckService.IsSinCapitalCard(card) then
				return false, "Cartas de Pecado Capital não podem entrar na fogueira."
			end
			state.campfireCardUid = uid
			state.campfireAttempt += 1
			local baseRisk = EventConfig.CampfireRiskByAttempt[math.min(6, state.campfireAttempt)] or 90
			local streak = getStreak(player)
			local risk = if streak >= AntiLuckConfig.Events.NegativeStreakThreshold
				then math.max(AntiLuckConfig.Events.CampfireMinRiskPercent, baseRisk - streak * AntiLuckConfig.Events.CampfireRiskReductionPerStack)
				else baseRisk
			local roll = math.random(1, 100)
			if roll <= risk then
				DeckService.RemoveCard(player, uid)
				bumpBadLuckStreak(player)
				state.completed = true
				state.resultMessage = `As chamas consumiram {card.name}! (Risco era {risk}%)`
			else
				resetBadLuckStreak(player)
				if payload.stat == "Attack" then
					card.attack += 1
					state.resultMessage = `{card.name} ganhou +1 de Ataque! Você pode parar ou arriscar novamente.`
				else
					card.maxHealth += 2
					card.currentHealth += 2
					state.resultMessage = `{card.name} ganhou +2 de Vida! Você pode parar ou arriscar novamente.`
				end
				if state.campfireAttempt >= 6 then
					state.completed = true
				end
			end
			return true, buildSnapshot(player, state)
		elseif action == "Stop" then
			state.completed = true
			state.resultMessage = state.resultMessage or "Você recolheu sua criatura da fogueira."
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "Shop" then
		if action == "Buy" then
			local offerId = payload.offerId
			for _, offer in state.shopOffers do
				if offer.offerId == offerId and not offer.purchased then
					if deck.gold < offer.price then
						return false, `Ouro insuficiente ({deck.gold}/{offer.price}).`
					end
					deck.gold -= offer.price
					offer.purchased = true
					DeckService.AddCardFromDef(player, offer.card)
					state.resultMessage = `{offer.card.name} adicionado ao baralho!`
					return true, buildSnapshot(player, state)
				end
			end
			return false, "Oferta indisponível."
		elseif action == "Leave" then
			state.completed = true
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "SacrificeSigil" then
		if action == "Leave" then
			state.completed = true
			state.resultMessage = "Você deixou o Altar do Sacrifício sem oferecer criaturas."
			return true, buildSnapshot(player, state)
		elseif action == "Transfer" then
			local donorUid = payload.donorUid
			local targetUid = payload.targetUid
			if type(donorUid) ~= "string" or type(targetUid) ~= "string" or donorUid == targetUid then
				return false, "Escolha duas cartas diferentes."
			end
			local donor = DeckService.FindCard(player, donorUid)
			local target = DeckService.FindCard(player, targetUid)
			if not donor or not target then
				return false, "Cartas inválidas."
			end
			if DeckService.IsSinCapitalCard(donor) then
				return false, "Cartas de Pecado Capital não podem ser sacrificadas — apenas receber selos."
			end
			if #donor.sigils == 0 then
				return false, "A carta sacrificada precisa possuir pelo menos um selo."
			end

			local transferred = 0
			for _, sig in donor.sigils do
				local compat = true
				for _, existing in target.sigils do
					if not SigilConfig.AreCompatible(sig, existing) then
						compat = false
						break
					end
				end
				if compat then
					table.insert(target.sigils, sig)
					transferred += 1
				end
			end
			DeckService.RemoveCard(player, donorUid)
			state.completed = true
			state.resultMessage = `{donor.name} sacrificado. {transferred} selo(s) transferido(s) para {target.name}!`
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "Merge" then
		if action == "Leave" then
			state.completed = true
			state.resultMessage = "Você deixou o altar sem cartas compatíveis."
			return true, buildSnapshot(player, state)
		elseif action == "MergeCards" then
			local uidA = payload.uidA
			local uidB = payload.uidB
			if type(uidA) ~= "string" or type(uidB) ~= "string" or uidA == uidB then
				return false, "Escolha duas cartas diferentes."
			end
			local cardA = DeckService.FindCard(player, uidA)
			local cardB = DeckService.FindCard(player, uidB)
			if not cardA or not cardB or cardA.species ~= cardB.species then
				return false, "As duas cartas precisam ser da mesma espécie."
			end
			if DeckService.IsSinCapitalCard(cardA) or DeckService.IsSinCapitalCard(cardB) then
				return false, "Cartas de Pecado Capital não podem participar de fusão."
			end

			cardA.attack = math.min(EventConfig.MaxMergedAttack, cardA.attack + cardB.attack)
			cardA.maxHealth = math.min(EventConfig.MaxMergedHealth, cardA.maxHealth + cardB.maxHealth)
			cardA.currentHealth = cardA.maxHealth

			if not table.find(cardA.permanentModifiers, "Merged") then
				table.insert(cardA.permanentModifiers, "Merged")
			end

			for _, sig in cardB.sigils do
				local compat = true
				for _, existing in cardA.sigils do
					if not SigilConfig.AreCompatible(sig, existing) then
						compat = false
						break
					end
				end
				if compat then
					table.insert(cardA.sigils, sig)
				end
			end

			DeckService.RemoveCard(player, uidB)
			state.completed = true
			state.resultMessage = `Fusão concluída! {cardA.name} agora tem {cardA.attack} ATQ / {cardA.maxHealth} VIDA.`
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "RomeoJuliet" then
		if action == "NoTargetLeave" then
			local eligibleCount = 0
			for _, c in deck.cards do
				if isEligibleRomeoJulietCard(c) then
					eligibleCount += 1
				end
			end
			if eligibleCount >= 2 then
				return false, "Não é possível recusar o altar de Romeu e Julieta."
			end
			state.completed = true
			state.resultMessage = "Não há duas criaturas elegíveis no baralho para selar este juramento."
			return true, buildSnapshot(player, state)
		elseif action == "BindRomeoJuliet" then
			local uidA = payload.uidA
			local uidB = payload.uidB
			if type(uidA) ~= "string" or type(uidB) ~= "string" or uidA == uidB then
				return false, "Escolha duas cartas diferentes para unir."
			end
			local cardA = DeckService.FindCard(player, uidA)
			local cardB = DeckService.FindCard(player, uidB)
			if not cardA or not cardB then
				return false, "Cartas inválidas."
			end
			if not isEligibleRomeoJulietCard(cardA) or not isEligibleRomeoJulietCard(cardB) then
				return false, "Esquilos, objetos e cartas de Pecado Capital não podem entrar no altar."
			end

			local pairId = HttpService:GenerateGUID(false)
			for _, bonded in { cardA, cardB } do
				bonded.bondGroupId = pairId
				local discount = if bonded.resourceType == "Gold" then 4 else 1
				bonded.cost = math.max(0, bonded.cost - discount)
				if bonded.cost == 0 and bonded.resourceType ~= "Free" then
					bonded.resourceType = "Free"
				end
				bonded.attack += 1
				bonded.maxHealth += 1
				bonded.currentHealth += 1
				if not table.find(bonded.sigils, "Romeu e Julieta") then
					table.insert(bonded.sigils, "Romeu e Julieta")
				end
				if not table.find(bonded.permanentModifiers, "RomeoJuliet") then
					table.insert(bonded.permanentModifiers, "RomeoJuliet")
				end
			end

			state.completed = true
			state.resultMessage = `Juramento selado! {cardA.name} e {cardB.name} agora partilham o destino.`
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "Jealousy" then
		if action == "NoTargetLeave" then
			local eligibleCount = 0
			for _, c in deck.cards do
				if isEligibleRomeoJulietCard(c) then
					eligibleCount += 1
				end
			end
			if eligibleCount >= 1 then
				return false, "Escolha uma carta para receber a Coroa do Chamariz."
			end
			state.completed = true
			state.resultMessage = "Não há criaturas elegíveis no baralho para receber a coroa."
			return true, buildSnapshot(player, state)
		elseif action == "ApplyJealousy" then
			local uid = payload.cardUid
			if type(uid) ~= "string" then
				return false, "Escolha uma criatura."
			end
			local target = DeckService.FindCard(player, uid)
			if not target or not isEligibleRomeoJulietCard(target) then
				return false, "Esquilos, objetos e Pecados Capitais não podem receber o Chamariz."
			end

			target.attack += 1
			target.maxHealth += 2
			target.currentHealth += 2
			if not table.find(target.sigils, "Chamariz") then
				table.insert(target.sigils, "Chamariz")
			end
			if not table.find(target.permanentModifiers, "Jealousy") then
				table.insert(target.permanentModifiers, "Jealousy")
			end

			state.completed = true
			state.resultMessage = `{target.name} foi coroada com Chamariz (+1 ATQ, +2 VIDA)!`
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "Shred" then
		local function isEligibleShredOffering(c: CardInstance): boolean
			if DeckService.IsSinCapitalCard(c) then
				return false
			end
			if c.definitionId == "Squirrel" or c.definitionId == "Stone" then
				return false
			end
			if c.species == "Esquilo" or c.species == "Pedra" then
				return false
			end
			if c.race == "Sacrifício" or (c.race :: string) == "Objeto" then
				return false
			end
			return c.resourceType == "Blood" and c.cost >= 1
		end

		if action == "SacrificeShred" then
			local uid = payload.cardUid
			if type(uid) ~= "string" then
				return false, "Selecione uma carta para ofertar."
			end
			local victim = DeckService.FindCard(player, uid)
			if not victim or not isEligibleShredOffering(victim) then
				return false, "Apenas criaturas vivas de custo 1+ de sangue podem ser ofertadas."
			end
			local victimName = victim.name
			local rewardPool = CardCatalog.ShredRewards
			local rewardDef = rewardPool[math.random(1, #rewardPool)]
			local rewardInst = if rewardDef then DeckService.AddCardFromDef(player, rewardDef) else nil
			DeckService.RemoveCard(player, uid)
			state.completed = true
			state.rewardCardName = if rewardDef then rewardDef.name else "Esquilo"
			state.rewardCard = rewardInst
			state.resultMessage = `{victimName} foi consumida no ritual. Você recebeu {state.rewardCardName}.`
			return true, buildSnapshot(player, state)
		elseif action == "NoOfferingLeave" then
			state.completed = true
			state.resultMessage = "Nenhuma oferenda digna foi apresentada."
			return true, buildSnapshot(player, state)
		elseif action == "AcceptShred" then
			local pool: { CardInstance } = {}
			for _, c in deck.cards do
				if isEligibleShredOffering(c) then
					table.insert(pool, c)
				end
			end
			if #pool == 0 then
				state.completed = true
				state.resultMessage = "Nenhuma oferenda digna foi apresentada."
				return true, buildSnapshot(player, state)
			end
			local victim = pool[math.random(1, #pool)]
			local victimName = victim.name
			local rewardPool = CardCatalog.ShredRewards
			local rewardDef = rewardPool[math.random(1, #rewardPool)]
			local rewardInst = if rewardDef then DeckService.AddCardFromDef(player, rewardDef) else nil
			DeckService.RemoveCard(player, victim.uid)
			state.completed = true
			state.rewardCardName = if rewardDef then rewardDef.name else "Esquilo"
			state.rewardCard = rewardInst
			state.resultMessage = `{victimName} foi triturado. Você recebeu {state.rewardCardName}.`
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "StatLoss" then
		local function isLivingCreatureForStatLoss(c: CardInstance): boolean
			if DeckService.IsSinCapitalCard(c) then
				return false
			end
			if c.definitionId == "Squirrel" or c.definitionId == "CopySquirrel" or c.definitionId == "Stone" or c.definitionId == "GreedStone" then
				return false
			end
			if c.species == "Esquilo" or c.species == "Pedra" then
				return false
			end
			if c.race == "Sacrifício" or (c.race :: string) == "Objeto" or (c.race :: string) == "Fome" then
				return false
			end
			return true
		end

		if action == "PickStatLossCard" then
			if not state.statLossCardUid then
				local pool: { CardInstance } = {}
				for _, c in deck.cards do
					if isLivingCreatureForStatLoss(c) then
						table.insert(pool, c)
					end
				end
				if #pool == 0 then
					state.completed = true
					state.resultMessage = "Nenhuma criatura viva elegível no baralho."
					return true, buildSnapshot(player, state)
				end
				local picked = pool[math.random(1, #pool)]
				state.statLossCardUid = picked.uid
			end
			return true, buildSnapshot(player, state)
		elseif action == "NoStatLossTarget" then
			state.completed = true
			state.resultMessage = "Nenhuma criatura viva elegível no baralho."
			return true, buildSnapshot(player, state)
		elseif action == "ApplyLoss" then
			local uid = payload.cardUid or state.statLossCardUid
			local stat = payload.stat
			if type(uid) ~= "string" then
				return false, "Selecione uma carta."
			end
			local card = DeckService.FindCard(player, uid)
			if not card or not isLivingCreatureForStatLoss(card) then
				return false, "Esquilos, pedras e objetos não podem ser escolhidos."
			end
			if stat == "Attack" then
				card.attack = math.max(0, card.attack - 1)
				state.statLossDestroyed = false
				state.completed = true
				state.resultMessage = `{card.name} perdeu 1 de Ataque ({card.attack} ATQ / {card.maxHealth} VIDA).`
			else
				if card.maxHealth <= 1 then
					state.statLossDestroyed = true
					if #deck.cards <= 1 then
						local sq = CardCatalog.Get("Squirrel")
						if sq then
							DeckService.AddCardFromDef(player, sq)
						end
					end
					DeckService.RemoveCard(player, uid)
					state.completed = true
					state.resultMessage = `{card.name} não resistiu à maldição e foi destruída!`
				else
					card.maxHealth -= 1
					card.currentHealth = math.min(card.currentHealth, card.maxHealth)
					state.statLossDestroyed = false
					state.completed = true
					state.resultMessage = `{card.name} perdeu 1 de Vida ({card.attack} ATQ / {card.maxHealth} VIDA).`
				end
			end
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "NegativeSigil" then
		if action == "AcceptCurse" then
			local pool: { CardInstance } = {}
			for _, c in deck.cards do
				if not DeckService.IsSinCapitalCard(c) then
					table.insert(pool, c)
				end
			end
			local card = if #pool > 0 then pool[math.random(1, #pool)] else nil
			if not card then
				state.completed = true
				state.resultMessage = "Nenhuma carta comum disponível para amaldiçoar."
				return true, buildSnapshot(player, state)
			end
			local sigil = if math.random() < 0.5 then "Frágil" else "Maldita"
			table.insert(card.sigils, sigil)
			bumpBadLuckStreak(player)
			state.completed = true
			state.cursedCardUid = card.uid
			state.cursedSigilName = sigil
			state.resultMessage = `{card.name} recebeu {sigil}.`
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "MossBank" then
		if action == "Rest" then
			DeckService.AddGold(player, 5)
			local upgradedName: string? = nil
			local chosenCard: CardInstance? = nil
			local pool: { CardInstance } = {}
			for _, c in deck.cards do
				if not DeckService.IsSinCapitalCard(c) then
					table.insert(pool, c)
				end
			end
			if #pool > 0 then
				local chosen = pool[math.random(1, #pool)]
				chosen.maxHealth += 1
				chosen.currentHealth += 1
				upgradedName = chosen.name
				chosenCard = chosen
			end
			state.completed = true
			state.rewardCardName = upgradedName
			state.rewardCard = chosenCard
			state.resultMessage = if upgradedName
				then `Descanso concluído! +5 moedas e {upgradedName} ganhou +1 de Vida (custo inalterado).`
				else "Descanso concluído! Você ganhou +5 moedas."
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "BanquetTable" then
		local function isLivingCreatureForBanquet(c: CardInstance): boolean
			if DeckService.IsSinCapitalCard(c) then
				return false
			end
			if c.definitionId == "Squirrel" or c.definitionId == "CopySquirrel" or c.definitionId == "Stone" or c.definitionId == "GreedStone" then
				return false
			end
			if c.species == "Esquilo" or c.species == "Pedra" then
				return false
			end
			if c.race == "Sacrifício" or (c.race :: string) == "Objeto" or (c.race :: string) == "Fome" then
				return false
			end
			return true
		end

		if action == "Leave" then
			local livingCount = 0
			for _, c in deck.cards do
				if isLivingCreatureForBanquet(c) then
					livingCount += 1
				end
			end
			if livingCount >= 2 then
				return false, "O Banquete da Gula é obrigatório!"
			end
			state.completed = true
			state.resultMessage = "Sem criaturas vivas suficientes para o banquete."
			return true, buildSnapshot(player, state)
		elseif action == "Devour" then
			local eater = DeckService.FindCard(player, tostring(payload.eaterUid))
			local food = DeckService.FindCard(player, tostring(payload.foodUid))
			if not eater or not food or eater.uid == food.uid then
				return false, "Escolha duas cartas diferentes."
			end
			if not isLivingCreatureForBanquet(eater) or not isLivingCreatureForBanquet(food) then
				return false, "Esquilos, pedras e objetos não podem ser escolhidos no banquete!"
			end
			local atkGain = math.floor(food.attack / 2)
			local hpGain = math.max(1, math.floor(food.maxHealth / 2))
			eater.attack += atkGain
			eater.maxHealth += hpGain
			eater.currentHealth = eater.maxHealth
			eater.cost += 1
			DeckService.RemoveCard(player, food.uid)
			state.completed = true
			state.resultMessage = `{eater.name} devorou {food.name} (+{atkGain} ATQ / +{hpGain} VIDA, +1 Custo)!`
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "WaterMirror" then
		if action == "DrawMirrorChoices" then
			if not state.waterMirrorChoices or #state.waterMirrorChoices == 0 then
				local creatures: { CardInstance } = {}
				local fallback: { CardInstance } = {}
				for _, c in deck.cards do
					if not DeckService.IsSinCapitalCard(c) then
						table.insert(fallback, c)
						if c.definitionId ~= "Squirrel" and c.definitionId ~= "CopySquirrel" and c.definitionId ~= "Stone" and c.definitionId ~= "GreedStone" then
							table.insert(creatures, c)
						end
					end
				end
				local source = if #creatures >= 3 then table.clone(creatures) else table.clone(fallback)
				for i = #source, 2, -1 do
					local j = math.random(1, i)
					source[i], source[j] = source[j], source[i]
				end
				local chosen3: { CardInstance } = {}
				for i = 1, math.min(3, #source) do
					table.insert(chosen3, source[i])
				end
				state.waterMirrorChoices = chosen3
			end
			return true, buildSnapshot(player, state)
		elseif action == "NoMirrorTargets" then
			state.completed = true
			state.resultMessage = "Nenhuma carta para refletir no espelho."
			return true, buildSnapshot(player, state)
		elseif action == "MirrorCard" then
			local card = DeckService.FindCard(player, tostring(payload.cardUid))
			if not card then
				return false, "Carta não encontrada."
			end
			if DeckService.IsSinCapitalCard(card) then
				return false, "Cartas de Pecado Capital não podem entrar no espelho."
			end
			local copy = {
				uid = HttpService:GenerateGUID(false),
				definitionId = card.definitionId,
				name = card.name .. " (Reflexo)",
				species = card.species,
				race = card.race,
				category = card.category,
				illustrationId = card.illustrationId,
				attack = card.attack,
				maxHealth = card.maxHealth,
				currentHealth = card.maxHealth,
				cost = card.cost,
				resourceType = card.resourceType,
				sigils = table.clone(card.sigils),
				rarity = card.rarity,
				description = card.description,
				permanentModifiers = table.clone(card.permanentModifiers),
				temporaryModifiers = {},
			}
			table.insert(deck.cards, copy)

			-- Also save a separate mirrored copy for A Inveja to deploy during the Envy Boss fight!
			local envyMods = table.clone(card.permanentModifiers)
			if not table.find(envyMods, "EnvyMirrored") then
				table.insert(envyMods, "EnvyMirrored")
			end
			local envyCopy = {
				uid = HttpService:GenerateGUID(false),
				definitionId = card.definitionId,
				name = card.name,
				species = card.species,
				race = card.race,
				category = card.category,
				illustrationId = card.illustrationId,
				attack = card.attack,
				maxHealth = card.maxHealth,
				currentHealth = card.maxHealth,
				cost = card.cost,
				resourceType = card.resourceType,
				sigils = table.clone(card.sigils),
				rarity = card.rarity,
				description = card.description,
				permanentModifiers = envyMods,
				temporaryModifiers = {},
			}
			table.insert(deck.envyMirroredCards, envyCopy)

			DeckService.RebuildHandAndDrawPile(deck)
			state.completed = true
			state.rewardCard = copy
			state.rewardCardName = copy.name
			state.resultMessage = `O Espelho refletiu {card.name} — e a Inveja guardou um reflexo para si.`
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "GreedChest" then
		if action == "DeclineChest" or action == "NoChestTargets" then
			state.completed = true
			state.resultMessage = "Medo de perder é o caminho mais curto para ficar sem nada."
			return true, buildSnapshot(player, state)
		elseif action == "OpenChest" then
			local card = DeckService.FindCard(player, tostring(payload.cardUid))
			if not card then
				return false, "Carta não encontrada."
			end
			local isStone = (card.definitionId == "Stone" or card.definitionId == "GreedStone" or card.definitionId == "MineStone" or card.species == "Pedra")
			local isSquirrel = (card.definitionId == "Squirrel" or card.definitionId == "CopySquirrel" or card.species == "Esquilo")
			local isRare = (card.rarity == "Rare" or card.race == "Rara" or (card.race :: any) == "Raro")
			local hasValue = (card.resourceType == "Blood" or card.resourceType == "Bones") and card.cost >= 1
			if DeckService.IsSinCapitalCard(card) then
				return false, "Cartas de Pecado Capital não podem ser sacrificadas no baú."
			end
			if isRare then
				return false, "Cartas raras não podem ser sacrificadas no baú."
			end
			if isStone or isSquirrel or not hasValue then
				return false, "Ofereça uma criatura com custo de pelo menos 1 Sangue ou 1 Osso."
			end
			if #deck.cards <= 1 then
				return false, "Você precisa manter ao menos 1 carta no baralho."
			end

			DeckService.RemoveCard(player, card.uid)
			state.completed = true
			local streak = getStreak(player)
			local winChance = if streak >= AntiLuckConfig.Events.NegativeStreakThreshold
				then math.min(AntiLuckConfig.Events.GreedChestMaxWinChance, AntiLuckConfig.Events.GreedChestBaseWinChance + streak * AntiLuckConfig.Events.GreedChestPityBonusPerStack)
				else AntiLuckConfig.Events.GreedChestBaseWinChance
			if math.random() < winChance then
				resetBadLuckStreak(player)
				local rareIds: { string } = {}
				for id, def in CardCatalog.Definitions do
					if def.rarity == "Rare" or def.race == "Rara" or (def.race :: any) == "Raro" then
						table.insert(rareIds, id)
					end
				end
				local pickId = if #rareIds > 0 then rareIds[math.random(1, #rareIds)] else "BlackGoat"
				local rareDef = CardCatalog.Get(pickId) or CardCatalog.GetRareForMap("Greed")
				if rareDef then
					local added = DeckService.AddCardFromDef(player, rareDef)
					state.rewardCard = added
					state.rewardCardName = rareDef.name
				end
				state.resultMessage = "Um bom negócio... dessa vez."
			else
				bumpBadLuckStreak(player)
				state.rewardCard = nil
				state.rewardCardName = nil
				state.resultMessage = "Nem tudo que reluz é ouro, mas tudo que reluz é meu."
			end
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "MinerToll" then
		if action == "PayToll" then
			local toll = state.minerTollAmount or computeProportionalToll(deck.gold)
			if deck.gold < toll then
				return false, `Ouro insuficiente ({deck.gold}/{toll}).`
			end
			deck.gold -= toll
			state.completed = true
			state.resultMessage = `Pedágio de {toll} moedas quitado. Ouro compra passagem.`
			return true, buildSnapshot(player, state)
		elseif action == "RefuseToll" then
			local victim = DeckService.GetMostUsedEligibleCard(player, true, true)
			if not victim then
				state.completed = true
				state.resultMessage = "Nenhuma carta elegível no baralho para carregar o Pedágio."
				return true, buildSnapshot(player, state)
			end
			table.insert(victim.sigils, "Pedágio")
			if victim.resourceType == "Free" then
				victim.resourceType = "Bones"
			end
			victim.cost += 1
			DeckService.RebuildHandAndDrawPile(deck)
			bumpBadLuckStreak(player)
			state.completed = true
			state.cursedCardUid = victim.uid
			state.cursedSigilName = "Pedágio"
			state.resultMessage = `{victim.name} recebeu o selo Pedágio (+1 de custo)!`
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "PickThreeCards" then
		if action == "PickCard" then
			local slot = tonumber(payload.slot) or 0
			local pool = state.pickThreeChoices
			if not pool or slot < 1 or slot > #pool then
				return false, "Carta inválida."
			end
			local def = pool[slot]
			local added = DeckService.AddCardFromDef(player, def)
			state.rewardCard = added
			state.rewardCardName = def.name
			state.completed = true
			state.resultMessage = `Você escolheu {def.name} para o seu baralho!`
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "CostCardChoice" then
		if action == "PickCostSlot" then
			local slot = tonumber(payload.slot) or 0
			local slots = state.costCardSlots
			if not slots or slot < 1 or slot > #slots then
				return false, "Opção de custo inválida."
			end
			local offer = slots[slot]
			local rawMatching = CardCatalog.GetNonRareByCostFilter(offer.cost, offer.resourceType)
			if #rawMatching == 0 then
				rawMatching = CardCatalog.GetAllNonRareCards()
			end
			local recent = _recentOfferIds[player.UserId]
			local matching: { CardDefinition } = {}
			if recent and #recent > 0 then
				for _, md in rawMatching do
					if table.find(recent, md.id) == nil then
						table.insert(matching, md)
					end
				end
			end
			if #matching == 0 then
				matching = rawMatching
			end
			local def = matching[math.random(1, #matching)]
			recordRecentOfferId(player, def.id)
			local added = DeckService.AddCardFromDef(player, def)
			state.rewardCard = added
			state.rewardCardName = def.name
			state.completed = true
			state.resultMessage = `É a carta {def.name}. O que você esperava?`
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "MagicCave" then
		if action == "ChooseCaveTrial" then
			local trial = tostring(payload.trial or "") :: MagicCaveChallenge
			if trial ~= "Blood" and trial ~= "Sigil" and trial ~= "Bones" then
				return false, "Desafio inválido."
			end
			state.caveChallenge = trial

			local source = table.clone(deck.cards)
			for i = #source, 2, -1 do
				local j = math.random(1, i)
				source[i], source[j] = source[j], source[i]
			end
			local drawn: { CardInstance } = {}
			if #source > 0 then
				for i = 1, 3 do
					local pick = if i <= #source then source[i] else source[((i - 1) % #source) + 1]
					table.insert(drawn, pick)
				end
			end
			state.caveDrawnCards = drawn

			local passed = (#drawn == 3)
			for _, c in drawn do
				if trial == "Blood" then
					if c.resourceType ~= "Blood" then
						passed = false
						break
					end
				elseif trial == "Sigil" then
					if not c.sigils or #c.sigils == 0 then
						passed = false
						break
					end
				elseif trial == "Bones" then
					if c.resourceType ~= "Bones" then
						passed = false
						break
					end
				end
			end

			state.cavePassed = passed
			state.completed = true
			if passed then
				local owned = DeckService.GetBlessings(player)
				local remaining: { BlessingInfo } = {}
				for _, b in CAVE_BLESSINGS do
					if table.find(owned, b.id) == nil then
						table.insert(remaining, b)
					end
				end
				if #remaining > 0 then
					local blessing = remaining[math.random(1, #remaining)]
					DeckService.AddBlessing(player, blessing.id)
					state.grantedBlessing = blessing
					state.resultMessage = `{blessing.name} absorvida no seu baralho!`
					if #DeckService.GetBlessings(player) >= #CAVE_BLESSINGS then
						MapService.ScrubMagicCaveNodes(player)
					end
				else
					state.grantedBlessing = nil
					state.blessingsExhausted = true
					state.resultMessage = "Olha só, garoto. Parece que você esgotou todos os meus estoques de bênção. É um ser muito abençoado mesmo..."
					MapService.ScrubMagicCaveNodes(player)
				end
			else
				state.grantedBlessing = nil
				state.resultMessage = "Você falhou..."
			end
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "MinerAuction" then
		if action == "PickHidden" then
			local winningSlot = math.random(1, 3)
			if payload.slot == winningSlot then
				local mapState = MapService.GetState(player)
				local activeSinId = if mapState then mapState.currentMap.sinId else nil
				local rareDef = CardCatalog.GetRareForMap(activeSinId)
				if rareDef then
					DeckService.AddCardFromDef(player, rareDef)
					state.resultMessage = `Sorte! Você revelou a carta forte: {rareDef.name}!`
				end
			else
				DeckService.AddCardFromDef(player, {
					id = "MineStone",
					name = "Pedra da Mina",
					species = "Pedra",
					race = "Selvagem",
					category = "Defender",
					illustrationId = "Turtle",
					attack = 0,
					maxHealth = 4,
					cost = 0,
					resourceType = "Free",
					sigils = {},
					rarity = "Common",
					description = "Rocha pesada e imóvel.",
				})
				state.resultMessage = "Você revelou apenas uma Pedra inútil (0/4)."
			end
			state.completed = true
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "VineGreenhouse" then
		if action == "Entwine" then
			local cardA = DeckService.FindCard(player, tostring(payload.uidA))
			local cardB = DeckService.FindCard(player, tostring(payload.uidB))
			if not cardA or not cardB or cardA.uid == cardB.uid or DeckService.IsSinCapitalCard(cardA) or DeckService.IsSinCapitalCard(cardB) then
				return false, "Escolha duas cartas elegíveis diferentes."
			end
			cardA.attack += 1
			cardA.maxHealth += 1
			cardA.currentHealth += 1
			cardB.attack += 1
			cardB.maxHealth += 1
			cardB.currentHealth += 1
			state.completed = true
			state.resultMessage = `{cardA.name} e {cardB.name} foram entrelaçadas (+1/+1 em ambas).`
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "JudgmentAltar" then
		if action == "Judge" then
			local donor = DeckService.FindCard(player, tostring(payload.donorUid))
			local noble = DeckService.FindCard(player, tostring(payload.nobleUid))
			if not donor or not noble or donor.uid == noble.uid or DeckService.IsSinCapitalCard(donor) then
				return false, "Escolha duas cartas elegíveis diferentes."
			end
			DeckService.RemoveCard(player, donor.uid)
			table.insert(noble.sigils, "Aéreo")
			state.completed = true
			state.resultMessage = `{noble.name} recebeu o selo Aéreo no Altar!`
			return true, buildSnapshot(player, state)
		end
	elseif state.kind == "EmberForge" then
		if action == "Forge" then
			local card = DeckService.FindCard(player, tostring(payload.cardUid))
			if not card or DeckService.IsSinCapitalCard(card) then
				return false, "Carta indisponível para a forja."
			end
			card.attack += 2
			table.insert(card.sigils, "Frágil")
			state.completed = true
			state.resultMessage = `{card.name} foi forjada em brasas (+2 ATQ, Frágil)!`
			return true, buildSnapshot(player, state)
		end
	end

	return false, "Ação não suportada neste evento."
end

function EventService.ResetRunFlags(player: Player)
	_visitedMagicCave[player.UserId] = nil
	_visitedRomeoJuliet[player.UserId] = nil
	_visitedJealousy[player.UserId] = nil
	_badLuckStreak[player.UserId] = nil
	_recentOfferIds[player.UserId] = nil
end

function EventService.ClearPlayer(player: Player)
	_activeEvents[player.UserId] = nil
	_lastNegativeCount[player.UserId] = nil
	_badLuckStreak[player.UserId] = nil
	_recentOfferIds[player.UserId] = nil
	_visitedMagicCave[player.UserId] = nil
	_visitedRomeoJuliet[player.UserId] = nil
	_visitedJealousy[player.UserId] = nil
end

return EventService
