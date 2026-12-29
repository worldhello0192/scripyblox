--!strict

export type DifficultyId = "Easy" | "Medium" | "Hard" | "Insane"

export type DifficultyModifiers = {
	enemyHealthMultiplier: number,
	enemyAttackMultiplier: number,
	resourceMultiplier: number,
	negativeEventWeight: number,
	bossExtraPatterns: boolean,
	forgivingBosses: boolean,
}

export type DifficultyDefinition = {
	id: DifficultyId,
	name: string,
	tarotTitle: string,
	description: string,
	accentColor: Color3,
	glowColor: Color3,
	motif: "Rabbit" | "Scales" | "Scythe" | "Eye",
	hasEyeInstability: boolean,
	modifiers: DifficultyModifiers,
}

export type PlayerSettings = {
	masterVolume: number,
	musicVolume: number,
	sfxVolume: number,
	graphicsQuality: number, -- 1 = Low, 2 = Medium, 3 = High
	cameraSensitivity: number, -- 0.25 .. 2.0
	extraVisualEffects: boolean,
}

export type PlayerStats = {
	runsStarted: number,
	runsWon: number,
	bossesDefeated: number,
	highestMapReached: number,
}

export type PlayerSaveData = {
	version: number,
	settings: PlayerSettings,
	stats: PlayerStats,
	unlocks: { [string]: boolean },
}

export type ClientScreenState =
	"Menu"
	| "Settings"
	| "Credits"
	| "Difficulty"
	| "DeckBuilder"
	| "DeckReady"

export type ResourceType = "Free" | "Blood" | "Bones"
export type CardCategory = "Predator" | "Defender" | "Specialist" | "Sacrifice" | "Mystic"
export type CardRarity = "Common" | "Uncommon" | "Rare" | "Mythic"

export type StatModifier = {
	id: string,
	attackDelta: number,
	healthDelta: number,
	source: string,
}

export type CardDefinition = {
	id: string,
	name: string,
	species: string,
	category: CardCategory,
	illustrationId: string,
	attack: number,
	maxHealth: number,
	cost: number,
	resourceType: ResourceType,
	sigils: { string },
	rarity: CardRarity,
	description: string,
}

export type CardInstance = {
	uid: string,
	definitionId: string,
	name: string,
	species: string,
	category: CardCategory,
	illustrationId: string,
	attack: number,
	maxHealth: number,
	currentHealth: number,
	cost: number,
	resourceType: ResourceType,
	sigils: { string },
	rarity: CardRarity,
	description: string,
	permanentModifiers: { StatModifier },
	temporaryModifiers: { StatModifier },
}

export type IllustrationOption = {
	id: string,
	name: string,
	species: string,
	category: CardCategory,
	accentColor: Color3,
	motif: "Wolf" | "Raven" | "Serpent" | "Turtle" | "Spider" | "Owl" | "Boar" | "Squirrel" | "Griffin",
}

return nil
