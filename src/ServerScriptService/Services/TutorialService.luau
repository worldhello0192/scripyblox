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
		race = def.race,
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
			instruction = "1/3: Selecione o Esquilo grátis na mão e coloque-o na 1ª coluna."
			highlight = "HandSquirrelAndLane1"
			reqCard = "Squirrel"
			reqLane = 1
		elseif session.subPhase == 2 then
			instruction = "2/3: Clique em SACRIFICAR e depois no Esquilo na 1ª coluna para ganhar 1 Sangue."
			highlight = "SacrificeLane1"
			reqCard = nil
			reqLane = 1
		else
			instruction = "3/3: Agora selecione o Pardal (1🩸) e invoque-o na 1ª coluna."
			highlight = "HandSparrowAndLane1"
			reqCard = "Sparrow"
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
	if not attacker then
		return false
	end
	local dmg = attacker.attack
	for _, off in { -1, 1 } do
		local adj = lane + off
		if adj >= 1 and adj <= LANE_COUNT and atkLanes[adj] then
			dmg += SigilSystem.CountSigil(atkLanes[adj] :: CardInstance, "Coragem")
		end
	end
	if defLanes[lane] then
		dmg -= SigilSystem.CountSigil(defLanes[lane] :: CardInstance, "Medo")
	end
	dmg = math.max(0, dmg)
	if dmg <= 0 then
		return false
	end

	local isFlying = SigilSystem.HasSigil(attacker, "Aéreo")
	local targets: { number } = if SigilSystem.HasSigil(attacker, "Ataque Duplo") then { lane - 1, lane + 1 } else { lane }

	for _, tLane in targets do
		if tLane < 1 or tLane > LANE_COUNT or atkLanes[lane] ~= attacker then
			continue
		end
		local defender = if isFlying then nil else defLanes[tLane]
		local actualTarget: number? = if defender then tLane else nil
		if isFlying and defLanes[tLane] then
			pushEvent(session, {
				kind = "Sigil",
				side = attackerSide,
				lane = lane,
				sigil = "Aéreo",
				text = `{attacker.name} sobrevoou {(defLanes[tLane] :: CardInstance).name}!`,
			})
		end

		pushEvent(session, {
			kind = "Attack",
			side = attackerSide,
			lane = lane,
			targetKind = if defender and actualTarget then "Card" else "Direct",
			targetLane = actualTarget,
			amount = dmg,
			text = `{attacker.name} ataca ({dmg})`,
		})

		if defender and actualTarget then
			defender.currentHealth -= dmg
			pushEvent(session, {
				kind = "Damage",
				side = defSide,
				lane = actualTarget,
				amount = dmg,
				remainingHealth = math.max(0, defender.currentHealth),
			})
			if defender.currentHealth <= 0 then
				handleDeath(session, defSide, actualTarget, 1)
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
		cloneFromCatalog("Sparrow"),
		cloneFromCatalog("Wolf"),
		cloneFromCatalog("Fox"),
	}
	session.drawPile = {
		cloneFromCatalog("Curio"),
		cloneFromCatalog("Turtle"),
		cloneFromCatalog("Goat"),
		cloneFromCatalog("Raccoon"),
		cloneFromCatalog("WolfCub"),
		cloneFromCatalog("Lion"),
	}
	session.enemyQueue[2] = TutorialAI.MakeEnemyCard("Enemy_Fox")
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
		table.insert(session.drawPile, 1, cloneFromCatalog("Sparrow"))
	elseif nextId == "RecursosESacrificios" then
		session.phase = "Action"
		ensureCardInHand(session, "Squirrel")
		ensureCardInHand(session, "Sparrow")
	elseif nextId == "ColocandoNoTabuleiro" then
		session.phase = "Action"
		ensureCardInHand(session, "Squirrel")
	elseif nextId == "SistemaDeTurnos" then
		session.phase = "Action"
		if session.enemyQueue[3] == nil and session.enemyLanes[3] == nil then
			session.enemyQueue[3] = TutorialAI.MakeEnemyCard("Enemy_Fox")
		end
	elseif nextId == "SistemaDeAtaque" then
		session.phase = "Action"
		if session.enemyLanes[3] == nil then
			session.enemyLanes[3] = TutorialAI.MakeEnemyCard("Enemy_Fox")
		end
		ensureCardInHand(session, "Wolf")
		ensureCardInHand(session, "Squirrel")
		session.blood = math.max(1, session.blood)
	elseif nextId == "MorteEOssos" then
		session.phase = "Action"
		session.bones = math.max(2, session.bones)
		ensureCardInHand(session, "Fox")
	elseif nextId == "Sigilos" then
		session.phase = "Action"
		if session.enemyLanes[4] == nil then
			session.enemyLanes[4] = TutorialAI.MakeEnemyCard("Enemy_Turtle")
		end
		ensureCardInHand(session, "Curio")
		ensureCardInHand(session, "Squirrel")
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
			cloneFromCatalog("WolfCub"),
			cloneFromCatalog("Wolf"),
			cloneFromCatalog("Squirrel"),
		},
		drawPile = {
			cloneFromCatalog("Sparrow"),
			cloneFromCatalog("Goat"),
			cloneFromCatalog("Fox"),
			cloneFromCatalog("Curio"),
			cloneFromCatalog("Turtle"),
			cloneFromCatalog("Raccoon"),
		},
		playerLanes = {},
		enemyLanes = {
			[2] = TutorialAI.MakeEnemyCard("Enemy_WolfCub"),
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

		if session.stepId == "RecursosESacrificios" then
			if session.subPhase == 1 then
				session.subPhase = 2
				reactionText = "Agora sacrifique esse Esquilo usando SACRIFICAR na Coluna 1."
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
				if pc and pc.attack > 0 and SigilSystem.HasSigil(pc, "Aéreo") and session.enemyLanes[l] ~= nil then
					hasFlyerOnBlocker = true
					break
				end
			end
			if not hasFlyerOnBlocker then
				return {
					ok = true,
					accepted = false,
					snapshot = buildCombatSnapshot(session),
					state = buildTutorialStepState(session, "Error", "Coloque uma criatura com Aéreo (Curió) na coluna 4 diante do inimigo antes de tocar o Sino."),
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
		for lane = 1, LANE_COUNT do
			local pCard = session.playerLanes[lane]
			if pCard then
				local bd = SigilSystem.CountSigil(pCard, "Quebra Ossos")
				if bd > 0 then
					session.bones += bd
				end
			end
		end

		-- Enemy turn: advance queued enemies + attack + queue next (in Step 11)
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
