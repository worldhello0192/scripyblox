--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CardCatalog = require(ReplicatedStorage.Shared.Configs.CardCatalog)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local CombatService = require(script.Parent.CombatService)
local DeckService = require(script.Parent.DeckService)
local DifficultyService = require(script.Parent.DifficultyService)
local EventService = require(script.Parent.EventService)
local MapService = require(script.Parent.MapService)

type EventKind = GameTypes.EventKind

local AdminService = {}

function AdminService.IsAuthorized(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	return false
end

local function ensureRunInitialized(player: Player)
	if not DifficultyService.GetSession(player) then
		DifficultyService.SelectDifficulty(player, "Medium")
	end
	local deck = DeckService.GetDeckState(player)
	if not deck or not deck.starterConfirmed then
		local pool = DeckService.GenerateStarterIllustrationPool(player)
		DeckService.ConfirmStarterDeck(player, {
			{ attack = 1, health = 2, bloodCost = 1, illustrationId = pool[1] },
			{ attack = 1, health = 2, bloodCost = 1, illustrationId = pool[2] },
			{ attack = 0, health = 2, bloodCost = 1, illustrationId = pool[3] },
		})
	end
	if not MapService.GetState(player) then
		MapService.InitRun(player)
	end
end

function AdminService.HandleAction(player: Player, payload: any): { [string]: any }
	if not AdminService.IsAuthorized(player) then
		return { ok = false, reason = "Não autorizado." }
	end
	if type(payload) ~= "table" or type(payload.action) ~= "string" then
		return { ok = false, reason = "Ação inválida." }
	end

	local action = payload.action
	if action == "CheckAuth" then
		return { ok = true, authorized = true }
	end

	ensureRunInitialized(player)

	if action == "JumpMap" then
		local sinId = tostring(payload.sinId or "Sloth")
		local state = MapService.AdminJumpToSin(player, sinId)
		if state then
			return { ok = true, kind = "Map", state = state }
		end
		return { ok = false, reason = "Mapa inválido." }
	elseif action == "StartBoss" then
		local sinId = tostring(payload.sinId or "Sloth")
		local state = MapService.AdminJumpToSin(player, sinId)
		if not state then
			return { ok = false, reason = "Pecado inválido." }
		end
		local ok, res = CombatService.StartCombat(player, true, sinId, state.currentMapIndex, state.candles, state.maxCandles)
		if ok then
			return { ok = true, kind = "Combat", snapshot = res }
		end
		return { ok = false, reason = res }
	elseif action == "StartCombat" then
		local state = MapService.GetState(player)
		local mapIdx = if state then state.currentMapIndex else 1
		local sinId = if state then state.currentMap.sinId else nil
		local candles = if state then state.candles else 2
		local maxC = if state then state.maxCandles else 2
		local isAmbush = (payload.isModified == true)
		local ok, res = CombatService.StartCombat(player, false, sinId, mapIdx, candles, maxC, isAmbush)
		if ok then
			return { ok = true, kind = "Combat", snapshot = res }
		end
		return { ok = false, reason = res }
	elseif action == "StartEvent" then
		local eventKind = tostring(payload.eventKind or "Campfire") :: EventKind
		local ok, res = EventService.StartExactEvent(player, eventKind)
		if ok then
			return { ok = true, kind = "Event", event = res }
		end
		return { ok = false, reason = res }
	elseif action == "AddGold" then
		local amt = if type(payload.amount) == "number" then payload.amount else 50
		local gold = DeckService.AddGold(player, amt)
		return { ok = true, kind = "Info", message = `Ouro atual: {gold}` }
	elseif action == "AddCandle" then
		local state = MapService.GetState(player)
		if state then
			state.maxCandles = math.max(state.maxCandles, 3)
			state.candles = math.min(state.maxCandles, state.candles + 1)
			return { ok = true, kind = "Info", message = `Velas: {state.candles}/{state.maxCandles}` }
		end
		return { ok = false, reason = "Sem run ativa." }
	elseif action == "AddRandomCard" then
		local state = MapService.GetState(player)
		local sinId = if state then state.currentMap.sinId else nil
		local pool = CardCatalog.GetPoolForMap(sinId, true)
		if #pool > 0 then
			local picked = pool[math.random(1, #pool)]
			local added = DeckService.AddCardFromDef(player, picked)
			if added then
				return { ok = true, kind = "Info", message = `Carta adicionada: {added.name}` }
			end
		end
		return { ok = false, reason = "Falha ao adicionar carta." }
	elseif action == "WinCombat" then
		local ok, res = CombatService.AdminForceVictory(player)
		if ok then
			return { ok = true, kind = "Combat", snapshot = res }
		end
		return { ok = false, reason = res }
	elseif action == "BossPhase2" then
		local ok, res = CombatService.AdminTriggerBossPhase2(player)
		if ok then
			return { ok = true, kind = "CombatTransition", snapshot = res }
		end
		return { ok = false, reason = res }
	end

	return { ok = false, reason = "Ação desconhecida." }
end

return AdminService
