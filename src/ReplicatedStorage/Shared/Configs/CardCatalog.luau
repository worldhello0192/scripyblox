--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type CardDefinition = GameTypes.CardDefinition

local CardCatalog = {}

-- Sacrifice token drawn from the Squirrel pile & used in Tutorial (excluded from the Common Pool)
CardCatalog.SquirrelToken = {
	id = "Squirrel",
	name = "Esquilo",
	species = "Esquilo",
	race = "Sacrifício",
	category = "Sacrifice",
	illustrationId = "Squirrel",
	attack = 0,
	maxHealth = 1,
	cost = 0,
	resourceType = "Free",
	sigils = {},
	rarity = "Common",
	description = "Criatura frágil usada como oferenda de sangue.",
} :: CardDefinition

-- 3 exclusive altar rewards from Mandíbula Trituradora (Shred)
CardCatalog.CopySquirrelToken = {
	id = "CopySquirrel",
	name = "Esquilo",
	species = "Esquilo",
	race = "Sacrifício",
	category = "Sacrifice",
	illustrationId = "Squirrel",
	attack = 0,
	maxHealth = 1,
	cost = 0,
	resourceType = "Free",
	sigils = { "Cópia" },
	rarity = "Common",
	description = "Ao entrar em campo, cria uma cópia sem o selo Cópia na sua mão.",
} :: CardDefinition

CardCatalog.BlackGoatToken = {
	id = "BlackGoat",
	name = "Cabra Preta",
	species = "Cabra",
	race = "Selvagem",
	category = "Sacrifice",
	illustrationId = "BlackGoat",
	attack = 0,
	maxHealth = 3,
	cost = 1,
	resourceType = "Blood",
	sigils = { "Sacrifício Digno" },
	rarity = "Rare",
	description = "Cabra ritualística. Quando sacrificada, concede 3 unidades de Sangue em vez de 1.",
} :: CardDefinition

CardCatalog.BlackCatToken = {
	id = "BlackCat",
	name = "Gato Preto",
	species = "Gato",
	race = "Selvagem",
	category = "Sacrifice",
	illustrationId = "BlackCat",
	attack = 0,
	maxHealth = 1,
	cost = 1,
	resourceType = "Blood",
	sigils = { "Sacrifício Infinito" },
	rarity = "Rare",
	description = "Gato imortal do altar. Não morre ao ser sacrificado, permanecendo em campo.",
} :: CardDefinition

CardCatalog.ShredRewards = {
	CardCatalog.CopySquirrelToken,
	CardCatalog.BlackGoatToken,
	CardCatalog.BlackCatToken,
} :: { CardDefinition }

