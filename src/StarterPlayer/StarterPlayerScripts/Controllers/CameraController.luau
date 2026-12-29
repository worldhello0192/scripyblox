--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type PlayerSettings = GameTypes.PlayerSettings

local CameraController = {}

local RENDER_KEY = "DarkOmensFirstPersonCamera"
-- Bind at Last priority so Roblox's default CameraModule never overwrites our CFrame
local CAMERA_PRIORITY = Enum.RenderPriority.Last.Value

local _started = false
local _sensitivity = 1.0
local _seatedCFrame = CFrame.lookAt(Vector3.new(0, 6.2, 5.2), Vector3.new(0, 3.8, -1.2))
local _tableCombatCFrame = CFrame.lookAt(Vector3.new(0, 7.2, 2.5), Vector3.new(0, 3.52, -0.35))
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
		root.CFrame = CFrame.new(0, -25, 0) -- Keep character completely out of table camera sight
	end
end

function CameraController.ApplySettings(settings: PlayerSettings)
	_sensitivity = settings.cameraSensitivity
end

function CameraController.SetMode(mode: "Seated" | "TableCombat")
	if mode == "TableCombat" then
		_targetBaseCFrame = _tableCombatCFrame
	else
		_targetBaseCFrame = _seatedCFrame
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

		camera.FieldOfView = if _targetBaseCFrame == _tableCombatCFrame then 52 else 58
		_baseCFrame = _baseCFrame:Lerp(_targetBaseCFrame, math.clamp(dt * 7, 0, 1))

		local viewport = camera.ViewportSize
		local targetYaw = 0
		local targetPitch = 0

		if viewport.X > 0 and viewport.Y > 0 then
			local mousePos = UserInputService:GetMouseLocation()
			local nx = math.clamp((mousePos.X / viewport.X) * 2 - 1, -1, 1)
			local ny = math.clamp((mousePos.Y / viewport.Y) * 2 - 1, -1, 1)
			local maxYaw = math.rad(3.8 * _sensitivity)
			local maxPitch = math.rad(2.4 * _sensitivity)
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
