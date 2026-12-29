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
	artButton: TextButton,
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

	local artButton = Instance.new("TextButton")
	artButton.Name = "ArtSlot"
	artButton.Size = UDim2.new(0.86, 0, 0.44, 0)
	artButton.Position = UDim2.new(0.5, 0, 0.4, 0)
	artButton.AnchorPoint = Vector2.new(0.5, 0.5)
	artButton.BackgroundColor3 = ThemeConfig.Colors.Obsidian
	artButton.BorderSizePixel = 0
	artButton.Text = ""
	artButton.AutoButtonColor = false
	artButton.Active = if artClickable then true else false
	artButton.Selectable = if artClickable then true else false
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

	local sigilBox = Instance.new("TextLabel")
	sigilBox.Name = "SigilSlot"
	sigilBox.Size = UDim2.new(0.86, 0, 0, 22)
	sigilBox.Position = UDim2.new(0.5, 0, 0.69, 0)
	sigilBox.AnchorPoint = Vector2.new(0.5, 0.5)
	sigilBox.BackgroundColor3 = ThemeConfig.Colors.AgedPaperDark
	sigilBox.BackgroundTransparency = 0.4
	sigilBox.Font = ThemeConfig.Fonts.Mono
	sigilBox.TextColor3 = ThemeConfig.Colors.InkBlack
	sigilBox.TextScaled = true
	sigilBox.Text = "[ Sem Sigilo ]"
	sigilBox.Parent = root
	Instance.new("UICorner", sigilBox).CornerRadius = UDim.new(0, 3)

	local atkLabel = Instance.new("TextLabel")
	atkLabel.Name = "AttackLabel"
	atkLabel.Size = UDim2.new(0.32, 0, 0, 34)
	atkLabel.Position = UDim2.new(0.08, 0, 0.94, 0)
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
	hpLabel.Size = UDim2.new(0.32, 0, 0, 34)
	hpLabel.Position = UDim2.new(0.92, 0, 0.94, 0)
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

		if data.sigils and #data.sigils > 0 then
			sigilBox.Text = table.concat(data.sigils, " • ")
		else
			sigilBox.Text = "[ Sem Sigilo ]"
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

return CardView
