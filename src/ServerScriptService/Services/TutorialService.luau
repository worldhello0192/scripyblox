--!strict

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardCatalog = require(ReplicatedStorage.Shared.Configs.CardCatalog)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local SaveService = require(script.Parent.SaveService)
local SigilSystem = require(script.Parent.SigilSystem)
local TutorialAI = require(script.Parent.TutorialAI)
local TutorialValidation = require(script.Parent.TutorialValidation)

type CardInstance = GameTypes.CardInstance
type CombatEvent = GameTypes.CombatEvent
type CombatPhase = GameTypes.CombatPhase
type CombatSnapshot = GameTypes.CombatSnapshot
type TutorialActionType = GameTypes.TutorialActionType
type TutorialStepId = GameTypes.TutorialStepId
type TutorialStepState = GameTypes.TutorialStepState

export type TutorialSession = {
	stepId: TutorialStepId,
	subPhase: number,
	turn: number,
	phase: CombatPhase,
	balance: number,
	blood: number,
	bones: number,
	candles: number,
	maxCandles: number,
	hasDrawnThisTurn: boolean,
	hand: { CardInstance },
	drawPile: { CardInstance },
	playerLanes: { [number]: CardInstance? },
	enemyLanes: { [number]: CardInstance? },
	enemyQueue: { [number]: CardInstance? },
	events: { CombatEvent },
	completed: boolean,
}

local TutorialService = {}

local LANE_COUNT = 4
local WIN_BALANCE = 5
local _sessions: { [number]: TutorialSession } = {}

local function cloneFromCatalog(cardId: string): CardInstance
	local def = CardCatalog.Get(cardId) or CardCatalog.Get("Squirrel") :: any
	return {
		uid = HttpService:GenerateGUID(false),
		definitionId = def.id,
		name = def.name,
		species = def.species,
		category = def.category,
		illustrationId = def.illustrationId,
		attack = def.attack,
		maxHealth = def.maxHealth,
		currentHealth = def.maxHealth,
		cost = def.cost,
		resourceType = def.resourceType,
		sigils = table.clone(def.sigils),
		rarity = def.rarity,
		description = def.description,
		permanentModifiers = {},
		temporaryModifiers = {},
	}
end

local function ensureCardInHand(session: TutorialSession, defId: string)
	for _, c in session.hand do
		if c.definitionId == defId then
			return
		end
	end
	table.insert(session.hand, cloneFromCatalog(defId))
end

local function pushEvent(session: TutorialSession, ev: CombatEvent)
	table.insert(session.events, ev)
end

local function buildCombatSnapshot(session: TutorialSession): CombatSnapshot
	local pLanes: { [any]: CardInstance? } = {}
	local eLanes: { [any]: CardInstance? } = {}
	local eQueue: { [any]: CardInstance? } = {}
	for i = 1, LANE_COUNT do
		local k = tostring(i)
		pLanes[k] = session.playerLanes[i]
		eLanes[k] = session.enemyLanes[i]
		eQueue[k] = session.enemyQueue[i]
	end
	return {
		turn = session.turn,
		phase = session.phase,
		balance = session.balance,
		blood = session.blood,
		bones = session.bones,
		candles = session.candles,
		maxCandles = session.maxCandles,
		hasDrawnThisTurn = session.hasDrawnThisTurn,
		drawPileCount = #session.drawPile,
		hand = session.hand,
		playerLanes = pLanes,
		enemyLanes = eLanes,
		enemyQueue = eQueue,
		isBoss = false,
		events = session.events,
	}
end

