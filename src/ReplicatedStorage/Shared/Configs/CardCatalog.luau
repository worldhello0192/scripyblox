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
	race = "Rara",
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
	race = "Rara",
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
		sigils = { "Bifurcado" },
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
		sigils = { "Bifurcado" },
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
	{
		id = "Vulture",
		name = "Abutre",
		species = "Abutre",
		race = "Ave",
		category = "Predator",
		illustrationId = "Vulture",
		attack = 2,
		maxHealth = 2,
		cost = 3,
		resourceType = "Bones",
		sigils = { "Aéreo" },
		rarity = "Common",
		description = "Ave necrófaga do deserto que sobrevoa bloqueadores.",
	},
	{
		id = "Rat",
		name = "Rato",
		species = "Rato",
		race = "Selvagem",
		category = "Sacrifice",
		illustrationId = "Rat",
		attack = 1,
		maxHealth = 1,
		cost = 1,
		resourceType = "Bones",
		sigils = {},
		rarity = "Common",
		description = "Roedor simples e rápido das areias famintas.",
	},
	{
		id = "Leech",
		name = "Sanguessuga",
		species = "Sanguessuga",
		race = "Inseto",
		category = "Specialist",
		illustrationId = "Leech",
		attack = 1,
		maxHealth = 1,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Drenar" },
		rarity = "Common",
		description = "Ganha +1 de vida temporária ao causar dano (volta ao normal após a batalha).",
	},
	{
		id = "RatKing",
		name = "Rei dos ratos",
		species = "Rato",
		race = "Selvagem",
		category = "Sacrifice",
		illustrationId = "RatKing",
		attack = 2,
		maxHealth = 2,
		cost = 2,
		resourceType = "Blood",
		sigils = { "Sacrifício" },
		rarity = "Common",
		description = "Um emaranhado de caudas. Ao morrer, concede 6 Ossos ao jogador.",
	},
	{
		id = "LeafcutterAnt",
		name = "Formiga-cortadeira",
		species = "Formiga",
		race = "Inseto",
		category = "Sacrifice",
		illustrationId = "LeafcutterAnt",
		attack = 1,
		maxHealth = 1,
		cost = 1,
		resourceType = "Bones",
		sigils = { "Banquete" },
		rarity = "Common",
		description = "Ao ser sacrificada, gera +1 Osso extra além do normal.",
	},
	{
		id = "DesertScorpion",
		name = "Escorpião-do-deserto",
		species = "Escorpião",
		race = "Inseto",
		category = "Predator",
		illustrationId = "DesertScorpion",
		attack = 2,
		maxHealth = 1,
		cost = 4,
		resourceType = "Bones",
		sigils = { "Cobrança", "Arranhão" },
		rarity = "Common",
		description = "Ferrão árido que causa sangramento e cobra +1 Osso extra por abate.",
	},
	{
		id = "Coyote",
		name = "Coiote",
		species = "Coiote",
		race = "Selvagem",
		category = "Predator",
		illustrationId = "Coyote",
		attack = 2,
		maxHealth = 1,
		cost = 2,
		resourceType = "Bones",
		sigils = {},
		rarity = "Common",
		description = "Predador magro e veloz das dunas.",
	},
	{
		id = "Cockroach",
		name = "Barata",
		species = "Barata",
		race = "Rara",
		category = "Specialist",
		illustrationId = "Cockroach",
		attack = 1,
		maxHealth = 1,
		cost = 4,
		resourceType = "Bones",
		sigils = { "Imortal" },
		rarity = "Rare",
		description = "Carta rara da Gula. Sempre retorna para a mão ao morrer no tabuleiro.",
	},
	{
		id = "AlphaWolf",
		name = "Lobo Alfa",
		species = "Lobo",
		race = "Selvagem",
		category = "Predator",
		illustrationId = "AlphaWolf",
		attack = 1,
		maxHealth = 4,
		cost = 5,
		resourceType = "Bones",
		sigils = { "Líder" },
		rarity = "Common",
		description = "Dá +1 de dano ao aliado à esquerda e +1 de vida temporária ao aliado à direita.",
	},
	{
		id = "Rattlesnake",
		name = "Cascavel",
		species = "Serpente",
		race = "Inseto",
		category = "Predator",
		illustrationId = "Rattlesnake",
		attack = 3,
		maxHealth = 1,
		cost = 6,
		resourceType = "Bones",
		sigils = {},
		rarity = "Common",
		description = "Ataque fulminante oculto sob a areia quente.",
	},
	{
		id = "Opossum",
		name = "Gambá",
		species = "Gambá",
		race = "Selvagem",
		category = "Defender",
		illustrationId = "Opossum",
		attack = 0,
		maxHealth = 2,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Fedorento" },
		rarity = "Common",
		description = "Seu odor insuportável reduz em -1 o ataque do inimigo à frente.",
	},
} :: { CardDefinition }