-- Official 12 Common Cards pool appearing across all maps
CardCatalog.CommonPool = {
	{
		id = "Wolf",
		name = "Lobo",
		species = "Lobo",
		race = "Selvagem",
		category = "Predator",
		illustrationId = "Wolf",
		attack = 2,
		maxHealth = 1,
		cost = 2,
		resourceType = "Blood",
		sigils = {},
		rarity = "Common",
		description = "Predador selvagem direto e implacável.",
	},
	{
		id = "Goat",
		name = "Bode",
		species = "Bode",
		race = "Selvagem",
		category = "Defender",
		illustrationId = "Goat",
		attack = 1,
		maxHealth = 2,
		cost = 2,
		resourceType = "Blood",
		sigils = { "Conforto" },
		rarity = "Common",
		description = "Se não houver oponente à frente, ganha +1♥ temporário por turno na batalha.",
	},
	{
		id = "WolfCub",
		name = "Lobo filhote",
		species = "Lobo",
		race = "Selvagem",
		category = "Predator",
		illustrationId = "WolfCub",
		attack = 1,
		maxHealth = 1,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Evolução" },
		rarity = "Common",
		description = "Após sobreviver 2 turnos no tabuleiro, evolui (+1⚔ / +2♥) apenas durante a batalha.",
	},
	{
		id = "Fox",
		name = "Raposa",
		species = "Raposa",
		race = "Selvagem",
		category = "Predator",
		illustrationId = "Fox",
		attack = 1,
		maxHealth = 1,
		cost = 2,
		resourceType = "Bones",
		sigils = {},
		rarity = "Common",
		description = "Caçadora ágil invocada com ossos.",
	},
	{
		id = "Fennec",
		name = "Feneco",
		species = "Feneco",
		race = "Selvagem",
		category = "Specialist",
		illustrationId = "Fennec",
		attack = 1,
		maxHealth = 1,
		cost = 4,
		resourceType = "Bones",
		sigils = { "Ataque Duplo" },
		rarity = "Common",
		description = "Ouvidos atentos. Ataca duas vezes os espaços adjacentes à frente.",
	},
	{
		id = "Raccoon",
		name = "Guaxinim",
		species = "Guaxinim",
		race = "Selvagem",
		category = "Specialist",
		illustrationId = "Raccoon",
		attack = 0,
		maxHealth = 2,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Quebra Ossos" },
		rarity = "Common",
		description = "Escava restos ao fim do turno para gerar +1 Osso.",
	},
	{
		id = "Bear",
		name = "Urso",
		species = "Urso",
		race = "Selvagem",
		category = "Predator",
		illustrationId = "Bear",
		attack = 4,
		maxHealth = 6,
		cost = 3,
		resourceType = "Blood",
		sigils = {},
		rarity = "Common",
		description = "Fera colossal de força e resistência avassaladoras.",
	},
	{
		id = "Lion",
		name = "Leão",
		species = "Leão",
		race = "Selvagem",
		category = "Predator",
		illustrationId = "Lion",
		attack = 3,
		maxHealth = 4,
		cost = 3,
		resourceType = "Blood",
		sigils = { "Coragem" },
		rarity = "Common",
		description = "Inspira +1 de dano aos aliados adjacentes enquanto permanecer vivo.",
	},
	{
		id = "Turtle",
		name = "Tartaruga",
		species = "Tartaruga",
		race = "Selvagem",
		category = "Defender",
		illustrationId = "Turtle",
		attack = 1,
		maxHealth = 6,
		cost = 2,
		resourceType = "Blood",
		sigils = {},
		rarity = "Common",
		description = "Casco espesso capaz de resistir a longos cercos.",
	},
	{
		id = "Sparrow",
		name = "Pardal",
		species = "Pardal",
		race = "Ave",
		category = "Specialist",
		illustrationId = "Sparrow",
		attack = 1,
		maxHealth = 1,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Aéreo" },
		rarity = "Common",
		description = "Pequena ave que sobrevoa bloqueadores e ataca o oponente diretamente.",
	},
	{
		id = "Curio",
		name = "Curió",
		species = "Curió",
		race = "Ave",
		category = "Specialist",
		illustrationId = "Curio",
		attack = 2,
		maxHealth = 1,
		cost = 2,
		resourceType = "Blood",
		sigils = { "Aéreo" },
		rarity = "Common",
		description = "Ave veloz cujo canto precede golpes aéreos certeiros.",
	},
	{
		id = "Hawk",
		name = "Gavião",
		species = "Gavião",
		race = "Ave",
		category = "Predator",
		illustrationId = "Hawk",
		attack = 3,
		maxHealth = 2,
		cost = 3,
		resourceType = "Blood",
		sigils = { "Aéreo", "Medo" },
		rarity = "Common",
		description = "Predador dos céus que intimida o oponente à frente (-1 Ataque).",
	},
} :: { CardDefinition }

