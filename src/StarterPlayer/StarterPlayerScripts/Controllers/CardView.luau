--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local IllustrationCatalog = require(ReplicatedStorage.Shared.Configs.IllustrationCatalog)
local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)

local CardView = {}

export type CardViewData = {
	name: string?,
	species: string?,
	illustrationId: string?,
	attack: number,
	health: number,
	cost: number?,
	resourceType: string?,
	sigils: { string }?,
}

export type CardViewHandle = {
	root: Frame,
	artButton: any,
	setData: (data: CardViewData) -> (),
}

local function drawMotif(container: Frame, motif: string, accent: Color3)
	container:ClearAllChildren()

	local function addShape(size: UDim2, pos: UDim2, rot: number, color: Color3, round: boolean?)
		local f = Instance.new("Frame")
		f.Size = size
		f.Position = pos
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Rotation = rot
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		f.Parent = container
		if round then
			Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
		end
		return f
	end

	if motif == "Wolf" or motif == "Boar" then
		addShape(UDim2.fromScale(0.18, 0.34), UDim2.fromScale(0.36, 0.28), -16, accent)
		addShape(UDim2.fromScale(0.18, 0.34), UDim2.fromScale(0.64, 0.28), 16, accent)
		addShape(UDim2.fromScale(0.46, 0.44), UDim2.fromScale(0.5, 0.56), 0, accent, true)
		addShape(UDim2.fromScale(0.09, 0.1), UDim2.fromScale(0.4, 0.52), 0, ThemeConfig.Colors.AbyssBlack, true)
		addShape(UDim2.fromScale(0.09, 0.1), UDim2.fromScale(0.6, 0.52), 0, ThemeConfig.Colors.AbyssBlack, true)
	elseif motif == "Raven" or motif == "Griffin" then
		addShape(UDim2.fromScale(0.68, 0.24), UDim2.fromScale(0.5, 0.42), -12, accent, true)
		addShape(UDim2.fromScale(0.32, 0.38), UDim2.fromScale(0.5, 0.58), 0, accent, true)
		addShape(UDim2.fromScale(0.24, 0.1), UDim2.fromScale(0.68, 0.48), 8, ThemeConfig.Colors.CandleAmber)
	elseif motif == "Serpent" then
		addShape(UDim2.fromScale(0.52, 0.14), UDim2.fromScale(0.45, 0.35), -14, accent, true)
		addShape(UDim2.fromScale(0.54, 0.14), UDim2.fromScale(0.55, 0.55), 14, accent, true)
		addShape(UDim2.fromScale(0.42, 0.14), UDim2.fromScale(0.48, 0.74), -8, accent, true)
	elseif motif == "Turtle" then
		addShape(UDim2.fromScale(0.64, 0.46), UDim2.fromScale(0.5, 0.58), 0, accent, true)
		addShape(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.78, 0.56), 0, ThemeConfig.Colors.AgedPaperDark, true)
	elseif motif == "Spider" then
		addShape(UDim2.fromScale(0.34, 0.34), UDim2.fromScale(0.5, 0.5), 0, accent, true)
		for _, angle in { -40, -15, 15, 40 } do
			addShape(UDim2.fromScale(0.76, 0.06), UDim2.fromScale(0.5, 0.5), angle, accent)
		end
	elseif motif == "Owl" then
		addShape(UDim2.fromScale(0.48, 0.56), UDim2.fromScale(0.5, 0.56), 0, accent, true)
		addShape(UDim2.fromScale(0.18, 0.22), UDim2.fromScale(0.4, 0.44), 0, ThemeConfig.Colors.BoneWhite, true)
		addShape(UDim2.fromScale(0.18, 0.22), UDim2.fromScale(0.6, 0.44), 0, ThemeConfig.Colors.BoneWhite, true)
		addShape(UDim2.fromScale(0.08, 0.1), UDim2.fromScale(0.4, 0.44), 0, ThemeConfig.Colors.AbyssBlack, true)
		addShape(UDim2.fromScale(0.08, 0.1), UDim2.fromScale(0.6, 0.44), 0, ThemeConfig.Colors.AbyssBlack, true)
	else
		-- Squirrel / generic small creature
		addShape(UDim2.fromScale(0.28, 0.46), UDim2.fromScale(0.32, 0.52), -20, accent, true)
		addShape(UDim2.fromScale(0.34, 0.36), UDim2.fromScale(0.58, 0.58), 0, accent, true)
	end
