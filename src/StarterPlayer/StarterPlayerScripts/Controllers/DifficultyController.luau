--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local DifficultyConfig = require(ReplicatedStorage.Shared.Configs.DifficultyConfig)
local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)
local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local GamepadController = require(script.Parent.GamepadController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type DifficultyDefinition = GameTypes.DifficultyDefinition
type DifficultyId = GameTypes.DifficultyId

local DifficultyController = {}

type CardVisual = {
	def: DifficultyDefinition,
	slot: Frame,
	card: TextButton,
	scale: UIScale,
	stroke: UIStroke,
	dimOverlay: Frame,
	basePosition: UDim2,
	baseRotation: number,
	phase: number,
	hovered: boolean,
	eyeGroup: Frame?,
	eyePupil: Frame?,
	eyeLookTimer: number,
	eyeTargetPos: UDim2,
}

local _gui: ScreenGui? = nil
local _root: Frame? = nil
local _cards: { CardVisual } = {}
local _renderConn: RBXScriptConnection? = nil
local _selecting = false
local _elapsed = 0
local _onSelect: (DifficultyId) -> ()
local _onBack: () -> ()

local function buildTarotArtwork(parent: Frame, def: DifficultyDefinition): (Frame?, Frame?)
	local art = Instance.new("Frame")
	art.Name = "Artwork"
	art.Size = UDim2.new(0.82, 0, 0.44, 0)
	art.Position = UDim2.new(0.5, 0, 0.34, 0)
	art.AnchorPoint = Vector2.new(0.5, 0.5)
	art.BackgroundColor3 = ThemeConfig.Colors.Obsidian
	art.BorderSizePixel = 0
	art.Parent = parent

	local artStroke = Instance.new("UIStroke")
	artStroke.Color = def.accentColor
	artStroke.Thickness = 1.4
	artStroke.Transparency = 0.25
	artStroke.Parent = art

	local artCorner = Instance.new("UICorner")
	artCorner.CornerRadius = UDim.new(0, 4)
	artCorner.Parent = art

	if def.motif == "Rabbit" then
		-- Minimal hand-drawn style rabbit silhouette + ears
		local earL = Instance.new("Frame")
		earL.Size = UDim2.new(0.14, 0, 0.42, 0)
		earL.Position = UDim2.new(0.4, 0, 0.28, 0)
		earL.AnchorPoint = Vector2.new(0.5, 0.5)
		earL.Rotation = -12
		earL.BackgroundColor3 = def.accentColor
		earL.BorderSizePixel = 0
		earL.Parent = art
		Instance.new("UICorner", earL).CornerRadius = UDim.new(1, 0)

		local earR = earL:Clone()
		earR.Position = UDim2.new(0.6, 0, 0.28, 0)
		earR.Rotation = 12
		earR.Parent = art

		local head = Instance.new("Frame")
		head.Size = UDim2.new(0.38, 0, 0.36, 0)
		head.Position = UDim2.new(0.5, 0, 0.62, 0)
		head.AnchorPoint = Vector2.new(0.5, 0.5)
		head.BackgroundColor3 = def.accentColor
		head.BorderSizePixel = 0
		head.Parent = art
		Instance.new("UICorner", head).CornerRadius = UDim.new(1, 0)
		return nil, nil
	elseif def.motif == "Scales" then
		-- Justice scales
		local pillar = Instance.new("Frame")
		pillar.Size = UDim2.new(0.06, 0, 0.66, 0)
		pillar.Position = UDim2.new(0.5, 0, 0.52, 0)
		pillar.AnchorPoint = Vector2.new(0.5, 0.5)
		pillar.BackgroundColor3 = def.accentColor
		pillar.BorderSizePixel = 0
		pillar.Parent = art

		local beam = Instance.new("Frame")
		beam.Size = UDim2.new(0.7, 0, 0.06, 0)
		beam.Position = UDim2.new(0.5, 0, 0.3, 0)
		beam.AnchorPoint = Vector2.new(0.5, 0.5)
		beam.BackgroundColor3 = def.accentColor
		beam.BorderSizePixel = 0
		beam.Parent = art

		for _, xPos in { 0.22, 0.78 } do
			local pan = Instance.new("Frame")
			pan.Size = UDim2.new(0.22, 0, 0.14, 0)
			pan.Position = UDim2.new(xPos, 0, 0.56, 0)
			pan.AnchorPoint = Vector2.new(0.5, 0.5)
			pan.BackgroundColor3 = def.accentColor
			pan.BorderSizePixel = 0
			pan.Parent = art
			Instance.new("UICorner", pan).CornerRadius = UDim.new(1, 0)
		end
		return nil, nil
	elseif def.motif == "Scythe" then
		-- Skeletal scythe
		local shaft = Instance.new("Frame")
		shaft.Size = UDim2.new(0.07, 0, 0.76, 0)
		shaft.Position = UDim2.new(0.54, 0, 0.54, 0)
		shaft.AnchorPoint = Vector2.new(0.5, 0.5)
		shaft.Rotation = 18
		shaft.BackgroundColor3 = ThemeConfig.Colors.BoneWhite
		shaft.BorderSizePixel = 0
		shaft.Parent = art

		local blade = Instance.new("Frame")
		blade.Size = UDim2.new(0.56, 0, 0.18, 0)
		blade.Position = UDim2.new(0.44, 0, 0.24, 0)
		blade.AnchorPoint = Vector2.new(0.5, 0.5)
		blade.Rotation = -14
		blade.BackgroundColor3 = def.accentColor
		blade.BorderSizePixel = 0
		blade.Parent = art
		Instance.new("UICorner", blade).CornerRadius = UDim.new(1, 0)
		return nil, nil
	end

	-- "O Olho" (Insano): animated eye with independent pupil
	local eyeGroup = Instance.new("Frame")
	eyeGroup.Name = "EyeGroup"
	eyeGroup.Size = UDim2.new(0.76, 0, 0.48, 0)
	eyeGroup.Position = UDim2.new(0.5, 0, 0.5, 0)
	eyeGroup.AnchorPoint = Vector2.new(0.5, 0.5)
	eyeGroup.BackgroundColor3 = ThemeConfig.Colors.BoneWhite
	eyeGroup.BorderSizePixel = 0
	eyeGroup.Parent = art
	Instance.new("UICorner", eyeGroup).CornerRadius = UDim.new(1, 0)

	local eyeStroke = Instance.new("UIStroke")
	eyeStroke.Color = def.glowColor
	eyeStroke.Thickness = 2
	eyeStroke.Parent = eyeGroup

	local iris = Instance.new("Frame")
	iris.Name = "Iris"
	iris.Size = UDim2.new(0.42, 0, 0.72, 0)
	iris.Position = UDim2.new(0.5, 0, 0.5, 0)
	iris.AnchorPoint = Vector2.new(0.5, 0.5)
	iris.BackgroundColor3 = def.accentColor
	iris.BorderSizePixel = 0
	iris.Parent = eyeGroup
	Instance.new("UICorner", iris).CornerRadius = UDim.new(1, 0)

	local pupil = Instance.new("Frame")
	pupil.Name = "Pupil"
	pupil.Size = UDim2.new(0.45, 0, 0.65, 0)
	pupil.Position = UDim2.new(0.5, 0, 0.5, 0)
	pupil.AnchorPoint = Vector2.new(0.5, 0.5)
	pupil.BackgroundColor3 = ThemeConfig.Colors.AbyssBlack
	pupil.BorderSizePixel = 0
	pupil.Parent = iris
	Instance.new("UICorner", pupil).CornerRadius = UDim.new(1, 0)

	return eyeGroup, iris
end

local function createTarotCard(parent: Frame, def: DifficultyDefinition, index: number): CardVisual
	local slot = Instance.new("Frame")
	slot.Name = "Slot_" .. def.id
	slot.Size = UDim2.new(0.21, 0, 0.68, 0)
	slot.Position = UDim2.new(0.14 + (index - 1) * 0.24, 0, 0.53, 0)
	slot.AnchorPoint = Vector2.new(0.5, 0.5)
	slot.BackgroundTransparency = 1
	slot.Parent = parent

	local card = Instance.new("TextButton")
	card.Name = "TarotCard_" .. def.id
	card.Size = UDim2.fromScale(1, 1)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.BackgroundColor3 = ThemeConfig.Colors.DarkWood
	card.BorderSizePixel = 0
	card.Text = ""
	card.AutoButtonColor = false
	card.Parent = slot

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = card

	local stroke = Instance.new("UIStroke")
	stroke.Color = def.accentColor
	stroke.Thickness = 2
	stroke.Transparency = 0.25
	stroke.Parent = card

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = card

	local diffTag = Instance.new("TextLabel")
	diffTag.Size = UDim2.new(1, -16, 0, 30)
	diffTag.Position = UDim2.new(0.5, 0, 0.04, 0)
	diffTag.AnchorPoint = Vector2.new(0.5, 0)
	diffTag.BackgroundTransparency = 1
	diffTag.Font = ThemeConfig.Fonts.Mono
	diffTag.Text = string.upper(def.name)
	diffTag.TextColor3 = def.glowColor
	diffTag.TextScaled = true
	diffTag.Parent = card

	local eyeGroup, eyePupil = buildTarotArtwork(card :: any, def)

	local tarotTitle = Instance.new("TextLabel")
	tarotTitle.Size = UDim2.new(1, -14, 0, 40)
	tarotTitle.Position = UDim2.new(0.5, 0, 0.59, 0)
	tarotTitle.AnchorPoint = Vector2.new(0.5, 0)
	tarotTitle.BackgroundTransparency = 1
	tarotTitle.Font = ThemeConfig.Fonts.Mono
	tarotTitle.Text = def.tarotTitle
	tarotTitle.TextColor3 = ThemeConfig.Colors.BoneWhite
	tarotTitle.TextScaled = true
	tarotTitle.Parent = card

	local desc = Instance.new("TextLabel")
	desc.Size = UDim2.new(1, -20, 0.25, 0)
	desc.Position = UDim2.new(0.5, 0, 0.70, 0)
	desc.AnchorPoint = Vector2.new(0.5, 0)
	desc.BackgroundTransparency = 1
	desc.Font = Enum.Font.GothamMedium
	desc.TextWrapped = true
	desc.Text = def.description
	desc.TextColor3 = ThemeConfig.Colors.BoneWhite
	desc.TextScaled = true
	desc.Parent = card
	local descConstraint = Instance.new("UITextSizeConstraint")
	descConstraint.MinTextSize = 14
	descConstraint.MaxTextSize = 21
	descConstraint.Parent = desc

	local dimOverlay = Instance.new("Frame")
	dimOverlay.Size = UDim2.fromScale(1, 1)
	dimOverlay.BackgroundColor3 = ThemeConfig.Colors.AbyssBlack
	dimOverlay.BackgroundTransparency = 1
	dimOverlay.BorderSizePixel = 0
	dimOverlay.ZIndex = 10
	dimOverlay.Parent = card
	Instance.new("UICorner", dimOverlay).CornerRadius = UDim.new(0, 6)

	local baseRot = (index - 2.5) * 1.8
	local visual: CardVisual = {
		def = def,
		slot = slot,
		card = card,
		scale = scale,
		stroke = stroke,
		dimOverlay = dimOverlay,
		basePosition = UDim2.fromScale(0.5, 0.5),
		baseRotation = baseRot,
		phase = index * 1.45,
		hovered = false,
		eyeGroup = eyeGroup,
		eyePupil = eyePupil,
		eyeLookTimer = 0,
		eyeTargetPos = UDim2.fromScale(0.5, 0.5),
	}

	local function onHoverCard()
		if _selecting then
			return
		end
		visual.hovered = true
		TweenService:Create(scale, TweenInfo.new(0.16, Enum.EasingStyle.Quad), { Scale = 1.08 }):Play()
		TweenService:Create(stroke, TweenInfo.new(0.16, Enum.EasingStyle.Quad), {
			Color = def.glowColor,
			Thickness = 3.2,
			Transparency = 0,
		}):Play()
		AudioController.PlaySFX("Hover", 0.9 + index * 0.05, 0.3)
	end

	local function onLeaveCard()
		if _selecting then
			return
		end
		visual.hovered = false
		TweenService:Create(scale, TweenInfo.new(0.16, Enum.EasingStyle.Quad), { Scale = 1 }):Play()
		TweenService:Create(stroke, TweenInfo.new(0.16, Enum.EasingStyle.Quad), {
			Color = def.accentColor,
			Thickness = 2,
			Transparency = 0.25,
		}):Play()
	end

	card.MouseEnter:Connect(onHoverCard)
	card.SelectionGained:Connect(onHoverCard)
	card.MouseLeave:Connect(onLeaveCard)
	card.SelectionLost:Connect(onLeaveCard)

	card.Activated:Connect(function()
		if _selecting then
			return
		end
		_selecting = true
		AudioController.PlaySFX("CardSelect", 0.92 + index * 0.04, 0.55)
		CameraController.Shake(if def.id == "Insane" then 0.14 else 0.07, 0.25)

		for _, other in _cards do
			if other == visual then
				TweenService:Create(other.scale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.14 }):Play()
				TweenService:Create(other.stroke, TweenInfo.new(0.25), { Color = def.glowColor, Thickness = 4, Transparency = 0 }):Play()
			else
				TweenService:Create(other.scale, TweenInfo.new(0.25), { Scale = 0.92 }):Play()
				TweenService:Create(other.dimOverlay, TweenInfo.new(0.25), { BackgroundTransparency = 0.25 }):Play()
			end
		end

		task.delay(0.65, function()
			_onSelect(def.id)
		end)
	end)

	return visual
