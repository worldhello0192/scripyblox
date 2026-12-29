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
		mechanicSummary = "Adormece suas criaturas a cada 2 turnos e cria obstáculos imóveis.",
		introLines = {
			"Por que tanta pressa para sangrar sobre a madeira...",
			"Feche os olhos. Suas cartas também merecem descansar.",
		},
		phase2Lines = {
			"Já chega de agitação. O sono agora se espalha pelo tabuleiro.",
		},
		defeatLines = {
			"Mesmo imóvel... você ainda insiste em caminhar.",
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
		mechanicSummary = "Sacrifica suas próprias criaturas para recuperar a balança e fortalecer o bando.",
		introLines = {
			"Que cheiro apetitoso tem o seu pequeno baralho...",
			"Traga mais carne à mesa. Nunca é o bastante.",
		},
		phase2Lines = {
			"A fome cresceu! Tudo sobre a mesa será devorado.",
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
		mechanicSummary = "Copia ataque, vida e sigilos da sua criatura mais forte em campo.",
		introLines = {
			"Belas cartas você construiu. Posso vê-las daqui...",
			"Tudo o que é seu fica melhor quando é meu.",
		},
		phase2Lines = {
			"O espelho rachou — agora seus reflexos também atacam!",
		},
		defeatLines = {
			"Até na derrota, invejo a sua sorte...",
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
