--!strict

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local CardView = require(script.Parent.CardView)
local DialogueController = require(script.Parent.DialogueController)
local SeloJournalController = require(script.Parent.SeloJournalController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot
type CardInstance = GameTypes.CardInstance

local WaterMirror3DView = {}

local ENVY_COLOR = ThemeConfig.SinColors.Envy
local MIRROR_BLUE = Color3.fromRGB(72, 188, 255)
local PURPLE_EYE_GLOW = Color3.fromRGB(168, 48, 248)
local DEFAULT_LIGHTING_TINT = Color3.fromRGB(240, 232, 222)
local MIRROR_BASE_Y = 4.62

type CornerEye = {
	sclera: Part,
	pupil: Part,
	basePos: Vector3,
	phase: number,
	speed: number,
	blinkTimer: number,
}

local _runToken = 0
local _busy = false
local _canClickMirror = false
local _elapsed = 0
local _cornerEyes: { CornerEye } = {}
local _clickConn: RBXScriptConnection? = nil
local _animConn: RBXScriptConnection? = nil

local function isMergedCard(card: CardInstance): boolean
	return card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil
end

local function clearCornerEyes(model: Model)
	table.clear(_cornerEyes)
	local folder = model:FindFirstChild("MirrorCornerEyes")
	if folder then
		folder:Destroy()
	end
end

local function spawnCornerEyes(model: Model)
	clearCornerEyes(model)
	local folder = Instance.new("Folder")
	folder.Name = "MirrorCornerEyes"
	folder.Parent = model

	local eyeCount = math.random(4, 8)
	local leftCandidates = {
		Vector3.new(-2.65, 4.48, -0.85),
		Vector3.new(-2.15, 5.18, -1.35),
		Vector3.new(-3.05, 4.82, -0.35),
		Vector3.new(-1.82, 5.48, -1.65),
	}
	local rightCandidates = {
		Vector3.new(2.65, 4.48, -0.85),
		Vector3.new(2.15, 5.18, -1.35),
		Vector3.new(3.05, 4.82, -0.35),
		Vector3.new(1.82, 5.48, -1.65),
	}

	local chosenPositions: { Vector3 } = {}
	local half = math.floor(eyeCount / 2)
	for i = 1, half do
		table.insert(chosenPositions, leftCandidates[i])
	end
	for i = 1, (eyeCount - half) do
		table.insert(chosenPositions, rightCandidates[i])
	end

	for i, basePos in chosenPositions do
		local sclera = Instance.new("Part")
		sclera.Name = `EnvyPurpleEye_{i}`
		sclera.Anchored = true
		sclera.CanCollide = false
		sclera.CanQuery = false
		sclera.CastShadow = false
		sclera.Shape = Enum.PartType.Ball
		sclera.Material = Enum.Material.Neon
		sclera.Color = PURPLE_EYE_GLOW
		sclera.Size = Vector3.new(0.24, 0.16, 0.12)
		sclera.CFrame = CFrame.new(basePos)
		sclera.Parent = folder

		local pupil = Instance.new("Part")
		pupil.Name = `EnvyPurplePupil_{i}`
		pupil.Anchored = true
		pupil.CanCollide = false
		pupil.CanQuery = false
		pupil.CastShadow = false
		pupil.Shape = Enum.PartType.Ball
		pupil.Material = Enum.Material.SmoothPlastic
		pupil.Color = Color3.fromRGB(16, 6, 24)
		pupil.Size = Vector3.new(0.095, 0.095, 0.085)
		pupil.CFrame = CFrame.new(basePos + Vector3.new(0, 0, 0.055))
		pupil.Parent = folder

		table.insert(_cornerEyes, {
			sclera = sclera,
			pupil = pupil,
			basePos = basePos,
			phase = i * 1.15 + math.random() * 0.8,
			speed = 0.85 + math.random() * 0.45,
			blinkTimer = 1.4 + math.random() * 3.8,
		})
	end
end

local function ensureWaterMirrorModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end

	local existing = room:FindFirstChild("WaterMirrorDiorama3D")
	if existing and existing:IsA("Model") then
		return existing
	end

	local model = Instance.new("Model")
	model.Name = "WaterMirrorDiorama3D"
	model.Parent = room

	local ironColor = Color3.fromRGB(48, 52, 58)
	local rimAccent = Color3.fromRGB(76, 86, 94)
	local waterColor = Color3.fromRGB(42, 148, 186)

	local function makeMirrorPart(
		name: string,
		size: Vector3,
		offsetCF: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?,
		shownTr: number?,
		parentObj: Instance?
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = true
		p.Size = size
		p.CFrame = CFrame.new(0, MIRROR_BASE_Y, -0.35) * offsetCF
		p.Color = color
		p.Material = mat
		p.Shape = shape or Enum.PartType.Block
		p.Transparency = 1
		p:SetAttribute("ShownTransparency", shownTr or 0)
		p:SetAttribute("MirrorOffset", offsetCF)
		p.Parent = parentObj or model
		return p
	end

	-- Mirror model container anchored cleanly on empty table front
	local mirrorGroup = Instance.new("Model")
	mirrorGroup.Name = "FloatingWaterMirror"
	mirrorGroup.Parent = model

	-- Ornate octagonal-framed vertical water mirror facing the player
	local frameParts: { { name: string, size: Vector3, cf: CFrame, col: Color3 } } = {
		{ name = "MirrorRimTop", size = Vector3.new(1.42, 0.14, 0.18), cf = CFrame.new(0, 0.92, 0), col = ironColor },
		{ name = "MirrorRimBot", size = Vector3.new(1.42, 0.14, 0.18), cf = CFrame.new(0, -0.92, 0), col = ironColor },
		{ name = "MirrorRimL", size = Vector3.new(0.14, 1.92, 0.18), cf = CFrame.new(-0.74, 0, 0), col = ironColor },
		{ name = "MirrorRimR", size = Vector3.new(0.14, 1.92, 0.18), cf = CFrame.new(0.74, 0, 0), col = ironColor },
		{ name = "MirrorCrestTop", size = Vector3.new(0.28, 0.28, 0.20), cf = CFrame.new(0, 1.06, 0) * CFrame.Angles(0, 0, math.rad(45)), col = rimAccent },
		{ name = "MirrorCrestBot", size = Vector3.new(0.26, 0.26, 0.20), cf = CFrame.new(0, -1.04, 0) * CFrame.Angles(0, 0, math.rad(45)), col = rimAccent },
	}
	for _, fp in frameParts do
		makeMirrorPart(fp.name, fp.size, fp.cf, fp.col, Enum.Material.Metal, Enum.PartType.Block, 0, mirrorGroup)
	end

	-- Shimmering water surface pane inside the mirror
	local glass = makeMirrorPart("WaterMirrorGlass", Vector3.new(1.36, 1.72, 0.08), CFrame.new(0, 0, 0), waterColor, Enum.Material.Neon, Enum.PartType.Block, 0.22, mirrorGroup)
	makeMirrorPart("WaterMirrorClickHit", Vector3.new(1.75, 2.25, 0.40), CFrame.new(0, 0, 0), waterColor, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1, mirrorGroup)

	local mLight = Instance.new("PointLight")
	mLight.Name = "MirrorWaterGlow"
	mLight.Color = MIRROR_BLUE
	mLight.Range = 9
	mLight.Brightness = 1.65
	mLight.Enabled = false
	mLight.Parent = glass

	-- Water SurfaceGui shimmer ripples on front face
	local sgui = Instance.new("SurfaceGui")
	sgui.Face = Enum.NormalId.Front
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sgui.CanvasSize = Vector2.new(220, 280)
	sgui.LightInfluence = 0.05
	sgui.Enabled = false
	sgui.Parent = glass

	for ri = 1, 5 do
		local ring = Instance.new("Frame")
		ring.Size = UDim2.fromScale(0.22 + ri * 0.14, 0.16 + ri * 0.12)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.BackgroundTransparency = 1
		ring.Parent = sgui
		Instance.new("UICorner", ring).CornerRadius = UDim.new(1, 0)
		local rStroke = Instance.new("UIStroke")
		rStroke.Color = Color3.fromRGB(162, 232, 255)
		rStroke.Thickness = 2
		rStroke.Transparency = 0.45 + ri * 0.08
		rStroke.Parent = ring
	end

	return model
end

function WaterMirror3DView.SetDioramaVisible(visible: boolean)
	local model = ensureWaterMirrorModel()
	if not model then
		return
	end
	if visible then
		spawnCornerEyes(model)
	else
		clearCornerEyes(model)
	end

	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local shownTrans = desc:GetAttribute("ShownTransparency")
			local targetTrans = if type(shownTrans) == "number" then shownTrans else 0
			desc.Transparency = if visible then targetTrans else 1
			if desc.Name == "WaterMirrorClickHit" or desc.Name == "WaterMirrorGlass" or string.sub(desc.Name, 1, 9) == "MirrorRim" then
				desc.CanQuery = visible
			end
		elseif desc:IsA("PointLight") or desc:IsA("SurfaceGui") then
			desc.Enabled = visible
		end
	end

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		local tint = if visible then Color3.fromRGB(178, 212, 204) else DEFAULT_LIGHTING_TINT
		TweenService:Create(cc, TweenInfo.new(0.45), { TintColor = tint }):Play()
	end
end

local function raycastMirrorClick(screenPos: Vector2): boolean
	local model = ensureWaterMirrorModel()
	local cam = Workspace.CurrentCamera
	if not model or not cam then
		return false
	end

	local targets: { Instance } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and (d.Name == "WaterMirrorClickHit" or d.Name == "WaterMirrorGlass" or string.sub(d.Name, 1, 9) == "MirrorRim") then
			table.insert(targets, d)
		end
	end
	if #targets == 0 then
		return false
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = targets
	params.IgnoreWater = true
	local ray = cam:ViewportPointToRay(screenPos.X, screenPos.Y)
	return Workspace:Raycast(ray.Origin, ray.Direction * 36, params) ~= nil
end

local function spawnBluePortalExplosion(parentLayer: Frame, originX: number, originY: number, colorsOverride: { Color3 }?)
	local cols = colorsOverride or {
		Color3.fromRGB(92, 218, 255),
		Color3.fromRGB(48, 162, 255),
		Color3.fromRGB(168, 242, 255),
		Color3.fromRGB(132, 92, 255),
	}

	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromOffset(20, 20)
	flash.Position = UDim2.fromScale(originX, originY)
	flash.AnchorPoint = Vector2.new(0.5, 0.5)
	flash.BackgroundColor3 = cols[1]
	flash.BackgroundTransparency = 0.08
	flash.BorderSizePixel = 0
	flash.ZIndex = 16
	flash.Parent = parentLayer
	Instance.new("UICorner", flash).CornerRadius = UDim.new(1, 0)
	TweenService:Create(flash, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(170, 170),
		BackgroundTransparency = 1,
	}):Play()
	task.delay(0.46, function()
		if flash.Parent then flash:Destroy() end
	end)

	for i = 1, 24 do
		local ang = ((i - 1) / 24) * math.pi * 2 + (math.random() - 0.5) * 0.35
		local dist = math.random(55, 185)
		local sz = math.random(5, 12)
		local p = Instance.new("Frame")
		p.Size = UDim2.fromOffset(sz, sz)
		p.Position = UDim2.fromScale(originX, originY)
		p.AnchorPoint = Vector2.new(0.5, 0.5)
		p.BackgroundColor3 = cols[((i - 1) % #cols) + 1]
		p.BackgroundTransparency = 0.05
		p.BorderSizePixel = 0
		p.ZIndex = 15
		p.Parent = parentLayer
		Instance.new("UICorner", p).CornerRadius = UDim.new(1, 0)

		local dx = math.cos(ang) * dist
		local dy = math.sin(ang) * dist
		local dur = 0.42 + math.random() * 0.32
		TweenService:Create(p, TweenInfo.new(dur, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
			Position = UDim2.new(originX, math.floor(dx + 0.5), originY, math.floor(dy + 0.5)),
			Size = UDim2.fromOffset(2, 2),
			BackgroundTransparency = 1,
		}):Play()
		task.delay(dur + 0.05, function()
			if p.Parent then p:Destroy() end
		end)
	end
end

local function createCardBackVisual(parentBtn: GuiButton): Frame
	local back = Instance.new("Frame")
	back.Name = "CardBackFace"
	back.Size = UDim2.fromScale(1, 1)
	back.Position = UDim2.fromScale(0.5, 0.5)
	back.AnchorPoint = Vector2.new(0.5, 0.5)
	back.BackgroundColor3 = Color3.fromRGB(26, 22, 28)
	back.BorderSizePixel = 0
	back.ZIndex = 12
	back.Parent = parentBtn
	Instance.new("UICorner", back).CornerRadius = UDim.new(0, 6)

	local bStroke = Instance.new("UIStroke")
	bStroke.Color = Color3.fromRGB(118, 72, 168)
	bStroke.Thickness = 2.6
	bStroke.Parent = back

	local inner = Instance.new("Frame")
	inner.Size = UDim2.fromScale(0.84, 0.88)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.BackgroundColor3 = Color3.fromRGB(18, 28, 32)
	inner.BorderSizePixel = 0
	inner.ZIndex = 13
	inner.Parent = back
	Instance.new("UICorner", inner).CornerRadius = UDim.new(0, 4)

	local inStroke = Instance.new("UIStroke")
	inStroke.Color = Color3.fromRGB(58, 168, 128)
	inStroke.Thickness = 1.6
	inStroke.Parent = inner

	local eyeOrb = Instance.new("Frame")
	eyeOrb.Size = UDim2.fromOffset(48, 26)
	eyeOrb.Position = UDim2.fromScale(0.5, 0.44)
	eyeOrb.AnchorPoint = Vector2.new(0.5, 0.5)
	eyeOrb.BackgroundColor3 = PURPLE_EYE_GLOW
	eyeOrb.BorderSizePixel = 0
	eyeOrb.ZIndex = 14
	eyeOrb.Parent = inner
	Instance.new("UICorner", eyeOrb).CornerRadius = UDim.new(1, 0)

	local pup = Instance.new("Frame")
	pup.Size = UDim2.fromOffset(14, 14)
	pup.Position = UDim2.fromScale(0.5, 0.5)
	pup.AnchorPoint = Vector2.new(0.5, 0.5)
	pup.BackgroundColor3 = Color3.fromRGB(12, 6, 18)
	pup.ZIndex = 15
	pup.Parent = eyeOrb
	Instance.new("UICorner", pup).CornerRadius = UDim.new(1, 0)

	local hint = Instance.new("TextLabel")
	hint.Size = UDim2.new(0.9, 0, 0, 22)
	hint.Position = UDim2.new(0.5, 0, 0.78, 0)
	hint.AnchorPoint = Vector2.new(0.5, 0.5)
	hint.BackgroundTransparency = 1
	hint.Font = ThemeConfig.Fonts.Mono
	hint.Text = "REVELAR"
	hint.TextColor3 = Color3.fromRGB(168, 232, 206)
	hint.TextScaled = true
	hint.ZIndex = 14
	hint.Parent = inner

	return back
end

local function disconnectConns()
	if _clickConn then _clickConn:Disconnect(); _clickConn = nil end
	if _animConn then _animConn:Disconnect(); _animConn = nil end
end

function WaterMirror3DView.Cleanup()
	_runToken += 1
	disconnectConns()
	_busy = false
	_canClickMirror = false
	DialogueController.SetRestingTint(nil)
	WaterMirror3DView.SetDioramaVisible(false)
end

function WaterMirror3DView.ResetState()
	_busy = false
	_canClickMirror = false
end

function WaterMirror3DView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	disconnectConns()
	_runToken += 1
	local token = _runToken

	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	_busy = false
	_canClickMirror = false
	WaterMirror3DView.SetDioramaVisible(true)
	CameraController.SetMode("WaterMirrorFocus")
	DialogueController.SetRestingTint(Color3.fromRGB(178, 212, 204))

	if snap.completed then
		UIStyleUtil.CreateActionButton(stageContainer, "VOLTAR AO MAPA", UDim2.new(0, 220, 0, 44), UDim2.new(0.5, 0, 0.88, 0), {
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				WaterMirror3DView.Cleanup()
				onExitDone()
			end,
		})
		return
	end

	-- Mirror bobbing up/down + purple corner eyes wandering, blinking randomly, & tracking cursor
	_elapsed = 0
	_animConn = RunService.RenderStepped:Connect(function(dt: number)
		if token ~= _runToken then
			return
		end
		_elapsed += dt
		local model = ensureWaterMirrorModel()
		if not model then
			return
		end

		local hoverMirror = _canClickMirror and (not _busy) and raycastMirrorClick(UserInputService:GetMouseLocation())
		local bobY = math.sin(_elapsed * 1.85) * 0.11
		local tiltRot = CFrame.Angles(math.rad(math.sin(_elapsed * 1.2) * 1.5), math.rad(math.cos(_elapsed * 0.9) * 2.2), 0)
		local mirrorCenter = CFrame.new(0, MIRROR_BASE_Y + bobY, -0.35) * tiltRot

		local mirrorGrp = model:FindFirstChild("FloatingWaterMirror")
		if mirrorGrp then
			for _, p in mirrorGrp:GetChildren() do
				if p:IsA("BasePart") then
					local off = p:GetAttribute("MirrorOffset")
					if typeof(off) == "CFrame" then
						p.CFrame = mirrorCenter * off
					end
					if p.Name == "WaterMirrorGlass" then
						p.Color = if hoverMirror then Color3.fromRGB(82, 198, 242) else Color3.fromRGB(42, 148, 186)
						local gl = p:FindFirstChildOfClass("PointLight")
						if gl then
							gl.Brightness = if hoverMirror then 2.3 else (1.45 + math.sin(_elapsed * 2.6) * 0.25)
						end
					end
				end
			end
		end

		-- Animate 4..8 purple corner eyes
		local cam = Workspace.CurrentCamera
		local vp = if cam and cam.ViewportSize.X > 0 then cam.ViewportSize else Vector2.new(1280, 720)
		local mp = UserInputService:GetMouseLocation()
		local nx = math.clamp((mp.X / vp.X) * 2 - 1, -1, 1)
		local ny = math.clamp((mp.Y / vp.Y) * 2 - 1, -1, 1)

		for _, ce in _cornerEyes do
			if ce.sclera.Parent then
				ce.blinkTimer -= dt
				local blinkScale = 1
				if ce.blinkTimer <= 0 then
					if ce.blinkTimer > -0.13 then
						blinkScale = 0.12
					else
						ce.blinkTimer = 2.0 + math.random() * 3.8
					end
				end
				local wanderX = math.sin(_elapsed * ce.speed + ce.phase) * 0.15
				local wanderY = math.cos(_elapsed * ce.speed * 1.25 + ce.phase) * 0.08
				local eyePos = ce.basePos + Vector3.new(wanderX, wanderY, 0)
				ce.sclera.Size = Vector3.new(0.24, 0.16 * blinkScale, 0.12)
				ce.sclera.CFrame = CFrame.new(eyePos)
				if ce.pupil.Parent then
					ce.pupil.Size = Vector3.new(0.095, 0.095 * blinkScale, 0.085)
					ce.pupil.CFrame = CFrame.new(eyePos + Vector3.new(nx * 0.055, -ny * 0.038, 0.058))
				end
			end
		end
	end)

	local header = Instance.new("Frame")
	header.Name = "WaterMirrorHeader"
	header.Size = UDim2.new(0.72, 0, 0, 48)
	header.Position = UDim2.new(0.5, 0, 0.025, 0)
	header.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(header, ENVY_COLOR)
	header.BackgroundTransparency = 0.18
	header.Visible = false
	header.Parent = stageContainer

	local hText = Instance.new("TextLabel")
	hText.Size = UDim2.new(0.94, 0, 0.85, 0)
	hText.Position = UDim2.fromScale(0.5, 0.5)
	hText.AnchorPoint = Vector2.new(0.5, 0.5)
	hText.BackgroundTransparency = 1
	hText.Font = ThemeConfig.Fonts.Title
	hText.TextColor3 = Color3.fromRGB(142, 238, 178)
	hText.TextScaled = true
	hText.Text = "ESPELHO D'ÁGUA — Clique no espelho flutuante diante de você"
	hText.Parent = header

	local function openMirrorSelection()
		if _busy or not _canClickMirror or token ~= _runToken then
			return
		end
		_busy = true
		_canClickMirror = false

		local choiceSnap = sendAction({ action = "DrawMirrorChoices" })
		if token ~= _runToken then
			return
		end
		local choices = if choiceSnap and choiceSnap.waterMirrorChoices then choiceSnap.waterMirrorChoices else {}
		if #choices == 0 then
			sendAction({ action = "NoMirrorTargets" })
			WaterMirror3DView.Cleanup()
			onExitDone()
			return
		end

		hText.Text = "1) Clique nas cartas viradas para revelá-las  •  2) Escolha qual enviar ao Espelho"
		AudioController.PlaySFX("CardSelect", 0.92, 0.42)

		local fxLayer = Instance.new("Frame")
		fxLayer.Size = UDim2.fromScale(1, 1)
		fxLayer.BackgroundTransparency = 1
		fxLayer.ZIndex = 10
		fxLayer.Parent = stageContainer

		local xPositions = if #choices == 1 then { 0.50 } elseif #choices == 2 then { 0.36, 0.64 } else { 0.24, 0.50, 0.76 }
		type SlotItem = {
			card: CardInstance,
			btn: TextButton,
			scale: UIScale,
			backFace: Frame,
			cardView: any,
			revealed: boolean,
			xPos: number,
		}
		local items: { SlotItem } = {}
		local picked = false

		for i, card in choices do
			local xPos = xPositions[i]
			local btn = Instance.new("TextButton")
			btn.Name = `MirrorChoiceSlot_{i}`
			btn.Size = UDim2.fromOffset(172, 240)
			btn.Position = UDim2.new(xPos, 0, 1.32, 0)
			btn.AnchorPoint = Vector2.new(0.5, 0.5)
			btn.BackgroundTransparency = 1
			btn.Text = ""
			btn.AutoButtonColor = false
			btn.ZIndex = 12
			btn.Parent = fxLayer

			local sc = Instance.new("UIScale")
			sc.Scale = 1
			sc.Parent = btn

			local backFace = createCardBackVisual(btn)
			local cv = CardView.Create(btn, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
			cv.root.Visible = false
			cv.root.ZIndex = 12
			cv.setData({
				name = card.name,
				species = card.species,
				race = card.race,
				illustrationId = card.illustrationId,
				attack = card.attack,
				health = card.maxHealth,
				cost = card.cost,
				resourceType = card.resourceType,
				sigils = card.sigils,
				isMerged = isMergedCard(card),
			})

			local item: SlotItem = {
				card = card,
				btn = btn,
				scale = sc,
				backFace = backFace,
				cardView = cv,
				revealed = false,
				xPos = xPos,
			}
			table.insert(items, item)

			-- Rise into Left / Center / Right positions
			task.delay((i - 1) * 0.12, function()
				if btn.Parent and token == _runToken then
					TweenService:Create(btn, TweenInfo.new(0.65, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
						Position = UDim2.new(xPos, 0, 0.45, 0),
					}):Play()
				end
			end)

			local function focusSlot()
				if picked or token ~= _runToken then return end
				TweenService:Create(sc, TweenInfo.new(0.14), { Scale = 1.07 }):Play()
				AudioController.PlaySFX("Hover", 1.06, 0.18)
			end
			local function unfocusSlot()
				if picked or token ~= _runToken then return end
				TweenService:Create(sc, TweenInfo.new(0.14), { Scale = 1.0 }):Play()
			end
			btn.MouseEnter:Connect(focusSlot)
			btn.SelectionGained:Connect(focusSlot)
			btn.MouseLeave:Connect(unfocusSlot)
			btn.SelectionLost:Connect(unfocusSlot)

			btn.Activated:Connect(function()
				if picked or token ~= _runToken then
					return
				end
				if CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then
					return
				end

				if not item.revealed then
					-- Flip card face-up!
					item.revealed = true
					AudioController.PlaySFX("CardSelect", 1.15, 0.40)
					local fold = TweenService:Create(btn, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
						Size = UDim2.fromOffset(4, 240),
					})
					fold:Play()
					fold.Completed:Wait()
					if not btn.Parent or token ~= _runToken then return end
					backFace.Visible = false
					cv.root.Visible = true
					local unfold = TweenService:Create(btn, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
						Size = UDim2.fromOffset(172, 240),
					})
					unfold:Play()
					return
				end

				-- Chosen revealed card -> fade out the other 2, blue glow, enter portal mirror, split out left & right!
				picked = true
				header.Visible = false
				AudioController.PlaySFX("Confirm", 1.05, 0.42)

				for _, other in items do
					if other ~= item then
						other.btn.Active = false
						for _, d in other.btn:GetDescendants() do
							if d:IsA("GuiObject") then
								TweenService:Create(d, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
							end
							if d:IsA("TextLabel") or d:IsA("TextButton") then
								TweenService:Create(d, TweenInfo.new(0.45), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
							elseif d:IsA("UIStroke") then
								TweenService:Create(d, TweenInfo.new(0.45), { Transparency = 1 }):Play()
							end
						end
						task.delay(0.48, function()
							if other.btn.Parent then other.btn:Destroy() end
						end)
					end
				end

				task.spawn(function()
					-- Center card + soft blue neon glow + glide slowly into the mirror
					local blueGlow = Instance.new("Frame")
					blueGlow.Size = UDim2.new(1, 24, 1, 24)
					blueGlow.Position = UDim2.fromScale(0.5, 0.5)
					blueGlow.AnchorPoint = Vector2.new(0.5, 0.5)
					blueGlow.BackgroundColor3 = MIRROR_BLUE
					blueGlow.BackgroundTransparency = 0.9
					blueGlow.BorderSizePixel = 0
					blueGlow.ZIndex = 11
					blueGlow.Parent = cv.root
					Instance.new("UICorner", blueGlow).CornerRadius = UDim.new(0, 12)
					TweenService:Create(blueGlow, TweenInfo.new(0.55), { BackgroundTransparency = 0.42 }):Play()

					local cStroke = cv.root:FindFirstChildOfClass("UIStroke")
					if cStroke then
						TweenService:Create(cStroke, TweenInfo.new(0.4), { Color = MIRROR_BLUE, Thickness = 3.6 }):Play()
					end

					local toCenter = TweenService:Create(btn, TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
						Position = UDim2.new(0.50, 0, 0.43, 0),
					})
					toCenter:Play()
					toCenter.Completed:Wait()
					if token ~= _runToken then return end

					-- Enter into the mirror portal (shrinks smoothly into mirror center)
					AudioController.PlaySFX("Hover", 0.62, 0.42)
					TweenService:Create(btn, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
						Position = UDim2.new(0.50, 0, 0.41, 0),
					}):Play()
					local shrinkTw = TweenService:Create(sc, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
						Scale = 0.14,
					})
					shrinkTw:Play()
					shrinkTw.Completed:Wait()
					if token ~= _runToken then return end

					-- Blue portal explosion burst + portal entry SFX
					btn.Visible = false
					spawnBluePortalExplosion(fxLayer, 0.50, 0.41)
					CameraController.Shake(0.12, 0.24)
					AudioController.PlaySFX("Confirm", 0.54, 0.55)
					AudioController.PlaySFX("CardSelect", 1.38, 0.42)

					local mirrorSnap = sendAction({ action = "MirrorCard", cardUid = card.uid })
					if token ~= _runToken then return end

					task.wait(0.48)
					if token ~= _runToken then return end

					-- Emerge LEFT (player's original card) and RIGHT (mirrored copy) with mini bursts!
					local rightData = if mirrorSnap and mirrorSnap.rewardCard then mirrorSnap.rewardCard else card

					local function spawnEmergingCard(cardInfo: CardInstance, targetX: number, burstCols: { Color3 }): Frame
						local cWrap = Instance.new("Frame")
						cWrap.Size = UDim2.fromOffset(172, 240)
						cWrap.Position = UDim2.new(0.50, 0, 0.41, 0)
						cWrap.AnchorPoint = Vector2.new(0.5, 0.5)
						cWrap.BackgroundTransparency = 1
						cWrap.ZIndex = 13
						cWrap.Parent = fxLayer

						local cSc = Instance.new("UIScale")
						cSc.Scale = 0.2
						cSc.Parent = cWrap

						local outView = CardView.Create(cWrap, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
						outView.root.ZIndex = 14
						outView.setData({
							name = cardInfo.name,
							species = cardInfo.species,
							race = cardInfo.race,
							illustrationId = cardInfo.illustrationId,
							attack = cardInfo.attack,
							health = cardInfo.maxHealth,
							cost = cardInfo.cost,
							resourceType = cardInfo.resourceType,
							sigils = cardInfo.sigils,
							isMerged = isMergedCard(cardInfo),
						})
						if targetX > 0.5 then
							local copyStroke = outView.root:FindFirstChildOfClass("UIStroke")
							if copyStroke then
								copyStroke.Color = Color3.fromRGB(98, 224, 152)
								copyStroke.Thickness = 3.0
							end
						end

						spawnBluePortalExplosion(fxLayer, targetX, 0.42, burstCols)
						TweenService:Create(cWrap, TweenInfo.new(0.52, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
							Position = UDim2.new(targetX, 0, 0.42, 0),
						}):Play()
						TweenService:Create(cSc, TweenInfo.new(0.52, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
							Scale = 1.0,
						}):Play()
						return cWrap
					end

					AudioController.PlaySFX("CardSelect", 1.12, 0.45)
					local leftCardWrap = spawnEmergingCard(card, 0.34, { MIRROR_BLUE, Color3.fromRGB(168, 238, 255) })
					local rightCardWrap = spawnEmergingCard(rightData, 0.66, { Color3.fromRGB(78, 238, 138), PURPLE_EYE_GLOW })

					task.wait(0.65)
					if token ~= _runToken then return end

					DialogueController.PlaySequence("A Inveja", ENVY_COLOR, {
						`Que {card.name} tão... esplêndida você tem. Importa-se se eu guardar um reflexo dela só para mim?`,
					}, {
						voicePitch = 0.62,
					})
					if token ~= _runToken then return end

					AudioController.PlaySFX("CardSelect", 0.78, 0.38)
					TweenService:Create(leftCardWrap, TweenInfo.new(0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
						Position = UDim2.new(0.34, 0, 1.32, 0),
					}):Play()
					local retR = TweenService:Create(rightCardWrap, TweenInfo.new(0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
						Position = UDim2.new(0.66, 0, 1.32, 0),
					})
					retR:Play()
					retR.Completed:Wait()

					if token ~= _runToken then return end
					WaterMirror3DView.Cleanup()
					onExitDone()
				end)
			end)
		end
		require(script.Parent.GamepadController).EnsureGroup(fxLayer)
		require(script.Parent.GamepadController).FocusFirst(fxLayer, items[1] and items[1].btn or nil)
	end

	-- Opening Envy dialogue when entering the Water Mirror event
	task.spawn(function()
		task.wait(0.32)
		if token ~= _runToken then
			return
		end
		DialogueController.PlaySequence("A Inveja", ENVY_COLOR, {
			"Tudo que é seu é meu... por que você teria algo tão precioso só para si?",
		}, {
			voicePitch = 0.62,
		})
		if token ~= _runToken then
			return
		end
		_canClickMirror = true
		header.Visible = true
	end)

	_clickConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if token ~= _runToken or _busy or not _canClickMirror then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonA and not gameProcessed then
			AudioController.PlaySFX("Confirm", 1.05, 0.4)
			task.spawn(openMirrorSelection)
			return
		end
		if gameProcessed or SeloJournalController.IsBlockingClick() or CardView.HasHoveredSelo() then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local pos = UserInputService:GetMouseLocation()
		local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if pg then
			local inset = GuiService:GetGuiInset()
			for _, obj in pg:GetGuiObjectsAtPosition(pos.X - inset.X, pos.Y - inset.Y) do
				if obj:IsDescendantOf(stageContainer) and obj:IsA("GuiButton") and obj.Visible then
					return
				end
			end
		end
		if raycastMirrorClick(pos) then
			AudioController.PlaySFX("Confirm", 1.05, 0.4)
			task.spawn(openMirrorSelection)
		end
	end)
end

return WaterMirror3DView
