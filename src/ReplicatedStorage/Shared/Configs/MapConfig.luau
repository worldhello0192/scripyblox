--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)

export type MapThemeDefinition = {
	id: string,
	title: string,
	subtitle: string,
	exclusiveEvent: string,
	accentColor: Color3,
}

local MapConfig = {}

MapConfig.UnlockedOrder = { "Sloth", "Gluttony", "Envy", "Greed" }
MapConfig.UnlockedSins = {
	Sloth = true,
	Gluttony = true,
	Envy = true,
	Greed = true,
} :: { [string]: boolean }

MapConfig.MiddlePool = { "Envy", "Greed" }

MapConfig.Themes = {
	Sloth = {
		id = "Sloth",
		title = "Mapa I — Preguiça",
		subtitle = "Floresta escura, trilhas de lama e criaturas adormecidas.",
		exclusiveEvent = "Banco de Musgo",
		accentColor = ThemeConfig.SinColors.Sloth,
	},
	Gluttony = {
		id = "Gluttony",
		title = "Mapa II — Gula",
		subtitle = "Deserto deteriorado, ossos e a Mesa do Banquete.",
		exclusiveEvent = "Mesa do Banquete",
		accentColor = ThemeConfig.SinColors.Gluttony,
	},
	Envy = {
		id = "Envy",
		title = "Inveja",
		subtitle = "Águas escuras, neblina e reflexos distorcidos.",
		exclusiveEvent = "Espelho d'Água",
		accentColor = ThemeConfig.SinColors.Envy,
	},
	Greed = {
		id = "Greed",
		title = "Avareza",
		subtitle = "Mina subterrânea, trilhos enferrujados e tributos.",
		exclusiveEvent = "Pedágio do Mineiro",
		accentColor = ThemeConfig.SinColors.Greed,
	},
	Lust = {
		id = "Lust",
		title = "Luxúria",
		subtitle = "Jardim de espinhos, vinhas vermelhas e vínculos.",
		exclusiveEvent = "Estufa de Vinhas",
		accentColor = ThemeConfig.SinColors.Lust,
	},
	Pride = {
		id = "Pride",
		title = "Orgulho",
		subtitle = "Catedral abandonada, mármore rachado e velas enormes.",
		exclusiveEvent = "Altar do Julgamento",
		accentColor = ThemeConfig.SinColors.Pride,
	},
	Wrath = {
		id = "Wrath",
		title = "Mapa VII — Ira",
		subtitle = "Campo de batalha queimado, cinzas e fúria.",
		exclusiveEvent = "Forja em Brasas",
		accentColor = ThemeConfig.SinColors.Wrath,
	},
} :: { [string]: MapThemeDefinition }

function MapConfig.Get(id: string): MapThemeDefinition?
	return MapConfig.Themes[id]
end

function MapConfig.IsSinUnlocked(id: any): boolean
	return type(id) == "string" and MapConfig.UnlockedSins[id] == true
end

return table.freeze(MapConfig)
