--!strict

local EventConfig = {}

-- Campfire risk table: 1st 15%, 2nd 30%, 3rd 45%, 4th 60%, 5th 75%, 6th 90%
EventConfig.CampfireRiskByAttempt = {
	[1] = 15,
	[2] = 30,
	[3] = 45,
	[4] = 60,
	[5] = 75,
	[6] = 90,
}

EventConfig.Categories = {
	SacrificeSigil = "Positive",
	Merge = "Positive",
	PickThreeCards = "Positive",
	CostCardChoice = "Positive",
	MagicCave = "Positive",
	Campfire = "Risk",
	Shred = "Negative",
	StatLoss = "Negative",
	NegativeSigil = "Negative",
	RomeoJuliet = "Positive",
	Jealousy = "Positive",
}

EventConfig.GeneralEventPool = {
	"SacrificeSigil",
	"Merge",
	"PickThreeCards",
	"CostCardChoice",
	"MagicCave",
	"RomeoJuliet",
	"Jealousy",
	"Shred",
	"StatLoss",
	"NegativeSigil",
}

EventConfig.MaxMergedAttack = 15
EventConfig.MaxMergedHealth = 30

return table.freeze(EventConfig)
