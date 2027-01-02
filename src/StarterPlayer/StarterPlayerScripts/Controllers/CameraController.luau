--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

type PlayerSettings = GameTypes.PlayerSettings

export type CameraMode =
	"Seated"
	| "TableCombat"
	| "CombatBoardTopDown"
	| "CombatBoardEnemyZoom"
	| "CandleEventFocus"
	| "MagicCaveFocus"
	| "CampfireFocus"
	| "CampfireDeckPick"
	| "AltarFocus"
	| "AltarDeckPick"
	| "BanquetFocus"
	| "BanquetDeckPick"
	| "MossFocus"
	| "MergeFocus"
	| "MergeDeckPick"
	| "RomeoJulietFocus"
	| "RomeoJulietDeckPick"
	| "JealousyFocus"
	| "JealousyDeckPick"
	| "ShredFocus"
	| "ShredDeckPick"
	| "ShredZoom"
	| "StatLossFocus"
	| "StatLossZoom"
	| "WaterMirrorFocus"
	| "GreedChestFocus"
	| "GreedChestDeckPick"
	| "MinerTollFocus"
	| "MinerTollZoom"
	| "ShopTopDown"
	| "TableMap"

local CameraController = {}

local RENDER_KEY = "DarkOmensFirstPersonCamera"
local CAMERA_PRIORITY = Enum.RenderPriority.Last.Value

