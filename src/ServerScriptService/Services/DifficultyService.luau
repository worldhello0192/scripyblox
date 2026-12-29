--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DifficultyConfig = require(ReplicatedStorage.Shared.Configs.DifficultyConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type DifficultyId = GameTypes.DifficultyId
type DifficultyDefinition = GameTypes.DifficultyDefinition

export type ActiveDifficultySession = {
	difficultyId: DifficultyId,
	selectedAt: number,
}

local DifficultyService = {}

local _sessions: { [number]: ActiveDifficultySession } = {}

function DifficultyService.SelectDifficulty(player: Player, rawId: any): (boolean, DifficultyDefinition | string)
	if not DifficultyConfig.IsValid(rawId) then
		return false, "Dificuldade inválida."
	end

	local difficultyId = rawId :: DifficultyId
	local definition = DifficultyConfig.Get(difficultyId)
	if not definition then
		return false, "Definição de dificuldade não encontrada."
	end

	_sessions[player.UserId] = {
		difficultyId = difficultyId,
		selectedAt = os.time(),
	}

	player:SetAttribute("SelectedDifficulty", difficultyId)
	return true, definition
end

function DifficultyService.GetSession(player: Player): ActiveDifficultySession?
	return _sessions[player.UserId]
end

function DifficultyService.ClearPlayer(player: Player)
	_sessions[player.UserId] = nil
end

return DifficultyService
