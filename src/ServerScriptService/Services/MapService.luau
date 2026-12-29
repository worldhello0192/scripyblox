--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DifficultyConfig = require(ReplicatedStorage.Shared.Configs.DifficultyConfig)
local MapConfig = require(ReplicatedStorage.Shared.Configs.MapConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local DifficultyService = require(script.Parent.DifficultyService)

type MapGraph = GameTypes.MapGraph
type MapNode = GameTypes.MapNode
type MapNodeKind = GameTypes.MapNodeKind
type RunMapState = GameTypes.RunMapState

local MapService = {}

local _runs: { [number]: RunMapState } = {}
local _prevNodeIds: { [number]: string } = {}

local KIND_LABELS: { [MapNodeKind]: string } = {
	Start = "Início",
	Combat = "Combate",
	ModifiedCombat = "Emboscada",
	Campfire = "Fogueira",
	Shop = "Vendedora",
	Event = "Evento",
	Boss = "Chefe",
}

local function buildMapOrder(): { string }
	local middle = table.clone(MapConfig.MiddlePool)
	for i = #middle, 2, -1 do
		local j = math.random(1, i)
		middle[i], middle[j] = middle[j], middle[i]
	end

	local order = { "Sloth", "Gluttony" }
	for _, sinId in middle do
		table.insert(order, sinId)
	end
	table.insert(order, "Wrath")
	return order
end

local function pickBalancedKind(row: number, sinThemeExclusive: string): MapNodeKind
	if row == 2 then
		return if math.random() < 0.65 then "Combat" else "Event"
	elseif row == 3 then
		local r = math.random()
		if r < 0.35 then
			return "Campfire"
		elseif r < 0.65 then
			return "Shop"
		else
			return "ModifiedCombat"
		end
	elseif row == 4 then
		return if math.random() < 0.55 then "Combat" else "Event"
	end
	return "Combat"
end

local function generateMapGraph(mapIndex: number, sinId: string): MapGraph
	local theme = MapConfig.Get(sinId) or MapConfig.Get("Sloth") :: any
	local nodes: { [string]: MapNode } = {}
	local nodeOrder: { string } = {}

	-- Controlled branching: Row 1 (1 Start) -> Row 2 (2) -> Row 3 (3) -> Row 4 (2) -> Row 5 (1 Boss) = 9 nodes (within 8..11)
	local rowLayouts = {
		{ cols = { 2 } },
		{ cols = { 1, 3 } },
		{ cols = { 1, 2, 3 } },
		{ cols = { 1, 3 } },
		{ cols = { 2 } },
	}

	local rowNodeIds: { { string } } = {}

	for rowIdx, layout in rowLayouts do
		local ids: { string } = {}
		for _, colIdx in layout.cols do
			local id = `r{rowIdx}_c{colIdx}`
			local kind: MapNodeKind = "Combat"
			local label = "Combate"

			if rowIdx == 1 then
				kind = "Start"
				label = KIND_LABELS.Start
			elseif rowIdx == #rowLayouts then
				kind = "Boss"
				label = `Chefe: {theme.title}`
			else
				kind = pickBalancedKind(rowIdx, theme.exclusiveEvent)
				label = if kind == "Event" and math.random() < 0.45
					then theme.exclusiveEvent
					else KIND_LABELS[kind]
			end

			nodes[id] = {
				id = id,
				row = rowIdx,
				col = colIdx,
				kind = kind,
				label = label,
				nextIds = {},
				visited = (rowIdx == 1),
			}
			table.insert(nodeOrder, id)
			table.insert(ids, id)
		end
		table.insert(rowNodeIds, ids)
	end

	-- Connect every node forward so there are zero disconnected paths and all reach Boss
	-- Row 1 -> Row 2 (all)
	for _, nextId in rowNodeIds[2] do
		table.insert(nodes[rowNodeIds[1][1]].nextIds, nextId)
	end
	-- Row 2 -> Row 3
	table.insert(nodes["r2_c1"].nextIds, "r3_c1")
	table.insert(nodes["r2_c1"].nextIds, "r3_c2")
	table.insert(nodes["r2_c3"].nextIds, "r3_c2")
	table.insert(nodes["r2_c3"].nextIds, "r3_c3")
	-- Row 3 -> Row 4
	table.insert(nodes["r3_c1"].nextIds, "r4_c1")
	table.insert(nodes["r3_c2"].nextIds, "r4_c1")
	table.insert(nodes["r3_c2"].nextIds, "r4_c3")
	table.insert(nodes["r3_c3"].nextIds, "r4_c3")
	-- Row 4 -> Row 5 (Boss)
	for _, prevId in rowNodeIds[4] do
		table.insert(nodes[prevId].nextIds, rowNodeIds[5][1])
	end

	return {
		mapIndex = mapIndex,
		sinId = sinId,
		title = `Mapa {mapIndex}/7 — {theme.title}`,
		subtitle = theme.subtitle,
		accentColor = theme.accentColor,
		nodes = nodes,
		nodeOrder = nodeOrder,
		currentNodeId = rowNodeIds[1][1],
		totalRows = #rowLayouts,
	}
end

function MapService.InitRun(player: Player): RunMapState
	local order = buildMapOrder()
	local diffSession = DifficultyService.GetSession(player)
	local diffDef = if diffSession then DifficultyConfig.Get(diffSession.difficultyId) else nil
	local startCandles = if diffDef then diffDef.modifiers.startingCandles else 2

	local state: RunMapState = {
		mapOrder = order,
		currentMapIndex = 1,
		currentMap = generateMapGraph(1, order[1]),
		runCompleted = false,
		candles = startCandles,
		maxCandles = startCandles,
	}
	_runs[player.UserId] = state
	_prevNodeIds[player.UserId] = state.currentMap.currentNodeId
	return state
end

function MapService.GetState(player: Player): RunMapState?
	return _runs[player.UserId]
end

function MapService.SelectNode(player: Player, nodeId: any): (boolean, { node: MapNode, state: RunMapState } | string)
	local state = _runs[player.UserId]
	if not state then
		return false, "Nenhuma run ativa."
	end
	if type(nodeId) ~= "string" then
		return false, "Nó inválido."
	end

	local map = state.currentMap
	local current = map.nodes[map.currentNodeId]
	if not current then
		return false, "Nó atual inválido."
	end

	local reachable = false
	for _, nextId in current.nextIds do
		if nextId == nodeId then
			reachable = true
			break
		end
	end
	if not reachable then
		return false, "Este caminho não está conectado ao seu nó atual."
	end

	local target = map.nodes[nodeId]
	if not target then
		return false, "Nó destino não encontrado."
	end

	_prevNodeIds[player.UserId] = map.currentNodeId
	map.currentNodeId = nodeId
	target.visited = true

	return true, { node = target, state = state }
end

function MapService.CompleteCurrentNode(player: Player): (boolean, { advancedMap: boolean, state: RunMapState } | string)
	local state = _runs[player.UserId]
	if not state then
		return false, "Nenhuma run ativa."
	end

	local map = state.currentMap
	local current = map.nodes[map.currentNodeId]
	local advancedMap = false

	if current and current.kind == "Boss" then
		if state.currentMapIndex < #state.mapOrder then
			state.currentMapIndex += 1
			local nextSin = state.mapOrder[state.currentMapIndex]
			state.currentMap = generateMapGraph(state.currentMapIndex, nextSin)
			_prevNodeIds[player.UserId] = state.currentMap.currentNodeId
			advancedMap = true
		else
			state.runCompleted = true
		end
	else
		_prevNodeIds[player.UserId] = map.currentNodeId
	end

	return true, { advancedMap = advancedMap, state = state }
end

function MapService.HandleCombatDefeat(player: Player): (boolean, { gameOver: boolean, candles: number, maxCandles: number, state: RunMapState } | string)
	local state = _runs[player.UserId]
	if not state then
		return false, "Nenhuma run ativa."
	end

	state.candles = math.max(0, state.candles - 1)
	if state.candles <= 0 then
		_runs[player.UserId] = nil
		_prevNodeIds[player.UserId] = nil
		return true, {
			gameOver = true,
			candles = 0,
			maxCandles = state.maxCandles,
			state = state,
		}
	end

	-- Return player to the node before the lost battle so Bosses/combats cannot be skipped by losing a candle
	local prevId = _prevNodeIds[player.UserId]
	if prevId and state.currentMap.nodes[prevId] then
		state.currentMap.currentNodeId = prevId
	end

	return true, {
		gameOver = false,
		candles = state.candles,
		maxCandles = state.maxCandles,
		state = state,
	}
end

function MapService.ClearPlayer(player: Player)
	_runs[player.UserId] = nil
	_prevNodeIds[player.UserId] = nil
end

return MapService
