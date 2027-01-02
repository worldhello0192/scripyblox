--!strict

local ThemeConfig = {}

ThemeConfig.Colors = {
	-- Base dark palette (hand-drawn ink, aged parchment, dark wood)
	AbyssBlack = Color3.fromRGB(8, 7, 9),
	Obsidian = Color3.fromRGB(16, 14, 18),
	DarkWood = Color3.fromRGB(34, 24, 19),
	WarmWood = Color3.fromRGB(56, 38, 28),
	AgedPaper = Color3.fromRGB(214, 198, 165),
	AgedPaperDark = Color3.fromRGB(158, 140, 110),
	InkBlack = Color3.fromRGB(20, 16, 15),
	BoneWhite = Color3.fromRGB(232, 222, 200),
	MutedAsh = Color3.fromRGB(130, 122, 112),
	CandleAmber = Color3.fromRGB(255, 174, 88),
	BloodCrimson = Color3.fromRGB(158, 28, 34),
}

ThemeConfig.SinColors = {
	Sloth = Color3.fromRGB(72, 154, 148),
	Gluttony = Color3.fromRGB(232, 156, 48),
	Envy = Color3.fromRGB(36, 118, 68),
	Greed = Color3.fromRGB(224, 184, 56),
	Lust = Color3.fromRGB(204, 68, 108),
	Pride = Color3.fromRGB(236, 222, 174),
	Wrath = Color3.fromRGB(208, 34, 34),
}

ThemeConfig.Fonts = {
	Title = Enum.Font.Antique,
	Body = Enum.Font.Garamond,
	Mono = Enum.Font.GothamBold,
	Numbers = Enum.Font.DenkOne,
	Heavyweight = Enum.Font.DenkOne,
}

return table.freeze(ThemeConfig)
