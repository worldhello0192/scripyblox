--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local SeloIconRenderer = require(script.Parent.SeloIconRenderer)

export type TotemKind = "Wolf" | "Bird" | "Bear" | "Rare"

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

local AmbushSceneryController = {}

local AMBUSH_CRIMSON = Color3.fromRGB(218, 28, 32)
local TOTEM_BASE_CF = CFrame.new(2.70, 3.50, -2.06) * CFrame.Angles(0, math.rad(-20), 0)
local HEAD_OFFSET_Y = 1.18

local _isActive = false
local _activeKind: TotemKind = "Wolf"
local _conn: RBXScriptConnection? = nil
local _elapsed = 0
local _slamOffsetY = 0
local _savedLighting: SavedLightingState? = nil

local _baseParts: { { part: BasePart, relCF: CFrame, visTr: number } } = {}
local _headGroups: { [TotemKind]: { { part: BasePart, relCF: CFrame, visTr: number } } } = {
	Wolf = {},
	Bird = {},
	Bear = {},
	Rare = {},
}
local _sigilPlaqueFrame: Frame? = nil
local _totemEyeLights: { PointLight } = {}
local _dustEmitters: { ParticleEmitter } = {}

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

local function applyAmbushLighting()
	if not _savedLighting then
		local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
		local atm = Lighting:FindFirstChildOfClass("Atmosphere")
		local spot, keyPoint, boardPoint = getRoomLights()
		_savedLighting = {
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
	end

	local ti = TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		TweenService:Create(cc, ti, {
			TintColor = Color3.fromRGB(255, 224, 218):Lerp(AMBUSH_CRIMSON, 0.54),
			Contrast = 0.24,
		}):Play()
	end
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if atm then
		TweenService:Create(atm, ti, {
			Color = Color3.fromRGB(48, 8, 10),
			Decay = Color3.fromRGB(32, 6, 8),
		}):Play()
	end
	local darkRedAmb = Color3.fromRGB(44, 7, 9)
	TweenService:Create(Lighting, ti, {
		Ambient = darkRedAmb,
		OutdoorAmbient = darkRedAmb,
	}):Play()

	local spot, keyPoint, boardPoint = getRoomLights()
	if spot then
		local saved = _savedLighting
		local baseBri = if saved and saved.spotBrightness then saved.spotBrightness else spot.Brightness
		TweenService:Create(spot, ti, {
			Color = Color3.fromRGB(255, 86, 78),
			Brightness = baseBri * 1.12,
		}):Play()
	end
	if keyPoint then
		TweenService:Create(keyPoint, ti, { Color = Color3.fromRGB(255, 68, 62) }):Play()
	end
	if boardPoint then
		TweenService:Create(boardPoint, ti, { Color = Color3.fromRGB(246, 58, 54) }):Play()
	end
end

local function restoreAmbushLighting()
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

local function ensureTotemAndProps(): Folder?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end
	local existing = room:FindFirstChild("AmbushTotemAndVFX")
	if existing and existing:IsA("Folder") then
		return existing
	end

	table.clear(_baseParts)
	for _, list in _headGroups do
		table.clear(list)
	end
	table.clear(_totemEyeLights)
	table.clear(_dustEmitters)

	local folder = Instance.new("Folder")
	folder.Name = "AmbushTotemAndVFX"
	folder.Parent = room

	local woodDark = Color3.fromRGB(38, 20, 14)
	local woodCarved = Color3.fromRGB(64, 34, 22)
	local ironDark = Color3.fromRGB(28, 28, 32)
	local goldBrass = Color3.fromRGB(204, 152, 54)
	local eyeCrimson = Color3.fromRGB(255, 36, 40)

	local function makePart(
		parent: Instance,
		name: string,
		size: Vector3,
		relCF: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?,
		visTr: number?
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = true
		p.Size = size
		p.Color = color
		p.Material = mat
		p.Shape = shape or Enum.PartType.Block
		p.Transparency = 1
		p.CFrame = TOTEM_BASE_CF * relCF
		p.Parent = parent
		return p
	end

	local totemModel = Instance.new("Model")
	totemModel.Name = "AmbushTotem3D"
	totemModel.Parent = folder

	local function addBasePart(name: string, size: Vector3, relCF: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?, visTr: number?): Part
		local p = makePart(totemModel, name, size, relCF, color, mat, shape, visTr)
		table.insert(_baseParts, { part = p, relCF = relCF, visTr = visTr or 0 })
		return p
	end

	-- Shared carved Totem Pedestal (matching DarkOmens_AmbushTotem.glb)
	addBasePart("Totem_BasePlinth", Vector3.new(0.86, 0.22, 0.86), CFrame.new(0, 0.11, 0), woodDark, Enum.Material.Wood, Enum.PartType.Cylinder)
	addBasePart("Totem_IronCollarBot", Vector3.new(0.80, 0.08, 0.80), CFrame.new(0, 0.25, 0), ironDark, Enum.Material.Metal, Enum.PartType.Cylinder)
	addBasePart("Totem_PedestalBlock", Vector3.new(0.62, 0.68, 0.62), CFrame.new(0, 0.62, 0), woodCarved, Enum.Material.Wood, Enum.PartType.Block)
	addBasePart("Totem_IronCollarTop", Vector3.new(0.74, 0.09, 0.74), CFrame.new(0, 0.99, 0), ironDark, Enum.Material.Metal, Enum.PartType.Cylinder)

	local plaque = addBasePart("Totem_SigilPlaque", Vector3.new(0.48, 0.48, 0.06), CFrame.new(0, 0.62, 0.33), Color3.fromRGB(28, 10, 12), Enum.Material.SmoothPlastic, Enum.PartType.Block)
	local plaqueGui = Instance.new("SurfaceGui")
	plaqueGui.Name = "TotemSigilGui"
	plaqueGui.Face = Enum.NormalId.Back
	plaqueGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	plaqueGui.CanvasSize = Vector2.new(128, 128)
	plaqueGui.LightInfluence = 0
	plaqueGui.Brightness = 1.65
	plaqueGui.Enabled = false
	plaqueGui.Parent = plaque

	local sigilBg = Instance.new("Frame")
	sigilBg.Size = UDim2.fromScale(1, 1)
	sigilBg.BackgroundColor3 = Color3.fromRGB(36, 8, 10)
	sigilBg.BorderSizePixel = 0
	sigilBg.Parent = plaqueGui
	Instance.new("UICorner", sigilBg).CornerRadius = UDim.new(0, 12)
	local pStroke = Instance.new("UIStroke")
	pStroke.Color = Color3.fromRGB(255, 58, 58)
	pStroke.Thickness = 5
	pStroke.Parent = sigilBg

	local sigilHost = Instance.new("Frame")
	sigilHost.Name = "TotemSigilHost"
	sigilHost.Size = UDim2.fromScale(0.78, 0.78)
	sigilHost.Position = UDim2.fromScale(0.5, 0.5)
	sigilHost.AnchorPoint = Vector2.new(0.5, 0.5)
	sigilHost.BackgroundTransparency = 1
	sigilHost.Parent = sigilBg
	_sigilPlaqueFrame = sigilHost

	local function addHeadPart(kind: TotemKind, name: string, size: Vector3, localCF: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?, isEyeLightHost: boolean?): Part
		local p = makePart(totemModel, `{kind}_{name}`, size, CFrame.new(0, HEAD_OFFSET_Y, 0) * localCF, color, mat, shape)
		table.insert(_headGroups[kind], { part = p, relCF = localCF, visTr = 0 })
		if isEyeLightHost then
			local pt = Instance.new("PointLight")
			pt.Color = eyeCrimson
			pt.Brightness = 1.35
			pt.Range = 5.5
			pt.Enabled = false
			pt.Parent = p
			table.insert(_totemEyeLights, pt)
		end
		return p
	end

	-- 1) Wolf Head (Totem do Lobo)
	addHeadPart("Wolf", "Cranium", Vector3.new(0.60, 0.54, 0.62), CFrame.new(0, 0.16, 0), woodCarved, Enum.Material.Wood)
	addHeadPart("Wolf", "Snout", Vector3.new(0.32, 0.26, 0.44), CFrame.new(0, 0.06, 0.40), woodDark, Enum.Material.Wood)
	addHeadPart("Wolf", "Nose", Vector3.new(0.14, 0.10, 0.10), CFrame.new(0, 0.14, 0.61), ironDark, Enum.Material.Metal)
	addHeadPart("Wolf", "EarL", Vector3.new(0.18, 0.36, 0.18), CFrame.new(-0.21, 0.54, -0.04) * CFrame.Angles(math.rad(-8), 0, math.rad(10)), woodDark, Enum.Material.Wood)
	addHeadPart("Wolf", "EarR", Vector3.new(0.18, 0.36, 0.18), CFrame.new(0.21, 0.54, -0.04) * CFrame.Angles(math.rad(-8), 0, math.rad(-10)), woodDark, Enum.Material.Wood)
	addHeadPart("Wolf", "EyeL", Vector3.new(0.11, 0.07, 0.08), CFrame.new(-0.15, 0.24, 0.32) * CFrame.Angles(0, 0, math.rad(14)), eyeCrimson, Enum.Material.Neon, Enum.PartType.Ball, true)
	addHeadPart("Wolf", "EyeR", Vector3.new(0.11, 0.07, 0.08), CFrame.new(0.15, 0.24, 0.32) * CFrame.Angles(0, 0, math.rad(-14)), eyeCrimson, Enum.Material.Neon, Enum.PartType.Ball, false)

	-- 2) Bird Head (Totem das Aves)
	addHeadPart("Bird", "Cranium", Vector3.new(0.56, 0.56, 0.58), CFrame.new(0, 0.18, 0), woodCarved, Enum.Material.Wood, Enum.PartType.Ball)
	addHeadPart("Bird", "Beak", Vector3.new(0.20, 0.20, 0.48), CFrame.new(0, 0.10, 0.38) * CFrame.Angles(math.rad(16), 0, 0), woodDark, Enum.Material.Wood)
	addHeadPart("Bird", "Crest", Vector3.new(0.18, 0.36, 0.32), CFrame.new(0, 0.52, -0.10) * CFrame.Angles(math.rad(-32), 0, 0), woodDark, Enum.Material.Wood)
	addHeadPart("Bird", "EyeL", Vector3.new(0.11, 0.10, 0.10), CFrame.new(-0.18, 0.24, 0.24), eyeCrimson, Enum.Material.Neon, Enum.PartType.Ball, true)
	addHeadPart("Bird", "EyeR", Vector3.new(0.11, 0.10, 0.10), CFrame.new(0.18, 0.24, 0.24), eyeCrimson, Enum.Material.Neon, Enum.PartType.Ball, false)

	-- 3) Bear Head (Totem do Urso - Sangue III, rarest)
	addHeadPart("Bear", "Cranium", Vector3.new(0.78, 0.66, 0.70), CFrame.new(0, 0.22, 0), woodDark, Enum.Material.Wood)
	addHeadPart("Bear", "Muzzle", Vector3.new(0.42, 0.30, 0.28), CFrame.new(0, 0.10, 0.40), woodCarved, Enum.Material.Wood)
	addHeadPart("Bear", "EarL", Vector3.new(0.22, 0.22, 0.12), CFrame.new(-0.32, 0.56, 0.0), woodDark, Enum.Material.Wood, Enum.PartType.Cylinder)
	addHeadPart("Bear", "EarR", Vector3.new(0.22, 0.22, 0.12), CFrame.new(0.32, 0.56, 0.0), woodDark, Enum.Material.Wood, Enum.PartType.Cylinder)
	addHeadPart("Bear", "EyeL", Vector3.new(0.11, 0.08, 0.08), CFrame.new(-0.20, 0.30, 0.36), eyeCrimson, Enum.Material.Neon, Enum.PartType.Ball, true)
	addHeadPart("Bear", "EyeR", Vector3.new(0.11, 0.08, 0.08), CFrame.new(0.20, 0.30, 0.36), eyeCrimson, Enum.Material.Neon, Enum.PartType.Ball, false)

	-- 4) Rare Head (Totem das Cartas Raras)
	addHeadPart("Rare", "Skull", Vector3.new(0.58, 0.60, 0.58), CFrame.new(0, 0.20, 0), woodDark, Enum.Material.Wood)
	addHeadPart("Rare", "Halo", Vector3.new(0.92, 0.92, 0.05), CFrame.new(0, 0.24, -0.18), goldBrass, Enum.Material.Metal, Enum.PartType.Cylinder)
	addHeadPart("Rare", "HornL", Vector3.new(0.14, 0.48, 0.14), CFrame.new(-0.26, 0.58, 0) * CFrame.Angles(0, 0, math.rad(16)), goldBrass, Enum.Material.Metal)
	addHeadPart("Rare", "HornR", Vector3.new(0.14, 0.48, 0.14), CFrame.new(0.26, 0.58, 0) * CFrame.Angles(0, 0, math.rad(-16)), goldBrass, Enum.Material.Metal)
	addHeadPart("Rare", "EyeL", Vector3.new(0.10, 0.08, 0.08), CFrame.new(-0.15, 0.22, 0.30), eyeCrimson, Enum.Material.Neon, Enum.PartType.Ball, true)
	addHeadPart("Rare", "EyeR", Vector3.new(0.10, 0.08, 0.08), CFrame.new(0.15, 0.22, 0.30), eyeCrimson, Enum.Material.Neon, Enum.PartType.Ball, false)
	addHeadPart("Rare", "EyeThird", Vector3.new(0.09, 0.12, 0.08), CFrame.new(0, 0.37, 0.30), eyeCrimson, Enum.Material.Neon, Enum.PartType.Ball, false)

	-- Red dust particles swirling gently around the table & room (matching Desert dust style, crimson colored)
	for idx, pos in { Vector3.new(-2.8, 3.82, 0.30), Vector3.new(0.5, 4.15, -1.35), Vector3.new(2.9, 3.88, 0.40) } do
		local host = Instance.new("Part")
		host.Name = `AmbushRedDustHost_{idx}`
		host.Anchored = true
		host.CanCollide = false
		host.CanQuery = false
		host.Transparency = 1
		host.Size = Vector3.new(1.8, 0.8, 2.8)
		host.CFrame = CFrame.new(pos)
		host.Parent = folder

		local pe = Instance.new("ParticleEmitter")
		pe.Name = "AmbushRedDust"
		pe.Enabled = false
		pe.LightEmission = 0.65
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 68, 64)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 16, 22)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.025),
			NumberSequenceKeypoint.new(0.5, 0.07),
			NumberSequenceKeypoint.new(1, 0.02),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.25),
			NumberSequenceKeypoint.new(0.8, 0.4),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Lifetime = NumberRange.new(2.2, 3.6)
		pe.Rate = 28
		pe.Speed = NumberRange.new(0.45, 1.35)
		pe.SpreadAngle = Vector2.new(180, 35)
		pe.Acceleration = Vector3.new(0.35, 0.14, 0.12)
		pe.Parent = host
		table.insert(_dustEmitters, pe)
	end

	return folder