end

function DifficultyController.Init(callbacks: { onSelect: (DifficultyId) -> (), onBack: () -> () })
	_onSelect = callbacks.onSelect
	_onBack = callbacks.onBack

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensDifficultyGui", 12, false)
	gui.Enabled = false

	local root = Instance.new("Frame")
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = ThemeConfig.Colors.AbyssBlack
	root.BackgroundTransparency = 0.85
	root.BorderSizePixel = 0
	root.Parent = gui
	GamepadController.EnsureGroup(root)
	_root = root

	local heading = Instance.new("TextLabel")
	heading.Size = UDim2.new(0.86, 0, 0, 52)
	heading.Position = UDim2.new(0.5, 0, 0.045, 0)
	heading.AnchorPoint = Vector2.new(0.5, 0)
	heading.BackgroundTransparency = 1
	heading.Font = ThemeConfig.Fonts.Mono
	heading.Text = "ESCOLHA SEU PRESSÁGIO"
	heading.TextColor3 = ThemeConfig.Colors.BoneWhite
	heading.TextScaled = true
	heading.Parent = root

	table.clear(_cards)
	for idx, diffId in DifficultyConfig.Order do
		local def = DifficultyConfig.Get(diffId)
		if def then
			table.insert(_cards, createTarotCard(root, def, idx))
		end
	end

	UIStyleUtil.CreateActionButton(
		root,
		"VOLTAR",
		UDim2.new(0, 170, 0, 42),
		UDim2.new(0.5, 0, 0.93, 0),
		{
			onHover = function()
				AudioController.PlaySFX("Hover", 0.95, 0.25)
			end,
			onClick = function()
				if _selecting then
					return
				end
				AudioController.PlaySFX("Cancel", 1.0, 0.4)
				_onBack()
			end,
		}
	)

	UserInputService.InputBegan:Connect(function(input: InputObject)
		if gui.Enabled and not _selecting and (input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Escape) then
			AudioController.PlaySFX("Cancel", 1.0, 0.4)
			_onBack()
		end
	end)

	gui.Parent = playerGui
	_gui = gui
