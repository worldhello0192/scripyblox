--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)
local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local CameraController = require(script.Parent.CameraController)
local CombatController = require(script.Parent.CombatController)
local TutorialDialogue = require(script.Parent.TutorialDialogue)
local TutorialPresentation = require(script.Parent.TutorialPresentation)
local TutorialStepManager = require(script.Parent.TutorialStepManager)

type CardInstance = GameTypes.CardInstance
type CombatSnapshot = GameTypes.CombatSnapshot
type TutorialStepId = GameTypes.TutorialStepId
type TutorialStepState = GameTypes.TutorialStepState

local TutorialController = {}

local _initialized = false
local _busy = false
local _onReturnMenu: () -> ()
local _onStartCampaign: () -> ()

local function presentStepIntroAndHighlight(state: TutorialStepState)
	TutorialDialogue.UpdateStepBanner(state)
	TutorialPresentation.SetHighlight(nil)
	TutorialStepManager.SetWaitingDialogue(true)

	local def = TutorialConfig.GetStep(state.stepId)
	if def and #def.introLines > 0 then
		TutorialDialogue.PlayIntroLines(def.introLines)
	end

	TutorialStepManager.SetWaitingDialogue(false)
	TutorialPresentation.SetHighlight(state.highlightTarget)
	TutorialPresentation.PlayStepDemo(state.stepId)

	if state.stepId == "Conclusao" then
		TutorialDialogue.ShowConclusion()
	elseif state.dialogueOnly then
		TutorialDialogue.SetAcknowledgeVisible(true)
	end
end

local function handleTutorialResult(res: any, expectAnimate: boolean?): boolean
	if not res or not res.ok then
		return false
	end

	local snap: CombatSnapshot? = res.snapshot
	local nextState: TutorialStepState? = res.state
	local prevState = TutorialStepManager.GetState()

	if snap then
		CombatController.ApplyTutorialSnapshot(snap, expectAnimate)
	end

	if nextState then
		local stepChanged = (not prevState) or (prevState.stepId ~= nextState.stepId)
		TutorialStepManager.UpdateState(nextState)
		TutorialDialogue.UpdateStepBanner(nextState)
		task.defer(function()
			TutorialPresentation.SetHighlight(nextState.highlightTarget)
		end)

		if nextState.reactionKind and nextState.reactionText then
			TutorialDialogue.ShowReaction(nextState.reactionKind, nextState.reactionText)
		end

		if stepChanged then
			task.spawn(function()
				if nextState.reactionText then
					task.wait(0.85)
				end
				presentStepIntroAndHighlight(nextState)
			end)
		end
	end

	return res.accepted == true
end

local function sendTutorialAction(payload: { [string]: any }, expectAnimate: boolean?): boolean
	if _busy then
		return false
	end
	_busy = true
	TutorialStepManager.NotifyActivity()
	local fn = RemoteRegistry.GetFunction("TutorialAction")
	local ok, res = pcall(function()
		return fn:InvokeServer(payload)
	end)
	_busy = false
	if ok then
		return handleTutorialResult(res, expectAnimate)
	end
	return false
end

function TutorialController.Init(callbacks: { onReturnMenu: () -> (), onStartCampaign: () -> () })
	if _initialized then
		return
	end
	_initialized = true
	_onReturnMenu = callbacks.onReturnMenu
	_onStartCampaign = callbacks.onStartCampaign

	TutorialDialogue.Init({
		onRepeat = function()
			local st = TutorialStepManager.GetState()
			if st then
				task.spawn(function()
					presentStepIntroAndHighlight(st)
				end)
			end
		end,
		onAcknowledge = function()
			TutorialDialogue.SetAcknowledgeVisible(false)
			sendTutorialAction({ actionType = "AcknowledgeStep" }, false)
		end,
		onExitConfirmed = function()
			TutorialController.Stop(false)
			_onReturnMenu()
		end,
		onGoMenu = function()
			TutorialController.Stop(false)
			_onReturnMenu()
		end,
		onGoCampaign = function()
			TutorialController.Stop(false)
			_onStartCampaign()
		end,
	})
end

function TutorialController.Start()
	local startFn = RemoteRegistry.GetFunction("TutorialStart")
	local res = startFn:InvokeServer()
	if not (res and res.ok and res.data) then
		_onReturnMenu()
		return
	end

	local snap: CombatSnapshot = res.data.snapshot
	local stepState: TutorialStepState = res.data.state

	CameraController.SetMode("TableCombat")
	CombatController.SetTutorialHooks({
		onSelectCard = function(card: CardInstance): boolean
			local st = TutorialStepManager.GetState()
			if not st then
				return false
			end
			if st.stepId == "Apresentacao" or st.stepId == "AtaqueEVida" then
				task.spawn(function()
					sendTutorialAction({ actionType = "SelectHandCard", cardUid = card.uid }, false)
				end)
				return true
			end
			-- In Play/Sacrifice steps validate client/server before selecting card
			local ok = sendTutorialAction({ actionType = "SelectHandCard", cardUid = card.uid }, false)
			return ok
		end,
		onDraw = function(source: "Deck" | "Squirrel")
			task.spawn(function()
				sendTutorialAction({ actionType = "DrawCard", source = source }, false)
			end)
		end,
		onSacrifice = function(lane: number)
			task.spawn(function()
				sendTutorialAction({ actionType = "SacrificeLane", lane = lane }, true)
			end)
		end,
		onPlay = function(cardUid: string, lane: number)
			task.spawn(function()
				sendTutorialAction({ actionType = "PlayCard", cardUid = cardUid, lane = lane }, true)
			end)
		end,
		onEndTurn = function()
			task.spawn(function()
				sendTutorialAction({ actionType = "EndTurn" }, true)
			end)
		end,
	})

	CombatController.Show(snap)
	TutorialDialogue.Show()
	TutorialPresentation.Start()
	TutorialStepManager.Start(stepState, function(hintText: string)
		TutorialDialogue.ShowReaction("Hint", hintText)
	end)

	task.spawn(function()
		presentStepIntroAndHighlight(stepState)
	end)
end

function TutorialController.Stop(skipServerExit: boolean?)
	TutorialStepManager.Stop()
	TutorialPresentation.Stop()
	TutorialDialogue.Hide()
	CombatController.SetTutorialHooks(nil)
	CombatController.Hide()
	CameraController.SetMode("Seated")
	if not skipServerExit then
		task.spawn(function()
			local exitFn = RemoteRegistry.GetFunction("TutorialExit")
			pcall(function()
				exitFn:InvokeServer()
			end)
		end)
	end
end

return TutorialController