end

local function updateTotemTransforms()
	local baseCF = TOTEM_BASE_CF * CFrame.new(0, _slamOffsetY, 0)
	for _, entry in _baseParts do
		if entry.part.Parent then
			entry.part.CFrame = baseCF * entry.relCF
		end
	end

	local bobY = math.sin(_elapsed * 2.2) * 0.045
	local yawRad = math.sin(_elapsed * 1.15) * math.rad(7.5)
	local pitchRad = math.cos(_elapsed * 1.7) * math.rad(2.5)
	local headRootCF = baseCF * CFrame.new(0, HEAD_OFFSET_Y + bobY, 0) * CFrame.Angles(pitchRad, yawRad, 0)

	local group = _headGroups[_activeKind]
	if group then
		for _, entry in group do
			if entry.part.Parent then
				entry.part.CFrame = headRootCF * entry.relCF
			end
		end
	end
end

function AmbushSceneryController.SetActive(active: boolean, totemKind: TotemKind?, totemSigil: string?)
	local folder = ensureTotemAndProps()
	if not folder then
		return
	end

	_isActive = active
	local plaqueGui = folder:FindFirstChild("TotemSigilGui", true) :: SurfaceGui?

	if not active then
		restoreAmbushLighting()
		if _conn then
			_conn:Disconnect()
			_conn = nil
		end
		for _, entry in _baseParts do
			entry.part.Transparency = 1
		end
		for _, group in _headGroups do
			for _, entry in group do
				entry.part.Transparency = 1
			end
		end
		for _, pt in _totemEyeLights do
			pt.Enabled = false
		end
		for _, pe in _dustEmitters do
			pe.Enabled = false
			pe:Clear()
		end
		if plaqueGui then
			plaqueGui.Enabled = false
		end
		return
	end

	_activeKind = totemKind or "Wolf"
	_elapsed = 0
	_slamOffsetY = 2.2
	applyAmbushLighting()

	for _, entry in _baseParts do
		entry.part.Transparency = entry.visTr
	end
	for kind, group in _headGroups do
		local show = (kind == _activeKind)
		for _, entry in group do
			entry.part.Transparency = if show then entry.visTr else 1
		end
	end
	for _, pt in _totemEyeLights do
		pt.Enabled = true
	end
	for _, pe in _dustEmitters do
		pe.Enabled = true
	end

	if plaqueGui and _sigilPlaqueFrame then
		plaqueGui.Enabled = true
		_sigilPlaqueFrame:ClearAllChildren()
		if totemSigil and totemSigil ~= "" then
			SeloIconRenderer.DrawIcon(_sigilPlaqueFrame, totemSigil)
			for _, d in _sigilPlaqueFrame:GetDescendants() do
				if d:IsA("GuiObject") then
					d.BackgroundColor3 = Color3.fromRGB(255, 62, 62)
				elseif d:IsA("UIStroke") then
					d.Color = Color3.fromRGB(255, 76, 76)
				end
			end
		end
	end

	updateTotemTransforms()

	-- Keyframe-matched slam drop + bounce onto the table
	task.spawn(function()
		local steps = {
			{ fromY = 2.2, toY = 0.0, dur = 0.34, ease = Enum.EasingStyle.Quad, dir = Enum.EasingDirection.In },
			{ fromY = 0.0, toY = 0.14, dur = 0.12, ease = Enum.EasingStyle.Quad, dir = Enum.EasingDirection.Out },
			{ fromY = 0.14, toY = 0.0, dur = 0.12, ease = Enum.EasingStyle.Bounce, dir = Enum.EasingDirection.Out },
		}
		for _, st in steps do
			if not _isActive then return end
			local t0 = os.clock()
			while os.clock() - t0 < st.dur do
				if not _isActive then return end
				local alpha = math.clamp((os.clock() - t0) / st.dur, 0, 1)
				local eased = TweenService:GetValue(alpha, st.ease, st.dir)
				_slamOffsetY = st.fromY + (st.toY - st.fromY) * eased
				RunService.RenderStepped:Wait()
			end
			_slamOffsetY = st.toY
		end
	end)

	if not _conn then
		_conn = RunService.RenderStepped:Connect(function(dt: number)
			if not _isActive then
				return
			end
			_elapsed += dt
			updateTotemTransforms()
			local pulse = 0.5 + 0.5 * math.sin(_elapsed * 4.2)
			for _, pt in _totemEyeLights do
				if pt.Parent then
					pt.Brightness = 1.05 + pulse * 0.75
				end
			end
		end)
	end
end

function AmbushSceneryController.IsActive(): boolean
	return _isActive
end

return AmbushSceneryController
