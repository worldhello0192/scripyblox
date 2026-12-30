--!strict

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)

local CardView = require(script.Parent.CardView)
local CombatController = require(script.Parent.CombatController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

local TutorialPresentation = {}

local _pulseConn: RBXScriptConnection? = nil
local _elapsed = 0
local _activeTarget: string? = nil
local _sigilPanel: Frame? = nil
local _pulseStrokes: { UIStroke } = {}

local function clearPulseHighlights()
	for _, st in _pulseStrokes do
		if st.Parent and st.Name == "TutorialHighlightStroke" then
			st:Destroy()
		end
	end
	table.clear(_pulseStrokes)
	local refs = CombatController.GetTutorialRefs()
	for i = 1, 4 do
		if refs.playerSlotParts[i] then
			refs.setSlotHighlight(refs.playerSlotParts[i], "Normal")
		end
	end
end

local function attachPulseStroke(guiObj: GuiObject)
	local st = Instance.new("UIStroke")
	st.Name = "TutorialHighlightStroke"
	st.Color = ThemeConfig.Colors.CandleAmber
	st.Thickness = 3.2
	st.Parent = guiObj
	table.insert(_pulseStrokes, st)
end

local function setEntityEyeTint(active: boolean)
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	local oppEyes = if room then room:FindFirstChild("OpponentEyes3D") else nil
	if oppEyes then
		for _, d in oppEyes:GetDescendants() do
			if d:IsA("BasePart") then
				if d.Name:find("Sclera") then
					d.Color = if active then Color3.fromRGB(255, 206, 118) else Color3.fromRGB(238, 224, 198)
				elseif d.Name:find("Pupil") then
					d.Color = if active then Color3.fromRGB(28, 12, 8) else Color3.fromRGB(16, 14, 18)
				end
			end
		end
	end
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		local tint = if active then Color3.fromRGB(255, 228, 198) else Color3.fromRGB(240, 232, 222)
		TweenService:Create(cc, TweenInfo.new(0.45), { TintColor = tint }):Play()
	end
end

local function ensureSigilShowcase(): Frame
	if _sigilPanel and _sigilPanel.Parent then
		return _sigilPanel
	end
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	local tGui = pg:WaitForChild("DarkOmensTutorialGui") :: ScreenGui

	local panel = Instance.new("Frame")
	panel.Name = "TutorialSigilShowcase"
	panel.Size = UDim2.new(0.54, 0, 0, 82)
	panel.Position = UDim2.new(0.5, 0, 0.265, 0)
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Visible = false
	panel.ZIndex = 23
	UIStyleUtil.StyleParchmentPanel(panel, ThemeConfig.Colors.CandleAmber)
	panel.Parent = tGui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 14)
	layout.Parent = panel

	local examples = {
		{ name = "AÉREO", desc = "Ataca direto ignorando oponente", col = ThemeConfig.Colors.CandleAmber },
		{ name = "CONFORTO", desc = "+1♥ se o espaço à frente está livre", col = Color3.fromRGB(220, 120, 120) },
		{ name = "CORAGEM", desc = "+1⚔ aos aliados adjacentes", col = Color3.fromRGB(235, 195, 105) },
	}
	for _, ex in examples do
		local cell = Instance.new("Frame")
		cell.Size = UDim2.new(0.30, 0, 0.84, 0)
		cell.BackgroundColor3 = ThemeConfig.Colors.DarkWood
		cell.BorderSizePixel = 0
		cell.ZIndex = 24
		cell.Parent = panel
		Instance.new("UICorner", cell).CornerRadius = UDim.new(0, 4)

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(0.92, 0, 0.42, 0)
		title.Position = UDim2.new(0.5, 0, 0.1, 0)
		title.AnchorPoint = Vector2.new(0.5, 0)
		title.BackgroundTransparency = 1
		title.Font = ThemeConfig.Fonts.Title
		title.Text = ex.name
		title.TextColor3 = ex.col
		title.TextScaled = true
		title.ZIndex = 25
		title.Parent = cell

		local desc = Instance.new("TextLabel")
		desc.Size = UDim2.new(0.92, 0, 0.42, 0)
		desc.Position = UDim2.new(0.5, 0, 0.54, 0)
		desc.AnchorPoint = Vector2.new(0.5, 0)
		desc.BackgroundTransparency = 1
		desc.Font = ThemeConfig.Fonts.Body
		desc.Text = ex.desc
		desc.TextColor3 = ThemeConfig.Colors.BoneWhite
		desc.TextScaled = true
		desc.ZIndex = 25
		desc.Parent = cell
	end

	_sigilPanel = panel
	return panel
