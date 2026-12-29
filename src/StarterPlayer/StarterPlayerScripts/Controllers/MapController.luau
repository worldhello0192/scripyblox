--!strict

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type MapNode = GameTypes.MapNode
type RunMapState = GameTypes.RunMapState

local MapController = {}

local _gui: ScreenGui? = nil
local _parchment: Frame? = nil
local _titleLabel: TextLabel? = nil
local _subtitleLabel: TextLabel? = nil
local _canvas: Frame? = nil
local _transitionBanner: Frame? = nil
local _transitionText: TextLabel? = nil
local _onSelectNode: (node: MapNode) -> ()

local NODE_ICONS: { [string]: string } = {
	Start = "⚑",
	Combat = "⚔",
	ModifiedCombat = "☠",
	Campfire = "🔥",
	Shop = "🪙",
	Event = "?",
	Boss = "👁",
}

local function getNodeScreenPos(node: MapNode, totalRows: number): UDim2
	local x = 0.14 + ((node.row - 1) / math.max(1, totalRows - 1)) * 0.72
	local y = 0.22 + ((node.col - 1) / 2) * 0.56
	return UDim2.fromScale(x, y)
end

local function drawLine(parent: Frame, p1: Vector2, p2: Vector2, color: Color3)
	local diff = p2 - p1
	local dist = diff.Magnitude
	if dist < 1 then
		return
	end
	local line = Instance.new("Frame")
	line.Size = UDim2.new(0, dist, 0, 2)
	line.Position = UDim2.fromOffset((p1.X + p2.X) * 0.5, (p1.Y + p2.Y) * 0.5)
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.Rotation = math.deg(math.atan2(diff.Y, diff.X))
	line.BackgroundColor3 = color
	line.BackgroundTransparency = 0.35
	line.BorderSizePixel = 0
	line.ZIndex = 1
	line.Parent = parent
end

