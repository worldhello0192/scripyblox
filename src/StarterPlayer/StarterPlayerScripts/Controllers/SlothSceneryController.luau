--!strict

local Workspace = game:GetService("Workspace")

local SlothSceneryController = {}

local _isActive = false

local function ensurePropsFolder(): Folder?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end

	local existing = room:FindFirstChild("SlothForestProps")
	if existing and existing:IsA("Folder") then
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = "SlothForestProps"
	folder.Parent = room

	local mossDark = Color3.fromRGB(36, 78, 42)
	local mossBright = Color3.fromRGB(64, 142, 72)
	local barkColor = Color3.fromRGB(58, 40, 26)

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

	-- Tree saplings in the background and corners of the Sloth battle arena
	local saplings = {
		{ pos = Vector3.new(-3.8, 3.50, -2.1), height = 1.65, crown = 1.15 },
		{ pos = Vector3.new(-2.1, 3.45, -3.1), height = 2.15, crown = 1.35 },
		{ pos = Vector3.new(2.2, 3.45, -3.15), height = 2.05, crown = 1.30 },
		{ pos = Vector3.new(3.9, 3.50, -2.05), height = 1.70, crown = 1.18 },
		{ pos = Vector3.new(-3.55, 3.50, 0.85), height = 1.25, crown = 0.88 },
		{ pos = Vector3.new(3.65, 3.50, 1.05), height = 1.32, crown = 0.92 },
	}
	for idx, s in saplings do
		local trunkCF = CFrame.new(s.pos + Vector3.new(0, s.height * 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
		makePart(`SlothSaplingTrunk_{idx}`, Vector3.new(s.height, 0.16, 0.16), trunkCF, barkColor, Enum.Material.Wood, Enum.PartType.Cylinder, 0)
		makePart(`SlothSaplingMossBase_{idx}`, Vector3.new(0.45, 0.22, 0.45), CFrame.new(s.pos + Vector3.new(0, 0.08, 0)), mossDark, Enum.Material.Grass, Enum.PartType.Ball, 0)
		makePart(`SlothSaplingCrown_{idx}`, Vector3.new(s.crown, s.crown, s.crown), CFrame.new(s.pos + Vector3.new(0, s.height + s.crown * 0.25, 0)), mossDark, Enum.Material.Grass, Enum.PartType.Ball, 0)
		makePart(`SlothSaplingCrownTop_{idx}`, Vector3.new(s.crown * 0.68, s.crown * 0.68, s.crown * 0.68), CFrame.new(s.pos + Vector3.new(0.14, s.height + s.crown * 0.62, -0.05)), mossBright, Enum.Material.Grass, Enum.PartType.Ball, 0)
	end

	-- Falling green spores overhead across the combat table
	local sporeHost = makePart("SlothSporesCeiling", Vector3.new(9.5, 0.2, 6.8), CFrame.new(0.2, 7.6, -0.3), mossBright, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	sporeHost:SetAttribute("BaseTransparency", 1)

	local pe = Instance.new("ParticleEmitter")
	pe.Name = "SlothGreenSpores"
	pe.Enabled = false
	pe.LightEmission = 0.65
	pe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(118, 242, 138)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(48, 174, 118)),
	})
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.04),
		NumberSequenceKeypoint.new(0.5, 0.08),
		NumberSequenceKeypoint.new(1, 0.025),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.18, 0.16),
		NumberSequenceKeypoint.new(0.84, 0.28),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Lifetime = NumberRange.new(2.8, 4.4)
	pe.Rate = 34
	pe.Speed = NumberRange.new(0.65, 1.35)
	pe.EmissionDirection = Enum.NormalId.Bottom
	pe.SpreadAngle = Vector2.new(18, 18)
	pe.Acceleration = Vector3.new(0.15, -0.32, 0.08)
	pe.Parent = sporeHost

	return folder
end

function SlothSceneryController.SetActive(active: boolean)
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

function SlothSceneryController.IsActive(): boolean
	return _isActive
end

return SlothSceneryController