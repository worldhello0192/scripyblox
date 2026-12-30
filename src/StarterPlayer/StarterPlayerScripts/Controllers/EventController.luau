--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local Altar3DView = require(script.Parent.Altar3DView)
local AudioController = require(script.Parent.AudioController)
local Banquet3DView = require(script.Parent.Banquet3DView)
local CameraController = require(script.Parent.CameraController)
local CardView = require(script.Parent.CardView)
local CostCardChoiceView = require(script.Parent.CostCardChoiceView)
local DesertSceneryController = require(script.Parent.DesertSceneryController)
local GreedChest3DView = require(script.Parent.GreedChest3DView)
local MagicCave3DView = require(script.Parent.MagicCave3DView)
local Merge3DView = require(script.Parent.Merge3DView)
local MinerToll3DView = require(script.Parent.MinerToll3DView)
local Moss3DView = require(script.Parent.Moss3DView)
local NegativeSigilView = require(script.Parent.NegativeSigilView)
local PickThreeCardsView = require(script.Parent.PickThreeCardsView)
local SeloJournalController = require(script.Parent.SeloJournalController)
local Shop3DView = require(script.Parent.Shop3DView)
local Shred3DView = require(script.Parent.Shred3DView)
local SlothSceneryController = require(script.Parent.SlothSceneryController)
local StatLoss3DView = require(script.Parent.StatLoss3DView)
local UIStyleUtil = require(script.Parent.UIStyleUtil)
local WaterMirror3DView = require(script.Parent.WaterMirror3DView)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot
type CardInstance = GameTypes.CardInstance

local EventController = {}

local _gui: ScreenGui? = nil
local _panel: Frame? = nil
local _titleLabel: TextLabel? = nil
local _descLabel: TextLabel? = nil
local _goldLabel: TextLabel? = nil
local _contentFrame: Frame? = nil
local _campfireStage: Frame? = nil
local _dioramaStage: Frame? = nil
local _campfireDeckSpread: Frame? = nil
local _campfireDeckGrid: Frame? = nil
local _campfirePromptLabel: TextLabel? = nil
local _campfireInputConn: RBXScriptConnection? = nil
local _campfirePickingMode = false
local _currentCampfireSnap: ActiveEventSnapshot? = nil
local _campfireCard3DPart: Part? = nil
local _campfireCard3DRoot: Frame? = nil
local _resultLabel: TextLabel? = nil
local _continueBtn: TextButton? = nil
local _selectedUidA: string? = nil
local _selectedUidB: string? = nil
local _onDone: () -> ()

local COMBAT_TABLE_PROPS = { "CombatBoard3D", "BalanceScale3D", "CombatBell3D", "LifeCandles3D", "OpponentEyes3D" }

-- Hides combat board, scale, bell, candles, and eyes during Campfire so only the campfire diorama occupies the table
local function setCombatPropsHiddenForCampfire(hidden: boolean)
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return
	end
	for _, propName in COMBAT_TABLE_PROPS do
		local obj = room:FindFirstChild(propName)
		if obj then
			for _, desc in obj:GetDescendants() do
				if desc:IsA("BasePart") then
					if hidden then
						if desc:GetAttribute("CampPrevTrans") == nil then
							desc:SetAttribute("CampPrevTrans", desc.Transparency)
						end
						desc.Transparency = 1
					else
						local prev = desc:GetAttribute("CampPrevTrans")
						if type(prev) == "number" then
							desc.Transparency = prev
							desc:SetAttribute("CampPrevTrans", nil)
						end
					end
				elseif desc:IsA("SurfaceGui") then
					desc.Enabled = not hidden
				elseif desc:IsA("PointLight") then
					if hidden then
						if desc:GetAttribute("CampPrevEnabled") == nil then
							desc:SetAttribute("CampPrevEnabled", desc.Enabled)
						end
						desc.Enabled = false
					else
						local prev = desc:GetAttribute("CampPrevEnabled")
						if type(prev) == "boolean" then
							desc.Enabled = prev
							desc:SetAttribute("CampPrevEnabled", nil)
						end
					end
				end
			end
		end
	end
end

local function setCampfireDioramaVisible(visible: boolean)
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	if not room then
		return
	end
	local camp = room:FindFirstChild("CampfireDiorama")
	if not (camp and camp:IsA("Model")) then
		return
	end

	setCombatPropsHiddenForCampfire(visible)

	for _, desc in camp:GetDescendants() do
		if desc:IsA("BasePart") then
			local shownTrans = desc:GetAttribute("ShownTransparency")
			local targetTrans = if type(shownTrans) == "number" then shownTrans else 0
			desc.Transparency = if visible then targetTrans else 1
		elseif desc:IsA("SurfaceGui") then
			desc.Enabled = visible
		elseif desc:IsA("PointLight") then
			desc.Enabled = visible
			desc.Brightness = if visible then 2.4 else 0
		elseif desc:IsA("ParticleEmitter") then
			desc.Enabled = visible
		end
	end
end

local function clearCampfire3DCard()
	if _campfireCard3DPart and _campfireCard3DPart.Parent then
		_campfireCard3DPart:Destroy()
	end
	_campfireCard3DPart = nil
	_campfireCard3DRoot = nil
end

