--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type TutorialActionType = GameTypes.TutorialActionType
type TutorialStepId = GameTypes.TutorialStepId
type TutorialStepState = GameTypes.TutorialStepState

local TutorialStepManager = {}

local _active = false
local _waitingDialogue = false
local _state: TutorialStepState? = nil
local _idleElapsed = 0
local _hintShownForStep = false
local _conn: RBXScriptConnection? = nil
local _onHintCallback: ((hintText: string) -> ())? = nil

function TutorialStepManager.Start(initialState: TutorialStepState, onHint: (hintText: string) -> ())
	TutorialStepManager.Stop()
	_active = true
	_waitingDialogue = false
	_state = initialState
	_idleElapsed = 0
	_hintShownForStep = false
	_onHintCallback = onHint

	_conn = RunService.Heartbeat:Connect(function(dt: number)
		if not _active or _waitingDialogue or not _state or _state.completed then
			return
		end
		_idleElapsed += dt
		if not _hintShownForStep and _idleElapsed >= TutorialConfig.IdleHintSeconds then
			_hintShownForStep = true
			local def = TutorialConfig.GetStep(_state.stepId)
			if def and def.hintLine ~= "" and _onHintCallback then
				_onHintCallback(def.hintLine)
			end
		end
	end)
end

function TutorialStepManager.SetWaitingDialogue(waiting: boolean)
	_waitingDialogue = waiting
	if not waiting then
		_idleElapsed = 0
	end
end

function TutorialStepManager.UpdateState(nextState: TutorialStepState)
	local prevStep = if _state then _state.stepId else nil
	local prevSub = if _state then _state.subPhase else nil
	_state = nextState
	_idleElapsed = 0
	if nextState.stepId ~= prevStep or nextState.subPhase ~= prevSub then
		_hintShownForStep = false
	end
end

function TutorialStepManager.NotifyActivity()
	_idleElapsed = 0
end

function TutorialStepManager.GetState(): TutorialStepState?
	return _state
end

function TutorialStepManager.IsActionAllowed(actionType: TutorialActionType): boolean
	if not _state then
		return false
	end
	for _, a in _state.allowedActions do
		if a == actionType then
			return true
		end
	end
	return false
end

function TutorialStepManager.Stop()
	_active = false
	_waitingDialogue = false
	_state = nil
	_idleElapsed = 0
	_hintShownForStep = false
	_onHintCallback = nil
	if _conn then
		_conn:Disconnect()
		_conn = nil
	end
end

return TutorialStepManager
