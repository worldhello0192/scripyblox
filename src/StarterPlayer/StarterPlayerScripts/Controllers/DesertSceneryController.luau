--!strict

local Workspace = game:GetService("Workspace")

local DesertSceneryController = {}

local _isActive = false

local function ensurePropsFolder(): Folder?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end

	local existing = room:FindFirstChild("GluttonyDesertProps")
	if existing and existing:IsA("Folder") then
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = "GluttonyDesertProps"
	folder.Parent = room

	local sandColorMain = Color3.fromRGB(164, 124, 68)
	local sandColorDark = Color3.fromRGB(132, 96, 52)
	local boneColor = Color3.fromRGB(204, 188, 154)

	local function makePart(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?, visibleTr: number?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = true
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = mat
		p.Shape = shape or Enum.PartType.Block
		p.Transparency = 1
		p:SetAttribute("BaseTransparency", visibleTr or 0)
		p.Parent = folder
		return p
	end

	-- Sand mounds framing the illuminated table around the board (TableTop top is Y = 3.50, lanes span X = -1.65..+2.95)
	local mounds = {
		{ pos = Vector3.new(-1.82, 3.54, 0.72), size = Vector3.new(0.75, 0.22, 0.92), rot = Vector3.new(0, 24, -4), col = sandColorMain },
		{ pos = Vector3.new(-1.95, 3.56, -1.15), size = Vector3.new(0.85, 0.25, 0.85), rot = Vector3.new(3, -18, 5), col = sandColorDark },
		{ pos = Vector3.new(3.10, 3.55, -0.35), size = Vector3.new(0.92, 0.24, 1.15), rot = Vector3.new(-2, 16, 4), col = sandColorMain },
		{ pos = Vector3.new(3.16, 3.58, -0.10), size = Vector3.new(0.68, 0.28, 0.78), rot = Vector3.new(4, -28, -5), col = sandColorDark },
		{ pos = Vector3.new(3.04, 3.54, 1.15), size = Vector3.new(0.85, 0.22, 0.98), rot = Vector3.new(0, 32, 3), col = sandColorMain },
		{ pos = Vector3.new(0.65, 3.54, -2.14), size = Vector3.new(1.95, 0.22, 0.68), rot = Vector3.new(0, 4, 2), col = sandColorDark },
	}
	for idx, m in mounds do
		local cf = CFrame.new(m.pos) * CFrame.Angles(math.rad(m.rot.X), math.rad(m.rot.Y), math.rad(m.rot.Z))
		makePart(`SandMound_{idx}`, m.size, cf, m.col, Enum.Material.Sand, Enum.PartType.Ball, 0)
	end

	-- Scattered desert bones & dried skull fragments visibly resting on the lit wooden table and dunes
	local function addBone(idx: number, center: Vector3, yawDeg: number, scale: number)
		local baseCF = CFrame.new(center) * CFrame.Angles(0, math.rad(yawDeg), math.rad(4))
		makePart(`DesertBoneShaft_{idx}`, Vector3.new(0.56 * scale, 0.065 * scale, 0.065 * scale), baseCF, boneColor, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder, 0)
		for _, sx in { -0.26 * scale, 0.26 * scale } do
			for _, sz in { -0.042 * scale, 0.042 * scale } do
				local endCF = baseCF * CFrame.new(sx, 0, sz)
				makePart(`DesertBoneKnuckle_{idx}`, Vector3.new(0.09 * scale, 0.09 * scale, 0.09 * scale), endCF, boneColor, Enum.Material.SmoothPlastic, Enum.PartType.Ball, 0)
			end
		end
	end

	addBone(1, Vector3.new(-1.72, 3.57, 0.08), 38, 0.92)
	addBone(2, Vector3.new(-1.86, 3.63, 0.88), -24, 0.80)
	addBone(3, Vector3.new(2.98, 3.62, 0.55), 52, 0.95)
	addBone(4, Vector3.new(2.96, 3.58, 1.25), -18, 0.82)
	addBone(5, Vector3.new(0.25, 3.61, -2.06), 14, 0.96)
	addBone(6, Vector3.new(1.55, 3.59, -2.06), -32, 0.85)

	-- Parched desert animal skull perched visibly on the right sand dune
	local skullCF = CFrame.new(Vector3.new(3.04, 3.68, -0.45)) * CFrame.Angles(math.rad(-8), math.rad(-124), math.rad(8))
	makePart("DesertSkullCranium", Vector3.new(0.34, 0.26, 0.30), skullCF, boneColor, Enum.Material.SmoothPlastic, Enum.PartType.Ball, 0)
	makePart("DesertSkullSnout", Vector3.new(0.24, 0.14, 0.22), skullCF * CFrame.new(0, -0.03, 0.21), boneColor, Enum.Material.SmoothPlastic, Enum.PartType.Block, 0)

	-- Blowing sand wind emitters sweeping visibly across the board
	for idx, pos in { Vector3.new(-2.9, 3.74, 0.35), Vector3.new(-2.9, 3.68, -1.05) } do
		local windHost = makePart(`SandWindHost_{idx}`, Vector3.new(0.2, 0.4, 2.4), CFrame.new(pos), sandColorMain, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
		windHost:SetAttribute("BaseTransparency", 1)

		local pe = Instance.new("ParticleEmitter")
		pe.Name = "SandWindParticles"
		pe.Enabled = false
		pe.LightEmission = 0.38
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(238, 198, 126)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(184, 138, 76)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.04),
			NumberSequenceKeypoint.new(0.45, 0.085),
			NumberSequenceKeypoint.new(1, 0.025),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, 0.18),
			NumberSequenceKeypoint.new(0.80, 0.32),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Lifetime = NumberRange.new(1.5, 2.4)
		pe.Rate = 42
		pe.Speed = NumberRange.new(2.4, 3.8)
		pe.EmissionDirection = Enum.NormalId.Right
		pe.SpreadAngle = Vector2.new(8, 12)
		pe.Acceleration = Vector3.new(1.6, -0.18, 0.15)
		pe.Parent = windHost
	end

	return folder
end

function DesertSceneryController.SetActive(active: boolean)
	_isActive = active
	local folder = ensurePropsFolder()
	if not folder then
		return
	end

	for _, desc in folder:GetDescendants() do
		if desc:IsA("BasePart") then
			local baseTr = desc:GetAttribute("BaseTransparency")
			local visibleTr = if type(baseTr) == "number" then baseTr else 0
			desc.Transparency = if active then visibleTr else 1
		elseif desc:IsA("ParticleEmitter") then
			desc.Enabled = active
		end
	end
end

function DesertSceneryController.IsActive(): boolean
	return _isActive
end

return DesertSceneryController
