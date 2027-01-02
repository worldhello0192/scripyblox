--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local IllustrationCatalog = require(ReplicatedStorage.Shared.Configs.IllustrationCatalog)
local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)

local AudioController = require(script.Parent.AudioController)
local SeloIconRenderer = require(script.Parent.SeloIconRenderer)
local SeloJournalController = require(script.Parent.SeloJournalController)

local CardView = {}

type BadgeEntry = {
	badge: TextButton,
	seloId: string,
	hovered2D: boolean,
	hovered3D: boolean,
	phase: number,
}

type Card3DEntry = {
	part: BasePart,
	sgui: SurfaceGui,
	root: Frame,
}

local _activeBadges: { BadgeEntry } = {}
local _rotatingCostGrads: { UIGradient } = {}
local _rjGlowStrokes: { UIStroke } = {}
local _cards3D: { [BasePart]: Card3DEntry } = {}
local _hovered3DBadge: BadgeEntry? = nil
local _hovered2DBadge: BadgeEntry? = nil
local _trackerBound = false
local _elapsed = 0

local function ensureSeloTracker()
	if _trackerBound then
		return
	end
	_trackerBound = true

	RunService.RenderStepped:Connect(function(dt: number)
		_elapsed += dt

		-- Raycast registered 3D cards under cursor to detect selo badge hover in 3D space
		local nextHovered3D: BadgeEntry? = nil
		if not SeloJournalController.IsOpen() then
			local cam = Workspace.CurrentCamera
			if cam then
				local filterList: { Instance } = {}
				for part, entry in _cards3D do
					if part.Parent == nil or not entry.root.Parent then
						_cards3D[part] = nil
					elseif entry.sgui.Enabled then
						table.insert(filterList, part)
					end
				end

				if #filterList > 0 then
					local pos = UserInputService:GetMouseLocation()
					local ray = cam:ViewportPointToRay(pos.X, pos.Y)
					local params = RaycastParams.new()
					params.FilterType = Enum.RaycastFilterType.Include
					params.FilterDescendantsInstances = filterList
					params.IgnoreWater = true

					local res = Workspace:Raycast(ray.Origin, ray.Direction * 48, params)
					if res and res.Instance and res.Instance:IsA("BasePart") then
						local c3d = _cards3D[res.Instance]
						if c3d then
							local localHit = c3d.part.CFrame:PointToObjectSpace(res.Position)
							local sz = c3d.part.Size
							local u, v
							if c3d.sgui.Face == Enum.NormalId.Back then
								u = 0.5 - (localHit.X / math.max(0.01, sz.X))
								v = 0.5 - (localHit.Y / math.max(0.01, sz.Y))
							elseif c3d.sgui.Face == Enum.NormalId.Front then
								u = 0.5 + (localHit.X / math.max(0.01, sz.X))
								v = 0.5 - (localHit.Y / math.max(0.01, sz.Y))
							else
								u = 0.5 - (localHit.Z / math.max(0.01, sz.Z))
								v = 0.5 + (localHit.X / math.max(0.01, sz.X))
							end
							local pxX = u * c3d.sgui.CanvasSize.X
							local pxY = v * c3d.sgui.CanvasSize.Y

							local sigRow = c3d.root:FindFirstChild("SigilsRow")
							local artSlotInst = c3d.root:FindFirstChild("ArtSlot")
							local sigArtLayer = if artSlotInst then artSlotInst:FindFirstChild("SigilsArtLayer") else nil
							for _, b in _activeBadges do
								if b.badge.Parent and (b.badge.Parent == sigRow or b.badge.Parent == sigArtLayer) then
									local bp = b.badge.AbsolutePosition
									local bs = b.badge.AbsoluteSize
									if pxX >= bp.X - 7 and pxX <= bp.X + bs.X + 7 and pxY >= bp.Y - 7 and pxY <= bp.Y + bs.Y + 7 then
										nextHovered3D = b
										break
									end
								end
							end
							if not nextHovered3D then
								local atkLbl = c3d.root:FindFirstChild("AttackLabel")
								local balBadge = if atkLbl then atkLbl:FindFirstChild("BalanceAtkBadge") else nil
								if balBadge and balBadge:IsA("GuiObject") then
									for _, b in _activeBadges do
										if b.badge == balBadge then
											local bp = balBadge.AbsolutePosition
											local bs = balBadge.AbsoluteSize
											if pxX >= bp.X - 6 and pxX <= bp.X + bs.X + 6 and pxY >= bp.Y - 6 and pxY <= bp.Y + bs.Y + 6 then
												nextHovered3D = b
												break
											end
										end
									end
								end
							end
						end
					end
				end
			end
		end

		if nextHovered3D ~= _hovered3DBadge then
			if _hovered3DBadge then
				_hovered3DBadge.hovered3D = false
			end
			_hovered3DBadge = nextHovered3D
			if nextHovered3D then
				nextHovered3D.hovered3D = true
				AudioController.PlaySFX("Hover", 1.32, 0.18)
			end
		end

		-- Animate ambient glow & hover neon/tremble across all visible 2D/3D selo badges
		for idx = #_activeBadges, 1, -1 do
			local b = _activeBadges[idx]
			if not b.badge.Parent then
				if _hovered3DBadge == b then
					_hovered3DBadge = nil
				end
				if _hovered2DBadge == b then
					_hovered2DBadge = nil
				end
				table.remove(_activeBadges, idx)
			elseif b.seloId == "Ataque da Balança" and b.badge.Name == "BalanceAtkBadge" then
				local parentAtk = b.badge.Parent :: TextLabel
				local isHov = (b.hovered2D or b.hovered3D)
				local pulse = 0.5 + 0.5 * math.sin(_elapsed * 4.2 + b.phase)
				local bSt = parentAtk:FindFirstChild("BalanceAtkStroke") :: UIStroke?
				local bGrad = parentAtk:FindFirstChild("BalanceAtkGradient") :: UIGradient?
				if bSt then
					bSt.Color = if isHov then Color3.fromRGB(72, 224, 255) else Color3.fromRGB(255, 112, 32):Lerp(Color3.fromRGB(255, 206, 68), pulse)
					bSt.Thickness = if isHov then 2.8 else 2.0
				end
				if bGrad then
					bGrad.Rotation = 35 + math.sin(_elapsed * 2.4) * 18
				end
				parentAtk.Rotation = if isHov then math.sin(_elapsed * 28 + b.phase) * 4.8 else 0
			else
				SeloIconRenderer.UpdatePatchVisual(b.badge, b.seloId, b.hovered2D or b.hovered3D, _elapsed, b.phase)
			end
		end

		for idx = #_rotatingCostGrads, 1, -1 do
			local g = _rotatingCostGrads[idx]
			if not g.Parent then
				table.remove(_rotatingCostGrads, idx)
			else
				g.Rotation = (_elapsed * 95) % 360
			end
		end

		for idx = #_rjGlowStrokes, 1, -1 do
			local st = _rjGlowStrokes[idx]
			if not st.Parent then
				table.remove(_rjGlowStrokes, idx)
			else
				local pulse = 0.5 + 0.5 * math.sin(_elapsed * 4.4 + idx * 0.7)
				st.Transparency = 0.12 + pulse * 0.28
				local grad = st:FindFirstChild("RomeoJulietGrad")
				if grad and grad:IsA("UIGradient") then
					grad.Rotation = (_elapsed * 72 + idx * 45) % 360
				end
			end
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or SeloJournalController.IsOpen() then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		-- 2D badges open cleanly via badge.Activated (avoids MouseDown opening the modal before MouseUp completes);
		-- 3D SurfaceGui selo badges open via raycast hit on click.
		if not _hovered2DBadge and _hovered3DBadge and _hovered3DBadge.badge.Parent then
			SeloJournalController.Open(_hovered3DBadge.seloId)
		end
	end)
end

--[=[
	Registers a 3D SurfaceGui card so its selo patches glow neon blue on hover
	and open the Selo Dictionary when clicked.
]=]
function CardView.Register3DCard(part: BasePart, sgui: SurfaceGui, root: Frame)
	ensureSeloTracker()
	part.CanQuery = true
	sgui.Active = false
	_cards3D[part] = {
		part = part,
		sgui = sgui,
		root = root,
	}
	part.AncestryChanged:Connect(function(_, parent)
		if not parent then
			_cards3D[part] = nil
		end
	end)
end

function CardView.HasHoveredSelo(): boolean
	return (_hovered3DBadge ~= nil) or (_hovered2DBadge ~= nil)
end

function CardView.TryClickHoveredSelo(): boolean
	local target = _hovered2DBadge or _hovered3DBadge
	if target and target.badge.Parent then
		SeloJournalController.Open(target.seloId)
		return true
	end
	return false
end

function CardView.GetSigilsFromInstance(inst: Instance?): { string }
	if not inst then
		return {}
	end
	local attr = inst:GetAttribute("CardSigils")
	if type(attr) == "string" and attr ~= "" then
		return string.split(attr, "|")
	end
	local cardChild = inst:FindFirstChild("CardFrame", true)
	if cardChild then
		local childAttr = cardChild:GetAttribute("CardSigils")
		if type(childAttr) == "string" and childAttr ~= "" then
			return string.split(childAttr, "|")
		end
	end
	local cur: Instance? = inst.Parent
	while cur do
		if cur:IsA("ScreenGui") then
			break
		end
		local pAttr = cur:GetAttribute("CardSigils")
		if type(pAttr) == "string" and pAttr ~= "" then
			return string.split(pAttr, "|")
		end
		cur = cur.Parent
	end
	return {}
end

export type CardViewData = {
	name: string?,
	species: string?,
	race: string?,
	illustrationId: string?,
	attack: number,
	health: number,
	cost: number?,
	resourceType: string?,
	sigils: { string }?,
	unobtainable: boolean?,
	isMerged: boolean?,
	isBurrowed: boolean?,
	isShielded: boolean?,
}

export type CardViewHandle = {
	root: Frame,
	artButton: any,
	setData: (data: CardViewData) -> (),
}

local INK = Color3.fromRGB(18, 14, 12)
local PARCHMENT = Color3.fromRGB(204, 170, 124)
local PARCHMENT_HIGHLIGHT = Color3.fromRGB(228, 200, 156)
local SHADOW_INK = Color3.fromRGB(48, 36, 26)

