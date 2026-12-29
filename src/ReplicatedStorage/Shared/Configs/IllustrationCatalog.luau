--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type IllustrationOption = GameTypes.IllustrationOption

local IllustrationCatalog = {}

IllustrationCatalog.Options = {
	Wolf = {
		id = "Wolf",
		name = "Lobo Cinzento",
		species = "Lobo",
		category = "Predator",
		accentColor = Color3.fromRGB(168, 158, 148),
		motif = "Wolf",
	},
	Raven = {
		id = "Raven",
		name = "Corvo Agourento",
		species = "Corvo",
		category = "Specialist",
		accentColor = Color3.fromRGB(116, 134, 166),
		motif = "Raven",
	},
	Serpent = {
		id = "Serpent",
		name = "Serpente de Tinta",
		species = "Serpente",
		category = "Predator",
		accentColor = Color3.fromRGB(98, 158, 108),
		motif = "Serpent",
	},
	Turtle = {
		id = "Turtle",
		name = "Tartaruga Antiga",
		species = "Tartaruga",
		category = "Defender",
		accentColor = Color3.fromRGB(118, 146, 104),
		motif = "Turtle",
	},
	Spider = {
		id = "Spider",
		name = "Aranha Tecelã",
		species = "Aranha",
		category = "Specialist",
		accentColor = Color3.fromRGB(154, 108, 132),
		motif = "Spider",
	},
	Owl = {
		id = "Owl",
		name = "Coruja Noturna",
		species = "Coruja",
		category = "Specialist",
		accentColor = Color3.fromRGB(196, 174, 128),
		motif = "Owl",
	},
	Boar = {
		id = "Boar",
		name = "Javali Feroz",
		species = "Javali",
		category = "Predator",
		accentColor = Color3.fromRGB(166, 98, 76),
		motif = "Boar",
	},
	Squirrel = {
		id = "Squirrel",
		name = "Esquilo Pálido",
		species = "Esquilo",
		category = "Sacrifice",
		accentColor = Color3.fromRGB(186, 148, 108),
		motif = "Squirrel",
	},
	Griffin = {
		id = "Griffin",
		name = "Grifo Sombrio",
		species = "Grifo",
		category = "Mystic",
		accentColor = Color3.fromRGB(214, 176, 86),
		motif = "Griffin",
	},
} :: { [string]: IllustrationOption }

IllustrationCatalog.StarterPool = {
	"Wolf",
	"Raven",
	"Serpent",
	"Turtle",
	"Spider",
	"Owl",
	"Boar",
	"Griffin",
}

function IllustrationCatalog.Get(id: string): IllustrationOption?
	return IllustrationCatalog.Options[id]
end

function IllustrationCatalog.IsValid(id: any): boolean
	return type(id) == "string" and IllustrationCatalog.Options[id] ~= nil
end

return table.freeze(IllustrationCatalog)
