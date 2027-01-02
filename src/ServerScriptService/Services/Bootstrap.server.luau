--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)
local SaveService = require(script.Parent.SaveService)
local DifficultyService = require(script.Parent.DifficultyService)
local DeckService = require(script.Parent.DeckService)
local CombatService = require(script.Parent.CombatService)
local MapService = require(script.Parent.MapService)
local EventService = require(script.Parent.EventService)
local AdminService = require(script.Parent.AdminService)
local TutorialService = require(script.Parent.TutorialService)

StarterGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor

RemoteRegistry.InitServer()
SaveService.Start()

local getProfileFn = RemoteRegistry.GetFunction("GetProfile")
local updateSettingsFn = RemoteRegistry.GetFunction("UpdateSettings")
local selectDifficultyFn = RemoteRegistry.GetFunction("SelectDifficulty")
local getStarterIllFn = RemoteRegistry.GetFunction("GetStarterIllustrations")
local confirmStarterDeckFn = RemoteRegistry.GetFunction("ConfirmStarterDeck")
local startingBoonFn = RemoteRegistry.GetFunction("StartingBoon")
local selectStartingSinFn = RemoteRegistry.GetFunction("SelectStartingSin")
local getDeckStateFn = RemoteRegistry.GetFunction("GetDeckState")
local startCombatFn = RemoteRegistry.GetFunction("StartCombat")
local drawCardFn = RemoteRegistry.GetFunction("DrawCard")
local sacrificeLaneFn = RemoteRegistry.GetFunction("SacrificeLane")
local playCardFn = RemoteRegistry.GetFunction("PlayCard")
local endTurnFn = RemoteRegistry.GetFunction("EndTurn")
local combatBossActionFn = RemoteRegistry.GetFunction("CombatBossAction")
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
		DeckService.InitStarterDeckBase(player)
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

startingBoonFn.OnServerInvoke = function(player: Player, payload: any)
	if not allowRate(player, "StartingBoon", 0.2) then
		return { ok = false, reason = "Rate limited" }
	end
	local action = if type(payload) == "table" then payload.action else nil
	if action == "Roll" then
		local cards = DeckService.RollStartingBoon(player)
		if cards then
			return { ok = true, cards = cards }
		end
		return { ok = false, reason = "Vantagem inicial indisponível." }
	elseif action == "Confirm" then
		return { ok = DeckService.ConfirmStartingBoon(player) }
	end
	return { ok = false, reason = "Ação inválida." }
end

selectStartingSinFn.OnServerInvoke = function(player: Player, payload: any)
	if not allowRate(player, "SelectStartingSin", 0.18) then
		return { ok = false, reason = "Rate limited" }
	end
	local action = if type(payload) == "table" then payload.action else nil
	if action == "ChooseSin" then
		local ok, result = DeckService.RollSinStarterPack(player, payload.sinId)
		if ok then
			return {
				ok = true,
				sinId = payload.sinId,
				cards = result,
			}
		end
		return { ok = false, reason = result }
	elseif action == "ConfirmSin" then
		local ok, sinId = DeckService.ConfirmSinStarterPack(player)
		if not ok or not sinId then
			return { ok = false, reason = "Nenhum pacote de pecado pendente." }
		end
		EventService.ResetRunFlags(player)
		local mapState = MapService.InitRun(player, sinId)
		return {
			ok = true,
			sinId = sinId,
			mapState = mapState,
		}
	end
	return { ok = false, reason = "Ação inválida." }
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
	local isAmbush = false
	local sinId: string? = nil
	local mapIdx = 1
	local candles = 2
	local maxCandles = 2
	if mapState then
		local node = mapState.currentMap.nodes[mapState.currentMap.currentNodeId]
		if node and node.kind == "Boss" then
			isBoss = true
		elseif node and node.kind == "ModifiedCombat" then
			isAmbush = true
		end
		sinId = mapState.currentMap.sinId
		mapIdx = mapState.currentMapIndex
		candles = mapState.candles
		maxCandles = mapState.maxCandles
	end
	local ok, res = CombatService.StartCombat(player, isBoss, sinId, mapIdx, candles, maxCandles, isAmbush)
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

combatBossActionFn.OnServerInvoke = function(player: Player, payload: any)
	if not allowRate(player, "CombatBossAction", 0.15) then
		return { ok = false, reason = "Rate limited" }
	end
	local ok, res, extra = CombatService.HandleBossAction(player, payload)
	if ok then
		return { ok = true, snapshot = res, extra = extra }
	end
	return { ok = false, reason = res }
end

initRunMapsFn.OnServerInvoke = function(player: Player, sinId: any)
	if not allowRate(player, "InitRunMaps", 0.25) then
		return { ok = false, reason = "Rate limited" }
	end
	EventService.ResetRunFlags(player)
	local startSin = if type(sinId) == "string" then sinId else nil
	return { ok = true, state = MapService.InitRun(player, startSin) }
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

-- Keep SpawnLocation far below the dark room so avatars never flash on top of the table at join.
for _, sp in Workspace:GetDescendants() do
	if sp:IsA("SpawnLocation") then
		sp.Transparency = 1
		sp.CanCollide = false
		sp.CanTouch = false
		sp.Duration = 0
		sp.Position = Vector3.new(0, -45, 0)
	end
end

-- The 3D table scene is the whole game: the player's avatar must never be visible.
local function concealCharacter(character: Model)
	local function conceal(inst: Instance)
		if inst:IsA("BasePart") then
			inst.Transparency = 1
			inst.CanCollide = false
		elseif inst:IsA("Decal") then
			inst.Transparency = 1
		end
	end
	for _, d in character:GetDescendants() do
		conceal(d)
	end
	character.DescendantAdded:Connect(conceal)

	task.spawn(function()
		local root = character:WaitForChild("HumanoidRootPart", 10)
		if root and root:IsA("BasePart") then
			root.Anchored = true
			character:PivotTo(CFrame.new(0, -45, 0))
		end
	end)
	task.spawn(function()
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end)
end

local function watchPlayerCharacter(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		concealCharacter(character)
	end)
	if player.Character then
		local existing = player.Character
		task.spawn(concealCharacter, existing)
	end
end

Players.PlayerAdded:Connect(function(player: Player)
	watchPlayerCharacter(player)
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

for _, player in Players:GetPlayers() do
	watchPlayerCharacter(player)
	task.spawn(function()
		SaveService.LoadPlayer(player)
	end)
end

print("[DARK OMENS] Server Bootstrap initialized.")
