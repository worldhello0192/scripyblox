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
	Bifurcado = {
		id = "Bifurcado",
		name = "Bifurcado",
		description = "Ataca duas vezes por turno mirando nos espaços opostos à esquerda e à direita do espaço à frente — e não no espaço diretamente oposto.",
		stackable = false,
		incompatibleWith = {},
		priority = 20,
	},
	["Cópia"] = {
		id = "Cópia",
		name = "Cópia",
		description = "Quando esta carta é colocada em campo, cria uma cópia dela mesma na sua mão (sem o selo Cópia).",
		stackable = false,
		incompatibleWith = {},
		priority = 18,
	},
	["Sacrifício Digno"] = {
		id = "Sacrifício Digno",
		name = "Sacrifício Digno",
		description = "Quando esta carta é sacrificada, concede 3 de Sangue ao invés de 1.",
		stackable = false,
		incompatibleWith = {},
		priority = 19,
	},
	["Sacrifício Infinito"] = {
		id = "Sacrifício Infinito",
		name = "Sacrifício Infinito",
		description = "Não morre ao ser sacrificada. Limite rígido: gera no máximo 1 de Sangue reservado por turno (não acumula nem paga sozinha cartas de custo 2+; apenas alivia 1 de Sangue) e fica bloqueada até o próximo turno.",
		stackable = false,
		incompatibleWith = {},
		priority = 19,
	},
	Fome = {
		id = "Fome",
		name = "Fome",
		description = "Quando esta carta mata a carta à sua frente, ela recupera toda a sua vida perdida.",
		stackable = false,
		incompatibleWith = {},
		priority = 22,
	},
	["Arranhão"] = {
		id = "Arranhão",
		name = "Arranhão",
		description = "Quando atinge alguma carta, ela sofre sangramento e perde -1 de vida por turno até morrer ou até o fim da batalha.",
		stackable = false,
		incompatibleWith = {},
		priority = 24,
	},
	["Bloqueio Aéreo"] = {
		id = "Bloqueio Aéreo",
		name = "Bloqueio Aéreo",
		description = "Bloqueia ataques inimigos com o selo Aéreo dirigidos à sua frente.",
		stackable = false,
		incompatibleWith = {},
		priority = 34,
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
	Rivalidade = {
		id = "Rivalidade",
		name = "Rivalidade",
		description = "Quando esta carta entra em campo, ganha +1 de ataque se você tiver menos cartas na mão ou no campo do que o oponente.",
		stackable = false,
		incompatibleWith = {},
		priority = 21,
	},
	["Carniça"] = {
		id = "Carniça",
		name = "Carniça",
		description = "Toda vez que uma carta inimiga morre no tabuleiro, ganha +1 de vida temporária até o fim da batalha.",
		stackable = true,
		incompatibleWith = {},
		priority = 28,
	},
	["Perfuração Máxima"] = {
		id = "Perfuração Máxima",
		name = "Perfuração Máxima",
		description = "Se o dano causado ultrapassar a vida restante da criatura à frente, o dano excedente atinge diretamente o oponente e afeta a balança.",
		stackable = false,
		incompatibleWith = {},
		priority = 36,
	},
	-- Greed (Avareza) map sigils
	["Segurança"] = {
		id = "Segurança",
		name = "Segurança",
		description = "Possui 25% de chance de ativar um escudo azul neon que anula qualquer dano recebido uma vez antes de se dissipar.",
		stackable = false,
		incompatibleWith = {},
		priority = 16,
	},
	Cavar = {
		id = "Cavar",
		name = "Cavar",
		description = "Ao atacar, esconde-se sob o tabuleiro até seu próximo turno. Não sofre dano, mas ataques inimigos nesta coluna atingem diretamente a balança.",
		stackable = false,
		incompatibleWith = {},
		priority = 23,
	},
	Vasculhar = {
		id = "Vasculhar",
		name = "Vasculhar",
		description = "Ao entrar em campo pela primeira vez, permite escolher qualquer carta restante do seu monte para a mão.",
		stackable = false,
		incompatibleWith = {},
		priority = 17,
	},
	Acumular = {
		id = "Acumular",
		name = "Acumular",
		description = "Ao entrar em campo, gera +1 Osso extra imediatamente.",
		stackable = true,
		incompatibleWith = {},
		priority = 19,
	},
	["Mutilador de Ossos"] = {
		id = "Mutilador de Ossos",
		name = "Mutilador de Ossos",
		description = "Ao final de cada turno em campo, gera +3 Ossos para o jogador.",
		stackable = true,
		incompatibleWith = {},
		priority = 26,
	},
	["Custo-Benefício"] = {
		id = "Custo-Benefício",
		name = "Custo-Benefício",
		description = "Enquanto permanecer vivo, reduz em 1 o custo em Ossos das cartas na sua mão (mínimo de 1).",
		stackable = true,
		incompatibleWith = {},
		priority = 14,
	},
	["Cobrança"] = {
		id = "Cobrança",
		name = "Cobrança",
		description = "Toda vez que derrota uma carta inimiga, concede +1 Osso extra além do normal.",
		stackable = true,
		incompatibleWith = {},
		priority = 27,
	},
	["Sede de Sangue"] = {
		id = "Sede de Sangue",
		name = "Sede de Sangue",
		description = "Se ficar mais de 1 turno seguido sem abater nenhuma carta, perde 2 de ataque até o fim da batalha.",
		stackable = false,
		incompatibleWith = {},
		priority = 42,
	},
	-- Negative event sigils
	Drenar = {
		id = "Drenar",
		name = "Drenar",
		description = "Ao causar dano, ganha +1 de vida temporária durante a batalha (perdida após o combate).",
		stackable = true,
		incompatibleWith = {},
		priority = 29,
	},
	["Sacrifício"] = {
		id = "Sacrifício",
		name = "Sacrifício",
		description = "Quando esta carta morre em combate, concede 6 Ossos ao jogador.",
		stackable = false,
		incompatibleWith = {},
		priority = 31,
	},
	Banquete = {
		id = "Banquete",
		name = "Banquete",
		description = "Ao ser sacrificada, gera +1 Osso extra além do normal.",
		stackable = true,
		incompatibleWith = {},
		priority = 32,
	},
	Imortal = {
		id = "Imortal",
		name = "Imortal",
		description = "Sempre que esta carta morre no campo de batalha, retorna intacta para a sua mão.",
		stackable = false,
		incompatibleWith = {},
		priority = 33,
	},
	["Líder"] = {
		id = "Líder",
		name = "Líder",
		description = "Concede +1 de ataque à carta aliada à sua esquerda e +1 de vida temporária à carta aliada à sua direita enquanto permanecer viva.",
		stackable = true,
		incompatibleWith = {},
		priority = 30,
	},
	Fedorento = {
		id = "Fedorento",
		name = "Fedorento",
		description = "Reduz em -1 o ataque da criatura inimiga à sua frente enquanto permanecer diante dela.",
		stackable = true,
		incompatibleWith = {},
		priority = 39,
	},
	-- Pecado Capital signature sigils + Midas Touch
	["Pecado da Preguiça"] = {
		id = "Pecado da Preguiça",
		name = "Pecado da Preguiça",
		description = "Ao entrar em jogo e a cada turno, possui 15% de chance de adormecer uma carta aleatória do oponente por 2 turnos.",
		stackable = false,
		incompatibleWith = {},
		priority = 60,
	},
	["Pecado da Gula"] = {
		id = "Pecado da Gula",
		name = "Pecado da Gula",
		description = "Quando mata outra carta em combate, devora-a brutalmente em pedaços de papel e gera +1 Osso para o jogador.",
		stackable = false,
		incompatibleWith = {},
		priority = 60,
	},
	["Pecado da Inveja"] = {
		id = "Pecado da Inveja",
		name = "Pecado da Inveja",
		description = "Ao entrar em campo, copia o Ataque e a Vida da carta inimiga à sua frente e pergunta se você deseja copiar os selos dela até o fim da batalha.",
		stackable = false,
		incompatibleWith = {},
		priority = 60,
	},
	["Pecado da Avareza"] = {
		id = "Pecado da Avareza",
		name = "Pecado da Avareza",
		description = "Ataque igual a +1 por dezena de ouro atual. Ao atacar diretamente ou abater inimigo, gera +1 Osso e +1 Ouro. Tem 25% por turno de marcar 1 inimigo com Toque de Midas.",
		stackable = false,
		incompatibleWith = {},
		priority = 60,
	},
	["Toque de Midas"] = {
		id = "Toque de Midas",
		name = "Toque de Midas",
		description = "Caveira dourada da Avareza. Quando a criatura marcada morre, derruba 25 moedas de ouro para o jogador.",
		stackable = false,
		incompatibleWith = {},
		priority = 59,
	},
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
	["Pedágio"] = {
		id = "Pedágio",
		name = "Pedágio",
		description = "Marca da Avareza imposta pelo Mineiro. Aumenta em +1 o custo para invocar esta carta.",
		stackable = true,
		incompatibleWith = {},
		priority = 58,
	},
	["Morte Instantânea"] = {
		id = "Morte Instantânea",
		name = "Morte Instantânea",
		description = "O primeiro golpe desta carta sempre mata instantaneamente a carta inimiga atingida, exceto se protegida por um escudo externo.",
		stackable = false,
		incompatibleWith = {},
		priority = 18,
	},
	["Emboscada Feroz"] = {
		id = "Emboscada Feroz",
		name = "Emboscada Feroz",
		description = "Uma vez por batalha, ao sofrer dano fatal que reduza sua vida a zero ou menos, devolve o dobro do dano recebido ao atacante antes de morrer.",
		stackable = false,
		incompatibleWith = {},
		priority = 19,
	},
	["Atrapalhão"] = {
		id = "Atrapalhão",
		name = "Atrapalhão",
		description = "Ao entrar em campo em frente a uma carta inimiga, troca imediatamente de lado com ela durante a batalha.",
		stackable = false,
		incompatibleWith = {},
		priority = 17,
	},
	Usurpar = {
		id = "Usurpar",
		name = "Usurpar",
		description = "Sempre que uma carta entrar à sua frente, rouba todos os selos dela para si pelo restante da batalha.",
		stackable = false,
		incompatibleWith = {},
		priority = 16,
	},
	Veneno = {
		id = "Veneno",
		name = "Veneno",
		description = "Ao ferir uma criatura, aplica acúmulos de Veneno. Cartas envenenadas sofrem dano igual aos acúmulos antes de atacarem no turno.",
		stackable = true,
		incompatibleWith = {},
		priority = 28,
	},
	["Bolsa de Moedas"] = {
		id = "Bolsa de Moedas",
		name = "Bolsa de Moedas",
		description = "Quando esta carta é morta ou sacrificada em combate, seu dono recebe 10 moedas de ouro.",
		stackable = false,
		incompatibleWith = {},
		priority = 29,
	},
	["Ganância"] = {
		id = "Ganância",
		name = "Ganância",
		description = "Quanto mais turnos permanece em campo, mais +1 de ataque acumula (limite máximo de +6 de dano extra nesta batalha; zera ao morrer ou ao fim da luta).",
		stackable = false,
		incompatibleWith = {},
		priority = 24,
	},
	["Quebra-nozes"] = {
		id = "Quebra-nozes",
		name = "Quebra-nozes",
		description = "Quebra todos os selos da carta oponente à frente; cada selo quebrado é convertido em 8 moedas de ouro e 1 Osso.",
		stackable = false,
		incompatibleWith = {},
		priority = 15,
	},
	Vasculhador = {
		id = "Vasculhador",
		name = "Vasculhador",
		description = "Em campo, concede ao fim de cada turno +5% do seu total atual de moedas de ouro.",
		stackable = false,
		incompatibleWith = {},
		priority = 32,
	},
	Renda = {
		id = "Renda",
		name = "Renda",
		description = "Em campo, gera +1 moeda de ouro para o jogador ao fim de cada turno.",
		stackable = true,
		incompatibleWith = {},
		priority = 31,
	},
	Investimento = {
		id = "Investimento",
		name = "Investimento",
		description = "Clique nesta carta em campo (fora da fase de combate) para investir 5, 10, 15... moedas de ouro e aumentar +1 de dano permanentemente até ela morrer ou a batalha terminar.",
		stackable = false,
		incompatibleWith = {},
		priority = 27,
	},
	["Ataque da Balança"] = {
		id = "Ataque da Balança",
		name = "Ataque da Balança",
		description = "Ataque especial do Hamster: causa dano igual aos pontos positivos atuais da balança a seu favor. Se a balança estiver neutra ou negativa, causa 0 de dano.",
		stackable = false,
		incompatibleWith = {},
		priority = 25,
	},
	["Romeu e Julieta"] = {
		id = "Romeu e Julieta",
		name = "Romeu e Julieta",
		description = "Almas atadas pelo altar (-1 Sangue/Osso ou -4 Ouro no custo, +1 Ataque e +1 Vida). Se qualquer uma das cartas ligadas morrer em campo, a outra também morre imediatamente — no tabuleiro, na mão ou no monte.",
		stackable = false,
		incompatibleWith = {},
		priority = 29,
	},
	Chamariz = {
		id = "Chamariz",
		name = "Chamariz",
		description = "Ganha +1 de Ataque e +2 de Vida permanentes. Cartas aliadas adjacentes sentem ciúmes e sofrem -1 de Ataque enquanto permanecerem ao seu lado.",
		stackable = false,
		incompatibleWith = {},
		priority = 28,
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
