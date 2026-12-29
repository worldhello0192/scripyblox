--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type PlayerSettings = GameTypes.PlayerSettings

local AudioController = {}

local _initialized = false
local _masterGroup: SoundGroup
local _musicGroup: SoundGroup
local _sfxGroup: SoundGroup

local _masterVolume = 0.85
local _musicVolume = 0.7
local _sfxVolume = 0.85

-- Verified classic Roblox UI/environment sound IDs (non-copyrighted library tones)
local SOUND_IDS = {
	Hover = "rbxassetid://6895079853",
	Confirm = "rbxassetid://6895079733",
	Cancel = "rbxassetid://6895079605",
	CardSelect = "rbxassetid://12222054",
}

local function getOrCreateGroup(name: string, parent: Instance): SoundGroup
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("SoundGroup") then
		return existing
	end
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Parent = parent
	return group
end

local function applyVolumes()
	if not _initialized then
		return
	end
	_masterGroup.Volume = _masterVolume
	_musicGroup.Volume = _masterVolume * _musicVolume
	_sfxGroup.Volume = _masterVolume * _sfxVolume
end

function AudioController.Init()
	if _initialized then
		return
	end
	_initialized = true

	_masterGroup = getOrCreateGroup("MasterGroup", SoundService)
	_musicGroup = getOrCreateGroup("MusicGroup", _masterGroup)
	_sfxGroup = getOrCreateGroup("SFXGroup", _masterGroup)
	applyVolumes()
end

function AudioController.ApplySettings(settings: PlayerSettings)
	_masterVolume = settings.masterVolume
	_musicVolume = settings.musicVolume
	_sfxVolume = settings.sfxVolume
	applyVolumes()
end

function AudioController.PlaySFX(soundKey: "Hover" | "Confirm" | "Cancel" | "CardSelect", pitch: number?, volume: number?)
	if not _initialized then
		return
	end
	local soundId = SOUND_IDS[soundKey]
	if not soundId then
		return
	end

	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume or 0.4
	sound.PlaybackSpeed = pitch or 1.0
	sound.SoundGroup = _sfxGroup
	sound.Parent = SoundService

	sound.Ended:Connect(function()
		sound:Destroy()
	end)
	sound:Play()
end

return AudioController
