--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type CardDefinition = GameTypes.CardDefinition

local EnemyCatalog = {}

EnemyCatalog.Pool = {
	{
		id = "Enemy_Slug",
		name = "Lesma Sombria",
		species = "Lesma",
		category = "Defender",
		illustrationId = "Turtle",
		attack = 1,
		maxHealth = 2,
		cost = 1,
		resourceType = "Bones",
		sigils = {},
		rarity = "Common",
		description = "Criatura lenta e pegajosa.",
	},
	{
		id = "Enemy_Rat",
		name = "Rato Faminto",
		species = "Rato",
		category = "Sacrifice",
		illustrationId = "Squirrel",
		attack = 1,
		maxHealth = 1,
		cost = 1,
		resourceType = "Bones",
		sigils = {},
		rarity = "Common",
		description = "Pequeno, ágil e traiçoeiro.",
	},
	{
		id = "Enemy_Wolf",
		name = "Lobo Faminto",
		species = "Lobo",
		category = "Predator",
		illustrationId = "Wolf",
		attack = 2,
		maxHealth = 2,
		cost = 2,
		resourceType = "Blood",
		sigils = {},
		rarity = "Common",
		description = "Ataca sem hesitar.",
	},
	{
		id = "Enemy_Raven",
		name = "Corvo de Cinzas",
		species = "Corvo",
		category = "Specialist",
		illustrationId = "Raven",
		attack = 1,
		maxHealth = 2,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Voo" },
		rarity = "Common",
		description = "Sobrevoa bloqueadores comuns.",
	},
	{
		id = "Enemy_Turtle",
		name = "Casco Espinhoso",
		species = "Tartaruga",
		category = "Defender",
		illustrationId = "Turtle",
		attack = 1,
		maxHealth = 3,
		cost = 2,
		resourceType = "Blood",
		sigils = { "Espinhos" },
		rarity = "Uncommon",
		description = "Fere quem ousa atacá-lo.",
	},
	{
		id = "Enemy_Serpent",
		name = "Víbora de Tinta",
		species = "Serpente",
		category = "Predator",
		illustrationId = "Serpent",
		attack = 2,
		maxHealth = 1,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Frágil" },
		rarity = "Common",
		description = "Mordida rápida e descartável.",
	},
} :: { CardDefinition }

return table.freeze(EnemyCatalog)