local _started = false
local _sensitivity = 1.0
local _mode: CameraMode = "Seated"
local _seatedCFrame = CFrame.lookAt(Vector3.new(0, 6.2, 5.6), Vector3.new(0, 3.8, -1.2))
-- [S] Normal first-person combat view: hand cards, scale, bell, front lanes & haunting eyes
local _tableCombatCFrame = CFrame.lookAt(Vector3.new(0.08, 5.88, 3.98), Vector3.new(-0.18, 3.92, -0.55))
-- [W] Wider top-down combat board view: clear overview of all 4x3 lanes and incoming enemy queue
local _combatTopDownCFrame = CFrame.lookAt(Vector3.new(0.42, 9.35, 2.70), Vector3.new(0.42, 3.55, 0.35))
-- [W x2] Closer top-down zoom on opponent lanes & preparation queue
local _combatEnemyZoomCFrame = CFrame.lookAt(Vector3.new(0.32, 6.85, 0.55), Vector3.new(0.32, 3.55, -1.05))
-- [CandleEvent] Lone candlelit table & floating cards
local _candleEventFocusCFrame = CFrame.lookAt(Vector3.new(0, 5.45, 3.85), Vector3.new(0, 4.10, -0.25))
-- [MagicCave] Glowing blue-eyed cave diorama on empty table
local _magicCaveFocusCFrame = CFrame.lookAt(Vector3.new(0, 5.55, 4.05), Vector3.new(0, 4.25, -0.55))
-- [Campfire W / Focus] Focused diorama view (5 spear survivors, palisade & glowing hearth)
local _campfireFocusCFrame = CFrame.lookAt(Vector3.new(0, 5.05, 3.35), Vector3.new(0, 3.95, -0.35))
-- [Campfire S / DeckPick] Open lower-table view for choosing which card from the deck to warm
local _campfireDeckPickCFrame = CFrame.lookAt(Vector3.new(0, 7.15, 2.65), Vector3.new(0, 3.55, 0.95))
-- [Altar] Stone Sacrifice Altar focus (upright beneficiary monolith + flat offering slab + dagger stone)
local _altarFocusCFrame = CFrame.lookAt(Vector3.new(0, 6.45, 4.05), Vector3.new(0, 3.88, -0.30))
local _altarDeckPickCFrame = CFrame.lookAt(Vector3.new(0, 7.25, 2.75), Vector3.new(0, 3.55, 0.90))
-- [Banquet] Sand-covered table with center serving table, empty plate & floating pointing arrow
local _banquetFocusCFrame = CFrame.lookAt(Vector3.new(0, 6.18, 3.88), Vector3.new(0, 4.02, -0.05))
local _banquetDeckPickCFrame = CFrame.lookAt(Vector3.new(0, 7.25, 2.75), Vector3.new(0, 3.55, 0.90))
-- [Moss] Lush green forest floor with central mossy fallen log & dark neon arrow
local _mossFocusCFrame = CFrame.lookAt(Vector3.new(0, 5.95, 3.85), Vector3.new(0, 3.92, -0.05))
-- [Merge] Stone fusion altar surrounded by glowing mushrooms + two orange-yellow arrows
local _mergeFocusCFrame = CFrame.lookAt(Vector3.new(0, 6.22, 3.55), Vector3.new(0, 3.95, -0.08))
local _mergeDeckPickCFrame = CFrame.lookAt(Vector3.new(0, 7.25, 2.75), Vector3.new(0, 3.55, 0.90))
-- [RomeoJuliet] Pink-lit twilight forest & sculpted heart altar for 2 standing cards + red fireflies
local _romeoJulietFocusCFrame = CFrame.lookAt(Vector3.new(0, 6.05, 4.10), Vector3.new(0, 4.35, 0.0))
local _romeoJulietDeckPickCFrame = CFrame.lookAt(Vector3.new(0, 7.25, 2.75), Vector3.new(0, 3.55, 0.90))
-- [Jealousy] Black-purple mist + magenta crown hovering above a single featured card
local _jealousyFocusCFrame = CFrame.lookAt(Vector3.new(0, 5.88, 4.05), Vector3.new(0, 4.42, -0.05))
local _jealousyDeckPickCFrame = CFrame.lookAt(Vector3.new(0, 7.20, 2.75), Vector3.new(0, 3.58, 0.90))
-- [Shred] Bone altar stone monolith & 4 flanking pillars + candle + looming eyes
local _shredFocusCFrame = CFrame.lookAt(Vector3.new(0, 5.75, 4.10), Vector3.new(0, 4.05, -0.35))
local _shredDeckPickCFrame = CFrame.lookAt(Vector3.new(0, 7.25, 2.75), Vector3.new(0, 3.55, 0.90))
local _shredZoomCFrame = CFrame.lookAt(Vector3.new(0, 4.86, 1.92), Vector3.new(0, 3.90, 0.05))
-- [StatLoss] Empty wooden table turned into cursed graveyard with central tomb & crosses
local _statLossFocusCFrame = CFrame.lookAt(Vector3.new(0, 5.78, 4.15), Vector3.new(0, 4.05, -0.25))
local _statLossZoomCFrame = CFrame.lookAt(Vector3.new(0, 5.35, 3.25), Vector3.new(0, 4.02, -0.20))
-- [WaterMirror] Floating oval mirror centered on empty table + purple corner eyes
local _waterMirrorFocusCFrame = CFrame.lookAt(Vector3.new(0, 5.25, 3.85), Vector3.new(0, 4.55, -0.35))
local _greedChestFocusCFrame = CFrame.lookAt(Vector3.new(0, 5.55, 3.95), Vector3.new(0, 4.15, -0.20))
local _greedChestDeckPickCFrame = CFrame.lookAt(Vector3.new(0, 7.25, 2.75), Vector3.new(0, 3.55, 0.90))
local _minerTollFocusCFrame = CFrame.lookAt(Vector3.new(0, 5.55, 3.85), Vector3.new(0, 4.50, -0.95))
local _minerTollZoomCFrame = CFrame.lookAt(Vector3.new(0, 5.05, 2.35), Vector3.new(0, 4.55, -0.35))
-- [Shop] Overhead top-down view framing the 2x4 cards grid + Coin Pot on the left (up = -Z prevents lookAt flip)
local _shopTopDownCFrame = CFrame.lookAt(Vector3.new(-0.15, 9.10, 0.22), Vector3.new(-0.15, 3.50, 0.14), Vector3.new(0, 0, -1))
-- Top-down parchment map angle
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
		if anchor and anchor:IsA("BasePart") and (anchor.Position - Vector3.new(0, 4, 0)).Magnitude < 12 then
			return anchor.CFrame
		end
	end
	return CFrame.lookAt(Vector3.new(0, 6.2, 5.6), Vector3.new(0, 3.8, -1.2))
