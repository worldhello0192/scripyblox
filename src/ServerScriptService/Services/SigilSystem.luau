--!strict

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type CardInstance = GameTypes.CardInstance

local SigilSystem = {}

function SigilSystem.HasSigil(card: CardInstance, sigilId: string): boolean
	for _, s in card.sigils do
		if s == sigilId then
			return true
		end
	end
	return false
end

function SigilSystem.CountSigil(card: CardInstance, sigilId: string): number
	local count = 0
	for _, s in card.sigils do
		if s == sigilId then
			count += 1
		end
	end
	return count
end

function SigilSystem.CloneAsSpawnedCopy(card: CardInstance): CardInstance
	local filteredSigils: { string } = {}
	for _, s in card.sigils do
		-- Strip Multiplicação on spawned copies to prevent infinite death-spawn loops
		if s ~= "Multiplicação" then
			table.insert(filteredSigils, s)
		end
	end

	return {
		uid = HttpService:GenerateGUID(false),
		definitionId = card.definitionId,
		name = card.name .. " (Cria)",
		species = card.species,
		category = card.category,
		illustrationId = card.illustrationId,
		attack = card.attack,
		maxHealth = math.max(1, card.maxHealth),
		currentHealth = math.max(1, card.maxHealth),
		cost = card.cost,
		resourceType = card.resourceType,
		sigils = filteredSigils,
		rarity = card.rarity,
		description = card.description,
		permanentModifiers = table.clone(card.permanentModifiers),
		temporaryModifiers = {},
	}
end

return SigilSystem
