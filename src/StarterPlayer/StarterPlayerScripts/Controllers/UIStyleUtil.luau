--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)

local UIStyleUtil = {}

export type ButtonCallbacks = {
	onClick: (() -> ())?,
	onHover: (() -> ())?,
}

function UIStyleUtil.CreateScreenGui(name: string, displayOrder: number, ignoreInset: boolean?): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.DisplayOrder = displayOrder
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = if ignoreInset then Enum.ScreenInsets.None else Enum.ScreenInsets.CoreUISafeInsets
	gui.IgnoreGuiInset = if ignoreInset then true else false
	return gui
end

function UIStyleUtil.StyleParchmentPanel(frame: Frame, strokeColor: Color3?)
	frame.BackgroundColor3 = ThemeConfig.Colors.Obsidian
	frame.BackgroundTransparency = 0.08
	frame.BorderSizePixel = 0

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = strokeColor or ThemeConfig.Colors.AgedPaperDark
	stroke.Thickness = 1.5
	stroke.Transparency = 0.2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
end

function UIStyleUtil.CreateActionButton(
	parent: Instance,
	text: string,
	size: UDim2,
	position: UDim2,
	callbacks: ButtonCallbacks?
): TextButton
	local button = Instance.new("TextButton")
	button.Name = text .. "Button"
	button.Size = size
	button.Position = position
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.BackgroundColor3 = ThemeConfig.Colors.DarkWood
	button.BackgroundTransparency = 0.15
	button.BorderSizePixel = 0
	button.Font = ThemeConfig.Fonts.Title
	button.Text = text
	button.TextColor3 = ThemeConfig.Colors.BoneWhite
	button.TextScaled = true
	button.AutoButtonColor = false

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 14)
	padding.PaddingRight = UDim.new(0, 14)
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 6)
	padding.Parent = button

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 3)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.Color = ThemeConfig.Colors.AgedPaperDark
	stroke.Thickness = 1.2
	stroke.Transparency = 0.35
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = button

	local hoverTweenInfo = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local function applyHoverVisual()
		TweenService:Create(scale, hoverTweenInfo, { Scale = 1.05 }):Play()
		TweenService:Create(button, hoverTweenInfo, {
			BackgroundColor3 = ThemeConfig.Colors.WarmWood,
			TextColor3 = ThemeConfig.Colors.CandleAmber,
		}):Play()
		TweenService:Create(stroke, hoverTweenInfo, {
			Color = ThemeConfig.Colors.CandleAmber,
			Transparency = 0.05,
		}):Play()
		if callbacks and callbacks.onHover then
			callbacks.onHover()
		end
	end

	local function applyIdleVisual()
		TweenService:Create(scale, hoverTweenInfo, { Scale = 1 }):Play()
		TweenService:Create(button, hoverTweenInfo, {
			BackgroundColor3 = ThemeConfig.Colors.DarkWood,
			TextColor3 = ThemeConfig.Colors.BoneWhite,
		}):Play()
		TweenService:Create(stroke, hoverTweenInfo, {
			Color = ThemeConfig.Colors.AgedPaperDark,
			Transparency = 0.35,
		}):Play()
	end

	button.MouseEnter:Connect(applyHoverVisual)
	button.SelectionGained:Connect(applyHoverVisual)
	button.MouseLeave:Connect(applyIdleVisual)
	button.SelectionLost:Connect(applyIdleVisual)

	button.Activated:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.08, Enum.EasingStyle.Quad), { Scale = 0.97 }):Play()
		task.delay(0.08, function()
			if scale.Parent then
				TweenService:Create(scale, hoverTweenInfo, { Scale = 1.03 }):Play()
			end
		end)
		if callbacks and callbacks.onClick then
			callbacks.onClick()
		end
	end)

	button.Parent = parent
	return button
end

--[=[
	Formats prose with Heavyweight-inspired chunky full-height numbers (e.g. +1, 25%, 3/4)
	so numeric stats never shrink in serif or display text.
]=]
function UIStyleUtil.FormatHeavyweightRichText(text: string, numberSize: number?, numberColorHex: string?): string
	local escaped = string.gsub(text, "&", "&amp;")
	escaped = string.gsub(escaped, "<", "&lt;")
	escaped = string.gsub(escaped, ">", "&gt;")

	local sizeAttr = if numberSize then ` size="{math.round(numberSize)}"` else ""
	local colAttr = if numberColorHex then ` color="{numberColorHex}"` else ""
	return string.gsub(escaped, "([+-]?%d+[/%d]*%%?)", function(tok: string): string
		return `<font face="DenkOne"{sizeAttr}{colAttr}><b>{tok}</b></font>`
	end)
end

return UIStyleUtil
