--!strict

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)
local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local CardView = require(script.Parent.CardView)
local DesertSceneryController = require(script.Parent.DesertSceneryController)
local GamepadController = require(script.Parent.GamepadController)
local SeloJournalController = require(script.Parent.SeloJournalController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type CardInstance = GameTypes.CardInstance

type MapNode = GameTypes.MapNode
type RunMapState = GameTypes.RunMapState

type DashRecord = {
	frame: Frame,
	p1: Vector2,
	p2: Vector2,
	tMid: number,
	dashFrac: number,
	thickness: number,
}

local MapController = {}

local _gui: ScreenGui? = nil
local _outerFrame: Frame? = nil
local _parchment: Frame? = nil
local _titleLabel: TextLabel? = nil
local _candlesBadge: TextLabel? = nil
local _canvas: Frame? = nil
local _artLayer: Frame? = nil
local _playerToken: ImageLabel? = nil
local _transitionBanner: Frame? = nil
local _transitionText: TextLabel? = nil
local _lastNodeId: string? = nil
local _dashes: { DashRecord } = {}
local _onSelectNode: (node: MapNode) -> ()
local _deckOverlay: Frame? = nil
local _deckVisible = false
local _deckClosing = false
local _keyConn: RBXScriptConnection? = nil
local _fxConn: RBXScriptConnection? = nil
local _nodePreviewLabel: TextLabel? = nil
local _firstReachableBtn: TextButton? = nil

type AmbushFlameFx = {
	glow: Frame,
	stroke: UIStroke,
	grad: UIGradient,
	embers: { { frame: Frame, x0: number, y0: number, phase: number, speed: number } },
}
type DeckFloatCard = {
	slot: TextButton,
	cvRoot: Frame,
	scale: UIScale,
	phase: number,
	hovered: boolean,
	entering: boolean,
	isRare: boolean,
	rareStroke: UIStroke?,
}

type HeartNodeFx = {
	grad: UIGradient,
	innerParts: { { frame: Frame, baseY: number } },
	phase: number,
}

local _ambushFlames: { AmbushFlameFx } = {}
local _heartNodeFx: { HeartNodeFx } = {}
local _deckFloatCards: { DeckFloatCard } = {}

local INK_COLOR = Color3.fromRGB(16, 12, 9)
local PARCHMENT_BG = Color3.fromRGB(198, 160, 108)
local PARCHMENT_BORDER_OUTER = Color3.fromRGB(48, 22, 12)
local CREASE_COLOR = Color3.fromRGB(142, 108, 66)

local _canvasScaleY = 1.0
local _revealItems: { { rowValue: number, targets: { { inst: GuiObject, baseBg: number?, baseText: number?, baseStroke: number? } } } } = {}

local function deterministicNodeJitter(nodeId: string, row: number, totalRows: number): (number, number)
	if row <= 1 or row >= totalRows then
		return 0, 0
	end
	local h1 = 17
	local h2 = 31
	for i = 1, #nodeId do
		local b = string.byte(nodeId, i)
		h1 = (h1 * 37 + b * 13) % 997
		h2 = (h2 * 41 + b * 19) % 991
	end
	local jx = ((h1 / 997) - 0.5) * 0.052
	local jy = ((h2 / 991) - 0.5) * 0.016
	return jx, jy
end

-- Vertical bottom-to-top progression inside the scrollable MapCanvas (supports 5 organic horizontal slots + jitter)
local function getNodeScreenPos(node: MapNode, totalRows: number): UDim2
	local baseX = 0.21 + ((node.col - 1) / 4) * 0.58
	local pad = 0.055
	local baseY = (1 - pad) - ((node.row - 1) / math.max(1, totalRows - 1)) * (1 - 2 * pad)
	local jx, jy = deterministicNodeJitter(node.id, node.row, totalRows)
	return UDim2.fromScale(math.clamp(baseX + jx, 0.16, 0.84), math.clamp(baseY + jy, pad, 1 - pad))
end

local function getCanvasTargetY(currentRow: number, totalRows: number, canvasScaleY: number): number
	if canvasScaleY <= 1.01 then
		return 0
	end
	local pad = 0.055
	local nodeYFrac = (1 - pad) - ((currentRow - 1) / math.max(1, totalRows - 1)) * (1 - 2 * pad)
	local desiredWindowY = 0.72
	local yPos = desiredWindowY - nodeYFrac * canvasScaleY
	return math.clamp(yPos, 1 - canvasScaleY, 0)
end

local function registerRevealItem(root: GuiObject, rowValue: number)
	local targets: { { inst: GuiObject, baseBg: number?, baseText: number?, baseStroke: number? } } = {}
	local list = root:GetDescendants()
	table.insert(list, root)
	for _, d in list do
		if d:IsA("GuiObject") then
			local rec: any = { inst = d }
			if d.BackgroundTransparency < 1 then
				rec.baseBg = d.BackgroundTransparency
			end
			if d:IsA("TextLabel") and d.TextTransparency < 1 then
				rec.baseText = d.TextTransparency
			end
			local st = d:FindFirstChildOfClass("UIStroke")
			if st and st.Transparency < 1 then
				rec.baseStroke = st.Transparency
			end
			if rec.baseBg or rec.baseText or rec.baseStroke then
				table.insert(targets, rec)
			end
		end
	end
	table.insert(_revealItems, { rowValue = rowValue, targets = targets })
end

local function applyRevealMask(currentRow: number, animate: boolean)
	local info = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, item in _revealItems do
		local diff = item.rowValue - currentRow
		local fade = if diff <= 2.35 then 0 elseif diff <= 3.35 then 0.58 else 1
		for _, t in item.targets do
			if t.inst.Parent then
				local bgGoal = if t.baseBg then math.lerp(t.baseBg, 1, fade) else nil
				local txtGoal = if t.baseText then math.lerp(t.baseText, 1, fade) else nil
				if animate then
					local props: { [string]: any } = {}
					if bgGoal then props.BackgroundTransparency = bgGoal end
					if txtGoal then props.TextTransparency = txtGoal end
					if next(props) ~= nil then
						TweenService:Create(t.inst, info, props):Play()
					end
				else
					if bgGoal then t.inst.BackgroundTransparency = bgGoal end
					if txtGoal and t.inst:IsA("TextLabel") then t.inst.TextTransparency = txtGoal end
				end
				local st = t.inst:FindFirstChildOfClass("UIStroke")
				if st and t.baseStroke then
					local stGoal = math.lerp(t.baseStroke, 1, fade)
					if animate then
						TweenService:Create(st, info, { Transparency = stGoal }):Play()
					else
						st.Transparency = stGoal
					end
				end
			end
		end
	end
end

local MAP_HIDDEN_COMBAT_PROPS = { "CombatBoard3D", "BalanceScale3D", "CombatBell3D", "LifeCandles3D", "OpponentEyes3D", "BossEntity" }

local function set3DTableScrollOpen(open: boolean, _animate: boolean)
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return
	end
	for _, propName in MAP_HIDDEN_COMBAT_PROPS do
		local prop = room:FindFirstChild(propName)
		if prop then
			for _, desc in prop:GetDescendants() do
				if desc:IsA("BasePart") then
					if open then
						if desc:GetAttribute("MapPrevTrans") == nil then
							desc:SetAttribute("MapPrevTrans", desc.Transparency)
						end
						desc.Transparency = 1
					else
						local prev = desc:GetAttribute("MapPrevTrans")
						if type(prev) == "number" then
							desc.Transparency = prev
							desc:SetAttribute("MapPrevTrans", nil)
						elseif propName == "OpponentEyes3D" then
							desc.Transparency = 0
						end
					end
				elseif desc:IsA("SurfaceGui") then
					desc.Enabled = not open
				elseif desc:IsA("PointLight") then
					if open then
						if desc:GetAttribute("MapPrevLight") == nil then
							desc:SetAttribute("MapPrevLight", desc.Enabled)
						end
						desc.Enabled = false
					else
						local prev = desc:GetAttribute("MapPrevLight")
						if type(prev) == "boolean" then
							desc.Enabled = prev
							desc:SetAttribute("MapPrevLight", nil)
						end
					end
				end
			end
		end
	end
	local map3D = room:FindFirstChild("TableMap3D")
	if map3D then
		for _, p in map3D:GetDescendants() do
			if p:IsA("BasePart") then
				p.Transparency = 1
			end
		end
	end
end

local function resolveCanvasPixelSize(): Vector2
	if _canvas and _canvas.AbsoluteSize.X > 8 and _canvas.AbsoluteSize.Y > 8 then
		return _canvas.AbsoluteSize
	end
	local cam = Workspace.CurrentCamera
	local vp = if cam and cam.ViewportSize.X > 0 then cam.ViewportSize else Vector2.new(1280, 720)
	local side = math.min(vp.X * 0.86, vp.Y * 0.92)
	return Vector2.new(side, side)
end

local function updateTrailGeometry()
	local size = resolveCanvasPixelSize()
	for _, rec in _dashes do
		if rec.frame.Parent then
			local dx = (rec.p2.X - rec.p1.X) * size.X
			local dy = (rec.p2.Y - rec.p1.Y) * size.Y
			local totalDist = math.sqrt(dx * dx + dy * dy)
			local dashLen = math.max(8, totalDist * rec.dashFrac)
			rec.frame.Size = UDim2.fromOffset(dashLen, rec.thickness)
			rec.frame.Rotation = math.deg(math.atan2(dy, dx))
		end
	end
end

-- Draws thick hand-drawn dashed black-ink trail (▪ ▪ ▪) strictly aligned center-to-center via Scale!
local function drawDashedInkTrail(parent: Frame, p1UDim: UDim2, p2UDim: UDim2, active: boolean, rowA: number, rowB: number)
	local p1Scale = Vector2.new(p1UDim.X.Scale, p1UDim.Y.Scale)
	local p2Scale = Vector2.new(p2UDim.X.Scale, p2UDim.Y.Scale)
	local scaleDist = (p2Scale - p1Scale).Magnitude
	if scaleDist < 0.001 then
		return
	end

	local dashCount = math.clamp(math.floor((scaleDist * _canvasScaleY) / 0.042), 3, 8)
	-- Leave clear margin near node circles so dashes stop cleanly right at the encounter icons like Image 2
	local startT = 0.16
	local endT = 0.84
	local span = endT - startT
	local stepT = span / dashCount
	local dashFrac = stepT * 0.62
	local thickness = if active then 11 else 8

	for i = 0, dashCount - 1 do
		local tMid = startT + (i + 0.5) * stepT
		local midScale = p1Scale:Lerp(p2Scale, tMid)

		local dash = Instance.new("Frame")
		dash.Name = "TrailLine"
		dash.Position = UDim2.fromScale(midScale.X, midScale.Y)
		dash.AnchorPoint = Vector2.new(0.5, 0.5)
		dash.BackgroundColor3 = if active then Color3.fromRGB(36, 14, 10) else INK_COLOR
		dash.BackgroundTransparency = if active then 0.0 else 0.12
		dash.BorderSizePixel = 0
		dash.ZIndex = 3
		dash.Parent = parent
		Instance.new("UICorner", dash).CornerRadius = UDim.new(0, 2)

		registerRevealItem(dash, rowA + (rowB - rowA) * tMid)
		table.insert(_dashes, {
			frame = dash,
			p1 = p1Scale,
			p2 = p2Scale,
			tMid = tMid,
			dashFrac = dashFrac,
			thickness = thickness,
		})
	end
end

-- Procedural hand-drawn black-ink pine tree (matching Image 2's dense ink forest!)
local function drawInkPineTree(parent: Frame, x: number, y: number, scale: number, rowVal: number)
	local holder = Instance.new("Frame")
	holder.Name = "InkPine"
	holder.Size = UDim2.fromScale(0.042 * scale, (0.072 * scale) / _canvasScaleY)
	holder.Position = UDim2.fromScale(x, y)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 2
	holder.Parent = parent

	-- Trunk
	local trunk = Instance.new("Frame")
	trunk.Size = UDim2.fromScale(0.11, 0.90)
	trunk.Position = UDim2.fromScale(0.5, 0.54)
	trunk.AnchorPoint = Vector2.new(0.5, 0.5)
	trunk.BackgroundColor3 = INK_COLOR
	trunk.BorderSizePixel = 0
	trunk.ZIndex = 2
	trunk.Parent = holder

	-- 5 tiered drooping ink bough pairs + crown tip
	for tier = 1, 5 do
		local ty = 0.16 + (tier - 1) * 0.165
		local w = 0.24 + tier * 0.145
		for _, sgn in { -1, 1 } do
			local bough = Instance.new("Frame")
			bough.Size = UDim2.fromScale(w * 0.56, 0.075)
			bough.Position = UDim2.fromScale(0.5 + sgn * (w * 0.22), ty)
			bough.AnchorPoint = Vector2.new(0.5, 0.5)
			bough.Rotation = sgn * 24
			bough.BackgroundColor3 = INK_COLOR
			bough.BorderSizePixel = 0
			bough.ZIndex = 2
			bough.Parent = holder
		end
	end
	registerRevealItem(holder, rowVal)
end

-- Procedural hand-drawn jagged mountain range with ink ridge & hatch strokes (matching Image 2!)
local function drawInkMountain(parent: Frame, cx: number, cy: number, widthScale: number, heightScale: number, rowVal: number)
	local mFrame = Instance.new("Frame")
	mFrame.Name = "InkMountain"
	mFrame.Size = UDim2.fromScale(widthScale, heightScale / _canvasScaleY)
	mFrame.Position = UDim2.fromScale(cx, cy)
	mFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	mFrame.BackgroundTransparency = 1
	mFrame.ZIndex = 2
	mFrame.Parent = parent

	local peaks = {
		{ x = 0.30, y = 0.34, span = 0.44 },
		{ x = 0.54, y = 0.14, span = 0.56 },
		{ x = 0.76, y = 0.38, span = 0.40 },
	}
	for _, pk in peaks do
		-- Left sunlit slope
		local leftSlope = Instance.new("Frame")
		leftSlope.Size = UDim2.fromScale(pk.span * 0.62, 0.032)
		leftSlope.Position = UDim2.fromScale(pk.x - pk.span * 0.22, pk.y + 0.26)
		leftSlope.AnchorPoint = Vector2.new(0.5, 0.5)
		leftSlope.Rotation = -42
		leftSlope.BackgroundColor3 = INK_COLOR
		leftSlope.BorderSizePixel = 0
		leftSlope.ZIndex = 2
		leftSlope.Parent = mFrame

		-- Right shadowed slope
		local rightSlope = Instance.new("Frame")
		rightSlope.Size = UDim2.fromScale(pk.span * 0.64, 0.036)
		rightSlope.Position = UDim2.fromScale(pk.x + pk.span * 0.22, pk.y + 0.27)
		rightSlope.AnchorPoint = Vector2.new(0.5, 0.5)
		rightSlope.Rotation = 42
		rightSlope.BackgroundColor3 = INK_COLOR
		rightSlope.BorderSizePixel = 0
		rightSlope.ZIndex = 2
		rightSlope.Parent = mFrame

		-- Central ridge & ink hatch lines on right shadow face
		for h = 1, 5 do
			local hatch = Instance.new("Frame")
			hatch.Size = UDim2.fromScale(0.14 - h * 0.015, 0.022)
			hatch.Position = UDim2.fromScale(pk.x + 0.03 + h * 0.032, pk.y + 0.10 + h * 0.085)
			hatch.AnchorPoint = Vector2.new(0.5, 0.5)
			hatch.Rotation = 54
			hatch.BackgroundColor3 = INK_COLOR
			hatch.BackgroundTransparency = 0.1
			hatch.BorderSizePixel = 0
			hatch.ZIndex = 2
			hatch.Parent = mFrame
		end
	end
	registerRevealItem(mFrame, rowVal)
end

-- Hand-drawn desert dunes, cacti & bone skulls for Gluttony's desert map
local function drawInkSandDune(parent: Frame, cx: number, cy: number, widthScale: number, heightScale: number, rowVal: number)
	local dFrame = Instance.new("Frame")
	dFrame.Name = "InkSandDune"
	dFrame.Size = UDim2.fromScale(widthScale, heightScale / _canvasScaleY)
	dFrame.Position = UDim2.fromScale(cx, cy)
	dFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	dFrame.BackgroundTransparency = 1
	dFrame.ZIndex = 2
	dFrame.Parent = parent

	for i, step in {
		{ x = 0.34, y = 0.52, w = 0.58, r = -14 },
		{ x = 0.66, y = 0.52, w = 0.54, r = 16 },
		{ x = 0.50, y = 0.72, w = 0.76, r = 2 },
	} do
		local ridge = Instance.new("Frame")
		ridge.Size = UDim2.fromScale(step.w, if i == 3 then 0.04 else 0.055)
		ridge.Position = UDim2.fromScale(step.x, step.y)
		ridge.AnchorPoint = Vector2.new(0.5, 0.5)
		ridge.Rotation = step.r
		ridge.BackgroundColor3 = INK_COLOR
		ridge.BackgroundTransparency = if i == 3 then 0.25 else 0.05
		ridge.BorderSizePixel = 0
		ridge.ZIndex = 2
		ridge.Parent = dFrame
	end
	registerRevealItem(dFrame, rowVal)
end

local function drawInkDesertProp(parent: Frame, x: number, y: number, scale: number, rowVal: number, isSkull: boolean)
	local holder = Instance.new("Frame")
	holder.Name = if isSkull then "InkDesertSkull" else "InkCactus"
	holder.Size = UDim2.fromScale(0.042 * scale, (0.068 * scale) / _canvasScaleY)
	holder.Position = UDim2.fromScale(x, y)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 2
	holder.Parent = parent

	if isSkull then
		local bone = Instance.new("Frame")
		bone.Size = UDim2.fromScale(0.76, 0.14)
		bone.Position = UDim2.fromScale(0.5, 0.60)
		bone.AnchorPoint = Vector2.new(0.5, 0.5)
		bone.Rotation = -18
		bone.BackgroundColor3 = INK_COLOR
		bone.BorderSizePixel = 0
		bone.ZIndex = 2
		bone.Parent = holder

		local skull = Instance.new("Frame")
		skull.Size = UDim2.fromScale(0.42, 0.40)
		skull.Position = UDim2.fromScale(0.52, 0.38)
		skull.AnchorPoint = Vector2.new(0.5, 0.5)
		skull.BackgroundColor3 = INK_COLOR
		skull.BorderSizePixel = 0
		skull.ZIndex = 3
		skull.Parent = holder
		Instance.new("UICorner", skull).CornerRadius = UDim.new(1, 0)
	else
		local stem = Instance.new("Frame")
		stem.Size = UDim2.fromScale(0.18, 0.85)
		stem.Position = UDim2.fromScale(0.5, 0.55)
		stem.AnchorPoint = Vector2.new(0.5, 0.5)
		stem.BackgroundColor3 = INK_COLOR
		stem.BorderSizePixel = 0
		stem.ZIndex = 2
		stem.Parent = holder
		Instance.new("UICorner", stem).CornerRadius = UDim.new(1, 0)

		for _, side in { { x = 0.28, y = 0.46, w = 0.28 }, { x = 0.72, y = 0.38, w = 0.28 } } do
			local armH = Instance.new("Frame")
			armH.Size = UDim2.fromScale(side.w, 0.12)
			armH.Position = UDim2.fromScale(side.x, side.y)
			armH.AnchorPoint = Vector2.new(0.5, 0.5)
			armH.BackgroundColor3 = INK_COLOR
			armH.BorderSizePixel = 0
			armH.ZIndex = 2
			armH.Parent = holder
		end
	end
	registerRevealItem(holder, rowVal)
end

local function isTooCloseToPath(pt: Vector2, nodePositions: { Vector2 }, segments: { { a: Vector2, b: Vector2 } }): boolean
	for _, np in nodePositions do
		if (pt - np).Magnitude < 0.095 then
			return true
		end
	end
	for _, seg in segments do
		local ab = seg.b - seg.a
		local lenSq = ab:Dot(ab)
		if lenSq > 0.0001 then
			local t = math.clamp((pt - seg.a):Dot(ab) / lenSq, 0, 1)
			local proj = seg.a + ab * t
			if (pt - proj).Magnitude < 0.075 then
				return true
			end
		end
	end
	return false
end

-- Bold black-ink encounter emblem matching Image 2's skull / ?-cards / pack / boss icons + custom Sin event icons
local function buildInkNodeArtwork(btn: TextButton, kind: string, nodeLabel: string, highlightColor: Color3, isCurrent: boolean, isReachable: boolean)
	local fill = if isCurrent then highlightColor else INK_COLOR

	if kind == "Combat" or kind == "Start" then
		-- Ink Skull silhouette (cranium + jaw + 2 parchment eye sockets!)
		local cranium = Instance.new("Frame")
		cranium.Size = UDim2.fromScale(0.68, 0.56)
		cranium.Position = UDim2.fromScale(0.5, 0.42)
		cranium.AnchorPoint = Vector2.new(0.5, 0.5)
		cranium.BackgroundColor3 = fill
		cranium.BorderSizePixel = 0
		cranium.ZIndex = 5
		cranium.Parent = btn
		Instance.new("UICorner", cranium).CornerRadius = UDim.new(1, 0)

		local jaw = Instance.new("Frame")
		jaw.Size = UDim2.fromScale(0.42, 0.28)
		jaw.Position = UDim2.fromScale(0.5, 0.68)
		jaw.AnchorPoint = Vector2.new(0.5, 0.5)
		jaw.BackgroundColor3 = fill
		jaw.BorderSizePixel = 0
		jaw.ZIndex = 5
		jaw.Parent = btn
		Instance.new("UICorner", jaw).CornerRadius = UDim.new(0.25, 0)

		for _, ex in { 0.38, 0.62 } do
			local eye = Instance.new("Frame")
			eye.Size = UDim2.fromScale(0.15, 0.16)
			eye.Position = UDim2.fromScale(ex, 0.45)
			eye.AnchorPoint = Vector2.new(0.5, 0.5)
			eye.BackgroundColor3 = PARCHMENT_BG
			eye.BorderSizePixel = 0
			eye.ZIndex = 6
			eye.Parent = btn
			Instance.new("UICorner", eye).CornerRadius = UDim.new(1, 0)
		end
	elseif kind == "ModifiedCombat" then
		-- Red neon / dark-red gradient halo & soft rising flame wisps around Ambush Bear Trap
		local halo = Instance.new("Frame")
		halo.Name = "AmbushGlowHalo"
		halo.Size = UDim2.fromScale(1.18, 1.18)
		halo.Position = UDim2.fromScale(0.5, 0.5)
		halo.AnchorPoint = Vector2.new(0.5, 0.5)
		halo.BackgroundColor3 = Color3.new(1, 1, 1)
		halo.BackgroundTransparency = 0.58
		halo.BorderSizePixel = 0
		halo.ZIndex = 3
		halo.Parent = btn
		Instance.new("UICorner", halo).CornerRadius = UDim.new(1, 0)

		local haloGrad = Instance.new("UIGradient")
		haloGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(98, 8, 14)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 42, 46)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(78, 6, 10)),
		})
		haloGrad.Parent = halo

		local haloStroke = Instance.new("UIStroke")
		haloStroke.Color = Color3.fromRGB(255, 48, 52)
		haloStroke.Thickness = 2.2
		haloStroke.Transparency = 0.18
		haloStroke.Parent = halo

		local embers: { { frame: Frame, x0: number, y0: number, phase: number, speed: number } } = {}
		local flameSeeds = {
			{ x = 0.16, y = 0.52, spd = 2.2 },
			{ x = 0.30, y = 0.24, spd = 2.8 },
			{ x = 0.50, y = 0.18, spd = 2.5 },
			{ x = 0.70, y = 0.24, spd = 2.9 },
			{ x = 0.84, y = 0.52, spd = 2.3 },
			{ x = 0.50, y = 0.82, spd = 2.0 },
		}
		for fIdx, fs in flameSeeds do
			local ember = Instance.new("Frame")
			ember.Name = `AmbushEmber_{fIdx}`
			ember.Size = UDim2.fromScale(0.11, 0.19)
			ember.Position = UDim2.fromScale(fs.x, fs.y)
			ember.AnchorPoint = Vector2.new(0.5, 0.5)
			ember.Rotation = 45
			ember.BackgroundColor3 = if fIdx % 2 == 0 then Color3.fromRGB(255, 68, 42) else Color3.fromRGB(218, 22, 28)
			ember.BackgroundTransparency = 0.15
			ember.BorderSizePixel = 0
			ember.ZIndex = 4
			ember.Parent = btn
			Instance.new("UICorner", ember).CornerRadius = UDim.new(0.3, 0)
			table.insert(embers, {
				frame = ember,
				x0 = fs.x,
				y0 = fs.y,
				phase = fIdx * 1.15,
				speed = fs.spd,
			})
		end
		table.insert(_ambushFlames, {
			glow = halo,
			stroke = haloStroke,
			grad = haloGrad,
			embers = embers,
		})

		-- Hand-inked jagged Bear Trap for Ambush encounters (inspired by Inscryption map trap symbol!)
		local outerJaw = Instance.new("Frame")
		outerJaw.Size = UDim2.fromScale(0.74, 0.66)
		outerJaw.Position = UDim2.fromScale(0.50, 0.52)
		outerJaw.AnchorPoint = Vector2.new(0.5, 0.5)
		outerJaw.BackgroundColor3 = fill
		outerJaw.BorderSizePixel = 0
		outerJaw.ZIndex = 5
		outerJaw.Parent = btn
		Instance.new("UICorner", outerJaw).CornerRadius = UDim.new(1, 0)

		local innerHole = Instance.new("Frame")
		innerHole.Size = UDim2.fromScale(0.70, 0.64)
		innerHole.Position = UDim2.fromScale(0.5, 0.5)
		innerHole.AnchorPoint = Vector2.new(0.5, 0.5)
		innerHole.BackgroundColor3 = PARCHMENT_BG
		innerHole.BorderSizePixel = 0
		innerHole.ZIndex = 6
		innerHole.Parent = outerJaw
		Instance.new("UICorner", innerHole).CornerRadius = UDim.new(1, 0)

		local plate = Instance.new("Frame")
		plate.Size = UDim2.fromScale(0.30, 0.30)
		plate.Position = UDim2.fromScale(0.5, 0.52)
		plate.AnchorPoint = Vector2.new(0.5, 0.5)
		plate.BackgroundColor3 = fill
		plate.BorderSizePixel = 0
		plate.ZIndex = 7
		plate.Parent = outerJaw
		Instance.new("UICorner", plate).CornerRadius = UDim.new(1, 0)

		local bar = Instance.new("Frame")
		bar.Size = UDim2.fromScale(0.92, 0.12)
		bar.Position = UDim2.fromScale(0.5, 0.52)
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.BackgroundColor3 = fill
		bar.BorderSizePixel = 0
		bar.ZIndex = 7
		bar.Parent = outerJaw

		for _, toothX in { 0.32, 0.50, 0.68 } do
			for _, toothY in { 0.34, 0.70 } do
				local tooth = Instance.new("Frame")
				tooth.Size = UDim2.fromScale(0.11, 0.11)
				tooth.Position = UDim2.fromScale(toothX, toothY)
				tooth.AnchorPoint = Vector2.new(0.5, 0.5)
				tooth.Rotation = 45
				tooth.BackgroundColor3 = fill
				tooth.BorderSizePixel = 0
				tooth.ZIndex = 8
				tooth.Parent = btn
			end
		end
	elseif kind == "Event" and nodeLabel == "Mesa do Banquete" then
		-- Plate with fork (left) & knife (right)
		local forkShaft = Instance.new("Frame")
		forkShaft.Size = UDim2.fromScale(0.08, 0.56)
		forkShaft.Position = UDim2.fromScale(0.16, 0.54)
		forkShaft.AnchorPoint = Vector2.new(0.5, 0.5)
		forkShaft.BackgroundColor3 = fill
		forkShaft.BorderSizePixel = 0
		forkShaft.ZIndex = 5
		forkShaft.Parent = btn

		for _, tx in { 0.11, 0.16, 0.21 } do
			local tine = Instance.new("Frame")
			tine.Size = UDim2.fromScale(0.035, 0.18)
			tine.Position = UDim2.fromScale(tx, 0.22)
			tine.AnchorPoint = Vector2.new(0.5, 0.5)
			tine.BackgroundColor3 = fill
			tine.BorderSizePixel = 0
			tine.ZIndex = 5
			tine.Parent = btn
		end

		local plateOuter = Instance.new("Frame")
		plateOuter.Size = UDim2.fromScale(0.52, 0.52)
		plateOuter.Position = UDim2.fromScale(0.50, 0.52)
		plateOuter.AnchorPoint = Vector2.new(0.5, 0.5)
		plateOuter.BackgroundColor3 = fill
		plateOuter.BorderSizePixel = 0
		plateOuter.ZIndex = 5
		plateOuter.Parent = btn
		Instance.new("UICorner", plateOuter).CornerRadius = UDim.new(1, 0)

		local plateInner = Instance.new("Frame")
		plateInner.Size = UDim2.fromScale(0.68, 0.68)
		plateInner.Position = UDim2.fromScale(0.5, 0.5)
		plateInner.AnchorPoint = Vector2.new(0.5, 0.5)
		plateInner.BackgroundColor3 = PARCHMENT_BG
		plateInner.BorderSizePixel = 0
		plateInner.ZIndex = 6
		plateInner.Parent = plateOuter
		Instance.new("UICorner", plateInner).CornerRadius = UDim.new(1, 0)
		local pRing = Instance.new("UIStroke")
		pRing.Color = fill
		pRing.Thickness = 2
		pRing.Parent = plateInner

		local knifeHandle = Instance.new("Frame")
		knifeHandle.Size = UDim2.fromScale(0.08, 0.34)
		knifeHandle.Position = UDim2.fromScale(0.84, 0.65)
		knifeHandle.AnchorPoint = Vector2.new(0.5, 0.5)
		knifeHandle.BackgroundColor3 = fill
		knifeHandle.BorderSizePixel = 0
		knifeHandle.ZIndex = 5
		knifeHandle.Parent = btn

		local knifeBlade = Instance.new("Frame")
		knifeBlade.Size = UDim2.fromScale(0.11, 0.34)
		knifeBlade.Position = UDim2.fromScale(0.84, 0.32)
		knifeBlade.AnchorPoint = Vector2.new(0.5, 0.5)
		knifeBlade.BackgroundColor3 = fill
		knifeBlade.BorderSizePixel = 0
		knifeBlade.ZIndex = 5
		knifeBlade.Parent = btn
		Instance.new("UICorner", knifeBlade).CornerRadius = UDim.new(0.35, 0)
	elseif kind == "Event" and nodeLabel == "Banco de Musgo" then
		-- Tiny grassy flower patch beneath a mossy fallen log
		local meadow = Instance.new("Frame")
		meadow.Size = UDim2.fromScale(0.84, 0.24)
		meadow.Position = UDim2.fromScale(0.5, 0.78)
		meadow.AnchorPoint = Vector2.new(0.5, 0.5)
		meadow.BackgroundColor3 = Color3.fromRGB(48, 96, 52)
		meadow.BorderSizePixel = 0
		meadow.ZIndex = 4
		meadow.Parent = btn
		Instance.new("UICorner", meadow).CornerRadius = UDim.new(1, 0)

		local logBody = Instance.new("Frame")
		logBody.Size = UDim2.fromScale(0.68, 0.28)
		logBody.Position = UDim2.fromScale(0.48, 0.52)
		logBody.AnchorPoint = Vector2.new(0.5, 0.5)
		logBody.Rotation = -6
		logBody.BackgroundColor3 = fill
		logBody.BorderSizePixel = 0
		logBody.ZIndex = 5
		logBody.Parent = btn
		Instance.new("UICorner", logBody).CornerRadius = UDim.new(0.3, 0)

		local logRing = Instance.new("Frame")
		logRing.Size = UDim2.fromScale(0.24, 0.26)
		logRing.Position = UDim2.fromScale(0.76, 0.49)
		logRing.AnchorPoint = Vector2.new(0.5, 0.5)
		logRing.BackgroundColor3 = Color3.fromRGB(162, 134, 96)
		logRing.BorderSizePixel = 0
		logRing.ZIndex = 6
		logRing.Parent = btn
		Instance.new("UICorner", logRing).CornerRadius = UDim.new(1, 0)
		local logStroke = Instance.new("UIStroke")
		logStroke.Color = fill
		logStroke.Thickness = 2
		logStroke.Parent = logRing

		-- Lush moss blanket draped on top of the log
		for _, m in { { x = 0.34, w = 0.28 }, { x = 0.52, w = 0.30 } } do
			local mossTop = Instance.new("Frame")
			mossTop.Size = UDim2.fromScale(m.w, 0.16)
			mossTop.Position = UDim2.fromScale(m.x, 0.39)
			mossTop.AnchorPoint = Vector2.new(0.5, 0.5)
			mossTop.BackgroundColor3 = Color3.fromRGB(54, 148, 72)
			mossTop.BorderSizePixel = 0
			mossTop.ZIndex = 7
			mossTop.Parent = btn
			Instance.new("UICorner", mossTop).CornerRadius = UDim.new(1, 0)
		end

		-- Tiny field of flowers on the meadow
		local flowers = {
			{ x = 0.22, y = 0.72, col = Color3.fromRGB(246, 212, 74) },
			{ x = 0.44, y = 0.80, col = Color3.fromRGB(238, 92, 92) },
			{ x = 0.66, y = 0.75, col = Color3.fromRGB(246, 240, 206) },
			{ x = 0.80, y = 0.78, col = Color3.fromRGB(246, 212, 74) },
		}
		for _, fl in flowers do
			local pet = Instance.new("Frame")
			pet.Size = UDim2.fromScale(0.11, 0.11)
			pet.Position = UDim2.fromScale(fl.x, fl.y)
			pet.AnchorPoint = Vector2.new(0.5, 0.5)
			pet.BackgroundColor3 = fl.col
			pet.BorderSizePixel = 0
			pet.ZIndex = 8
			pet.Parent = btn
			Instance.new("UICorner", pet).CornerRadius = UDim.new(1, 0)
		end
	elseif kind == "Event" and nodeLabel == "Espelho d'Água" then
		-- Ornate oval water mirror icon with eerie glowing pupil inside
		local rim = Instance.new("Frame")
		rim.Size = UDim2.fromScale(0.56, 0.74)
		rim.Position = UDim2.fromScale(0.50, 0.50)
		rim.AnchorPoint = Vector2.new(0.5, 0.5)
		rim.BackgroundColor3 = fill
		rim.BorderSizePixel = 0
		rim.ZIndex = 5
		rim.Parent = btn
		Instance.new("UICorner", rim).CornerRadius = UDim.new(1, 0)

		local glass = Instance.new("Frame")
		glass.Size = UDim2.fromScale(0.72, 0.76)
		glass.Position = UDim2.fromScale(0.5, 0.5)
		glass.AnchorPoint = Vector2.new(0.5, 0.5)
		glass.BackgroundColor3 = Color3.fromRGB(64, 174, 186)
		glass.BorderSizePixel = 0
		glass.ZIndex = 6
		glass.Parent = rim
		Instance.new("UICorner", glass).CornerRadius = UDim.new(1, 0)

		local eyeDot = Instance.new("Frame")
		eyeDot.Size = UDim2.fromScale(0.32, 0.24)
		eyeDot.Position = UDim2.fromScale(0.5, 0.48)
		eyeDot.AnchorPoint = Vector2.new(0.5, 0.5)
		eyeDot.BackgroundColor3 = fill
		eyeDot.BorderSizePixel = 0
		eyeDot.ZIndex = 7
		eyeDot.Parent = glass
		Instance.new("UICorner", eyeDot).CornerRadius = UDim.new(1, 0)
	elseif kind == "Event" and nodeLabel == "Baú Trancado" then
		-- Locked treasure chest ink emblem with golden padlock
		local chestBox = Instance.new("Frame")
		chestBox.Size = UDim2.fromScale(0.68, 0.42)
		chestBox.Position = UDim2.fromScale(0.5, 0.62)
		chestBox.AnchorPoint = Vector2.new(0.5, 0.5)
		chestBox.BackgroundColor3 = fill
		chestBox.BorderSizePixel = 0
		chestBox.ZIndex = 5
		chestBox.Parent = btn
		Instance.new("UICorner", chestBox).CornerRadius = UDim.new(0.12, 0)

		local chestLid = Instance.new("Frame")
		chestLid.Size = UDim2.fromScale(0.72, 0.24)
		chestLid.Position = UDim2.fromScale(0.5, 0.36)
		chestLid.AnchorPoint = Vector2.new(0.5, 0.5)
		chestLid.BackgroundColor3 = fill
		chestLid.BorderSizePixel = 0
		chestLid.ZIndex = 5
		chestLid.Parent = btn
		Instance.new("UICorner", chestLid).CornerRadius = UDim.new(0.35, 0)

		local lidSeam = Instance.new("Frame")
		lidSeam.Size = UDim2.fromScale(0.72, 0.06)
		lidSeam.Position = UDim2.fromScale(0.5, 0.45)
		lidSeam.AnchorPoint = Vector2.new(0.5, 0.5)
		lidSeam.BackgroundColor3 = Color3.fromRGB(224, 184, 56)
		lidSeam.BorderSizePixel = 0
		lidSeam.ZIndex = 6
		lidSeam.Parent = btn

		local padlock = Instance.new("Frame")
		padlock.Size = UDim2.fromScale(0.24, 0.26)
		padlock.Position = UDim2.fromScale(0.5, 0.58)
		padlock.AnchorPoint = Vector2.new(0.5, 0.5)
		padlock.BackgroundColor3 = Color3.fromRGB(238, 194, 52)
		padlock.BorderSizePixel = 0
		padlock.ZIndex = 7
		padlock.Parent = btn
		Instance.new("UICorner", padlock).CornerRadius = UDim.new(0.2, 0)

		local keyDot = Instance.new("Frame")
		keyDot.Size = UDim2.fromScale(0.36, 0.42)
		keyDot.Position = UDim2.fromScale(0.5, 0.55)
		keyDot.AnchorPoint = Vector2.new(0.5, 0.5)
		keyDot.BackgroundColor3 = fill
		keyDot.BorderSizePixel = 0
		keyDot.ZIndex = 8
		keyDot.Parent = padlock
	elseif kind == "Event" and nodeLabel == "Pedágio do Mineiro" then
		-- Skull wearing wide-brimmed miner hat + pistol barrel below
		local hatBrim = Instance.new("Frame")
		hatBrim.Size = UDim2.fromScale(0.74, 0.12)
		hatBrim.Position = UDim2.fromScale(0.5, 0.30)
		hatBrim.AnchorPoint = Vector2.new(0.5, 0.5)
		hatBrim.BackgroundColor3 = fill
		hatBrim.BorderSizePixel = 0
		hatBrim.ZIndex = 7
		hatBrim.Parent = btn
		Instance.new("UICorner", hatBrim).CornerRadius = UDim.new(1, 0)

		local hatCrown = Instance.new("Frame")
		hatCrown.Size = UDim2.fromScale(0.42, 0.20)
		hatCrown.Position = UDim2.fromScale(0.5, 0.20)
		hatCrown.AnchorPoint = Vector2.new(0.5, 0.5)
		hatCrown.BackgroundColor3 = fill
		hatCrown.BorderSizePixel = 0
		hatCrown.ZIndex = 6
		hatCrown.Parent = btn
		Instance.new("UICorner", hatCrown).CornerRadius = UDim.new(0.2, 0)

		local skull = Instance.new("Frame")
		skull.Size = UDim2.fromScale(0.44, 0.38)
		skull.Position = UDim2.fromScale(0.5, 0.50)
		skull.AnchorPoint = Vector2.new(0.5, 0.5)
		skull.BackgroundColor3 = fill
		skull.BorderSizePixel = 0
		skull.ZIndex = 5
		skull.Parent = btn
		Instance.new("UICorner", skull).CornerRadius = UDim.new(0.4, 0)

		for _, ex in { 0.32, 0.68 } do
			local rEye = Instance.new("Frame")
			rEye.Size = UDim2.fromScale(0.22, 0.22)
			rEye.Position = UDim2.fromScale(ex, 0.48)
			rEye.AnchorPoint = Vector2.new(0.5, 0.5)
			rEye.BackgroundColor3 = Color3.fromRGB(238, 36, 44)
			rEye.BorderSizePixel = 0
			rEye.ZIndex = 8
			rEye.Parent = skull
			Instance.new("UICorner", rEye).CornerRadius = UDim.new(1, 0)
		end

		local gunBarrel = Instance.new("Frame")
		gunBarrel.Size = UDim2.fromScale(0.50, 0.12)
		gunBarrel.Position = UDim2.fromScale(0.52, 0.78)
		gunBarrel.AnchorPoint = Vector2.new(0.5, 0.5)
		gunBarrel.Rotation = -14
		gunBarrel.BackgroundColor3 = fill
		gunBarrel.BorderSizePixel = 0
		gunBarrel.ZIndex = 6
		gunBarrel.Parent = btn

		local gunGrip = Instance.new("Frame")
		gunGrip.Size = UDim2.fromScale(0.14, 0.22)
		gunGrip.Position = UDim2.fromScale(0.32, 0.84)
		gunGrip.AnchorPoint = Vector2.new(0.5, 0.5)
		gunGrip.Rotation = 16
		gunGrip.BackgroundColor3 = fill
		gunGrip.BorderSizePixel = 0
		gunGrip.ZIndex = 6
		gunGrip.Parent = btn
	elseif kind == "Event" and nodeLabel == "Escolha 3 Cartas" then
		-- Two crisp overlapping cards icon
		local backCard = Instance.new("Frame")
		backCard.Size = UDim2.fromScale(0.46, 0.64)
		backCard.Position = UDim2.fromScale(0.60, 0.46)
		backCard.AnchorPoint = Vector2.new(0.5, 0.5)
		backCard.Rotation = 12
		backCard.BackgroundColor3 = fill
		backCard.BorderSizePixel = 0
		backCard.ZIndex = 5
		backCard.Parent = btn
		Instance.new("UICorner", backCard).CornerRadius = UDim.new(0, 4)

		local frontCard = Instance.new("Frame")
		frontCard.Size = UDim2.fromScale(0.46, 0.64)
		frontCard.Position = UDim2.fromScale(0.38, 0.56)
		frontCard.AnchorPoint = Vector2.new(0.5, 0.5)
		frontCard.Rotation = -8
		frontCard.BackgroundColor3 = PARCHMENT_BG
		frontCard.BorderSizePixel = 0
		frontCard.ZIndex = 6
		frontCard.Parent = btn
		Instance.new("UICorner", frontCard).CornerRadius = UDim.new(0, 4)
		local fStroke = Instance.new("UIStroke")
		fStroke.Color = fill
		fStroke.Thickness = 2.4
		fStroke.Parent = frontCard

		local innerMark = Instance.new("Frame")
		innerMark.Size = UDim2.fromScale(0.44, 0.42)
		innerMark.Position = UDim2.fromScale(0.5, 0.48)
		innerMark.AnchorPoint = Vector2.new(0.5, 0.5)
		innerMark.BackgroundColor3 = fill
		innerMark.BorderSizePixel = 0
		innerMark.ZIndex = 7
		innerMark.Parent = frontCard
		Instance.new("UICorner", innerMark).CornerRadius = UDim.new(0, 2)
	elseif kind == "Event" and nodeLabel == "Evento de Sangue" then
		-- Card silhouette containing a crimson blood droplet
		local cFrame = Instance.new("Frame")
		cFrame.Size = UDim2.fromScale(0.52, 0.72)
		cFrame.Position = UDim2.fromScale(0.5, 0.52)
		cFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		cFrame.BackgroundColor3 = PARCHMENT_BG
		cFrame.BorderSizePixel = 0
		cFrame.ZIndex = 5
		cFrame.Parent = btn
		Instance.new("UICorner", cFrame).CornerRadius = UDim.new(0, 4)
		local cStroke = Instance.new("UIStroke")
		cStroke.Color = fill
		cStroke.Thickness = 2.5
		cStroke.Parent = cFrame

		local dropBase = Instance.new("Frame")
		dropBase.Size = UDim2.fromScale(0.46, 0.36)
		dropBase.Position = UDim2.fromScale(0.5, 0.60)
		dropBase.AnchorPoint = Vector2.new(0.5, 0.5)
		dropBase.BackgroundColor3 = Color3.fromRGB(168, 22, 26)
		dropBase.BorderSizePixel = 0
		dropBase.ZIndex = 6
		dropBase.Parent = cFrame
		Instance.new("UICorner", dropBase).CornerRadius = UDim.new(1, 0)

		local dropTip = Instance.new("Frame")
		dropTip.Size = UDim2.fromScale(0.32, 0.28)
		dropTip.Position = UDim2.fromScale(0.5, 0.42)
		dropTip.AnchorPoint = Vector2.new(0.5, 0.5)
		dropTip.Rotation = 45
		dropTip.BackgroundColor3 = Color3.fromRGB(168, 22, 26)
		dropTip.BorderSizePixel = 0
		dropTip.ZIndex = 6
		dropTip.Parent = cFrame
	elseif kind == "Event" and nodeLabel == "Caverna Mágica" then
		-- Dark stone cave arch with 2 glowing neon blue eyes inside
		local rockOuter = Instance.new("Frame")
		rockOuter.Size = UDim2.fromScale(0.84, 0.68)
		rockOuter.Position = UDim2.fromScale(0.5, 0.56)
		rockOuter.AnchorPoint = Vector2.new(0.5, 0.5)
		rockOuter.BackgroundColor3 = Color3.fromRGB(48, 44, 42)
		rockOuter.BorderSizePixel = 0
		rockOuter.ZIndex = 5
		rockOuter.Parent = btn
		Instance.new("UICorner", rockOuter).CornerRadius = UDim.new(0.45, 0)
		local rStroke = Instance.new("UIStroke")
		rStroke.Color = fill
		rStroke.Thickness = 2
		rStroke.Parent = rockOuter

		local caveMouth = Instance.new("Frame")
		caveMouth.Size = UDim2.fromScale(0.72, 0.72)
		caveMouth.Position = UDim2.fromScale(0.5, 0.60)
		caveMouth.AnchorPoint = Vector2.new(0.5, 0.5)
		caveMouth.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
		caveMouth.BorderSizePixel = 0
		caveMouth.ZIndex = 6
		caveMouth.Parent = rockOuter
		Instance.new("UICorner", caveMouth).CornerRadius = UDim.new(0.5, 0)

		for _, ex in { 0.34, 0.66 } do
			local blueEye = Instance.new("Frame")
			blueEye.Size = UDim2.fromScale(0.24, 0.22)
			blueEye.Position = UDim2.fromScale(ex, 0.48)
			blueEye.AnchorPoint = Vector2.new(0.5, 0.5)
			blueEye.BackgroundColor3 = Color3.fromRGB(72, 208, 255)
			blueEye.BorderSizePixel = 0
			blueEye.ZIndex = 7
			blueEye.Parent = caveMouth
			Instance.new("UICorner", blueEye).CornerRadius = UDim.new(1, 0)
		end
	elseif kind == "Event" and nodeLabel == "Fusão" then
		-- Twin stitched masks fused down the middle with glowing golden stitch seam (Mycologists icon!)
		local leftMask = Instance.new("Frame")
		leftMask.Size = UDim2.fromScale(0.36, 0.54)
		leftMask.Position = UDim2.fromScale(0.35, 0.50)
		leftMask.AnchorPoint = Vector2.new(0.5, 0.5)
		leftMask.Rotation = -8
		leftMask.BackgroundColor3 = fill
		leftMask.BorderSizePixel = 0
		leftMask.ZIndex = 5
		leftMask.Parent = btn
		Instance.new("UICorner", leftMask).CornerRadius = UDim.new(0.45, 0)

		local rightMask = Instance.new("Frame")
		rightMask.Size = UDim2.fromScale(0.36, 0.54)
		rightMask.Position = UDim2.fromScale(0.65, 0.52)
		rightMask.AnchorPoint = Vector2.new(0.5, 0.5)
		rightMask.Rotation = 8
		rightMask.BackgroundColor3 = fill
		rightMask.BorderSizePixel = 0
		rightMask.ZIndex = 5
		rightMask.Parent = btn
		Instance.new("UICorner", rightMask).CornerRadius = UDim.new(0.45, 0)

		for _, eyePos in { { 0.34, 0.44 }, { 0.66, 0.46 } } do
			local eye = Instance.new("Frame")
			eye.Size = UDim2.fromScale(0.13, 0.14)
			eye.Position = UDim2.fromScale(eyePos[1], eyePos[2])
			eye.AnchorPoint = Vector2.new(0.5, 0.5)
			eye.BackgroundColor3 = PARCHMENT_BG
			eye.BorderSizePixel = 0
			eye.ZIndex = 6
			eye.Parent = btn
			Instance.new("UICorner", eye).CornerRadius = UDim.new(1, 0)
		end

		local seam = Instance.new("Frame")
		seam.Size = UDim2.fromScale(0.08, 0.66)
		seam.Position = UDim2.fromScale(0.50, 0.51)
		seam.AnchorPoint = Vector2.new(0.5, 0.5)
		seam.BackgroundColor3 = Color3.fromRGB(246, 174, 52)
		seam.BorderSizePixel = 0
		seam.ZIndex = 7
		seam.Parent = btn

		for _, sy in { 0.34, 0.50, 0.66 } do
			local stitch = Instance.new("Frame")
			stitch.Size = UDim2.fromScale(0.24, 0.06)
			stitch.Position = UDim2.fromScale(0.50, sy)
			stitch.AnchorPoint = Vector2.new(0.5, 0.5)
			stitch.BackgroundColor3 = Color3.fromRGB(246, 174, 52)
			stitch.BorderSizePixel = 0
			stitch.ZIndex = 8
			stitch.Parent = btn
		end
	elseif kind == "Event" and nodeLabel == "Romeu e Julieta" then
		-- Red-to-wine alternating outer heart with floating black inner heart at center
		local heartGrad = Instance.new("UIGradient")
		heartGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(224, 24, 58)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(168, 16, 44)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(98, 8, 28)),
		})
		heartGrad.Rotation = 45

		local outerL = Instance.new("Frame")
		outerL.Size = UDim2.fromScale(0.42, 0.42)
		outerL.Position = UDim2.fromScale(0.35, 0.37)
		outerL.AnchorPoint = Vector2.new(0.5, 0.5)
		outerL.BackgroundColor3 = Color3.new(1, 1, 1)
		outerL.BorderSizePixel = 0
		outerL.ZIndex = 5
		outerL.Parent = btn
		Instance.new("UICorner", outerL).CornerRadius = UDim.new(1, 0)
		heartGrad:Clone().Parent = outerL

		local outerR = Instance.new("Frame")
		outerR.Size = UDim2.fromScale(0.42, 0.42)
		outerR.Position = UDim2.fromScale(0.65, 0.37)
		outerR.AnchorPoint = Vector2.new(0.5, 0.5)
		outerR.BackgroundColor3 = Color3.new(1, 1, 1)
		outerR.BorderSizePixel = 0
		outerR.ZIndex = 5
		outerR.Parent = btn
		Instance.new("UICorner", outerR).CornerRadius = UDim.new(1, 0)
		heartGrad:Clone().Parent = outerR

		local outerTip = Instance.new("Frame")
		outerTip.Size = UDim2.fromScale(0.48, 0.48)
		outerTip.Position = UDim2.fromScale(0.50, 0.54)
		outerTip.AnchorPoint = Vector2.new(0.5, 0.5)
		outerTip.Rotation = 45
		outerTip.BackgroundColor3 = Color3.new(1, 1, 1)
		outerTip.BorderSizePixel = 0
		outerTip.ZIndex = 5
		outerTip.Parent = btn
		heartGrad.Parent = outerTip

		local innerParts: { { frame: Frame, baseY: number } } = {}
		local blackInk = Color3.fromRGB(12, 8, 12)

		local inL = Instance.new("Frame")
		inL.Size = UDim2.fromScale(0.18, 0.18)
		inL.Position = UDim2.fromScale(0.435, 0.44)
		inL.AnchorPoint = Vector2.new(0.5, 0.5)
		inL.BackgroundColor3 = blackInk
		inL.BorderSizePixel = 0
		inL.ZIndex = 7
		inL.Parent = btn
		Instance.new("UICorner", inL).CornerRadius = UDim.new(1, 0)
		table.insert(innerParts, { frame = inL, baseY = 0.44 })

		local inR = Instance.new("Frame")
		inR.Size = UDim2.fromScale(0.18, 0.18)
		inR.Position = UDim2.fromScale(0.565, 0.44)
		inR.AnchorPoint = Vector2.new(0.5, 0.5)
		inR.BackgroundColor3 = blackInk
		inR.BorderSizePixel = 0
		inR.ZIndex = 7
		inR.Parent = btn
		Instance.new("UICorner", inR).CornerRadius = UDim.new(1, 0)
		table.insert(innerParts, { frame = inR, baseY = 0.44 })

		local inTip = Instance.new("Frame")
		inTip.Size = UDim2.fromScale(0.21, 0.21)
		inTip.Position = UDim2.fromScale(0.50, 0.51)
		inTip.AnchorPoint = Vector2.new(0.5, 0.5)
		inTip.Rotation = 45
		inTip.BackgroundColor3 = blackInk
		inTip.BorderSizePixel = 0
		inTip.ZIndex = 7
		inTip.Parent = btn
		table.insert(innerParts, { frame = inTip, baseY = 0.51 })

		table.insert(_heartNodeFx, {
			grad = heartGrad,
			innerParts = innerParts,
			phase = math.random() * 6.28,
		})
	elseif kind == "Event" and nodeLabel == "Ciúme" then
		-- Sculpted magenta crown node icon with golden centerpiece jewel
		local crownCol = Color3.fromRGB(218, 44, 152)
		local crownBand = Instance.new("Frame")
		crownBand.Size = UDim2.fromScale(0.76, 0.22)
		crownBand.Position = UDim2.fromScale(0.50, 0.68)
		crownBand.AnchorPoint = Vector2.new(0.5, 0.5)
		crownBand.BackgroundColor3 = crownCol
		crownBand.BorderSizePixel = 0
		crownBand.ZIndex = 5
		crownBand.Parent = btn
		Instance.new("UICorner", crownBand).CornerRadius = UDim.new(0.25, 0)
		local cStroke = Instance.new("UIStroke")
		cStroke.Color = fill
		cStroke.Thickness = 2
		cStroke.Parent = crownBand

		for _, sSpec in { { x = 0.22, y = 0.42, rot = -14, h = 0.38 }, { x = 0.50, y = 0.36, rot = 0, h = 0.48 }, { x = 0.78, y = 0.42, rot = 14, h = 0.38 } } do
			local spire = Instance.new("Frame")
			spire.Size = UDim2.fromScale(0.18, sSpec.h)
			spire.Position = UDim2.fromScale(sSpec.x, sSpec.y)
			spire.AnchorPoint = Vector2.new(0.5, 0.5)
			spire.Rotation = sSpec.rot
			spire.BackgroundColor3 = crownCol
			spire.BorderSizePixel = 0
			spire.ZIndex = 5
			spire.Parent = btn
			Instance.new("UICorner", spire).CornerRadius = UDim.new(0.35, 0)
		end

		local jewel = Instance.new("Frame")
		jewel.Size = UDim2.fromScale(0.18, 0.18)
		jewel.Position = UDim2.fromScale(0.50, 0.68)
		jewel.AnchorPoint = Vector2.new(0.5, 0.5)
		jewel.Rotation = 45
		jewel.BackgroundColor3 = Color3.fromRGB(255, 224, 58)
		jewel.BorderSizePixel = 0
		jewel.ZIndex = 7
		jewel.Parent = btn
	elseif kind == "Event" and nodeLabel == "Mandíbula Trituradora" then
		-- Crushing jagged Bone Jaws / Fangs
		local upperJaw = Instance.new("Frame")
		upperJaw.Size = UDim2.fromScale(0.76, 0.20)
		upperJaw.Position = UDim2.fromScale(0.50, 0.28)
		upperJaw.AnchorPoint = Vector2.new(0.5, 0.5)
		upperJaw.BackgroundColor3 = fill
		upperJaw.BorderSizePixel = 0
		upperJaw.ZIndex = 5
		upperJaw.Parent = btn
		Instance.new("UICorner", upperJaw).CornerRadius = UDim.new(0.3, 0)

		local lowerJaw = Instance.new("Frame")
		lowerJaw.Size = UDim2.fromScale(0.76, 0.20)
		lowerJaw.Position = UDim2.fromScale(0.50, 0.74)
		lowerJaw.AnchorPoint = Vector2.new(0.5, 0.5)
		lowerJaw.BackgroundColor3 = fill
		lowerJaw.BorderSizePixel = 0
		lowerJaw.ZIndex = 5
		lowerJaw.Parent = btn
		Instance.new("UICorner", lowerJaw).CornerRadius = UDim.new(0.3, 0)

		for _, fx in { 0.26, 0.42, 0.58, 0.74 } do
			local topFang = Instance.new("Frame")
			topFang.Size = UDim2.fromScale(0.11, 0.16)
			topFang.Position = UDim2.fromScale(fx, 0.41)
			topFang.AnchorPoint = Vector2.new(0.5, 0.5)
			topFang.Rotation = 45
			topFang.BackgroundColor3 = Color3.fromRGB(238, 224, 194)
			topFang.BorderSizePixel = 0
			topFang.ZIndex = 7
			topFang.Parent = btn

			local botFang = Instance.new("Frame")
			botFang.Size = UDim2.fromScale(0.11, 0.16)
			botFang.Position = UDim2.fromScale(fx + 0.04, 0.61)
			botFang.AnchorPoint = Vector2.new(0.5, 0.5)
			botFang.Rotation = 45
			botFang.BackgroundColor3 = Color3.fromRGB(238, 224, 194)
			botFang.BorderSizePixel = 0
			botFang.ZIndex = 7
			botFang.Parent = btn
		end
	elseif kind == "Event" and (nodeLabel == "Altar de Sacrifício" or nodeLabel == "Altar do Sacrifício") then
		-- Ritual Dagger poised above stone sacrifice slab
		local slab = Instance.new("Frame")
		slab.Size = UDim2.fromScale(0.74, 0.26)
		slab.Position = UDim2.fromScale(0.50, 0.74)
		slab.AnchorPoint = Vector2.new(0.5, 0.5)
		slab.BackgroundColor3 = fill
		slab.BorderSizePixel = 0
		slab.ZIndex = 5
		slab.Parent = btn
		Instance.new("UICorner", slab).CornerRadius = UDim.new(0.2, 0)

		local hilt = Instance.new("Frame")
		hilt.Size = UDim2.fromScale(0.12, 0.22)
		hilt.Position = UDim2.fromScale(0.50, 0.20)
		hilt.AnchorPoint = Vector2.new(0.5, 0.5)
		hilt.BackgroundColor3 = fill
		hilt.BorderSizePixel = 0
		hilt.ZIndex = 6
		hilt.Parent = btn

		local guard = Instance.new("Frame")
		guard.Size = UDim2.fromScale(0.36, 0.08)
		guard.Position = UDim2.fromScale(0.50, 0.32)
		guard.AnchorPoint = Vector2.new(0.5, 0.5)
		guard.BackgroundColor3 = fill
		guard.BorderSizePixel = 0
		guard.ZIndex = 6
		guard.Parent = btn

		local blade = Instance.new("Frame")
		blade.Size = UDim2.fromScale(0.14, 0.32)
		blade.Position = UDim2.fromScale(0.50, 0.49)
		blade.AnchorPoint = Vector2.new(0.5, 0.5)
		blade.BackgroundColor3 = Color3.fromRGB(168, 28, 32)
		blade.BorderSizePixel = 0
		blade.ZIndex = 7
		blade.Parent = btn
		Instance.new("UICorner", blade).CornerRadius = UDim.new(0.3, 0)
	elseif kind == "Event" and nodeLabel == "Marca Sombria" then
		-- Cursed dark diamond sigil glowing purple-crimson
		local stone = Instance.new("Frame")
		stone.Size = UDim2.fromScale(0.58, 0.58)
		stone.Position = UDim2.fromScale(0.50, 0.50)
		stone.AnchorPoint = Vector2.new(0.5, 0.5)
		stone.Rotation = 45
		stone.BackgroundColor3 = Color3.fromRGB(32, 14, 42)
		stone.BorderSizePixel = 0
		stone.ZIndex = 5
		stone.Parent = btn
		local sStroke = Instance.new("UIStroke")
		sStroke.Color = Color3.fromRGB(178, 52, 224)
		sStroke.Thickness = 2.4
		sStroke.Parent = stone

		local eyeRing = Instance.new("Frame")
		eyeRing.Size = UDim2.fromScale(0.52, 0.34)
		eyeRing.Position = UDim2.fromScale(0.50, 0.50)
		eyeRing.AnchorPoint = Vector2.new(0.5, 0.5)
		eyeRing.Rotation = -45
		eyeRing.BackgroundColor3 = Color3.fromRGB(224, 62, 92)
		eyeRing.BorderSizePixel = 0
		eyeRing.ZIndex = 6
		eyeRing.Parent = stone
		Instance.new("UICorner", eyeRing).CornerRadius = UDim.new(1, 0)

		local slit = Instance.new("Frame")
		slit.Size = UDim2.fromScale(0.24, 0.72)
		slit.Position = UDim2.fromScale(0.50, 0.50)
		slit.AnchorPoint = Vector2.new(0.5, 0.5)
		slit.BackgroundColor3 = fill
		slit.BorderSizePixel = 0
		slit.ZIndex = 7
		slit.Parent = eyeRing
	elseif kind == "Event" and nodeLabel == "Prova da Tumba" then
		-- Graveyard gravestone & cross silhouette with purple cursed gleam
		local stone = Instance.new("Frame")
		stone.Size = UDim2.fromScale(0.54, 0.62)
		stone.Position = UDim2.fromScale(0.50, 0.56)
		stone.AnchorPoint = Vector2.new(0.5, 0.5)
		stone.BackgroundColor3 = fill
		stone.BorderSizePixel = 0
		stone.ZIndex = 5
		stone.Parent = btn
		Instance.new("UICorner", stone).CornerRadius = UDim.new(0.45, 0)

		local crossV = Instance.new("Frame")
		crossV.Size = UDim2.fromScale(0.20, 0.62)
		crossV.Position = UDim2.fromScale(0.50, 0.50)
		crossV.AnchorPoint = Vector2.new(0.5, 0.5)
		crossV.BackgroundColor3 = Color3.fromRGB(168, 92, 232)
		crossV.BorderSizePixel = 0
		crossV.ZIndex = 6
		crossV.Parent = stone

		local crossH = Instance.new("Frame")
		crossH.Size = UDim2.fromScale(0.56, 0.16)
		crossH.Position = UDim2.fromScale(0.50, 0.38)
		crossH.AnchorPoint = Vector2.new(0.5, 0.5)
		crossH.BackgroundColor3 = Color3.fromRGB(168, 92, 232)
		crossH.BorderSizePixel = 0
		crossH.ZIndex = 6
		crossH.Parent = stone
	elseif kind == "Event" then
		-- Mystery [?] Card Stack silhouette (exact Image 2 card icon!)
		local backCard = Instance.new("Frame")
		backCard.Size = UDim2.fromScale(0.48, 0.66)
		backCard.Position = UDim2.fromScale(0.58, 0.52)
		backCard.AnchorPoint = Vector2.new(0.5, 0.5)
		backCard.Rotation = 16
		backCard.BackgroundColor3 = fill
		backCard.BorderSizePixel = 0
		backCard.ZIndex = 5
		backCard.Parent = btn
		Instance.new("UICorner", backCard).CornerRadius = UDim.new(0, 4)

		local frontCard = Instance.new("TextLabel")
		frontCard.Size = UDim2.fromScale(0.50, 0.68)
		frontCard.Position = UDim2.fromScale(0.45, 0.48)
		frontCard.AnchorPoint = Vector2.new(0.5, 0.5)
		frontCard.Rotation = -5
		frontCard.BackgroundColor3 = fill
		frontCard.BorderSizePixel = 0
		frontCard.Font = ThemeConfig.Fonts.Title
		frontCard.Text = "?"
		frontCard.TextColor3 = PARCHMENT_BG
		frontCard.TextScaled = true
		frontCard.ZIndex = 6
		frontCard.Parent = btn
		Instance.new("UICorner", frontCard).CornerRadius = UDim.new(0, 4)
		local fStroke = Instance.new("UIStroke")
		fStroke.Color = PARCHMENT_BG
		fStroke.Thickness = 2
		fStroke.Parent = frontCard
	elseif kind == "Shop" then
		-- Merchant Pack / Satchel silhouette (exact Image 2 backpack icon!)
		local pack = Instance.new("Frame")
		pack.Size = UDim2.fromScale(0.64, 0.60)
		pack.Position = UDim2.fromScale(0.5, 0.56)
		pack.AnchorPoint = Vector2.new(0.5, 0.5)
		pack.BackgroundColor3 = fill
		pack.BorderSizePixel = 0
		pack.ZIndex = 5
		pack.Parent = btn
		Instance.new("UICorner", pack).CornerRadius = UDim.new(0.3, 0)

		local flap = Instance.new("Frame")
		flap.Size = UDim2.fromScale(0.56, 0.24)
		flap.Position = UDim2.fromScale(0.5, 0.34)
		flap.AnchorPoint = Vector2.new(0.5, 0.5)
		flap.BackgroundColor3 = fill
		flap.BorderSizePixel = 0
		flap.ZIndex = 6
		flap.Parent = btn
		Instance.new("UICorner", flap).CornerRadius = UDim.new(0.5, 0)
		local fStroke = Instance.new("UIStroke")
		fStroke.Color = PARCHMENT_BG
		fStroke.Thickness = 1.8
		fStroke.Parent = flap

		local buckle = Instance.new("Frame")
		buckle.Size = UDim2.fromScale(0.11, 0.20)
		buckle.Position = UDim2.fromScale(0.5, 0.52)
		buckle.AnchorPoint = Vector2.new(0.5, 0.5)
		buckle.BackgroundColor3 = PARCHMENT_BG
		buckle.BorderSizePixel = 0
		buckle.ZIndex = 7
		buckle.Parent = btn
		Instance.new("UICorner", buckle).CornerRadius = UDim.new(1, 0)
	elseif kind == "Campfire" then
		-- Ink Campfire logs + flame silhouette
		for _, rot in { -22, 22 } do
			local log = Instance.new("Frame")
			log.Size = UDim2.fromScale(0.62, 0.13)
			log.Position = UDim2.fromScale(0.5, 0.72)
			log.AnchorPoint = Vector2.new(0.5, 0.5)
			log.Rotation = rot
			log.BackgroundColor3 = fill
			log.BorderSizePixel = 0
			log.ZIndex = 5
			log.Parent = btn
		end
		local flame = Instance.new("Frame")
		flame.Size = UDim2.fromScale(0.36, 0.48)
		flame.Position = UDim2.fromScale(0.5, 0.42)
		flame.AnchorPoint = Vector2.new(0.5, 0.5)
		flame.Rotation = 45
		flame.BackgroundColor3 = if isReachable then ThemeConfig.Colors.BloodCrimson else fill
		flame.BorderSizePixel = 0
		flame.ZIndex = 6
		flame.Parent = btn
		Instance.new("UICorner", flame).CornerRadius = UDim.new(0.25, 0)
	else
		-- Hand-inked Horned / Branched Boss Entity Emblem (inspired by Inscryption woodland boss mask, no emoji!)
		local cranium = Instance.new("Frame")
		cranium.Size = UDim2.fromScale(0.56, 0.60)
		cranium.Position = UDim2.fromScale(0.5, 0.56)
		cranium.AnchorPoint = Vector2.new(0.5, 0.5)
		cranium.BackgroundColor3 = fill
		cranium.BorderSizePixel = 0
		cranium.ZIndex = 5
		cranium.Parent = btn
		Instance.new("UICorner", cranium).CornerRadius = UDim.new(0.45, 0)

		for _, horn in { { x = 0.26, r = -28 }, { x = 0.74, r = 28 } } do
			local branch = Instance.new("Frame")
			branch.Size = UDim2.fromScale(0.14, 0.40)
			branch.Position = UDim2.fromScale(horn.x, 0.26)
			branch.AnchorPoint = Vector2.new(0.5, 0.5)
			branch.Rotation = horn.r
			branch.BackgroundColor3 = fill
			branch.BorderSizePixel = 0
			branch.ZIndex = 5
			branch.Parent = btn
			Instance.new("UICorner", branch).CornerRadius = UDim.new(0.4, 0)
		end

		for _, ex in { 0.39, 0.61 } do
			local eye = Instance.new("Frame")
			eye.Size = UDim2.fromScale(0.14, 0.16)
			eye.Position = UDim2.fromScale(ex, 0.52)
			eye.AnchorPoint = Vector2.new(0.5, 0.5)
			eye.BackgroundColor3 = PARCHMENT_BG
			eye.BorderSizePixel = 0
			eye.ZIndex = 6
			eye.Parent = btn
			Instance.new("UICorner", eye).CornerRadius = UDim.new(1, 0)
		end

		local maw = Instance.new("Frame")
		maw.Size = UDim2.fromScale(0.28, 0.11)
		maw.Position = UDim2.fromScale(0.50, 0.71)
		maw.AnchorPoint = Vector2.new(0.5, 0.5)
		maw.BackgroundColor3 = PARCHMENT_BG
		maw.BorderSizePixel = 0
		maw.ZIndex = 6
		maw.Parent = btn
		Instance.new("UICorner", maw).CornerRadius = UDim.new(0.5, 0)
	end

	if isReachable then
		local ring = Instance.new("Frame")
		ring.Size = UDim2.fromScale(1.08, 1.08)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.BackgroundTransparency = 1
		ring.ZIndex = 4
		ring.Parent = btn
		Instance.new("UICorner", ring).CornerRadius = UDim.new(1, 0)
		local rStroke = Instance.new("UIStroke")
		rStroke.Color = Color3.fromRGB(145, 32, 18)
		rStroke.Thickness = 2.5
		rStroke.Transparency = 0.2
		rStroke.Parent = ring
	end
