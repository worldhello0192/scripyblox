--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BossConfig = require(ReplicatedStorage.Shared.Configs.BossConfig)
local DialogueController = require(script.Parent.DialogueController)

local BossVisualController = {}

type SavedLightingState = {
	ambient: Color3,
	outdoorAmbient: Color3,
	ccTint: Color3?,
	ccContrast: number?,
	atmColor: Color3?,
	atmDecay: Color3?,
	spotColor: Color3?,
	spotBrightness: number?,
	keyPointColor: Color3?,
	boardPointColor: Color3?,
}

local _active = false
local _conn: RBXScriptConnection? = nil
local _elapsed = 0
local _eyeBasePositions: { [BasePart]: Vector3 } = {}
local _eyeBaseSizes: { [BasePart]: Vector3 } = {}
local _phase2Boost = false
local _activeSinColor: Color3? = nil
local _savedLighting: SavedLightingState? = nil

local function getBossModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end
	local boss = room:FindFirstChild("BossEntity")
	return if boss and boss:IsA("Model") then boss else nil
end

local function getRoomLights()
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil, nil, nil
	end
	local keyHolder = room:FindFirstChild("TableKeyLightHolder")
	local spot = if keyHolder then keyHolder:FindFirstChild("TableSpotLight") else nil
	local keyPoint = if keyHolder then keyHolder:FindFirstChild("PointLight") else nil
	local sheenHolder = room:FindFirstChild("BoardWarmSheen")
	local boardPoint = if sheenHolder then sheenHolder:FindFirstChild("PointLight") else nil

	return
		if spot and spot:IsA("SpotLight") then spot else nil,
		if keyPoint and keyPoint:IsA("PointLight") then keyPoint else nil,
		if boardPoint and boardPoint:IsA("PointLight") then boardPoint else nil
end

local function ensureSavedLighting(): SavedLightingState
	if _savedLighting then
		return _savedLighting
	end
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	local spot, keyPoint, boardPoint = getRoomLights()

	local saved: SavedLightingState = {
		ambient = Lighting.Ambient,
		outdoorAmbient = Lighting.OutdoorAmbient,
		ccTint = if cc then cc.TintColor else nil,
		ccContrast = if cc then cc.Contrast else nil,
		atmColor = if atm then atm.Color else nil,
		atmDecay = if atm then atm.Decay else nil,
		spotColor = if spot then spot.Color else nil,
		spotBrightness = if spot then spot.Brightness else nil,
		keyPointColor = if keyPoint then keyPoint.Color else nil,
		boardPointColor = if boardPoint then boardPoint.Color else nil,
	}
	_savedLighting = saved
	return saved
end

local function applyBossEnvironmentColor(color: Color3, phase2: boolean)
	ensureSavedLighting()
	local ti = TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local envTint = Color3.fromRGB(255, 244, 236):Lerp(color, if phase2 then 0.68 else 0.56)
	DialogueController.SetRestingTint(envTint)

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		TweenService:Create(cc, ti, {
			TintColor = envTint,
			Contrast = if phase2 then 0.24 else 0.20,
		}):Play()
	end

	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if atm then
		local atmTint = Color3.fromRGB(10, 8, 12):Lerp(color, if phase2 then 0.42 else 0.30)
		local decayTint = Color3.fromRGB(6, 5, 8):Lerp(color, if phase2 then 0.35 else 0.24)
		TweenService:Create(atm, ti, { Color = atmTint, Decay = decayTint }):Play()
	end

	local darkAmb = Color3.fromRGB(8, 7, 10):Lerp(color, if phase2 then 0.34 else 0.24)
	TweenService:Create(Lighting, ti, {
		Ambient = darkAmb,
		OutdoorAmbient = darkAmb,
	}):Play()

	local lightCol = color:Lerp(Color3.new(1, 1, 1), 0.16)
	local spot, keyPoint, boardPoint = getRoomLights()
	if spot then
		local saved = _savedLighting
		local baseBri = if saved and saved.spotBrightness then saved.spotBrightness else spot.Brightness
		TweenService:Create(spot, ti, {
			Color = lightCol,
			Brightness = if phase2 then baseBri * 1.18 else baseBri * 1.05,
		}):Play()
	end
	if keyPoint then
		TweenService:Create(keyPoint, ti, { Color = lightCol }):Play()
	end
	if boardPoint then
		TweenService:Create(boardPoint, ti, { Color = lightCol }):Play()
	end
