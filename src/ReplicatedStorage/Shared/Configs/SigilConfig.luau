--!strict

export type SigilDefinition = {
	id: string,
	name: string,
	description: string,
	stackable: boolean,
	incompatibleWith: { string },
	priority: number,
}

local SigilConfig = {}

SigilConfig.Definitions = {
	Conforto = {
		id = "Conforto",
		name = "Conforto",
		description = "Se não houver nenhuma carta à frente, ganha +1 de vida temporária na batalha.",
		stackable = true,
		incompatibleWith = {},
		priority = 10,
	},
	["Evolução"] = {
		id = "Evolução",
		name = "Evolução",
		description = "Após sobreviver 2 turnos no tabuleiro, evolui (+1 ataque, +2 vida) até o fim da batalha.",
		stackable = false,
		incompatibleWith = {},
		priority = 15,
	},
	["Ataque Duplo"] = {
		id = "Ataque Duplo",
		name = "Ataque Duplo",
		description = "Ataca os dois espaços adjacentes à frente, estejam vazios ou ocupados.",
		stackable = false,
		incompatibleWith = {},
		priority = 20,
	},
	["Quebra Ossos"] = {
		id = "Quebra Ossos",
		name = "Quebra Ossos",
		description = "Gera +1 Osso adicional ao final do turno.",
		stackable = true,
		incompatibleWith = {},
		priority = 25,
	},
	Coragem = {
		id = "Coragem",
		name = "Coragem",
		description = "Aumenta em +1 o ataque dos aliados em espaços adjacentes enquanto permanecer vivo.",
		stackable = true,
		incompatibleWith = {},
		priority = 30,
	},
	["Aéreo"] = {
		id = "Aéreo",
		name = "Aéreo",
		description = "Ataca diretamente o oponente, ignorando cartas à frente.",
		stackable = false,
		incompatibleWith = {},
		priority = 35,
	},
	Medo = {
		id = "Medo",
		name = "Medo",
		description = "A carta do oponente à frente perde -1 de ataque enquanto esta permanecer diante dela.",
		stackable = true,
		incompatibleWith = {},
		priority = 40,
	},
	-- Negative event sigils
	["Frágil"] = {
		id = "Frágil",
		name = "Frágil",
		description = "Morre depois de realizar um ataque.",
		stackable = false,
		incompatibleWith = {},
		priority = 50,
	},
	Maldita = {
		id = "Maldita",
		name = "Maldita",
		description = "Causa 1 ponto de dano na própria balança quando morre.",
		stackable = true,
		incompatibleWith = {},
		priority = 55,
	},
} :: { [string]: SigilDefinition }

function SigilConfig.Get(id: string): SigilDefinition?
	return SigilConfig.Definitions[id]
end

function SigilConfig.AreCompatible(sigilA: string, sigilB: string): boolean
	local defA = SigilConfig.Definitions[sigilA]
	local defB = SigilConfig.Definitions[sigilB]
	if not defA or not defB then
		return false
	end
	if sigilA == sigilB and not defA.stackable then
		return false
	end
	for _, inc in defA.incompatibleWith do
		if inc == sigilB then
			return false
		end
	end
	for _, inc in defB.incompatibleWith do
		if inc == sigilA then
			return false
		end
	end
	return true
end

return table.freeze(SigilConfig)
