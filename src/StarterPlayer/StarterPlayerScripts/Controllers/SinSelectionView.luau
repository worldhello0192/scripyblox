--!strict

-- 7 Floating Sin Cards start sequence: after Difficulty + Starter Deck confirmation,
-- fades to pitch black, displays 7 floating sin-colored cards (Bear=Sloth, Boar=Gluttony,
-- Serpent=Envy, Fox=Greed, Goat=Lust, Lion=Pride, Dragon=Wrath). Choosing an unlocked sin
-- slides the other 6 downward, burns the chosen card in intense fire, then reveals the
-- server-rolled unique sin deck pack before opening that Sin's map.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local MapConfig = require(ReplicatedStorage.Shared.Configs.MapConfig)
local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CardView = require(script.Parent.CardView)
local GamepadController = require(script.Parent.GamepadController)
local SeloJournalController = require(script.Parent.SeloJournalController)

type CardInstance = GameTypes.CardInstance

type SinCardSpec = {
	id: string,
	name: string,
	articleName: string,
	animalLabel: string,
	animalMotif: string,
	lightColor: Color3,
	darkColor: Color3,
	glowAccent: Color3,
	unlocked: boolean,
	highlightGold: boolean?,
}

local SIN_SPECS: { SinCardSpec } = {
	{
		id = "Sloth",
		name = "PREGUIÇA",
		articleName = "da Preguiça",
		animalLabel = "URSO",
		animalMotif = "Bear",
		lightColor = Color3.fromRGB(112, 238, 142),
		darkColor = Color3.fromRGB(18, 80, 40),
		glowAccent = Color3.fromRGB(84, 218, 122),
		unlocked = MapConfig.IsSinUnlocked("Sloth"),
	},
	{
		id = "Gluttony",
		name = "GULA",
		articleName = "da Gula",
		animalLabel = "JAVALI",
		animalMotif = "Boar",
		lightColor = Color3.fromRGB(253, 230, 98),
		darkColor = Color3.fromRGB(106, 75, 8),
		glowAccent = Color3.fromRGB(246, 206, 62),
		unlocked = MapConfig.IsSinUnlocked("Gluttony"),
	},
	{
		id = "Envy",
		name = "INVEJA",
		articleName = "da Inveja",
		animalLabel = "SERPENTE",
		animalMotif = "Serpent",
		lightColor = Color3.fromRGB(198, 130, 255),
		darkColor = Color3.fromRGB(54, 16, 88),
		glowAccent = Color3.fromRGB(178, 96, 250),
		unlocked = MapConfig.IsSinUnlocked("Envy"),
	},
	{
		id = "Greed",
		name = "AVAREZA",
		articleName = "da Avareza",
		animalLabel = "RAPOSA",
		animalMotif = "Fox",
		lightColor = Color3.fromRGB(255, 240, 116),
		darkColor = Color3.fromRGB(154, 104, 4),
		glowAccent = Color3.fromRGB(255, 218, 72),
		unlocked = MapConfig.IsSinUnlocked("Greed"),
		highlightGold = true,
	},
	{
		id = "Lust",
		name = "LUXÚRIA",
		articleName = "da Luxúria",
		animalLabel = "BODE",
		animalMotif = "Goat",
		lightColor = Color3.fromRGB(255, 120, 180),
		darkColor = Color3.fromRGB(94, 18, 52),
		glowAccent = Color3.fromRGB(228, 86, 152),
		unlocked = MapConfig.IsSinUnlocked("Lust"),
	},
	{
		id = "Pride",
		name = "ORGULHO",
		articleName = "do Orgulho",
		animalLabel = "LEÃO",
		animalMotif = "Lion",
		lightColor = Color3.fromRGB(255, 164, 66),
		darkColor = Color3.fromRGB(114, 43, 6),
		glowAccent = Color3.fromRGB(250, 138, 42),
		unlocked = MapConfig.IsSinUnlocked("Pride"),
	},
	{
		id = "Wrath",
		name = "IRA",
		articleName = "da Ira",
		animalLabel = "DRAGÃO",
		animalMotif = "Dragon",
		lightColor = Color3.fromRGB(255, 86, 86),
		darkColor = Color3.fromRGB(92, 12, 16),
		glowAccent = Color3.fromRGB(240, 62, 62),
		unlocked = MapConfig.IsSinUnlocked("Wrath"),
	},
}

local SinSelectionView = {}
local _open = false

function SinSelectionView.IsOpen(): boolean
	return _open
end

