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
	Voo = {
		id = "Voo",
		name = "Voo",
		description = "Ignora bloqueadores terrestres e ataca diretamente a balança.",
		stackable = false,
		incompatibleWith = { "Escavação" },
		priority = 10,
	},
	Investida = {
		id = "Investida",
		name = "Investida",
		description = "Ataca imediatamente ao entrar em campo.",
		stackable = false,
		incompatibleWith = {},
		priority = 15,
	},
	Espinhos = {
		id = "Espinhos",
		name = "Espinhos",
		description = "Devolve 1 de dano ao atacante quando recebe ataque.",
		stackable = true,
		incompatibleWith = {},
		priority = 20,
	},
	["Regeneração"] = {
		id = "Regeneração",
		name = "Regeneração",
		description = "Recupera 1 de vida no início do turno do dono.",
		stackable = true,
		incompatibleWith = {},
		priority = 25,
	},
	["Escavação"] = {
		id = "Escavação",
		name = "Escavação",
		description = "Move-se para uma coluna adjacente livre após atacar.",
		stackable = false,
		incompatibleWith = { "Voo" },
		priority = 30,
	},
	["Caçador"] = {
		id = "Caçador",
		name = "Caçador",
		description = "Pode atacar uma coluna adjacente se a coluna oposta estiver vazia.",
		stackable = false,
		incompatibleWith = {},
		priority = 35,
	},
	Devorador = {
		id = "Devorador",
		name = "Devorador",
		description = "Ganha +1 de ataque e +1 de vida ao abater uma criatura.",
		stackable = false,
		incompatibleWith = {},
		priority = 40,
	},
	["Multiplicação"] = {
		id = "Multiplicação",
		name = "Multiplicação",
		description = "Gera uma cópia ao morrer.",
		stackable = false,
		incompatibleWith = { "Frágil" },
		priority = 45,
	},
	["Frágil"] = {
		id = "Frágil",
		name = "Frágil",
		description = "Morre depois de realizar um ataque.",
		stackable = false,
		incompatibleWith = { "Multiplicação" },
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
