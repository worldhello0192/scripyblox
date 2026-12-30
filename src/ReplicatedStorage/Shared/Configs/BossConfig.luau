--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)

export type BossDefinition = {
	sinId: string,
	name: string,
	title: string,
	color: Color3,
	mechanicSummary: string,
	introLines: { string },
	phase2Lines: { string },
	defeatLines: { string },
	victoryLines: { string },
}

local BossConfig = {}

BossConfig.Definitions = {
	Sloth = {
		sinId = "Sloth",
		name = "A Preguiça",
		title = "O Peso da Estagnação",
		color = ThemeConfig.SinColors.Sloth,
		mechanicSummary = "Na Fase 1 (Vida 1) tem 10% de chance por turno de adormecer uma carta antes do ataque. Ao perder a 1ª vida (Fase 2), adormece todas as suas cartas em campo por 2 turnos inteiros.",
		introLines = {
			"Por que tanta pressa para sangrar sobre a madeira...",
			"Feche os olhos. Suas cartas também merecem descansar.",
		},
		phase2Lines = {
			"Você acha mesmo que acabou tão fácil...? Bocejo... ainda me resta uma última centelha.",
			"Já chega de agitação... durmam todas as suas criaturas agora, por dois turnos inteiros!",
		},
		defeatLines = {
			"Parece que você possui alguma determinação dentro de você, mas sou preguiçoso demais para me esforçar de verdade.",
			"Pode seguir em frente... Mas saiba: A Gula não é tão clemente quanto eu.",
		},
		victoryLines = {
			"Descanse agora. O tabuleiro não precisa mais de você.",
		},
	},
	Gluttony = {
		sinId = "Gluttony",
		name = "A Gula",
		title = "A Fome Sem Fundo",
		color = ThemeConfig.SinColors.Gluttony,
		mechanicSummary = "Usa apenas cartas do deserto da Gula. Na Fase 1 devora criaturas próprias para puxar a balança ou fortalecer aliadas. Ao perder a 1ª vida (Fase 2), consome ossos da reserva e invoca ameaças de Fome (+1 ATQ por turno).",
		introLines = {
			"Que cheiro apetitoso tem o seu pequeno baralho...",
			"Traga mais carne à mesa. Nunca é o bastante.",
		},
		phase2Lines = {
			"Achou que meu apetite acabaria aí?! Ainda tenho mais uma vida de pura fome!",
			"Chega de aperitivos... cada turno sem ferir minha balança alimentará meus ossos e trará a própria Fome à mesa!",
		},
		defeatLines = {
			"Ainda... vazio...",
		},
		victoryLines = {
			"Um banquete modesto, mas serviu ao propósito.",
		},
	},
	Envy = {
		sinId = "Envy",
		name = "A Inveja",
		title = "O Olhar do Reflexo",
		color = ThemeConfig.SinColors.Envy,
		mechanicSummary = "Fase 1: Prepara nas setinhas réplicas com ataque e vida da sua criatura mais forte EM CAMPO (ou cartas simples se o campo estiver vazio), além de reflexos roubados no espelho. Fase 2: Preenche espaços vazios da linha de frente com Anomalias Amálgamas com seu maior ataque e maior vida (tabuleiro/mão/baralho) e rouba selos aleatórios do seu baralho.",
		introLines = {
			"Belas cartas você construiu. Posso vê-las daqui...",
			"Tudo o que é seu fica melhor quando é meu.",
		},
		phase2Lines = {
			"Seu talento me inveja... suas cartas me invejam...",
			"Eu quero elas, eu PRECISO delas... Tanto quanto você!",
		},
		defeatLines = {
			"Não... olhe para mim... Eu só... queria ser como você...",
			"Só queria sentir como é ter algo realmente meu...",
		},
		victoryLines = {
			"Agora seu reflexo me pertence por inteiro.",
		},
	},
	Greed = {
		sinId = "Greed",
		name = "A Avareza",
		title = "O Cobrador de Tributos",
		color = ThemeConfig.SinColors.Greed,
		mechanicSummary = "Cobra 1 Osso de imposto por cartas fortes; sem pagar, bloqueia seu campo com pedras.",
		introLines = {
			"Nada nesta mesa é gratuito, viajante.",
			"Pague o tributo pelas suas ambições... ou carregue pedras.",
		},
		phase2Lines = {
			"Os juros dobraram! Cada passo seu custará espaço na mesa.",
		},
		defeatLines = {
			"Meu ouro... minhas moedas...",
		},
		victoryLines = {
			"Sua dívida foi quitada com a sua derrota.",
		},
	},
	Lust = {
		sinId = "Lust",
		name = "A Luxúria",
		title = "O Laço das Vinhas",
		color = ThemeConfig.SinColors.Lust,
		mechanicSummary = "Puxa e troca as posições das suas cartas, bagunçando defesas e alvos.",
		introLines = {
			"Não fique tão rígido em suas fileiras...",
			"Deixe as vinhas guiarem suas peças para onde eu quiser.",
		},
		phase2Lines = {
			"Os espinhos apertam! Nenhuma posição está segura.",
		},
		defeatLines = {
			"As raízes recuam... por enquanto.",
		},
		victoryLines = {
			"Enredado até o último suspiro.",
		},
	},
	Pride = {
		sinId = "Pride",
		name = "O Orgulho",
		title = "O Trono Intocável",
		color = ThemeConfig.SinColors.Pride,
		mechanicSummary = "Despreza criaturas fracas: cartas de custo 0 ou 1 causam dano reduzido.",
		introLines = {
			"Você ousa trazer criaturas menores diante deste altar?",
			"Mostre-me algo digno, ou seus golpes serão ignorados.",
		},
		phase2Lines = {
			"Insolente! Agora até a própria balança rejeita seus fracos.",
		},
		defeatLines = {
			"Impossível... cair diante de um mortal.",
		},
		victoryLines = {
			"A hierarquia foi restaurada.",
		},
	},
	Wrath = {
		sinId = "Wrath",
		name = "A Ira",
		title = "A Brasa Inextinguível",
		color = ThemeConfig.SinColors.Wrath,
		mechanicSummary = "Ferir as criaturas da Ira aumenta o ataque delas no turno seguinte.",
		introLines = {
			"Finalmente alguém que sobreviveu até as cinzas!",
			"Bata nas minhas bestas. Cada golpe só as torna mais furiosas.",
		},
		phase2Lines = {
			"QUEIME TUDO! A fúria tomou a mesa inteira!",
		},
		defeatLines = {
			"Um incêndio digno... você venceu as brasas.",
		},
		victoryLines = {
			"Reduzido a cinzas, como todos os outros.",
		},
	},
} :: { [string]: BossDefinition }

function BossConfig.Get(sinId: string): BossDefinition?
	return BossConfig.Definitions[sinId]
end

return table.freeze(BossConfig)