local function drawSinAnimalEmblem(parent: Frame, motif: string, brightCol: Color3, zBase: number)
	local function part(sz: UDim2, pos: UDim2, rot: number, col: Color3, round: boolean?, zOff: number?)
		local f = Instance.new("Frame")
		f.Size = sz
		f.Position = pos
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Rotation = rot
		f.BackgroundColor3 = col
		f.BorderSizePixel = 0
		f.ZIndex = zBase + (zOff or 0)
		f.Parent = parent
		if round then
			Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
		end
		return f
	end

	local ink = Color3.fromRGB(14, 10, 10)
	local eye = Color3.fromRGB(255, 250, 224)

	if motif == "Bear" then
		-- Sloth Bear: heavy shoulders, small round ears, fierce broad head
		part(UDim2.fromScale(0.76, 0.34), UDim2.fromScale(0.50, 0.78), 0, ink, true, 0)
		part(UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.28, 0.28), 0, brightCol, true, 1)
		part(UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.72, 0.28), 0, brightCol, true, 1)
		part(UDim2.fromScale(0.58, 0.50), UDim2.fromScale(0.50, 0.50), 0, ink, true, 2)
		part(UDim2.fromScale(0.48, 0.40), UDim2.fromScale(0.50, 0.50), 0, brightCol, true, 3)
		part(UDim2.fromScale(0.26, 0.18), UDim2.fromScale(0.50, 0.58), 0, ink, true, 4)
		part(UDim2.fromScale(0.08, 0.06), UDim2.fromScale(0.39, 0.42), 0, eye, true, 5)
		part(UDim2.fromScale(0.08, 0.06), UDim2.fromScale(0.61, 0.42), 0, eye, true, 5)
	elseif motif == "Boar" then
		-- Gluttony Boar: stout snout, floppy ears, twin upward tusks
		part(UDim2.fromScale(0.22, 0.24), UDim2.fromScale(0.25, 0.28), -28, brightCol, true, 1)
		part(UDim2.fromScale(0.22, 0.24), UDim2.fromScale(0.75, 0.28), 28, brightCol, true, 1)
		part(UDim2.fromScale(0.64, 0.50), UDim2.fromScale(0.50, 0.52), 0, ink, true, 2)
		part(UDim2.fromScale(0.54, 0.42), UDim2.fromScale(0.50, 0.52), 0, brightCol, true, 3)
		part(UDim2.fromScale(0.30, 0.22), UDim2.fromScale(0.50, 0.60), 0, ink, true, 4)
		part(UDim2.fromScale(0.07, 0.10), UDim2.fromScale(0.43, 0.60), 0, brightCol, true, 5)
		part(UDim2.fromScale(0.07, 0.10), UDim2.fromScale(0.57, 0.60), 0, brightCol, true, 5)
		part(UDim2.fromScale(0.08, 0.20), UDim2.fromScale(0.30, 0.64), -28, eye, false, 5)
		part(UDim2.fromScale(0.08, 0.20), UDim2.fromScale(0.70, 0.64), 28, eye, false, 5)
		part(UDim2.fromScale(0.07, 0.06), UDim2.fromScale(0.37, 0.42), 14, ink, true, 5)
		part(UDim2.fromScale(0.07, 0.06), UDim2.fromScale(0.63, 0.42), -14, ink, true, 5)
	elseif motif == "Serpent" then
		-- Envy Serpent: coiled S-curve viper + diamond head + forked tongue
		part(UDim2.fromScale(0.56, 0.18), UDim2.fromScale(0.50, 0.78), 0, brightCol, true, 1)
		part(UDim2.fromScale(0.44, 0.16), UDim2.fromScale(0.46, 0.62), -10, brightCol, true, 2)
		part(UDim2.fromScale(0.14, 0.34), UDim2.fromScale(0.54, 0.46), 14, brightCol, true, 2)
		part(UDim2.fromScale(0.32, 0.24), UDim2.fromScale(0.50, 0.28), 0, ink, true, 3)
		part(UDim2.fromScale(0.24, 0.18), UDim2.fromScale(0.50, 0.28), 0, brightCol, true, 4)
		part(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.43, 0.26), 0, eye, true, 5)
		part(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.57, 0.26), 0, eye, true, 5)
		part(UDim2.fromScale(0.05, 0.14), UDim2.fromScale(0.50, 0.42), 0, Color3.fromRGB(255, 86, 128), false, 5)
	elseif motif == "Fox" then
		-- Greed Fox: tall pointed ears, sleek diamond face, glowing slit eyes
		part(UDim2.fromScale(0.18, 0.34), UDim2.fromScale(0.30, 0.26), -18, brightCol, false, 1)
		part(UDim2.fromScale(0.18, 0.34), UDim2.fromScale(0.70, 0.26), 18, brightCol, false, 1)
		part(UDim2.fromScale(0.58, 0.40), UDim2.fromScale(0.50, 0.50), 0, ink, true, 2)
		part(UDim2.fromScale(0.46, 0.34), UDim2.fromScale(0.50, 0.48), 0, brightCol, true, 3)
		part(UDim2.fromScale(0.24, 0.26), UDim2.fromScale(0.50, 0.68), 45, brightCol, false, 3)
		part(UDim2.fromScale(0.10, 0.08), UDim2.fromScale(0.50, 0.78), 0, ink, true, 4)
		part(UDim2.fromScale(0.12, 0.06), UDim2.fromScale(0.38, 0.48), 18, ink, true, 5)
		part(UDim2.fromScale(0.12, 0.06), UDim2.fromScale(0.62, 0.48), -18, ink, true, 5)
		part(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.39, 0.48), 0, eye, true, 6)
		part(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.61, 0.48), 0, eye, true, 6)
	elseif motif == "Goat" then
		-- Lust Goat: long swept curved horns, narrow skull, glowing vertical eyes
		part(UDim2.fromScale(0.12, 0.42), UDim2.fromScale(0.30, 0.24), -32, brightCol, true, 1)
		part(UDim2.fromScale(0.12, 0.42), UDim2.fromScale(0.70, 0.24), 32, brightCol, true, 1)
		part(UDim2.fromScale(0.44, 0.50), UDim2.fromScale(0.50, 0.56), 0, ink, true, 2)
		part(UDim2.fromScale(0.36, 0.42), UDim2.fromScale(0.50, 0.56), 0, brightCol, true, 3)
		part(UDim2.fromScale(0.10, 0.16), UDim2.fromScale(0.50, 0.80), 0, brightCol, true, 2)
		part(UDim2.fromScale(0.09, 0.05), UDim2.fromScale(0.40, 0.48), 0, ink, true, 5)
		part(UDim2.fromScale(0.09, 0.05), UDim2.fromScale(0.60, 0.48), 0, ink, true, 5)
	elseif motif == "Lion" then
		-- Pride Lion: radiant spiked mane framing proud feline crown
		for a = 0, 7 do
			local ang = math.rad(a * 45)
			part(
				UDim2.fromScale(0.28, 0.28),
				UDim2.fromScale(0.50 + math.cos(ang) * 0.24, 0.50 + math.sin(ang) * 0.24),
				a * 45,
				brightCol,
				true,
				1
			)
		end
		part(UDim2.fromScale(0.46, 0.46), UDim2.fromScale(0.50, 0.50), 0, ink, true, 2)
		part(UDim2.fromScale(0.34, 0.34), UDim2.fromScale(0.50, 0.50), 0, brightCol, true, 3)
		part(UDim2.fromScale(0.08, 0.06), UDim2.fromScale(0.41, 0.45), 10, eye, true, 5)
		part(UDim2.fromScale(0.08, 0.06), UDim2.fromScale(0.59, 0.45), -10, eye, true, 5)
		part(UDim2.fromScale(0.12, 0.08), UDim2.fromScale(0.50, 0.57), 0, ink, true, 5)
	else
		-- Wrath Dragon: flared wings, horned fierce skull, burning eyes
		part(UDim2.fromScale(0.42, 0.26), UDim2.fromScale(0.24, 0.44), -32, brightCol, false, 1)
		part(UDim2.fromScale(0.42, 0.26), UDim2.fromScale(0.76, 0.44), 32, brightCol, false, 1)
		part(UDim2.fromScale(0.12, 0.30), UDim2.fromScale(0.36, 0.22), -24, eye, false, 2)
		part(UDim2.fromScale(0.12, 0.30), UDim2.fromScale(0.64, 0.22), 24, eye, false, 2)
		part(UDim2.fromScale(0.40, 0.42), UDim2.fromScale(0.50, 0.52), 45, ink, false, 3)
		part(UDim2.fromScale(0.32, 0.34), UDim2.fromScale(0.50, 0.52), 45, brightCol, false, 4)
		part(UDim2.fromScale(0.09, 0.06), UDim2.fromScale(0.40, 0.48), 22, eye, true, 5)
		part(UDim2.fromScale(0.09, 0.06), UDim2.fromScale(0.60, 0.48), -22, eye, true, 5)
	end