end

function TutorialPresentation.Start()
	setEntityEyeTint(true)
	if not _pulseConn then
		_pulseConn = RunService.RenderStepped:Connect(function(dt: number)
			_elapsed += dt
			local thick = 2.6 + math.sin(_elapsed * 5.2) * 1.4
			for _, st in _pulseStrokes do
				if st.Parent then
					st.Thickness = thick
				end
			end
		end)
	end
end

function TutorialPresentation.Stop()
	clearPulseHighlights()
	setEntityEyeTint(false)
	_activeTarget = nil
	if _sigilPanel then
		_sigilPanel.Visible = false
	end
	if _pulseConn then
		_pulseConn:Disconnect()
		_pulseConn = nil
	end
end

function TutorialPresentation.SetHighlight(targetKey: string?)
	clearPulseHighlights()
	_activeTarget = targetKey
	local sc = ensureSigilShowcase()
	sc.Visible = (targetKey == "CurioAndBell")

	if not targetKey then
		return
	end

	local refs = CombatController.GetTutorialRefs()
	if targetKey == "DrawDeckButton" and refs.drawDeckBtn then
		attachPulseStroke(refs.drawDeckBtn)
	elseif targetKey == "CombatBell" and refs.endTurnBtn then
		attachPulseStroke(refs.endTurnBtn)
	elseif targetKey == "SacrificeLane1" then
		if refs.sacrificeBtn then
			attachPulseStroke(refs.sacrificeBtn)
		end
		if refs.playerSlotParts[1] then
			refs.setSlotHighlight(refs.playerSlotParts[1], "SacrificeHover")
		end
	elseif targetKey == "HandFirstCard" and refs.handVisuals[1] then
		attachPulseStroke(refs.handVisuals[1].cardRoot)
	elseif targetKey == "HandWolfCard" or targetKey == "HandSquirrelAndLane1" or targetKey == "HandSparrowAndLane1" or targetKey == "HandSquirrelAndLane2" or targetKey == "HandFoxCard" or targetKey == "CurioAndBell" then
		local wantedName = if targetKey == "HandWolfCard"
			then "Lobo"
			elseif targetKey == "HandSquirrelAndLane1" or targetKey == "HandSquirrelAndLane2"
			then "Esquilo"
			elseif targetKey == "HandSparrowAndLane1"
			then "Pardal"
			elseif targetKey == "HandFoxCard"
			then "Raposa"
			else "Curió"
		for _, hv in refs.handVisuals do
			local nLbl = hv.cardRoot:FindFirstChild("CardName", true)
			if nLbl and nLbl:IsA("TextLabel") and string.find(nLbl.Text, wantedName, 1, true) then
				attachPulseStroke(hv.cardRoot)
			end
		end
		if targetKey == "HandSquirrelAndLane1" or targetKey == "HandSparrowAndLane1" then
			if refs.playerSlotParts[1] then
				refs.setSlotHighlight(refs.playerSlotParts[1], "PlaceHover")
			end
		elseif targetKey == "HandSquirrelAndLane2" then
			if refs.playerSlotParts[2] then
				refs.setSlotHighlight(refs.playerSlotParts[2], "PlaceHover")
			end
		elseif targetKey == "CurioAndBell" then
			if refs.playerSlotParts[4] then
				refs.setSlotHighlight(refs.playerSlotParts[4], "PlaceHover")
			end
			if refs.endTurnBtn then
				attachPulseStroke(refs.endTurnBtn)
			end
		end
	end
end

function TutorialPresentation.PlayStepDemo(stepId: string)
	local refs = CombatController.GetTutorialRefs()
	if stepId == "AtaqueEVida" then
		-- Visual demo of damage on dummy enemy in lane 2
		task.spawn(function()
			task.wait(0.35)
			local c3d = refs.enemyCards3D[2]
			if c3d and c3d.cardRoot.Parent then
				CardView.AnimateTakeDamage(c3d.cardRoot, 1, 1)
			end
		end)
	elseif stepId == "Balanca" then
		-- Physical balance scale tilt demonstration
		task.spawn(function()
			task.wait(0.25)
			refs.updateBalanceVisual(2)
			task.wait(0.55)
			refs.updateBalanceVisual(-1)
			task.wait(0.55)
			refs.updateBalanceVisual(0)
		end)
	end
end

return TutorialPresentation
