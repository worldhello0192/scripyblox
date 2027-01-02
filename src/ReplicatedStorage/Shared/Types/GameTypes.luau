--!strict

export type DifficultyId = "Easy" | "Medium" | "Hard" | "Insane"

export type DifficultyModifiers = {
	enemyHealthMultiplier: number,
	enemyAttackMultiplier: number,
	resourceMultiplier: number,
	negativeEventWeight: number,
	bossExtraPatterns: boolean,
	forgivingBosses: boolean,
	startingCandles: number,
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
	| "Map"
	| "Combat"
	| "Event"

export type EventKind =
	"Campfire"
	| "Shop"
	| "SacrificeSigil"
	| "Merge"
	| "Shred"
	| "StatLoss"
	| "NegativeSigil"
	| "MossBank"
	| "BanquetTable"
	| "WaterMirror"
	| "MinerAuction"
	| "GreedChest"
	| "MinerToll"
	| "PickThreeCards"
	| "CostCardChoice"
	| "MagicCave"
	| "VineGreenhouse"
	| "JudgmentAltar"
	| "EmberForge"
	| "RomeoJuliet"
	| "Jealousy"

export type ShopOffer = {
	offerId: string,
	card: CardDefinition,
	price: number,
	purchased: boolean,
}

export type MagicCaveChallenge = "Blood" | "Sigil" | "Bones"

export type BlessingId =
	| "SquirrelBlessing"
	| "TricksterBlessing"
	| "GoatBloodBlessing"
	| "BoneLordBlessing"

export type BlessingInfo = {
	id: BlessingId,
	name: string,
	description: string,
}

export type CostSlotOffer = {
	cost: number,
	resourceType: ResourceType,
	label: string,
}

export type ActiveEventSnapshot = {
	kind: EventKind,
	title: string,
	description: string,
	gold: number,
	deck: { CardInstance },
	campfireAttempt: number?,
	campfireRiskPercent: number?,
	shopOffers: { ShopOffer }?,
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

export type CombatPhase = "Draw" | "Action" | "Resolving" | "Victory" | "Defeat"

export type CombatEvent = {
	kind: "Play" | "Sacrifice" | "Attack" | "Damage" | "Death" | "Scale" | "Sigil" | "Turn" | "BossDialogue",
	side: "Player" | "Enemy",
	lane: number?,
	targetKind: ("Card" | "Direct")?,
	targetLane: number?,
	remainingHealth: number?,
	amount: number?,
	sigil: string?,
	text: string?,
}

export type GreedTollOffer = {
	reason: "TurnTax" | "BloodCard",
	cardName: string?,
	cardUid: string?,
	lane: number?,
	goldCost: number,
	boneCost: number,
	canPayGold: boolean,
	canPayBones: boolean,
}

export type GreedSaleItem = {
	uid: string,
	card: CardInstance,
	price: number,
	source: "Hand" | "DrawPile" | "Board" | "Deck",
}

export type GreedSaleOffer = {
	promptText: string,
	items: { GreedSaleItem },
}

export type EnvyCopyOffer = {
	lane: number,
	cardUid: string,
	cardName: string,
	targetName: string,
	sigils: { string },
}

export type CombatSnapshot = {
	turn: number,
	phase: CombatPhase,
	balance: number, -- +5 Player wins, -5 Enemy wins
	blood: number,
	catBlood: number?,
	bones: number,
	candles: number?,
	maxCandles: number?,
	hasDrawnThisTurn: boolean,
	drawPileCount: number,
	hand: { CardInstance },
	playerLanes: { [number]: CardInstance? },
	enemyLanes: { [number]: CardInstance? },
	enemyQueue: { [number]: CardInstance? },
	isBoss: boolean?,
	bossSinId: string?,
	bossName: string?,
	bossPhase: number?,
	isAmbush: boolean?,
	totemKind: ("Wolf" | "Bird" | "Bear" | "Rare")?,
	totemName: string?,
	totemSigil: string?,
	mapSinId: string?,
	sleepingUids: { [string]: boolean }?,
	exhaustedSacrificeUids: { [string]: boolean }?,
	bleedingUids: { [string]: boolean }?,
	poisonStacks: { [string]: number }?,
	investCounts: { [string]: number }?,
	shieldedUids: { [string]: boolean }?,
	burrowedUids: { [string]: boolean }?,
	pendingTutorPick: boolean?,
	pendingEnvyCopy: EnvyCopyOffer?,
	gold: number?,
	goldAwarded: number?,
	greedVaultPoints: number?,
	pendingGreedToll: GreedTollOffer?,
	pendingGreedSale: GreedSaleOffer?,
	blessings: { BlessingId }?,
	drawPilePreview: { CardInstance }?,
	events: { CombatEvent },
}

export type MapNodeKind =
	"Start"
	| "Combat"
	| "ModifiedCombat"
	| "Campfire"
	| "Shop"
	| "Event"
	| "Boss"

export type MapNode = {
	id: string,
	row: number,
	col: number,
	kind: MapNodeKind,
	label: string,
	nextIds: { string },
	visited: boolean,
}

export type MapGraph = {
	mapIndex: number, -- 1..7
	sinId: string,
	title: string,
	subtitle: string,
	accentColor: Color3,
	nodes: { [string]: MapNode },
	nodeOrder: { string },
	currentNodeId: string,
	totalRows: number,
}

export type RunMapState = {
	mapOrder: { string },
	currentMapIndex: number,
	currentMap: MapGraph,
	runCompleted: boolean,
	candles: number,
	maxCandles: number,
}

export type ResourceType = "Free" | "Blood" | "Bones" | "Gold"
export type CardCategory = "Predator" | "Defender" | "Specialist" | "Sacrifice" | "Mystic"
export type CardRarity = "Common" | "Uncommon" | "Rare" | "Mythic" | "SinCapital"

export type StatModifier = {
	id: string,
	attackDelta: number,
	healthDelta: number,
	source: string,
}

export type CardRace = "Selvagem" | "Ave" | "Sacrifício" | "Rara" | "Raro" | "Inseto" | "Anfíbio" | "Répteis" | "Aquático" | "Fome" | "Caverna" | "Pecado Capital"

export type CardDefinition = {
	id: string,
	name: string,
	species: string,
	race: CardRace?,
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
	sourceUid: string?,
	definitionId: string,
	name: string,
	species: string,
	race: CardRace?,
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
	bondGroupId: string?,
	permanentModifiers: { StatModifier },
	temporaryModifiers: { StatModifier },
}

export type IllustrationOption = {
	id: string,
	name: string,
	species: string,
	race: CardRace?,
	category: CardCategory,
	accentColor: Color3,
	motif: string,
	imageAssetId: string?,
}

export type TutorialStepId =
	"Apresentacao"
	| "AtaqueEVida"
	| "Balanca"
	| "CompraDeCartas"
	| "RecursosESacrificios"
	| "ColocandoNoTabuleiro"
	| "SistemaDeTurnos"
	| "SistemaDeAtaque"
	| "MorteEOssos"
	| "Sigilos"
	| "CombateFinal"
	| "Conclusao"

export type TutorialActionType =
	"SelectHandCard"
	| "DrawCard"
	| "PlayCard"
	| "SacrificeLane"
	| "EndTurn"
	| "AcknowledgeStep"

export type TutorialStepState = {
	stepId: TutorialStepId,
	stepIndex: number,
	totalSteps: number,
	title: string,
	objectiveText: string,
	instructionText: string,
	subPhase: number?,
	highlightTarget: string?,
	allowedActions: { TutorialActionType },
	requiredCardId: string?,
	requiredLane: number?,
	dialogueOnly: boolean,
	completed: boolean,
	tutorialWon: boolean?,
	reactionKind: ("Prompt" | "Success" | "Error" | "BigPlay" | "Hint")?,
	reactionText: string?,
}

return nil
