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

return nil
