--!strict

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AudioController = require(script.Parent.AudioController)

local GreedSceneryController = {}

local VAULT_BASE_CF = CFrame.new(3.26, 3.50, -0.35) * CFrame.Angles(0, math.rad(-26), 0)
local HINGE_REL_CF = CFrame.new(0, 0.72, -0.40)

local _isActive = false
local _phase = 1
local _vaultPoints = 0
local _lidOpenDeg = 0
local _vaultHopY = 0
local _vaultRockDeg = 0
local _animBusy = false
local _conn: RBXScriptConnection? = nil

local _bodyParts: { { part: BasePart, relCF: CFrame, visTr: number } } = {}
local _lidParts: { { part: BasePart, hingeRelCF: CFrame, visTr: number } } = {}
local _counterLabel: TextLabel? = nil
local _vaultLight: PointLight? = nil
local _smokeEmitter: ParticleEmitter? = nil
local _sparkEmitter: ParticleEmitter? = nil

local function applyVaultTransforms()
	local baseMoved = VAULT_BASE_CF
		* CFrame.new(0, _vaultHopY, 0)
		* CFrame.Angles(0, 0, math.rad(_vaultRockDeg))

	for _, bp in _bodyParts do
		bp.part.CFrame = baseMoved * bp.relCF
	end

	local hingeWorld = baseMoved * HINGE_REL_CF * CFrame.Angles(math.rad(-_lidOpenDeg), 0, 0)
	for _, lp in _lidParts do
		lp.part.CFrame = hingeWorld * lp.hingeRelCF
	end
end

local function updateCounterText()
	if not _counterLabel then
		return
	end
	if _phase >= 2 then
		_counterLabel.Text = `COFRE\n{_vaultPoints} / 3`
		_counterLabel.TextColor3 = Color3.fromRGB(255, 224, 92)
	else
		_counterLabel.Text = "COFRE\nTRANCADO"
		_counterLabel.TextColor3 = Color3.fromRGB(168, 138, 78)
	end
end

