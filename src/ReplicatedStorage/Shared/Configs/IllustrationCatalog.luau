--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type IllustrationOption = GameTypes.IllustrationOption

local IllustrationCatalog = {}

IllustrationCatalog.Options = {
	Wolf = {
		id = "Wolf",
		name = "Lobo",
		species = "Lobo",
		race = "Selvagem",
		category = "Predator",
		accentColor = Color3.fromRGB(168, 158, 148),
		motif = "Wolf",
	},
	Goat = {
		id = "Goat",
		name = "Bode",
		species = "Bode",
		race = "Selvagem",
		category = "Defender",
		accentColor = Color3.fromRGB(178, 162, 134),
		motif = "Goat",
	},
	WolfCub = {
		id = "WolfCub",
		name = "Lobo filhote",
		species = "Lobo",
		race = "Selvagem",
		category = "Predator",
		accentColor = Color3.fromRGB(192, 174, 152),
		motif = "WolfCub",
	},
	Fox = {
		id = "Fox",
		name = "Raposa",
		species = "Raposa",
		race = "Selvagem",
		category = "Predator",
		accentColor = Color3.fromRGB(198, 114, 58),
		motif = "Fox",
	},
	Fennec = {
		id = "Fennec",
		name = "Feneco",
		species = "Feneco",
		race = "Selvagem",
		category = "Specialist",
		accentColor = Color3.fromRGB(224, 190, 128),
		motif = "Fennec",
	},
	Raccoon = {
		id = "Raccoon",
		name = "Guaxinim",
		species = "Guaxinim",
		race = "Selvagem",
		category = "Specialist",
		accentColor = Color3.fromRGB(144, 144, 150),
		motif = "Raccoon",
	},
	Bear = {
		id = "Bear",
		name = "Urso",
		species = "Urso",
		race = "Selvagem",
		category = "Predator",
		accentColor = Color3.fromRGB(134, 92, 64),
		motif = "Bear",
	},
	Lion = {
		id = "Lion",
		name = "Leão",
		species = "Leão",
		race = "Selvagem",
		category = "Predator",
		accentColor = Color3.fromRGB(214, 158, 68),
		motif = "Lion",
	},
	Turtle = {
		id = "Turtle",
		name = "Tartaruga",
		species = "Tartaruga",
		race = "Selvagem",
		category = "Defender",
		accentColor = Color3.fromRGB(118, 146, 104),
		motif = "Turtle",
	},
	Sparrow = {
		id = "Sparrow",
		name = "Pardal",
		species = "Pardal",
		race = "Ave",
		category = "Specialist",
		accentColor = Color3.fromRGB(168, 138, 108),
		motif = "Sparrow",
	},
	Curio = {
		id = "Curio",
		name = "Curió",
		species = "Curió",
		race = "Ave",
		category = "Specialist",
		accentColor = Color3.fromRGB(146, 86, 68),
		motif = "Curio",
	},
	Hawk = {
		id = "Hawk",
		name = "Gavião",
		species = "Gavião",
		race = "Ave",
		category = "Predator",
		accentColor = Color3.fromRGB(122, 132, 148),
		motif = "Hawk",
	},
	Squirrel = {
		id = "Squirrel",
		name = "Esquilo",
		species = "Esquilo",
		race = "Sacrifício",
		category = "Sacrifice",
		accentColor = Color3.fromRGB(186, 148, 108),
		motif = "Squirrel",
	},
	BlackGoat = {
		id = "BlackGoat",
		name = "Cabra Preta",
		species = "Cabra",
		race = "Rara",
		category = "Sacrifice",
		accentColor = Color3.fromRGB(72, 134, 212),
		motif = "BlackGoat",
	},
	BlackCat = {
		id = "BlackCat",
		name = "Gato Preto",
		species = "Gato",
		race = "Rara",
		category = "Sacrifice",
		accentColor = Color3.fromRGB(228, 178, 92),
		motif = "BlackCat",
	},
	-- Gluttony Desert Map Illustrations (exclusive to Gluttony map)
	Pig = {
		id = "Pig",
		name = "Porco",
		species = "Porco",
		race = "Raro",
		category = "Predator",
		accentColor = Color3.fromRGB(194, 134, 118),
		motif = "Pig",
	},
	Wolverine = {
		id = "Wolverine",
		name = "Carcaju",
		species = "Carcaju",
		race = "Selvagem",
		category = "Predator",
		accentColor = Color3.fromRGB(132, 92, 62),
		motif = "Wolverine",
	},
	Fly = {
		id = "Fly",
		name = "Mosca",
		species = "Mosca",
		race = "Inseto",
		category = "Sacrifice",
		accentColor = Color3.fromRGB(108, 116, 102),
		motif = "Fly",
	},
	Grasshopper = {
		id = "Grasshopper",
		name = "Gafanhoto",
		species = "Gafanhoto",
		race = "Inseto",
		category = "Predator",
		accentColor = Color3.fromRGB(154, 166, 92),
		motif = "Grasshopper",
	},
	Frog = {
		id = "Frog",
		name = "Sapo",
		species = "Sapo",
		race = "Anfíbio",
		category = "Defender",
		accentColor = Color3.fromRGB(112, 138, 86),
		motif = "Frog",
	},
	Starvation = {
		id = "Starvation",
		name = "Fome",
		species = "Fome",
		race = "Fome",
		category = "Predator",
		accentColor = Color3.fromRGB(162, 118, 74),
		motif = "Starvation",
	},
	-- Envy Phase 2 Amalgam Anomaly Variants (randomized grotesque forms)
	EnvyAmalgam1 = {
		id = "EnvyAmalgam1",
		name = "Amálgama",
		species = "Anomalia",
		race = "Anomalia",
		category = "Predator",
		accentColor = Color3.fromRGB(84, 152, 108),
		motif = "EnvyAmalgam1",
	},
	EnvyAmalgam2 = {
		id = "EnvyAmalgam2",
		name = "Quimera",
		species = "Anomalia",
		race = "Anomalia",
		category = "Predator",
		accentColor = Color3.fromRGB(124, 92, 168),
		motif = "EnvyAmalgam2",
	},
	EnvyAmalgam3 = {
		id = "EnvyAmalgam3",
		name = "Distorção",
		species = "Anomalia",
		race = "Anomalia",
		category = "Predator",
		accentColor = Color3.fromRGB(68, 168, 134),
		motif = "EnvyAmalgam3",
	},
	EnvyAmalgam4 = {
		id = "EnvyAmalgam4",
		name = "Aberração",
		species = "Anomalia",
		race = "Anomalia",
		category = "Predator",
		accentColor = Color3.fromRGB(142, 74, 138),
		motif = "EnvyAmalgam4",
	},
} :: { [string]: IllustrationOption }

IllustrationCatalog.StarterPool = {
	"Wolf",
	"Goat",
	"WolfCub",
	"Fox",
	"Fennec",
	"Raccoon",
	"Bear",
	"Lion",
	"Turtle",
	"Sparrow",
	"Curio",
	"Hawk",
}

function IllustrationCatalog.Get(id: string): IllustrationOption?
	return IllustrationCatalog.Options[id]
end

function IllustrationCatalog.IsValid(id: any): boolean
	return type(id) == "string" and IllustrationCatalog.Options[id] ~= nil
end

return table.freeze(IllustrationCatalog)
