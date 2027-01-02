--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BossConfig = require(ReplicatedStorage.Shared.Configs.BossConfig)
local DialogueController = require(script.Parent.DialogueController)

local BossVisualController = {}

export type BossEmotionMood = "Default" | "Relaxed" | "Angry" | "Sad" | "Mocking" | "Hungry"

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

type EyeRig = {
	side: number, -- -1 = Left, +1 = Right
	basePos: Vector3,
	sclera: Part,
	pupil: Part,
	upperLid: Part,
	lowerLid: Part,
	brow: Part,
	light: PointLight?,
}

type ExpressionPose = {
	openness: number,       -- sclera height multiplier
	pupilScale: number,     -- pupil size multiplier
	upperDroop: number,     -- 0 = wide open, 1 = closed
	lowerLift: number,      -- 0 = relaxed, 0.5 = squinted
	browAngleDeg: number,   -- positive inner-down (\ / angry for left eye = -angle, etc.) -> handled symmetrically via side sign
	browTiltBias: number,   -- asymmetric smirk offset
	browHeight: number,     -- vertical offset above eye center
	tremor: number,         -- intensity of shake on eyes
	glowMult: number,       -- brightness multiplier on PointLight / sclera intensity
	blinkSpeed: number,     -- seconds between blinks
}

local POSE_PRESETS: { [string]: ExpressionPose } = {
	Neutral = {
		openness = 1.0,
		pupilScale = 1.0,
		upperDroop = 0.14,
		lowerLift = 0.06,
		browAngleDeg = -6,
		browTiltBias = 0,
		browHeight = 0.14,
		tremor = 0.0,
		glowMult = 1.0,
		blinkSpeed = 3.4,
	},
	Relaxed = {
		openness = 0.88,
		pupilScale = 0.92,
		upperDroop = 0.54,
		lowerLift = 0.18,
		browAngleDeg = 4,
		browTiltBias = 0,
		browHeight = 0.08,
		tremor = 0.0,
		glowMult = 0.78,
		blinkSpeed = 4.2,
	},
	Angry = {
		openness = 1.15,
		pupilScale = 0.82,
		upperDroop = 0.24,
		lowerLift = 0.28,
		browAngleDeg = -28,
		browTiltBias = 0,
		browHeight = 0.10,
		tremor = 0.022,
		glowMult = 1.75,
		blinkSpeed = 5.5,
	},
	Sad = {
		openness = 0.92,
		pupilScale = 0.86,
		upperDroop = 0.34,
		lowerLift = 0.22,
		browAngleDeg = 24,
		browTiltBias = 0,
		browHeight = 0.13,
		tremor = 0.006,
		glowMult = 0.62,
		blinkSpeed = 2.6,
	},
	Mocking = {
		openness = 1.02,
		pupilScale = 0.95,
		upperDroop = 0.22,
		lowerLift = 0.26,
		browAngleDeg = -10,
		browTiltBias = 14,
		browHeight = 0.14,
		tremor = 0.0,
		glowMult = 1.15,
		blinkSpeed = 3.2,
	},
	Hungry = {
		openness = 1.24,
		pupilScale = 1.12,
		upperDroop = 0.04,
		lowerLift = 0.04,
		browAngleDeg = -12,
		browTiltBias = 4,
		browHeight = 0.17,
		tremor = 0.010,
		glowMult = 1.35,
		blinkSpeed = 4.4,
	},
}

local SIN_DEFAULT_MOOD: { [string]: BossEmotionMood } = {
	Sloth = "Relaxed",
	Gluttony = "Hungry",
	Envy = "Mocking",
	Greed = "Mocking",
	Lust = "Relaxed",
	Pride = "Default",
	Wrath = "Angry",
}

local _active = false
local _conn: RBXScriptConnection? = nil
local _elapsed = 0
local _phase2Boost = false
local _activeSinId: string? = nil
local _activeSinColor: Color3? = nil
local _currentMood: BossEmotionMood = "Default"
local _eyeRigs: { EyeRig } = {}
local _extraEyes: { { part: BasePart, basePos: Vector3, baseSize: Vector3 } } = {}
local _savedLighting: SavedLightingState? = nil

-- Smoothed animation values
local _curOpen = 1.0
local _curPupil = 1.0
local _curDroop = 0.14
local _curLower = 0.06
local _curBrowAng = -6
local _curBrowBias = 0
local _curBrowH = 0.14
local _curTremor = 0
local _curGlow = 1.0
local _blinkTimer = 2.5