local function ensureGreedProps(): Folder?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return nil
	end

	local existing = room:FindFirstChild("GreedVaultAndProps")
	if existing and existing:IsA("Folder") then
		return existing
	end

	table.clear(_bodyParts)
	table.clear(_lidParts)
	_counterLabel = nil
	_vaultLight = nil
	_smokeEmitter = nil
	_sparkEmitter = nil

	local folder = Instance.new("Folder")
	folder.Name = "GreedVaultAndProps"
	folder.Parent = room

	local ironDark = Color3.fromRGB(30, 30, 36)
	local brassTrim = Color3.fromRGB(196, 148, 42)
	local pureGold = Color3.fromRGB(248, 198, 52)
	local coinBronze = Color3.fromRGB(218, 164, 44)
	local interiorVoid = Color3.fromRGB(12, 10, 12)

	local function makePart(
		parent: Instance,
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?,
		visTr: number?
	): Part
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
		p:SetAttribute("BaseTransparency", visTr or 0)
		p.Parent = parent
		return p
	end

	local vaultModel = Instance.new("Model")
	vaultModel.Name = "GreedVault3D"
	vaultModel.Parent = folder

	local function addBody(name: string, size: Vector3, relCF: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?, visTr: number?): Part
		local p = makePart(vaultModel, name, size, VAULT_BASE_CF * relCF, color, mat, shape, visTr)
		table.insert(_bodyParts, { part = p, relCF = relCF, visTr = visTr or 0 })
		return p
	end

	local function addLid(name: string, size: Vector3, hingeRelCF: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
		local p = makePart(vaultModel, name, size, VAULT_BASE_CF * HINGE_REL_CF * hingeRelCF, color, mat, shape, 0)
		table.insert(_lidParts, { part = p, hingeRelCF = hingeRelCF, visTr = 0 })
		return p
	end

	-- Reinforced Safe Body (matching DarkOmens_GreedVault.glb)
	addBody("Vault_Base", Vector3.new(1.04, 0.14, 0.86), CFrame.new(0, 0.07, 0), ironDark, Enum.Material.Metal)
	addBody("Vault_FrontWall", Vector3.new(0.96, 0.58, 0.08), CFrame.new(0, 0.40, 0.37), ironDark, Enum.Material.Metal)
	addBody("Vault_BackWall", Vector3.new(0.96, 0.58, 0.08), CFrame.new(0, 0.40, -0.37), ironDark, Enum.Material.Metal)
	addBody("Vault_LeftWall", Vector3.new(0.08, 0.58, 0.70), CFrame.new(-0.44, 0.40, 0), ironDark, Enum.Material.Metal)
	addBody("Vault_RightWall", Vector3.new(0.08, 0.58, 0.70), CFrame.new(0.44, 0.40, 0), ironDark, Enum.Material.Metal)
	addBody("Vault_InteriorVoid", Vector3.new(0.80, 0.36, 0.64), CFrame.new(0, 0.30, 0), interiorVoid, Enum.Material.SmoothPlastic)

	-- Corner brass reinforcement pillars
	for _, sx in { -0.45, 0.45 } do
		for _, sz in { -0.38, 0.38 } do
			addBody("Vault_CornerPillar", Vector3.new(0.10, 0.66, 0.10), CFrame.new(sx, 0.39, sz), brassTrim, Enum.Material.Metal)
		end
	end

	-- Front lock plate, rotating gold dial & glowing Vault point counter plaque
	local lockPlate = addBody("Vault_LockPlate", Vector3.new(0.32, 0.32, 0.05), CFrame.new(-0.18, 0.40, 0.42), brassTrim, Enum.Material.Metal)
	addBody(
		"Vault_LockDial",
		Vector3.new(0.06, 0.18, 0.18),
		CFrame.new(-0.18, 0.40, 0.45) * CFrame.Angles(0, math.rad(90), 0),
		pureGold,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)

	local counterPlate = addBody("Vault_CounterPlate", Vector3.new(0.38, 0.30, 0.04), CFrame.new(0.22, 0.40, 0.42), Color3.fromRGB(18, 14, 10), Enum.Material.SmoothPlastic)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "VaultCounterGui"
	sg.Face = Enum.NormalId.Back -- +Z side faces the player
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(128, 96)
	sg.LightInfluence = 0
	sg.Brightness = 1.6
	sg.Parent = counterPlate

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(22, 16, 10)
	bg.BorderSizePixel = 0
	bg.Parent = sg
	local bgStroke = Instance.new("UIStroke")
	bgStroke.Color = pureGold
	bgStroke.Thickness = 4
	bgStroke.Parent = bg

	local cLbl = Instance.new("TextLabel")
	cLbl.Size = UDim2.fromScale(0.92, 0.88)
	cLbl.Position = UDim2.fromScale(0.5, 0.5)
	cLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	cLbl.BackgroundTransparency = 1
	cLbl.Font = Enum.Font.GothamBold
	cLbl.TextColor3 = pureGold
	cLbl.TextScaled = true
	cLbl.Text = "COFRE\n0 / 3"
	cLbl.Parent = bg
	_counterLabel = cLbl

	-- Gleaming gold coin mound inside the vault cavity
	local innerTreasure = addBody("Vault_InnerGold", Vector3.new(0.68, 0.14, 0.52), CFrame.new(0, 0.52, 0), pureGold, Enum.Material.Neon)
	for idx, off in {
		Vector3.new(-0.14, 0.59, -0.06),
		Vector3.new(0.12, 0.60, 0.08),
		Vector3.new(0.0, 0.62, 0.0),
		Vector3.new(-0.18, 0.58, 0.10),
	} do
		addBody(
			`Vault_InnerCoin_{idx}`,
			Vector3.new(0.04, 0.18, 0.18),
			CFrame.new(off) * CFrame.Angles(0, 0, math.rad(90)),
			pureGold,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end

	local pLight = Instance.new("PointLight")
	pLight.Name = "VaultGlowLight"
	pLight.Color = pureGold
	pLight.Range = 5.5
	pLight.Brightness = 0.8
	pLight.Enabled = false
	pLight.Parent = innerTreasure
	_vaultLight = pLight

	-- One-shot emitters for smoke puff (when lid slams shut) and golden treasure sparks
	local smokeHost = addBody("Vault_SmokeHost", Vector3.new(0.9, 0.12, 0.72), CFrame.new(0, 0.69, 0.02), ironDark, Enum.Material.SmoothPlastic, Enum.PartType.Block, 1)
	smokeHost:SetAttribute("BaseTransparency", 1)

	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "VaultCloseSmoke"
	smoke.Enabled = true
	smoke.Rate = 0
	smoke.LightEmission = 0.15
	smoke.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(165, 146, 118)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(72, 64, 58)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(28, 24, 24)),
	})
	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.14),
		NumberSequenceKeypoint.new(0.45, 0.36),
		NumberSequenceKeypoint.new(1, 0.56),
	})
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.6, 0.52),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Lifetime = NumberRange.new(0.75, 1.35)
	smoke.Speed = NumberRange.new(0.65, 1.45)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.SpreadAngle = Vector2.new(65, 65)
	smoke.Drag = 2.4
	smoke.Parent = smokeHost
	_smokeEmitter = smoke

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "VaultGoldSparks"
	sparks.Enabled = true
	sparks.Rate = 0
	sparks.LightEmission = 0.9
	sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 248, 162)),
		ColorSequenceKeypoint.new(1, pureGold),
	})
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(1, 0.02),
	})
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparks.Lifetime = NumberRange.new(0.55, 1.0)
	sparks.Speed = NumberRange.new(1.2, 2.3)
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.SpreadAngle = Vector2.new(45, 45)
	sparks.Parent = smokeHost
	_sparkEmitter = sparks

	-- Hinged lid (rotates around HINGE_REL_CF back rim)
	addLid("Vault_LidPlate", Vector3.new(1.02, 0.12, 0.84), CFrame.new(0, 0.06, 0.40), ironDark, Enum.Material.Metal)
	addLid("Vault_LidCrown", Vector3.new(0.84, 0.09, 0.66), CFrame.new(0, 0.16, 0.40), brassTrim, Enum.Material.Metal)
	addLid("Vault_LidLatch", Vector3.new(0.24, 0.14, 0.06), CFrame.new(0, -0.02, 0.82), pureGold, Enum.Material.Metal)

	-- Scattered gold coins & bullion props flanking the table edges
	local scatteredCoins = {
		Vector3.new(-1.85, 3.52, 0.25),
		Vector3.new(-1.98, 3.52, 0.42),
		Vector3.new(2.92, 3.52, 0.65),
		Vector3.new(3.08, 3.52, 0.88),
		Vector3.new(3.55, 3.52, 0.35),
	}
	for idx, cpos in scatteredCoins do
		makePart(
			folder,
			`GreedScatteredCoin_{idx}`,
			Vector3.new(0.03, 0.15, 0.15),
			CFrame.new(cpos) * CFrame.Angles(0, 0, math.rad(90)),
			coinBronze,
			Enum.Material.Metal,
			Enum.PartType.Cylinder,
			0
		)
	end

	local _unused = lockPlate
	applyVaultTransforms()
	return folder