local function buildTutorialStepState(
	session: TutorialSession,
	reactionKind: ("Prompt" | "Success" | "Error" | "BigPlay" | "Hint")?,
	reactionText: string?
): TutorialStepState
	local def = TutorialConfig.GetStep(session.stepId) :: TutorialConfig.TutorialStepDefinition
	local instruction = def.instruction
	local highlight = def.highlightTarget
	local reqCard = def.requiredCardDefId
	local reqLane = def.requiredLane

	if session.stepId == "RecursosESacrificios" then
		if session.subPhase == 1 then
			instruction = "1/3: Selecione o Coelho grátis na mão e coloque-o na 1ª coluna."
			highlight = "HandRabbitAndLane1"
			reqCard = "Rabbit"
			reqLane = 1
		elseif session.subPhase == 2 then
			instruction = "2/3: Clique em SACRIFICAR e depois no Coelho na 1ª coluna para ganhar 1 Sangue."
			highlight = "SacrificeLane1"
			reqCard = nil
			reqLane = 1
		else
			instruction = "3/3: Agora selecione o Corvo (1🩸) e invoque-o na 1ª coluna."
			highlight = "HandRavenAndLane1"
			reqCard = "Raven"
			reqLane = 1
		end
	end

	return {
		stepId = session.stepId,
		stepIndex = def.order,
		totalSteps = #TutorialConfig.StepOrder,
		title = def.title,
		objectiveText = def.objective,
		instructionText = instruction,
		subPhase = session.subPhase,
		highlightTarget = highlight,
		allowedActions = def.allowedActions,
		requiredCardId = reqCard,
		requiredLane = reqLane,
		dialogueOnly = def.dialogueOnly,
		completed = session.completed,
		tutorialWon = (session.stepId == "Conclusao"),
		reactionKind = reactionKind,
		reactionText = reactionText,
	}
end

local function handleDeath(session: TutorialSession, side: "Player" | "Enemy", lane: number, depth: number)
	if depth > 6 then
		return
	end
	local lanes = if side == "Player" then session.playerLanes else session.enemyLanes
	local dead = lanes[lane]
	if not dead then
		return
	end
	lanes[lane] = nil
	pushEvent(session, {
		kind = "Death",
		side = side,
		lane = lane,
		text = `{dead.name} pereceu.`,
	})
	if side == "Player" then
		session.bones += 1
	end
	if SigilSystem.HasSigil(dead, "Maldita") then
		if side == "Player" then
			session.balance -= 1
		else
			session.balance += 1
		end
	end
end

local function resolveSingleAttack(session: TutorialSession, attackerSide: "Player" | "Enemy", lane: number): boolean
	local atkLanes = if attackerSide == "Player" then session.playerLanes else session.enemyLanes
	local defSide: "Player" | "Enemy" = if attackerSide == "Player" then "Enemy" else "Player"
	local defLanes = if defSide == "Player" then session.playerLanes else session.enemyLanes

	local attacker = atkLanes[lane]
	if not attacker or attacker.attack <= 0 then
		return false
	end

	local targetLane: number? = lane
	local defender = defLanes[lane]
	local isFlying = SigilSystem.HasSigil(attacker, "Voo")

	if isFlying then
		if not defender or not SigilSystem.HasSigil(defender, "Voo") then
			if defender then
				pushEvent(session, {
					kind = "Sigil",
					side = attackerSide,
					lane = lane,
					sigil = "Voo",
					text = `{attacker.name} sobrevoou {defender.name}!`,
				})
			end
			defender = nil
			targetLane = nil
		end
	end

	local dmg = attacker.attack
	pushEvent(session, {
		kind = "Attack",
		side = attackerSide,
		lane = lane,
		targetKind = if defender and targetLane then "Card" else "Direct",
		targetLane = targetLane,
		amount = dmg,
		text = `{attacker.name} ataca ({dmg})`,
	})

	if defender and targetLane then
		defender.currentHealth -= dmg
		pushEvent(session, {
			kind = "Damage",
			side = defSide,
			lane = targetLane,
			amount = dmg,
			remainingHealth = math.max(0, defender.currentHealth),
		})
		local thorns = SigilSystem.CountSigil(defender, "Espinhos")
		if thorns > 0 then
			attacker.currentHealth -= thorns
			pushEvent(session, {
				kind = "Sigil",
				side = defSide,
				lane = targetLane,
				sigil = "Espinhos",
				amount = thorns,
				text = `Espinhos devolveu {thorns} de dano!`,
			})
		end
		if defender.currentHealth <= 0 then
			handleDeath(session, defSide, targetLane, 1)
		end
		if attacker.currentHealth <= 0 and atkLanes[lane] == attacker then
			handleDeath(session, attackerSide, lane, 1)
		end
	else
		if attackerSide == "Player" then
			session.balance += dmg
		else
			session.balance -= dmg
		end
		pushEvent(session, {
			kind = "Scale",
			side = attackerSide,
			amount = dmg,
		})
	end

	if atkLanes[lane] == attacker and SigilSystem.HasSigil(attacker, "Frágil") then
		pushEvent(session, {
			kind = "Sigil",
			side = attackerSide,
			lane = lane,
			sigil = "Frágil",
		})
		handleDeath(session, attackerSide, lane, 1)
	end

	return true