end

local function drawSigilIcon(badge: Frame, sigilId: string)
	local ink = ThemeConfig.Colors.InkBlack
	local accent = if sigilId == "Frágil" or sigilId == "Maldita"
		then ThemeConfig.Colors.BloodCrimson
		elseif sigilId == "Voo"
		then Color3.fromRGB(24, 22, 20)
		else ink

	local function part(sz: UDim2, pos: UDim2, rot: number, col: Color3, round: boolean?)
		local f = Instance.new("Frame")
		f.Size = sz
		f.Position = pos
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Rotation = rot
		f.BackgroundColor3 = col
		f.BorderSizePixel = 0
		f.Parent = badge
		if round then
			Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
		end
		return f
	end

	if sigilId == "Voo" then
		-- Bold sweeping wing silhouette (matching Kingfisher / Turkey Vulture)
		part(UDim2.fromScale(0.76, 0.20), UDim2.fromScale(0.48, 0.34), -22, accent, true)
		part(UDim2.fromScale(0.60, 0.16), UDim2.fromScale(0.46, 0.52), -14, accent, true)
		part(UDim2.fromScale(0.42, 0.14), UDim2.fromScale(0.44, 0.68), -6, accent, true)
	elseif sigilId == "Investida" then
		-- Lightning bolt strike
		part(UDim2.fromScale(0.22, 0.52), UDim2.fromScale(0.44, 0.34), 24, accent)
		part(UDim2.fromScale(0.22, 0.52), UDim2.fromScale(0.56, 0.64), 24, accent)
	elseif sigilId == "Espinhos" then
		-- Radiating spikes
		part(UDim2.fromScale(0.32, 0.32), UDim2.fromScale(0.5, 0.5), 45, accent)
		part(UDim2.fromScale(0.82, 0.12), UDim2.fromScale(0.5, 0.5), 0, accent)
		part(UDim2.fromScale(0.12, 0.82), UDim2.fromScale(0.5, 0.5), 0, accent)
	elseif sigilId == "Regeneração" then
		-- Cross / vitality emblem
		part(UDim2.fromScale(0.62, 0.20), UDim2.fromScale(0.5, 0.5), 0, Color3.fromRGB(34, 96, 46))
		part(UDim2.fromScale(0.20, 0.62), UDim2.fromScale(0.5, 0.5), 0, Color3.fromRGB(34, 96, 46))
	elseif sigilId == "Escavação" then
		-- Downward tunnel arrow
		part(UDim2.fromScale(0.18, 0.54), UDim2.fromScale(0.5, 0.42), 0, accent)
		part(UDim2.fromScale(0.46, 0.16), UDim2.fromScale(0.36, 0.64), 38, accent)
		part(UDim2.fromScale(0.46, 0.16), UDim2.fromScale(0.64, 0.64), -38, accent)
	elseif sigilId == "Caçador" then
		-- Bifurcated / diagonal strike prongs
		part(UDim2.fromScale(0.16, 0.62), UDim2.fromScale(0.32, 0.48), -32, accent)
		part(UDim2.fromScale(0.16, 0.62), UDim2.fromScale(0.68, 0.48), 32, accent)
		part(UDim2.fromScale(0.32, 0.16), UDim2.fromScale(0.5, 0.74), 0, accent)
	elseif sigilId == "Devorador" then
		-- Serrated jaws
		part(UDim2.fromScale(0.68, 0.14), UDim2.fromScale(0.5, 0.28), 0, accent)
		part(UDim2.fromScale(0.68, 0.14), UDim2.fromScale(0.5, 0.72), 0, accent)
		part(UDim2.fromScale(0.14, 0.24), UDim2.fromScale(0.30, 0.42), 18, accent)
		part(UDim2.fromScale(0.14, 0.24), UDim2.fromScale(0.50, 0.42), 0, accent)
		part(UDim2.fromScale(0.14, 0.24), UDim2.fromScale(0.70, 0.42), -18, accent)
	elseif sigilId == "Multiplicação" then
		-- Twin overlapping infinity/cards
		part(UDim2.fromScale(0.38, 0.48), UDim2.fromScale(0.36, 0.52), -8, accent)
		part(UDim2.fromScale(0.38, 0.48), UDim2.fromScale(0.64, 0.48), 8, accent)
	elseif sigilId == "Frágil" then
		-- Cracked bone / brittle X
		part(UDim2.fromScale(0.74, 0.14), UDim2.fromScale(0.5, 0.5), 42, accent)
		part(UDim2.fromScale(0.74, 0.14), UDim2.fromScale(0.5, 0.5), -42, accent)
		part(UDim2.fromScale(0.24, 0.24), UDim2.fromScale(0.5, 0.5), 45, ThemeConfig.Colors.AgedPaper)
	elseif sigilId == "Maldita" then
		-- Cursed drop + inverted bar
		part(UDim2.fromScale(0.24, 0.54), UDim2.fromScale(0.5, 0.52), 0, accent, true)
		part(UDim2.fromScale(0.56, 0.14), UDim2.fromScale(0.5, 0.24), 0, accent)
	else
		part(UDim2.fromScale(0.42, 0.42), UDim2.fromScale(0.5, 0.5), 45, accent)
	end
