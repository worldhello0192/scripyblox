--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type PlayerSettings = GameTypes.PlayerSettings
type PlayerStats = GameTypes.PlayerStats
type PlayerSaveData = GameTypes.PlayerSaveData

local SaveService = {}

local STORE_NAME = if RunService:IsStudio() then "DarkOmens_PlayerData_Studio_v1" else "DarkOmens_PlayerData_v1"
local SAVE_VERSION = 1
local MAX_RETRIES = 3

local _dataStore: GlobalDataStore? = nil
local _apiBlockedInStudio = false
local _profiles: { [number]: PlayerSaveData } = {}
local _dirty: { [number]: boolean } = {}
local _started = false

local function isStudioApiBlockedError(err: any): boolean
	local msg = tostring(err)
	return string.find(msg, "Studio access to APIs is not allowed", 1, true) ~= nil
end

local function getStore(): GlobalDataStore?
	if _dataStore then
		return _dataStore
	end

	local ok, storeOrErr = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		_dataStore = storeOrErr
	else
		warn("[SaveService] DataStore unavailable:", storeOrErr)
	end
	return _dataStore
end

local function cloneDefaultSettings(): PlayerSettings
	return {
		masterVolume = 0.85,
		musicVolume = 0.7,
		sfxVolume = 0.85,
		graphicsQuality = 2,
		cameraSensitivity = 1.0,
		extraVisualEffects = true,
	}
end

local function cloneDefaultStats(): PlayerStats
	return {
		runsStarted = 0,
		runsWon = 0,
		bossesDefeated = 0,
		highestMapReached = 0,
	}
end

local function createDefaultProfile(): PlayerSaveData
	return {
		version = SAVE_VERSION,
		settings = cloneDefaultSettings(),
		stats = cloneDefaultStats(),
		unlocks = {},
	}
end

local function clampNumber(value: any, minVal: number, maxVal: number, fallback: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return math.clamp(value, minVal, maxVal)
end

local function sanitizeSettings(raw: any, fallback: PlayerSettings): PlayerSettings
	if type(raw) ~= "table" then
		return table.clone(fallback)
	end

	return {
		masterVolume = clampNumber(raw.masterVolume, 0, 1, fallback.masterVolume),
		musicVolume = clampNumber(raw.musicVolume, 0, 1, fallback.musicVolume),
		sfxVolume = clampNumber(raw.sfxVolume, 0, 1, fallback.sfxVolume),
		graphicsQuality = math.round(clampNumber(raw.graphicsQuality, 1, 3, fallback.graphicsQuality)),
		cameraSensitivity = clampNumber(raw.cameraSensitivity, 0.25, 2.0, fallback.cameraSensitivity),
		extraVisualEffects = if type(raw.extraVisualEffects) == "boolean"
			then raw.extraVisualEffects
			else fallback.extraVisualEffects,
	}
end

local function sanitizeProfile(raw: any): PlayerSaveData
	local defaults = createDefaultProfile()
	if type(raw) ~= "table" then
		return defaults
	end

	defaults.settings = sanitizeSettings(raw.settings, defaults.settings)

	if type(raw.stats) == "table" then
		defaults.stats = {
			runsStarted = math.max(0, math.floor(clampNumber(raw.stats.runsStarted, 0, 1e9, 0))),
			runsWon = math.max(0, math.floor(clampNumber(raw.stats.runsWon, 0, 1e9, 0))),
			bossesDefeated = math.max(0, math.floor(clampNumber(raw.stats.bossesDefeated, 0, 1e9, 0))),
			highestMapReached = math.max(0, math.floor(clampNumber(raw.stats.highestMapReached, 0, 7, 0))),
		}
	end

	if type(raw.unlocks) == "table" then
		for k, v in raw.unlocks do
			if type(k) == "string" and #k <= 64 and type(v) == "boolean" then
				defaults.unlocks[k] = v
			end
		end
	end

	return defaults
end

local function getKey(userId: number): string
	return `player_{userId}`
end

function SaveService.LoadPlayer(player: Player): PlayerSaveData
	local userId = player.UserId
	local store = getStore()
	local loaded: any = nil

	if store and not _apiBlockedInStudio then
		for attempt = 1, MAX_RETRIES do
			local ok, result = pcall(function()
				return store:GetAsync(getKey(userId))
			end)
			if ok then
				loaded = result
				break
			end
			if isStudioApiBlockedError(result) then
				_apiBlockedInStudio = true
				warn("[SaveService] Studio API access disabled; using in-memory session defaults.")
				break
			end
			warn(`[SaveService] GetAsync attempt {attempt} failed for {userId}:`, result)
			if attempt < MAX_RETRIES then
				task.wait(0.4 * attempt)
			end
		end
	end

	local profile = sanitizeProfile(loaded)
	_profiles[userId] = profile
	_dirty[userId] = false
	return profile
end

function SaveService.GetProfile(player: Player): PlayerSaveData
	local existing = _profiles[player.UserId]
	if existing then
		return existing
	end
	return SaveService.LoadPlayer(player)
end

function SaveService.UpdateSettings(player: Player, rawSettings: any): (boolean, PlayerSettings)
	local profile = SaveService.GetProfile(player)
	local clean = sanitizeSettings(rawSettings, profile.settings)
	profile.settings = clean
	_dirty[player.UserId] = true
	return true, clean
end

function SaveService.MarkTutorialCompleted(player: Player)
	local profile = SaveService.GetProfile(player)
	profile.unlocks.tutorialCompleted = true
	_dirty[player.UserId] = true
	SaveService.SavePlayer(player)
end

function SaveService.SavePlayer(player: Player): boolean
	local userId = player.UserId
	local profile = _profiles[userId]
	if not profile or not _dirty[userId] then
		return true
	end

	local store = getStore()
	if not store or _apiBlockedInStudio then
		return false
	end

	local snapshot = sanitizeProfile(profile)
	for attempt = 1, MAX_RETRIES do
		local ok, err = pcall(function()
			store:UpdateAsync(getKey(userId), function(_oldValue)
				return snapshot
			end)
		end)
		if ok then
			_dirty[userId] = false
			return true
		end
		if isStudioApiBlockedError(err) then
			_apiBlockedInStudio = true
			warn("[SaveService] Studio API access disabled; skipping DataStore write.")
			return false
		end
		warn(`[SaveService] UpdateAsync attempt {attempt} failed for {userId}:`, err)
		if attempt < MAX_RETRIES then
			task.wait(0.4 * attempt)
		end
	end

	return false
end

function SaveService.UnloadPlayer(player: Player)
	SaveService.SavePlayer(player)
	_profiles[player.UserId] = nil
	_dirty[player.UserId] = nil
end

function SaveService.Start()
	if _started then
		return
	end
	_started = true

	game:BindToClose(function()
		local activePlayers = Players:GetPlayers()
		local remaining = #activePlayers
		if remaining == 0 then
			return
		end

		local doneEvent = Instance.new("BindableEvent")
		for _, player in activePlayers do
			task.spawn(function()
				SaveService.SavePlayer(player)
				remaining -= 1
				if remaining <= 0 then
					doneEvent:Fire()
				end
			end)
		end

		if remaining > 0 then
			task.delay(25, function()
				if remaining > 0 then
					doneEvent:Fire()
				end
			end)
			doneEvent.Event:Wait()
		end
		doneEvent:Destroy()
	end)
end

return SaveService
