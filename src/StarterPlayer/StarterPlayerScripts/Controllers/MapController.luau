--!strict

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type MapNode = GameTypes.MapNode
type RunMapState = GameTypes.RunMapState

type TrailLineRecord = {
	frame: Frame,
	p1: Vector2,
	p2: Vector2,
	thickness: number,
}

local MapController = {}

local _gui: ScreenGui? = nil
local _parchment: Frame? = nil
local _titleLabel: TextLabel? = nil
local _subtitleLabel: TextLabel? = nil
local _candlesBadge: TextLabel? = nil
local _canvas: Frame? = nil
local _playerToken: ImageLabel? = nil
local _transitionBanner: Frame? = nil
local _transitionText: TextLabel? = nil
local _lastNodeId: string? = nil
local _trailLines: { TrailLineRecord } = {}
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
	local x = 0.12 + ((node.row - 1) / math.max(1, totalRows - 1)) * 0.76
	local y = 0.22 + ((node.col - 1) / 2) * 0.56
	return UDim2.fromScale(x, y)
end

local function resolveCanvasPixelSize(): Vector2
	if _canvas and _canvas.AbsoluteSize.X > 4 and _canvas.AbsoluteSize.Y > 4 then
		return _canvas.AbsoluteSize
	end
	local cam = Workspace.CurrentCamera
	local vp = if cam and cam.ViewportSize.X > 0 then cam.ViewportSize else Vector2.new(1280, 720)
	return Vector2.new(vp.X * 0.84 * 0.92, vp.Y * 0.76 * 0.76)
end

local function updateTrailLineGeometry()
	local size = resolveCanvasPixelSize()
	for _, rec in _trailLines do
		if rec.frame.Parent then
			local dx = (rec.p2.X - rec.p1.X) * size.X
			local dy = (rec.p2.Y - rec.p1.Y) * size.Y
			local dist = math.sqrt(dx * dx + dy * dy)
			rec.frame.Size = UDim2.fromOffset(dist, rec.thickness)
			rec.frame.Rotation = math.deg(math.atan2(dy, dx))
		end
	end
end

local function drawTrail(parent: Frame, p1UDim: UDim2, p2UDim: UDim2, active: boolean)
	local p1Scale = Vector2.new(p1UDim.X.Scale, p1UDim.Y.Scale)
	local p2Scale = Vector2.new(p2UDim.X.Scale, p2UDim.Y.Scale)
	if (p2Scale - p1Scale).Magnitude < 0.001 then
		return
	end

	local midScale = (p1Scale + p2Scale) * 0.5
	local thickness = if active then 4 else 2

	-- Base ink path line positioned in Scale at exact midpoint; pixel length & angle synced reactively
	local line = Instance.new("Frame")
	line.Name = "TrailLine"
	line.Position = UDim2.fromScale(midScale.X, midScale.Y)
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.BackgroundColor3 = if active then ThemeConfig.Colors.BloodCrimson else ThemeConfig.Colors.InkBlack
	line.BackgroundTransparency = if active then 0.2 else 0.45
	line.BorderSizePixel = 0
	line.ZIndex = 1
	line.Parent = parent

	table.insert(_trailLines, {
		frame = line,
		p1 = p1Scale,
		p2 = p2Scale,
		thickness = thickness,
	})

	-- Stepping trail dots placed strictly in Scale so they stay collinear at any resolution or tween state
	local cam = Workspace.CurrentCamera
	local vp = if cam and cam.ViewportSize.X > 0 then cam.ViewportSize else Vector2.new(1280, 720)
	local fullOpenSize = Vector2.new(vp.X * 0.84 * 0.92, vp.Y * 0.76 * 0.76)
	local estDist = ((p2Scale - p1Scale) * fullOpenSize).Magnitude
	local steps = math.clamp(math.floor(estDist / 24), 4, 14)

	for s = 1, steps - 1 do
		local t = s / steps
		local ptScale = p1Scale:Lerp(p2Scale, t)
		local dot = Instance.new("Frame")
		dot.Name = "TrailDot"
		dot.Size = UDim2.fromOffset(if active then 7 else 5, if active then 7 else 5)
		dot.Position = UDim2.fromScale(ptScale.X, ptScale.Y)
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.BackgroundColor3 = if active then ThemeConfig.Colors.CandleAmber else ThemeConfig.Colors.InkBlack
		dot.BackgroundTransparency = if active then 0.15 else 0.55
		dot.BorderSizePixel = 0
		dot.ZIndex = 2
		dot.Parent = parent
		Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
	end
end

