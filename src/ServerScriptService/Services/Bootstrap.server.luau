--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)
local SaveService = require(script.Parent.SaveService)
local DifficultyService = require(script.Parent.DifficultyService)
local DeckService = require(script.Parent.DeckService)
local CombatService = require(script.Parent.CombatService)
local MapService = require(script.Parent.MapService)
local EventService = require(script.Parent.EventService)
local AdminService = require(script.Parent.AdminService)
local TutorialService = require(script.Parent.TutorialService)

-- Enforce landscape on mobile devices from join
StarterGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor

RemoteRegistry.InitServer()
SaveService.Start()

local getProfileFn = RemoteRegistry.GetFunction("GetProfile")
local updateSettingsFn = RemoteRegistry.GetFunction("UpdateSettings")
local selectDifficultyFn = RemoteRegistry.GetFunction("SelectDifficulty")
local getStarterIllFn = RemoteRegistry.GetFunction("GetStarterIllustrations")
local confirmStarterDeckFn = RemoteRegistry.GetFunction("ConfirmStarterDeck")
local getDeckStateFn = RemoteRegistry.GetFunction("GetDeckState")
local startCombatFn = RemoteRegistry.GetFunction("StartCombat")
local drawCardFn = RemoteRegistry.GetFunction("DrawCard")
local sacrificeLaneFn = RemoteRegistry.GetFunction("SacrificeLane")
local playCardFn = RemoteRegistry.GetFunction("PlayCard")
local endTurnFn = RemoteRegistry.GetFunction("EndTurn")
local initRunMapsFn = RemoteRegistry.GetFunction("InitRunMaps")
local getMapStateFn = RemoteRegistry.GetFunction("GetMapState")
local selectMapNodeFn = RemoteRegistry.GetFunction("SelectMapNode")
local completeMapNodeFn = RemoteRegistry.GetFunction("CompleteMapNode")
local reportCombatDefeatFn = RemoteRegistry.GetFunction("ReportCombatDefeat")
local startEventFn = RemoteRegistry.GetFunction("StartEvent")
local performEventActionFn = RemoteRegistry.GetFunction("PerformEventAction")
local adminActionFn = RemoteRegistry.GetFunction("AdminAction")
local tutorialStartFn = RemoteRegistry.GetFunction("TutorialStart")
local tutorialActionFn = RemoteRegistry.GetFunction("TutorialAction")
local tutorialExitFn = RemoteRegistry.GetFunction("TutorialExit")

-- Simple per-player rate limiting for remote calls
local _lastCallTime: { [number]: { [string]: number } } = {}

local function allowRate(player: Player, key: string, cooldown: number): boolean
	local now = os.clock()
	local byPlayer = _lastCallTime[player.UserId]
	if not byPlayer then
		byPlayer = {}
		_lastCallTime[player.UserId] = byPlayer
	end
	local last = byPlayer[key] or 0
	if now - last < cooldown then
		return false
	end
	byPlayer[key] = now
	return true
end

getProfileFn.OnServerInvoke = function(player: Player)
	if not allowRate(player, "GetProfile", 0.25) then
		return nil
	end
	return SaveService.GetProfile(player)
end

updateSettingsFn.OnServerInvoke = function(player: Player, rawSettings: any)
	if not allowRate(player, "UpdateSettings", 0.1) then
		return { ok = false, reason = "Rate limited" }
	end
	local ok, clean = SaveService.UpdateSettings(player, rawSettings)
	return { ok = ok, settings = clean }
end

selectDifficultyFn.OnServerInvoke = function(player: Player, rawDifficultyId: any)
	if not allowRate(player, "SelectDifficulty", 0.25) then
		return { ok = false, reason = "Rate limited" }
	end
	local ok, result = DifficultyService.SelectDifficulty(player, rawDifficultyId)
	if ok then
		local def = result :: any
		return {
			ok = true,
			difficultyId = def.id,
			tarotTitle = def.tarotTitle,
		}
	end
	return { ok = false, reason = result }
end

getStarterIllFn.OnServerInvoke = function(player: Player)
	if not allowRate(player, "GetStarterIllustrations", 0.2) then
		return nil
	end
	return DeckService.GenerateStarterIllustrationPool(player)
end

confirmStarterDeckFn.OnServerInvoke = function(player: Player, rawCards: any)
	if not allowRate(player, "ConfirmStarterDeck", 0.25) then
		return { ok = false, reason = "Rate limited" }
	end
	local ok, result = DeckService.ConfirmStarterDeck(player, rawCards)
	if ok then
		return { ok = true, deckState = result }
	end
	return { ok = false, reason = result }
end

getDeckStateFn.OnServerInvoke = function(player: Player)
	if not allowRate(player, "GetDeckState", 0.2) then
		return nil
	end
	return DeckService.GetDeckState(player)
end

startCombatFn.OnServerInvoke = function(player: Player)
	if not allowRate(player, "StartCombat", 0.25) then
		return { ok = false, reason = "Rate limited" }
	end
	local mapState = MapService.GetState(player)
	local isBoss = false
	local sinId: string? = nil
	local mapIdx = 1
	local candles = 2
	local maxCandles = 2
	if mapState then
		local node = mapState.currentMap.nodes[mapState.currentMap.currentNodeId]
		if node and node.kind == "Boss" then
			isBoss = true
		end
		sinId = mapState.currentMap.sinId
		mapIdx = mapState.currentMapIndex
		candles = mapState.candles
		maxCandles = mapState.maxCandles
	end
	local ok, res = CombatService.StartCombat(player, isBoss, sinId, mapIdx, candles, maxCandles)
	if ok then
		return { ok = true, snapshot = res }
	end
	return { ok = false, reason = res }
end