local function getBossModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end
	local boss = room:FindFirstChild("BossEntity")
	return if boss and boss:IsA("Model") then boss else nil
end

local function ensureExpressiveEyeRigs(boss: Model, color: Color3): { EyeRig }
	local existing = boss:FindFirstChild("ExpressiveBossEyes")
	if existing then
		existing:Destroy()
	end
	table.clear(_eyeRigs)

	local folder = Instance.new("Model")
	folder.Name = "ExpressiveBossEyes"
	folder.Parent = boss

	local lidColor = Color3.fromRGB(7, 6, 9)
	local browColor = color:Lerp(Color3.fromRGB(16, 12, 18), 0.72)

	for _, side in { -1, 1 } do
		local basePos = Vector3.new(side * 0.34, 5.44, -2.84)

		local sclera = Instance.new("Part")
		sclera.Name = if side < 0 then "BossExprSclera_L" else "BossExprSclera_R"
		sclera.Anchored = true
		sclera.CanCollide = false
		sclera.CanQuery = false
		sclera.CastShadow = false
		sclera.Shape = Enum.PartType.Ball
		sclera.Material = Enum.Material.Neon
		sclera.Color = color
		sclera.Size = Vector3.new(0.32, 0.22, 0.14)
		sclera.CFrame = CFrame.new(basePos)
		sclera.Parent = folder

		local pupil = Instance.new("Part")
		pupil.Name = if side < 0 then "BossExprPupil_L" else "BossExprPupil_R"
		pupil.Anchored = true
		pupil.CanCollide = false
		pupil.CanQuery = false
		pupil.CastShadow = false
		pupil.Shape = Enum.PartType.Ball
		pupil.Material = Enum.Material.SmoothPlastic
		pupil.Color = Color3.fromRGB(10, 8, 14)
		pupil.Size = Vector3.new(0.11, 0.11, 0.09)
		pupil.CFrame = CFrame.new(basePos + Vector3.new(0, 0, 0.055))
		pupil.Parent = folder

		local upperLid = Instance.new("Part")
		upperLid.Name = if side < 0 then "BossExprUpperLid_L" else "BossExprUpperLid_R"
		upperLid.Anchored = true
		upperLid.CanCollide = false
		upperLid.CanQuery = false
		upperLid.CastShadow = false
		upperLid.Material = Enum.Material.SmoothPlastic
		upperLid.Color = lidColor
		upperLid.Size = Vector3.new(0.38, 0.20, 0.17)
		upperLid.CFrame = CFrame.new(basePos + Vector3.new(0, 0.13, 0.02))
		upperLid.Parent = folder

		local lowerLid = Instance.new("Part")
		lowerLid.Name = if side < 0 then "BossExprLowerLid_L" else "BossExprLowerLid_R"
		lowerLid.Anchored = true
		lowerLid.CanCollide = false
		lowerLid.CanQuery = false
		lowerLid.CastShadow = false
		lowerLid.Material = Enum.Material.SmoothPlastic
		lowerLid.Color = lidColor
		lowerLid.Size = Vector3.new(0.36, 0.14, 0.16)
		lowerLid.CFrame = CFrame.new(basePos + Vector3.new(0, -0.14, 0.02))
		lowerLid.Parent = folder

		local brow = Instance.new("Part")
		brow.Name = if side < 0 then "BossExprBrow_L" else "BossExprBrow_R"
		brow.Anchored = true
		brow.CanCollide = false
		brow.CanQuery = false
		brow.CastShadow = false
		brow.Material = Enum.Material.SmoothPlastic
		brow.Color = browColor
		brow.Size = Vector3.new(0.38, 0.05, 0.16)
		brow.CFrame = CFrame.new(basePos + Vector3.new(0, 0.15, 0.04))
		brow.Parent = folder

		local eyeLight: PointLight? = nil
		if side < 0 then
			local pt = Instance.new("PointLight")
			pt.Name = "BossExprEyeLight"
			pt.Color = color
			pt.Brightness = 1.4
			pt.Range = 5.5
			pt.Parent = sclera
			eyeLight = pt
		end

		table.insert(_eyeRigs, {
			side = side,
			basePos = basePos,
			sclera = sclera,
			pupil = pupil,
			upperLid = upperLid,
			lowerLid = lowerLid,
			brow = brow,
			light = eyeLight,
		})
	end

	return _eyeRigs
end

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