local function drawMotif(container: Frame, motif: string, accent: Color3)
	container:ClearAllChildren()

	-- Subtle rustic woodcut cross-hatch ground lines behind every creature
	for i = 1, 5 do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(0.88, 0, 0, 1)
		line.Position = UDim2.fromScale(0.5, 0.14 + (i - 1) * 0.18)
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.BackgroundColor3 = SHADOW_INK
		line.BackgroundTransparency = 0.78
		line.BorderSizePixel = 0
		line.ZIndex = 1
		line.Parent = container
	end

	local function add(size: UDim2, pos: UDim2, rot: number, color: Color3, round: boolean?, z: number?)
		local f = Instance.new("Frame")
		f.Size = size
		f.Position = pos
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Rotation = rot
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		f.ZIndex = z or 2
		f.Parent = container
		if round then
			Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
		end
		return f
	end

	if motif == "Wolf" then
		-- Lobo: pointed ears, heavy cheek ruff, fierce slanted eyes, long muzzle, snarling fangs
		add(UDim2.fromScale(0.16, 0.34), UDim2.fromScale(0.32, 0.24), -16, INK, false, 2)
		add(UDim2.fromScale(0.16, 0.34), UDim2.fromScale(0.68, 0.24), 16, INK, false, 2)
		add(UDim2.fromScale(0.08, 0.20), UDim2.fromScale(0.32, 0.25), -16, PARCHMENT, false, 3)
		add(UDim2.fromScale(0.08, 0.20), UDim2.fromScale(0.68, 0.25), 16, PARCHMENT, false, 3)
		-- Shaggy cheek ruff + skull
		add(UDim2.fromScale(0.66, 0.44), UDim2.fromScale(0.5, 0.52), 0, INK, true, 3)
		add(UDim2.fromScale(0.50, 0.38), UDim2.fromScale(0.5, 0.50), 0, accent, true, 4)
		-- Heavy brow & fierce slanted eyes
		add(UDim2.fromScale(0.14, 0.06), UDim2.fromScale(0.38, 0.43), 18, INK, false, 6)
		add(UDim2.fromScale(0.14, 0.06), UDim2.fromScale(0.62, 0.43), -18, INK, false, 6)
		add(UDim2.fromScale(0.08, 0.07), UDim2.fromScale(0.39, 0.46), 14, PARCHMENT_HIGHLIGHT, true, 5)
		add(UDim2.fromScale(0.08, 0.07), UDim2.fromScale(0.61, 0.46), -14, PARCHMENT_HIGHLIGHT, true, 5)
		-- Long tapered snout + nose + fangs
		add(UDim2.fromScale(0.24, 0.28), UDim2.fromScale(0.5, 0.62), 0, PARCHMENT, true, 5)
		add(UDim2.fromScale(0.12, 0.09), UDim2.fromScale(0.5, 0.64), 0, INK, true, 6)
		add(UDim2.fromScale(0.24, 0.12), UDim2.fromScale(0.5, 0.77), 0, INK, true, 5)
		add(UDim2.fromScale(0.05, 0.09), UDim2.fromScale(0.43, 0.76), 6, PARCHMENT_HIGHLIGHT, false, 6)
		add(UDim2.fromScale(0.05, 0.09), UDim2.fromScale(0.57, 0.76), -6, PARCHMENT_HIGHLIGHT, false, 6)

	elseif motif == "Goat" then
		-- Bode: sweeping curved horns, horizontal ears, rectangular eyes, beard goatee
		add(UDim2.fromScale(0.12, 0.44), UDim2.fromScale(0.32, 0.24), -32, INK, true, 2)
		add(UDim2.fromScale(0.12, 0.44), UDim2.fromScale(0.68, 0.24), 32, INK, true, 2)
		add(UDim2.fromScale(0.09, 0.26), UDim2.fromScale(0.22, 0.18), -58, SHADOW_INK, true, 2)
		add(UDim2.fromScale(0.09, 0.26), UDim2.fromScale(0.78, 0.18), 58, SHADOW_INK, true, 2)
		-- Drooping side ears
		add(UDim2.fromScale(0.24, 0.10), UDim2.fromScale(0.24, 0.44), -16, INK, true, 3)
		add(UDim2.fromScale(0.24, 0.10), UDim2.fromScale(0.76, 0.44), 16, INK, true, 3)
		-- Narrow goat head + muzzle + goatee beard
		add(UDim2.fromScale(0.38, 0.48), UDim2.fromScale(0.5, 0.50), 0, accent, true, 4)
		add(UDim2.fromScale(0.22, 0.30), UDim2.fromScale(0.5, 0.68), 0, PARCHMENT, true, 4)
		add(UDim2.fromScale(0.14, 0.24), UDim2.fromScale(0.5, 0.86), 0, INK, false, 3)
		-- Horizontal rectangular goat pupils
		add(UDim2.fromScale(0.11, 0.08), UDim2.fromScale(0.40, 0.46), 0, PARCHMENT_HIGHLIGHT, true, 5)
		add(UDim2.fromScale(0.11, 0.08), UDim2.fromScale(0.60, 0.46), 0, PARCHMENT_HIGHLIGHT, true, 5)
		add(UDim2.fromScale(0.08, 0.03), UDim2.fromScale(0.40, 0.46), 0, INK, false, 6)
		add(UDim2.fromScale(0.08, 0.03), UDim2.fromScale(0.60, 0.46), 0, INK, false, 6)
		add(UDim2.fromScale(0.10, 0.06), UDim2.fromScale(0.5, 0.72), 0, INK, true, 6)

	elseif motif == "WolfCub" then
		-- Lobo filhote: compact wolf pup crouched facing right, small tufted ears, curious bright eye, tail
		add(UDim2.fromScale(0.26, 0.12), UDim2.fromScale(0.22, 0.68), -32, INK, true, 2)
		add(UDim2.fromScale(0.42, 0.34), UDim2.fromScale(0.42, 0.68), 0, INK, true, 3)
		add(UDim2.fromScale(0.30, 0.26), UDim2.fromScale(0.44, 0.68), 0, accent, true, 4)
		-- Small legs
		add(UDim2.fromScale(0.08, 0.22), UDim2.fromScale(0.34, 0.82), 0, INK, false, 2)
		add(UDim2.fromScale(0.08, 0.22), UDim2.fromScale(0.54, 0.82), 0, INK, false, 2)
		-- Pup head + small triangular ears + stubby snout
		add(UDim2.fromScale(0.11, 0.20), UDim2.fromScale(0.55, 0.28), -12, INK, false, 3)
		add(UDim2.fromScale(0.11, 0.20), UDim2.fromScale(0.68, 0.28), 14, INK, false, 3)
		add(UDim2.fromScale(0.28, 0.28), UDim2.fromScale(0.61, 0.44), 0, INK, true, 4)
		add(UDim2.fromScale(0.18, 0.16), UDim2.fromScale(0.75, 0.47), 0, accent, true, 4)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.64, 0.41), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.06, 0.05), UDim2.fromScale(0.83, 0.46), 0, INK, true, 6)

	elseif motif == "Fox" then
		-- Raposa: tall sharp ears with black tips, very slender pointed snout, pale cheek ruffs, bushy tail
		add(UDim2.fromScale(0.16, 0.38), UDim2.fromScale(0.31, 0.24), -18, accent, false, 2)
		add(UDim2.fromScale(0.16, 0.38), UDim2.fromScale(0.69, 0.24), 18, accent, false, 2)
		add(UDim2.fromScale(0.12, 0.14), UDim2.fromScale(0.27, 0.12), -18, INK, false, 3)
		add(UDim2.fromScale(0.12, 0.14), UDim2.fromScale(0.73, 0.12), 18, INK, false, 3)
		-- Fox face diamond + pale cheeks
		add(UDim2.fromScale(0.46, 0.34), UDim2.fromScale(0.5, 0.50), 0, accent, true, 3)
		add(UDim2.fromScale(0.20, 0.18), UDim2.fromScale(0.34, 0.56), 16, PARCHMENT_HIGHLIGHT, true, 4)
		add(UDim2.fromScale(0.20, 0.18), UDim2.fromScale(0.66, 0.56), -16, PARCHMENT_HIGHLIGHT, true, 4)
		-- Narrow pointed muzzle + small black nose + sly eyes
		add(UDim2.fromScale(0.18, 0.26), UDim2.fromScale(0.5, 0.65), 0, accent, true, 5)
		add(UDim2.fromScale(0.08, 0.07), UDim2.fromScale(0.5, 0.76), 0, INK, true, 6)
		add(UDim2.fromScale(0.09, 0.05), UDim2.fromScale(0.40, 0.46), 14, INK, true, 6)
		add(UDim2.fromScale(0.09, 0.05), UDim2.fromScale(0.60, 0.46), -14, INK, true, 6)
		-- Curled fox tail hint at corner
		add(UDim2.fromScale(0.28, 0.16), UDim2.fromScale(0.22, 0.80), -28, accent, true, 2)
		add(UDim2.fromScale(0.12, 0.12), UDim2.fromScale(0.12, 0.74), 0, PARCHMENT_HIGHLIGHT, true, 3)

	elseif motif == "Fennec" then
		-- Feneco: HUGE wide triangular desert ears relative to tiny delicate face
		add(UDim2.fromScale(0.28, 0.54), UDim2.fromScale(0.24, 0.34), -34, INK, false, 2)
		add(UDim2.fromScale(0.28, 0.54), UDim2.fromScale(0.76, 0.34), 34, INK, false, 2)
		add(UDim2.fromScale(0.18, 0.40), UDim2.fromScale(0.25, 0.36), -34, PARCHMENT_HIGHLIGHT, false, 3)
		add(UDim2.fromScale(0.18, 0.40), UDim2.fromScale(0.75, 0.36), 34, PARCHMENT_HIGHLIGHT, false, 3)
		-- Tiny triangular desert fox head & pointed snout
		add(UDim2.fromScale(0.32, 0.28), UDim2.fromScale(0.5, 0.58), 0, accent, true, 4)
		add(UDim2.fromScale(0.14, 0.18), UDim2.fromScale(0.5, 0.71), 0, PARCHMENT, true, 5)
		add(UDim2.fromScale(0.08, 0.09), UDim2.fromScale(0.41, 0.56), 0, INK, true, 6)
		add(UDim2.fromScale(0.08, 0.09), UDim2.fromScale(0.59, 0.56), 0, INK, true, 6)
		add(UDim2.fromScale(0.06, 0.05), UDim2.fromScale(0.5, 0.78), 0, INK, true, 6)

	elseif motif == "Raccoon" then
		-- Guaxinim: round ears, iconic BLACK BANDIT MASK over eyes, white muzzle, ringed striped tail
		add(UDim2.fromScale(0.14, 0.16), UDim2.fromScale(0.32, 0.28), -10, INK, true, 2)
		add(UDim2.fromScale(0.14, 0.16), UDim2.fromScale(0.68, 0.28), 10, INK, true, 2)
		-- Ringed tail curving up on left
		add(UDim2.fromScale(0.22, 0.44), UDim2.fromScale(0.18, 0.62), -16, PARCHMENT, true, 2)
		add(UDim2.fromScale(0.22, 0.09), UDim2.fromScale(0.16, 0.48), -16, INK, false, 3)
		add(UDim2.fromScale(0.22, 0.09), UDim2.fromScale(0.19, 0.64), -16, INK, false, 3)
		add(UDim2.fromScale(0.22, 0.09), UDim2.fromScale(0.22, 0.78), -16, INK, false, 3)
		-- Round head & grey fur
		add(UDim2.fromScale(0.52, 0.46), UDim2.fromScale(0.52, 0.52), 0, accent, true, 3)
		-- Unmistakable black bandit mask
		add(UDim2.fromScale(0.22, 0.14), UDim2.fromScale(0.41, 0.48), 10, INK, true, 4)
		add(UDim2.fromScale(0.22, 0.14), UDim2.fromScale(0.63, 0.48), -10, INK, true, 4)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.41, 0.48), 0, PARCHMENT_HIGHLIGHT, true, 5)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.63, 0.48), 0, PARCHMENT_HIGHLIGHT, true, 5)
		-- Pale snout + dark nose
		add(UDim2.fromScale(0.22, 0.16), UDim2.fromScale(0.52, 0.64), 0, PARCHMENT_HIGHLIGHT, true, 5)
		add(UDim2.fromScale(0.08, 0.06), UDim2.fromScale(0.52, 0.64), 0, INK, true, 6)

	elseif motif == "Bear" then
		-- Urso: massive broad shoulders & skull, SMALL ROUND EARS high on sides, wide roaring jaws & fangs
		add(UDim2.fromScale(0.84, 0.46), UDim2.fromScale(0.5, 0.78), 0, INK, true, 2)
		add(UDim2.fromScale(0.16, 0.18), UDim2.fromScale(0.26, 0.24), 0, INK, true, 3)
		add(UDim2.fromScale(0.16, 0.18), UDim2.fromScale(0.74, 0.24), 0, INK, true, 3)
		add(UDim2.fromScale(0.08, 0.09), UDim2.fromScale(0.26, 0.25), 0, accent, true, 4)
		add(UDim2.fromScale(0.08, 0.09), UDim2.fromScale(0.74, 0.25), 0, accent, true, 4)
		-- Massive broad bear head
		add(UDim2.fromScale(0.64, 0.56), UDim2.fromScale(0.5, 0.48), 0, INK, true, 3)
		add(UDim2.fromScale(0.54, 0.46), UDim2.fromScale(0.5, 0.47), 0, accent, true, 4)
		-- Tiny fierce eyes
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.38, 0.39), 0, PARCHMENT_HIGHLIGHT, true, 5)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.62, 0.39), 0, PARCHMENT_HIGHLIGHT, true, 5)
		-- Heavy snout & wide roaring jaw with fangs
		add(UDim2.fromScale(0.28, 0.22), UDim2.fromScale(0.5, 0.56), 0, PARCHMENT, true, 5)
		add(UDim2.fromScale(0.14, 0.09), UDim2.fromScale(0.5, 0.51), 0, INK, true, 6)
		add(UDim2.fromScale(0.24, 0.20), UDim2.fromScale(0.5, 0.69), 0, INK, true, 6)
		add(UDim2.fromScale(0.05, 0.09), UDim2.fromScale(0.42, 0.64), 0, PARCHMENT_HIGHLIGHT, false, 7)
		add(UDim2.fromScale(0.05, 0.09), UDim2.fromScale(0.58, 0.64), 0, PARCHMENT_HIGHLIGHT, false, 7)

	elseif motif == "Lion" then
		-- Leão: unmistakable THICK RADIATING MANE framing proud feline muzzle & rounded ears
		for a = 0, 7 do
			local ang = math.rad(a * 45)
			add(
				UDim2.fromScale(0.30, 0.30),
				UDim2.fromScale(0.5 + math.cos(ang) * 0.22, 0.50 + math.sin(ang) * 0.22),
				a * 45,
				INK,
				true,
				2
			)
		end
		add(UDim2.fromScale(0.66, 0.70), UDim2.fromScale(0.5, 0.50), 0, SHADOW_INK, true, 3)
		-- Rounded lion ears tucked inside upper mane
		add(UDim2.fromScale(0.13, 0.14), UDim2.fromScale(0.30, 0.26), 0, accent, true, 4)
		add(UDim2.fromScale(0.13, 0.14), UDim2.fromScale(0.70, 0.26), 0, accent, true, 4)
		-- Inner feline face
		add(UDim2.fromScale(0.42, 0.44), UDim2.fromScale(0.5, 0.50), 0, accent, true, 5)
		-- Stern feline eyes & nose ridge
		add(UDim2.fromScale(0.09, 0.06), UDim2.fromScale(0.39, 0.43), 10, INK, true, 6)
		add(UDim2.fromScale(0.09, 0.06), UDim2.fromScale(0.61, 0.43), -10, INK, true, 6)
		add(UDim2.fromScale(0.04, 0.04), UDim2.fromScale(0.39, 0.43), 0, PARCHMENT_HIGHLIGHT, true, 7)
		add(UDim2.fromScale(0.04, 0.04), UDim2.fromScale(0.61, 0.43), 0, PARCHMENT_HIGHLIGHT, true, 7)
		add(UDim2.fromScale(0.24, 0.18), UDim2.fromScale(0.5, 0.59), 0, PARCHMENT, true, 6)
		add(UDim2.fromScale(0.12, 0.08), UDim2.fromScale(0.5, 0.55), 0, INK, true, 7)

	elseif motif == "Turtle" then
		-- Tartaruga: large domed patterned carapace + armored head right + sturdy legs
		add(UDim2.fromScale(0.12, 0.20), UDim2.fromScale(0.26, 0.78), 10, INK, true, 2)
		add(UDim2.fromScale(0.12, 0.20), UDim2.fromScale(0.56, 0.78), -10, INK, true, 2)
		add(UDim2.fromScale(0.62, 0.46), UDim2.fromScale(0.42, 0.54), 0, INK, true, 3)
		add(UDim2.fromScale(0.54, 0.36), UDim2.fromScale(0.42, 0.52), 0, accent, true, 4)
		-- Shell scutes (hex grid lines)
		add(UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.32, 0.46), 0, PARCHMENT, true, 5)
		add(UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.50, 0.46), 0, PARCHMENT, true, 5)
		add(UDim2.fromScale(0.16, 0.14), UDim2.fromScale(0.41, 0.62), 0, PARCHMENT, true, 5)
		-- Extended turtle neck & beaked head
		add(UDim2.fromScale(0.22, 0.16), UDim2.fromScale(0.75, 0.50), -8, INK, true, 4)
		add(UDim2.fromScale(0.18, 0.16), UDim2.fromScale(0.84, 0.45), 0, accent, true, 5)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.86, 0.42), 0, INK, true, 6)

	elseif motif == "Sparrow" then
		-- Pardal: small plump songbird in flight, spread feathered wings, short conical beak, fanned tail
		add(UDim2.fromScale(0.46, 0.20), UDim2.fromScale(0.28, 0.42), -24, INK, true, 2)
		add(UDim2.fromScale(0.46, 0.20), UDim2.fromScale(0.72, 0.42), 24, INK, true, 2)
		add(UDim2.fromScale(0.36, 0.12), UDim2.fromScale(0.30, 0.48), -14, accent, true, 3)
		add(UDim2.fromScale(0.36, 0.12), UDim2.fromScale(0.70, 0.48), 14, accent, true, 3)
		-- Compact round songbird breast + tail
		add(UDim2.fromScale(0.14, 0.24), UDim2.fromScale(0.5, 0.78), 0, INK, false, 2)
		add(UDim2.fromScale(0.26, 0.34), UDim2.fromScale(0.5, 0.54), 0, INK, true, 4)
		add(UDim2.fromScale(0.18, 0.22), UDim2.fromScale(0.5, 0.56), 0, PARCHMENT, true, 5)
		-- Songbird head & short conical beak
		add(UDim2.fromScale(0.20, 0.20), UDim2.fromScale(0.5, 0.34), 0, INK, true, 5)
		add(UDim2.fromScale(0.12, 0.08), UDim2.fromScale(0.62, 0.34), 6, PARCHMENT_HIGHLIGHT, false, 6)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.53, 0.32), 0, PARCHMENT_HIGHLIGHT, true, 6)

	elseif motif == "Curio" then
		-- Curió: sleek black-capped finch with deep chestnut chest, short stout seed beak, perched on twig
		add(UDim2.fromScale(0.72, 0.04), UDim2.fromScale(0.5, 0.74), -6, SHADOW_INK, false, 2)
		add(UDim2.fromScale(0.10, 0.30), UDim2.fromScale(0.30, 0.74), 32, INK, false, 2)
		-- Sleek body + chestnut chest patch
		add(UDim2.fromScale(0.34, 0.38), UDim2.fromScale(0.46, 0.54), -18, INK, true, 3)
		add(UDim2.fromScale(0.22, 0.24), UDim2.fromScale(0.52, 0.58), -10, accent, true, 4)
		-- Dark finch head + thick short conical beak + bright eye
		add(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.56, 0.32), 0, INK, true, 5)
		add(UDim2.fromScale(0.14, 0.10), UDim2.fromScale(0.70, 0.33), 4, PARCHMENT, false, 6)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.59, 0.30), 0, PARCHMENT_HIGHLIGHT, true, 6)

	elseif motif == "Hawk" then
		-- Gavião: fierce diving raptor silhouette, sweeping pointed wings, sharp HOOKED beak, fierce brow
		add(UDim2.fromScale(0.54, 0.22), UDim2.fromScale(0.24, 0.36), -30, INK, true, 2)
		add(UDim2.fromScale(0.54, 0.22), UDim2.fromScale(0.76, 0.36), 30, INK, true, 2)
		add(UDim2.fromScale(0.46, 0.14), UDim2.fromScale(0.28, 0.44), -20, accent, true, 3)
		add(UDim2.fromScale(0.46, 0.14), UDim2.fromScale(0.72, 0.44), 20, accent, true, 3)
		-- Raptor chest + talons
		add(UDim2.fromScale(0.28, 0.40), UDim2.fromScale(0.5, 0.56), 0, INK, true, 4)
		add(UDim2.fromScale(0.18, 0.24), UDim2.fromScale(0.5, 0.60), 0, PARCHMENT, true, 5)
		add(UDim2.fromScale(0.07, 0.16), UDim2.fromScale(0.43, 0.80), -18, INK, false, 4)
		add(UDim2.fromScale(0.07, 0.16), UDim2.fromScale(0.57, 0.80), 18, INK, false, 4)
		-- Fierce head + sharp hooked raptor beak
		add(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.48, 0.30), 0, INK, true, 5)
		add(UDim2.fromScale(0.16, 0.09), UDim2.fromScale(0.62, 0.30), 8, PARCHMENT_HIGHLIGHT, false, 6)
		add(UDim2.fromScale(0.06, 0.10), UDim2.fromScale(0.68, 0.34), 18, PARCHMENT_HIGHLIGHT, false, 6)
		add(UDim2.fromScale(0.06, 0.05), UDim2.fromScale(0.52, 0.28), -12, ThemeConfig.Colors.CandleAmber, true, 7)

	elseif motif == "Pig" then
		-- Porco: stout pig head/snout with flat disc nose, nostrils, floppy ears, curved tusks
		add(UDim2.fromScale(0.22, 0.28), UDim2.fromScale(0.26, 0.26), -36, INK, true, 2)
		add(UDim2.fromScale(0.22, 0.28), UDim2.fromScale(0.74, 0.26), 36, INK, true, 2)
		add(UDim2.fromScale(0.70, 0.58), UDim2.fromScale(0.50, 0.54), 0, INK, true, 3)
		add(UDim2.fromScale(0.60, 0.48), UDim2.fromScale(0.50, 0.54), 0, accent, true, 4)
		-- Round snout & twin nostrils
		add(UDim2.fromScale(0.32, 0.24), UDim2.fromScale(0.50, 0.62), 0, PARCHMENT_HIGHLIGHT, true, 5)
		add(UDim2.fromScale(0.07, 0.10), UDim2.fromScale(0.43, 0.62), 0, INK, true, 6)
		add(UDim2.fromScale(0.07, 0.10), UDim2.fromScale(0.57, 0.62), 0, INK, true, 6)
		-- Small fierce eyes & tusks
		add(UDim2.fromScale(0.07, 0.06), UDim2.fromScale(0.36, 0.42), 12, INK, true, 6)
		add(UDim2.fromScale(0.07, 0.06), UDim2.fromScale(0.64, 0.42), -12, INK, true, 6)
		add(UDim2.fromScale(0.06, 0.14), UDim2.fromScale(0.32, 0.69), -24, PARCHMENT_HIGHLIGHT, false, 6)
		add(UDim2.fromScale(0.06, 0.14), UDim2.fromScale(0.68, 0.69), 24, PARCHMENT_HIGHLIGHT, false, 6)

	elseif motif == "Wolverine" then
		-- Carcaju: low muscular predator with pale dorsal stripe, fierce jaws, and huge front claws
		add(UDim2.fromScale(0.62, 0.34), UDim2.fromScale(0.46, 0.58), -6, INK, true, 2)
		add(UDim2.fromScale(0.48, 0.14), UDim2.fromScale(0.44, 0.48), -8, accent, true, 3)
		add(UDim2.fromScale(0.30, 0.28), UDim2.fromScale(0.68, 0.46), 0, INK, true, 4)
		add(UDim2.fromScale(0.10, 0.14), UDim2.fromScale(0.62, 0.30), 0, INK, true, 4)
		add(UDim2.fromScale(0.14, 0.10), UDim2.fromScale(0.80, 0.48), 8, PARCHMENT, true, 5)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.70, 0.42), 0, ThemeConfig.Colors.BloodCrimson, true, 6)
		-- Iconic slashing foreclaws
		for cx = 1, 3 do
			add(UDim2.fromScale(0.04, 0.22), UDim2.fromScale(0.66 + (cx - 1) * 0.07, 0.78), 22, PARCHMENT_HIGHLIGHT, false, 6)
		end

	elseif motif == "Fly" then
		-- Mosca: bulbous segmented thorax/abdomen, large veined wings, oversized compound eyes
		add(UDim2.fromScale(0.40, 0.24), UDim2.fromScale(0.28, 0.34), -34, PARCHMENT_HIGHLIGHT, true, 2)
		add(UDim2.fromScale(0.40, 0.24), UDim2.fromScale(0.72, 0.34), 34, PARCHMENT_HIGHLIGHT, true, 2)
		add(UDim2.fromScale(0.34, 0.16), UDim2.fromScale(0.29, 0.34), -34, SHADOW_INK, true, 3)
		add(UDim2.fromScale(0.34, 0.16), UDim2.fromScale(0.71, 0.34), 34, SHADOW_INK, true, 3)
		add(UDim2.fromScale(0.26, 0.34), UDim2.fromScale(0.50, 0.62), 0, INK, true, 4)
		add(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.50, 0.42), 0, INK, true, 5)
		add(UDim2.fromScale(0.11, 0.13), UDim2.fromScale(0.43, 0.36), 0, accent, true, 6)
		add(UDim2.fromScale(0.11, 0.13), UDim2.fromScale(0.57, 0.36), 0, accent, true, 6)
		for _, ly in { 0.48, 0.60, 0.72 } do
			add(UDim2.fromScale(0.22, 0.04), UDim2.fromScale(0.32, ly), 24, INK, false, 3)
			add(UDim2.fromScale(0.22, 0.04), UDim2.fromScale(0.68, ly), -24, INK, false, 3)
		end

	elseif motif == "Grasshopper" then
		-- Gafanhoto: elongated insect body facing right, long Z-folded jumping hind leg, antennae
		add(UDim2.fromScale(0.56, 0.18), UDim2.fromScale(0.48, 0.56), -10, INK, true, 3)
		add(UDim2.fromScale(0.44, 0.11), UDim2.fromScale(0.46, 0.55), -10, accent, true, 4)
		add(UDim2.fromScale(0.18, 0.22), UDim2.fromScale(0.74, 0.46), 12, INK, true, 5)
		-- Long jumping hind leg
		add(UDim2.fromScale(0.08, 0.42), UDim2.fromScale(0.34, 0.44), 28, INK, false, 5)
		add(UDim2.fromScale(0.06, 0.40), UDim2.fromScale(0.24, 0.66), -18, INK, false, 5)
		-- Long curved antennae
		add(UDim2.fromScale(0.26, 0.03), UDim2.fromScale(0.84, 0.28), -32, INK, false, 4)
		add(UDim2.fromScale(0.22, 0.03), UDim2.fromScale(0.84, 0.36), -18, INK, false, 4)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.77, 0.43), 0, PARCHMENT_HIGHLIGHT, true, 6)

	elseif motif == "Frog" then
		-- Sapo: wide crouched amphibian body, twin bulging eyes on top, webbed hind legs
		add(UDim2.fromScale(0.22, 0.32), UDim2.fromScale(0.24, 0.66), -34, INK, true, 2)
		add(UDim2.fromScale(0.22, 0.32), UDim2.fromScale(0.76, 0.66), 34, INK, true, 2)
		add(UDim2.fromScale(0.56, 0.44), UDim2.fromScale(0.50, 0.58), 0, INK, true, 3)
		add(UDim2.fromScale(0.46, 0.34), UDim2.fromScale(0.50, 0.60), 0, accent, true, 4)
		-- Bulging frog eyes
		add(UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.37, 0.34), 0, INK, true, 5)
		add(UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.63, 0.34), 0, INK, true, 5)
		add(UDim2.fromScale(0.10, 0.10), UDim2.fromScale(0.37, 0.34), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.10, 0.10), UDim2.fromScale(0.63, 0.34), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.06, 0.03), UDim2.fromScale(0.37, 0.34), 0, INK, false, 7)
		add(UDim2.fromScale(0.06, 0.03), UDim2.fromScale(0.63, 0.34), 0, INK, false, 7)
		-- Wide toad grin
		add(UDim2.fromScale(0.36, 0.04), UDim2.fromScale(0.50, 0.54), 0, INK, true, 6)

	elseif motif == "Vulture" then
		-- Abutre: wide tattered dark wings, hunched feathered ruff, bald curved skull & hooked beak
		add(UDim2.fromScale(0.52, 0.22), UDim2.fromScale(0.24, 0.42), -26, INK, true, 2)
		add(UDim2.fromScale(0.52, 0.22), UDim2.fromScale(0.76, 0.42), 26, INK, true, 2)
		add(UDim2.fromScale(0.38, 0.40), UDim2.fromScale(0.50, 0.58), 0, INK, true, 3)
		add(UDim2.fromScale(0.34, 0.14), UDim2.fromScale(0.50, 0.42), 0, PARCHMENT, true, 4)
		add(UDim2.fromScale(0.20, 0.18), UDim2.fromScale(0.49, 0.28), 10, accent, true, 5)
		add(UDim2.fromScale(0.18, 0.08), UDim2.fromScale(0.63, 0.30), 14, PARCHMENT_HIGHLIGHT, false, 6)
		add(UDim2.fromScale(0.05, 0.10), UDim2.fromScale(0.69, 0.34), 20, PARCHMENT_HIGHLIGHT, false, 6)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.52, 0.26), 0, INK, true, 7)

	elseif motif == "Rat" then
		-- Rato: hunched rodent body, round ears, pointed snout, whiskers & curled tail
		add(UDim2.fromScale(0.28, 0.08), UDim2.fromScale(0.22, 0.72), -26, INK, true, 2)
		add(UDim2.fromScale(0.42, 0.34), UDim2.fromScale(0.46, 0.62), 0, INK, true, 3)
		add(UDim2.fromScale(0.32, 0.24), UDim2.fromScale(0.46, 0.62), 0, accent, true, 4)
		add(UDim2.fromScale(0.13, 0.14), UDim2.fromScale(0.50, 0.34), -12, INK, true, 4)
		add(UDim2.fromScale(0.13, 0.14), UDim2.fromScale(0.62, 0.36), 14, INK, true, 4)
		add(UDim2.fromScale(0.28, 0.18), UDim2.fromScale(0.64, 0.48), 10, INK, true, 5)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.66, 0.45), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.77, 0.50), 0, INK, true, 6)

	elseif motif == "Leech" then
		-- Sanguessuga: segmented curling dark worm body with crimson toothed circular maw
		add(UDim2.fromScale(0.20, 0.36), UDim2.fromScale(0.36, 0.64), -28, INK, true, 2)
		add(UDim2.fromScale(0.22, 0.34), UDim2.fromScale(0.50, 0.50), 22, INK, true, 3)
		add(UDim2.fromScale(0.16, 0.24), UDim2.fromScale(0.50, 0.50), 22, accent, true, 4)
		add(UDim2.fromScale(0.26, 0.26), UDim2.fromScale(0.58, 0.34), 0, INK, true, 5)
		add(UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.58, 0.34), 0, ThemeConfig.Colors.BloodCrimson, true, 6)
		add(UDim2.fromScale(0.09, 0.09), UDim2.fromScale(0.58, 0.34), 0, INK, true, 7)

	elseif motif == "RatKing" then
		-- Rei dos ratos: three intertwined rat heads radiating from a knotted golden tail cluster
		for _, pos in { { 0.30, 0.38, -24 }, { 0.50, 0.30, 0 }, { 0.70, 0.38, 24 } } do
			add(UDim2.fromScale(0.22, 0.20), UDim2.fromScale(pos[1], pos[2]), pos[3], INK, true, 4)
			add(UDim2.fromScale(0.09, 0.09), UDim2.fromScale(pos[1] - 0.06, pos[2] - 0.09), 0, INK, true, 4)
			add(UDim2.fromScale(0.09, 0.09), UDim2.fromScale(pos[1] + 0.06, pos[2] - 0.09), 0, INK, true, 4)
			add(UDim2.fromScale(0.04, 0.04), UDim2.fromScale(pos[1], pos[2] - 0.02), 0, ThemeConfig.Colors.CandleAmber, true, 6)
		end
		add(UDim2.fromScale(0.52, 0.34), UDim2.fromScale(0.50, 0.62), 0, INK, true, 3)
		add(UDim2.fromScale(0.32, 0.20), UDim2.fromScale(0.50, 0.70), 0, accent, true, 5)
		add(UDim2.fromScale(0.18, 0.08), UDim2.fromScale(0.50, 0.66), 24, INK, false, 6)
		add(UDim2.fromScale(0.18, 0.08), UDim2.fromScale(0.50, 0.66), -24, INK, false, 6)

	elseif motif == "LeafcutterAnt" then
		-- Formiga-cortadeira: segmented ant silhouette lifting a notched green leaf banner
		add(UDim2.fromScale(0.38, 0.24), UDim2.fromScale(0.46, 0.28), -20, Color3.fromRGB(108, 154, 72), true, 2)
		add(UDim2.fromScale(0.22, 0.18), UDim2.fromScale(0.30, 0.62), -14, INK, true, 3)
		add(UDim2.fromScale(0.20, 0.16), UDim2.fromScale(0.50, 0.58), 0, INK, true, 4)
		add(UDim2.fromScale(0.18, 0.16), UDim2.fromScale(0.68, 0.54), 10, accent, true, 5)
		add(UDim2.fromScale(0.05, 0.26), UDim2.fromScale(0.36, 0.74), 22, INK, false, 3)
		add(UDim2.fromScale(0.05, 0.26), UDim2.fromScale(0.50, 0.74), 0, INK, false, 3)
		add(UDim2.fromScale(0.05, 0.26), UDim2.fromScale(0.64, 0.74), -22, INK, false, 3)

	elseif motif == "DesertScorpion" then
		-- Escorpião-do-deserto: arched segmented stinger tail, armored body & twin front pincers
		add(UDim2.fromScale(0.16, 0.42), UDim2.fromScale(0.30, 0.40), -26, INK, true, 2)
		add(UDim2.fromScale(0.20, 0.12), UDim2.fromScale(0.42, 0.22), 20, accent, true, 3)
		add(UDim2.fromScale(0.08, 0.14), UDim2.fromScale(0.52, 0.24), 48, ThemeConfig.Colors.BloodCrimson, false, 4)
		add(UDim2.fromScale(0.42, 0.24), UDim2.fromScale(0.48, 0.62), 0, INK, true, 4)
		add(UDim2.fromScale(0.32, 0.16), UDim2.fromScale(0.48, 0.62), 0, accent, true, 5)
		add(UDim2.fromScale(0.18, 0.16), UDim2.fromScale(0.74, 0.48), -18, INK, true, 5)
		add(UDim2.fromScale(0.18, 0.16), UDim2.fromScale(0.74, 0.72), 18, INK, true, 5)

	elseif motif == "Coyote" then
		-- Coiote: lean jagged canine profile, tall pointed ears, narrow muzzle & howling brow
		add(UDim2.fromScale(0.14, 0.30), UDim2.fromScale(0.34, 0.26), -14, INK, false, 2)
		add(UDim2.fromScale(0.14, 0.30), UDim2.fromScale(0.64, 0.26), 14, INK, false, 2)
		add(UDim2.fromScale(0.48, 0.42), UDim2.fromScale(0.48, 0.50), 0, INK, true, 3)
		add(UDim2.fromScale(0.38, 0.32), UDim2.fromScale(0.48, 0.50), 0, accent, true, 4)
		add(UDim2.fromScale(0.28, 0.18), UDim2.fromScale(0.52, 0.66), 6, PARCHMENT, true, 5)
		add(UDim2.fromScale(0.08, 0.06), UDim2.fromScale(0.56, 0.68), 0, INK, true, 6)
		add(UDim2.fromScale(0.06, 0.05), UDim2.fromScale(0.41, 0.46), 10, INK, true, 6)
		add(UDim2.fromScale(0.06, 0.05), UDim2.fromScale(0.57, 0.46), -10, INK, true, 6)

	elseif motif == "Cockroach" then
		-- Barata: glossy oval armored carapace, sweeping long antennae & bristled legs
		add(UDim2.fromScale(0.34, 0.54), UDim2.fromScale(0.50, 0.54), 0, INK, true, 3)
		add(UDim2.fromScale(0.26, 0.44), UDim2.fromScale(0.50, 0.54), 0, accent, true, 4)
		add(UDim2.fromScale(0.16, 0.04), UDim2.fromScale(0.50, 0.48), 0, INK, false, 5)
		add(UDim2.fromScale(0.14, 0.32), UDim2.fromScale(0.36, 0.20), -34, INK, false, 2)
		add(UDim2.fromScale(0.14, 0.32), UDim2.fromScale(0.64, 0.20), 34, INK, false, 2)
		for _, ly in { 0.44, 0.58, 0.72 } do
			add(UDim2.fromScale(0.22, 0.04), UDim2.fromScale(0.26, ly), -20, INK, false, 2)
			add(UDim2.fromScale(0.22, 0.04), UDim2.fromScale(0.74, ly), 20, INK, false, 2)
		end

	elseif motif == "AlphaWolf" then
		-- Lobo Alfa: towering broad-shouldered wolf head, scarred crest, glowing amber eyes & pack ruff
		add(UDim2.fromScale(0.74, 0.44), UDim2.fromScale(0.50, 0.72), 0, INK, true, 2)
		add(UDim2.fromScale(0.16, 0.28), UDim2.fromScale(0.30, 0.24), -16, INK, false, 2)
		add(UDim2.fromScale(0.16, 0.28), UDim2.fromScale(0.70, 0.24), 16, INK, false, 2)
		add(UDim2.fromScale(0.54, 0.46), UDim2.fromScale(0.50, 0.48), 0, INK, true, 3)
		add(UDim2.fromScale(0.44, 0.36), UDim2.fromScale(0.50, 0.48), 0, accent, true, 4)
		add(UDim2.fromScale(0.08, 0.06), UDim2.fromScale(0.39, 0.44), 12, Color3.fromRGB(255, 206, 72), true, 6)
		add(UDim2.fromScale(0.08, 0.06), UDim2.fromScale(0.61, 0.44), -12, Color3.fromRGB(255, 206, 72), true, 6)
		add(UDim2.fromScale(0.26, 0.20), UDim2.fromScale(0.50, 0.62), 0, PARCHMENT_HIGHLIGHT, true, 5)
		add(UDim2.fromScale(0.12, 0.08), UDim2.fromScale(0.50, 0.58), 0, INK, true, 6)

	elseif motif == "Rattlesnake" then
		-- Cascavel: coiled desert viper with raised rattle tail on left & striking fang head on right
		add(UDim2.fromScale(0.52, 0.20), UDim2.fromScale(0.48, 0.74), 0, INK, true, 2)
		add(UDim2.fromScale(0.42, 0.14), UDim2.fromScale(0.48, 0.62), 0, accent, true, 3)
		add(UDim2.fromScale(0.12, 0.34), UDim2.fromScale(0.24, 0.48), -12, PARCHMENT, true, 3)
		add(UDim2.fromScale(0.14, 0.38), UDim2.fromScale(0.62, 0.46), 14, INK, true, 4)
		add(UDim2.fromScale(0.26, 0.18), UDim2.fromScale(0.66, 0.30), -8, accent, true, 5)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.68, 0.28), 0, ThemeConfig.Colors.CandleAmber, true, 6)
		add(UDim2.fromScale(0.14, 0.04), UDim2.fromScale(0.82, 0.32), 10, ThemeConfig.Colors.BloodCrimson, false, 6)

	elseif motif == "Opossum" then
		-- Gambá: pale triangular mask face, dark rounded ears, dark body & subtle foul vapor lines
		add(UDim2.fromScale(0.14, 0.14), UDim2.fromScale(0.32, 0.32), 0, INK, true, 2)
		add(UDim2.fromScale(0.14, 0.14), UDim2.fromScale(0.68, 0.32), 0, INK, true, 2)
		add(UDim2.fromScale(0.54, 0.42), UDim2.fromScale(0.50, 0.56), 0, INK, true, 3)
		add(UDim2.fromScale(0.42, 0.34), UDim2.fromScale(0.50, 0.54), 0, PARCHMENT_HIGHLIGHT, true, 4)
		add(UDim2.fromScale(0.10, 0.10), UDim2.fromScale(0.39, 0.48), 0, INK, true, 5)
		add(UDim2.fromScale(0.10, 0.10), UDim2.fromScale(0.61, 0.48), 0, INK, true, 5)
		add(UDim2.fromScale(0.09, 0.07), UDim2.fromScale(0.50, 0.62), 0, Color3.fromRGB(224, 152, 152), true, 6)
		add(UDim2.fromScale(0.06, 0.18), UDim2.fromScale(0.22, 0.30), -18, accent, true, 2)
		add(UDim2.fromScale(0.06, 0.18), UDim2.fromScale(0.78, 0.28), 18, accent, true, 2)

	elseif motif == "Sin_Sloth" then
		local eye = Color3.fromRGB(255, 250, 224)
		add(UDim2.fromScale(0.76, 0.34), UDim2.fromScale(0.50, 0.78), 0, INK, true, 2)
		add(UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.28, 0.28), 0, accent, true, 3)
		add(UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.72, 0.28), 0, accent, true, 3)
		add(UDim2.fromScale(0.58, 0.50), UDim2.fromScale(0.50, 0.50), 0, INK, true, 4)
		add(UDim2.fromScale(0.48, 0.40), UDim2.fromScale(0.50, 0.50), 0, accent, true, 5)
		add(UDim2.fromScale(0.26, 0.18), UDim2.fromScale(0.50, 0.58), 0, INK, true, 6)
		add(UDim2.fromScale(0.08, 0.06), UDim2.fromScale(0.39, 0.42), 0, eye, true, 7)
		add(UDim2.fromScale(0.08, 0.06), UDim2.fromScale(0.61, 0.42), 0, eye, true, 7)

	elseif motif == "Sin_Gluttony" then
		local eye = Color3.fromRGB(255, 250, 224)
		add(UDim2.fromScale(0.22, 0.24), UDim2.fromScale(0.25, 0.28), -28, accent, true, 2)
		add(UDim2.fromScale(0.22, 0.24), UDim2.fromScale(0.75, 0.28), 28, accent, true, 2)
		add(UDim2.fromScale(0.64, 0.50), UDim2.fromScale(0.50, 0.52), 0, INK, true, 3)
		add(UDim2.fromScale(0.54, 0.42), UDim2.fromScale(0.50, 0.52), 0, accent, true, 4)
		add(UDim2.fromScale(0.30, 0.22), UDim2.fromScale(0.50, 0.60), 0, INK, true, 5)
		add(UDim2.fromScale(0.07, 0.10), UDim2.fromScale(0.43, 0.60), 0, accent, true, 6)
		add(UDim2.fromScale(0.07, 0.10), UDim2.fromScale(0.57, 0.60), 0, accent, true, 6)
		add(UDim2.fromScale(0.08, 0.20), UDim2.fromScale(0.30, 0.64), -28, eye, false, 6)
		add(UDim2.fromScale(0.08, 0.20), UDim2.fromScale(0.70, 0.64), 28, eye, false, 6)
		add(UDim2.fromScale(0.07, 0.06), UDim2.fromScale(0.37, 0.42), 14, INK, true, 6)
		add(UDim2.fromScale(0.07, 0.06), UDim2.fromScale(0.63, 0.42), -14, INK, true, 6)

	elseif motif == "Sin_Envy" then
		local eye = Color3.fromRGB(255, 250, 224)
		add(UDim2.fromScale(0.56, 0.18), UDim2.fromScale(0.50, 0.78), 0, accent, true, 2)
		add(UDim2.fromScale(0.44, 0.16), UDim2.fromScale(0.46, 0.62), -10, accent, true, 3)
		add(UDim2.fromScale(0.14, 0.34), UDim2.fromScale(0.54, 0.46), 14, accent, true, 3)
		add(UDim2.fromScale(0.32, 0.24), UDim2.fromScale(0.50, 0.28), 0, INK, true, 4)
		add(UDim2.fromScale(0.24, 0.18), UDim2.fromScale(0.50, 0.28), 0, accent, true, 5)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.43, 0.26), 0, eye, true, 6)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.57, 0.26), 0, eye, true, 6)
		add(UDim2.fromScale(0.05, 0.14), UDim2.fromScale(0.50, 0.42), 0, Color3.fromRGB(255, 86, 128), false, 6)

	elseif motif == "Sin_Greed" then
		local eye = Color3.fromRGB(255, 250, 224)
		add(UDim2.fromScale(0.18, 0.34), UDim2.fromScale(0.30, 0.26), -18, accent, false, 2)
		add(UDim2.fromScale(0.18, 0.34), UDim2.fromScale(0.70, 0.26), 18, accent, false, 2)
		add(UDim2.fromScale(0.58, 0.40), UDim2.fromScale(0.50, 0.50), 0, INK, true, 3)
		add(UDim2.fromScale(0.46, 0.34), UDim2.fromScale(0.50, 0.48), 0, accent, true, 4)
		add(UDim2.fromScale(0.24, 0.26), UDim2.fromScale(0.50, 0.68), 45, accent, false, 4)
		add(UDim2.fromScale(0.10, 0.08), UDim2.fromScale(0.50, 0.78), 0, INK, true, 5)
		add(UDim2.fromScale(0.12, 0.06), UDim2.fromScale(0.38, 0.48), 18, INK, true, 6)
		add(UDim2.fromScale(0.12, 0.06), UDim2.fromScale(0.62, 0.48), -18, INK, true, 6)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.39, 0.48), 0, eye, true, 7)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.61, 0.48), 0, eye, true, 7)

	elseif motif == "Starvation" then
		-- Fome (Starvation): faithful hand-drawn silhouette matching user's reference image!
		-- Ground ink line
		add(UDim2.fromScale(0.84, 0.04), UDim2.fromScale(0.50, 0.86), 0, INK, false, 2)
		-- Back shaded leg (brownish)
		add(UDim2.fromScale(0.24, 0.10), UDim2.fromScale(0.52, 0.66), 0, SHADOW_INK, false, 2)
		add(UDim2.fromScale(0.10, 0.22), UDim2.fromScale(0.62, 0.76), 0, SHADOW_INK, false, 2)
		-- Front kneeling black leg
		add(UDim2.fromScale(0.12, 0.28), UDim2.fromScale(0.41, 0.72), -24, INK, true, 3)
		add(UDim2.fromScale(0.14, 0.24), UDim2.fromScale(0.33, 0.78), 32, INK, true, 3)
		-- Hunched torso gripping belly
		add(UDim2.fromScale(0.26, 0.40), UDim2.fromScale(0.45, 0.50), 26, INK, true, 4)
		-- Brown hollow stomach cavity inside torso
		add(UDim2.fromScale(0.14, 0.20), UDim2.fromScale(0.44, 0.52), 18, Color3.fromRGB(142, 102, 62), true, 5)
		add(UDim2.fromScale(0.06, 0.10), UDim2.fromScale(0.45, 0.53), -12, INK, true, 6)
		-- Clutching arm behind back + reaching arm forward
		add(UDim2.fromScale(0.10, 0.24), UDim2.fromScale(0.28, 0.42), -36, INK, true, 5)
		add(UDim2.fromScale(0.10, 0.24), UDim2.fromScale(0.36, 0.52), 52, INK, true, 6)
		add(UDim2.fromScale(0.22, 0.09), UDim2.fromScale(0.60, 0.52), 26, INK, true, 5)
		-- Elongated dark head + wide white oval eye + black pupil
		add(UDim2.fromScale(0.28, 0.22), UDim2.fromScale(0.58, 0.27), -8, INK, true, 6)
		add(UDim2.fromScale(0.16, 0.10), UDim2.fromScale(0.60, 0.27), -4, PARCHMENT_HIGHLIGHT, true, 7)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.61, 0.27), 0, INK, true, 8)

	elseif motif == "BlackGoat" then
		-- Cabra Preta: silhouette inspired by Black Goat reference (wide ears, curved horns, occult forehead glyph, twin slit eyes)
		-- Faint stag antler shadow behind left corner (subtle reference nod)
		add(UDim2.fromScale(0.22, 0.26), UDim2.fromScale(0.18, 0.22), -14, SHADOW_INK, true, 1)
		-- Broad neck/bust & head
		add(UDim2.fromScale(0.42, 0.36), UDim2.fromScale(0.32, 0.68), 8, INK, true, 3)
		add(UDim2.fromScale(0.44, 0.48), UDim2.fromScale(0.54, 0.56), -10, INK, true, 4)
		-- Wide horizontal floppy goat ears
		add(UDim2.fromScale(0.26, 0.14), UDim2.fromScale(0.28, 0.44), -16, INK, true, 4)
		add(UDim2.fromScale(0.26, 0.14), UDim2.fromScale(0.76, 0.42), 14, INK, true, 4)
		-- Twin curved horns (outline + pale core highlight)
		add(UDim2.fromScale(0.24, 0.10), UDim2.fromScale(0.38, 0.24), -22, INK, true, 3)
		add(UDim2.fromScale(0.18, 0.06), UDim2.fromScale(0.38, 0.24), -22, PARCHMENT, true, 4)
		add(UDim2.fromScale(0.24, 0.10), UDim2.fromScale(0.66, 0.24), 22, INK, true, 3)
		add(UDim2.fromScale(0.18, 0.06), UDim2.fromScale(0.66, 0.24), 22, PARCHMENT, true, 4)
		-- Occult pale glyph on forehead + pale horizontal goat eyes
		add(UDim2.fromScale(0.10, 0.10), UDim2.fromScale(0.53, 0.40), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.14, 0.03), UDim2.fromScale(0.53, 0.34), 0, PARCHMENT_HIGHLIGHT, false, 6)
		add(UDim2.fromScale(0.10, 0.06), UDim2.fromScale(0.45, 0.54), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.10, 0.06), UDim2.fromScale(0.64, 0.54), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.05, 0.02), UDim2.fromScale(0.45, 0.54), 0, INK, false, 7)
		add(UDim2.fromScale(0.05, 0.02), UDim2.fromScale(0.64, 0.54), 0, INK, false, 7)

	elseif motif == "BlackCat" then
		-- Gato Preto: sleek black cat silhouette facing right with tall curved tail & round wide eyes
		-- Tall J-curved upright tail on the left
		add(UDim2.fromScale(0.09, 0.42), UDim2.fromScale(0.24, 0.46), -12, INK, true, 3)
		add(UDim2.fromScale(0.14, 0.10), UDim2.fromScale(0.26, 0.27), -28, INK, true, 3)
		-- Sleek torso
		add(UDim2.fromScale(0.38, 0.22), UDim2.fromScale(0.44, 0.60), 0, INK, true, 4)
		-- Four paws (two back shadow legs + two front jet-black legs)
		add(UDim2.fromScale(0.07, 0.18), UDim2.fromScale(0.34, 0.72), 10, SHADOW_INK, false, 3)
		add(UDim2.fromScale(0.07, 0.18), UDim2.fromScale(0.54, 0.72), -10, SHADOW_INK, false, 3)
		add(UDim2.fromScale(0.07, 0.19), UDim2.fromScale(0.28, 0.73), 12, INK, false, 5)
		add(UDim2.fromScale(0.07, 0.19), UDim2.fromScale(0.60, 0.73), -6, INK, false, 5)
		-- Round head & twin triangular pointed ears
		add(UDim2.fromScale(0.26, 0.26), UDim2.fromScale(0.64, 0.48), 0, INK, true, 6)
		add(UDim2.fromScale(0.10, 0.14), UDim2.fromScale(0.57, 0.35), -14, INK, false, 5)
		add(UDim2.fromScale(0.10, 0.14), UDim2.fromScale(0.71, 0.35), 14, INK, false, 5)
		-- Bright round cat eyes with tiny dark pupils
		add(UDim2.fromScale(0.07, 0.07), UDim2.fromScale(0.60, 0.48), 0, PARCHMENT_HIGHLIGHT, true, 7)
		add(UDim2.fromScale(0.07, 0.07), UDim2.fromScale(0.71, 0.48), 0, PARCHMENT_HIGHLIGHT, true, 7)
		add(UDim2.fromScale(0.03, 0.04), UDim2.fromScale(0.60, 0.48), 0, INK, true, 8)
		add(UDim2.fromScale(0.03, 0.04), UDim2.fromScale(0.71, 0.48), 0, INK, true, 8)

	elseif motif == "EnvyAmalgam1" then
		-- Amálgama: insect head + antennae + gaping toothy maw + oversized beast paw + furry shoulder
		local glowEye = Color3.fromRGB(162, 78, 255)
		add(UDim2.fromScale(0.04, 0.24), UDim2.fromScale(0.42, 0.16), -26, INK, false, 3)
		add(UDim2.fromScale(0.04, 0.24), UDim2.fromScale(0.56, 0.16), 24, INK, false, 3)
		add(UDim2.fromScale(0.52, 0.42), UDim2.fromScale(0.52, 0.56), -8, accent, true, 2)
		add(UDim2.fromScale(0.30, 0.28), UDim2.fromScale(0.46, 0.36), 0, INK, true, 4)
		add(UDim2.fromScale(0.24, 0.20), UDim2.fromScale(0.22, 0.44), -32, INK, true, 5)
		add(UDim2.fromScale(0.05, 0.12), UDim2.fromScale(0.14, 0.34), -18, PARCHMENT_HIGHLIGHT, false, 6)
		add(UDim2.fromScale(0.05, 0.12), UDim2.fromScale(0.20, 0.31), -6, PARCHMENT_HIGHLIGHT, false, 6)
		add(UDim2.fromScale(0.36, 0.30), UDim2.fromScale(0.68, 0.62), 14, SHADOW_INK, true, 5)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.40, 0.34), 0, glowEye, true, 7)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.52, 0.34), 0, glowEye, true, 7)
		add(UDim2.fromScale(0.16, 0.08), UDim2.fromScale(0.46, 0.45), 0, PARCHMENT_HIGHLIGHT, false, 6)
		add(UDim2.fromScale(0.56, 0.03), UDim2.fromScale(0.50, 0.54), 12, INK, false, 7)

	elseif motif == "EnvyAmalgam2" then
		-- Quimera: asymmetric goat horn + jagged bird beak + spider limbs + stitched body
		local glowEye = Color3.fromRGB(92, 238, 168)
		add(UDim2.fromScale(0.10, 0.32), UDim2.fromScale(0.34, 0.22), -36, INK, true, 3)
		add(UDim2.fromScale(0.46, 0.44), UDim2.fromScale(0.50, 0.56), 6, SHADOW_INK, true, 2)
		add(UDim2.fromScale(0.28, 0.28), UDim2.fromScale(0.48, 0.42), 0, accent, true, 4)
		add(UDim2.fromScale(0.26, 0.10), UDim2.fromScale(0.68, 0.42), 10, INK, false, 5)
		add(UDim2.fromScale(0.06, 0.34), UDim2.fromScale(0.22, 0.62), 28, INK, false, 5)
		add(UDim2.fromScale(0.06, 0.34), UDim2.fromScale(0.76, 0.62), -28, INK, false, 5)
		add(UDim2.fromScale(0.08, 0.08), UDim2.fromScale(0.42, 0.38), 0, glowEye, true, 7)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.55, 0.35), 0, Color3.fromRGB(188, 72, 255), true, 7)
		add(UDim2.fromScale(0.04, 0.38), UDim2.fromScale(0.50, 0.56), 0, INK, false, 6)

	elseif motif == "EnvyAmalgam3" then
		-- Distorção: ragged bat wing + lion mane + triple cluster of staring eyes + spiked claw
		local glowEye = Color3.fromRGB(178, 86, 255)
		add(UDim2.fromScale(0.42, 0.28), UDim2.fromScale(0.24, 0.34), -24, INK, false, 2)
		add(UDim2.fromScale(0.42, 0.42), UDim2.fromScale(0.54, 0.48), 0, SHADOW_INK, true, 3)
		add(UDim2.fromScale(0.30, 0.30), UDim2.fromScale(0.54, 0.48), 0, accent, true, 4)
		add(UDim2.fromScale(0.08, 0.08), UDim2.fromScale(0.46, 0.42), 0, glowEye, true, 6)
		add(UDim2.fromScale(0.08, 0.08), UDim2.fromScale(0.60, 0.42), 0, glowEye, true, 6)
		add(UDim2.fromScale(0.07, 0.07), UDim2.fromScale(0.53, 0.32), 0, Color3.fromRGB(112, 245, 178), true, 6)
		add(UDim2.fromScale(0.24, 0.14), UDim2.fromScale(0.54, 0.58), 0, INK, true, 5)
		add(UDim2.fromScale(0.08, 0.26), UDim2.fromScale(0.76, 0.68), 18, INK, false, 5)
		add(UDim2.fromScale(0.08, 0.26), UDim2.fromScale(0.34, 0.72), -14, INK, false, 5)

	elseif motif == "EnvyAmalgam4" then
		-- Aberração: twin fused beast heads + serpent tail coil + pincer jaws
		local glowEye = Color3.fromRGB(132, 248, 172)
		add(UDim2.fromScale(0.48, 0.28), UDim2.fromScale(0.50, 0.68), 8, SHADOW_INK, true, 2)
		add(UDim2.fromScale(0.26, 0.26), UDim2.fromScale(0.36, 0.44), -12, accent, true, 4)
		add(UDim2.fromScale(0.26, 0.26), UDim2.fromScale(0.64, 0.42), 14, INK, true, 4)
		add(UDim2.fromScale(0.10, 0.18), UDim2.fromScale(0.24, 0.28), -22, INK, false, 3)
		add(UDim2.fromScale(0.10, 0.18), UDim2.fromScale(0.76, 0.28), 22, INK, false, 3)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.34, 0.42), 0, glowEye, true, 6)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.44, 0.42), 0, glowEye, true, 6)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.64, 0.40), 0, Color3.fromRGB(192, 68, 255), true, 6)
		add(UDim2.fromScale(0.18, 0.10), UDim2.fromScale(0.50, 0.56), 0, PARCHMENT_HIGHLIGHT, true, 5)

	elseif motif == "Chameleon" then
		-- Camaleão: curled spiral tail, crested head, protruding turret eye, grasping feet on branch
		add(UDim2.fromScale(0.84, 0.05), UDim2.fromScale(0.50, 0.72), 0, SHADOW_INK, false, 2)
		add(UDim2.fromScale(0.24, 0.24), UDim2.fromScale(0.24, 0.56), 0, INK, true, 3)
		add(UDim2.fromScale(0.12, 0.12), UDim2.fromScale(0.24, 0.56), 0, PARCHMENT, true, 4)
		add(UDim2.fromScale(0.46, 0.28), UDim2.fromScale(0.48, 0.52), -6, INK, true, 4)
		add(UDim2.fromScale(0.38, 0.22), UDim2.fromScale(0.48, 0.52), -6, accent, true, 5)
		add(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.70, 0.44), 0, INK, true, 5)
		add(UDim2.fromScale(0.14, 0.14), UDim2.fromScale(0.74, 0.32), -24, INK, false, 4)
		add(UDim2.fromScale(0.11, 0.11), UDim2.fromScale(0.71, 0.43), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.04, 0.04), UDim2.fromScale(0.72, 0.43), 0, INK, true, 7)

	elseif motif == "Owl" then
		-- Coruja: tufted ear horns, wide concentric facial discs, piercing round eyes, tucked wings
		add(UDim2.fromScale(0.46, 0.52), UDim2.fromScale(0.50, 0.58), 0, INK, true, 2)
		add(UDim2.fromScale(0.32, 0.40), UDim2.fromScale(0.50, 0.62), 0, accent, true, 3)
		add(UDim2.fromScale(0.12, 0.18), UDim2.fromScale(0.36, 0.24), -24, INK, false, 4)
		add(UDim2.fromScale(0.12, 0.18), UDim2.fromScale(0.64, 0.24), 24, INK, false, 4)
		add(UDim2.fromScale(0.40, 0.34), UDim2.fromScale(0.50, 0.38), 0, INK, true, 5)
		add(UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.42, 0.38), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.58, 0.38), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.42, 0.38), 0, INK, true, 7)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.58, 0.38), 0, INK, true, 7)
		add(UDim2.fromScale(0.07, 0.11), UDim2.fromScale(0.50, 0.46), 45, Color3.fromRGB(224, 178, 78), false, 7)

	elseif motif == "GreyJackal" then
		-- Chacal-cinzento: tall slender ears, narrow desert snout, alert profile
		add(UDim2.fromScale(0.12, 0.30), UDim2.fromScale(0.42, 0.24), -12, INK, false, 3)
		add(UDim2.fromScale(0.12, 0.30), UDim2.fromScale(0.56, 0.24), 10, INK, false, 3)
		add(UDim2.fromScale(0.44, 0.36), UDim2.fromScale(0.44, 0.56), 0, accent, true, 3)
		add(UDim2.fromScale(0.32, 0.28), UDim2.fromScale(0.54, 0.44), 0, INK, true, 4)
		add(UDim2.fromScale(0.28, 0.14), UDim2.fromScale(0.72, 0.46), 4, INK, true, 5)
		add(UDim2.fromScale(0.07, 0.07), UDim2.fromScale(0.58, 0.40), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.84, 0.45), 0, SHADOW_INK, true, 6)

	elseif motif == "SpottedHyena" then
		-- Hiena-pintada: sloping muscular back, rounded ears, heavy jaw, distinct dark spots
		add(UDim2.fromScale(0.14, 0.16), UDim2.fromScale(0.46, 0.28), -10, INK, true, 3)
		add(UDim2.fromScale(0.14, 0.16), UDim2.fromScale(0.62, 0.28), 10, INK, true, 3)
		add(UDim2.fromScale(0.52, 0.38), UDim2.fromScale(0.44, 0.58), -14, accent, true, 3)
		add(UDim2.fromScale(0.34, 0.32), UDim2.fromScale(0.60, 0.44), 0, INK, true, 4)
		add(UDim2.fromScale(0.22, 0.18), UDim2.fromScale(0.74, 0.50), 0, SHADOW_INK, true, 5)
		for _, sp in { { 0.32, 0.54 }, { 0.42, 0.62 }, { 0.48, 0.52 }, { 0.26, 0.64 } } do
			add(UDim2.fromScale(0.07, 0.07), UDim2.fromScale(sp[1], sp[2]), 0, INK, true, 6)
		end
		add(UDim2.fromScale(0.07, 0.07), UDim2.fromScale(0.62, 0.40), 0, PARCHMENT_HIGHLIGHT, true, 6)

	elseif motif == "CommonCuckoo" then
		-- Cuco-comum: sleek barred bird perched sideways with long tail feathers
		add(UDim2.fromScale(0.36, 0.10), UDim2.fromScale(0.26, 0.64), -26, INK, false, 2)
		add(UDim2.fromScale(0.44, 0.26), UDim2.fromScale(0.48, 0.52), -14, INK, true, 3)
		add(UDim2.fromScale(0.34, 0.18), UDim2.fromScale(0.48, 0.54), -14, accent, true, 4)
		add(UDim2.fromScale(0.20, 0.20), UDim2.fromScale(0.64, 0.38), 0, INK, true, 5)
		add(UDim2.fromScale(0.18, 0.07), UDim2.fromScale(0.78, 0.38), 6, Color3.fromRGB(218, 178, 86), false, 4)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.66, 0.36), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.72, 0.04), UDim2.fromScale(0.50, 0.72), 0, SHADOW_INK, false, 2)

	elseif motif == "Raven" then
		-- Corvo: pitch-black raven silhouette with heavy curved beak, ruffled throat feathers & sharp eye
		add(UDim2.fromScale(0.44, 0.38), UDim2.fromScale(0.44, 0.58), -12, INK, true, 3)
		add(UDim2.fromScale(0.24, 0.24), UDim2.fromScale(0.58, 0.36), 0, INK, true, 4)
		add(UDim2.fromScale(0.24, 0.11), UDim2.fromScale(0.74, 0.37), 8, INK, true, 4)
		add(UDim2.fromScale(0.14, 0.10), UDim2.fromScale(0.54, 0.48), 24, SHADOW_INK, false, 5)
		add(UDim2.fromScale(0.07, 0.07), UDim2.fromScale(0.60, 0.34), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.03, 0.03), UDim2.fromScale(0.61, 0.34), 0, INK, true, 7)

	elseif motif == "Peacock" then
		-- Pavão-real: wide fanned iridescent blue-emerald tail crown with glowing eye-spots + regal crest
		local plumeAngles = { -48, -28, -10, 10, 28, 48 }
		for idx, ang in plumeAngles do
			local rad = math.rad(ang)
			local px = 0.50 + math.sin(rad) * 0.34
			local py = 0.54 - math.cos(rad) * 0.34
			add(UDim2.fromScale(0.12, 0.36), UDim2.fromScale(0.50 + math.sin(rad) * 0.20, 0.56 - math.cos(rad) * 0.20), ang, INK, true, 2)
			add(UDim2.fromScale(0.13, 0.13), UDim2.fromScale(px, py), 0, accent, true, 3)
			add(UDim2.fromScale(0.07, 0.07), UDim2.fromScale(px, py), 0, Color3.fromRGB(246, 212, 84), true, 4)
			add(UDim2.fromScale(0.035, 0.035), UDim2.fromScale(px, py), 0, INK, true, 5)
		end
		add(UDim2.fromScale(0.24, 0.34), UDim2.fromScale(0.50, 0.62), 0, Color3.fromRGB(22, 88, 152), true, 6)
		add(UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.50, 0.44), 0, Color3.fromRGB(28, 114, 188), true, 7)
		add(UDim2.fromScale(0.09, 0.06), UDim2.fromScale(0.58, 0.45), 10, Color3.fromRGB(238, 194, 72), false, 8)
		add(UDim2.fromScale(0.04, 0.04), UDim2.fromScale(0.52, 0.43), 0, PARCHMENT_HIGHLIGHT, true, 8)

	elseif motif == "Armadillo" then
		-- Tatu-bola: heavy segmented domed armor plates, tapered ears & snout, curled armored tail
		add(UDim2.fromScale(0.66, 0.44), UDim2.fromScale(0.46, 0.54), 0, INK, true, 2)
		add(UDim2.fromScale(0.56, 0.34), UDim2.fromScale(0.46, 0.52), 0, accent, true, 3)
		for _, bandX in { 0.34, 0.46, 0.58 } do
			add(UDim2.fromScale(0.04, 0.36), UDim2.fromScale(bandX, 0.52), 0, INK, false, 4)
		end
		add(UDim2.fromScale(0.22, 0.10), UDim2.fromScale(0.16, 0.64), -24, INK, true, 2)
		add(UDim2.fromScale(0.24, 0.16), UDim2.fromScale(0.76, 0.56), 12, INK, true, 4)
		add(UDim2.fromScale(0.10, 0.16), UDim2.fromScale(0.68, 0.38), -14, INK, true, 4)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.78, 0.52), 0, PARCHMENT_HIGHLIGHT, true, 5)
		add(UDim2.fromScale(0.10, 0.18), UDim2.fromScale(0.32, 0.78), 0, INK, false, 2)
		add(UDim2.fromScale(0.10, 0.18), UDim2.fromScale(0.58, 0.78), 0, INK, false, 2)

	elseif motif == "MineMole" then
		-- Toupeira-da-mina: emerging from dirt mound, stout rounded mole head, star-snout & HUGE digging claws
		add(UDim2.fromScale(0.84, 0.22), UDim2.fromScale(0.50, 0.78), 0, SHADOW_INK, true, 2)
		add(UDim2.fromScale(0.46, 0.44), UDim2.fromScale(0.50, 0.52), 0, INK, true, 3)
		add(UDim2.fromScale(0.34, 0.32), UDim2.fromScale(0.50, 0.54), 0, accent, true, 4)
		-- Pinkish pointed mole nose + whiskers
		add(UDim2.fromScale(0.14, 0.12), UDim2.fromScale(0.50, 0.56), 0, Color3.fromRGB(224, 152, 148), true, 5)
		add(UDim2.fromScale(0.04, 0.04), UDim2.fromScale(0.40, 0.46), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.04, 0.04), UDim2.fromScale(0.60, 0.46), 0, PARCHMENT_HIGHLIGHT, true, 6)
		-- Massive side digging claws
		for _, sideX in { 0.26, 0.74 } do
			local sign = if sideX < 0.5 then -1 else 1
			add(UDim2.fromScale(0.14, 0.20), UDim2.fromScale(sideX, 0.68), sign * 24, PARCHMENT, true, 5)
			add(UDim2.fromScale(0.04, 0.14), UDim2.fromScale(sideX + sign * 0.04, 0.78), sign * 18, PARCHMENT_HIGHLIGHT, false, 6)
			add(UDim2.fromScale(0.04, 0.14), UDim2.fromScale(sideX - sign * 0.02, 0.79), sign * 10, PARCHMENT_HIGHLIGHT, false, 6)
		end

	elseif motif == "Boar" then
		-- Porco-do-mato: bristled ridge back, lowered heavy head, curving white tusks, rugged body
		add(UDim2.fromScale(0.56, 0.38), UDim2.fromScale(0.44, 0.58), -6, INK, true, 2)
		add(UDim2.fromScale(0.44, 0.26), UDim2.fromScale(0.44, 0.58), -6, accent, true, 3)
		for bx = 0.28, 0.58, 0.08 do
			add(UDim2.fromScale(0.06, 0.14), UDim2.fromScale(bx, 0.36), -18, INK, false, 3)
		end
		add(UDim2.fromScale(0.30, 0.28), UDim2.fromScale(0.68, 0.52), 8, INK, true, 4)
		add(UDim2.fromScale(0.12, 0.14), UDim2.fromScale(0.84, 0.56), 0, PARCHMENT, true, 5)
		-- Curved upward boar tusks
		add(UDim2.fromScale(0.06, 0.18), UDim2.fromScale(0.76, 0.46), 34, PARCHMENT_HIGHLIGHT, false, 6)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.68, 0.46), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.08, 0.20), UDim2.fromScale(0.30, 0.78), 0, INK, false, 2)
		add(UDim2.fromScale(0.08, 0.20), UDim2.fromScale(0.56, 0.78), 0, INK, false, 2)

	elseif motif == "GoldenBeetle" then
		-- Besouro-dourado: gleaming metallic gold scarab shell, split elytra seam, horned mandibles, 6 legs
		for _, ly in { 0.42, 0.56, 0.70 } do
			add(UDim2.fromScale(0.24, 0.05), UDim2.fromScale(0.28, ly), 24, INK, false, 2)
			add(UDim2.fromScale(0.24, 0.05), UDim2.fromScale(0.72, ly), -24, INK, false, 2)
		end
		add(UDim2.fromScale(0.46, 0.54), UDim2.fromScale(0.50, 0.56), 0, INK, true, 3)
		add(UDim2.fromScale(0.38, 0.46), UDim2.fromScale(0.50, 0.56), 0, accent, true, 4)
		add(UDim2.fromScale(0.03, 0.44), UDim2.fromScale(0.50, 0.58), 0, INK, false, 5)
		add(UDim2.fromScale(0.24, 0.14), UDim2.fromScale(0.50, 0.34), 0, INK, true, 5)
		add(UDim2.fromScale(0.07, 0.18), UDim2.fromScale(0.42, 0.22), -24, accent, false, 6)
		add(UDim2.fromScale(0.07, 0.18), UDim2.fromScale(0.58, 0.22), 24, accent, false, 6)
		add(UDim2.fromScale(0.10, 0.12), UDim2.fromScale(0.42, 0.50), -18, PARCHMENT_HIGHLIGHT, true, 5)

	elseif motif == "Magpie" then
		-- Pega-rabuda: crisp black-and-white pied corvid perched, white shoulder bar, long straight tail
		add(UDim2.fromScale(0.14, 0.52), UDim2.fromScale(0.26, 0.72), 42, INK, false, 2)
		add(UDim2.fromScale(0.32, 0.42), UDim2.fromScale(0.48, 0.52), -24, INK, true, 3)
		-- Signature white belly & wing patch
		add(UDim2.fromScale(0.18, 0.24), UDim2.fromScale(0.54, 0.56), -14, PARCHMENT_HIGHLIGHT, true, 4)
		add(UDim2.fromScale(0.14, 0.10), UDim2.fromScale(0.42, 0.46), -24, PARCHMENT_HIGHLIGHT, true, 5)
		add(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.60, 0.30), 0, INK, true, 5)
		add(UDim2.fromScale(0.18, 0.08), UDim2.fromScale(0.76, 0.30), 6, INK, false, 6)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.64, 0.28), 0, PARCHMENT_HIGHLIGHT, true, 7)

	elseif motif == "TreasureRat" then
		-- Rato-do-tesouro: sneaky hunched rat with round ears, long curled tail, clutching a gleaming gold coin
		add(UDim2.fromScale(0.26, 0.10), UDim2.fromScale(0.22, 0.74), -32, INK, true, 2)
		add(UDim2.fromScale(0.42, 0.36), UDim2.fromScale(0.46, 0.62), 0, INK, true, 3)
		add(UDim2.fromScale(0.32, 0.28), UDim2.fromScale(0.46, 0.62), 0, SHADOW_INK, true, 4)
		add(UDim2.fromScale(0.14, 0.16), UDim2.fromScale(0.48, 0.30), -10, INK, true, 4)
		add(UDim2.fromScale(0.14, 0.16), UDim2.fromScale(0.62, 0.32), 14, INK, true, 4)
		add(UDim2.fromScale(0.28, 0.20), UDim2.fromScale(0.62, 0.44), 12, INK, true, 5)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.64, 0.41), 0, Color3.fromRGB(255, 224, 92), true, 6)
		-- Shiny gold coin clutched in front paws
		add(UDim2.fromScale(0.24, 0.24), UDim2.fromScale(0.70, 0.64), 0, accent, true, 6)
		add(UDim2.fromScale(0.12, 0.12), UDim2.fromScale(0.70, 0.64), 0, PARCHMENT_HIGHLIGHT, true, 7)

	elseif motif == "VaultToad" then
		-- Sapo-cofre: heavy armored iron-and-gold vault toad with metallic padlock belly & bulging golden eyes
		add(UDim2.fromScale(0.64, 0.50), UDim2.fromScale(0.50, 0.58), 0, INK, true, 2)
		add(UDim2.fromScale(0.54, 0.40), UDim2.fromScale(0.50, 0.60), 0, Color3.fromRGB(78, 72, 62), true, 3)
		-- Brass padlock plate on chest
		add(UDim2.fromScale(0.28, 0.24), UDim2.fromScale(0.50, 0.64), 0, accent, false, 4)
		add(UDim2.fromScale(0.07, 0.12), UDim2.fromScale(0.50, 0.64), 0, INK, true, 5)
		-- Bulging golden frog eyes
		add(UDim2.fromScale(0.17, 0.17), UDim2.fromScale(0.36, 0.34), 0, INK, true, 5)
		add(UDim2.fromScale(0.17, 0.17), UDim2.fromScale(0.64, 0.34), 0, INK, true, 5)
		add(UDim2.fromScale(0.11, 0.11), UDim2.fromScale(0.36, 0.34), 0, accent, true, 6)
		add(UDim2.fromScale(0.11, 0.11), UDim2.fromScale(0.64, 0.34), 0, accent, true, 6)
		add(UDim2.fromScale(0.06, 0.03), UDim2.fromScale(0.36, 0.34), 0, INK, false, 7)
		add(UDim2.fromScale(0.06, 0.03), UDim2.fromScale(0.64, 0.34), 0, INK, false, 7)

	elseif motif == "KomodoDragon" then
		-- Dragão-de-komodo: menacing heavy lizard skull & scaled neck, forked crimson tongue, clawed legs
		add(UDim2.fromScale(0.58, 0.30), UDim2.fromScale(0.42, 0.64), -14, INK, true, 2)
		add(UDim2.fromScale(0.46, 0.20), UDim2.fromScale(0.42, 0.64), -14, accent, true, 3)
		add(UDim2.fromScale(0.34, 0.22), UDim2.fromScale(0.66, 0.42), 6, INK, true, 4)
		add(UDim2.fromScale(0.24, 0.14), UDim2.fromScale(0.66, 0.42), 6, accent, true, 5)
		-- Forked tongue & fierce amber eye
		add(UDim2.fromScale(0.18, 0.04), UDim2.fromScale(0.86, 0.44), 10, ThemeConfig.Colors.BloodCrimson, false, 6)
		add(UDim2.fromScale(0.06, 0.05), UDim2.fromScale(0.68, 0.38), 0, Color3.fromRGB(255, 198, 56), true, 6)
		-- Dorsal ridge scales
		for sx = 0.28, 0.56, 0.09 do
			add(UDim2.fromScale(0.06, 0.08), UDim2.fromScale(sx, 0.48), 45, PARCHMENT, false, 4)
		end
		add(UDim2.fromScale(0.10, 0.20), UDim2.fromScale(0.30, 0.80), -12, INK, false, 3)
		add(UDim2.fromScale(0.10, 0.20), UDim2.fromScale(0.56, 0.80), 12, INK, false, 3)

	elseif motif == "GoldBoulder" then
		-- Pedra de Ouro: rugged fractured golden boulder with gleaming metallic veins & coin gleam
		add(UDim2.fromScale(0.66, 0.50), UDim2.fromScale(0.50, 0.56), 0, INK, true, 2)
		add(UDim2.fromScale(0.56, 0.42), UDim2.fromScale(0.48, 0.56), -8, Color3.fromRGB(168, 122, 34), true, 3)
		add(UDim2.fromScale(0.38, 0.28), UDim2.fromScale(0.55, 0.49), 12, Color3.fromRGB(248, 206, 62), true, 4)
		add(UDim2.fromScale(0.16, 0.14), UDim2.fromScale(0.38, 0.44), -24, Color3.fromRGB(255, 236, 128), true, 5)
		add(UDim2.fromScale(0.24, 0.04), UDim2.fromScale(0.52, 0.62), 28, INK, false, 6)
		add(UDim2.fromScale(0.18, 0.035), UDim2.fromScale(0.44, 0.52), -36, INK, false, 6)
		add(UDim2.fromScale(0.08, 0.08), UDim2.fromScale(0.64, 0.40), 0, Color3.fromRGB(255, 248, 186), true, 6)

	elseif motif == "GoldStatue" then
		-- Estátua de Ouro (inspired by DarkOmens_GoldStatue.glb): horned golden idol with glowing crimson-red eyes
		local darkGold = Color3.fromRGB(142, 92, 14)
		local brightGold = Color3.fromRGB(255, 214, 52)
		local crimsonEye = Color3.fromRGB(255, 32, 38)
		-- Stepped plinth + sculpted idol torso & arms
		add(UDim2.fromScale(0.64, 0.12), UDim2.fromScale(0.50, 0.84), 0, INK, false, 2)
		add(UDim2.fromScale(0.56, 0.09), UDim2.fromScale(0.50, 0.84), 0, darkGold, false, 3)
		add(UDim2.fromScale(0.42, 0.10), UDim2.fromScale(0.50, 0.76), 0, brightGold, false, 3)
		add(UDim2.fromScale(0.36, 0.34), UDim2.fromScale(0.50, 0.56), 0, INK, false, 3)
		add(UDim2.fromScale(0.30, 0.30), UDim2.fromScale(0.50, 0.56), 0, brightGold, false, 4)
		add(UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.50, 0.56), 0, darkGold, false, 5)
		-- Arms & curved golden horns
		add(UDim2.fromScale(0.10, 0.24), UDim2.fromScale(0.29, 0.57), 10, darkGold, false, 4)
		add(UDim2.fromScale(0.10, 0.24), UDim2.fromScale(0.71, 0.57), -10, darkGold, false, 4)
		add(UDim2.fromScale(0.09, 0.20), UDim2.fromScale(0.33, 0.21), -24, brightGold, false, 4)
		add(UDim2.fromScale(0.09, 0.20), UDim2.fromScale(0.67, 0.21), 24, brightGold, false, 4)
		-- Head & crown
		add(UDim2.fromScale(0.28, 0.24), UDim2.fromScale(0.50, 0.34), 0, INK, false, 5)
		add(UDim2.fromScale(0.24, 0.20), UDim2.fromScale(0.50, 0.34), 0, brightGold, false, 6)
		add(UDim2.fromScale(0.28, 0.06), UDim2.fromScale(0.50, 0.23), 0, darkGold, false, 6)
		-- Glowing neon-red eyes + soft crimson halo
		add(UDim2.fromScale(0.09, 0.07), UDim2.fromScale(0.44, 0.34), 0, Color3.fromRGB(160, 12, 16), true, 7)
		add(UDim2.fromScale(0.09, 0.07), UDim2.fromScale(0.56, 0.34), 0, Color3.fromRGB(160, 12, 16), true, 7)
		add(UDim2.fromScale(0.055, 0.045), UDim2.fromScale(0.44, 0.34), 0, crimsonEye, true, 8)
		add(UDim2.fromScale(0.055, 0.045), UDim2.fromScale(0.56, 0.34), 0, crimsonEye, true, 8)

	elseif motif == "Viper" then
		-- Víbora: coiled emerald-olive body, triangular horned head, forked tongue & glinting venom fangs
		add(UDim2.fromScale(0.62, 0.20), UDim2.fromScale(0.46, 0.72), 0, INK, true, 2)
		add(UDim2.fromScale(0.50, 0.14), UDim2.fromScale(0.46, 0.72), 0, accent, true, 3)
		add(UDim2.fromScale(0.46, 0.18), UDim2.fromScale(0.54, 0.56), -14, INK, true, 3)
		add(UDim2.fromScale(0.36, 0.12), UDim2.fromScale(0.54, 0.56), -14, accent, true, 4)
		add(UDim2.fromScale(0.16, 0.28), UDim2.fromScale(0.38, 0.42), -24, INK, true, 4)
		add(UDim2.fromScale(0.32, 0.22), UDim2.fromScale(0.54, 0.30), 8, INK, true, 5)
		add(UDim2.fromScale(0.24, 0.15), UDim2.fromScale(0.54, 0.30), 8, accent, true, 6)
		add(UDim2.fromScale(0.06, 0.05), UDim2.fromScale(0.60, 0.27), 0, Color3.fromRGB(255, 224, 96), true, 7)
		add(UDim2.fromScale(0.16, 0.03), UDim2.fromScale(0.76, 0.32), 12, Color3.fromRGB(218, 48, 72), false, 6)
		add(UDim2.fromScale(0.04, 0.10), UDim2.fromScale(0.66, 0.38), 0, PARCHMENT_HIGHLIGHT, false, 7)
		add(UDim2.fromScale(0.04, 0.10), UDim2.fromScale(0.71, 0.38), 0, PARCHMENT_HIGHLIGHT, false, 7)

	elseif motif == "Cat" then
		-- Gato: slim agile grey tabby profile with high S-tail, tall ears & bright eyes
		add(UDim2.fromScale(0.08, 0.38), UDim2.fromScale(0.24, 0.44), -16, INK, true, 2)
		add(UDim2.fromScale(0.42, 0.22), UDim2.fromScale(0.46, 0.60), 0, INK, true, 3)
		add(UDim2.fromScale(0.34, 0.16), UDim2.fromScale(0.46, 0.60), 0, accent, true, 4)
		add(UDim2.fromScale(0.07, 0.20), UDim2.fromScale(0.32, 0.74), 0, INK, false, 3)
		add(UDim2.fromScale(0.07, 0.20), UDim2.fromScale(0.58, 0.74), 0, INK, false, 3)
		add(UDim2.fromScale(0.26, 0.24), UDim2.fromScale(0.64, 0.44), 0, INK, true, 5)
		add(UDim2.fromScale(0.20, 0.18), UDim2.fromScale(0.64, 0.44), 0, accent, true, 6)
		add(UDim2.fromScale(0.09, 0.14), UDim2.fromScale(0.57, 0.30), -14, INK, false, 5)
		add(UDim2.fromScale(0.09, 0.14), UDim2.fromScale(0.71, 0.30), 14, INK, false, 5)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.60, 0.43), 0, PARCHMENT_HIGHLIGHT, true, 7)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.70, 0.43), 0, PARCHMENT_HIGHLIGHT, true, 7)

	elseif motif == "ManedWolf" then
		-- Lobo-guará: tall stilt dark legs, bright rufous-amber coat, dark dorsal mane, huge upright ears
		add(UDim2.fromScale(0.08, 0.34), UDim2.fromScale(0.28, 0.74), 0, INK, false, 2)
		add(UDim2.fromScale(0.08, 0.34), UDim2.fromScale(0.60, 0.74), 0, INK, false, 2)
		add(UDim2.fromScale(0.46, 0.24), UDim2.fromScale(0.45, 0.50), -6, INK, true, 3)
		add(UDim2.fromScale(0.40, 0.18), UDim2.fromScale(0.45, 0.50), -6, accent, true, 4)
		add(UDim2.fromScale(0.24, 0.10), UDim2.fromScale(0.44, 0.39), -10, INK, true, 5)
		add(UDim2.fromScale(0.24, 0.20), UDim2.fromScale(0.68, 0.36), 10, INK, true, 5)
		add(UDim2.fromScale(0.18, 0.14), UDim2.fromScale(0.68, 0.36), 10, accent, true, 6)
		add(UDim2.fromScale(0.20, 0.09), UDim2.fromScale(0.80, 0.40), 12, INK, true, 5)
		add(UDim2.fromScale(0.10, 0.20), UDim2.fromScale(0.60, 0.22), -10, INK, false, 4)
		add(UDim2.fromScale(0.10, 0.20), UDim2.fromScale(0.70, 0.22), 10, INK, false, 4)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.71, 0.34), 0, Color3.fromRGB(255, 198, 72), true, 7)

	elseif motif == "PersianCat" then
		-- Gato-persa: plush broad fluffy silhouette, flat pug-like face, big round eyes, bushy curled plume tail
		add(UDim2.fromScale(0.26, 0.34), UDim2.fromScale(0.22, 0.52), -24, INK, true, 2)
		add(UDim2.fromScale(0.20, 0.26), UDim2.fromScale(0.22, 0.52), -24, accent, true, 3)
		add(UDim2.fromScale(0.48, 0.32), UDim2.fromScale(0.48, 0.62), 0, INK, true, 3)
		add(UDim2.fromScale(0.40, 0.24), UDim2.fromScale(0.48, 0.62), 0, accent, true, 4)
		add(UDim2.fromScale(0.36, 0.30), UDim2.fromScale(0.60, 0.42), 0, INK, true, 5)
		add(UDim2.fromScale(0.30, 0.24), UDim2.fromScale(0.60, 0.42), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.09, 0.09), UDim2.fromScale(0.49, 0.28), -16, INK, true, 4)
		add(UDim2.fromScale(0.09, 0.09), UDim2.fromScale(0.71, 0.28), 16, INK, true, 4)
		add(UDim2.fromScale(0.07, 0.07), UDim2.fromScale(0.54, 0.40), 0, Color3.fromRGB(255, 196, 68), true, 7)
		add(UDim2.fromScale(0.07, 0.07), UDim2.fromScale(0.66, 0.40), 0, Color3.fromRGB(255, 196, 68), true, 7)
		add(UDim2.fromScale(0.05, 0.04), UDim2.fromScale(0.60, 0.47), 0, Color3.fromRGB(224, 138, 138), true, 7)

	elseif motif == "GralhaPicaca" then
		-- Gralha-picaça: pied blue-and-black magpie-jay, white cheek/belly breast, black hood & crest, long tail
		add(UDim2.fromScale(0.14, 0.48), UDim2.fromScale(0.24, 0.72), 40, INK, false, 2)
		add(UDim2.fromScale(0.34, 0.40), UDim2.fromScale(0.48, 0.52), -20, INK, true, 3)
		add(UDim2.fromScale(0.24, 0.30), UDim2.fromScale(0.48, 0.52), -20, accent, true, 4)
		add(UDim2.fromScale(0.18, 0.22), UDim2.fromScale(0.55, 0.58), -10, PARCHMENT_HIGHLIGHT, true, 5)
		add(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.62, 0.32), 0, INK, true, 6)
		add(UDim2.fromScale(0.14, 0.09), UDim2.fromScale(0.55, 0.20), -18, INK, false, 6)
		add(UDim2.fromScale(0.18, 0.07), UDim2.fromScale(0.76, 0.33), 6, INK, false, 6)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.64, 0.31), 0, Color3.fromRGB(246, 212, 84), true, 7)

	elseif motif == "Jararaca" then
		-- Jararaca: S-striking spotted pit viper, speckled diamond dorsal bands, gaping venom mouth
		add(UDim2.fromScale(0.58, 0.16), UDim2.fromScale(0.44, 0.74), 0, INK, true, 2)
		add(UDim2.fromScale(0.46, 0.10), UDim2.fromScale(0.44, 0.74), 0, accent, true, 3)
		add(UDim2.fromScale(0.18, 0.34), UDim2.fromScale(0.32, 0.56), 24, INK, true, 3)
		add(UDim2.fromScale(0.14, 0.28), UDim2.fromScale(0.56, 0.44), -22, accent, true, 4)
		add(UDim2.fromScale(0.28, 0.20), UDim2.fromScale(0.66, 0.28), 16, INK, true, 5)
		add(UDim2.fromScale(0.20, 0.14), UDim2.fromScale(0.66, 0.28), 16, accent, true, 6)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.66, 0.25), 0, Color3.fromRGB(142, 248, 86), true, 7)
		add(UDim2.fromScale(0.12, 0.08), UDim2.fromScale(0.44, 0.74), 45, INK, false, 4)
		add(UDim2.fromScale(0.14, 0.04), UDim2.fromScale(0.84, 0.30), -8, Color3.fromRGB(132, 244, 86), false, 6)

	elseif motif == "HoneypotAnt" then
		-- Formiga-de-pote: ant silhouette with huge translucent amber-gold swollen abdomen
		add(UDim2.fromScale(0.42, 0.42), UDim2.fromScale(0.30, 0.54), 0, INK, true, 3)
		add(UDim2.fromScale(0.34, 0.34), UDim2.fromScale(0.30, 0.54), 0, accent, true, 4)
		add(UDim2.fromScale(0.14, 0.12), UDim2.fromScale(0.26, 0.46), -18, Color3.fromRGB(255, 232, 128), true, 5)
		add(UDim2.fromScale(0.20, 0.16), UDim2.fromScale(0.56, 0.54), 0, INK, true, 4)
		add(UDim2.fromScale(0.22, 0.20), UDim2.fromScale(0.74, 0.44), 0, INK, true, 5)
		for _, lx in { 0.46, 0.56, 0.66 } do
			add(UDim2.fromScale(0.05, 0.22), UDim2.fromScale(lx, 0.68), 18, INK, false, 2)
		end
		add(UDim2.fromScale(0.05, 0.18), UDim2.fromScale(0.82, 0.32), 28, INK, false, 4)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.77, 0.42), 0, PARCHMENT_HIGHLIGHT, true, 6)

	elseif motif == "Hamster" then
		-- Hamster: plump rounded body, puffed rosy cheeks, small round ears, dark button eyes & tiny paws
		add(UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.36, 0.28), 0, INK, true, 2)
		add(UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.64, 0.28), 0, INK, true, 2)
		add(UDim2.fromScale(0.58, 0.54), UDim2.fromScale(0.50, 0.54), 0, INK, true, 3)
		add(UDim2.fromScale(0.48, 0.46), UDim2.fromScale(0.50, 0.54), 0, accent, true, 4)
		add(UDim2.fromScale(0.26, 0.22), UDim2.fromScale(0.50, 0.66), 0, PARCHMENT_HIGHLIGHT, true, 5)
		add(UDim2.fromScale(0.16, 0.14), UDim2.fromScale(0.36, 0.46), 0, Color3.fromRGB(238, 168, 132), true, 5)
		add(UDim2.fromScale(0.16, 0.14), UDim2.fromScale(0.64, 0.46), 0, Color3.fromRGB(238, 168, 132), true, 5)
		add(UDim2.fromScale(0.08, 0.08), UDim2.fromScale(0.41, 0.40), 0, INK, true, 6)
		add(UDim2.fromScale(0.08, 0.08), UDim2.fromScale(0.59, 0.40), 0, INK, true, 6)
		add(UDim2.fromScale(0.06, 0.05), UDim2.fromScale(0.50, 0.48), 0, Color3.fromRGB(224, 128, 128), true, 6)

	elseif motif == "GoldenRaven" then
		-- Corvo Dourado: regal spread wings + sharp raven profile plated in gleaming gold & dark ink trim
		add(UDim2.fromScale(0.24, 0.44), UDim2.fromScale(0.28, 0.42), -34, INK, true, 2)
		add(UDim2.fromScale(0.16, 0.36), UDim2.fromScale(0.28, 0.42), -34, accent, true, 3)
		add(UDim2.fromScale(0.40, 0.38), UDim2.fromScale(0.48, 0.58), -12, INK, true, 3)
		add(UDim2.fromScale(0.30, 0.28), UDim2.fromScale(0.48, 0.58), -12, accent, true, 4)
		add(UDim2.fromScale(0.24, 0.24), UDim2.fromScale(0.60, 0.36), 0, INK, true, 5)
		add(UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.60, 0.36), 0, accent, true, 6)
		add(UDim2.fromScale(0.24, 0.10), UDim2.fromScale(0.76, 0.37), 8, accent, true, 5)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.63, 0.34), 0, INK, true, 7)

	elseif motif == "FiddlerCrab" then
		-- Caranguejo-violinista: wide carapace, stalked eyes, one tiny claw & one ENORMOUS orange-crimson crusher claw!
		add(UDim2.fromScale(0.44, 0.28), UDim2.fromScale(0.56, 0.60), 0, INK, true, 3)
		add(UDim2.fromScale(0.36, 0.22), UDim2.fromScale(0.56, 0.60), 0, accent, true, 4)
		-- Giant fiddler claw on left
		add(UDim2.fromScale(0.42, 0.36), UDim2.fromScale(0.26, 0.42), -14, INK, true, 5)
		add(UDim2.fromScale(0.34, 0.28), UDim2.fromScale(0.26, 0.42), -14, accent, true, 6)
		add(UDim2.fromScale(0.24, 0.10), UDim2.fromScale(0.22, 0.26), -18, Color3.fromRGB(248, 224, 168), false, 7)
		-- Eyestalks & walking legs
		add(UDim2.fromScale(0.04, 0.16), UDim2.fromScale(0.49, 0.40), -10, INK, false, 4)
		add(UDim2.fromScale(0.04, 0.16), UDim2.fromScale(0.63, 0.40), 10, INK, false, 4)
		for _, lx in { 0.38, 0.50, 0.64, 0.74 } do
			add(UDim2.fromScale(0.05, 0.22), UDim2.fromScale(lx, 0.76), (lx - 0.56) * 65, INK, false, 2)
		end

	elseif motif == "RedBilledChough" then
		-- Gralha-de-bico-vermelho: sleek black chough corvid with unmistakable bright crimson curved beak
		add(UDim2.fromScale(0.14, 0.46), UDim2.fromScale(0.24, 0.72), 40, INK, false, 2)
		add(UDim2.fromScale(0.36, 0.40), UDim2.fromScale(0.46, 0.56), -18, INK, true, 3)
		add(UDim2.fromScale(0.24, 0.24), UDim2.fromScale(0.58, 0.34), 0, INK, true, 4)
		add(UDim2.fromScale(0.28, 0.09), UDim2.fromScale(0.76, 0.38), 16, accent, true, 5)
		add(UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.61, 0.32), 0, Color3.fromRGB(248, 232, 168), true, 6)
		add(UDim2.fromScale(0.05, 0.20), UDim2.fromScale(0.48, 0.78), 0, accent, false, 3)

	elseif motif == "Pangolin" then
		-- Pangolim: armored overlapping pinecone scales over arched back, long snout, curved scaled tail
		add(UDim2.fromScale(0.56, 0.40), UDim2.fromScale(0.46, 0.56), -6, INK, true, 2)
		add(UDim2.fromScale(0.46, 0.32), UDim2.fromScale(0.46, 0.56), -6, accent, true, 3)
		for _, sx in { 0.32, 0.44, 0.56 } do
			add(UDim2.fromScale(0.12, 0.14), UDim2.fromScale(sx, 0.44), 45, PARCHMENT, false, 4)
			add(UDim2.fromScale(0.12, 0.14), UDim2.fromScale(sx, 0.56), 45, SHADOW_INK, false, 4)
		end
		add(UDim2.fromScale(0.26, 0.14), UDim2.fromScale(0.20, 0.66), -26, INK, true, 2)
		add(UDim2.fromScale(0.26, 0.14), UDim2.fromScale(0.76, 0.62), 20, INK, true, 4)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.72, 0.58), 0, PARCHMENT_HIGHLIGHT, true, 5)

	elseif motif == "MoleRat" then
		-- Rato-toupeira: pink-grey cylindrical burrower, oversized buck teeth, tiny dark eyes & whiskers
		add(UDim2.fromScale(0.54, 0.34), UDim2.fromScale(0.46, 0.58), 0, INK, true, 2)
		add(UDim2.fromScale(0.46, 0.26), UDim2.fromScale(0.46, 0.58), 0, accent, true, 3)
		add(UDim2.fromScale(0.24, 0.24), UDim2.fromScale(0.70, 0.54), 0, accent, true, 4)
		add(UDim2.fromScale(0.05, 0.12), UDim2.fromScale(0.80, 0.64), 0, PARCHMENT_HIGHLIGHT, false, 5)
		add(UDim2.fromScale(0.04, 0.04), UDim2.fromScale(0.70, 0.48), 0, INK, true, 5)
		add(UDim2.fromScale(0.20, 0.05), UDim2.fromScale(0.18, 0.62), -14, accent, false, 2)

	elseif motif == "DesertFennec" then
		-- Feneco-do-deserto: oversized triangular golden-sand ears, sleek sand fox face & gleaming gold iris
		add(UDim2.fromScale(0.20, 0.42), UDim2.fromScale(0.32, 0.28), -18, INK, true, 2)
		add(UDim2.fromScale(0.20, 0.42), UDim2.fromScale(0.68, 0.28), 18, INK, true, 2)
		add(UDim2.fromScale(0.12, 0.30), UDim2.fromScale(0.32, 0.30), -18, accent, true, 3)
		add(UDim2.fromScale(0.12, 0.30), UDim2.fromScale(0.68, 0.30), 18, accent, true, 3)
		add(UDim2.fromScale(0.36, 0.34), UDim2.fromScale(0.50, 0.56), 0, INK, true, 4)
		add(UDim2.fromScale(0.28, 0.26), UDim2.fromScale(0.50, 0.56), 0, accent, true, 5)
		add(UDim2.fromScale(0.07, 0.07), UDim2.fromScale(0.42, 0.52), 0, Color3.fromRGB(255, 224, 72), true, 6)
		add(UDim2.fromScale(0.07, 0.07), UDim2.fromScale(0.58, 0.52), 0, Color3.fromRGB(255, 224, 72), true, 6)
		add(UDim2.fromScale(0.07, 0.06), UDim2.fromScale(0.50, 0.64), 0, INK, true, 6)

	elseif motif == "RedFox" then
		-- Raposa-vermelha: fiery rust-red fur, black ear tips & paws, white cheek fur & fluffy tail tip
		add(UDim2.fromScale(0.34, 0.18), UDim2.fromScale(0.22, 0.60), -28, accent, true, 2)
		add(UDim2.fromScale(0.14, 0.12), UDim2.fromScale(0.10, 0.52), -28, PARCHMENT_HIGHLIGHT, true, 3)
		add(UDim2.fromScale(0.46, 0.28), UDim2.fromScale(0.46, 0.62), 0, INK, true, 3)
		add(UDim2.fromScale(0.40, 0.22), UDim2.fromScale(0.46, 0.62), 0, accent, true, 4)
		add(UDim2.fromScale(0.28, 0.24), UDim2.fromScale(0.66, 0.44), 0, accent, true, 5)
		add(UDim2.fromScale(0.14, 0.12), UDim2.fromScale(0.68, 0.50), 0, PARCHMENT_HIGHLIGHT, true, 6)
		add(UDim2.fromScale(0.09, 0.16), UDim2.fromScale(0.58, 0.26), -12, INK, false, 4)
		add(UDim2.fromScale(0.09, 0.16), UDim2.fromScale(0.72, 0.26), 12, INK, false, 4)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.70, 0.42), 0, INK, true, 7)

	else
		-- Esquilo: classic Inscryption SQUIRREL side silhouette with S-curved upright bushy tail
		add(UDim2.fromScale(0.24, 0.46), UDim2.fromScale(0.30, 0.46), -18, INK, true, 2)
		add(UDim2.fromScale(0.18, 0.22), UDim2.fromScale(0.22, 0.26), 24, INK, true, 2)
		add(UDim2.fromScale(0.34, 0.30), UDim2.fromScale(0.52, 0.64), -8, INK, true, 3)
		add(UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.64, 0.42), 0, INK, true, 4)
		add(UDim2.fromScale(0.09, 0.14), UDim2.fromScale(0.58, 0.28), -12, INK, false, 4)
		add(UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.68, 0.40), 0, PARCHMENT_HIGHLIGHT, true, 5)
	end
