--!strict

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyCatalog = require(ReplicatedStorage.Shared.Configs.EnemyCatalog)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type CardInstance = GameTypes.CardInstance

local TutorialAI = {}

local LANE_COUNT = 4

local function cloneEnemyDef(defId: string): CardInstance
	for _, def in EnemyCatalog.Pool do
		if def.id == defId then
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
	end
	local fallback = EnemyCatalog.Pool[1]
	return {
		uid = HttpService:GenerateGUID(false),
		definitionId = fallback.id,
		name = fallback.name,
		species = fallback.species,
		category = fallback.category,
		illustrationId = fallback.illustrationId,
		attack = fallback.attack,
		maxHealth = fallback.maxHealth,
		currentHealth = fallback.maxHealth,
		cost = fallback.cost,
		resourceType = fallback.resourceType,
		sigils = table.clone(fallback.sigils),
		rarity = fallback.rarity,
		description = fallback.description,
		permanentModifiers = {},
		temporaryModifiers = {},
	}
end

function TutorialAI.MakeEnemyCard(defId: string): CardInstance
	return cloneEnemyDef(defId)
end

-- Controlled AI for Step 11 (CombateFinal): queues fair enemies onto open lanes to challenge without overwhelming
function TutorialAI.PickNextQueuedEnemy(
	turn: number,
	playerLanes: { [number]: CardInstance? },
	enemyLanes: { [number]: CardInstance? },
	enemyQueue: { [number]: CardInstance? }
): (number?, CardInstance?)
	local totalEnemies = 0
	local freeQueueLanes: { number } = {}
	local contestedLane: number? = nil

	for lane = 1, LANE_COUNT do
		if enemyLanes[lane] ~= nil then
			totalEnemies += 1
		end
		if enemyQueue[lane] ~= nil then
			totalEnemies += 1
		end
		if enemyLanes[lane] == nil and enemyQueue[lane] == nil then
			table.insert(freeQueueLanes, lane)
			if playerLanes[lane] ~= nil and not contestedLane then
				contestedLane = lane
			end
		end
	end

	-- Keep board pressure controlled at <= 2 active/queued enemies in tutorial
	if #freeQueueLanes == 0 or totalEnemies >= 2 then
		return nil, nil
	end

	local chosenLane = contestedLane or freeQueueLanes[math.random(1, #freeQueueLanes)]
	local poolOrder = { "Enemy_WolfCub", "Enemy_Fox", "Enemy_Sparrow", "Enemy_Turtle", "Enemy_Wolf" }
	local pickIdx = ((turn - 1) % #poolOrder) + 1
	return chosenLane, cloneEnemyDef(poolOrder[pickIdx])
end

return TutorialAI