end

local function spawnBurnEmbers(parent: Instance, centerPos: UDim2, colorA: Color3, colorB: Color3, count: number)
	for i = 1, count do
		local spark = Instance.new("Frame")
		local sizePx = math.random(4, 12)
		spark.Size = UDim2.fromOffset(sizePx, sizePx)
		spark.AnchorPoint = Vector2.new(0.5, 0.5)
		spark.Position = UDim2.new(
			centerPos.X.Scale + (math.random() - 0.5) * 0.14,
			centerPos.X.Offset,
			centerPos.Y.Scale + (math.random() - 0.5) * 0.16,
			centerPos.Y.Offset
		)
		spark.BackgroundColor3 = colorA:Lerp(colorB, math.random())
		spark.BackgroundTransparency = 0.05
		spark.BorderSizePixel = 0
		spark.Rotation = math.random(0, 360)
		spark.ZIndex = 45
		spark.Parent = parent
		Instance.new("UICorner", spark).CornerRadius = UDim.new(1, 0)

		local dur = 0.55 + math.random() * 0.55
		local targetPos = UDim2.new(
			spark.Position.X.Scale + (math.random() - 0.5) * 0.22,
			0,
			spark.Position.Y.Scale - (0.14 + math.random() * 0.24),
			0
		)
		local tw = TweenService:Create(
			spark,
			TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				Position = targetPos,
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(1, 1),
				Rotation = spark.Rotation + math.random(-140, 140),
			}
		)
		tw:Play()
		task.delay(dur + 0.05, function()
			if spark.Parent then
				spark:Destroy()
			end
		end)
	end
end

type SinSlot = {
	spec: SinCardSpec,
	btn: TextButton,
	scale: UIScale,
	faceFrame: Frame,
	glowFrame: Frame,
	ringGrad: UIGradient,
	stroke: UIStroke,
	baseX: number,
	baseY: number,
	phase: number,
}

type RevealSlot = {
	btn: TextButton,
	baseXOff: number,
	baseYOff: number,
	phase: number,
	landed: boolean,
	hovered: boolean,
	auraFrame: Frame,
	auraGrad: UIGradient,
}

local function spawnAmbientSinMote(parent: Instance, colorA: Color3, colorB: Color3)
	local mote = Instance.new("Frame")
	local sz = math.random(3, 6)
	mote.Size = UDim2.fromOffset(sz, sz)
	mote.AnchorPoint = Vector2.new(0.5, 0.5)
	local sx = 0.08 + math.random() * 0.84
	local sy = 0.25 + math.random() * 0.52
	mote.Position = UDim2.fromScale(sx, sy)
	mote.BackgroundColor3 = colorA:Lerp(colorB, math.random())
	mote.BackgroundTransparency = 0.35 + math.random() * 0.25
	mote.BorderSizePixel = 0
	mote.ZIndex = 18
	mote.Parent = parent
	Instance.new("UICorner", mote).CornerRadius = UDim.new(1, 0)

	local dur = 1.1 + math.random() * 0.8
	local tw = TweenService:Create(mote, TweenInfo.new(dur, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		Position = UDim2.fromScale(sx + (math.random() - 0.5) * 0.06, sy - (0.08 + math.random() * 0.12)),
		BackgroundTransparency = 1,
	})
	tw:Play()
	task.delay(dur + 0.05, function()
		if mote.Parent then
			mote:Destroy()
		end
	end)
end