local function renderCardOn3DHearth(card: CardInstance?)
	clearCampfire3DCard()
	if not card then
		return
	end

	local room = Workspace:FindFirstChild("DarkOmensRoom")
	local camp = if room then room:FindFirstChild("CampfireDiorama") else nil
	local hearth = if camp then camp:FindFirstChild("CampfireHearthSlot") :: BasePart? else nil
	local anchorFolder = if camp then camp:FindFirstChild("CampfireCard3D") else nil
	if not hearth or not anchorFolder then
		return
	end

	local part = Instance.new("Part")
	part.Name = "CampfireActiveCard3D"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CastShadow = true
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(204, 168, 122)
	part.Size = Vector3.new(1.32, 0.04, 1.02)
	part.CFrame = hearth.CFrame + Vector3.new(0, 0.038, 0)
	part.Parent = anchorFolder

	local sgui = Instance.new("SurfaceGui")
	sgui.Face = Enum.NormalId.Top
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sgui.CanvasSize = Vector2.new(236, 316)
	sgui.LightInfluence = 0.05
	sgui.Brightness = 1.15
	sgui.Parent = part

	local v = CardView.Create(sgui, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
	v.setData({
		name = card.name,
		species = card.species,
		race = card.race,
		illustrationId = card.illustrationId,
		attack = card.attack,
		health = card.currentHealth,
		cost = card.cost,
		resourceType = card.resourceType,
		sigils = card.sigils,
		isMerged = card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil,
	})

	_campfireCard3DPart = part
	_campfireCard3DRoot = v.root
	CardView.Register3DCard(part, sgui, v.root)
end

local function animateCampfireMinisJump()
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	local camp = if room then room:FindFirstChild("CampfireDiorama") else nil
	if not camp then
		return
	end

	for _, mini in camp:GetChildren() do
		if mini:IsA("Model") and string.sub(mini.Name, 1, 13) == "SurvivorMini_" then
			for _, part in mini:GetDescendants() do
				if part:IsA("BasePart") then
					local orig = part.CFrame
					local up = TweenService:Create(part, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
						CFrame = orig + Vector3.new(0, 0.42, 0),
					})
					up:Play()
					up.Completed:Connect(function()
						TweenService:Create(part, TweenInfo.new(0.2, Enum.EasingStyle.Bounce), { CFrame = orig }):Play()
					end)
				end
			end
		end
	end
end

local function sendAction(payload: { [string]: any }): ActiveEventSnapshot?
	local fn = RemoteRegistry.GetFunction("PerformEventAction")
	local res = fn:InvokeServer(payload)
	if res and res.ok and res.event then
		return res.event
	elseif res and res.reason and _resultLabel then
		_resultLabel.Text = tostring(res.reason)
	end
	return nil
end

local renderCampfireEvent: (snap: ActiveEventSnapshot) -> ()

local function setCampfireDeckPickView(picking: boolean)
	_campfirePickingMode = picking
	local ctrl = if _campfireStage then _campfireStage:FindFirstChild("CampfireControls") else nil
	local toggleBtn = if _campfireStage then _campfireStage:FindFirstChild("CampfireViewToggle") :: TextButton? else nil
	if picking then
		CameraController.SetMode("CampfireDeckPick")
		if _campfireDeckSpread then
			_campfireDeckSpread.Visible = true
		end
		if ctrl and ctrl:IsA("GuiObject") then
			ctrl.Visible = false
		end
		if toggleBtn then
			toggleBtn.Text = "[W] VER FOGUEIRA"
		end
		if _campfirePromptLabel then
			_campfirePromptLabel.Text = "Escolha uma carta do seu baralho para aquecer na fogueira  •  [W] Voltar aos Sobreviventes"
		end
	else
		CameraController.SetMode("CampfireFocus")
		if _campfireDeckSpread then
			_campfireDeckSpread.Visible = false
		end
		if ctrl and ctrl:IsA("GuiObject") then
			ctrl.Visible = true
		end
		if toggleBtn then
			toggleBtn.Text = "[S] ABRIR BARALHO"
		end
		if _campfirePromptLabel and _currentCampfireSnap then
			local snap = _currentCampfireSnap
			_campfirePromptLabel.Text = if snap.completed
				then (snap.resultMessage or "Fogueira encerrada.")
				elseif _selectedUidA
				then `FOGUEIRA — Risco de perder a carta: {snap.campfireRiskPercent or 15}% (Tentativa #{(snap.campfireAttempt or 0) + 1})`
				else "FOGUEIRA DOS SOBREVIVENTES — Pressione [S] para abrir a visão das cartas"
		end
	end
end

local function disconnectCampfireKeys()
	if _campfireInputConn then
		_campfireInputConn:Disconnect()
		_campfireInputConn = nil
	end
end

local function bindCampfireKeys()
	disconnectCampfireKeys()
	_campfireInputConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or not _gui or not _gui.Enabled or not _campfireStage or not _campfireStage.Visible then
			return
		end
		local snap = _currentCampfireSnap
		if not snap or snap.completed or (snap.campfireAttempt or 0) > 0 then
			return
		end
		if input.KeyCode == Enum.KeyCode.S then
			setCampfireDeckPickView(true)
			AudioController.PlaySFX("Hover", 1.0, 0.25)
		elseif input.KeyCode == Enum.KeyCode.W then
			setCampfireDeckPickView(false)
			AudioController.PlaySFX("Hover", 0.95, 0.25)
		end
	end)
end

