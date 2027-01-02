--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)

local SeloIconRenderer = {}

local INK = Color3.fromRGB(16, 11, 9)
local PATCH_REST_BG = Color3.fromRGB(38, 22, 16)
local PATCH_HOVER_BG = Color3.fromRGB(12, 42, 68)
local STITCH_COLOR = Color3.fromRGB(108, 66, 38)

local NEON_REST_CYANS = Color3.fromRGB(134, 242, 220)
local NEON_REST_NEG = Color3.fromRGB(238, 86, 86)
local NEON_WORTHY_DARK = Color3.fromRGB(14, 62, 168)
local NEON_WORTHY_LIGHT = Color3.fromRGB(72, 186, 255)
local NEON_HOVER_BLUE = Color3.fromRGB(92, 242, 255)
local NEON_HOVER_STROKE = Color3.fromRGB(64, 224, 255)

local SIN_SIGIL_COLORS: { [string]: { light: Color3, dark: Color3 } } = {
	["Pecado da Preguiça"] = { light = Color3.fromRGB(48, 255, 118), dark = Color3.fromRGB(8, 76, 32) },
	["Pecado da Gula"] = { light = Color3.fromRGB(255, 214, 24), dark = Color3.fromRGB(116, 56, 2) },
	["Pecado da Inveja"] = { light = Color3.fromRGB(208, 72, 255), dark = Color3.fromRGB(60, 10, 104) },
	["Pecado da Avareza"] = { light = Color3.fromRGB(255, 236, 36), dark = Color3.fromRGB(152, 72, 2) },
	["Toque de Midas"] = { light = Color3.fromRGB(255, 224, 28), dark = Color3.fromRGB(132, 62, 0) },
	["Romeu e Julieta"] = { light = Color3.fromRGB(255, 112, 198), dark = Color3.fromRGB(148, 40, 224) },
	Chamariz = { light = Color3.fromRGB(255, 232, 48), dark = Color3.fromRGB(255, 114, 16) },
}

local function isNegativeSelo(seloId: string): boolean
	return seloId == "Frágil" or seloId == "Maldita" or seloId == "Sede de Sangue"
end