end

function DifficultyController.Show()
	if not _gui then
		return
	end
	_selecting = false
	for _, c in _cards do
		c.hovered = false
		c.scale.Scale = 1
		c.dimOverlay.BackgroundTransparency = 1
		c.stroke.Color = c.def.accentColor
		c.stroke.Thickness = 2
		c.stroke.Transparency = 0.25
	end

	_gui.Enabled = true
	if _root then
		GamepadController.FocusFirst(_root, _cards[1] and _cards[1].card or nil)
	end

	if not _renderConn then
		_renderConn = RunService.RenderStepped:Connect(function(dt: number)
			_elapsed += dt
			for _, c in _cards do
				local floatY = math.sin(_elapsed * 1.9 + c.phase) * 0.015
				local tilt = math.sin(_elapsed * 1.2 + c.phase) * 1.4

				if c.def.hasEyeInstability then
					-- Exclusive "O Olho" trembling + erratic pupil movement
					local jitterX = (math.random() * 2 - 1) * 0.003
					local jitterY = (math.random() * 2 - 1) * 0.003
					c.card.Position = UDim2.fromScale(0.5 + jitterX, 0.5 + floatY + jitterY)
					c.card.Rotation = c.baseRotation + tilt + (math.random() * 2 - 1) * 0.9

					if c.eyePupil then
						c.eyeLookTimer -= dt
						if c.eyeLookTimer <= 0 then
							c.eyeLookTimer = 0.35 + math.random() * 0.85
							c.eyeTargetPos = UDim2.fromScale(
								0.5 + (math.random() * 2 - 1) * 0.22,
								0.5 + (math.random() * 2 - 1) * 0.14
							)
						end
						c.eyePupil.Position = c.eyePupil.Position:Lerp(c.eyeTargetPos, math.clamp(dt * 12, 0, 1))
					end
				else
					c.card.Position = UDim2.fromScale(0.5, 0.5 + floatY)
					c.card.Rotation = c.baseRotation + tilt
				end
			end
		end)
	end
end

function DifficultyController.Hide()
	if _gui then
		_gui.Enabled = false
	end
	if _renderConn then
		_renderConn:Disconnect()
		_renderConn = nil
	end
end

return DifficultyController