local function ensureSavedLighting(): SavedLightingState
	if _savedLighting then
		return _savedLighting
	end
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	local spot, keyPoint, boardPoint = getRoomLights()

	local saved: SavedLightingState = {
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
	_savedLighting = saved
	return saved
end

local function applyBossEnvironmentColor(color: Color3, phase2: boolean)
	ensureSavedLighting()
	local ti = TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local envTint = Color3.fromRGB(255, 244, 236):Lerp(color, if phase2 then 0.68 else 0.56)
	DialogueController.SetRestingTint(envTint)

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		TweenService:Create(cc, ti, {
			TintColor = envTint,
			Contrast = if phase2 then 0.24 else 0.20,
		}):Play()
	end

	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if atm then
		local atmTint = Color3.fromRGB(10, 8, 12):Lerp(color, if phase2 then 0.42 else 0.30)
		local decayTint = Color3.fromRGB(6, 5, 8):Lerp(color, if phase2 then 0.35 else 0.24)
		TweenService:Create(atm, ti, { Color = atmTint, Decay = decayTint }):Play()
	end

	local darkAmb = Color3.fromRGB(8, 7, 10):Lerp(color, if phase2 then 0.34 else 0.24)
	TweenService:Create(Lighting, ti, {
		Ambient = darkAmb,
		OutdoorAmbient = darkAmb,
	}):Play()

	local lightCol = color:Lerp(Color3.new(1, 1, 1), 0.16)
	local spot, keyPoint, boardPoint = getRoomLights()
	if spot then
		local saved = _savedLighting
		local baseBri = if saved and saved.spotBrightness then saved.spotBrightness else spot.Brightness
		TweenService:Create(spot, ti, {
			Color = lightCol,
			Brightness = if phase2 then baseBri * 1.18 else baseBri * 1.05,
		}):Play()
	end
	if keyPoint then
		TweenService:Create(keyPoint, ti, { Color = lightCol }):Play()
	end
	if boardPoint then
		TweenService:Create(boardPoint, ti, { Color = lightCol }):Play()
	end
end

local function restoreEnvironmentColor()
	DialogueController.SetRestingTint(nil)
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

function BossVisualController.InferEmotionFromLine(sinId: string?, lineText: string, isAngryFlag: boolean): BossEmotionMood
	local lower = string.lower(lineText)

	-- Check Sadness cues BEFORE exclamation/scream checks so tearful shouts ("Não... olhe para mim... Eu só queria ser como você...") read as Sad
	local sadKeywords = {
		"não... olhe", "queria ser", "só queria", "meu ouro", "minhas moedas",
		"dói", "perdi", "infelizmente", "triste", "desculp", "esforçar",
		"adeus", "fim", "sentir como é", "banquete modesto", "realmente meu",
	}
	for _, kw in sadKeywords do
		if string.find(lower, kw, 1, true) then
			return "Sad"
		end
	end

	-- Relaxed / sleepy cues (especially Sloth)
	local relaxedKeywords = {
		"dorm", "sono", "bons sonhos", "preguiç", "descans", "relax", "bocej", "calma",
	}
	for _, kw in relaxedKeywords do
		if string.find(lower, kw, 1, true) then
			return "Relaxed"
		end
	end

	-- Angry shout / fury cues (e.g. Envy Phase 2 "TUDO É MEU!!", Wrath, Debt rage)
	local angryKeywords = {
		"tudo é meu", "preciso delas", "juros dobraram", "pagará", "raiva",
		"ódio", "fúria", "esmag", "destru", "!!", "maldit", "pague",
	}
	if isAngryFlag then
		return "Angry"
	end
	for _, kw in angryKeywords do
		if string.find(lower, kw, 1, true) then
			return "Angry"
		end
	end

	-- Hungry / Gluttony feast cues
	local hungryKeywords = {
		"fome", "devor", "banquete", "comer", "carne", "sabor", "apetite", "delícia",
	}
	for _, kw in hungryKeywords do
		if string.find(lower, kw, 1, true) then
			return "Hungry"
		end
	end

	-- Mocking / teasing cues
	local mockKeywords = {
		"oh, que pena", "que pena", "lembra", "espelho", "reflexo", "haha", "hehe", "negócio", "?",
	}
	for _, kw in mockKeywords do
		if string.find(lower, kw, 1, true) then
			return "Mocking"
		end
	end

	return if sinId and SIN_DEFAULT_MOOD[sinId] then SIN_DEFAULT_MOOD[sinId] else "Default"
end

function BossVisualController.SetMood(mood: BossEmotionMood)
	_currentMood = mood
end

local function getTargetPose(): ExpressionPose
	local key: string = _currentMood
	if key == "Default" then
		local sinDefault = if _activeSinId then SIN_DEFAULT_MOOD[_activeSinId] else nil
		key = if sinDefault and sinDefault ~= "Default" then sinDefault else "Neutral"
	end
	return POSE_PRESETS[key] or POSE_PRESETS.Neutral
end

function BossVisualController.Show(sinId: string)
	local def = BossConfig.Get(sinId)
	local color = if def then def.color else Color3.fromRGB(255, 210, 140)
	_activeSinId = sinId
	_activeSinColor = color
	_currentMood = SIN_DEFAULT_MOOD[sinId] or "Default"
	applyBossEnvironmentColor(color, false)

	local boss = getBossModel()
	if not boss then
		return
	end

	_active = true
	_phase2Boost = false
	_blinkTimer = if _currentMood == "Relaxed" then 1.8 else 3.0
	table.clear(_extraEyes)

	for _, desc in boss:GetDescendants() do
		if desc:IsA("BasePart") then
			if desc.Name == "ShroudCore" then
				desc.Transparency = 0.08
			elseif string.sub(desc.Name, 1, 8) == "BossEye_" then
				desc.Color = color
				-- Replace legacy static blobs 1 & 2 with the full expressive rig; hide 3..5 until Phase 2
				desc.Transparency = 1
				table.insert(_extraEyes, { part = desc, basePos = desc.Position, baseSize = desc.Size })
			end
		end
	end

	ensureExpressiveEyeRigs(boss, color)

	local bossName = if def then string.upper(def.name) else ""
	DialogueController.SetOnLineEvent(function(speakerName: string, line: string, isAngry: boolean)
		if not _active then
			return
		end
		if bossName ~= "" and string.upper(speakerName) == bossName then
			local inferred = BossVisualController.InferEmotionFromLine(_activeSinId, line, isAngry)
			BossVisualController.SetMood(inferred)
		end
	end, function()
		if _active and _activeSinId then
			BossVisualController.SetMood(SIN_DEFAULT_MOOD[_activeSinId] or "Default")
		end
	end)

	if not _conn then
		_conn = RunService.Heartbeat:Connect(function(dt: number)
			if not _active then
				return
			end
			_elapsed += dt
			local pose = getTargetPose()
			local lerpAlpha = math.min(1, dt * 8.0)

			_curOpen += (pose.openness - _curOpen) * lerpAlpha
			_curPupil += (pose.pupilScale - _curPupil) * lerpAlpha
			_curDroop += (pose.upperDroop - _curDroop) * lerpAlpha
			_curLower += (pose.lowerLift - _curLower) * lerpAlpha
			_curBrowAng += (pose.browAngleDeg - _curBrowAng) * lerpAlpha
			_curBrowBias += (pose.browTiltBias - _curBrowBias) * lerpAlpha
			_curBrowH += (pose.browHeight - _curBrowH) * lerpAlpha
			_curTremor += (pose.tremor - _curTremor) * lerpAlpha
			_curGlow += (pose.glowMult - _curGlow) * lerpAlpha

			-- Natural blink timer (Sloth blinks slower and holds closed slightly longer)
			_blinkTimer -= dt
			local blinkAmt = 0
			local blinkDur = if _currentMood == "Relaxed" then 0.22 else 0.14
			if _blinkTimer <= 0 then
				if _blinkTimer > -blinkDur then
					local p = -_blinkTimer / blinkDur
					blinkAmt = math.sin(p * math.pi)
				else
					_blinkTimer = pose.blinkSpeed + math.random() * 2.2
				end
			end

			local cam = Workspace.CurrentCamera
			local vp = if cam and cam.ViewportSize.X > 0 then cam.ViewportSize else Vector2.new(1280, 720)
			local m = UserInputService:GetMouseLocation()
			local nx = math.clamp((m.X / vp.X) * 2 - 1, -1, 1)
			local ny = math.clamp((m.Y / vp.Y) * 2 - 1, -1, 1)

			local floatSpeed = if _phase2Boost then 2.6 else 1.4
			local swayX = math.sin(_elapsed * floatSpeed) * 0.045
			local swayY = math.cos(_elapsed * (floatSpeed * 0.85)) * 0.032
			local effectiveDroop = math.clamp(_curDroop + blinkAmt * (1 - _curDroop), 0, 1)
			local sadOffsetY = if _currentMood == "Sad" then -0.018 else 0

			for _, rig in _eyeRigs do
				local tx = (math.random() - 0.5) * _curTremor
				local ty = (math.random() - 0.5) * _curTremor
				local center = rig.basePos + Vector3.new(swayX + tx, swayY + ty, 0)

				local sclH = math.max(0.03, 0.22 * _curOpen * (1 - blinkAmt * 0.88))
				rig.sclera.Size = Vector3.new(0.32, sclH, 0.14)
				rig.sclera.CFrame = CFrame.new(center)
				if _activeSinColor then
					local intensityScale = if _currentMood == "Sad" then 0.65 elseif _currentMood == "Angry" then 1.0 else 0.92
					rig.sclera.Color = _activeSinColor:Lerp(Color3.new(1, 1, 1), if _currentMood == "Angry" then 0.25 else 0.06)
						:Lerp(Color3.new(0, 0, 0), 1 - intensityScale)
				end

				local pSz = 0.11 * _curPupil
				local pupilScaleY = math.max(0.02, pSz * (1 - blinkAmt * 0.88))
				rig.pupil.Size = Vector3.new(pSz, pupilScaleY, 0.09)
				rig.pupil.CFrame = CFrame.new(center + Vector3.new(nx * 0.075, -ny * 0.045 + sadOffsetY, 0.062))

				-- Upper Eyelid drops down to cover sclera smoothly + angles with mood (Sloth relaxed vs Angry \/ vs Sad /\)
				local browDeg = (_curBrowAng + (if rig.side > 0 then _curBrowBias else 0)) * (-rig.side)
				local upperY = (0.145 - effectiveDroop * 0.135)
				rig.upperLid.Size = Vector3.new(0.38, 0.12 + effectiveDroop * 0.11, 0.17)
				rig.upperLid.CFrame = CFrame.new(center + Vector3.new(0, upperY, 0.025)) * CFrame.Angles(0, 0, math.rad(browDeg * 0.72))

				-- Lower Eyelid lifts slightly on squinting / smiling / sadness
				local lowerY = -0.135 + _curLower * 0.08
				rig.lowerLid.CFrame = CFrame.new(center + Vector3.new(0, lowerY, 0.025))

				-- Expressive Brow Ridge above upper lid
				local browY = _curBrowH - effectiveDroop * 0.04 + 0.04
				rig.brow.CFrame = CFrame.new(center + Vector3.new(0, browY, 0.045)) * CFrame.Angles(0, 0, math.rad(browDeg))

				if rig.light then
					rig.light.Brightness = (if _phase2Boost then 1.9 else 1.4) * _curGlow
				end
			end

			-- Secondary background multi-eyes appear faintly in Phase 2
			if _phase2Boost then
				for idx, ee in _extraEyes do
					if idx > 2 then
						local pulse = 0.25 + 0.2 * math.sin(_elapsed * 3.0 + idx)
						ee.part.Transparency = pulse
						ee.part.Position = ee.basePos + Vector3.new(swayX * 1.4 + nx * 0.08, swayY * 1.4 - ny * 0.06, 0)
					end
				end
			end
		end)
	end
end

function BossVisualController.TriggerPhase2()
	_phase2Boost = true
	if _activeSinColor then
		applyBossEnvironmentColor(_activeSinColor, true)
	end
	if _activeSinId == "Envy" or _activeSinId == "Wrath" or _activeSinId == "Greed" then
		BossVisualController.SetMood("Angry")
	end
	for idx, ee in _extraEyes do
		if idx > 2 then
			ee.part.Size = ee.baseSize * 1.15
			TweenService:Create(ee.part, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Transparency = 0.25,
			}):Play()
		end
	end
end

function BossVisualController.Hide()
	_active = false
	_activeSinId = nil
	_activeSinColor = nil
	DialogueController.SetOnLineEvent(nil, nil)
	restoreEnvironmentColor()
	if _conn then
		_conn:Disconnect()
		_conn = nil
	end
	local boss = getBossModel()
	if not boss then
		return
	end
	local expr = boss:FindFirstChild("ExpressiveBossEyes")
	if expr then
		expr:Destroy()
	end
	table.clear(_eyeRigs)
	for _, ee in _extraEyes do
		ee.part.Transparency = 1
		ee.part.Size = ee.baseSize
	end
	table.clear(_extraEyes)
	for _, desc in boss:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Transparency = 1
		end
	end
end

return BossVisualController