end

-- Selo icon rendering delegated to SeloIconRenderer module

function CardView.Create(parent: Instance, size: UDim2, position: UDim2, artClickable: boolean?): CardViewHandle
	local root = Instance.new("Frame")
	root.Name = "CardFrame"
	root.Size = size
	root.Position = position
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.BackgroundColor3 = PARCHMENT
	root.BorderSizePixel = 0
	root.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = root

	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Thickness = 2.6
	stroke.Parent = root

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = root

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "CardName"
	nameLabel.Size = UDim2.new(0.565, 0, 0.115, 0)
	nameLabel.Position = UDim2.new(0.055, 0, 0.03, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = ThemeConfig.Fonts.Heavyweight
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.TextColor3 = INK
	nameLabel.TextScaled = true
	nameLabel.ZIndex = 4
	nameLabel.Text = "Sem Nome"
	nameLabel.Parent = root

	local costLabel = Instance.new("TextLabel")
	costLabel.Name = "CostLabel"
	costLabel.Size = UDim2.new(0.32, 0, 0.145, 0)
	costLabel.Position = UDim2.new(0.95, 0, 0.025, 0)
	costLabel.AnchorPoint = Vector2.new(1, 0)
	costLabel.BackgroundColor3 = INK
	costLabel.Font = ThemeConfig.Fonts.Numbers
	costLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
	costLabel.TextScaled = true
	costLabel.ZIndex = 6
	costLabel.Text = ""
	costLabel.Parent = root
	Instance.new("UICorner", costLabel).CornerRadius = UDim.new(0, 4)
	local costPad = Instance.new("UIPadding")
	costPad.PaddingLeft = UDim.new(0, 3)
	costPad.PaddingRight = UDim.new(0, 3)
	costPad.PaddingTop = UDim.new(0, 2)
	costPad.PaddingBottom = UDim.new(0, 2)
	costPad.Parent = costLabel

	local raceLabel = Instance.new("TextLabel")
	raceLabel.Name = "RaceLabel"
	raceLabel.Size = UDim2.new(0.88, 0, 0.065, 0)
	raceLabel.Position = UDim2.new(0.055, 0, 0.148, 0)
	raceLabel.BackgroundTransparency = 1
	raceLabel.Font = Enum.Font.SpecialElite
	raceLabel.TextXAlignment = Enum.TextXAlignment.Left
	raceLabel.TextColor3 = SHADOW_INK
	raceLabel.Text = ""
	raceLabel.TextScaled = true
	raceLabel.Parent = root

	local artButton: any = if artClickable then Instance.new("TextButton") else Instance.new("Frame")
	artButton.Name = "ArtSlot"
	artButton.Size = UDim2.new(0.86, 0, 0.43, 0)
	artButton.Position = UDim2.new(0.5, 0, 0.43, 0)
	artButton.AnchorPoint = Vector2.new(0.5, 0.5)
	artButton.BackgroundColor3 = PARCHMENT_HIGHLIGHT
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
	artStroke.Color = INK
	artStroke.Thickness = 1.8
	artStroke.Parent = artButton

	local motifCanvas = Instance.new("Frame")
	motifCanvas.Name = "MotifCanvas"
	motifCanvas.Size = UDim2.fromScale(1, 1)
	motifCanvas.BackgroundTransparency = 1
	motifCanvas.Parent = artButton

	local artImage = Instance.new("ImageLabel")
	artImage.Name = "ArtImage"
	artImage.Size = UDim2.fromScale(1, 1)
	artImage.Position = UDim2.fromScale(0.5, 0.5)
	artImage.AnchorPoint = Vector2.new(0.5, 0.5)
	artImage.BackgroundTransparency = 1
	artImage.ScaleType = Enum.ScaleType.Crop
	artImage.Visible = false
	artImage.ZIndex = 4
	artImage.Parent = artButton

	-- Subtle antique corner ink ticks for physical tabletop woodcut feel
	for _, cSpec in {
		{ UDim2.new(0, 7, 0, 2), UDim2.new(0, 2, 0, 2) },
		{ UDim2.new(0, 2, 0, 7), UDim2.new(0, 2, 0, 2) },
		{ UDim2.new(0, 7, 0, 2), UDim2.new(1, -9, 0, 2) },
		{ UDim2.new(0, 2, 0, 7), UDim2.new(1, -4, 0, 2) },
		{ UDim2.new(0, 7, 0, 2), UDim2.new(0, 2, 1, -4) },
		{ UDim2.new(0, 2, 0, 7), UDim2.new(0, 2, 1, -9) },
		{ UDim2.new(0, 7, 0, 2), UDim2.new(1, -9, 1, -4) },
		{ UDim2.new(0, 2, 0, 7), UDim2.new(1, -4, 1, -9) },
	} do
		local tick = Instance.new("Frame")
		tick.Size = cSpec[1]
		tick.Position = cSpec[2]
		tick.BackgroundColor3 = INK
		tick.BackgroundTransparency = 0.25
		tick.BorderSizePixel = 0
		tick.ZIndex = 6
		tick.Parent = artButton
	end

	local blankHint = Instance.new("TextLabel")
	blankHint.Name = "BlankHint"
	blankHint.Size = UDim2.fromScale(0.85, 0.5)
	blankHint.Position = UDim2.fromScale(0.5, 0.5)
	blankHint.AnchorPoint = Vector2.new(0.5, 0.5)
	blankHint.BackgroundTransparency = 1
	blankHint.Font = ThemeConfig.Fonts.Body
	blankHint.TextWrapped = true
	blankHint.Text = "Clique para\nescolher gravura"
	blankHint.TextColor3 = INK
	blankHint.TextScaled = true
	blankHint.Parent = artButton

	local sigilsRow = Instance.new("Frame")
	sigilsRow.Name = "SigilsRow"
	sigilsRow.Size = UDim2.new(0.28, 0, 0, 34)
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
	atkLabel.Size = UDim2.new(0.30, 0, 0.19, 0)
	atkLabel.Position = UDim2.new(0.05, 0, 0.95, 0)
	atkLabel.AnchorPoint = Vector2.new(0, 1)
	atkLabel.BackgroundColor3 = INK
	atkLabel.Font = ThemeConfig.Fonts.Numbers
	atkLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
	atkLabel.TextScaled = true
	atkLabel.Text = "⚔0"
	atkLabel.Parent = root
	Instance.new("UICorner", atkLabel).CornerRadius = UDim.new(0, 5)
	local atkPad = Instance.new("UIPadding")
	atkPad.PaddingLeft = UDim.new(0, 2)
	atkPad.PaddingRight = UDim.new(0, 2)
	atkPad.PaddingTop = UDim.new(0, 2)
	atkPad.PaddingBottom = UDim.new(0, 2)
	atkPad.Parent = atkLabel

	local hpLabel = Instance.new("TextLabel")
	hpLabel.Name = "HealthLabel"
	hpLabel.Size = UDim2.new(0.30, 0, 0.19, 0)
	hpLabel.Position = UDim2.new(0.95, 0, 0.95, 0)
	hpLabel.AnchorPoint = Vector2.new(1, 1)
	hpLabel.BackgroundColor3 = ThemeConfig.Colors.BloodCrimson
	hpLabel.Font = ThemeConfig.Fonts.Numbers
	hpLabel.TextColor3 = ThemeConfig.Colors.BoneWhite
	hpLabel.TextScaled = true
	hpLabel.Text = "♥1"
	hpLabel.Parent = root
	Instance.new("UICorner", hpLabel).CornerRadius = UDim.new(0, 5)
	local hpPad = Instance.new("UIPadding")
	hpPad.PaddingLeft = UDim.new(0, 2)
	hpPad.PaddingRight = UDim.new(0, 2)
	hpPad.PaddingTop = UDim.new(0, 2)
	hpPad.PaddingBottom = UDim.new(0, 2)
	hpPad.Parent = hpLabel

	root.MouseEnter:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.14, Enum.EasingStyle.Quad), { Scale = 1.04 }):Play()
	end)
	root.MouseLeave:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.14, Enum.EasingStyle.Quad), { Scale = 1 }):Play()
	end)

	ensureSeloTracker()
	local is3DSurface = parent:IsA("SurfaceGui") or parent:FindFirstAncestorWhichIsA("SurfaceGui") ~= nil
	sigilsRow.ZIndex = if is3DSurface then 5 else 58

	local function setData(data: CardViewData)
		local isUnknownEnvy = (data.illustrationId == "Sin_Envy" and (data :: any).unresolvedEnvy == true)
		local isBalanceAtk = (data.illustrationId == "Hamster" or (data :: any).balanceAttack == true)
		atkLabel.Text = if isUnknownEnvy then "⚔?" elseif isBalanceAtk then `⚖{data.attack}` else `⚔{data.attack}`
		hpLabel.Text = if isUnknownEnvy then "♥?" else `♥{data.health}`

		local oldBalGrad = atkLabel:FindFirstChild("BalanceAtkGradient")
		if oldBalGrad then oldBalGrad:Destroy() end
		local oldBalSt = atkLabel:FindFirstChild("BalanceAtkStroke")
		if oldBalSt then oldBalSt:Destroy() end
		local oldBalBtn = atkLabel:FindFirstChild("BalanceAtkBadge")
		if oldBalBtn then oldBalBtn:Destroy() end

		if isBalanceAtk then
			atkLabel.BackgroundColor3 = Color3.new(1, 1, 1)
			atkLabel.TextColor3 = Color3.fromRGB(255, 246, 214)
			local bGrad = Instance.new("UIGradient")
			bGrad.Name = "BalanceAtkGradient"
			bGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(238, 42, 32)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 162, 38)),
			})
			bGrad.Rotation = 35
			bGrad.Parent = atkLabel
			local bSt = Instance.new("UIStroke")
			bSt.Name = "BalanceAtkStroke"
			bSt.Color = Color3.fromRGB(255, 186, 68)
			bSt.Thickness = 2.0
			bSt.Parent = atkLabel

			local balBtn = Instance.new("TextButton")
			balBtn.Name = "BalanceAtkBadge"
			balBtn.Size = UDim2.fromScale(1, 1)
			balBtn.BackgroundTransparency = 1
			balBtn.Text = ""
			balBtn.AutoButtonColor = false
			balBtn.Selectable = false
			balBtn.Active = not is3DSurface
			balBtn.ZIndex = if is3DSurface then 8 else 62
			balBtn.Parent = atkLabel

			local bEntry: BadgeEntry = {
				badge = balBtn,
				seloId = "Ataque da Balança",
				hovered2D = false,
				hovered3D = false,
				phase = 0.5,
			}
			table.insert(_activeBadges, bEntry)

			if not is3DSurface then
				balBtn.MouseEnter:Connect(function()
					bEntry.hovered2D = true
					_hovered2DBadge = bEntry
					AudioController.PlaySFX("Hover", 1.32, 0.18)
				end)
				balBtn.MouseLeave:Connect(function()
					bEntry.hovered2D = false
					if _hovered2DBadge == bEntry then
						_hovered2DBadge = nil
					end
				end)
				balBtn.Activated:Connect(function()
					SeloJournalController.Open("Ataque da Balança")
				end)
			end
		else
			atkLabel.BackgroundColor3 = INK
			atkLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
		end

		for _, ch in sigilsRow:GetChildren() do
			if not ch:IsA("UIListLayout") then
				ch:Destroy()
			end
		end
		local sigilsArtLayer = artButton:FindFirstChild("SigilsArtLayer") :: Frame?
		if not sigilsArtLayer then
			local nl = Instance.new("Frame")
			nl.Name = "SigilsArtLayer"
			nl.Size = UDim2.fromScale(1, 1)
			nl.BackgroundTransparency = 1
			nl.ZIndex = if is3DSurface then 7 else 60
			nl.Parent = artButton
			sigilsArtLayer = nl
		else
			sigilsArtLayer:ClearAllChildren()
		end
		root:SetAttribute("CardSigils", if data.sigils and #data.sigils > 0 then table.concat(data.sigils, "|") else "")
		if data.sigils and #data.sigils > 0 then
			local count = #data.sigils
			local cornerSpots = {
				{ x = 0.15, y = 0.80, rot = -5 },
				{ x = 0.85, y = 0.80, rot = 5 },
				{ x = 0.15, y = 0.20, rot = 4 },
				{ x = 0.85, y = 0.20, rot = -4 },
				{ x = 0.50, y = 0.20, rot = 0 },
				{ x = 0.50, y = 0.80, rot = 0 },
			}
			for idx, sigilId in data.sigils do
				local badge = Instance.new("TextButton")
				badge.Name = "SigilBadge_" .. sigilId
				badge.BackgroundColor3 = Color3.fromRGB(38, 22, 16)
				badge.BorderSizePixel = 0
				badge.Text = ""
				badge.AutoButtonColor = false
				badge.Selectable = false
				badge.Active = not is3DSurface

				if idx == 1 then
					-- Slot 1 fits cleanly in the bottom center gap between ATK and HP
					local rowPx = if count <= 1 then 30 else 28
					badge.Size = UDim2.fromOffset(rowPx, rowPx)
					badge.ZIndex = if is3DSurface then 6 else 59
					badge.Parent = sigilsRow
				else
					-- Extra selos neatly stitched onto non-overlapping artwork corners (never covering ATK or HP!)
					local spot = cornerSpots[idx - 1] or cornerSpots[((idx - 2) % #cornerSpots) + 1]
					local patchPx = if count <= 3 then 26 else 22
					badge.Size = UDim2.fromOffset(patchPx, patchPx)
					badge.Position = UDim2.fromScale(spot.x, spot.y)
					badge.AnchorPoint = Vector2.new(0.5, 0.5)
					badge.Rotation = spot.rot
					badge.ZIndex = if is3DSurface then 7 else 60
					badge.Parent = sigilsArtLayer
				end

				SeloIconRenderer.DrawIcon(badge, sigilId)

				local entry: BadgeEntry = {
					badge = badge,
					seloId = sigilId,
					hovered2D = false,
					hovered3D = false,
					phase = idx * 0.9,
				}
				table.insert(_activeBadges, entry)

				if not is3DSurface then
					badge.MouseEnter:Connect(function()
						entry.hovered2D = true
						_hovered2DBadge = entry
						AudioController.PlaySFX("Hover", 1.32, 0.18)
					end)
					badge.MouseLeave:Connect(function()
						entry.hovered2D = false
						if _hovered2DBadge == entry then
							_hovered2DBadge = nil
						end
					end)
					badge.Activated:Connect(function()
						SeloJournalController.Open(sigilId)
					end)
				end
			end
		end

		local oldCostStroke = costLabel:FindFirstChild("GoldCostStroke")
		if oldCostStroke then
			oldCostStroke:Destroy()
		end
		local oldCostGrad = costLabel:FindFirstChild("GoldCostBgGrad")
		if oldCostGrad then
			oldCostGrad:Destroy()
		end
		if data.cost and data.resourceType and data.resourceType ~= "Free" then
			costLabel.Visible = true
			if data.resourceType == "Gold" then
				costLabel.BackgroundColor3 = Color3.fromRGB(16, 12, 10)
				costLabel.TextColor3 = Color3.fromRGB(255, 224, 88)
				costLabel.Text = `{data.cost}🪙`
				local bgGrad = Instance.new("UIGradient")
				bgGrad.Name = "GoldCostBgGrad"
				bgGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(28, 22, 16)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 6, 8)),
				})
				bgGrad.Rotation = 90
				bgGrad.Parent = costLabel
				local gs = Instance.new("UIStroke")
				gs.Name = "GoldCostStroke"
				gs.Color = Color3.fromRGB(255, 212, 64)
				gs.Thickness = 2.2
				gs.Parent = costLabel
				local sg = Instance.new("UIGradient")
				sg.Name = "GoldCostStrokeGrad"
				sg.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 232, 72)),
					ColorSequenceKeypoint.new(0.5, Color3.fromRGB(244, 124, 24)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 232, 72)),
				})
				sg.Parent = gs
				table.insert(_rotatingCostGrads, sg)
			else
				costLabel.BackgroundColor3 = INK
				costLabel.TextColor3 = ThemeConfig.Colors.CandleAmber
				local symbol = if data.resourceType == "Blood" then "🩸" else "🦴"
				costLabel.Text = `{data.cost}{symbol}`
			end
		else
			costLabel.Visible = false
		end

		local existingBan = root:FindFirstChild("UnobtainableSymbol")
		if existingBan then
			existingBan:Destroy()
		end
		local existingBurrow = root:FindFirstChild("BurrowedBackOverlay")
		if existingBurrow then
			existingBurrow:Destroy()
		end
		local existingShield = root:FindFirstChild("SafetyShieldOverlay")
		if existingShield then
			existingShield:Destroy()
		end
		if data.isBurrowed then
			CardView.SetBurrowedVisual(root, true)
		end
		if data.isShielded then
			local shOv = Instance.new("Frame")
			shOv.Name = "SafetyShieldOverlay"
			shOv.Size = UDim2.new(1, 10, 1, 10)
			shOv.Position = UDim2.fromScale(0.5, 0.5)
			shOv.AnchorPoint = Vector2.new(0.5, 0.5)
			shOv.BackgroundColor3 = Color3.fromRGB(28, 124, 244)
			shOv.BackgroundTransparency = 0.82
			shOv.BorderSizePixel = 0
			shOv.ZIndex = 19
			shOv.Parent = root
			Instance.new("UICorner", shOv).CornerRadius = UDim.new(0, 8)
			local shSt = Instance.new("UIStroke")
			shSt.Name = "ShieldStroke"
			shSt.Color = Color3.fromRGB(68, 212, 255)
			shSt.Thickness = 4.2
			shSt.Transparency = 0.15
			shSt.Parent = shOv
		end
		if data.unobtainable or data.race == "Fome" or data.illustrationId == "GoldStatue" or data.illustrationId == "GoldBoulder" then
			local banLbl = Instance.new("TextLabel")
			banLbl.Name = "UnobtainableSymbol"
			banLbl.Size = UDim2.new(0.26, 0, 0, 34)
			banLbl.Position = UDim2.new(0.5, 0, 0.94, 0)
			banLbl.AnchorPoint = Vector2.new(0.5, 1)
			banLbl.BackgroundTransparency = 1
			banLbl.Font = ThemeConfig.Fonts.Title
			banLbl.Text = "⊘"
			banLbl.TextColor3 = INK
			banLbl.TextScaled = true
			banLbl.ZIndex = 12
			banLbl.Parent = root
		end

		local existingRjGlow = root:FindFirstChild("RomeoJulietNeonGlow")
		if existingRjGlow then
			existingRjGlow:Destroy()
		end
		local hasRomeoJuliet = data.sigils ~= nil and table.find(data.sigils, "Romeu e Julieta") ~= nil
		local hasChamariz = data.sigils ~= nil and table.find(data.sigils, "Chamariz") ~= nil

		local existingGoldGrad = root:FindFirstChild("GoldStatueGradient")
		if existingGoldGrad then
			existingGoldGrad:Destroy()
		end
		if data.illustrationId == "GoldStatue" then
			root.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			local gGrad = Instance.new("UIGradient")
			gGrad.Name = "GoldStatueGradient"
			gGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 236, 74)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(218, 162, 24)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(132, 86, 6)),
			})
			gGrad.Rotation = 125
			gGrad.Parent = root
			stroke.Color = Color3.fromRGB(255, 224, 62)
			stroke.Thickness = 3.2
		elseif data.illustrationId == "GoldBoulder" then
			root.BackgroundColor3 = Color3.fromRGB(218, 184, 102)
			stroke.Color = Color3.fromRGB(168, 118, 28)
			stroke.Thickness = 2.8
		elseif hasRomeoJuliet or hasChamariz then
			root.BackgroundColor3 = PARCHMENT
			stroke.Color = if hasRomeoJuliet then Color3.fromRGB(255, 92, 206) else Color3.fromRGB(255, 220, 62)
			stroke.Thickness = 3.2
			local rjGlow = Instance.new("Frame")
			rjGlow.Name = "RomeoJulietNeonGlow"
			rjGlow.Size = UDim2.new(1, 8, 1, 8)
			rjGlow.Position = UDim2.fromScale(0.5, 0.5)
			rjGlow.AnchorPoint = Vector2.new(0.5, 0.5)
			rjGlow.BackgroundTransparency = 1
			rjGlow.BorderSizePixel = 0
			rjGlow.ZIndex = 2
			rjGlow.Parent = root
			Instance.new("UICorner", rjGlow).CornerRadius = UDim.new(0, 8)
			local rjStroke = Instance.new("UIStroke")
			rjStroke.Name = "RomeoJulietGlowStroke"
			rjStroke.Color = if hasRomeoJuliet then Color3.fromRGB(255, 112, 218) else Color3.fromRGB(255, 226, 56)
			rjStroke.Thickness = 4.2
			rjStroke.Transparency = 0.22
			rjStroke.Parent = rjGlow
			local rjGrad = Instance.new("UIGradient")
			rjGrad.Name = "RomeoJulietGrad"
			rjGrad.Color = if hasRomeoJuliet
				then ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 102, 204)),
					ColorSequenceKeypoint.new(0.5, Color3.fromRGB(178, 56, 232)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 134, 224)),
				})
				else ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 238, 68)),
					ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 128, 22)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 242, 110)),
				})
			rjGrad.Parent = rjStroke
			table.insert(_rjGlowStrokes, rjStroke)
		else
			root.BackgroundColor3 = PARCHMENT
			stroke.Color = INK
			stroke.Thickness = 2.6
		end

		if data.illustrationId then
			local ill = IllustrationCatalog.Get(data.illustrationId)
			if ill then
				nameLabel.Text = data.name or ill.name
				local raceStr = data.race or ill.race or ""
				raceLabel.Text = if raceStr ~= "" then `[{string.upper(raceStr)}]` else ""
				blankHint.Visible = false
				if ill.imageAssetId and ill.imageAssetId ~= "" then
					artImage.Image = ill.imageAssetId
					artImage.Visible = true
					motifCanvas.Visible = false
				else
					artImage.Visible = false
					motifCanvas.Visible = true
					drawMotif(motifCanvas, ill.motif, ill.accentColor)
				end
			else
				nameLabel.Text = data.name or "Carta em Branco"
				raceLabel.Text = if data.race then `[{string.upper(data.race)}]` else ""
				blankHint.Visible = true
				artImage.Visible = false
				motifCanvas.Visible = true
				motifCanvas:ClearAllChildren()
			end
		else
			nameLabel.Text = data.name or "Carta em Branco"
			raceLabel.Text = if data.race then `[{string.upper(data.race)}]` else ""
			blankHint.Visible = true
			artImage.Visible = false
			motifCanvas.Visible = true
			motifCanvas:ClearAllChildren()
		end

		local existingSeam = root:FindFirstChild("MergedSeamOverlay")
		if existingSeam then
			existingSeam:Destroy()
		end
		if data.isMerged then
			local seam = Instance.new("Frame")
			seam.Name = "MergedSeamOverlay"
			seam.Size = UDim2.fromScale(1, 1)
			seam.BackgroundTransparency = 1
			seam.ZIndex = 9
			seam.Parent = root

			-- Rust / crimson stained stitch blotches down the middle like fused cards
			local stainSpecs = {
				{ y = 0.22, w = 0.20, h = 0.14, col = Color3.fromRGB(132, 34, 24), tr = 0.72 },
				{ y = 0.48, w = 0.24, h = 0.22, col = Color3.fromRGB(122, 42, 22), tr = 0.68 },
				{ y = 0.76, w = 0.18, h = 0.16, col = Color3.fromRGB(138, 30, 24), tr = 0.72 },
			}
			for _, st in stainSpecs do
				local blot = Instance.new("Frame")
				blot.Size = UDim2.fromScale(st.w, st.h)
				blot.Position = UDim2.fromScale(0.5, st.y)
				blot.AnchorPoint = Vector2.new(0.5, 0.5)
				blot.BackgroundColor3 = st.col
				blot.BackgroundTransparency = st.tr
				blot.BorderSizePixel = 0
				blot.ZIndex = 9
				blot.Parent = seam
				Instance.new("UICorner", blot).CornerRadius = UDim.new(1, 0)
			end

			-- Jagged dark ink split/crack + stitches down the center
			for i = 1, 9 do
				local segY = 0.05 + (i - 0.5) * 0.10
				local zigX = if i % 2 == 0 then 0.494 else 0.506
				local rot = if i % 2 == 0 then 9 else -9
				local seg = Instance.new("Frame")
				seg.Size = UDim2.new(0, 3, 0.115, 0)
				seg.Position = UDim2.fromScale(zigX, segY)
				seg.AnchorPoint = Vector2.new(0.5, 0.5)
				seg.Rotation = rot
				seg.BackgroundColor3 = INK
				seg.BackgroundTransparency = 0.08
				seg.BorderSizePixel = 0
				seg.ZIndex = 10
				seg.Parent = seam

				if i % 2 == 1 then
					local stitch = Instance.new("Frame")
					stitch.Size = UDim2.fromScale(0.11, 0.014)
					stitch.Position = UDim2.fromScale(0.5, segY)
					stitch.AnchorPoint = Vector2.new(0.5, 0.5)
					stitch.Rotation = if i % 4 == 1 then 16 else -16
					stitch.BackgroundColor3 = INK
					stitch.BackgroundTransparency = 0.15
					stitch.BorderSizePixel = 0
					stitch.ZIndex = 10
					stitch.Parent = seam
				end
			end
		end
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

