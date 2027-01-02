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

local function pickBalancedKind(row: number, _sinThemeExclusive: string): MapNodeKind
	if row == 2 then
		return if math.random() < 0.45 then "Combat" else "Event"
	elseif row == 3 then
		local r = math.random()
		if r < 0.24 then
			return "Campfire"
		elseif r < 0.48 then
			return "Shop"
		else
			return "Event"
		end
	elseif row == 4 then
		local r = math.random()
		if r < 0.38 then
			return "Combat"
		elseif r < 0.72 then
			return "ModifiedCombat"
		else
			return "Event"
		end
	elseif row == 5 then
		local r = math.random()
		if r < 0.24 then
			return "Campfire"
		elseif r < 0.48 then
			return "Shop"
		else
			return "Event"
		end
	elseif row == 6 then
		return if math.random() < 0.45 then "ModifiedCombat" else "Event"
	elseif row == 7 then
		local r = math.random()
		if r < 0.28 then
			return "Campfire"
		elseif r < 0.56 then
			return "Shop"
		else
			return "Event"
		end
	elseif row == 8 then
		return if math.random() < 0.55 then "ModifiedCombat" else "Event"
	elseif row == 9 then
		return if math.random() < 0.42 then "Combat" else "Event"
	elseif row == 10 then
		local r = math.random()
		if r < 0.32 then
			return "Campfire"
		elseif r < 0.62 then
			return "Shop"
		else
			return "Event"
		end
	end
	return "Combat"
end

local COMMON_EVENT_LABELS = {
	"Altar de Sacrifício",
	"Fusão",
	"Mandíbula Trituradora",
	"Marca Sombria",
	"Prova da Tumba",
	"Escolha 3 Cartas",
	"Evento de Sangue",
}

local function generateMapGraph(mapIndex: number, sinId: string, excludeMagicCave: boolean?, totalMaps: number?): MapGraph
	local theme = MapConfig.Get(sinId) or MapConfig.Get("Sloth") :: any
	local nodes: { [string]: MapNode } = {}
	local nodeOrder: { string } = {}

	-- Extended 11-row branching path; occasionally expands 2-branch rows into a connected 3rd path
	local rowLayouts: { { cols: { number } } } = {
		{ cols = { 2 } },
		{ cols = { 1, 3 } },
		{ cols = { 1, 2, 3 } },
		{ cols = { 1, 3 } },
		{ cols = { 1, 2, 3 } },
		{ cols = { 1, 3 } },
		{ cols = { 1, 2, 3 } },
		{ cols = { 1, 3 } },
		{ cols = { 1, 2, 3 } },
		{ cols = { 1, 3 } },
		{ cols = { 2 } },
	}
	local thirdAdded = false
	for rIdx = 2, #rowLayouts - 1 do
		if #rowLayouts[rIdx].cols == 2 and math.random() < AntiLuckConfig.Map.ThirdBranchChance then
			rowLayouts[rIdx] = { cols = { 1, 2, 3 } }
			thirdAdded = true
		end
	end
	if not thirdAdded then
		-- Guarantee occasional 3rd branch connectivity even on unlucky rolls
		local fallbackRow = ({ 2, 4, 6, 8 })[math.random(1, 4)]
		rowLayouts[fallbackRow] = { cols = { 1, 2, 3 } }
	end

	local rowNodeIds: { { string } } = {}
	local commonEventBag: { string } = {}
	local prevRowEventLabels: { [string]: boolean } = {}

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
			elseif rowIdx == #rowLayouts then
				kind = "Boss"
				label = `Chefe: {theme.title}`
			else
				kind = pickBalancedKind(rowIdx, theme.exclusiveEvent)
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
		table.insert(rowNodeIds, ids)
	end

	-- Connect every node forward cleanly across all rows (supports 1->2, 1->3, 2->2, 2->3, 3->2, 3->3, 2->1, 3->1)
	for r = 1, #rowLayouts - 1 do
		local curCols = rowLayouts[r].cols
		local nxtCols = rowLayouts[r + 1].cols
		if #curCols == 1 then
			local fromId = `r{r}_c{curCols[1]}`
			for _, nc in nxtCols do
				table.insert(nodes[fromId].nextIds, `r{r + 1}_c{nc}`)
			end
		elseif #nxtCols == 1 then
			for _, cc in curCols do
				table.insert(nodes[`r{r}_c{cc}`].nextIds, `r{r + 1}_c{nxtCols[1]}`)
			end
		elseif #curCols == 2 and #nxtCols == 2 then
			table.insert(nodes[`r{r}_c1`].nextIds, `r{r + 1}_c1`)
			table.insert(nodes[`r{r}_c3`].nextIds, `r{r + 1}_c3`)
			if math.random() < 0.5 then
				table.insert(nodes[`r{r}_c1`].nextIds, `r{r + 1}_c3`)
			else
				table.insert(nodes[`r{r}_c3`].nextIds, `r{r + 1}_c1`)
			end
		elseif #curCols == 2 and #nxtCols == 3 then
			table.insert(nodes[`r{r}_c1`].nextIds, `r{r + 1}_c1`)
			table.insert(nodes[`r{r}_c1`].nextIds, `r{r + 1}_c2`)
			table.insert(nodes[`r{r}_c3`].nextIds, `r{r + 1}_c2`)
			table.insert(nodes[`r{r}_c3`].nextIds, `r{r + 1}_c3`)
		elseif #curCols == 3 and #nxtCols == 2 then
			table.insert(nodes[`r{r}_c1`].nextIds, `r{r + 1}_c1`)
			table.insert(nodes[`r{r}_c2`].nextIds, `r{r + 1}_c1`)
			table.insert(nodes[`r{r}_c2`].nextIds, `r{r + 1}_c3`)
			table.insert(nodes[`r{r}_c3`].nextIds, `r{r + 1}_c3`)
		elseif #curCols == 3 and #nxtCols == 3 then
			table.insert(nodes[`r{r}_c1`].nextIds, `r{r + 1}_c1`)
			table.insert(nodes[`r{r}_c1`].nextIds, `r{r + 1}_c2`)
			table.insert(nodes[`r{r}_c2`].nextIds, `r{r + 1}_c2`)
			table.insert(nodes[`r{r}_c3`].nextIds, `r{r + 1}_c2`)
			table.insert(nodes[`r{r}_c3`].nextIds, `r{r + 1}_c3`)
		end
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