renderCampfireEvent = function(snap: ActiveEventSnapshot)
	if not _panel or not _campfireStage or not _campfireDeckSpread or not _campfireDeckGrid or not _resultLabel or not _continueBtn then
		return
	end

	_currentCampfireSnap = snap
	_panel.Visible = false
	_campfireStage.Visible = true
	setCampfireDioramaVisible(true)
	bindCampfireKeys()

	for _, ch in _campfireStage:GetChildren() do
		if ch.Name == "CampfireControls" or ch.Name == "CampfireHeader" or ch.Name == "CampfireViewToggle" then
			ch:Destroy()
		end
	end
	for _, ch in _campfireDeckGrid:GetChildren() do
		if ch:IsA("TextButton") then
			ch:Destroy()
		end
	end

	local header = Instance.new("Frame")
	header.Name = "CampfireHeader"
	header.Size = UDim2.new(0.76, 0, 0, 52)
	header.Position = UDim2.new(0.5, 0, 0.025, 0)
	header.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(header, ThemeConfig.Colors.CandleAmber)
	header.Parent = _campfireStage

	local hText = Instance.new("TextLabel")
	hText.Size = UDim2.new(1, -24, 1, -8)
	hText.Position = UDim2.fromScale(0.5, 0.5)
	hText.AnchorPoint = Vector2.new(0.5, 0.5)
	hText.BackgroundTransparency = 1
	hText.Font = ThemeConfig.Fonts.Title
	hText.TextWrapped = true
	hText.TextColor3 = ThemeConfig.Colors.CandleAmber
	hText.TextScaled = true
	hText.Text = if snap.completed
		then (snap.resultMessage or "Fogueira encerrada.")
		elseif _selectedUidA
		then `FOGUEIRA — Risco de perder a carta: {snap.campfireRiskPercent or 15}% (Tentativa #{(snap.campfireAttempt or 0) + 1})`
		else "FOGUEIRA DOS SOBREVIVENTES — Pressione [S] para abrir a visão das cartas"
	hText.Parent = header
	_campfirePromptLabel = hText

	if snap.completed then
		setCampfireDeckPickView(false)
		clearCampfire3DCard()
		UIStyleUtil.CreateActionButton(_campfireStage, "VOLTAR AO MAPA", UDim2.new(0, 220, 0, 44), UDim2.new(0.5, 0, 0.84, 0), {
			onClick = function()
				AudioController.PlaySFX("Confirm", 1.0, 0.4)
				EventController.Hide()
				_onDone()
			end,
		}).Name = "CampfireControls"
		return
	end

	-- Always populate the wide tabletop deck grid so pressing [S] works even after a card is already on the hearth (before warming)
	for idx, card in snap.deck do
		local wrapper = Instance.new("TextButton")
		wrapper.Name = "DeckPickCard_" .. tostring(idx)
		wrapper.Size = UDim2.new(0, 120, 0, 166)
		wrapper.BackgroundTransparency = 1
		wrapper.Text = ""
		wrapper.AutoButtonColor = false
		wrapper.Parent = _campfireDeckGrid

		local v = CardView.Create(wrapper, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
		v.setData({
			name = card.name,
			species = card.species,
			race = card.race,
			illustrationId = card.illustrationId,
			attack = card.attack,
			health = card.currentHealth,
			cost = card.cost,
			resourceType = card.resourceType,
			sigils = card.sigils,
			isMerged = card.permanentModifiers ~= nil and table.find(card.permanentModifiers, "Merged") ~= nil,
		})

		wrapper.MouseEnter:Connect(function()
			TweenService:Create(v.root, TweenInfo.new(0.14), { Position = UDim2.new(0.5, 0, 0.5, -14) }):Play()
			AudioController.PlaySFX("Hover", 1.05 + idx * 0.03, 0.2)
		end)
		wrapper.MouseLeave:Connect(function()
			TweenService:Create(v.root, TweenInfo.new(0.14), { Position = UDim2.fromScale(0.5, 0.5) }):Play()
		end)
		wrapper.Activated:Connect(function()
			if CardView.HasHoveredSelo() or SeloJournalController.IsBlockingClick() then return end
			_selectedUidA = card.uid
			AudioController.PlaySFX("Confirm", 1.05, 0.35)
			setCampfireDeckPickView(false)
			renderCampfireEvent(snap)
		end)
	end

	local activeCard: CardInstance? = nil
	if _selectedUidA then
		for _, c in snap.deck do
			if c.uid == _selectedUidA then
				activeCard = c
				break
			end
		end
	end

	if activeCard then
		-- Return camera directly to Campfire focus (Image 2) with card placed on the 3D hearth!
		setCampfireDeckPickView(false)
		renderCardOn3DHearth(activeCard)

		local ctrl = Instance.new("Frame")
		ctrl.Name = "CampfireControls"
		ctrl.Size = UDim2.new(0.62, 0, 0, 48)
		ctrl.Position = UDim2.new(0.5, 0, 0.86, 0)
		ctrl.AnchorPoint = Vector2.new(0.5, 0.5)
		ctrl.BackgroundTransparency = 1
		ctrl.Parent = _campfireStage

		local function triggerWarm(stat: string)
			local prevCount = #snap.deck
			local nextSnap = sendAction({ action = "Warm", cardUid = activeCard.uid, stat = stat })
			if not nextSnap then
				return
			end
			if #nextSnap.deck < prevCount then
				AudioController.PlaySFX("Cancel", 0.8, 0.5)
				CameraController.Shake(0.14, 0.28)
				animateCampfireMinisJump()
				if _campfireCard3DRoot and _campfireCard3DPart then
					TweenService:Create(_campfireCard3DPart, TweenInfo.new(0.35), {
						Color = Color3.fromRGB(10, 8, 8),
						Transparency = 1,
					}):Play()
					CardView.AnimateBurnDeath(_campfireCard3DRoot)
				end
				clearCampfire3DCard()
			else
				AudioController.PlaySFX("CardSelect", 1.15, 0.45)
				if _campfireCard3DRoot then
					CardView.AnimateGoldUpgrade(_campfireCard3DRoot)
				end
				task.wait(0.25)
			end
			renderCampfireEvent(nextSnap)
		end

		UIStyleUtil.CreateActionButton(ctrl, "+1 ATAQUE", UDim2.new(0, 150, 0, 42), UDim2.new(0.18, 0, 0.5, 0), {
			onClick = function() triggerWarm("Attack") end,
		})
		UIStyleUtil.CreateActionButton(ctrl, "+2 VIDA", UDim2.new(0, 150, 0, 42), UDim2.new(0.5, 0, 0.5, 0), {
			onClick = function() triggerWarm("Health") end,
		})
		if (snap.campfireAttempt or 0) > 0 then
			UIStyleUtil.CreateActionButton(ctrl, "RECOLHER", UDim2.new(0, 150, 0, 42), UDim2.new(0.82, 0, 0.5, 0), {
				onClick = function()
					local nextSnap = sendAction({ action = "Stop" })
					if nextSnap then renderCampfireEvent(nextSnap) end
				end,
			})
		elseif (snap.campfireAttempt or 0) == 0 then
			UIStyleUtil.CreateActionButton(ctrl, "[S] TROCAR", UDim2.new(0, 140, 0, 42), UDim2.new(0.82, 0, 0.5, 0), {
				onClick = function()
					_selectedUidA = nil
					clearCampfire3DCard()
					setCampfireDeckPickView(true)
					renderCampfireEvent(snap)
				end,
			})
		end
		return
	end

	-- No card chosen yet: allow toggling between CampfireFocus (Image 2) and CampfireDeckPick (Image 3) via S / W!
	clearCampfire3DCard()
	local toggleBtn = UIStyleUtil.CreateActionButton(
		_campfireStage,
		if _campfirePickingMode then "[W] VER FOGUEIRA" else "[S] ABRIR BARALHO",
		UDim2.new(0, 220, 0, 42),
		UDim2.new(0.5, 0, 0.91, 0),
		{
			onClick = function()
				setCampfireDeckPickView(not _campfirePickingMode)
				renderCampfireEvent(snap)
			end,
		}
	)
	toggleBtn.Name = "CampfireViewToggle"

	if not _campfirePickingMode then
		CameraController.SetMode("CampfireFocus")
		_campfireDeckSpread.Visible = false
	else
		CameraController.SetMode("CampfireDeckPick")
		_campfireDeckSpread.Visible = true
	end
end

local function renderEvent(snap: ActiveEventSnapshot)
	if snap.kind == "Campfire" then
		Shop3DView.Cleanup()
		Altar3DView.Cleanup()
		Banquet3DView.Cleanup()
		Moss3DView.Cleanup()
		Merge3DView.Cleanup()
		NegativeSigilView.Cleanup()
		Shred3DView.Cleanup()
		StatLoss3DView.Cleanup()
		WaterMirror3DView.Cleanup()
		GreedChest3DView.Cleanup()
		MinerToll3DView.Cleanup()
		PickThreeCardsView.Cleanup()
		CostCardChoiceView.Cleanup()
		MagicCave3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		if _dioramaStage then _dioramaStage.Visible = false end
		renderCampfireEvent(snap)
		return
	end

	disconnectCampfireKeys()
	setCampfireDioramaVisible(false)
	clearCampfire3DCard()
	if _campfireStage then _campfireStage.Visible = false end

	if snap.kind == "Shop" and _dioramaStage and _panel then
		Altar3DView.Cleanup()
		Banquet3DView.Cleanup()
		Moss3DView.Cleanup()
		Merge3DView.Cleanup()
		NegativeSigilView.Cleanup()
		Shred3DView.Cleanup()
		StatLoss3DView.Cleanup()
		WaterMirror3DView.Cleanup()
		GreedChest3DView.Cleanup()
		MinerToll3DView.Cleanup()
		PickThreeCardsView.Cleanup()
		CostCardChoiceView.Cleanup()
		MagicCave3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		Shop3DView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	if snap.kind == "SacrificeSigil" and _dioramaStage and _panel then
		Shop3DView.Cleanup()
		Banquet3DView.Cleanup()
		Moss3DView.Cleanup()
		Merge3DView.Cleanup()
		NegativeSigilView.Cleanup()
		Shred3DView.Cleanup()
		StatLoss3DView.Cleanup()
		WaterMirror3DView.Cleanup()
		GreedChest3DView.Cleanup()
		MinerToll3DView.Cleanup()
		PickThreeCardsView.Cleanup()
		CostCardChoiceView.Cleanup()
		MagicCave3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		Altar3DView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	if snap.kind == "Merge" and _dioramaStage and _panel then
		Shop3DView.Cleanup()
		Altar3DView.Cleanup()
		Banquet3DView.Cleanup()
		Moss3DView.Cleanup()
		NegativeSigilView.Cleanup()
		Shred3DView.Cleanup()
		StatLoss3DView.Cleanup()
		WaterMirror3DView.Cleanup()
		GreedChest3DView.Cleanup()
		MinerToll3DView.Cleanup()
		PickThreeCardsView.Cleanup()
		CostCardChoiceView.Cleanup()
		MagicCave3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		Merge3DView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	if snap.kind == "BanquetTable" and _dioramaStage and _panel then
		Shop3DView.Cleanup()
		Altar3DView.Cleanup()
		Moss3DView.Cleanup()
		Merge3DView.Cleanup()
		NegativeSigilView.Cleanup()
		Shred3DView.Cleanup()
		StatLoss3DView.Cleanup()
		WaterMirror3DView.Cleanup()
		GreedChest3DView.Cleanup()
		MinerToll3DView.Cleanup()
		PickThreeCardsView.Cleanup()
		CostCardChoiceView.Cleanup()
		MagicCave3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		Banquet3DView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	if snap.kind == "MossBank" and _dioramaStage and _panel then
		Shop3DView.Cleanup()
		Altar3DView.Cleanup()
		Banquet3DView.Cleanup()
		Merge3DView.Cleanup()
		NegativeSigilView.Cleanup()
		Shred3DView.Cleanup()
		StatLoss3DView.Cleanup()
		WaterMirror3DView.Cleanup()
		GreedChest3DView.Cleanup()
		MinerToll3DView.Cleanup()
		PickThreeCardsView.Cleanup()
		CostCardChoiceView.Cleanup()
		MagicCave3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		Moss3DView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	if snap.kind == "Shred" and _dioramaStage and _panel then
		Shop3DView.Cleanup()
		Altar3DView.Cleanup()
		Banquet3DView.Cleanup()
		Moss3DView.Cleanup()
		Merge3DView.Cleanup()
		NegativeSigilView.Cleanup()
		StatLoss3DView.Cleanup()
		WaterMirror3DView.Cleanup()
		GreedChest3DView.Cleanup()
		MinerToll3DView.Cleanup()
		PickThreeCardsView.Cleanup()
		CostCardChoiceView.Cleanup()
		MagicCave3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		Shred3DView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	if snap.kind == "NegativeSigil" and _dioramaStage and _panel then
		Shop3DView.Cleanup()
		Altar3DView.Cleanup()
		Banquet3DView.Cleanup()
		Moss3DView.Cleanup()
		Merge3DView.Cleanup()
		Shred3DView.Cleanup()
		StatLoss3DView.Cleanup()
		WaterMirror3DView.Cleanup()
		GreedChest3DView.Cleanup()
		MinerToll3DView.Cleanup()
		PickThreeCardsView.Cleanup()
		CostCardChoiceView.Cleanup()
		MagicCave3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		NegativeSigilView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	if snap.kind == "StatLoss" and _dioramaStage and _panel then
		Shop3DView.Cleanup()
		Altar3DView.Cleanup()
		Banquet3DView.Cleanup()
		Moss3DView.Cleanup()
		Merge3DView.Cleanup()
		Shred3DView.Cleanup()
		NegativeSigilView.Cleanup()
		WaterMirror3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		StatLoss3DView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	if snap.kind == "WaterMirror" and _dioramaStage and _panel then
		Shop3DView.Cleanup()
		Altar3DView.Cleanup()
		Banquet3DView.Cleanup()
		Moss3DView.Cleanup()
		Merge3DView.Cleanup()
		Shred3DView.Cleanup()
		NegativeSigilView.Cleanup()
		StatLoss3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		WaterMirror3DView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	if snap.kind == "GreedChest" and _dioramaStage and _panel then
		Shop3DView.Cleanup()
		Altar3DView.Cleanup()
		Banquet3DView.Cleanup()
		Moss3DView.Cleanup()
		Merge3DView.Cleanup()
		NegativeSigilView.Cleanup()
		Shred3DView.Cleanup()
		StatLoss3DView.Cleanup()
		WaterMirror3DView.Cleanup()
		MinerToll3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		GreedChest3DView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	if snap.kind == "MinerToll" and _dioramaStage and _panel then
		Shop3DView.Cleanup()
		Altar3DView.Cleanup()
		Banquet3DView.Cleanup()
		Moss3DView.Cleanup()
		Merge3DView.Cleanup()
		NegativeSigilView.Cleanup()
		Shred3DView.Cleanup()
		StatLoss3DView.Cleanup()
		WaterMirror3DView.Cleanup()
		GreedChest3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		MinerToll3DView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	if snap.kind == "PickThreeCards" and _dioramaStage and _panel then
		Shop3DView.Cleanup()
		Altar3DView.Cleanup()
		Banquet3DView.Cleanup()
		Moss3DView.Cleanup()
		Merge3DView.Cleanup()
		NegativeSigilView.Cleanup()
		Shred3DView.Cleanup()
		StatLoss3DView.Cleanup()
		WaterMirror3DView.Cleanup()
		GreedChest3DView.Cleanup()
		MinerToll3DView.Cleanup()
		CostCardChoiceView.Cleanup()
		MagicCave3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		PickThreeCardsView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	if snap.kind == "CostCardChoice" and _dioramaStage and _panel then
		Shop3DView.Cleanup()
		Altar3DView.Cleanup()
		Banquet3DView.Cleanup()
		Moss3DView.Cleanup()
		Merge3DView.Cleanup()
		NegativeSigilView.Cleanup()
		Shred3DView.Cleanup()
		StatLoss3DView.Cleanup()
		WaterMirror3DView.Cleanup()
		GreedChest3DView.Cleanup()
		MinerToll3DView.Cleanup()
		PickThreeCardsView.Cleanup()
		MagicCave3DView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		CostCardChoiceView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	if snap.kind == "MagicCave" and _dioramaStage and _panel then
		Shop3DView.Cleanup()
		Altar3DView.Cleanup()
		Banquet3DView.Cleanup()
		Moss3DView.Cleanup()
		Merge3DView.Cleanup()
		NegativeSigilView.Cleanup()
		Shred3DView.Cleanup()
		StatLoss3DView.Cleanup()
		WaterMirror3DView.Cleanup()
		GreedChest3DView.Cleanup()
		MinerToll3DView.Cleanup()
		PickThreeCardsView.Cleanup()
		CostCardChoiceView.Cleanup()
		DesertSceneryController.SetActive(false)
		SlothSceneryController.SetActive(false)
		_panel.Visible = false
		setCombatPropsHiddenForCampfire(true)
		MagicCave3DView.Render(_dioramaStage, snap, sendAction, function()
			EventController.Hide()
			_onDone()
		end)
		return
	end

	Shop3DView.Cleanup()
	Altar3DView.Cleanup()
	Banquet3DView.Cleanup()
	Moss3DView.Cleanup()
	Merge3DView.Cleanup()
	NegativeSigilView.Cleanup()
	Shred3DView.Cleanup()
	StatLoss3DView.Cleanup()
	WaterMirror3DView.Cleanup()
	GreedChest3DView.Cleanup()
	MinerToll3DView.Cleanup()
	PickThreeCardsView.Cleanup()
	CostCardChoiceView.Cleanup()
	MagicCave3DView.Cleanup()
	if _dioramaStage then _dioramaStage.Visible = false end
	setCombatPropsHiddenForCampfire(false)
	if _panel then _panel.Visible = true end

	if not _titleLabel or not _descLabel or not _goldLabel or not _contentFrame or not _resultLabel or not _continueBtn then
		return
	end

	_titleLabel.Text = snap.title
	_descLabel.Text = snap.description
	_goldLabel.Text = `🪙 Ouro: {snap.gold}`
	_resultLabel.Text = snap.resultMessage or ""
	_continueBtn.Visible = snap.completed

	_contentFrame:ClearAllChildren()

	if snap.completed then
		return
	end

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = _contentFrame

	if snap.kind == "Shop" and snap.shopOffers then
		for _, offer in snap.shopOffers do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, 0, 0, 42)
			row.BackgroundColor3 = ThemeConfig.Colors.DarkWood
			row.BorderSizePixel = 0
			row.Parent = _contentFrame

			local sigText = if #offer.card.sigils > 0 then ` [{table.concat(offer.card.sigils, ",")}]` else ""
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(0.68, 0, 1, 0)
			lbl.Position = UDim2.new(0.02, 0, 0, 0)
			lbl.BackgroundTransparency = 1
			lbl.Font = ThemeConfig.Fonts.Body
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = ThemeConfig.Colors.BoneWhite
			lbl.TextScaled = true
			lbl.Text = `{offer.card.name} (⚔{offer.card.attack} ♥{offer.card.maxHealth}){sigText}`
			lbl.Parent = row

			local btnText = if offer.purchased then "COMPRADO" else `COMPRAR ({offer.price}🪙)`
			UIStyleUtil.CreateActionButton(row, btnText, UDim2.new(0, 148, 0, 32), UDim2.new(0.86, 0, 0.5, 0), {
				onClick = function()
					if offer.purchased then return end
					AudioController.PlaySFX("Confirm", 1.05, 0.35)
					local nextSnap = sendAction({ action = "Buy", offerId = offer.offerId })
					if nextSnap then renderEvent(nextSnap) end
				end,
			})
		end
		UIStyleUtil.CreateActionButton(_contentFrame, "SAIR DA LOJA", UDim2.new(0, 200, 0, 38), UDim2.fromScale(0.5, 0.5), {
			onClick = function()
				local nextSnap = sendAction({ action = "Leave" })
				if nextSnap then renderEvent(nextSnap) end
			end,
		})
	elseif snap.kind == "MinerAuction" then
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, 0, 180)
		row.BackgroundTransparency = 1
		row.Parent = _contentFrame
		for slot = 1, 3 do
			UIStyleUtil.CreateActionButton(row, `CARTA VIRADA #{slot}`, UDim2.new(0.28, 0, 0, 150), UDim2.new(0.18 + (slot - 1) * 0.32, 0, 0.5, 0), {
				onClick = function()
					local nextSnap = sendAction({ action = "PickHidden", slot = slot })
					if nextSnap then renderEvent(nextSnap) end
				end,
			})
		end
	elseif snap.kind == "MossBank" then
		UIStyleUtil.CreateActionButton(_contentFrame, "DESCANSAR NO MUSGO (+1 VIDA & +5 OURO)", UDim2.new(0, 360, 0, 44), UDim2.fromScale(0.5, 0.5), {
			onClick = function()
				local nextSnap = sendAction({ action = "Rest" })
				if nextSnap then renderEvent(nextSnap) end
			end,
		})
	elseif snap.kind == "SacrificeSigil" or snap.kind == "Merge" or snap.kind == "BanquetTable" or snap.kind == "VineGreenhouse" or snap.kind == "JudgmentAltar" then
		local hint = Instance.new("TextLabel")
		hint.Size = UDim2.new(1, 0, 0, 26)
		hint.BackgroundTransparency = 1
		hint.Font = ThemeConfig.Fonts.Mono
		hint.TextColor3 = ThemeConfig.Colors.CandleAmber
		hint.TextScaled = true
		hint.Text = if not _selectedUidA then "1) Escolha a primeira carta:" else "2) Escolha a segunda carta:"
		hint.Parent = _contentFrame

		for _, card in snap.deck do
			local sigText = if #card.sigils > 0 then ` [{table.concat(card.sigils, ",")}]` else ""
			local label = `{card.name} ({card.species}) ⚔{card.attack} ♥{card.maxHealth}{sigText}`
			UIStyleUtil.CreateActionButton(_contentFrame, label, UDim2.new(1, 0, 0, 36), UDim2.fromScale(0.5, 0.5), {
				onClick = function()
					if not _selectedUidA then
						_selectedUidA = card.uid
						AudioController.PlaySFX("Hover", 1.1, 0.3)
						renderEvent(snap)
					else
						_selectedUidB = card.uid
						local payload: { [string]: any }
						if snap.kind == "SacrificeSigil" then
							payload = { action = "Transfer", donorUid = _selectedUidA, targetUid = _selectedUidB }
						elseif snap.kind == "Merge" then
							payload = { action = "MergeCards", uidA = _selectedUidA, uidB = _selectedUidB }
						elseif snap.kind == "BanquetTable" then
							payload = { action = "Devour", eaterUid = _selectedUidA, foodUid = _selectedUidB }
						elseif snap.kind == "VineGreenhouse" then
							payload = { action = "Entwine", uidA = _selectedUidA, uidB = _selectedUidB }
						else
							payload = { action = "Judge", donorUid = _selectedUidA, nobleUid = _selectedUidB }
						end
						_selectedUidA = nil
						_selectedUidB = nil
						local nextSnap = sendAction(payload)
						if nextSnap then renderEvent(nextSnap) end
					end
				end,
			})
		end
	elseif snap.kind == "WaterMirror" or snap.kind == "EmberForge" then
		for _, card in snap.deck do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, 0, 0, 38)
			row.BackgroundColor3 = ThemeConfig.Colors.DarkWood
			row.BorderSizePixel = 0
			row.Parent = _contentFrame

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(0.54, 0, 1, 0)
			lbl.Position = UDim2.new(0.02, 0, 0, 0)
			lbl.BackgroundTransparency = 1
			lbl.Font = ThemeConfig.Fonts.Body
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = ThemeConfig.Colors.BoneWhite
			lbl.TextScaled = true
			lbl.Text = `{card.name} (⚔{card.attack} ♥{card.maxHealth})`
			lbl.Parent = row

			if snap.kind == "WaterMirror" then
				UIStyleUtil.CreateActionButton(row, "COPIAR", UDim2.new(0, 130, 0, 30), UDim2.new(0.84, 0, 0.5, 0), {
					onClick = function()
						local nextSnap = sendAction({ action = "MirrorCard", cardUid = card.uid })
						if nextSnap then renderEvent(nextSnap) end
					end,
				})
			elseif snap.kind == "EmberForge" then
				UIStyleUtil.CreateActionButton(row, "FORJAR (+2 ATQ)", UDim2.new(0, 150, 0, 30), UDim2.new(0.84, 0, 0.5, 0), {
					onClick = function()
						local nextSnap = sendAction({ action = "Forge", cardUid = card.uid })
						if nextSnap then renderEvent(nextSnap) end
					end,
				})
			else
				UIStyleUtil.CreateActionButton(row, "-1 ATQ", UDim2.new(0, 90, 0, 30), UDim2.new(0.68, 0, 0.5, 0), {
					onClick = function()
						local nextSnap = sendAction({ action = "ApplyLoss", cardUid = card.uid, stat = "Attack" })
						if nextSnap then renderEvent(nextSnap) end
					end,
				})
				UIStyleUtil.CreateActionButton(row, "-1 VIDA", UDim2.new(0, 90, 0, 30), UDim2.new(0.88, 0, 0.5, 0), {
					onClick = function()
						local nextSnap = sendAction({ action = "ApplyLoss", cardUid = card.uid, stat = "Health" })
						if nextSnap then renderEvent(nextSnap) end
					end,
				})
			end
		end
	else
		local act = if snap.kind == "Shred" then "AcceptShred" else "AcceptCurse"
		UIStyleUtil.CreateActionButton(_contentFrame, "ACEITAR DESTINO", UDim2.new(0, 240, 0, 44), UDim2.fromScale(0.5, 0.5), {
			onClick = function()
				AudioController.PlaySFX("Cancel", 0.9, 0.4)
				local nextSnap = sendAction({ action = act })
				if nextSnap then renderEvent(nextSnap) end
			end,
		})
	end