--[=[
	Draws the engraved Inscryption-style mystic card back art (eye + slashed eclipse diamond + margin vines).
]=]
function CardView.BuildMysticCardBack(container: GuiObject, zBase: number?, footerText: string?)
	local zb = zBase or 2
	local PARCHMENT_BACK = Color3.fromRGB(208, 178, 132)
	local WOODCUT_INK = Color3.fromRGB(32, 26, 22)

	container.BackgroundColor3 = PARCHMENT_BACK
	container.BorderSizePixel = 0

	local function draw(sz: UDim2, pos: UDim2, rot: number, col: Color3, isRound: boolean?, zOff: number?)
		local f = Instance.new("Frame")
		f.Size = sz
		f.Position = pos
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Rotation = rot
		f.BackgroundColor3 = col
		f.BorderSizePixel = 0
		f.ZIndex = zb + (zOff or 0)
		f.Parent = container
		if isRound then
			Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
		end
		return f
	end

	local outerFrame = Instance.new("Frame")
	outerFrame.Size = UDim2.new(0.88, 0, 0.90, 0)
	outerFrame.Position = UDim2.fromScale(0.5, 0.5)
	outerFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	outerFrame.BackgroundTransparency = 1
	outerFrame.ZIndex = zb + 1
	outerFrame.Parent = container
	local outerStroke = Instance.new("UIStroke")
	outerStroke.Color = WOODCUT_INK
	outerStroke.Thickness = 4
	outerStroke.Parent = outerFrame

	draw(UDim2.fromScale(0.32, 0.03), UDim2.fromScale(0.34, 0.36), 44, WOODCUT_INK, false, 2)
	draw(UDim2.fromScale(0.32, 0.03), UDim2.fromScale(0.66, 0.36), -44, WOODCUT_INK, false, 2)
	draw(UDim2.fromScale(0.24, 0.028), UDim2.fromScale(0.36, 0.14), -36, WOODCUT_INK, false, 2)
	draw(UDim2.fromScale(0.24, 0.028), UDim2.fromScale(0.64, 0.14), 36, WOODCUT_INK, false, 2)
	local leftRing = draw(UDim2.fromScale(0.13, 0.10), UDim2.fromScale(0.26, 0.24), 0, WOODCUT_INK, true, 2)
	leftRing.ZIndex = zb + 2
	draw(UDim2.fromScale(0.10, 0.078), UDim2.fromScale(0.26, 0.24), 0, PARCHMENT_BACK, true, 3)
	local rightRing = draw(UDim2.fromScale(0.13, 0.10), UDim2.fromScale(0.74, 0.24), 0, WOODCUT_INK, true, 2)
	rightRing.ZIndex = zb + 2
	draw(UDim2.fromScale(0.10, 0.078), UDim2.fromScale(0.74, 0.24), 0, PARCHMENT_BACK, true, 3)

	draw(UDim2.fromScale(0.22, 0.16), UDim2.fromScale(0.50, 0.24), 0, WOODCUT_INK, true, 3)
	draw(UDim2.fromScale(0.13, 0.10), UDim2.fromScale(0.50, 0.24), 0, PARCHMENT_BACK, true, 4)
	draw(UDim2.fromScale(0.08, 0.07), UDim2.fromScale(0.50, 0.24), 0, WOODCUT_INK, true, 5)
	draw(UDim2.fromScale(0.025, 0.02), UDim2.fromScale(0.47, 0.22), 0, PARCHMENT_BACK, true, 6)

	draw(UDim2.fromScale(0.11, 0.085), UDim2.fromScale(0.50, 0.48), 0, WOODCUT_INK, true, 4)
	draw(UDim2.fromScale(0.055, 0.042), UDim2.fromScale(0.50, 0.48), 0, PARCHMENT_BACK, true, 5)

	local bDiam = Instance.new("Frame")
	bDiam.Size = UDim2.fromScale(0.44, 0.34)
	bDiam.Position = UDim2.fromScale(0.50, 0.72)
	bDiam.AnchorPoint = Vector2.new(0.5, 0.5)
	bDiam.Rotation = 45
	bDiam.BackgroundTransparency = 1
	bDiam.ZIndex = zb + 2
	bDiam.Parent = container
	local bDiamSt = Instance.new("UIStroke")
	bDiamSt.Color = WOODCUT_INK
	bDiamSt.Thickness = 4
	bDiamSt.Parent = bDiam

	draw(UDim2.fromScale(0.25, 0.19), UDim2.fromScale(0.50, 0.72), 0, WOODCUT_INK, true, 4)
	draw(UDim2.fromScale(0.27, 0.03), UDim2.fromScale(0.50, 0.72), 28, PARCHMENT_BACK, false, 5)

	draw(UDim2.fromScale(0.03, 0.11), UDim2.fromScale(0.22, 0.48), -22, WOODCUT_INK, true, 3)
	draw(UDim2.fromScale(0.03, 0.11), UDim2.fromScale(0.78, 0.48), 22, WOODCUT_INK, true, 3)
	draw(UDim2.fromScale(0.09, 0.025), UDim2.fromScale(0.14, 0.12), -32, WOODCUT_INK, false, 3)
	draw(UDim2.fromScale(0.09, 0.025), UDim2.fromScale(0.86, 0.12), 32, WOODCUT_INK, false, 3)

	if footerText and footerText ~= "" then
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(0.88, 0, 0, 22)
		lbl.Position = UDim2.fromScale(0.50, 0.90)
		lbl.AnchorPoint = Vector2.new(0.5, 0.5)
		lbl.BackgroundColor3 = Color3.fromRGB(28, 20, 16)
		lbl.BackgroundTransparency = 0.22
		lbl.Font = ThemeConfig.Fonts.Title
		lbl.Text = footerText
		lbl.TextColor3 = Color3.fromRGB(246, 224, 178)
		lbl.TextScaled = true
		lbl.ZIndex = zb + 7
		lbl.Parent = container
		Instance.new("UICorner", lbl).CornerRadius = UDim.new(0, 4)
	end
end

function CardView.SetBurrowedVisual(cardRoot: Frame, active: boolean)
	if not cardRoot then
		return
	end
	local existing = cardRoot:FindFirstChild("BurrowedBackOverlay")
	if existing then
		existing:Destroy()
	end
	if not active then
		return
	end
	local burrowOverlay = Instance.new("Frame")
	burrowOverlay.Name = "BurrowedBackOverlay"
	burrowOverlay.Size = UDim2.fromScale(1, 1)
	burrowOverlay.ZIndex = 20
	burrowOverlay.Parent = cardRoot
	Instance.new("UICorner", burrowOverlay).CornerRadius = UDim.new(0, 6)
	local bStroke = Instance.new("UIStroke")
	bStroke.Color = Color3.fromRGB(48, 36, 28)
	bStroke.Thickness = 2.6
	bStroke.Parent = burrowOverlay
	CardView.BuildMysticCardBack(burrowOverlay, 21, "⛏ ENTERRADA")
end

return CardView