-- Exclusive cards that ONLY appear in the Envy map (and used by Envy Boss / Envy Shop)
CardCatalog.EnvyPool = {
	{
		id = "Chameleon",
		name = "Camaleão",
		species = "Camaleão",
		race = "Inseto",
		category = "Specialist",
		illustrationId = "Chameleon",
		attack = 1,
		maxHealth = 2,
		cost = 1,
		resourceType = "Blood",
		sigils = {},
		rarity = "Common",
		description = "Criatura sorrateira exclusiva das águas da Inveja.",
	},
	{
		id = "Owl",
		name = "Coruja",
		species = "Coruja",
		race = "Ave",
		category = "Predator",
		illustrationId = "Owl",
		attack = 2,
		maxHealth = 2,
		cost = 2,
		resourceType = "Blood",
		sigils = {},
		rarity = "Common",
		description = "Ave silenciosa que observa tudo na escuridão.",
	},
	{
		id = "GreyJackal",
		name = "Chacal-cinzento",
		species = "Chacal",
		race = "Selvagem",
		category = "Predator",
		illustrationId = "GreyJackal",
		attack = 2,
		maxHealth = 1,
		cost = 2,
		resourceType = "Bones",
		sigils = {},
		rarity = "Common",
		description = "Predador rápido das sombras alimentado por ossos.",
	},
	{
		id = "SpottedHyena",
		name = "Hiena-pintada",
		species = "Hiena",
		race = "Selvagem",
		category = "Predator",
		illustrationId = "SpottedHyena",
		attack = 2,
		maxHealth = 3,
		cost = 3,
		resourceType = "Bones",
		sigils = {},
		rarity = "Common",
		description = "Fera resistente que espreita as margens escuras.",
	},
	{
		id = "CommonCuckoo",
		name = "Cuco-comum",
		species = "Cuco",
		race = "Ave",
		category = "Specialist",
		illustrationId = "CommonCuckoo",
		attack = 1,
		maxHealth = 1,
		cost = 2,
		resourceType = "Blood",
		sigils = { "Rivalidade" },
		rarity = "Common",
		description = "Ao entrar em campo, ganha +1⚔ se você tiver menos cartas na mão ou no campo do que o oponente.",
	},
	{
		id = "Raven",
		name = "Corvo",
		species = "Corvo",
		race = "Ave",
		category = "Predator",
		illustrationId = "Raven",
		attack = 2,
		maxHealth = 2,
		cost = 4,
		resourceType = "Bones",
		sigils = { "Carniça", "Aéreo" },
		rarity = "Common",
		description = "Ataca pelo ar e ganha +1♥ temporária até o fim da batalha sempre que uma carta inimiga morre.",
	},
	{
		id = "Peacock",
		name = "Pavão-real",
		species = "Pavão",
		race = "Rara",
		category = "Predator",
		illustrationId = "Peacock",
		attack = 2,
		maxHealth = 1,
		cost = 2,
		resourceType = "Blood",
		sigils = { "Perfuração Máxima" },
		rarity = "Rare",
		description = "Carta rara da Inveja. O dano excedente além da vida do oponente à frente atinge diretamente a balança.",
	},
	{
		id = "Viper",
		name = "Víbora",
		species = "Víbora",
		race = "Répteis",
		category = "Predator",
		illustrationId = "Viper",
		attack = 1,
		maxHealth = 2,
		cost = 2,
		resourceType = "Blood",
		sigils = { "Morte Instantânea" },
		rarity = "Common",
		description = "Seu primeiro golpe é letal e abate qualquer criatura desprotegida instantaneamente.",
	},
	{
		id = "Cat",
		name = "Gato",
		species = "Gato",
		race = "Selvagem",
		category = "Sacrifice",
		illustrationId = "Cat",
		attack = 1,
		maxHealth = 1,
		cost = 0,
		resourceType = "Free",
		sigils = {},
		rarity = "Common",
		description = "Pequeno felino ágil e sem custo para entrar em combate ou servir de sacrifício.",
	},
	{
		id = "ManedWolf",
		name = "Lobo-guará",
		species = "Lobo",
		race = "Selvagem",
		category = "Predator",
		illustrationId = "ManedWolf",
		attack = 2,
		maxHealth = 2,
		cost = 5,
		resourceType = "Bones",
		sigils = { "Emboscada Feroz" },
		rarity = "Common",
		description = "Uma vez por batalha, devolve em dobro o dano fatal recebido em uma mordida feroz antes de tombar.",
	},
	{
		id = "PersianCat",
		name = "Gato-persa",
		species = "Gato",
		race = "Selvagem",
		category = "Specialist",
		illustrationId = "PersianCat",
		attack = 2,
		maxHealth = 3,
		cost = 2,
		resourceType = "Blood",
		sigils = { "Atrapalhão" },
		rarity = "Common",
		description = "Ao entrar em frente a uma carta inimiga, troca imediatamente de lado com ela nesta batalha.",
	},
	{
		id = "GralhaPicaca",
		name = "Gralha-picaça",
		species = "Gralha",
		race = "Ave",
		category = "Specialist",
		illustrationId = "GralhaPicaca",
		attack = 1,
		maxHealth = 2,
		cost = 2,
		resourceType = "Bones",
		sigils = { "Usurpar" },
		rarity = "Common",
		description = "Rouba para si os selos de qualquer carta que entrar diretamente à sua frente na batalha.",
	},
	{
		id = "Jararaca",
		name = "Jararaca",
		species = "Jararaca",
		race = "Répteis",
		category = "Specialist",
		illustrationId = "Jararaca",
		attack = 2,
		maxHealth = 1,
		cost = 2,
		resourceType = "Blood",
		sigils = { "Veneno" },
		rarity = "Common",
		description = "Suas presas inoculam veneno acumulativo que fere a vítima antes de cada ataque.",
	},
} :: { CardDefinition }