end

local function ensurePlayerToken(parent: Frame): ImageLabel
	if _playerToken and _playerToken.Parent == parent then
		return _playerToken
	end

	local token = Instance.new("ImageLabel")
	token.Name = "PlayerAvatarToken"
	token.Size = UDim2.fromOffset(40, 40)
	token.AnchorPoint = Vector2.new(0.5, 0.5)
	token.BackgroundColor3 = INK_COLOR
	token.BorderSizePixel = 0
	token.ZIndex = 10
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
	if not _canvas or not _artLayer or not _titleLabel then
		return
	end

	_titleLabel.Text = map.title
	local isDesert = (map.sinId == "Gluttony")
	DesertSceneryController.SetActive(isDesert)
	if _parchment then
		_parchment.BackgroundColor3 = if isDesert then Color3.fromRGB(210, 172, 106) else PARCHMENT_BG
	end
	if _candlesBadge then
		local c = state.candles or 2
		local mc = state.maxCandles or c
		_candlesBadge.Text = `Velas: {string.rep("🕯", c)}{string.rep("✕", math.max(0, mc - c))}`
	end

	table.clear(_dashes)
	table.clear(_revealItems)
	table.clear(_ambushFlames)
	table.clear(_heartNodeFx)
	_artLayer:ClearAllChildren()
	for _, ch in _canvas:GetChildren() do
		if ch.Name ~= "PlayerAvatarToken" and ch.Name ~= "ArtLayer" then
			ch:Destroy()
		end
	end

	_canvasScaleY = math.max(1, 1 + (map.totalRows - 5) * 0.24)
	_canvas.Size = UDim2.fromScale(1, _canvasScaleY)
	_canvas.AnchorPoint = Vector2.new(0.5, 0)

	local currentNode = map.nodes[map.currentNodeId]
	local currentRow = if currentNode then currentNode.row else 1
	_canvas.Position = UDim2.fromScale(0.5, getCanvasTargetY(currentRow, map.totalRows, _canvasScaleY))
	local reachableSet: { [string]: boolean } = {}
	if currentNode then
		for _, nextId in currentNode.nextIds do
			reachableSet[nextId] = true
		end
	end

	local nodePositions: { Vector2 } = {}
	local segments: { { a: Vector2, b: Vector2 } } = {}

	for _, id in map.nodeOrder do
		local node = map.nodes[id]
		local p1UDim = getNodeScreenPos(node, map.totalRows)
		local p1Vec = Vector2.new(p1UDim.X.Scale, p1UDim.Y.Scale)
		table.insert(nodePositions, p1Vec)

		for _, nextId in node.nextIds do
			local nextNode = map.nodes[nextId]
			if nextNode then
				local p2UDim = getNodeScreenPos(nextNode, map.totalRows)
				local p2Vec = Vector2.new(p2UDim.X.Scale, p2UDim.Y.Scale)
				table.insert(segments, { a = p1Vec, b = p2Vec })
				local isActivePath = (node.id == map.currentNodeId and reachableSet[nextId] == true)
				drawDashedInkTrail(_canvas, p1UDim, p2UDim, isActivePath, node.row, nextNode.row)
			end
		end
	end
	updateTrailGeometry()

	-- Hand-drawn Terrain Ranges in margins across the taller map
	local isDesertMap = (map.sinId == "Gluttony")
	local rng = Random.new(map.mapIndex * 7919 + #map.nodeOrder * 271 + string.byte(map.sinId, 1) * 53)
	local mountainSpots = {
		{ x = if rng:NextNumber() < 0.5 then 0.16 else 0.84, y = 0.16 + rng:NextNumber() * 0.06, w = 0.28, h = 0.15 },
		{ x = 0.15 + rng:NextNumber() * 0.08, y = 0.36 + rng:NextNumber() * 0.06, w = 0.26, h = 0.14 },
		{ x = 0.78 + rng:NextNumber() * 0.07, y = 0.56 + rng:NextNumber() * 0.06, w = 0.26, h = 0.14 },
		{ x = 0.17 + rng:NextNumber() * 0.08, y = 0.74 + rng:NextNumber() * 0.06, w = 0.25, h = 0.13 },
		{ x = 0.78 + rng:NextNumber() * 0.07, y = 0.88 + rng:NextNumber() * 0.04, w = 0.24, h = 0.12 },
	}
	for _, ms in mountainSpots do
		if not isTooCloseToPath(Vector2.new(ms.x, ms.y), nodePositions, segments) then
			local rowVal = 1 + ((1 - ms.y) * (map.totalRows - 1))
			if isDesertMap then
				drawInkSandDune(_artLayer, ms.x, ms.y, ms.w, ms.h, rowVal)
			else
				drawInkMountain(_artLayer, ms.x, ms.y, ms.w, ms.h, rowVal)
			end
		end
	end

	-- Dense Hand-Drawn Ink Environment Props (Desert Cacti/Skulls in Gluttony vs Ink Pine Forest elsewhere)
	local gyCount = math.round(11 * _canvasScaleY)
	for gx = 1, 11 do
		for gy = 1, gyCount do
			local tx = 0.055 + ((gx - 1) / 10) * 0.89 + (rng:NextNumber() - 0.5) * 0.035
			local ty = 0.05 + ((gy - 1) / math.max(1, gyCount - 1)) * 0.90 + (rng:NextNumber() - 0.5) * (0.03 / _canvasScaleY)
			tx = math.clamp(tx, 0.05, 0.95)
			ty = math.clamp(ty, 0.04, 0.96)
			local pt = Vector2.new(tx, ty)

			-- Skip terrain ridge cores so props frame them cleanly
			local onMountain = false
			for _, ms in mountainSpots do
				if math.abs(tx - ms.x) < ms.w * 0.36 and math.abs(ty - ms.y) < (ms.h / _canvasScaleY) * 0.45 then
					onMountain = true
					break
				end
			end

			if not onMountain and not isTooCloseToPath(pt, nodePositions, segments) then
				local density = if isDesertMap then 0.52 else 0.78
				if rng:NextNumber() < density then
					local sc = 0.78 + rng:NextNumber() * 0.44
					local rowVal = 1 + ((1 - ty) * (map.totalRows - 1))
					if isDesertMap then
						drawInkDesertProp(_artLayer, tx, ty, sc, rowVal, rng:NextNumber() < 0.42)
					else
						drawInkPineTree(_artLayer, tx, ty, sc, rowVal)
					end
				end
			end
		end
	end

	-- Encounter Nodes
	_firstReachableBtn = nil
	for _, id in map.nodeOrder do
		local node = map.nodes[id]
		local isCurrent = (id == map.currentNodeId)
		local isReachable = reachableSet[id] == true

		local btn = Instance.new("TextButton")
		btn.Name = "Node_" .. id
		btn.Size = UDim2.new(0, 56, 0, 56)
		btn.Position = getNodeScreenPos(node, map.totalRows)
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.BackgroundTransparency = 1
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.Selectable = isReachable
		btn.ZIndex = 5
		btn.Parent = _canvas

		buildInkNodeArtwork(btn, node.kind, node.label, Color3.fromRGB(132, 32, 18), isCurrent, isReachable)
		registerRevealItem(btn, node.row)

		if isReachable then
			if not _firstReachableBtn then
				_firstReachableBtn = btn
			end
			local function focusNode()
				AudioController.PlaySFX("Hover", 1.05, 0.25)
				TweenService:Create(btn, TweenInfo.new(0.14), { Size = UDim2.new(0, 68, 0, 68) }):Play()
				if _nodePreviewLabel then
					_nodePreviewLabel.Text = `Destino: {node.label}`
				end
			end
			local function unfocusNode()
				TweenService:Create(btn, TweenInfo.new(0.14), { Size = UDim2.new(0, 56, 0, 56) }):Play()
			end
			btn.MouseEnter:Connect(focusNode)
			btn.SelectionGained:Connect(focusNode)
			btn.MouseLeave:Connect(unfocusNode)
			btn.SelectionLost:Connect(unfocusNode)
			btn.Activated:Connect(function()
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				local token = ensurePlayerToken(_canvas :: Frame)
				local destPos = getNodeScreenPos(node, map.totalRows)
				local moveTween = TweenService:Create(
					token,
					TweenInfo.new(0.62, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
					{ Position = destPos }
				)
				TweenService:Create(
					_canvas :: Frame,
					TweenInfo.new(0.62, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
					{ Position = UDim2.fromScale(0.5, getCanvasTargetY(node.row, map.totalRows, _canvasScaleY)) }
				):Play()
				applyRevealMask(node.row, true)
				moveTween:Play()
				moveTween.Completed:Wait()
				_lastNodeId = node.id
				_onSelectNode(node)
			end)
		end
	end

	applyRevealMask(currentRow, false)

	if _nodePreviewLabel then
		_nodePreviewLabel.Text = if _firstReachableBtn then "Escolha o próximo caminho" else ""
	end

	if currentNode then
		local token = ensurePlayerToken(_canvas)
		local targetPos = getNodeScreenPos(currentNode, map.totalRows)
		token.Position = targetPos
		token.ImageTransparency = 0
		_lastNodeId = currentNode.id
	end
end

function MapController.Init(callbacks: { onSelectNode: (MapNode) -> () })
	_onSelectNode = callbacks.onSelectNode

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensMapGui", 11, false)
	gui.Enabled = false

	-- Square/tall physical parchment frame matching Image 2's double-bordered map sheet!
	local outer = Instance.new("Frame")
	outer.Name = "MapOuterWoodBorder"
	outer.Size = UDim2.fromScale(0.92, 0.94)
	outer.Position = UDim2.fromScale(0.5, 0.5)
	outer.AnchorPoint = Vector2.new(0.5, 0.5)
	outer.BackgroundColor3 = PARCHMENT_BORDER_OUTER
	outer.BorderSizePixel = 0
	outer.ClipsDescendants = true
	outer.Parent = gui
	_outerFrame = outer

	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1.02
	aspect.Parent = outer

	local parchment = Instance.new("Frame")
	parchment.Name = "MapParchment"
	parchment.Size = UDim2.new(1, -18, 1, -18)
	parchment.Position = UDim2.fromScale(0.5, 0.5)
	parchment.AnchorPoint = Vector2.new(0.5, 0.5)
	parchment.BackgroundColor3 = PARCHMENT_BG
	parchment.BorderSizePixel = 0
	parchment.Parent = outer
	GamepadController.EnsureGroup(parchment)
	_parchment = parchment

	-- Inner fine black ink rule (double border like Image 2)
	local innerRule = Instance.new("Frame")
	innerRule.Name = "InnerInkBorder"
	innerRule.Size = UDim2.new(1, -22, 1, -22)
	innerRule.Position = UDim2.fromScale(0.5, 0.5)
	innerRule.AnchorPoint = Vector2.new(0.5, 0.5)
	innerRule.BackgroundTransparency = 1
	innerRule.ClipsDescendants = true
	innerRule.ZIndex = 2
	innerRule.Parent = parchment
	local ruleStroke = Instance.new("UIStroke")
	ruleStroke.Color = INK_COLOR
	ruleStroke.Thickness = 2.2
	ruleStroke.Parent = innerRule

	-- Subtle paper fold crease lines (4x4 folded parchment grid like Image 2!)
	for g = 1, 3 do
		local frac = g * 0.25
		local vLine = Instance.new("Frame")
		vLine.Size = UDim2.new(0, 2, 1, 0)
		vLine.Position = UDim2.fromScale(frac, 0.5)
		vLine.AnchorPoint = Vector2.new(0.5, 0.5)
		vLine.BackgroundColor3 = CREASE_COLOR
		vLine.BackgroundTransparency = 0.62
		vLine.BorderSizePixel = 0
		vLine.ZIndex = 1
		vLine.Parent = innerRule

		local hLine = Instance.new("Frame")
		hLine.Size = UDim2.new(1, 0, 0, 2)
		hLine.Position = UDim2.fromScale(0.5, frac)
		hLine.AnchorPoint = Vector2.new(0.5, 0.5)
		hLine.BackgroundColor3 = CREASE_COLOR
		hLine.BackgroundTransparency = 0.62
		hLine.BorderSizePixel = 0
		hLine.ZIndex = 1
		hLine.Parent = innerRule
	end

	-- Subtle ink stamp header & candle badge tucked into top corners so center forest/trail stays pure like Image 2
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.42, 0, 0, 22)
	title.Position = UDim2.new(0.03, 0, 0.02, 0)
	title.BackgroundTransparency = 1
	title.Font = ThemeConfig.Fonts.Title
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = INK_COLOR
	title.TextTransparency = 0.15
	title.TextScaled = true
	title.ZIndex = 8
	title.Parent = innerRule
	_titleLabel = title

	local candles = Instance.new("TextLabel")
	candles.Name = "MapCandlesBadge"
	candles.Size = UDim2.new(0.26, 0, 0, 22)
	candles.Position = UDim2.new(0.97, 0, 0.02, 0)
	candles.AnchorPoint = Vector2.new(1, 0)
	candles.BackgroundTransparency = 1
	candles.Font = ThemeConfig.Fonts.Title
	candles.TextXAlignment = Enum.TextXAlignment.Right
	candles.TextColor3 = INK_COLOR
	candles.TextScaled = true
	candles.Text = "Velas: 🕯🕯"
	candles.ZIndex = 8
	candles.Parent = innerRule
	_candlesBadge = candles

	local previewLbl = Instance.new("TextLabel")
	previewLbl.Name = "NodePreviewLabel"
	previewLbl.Size = UDim2.new(0.62, 0, 0, 22)
	previewLbl.Position = UDim2.new(0.5, 0, 0.985, 0)
	previewLbl.AnchorPoint = Vector2.new(0.5, 1)
	previewLbl.BackgroundColor3 = PARCHMENT_BG
	previewLbl.BackgroundTransparency = 0.2
	previewLbl.Font = ThemeConfig.Fonts.Title
	previewLbl.TextColor3 = Color3.fromRGB(92, 18, 14)
	previewLbl.TextScaled = true
	previewLbl.Text = "Escolha o próximo caminho"
	previewLbl.ZIndex = 9
	previewLbl.Parent = innerRule
	_nodePreviewLabel = previewLbl

	local canvas = Instance.new("Frame")
	canvas.Name = "MapCanvas"
	canvas.Size = UDim2.fromScale(1, 1)
	canvas.Position = UDim2.fromScale(0.5, 0.5)
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	canvas.BackgroundTransparency = 1
	canvas.ZIndex = 3
	canvas.Parent = innerRule
	_canvas = canvas
	canvas:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateTrailGeometry)

	local artLayer = Instance.new("Frame")
	artLayer.Name = "ArtLayer"
	artLayer.Size = UDim2.fromScale(1, 1)
	artLayer.BackgroundTransparency = 1
	artLayer.ZIndex = 2
	artLayer.Parent = canvas
	_artLayer = artLayer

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

	local deckHint = Instance.new("TextLabel")
	deckHint.Name = "MapDeckHint"
	deckHint.Size = UDim2.new(0.32, 0, 0, 22)
	deckHint.Position = UDim2.new(0.02, 0, 0.975, 0)
	deckHint.AnchorPoint = Vector2.new(0, 1)
	deckHint.BackgroundColor3 = Color3.fromRGB(14, 10, 8)
	deckHint.BackgroundTransparency = 0.25
	deckHint.Font = ThemeConfig.Fonts.Mono
	deckHint.Text = "[W] Ver Baralho Completo"
	deckHint.TextColor3 = ThemeConfig.Colors.CandleAmber
	deckHint.TextScaled = true
	deckHint.ZIndex = 12
	deckHint.Parent = gui
	Instance.new("UICorner", deckHint).CornerRadius = UDim.new(0, 4)

	local deckOverlay = Instance.new("Frame")
	deckOverlay.Name = "MapDeckViewOverlay"
	deckOverlay.Size = UDim2.fromScale(1, 1)
	deckOverlay.BackgroundColor3 = Color3.new(1, 1, 1)
	deckOverlay.BackgroundTransparency = 1
	deckOverlay.BorderSizePixel = 0
	deckOverlay.Visible = false
	deckOverlay.Active = true
	deckOverlay.ZIndex = 30
	deckOverlay.Parent = gui
	_deckOverlay = deckOverlay

	local deckGrad = Instance.new("UIGradient")
	deckGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(4, 3, 5)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(16, 7, 4)),
		ColorSequenceKeypoint.new(0.85, Color3.fromRGB(46, 17, 4)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 3, 3)),
	})
	deckGrad.Rotation = 90
	deckGrad.Parent = deckOverlay

	local function closeDeckView()
		if _deckClosing or not _deckVisible then
			return
		end
		_deckClosing = true
		for idx, df in _deckFloatCards do
			if df.cvRoot.Parent then
				local d = math.min(0.18, idx * 0.015)
				task.delay(d, function()
					if df.cvRoot.Parent then
						TweenService:Create(df.cvRoot, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
							Position = UDim2.new(0.5, 0, 1.55, 0),
						}):Play()
					end
					if df.scale.Parent then
						TweenService:Create(df.scale, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
							Scale = 0.65,
						}):Play()
					end
				end)
			end
		end
		TweenService:Create(deckOverlay, TweenInfo.new(0.34, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		}):Play()
		task.delay(0.36, function()
			_deckVisible = false
			_deckClosing = false
			table.clear(_deckFloatCards)
			deckOverlay.Visible = false
			if _canvas then
				GamepadController.FocusFirst(_canvas, _firstReachableBtn)
			end
		end)
	end

	local function populateDeckOverlay()
		table.clear(_deckFloatCards)
		for _, ch in deckOverlay:GetChildren() do
			if not ch:IsA("UIGradient") then
				ch:Destroy()
			end
		end
		_deckClosing = false
		deckOverlay.BackgroundTransparency = 1
		deckOverlay.Visible = true
		TweenService:Create(deckOverlay, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 0.08,
		}):Play()

		local titleDeck = Instance.new("TextLabel")
		titleDeck.Size = UDim2.new(0.7, 0, 0, 30)
		titleDeck.Position = UDim2.new(0.5, 0, 0.04, 0)
		titleDeck.AnchorPoint = Vector2.new(0.5, 0)
		titleDeck.BackgroundTransparency = 1
		titleDeck.Font = ThemeConfig.Fonts.Title
		titleDeck.Text = "SEU BARALHO ATUAL  •  [W / S] FECHAR"
		titleDeck.TextColor3 = ThemeConfig.Colors.CandleAmber
		titleDeck.TextScaled = true
		titleDeck.ZIndex = 32
		titleDeck.Parent = deckOverlay

		local closeBtn = UIStyleUtil.CreateActionButton(deckOverlay, "FECHAR [W]", UDim2.fromOffset(150, 36), UDim2.new(0.92, 0, 0.055, 0), {
			onClick = function()
				AudioController.PlaySFX("CardSelect", 1.05, 0.35)
				closeDeckView()
			end,
		})
		closeBtn.AnchorPoint = Vector2.new(0.5, 0.5)
		closeBtn.ZIndex = 35

		local getDeckFn = RemoteRegistry.GetFunction("GetDeckState")
		local deckState = getDeckFn:InvokeServer()
		local cards: { CardInstance } = if deckState and deckState.cards then deckState.cards else {}

		local total = #cards
		local row1Count = math.ceil(total / 2)
		local row1Cards: { CardInstance } = {}
		local row2Cards: { CardInstance } = {}
		for i, c in cards do
			if i <= row1Count then
				table.insert(row1Cards, c)
			else
				table.insert(row2Cards, c)
			end
		end

		local cardStaggerIdx = 0
		local function buildFannedRow(rowCards: { CardInstance }, yScale: number, baseZ: number)
			if #rowCards == 0 then
				return
			end
			local row = Instance.new("Frame")
			row.Size = UDim2.new(0.92, 0, 0, 238)
			row.Position = UDim2.fromScale(0.5, yScale)
			row.AnchorPoint = Vector2.new(0.5, 0.5)
			row.BackgroundTransparency = 1
			row.ZIndex = baseZ
			row.Parent = deckOverlay

			local count = #rowCards
			local overlapPad = if count <= 6
				then 12
				elseif count <= 10
				then -46
				elseif count <= 15
				then -82
				else -104

			local layout = Instance.new("UIListLayout")
			layout.FillDirection = Enum.FillDirection.Horizontal
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
			layout.VerticalAlignment = Enum.VerticalAlignment.Center
			layout.Padding = UDim.new(0, overlapPad)
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Parent = row

			for idx, c in rowCards do
				cardStaggerIdx += 1
				local orderIdx = cardStaggerIdx
				local cardZ = baseZ + idx
				local isRare = (c.rarity == "Rare" or c.race == "Rara" or (c.race :: any) == "Raro")
				local isSinCap = (c.rarity == "SinCapital" or c.race == "Pecado Capital")
				local sinGlowCol = if c.illustrationId == "Sin_Sloth"
					then Color3.fromRGB(112, 238, 142)
					elseif c.illustrationId == "Sin_Gluttony"
					then Color3.fromRGB(253, 230, 98)
					elseif c.illustrationId == "Sin_Envy"
					then Color3.fromRGB(198, 130, 255)
					elseif c.illustrationId == "Sin_Greed"
					then Color3.fromRGB(255, 240, 116)
					else nil

				local slot = Instance.new("TextButton")
				slot.LayoutOrder = idx
				slot.Size = UDim2.fromOffset(154, 218)
				slot.BackgroundTransparency = 1
				slot.Text = ""
				slot.AutoButtonColor = false
				slot.ZIndex = cardZ
				slot.Parent = row

				local sc = Instance.new("UIScale")
				sc.Scale = 1
				sc.Parent = slot

				local glowBg = Instance.new("Frame")
				glowBg.Size = UDim2.fromScale(1.08, 1.07)
				glowBg.Position = UDim2.fromScale(0.5, 0.5)
				glowBg.AnchorPoint = Vector2.new(0.5, 0.5)
				glowBg.BackgroundColor3 = sinGlowCol or (if isRare then Color3.fromRGB(255, 224, 52) else Color3.fromRGB(255, 162, 42))
				glowBg.BackgroundTransparency = 1
				glowBg.BorderSizePixel = 0
				glowBg.ZIndex = cardZ
				glowBg.Parent = slot
				Instance.new("UICorner", glowBg).CornerRadius = UDim.new(0, 8)

				local cv = CardView.Create(slot, UDim2.fromScale(1, 1), UDim2.new(0.5, 0, -0.75, 0), false)
				cv.root.ZIndex = cardZ + 1
				cv.setData({
					name = c.name,
					species = c.species,
					race = c.race,
					illustrationId = c.illustrationId,
					attack = c.attack,
					health = c.currentHealth,
					cost = c.cost,
					resourceType = c.resourceType,
					sigils = c.sigils,
					isMerged = c.permanentModifiers ~= nil and table.find(c.permanentModifiers, "Merged") ~= nil,
					unresolvedEnvy = (c.definitionId == "Sin_Envy" or c.illustrationId == "Sin_Envy"),
				})

				local rareStroke: UIStroke? = nil
				if isRare or isSinCap then
					local rareFrame = Instance.new("Frame")
					rareFrame.Name = "RareDeckAura"
					rareFrame.Size = UDim2.new(1, 8, 1, 8)
					rareFrame.Position = UDim2.fromScale(0.5, 0.5)
					rareFrame.AnchorPoint = Vector2.new(0.5, 0.5)
					rareFrame.BackgroundTransparency = 1
					rareFrame.BorderSizePixel = 0
					rareFrame.ZIndex = 2
					rareFrame.Parent = cv.root
					Instance.new("UICorner", rareFrame).CornerRadius = UDim.new(0, 8)
					local rs = Instance.new("UIStroke")
					rs.Color = sinGlowCol or Color3.fromRGB(255, 228, 56)
					rs.Thickness = 4.0
					rs.Transparency = 0.25
					rs.Parent = rareFrame
					rareStroke = rs
					local baseStroke = cv.root:FindFirstChildOfClass("UIStroke")
					if baseStroke then
						baseStroke.Color = Color3.fromRGB(255, 228, 68)
						baseStroke.Thickness = 2.8
					end
				end

				local entry: DeckFloatCard = {
					slot = slot,
					cvRoot = cv.root,
					scale = sc,
					phase = orderIdx * 0.72,
					hovered = false,
					entering = true,
					isRare = isRare,
					rareStroke = rareStroke,
				}
				table.insert(_deckFloatCards, entry)

				task.delay(math.min(0.42, orderIdx * 0.032), function()
					if cv.root.Parent and not _deckClosing then
						local tw = TweenService:Create(
							cv.root,
							TweenInfo.new(0.44, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
							{ Position = UDim2.fromScale(0.5, 0.5) }
						)
						tw:Play()
						tw.Completed:Connect(function()
							entry.entering = false
						end)
					else
						entry.entering = false
					end
				end)

				local function focusCard()
					entry.hovered = true
					slot.ZIndex = 90
					glowBg.ZIndex = 90
					cv.root.ZIndex = 91
					TweenService:Create(sc, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.12 }):Play()
					TweenService:Create(glowBg, TweenInfo.new(0.14), { BackgroundTransparency = 0.30 }):Play()
					AudioController.PlaySFX("Hover", 1.08, 0.14)
				end
				local function unfocusCard()
					entry.hovered = false
					slot.ZIndex = cardZ
					glowBg.ZIndex = cardZ
					cv.root.ZIndex = cardZ + 1
					TweenService:Create(sc, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
					TweenService:Create(glowBg, TweenInfo.new(0.14), { BackgroundTransparency = 1 }):Play()
				end
				slot.MouseEnter:Connect(focusCard)
				slot.SelectionGained:Connect(focusCard)
				slot.MouseLeave:Connect(unfocusCard)
				slot.SelectionLost:Connect(unfocusCard)
				slot.Activated:Connect(function()
					if CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then
						return
					end
				end)
			end
		end

		if #row2Cards == 0 then
			buildFannedRow(row1Cards, 0.52, 32)
		else
			buildFannedRow(row1Cards, 0.34, 32)
			buildFannedRow(row2Cards, 0.70, 52)
		end
		GamepadController.EnsureGroup(deckOverlay)
		GamepadController.FocusFirst(deckOverlay, closeBtn)
	end

	_fxConn = RunService.RenderStepped:Connect(function()
		if not _gui or not _gui.Enabled then
			return
		end
		local t = os.clock()
		if _deckVisible and not _deckClosing then
			for _, df in _deckFloatCards do
				if df.cvRoot.Parent then
					if not df.entering and not df.hovered then
						local bobPx = math.sin(t * 2.1 + df.phase) * 5
						df.cvRoot.Position = UDim2.new(0.5, 0, 0.5, bobPx)
					end
					if df.rareStroke and df.rareStroke.Parent then
						df.rareStroke.Transparency = 0.16 + 0.32 * (0.5 + 0.5 * math.sin(t * 4.2 + df.phase))
					end
				end
			end
		elseif not _deckVisible then
			for _, af in _ambushFlames do
				if af.glow.Parent then
					local pulse = 0.5 + 0.5 * math.sin(t * 3.8)
					af.grad.Rotation = (t * 65) % 360
					af.glow.BackgroundTransparency = 0.48 + pulse * 0.24
					af.stroke.Transparency = 0.08 + pulse * 0.32
					for _, em in af.embers do
						if em.frame.Parent then
							local cycle = (t * em.speed * 0.35 + em.phase) % 1
							em.frame.Position = UDim2.fromScale(
								em.x0 + math.sin(t * 5.0 + em.phase) * 0.035,
								em.y0 - cycle * 0.16
							)
							em.frame.BackgroundTransparency = 0.12 + cycle * 0.85
							em.frame.Size = UDim2.fromScale(0.11 * (1 - cycle * 0.45), 0.19 * (1 - cycle * 0.35))
						end
					end
				end
			end
			for _, hn in _heartNodeFx do
				if hn.grad.Parent then
					local blend = 0.5 + 0.5 * math.sin(t * 2.8 + hn.phase)
					local c1 = Color3.fromRGB(224, 24, 58):Lerp(Color3.fromRGB(102, 10, 32), blend)
					local c2 = Color3.fromRGB(102, 10, 32):Lerp(Color3.fromRGB(224, 24, 58), blend)
					local seq = ColorSequence.new({
						ColorSequenceKeypoint.new(0, c1),
						ColorSequenceKeypoint.new(1, c2),
					})
					hn.grad.Color = seq
					hn.grad.Rotation = 35 + math.sin(t * 1.9 + hn.phase) * 35
					local pBtn = hn.grad.Parent and hn.grad.Parent.Parent
					if pBtn then
						for _, ch in pBtn:GetChildren() do
							local cg = ch:FindFirstChildOfClass("UIGradient")
							if cg and cg ~= hn.grad then
								cg.Color = seq
								cg.Rotation = hn.grad.Rotation
							end
						end
					end
					local floatDy = math.sin(t * 3.1 + hn.phase) * 0.032
					for _, ip in hn.innerParts do
						if ip.frame.Parent then
							ip.frame.Position = UDim2.fromScale(ip.frame.Position.X.Scale, ip.baseY + floatDy)
						end
					end
				end
			end
		end
	end)

	_keyConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if not _gui or not _gui.Enabled or _deckClosing or SeloJournalController.IsOpen() then
			return
		end
		local kc = input.KeyCode
		if kc == Enum.KeyCode.W or kc == Enum.KeyCode.ButtonY then
			if gameProcessed and kc == Enum.KeyCode.W then return end
			if not _deckVisible then
				_deckVisible = true
				AudioController.PlaySFX("CardSelect", 0.96, 0.4)
				populateDeckOverlay()
			else
				AudioController.PlaySFX("CardSelect", 1.08, 0.35)
				closeDeckView()
			end
		elseif _deckVisible and (kc == Enum.KeyCode.S or kc == Enum.KeyCode.Escape or kc == Enum.KeyCode.ButtonB) then
			AudioController.PlaySFX("CardSelect", 1.08, 0.35)
			closeDeckView()
		end
	end)