end

local function concealInstance(desc: Instance)
	if desc:IsA("BasePart") then
		desc.LocalTransparencyModifier = 1
		desc.Transparency = 1
	elseif desc:IsA("Decal") then
		desc.Transparency = 1
	end
end

local _concealConn: RBXScriptConnection? = nil
local _childAddedConn: RBXScriptConnection? = nil
local _concealTimer = 0

local function parkCharacterRoot(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		if not root.Anchored then
			root.Anchored = true
		end
		if root.Position.Y > -15 then
			root.CFrame = CFrame.new(0, -45, 0)
		end
	end
end

-- Hides the avatar for good: also catches accessories/clothes that load AFTER the character spawns
-- (the cause of the "avatar visible at the table" bug) and re-applies periodically.
local function hideLocalCharacter(character: Model)
	if _concealConn then
		_concealConn:Disconnect()
		_concealConn = nil
	end
	if _childAddedConn then
		_childAddedConn:Disconnect()
		_childAddedConn = nil
	end
	for _, desc in character:GetDescendants() do
		concealInstance(desc)
	end
	_concealConn = character.DescendantAdded:Connect(concealInstance)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	parkCharacterRoot(character)
	_childAddedConn = character.ChildAdded:Connect(function(child: Instance)
		if child:IsA("Accessory") or child:IsA("Model") then
			task.defer(function()
				for _, d in child:GetDescendants() do
					concealInstance(d)
				end
			end)
		elseif child.Name == "HumanoidRootPart" then
			parkCharacterRoot(character)
		end
	end)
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
	elseif mode == "CombatBoardTopDown" then
		_targetBaseCFrame = _combatTopDownCFrame
	elseif mode == "CombatBoardEnemyZoom" then
		_targetBaseCFrame = _combatEnemyZoomCFrame
	elseif mode == "CandleEventFocus" then
		_targetBaseCFrame = _candleEventFocusCFrame
	elseif mode == "MagicCaveFocus" then
		_targetBaseCFrame = _magicCaveFocusCFrame
	elseif mode == "CampfireFocus" then
		_targetBaseCFrame = _campfireFocusCFrame
	elseif mode == "CampfireDeckPick" then
		_targetBaseCFrame = _campfireDeckPickCFrame
	elseif mode == "AltarFocus" then
		_targetBaseCFrame = _altarFocusCFrame
	elseif mode == "AltarDeckPick" then
		_targetBaseCFrame = _altarDeckPickCFrame
	elseif mode == "BanquetFocus" then
		_targetBaseCFrame = _banquetFocusCFrame
	elseif mode == "BanquetDeckPick" then
		_targetBaseCFrame = _banquetDeckPickCFrame
	elseif mode == "MossFocus" then
		_targetBaseCFrame = _mossFocusCFrame
	elseif mode == "MergeFocus" then
		_targetBaseCFrame = _mergeFocusCFrame
	elseif mode == "MergeDeckPick" then
		_targetBaseCFrame = _mergeDeckPickCFrame
	elseif mode == "RomeoJulietFocus" then
		_targetBaseCFrame = _romeoJulietFocusCFrame
	elseif mode == "RomeoJulietDeckPick" then
		_targetBaseCFrame = _romeoJulietDeckPickCFrame
	elseif mode == "JealousyFocus" then
		_targetBaseCFrame = _jealousyFocusCFrame
	elseif mode == "JealousyDeckPick" then
		_targetBaseCFrame = _jealousyDeckPickCFrame
	elseif mode == "ShredFocus" then
		_targetBaseCFrame = _shredFocusCFrame
	elseif mode == "ShredDeckPick" then
		_targetBaseCFrame = _shredDeckPickCFrame
	elseif mode == "ShredZoom" then
		_targetBaseCFrame = _shredZoomCFrame
	elseif mode == "StatLossFocus" then
		_targetBaseCFrame = _statLossFocusCFrame
	elseif mode == "StatLossZoom" then
		_targetBaseCFrame = _statLossZoomCFrame
	elseif mode == "WaterMirrorFocus" then
		_targetBaseCFrame = _waterMirrorFocusCFrame
	elseif mode == "GreedChestFocus" then
		_targetBaseCFrame = _greedChestFocusCFrame
	elseif mode == "GreedChestDeckPick" then
		_targetBaseCFrame = _greedChestDeckPickCFrame
	elseif mode == "MinerTollFocus" then
		_targetBaseCFrame = _minerTollFocusCFrame
	elseif mode == "MinerTollZoom" then
		_targetBaseCFrame = _minerTollZoomCFrame
	elseif mode == "ShopTopDown" then
		_targetBaseCFrame = _shopTopDownCFrame
	elseif mode == "TableMap" then
		_targetBaseCFrame = _tableMapCFrame
	else
		_targetBaseCFrame = _seatedCFrame
	end
end

function CameraController.GetMode(): CameraMode
	return _mode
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

	local initialCam = Workspace.CurrentCamera
	if initialCam then
		initialCam.CameraType = Enum.CameraType.Scriptable
		initialCam.CFrame = _seatedCFrame
	end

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
		_concealTimer -= dt
		if _concealTimer <= 0 then
			_concealTimer = 0.35
			local ch = Players.LocalPlayer.Character
			if ch then
				for _, d in ch:GetDescendants() do
					concealInstance(d)
				end
				parkCharacterRoot(ch)
			end
		end
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end

		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable
		end

		local targetFov = if _mode == "TableCombat"
			then 54
			elseif _mode == "CombatBoardTopDown"
			then 52
			elseif _mode == "ShredZoom" or _mode == "StatLossZoom"
			then 38
			elseif _mode == "CampfireFocus" or _mode == "BanquetFocus" or _mode == "MossFocus" or _mode == "MergeFocus" or _mode == "RomeoJulietFocus" or _mode == "JealousyFocus" or _mode == "ShredFocus" or _mode == "StatLossFocus" or _mode == "WaterMirrorFocus"
			then 52
			elseif _mode == "CampfireDeckPick" or _mode == "BanquetDeckPick" or _mode == "MergeDeckPick" or _mode == "RomeoJulietDeckPick" or _mode == "JealousyDeckPick" or _mode == "ShredDeckPick"
			then 55
			elseif _mode == "TableMap"
			then 48
			else 58
		local fovSpeed = if _mode == "ShredZoom" or _mode == "StatLossZoom" then 2.4 else 7.5
		local posSpeed = if _mode == "ShredZoom" or _mode == "StatLossZoom" then 2.4 else 7.2
		camera.FieldOfView = camera.FieldOfView + (targetFov - camera.FieldOfView) * math.clamp(dt * fovSpeed, 0, 1)
		local camAlpha = 1 - math.exp(-dt * posSpeed)
		_baseCFrame = _baseCFrame:Lerp(_targetBaseCFrame, camAlpha)

		local viewport = camera.ViewportSize
		local targetYaw = 0
		local targetPitch = 0

		if viewport.X > 0 and viewport.Y > 0 then
			local mousePos = UserInputService:GetMouseLocation()
			local nx = math.clamp((mousePos.X / viewport.X) * 2 - 1, -1, 1)
			local ny = math.clamp((mousePos.Y / viewport.Y) * 2 - 1, -1, 1)
			local parallaxScale = if _mode == "TableMap"
					or _mode == "CombatBoardTopDown"
					or _mode == "CampfireDeckPick"
					or _mode == "BanquetDeckPick"
					or _mode == "MergeDeckPick"
					or _mode == "ShredDeckPick"
					or _mode == "ShredZoom"
				then 0.32
				else 1.0
			local maxYaw = math.rad(6.2 * _sensitivity * parallaxScale)
			local maxPitch = math.rad(4.2 * _sensitivity * parallaxScale)
			targetYaw = -nx * maxYaw
			targetPitch = -ny * maxPitch
		end

		local alpha = math.clamp(dt * 9.5, 0, 1)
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