end

function CardView.Create(parent: Instance, size: UDim2, position: UDim2, artClickable: boolean?): CardViewHandle
	local root = Instance.new("Frame")
	root.Name = "CardFrame"
	root.Size = size
	root.Position = position
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.BackgroundColor3 = ThemeConfig.Colors.AgedPaper
	root.BorderSizePixel = 0
	root.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = root

	local stroke = Instance.new("UIStroke")
	stroke.Color = ThemeConfig.Colors.InkBlack
	stroke.Thickness = 2.2
	stroke.Parent = root

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = root

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "CardName"
	nameLabel.Size = UDim2.new(0.72, 0, 0, 24)
	nameLabel.Position = UDim2.new(0.06, 0, 0.04, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = ThemeConfig.Fonts.Title
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.TextColor3 = ThemeConfig.Colors.InkBlack
	nameLabel.TextScaled = true
	nameLabel.Text = "Sem Nome"
	nameLabel.Parent = root

	local costLabel = Instance.new("TextLabel")
	costLabel.Name = "CostLabel"
	costLabel.Size = UDim2.new(0.22, 0, 0, 22)
	costLabel.Position = UDim2.new(0.95, 0, 0.04, 0)
	costLabel.AnchorPoint = Vector2.new(1, 0)
	costLabel.BackgroundColor3 = ThemeConfig.Colors.InkBlack
	costLabel.Font = ThemeConfig.Fonts.Mono
	costLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
	costLabel.TextScaled = true
	costLabel.Text = ""
	costLabel.Parent = root
	Instance.new("UICorner", costLabel).CornerRadius = UDim.new(0, 3)

	-- Use Frame when not interactive so child clicks on Hand/Deck cards bubble cleanly to their TextButton wrapper
	local artButton: any = if artClickable then Instance.new("TextButton") else Instance.new("Frame")
	artButton.Name = "ArtSlot"
	artButton.Size = UDim2.new(0.86, 0, 0.44, 0)
	artButton.Position = UDim2.new(0.5, 0, 0.4, 0)
	artButton.AnchorPoint = Vector2.new(0.5, 0.5)
	artButton.BackgroundColor3 = ThemeConfig.Colors.Obsidian
	artButton.BorderSizePixel = 0
	if artClickable then
		artButton.Text = ""
		artButton.AutoButtonColor = false
		artButton.Active = true
		artButton.Selectable = true
	end
	artButton.Parent = root
	Instance.new("UICorner", artButton).CornerRadius = UDim.new(0, 4)

	local artStroke = Instance.new("UIStroke")
	artStroke.Color = ThemeConfig.Colors.InkBlack
	artStroke.Thickness = 1.5
	artStroke.Parent = artButton

	local motifCanvas = Instance.new("Frame")
	motifCanvas.Name = "MotifCanvas"
	motifCanvas.Size = UDim2.fromScale(1, 1)
	motifCanvas.BackgroundTransparency = 1
	motifCanvas.Parent = artButton

	local blankHint = Instance.new("TextLabel")
	blankHint.Name = "BlankHint"
	blankHint.Size = UDim2.fromScale(0.85, 0.5)
	blankHint.Position = UDim2.fromScale(0.5, 0.5)
	blankHint.AnchorPoint = Vector2.new(0.5, 0.5)
	blankHint.BackgroundTransparency = 1
	blankHint.Font = ThemeConfig.Fonts.Body
	blankHint.TextWrapped = true
	blankHint.Text = "Clique para\nescolher gravura"
	blankHint.TextColor3 = ThemeConfig.Colors.AgedPaper
	blankHint.TextScaled = true
	blankHint.Parent = artButton

	local sigilsRow = Instance.new("Frame")
	sigilsRow.Name = "SigilsRow"
	sigilsRow.Size = UDim2.new(0.42, 0, 0, 38)
	sigilsRow.Position = UDim2.new(0.5, 0, 0.94, 0)
	sigilsRow.AnchorPoint = Vector2.new(0.5, 1)
	sigilsRow.BackgroundTransparency = 1
	sigilsRow.Parent = root

	local sigilList = Instance.new("UIListLayout")
	sigilList.FillDirection = Enum.FillDirection.Horizontal
	sigilList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	sigilList.VerticalAlignment = Enum.VerticalAlignment.Center
	sigilList.Padding = UDim.new(0, 3)
	sigilList.Parent = sigilsRow

	local atkLabel = Instance.new("TextLabel")
	atkLabel.Name = "AttackLabel"
	atkLabel.Size = UDim2.new(0.26, 0, 0, 34)
	atkLabel.Position = UDim2.new(0.06, 0, 0.94, 0)
	atkLabel.AnchorPoint = Vector2.new(0, 1)
	atkLabel.BackgroundColor3 = ThemeConfig.Colors.InkBlack
	atkLabel.Font = ThemeConfig.Fonts.Title
	atkLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
	atkLabel.TextScaled = true
	atkLabel.Text = "⚔ 0"
	atkLabel.Parent = root
	Instance.new("UICorner", atkLabel).CornerRadius = UDim.new(0, 4)

	local hpLabel = Instance.new("TextLabel")
	hpLabel.Name = "HealthLabel"
	hpLabel.Size = UDim2.new(0.26, 0, 0, 34)
	hpLabel.Position = UDim2.new(0.94, 0, 0.94, 0)
	hpLabel.AnchorPoint = Vector2.new(1, 1)
	hpLabel.BackgroundColor3 = ThemeConfig.Colors.BloodCrimson
	hpLabel.Font = ThemeConfig.Fonts.Title
	hpLabel.TextColor3 = ThemeConfig.Colors.BoneWhite
	hpLabel.TextScaled = true
	hpLabel.Text = "♥ 1"
	hpLabel.Parent = root
	Instance.new("UICorner", hpLabel).CornerRadius = UDim.new(0, 4)

	root.MouseEnter:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.14, Enum.EasingStyle.Quad), { Scale = 1.04 }):Play()
	end)
	root.MouseLeave:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.14, Enum.EasingStyle.Quad), { Scale = 1 }):Play()
	end)

	local function setData(data: CardViewData)
		atkLabel.Text = `⚔ {data.attack}`
		hpLabel.Text = `♥ {data.health}`

		for _, ch in sigilsRow:GetChildren() do
			if not ch:IsA("UIListLayout") then
				ch:Destroy()
			end
		end
		if data.sigils and #data.sigils > 0 then
			local count = #data.sigils
			local badgePx = if count <= 1 then 34 elseif count == 2 then 28 else 22
			for _, sigilId in data.sigils do
				local badge = Instance.new("Frame")
				badge.Name = "SigilBadge_" .. sigilId
				badge.Size = UDim2.fromOffset(badgePx, badgePx)
				badge.BackgroundColor3 = ThemeConfig.Colors.AgedPaperDark
				badge.BackgroundTransparency = 0.25
				badge.BorderSizePixel = 0
				badge.Parent = sigilsRow
				Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 4)
				local bStroke = Instance.new("UIStroke")
				bStroke.Color = ThemeConfig.Colors.InkBlack
				bStroke.Thickness = 1.2
				bStroke.Parent = badge

				drawSigilIcon(badge, sigilId)

				local tag = Instance.new("TextLabel")
				tag.Size = UDim2.new(1, 0, 0.30, 0)
				tag.Position = UDim2.new(0.5, 0, 1, 0)
				tag.AnchorPoint = Vector2.new(0.5, 1)
				tag.BackgroundTransparency = 1
				tag.Font = ThemeConfig.Fonts.Mono
				tag.Text = string.upper(string.sub(sigilId, 1, 4))
				tag.TextColor3 = ThemeConfig.Colors.InkBlack
				tag.TextScaled = true
				tag.Parent = badge
			end
		end

		if data.cost and data.resourceType and data.resourceType ~= "Free" then
			local symbol = if data.resourceType == "Blood" then "🩸" else "🦴"
			costLabel.Visible = true
			costLabel.Text = `{data.cost}{symbol}`
		else
			costLabel.Visible = false
		end

		if data.illustrationId then
			local ill = IllustrationCatalog.Get(data.illustrationId)
			if ill then
				nameLabel.Text = data.name or ill.name
				blankHint.Visible = false
				drawMotif(motifCanvas, ill.motif, ill.accentColor)
				return
			end
		end

		nameLabel.Text = data.name or "Carta em Branco"
		blankHint.Visible = true
		motifCanvas:ClearAllChildren()
	end

	return {
		root = root,
		artButton = artButton,
		setData = setData,
	}