-- Exclusive cards that ONLY appear in the Greed (Avareza) map
CardCatalog.GreedPool = {
	{
		id = "Armadillo",
		name = "Tatu-bola",
		species = "Tatu",
		race = "Selvagem",
		category = "Defender",
		illustrationId = "Armadillo",
		attack = 1,
		maxHealth = 4,
		cost = 2,
		resourceType = "Blood",
		sigils = { "Segurança" },
		rarity = "Common",
		description = "Tem 25% de chance de erguer um escudo neon azul que anula todo o próximo dano recebido.",
	},
	{
		id = "MineMole",
		name = "Toupeira-da-mina",
		species = "Toupeira",
		race = "Caverna",
		category = "Specialist",
		illustrationId = "MineMole",
		attack = 1,
		maxHealth = 2,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Cavar" },
		rarity = "Common",
		description = "Após atacar, cava e se esconde sob a mesa até o próximo turno; ataques na sua coluna passam direto à balança.",
	},
	{
		id = "Boar",
		name = "Porco-do-mato",
		species = "Porco-do-mato",
		race = "Selvagem",
		category = "Predator",
		illustrationId = "Boar",
		attack = 2,
		maxHealth = 1,
		cost = 2,
		resourceType = "Bones",
		sigils = {},
		rarity = "Common",
		description = "Fera rústica das minas movida por ossos.",
	},
	{
		id = "GoldenBeetle",
		name = "Besouro-dourado",
		species = "Besouro",
		race = "Inseto",
		category = "Sacrifice",
		illustrationId = "GoldenBeetle",
		attack = 0,
		maxHealth = 1,
		cost = 1,
		resourceType = "Bones",
		sigils = {},
		rarity = "Common",
		description = "Inseto dourado barato que serve de oferenda nas galerias da Avareza.",
	},
	{
		id = "Magpie",
		name = "Pega-rabuda",
		species = "Pega-rabuda",
		race = "Ave",
		category = "Specialist",
		illustrationId = "Magpie",
		attack = 2,
		maxHealth = 2,
		cost = 2,
		resourceType = "Blood",
		sigils = { "Aéreo", "Vasculhar" },
		rarity = "Common",
		description = "Ataca pelo ar e, ao entrar em campo, permite pegar a carta que desejar do monte.",
	},
	{
		id = "TreasureRat",
		name = "Rato-do-tesouro",
		species = "Rato",
		race = "Raro",
		category = "Specialist",
		illustrationId = "TreasureRat",
		attack = 1,
		maxHealth = 2,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Acumular", "Mutilador de Ossos" },
		rarity = "Rare",
		description = "Carta rara da Avareza. Gera +1 Osso ao entrar e +3 Ossos ao fim de cada turno.",
	},
	{
		id = "VaultToad",
		name = "Sapo-cofre",
		species = "Sapo",
		race = "Rara",
		category = "Defender",
		illustrationId = "VaultToad",
		attack = 1,
		maxHealth = 4,
		cost = 2,
		resourceType = "Blood",
		sigils = { "Custo-Benefício" },
		rarity = "Rare",
		description = "Carta rara da Avareza. Enquanto vivo, reduz em 1 o custo em Ossos das cartas da sua mão (mín. 1).",
	},
	{
		id = "KomodoDragon",
		name = "Dragão-de-komodo",
		species = "Dragão-de-komodo",
		race = "Rara",
		category = "Predator",
		illustrationId = "KomodoDragon",
		attack = 3,
		maxHealth = 2,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Cobrança", "Sede de Sangue" },
		rarity = "Rare",
		description = "Carta rara da Avareza. Gera +1 Osso ao abater inimigos, mas perde 2⚔ se passar de 1 turno sem matar.",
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

-- Special Greed Phase 1 obstacle boulder (never enters player's permanent deck; grants +10 gold when broken)
CardCatalog.GoldBoulderToken = {
	id = "GoldBoulder",
	name = "Pedra de Ouro",
	species = "Pedra",
	race = "Obstáculo",
	category = "Defender",
	illustrationId = "GoldBoulder",
	attack = 0,
	maxHealth = 5,
	cost = 0,
	resourceType = "Free",
	sigils = {},
	rarity = "BossToken",
	description = "Bloqueio dourado imposto pela Avareza. Concede +10 moedas de ouro ao ser quebrada.",
} :: CardDefinition

-- Special Greed Phase 2 Vault summon (never obtainable by the player)
CardCatalog.GoldStatueToken = {
	id = "GoldStatue",
	name = "Estátua de Ouro",
	species = "Estátua",
	race = "Ídolo",
	category = "Predator",
	illustrationId = "GoldStatue",
	attack = 3,
	maxHealth = 4,
	cost = 0,
	resourceType = "Free",
	sigils = {},
	rarity = "BossToken",
	description = "Estátua dourada invocada pelo Cofre da Avareza. Não pode ser obtida pelo jogador.",
} :: CardDefinition

CardCatalog.Definitions = {
	Squirrel = CardCatalog.SquirrelToken,
	CopySquirrel = CardCatalog.CopySquirrelToken,
	BlackGoat = CardCatalog.BlackGoatToken,
	BlackCat = CardCatalog.BlackCatToken,
	Starvation = CardCatalog.StarvationToken,
	GoldBoulder = CardCatalog.GoldBoulderToken,
	GoldStatue = CardCatalog.GoldStatueToken,
} :: { [string]: CardDefinition }

-- Fixed Pecado Capital champion cards (never in normal pools; bound permanently to Sin deck pick)
CardCatalog.SinCapitalBySin = {
	Sloth = {
		id = "Sin_Sloth",
		name = "Preguiça",
		species = "Urso",
		race = "Pecado Capital",
		category = "Defender",
		illustrationId = "Sin_Sloth",
		attack = 1,
		maxHealth = 3,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Pecado da Preguiça" },
		rarity = "SinCapital",
		description = "15% de chance ao entrar e por turno de adormecer uma carta aleatória do oponente por 2 turnos.",
	},
	Gluttony = {
		id = "Sin_Gluttony",
		name = "Pecado da Gula",
		species = "Javali",
		race = "Pecado Capital",
		category = "Predator",
		illustrationId = "Sin_Gluttony",
		attack = 2,
		maxHealth = 2,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Pecado da Gula" },
		rarity = "SinCapital",
		description = "Ao matar outra carta, devora-a em pedaços de papel e gera +1 Osso para o jogador.",
	},
	Envy = {
		id = "Sin_Envy",
		name = "Pecado da Inveja",
		species = "Serpente",
		race = "Pecado Capital",
		category = "Specialist",
		illustrationId = "Sin_Envy",
		attack = 0,
		maxHealth = 1,
		cost = 1,
		resourceType = "Blood",
		sigils = { "Pecado da Inveja" },
		rarity = "SinCapital",
		description = "Copia Ataque e Vida da carta inimiga à frente (e pergunta se deseja copiar o selo até o fim da batalha).",
	},
	Greed = {
		id = "Sin_Greed",
		name = "Pecado da Avareza",
		species = "Raposa",
		race = "Pecado Capital",
		category = "Predator",
		illustrationId = "Sin_Greed",
		attack = 0,
		maxHealth = 4,
		cost = 5,
		resourceType = "Gold",
		sigils = { "Pecado da Avareza" },
		rarity = "SinCapital",
		description = "Custa 5 Ouro. Ataque = 1 por dezena de ouro. Gera +1 Osso e +1 Ouro em abates/ataques diretos e marca inimigos com Toque de Midas.",
	},
} :: { [string]: CardDefinition }

for _, def in CardCatalog.CommonPool do
	CardCatalog.Definitions[def.id] = def
end

for _, def in CardCatalog.GluttonyPool do
	CardCatalog.Definitions[def.id] = def
end

for _, def in CardCatalog.EnvyPool do
	CardCatalog.Definitions[def.id] = def
end

for _, def in CardCatalog.GreedPool do
	CardCatalog.Definitions[def.id] = def
end

for _, def in CardCatalog.SinCapitalBySin do
	CardCatalog.Definitions[def.id] = def
end

function CardCatalog.GetSinCapital(sinId: string): CardDefinition?
	return CardCatalog.SinCapitalBySin[sinId]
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
	elseif sinId == "Envy" then
		local out = {}
		for _, def in CardCatalog.EnvyPool do
			if includeRare or def.rarity ~= "Rare" then
				table.insert(out, def)
			end
		end
		return out
	elseif sinId == "Greed" then
		local out = {}
		for _, def in CardCatalog.GreedPool do
			if includeRare or def.rarity ~= "Rare" then
				table.insert(out, def)
			end
		end
		return out
	end
	return CardCatalog.CommonPool
end

function CardCatalog.GetAllNonRareCards(): { CardDefinition }
	local out: { CardDefinition } = {}
	for _, pool in { CardCatalog.CommonPool, CardCatalog.GluttonyPool, CardCatalog.EnvyPool, CardCatalog.GreedPool } do
		for _, def in pool do
			if def.rarity ~= "Rare" and def.rarity ~= "BossToken" and def.race ~= "Rara" and (def.race :: any) ~= "Raro" then
				table.insert(out, def)
			end
		end
	end
	return out
end

function CardCatalog.GetNonRareByCostFilter(cost: number, resourceType: string): { CardDefinition }
	local all = CardCatalog.GetAllNonRareCards()
	local out: { CardDefinition } = {}
	for _, def in all do
		if def.resourceType == resourceType then
			if resourceType == "Bones" and cost <= 0 then
				table.insert(out, def)
			elseif def.cost == cost then
				table.insert(out, def)
			end
		end
	end
	return out
end

function CardCatalog.GetRareForMap(sinId: string?): CardDefinition?
	if sinId == "Gluttony" then
		return CardCatalog.Definitions["Pig"]
	elseif sinId == "Envy" then
		return CardCatalog.Definitions["Peacock"]
	elseif sinId == "Greed" then
		local greedRares = { "TreasureRat", "VaultToad", "KomodoDragon" }
		return CardCatalog.Definitions[greedRares[math.random(1, #greedRares)]]
	end
	local list = { "Bear", "Lion", "Hawk", "Turtle" }
	return CardCatalog.Definitions[list[math.random(1, #list)]]
end

return table.freeze(CardCatalog)