end

function EventController.Init(callbacks: { onDone: () -> () })
	_onDone = callbacks.onDone

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensEventGui", 13, false)
	gui.Enabled = false

	local panel = Instance.new("Frame")
	panel.Size = UDim2.new(0.76, 0, 0.78, 0)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	UIStyleUtil.StyleParchmentPanel(panel, ThemeConfig.Colors.CandleAmber)
	panel.Parent = gui
	_panel = panel

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.68, 0, 0, 38)
	title.Position = UDim2.new(0.04, 0, 0.04, 0)
	title.BackgroundTransparency = 1
	title.Font = ThemeConfig.Fonts.Title
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = ThemeConfig.Colors.CandleAmber
	title.TextScaled = true
	title.Parent = panel
	_titleLabel = title

	local gold = Instance.new("TextLabel")
	gold.Size = UDim2.new(0.24, 0, 0, 34)
	gold.Position = UDim2.new(0.96, 0, 0.04, 0)
	gold.AnchorPoint = Vector2.new(1, 0)
	gold.BackgroundTransparency = 1
	gold.Font = ThemeConfig.Fonts.Mono
	gold.TextXAlignment = Enum.TextXAlignment.Right
	gold.TextColor3 = ThemeConfig.Colors.BoneWhite
	gold.TextScaled = true
	gold.Parent = panel
	_goldLabel = gold

	local desc = Instance.new("TextLabel")
	desc.Size = UDim2.new(0.92, 0, 0, 44)
	desc.Position = UDim2.new(0.5, 0, 0.13, 0)
	desc.AnchorPoint = Vector2.new(0.5, 0)
	desc.BackgroundTransparency = 1
	desc.Font = ThemeConfig.Fonts.Body
	desc.TextWrapped = true
	desc.TextColor3 = ThemeConfig.Colors.AgedPaper
	desc.TextScaled = true
	desc.Parent = panel
	_descLabel = desc

	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(0.92, 0, 0.56, 0)
	scroll.Position = UDim2.new(0.5, 0, 0.53, 0)
	scroll.AnchorPoint = Vector2.new(0.5, 0.5)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.Parent = panel
	_contentFrame = scroll :: any

	local resLbl = Instance.new("TextLabel")
	resLbl.Size = UDim2.new(0.9, 0, 0, 30)
	resLbl.Position = UDim2.new(0.5, 0, 0.84, 0)
	resLbl.AnchorPoint = Vector2.new(0.5, 0)
	resLbl.BackgroundTransparency = 1
	resLbl.Font = ThemeConfig.Fonts.Mono
	resLbl.TextColor3 = ThemeConfig.Colors.CandleAmber
	resLbl.TextScaled = true
	resLbl.Parent = panel
	_resultLabel = resLbl

	_continueBtn = UIStyleUtil.CreateActionButton(panel, "VOLTAR AO MAPA", UDim2.new(0, 220, 0, 40), UDim2.new(0.5, 0, 0.93, 0), {
		onClick = function()
			AudioController.PlaySFX("Confirm", 1.0, 0.4)
			EventController.Hide()
			_onDone()
		end,
	})

	-- Transparent overlay for 3D Campfire diorama on the wooden table
	local campStage = Instance.new("Frame")
	campStage.Name = "CampfireStage"
	campStage.Size = UDim2.fromScale(1, 1)
	campStage.BackgroundTransparency = 1
	campStage.Visible = false
	campStage.Parent = gui
	_campfireStage = campStage

	local dioramaStage = Instance.new("Frame")
	dioramaStage.Name = "EventDioramaStage"
	dioramaStage.Size = UDim2.fromScale(1, 1)
	dioramaStage.BackgroundTransparency = 1
	dioramaStage.Visible = false
	dioramaStage.Parent = gui
	_dioramaStage = dioramaStage

	-- Wide open tabletop card grid spread matching Image 3 (revealed when pressing S!)
	local deckSpread = Instance.new("Frame")
	deckSpread.Name = "CampfireDeckSpread"
	deckSpread.Size = UDim2.new(0.88, 0, 0.56, 0)
	deckSpread.Position = UDim2.new(0.5, 0, 0.56, 0)
	deckSpread.AnchorPoint = Vector2.new(0.5, 0.5)
	deckSpread.BackgroundColor3 = ThemeConfig.Colors.DarkWood
	deckSpread.BackgroundTransparency = 0.25
	deckSpread.BorderSizePixel = 0
	deckSpread.Visible = false
	deckSpread.Parent = campStage
	Instance.new("UICorner", deckSpread).CornerRadius = UDim.new(0, 6)
	local spreadStroke = Instance.new("UIStroke")
	spreadStroke.Color = ThemeConfig.Colors.CandleAmber
	spreadStroke.Thickness = 2
	spreadStroke.Transparency = 0.35
	spreadStroke.Parent = deckSpread
	_campfireDeckSpread = deckSpread

	local deckGrid = Instance.new("ScrollingFrame")
	deckGrid.Name = "CampfireDeckGrid"
	deckGrid.Size = UDim2.new(1, -24, 1, -20)
	deckGrid.Position = UDim2.fromScale(0.5, 0.5)
	deckGrid.AnchorPoint = Vector2.new(0.5, 0.5)
	deckGrid.BackgroundTransparency = 1
	deckGrid.BorderSizePixel = 0
	deckGrid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	deckGrid.CanvasSize = UDim2.new(0, 0, 0, 0)
	deckGrid.Parent = deckSpread
	_campfireDeckGrid = deckGrid :: any

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0, 120, 0, 166)
	gridLayout.CellPadding = UDim2.new(0, 8, 0, 10)
	gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	gridLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	gridLayout.Parent = deckGrid

	gui.Parent = playerGui
	_gui = gui