end

function CardView.AnimateTakeDamage(cardRoot: Frame, amount: number, newHealth: number)
	if not cardRoot or not cardRoot.Parent then
		return
	end

	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = ThemeConfig.Colors.BloodCrimson
	flash.BackgroundTransparency = 0.35
	flash.BorderSizePixel = 0
	flash.ZIndex = 19
	flash.Parent = cardRoot
	Instance.new("UICorner", flash).CornerRadius = UDim.new(0, 6)

	-- Floating -X damage number
	local dmgText = Instance.new("TextLabel")
	dmgText.Size = UDim2.new(0.9, 0, 0, 28)
	dmgText.Position = UDim2.fromScale(0.5, 0.25)
	dmgText.AnchorPoint = Vector2.new(0.5, 0.5)
	dmgText.BackgroundTransparency = 1
	dmgText.Font = ThemeConfig.Fonts.Title
	dmgText.Text = `-{math.max(0, amount)} ♥`
	dmgText.TextColor3 = Color3.fromRGB(255, 95, 95)
	dmgText.TextStrokeTransparency = 0.2
	dmgText.TextScaled = true
	dmgText.ZIndex = 24
	dmgText.Parent = cardRoot

	TweenService:Create(
		dmgText,
		TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.fromScale(0.5, -0.18), TextTransparency = 1, TextStrokeTransparency = 1 }
	):Play()

	-- Fade out current health label, update to remaining HP, fade back in
	local hpLabel = cardRoot:FindFirstChild("HealthLabel")
	if hpLabel and hpLabel:IsA("TextLabel") then
		local outTw = TweenService:Create(hpLabel, TweenInfo.new(0.12), { TextTransparency = 0.8 })
		outTw:Play()
		outTw.Completed:Connect(function()
			if hpLabel.Parent then
				hpLabel.Text = `♥ {math.max(0, newHealth)}`
				TweenService:Create(hpLabel, TweenInfo.new(0.14), { TextTransparency = 0 }):Play()
			end
		end)
	end

	-- Shudder/shake card
	local origPos = cardRoot.Position
	local origRot = cardRoot.Rotation
	for idx, step in { { dx = -7, r = -6 }, { dx = 7, r = 6 }, { dx = -4, r = -3 }, { dx = 0, r = 0 } } do
		local tw = TweenService:Create(
			cardRoot,
			TweenInfo.new(0.055, Enum.EasingStyle.Quad),
			{
				Position = UDim2.new(origPos.X.Scale, origPos.X.Offset + step.dx, origPos.Y.Scale, origPos.Y.Offset),
				Rotation = origRot + step.r,
			}
		)
		tw:Play()
		if idx < 4 then
			tw.Completed:Wait()
		end
	end

	local fadeFlash = TweenService:Create(flash, TweenInfo.new(0.24), { BackgroundTransparency = 1 })
	fadeFlash:Play()
	task.delay(0.48, function()
		if dmgText.Parent then dmgText:Destroy() end
		if flash.Parent then flash:Destroy() end
	end)