--[=[
	Plays the full 7-Sin-Card pitch-black selection screen, burn animation, and revealed sin deck pack.
	Returns the confirmed RunMapState from the server (or nil on failure).
]=]
function SinSelectionView.Play(): GameTypes.RunMapState?
	if _open then
		return nil
	end
	_open = true

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local selectFn = RemoteRegistry.GetFunction("SelectStartingSin")

	-- Non-interactive pitch black backdrop (covers full viewport including notch/inset)
	local bgGui = Instance.new("ScreenGui")
	bgGui.Name = "SinSelectionBackdropGui"
	bgGui.ResetOnSpawn = false
	bgGui.IgnoreGuiInset = true
	bgGui.ScreenInsets = Enum.ScreenInsets.None
	bgGui.DisplayOrder = 42
	bgGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	bgGui.Parent = playerGui

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	bg.BackgroundTransparency = 1
	bg.BorderSizePixel = 0
	bg.Parent = bgGui

	-- Interactive safe-area overlay
	local uiGui = Instance.new("ScreenGui")
	uiGui.Name = "SinSelectionGui"
	uiGui.ResetOnSpawn = false
	uiGui.IgnoreGuiInset = false
	uiGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	uiGui.DisplayOrder = 43
	uiGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	uiGui.Parent = playerGui

	local root = Instance.new("Frame")
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Parent = uiGui
	GamepadController.EnsureGroup(root)

	local header = Instance.new("TextLabel")
	header.Name = "SinHeader"
	header.Size = UDim2.fromScale(0.90, 0.095)
	header.Position = UDim2.fromScale(0.5, 0.075)
	header.AnchorPoint = Vector2.new(0.5, 0.5)
	header.BackgroundTransparency = 1
	header.Font = ThemeConfig.Fonts.Mono
	header.Text = "ESCOLHA O SEU PECADO"
	header.TextColor3 = Color3.fromRGB(246, 236, 214)
	header.TextStrokeColor3 = Color3.fromRGB(8, 6, 8)
	header.TextStrokeTransparency = 0.15
	header.TextTransparency = 1
	header.TextScaled = true
	header.ZIndex = 15
	header.Parent = root
	local hConstraint = Instance.new("UITextSizeConstraint")
	hConstraint.MaxTextSize = 42
	hConstraint.MinTextSize = 22
	hConstraint.Parent = header

	local promptBar = Instance.new("Frame")
	promptBar.Name = "PromptBar"
	promptBar.Size = UDim2.fromScale(0.84, 0.135)
	promptBar.Position = UDim2.fromScale(0.5, 0.875)
	promptBar.AnchorPoint = Vector2.new(0.5, 0.5)
	promptBar.BackgroundColor3 = Color3.fromRGB(16, 12, 16)
	promptBar.BackgroundTransparency = 0.18
	promptBar.BorderSizePixel = 0
	promptBar.ZIndex = 25
	promptBar.Parent = root
	Instance.new("UICorner", promptBar).CornerRadius = UDim.new(0, 8)
	local pStroke = Instance.new("UIStroke")
	pStroke.Color = Color3.fromRGB(140, 118, 92)
	pStroke.Thickness = 2
	pStroke.Transparency = 0.18
	pStroke.Parent = promptBar

	local speakerLabel = Instance.new("TextLabel")
	speakerLabel.Size = UDim2.fromScale(0.94, 0.28)
	speakerLabel.Position = UDim2.fromScale(0.5, 0.23)
	speakerLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	speakerLabel.BackgroundTransparency = 1
	speakerLabel.Font = ThemeConfig.Fonts.Mono
	speakerLabel.Text = "VOZ MISTERIOSA"
	speakerLabel.TextColor3 = Color3.fromRGB(204, 166, 255)
	speakerLabel.TextSize = 18
	speakerLabel.ZIndex = 26
	speakerLabel.Parent = promptBar

	local promptText = Instance.new("TextLabel")
	promptText.Size = UDim2.fromScale(0.94, 0.58)
	promptText.Position = UDim2.fromScale(0.5, 0.64)
	promptText.AnchorPoint = Vector2.new(0.5, 0.5)
	promptText.BackgroundTransparency = 1
	promptText.Font = ThemeConfig.Fonts.Mono
	promptText.Text = "Cada carta carrega um destino... passe o cursor para senti-lo."
	promptText.TextColor3 = Color3.fromRGB(250, 244, 232)
	promptText.TextScaled = true
	promptText.TextWrapped = true
	promptText.ZIndex = 26
	promptText.Parent = promptBar
	local ptConstraint = Instance.new("UITextSizeConstraint")
	ptConstraint.MaxTextSize = 28
	ptConstraint.MinTextSize = 17
	ptConstraint.Parent = promptText

	local slots: { SinSlot } = {}
	local revealSlots: { RevealSlot } = {}
	local activeRevealSpec: SinCardSpec? = nil
	local revealContainerRef: Frame? = nil
	local hoveredSpec: SinCardSpec? = nil
	local phase: "Selecting" | "Burning" | "Revealing" | "Done" = "Selecting"
	local busy = false
	local resultMapState: GameTypes.RunMapState? = nil
	local elapsed = 0
	local moteTimer = 0
	local parallaxX = 0
	local parallaxY = 0
	local conns: { RBXScriptConnection } = {}
	local revealSigilCards: { CardInstance } = {}
	local sigilProvider: (() -> { string })? = nil

	local function cleanup()
		for _, c in conns do
			c:Disconnect()
		end
		table.clear(conns)
		if sigilProvider then
			GamepadController.ClearExternalSigilsProvider(sigilProvider)
			sigilProvider = nil
		end
		GuiService.SelectedObject = nil
		if uiGui.Parent then
			uiGui:Destroy()
		end
		if bgGui.Parent then
			bgGui:Destroy()
		end
		_open = false
	end

	-- Fade screen to pitch black
	-- Fade screen to deep dark backdrop (leaving slight ambient depth so 3D camera parallax stays alive)
	TweenService:Create(bg, TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		BackgroundTransparency = 0.08,
	}):Play()
	task.wait(0.32)
	TweenService:Create(header, TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		TextTransparency = 0,
	}):Play()

	local vp = uiGui.AbsoluteSize
	local vw = math.max(640, vp.X)
	local vh = math.max(360, vp.Y)
	local cardW = math.clamp(math.floor(vw * 0.118), 96, 156)
	local cardH = math.floor(cardW * 1.48)

	local function updatePromptForSpec(spec: SinCardSpec?)
		if phase ~= "Selecting" then
			return
		end
		if not spec then
			speakerLabel.Text = "VOZ MISTERIOSA"
			promptText.Text = "Cada carta carrega um destino... passe o cursor para senti-lo."
			promptText.TextColor3 = Color3.fromRGB(246, 238, 224)
			pStroke.Color = Color3.fromRGB(140, 118, 92)
			return
		end
		if spec.unlocked then
			speakerLabel.Text = `VOZ MISTERIOSA • {spec.name}`
			promptText.Text = `Escolher o pecado {spec.articleName}?`
			promptText.TextColor3 = spec.lightColor:Lerp(Color3.new(1, 1, 1), 0.35)
			pStroke.Color = spec.glowAccent
		else
			speakerLabel.Text = `BLOQUEADO • {spec.name}`
			promptText.Text = `Pecado {spec.articleName} — Em breve (baralho incompleto)`
			promptText.TextColor3 = Color3.fromRGB(178, 170, 178)
			pStroke.Color = Color3.fromRGB(92, 82, 92)
		end
	end

	local function handleRevealPhase(sinSpec: SinCardSpec, grantedCards: { CardInstance })
		phase = "Revealing"
		activeRevealSpec = sinSpec
		table.clear(revealSlots)
		revealSigilCards = grantedCards
		header.Text = `{sinSpec.name} — {#grantedCards} CARTAS DO SEU DESTINO`
		header.TextColor3 = sinSpec.lightColor
		speakerLabel.Text = `VOZ MISTERIOSA • {sinSpec.name}`
		promptText.Text = "Essas criaturas seguirão você neste mapa. Clique em CONTINUAR para abrir o caminho."
		promptText.TextColor3 = Color3.fromRGB(248, 238, 214)
		pStroke.Color = sinSpec.glowAccent

		local revealContainer = Instance.new("Frame")
		revealContainer.Name = "RevealCards"
		revealContainer.Size = UDim2.fromScale(0.94, 0.64)
		revealContainer.Position = UDim2.fromScale(0.5, 0.45)
		revealContainer.AnchorPoint = Vector2.new(0.5, 0.5)
		revealContainer.BackgroundTransparency = 1
		revealContainer.ZIndex = 20
		revealContainer.Parent = root
		revealContainerRef = revealContainer

		local n = #grantedCards
		local cols = if n <= 5 then n elseif n <= 6 then 6 elseif n <= 10 then 5 else 6
		local rows = math.max(1, math.ceil(n / cols))
		local areaW = math.max(580, vw * 0.90)
		local areaH = math.max(220, vh * 0.60)
		local gapX = 12
		local gapY = 14
		local rcW = math.clamp(math.floor((areaW - gapX * (cols - 1)) / cols), 88, 138)
		local rcH = math.clamp(math.floor((areaH - gapY * (rows - 1)) / rows), 124, 198)
		-- Preserve crisp card proportions
		if rcH > math.floor(rcW * 1.48) then
			rcH = math.floor(rcW * 1.48)
		else
			rcW = math.floor(rcH / 1.48)
		end

		local firstBtn: TextButton? = nil
		local focusedCard: CardInstance? = nil

		for idx, card in grantedCards do
			local r = math.floor((idx - 1) / cols)
			local c = (idx - 1) % cols
			local rowCount = if r == rows - 1 then (n - r * cols) else cols
			local totalRowW = rowCount * rcW + (rowCount - 1) * gapX
			local totalColH = rows * rcH + (rows - 1) * gapY
			local xOff = -totalRowW / 2 + rcW / 2 + c * (rcW + gapX)
			local yOff = -totalColH / 2 + rcH / 2 + r * (rcH + gapY)

			local btn = Instance.new("TextButton")
			btn.Name = `Granted_{idx}_{card.definitionId}`
			btn.Size = UDim2.fromOffset(rcW, rcH)
			btn.Position = UDim2.new(0.5, xOff, -0.35, yOff)
			btn.AnchorPoint = Vector2.new(0.5, 0.5)
			btn.BackgroundTransparency = 1
			btn.Text = ""
			btn.AutoButtonColor = false
			btn.Selectable = true
			btn.ZIndex = 22
			btn.Parent = revealContainer

			-- Subtle sin-colored aura behind each revealed card (tasteful, not exaggerated)
			local auraFrame = Instance.new("Frame")
			auraFrame.Name = "SinCardAura"
			auraFrame.Size = UDim2.new(1, 14, 1, 14)
			auraFrame.Position = UDim2.fromScale(0.5, 0.5)
			auraFrame.AnchorPoint = Vector2.new(0.5, 0.5)
			auraFrame.BackgroundColor3 = sinSpec.lightColor
			auraFrame.BackgroundTransparency = 0.64
			auraFrame.BorderSizePixel = 0
			auraFrame.ZIndex = 21
			auraFrame.Parent = btn
			Instance.new("UICorner", auraFrame).CornerRadius = UDim.new(0, 10)
			local auraGrad = Instance.new("UIGradient")
			auraGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, sinSpec.lightColor),
				ColorSequenceKeypoint.new(0.5, sinSpec.darkColor),
				ColorSequenceKeypoint.new(1, sinSpec.lightColor),
			})
			auraGrad.Parent = auraFrame
			local auraStroke = Instance.new("UIStroke")
			auraStroke.Color = sinSpec.lightColor
			auraStroke.Thickness = 1.6
			auraStroke.Transparency = 0.42
			auraStroke.Parent = auraFrame

			local handle = CardView.Create(btn, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
			handle.setData(card)
			handle.root.ZIndex = 23

			local rSlot: RevealSlot = {
				btn = btn,
				baseXOff = xOff,
				baseYOff = yOff,
				phase = idx * 0.72,
				landed = false,
				hovered = false,
				auraFrame = auraFrame,
				auraGrad = auraGrad,
			}
			table.insert(revealSlots, rSlot)

			local sc = handle.root:FindFirstChildOfClass("UIScale") :: UIScale?
			if not sc then
				sc = Instance.new("UIScale")
				sc.Scale = 1
				sc.Parent = handle.root
			end
			btn.MouseEnter:Connect(function()
				focusedCard = card
				rSlot.hovered = true
				btn.ZIndex = 32
				handle.root.ZIndex = 33
				TweenService:Create(sc :: UIScale, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.14 }):Play()
			end)
			btn.MouseLeave:Connect(function()
				rSlot.hovered = false
				btn.ZIndex = 22
				handle.root.ZIndex = 23
				TweenService:Create(sc :: UIScale, TweenInfo.new(0.14), { Scale = 1 }):Play()
			end)
			btn.SelectionGained:Connect(function()
				focusedCard = card
				rSlot.hovered = true
				btn.ZIndex = 32
				handle.root.ZIndex = 33
				TweenService:Create(sc :: UIScale, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.14 }):Play()
			end)
			btn.SelectionLost:Connect(function()
				rSlot.hovered = false
				btn.ZIndex = 22
				handle.root.ZIndex = 23
				TweenService:Create(sc :: UIScale, TweenInfo.new(0.14), { Scale = 1 }):Play()
			end)

			if idx == 1 then
				firstBtn = btn
			end

			task.delay(0.055 * (idx - 1), function()
				if btn.Parent then
					local drop = TweenService:Create(
						btn,
						TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
						{ Position = UDim2.new(0.5, xOff, 0.5, yOff) }
					)
					drop:Play()
					drop.Completed:Once(function()
						rSlot.landed = true
					end)
				end
			end)
		end

		-- R2 sigil inspection support for revealed sin cards
		local providerFn = function(): { string }
			local target = focusedCard or revealSigilCards[1]
			if target and target.sigils and #target.sigils > 0 then
				return target.sigils
			end
			return {}
		end
		sigilProvider = providerFn
		GamepadController.SetExternalSigilsProvider(providerFn)

		local confirmBtn = Instance.new("TextButton")
		confirmBtn.Name = "ConfirmSinPackBtn"
		confirmBtn.Size = UDim2.fromOffset(330, 52)
		confirmBtn.Position = UDim2.fromScale(0.5, 0.77)
		confirmBtn.AnchorPoint = Vector2.new(0.5, 0.5)
		confirmBtn.BackgroundColor3 = sinSpec.darkColor
		confirmBtn.BorderSizePixel = 0
		confirmBtn.Font = ThemeConfig.Fonts.Mono
		confirmBtn.Text = "CONTINUAR PARA O MAPA"
		confirmBtn.TextColor3 = Color3.fromRGB(255, 248, 228)
		confirmBtn.TextSize = 23
		confirmBtn.Selectable = true
		confirmBtn.ZIndex = 36
		confirmBtn.Parent = root
		Instance.new("UICorner", confirmBtn).CornerRadius = UDim.new(0, 8)
		local cbStroke = Instance.new("UIStroke")
		cbStroke.Color = sinSpec.lightColor
		cbStroke.Thickness = 2.2
		cbStroke.Parent = confirmBtn
		local cbScale = Instance.new("UIScale")
		cbScale.Scale = 1
		cbScale.Parent = confirmBtn
		confirmBtn.MouseEnter:Connect(function()
			AudioController.PlaySFX("Hover")
			TweenService:Create(cbScale, TweenInfo.new(0.12), { Scale = 1.05 }):Play()
			TweenService:Create(cbStroke, TweenInfo.new(0.12), { Thickness = 3.2 }):Play()
		end)
		confirmBtn.MouseLeave:Connect(function()
			TweenService:Create(cbScale, TweenInfo.new(0.12), { Scale = 1 }):Play()
			TweenService:Create(cbStroke, TweenInfo.new(0.12), { Thickness = 2.2 }):Play()
		end)
		confirmBtn.SelectionGained:Connect(function()
			AudioController.PlaySFX("Hover")
			TweenService:Create(cbScale, TweenInfo.new(0.12), { Scale = 1.05 }):Play()
			TweenService:Create(cbStroke, TweenInfo.new(0.12), { Thickness = 3.2 }):Play()
		end)
		confirmBtn.SelectionLost:Connect(function()
			TweenService:Create(cbScale, TweenInfo.new(0.12), { Scale = 1 }):Play()
			TweenService:Create(cbStroke, TweenInfo.new(0.12), { Thickness = 2.2 }):Play()
		end)

		local canConfirm = false
		task.delay(0.65, function()
			canConfirm = true
			if confirmBtn.Parent and UserInputService.GamepadEnabled then
				GuiService.SelectedObject = confirmBtn
			end
		end)

		local confirming = false
		local function doConfirm()
			if not canConfirm or confirming or phase ~= "Revealing" then
				return
			end
			confirming = true
			AudioController.PlaySFX("Confirm")
			confirmBtn.Text = "ABRINDO MAPA..."
			local ok, res = pcall(function()
				return selectFn:InvokeServer({ action = "ConfirmSin" })
			end)
			if ok and res and res.ok and res.mapState then
				resultMapState = res.mapState
			else
				warn("[SinSelectionView] ConfirmSin failed:", res and res.reason)
			end
			phase = "Done"
		end

		confirmBtn.Activated:Connect(doConfirm)
		table.insert(conns, UserInputService.InputBegan:Connect(function(input, gp)
			if gp or phase ~= "Revealing" or SeloJournalController.IsOpen() then
				return
			end
			if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
				doConfirm()
			end
		end))
		if firstBtn and UserInputService.GamepadEnabled then
			GuiService.SelectedObject = firstBtn
		end
	end

	local function selectSin(chosenSlot: SinSlot)
		if phase ~= "Selecting" or busy then
			return
		end
		if not chosenSlot.spec.unlocked then
			AudioController.PlaySFX("Hover")
			promptText.Text = `O pecado {chosenSlot.spec.articleName} ainda está selado — baralho incompleto.`
			promptText.TextColor3 = Color3.fromRGB(224, 148, 168)
			TweenService:Create(chosenSlot.btn, TweenInfo.new(0.06, Enum.EasingStyle.Sine), {
				Rotation = -6,
			}):Play()
			task.delay(0.07, function()
				if chosenSlot.btn.Parent then
					TweenService:Create(chosenSlot.btn, TweenInfo.new(0.08, Enum.EasingStyle.Sine), { Rotation = 0 }):Play()
				end
			end)
			return
		end

		busy = true
		phase = "Burning"
		AudioController.PlaySFX("Confirm")
		speakerLabel.Text = `VOZ MISTERIOSA • {chosenSlot.spec.name}`
		promptText.Text = `Você escolheu o pecado {chosenSlot.spec.articleName}. Que as cinzas revelem seu destino...`
		promptText.TextColor3 = chosenSlot.spec.lightColor
		pStroke.Color = chosenSlot.spec.glowAccent

		local ok, res = pcall(function()
			return selectFn:InvokeServer({
				action = "ChooseSin",
				sinId = chosenSlot.spec.id,
			})
		end)
		if not (ok and res and res.ok and type(res.cards) == "table") then
			warn("[SinSelectionView] ChooseSin failed:", res and res.reason)
			busy = false
			phase = "Selecting"
			promptText.Text = tostring((res and res.reason) or "Erro ao invocar o pecado. Tente novamente.")
			return
		end

		local grantedCards: { CardInstance } = res.cards

		-- 1) Slide all 6 unchosen cards downward off-screen
		for _, s in slots do
			s.btn.Selectable = false
			if s ~= chosenSlot then
				TweenService:Create(
					s.btn,
					TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.In),
					{ Position = UDim2.fromScale(s.baseX, 1.38) }
				):Play()
				TweenService:Create(s.glowFrame, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
			end
		end

		-- 2) Glide chosen card to center & scale up
		chosenSlot.btn.ZIndex = 35
		TweenService:Create(
			chosenSlot.btn,
			TweenInfo.new(0.52, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Position = UDim2.fromScale(0.5, 0.45), Rotation = 0 }
		):Play()
		TweenService:Create(chosenSlot.scale, TweenInfo.new(0.52, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Scale = 1.28,
		}):Play()
		task.wait(0.58)

		-- 3) Intense fire bloom + ember particles + charcoal burn dissolve
		local fireHalo = Instance.new("Frame")
		fireHalo.Size = UDim2.fromOffset(math.floor(cardW * 1.9), math.floor(cardH * 1.6))
		fireHalo.Position = UDim2.fromScale(0.5, 0.45)
		fireHalo.AnchorPoint = Vector2.new(0.5, 0.5)
		fireHalo.BackgroundColor3 = Color3.fromRGB(255, 128, 22)
		fireHalo.BackgroundTransparency = 0.85
		fireHalo.BorderSizePixel = 0
		fireHalo.ZIndex = 30
		fireHalo.Parent = root
		Instance.new("UICorner", fireHalo).CornerRadius = UDim.new(1, 0)

		TweenService:Create(fireHalo, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 0.18,
			BackgroundColor3 = Color3.fromRGB(255, 200, 56),
		}):Play()
		TweenService:Create(chosenSlot.stroke, TweenInfo.new(0.35), {
			Color = Color3.fromRGB(255, 162, 32),
			Thickness = 4.5,
		}):Play()

		-- Scatter waves of fiery embers & shake card while darkening to charcoal
		for wave = 1, 5 do
			spawnBurnEmbers(
				root,
				UDim2.fromScale(0.5, 0.45),
				Color3.fromRGB(255, 224, 96),
				Color3.fromRGB(238, 62, 18),
				12
			)
			chosenSlot.btn.Rotation = if wave % 2 == 0 then 3.5 else -3.5
			if wave == 2 then
				TweenService:Create(chosenSlot.faceFrame, TweenInfo.new(0.55), {
					BackgroundColor3 = Color3.fromRGB(26, 14, 10),
				}):Play()
			elseif wave == 4 then
				TweenService:Create(chosenSlot.faceFrame, TweenInfo.new(0.42), {
					BackgroundColor3 = Color3.fromRGB(6, 4, 4),
					BackgroundTransparency = 1,
				}):Play()
				TweenService:Create(chosenSlot.stroke, TweenInfo.new(0.42), { Transparency = 1 }):Play()
				TweenService:Create(chosenSlot.glowFrame, TweenInfo.new(0.42), { BackgroundTransparency = 1 }):Play()
				TweenService:Create(chosenSlot.scale, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Scale = 0.65,
				}):Play()
				for _, child in chosenSlot.faceFrame:GetDescendants() do
					if child:IsA("TextLabel") then
						TweenService:Create(child, TweenInfo.new(0.38), { TextTransparency = 1 }):Play()
					elseif child:IsA("Frame") then
						TweenService:Create(child, TweenInfo.new(0.38), { BackgroundTransparency = 1 }):Play()
					elseif child:IsA("UIStroke") then
						TweenService:Create(child, TweenInfo.new(0.38), { Transparency = 1 }):Play()
					end
				end
			end
			task.wait(0.16)
		end

		TweenService:Create(fireHalo, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(math.floor(cardW * 2.5), math.floor(cardH * 2.1)),
		}):Play()
		task.wait(0.32)
		fireHalo:Destroy()
		for _, s in slots do
			s.btn:Destroy()
		end
		table.clear(slots)

		handleRevealPhase(chosenSlot.spec, grantedCards)
	end

	-- Create the 7 floating Sin Cards in a balanced curved fan
	local count = #SIN_SPECS
	local firstUnlockedBtn: TextButton? = nil
	for i, spec in SIN_SPECS do
		local t = (i - 1) / (count - 1)
		local bx = 0.09 + t * 0.82
		local arcLift = math.sin(t * math.pi) * 0.055
		local by = 0.48 - arcLift

		local btn = Instance.new("TextButton")
		btn.Name = `SinCard_{spec.id}`
		btn.Size = UDim2.fromOffset(cardW, cardH)
		btn.Position = UDim2.fromScale(bx, 1.32)
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.Selectable = true
		btn.ZIndex = 10 + (if spec.highlightGold then 2 else 0)
		btn.Parent = root

		local sc = Instance.new("UIScale")
		sc.Scale = 1
		sc.Parent = btn

		-- Glowing soft light-to-dark aura ring behind the card
		local glowFrame = Instance.new("Frame")
		glowFrame.Name = "SinGlow"
		glowFrame.Size = UDim2.new(1, 14, 1, 14)
		glowFrame.Position = UDim2.fromScale(0.5, 0.5)
		glowFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		glowFrame.BackgroundColor3 = spec.lightColor
		glowFrame.BackgroundTransparency = if spec.unlocked then (if spec.highlightGold then 0.28 else 0.48) else 0.78
		glowFrame.BorderSizePixel = 0
		glowFrame.ZIndex = 8
		glowFrame.Parent = btn
		Instance.new("UICorner", glowFrame).CornerRadius = UDim.new(0, 11)

		local ringGrad = Instance.new("UIGradient")
		ringGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, spec.lightColor),
			ColorSequenceKeypoint.new(0.5, spec.darkColor),
			ColorSequenceKeypoint.new(1, spec.lightColor),
		})
		ringGrad.Parent = glowFrame

		-- Card body with light-to-dark gradient matching the Sin color
		local faceFrame = Instance.new("Frame")
		faceFrame.Name = "SinFace"
		faceFrame.Size = UDim2.fromScale(1, 1)
		faceFrame.Position = UDim2.fromScale(0.5, 0.5)
		faceFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		faceFrame.BackgroundColor3 = if spec.unlocked then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(165, 160, 168)
		faceFrame.BorderSizePixel = 0
		faceFrame.ZIndex = 11
		faceFrame.Parent = btn
		Instance.new("UICorner", faceFrame).CornerRadius = UDim.new(0, 8)

		local faceGrad = Instance.new("UIGradient")
		faceGrad.Rotation = 90
		faceGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, spec.lightColor),
			ColorSequenceKeypoint.new(0.55, spec.glowAccent:Lerp(spec.darkColor, 0.55)),
			ColorSequenceKeypoint.new(1, spec.darkColor),
		})
		faceGrad.Parent = faceFrame

		local stroke = Instance.new("UIStroke")
		stroke.Color = if spec.highlightGold then Color3.fromRGB(255, 244, 150) else spec.lightColor
		stroke.Thickness = if spec.highlightGold then 3.2 else 2.2
		stroke.Transparency = if spec.unlocked then 0.08 else 0.55
		stroke.Parent = faceFrame

		-- Inner woodcut frame for classic Sin Animal emblem
		local artBox = Instance.new("Frame")
		artBox.Size = UDim2.fromScale(0.84, 0.58)
		artBox.Position = UDim2.fromScale(0.5, 0.48)
		artBox.AnchorPoint = Vector2.new(0.5, 0.5)
		artBox.BackgroundColor3 = Color3.fromRGB(18, 12, 16)
		artBox.BackgroundTransparency = 0.25
		artBox.BorderSizePixel = 0
		artBox.ZIndex = 12
		artBox.Parent = faceFrame
		Instance.new("UICorner", artBox).CornerRadius = UDim.new(0, 6)
		local artStroke = Instance.new("UIStroke")
		artStroke.Color = spec.lightColor
		artStroke.Thickness = 1.4
		artStroke.Transparency = if spec.unlocked then 0.25 else 0.65
		artStroke.Parent = artBox

		drawSinAnimalEmblem(artBox, spec.animalMotif, spec.lightColor, 13)

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Size = UDim2.fromScale(0.94, 0.16)
		nameLabel.Position = UDim2.fromScale(0.5, 0.105)
		nameLabel.AnchorPoint = Vector2.new(0.5, 0.5)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = ThemeConfig.Fonts.Mono
		nameLabel.Text = spec.name
		nameLabel.TextColor3 = Color3.fromRGB(255, 250, 236)
		nameLabel.TextStrokeColor3 = Color3.fromRGB(12, 8, 10)
		nameLabel.TextStrokeTransparency = 0.15
		nameLabel.TextScaled = true
		nameLabel.ZIndex = 14
		nameLabel.Parent = faceFrame

		local statusLbl = Instance.new("TextLabel")
		statusLbl.Size = UDim2.fromScale(0.92, 0.125)
		statusLbl.Position = UDim2.fromScale(0.5, 0.89)
		statusLbl.AnchorPoint = Vector2.new(0.5, 0.5)
		statusLbl.BackgroundTransparency = 1
		statusLbl.Font = ThemeConfig.Fonts.Mono
		statusLbl.Text = if spec.unlocked then "DISPONÍVEL" else "EM BREVE"
		statusLbl.TextColor3 = if spec.unlocked then Color3.fromRGB(245, 240, 215) else Color3.fromRGB(210, 180, 190)
		statusLbl.TextScaled = true
		statusLbl.ZIndex = 14
		statusLbl.Parent = faceFrame

		if not spec.unlocked then
			local lockDim = Instance.new("Frame")
			lockDim.Size = UDim2.fromScale(1, 1)
			lockDim.BackgroundColor3 = Color3.fromRGB(10, 8, 12)
			lockDim.BackgroundTransparency = 0.45
			lockDim.BorderSizePixel = 0
			lockDim.ZIndex = 15
			lockDim.Parent = faceFrame
			Instance.new("UICorner", lockDim).CornerRadius = UDim.new(0, 8)
		end

		local slot: SinSlot = {
			spec = spec,
			btn = btn,
			scale = sc,
			faceFrame = faceFrame,
			glowFrame = glowFrame,
			ringGrad = ringGrad,
			stroke = stroke,
			baseX = bx,
			baseY = by,
			phase = i * 0.92,
		}
		table.insert(slots, slot)
		if spec.unlocked and not firstUnlockedBtn then
			firstUnlockedBtn = btn
		end

		local function onHover(active: boolean)
			if phase ~= "Selecting" then
				return
			end
			if active then
				hoveredSpec = spec
				AudioController.PlaySFX("Hover")
				updatePromptForSpec(spec)
				btn.ZIndex = 24
				TweenService:Create(sc, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					Scale = 1.14,
				}):Play()
				TweenService:Create(stroke, TweenInfo.new(0.16), {
					Thickness = 3.8,
					Transparency = 0,
				}):Play()
			else
				if hoveredSpec == spec then
					hoveredSpec = nil
					updatePromptForSpec(nil)
				end
				btn.ZIndex = 10 + (if spec.highlightGold then 2 else 0)
				TweenService:Create(sc, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Scale = 1,
				}):Play()
				TweenService:Create(stroke, TweenInfo.new(0.16), {
					Thickness = if spec.highlightGold then 3.2 else 2.2,
					Transparency = if spec.unlocked then 0.08 else 0.55,
				}):Play()
			end
		end

		btn.MouseEnter:Connect(function() onHover(true) end)
		btn.MouseLeave:Connect(function() onHover(false) end)
		btn.SelectionGained:Connect(function() onHover(true) end)
		btn.SelectionLost:Connect(function() onHover(false) end)
		btn.Activated:Connect(function()
			task.spawn(selectSin, slot)
		end)

		task.delay(0.065 * (i - 1), function()
			if btn.Parent and phase == "Selecting" then
				TweenService:Create(
					btn,
					TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Position = UDim2.fromScale(bx, by) }
				):Play()
			end
		end)
	end

	-- Gentle floating hover & animated light-to-dark border sheen via Rotation (zero color rebuilds!)
	table.insert(conns, RunService.RenderStepped:Connect(function(dt: number)
		elapsed += dt
		-- Smooth mouse-follow camera parallax throughout the entire Sin selection & reveal sequence
		local svp = uiGui.AbsoluteSize
		if svp.X > 0 and svp.Y > 0 then
			local m = UserInputService:GetMouseLocation()
			local nx = math.clamp((m.X / svp.X) * 2 - 1, -1, 1)
			local ny = math.clamp((m.Y / svp.Y) * 2 - 1, -1, 1)
			local targetPX = -nx * 0.022
			local targetPY = -ny * 0.016
			local pAlpha = math.clamp(dt * 8, 0, 1)
			parallaxX += (targetPX - parallaxX) * pAlpha
			parallaxY += (targetPY - parallaxY) * pAlpha
		end

		if phase == "Selecting" then
			for _, s in slots do
				if s.btn.Parent and elapsed > 0.72 then
					local bob = math.sin(elapsed * 2.1 + s.phase) * 0.014
					local lift = if hoveredSpec == s.spec then -0.025 else 0
					s.btn.Position = UDim2.fromScale(s.baseX + parallaxX, s.baseY + bob + lift + parallaxY)
				end
				s.ringGrad.Rotation = (elapsed * (if s.spec.highlightGold then 76 else 44) + s.phase * 40) % 360
			end
		elseif phase == "Revealing" then
			if revealContainerRef and revealContainerRef.Parent then
				revealContainerRef.Position = UDim2.fromScale(0.5 + parallaxX * 0.85, 0.45 + parallaxY * 0.85)
			end
			for _, rSlot in revealSlots do
				if rSlot.btn.Parent then
					if rSlot.landed then
						local bobPx = math.sin(elapsed * 2.0 + rSlot.phase) * 6.5
						local swayDeg = if rSlot.hovered then 0 else math.sin(elapsed * 1.45 + rSlot.phase) * 1.35
						rSlot.btn.Position = UDim2.new(0.5, rSlot.baseXOff, 0.5, math.floor(rSlot.baseYOff + bobPx))
						rSlot.btn.Rotation = swayDeg
					end
					rSlot.auraGrad.Rotation = (elapsed * 42 + rSlot.phase * 45) % 360
					local auraPulse = 0.5 + 0.5 * math.sin(elapsed * 2.8 + rSlot.phase)
					rSlot.auraFrame.BackgroundTransparency = if rSlot.hovered then 0.44 else (0.58 + auraPulse * 0.14)
				end
			end
			moteTimer -= dt
			if moteTimer <= 0 and activeRevealSpec then
				moteTimer = 0.18
				spawnAmbientSinMote(root, activeRevealSpec.lightColor, activeRevealSpec.glowAccent)
			end
		end
	end))

	if firstUnlockedBtn and UserInputService.GamepadEnabled then
		task.delay(0.65, function()
			if firstUnlockedBtn.Parent and phase == "Selecting" then
				GuiService.SelectedObject = firstUnlockedBtn
			end
		end)
	end

	-- Wait cleanly until the player confirms the revealed sin pack
	while phase ~= "Done" do
		task.wait(0.05)
	end

	cleanup()
	return resultMapState
end

return SinSelectionView
