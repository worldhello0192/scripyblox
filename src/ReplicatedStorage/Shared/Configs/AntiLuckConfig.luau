--!strict

--[[
	Configuração centralizada do sistema Anti-Azar (Bad Luck Protection).
	Ajuste os limiares e pesos abaixo para balancear proteção contra má sorte extrema
	sem remover a tensão ou imprevisibilidade das runs.
]]
local AntiLuckConfig = {
	OpeningHand = {
		-- Garante que ao menos 1 das 2 cartas aleatórias iniciais seja jogável nos turnos 1-2
		MinGuaranteedPlayableRandomCards = 1,
		MaxTurn12BloodCost = 2, -- <= 2 Sangue (jogável já no Turno 1 usando os 2 Esquilos fixos)
		MaxTurn12BoneCost = 1, -- <= initialBones + MaxTurn12BoneCost (ex: custo 1 Osso após 1 abate/sacrifício)
	},

	CombatDraw = {
		-- Pity de compra do monte: após N compras sem carta barata/jogável ou com sinergia, aumenta o peso delas
		PityThreshold = 3,
		LowCostMaxBlood = 2,
		LowCostMaxBonesBuffer = 1, -- <= ossos atuais + 1
		PlayableWeightBoost = 3.2,
		SynergyWeightBoost = 2.2,

		-- Controle de repetição: penaliza cartas idênticas às últimas K puxadas quando há outras opções
		RepeatPenaltyMultiplier = 0.18,
		RecentRepeatWindow = 2,
	},

	Events = {
		-- Pity em eventos de risco/sorte após M resultados negativos seguidos
		NegativeStreakThreshold = 2,
		GreedChestBaseWinChance = 0.50,
		GreedChestPityBonusPerStack = 0.22, -- Ex: 2 falhas -> +44% (94%, limitado pelo MaxWinChance)
		GreedChestMaxWinChance = 0.92,
		CampfireRiskReductionPerStack = 14, -- Redução percentual de risco na fogueira durante maré de azar
		CampfireMinRiskPercent = 10,
		MaxConsecutiveNegativeEvents = 1, -- Evita 2+ eventos negativos gerais consecutivos
		RecentCardOfferWindow = 6, -- Evita repetir as mesmas cartas em escolhas consecutivas de eventos
	},

	Protection = {
		-- Nunca permitir que obstáculos punitivos (ex: Pedra de Ouro) bloqueiem o último espaço livre
		MinOpenPlayerLanesAfterObstacle = 1,
		-- Evita que o Pedágio amaldiçoe a única carta jogável barata do baralho
		ProtectMinimumPlayableDeckCard = true,
	},

	Map = {
		-- Ocasionalmente expande uma linha de 2 colunas para um 3º caminho conectado
		ThirdBranchChance = 0.42,
		-- Evita repetir o mesmo tipo de nó (ex: Luta na esquerda e Luta na direita) na mesma fileira
		PreventDuplicateKindsInRow = true,
		-- Evita repetir o mesmo evento punitivo/risco em fileiras adjacentes
		AvoidAdjacentEventRepeats = true,
	},
}

return table.freeze(AntiLuckConfig)