local function ensurePlayerToken(parent: Frame): ImageLabel
	if _playerToken and _playerToken.Parent == parent then
		return _playerToken
	end

	local token = Instance.new("ImageLabel")
	token.Name = "PlayerAvatarToken"
	token.Size = UDim2.fromOffset(44, 44)
	token.AnchorPoint = Vector2.new(0.5, 0.5)
	token.BackgroundColor3 = ThemeConfig.Colors.Obsidian
	token.BorderSizePixel = 0
	token.ZIndex = 8
	token.ImageTransparency = 0
	token.Parent = parent
	Instance.new("UICorner", token).CornerRadius = UDim.new(1, 0)

	local stroke = Instance.new("UIStroke")
	stroke.Color = ThemeConfig.Colors.CandleAmber
	stroke.Thickness = 2.5
	stroke.Parent = token

	task.spawn(function()
		local ok, thumb = pcall(function()
			return Players:GetUserThumbnailAsync(
				Players.LocalPlayer.UserId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size100x100
			)
		end)
		if ok and type(thumb) == "string" and token.Parent then
			token.Image = thumb
		end
	end)

	_playerToken = token
	return token
end

local function renderMap(state: RunMapState)
	local map = state.currentMap
	if not _canvas or not _titleLabel or not _subtitleLabel then
		return
	end

	_titleLabel.Text = map.title
	_titleLabel.TextColor3 = map.accentColor
	_subtitleLabel.Text = map.subtitle
	if _candlesBadge then
		local c = state.candles or 2
		local mc = state.maxCandles or c
		_candlesBadge.Text = `Velas: {string.rep("🕯", c)}{string.rep("✕", math.max(0, mc - c))}`
	end

	table.clear(_trailLines)
	for _, ch in _canvas:GetChildren() do
		if ch.Name ~= "PlayerAvatarToken" then
			ch:Destroy()
		end
	end

	-- Hand-drawn themed scenery props around the map parchment
	local props = {
		{ x = 0.06, y = 0.14, r = -10 },
		{ x = 0.92, y = 0.16, r = 12 },
		{ x = 0.08, y = 0.86, r = 8 },
		{ x = 0.9, y = 0.84, r = -14 },
		{ x = 0.5, y = 0.08, r = 0 },
		{ x = 0.5, y = 0.92, r = 4 },
	}
	local PROP_GLYPHS: { [string]: string } = {
		Sloth = "🌲",
		Gluttony = "🦴",
		Envy = "〰",
		Greed = "◆",
		Lust = "🥀",
		Pride = "🕯",
		Wrath = "🔥",
	}
	local glyph = PROP_GLYPHS[map.sinId] or "✦"
	for _, prop in props do
		local deco = Instance.new("TextLabel")
		deco.Size = UDim2.fromOffset(32, 32)
		deco.Position = UDim2.fromScale(prop.x, prop.y)
		deco.AnchorPoint = Vector2.new(0.5, 0.5)
		deco.Rotation = prop.r
		deco.BackgroundTransparency = 1
		deco.Text = glyph
		deco.TextColor3 = map.accentColor
		deco.TextTransparency = 0.45
		deco.TextScaled = true
		deco.ZIndex = 1
		deco.Parent = _canvas
	end

	local currentNode = map.nodes[map.currentNodeId]
	local reachableSet: { [string]: boolean } = {}
	if currentNode then
		for _, nextId in currentNode.nextIds do
			reachableSet[nextId] = true
		end
	end

	for _, id in map.nodeOrder do
		local node = map.nodes[id]
		local p1UDim = getNodeScreenPos(node, map.totalRows)
		for _, nextId in node.nextIds do
			local nextNode = map.nodes[nextId]
			if nextNode then
				local p2UDim = getNodeScreenPos(nextNode, map.totalRows)
				local isActivePath = (node.id == map.currentNodeId and reachableSet[nextId] == true)
				drawTrail(_canvas, p1UDim, p2UDim, isActivePath)
			end
		end
	end
	updateTrailLineGeometry()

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
		btn.ZIndex = 4
		btn.Parent = _canvas
		Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)

		local stroke = Instance.new("UIStroke")
		stroke.Color = if isReachable then map.accentColor else ThemeConfig.Colors.InkBlack
		stroke.Thickness = if isReachable then 3 else 1.5
		stroke.Parent = btn

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(0, 114, 0, 20)
		lbl.Position = UDim2.new(0.5, 0, 1, 4)
		lbl.AnchorPoint = Vector2.new(0.5, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = ThemeConfig.Fonts.Body
		lbl.Text = node.label
		lbl.TextColor3 = ThemeConfig.Colors.InkBlack
		lbl.TextScaled = true
		lbl.ZIndex = 4
		lbl.Parent = btn

		if isReachable then
			btn.MouseEnter:Connect(function()
				AudioController.PlaySFX("Hover", 1.05, 0.25)
			end)
			btn.Activated:Connect(function()
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				local token = ensurePlayerToken(_canvas :: Frame)
				local destPos = getNodeScreenPos(node, map.totalRows)
				token.ImageTransparency = 0.85
				TweenService:Create(token, TweenInfo.new(0.25, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
					ImageTransparency = 0,
				}):Play()
				-- Smooth ease-in-out curve: accelerates smoothly, peaks mid-trail, decelerates slowly at arrival
				local moveTween = TweenService:Create(
					token,
					TweenInfo.new(0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
					{ Position = destPos }
				)
				moveTween:Play()
				moveTween.Completed:Wait()
				_lastNodeId = node.id
				_onSelectNode(node)
			end)
		end
	end

	-- Place player token at current node (with subtle fade-in)
	if currentNode then
		local token = ensurePlayerToken(_canvas)
		local targetPos = getNodeScreenPos(currentNode, map.totalRows)
		if _lastNodeId == nil or _lastNodeId == currentNode.id then
			token.Position = targetPos
			token.ImageTransparency = 1
			TweenService:Create(token, TweenInfo.new(0.35, Enum.EasingStyle.Sine), { ImageTransparency = 0 }):Play()
		else
			TweenService:Create(
				token,
				TweenInfo.new(0.65, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
				{ Position = targetPos }
			):Play()
		end
		_lastNodeId = currentNode.id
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

	local candles = Instance.new("TextLabel")
	candles.Name = "MapCandlesBadge"
	candles.Size = UDim2.new(0.24, 0, 0, 28)
	candles.Position = UDim2.new(0.96, 0, 0.04, 0)
	candles.AnchorPoint = Vector2.new(1, 0)
	candles.BackgroundColor3 = ThemeConfig.Colors.Obsidian
	candles.Font = ThemeConfig.Fonts.Title
	candles.TextColor3 = ThemeConfig.Colors.CandleAmber
	candles.TextScaled = true
	candles.Text = "Velas: 🕯🕯"
	candles.Parent = parchment
	Instance.new("UICorner", candles).CornerRadius = UDim.new(0, 4)
	_candlesBadge = candles

	local canvas = Instance.new("Frame")
	canvas.Size = UDim2.new(0.92, 0, 0.76, 0)
	canvas.Position = UDim2.new(0.5, 0, 0.56, 0)
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	canvas.BackgroundTransparency = 1
	canvas.Parent = parchment
	_canvas = canvas
	canvas:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateTrailLineGeometry)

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

	_lastNodeId = nil
	CameraController.SetMode("TableCombat")
	CameraController.WaitUntilSettled(1.2)

	-- Roll up cleanly before showing banner & revealing the next region map
	_parchment.Size = UDim2.new(0.04, 0, 0.76, 0)
	renderMap(nextState)
	_gui.Enabled = true
	AudioController.PlaySFX("CardSelect", 0.75, 0.5)

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		TweenService:Create(cc, TweenInfo.new(0.4), { TintColor = nextState.currentMap.accentColor }):Play()
	end

	_transitionText.Text = `{nextState.currentMap.title}\n{nextState.currentMap.subtitle}`
	_transitionBanner.Visible = true

	task.delay(1.0, function()
		if not _transitionBanner or not _parchment then
			return
		end
		_transitionBanner.Visible = false
		AudioController.PlaySFX("CardSelect", 0.9, 0.45)
		TweenService:Create(
			_parchment,
			TweenInfo.new(0.44, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Size = UDim2.new(0.84, 0, 0.76, 0) }
		):Play()
		if cc then
			TweenService:Create(cc, TweenInfo.new(0.6), { TintColor = Color3.fromRGB(240, 232, 222) }):Play()
		end
	end)
end

function MapController.Show(state: RunMapState)
	if not _gui or not _parchment then
		return
	end
	CameraController.SetMode("TableCombat")
	CameraController.WaitUntilSettled(1.2)

	-- Fully render map contents while parchment is rolled closed, then play unroll animation
	_parchment.Size = UDim2.new(0.04, 0, 0.76, 0)
	renderMap(state)
	_gui.Enabled = true
	AudioController.PlaySFX("CardSelect", 0.9, 0.45)
	TweenService:Create(
		_parchment,
		TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Size = UDim2.new(0.84, 0, 0.76, 0) }
	):Play()
end

function MapController.Hide()
	if _gui then
		_gui.Enabled = false
	end
end

return MapController