end

function EventController.Show(snap: ActiveEventSnapshot)
	if not _gui then
		return
	end
	_selectedUidA = nil
	_selectedUidB = nil
	_campfirePickingMode = false
	Altar3DView.ResetSelections()
	Banquet3DView.ResetSelections()
	Moss3DView.ResetState()
	Merge3DView.ResetSelections()
	Shred3DView.ResetState()
	StatLoss3DView.ResetState()
	WaterMirror3DView.ResetState()
	_gui.Enabled = true
	renderEvent(snap)
end

function EventController.Hide()
	disconnectCampfireKeys()
	clearCampfire3DCard()
	Shop3DView.Cleanup()
	Altar3DView.Cleanup()
	Banquet3DView.Cleanup()
	Moss3DView.Cleanup()
	Merge3DView.Cleanup()
	NegativeSigilView.Cleanup()
	Shred3DView.Cleanup()
	StatLoss3DView.Cleanup()
	WaterMirror3DView.Cleanup()
	GreedChest3DView.Cleanup()
	MinerToll3DView.Cleanup()
	PickThreeCardsView.Cleanup()
	CostCardChoiceView.Cleanup()
	MagicCave3DView.Cleanup()
	setCampfireDioramaVisible(false)
	setCombatPropsHiddenForCampfire(false)
	CameraController.SetMode("TableCombat")
	_campfirePickingMode = false
	_currentCampfireSnap = nil
	if _dioramaStage then _dioramaStage.Visible = false end
	if _gui then
		_gui.Enabled = false
	end
end

return EventController