end

function GreedSceneryController.SetActive(active: boolean, phase: number?, vaultPoints: number?)
	_isActive = active
	_phase = phase or 1
	_vaultPoints = vaultPoints or 0

	local folder = if active then ensureGreedProps() else (function()
		local room = Workspace:FindFirstChild("DarkOmensRoom")
		return if room then room:FindFirstChild("GreedVaultAndProps") else nil
	end)()

	if not folder then
		return
	end

	for _, desc in folder:GetDescendants() do
		if desc:IsA("BasePart") then
			local baseTr = desc:GetAttribute("BaseTransparency")
			local targetTr = if type(baseTr) == "number" then baseTr else 0
			desc.Transparency = if active then targetTr else 1
		elseif desc:IsA("SurfaceGui") then
			desc.Enabled = active
		elseif desc:IsA("PointLight") then
			desc.Enabled = active and (_phase >= 2)
		elseif desc:IsA("ParticleEmitter") then
			if not active then
				desc:Clear()
			end
		end
	end

	if active then
		_lidOpenDeg = 0
		_vaultHopY = 0
		_vaultRockDeg = 0
		applyVaultTransforms()
		updateCounterText()
	else
		if _conn then
			_conn:Disconnect()
			_conn = nil
		end
	end
end

function GreedSceneryController.SetState(phase: number, vaultPoints: number)
	_phase = phase
	_vaultPoints = vaultPoints
	updateCounterText()
	if _vaultLight then
		_vaultLight.Enabled = _isActive and (_phase >= 2)
		_vaultLight.Brightness = if _vaultPoints >= 2 then 2.2 elseif _phase >= 2 then 1.2 else 0.5
	end
