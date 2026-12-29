--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type PlayerSettings = GameTypes.PlayerSettings

local VFXController = {}

type CandleRecord = {
	light: PointLight,
	baseBrightness: number,
	baseRange: number,
	flame: BasePart?,
	baseFlameSize: Vector3?,
	phase: number,
}

local _started = false
local _candles: { CandleRecord } = {}
local _dustEmitters: { ParticleEmitter } = {}
local _extraEffectsEnabled = true
local _elapsed = 0

local function collectRoomEffects()
	table.clear(_candles)
	table.clear(_dustEmitters)

	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return
	end

	for _, desc in room:GetDescendants() do
		if desc:IsA("PointLight") and desc.Name == "CandleLight" then
			local parentModel = desc:FindFirstAncestorWhichIsA("Model")
			local flame = if parentModel then parentModel:FindFirstChild("Flame") else nil
			table.insert(_candles, {
				light = desc,
				baseBrightness = desc.Brightness,
				baseRange = desc.Range,
				flame = if flame and flame:IsA("BasePart") then flame else nil,
				baseFlameSize = if flame and flame:IsA("BasePart") then flame.Size else nil,
				phase = #_candles * 2.17,
			})
		elseif desc:IsA("ParticleEmitter") and desc.Name == "DustParticles" then
			table.insert(_dustEmitters, desc)
		end
	end
end

function VFXController.ApplySettings(settings: PlayerSettings)
	_extraEffectsEnabled = settings.extraVisualEffects

	for _, emitter in _dustEmitters do
		emitter.Enabled = _extraEffectsEnabled
	end

	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Enabled = _extraEffectsEnabled and settings.graphicsQuality >= 2
	end

	local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if dof then
		dof.Enabled = _extraEffectsEnabled and settings.graphicsQuality >= 3
	end
end

function VFXController.Start()
	if _started then
		return
	end
	_started = true

	collectRoomEffects()

	RunService.Heartbeat:Connect(function(dt: number)
		_elapsed += dt
		for _, candle in _candles do
			local wave = math.sin(_elapsed * 5.2 + candle.phase) * 0.6
				+ math.sin(_elapsed * 11.7 + candle.phase * 1.3) * 0.4
			candle.light.Brightness = candle.baseBrightness + wave * 0.16
			candle.light.Range = candle.baseRange + wave * 0.35

			if candle.flame and candle.baseFlameSize then
				local scaleY = 1 + wave * 0.08
				candle.flame.Size = Vector3.new(
					candle.baseFlameSize.X,
					candle.baseFlameSize.Y * scaleY,
					candle.baseFlameSize.Z
				)
			end
		end
	end)
end

return VFXController
