--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local BossConfig = require(ReplicatedStorage.Shared.Configs.BossConfig)

local BossVisualController = {}

local _active = false
local _conn: RBXScriptConnection? = nil
local _elapsed = 0
local _eyeBasePositions: { [BasePart]: Vector3 } = {}
local _phase2Boost = false

local function getBossModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end
	local boss = room:FindFirstChild("BossEntity")
	return if boss and boss:IsA("Model") then boss else nil
end

function BossVisualController.Show(sinId: string)
	local boss = getBossModel()
	if not boss then
		return
	end
	local def = BossConfig.Get(sinId)
	local color = if def then def.color else Color3.fromRGB(255, 210, 140)

	_active = true
	_phase2Boost = false
	table.clear(_eyeBasePositions)

	for _, desc in boss:GetDescendants() do
		if desc:IsA("BasePart") then
			if desc.Name == "ShroudCore" then
				desc.Transparency = 0.08
			elseif string.sub(desc.Name, 1, 8) == "BossEye_" then
				desc.Color = color
				desc.Transparency = 0
				_eyeBasePositions[desc] = desc.Position
			end
		end
	end

	if not _conn then
		_conn = RunService.Heartbeat:Connect(function(dt: number)
			if not _active then
				return
			end
			_elapsed += dt
			local speed = if _phase2Boost then 3.2 else 1.4
			local idx = 0
			for eye, basePos in _eyeBasePositions do
				idx += 1
				local dx = math.sin(_elapsed * speed + idx * 1.7) * 0.14
				local dy = math.cos(_elapsed * (speed * 0.85) + idx * 2.1) * 0.09
				eye.Position = basePos + Vector3.new(dx, dy, 0)
			end
		end)
	end
end

function BossVisualController.TriggerPhase2()
	_phase2Boost = true
	local boss = getBossModel()
	if not boss then
		return
	end
	for _, desc in boss:GetDescendants() do
		if desc:IsA("BasePart") and string.sub(desc.Name, 1, 8) == "BossEye_" then
			local orig = desc.Size
			TweenService:Create(desc, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = orig * 1.35 }):Play()
		end
	end
end

function BossVisualController.Hide()
	_active = false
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
		end
	end
end

return BossVisualController
