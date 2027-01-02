--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AntiLuckConfig = require(ReplicatedStorage.Shared.Configs.AntiLuckConfig)
local DifficultyConfig = require(ReplicatedStorage.Shared.Configs.DifficultyConfig)
local MapConfig = require(ReplicatedStorage.Shared.Configs.MapConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local DeckService = require(script.Parent.DeckService)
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

-- Excludes the chosen Sin map from the run and orders the remaining unlocked Sins earliest-first
-- (e.g. Sloth path starts on Gluttony; Gluttony/Envy/Greed/Wrath paths start on Sloth onward).
local function buildMapOrder(chosenSinId: string?): { string }
	local order: { string } = {}
	for _, sinId in MapConfig.UnlockedOrder do
		if sinId ~= chosenSinId then
			table.insert(order, sinId)
		end
	end
	return order
end

function MapService.IsSinUnlocked(sinId: any): boolean
	return MapConfig.IsSinUnlocked(sinId)
end

local KIND_WEIGHT_OPTIONS: { { kind: MapNodeKind, weight: number } } = {
	{ kind = "Event", weight = 39 },
	{ kind = "Combat", weight = 22 },
	{ kind = "ModifiedCombat", weight = 15 },
	{ kind = "Campfire", weight = 13 },
	{ kind = "Shop", weight = 11 },
}

local function pickBalancedKind(row: number, totalRows: number, prevRowKinds: { [MapNodeKind]: boolean }): MapNodeKind
	local pool: { { kind: MapNodeKind, weight: number } } = {}
	for _, entry in KIND_WEIGHT_OPTIONS do
		local w = entry.weight
		if row == 2 then
			if entry.kind == "ModifiedCombat" then
				w = 0
			elseif entry.kind == "Campfire" then
				w = 4
			elseif entry.kind == "Combat" then
				w = 34
			elseif entry.kind == "Event" then
				w = 46
			elseif entry.kind == "Shop" then
				w = 16
			end
		elseif row == totalRows - 1 then
			if entry.kind == "Campfire" then
				w = 28
			elseif entry.kind == "Shop" then
				w = 24
			elseif entry.kind == "Event" then
				w = 28
			elseif entry.kind == "Combat" then
				w = 12
			else
				w = 8
			end
		elseif row <= 3 and entry.kind == "ModifiedCombat" then
			w = math.floor(w * 0.45)
		end

		if (entry.kind == "Shop" or entry.kind == "Campfire") and prevRowKinds[entry.kind] then
			w = math.max(1, math.floor(w * 0.25))
		end

		if w > 0 then
			table.insert(pool, { kind = entry.kind, weight = w })
		end
	end

	local total = 0
	for _, entry in pool do
		total += entry.weight
	end
	local roll = math.random() * math.max(1, total)
	local acc = 0
	for _, entry in pool do
		acc += entry.weight
		if roll <= acc then
			return entry.kind
		end
	end
	return "Event"
end

local COMMON_EVENT_LABELS = {
	"Altar de Sacrifício",
	"Fusão",
	"Mandíbula Trituradora",
	"Marca Sombria",
	"Prova da Tumba",
	"Escolha 3 Cartas",
	"Evento de Sangue",
	"Romeu e Julieta",
	"Ciúme",
}

local WIDTH_1_TEMPLATES: { { number } } = { { 2 }, { 3 }, { 4 } }
local WIDTH_2_TEMPLATES: { { number } } = {
	{ 1, 4 },
	{ 2, 5 },
	{ 1, 5 },
	{ 2, 4 },
	{ 1, 3 },
	{ 3, 5 },
}
local WIDTH_3_TEMPLATES: { { number } } = {
	{ 1, 3, 5 },
	{ 1, 2, 4 },
	{ 2, 4, 5 },
	{ 1, 2, 5 },
	{ 1, 4, 5 },
	{ 1, 3, 4 },
	{ 2, 3, 5 },
}

local function buildRandomRowLayouts(totalRows: number): { { cols: { number } } }
	local layouts: { { cols: { number } } } = {}
	layouts[1] = { cols = { 3 } }

	local prevWidth = 1
	local bottleneckCount = 0
	local width3Count = 0

	for r = 2, totalRows - 1 do
		local w = 2
		if r == 2 then
			local roll = math.random()
			if roll < 0.24 then
				w = 1
			elseif roll < 0.78 then
				w = 2
			else
				w = 3
			end
		elseif r == totalRows - 1 then
			w = if math.random() < AntiLuckConfig.Map.ThirdBranchChance then 3 else 2
		else
			local roll = math.random()
			if prevWidth == 1 then
				w = if roll < 0.62 then 2 elseif roll < 0.90 then 3 else 1
				if r >= 4 and w == 1 then
					w = 2 -- never chain long mid-map bottlenecks
				end
			elseif prevWidth == 2 then
				if roll < 0.18 and r >= 4 and r <= totalRows - 3 and bottleneckCount < 2 then
					w = 1
				elseif roll < 0.18 + AntiLuckConfig.Map.ThirdBranchChance then
					w = 3
				else
					w = 2
				end
			else -- prevWidth == 3
				if roll < 0.16 and r >= 4 and r <= totalRows - 3 and bottleneckCount < 2 then
					w = 1
				elseif roll < 0.74 then
					w = 2
				else
					w = 3
				end
			end
		end

		if w == 1 then
			bottleneckCount += 1
		elseif w == 3 then
			width3Count += 1
		end

		local cols: { number }
		if w == 1 then
			if r <= 3 and math.random() < 0.55 then
				cols = { 3 }
			else
				cols = table.clone(WIDTH_1_TEMPLATES[math.random(1, #WIDTH_1_TEMPLATES)])
			end
		elseif w == 2 then
			cols = table.clone(WIDTH_2_TEMPLATES[math.random(1, #WIDTH_2_TEMPLATES)])
		else
			cols = table.clone(WIDTH_3_TEMPLATES[math.random(1, #WIDTH_3_TEMPLATES)])
		end

		layouts[r] = { cols = cols }
		prevWidth = w
	end

	-- Guarantee at least one 3-branch row somewhere in the map
	if width3Count == 0 and totalRows >= 6 then
		local pickR = math.random(3, totalRows - 2)
		layouts[pickR] = { cols = table.clone(WIDTH_3_TEMPLATES[math.random(1, #WIDTH_3_TEMPLATES)]) }
	end

	layouts[totalRows] = { cols = { 3 } }
	return layouts
end

local function connectRowsPlanar(nodes: { [string]: MapNode }, r: number, curCols: { number }, nxtCols: { number })
	local function addEdge(fromCol: number, toCol: number)
		local fromNode = nodes[`r{r}_c{fromCol}`]
		local toId = `r{r + 1}_c{toCol}`
		if fromNode and not table.find(fromNode.nextIds, toId) then
			table.insert(fromNode.nextIds, toId)
		end
	end

	local m = #curCols
	local n = #nxtCols

	if m == 1 then
		for _, nc in nxtCols do
			addEdge(curCols[1], nc)
		end
	elseif n == 1 then
		for _, cc in curCols do
			addEdge(cc, nxtCols[1])
		end
	elseif m == 2 and n == 2 then
		addEdge(curCols[1], nxtCols[1])
		addEdge(curCols[2], nxtCols[2])
		if math.random() < 0.45 then
			if math.random() < 0.5 then
				addEdge(curCols[1], nxtCols[2])
			else
				addEdge(curCols[2], nxtCols[1])
			end
		end
	elseif m == 2 and n == 3 then
		addEdge(curCols[1], nxtCols[1])
		addEdge(curCols[2], nxtCols[3])
		local midPick = math.random()
		if midPick < 0.35 then
			addEdge(curCols[1], nxtCols[2])
		elseif midPick < 0.70 then
			addEdge(curCols[2], nxtCols[2])
		else
			addEdge(curCols[1], nxtCols[2])
			addEdge(curCols[2], nxtCols[2])
		end
		if math.random() < 0.25 then
			addEdge(curCols[1], nxtCols[2])
		end
	elseif m == 3 and n == 2 then
		addEdge(curCols[1], nxtCols[1])
		addEdge(curCols[3], nxtCols[2])
		local midPick = math.random()
		if midPick < 0.35 then
			addEdge(curCols[2], nxtCols[1])
		elseif midPick < 0.70 then
			addEdge(curCols[2], nxtCols[2])
		else
			addEdge(curCols[2], nxtCols[1])
			addEdge(curCols[2], nxtCols[2])
		end
	elseif m == 3 and n == 3 then
		addEdge(curCols[1], nxtCols[1])
		addEdge(curCols[2], nxtCols[2])
		addEdge(curCols[3], nxtCols[3])
		if math.random() < 0.38 then
			if math.random() < 0.5 then
				addEdge(curCols[1], nxtCols[2])
			else
				addEdge(curCols[2], nxtCols[1])
			end
		end
		if math.random() < 0.38 then
			if math.random() < 0.5 then
				addEdge(curCols[2], nxtCols[3])
			else
				addEdge(curCols[3], nxtCols[2])
			end
		end
	end
end

local function generateMapGraph(mapIndex: number, sinId: string, excludeMagicCave: boolean?, totalMaps: number?): MapGraph
	local theme = MapConfig.Get(sinId) or MapConfig.Get("Sloth") :: any
	local nodes: { [string]: MapNode } = {}
	local nodeOrder: { string } = {}

	local totalRows = math.random(13, 15)
	local rowLayouts = buildRandomRowLayouts(totalRows)

	local rowNodeIds: { { string } } = {}
	local commonEventBag: { string } = {}
	local prevRowEventLabels: { [string]: boolean } = {}
	local prevRowKinds: { [MapNodeKind]: boolean } = {}

	local function refillCommonBag()
		table.clear(commonEventBag)
		for _, lbl in COMMON_EVENT_LABELS do
			table.insert(commonEventBag, lbl)
		end
		if not excludeMagicCave then
			table.insert(commonEventBag, "Caverna Mágica")
		end
		for i = #commonEventBag, 2, -1 do
			local j = math.random(1, i)
			commonEventBag[i], commonEventBag[j] = commonEventBag[j], commonEventBag[i]
		end
	end
	refillCommonBag()

	for rowIdx, layout in rowLayouts do
		local ids: { string } = {}
		local usedRowEventLabels: { [string]: boolean } = {}
		local usedKindsInRow: { [MapNodeKind]: boolean } = {}
		local allBranchKinds: { MapNodeKind } = { "Event", "Combat", "ModifiedCombat", "Shop", "Campfire" }
		for _, colIdx in layout.cols do
			local id = `r{rowIdx}_c{colIdx}`
			local kind: MapNodeKind = "Combat"
			local label = "Combate"

			if rowIdx == 1 then
				kind = "Start"
				label = KIND_LABELS.Start
			elseif rowIdx == totalRows then
				kind = "Boss"
				label = `Chefe: {theme.title}`
			else
				kind = pickBalancedKind(rowIdx, totalRows, prevRowKinds)
				if AntiLuckConfig.Map.PreventDuplicateKindsInRow and usedKindsInRow[kind] then
					local altPool: { MapNodeKind } = {}
					for _, kCand in allBranchKinds do
						if not usedKindsInRow[kCand] then
							table.insert(altPool, kCand)
						end
					end
					if #altPool > 0 then
						kind = altPool[math.random(1, #altPool)]
					end
				end
				usedKindsInRow[kind] = true

				if kind == "Event" then
					if math.random() < 0.28 and not usedRowEventLabels[theme.exclusiveEvent] and not prevRowEventLabels[theme.exclusiveEvent] then
						if sinId == "Greed" then
							label = if math.random() < 0.5 then "Baú Trancado" else "Pedágio do Mineiro"
						else
							label = theme.exclusiveEvent
						end
						usedRowEventLabels[label] = true
					else
						if #commonEventBag == 0 then
							refillCommonBag()
						end
						local pickedIdx: number? = nil
						for idx, candidate in commonEventBag do
							local adjBlocked = AntiLuckConfig.Map.AvoidAdjacentEventRepeats and prevRowEventLabels[candidate]
							if not usedRowEventLabels[candidate] and not adjBlocked then
								pickedIdx = idx
								break
							end
						end
						if not pickedIdx then
							refillCommonBag()
							for idx, candidate in commonEventBag do
								local adjBlocked = AntiLuckConfig.Map.AvoidAdjacentEventRepeats and prevRowEventLabels[candidate]
								if not usedRowEventLabels[candidate] and not adjBlocked then
									pickedIdx = idx
									break
								end
							end
						end
						if not pickedIdx then
							for idx, candidate in commonEventBag do
								if not usedRowEventLabels[candidate] then
									pickedIdx = idx
									break
								end
							end
						end
						if pickedIdx then
							label = table.remove(commonEventBag, pickedIdx) :: string
						else
							label = COMMON_EVENT_LABELS[math.random(1, #COMMON_EVENT_LABELS)]
						end
						usedRowEventLabels[label] = true
					end
				else
					label = KIND_LABELS[kind]
				end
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
		prevRowEventLabels = usedRowEventLabels
		prevRowKinds = usedKindsInRow
		table.insert(rowNodeIds, ids)
	end

	for r = 1, #rowLayouts - 1 do
		connectRowsPlanar(nodes, r, rowLayouts[r].cols, rowLayouts[r + 1].cols)
	end

	return {
		mapIndex = mapIndex,
		sinId = sinId,
		title = `Mapa {mapIndex}/{totalMaps or #MapConfig.UnlockedOrder} — {theme.title}`,
		subtitle = theme.subtitle,
		accentColor = theme.accentColor,
		nodes = nodes,
		nodeOrder = nodeOrder,
		currentNodeId = rowNodeIds[1][1],
		totalRows = #rowLayouts,
	}
end

function MapService.InitRun(player: Player, startSinId: string?): RunMapState
	local order = buildMapOrder(startSinId)
	local diffSession = DifficultyService.GetSession(player)
	local diffDef = if diffSession then DifficultyConfig.Get(diffSession.difficultyId) else nil
	local startCandles = if diffDef then diffDef.modifiers.startingCandles else 2

	local excludeCave = #DeckService.GetBlessings(player) >= 4
	local state: RunMapState = {
		mapOrder = order,
		currentMapIndex = 1,
		currentMap = generateMapGraph(1, order[1], excludeCave, #order),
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
			local excludeCave = #DeckService.GetBlessings(player) >= 4
			state.currentMap = generateMapGraph(state.currentMapIndex, nextSin, excludeCave, #state.mapOrder)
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

function MapService.ScrubMagicCaveNodes(player: Player)
	local state = _runs[player.UserId]
	if not state then
		return
	end
	for _, node in state.currentMap.nodes do
		if node.kind == "Event" and not node.visited and node.label == "Caverna Mágica" then
			node.label = COMMON_EVENT_LABELS[math.random(1, #COMMON_EVENT_LABELS)]
		end
	end
end

function MapService.AdminJumpToSin(player: Player, sinId: string): RunMapState?
	local state = _runs[player.UserId]
	if not state then
		state = MapService.InitRun(player)
	end
	local sinOrder = { "Sloth", "Gluttony", "Envy", "Greed", "Lust", "Pride", "Wrath" }
	local targetIdx = table.find(sinOrder, sinId)
	if not targetIdx then
		return nil
	end
	local excludeCave = #DeckService.GetBlessings(player) >= 4
	state.currentMapIndex = targetIdx
	state.currentMap = generateMapGraph(targetIdx, sinId, excludeCave)
	state.runCompleted = false
	_prevNodeIds[player.UserId] = state.currentMap.currentNodeId
	return state
end

return MapService