--[=[
	Draws crisp vector-block selo artwork inside a stitched dark patch with a subtle glow
	that intensifies to neon blue when hovered.
]=]
function SeloIconRenderer.DrawIcon(badge: GuiObject, seloId: string)
	badge:ClearAllChildren()
	Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 4)

	local sinPalette = SIN_SIGIL_COLORS[seloId]
	local glowCol = if sinPalette then sinPalette.light elseif isNegativeSelo(seloId) then NEON_REST_NEG else NEON_REST_CYANS

	-- Outer stitched border + subtle ambient glow halo inside the patch
	local stroke = Instance.new("UIStroke")
	stroke.Name = "PatchStroke"
	stroke.Color = if sinPalette then sinPalette.light else INK
	stroke.Thickness = if sinPalette then 2.6 else 1.6
	stroke.Parent = badge

	local aura = Instance.new("Frame")
	aura.Name = "SeloAura"
	aura.Size = UDim2.fromScale(if sinPalette then 0.94 else 0.84, if sinPalette then 0.94 else 0.84)
	aura.Position = UDim2.fromScale(0.5, 0.5)
	aura.AnchorPoint = Vector2.new(0.5, 0.5)
	aura.BackgroundColor3 = if sinPalette then Color3.fromRGB(255, 255, 255) else glowCol
	aura.BackgroundTransparency = if sinPalette then 0.16 else 0.72
	aura.BorderSizePixel = 0
	aura.ZIndex = badge.ZIndex + 1
	aura.Parent = badge
	Instance.new("UICorner", aura).CornerRadius = UDim.new(1, 0)
	if sinPalette then
		local auraGrad = Instance.new("UIGradient")
		auraGrad.Name = "SinSigilGrad"
		auraGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, sinPalette.light),
			ColorSequenceKeypoint.new(0.5, sinPalette.dark),
			ColorSequenceKeypoint.new(1, sinPalette.light),
		})
		auraGrad.Parent = aura

		local strokeGrad = Instance.new("UIGradient")
		strokeGrad.Name = "SinSigilStrokeGrad"
		strokeGrad.Color = auraGrad.Color
		strokeGrad.Parent = stroke
	end

	-- Tiny rustic stitched notches around the patch perimeter (matching Inscryption woodcut patch)
	local stitchCoords = {
		{ 0.16, 0.05 }, { 0.50, 0.05 }, { 0.84, 0.05 },
		{ 0.16, 0.95 }, { 0.50, 0.95 }, { 0.84, 0.95 },
		{ 0.05, 0.30 }, { 0.05, 0.70 },
		{ 0.95, 0.30 }, { 0.95, 0.70 },
	}
	for _, sc in stitchCoords do
		local dot = Instance.new("Frame")
		dot.Name = "Stitch"
		dot.Size = UDim2.fromScale(0.09, 0.09)
		dot.Position = UDim2.fromScale(sc[1], sc[2])
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.BackgroundColor3 = STITCH_COLOR
		dot.BorderSizePixel = 0
		dot.ZIndex = badge.ZIndex + 1
		dot.Parent = badge
	end

	local function part(sz: UDim2, pos: UDim2, rot: number, col: Color3, round: boolean?, zOffset: number?, isCoreGlow: boolean?)
		local f = Instance.new("Frame")
		f.Name = if isCoreGlow == false then "GlyphCutout" else "GlyphPart"
		f.Size = sz
		f.Position = pos
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Rotation = rot
		f.BackgroundColor3 = col
		f.BorderSizePixel = 0
		f.ZIndex = badge.ZIndex + 2 + (zOffset or 0)
		f.Parent = badge
		if round then
			Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
		end
		return f
	end

	local col = if isNegativeSelo(seloId)
		then NEON_REST_NEG
		elseif seloId == "Sacrifício Digno"
		then NEON_WORTHY_DARK
		else NEON_REST_CYANS
	if seloId == "Conforto" then
		local heartCol = Color3.fromRGB(255, 112, 128)
		part(UDim2.fromScale(0.36, 0.36), UDim2.fromScale(0.37, 0.38), 0, heartCol, true)
		part(UDim2.fromScale(0.36, 0.36), UDim2.fromScale(0.63, 0.38), 0, heartCol, true)
		part(UDim2.fromScale(0.42, 0.42), UDim2.fromScale(0.50, 0.50), 45, heartCol)
	elseif seloId == "Evolução" then
		part(UDim2.fromScale(0.16, 0.56), UDim2.fromScale(0.50, 0.52), 0, col)
		part(UDim2.fromScale(0.38, 0.14), UDim2.fromScale(0.36, 0.34), -32, col)
		part(UDim2.fromScale(0.38, 0.14), UDim2.fromScale(0.64, 0.34), 32, col)
	elseif seloId == "Bifurcado" then
		part(UDim2.fromScale(0.16, 0.56), UDim2.fromScale(0.32, 0.44), -32, col)
		part(UDim2.fromScale(0.16, 0.56), UDim2.fromScale(0.68, 0.44), 32, col)
		part(UDim2.fromScale(0.28, 0.16), UDim2.fromScale(0.50, 0.72), 0, col)
	elseif seloId == "Cópia" then
		-- Overlapping twin card silhouettes (Fecundity)
		part(UDim2.fromScale(0.36, 0.48), UDim2.fromScale(0.40, 0.56), -8, col)
		part(UDim2.fromScale(0.24, 0.34), UDim2.fromScale(0.40, 0.56), -8, PATCH_REST_BG, false, 1, false)
		part(UDim2.fromScale(0.36, 0.48), UDim2.fromScale(0.62, 0.42), 8, col, false, 2)
		part(UDim2.fromScale(0.14, 0.14), UDim2.fromScale(0.62, 0.42), 45, PATCH_REST_BG, false, 3, false)
	elseif seloId == "Sacrifício Digno" then
		-- Three clustered blood drops matching Black Goat's Worthy Sacrifice
		local drops = {
			{ x = 0.28, y = 0.46, w = 0.22, h = 0.32 },
			{ x = 0.50, y = 0.58, w = 0.22, h = 0.32 },
			{ x = 0.72, y = 0.42, w = 0.22, h = 0.32 },
		}
		for _, dr in drops do
			part(UDim2.fromScale(dr.w, dr.w), UDim2.fromScale(dr.x, dr.y + 0.08), 0, col, true)
			part(UDim2.fromScale(dr.w * 0.62, dr.w * 0.62), UDim2.fromScale(dr.x, dr.y - 0.05), 45, col)
		end
	elseif seloId == "Sacrifício Infinito" then
		-- Horizontal infinity symbol pierced by vertical sacrificial dagger (Many Lives)
		part(UDim2.fromScale(0.34, 0.34), UDim2.fromScale(0.33, 0.54), 0, col, true)
		part(UDim2.fromScale(0.34, 0.34), UDim2.fromScale(0.67, 0.54), 0, col, true)
		part(UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.33, 0.54), 0, PATCH_REST_BG, true, 1, false)
		part(UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.67, 0.54), 0, PATCH_REST_BG, true, 1, false)
		part(UDim2.fromScale(0.14, 0.74), UDim2.fromScale(0.50, 0.50), 0, col, false, 2)
		part(UDim2.fromScale(0.30, 0.10), UDim2.fromScale(0.50, 0.24), 0, col, false, 2)
	elseif seloId == "Quebra Ossos" then
		part(UDim2.fromScale(0.42, 0.36), UDim2.fromScale(0.50, 0.34), 0, col, true)
		part(UDim2.fromScale(0.08, 0.08), UDim2.fromScale(0.42, 0.34), 0, PATCH_REST_BG, true, 1, false)
		part(UDim2.fromScale(0.08, 0.08), UDim2.fromScale(0.58, 0.34), 0, PATCH_REST_BG, true, 1, false)
		part(UDim2.fromScale(0.64, 0.12), UDim2.fromScale(0.50, 0.66), 24, col)
		part(UDim2.fromScale(0.64, 0.12), UDim2.fromScale(0.50, 0.66), -24, col)
	elseif seloId == "Coragem" then
		part(UDim2.fromScale(0.60, 0.18), UDim2.fromScale(0.50, 0.68), 0, col)
		part(UDim2.fromScale(0.14, 0.44), UDim2.fromScale(0.28, 0.48), -16, col)
		part(UDim2.fromScale(0.16, 0.54), UDim2.fromScale(0.50, 0.42), 0, col)
		part(UDim2.fromScale(0.14, 0.44), UDim2.fromScale(0.72, 0.48), 16, col)
	elseif seloId == "Aéreo" then
		part(UDim2.fromScale(0.74, 0.18), UDim2.fromScale(0.48, 0.32), -22, col, true)
		part(UDim2.fromScale(0.58, 0.15), UDim2.fromScale(0.46, 0.50), -14, col, true)
		part(UDim2.fromScale(0.42, 0.13), UDim2.fromScale(0.44, 0.66), -6, col, true)
	elseif seloId == "Medo" then
		part(UDim2.fromScale(0.68, 0.32), UDim2.fromScale(0.50, 0.46), 0, col, true)
		part(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.50, 0.46), 0, Color3.fromRGB(235, 65, 65), true, 1, false)
		part(UDim2.fromScale(0.72, 0.10), UDim2.fromScale(0.50, 0.46), -28, PATCH_REST_BG, false, 2, false)
	elseif seloId == "Fome" then
		-- Voracious open jaws with jagged teeth
		part(UDim2.fromScale(0.68, 0.16), UDim2.fromScale(0.50, 0.26), 0, Color3.fromRGB(255, 166, 92), true)
		part(UDim2.fromScale(0.68, 0.16), UDim2.fromScale(0.50, 0.74), 0, Color3.fromRGB(255, 166, 92), true)
		for _, fx in { 0.30, 0.50, 0.70 } do
			part(UDim2.fromScale(0.11, 0.20), UDim2.fromScale(fx, 0.38), 0, Color3.fromRGB(255, 224, 178))
			part(UDim2.fromScale(0.11, 0.20), UDim2.fromScale(fx, 0.62), 0, Color3.fromRGB(255, 224, 178))
		end
	elseif seloId == "Arranhão" then
		-- Three jagged bleeding claw slashes
		local clawCol = Color3.fromRGB(246, 86, 86)
		part(UDim2.fromScale(0.13, 0.72), UDim2.fromScale(0.28, 0.50), -28, clawCol)
		part(UDim2.fromScale(0.14, 0.78), UDim2.fromScale(0.50, 0.50), -28, clawCol)
		part(UDim2.fromScale(0.13, 0.72), UDim2.fromScale(0.72, 0.50), -28, clawCol)
	elseif seloId == "Bloqueio Aéreo" then
		-- Shield & upward intercept arrow blocking flying strikes
		part(UDim2.fromScale(0.56, 0.64), UDim2.fromScale(0.50, 0.54), 0, col, true)
		part(UDim2.fromScale(0.16, 0.44), UDim2.fromScale(0.50, 0.56), 0, PATCH_REST_BG, false, 1, false)
		part(UDim2.fromScale(0.40, 0.12), UDim2.fromScale(0.50, 0.38), 0, PATCH_REST_BG, false, 1, false)
	elseif seloId == "Rivalidade" then
		-- Short bar vs tall rival pillar (envy comparison)
		part(UDim2.fromScale(0.18, 0.36), UDim2.fromScale(0.32, 0.62), 0, col)
		part(UDim2.fromScale(0.18, 0.66), UDim2.fromScale(0.68, 0.47), 0, col)
		part(UDim2.fromScale(0.24, 0.10), UDim2.fromScale(0.32, 0.34), -35, col)
	elseif seloId == "Carniça" then
		-- Dark feather & rising skull spark (temp HP on enemy death)
		part(UDim2.fromScale(0.34, 0.28), UDim2.fromScale(0.44, 0.64), 0, col, true)
		part(UDim2.fromScale(0.16, 0.58), UDim2.fromScale(0.62, 0.44), 22, col, true)
		part(UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.34, 0.28), 0, Color3.fromRGB(255, 118, 134), true)
	elseif seloId == "Perfuração Máxima" then
		-- Piercing neon-blue lance punching straight through a split target bar
		local pCol = NEON_WORTHY_LIGHT
		part(UDim2.fromScale(0.28, 0.12), UDim2.fromScale(0.24, 0.50), 0, pCol)
		part(UDim2.fromScale(0.28, 0.12), UDim2.fromScale(0.76, 0.50), 0, pCol)
		part(UDim2.fromScale(0.14, 0.78), UDim2.fromScale(0.50, 0.50), 0, pCol)
		part(UDim2.fromScale(0.26, 0.26), UDim2.fromScale(0.50, 0.22), 45, pCol)
	elseif seloId == "Frágil" then
		part(UDim2.fromScale(0.74, 0.14), UDim2.fromScale(0.5, 0.5), 42, ThemeConfig.Colors.BloodCrimson)
		part(UDim2.fromScale(0.74, 0.14), UDim2.fromScale(0.5, 0.5), -42, ThemeConfig.Colors.BloodCrimson)
	elseif seloId == "Maldita" then
		part(UDim2.fromScale(0.24, 0.54), UDim2.fromScale(0.5, 0.52), 0, ThemeConfig.Colors.BloodCrimson, true)
		part(UDim2.fromScale(0.56, 0.14), UDim2.fromScale(0.5, 0.24), 0, ThemeConfig.Colors.BloodCrimson)
	elseif seloId == "Pedágio" then
		-- Gold coin & toll chain mark (orange-gold neon)
		local tollCol = Color3.fromRGB(255, 174, 42)
		part(UDim2.fromScale(0.62, 0.62), UDim2.fromScale(0.5, 0.5), 0, tollCol, true)
		part(UDim2.fromScale(0.36, 0.36), UDim2.fromScale(0.5, 0.5), 0, PATCH_REST_BG, true, 1, false)
		part(UDim2.fromScale(0.14, 0.78), UDim2.fromScale(0.5, 0.5), 0, Color3.fromRGB(255, 98, 36), false, 2)
		part(UDim2.fromScale(0.76, 0.12), UDim2.fromScale(0.5, 0.26), 0, tollCol, false, 2)
	elseif seloId == "Segurança" then
		-- Neon blue armored shield emblem (Tatu-bola)
		local shLight = NEON_WORTHY_LIGHT
		local shDark = NEON_WORTHY_DARK
		part(UDim2.fromScale(0.64, 0.68), UDim2.fromScale(0.5, 0.52), 0, shLight, true)
		part(UDim2.fromScale(0.42, 0.46), UDim2.fromScale(0.5, 0.52), 0, shDark, true, 1)
		part(UDim2.fromScale(0.16, 0.50), UDim2.fromScale(0.5, 0.52), 0, NEON_HOVER_BLUE, false, 2)
		part(UDim2.fromScale(0.44, 0.14), UDim2.fromScale(0.5, 0.44), 0, NEON_HOVER_BLUE, false, 2)
	elseif seloId == "Cavar" then
		-- Digging shovel / burrow mound (Toupeira-da-mina)
		local dirtCol = Color3.fromRGB(218, 174, 114)
		part(UDim2.fromScale(0.72, 0.24), UDim2.fromScale(0.5, 0.74), 0, dirtCol, true)
		part(UDim2.fromScale(0.14, 0.50), UDim2.fromScale(0.5, 0.40), 22, col, false, 1)
		part(UDim2.fromScale(0.28, 0.26), UDim2.fromScale(0.42, 0.56), 22, col, true, 2)
	elseif seloId == "Vasculhar" then
		-- Search fan + eye / talon (Pega-rabuda)
		part(UDim2.fromScale(0.30, 0.44), UDim2.fromScale(0.36, 0.52), -18, col)
		part(UDim2.fromScale(0.30, 0.44), UDim2.fromScale(0.64, 0.52), 18, col)
		part(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.50, 0.34), 0, NEON_WORTHY_LIGHT, true, 2)
		part(UDim2.fromScale(0.08, 0.08), UDim2.fromScale(0.50, 0.34), 0, PATCH_REST_BG, true, 3, false)
	elseif seloId == "Acumular" then
		-- Gleaming coin hoard + bone (Rato-do-tesouro)
		local goldCol = Color3.fromRGB(250, 206, 68)
		part(UDim2.fromScale(0.32, 0.32), UDim2.fromScale(0.34, 0.60), 0, goldCol, true)
		part(UDim2.fromScale(0.32, 0.32), UDim2.fromScale(0.66, 0.60), 0, goldCol, true)
		part(UDim2.fromScale(0.32, 0.32), UDim2.fromScale(0.50, 0.36), 0, goldCol, true, 1)
		part(UDim2.fromScale(0.12, 0.12), UDim2.fromScale(0.50, 0.36), 45, PATCH_REST_BG, false, 2, false)
	elseif seloId == "Mutilador de Ossos" then
		-- Three jagged bone shards + cleaver bar (Rato-do-tesouro)
		part(UDim2.fromScale(0.68, 0.12), UDim2.fromScale(0.5, 0.50), -28, col, false, 2)
		part(UDim2.fromScale(0.14, 0.46), UDim2.fromScale(0.28, 0.52), 12, Color3.fromRGB(240, 232, 212), true)
		part(UDim2.fromScale(0.14, 0.52), UDim2.fromScale(0.50, 0.52), 0, Color3.fromRGB(240, 232, 212), true)
		part(UDim2.fromScale(0.14, 0.46), UDim2.fromScale(0.72, 0.52), -12, Color3.fromRGB(240, 232, 212), true)
	elseif seloId == "Custo-Benefício" then
		-- Gold coin & downward discount chevron next to bone (Sapo-cofre)
		local goldCol = Color3.fromRGB(250, 206, 68)
		part(UDim2.fromScale(0.42, 0.42), UDim2.fromScale(0.36, 0.44), 0, goldCol, true)
		part(UDim2.fromScale(0.16, 0.48), UDim2.fromScale(0.72, 0.46), 0, col)
		part(UDim2.fromScale(0.32, 0.14), UDim2.fromScale(0.72, 0.66), 34, col)
	elseif seloId == "Cobrança" then
		-- Tax coin + claw strike (Dragão-de-komodo)
		local goldCol = Color3.fromRGB(250, 206, 68)
		part(UDim2.fromScale(0.46, 0.46), UDim2.fromScale(0.58, 0.42), 0, goldCol, true)
		part(UDim2.fromScale(0.14, 0.72), UDim2.fromScale(0.34, 0.52), -24, Color3.fromRGB(246, 86, 86), false, 2)
	elseif seloId == "Sede de Sangue" then
		-- Jagged blood fang & droplet (Dragão-de-komodo)
		local bloodCol = Color3.fromRGB(246, 64, 72)
		part(UDim2.fromScale(0.28, 0.42), UDim2.fromScale(0.36, 0.36), 14, Color3.fromRGB(242, 234, 218))
		part(UDim2.fromScale(0.28, 0.42), UDim2.fromScale(0.64, 0.36), -14, Color3.fromRGB(242, 234, 218))
		part(UDim2.fromScale(0.30, 0.30), UDim2.fromScale(0.50, 0.66), 0, bloodCol, true, 1)
		part(UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.50, 0.54), 45, bloodCol, false, 1)
	elseif seloId == "Drenar" then
		-- Blood drop feeding upward into a heart bar (Sanguessuga)
		local drainCol = Color3.fromRGB(246, 92, 114)
		part(UDim2.fromScale(0.34, 0.34), UDim2.fromScale(0.36, 0.34), 0, drainCol, true)
		part(UDim2.fromScale(0.34, 0.34), UDim2.fromScale(0.64, 0.34), 0, drainCol, true)
		part(UDim2.fromScale(0.38, 0.38), UDim2.fromScale(0.50, 0.44), 45, drainCol)
		part(UDim2.fromScale(0.14, 0.28), UDim2.fromScale(0.50, 0.74), 0, col, true, 1)
		part(UDim2.fromScale(0.28, 0.10), UDim2.fromScale(0.50, 0.68), 0, col, false, 1)
	elseif seloId == "Sacrifício" then
		-- Pile of 6 ritual bones radiating around a dark skull/drop (Rei dos ratos)
		local boneCol = Color3.fromRGB(242, 232, 206)
		part(UDim2.fromScale(0.68, 0.13), UDim2.fromScale(0.50, 0.30), 28, boneCol)
		part(UDim2.fromScale(0.68, 0.13), UDim2.fromScale(0.50, 0.30), -28, boneCol)
		part(UDim2.fromScale(0.72, 0.13), UDim2.fromScale(0.50, 0.58), 18, boneCol)
		part(UDim2.fromScale(0.72, 0.13), UDim2.fromScale(0.50, 0.58), -18, boneCol)
		part(UDim2.fromScale(0.46, 0.12), UDim2.fromScale(0.50, 0.80), 0, Color3.fromRGB(255, 210, 128), false, 1)
	elseif seloId == "Banquete" then
		-- Plate + crossed fork/knife + bone reward (Formiga-cortadeira)
		part(UDim2.fromScale(0.56, 0.56), UDim2.fromScale(0.50, 0.52), 0, col, true)
		part(UDim2.fromScale(0.36, 0.36), UDim2.fromScale(0.50, 0.52), 0, PATCH_REST_BG, true, 1, false)
		part(UDim2.fromScale(0.10, 0.62), UDim2.fromScale(0.18, 0.50), 0, Color3.fromRGB(244, 212, 122), false, 2)
		part(UDim2.fromScale(0.10, 0.62), UDim2.fromScale(0.82, 0.50), 0, Color3.fromRGB(244, 212, 122), false, 2)
		part(UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.50, 0.52), 45, col, false, 2)
	elseif seloId == "Imortal" then
		-- Circular rebirth ring with skull/cross inside (Barata — Unkillable)
		part(UDim2.fromScale(0.72, 0.72), UDim2.fromScale(0.50, 0.50), 0, col, true)
		part(UDim2.fromScale(0.46, 0.46), UDim2.fromScale(0.50, 0.50), 0, PATCH_REST_BG, true, 1, false)
		part(UDim2.fromScale(0.28, 0.28), UDim2.fromScale(0.50, 0.48), 0, col, true, 2)
		part(UDim2.fromScale(0.16, 0.14), UDim2.fromScale(0.50, 0.66), 0, col, false, 2)
		part(UDim2.fromScale(0.20, 0.12), UDim2.fromScale(0.78, 0.26), 34, col, false, 3)
	elseif seloId == "Líder" then
		-- Alpha crown + left sword tip / right shield dot (Lobo Alfa)
		local goldCol = Color3.fromRGB(252, 206, 76)
		part(UDim2.fromScale(0.62, 0.16), UDim2.fromScale(0.50, 0.62), 0, goldCol)
		part(UDim2.fromScale(0.16, 0.34), UDim2.fromScale(0.26, 0.46), -14, goldCol)
		part(UDim2.fromScale(0.16, 0.42), UDim2.fromScale(0.50, 0.40), 0, goldCol)
		part(UDim2.fromScale(0.16, 0.34), UDim2.fromScale(0.74, 0.46), 14, goldCol)
		part(UDim2.fromScale(0.14, 0.14), UDim2.fromScale(0.20, 0.78), 45, Color3.fromRGB(255, 118, 86), false, 1)
		part(UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.80, 0.78), 0, Color3.fromRGB(118, 242, 162), true, 1)
	elseif seloId == "Fedorento" then
		-- Wavy foul vapor plumes rising (Gambá — Stinky)
		local stinkCol = Color3.fromRGB(152, 212, 92)
		part(UDim2.fromScale(0.14, 0.56), UDim2.fromScale(0.28, 0.52), -14, stinkCol, true)
		part(UDim2.fromScale(0.14, 0.66), UDim2.fromScale(0.50, 0.46), 10, stinkCol, true)
		part(UDim2.fromScale(0.14, 0.56), UDim2.fromScale(0.72, 0.52), -14, stinkCol, true)
		part(UDim2.fromScale(0.68, 0.12), UDim2.fromScale(0.50, 0.80), 0, stinkCol, true)
	elseif seloId == "Pecado da Preguiça" then
		local sc = SIN_SIGIL_COLORS["Pecado da Preguiça"].light
		part(UDim2.fromScale(0.58, 0.58), UDim2.fromScale(0.48, 0.50), 0, sc, true)
		part(UDim2.fromScale(0.42, 0.46), UDim2.fromScale(0.58, 0.44), 0, PATCH_REST_BG, true, 1, false)
		part(UDim2.fromScale(0.24, 0.08), UDim2.fromScale(0.66, 0.34), 0, Color3.fromRGB(220, 255, 228), false, 2)
		part(UDim2.fromScale(0.24, 0.08), UDim2.fromScale(0.66, 0.46), 0, Color3.fromRGB(220, 255, 228), false, 2)
		part(UDim2.fromScale(0.26, 0.08), UDim2.fromScale(0.66, 0.40), -42, Color3.fromRGB(220, 255, 228), false, 2)
	elseif seloId == "Pecado da Gula" then
		local gc = SIN_SIGIL_COLORS["Pecado da Gula"].light
		part(UDim2.fromScale(0.14, 0.58), UDim2.fromScale(0.24, 0.46), -22, gc, true)
		part(UDim2.fromScale(0.14, 0.58), UDim2.fromScale(0.76, 0.46), 22, gc, true)
		part(UDim2.fromScale(0.44, 0.20), UDim2.fromScale(0.50, 0.38), 0, Color3.fromRGB(255, 245, 190), true, 1)
		part(UDim2.fromScale(0.44, 0.20), UDim2.fromScale(0.50, 0.66), 0, Color3.fromRGB(255, 245, 190), true, 1)
	elseif seloId == "Pecado da Inveja" then
		local ec = SIN_SIGIL_COLORS["Pecado da Inveja"].light
		part(UDim2.fromScale(0.72, 0.40), UDim2.fromScale(0.50, 0.42), 0, ec, true)
		part(UDim2.fromScale(0.14, 0.34), UDim2.fromScale(0.50, 0.42), 0, PATCH_REST_BG, true, 1, false)
		part(UDim2.fromScale(0.10, 0.28), UDim2.fromScale(0.38, 0.72), 10, Color3.fromRGB(246, 224, 255), false, 1)
		part(UDim2.fromScale(0.10, 0.28), UDim2.fromScale(0.62, 0.72), -10, Color3.fromRGB(246, 224, 255), false, 1)
	elseif seloId == "Pecado da Avareza" then
		local grc = SIN_SIGIL_COLORS["Pecado da Avareza"].light
		part(UDim2.fromScale(0.52, 0.52), UDim2.fromScale(0.50, 0.50), 45, grc)
		part(UDim2.fromScale(0.28, 0.28), UDim2.fromScale(0.50, 0.50), 45, PATCH_REST_BG, false, 1, false)
		part(UDim2.fromScale(0.14, 0.14), UDim2.fromScale(0.50, 0.50), 0, Color3.fromRGB(255, 250, 200), true, 2)
	elseif seloId == "Toque de Midas" then
		local skullGold = Color3.fromRGB(255, 226, 74)
		part(UDim2.fromScale(0.56, 0.48), UDim2.fromScale(0.50, 0.40), 0, skullGold, true)
		part(UDim2.fromScale(0.36, 0.24), UDim2.fromScale(0.50, 0.72), 0, skullGold, false)
		part(UDim2.fromScale(0.13, 0.13), UDim2.fromScale(0.39, 0.40), 0, PATCH_REST_BG, true, 1, false)
		part(UDim2.fromScale(0.13, 0.13), UDim2.fromScale(0.61, 0.40), 0, PATCH_REST_BG, true, 1, false)
		part(UDim2.fromScale(0.06, 0.14), UDim2.fromScale(0.42, 0.74), 0, PATCH_REST_BG, false, 1, false)
		part(UDim2.fromScale(0.06, 0.14), UDim2.fromScale(0.58, 0.74), 0, PATCH_REST_BG, false, 1, false)
	elseif seloId == "Morte Instantânea" then
		-- Twin venomous viper fangs + crimson skull droplet (Víbora)
		local fangCol = Color3.fromRGB(224, 62, 118)
		part(UDim2.fromScale(0.54, 0.24), UDim2.fromScale(0.50, 0.26), 0, col, true)
		part(UDim2.fromScale(0.12, 0.44), UDim2.fromScale(0.36, 0.48), 8, Color3.fromRGB(248, 240, 228))
		part(UDim2.fromScale(0.12, 0.44), UDim2.fromScale(0.64, 0.48), -8, Color3.fromRGB(248, 240, 228))
		part(UDim2.fromScale(0.18, 0.24), UDim2.fromScale(0.36, 0.76), 45, fangCol)
		part(UDim2.fromScale(0.18, 0.24), UDim2.fromScale(0.64, 0.76), 45, fangCol)
	elseif seloId == "Emboscada Feroz" then
		-- Snapping toothed wolf jaws counter-bite (Lobo-guará)
		local biteCol = Color3.fromRGB(246, 86, 62)
		part(UDim2.fromScale(0.72, 0.14), UDim2.fromScale(0.50, 0.26), 0, biteCol)
		part(UDim2.fromScale(0.72, 0.14), UDim2.fromScale(0.50, 0.74), 0, biteCol)
		for _, fx in { 0.28, 0.44, 0.60, 0.72 } do
			part(UDim2.fromScale(0.10, 0.18), UDim2.fromScale(fx, 0.38), 0, Color3.fromRGB(248, 240, 228))
			part(UDim2.fromScale(0.10, 0.18), UDim2.fromScale(fx, 0.62), 0, Color3.fromRGB(248, 240, 228))
		end
	elseif seloId == "Atrapalhão" then
		-- Counter-crossing swap arrows (Gato-persa)
		local swapCol = Color3.fromRGB(238, 184, 72)
		part(UDim2.fromScale(0.64, 0.13), UDim2.fromScale(0.46, 0.36), 0, swapCol)
		part(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.74, 0.36), 45, swapCol)
		part(UDim2.fromScale(0.64, 0.13), UDim2.fromScale(0.54, 0.66), 0, Color3.fromRGB(168, 118, 248))
		part(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.26, 0.66), 45, Color3.fromRGB(168, 118, 248))
	elseif seloId == "Usurpar" then
		-- Grasping talon claw stealing a glowing diamond seal (Gralha-picaça)
		local stealCol = Color3.fromRGB(178, 108, 255)
		part(UDim2.fromScale(0.28, 0.28), UDim2.fromScale(0.50, 0.62), 45, stealCol)
		part(UDim2.fromScale(0.12, 0.44), UDim2.fromScale(0.28, 0.38), 22, col)
		part(UDim2.fromScale(0.12, 0.48), UDim2.fromScale(0.50, 0.32), 0, col)
		part(UDim2.fromScale(0.12, 0.44), UDim2.fromScale(0.72, 0.38), -22, col)
	elseif seloId == "Veneno" then
		-- Bubbling toxic venom flask / drop (Jararaca)
		local venCol = Color3.fromRGB(122, 236, 78)
		part(UDim2.fromScale(0.48, 0.48), UDim2.fromScale(0.50, 0.62), 0, venCol, true)
		part(UDim2.fromScale(0.26, 0.26), UDim2.fromScale(0.50, 0.40), 45, venCol)
		part(UDim2.fromScale(0.14, 0.14), UDim2.fromScale(0.38, 0.20), 0, venCol, true)
		part(UDim2.fromScale(0.11, 0.11), UDim2.fromScale(0.64, 0.24), 0, Color3.fromRGB(200, 255, 160), true)
		part(UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.50, 0.62), 45, PATCH_REST_BG, false, 1, false)
	elseif seloId == "Bolsa de Moedas" then
		-- Golden money sack tied at the neck with coin gleam (Formiga-de-pote)
		local goldCol = Color3.fromRGB(252, 206, 62)
		part(UDim2.fromScale(0.62, 0.52), UDim2.fromScale(0.50, 0.62), 0, goldCol, true)
		part(UDim2.fromScale(0.36, 0.14), UDim2.fromScale(0.50, 0.34), 0, Color3.fromRGB(218, 128, 38))
		part(UDim2.fromScale(0.28, 0.20), UDim2.fromScale(0.50, 0.22), 0, goldCol)
		part(UDim2.fromScale(0.18, 0.22), UDim2.fromScale(0.50, 0.64), 0, PATCH_REST_BG, true, 1, false)
	elseif seloId == "Ganância" then
		-- Stacked gold bars + upward crimson-gold arrow (Corvo Dourado)
		local goldCol = Color3.fromRGB(255, 214, 58)
		part(UDim2.fromScale(0.64, 0.18), UDim2.fromScale(0.50, 0.76), 0, goldCol)
		part(UDim2.fromScale(0.50, 0.18), UDim2.fromScale(0.50, 0.54), 0, goldCol)
		part(UDim2.fromScale(0.20, 0.42), UDim2.fromScale(0.50, 0.30), 0, Color3.fromRGB(255, 118, 48))
		part(UDim2.fromScale(0.26, 0.26), UDim2.fromScale(0.50, 0.20), 45, Color3.fromRGB(255, 224, 92))
	elseif seloId == "Quebra-nozes" then
		-- Heavy crab pincer cracking an opposing seal diamond (Caranguejo-violinista)
		local crabCol = Color3.fromRGB(246, 98, 62)
		part(UDim2.fromScale(0.24, 0.52), UDim2.fromScale(0.30, 0.50), 22, crabCol, true)
		part(UDim2.fromScale(0.24, 0.52), UDim2.fromScale(0.70, 0.50), -22, crabCol, true)
		part(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.50, 0.50), 45, Color3.fromRGB(255, 216, 72))
		part(UDim2.fromScale(0.06, 0.32), UDim2.fromScale(0.50, 0.50), 24, PATCH_REST_BG, false, 1, false)
	elseif seloId == "Vasculhador" then
		-- Beak plucking shimmering coin droplets (Gralha-de-bico-vermelho)
		local coinCol = Color3.fromRGB(255, 220, 72)
		part(UDim2.fromScale(0.38, 0.38), UDim2.fromScale(0.38, 0.62), 0, coinCol, true)
		part(UDim2.fromScale(0.28, 0.28), UDim2.fromScale(0.66, 0.42), 0, coinCol, true)
		part(UDim2.fromScale(0.42, 0.14), UDim2.fromScale(0.36, 0.32), 28, Color3.fromRGB(238, 74, 58))
	elseif seloId == "Renda" then
		-- Coin with upright yield stalk & sparkle (Rato-toupeira)
		local goldCol = Color3.fromRGB(255, 218, 74)
		part(UDim2.fromScale(0.54, 0.54), UDim2.fromScale(0.50, 0.54), 0, goldCol, true)
		part(UDim2.fromScale(0.14, 0.34), UDim2.fromScale(0.50, 0.54), 0, PATCH_REST_BG, false, 1, false)
		part(UDim2.fromScale(0.32, 0.12), UDim2.fromScale(0.50, 0.20), 0, Color3.fromRGB(168, 255, 138))
	elseif seloId == "Investimento" then
		-- Glowing neon yellow diamond coin & + arrow (Feneco-do-deserto)
		local invCol = Color3.fromRGB(255, 238, 86)
		part(UDim2.fromScale(0.54, 0.54), UDim2.fromScale(0.50, 0.54), 45, invCol)
		part(UDim2.fromScale(0.14, 0.36), UDim2.fromScale(0.50, 0.54), 0, PATCH_REST_BG, false, 1, false)
		part(UDim2.fromScale(0.36, 0.14), UDim2.fromScale(0.50, 0.54), 0, PATCH_REST_BG, false, 1, false)
	elseif seloId == "Ataque da Balança" then
		-- Twin balance beam & pans glowing orange-red (Hamster special attack)
		local scaleCol = Color3.fromRGB(255, 118, 42)
		part(UDim2.fromScale(0.14, 0.64), UDim2.fromScale(0.50, 0.50), 0, scaleCol)
		part(UDim2.fromScale(0.76, 0.12), UDim2.fromScale(0.50, 0.28), 0, scaleCol)
		part(UDim2.fromScale(0.24, 0.14), UDim2.fromScale(0.22, 0.56), 0, Color3.fromRGB(255, 68, 42), true)
		part(UDim2.fromScale(0.24, 0.14), UDim2.fromScale(0.78, 0.56), 0, Color3.fromRGB(255, 186, 62), true)
	elseif seloId == "Romeu e Julieta" then
		-- Twin bound lovers' heart with glowing pink-violet core diamond
		local rjPink = Color3.fromRGB(255, 128, 212)
		local rjPurple = Color3.fromRGB(186, 88, 255)
		part(UDim2.fromScale(0.42, 0.42), UDim2.fromScale(0.35, 0.40), 0, rjPink, true)
		part(UDim2.fromScale(0.42, 0.42), UDim2.fromScale(0.65, 0.40), 0, rjPurple, true)
		part(UDim2.fromScale(0.48, 0.48), UDim2.fromScale(0.50, 0.56), 45, rjPink)
		part(UDim2.fromScale(0.20, 0.20), UDim2.fromScale(0.50, 0.46), 45, PATCH_REST_BG, false, 1, false)
	elseif seloId == "Chamariz" then
		-- Vibrant yellow-to-orange glowing 3-spire royal crown
		local crownGold = Color3.fromRGB(255, 232, 64)
		local crownOrange = Color3.fromRGB(255, 126, 24)
		part(UDim2.fromScale(0.76, 0.22), UDim2.fromScale(0.50, 0.72), 0, crownOrange)
		part(UDim2.fromScale(0.16, 0.42), UDim2.fromScale(0.20, 0.46), -14, crownGold)
		part(UDim2.fromScale(0.18, 0.54), UDim2.fromScale(0.50, 0.40), 0, crownGold)
		part(UDim2.fromScale(0.16, 0.42), UDim2.fromScale(0.80, 0.46), 14, crownGold)
		part(UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.50, 0.72), 45, Color3.fromRGB(255, 248, 210), false, 1)
	else
		part(UDim2.fromScale(0.42, 0.42), UDim2.fromScale(0.5, 0.5), 45, col)
	end
