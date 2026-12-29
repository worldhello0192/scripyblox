--!strict

local GameTypes = require(script.Parent.Parent.Types.GameTypes)

type DifficultyId = GameTypes.DifficultyId
type DifficultyDefinition = GameTypes.DifficultyDefinition

local DifficultyConfig = {}

DifficultyConfig.Order = { "Easy", "Medium", "Hard", "Insane" } :: { DifficultyId }

DifficultyConfig.Definitions = {
	Easy = {
		id = "Easy",
		name = "Fácil",
		tarotTitle = "O Coelho",
		description = "Inimigos menos resistentes, mais recursos e eventos negativos raros.",
		accentColor = Color3.fromRGB(76, 175, 106),
		glowColor = Color3.fromRGB(110, 220, 140),
		motif = "Rabbit",
		hasEyeInstability = false,
		modifiers = {
			enemyHealthMultiplier = 0.65,
			enemyAttackMultiplier = 0.65,
			resourceMultiplier = 1.25,
			negativeEventWeight = 0.6,
			bossExtraPatterns = false,
			forgivingBosses = true,
			startingCandles = 3,
		},
	},
	Medium = {
		id = "Medium",
		name = "Médio",
		tarotTitle = "A Justiça",
		description = "Atributos normais, recompensas padrão e frequência equilibrada.",
		accentColor = Color3.fromRGB(224, 184, 68),
		glowColor = Color3.fromRGB(255, 215, 100),
		motif = "Scales",
		hasEyeInstability = false,
		modifiers = {
			enemyHealthMultiplier = 0.78,
			enemyAttackMultiplier = 0.75,
			resourceMultiplier = 1.0,
			negativeEventWeight = 1.0,
			bossExtraPatterns = false,
			forgivingBosses = false,
			startingCandles = 2,
		},
	},
	Hard = {
		id = "Hard",
		name = "Difícil",
		tarotTitle = "A Morte",
		description = "Inimigos mais resistentes, menos recursos e chefes com padrões extras.",
		accentColor = Color3.fromRGB(196, 48, 54),
		glowColor = Color3.fromRGB(240, 72, 78),
		motif = "Scythe",
		hasEyeInstability = false,
		modifiers = {
			enemyHealthMultiplier = 1.0,
			enemyAttackMultiplier = 0.95,
			resourceMultiplier = 0.85,
			negativeEventWeight = 1.35,
			bossExtraPatterns = true,
			forgivingBosses = false,
			startingCandles = 2,
		},
	},
	Insane = {
		id = "Insane",
		name = "Insano",
		tarotTitle = "O Olho",
		description = "Inimigos implacáveis, recursos escassos e eventos hostis frequentes.",
		accentColor = Color3.fromRGB(156, 78, 214),
		glowColor = Color3.fromRGB(194, 118, 255),
		motif = "Eye",
		hasEyeInstability = true,
		modifiers = {
			enemyHealthMultiplier = 1.25,
			enemyAttackMultiplier = 1.15,
			resourceMultiplier = 0.7,
			negativeEventWeight = 1.75,
			bossExtraPatterns = true,
			forgivingBosses = false,
			startingCandles = 1,
		},
	},
} :: { [DifficultyId]: DifficultyDefinition }

function DifficultyConfig.Get(id: string): DifficultyDefinition?
	return DifficultyConfig.Definitions[id :: DifficultyId]
end

function DifficultyConfig.IsValid(id: any): boolean
	return type(id) == "string" and DifficultyConfig.Definitions[id :: DifficultyId] ~= nil
end

return table.freeze(DifficultyConfig)