end

function GreedSceneryController.PlayVaultDepositAnimation(newPoints: number, spawnedStatue: boolean)
	if not _isActive then
		return
	end
	_phase = 2
	_vaultPoints = newPoints
	updateCounterText()
	if _vaultLight then
		_vaultLight.Enabled = true
	end

	task.spawn(function()
		if _animBusy then
			task.wait(0.25)
		end
		_animBusy = true

		-- 1) Heavy lid swings open smoothly + golden treasure glow illuminates
		AudioController.PlaySFX("Hover", 0.72, 0.45)
		if _vaultLight then
			_vaultLight.Brightness = 3.0
		end
		local t0 = os.clock()
		while os.clock() - t0 < 0.34 do
			if not _isActive then _animBusy = false return end
			local a = math.clamp((os.clock() - t0) / 0.34, 0, 1)
			local eased = 1 - (1 - a) ^ 3
			_lidOpenDeg = eased * 56
			_vaultHopY = math.sin(a * math.pi) * 0.04
			applyVaultTransforms()
			RunService.RenderStepped:Wait()
		end

		-- 2) Confiscated resource drops in -> gold sparks emit
		if _sparkEmitter then
			_sparkEmitter:Emit(if spawnedStatue then 26 else 14)
		end
		AudioController.PlaySFX("Confirm", 1.18, 0.42)
		task.wait(0.24)
		if not _isActive then _animBusy = false return end

		-- 3) Lid slams shut + dense smoke puff bursts out!
		local t1 = os.clock()
		while os.clock() - t1 < 0.22 do
			if not _isActive then _animBusy = false return end
			local a = math.clamp((os.clock() - t1) / 0.22, 0, 1)
			local eased = a * a
			_lidOpenDeg = (1 - eased) * 56
			applyVaultTransforms()
			RunService.RenderStepped:Wait()
		end

		_lidOpenDeg = 0
		_vaultHopY = 0
		_vaultRockDeg = 4.5
		applyVaultTransforms()
		AudioController.PlaySFX("Hit", 0.68, 0.55)
		if _smokeEmitter then
			_smokeEmitter:Emit(if spawnedStatue then 32 else 22)
		end
		if spawnedStatue and _sparkEmitter then
			_sparkEmitter:Emit(24)
		end
		if _vaultLight then
			_vaultLight.Brightness = if newPoints >= 2 then 2.2 else 1.2
		end

		task.wait(0.08)
		_vaultRockDeg = -3.0
		if _isActive then applyVaultTransforms() end
		task.wait(0.07)
		_vaultRockDeg = 0
		if _isActive then applyVaultTransforms() end

		_animBusy = false
	end)
end

return GreedSceneryController