drawCardFn.OnServerInvoke = function(player: Player, source: any, chosenCardUid: any)
	if not allowRate(player, "DrawCard", 0.15) then
		return { ok = false, reason = "Rate limited" }
	end
	local ok, res = CombatService.DrawCard(player, source, chosenCardUid)
	if ok then
		return { ok = true, snapshot = res }
	end
	return { ok = false, reason = res }
end

sacrificeLaneFn.OnServerInvoke = function(player: Player, lane: any)
	if not allowRate(player, "SacrificeLane", 0.15) then
		return { ok = false, reason = "Rate limited" }
	end
	local ok, res = CombatService.SacrificeLane(player, lane)
	if ok then
		return { ok = true, snapshot = res }
	end
	return { ok = false, reason = res }
end

playCardFn.OnServerInvoke = function(player: Player, cardUid: any, lane: any)
	if not allowRate(player, "PlayCard", 0.15) then
		return { ok = false, reason = "Rate limited" }
	end
	local ok, res = CombatService.PlayCard(player, cardUid, lane)
	if ok then
		return { ok = true, snapshot = res }
	end
	return { ok = false, reason = res }
end

endTurnFn.OnServerInvoke = function(player: Player)
	if not allowRate(player, "EndTurn", 0.25) then
		return { ok = false, reason = "Rate limited" }
	end
	local ok, res = CombatService.EndTurn(player)
	if ok then
		return { ok = true, snapshot = res }
	end
	return { ok = false, reason = res }
end

initRunMapsFn.OnServerInvoke = function(player: Player)
	if not allowRate(player, "InitRunMaps", 0.25) then
		return { ok = false, reason = "Rate limited" }
	end
	return { ok = true, state = MapService.InitRun(player) }
end

getMapStateFn.OnServerInvoke = function(player: Player)
	if not allowRate(player, "GetMapState", 0.2) then
		return nil
	end
	return MapService.GetState(player)
end

selectMapNodeFn.OnServerInvoke = function(player: Player, nodeId: any)
	if not allowRate(player, "SelectMapNode", 0.2) then
		return { ok = false, reason = "Rate limited" }
	end
	local ok, res = MapService.SelectNode(player, nodeId)
	if ok then
		return { ok = true, data = res }
	end
	return { ok = false, reason = res }
end

completeMapNodeFn.OnServerInvoke = function(player: Player)
	if not allowRate(player, "CompleteMapNode", 0.2) then
		return { ok = false, reason = "Rate limited" }
	end
	local ok, res = MapService.CompleteCurrentNode(player)
	if ok then
		return { ok = true, data = res }
	end
	return { ok = false, reason = res }
end

reportCombatDefeatFn.OnServerInvoke = function(player: Player)
	if not allowRate(player, "ReportCombatDefeat", 0.2) then
		return { ok = false, reason = "Rate limited" }
	end
	local ok, res = MapService.HandleCombatDefeat(player)
	if ok then
		if type(res) == "table" and (res :: any).gameOver then
			DeckService.ClearBlessings(player)
		end
		return { ok = true, data = res }
	end
	return { ok = false, reason = res }
end

startEventFn.OnServerInvoke = function(player: Player, nodeKind: any)
	if not allowRate(player, "StartEvent", 0.2) then
		return { ok = false, reason = "Rate limited" }
	end
	local mapState = MapService.GetState(player)
	local sinId = if mapState then mapState.currentMap.sinId else nil
	local curNode = if mapState then mapState.currentMap.nodes[mapState.currentMap.currentNodeId] else nil
	local ok, res = EventService.StartEvent(player, tostring(nodeKind), sinId, curNode and curNode.label or nil)
	if ok then
		return { ok = true, event = res }
	end
	return { ok = false, reason = res }
end

performEventActionFn.OnServerInvoke = function(player: Player, payload: any)
	if not allowRate(player, "PerformEventAction", 0.15) then
		return { ok = false, reason = "Rate limited" }
	end
	local ok, res = EventService.PerformAction(player, payload)
	if ok then
		return { ok = true, event = res }
	end
	return { ok = false, reason = res }
end

adminActionFn.OnServerInvoke = function(player: Player, payload: any)
	if not allowRate(player, "AdminAction", 0.1) then
		return { ok = false, reason = "Rate limited" }
	end
	return AdminService.HandleAction(player, payload)
end

tutorialStartFn.OnServerInvoke = function(player: Player)
	if not allowRate(player, "TutorialStart", 0.25) then
		return { ok = false, reason = "Rate limited" }
	end
	return { ok = true, data = TutorialService.StartTutorial(player) }
end

tutorialActionFn.OnServerInvoke = function(player: Player, payload: any)
	if not allowRate(player, "TutorialAction", 0.08) then
		return { ok = false, reason = "Rate limited" }
	end
	return TutorialService.HandleAction(player, payload)
end

tutorialExitFn.OnServerInvoke = function(player: Player)
	if not allowRate(player, "TutorialExit", 0.2) then
		return { ok = false, reason = "Rate limited" }
	end
	TutorialService.ExitTutorial(player)
	return { ok = true }
end

Players.PlayerAdded:Connect(function(player: Player)
	SaveService.LoadPlayer(player)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	SaveService.UnloadPlayer(player)
	DifficultyService.ClearPlayer(player)
	DeckService.ClearPlayer(player)
	CombatService.ClearPlayer(player)
	MapService.ClearPlayer(player)
	EventService.ClearPlayer(player)
	TutorialService.ClearPlayer(player)
	_lastCallTime[player.UserId] = nil
end)

-- Handle players already present in Studio playtests
for _, player in Players:GetPlayers() do
	task.spawn(function()
		SaveService.LoadPlayer(player)
	end)
end

print("[DARK OMENS] Server Bootstrap initialized.")