local function renderMap(state: RunMapState)
	local map = state.currentMap
	if not _canvas or not _titleLabel or not _subtitleLabel then
		return
	end

	_titleLabel.Text = map.title
	_titleLabel.TextColor3 = map.accentColor
	_subtitleLabel.Text = map.subtitle

	_canvas:ClearAllChildren()

	local currentNode = map.nodes[map.currentNodeId]
	local reachableSet: { [string]: boolean } = {}
	if currentNode then
		for _, nextId in currentNode.nextIds do
			reachableSet[nextId] = true
		end
	end

	local absSize = _canvas.AbsoluteSize
	if absSize.X < 10 then
		absSize = Vector2.new(760, 320)
	end

	-- Draw connections
	for _, id in map.nodeOrder do
		local node = map.nodes[id]
		local p1UDim = getNodeScreenPos(node, map.totalRows)
		local p1 = Vector2.new(p1UDim.X.Scale * absSize.X, p1UDim.Y.Scale * absSize.Y)
		for _, nextId in node.nextIds do
			local nextNode = map.nodes[nextId]
			if nextNode then
				local p2UDim = getNodeScreenPos(nextNode, map.totalRows)
				local p2 = Vector2.new(p2UDim.X.Scale * absSize.X, p2UDim.Y.Scale * absSize.Y)
				local lineColor = if reachableSet[nextId] and node.id == map.currentNodeId
					then map.accentColor
					else ThemeConfig.Colors.InkBlack
				drawLine(_canvas, p1, p2, lineColor)
			end
		end
	end

	-- Draw nodes
	for _, id in map.nodeOrder do
		local node = map.nodes[id]
		local isCurrent = (id == map.currentNodeId)
		local isReachable = reachableSet[id] == true

		local btn = Instance.new("TextButton")
		btn.Name = "Node_" .. id
		btn.Size = UDim2.new(0, 62, 0, 62)
		btn.Position = getNodeScreenPos(node, map.totalRows)
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.BackgroundColor3 = if isCurrent
			then map.accentColor
			elseif node.visited
			then ThemeConfig.Colors.AgedPaperDark
			elseif isReachable
			then ThemeConfig.Colors.DarkWood
			else ThemeConfig.Colors.Obsidian
		btn.BorderSizePixel = 0
		btn.Text = NODE_ICONS[node.kind] or "?"
		btn.Font = ThemeConfig.Fonts.Title
		btn.TextColor3 = if isCurrent then ThemeConfig.Colors.AbyssBlack else ThemeConfig.Colors.BoneWhite
		btn.TextScaled = true
		btn.AutoButtonColor = false
		btn.ZIndex = 3
		btn.Parent = _canvas
		Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)

		local stroke = Instance.new("UIStroke")
		stroke.Color = if isReachable then map.accentColor else ThemeConfig.Colors.InkBlack
		stroke.Thickness = if isReachable then 3 else 1.5
		stroke.Parent = btn

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(0, 110, 0, 20)
		lbl.Position = UDim2.new(0.5, 0, 1, 4)
		lbl.AnchorPoint = Vector2.new(0.5, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = ThemeConfig.Fonts.Body
		lbl.Text = node.label
		lbl.TextColor3 = ThemeConfig.Colors.InkBlack
		lbl.TextScaled = true
		lbl.ZIndex = 3
		lbl.Parent = btn

		if isReachable then
			btn.MouseEnter:Connect(function()
				AudioController.PlaySFX("Hover", 1.05, 0.25)
			end)
			btn.Activated:Connect(function()
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				_onSelectNode(node)
			end)
		end
	end
end

function MapController.Init(callbacks: { onSelectNode: (MapNode) -> () })
	_onSelectNode = callbacks.onSelectNode

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensMapGui", 11, false)
	gui.Enabled = false

	local parchment = Instance.new("Frame")
	parchment.Name = "MapParchment"
	parchment.Size = UDim2.new(0.84, 0, 0.76, 0)
	parchment.Position = UDim2.fromScale(0.5, 0.5)
	parchment.AnchorPoint = Vector2.new(0.5, 0.5)
	parchment.BackgroundColor3 = ThemeConfig.Colors.AgedPaper
	parchment.BorderSizePixel = 0
	parchment.Parent = gui
	Instance.new("UICorner", parchment).CornerRadius = UDim.new(0, 6)

	local pStroke = Instance.new("UIStroke")
	pStroke.Color = ThemeConfig.Colors.InkBlack
	pStroke.Thickness = 3
	pStroke.Parent = parchment
	_parchment = parchment

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.9, 0, 0, 38)
	title.Position = UDim2.new(0.5, 0, 0.04, 0)
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.BackgroundTransparency = 1
	title.Font = ThemeConfig.Fonts.Title
	title.TextScaled = true
	title.Parent = parchment
	_titleLabel = title

	local sub = Instance.new("TextLabel")
	sub.Size = UDim2.new(0.9, 0, 0, 24)
	sub.Position = UDim2.new(0.5, 0, 0.12, 0)
	sub.AnchorPoint = Vector2.new(0.5, 0)
	sub.BackgroundTransparency = 1
	sub.Font = ThemeConfig.Fonts.Body
	sub.TextColor3 = ThemeConfig.Colors.InkBlack
	sub.TextScaled = true
	sub.Parent = parchment
	_subtitleLabel = sub

	local canvas = Instance.new("Frame")
	canvas.Size = UDim2.new(0.92, 0, 0.76, 0)
	canvas.Position = UDim2.new(0.5, 0, 0.56, 0)
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	canvas.BackgroundTransparency = 1
	canvas.Parent = parchment
	_canvas = canvas

	local banner = Instance.new("Frame")
	banner.Size = UDim2.new(0.62, 0, 0.24, 0)
	banner.Position = UDim2.fromScale(0.5, 0.5)
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Visible = false
	banner.ZIndex = 20
	UIStyleUtil.StyleParchmentPanel(banner, ThemeConfig.Colors.CandleAmber)
	banner.Parent = gui
	_transitionBanner = banner

	local tLabel = Instance.new("TextLabel")
	tLabel.Size = UDim2.new(1, -32, 1, -24)
	tLabel.Position = UDim2.fromScale(0.5, 0.5)
	tLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	tLabel.BackgroundTransparency = 1
	tLabel.Font = ThemeConfig.Fonts.Title
	tLabel.TextWrapped = true
	tLabel.TextScaled = true
	tLabel.TextColor3 = ThemeConfig.Colors.BoneWhite
	tLabel.ZIndex = 21
	tLabel.Parent = banner
	_transitionText = tLabel

	gui.Parent = playerGui
	_gui = gui
end

function MapController.PlayMapTransition(nextState: RunMapState)
	if not _gui or not _parchment or not _transitionBanner or not _transitionText then
		MapController.Show(nextState)
		return
	end

	_gui.Enabled = true
	CameraController.SetMode("TableCombat")
	AudioController.PlaySFX("CardSelect", 0.75, 0.5)

	-- 1. Fold/close current parchment
	TweenService:Create(
		_parchment,
		TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Size = UDim2.new(0.05, 0, 0.76, 0) }
	):Play()

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		TweenService:Create(cc, TweenInfo.new(0.4), { TintColor = nextState.currentMap.accentColor }):Play()
	end

	task.delay(0.4, function()
		_transitionText.Text = `{nextState.currentMap.title}\n{nextState.currentMap.subtitle}`
		_transitionBanner.Visible = true
		renderMap(nextState)

		task.delay(1.1, function()
			_transitionBanner.Visible = false
			-- 2. Open new map parchment
			TweenService:Create(
				_parchment,
				TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Size = UDim2.new(0.84, 0, 0.76, 0) }
			):Play()
			if cc then
				TweenService:Create(cc, TweenInfo.new(0.6), { TintColor = Color3.fromRGB(240, 232, 222) }):Play()
			end
		end)
	end)
end

function MapController.Show(state: RunMapState)
	if not _gui or not _parchment then
		return
	end
	CameraController.SetMode("TableCombat")
	_parchment.Size = UDim2.new(0.84, 0, 0.76, 0)
	_gui.Enabled = true
	renderMap(state)
end

function MapController.Hide()
	if _gui then
		_gui.Enabled = false
	end
end

return MapController
