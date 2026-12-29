--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type PlayerSettings = GameTypes.PlayerSettings

export type CameraMode = "Seated" | "TableCombat" | "TableMap"

local CameraController = {}

local RENDER_KEY = "DarkOmensFirstPersonCamera"
local CAMERA_PRIORITY = Enum.RenderPriority.Last.Value

local _started = false
local _sensitivity = 1.0
local _mode: CameraMode = "Seated"
local _seatedCFrame = CFrame.lookAt(Vector3.new(0, 6.2, 5.6), Vector3.new(0, 3.8, -1.2))
-- Image 1 exact first-person combat angle: 3D scale & bell on left, 4x3 wood board right-center, eyes in black void
local _tableCombatCFrame = CFrame.lookAt(Vector3.new(0.08, 5.88, 3.98), Vector3.new(-0.18, 3.92, -0.55))
-- Image 2 top-down parchment map angle looking straight down onto the unrolled table map
local _tableMapCFrame = CFrame.lookAt(Vector3.new(0, 8.25, 0.08), Vector3.new(0, 3.57, 0.05))

local _targetBaseCFrame = _seatedCFrame
local _baseCFrame = _seatedCFrame
local _currentYaw = 0
local _currentPitch = 0
local _shakeIntensity = 0
local _shakeTimeLeft = 0
local _shakeDuration = 0.01

local function resolveAnchorCFrame(): CFrame
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if room then
		local anchor = room:FindFirstChild("CameraAnchor")
		if anchor and anchor:IsA("BasePart") then
			return anchor.CFrame
		end
	end
	return _seatedCFrame
end

local function hideLocalCharacter(character: Model)
	for _, desc in character:GetDescendants() do
		if desc:IsA("BasePart") or desc:IsA("Decal") then
			desc.LocalTransparencyModifier = 1
		end
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = true
		root.CFrame = CFrame.new(0, -25, 0)
	end
end

function CameraController.ApplySettings(settings: PlayerSettings)
	_sensitivity = settings.cameraSensitivity
end

function CameraController.GetMode(): CameraMode
	return _mode
end

function CameraController.SetMode(mode: CameraMode)
	_mode = mode
	if mode == "TableCombat" then
		_targetBaseCFrame = _tableCombatCFrame
	elseif mode == "TableMap" then
		_targetBaseCFrame = _tableMapCFrame
	else
		_targetBaseCFrame = _seatedCFrame
	end
end

function CameraController.IsSettled(): boolean
	local posDist = (_baseCFrame.Position - _targetBaseCFrame.Position).Magnitude
	local lookDot = _baseCFrame.LookVector:Dot(_targetBaseCFrame.LookVector)
	return posDist < 0.09 and lookDot > 0.997
end

function CameraController.WaitUntilSettled(timeoutSec: number?)
	local deadline = os.clock() + (timeoutSec or 1.2)
	while os.clock() < deadline do
		if CameraController.IsSettled() then
			break
		end
		RunService.RenderStepped:Wait()
	end
end

function CameraController.Shake(intensity: number, duration: number)
	_shakeIntensity = math.max(_shakeIntensity, intensity)
	_shakeDuration = math.max(duration, 0.05)
	_shakeTimeLeft = _shakeDuration
end

function CameraController.Start()
	if _started then
		return
	end
	_started = true

	_seatedCFrame = resolveAnchorCFrame()
	_baseCFrame = _seatedCFrame
	_targetBaseCFrame = _seatedCFrame

	local localPlayer = Players.LocalPlayer
	if localPlayer.Character then
		hideLocalCharacter(localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(function(char)
		task.defer(function()
			hideLocalCharacter(char)
		end)
	end)

	RunService:BindToRenderStep(RENDER_KEY, CAMERA_PRIORITY, function(dt: number)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end

		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable
		end

		local targetFov = if _mode == "TableCombat" then 54 elseif _mode == "TableMap" then 48 else 58
		camera.FieldOfView = camera.FieldOfView + (targetFov - camera.FieldOfView) * math.clamp(dt * 7.5, 0, 1)
		local camAlpha = 1 - math.exp(-dt * 7.2)
		_baseCFrame = _baseCFrame:Lerp(_targetBaseCFrame, camAlpha)

		local viewport = camera.ViewportSize
		local targetYaw = 0
		local targetPitch = 0

		if viewport.X > 0 and viewport.Y > 0 then
			local mousePos = UserInputService:GetMouseLocation()
			local nx = math.clamp((mousePos.X / viewport.X) * 2 - 1, -1, 1)
			local ny = math.clamp((mousePos.Y / viewport.Y) * 2 - 1, -1, 1)
			local parallaxScale = if _mode == "TableMap" then 0.18 else 0.72
			local maxYaw = math.rad(3.8 * _sensitivity * parallaxScale)
			local maxPitch = math.rad(2.4 * _sensitivity * parallaxScale)
			targetYaw = -nx * maxYaw
			targetPitch = -ny * maxPitch
		end

		local alpha = math.clamp(dt * 8, 0, 1)
		_currentYaw += (targetYaw - _currentYaw) * alpha
		_currentPitch += (targetPitch - _currentPitch) * alpha

		local lookCFrame = _baseCFrame * CFrame.Angles(_currentPitch, _currentYaw, 0)

		if _shakeTimeLeft > 0 then
			_shakeTimeLeft = math.max(0, _shakeTimeLeft - dt)
			local decay = _shakeTimeLeft / _shakeDuration
			local mag = _shakeIntensity * decay
			local ox = (math.random() * 2 - 1) * mag
			local oy = (math.random() * 2 - 1) * mag
			lookCFrame = lookCFrame * CFrame.new(ox, oy, 0)
			if _shakeTimeLeft == 0 then
				_shakeIntensity = 0
			end
		end

		camera.CFrame = lookCFrame
	end)
end

function CameraController.Stop()
	if not _started then
		return
	end
	_started = false
	RunService:UnbindFromRenderStep(RENDER_KEY)
end

return CameraController