end

local function setupFinalBattle(session: TutorialSession)
	session.turn = 1
	session.phase = "Action"
	session.balance = 0
	session.blood = 0
	session.bones = 0
	session.hasDrawnThisTurn = true
	session.playerLanes = {}
	session.enemyLanes = {}
	session.enemyQueue = {}
	session.hand = {
		cloneFromCatalog("Squirrel"),
		cloneFromCatalog("Raven"),
		cloneFromCatalog("Wolf"),
		cloneFromCatalog("Rat"),
	}
	session.drawPile = {
		cloneFromCatalog("Eagle"),
		cloneFromCatalog("Turtle"),
		cloneFromCatalog("Boar"),
		cloneFromCatalog("Beetle"),
		cloneFromCatalog("Fox"),
		cloneFromCatalog("Wolf"),
	}
	session.enemyQueue[2] = TutorialAI.MakeEnemyCard("Enemy_Slug")
	session.events = {}
end

local function advanceToNextStep(session: TutorialSession, player: Player)
	local curDef = TutorialConfig.GetStep(session.stepId)
	local nextId = if curDef then curDef.nextStep else nil
	if not nextId then
		session.completed = true
		return
	end

	session.stepId = nextId
	session.subPhase = 1
	session.events = {}

	if nextId == "CompraDeCartas" then
		session.phase = "Draw"
		session.hasDrawnThisTurn = false
		table.insert(session.drawPile, 1, cloneFromCatalog("Raven"))
	elseif nextId == "RecursosESacrificios" then
		session.phase = "Action"
		ensureCardInHand(session, "Rabbit")
		ensureCardInHand(session, "Raven")
	elseif nextId == "ColocandoNoTabuleiro" then
		session.phase = "Action"
		ensureCardInHand(session, "Squirrel")
	elseif nextId == "SistemaDeTurnos" then
		session.phase = "Action"
		if session.enemyQueue[3] == nil and session.enemyLanes[3] == nil then
			session.enemyQueue[3] = TutorialAI.MakeEnemyCard("Enemy_Slug")
		end
	elseif nextId == "SistemaDeAtaque" then
		session.phase = "Action"
		if session.enemyLanes[3] == nil then
			session.enemyLanes[3] = TutorialAI.MakeEnemyCard("Enemy_Slug")
		end
		ensureCardInHand(session, "Boar")
		ensureCardInHand(session, "Squirrel")
		session.blood = math.max(1, session.blood)
	elseif nextId == "MorteEOssos" then
		session.phase = "Action"
		session.bones = math.max(1, session.bones)
		ensureCardInHand(session, "Rat")
	elseif nextId == "Sigilos" then
		session.phase = "Action"
		if session.enemyLanes[4] == nil then
			session.enemyLanes[4] = TutorialAI.MakeEnemyCard("Enemy_Turtle")
		end
		ensureCardInHand(session, "Eagle")
		ensureCardInHand(session, "Squirrel")
		-- Grant 1 Blood reserve so player can summon Eagle easily with a single sacrifice
		session.blood = math.max(1, session.blood)
	elseif nextId == "CombateFinal" then
		setupFinalBattle(session)
	elseif nextId == "Conclusao" then
		session.completed = true
		session.phase = "Victory"
		SaveService.MarkTutorialCompleted(player)
	end
end