end

local function restoreEnvironmentColor()
	DialogueController.SetRestingTint(nil)
	local saved = _savedLighting
	if not saved then
		return
	end
	local ti = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	TweenService:Create(Lighting, ti, {
		Ambient = saved.ambient,
		OutdoorAmbient = saved.outdoorAmbient,
	}):Play()

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc and saved.ccTint then
		TweenService:Create(cc, ti, {
			TintColor = saved.ccTint,
			Contrast = saved.ccContrast or cc.Contrast,
		}):Play()
	end

	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if atm and saved.atmColor then
		TweenService:Create(atm, ti, {
			Color = saved.atmColor,
			Decay = saved.atmDecay or atm.Decay,
		}):Play()
	end

	local spot, keyPoint, boardPoint = getRoomLights()
	if spot and saved.spotColor then
		TweenService:Create(spot, ti, {
			Color = saved.spotColor,
			Brightness = saved.spotBrightness or spot.Brightness,
		}):Play()
	end
	if keyPoint and saved.keyPointColor then
		TweenService:Create(keyPoint, ti, { Color = saved.keyPointColor }):Play()
	end
	if boardPoint and saved.boardPointColor then
		TweenService:Create(boardPoint, ti, { Color = saved.boardPointColor }):Play()
	end
	_savedLighting = nil
end

function BossVisualController.Show(sinId: string)
	local def = BossConfig.Get(sinId)
	local color = if def then def.color else Color3.fromRGB(255, 210, 140)
	_activeSinColor = color
	applyBossEnvironmentColor(color, false)

	local boss = getBossModel()
	if not boss then
		return
	end

	_active = true
	_phase2Boost = false
	table.clear(_eyeBasePositions)
	table.clear(_eyeBaseSizes)

	for _, desc in boss:GetDescendants() do
		if desc:IsA("BasePart") then
			if desc.Name == "ShroudCore" then
				desc.Transparency = 0.08
			elseif string.sub(desc.Name, 1, 8) == "BossEye_" then
				desc.Color = color
				desc.Transparency = 0
				_eyeBasePositions[desc] = desc.Position
				_eyeBaseSizes[desc] = desc.Size
			end
		end
	end

	if not _conn then
		_conn = RunService.Heartbeat:Connect(function(dt: number)
			if not _active then
				return
			end
			_elapsed += dt
			local speed = if _phase2Boost then 3.2 else 1.5
			local cam = Workspace.CurrentCamera
			local vp = if cam and cam.ViewportSize.X > 0 then cam.ViewportSize else Vector2.new(1280, 720)
			local m = UserInputService:GetMouseLocation()
			local nx = math.clamp((m.X / vp.X) * 2 - 1, -1, 1)
			local ny = math.clamp((m.Y / vp.Y) * 2 - 1, -1, 1)

			local idx = 0
			for eye, basePos in _eyeBasePositions do
				idx += 1
				local dx = math.sin(_elapsed * speed + idx * 1.7) * 0.16 + nx * 0.12
				local dy = math.cos(_elapsed * (speed * 0.85) + idx * 2.1) * 0.11 - ny * 0.08
				eye.Position = basePos + Vector3.new(dx, dy, 0)
			end
		end)
	end
end

function BossVisualController.TriggerPhase2()
	_phase2Boost = true
	if _activeSinColor then
		applyBossEnvironmentColor(_activeSinColor, true)
	end
	local boss = getBossModel()
	if not boss then
		return
	end
	for _, desc in boss:GetDescendants() do
		if desc:IsA("BasePart") and string.sub(desc.Name, 1, 8) == "BossEye_" then
			local orig = _eyeBaseSizes[desc] or desc.Size
			TweenService:Create(desc, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = orig * 1.35 }):Play()
		end
	end
end

function BossVisualController.Hide()
	_active = false
	_activeSinColor = nil
	restoreEnvironmentColor()
	if _conn then
		_conn:Disconnect()
		_conn = nil
	end
	local boss = getBossModel()
	if not boss then
		return
	end
	for _, desc in boss:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Transparency = 1
			local baseSize = _eyeBaseSizes[desc]
			if baseSize then
				desc.Size = baseSize
			end
		end
	end
end

return BossVisualController