end

function CardView.AnimateBurnDeath(cardRoot: Frame)
	if not cardRoot or not cardRoot.Parent then
		return
	end

	local burnOverlay = Instance.new("Frame")
	burnOverlay.Size = UDim2.fromScale(1, 1)
	burnOverlay.BackgroundColor3 = ThemeConfig.Colors.BloodCrimson
	burnOverlay.BackgroundTransparency = 0.85
	burnOverlay.BorderSizePixel = 0
	burnOverlay.ZIndex = 20
	burnOverlay.Parent = cardRoot
	Instance.new("UICorner", burnOverlay).CornerRadius = UDim.new(0, 6)

	-- Ember sparks rising off the burning card
	for i = 1, 6 do
		local spark = Instance.new("Frame")
		spark.Size = UDim2.fromOffset(6, 6)
		spark.Position = UDim2.fromScale(0.15 + i * 0.12, 0.85)
		spark.BackgroundColor3 = if i % 2 == 0 then ThemeConfig.Colors.CandleAmber else ThemeConfig.Colors.BloodCrimson
		spark.BorderSizePixel = 0
		spark.ZIndex = 22
		spark.Parent = cardRoot
		Instance.new("UICorner", spark).CornerRadius = UDim.new(1, 0)

		TweenService:Create(
			spark,
			TweenInfo.new(0.35 + i * 0.04, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				Position = UDim2.fromScale(0.1 + i * 0.13, -0.2),
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(2, 2),
			}
		):Play()
	end

	local darken = TweenService:Create(burnOverlay, TweenInfo.new(0.22, Enum.EasingStyle.Quad), {
		BackgroundColor3 = ThemeConfig.Colors.AbyssBlack,
		BackgroundTransparency = 0.05,
	})
	darken:Play()
	darken.Completed:Wait()

	local consume = TweenService:Create(cardRoot, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Size = UDim2.new(0, 8, 0, 8),
		Rotation = 16,
		BackgroundTransparency = 1,
	})
	TweenService:Create(burnOverlay, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
	consume:Play()
	consume.Completed:Wait()
	if cardRoot.Parent then
		cardRoot:Destroy()
	end
end

function CardView.AnimateGoldUpgrade(cardRoot: Frame)
	if not cardRoot or not cardRoot.Parent then
		return
	end
	local glow = Instance.new("Frame")
	glow.Size = UDim2.fromScale(1, 1)
	glow.BackgroundColor3 = ThemeConfig.Colors.CandleAmber
	glow.BackgroundTransparency = 0.35
	glow.BorderSizePixel = 0
	glow.ZIndex = 20
	glow.Parent = cardRoot
	Instance.new("UICorner", glow).CornerRadius = UDim.new(0, 6)

	local origRot = cardRoot.Rotation
	local shake1 = TweenService:Create(cardRoot, TweenInfo.new(0.08), { Rotation = origRot + 6 })
	shake1:Play()
	shake1.Completed:Wait()
	local shake2 = TweenService:Create(cardRoot, TweenInfo.new(0.08), { Rotation = origRot - 6 })
	shake2:Play()
	shake2.Completed:Wait()
	TweenService:Create(cardRoot, TweenInfo.new(0.1), { Rotation = origRot }):Play()

	local fade = TweenService:Create(glow, TweenInfo.new(0.35), { BackgroundTransparency = 1 })
	fade:Play()
	fade.Completed:Connect(function()
		glow:Destroy()
	end)
end

return CardView