end

--[=[
	Updates a selo patch's glow, neon-blue hover styling, and gentle tremble animation per frame.
]=]
function SeloIconRenderer.UpdatePatchVisual(badge: GuiObject, seloId: string, hovered: boolean, elapsed: number, phase: number)
	if not badge.Parent then
		return
	end
	local aura = badge:FindFirstChild("SeloAura") :: Frame?
	local stroke = badge:FindFirstChild("PatchStroke") :: UIStroke?
	local scale = badge:FindFirstChildOfClass("UIScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Scale = 1
		scale.Parent = badge
	end

	local sinPalette = SIN_SIGIL_COLORS[seloId]
	local pulse = 0.5 + 0.5 * math.sin(elapsed * 3.8 + phase)
	local isDualBlue = (seloId == "Sacrifício Digno" or seloId == "Perfuração Máxima" or seloId == "Segurança")
	local isTollGold = (seloId == "Pedágio")
	local worthyBlue = NEON_WORTHY_DARK:Lerp(NEON_WORTHY_LIGHT, 0.5 + 0.5 * math.sin(elapsed * 4.4 + phase))
	local tollOrangeGold = Color3.fromRGB(255, 118, 22):Lerp(Color3.fromRGB(255, 220, 62), 0.5 + 0.5 * math.sin(elapsed * 4.2 + phase))
	local sinPulseCol = if sinPalette then sinPalette.dark:Lerp(sinPalette.light, 0.35 + 0.65 * pulse) else nil
	local glyphTargetCol = if hovered
		then NEON_HOVER_BLUE
		elseif sinPalette
		then sinPalette.light:Lerp(Color3.new(1, 1, 1), 0.22 + pulse * 0.18)
		elseif isNegativeSelo(seloId)
		then NEON_REST_NEG
		elseif isDualBlue
		then worthyBlue
		elseif isTollGold
		then tollOrangeGold
		elseif seloId == "Conforto"
		then Color3.fromRGB(255, 118, 134)
		else NEON_REST_CYANS

	if hovered then
		badge.BackgroundColor3 = PATCH_HOVER_BG
		if aura then
			aura.BackgroundColor3 = if sinPalette then Color3.fromRGB(255, 255, 255) else NEON_HOVER_BLUE
			aura.BackgroundTransparency = 0.28 + pulse * 0.14
		end
		if stroke then
			stroke.Color = NEON_HOVER_STROKE
			stroke.Thickness = 2.4
		end
		badge.Rotation = math.sin(elapsed * 28 + phase) * 5.2
		(scale :: UIScale).Scale = 1.18 + math.sin(elapsed * 14 + phase) * 0.04
	else
		badge.BackgroundColor3 = if sinPalette then PATCH_REST_BG:Lerp(sinPalette.dark, 0.35) else PATCH_REST_BG
		if aura then
			aura.BackgroundColor3 = if sinPalette
				then Color3.fromRGB(255, 255, 255)
				elseif isNegativeSelo(seloId)
				then NEON_REST_NEG
				elseif isDualBlue
				then worthyBlue
				elseif isTollGold
				then tollOrangeGold
				else NEON_REST_CYANS
			aura.BackgroundTransparency = if sinPalette then (0.12 + pulse * 0.18) elseif (isDualBlue or isTollGold) then (0.34 + pulse * 0.34) else (0.68 + pulse * 0.14)
			local sg = aura:FindFirstChild("SinSigilGrad")
			if sg and sg:IsA("UIGradient") then
				sg.Rotation = (elapsed * 78 + phase * 45) % 360
			end
		end
		if stroke then
			stroke.Color = if sinPalette and sinPulseCol
				then sinPulseCol
				elseif isDualBlue
				then worthyBlue
				elseif isTollGold
				then tollOrangeGold
				else INK
			stroke.Thickness = if sinPalette then 2.6 elseif (isDualBlue or isTollGold) then 2.2 else 1.6
			local stg = stroke:FindFirstChild("SinSigilStrokeGrad")
			if stg and stg:IsA("UIGradient") then
				stg.Rotation = (elapsed * 78 + phase * 45) % 360
			end
		end
		badge.Rotation = 0
		(scale :: UIScale).Scale = 1 + pulse * 0.03
	end

	for _, child in badge:GetChildren() do
		if child:IsA("Frame") and child.Name == "GlyphPart" then
			child.BackgroundColor3 = glyphTargetCol
		elseif child:IsA("Frame") and child.Name == "GlyphCutout" then
			child.BackgroundColor3 = if hovered then PATCH_HOVER_BG else PATCH_REST_BG
		end
	end
end

return SeloIconRenderer