function TutorialService.StartTutorial(player: Player): { snapshot: CombatSnapshot, state: TutorialStepState }
	local session: TutorialSession = {
		stepId = "Apresentacao",
		subPhase = 1,
		turn = 1,
		phase = "Action",
		balance = 0,
		blood = 0,
		bones = 0,
		candles = 2,
		maxCandles = 2,
		hasDrawnThisTurn = true,
		hand = {
			cloneFromCatalog("Rabbit"),
			cloneFromCatalog("Wolf"),
			cloneFromCatalog("Squirrel"),
		},
		drawPile = {
			cloneFromCatalog("Raven"),
			cloneFromCatalog("Boar"),
			cloneFromCatalog("Rat"),
			cloneFromCatalog("Eagle"),
			cloneFromCatalog("Turtle"),
			cloneFromCatalog("Beetle"),
		},
		playerLanes = {},
		enemyLanes = {
			[2] = TutorialAI.MakeEnemyCard("Enemy_Rat"),
		},
		enemyQueue = {},
		events = {},
		completed = false,
	}
	_sessions[player.UserId] = session

	return {
		snapshot = buildCombatSnapshot(session),
		state = buildTutorialStepState(session, "Prompt", nil),
	}
end

function TutorialService.HandleAction(player: Player, rawPayload: any): { [string]: any }
	local session = _sessions[player.UserId]
	if not session then
		return { ok = false, reason = "Nenhuma sessão de tutorial ativa." }
	end
	if type(rawPayload) ~= "table" or type(rawPayload.actionType) ~= "string" then
		return { ok = false, reason = "Ação de tutorial inválida." }
	end

	local actionType = rawPayload.actionType :: TutorialActionType
	local check = TutorialValidation.ValidateStepAction(session.stepId, session.subPhase, actionType, rawPayload, session.hand)
	if not check.allowed then
		return {
			ok = true,
			accepted = false,
			snapshot = buildCombatSnapshot(session),
			state = buildTutorialStepState(session, "Error", check.reason),
		}
	end

	session.events = {}
	local prevStepDef = TutorialConfig.GetStep(session.stepId) :: TutorialConfig.TutorialStepDefinition
	local reactionKind: ("Prompt" | "Success" | "Error" | "BigPlay" | "Hint") = "Success"
	local reactionText: string? = nil
	local stepCompleted = false

	if actionType == "SelectHandCard" then
		if session.stepId == "Apresentacao" or session.stepId == "AtaqueEVida" then
			reactionText = prevStepDef.successLine
			stepCompleted = true
			advanceToNextStep(session, player)
		else
			-- Selection during play/sacrifice steps succeeds silently until play happens
			return {
				ok = true,
				accepted = true,
				stepCompleted = false,
				snapshot = buildCombatSnapshot(session),
				state = buildTutorialStepState(session, nil, nil),
			}
		end
	elseif actionType == "AcknowledgeStep" then
		reactionText = prevStepDef.successLine
		stepCompleted = true
		advanceToNextStep(session, player)
	elseif actionType == "DrawCard" then
		if session.phase ~= "Draw" then
			return {
				ok = true,
				accepted = false,
				snapshot = buildCombatSnapshot(session),
				state = buildTutorialStepState(session, "Error", prevStepDef.errorLine),
			}
		end
		if rawPayload.source == "Squirrel" then
			table.insert(session.hand, cloneFromCatalog("Squirrel"))
		elseif #session.drawPile > 0 then
			table.insert(session.hand, table.remove(session.drawPile, 1) :: CardInstance)
		else
			return {
				ok = true,
				accepted = false,
				snapshot = buildCombatSnapshot(session),
				state = buildTutorialStepState(session, "Error", "O monte está vazio; pegue um Esquilo."),
			}
		end
		session.hasDrawnThisTurn = true
		session.phase = "Action"
		if session.stepId == "CompraDeCartas" then
			reactionText = prevStepDef.successLine
			stepCompleted = true
			advanceToNextStep(session, player)
		else
			return {
				ok = true,
				accepted = true,
				stepCompleted = false,
				snapshot = buildCombatSnapshot(session),
				state = buildTutorialStepState(session, nil, nil),
			}
		end
	elseif actionType == "SacrificeLane" then
		local lane = rawPayload.lane
		local victim = if type(lane) == "number" then session.playerLanes[lane] else nil
		if session.phase ~= "Action" or not victim then
			return {
				ok = true,
				accepted = false,
				snapshot = buildCombatSnapshot(session),
				state = buildTutorialStepState(session, "Error", prevStepDef.errorLine),
			}
		end
		session.playerLanes[lane] = nil
		session.blood += 1
		session.bones += 1
		pushEvent(session, { kind = "Sacrifice", side = "Player", lane = lane, amount = 1 })

		if session.stepId == "RecursosESacrificios" and session.subPhase == 2 then
			session.subPhase = 3
			reactionText = "Bom. Esse sangue agora sustenta uma criatura mais forte. Invoque o Corvo na 1ª coluna."
			return {
				ok = true,
				accepted = true,
				stepCompleted = false,
				snapshot = buildCombatSnapshot(session),
				state = buildTutorialStepState(session, "Prompt", reactionText),
			}
		end
		return {
			ok = true,
			accepted = true,
			stepCompleted = false,
			snapshot = buildCombatSnapshot(session),
			state = buildTutorialStepState(session, nil, nil),
		}
	elseif actionType == "PlayCard" then
		local uid = rawPayload.cardUid
		local lane = rawPayload.lane
		if session.phase ~= "Action" or type(lane) ~= "number" or lane < 1 or lane > LANE_COUNT or session.playerLanes[lane] ~= nil then
			return {
				ok = true,
				accepted = false,
				snapshot = buildCombatSnapshot(session),
				state = buildTutorialStepState(session, "Error", prevStepDef.errorLine),
			}
		end
		local idx: number? = nil
		local card: CardInstance? = nil
		for i, c in session.hand do
			if c.uid == uid then
				idx = i
				card = c
				break
			end
		end
		if not idx or not card then
			return {
				ok = true,
				accepted = false,
				snapshot = buildCombatSnapshot(session),
				state = buildTutorialStepState(session, "Error", prevStepDef.errorLine),
			}
		end
		if card.resourceType == "Blood" and session.blood < card.cost then
			return {
				ok = true,
				accepted = false,
				snapshot = buildCombatSnapshot(session),
				state = buildTutorialStepState(session, "Error", `Falta sangue! Sacrifique criaturas primeiro (custa {card.cost}🩸).`),
			}
		elseif card.resourceType == "Bones" and session.bones < card.cost then
			return {
				ok = true,
				accepted = false,
				snapshot = buildCombatSnapshot(session),
				state = buildTutorialStepState(session, "Error", `Faltam ossos! (custa {card.cost}🦴).`),
			}
		end
		if card.resourceType == "Blood" then
			session.blood -= card.cost
		elseif card.resourceType == "Bones" then
			session.bones -= card.cost
		end
		table.remove(session.hand, idx)
		session.playerLanes[lane] = card
		pushEvent(session, { kind = "Play", side = "Player", lane = lane })
		if SigilSystem.HasSigil(card, "Investida") then
			resolveSingleAttack(session, "Player", lane)
		end

		if session.stepId == "RecursosESacrificios" then
			if session.subPhase == 1 then
				session.subPhase = 2
				reactionText = "Agora sacrifique esse Coelho usando SACRIFICAR na Coluna 1."
				return {
					ok = true,
					accepted = true,
					stepCompleted = false,
					snapshot = buildCombatSnapshot(session),
					state = buildTutorialStepState(session, "Prompt", reactionText),
				}
			elseif session.subPhase == 3 then
				reactionKind = "BigPlay"
				reactionText = prevStepDef.bigPlayLine or prevStepDef.successLine
				stepCompleted = true
				advanceToNextStep(session, player)
			end
		elseif session.stepId == "ColocandoNoTabuleiro" or session.stepId == "MorteEOssos" then
			reactionText = prevStepDef.successLine
			stepCompleted = true
			advanceToNextStep(session, player)
		elseif session.stepId == "CombateFinal" and session.balance >= WIN_BALANCE then
			reactionKind = "BigPlay"
			reactionText = prevStepDef.successLine
			stepCompleted = true
			advanceToNextStep(session, player)
		else
			return {
				ok = true,
				accepted = true,
				stepCompleted = false,
				snapshot = buildCombatSnapshot(session),
				state = buildTutorialStepState(session, nil, nil),
			}
		end
	elseif actionType == "EndTurn" then
		if session.phase ~= "Action" then
			return {
				ok = true,
				accepted = false,
				snapshot = buildCombatSnapshot(session),
				state = buildTutorialStepState(session, "Error", prevStepDef.errorLine),
			}
		end
		-- Pre-check step conditions before mutating blood/lanes
		if session.stepId == "SistemaDeAtaque" then
			local hasAttacker = false
			for l = 1, LANE_COUNT do
				local pc = session.playerLanes[l]
				if pc and pc.attack > 0 then
					hasAttacker = true
					break
				end
			end
			if not hasAttacker then
				return {
					ok = true,
					accepted = false,
					snapshot = buildCombatSnapshot(session),
					state = buildTutorialStepState(session, "Error", prevStepDef.errorLine),
				}
			end
		elseif session.stepId == "Sigilos" then
			local hasFlyerOnBlocker = false
			for l = 1, LANE_COUNT do
				local pc = session.playerLanes[l]
				if pc and pc.attack > 0 and SigilSystem.HasSigil(pc, "Voo") and session.enemyLanes[l] ~= nil then
					hasFlyerOnBlocker = true
					break
				end
			end
			if not hasFlyerOnBlocker then
				return {
					ok = true,
					accepted = false,
					snapshot = buildCombatSnapshot(session),
					state = buildTutorialStepState(session, "Error", "Coloque uma criatura com Voo (Águia Cinzenta) na coluna 4 diante do inimigo antes de tocar o Sino."),
				}
			end
		end

		session.blood = 0
		for lane = 1, LANE_COUNT do
			local pCard = session.playerLanes[lane]
			if pCard then
				resolveSingleAttack(session, "Player", lane)
			end
		end

		-- Enemy turn: advance queued enemies + regenerate + attack + queue next (in Step 11)
		for lane = 1, LANE_COUNT do
			local q = session.enemyQueue[lane]
			if q and session.enemyLanes[lane] == nil then
				session.enemyQueue[lane] = nil
				session.enemyLanes[lane] = q
				pushEvent(session, { kind = "Play", side = "Enemy", lane = lane })
			end
		end
		for lane = 1, LANE_COUNT do
			local eCard = session.enemyLanes[lane]
			if eCard then
				local regen = SigilSystem.CountSigil(eCard, "Regeneração")
				if regen > 0 and eCard.currentHealth < eCard.maxHealth then
					eCard.currentHealth = math.min(eCard.maxHealth, eCard.currentHealth + regen)
				end
				resolveSingleAttack(session, "Enemy", lane)
			end
		end

		if session.stepId == "CombateFinal" then
			if session.balance >= WIN_BALANCE then
				reactionKind = "BigPlay"
				reactionText = prevStepDef.successLine
				stepCompleted = true
				advanceToNextStep(session, player)
			elseif session.balance <= -WIN_BALANCE then
				setupFinalBattle(session)
				return {
					ok = true,
					accepted = true,
					stepCompleted = false,
					snapshot = buildCombatSnapshot(session),
					state = buildTutorialStepState(session, "Error", "A balança pendeu contra você. Recomponha suas jogadas e tente novamente."),
				}
			else
				local qLane, qCard = TutorialAI.PickNextQueuedEnemy(session.turn, session.playerLanes, session.enemyLanes, session.enemyQueue)
				if qLane and qCard then
					session.enemyQueue[qLane] = qCard
					pushEvent(session, { kind = "Turn", side = "Enemy", lane = qLane })
				end
				session.turn += 1
				session.phase = "Draw"
				session.hasDrawnThisTurn = false
				return {
					ok = true,
					accepted = true,
					stepCompleted = false,
					snapshot = buildCombatSnapshot(session),
					state = buildTutorialStepState(session, nil, nil),
				}
			end
		elseif session.stepId == "SistemaDeTurnos" or session.stepId == "SistemaDeAtaque" or session.stepId == "Sigilos" then
			session.turn += 1
			reactionText = prevStepDef.successLine
			stepCompleted = true
			advanceToNextStep(session, player)
		end
	end

	return {
		ok = true,
		accepted = true,
		stepCompleted = stepCompleted,
		snapshot = buildCombatSnapshot(session),
		state = buildTutorialStepState(session, reactionKind, reactionText),
	}
end

function TutorialService.ExitTutorial(player: Player)
	_sessions[player.UserId] = nil
	return { ok = true }
end

function TutorialService.ClearPlayer(player: Player)
	_sessions[player.UserId] = nil
end

return TutorialService
