--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type CardInstance = GameTypes.CardInstance
type TutorialActionType = GameTypes.TutorialActionType
type TutorialStepId = GameTypes.TutorialStepId

local TutorialValidation = {}

export type ValidationResult = {
	allowed: boolean,
	reason: string?,
}

function TutorialValidation.IsActionAllowed(stepId: TutorialStepId, actionType: TutorialActionType): boolean
	local def = TutorialConfig.GetStep(stepId)
	if not def then
		return false
	end
	for _, a in def.allowedActions do
		if a == actionType then
			return true
		end
	end
	return false
end

function TutorialValidation.ValidateStepAction(
	stepId: TutorialStepId,
	subPhase: number,
	actionType: TutorialActionType,
	payload: { [string]: any },
	hand: { CardInstance }
): ValidationResult
	local def = TutorialConfig.GetStep(stepId)
	if not def then
		return { allowed = false, reason = "Etapa inválida." }
	end

	if not TutorialValidation.IsActionAllowed(stepId, actionType) then
		return { allowed = false, reason = def.errorLine }
	end

	if stepId == "AtaqueEVida" and actionType == "SelectHandCard" then
		local uid = payload.cardUid
		for _, c in hand do
			if c.uid == uid and c.definitionId == "Wolf" then
				return { allowed = true }
			end
		end
		return { allowed = false, reason = def.errorLine }
	end

	if stepId == "RecursosESacrificios" then
		if subPhase == 1 then
			-- Must select Squirrel or play Squirrel onto Lane 1
			if actionType == "SelectHandCard" then
				for _, c in hand do
					if c.uid == payload.cardUid and c.definitionId == "Squirrel" then
						return { allowed = true }
					end
				end
				return { allowed = false, reason = def.errorLine }
			elseif actionType == "PlayCard" then
				local lane = payload.lane
				local cardUid = payload.cardUid
				local isSquirrel = false
				for _, c in hand do
					if c.uid == cardUid and c.definitionId == "Squirrel" then
						isSquirrel = true
						break
					end
				end
				if isSquirrel and lane == 1 then
					return { allowed = true }
				end
				return { allowed = false, reason = def.errorLine }
			end
			return { allowed = false, reason = def.errorLine }
		elseif subPhase == 2 then
			if actionType == "SacrificeLane" and payload.lane == 1 then
				return { allowed = true }
			end
			return { allowed = false, reason = def.errorLine }
		elseif subPhase == 3 then
			if actionType == "SelectHandCard" then
				for _, c in hand do
					if c.uid == payload.cardUid and c.definitionId == "Sparrow" then
						return { allowed = true }
					end
				end
				return { allowed = false, reason = def.errorLine }
			elseif actionType == "PlayCard" then
				local isSparrow = false
				for _, c in hand do
					if c.uid == payload.cardUid and c.definitionId == "Sparrow" then
						isSparrow = true
						break
					end
				end
				if isSparrow and payload.lane == 1 then
					return { allowed = true }
				end
				return { allowed = false, reason = def.errorLine }
			end
			return { allowed = false, reason = def.errorLine }
		end
	end

	if stepId == "ColocandoNoTabuleiro" then
		if actionType == "SelectHandCard" then
			for _, c in hand do
				if c.uid == payload.cardUid and c.definitionId == "Squirrel" then
					return { allowed = true }
				end
			end
			return { allowed = false, reason = def.errorLine }
		elseif actionType == "PlayCard" then
			local isSquirrel = false
			for _, c in hand do
				if c.uid == payload.cardUid and c.definitionId == "Squirrel" then
					isSquirrel = true
					break
				end
			end
			if isSquirrel and payload.lane == 2 then
				return { allowed = true }
			end
			return { allowed = false, reason = def.errorLine }
		end
	end

	if stepId == "MorteEOssos" then
		if actionType == "SelectHandCard" then
			for _, c in hand do
				if c.uid == payload.cardUid and c.definitionId == "Fox" then
					return { allowed = true }
				end
			end
			return { allowed = false, reason = def.errorLine }
		elseif actionType == "PlayCard" then
			local isFox = false
			for _, c in hand do
				if c.uid == payload.cardUid and c.definitionId == "Fox" then
					isFox = true
					break
				end
			end
			if isFox then
				return { allowed = true }
			end
			return { allowed = false, reason = def.errorLine }
		end
	end

	return { allowed = true }
end

return TutorialValidation