-- Exclusive cards that ONLY appear in the Gluttony map (never in Sloth or other sins)
CardCatalog.GluttonyPool = {
	{
		id = "Pig",
		name = "Porco",
		species = "Porco",
		race = "Raro",
		category = "Predator",
		illustrationId = "Pig",
		attack = 2,
		maxHealth = 3,
		cost = 2,
		resourceType = "Blood",
		sigils = { "Fome" },
		rarity = "Rare",
		description = "Criatura rara da Gula. Quando mata a carta à sua frente, recupera toda a vida perdida.",
	},
	{
		id = "Wolverine",
		name = "Carcaju",
		species = "Carcaju",
		race = "Selvagem",
		category = "Predator",
		illustrationId = "Wolverine",
		attack = 3,
		maxHealth = 1,
		cost = 6,
		resourceType = "Bones",
		sigils = { "Arranhão" },
		rarity = "Common",
		description = "Fera feroz invocada com ossos. Seus golpes causam sangramento (-1♥ por turno).",
	},
	{
		id = "Fly",
		name = "Mosca",
		species = "Mosca",
		race = "Inseto",
		category = "Sacrifice",
		illustrationId = "Fly",
		attack = 0,
		maxHealth = 1,
		cost = 1,
		resourceType = "Bones",
		sigils = {},
		rarity = "Common",
		description = "Inseto do deserto barato e descartável.",
	},
	{
		id = "Grasshopper",
		name = "Gafanhoto",
		species = "Gafanhoto",
		race = "Inseto",
		category = "Predator",
		illustrationId = "Grasshopper",
		attack = 1,
		maxHealth = 1,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Ataque Duplo" },
		rarity = "Common",
		description = "Ataca duas vezes por turno os espaços opostos à esquerda e à direita à frente.",
	},
	{
		id = "Frog",
		name = "Sapo",
		species = "Sapo",
		race = "Anfíbio",
		category = "Defender",
		illustrationId = "Frog",
		attack = 1,
		maxHealth = 2,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Bloqueio Aéreo" },
		rarity = "Common",
		description = "Anfíbio atento que bloqueia ataques aéreos inimigos à sua frente.",
	},
} :: { CardDefinition }

-- Special Gluttony Phase 2 threat card (never obtainable by the player)
CardCatalog.StarvationToken = {
	id = "Starvation",
	name = "Fome",
	species = "Fome",
	race = "Fome",
	category = "Predator",
	illustrationId = "Starvation",
	attack = 1,
	maxHealth = 1,
	cost = 0,
	resourceType = "Free",
	sigils = {},
	rarity = "BossToken",
	description = "Ameaça faminta da Gula. Ganha +1 de ataque a cada turno que passa.",
} :: CardDefinition

CardCatalog.Definitions = {
	Squirrel = CardCatalog.SquirrelToken,
	CopySquirrel = CardCatalog.CopySquirrelToken,
	BlackGoat = CardCatalog.BlackGoatToken,
	BlackCat = CardCatalog.BlackCatToken,
	Starvation = CardCatalog.StarvationToken,
} :: { [string]: CardDefinition }

for _, def in CardCatalog.CommonPool do
	CardCatalog.Definitions[def.id] = def
end

for _, def in CardCatalog.GluttonyPool do
	CardCatalog.Definitions[def.id] = def
end

function CardCatalog.Get(id: string): CardDefinition?
	return CardCatalog.Definitions[id]
end

function CardCatalog.GetCommonPool(): { CardDefinition }
	return CardCatalog.CommonPool
end

function CardCatalog.GetPoolForMap(sinId: string?, includeRare: boolean?): { CardDefinition }
	if sinId == "Gluttony" then
		local out = {}
		for _, def in CardCatalog.GluttonyPool do
			if includeRare or def.rarity ~= "Rare" then
				table.insert(out, def)
			end
		end
		return out
	end
	return CardCatalog.CommonPool
end

function CardCatalog.GetRareForMap(sinId: string?): CardDefinition?
	if sinId == "Gluttony" then
		return CardCatalog.Definitions["Pig"]
	end
	local list = { "Bear", "Lion", "Hawk", "Turtle" }
	return CardCatalog.Definitions[list[math.random(1, #list)]]
end

return table.freeze(CardCatalog)