end

function MapController.PlayMapTransition(nextState: RunMapState)
	if not _gui or not _outerFrame or not _transitionBanner or not _transitionText then
		MapController.Show(nextState)
		return
	end

	_lastNodeId = nil
	task.spawn(function()
		set3DTableScrollOpen(true, true)
	end)
	CameraController.SetMode("TableMap")
	CameraController.WaitUntilSettled(1.1)

	_outerFrame.Size = UDim2.fromScale(0.92, 0.03)
	renderMap(nextState)
	_gui.Enabled = true
	AudioController.PlaySFX("CardSelect", 0.75, 0.5)

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		TweenService:Create(cc, TweenInfo.new(0.35), { TintColor = nextState.currentMap.accentColor }):Play()
	end

	_transitionText.Text = `{nextState.currentMap.title}\n{nextState.currentMap.subtitle}`
	_transitionBanner.Visible = true

	task.delay(0.95, function()
		if not _transitionBanner or not _outerFrame then
			return
		end
		_transitionBanner.Visible = false
		AudioController.PlaySFX("CardSelect", 0.9, 0.45)
		TweenService:Create(
			_outerFrame,
			TweenInfo.new(0.42, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
			{ Size = UDim2.fromScale(0.92, 0.94) }
		):Play()
		if cc then
			TweenService:Create(cc, TweenInfo.new(0.6), { TintColor = Color3.fromRGB(255, 232, 208) }):Play()
		end
		if _canvas then
			GamepadController.FocusFirst(_canvas, _firstReachableBtn)
		end
	end)
end

function MapController.Show(state: RunMapState)
	if not _gui or not _outerFrame then
		return
	end
	task.spawn(function()
		set3DTableScrollOpen(true, true)
	end)
	CameraController.SetMode("TableMap")
	CameraController.WaitUntilSettled(1.0)

	_outerFrame.Size = UDim2.fromScale(0.92, 0.03)
	renderMap(state)
	_gui.Enabled = true
	AudioController.PlaySFX("CardSelect", 0.9, 0.45)
	TweenService:Create(
		_outerFrame,
		TweenInfo.new(0.38, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
		{ Size = UDim2.fromScale(0.92, 0.94) }
	):Play()
	if _canvas then
		GamepadController.FocusFirst(_canvas, _firstReachableBtn)
	end
end

-- Rolls up and removes the physical parchment map completely before Combat (Image 1) begins!
function MapController.RollUpAndHide()
	_deckVisible = false
	_deckClosing = false
	if _deckOverlay then
		_deckOverlay.Visible = false
	end
	if _gui and _gui.Enabled and _outerFrame then
		AudioController.PlaySFX("CardSelect", 1.1, 0.4)
		local rollTw = TweenService:Create(
			_outerFrame,
			TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Size = UDim2.fromScale(0.92, 0.02) }
		)
		rollTw:Play()
		set3DTableScrollOpen(false, true)
		_gui.Enabled = false
	else
		set3DTableScrollOpen(false, false)
		if _gui then
			_gui.Enabled = false
		end
	end
end

function MapController.Hide()
	_deckVisible = false
	_deckClosing = false
	if _deckOverlay then
		_deckOverlay.Visible = false
	end
	set3DTableScrollOpen(false, false)
	if _gui then
		_gui.Enabled = false
	end
end

return MapController
