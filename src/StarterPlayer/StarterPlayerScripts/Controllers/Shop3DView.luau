--!strict

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local CardView = require(script.Parent.CardView)
local GamepadController = require(script.Parent.GamepadController)
local SeloJournalController = require(script.Parent.SeloJournalController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot
type ShopOffer = GameTypes.ShopOffer

type ShopCard3D = {
	part: Part,
	tagPart: Part,
	cardRoot: Frame,
	baseCFrame: CFrame,
	offer: ShopOffer,
	hovered: boolean,
}

local Shop3DView = {}

local _cards: { ShopCard3D } = {}
local _hoveredIdx: number? = nil
local _hoverConn: RBXScriptConnection? = nil
local _clickConn: RBXScriptConnection? = nil
local _buying = false
local _goldValueLabel: TextLabel? = nil
local _goldBadgeFrame: Frame? = nil
local _inspectorLabel: TextLabel? = nil
local _statusBannerLabel: TextLabel? = nil
local _shopSigilsProvider: (() -> { string })? = nil

local function getShopModel(): Model?
	local room = Workspace:FindFirstChild("DarkOmensRoom")
	local shop = if room then room:FindFirstChild("ShopTable3D") else nil
	return if shop and shop:IsA("Model") then shop else nil
end

function Shop3DView.SetDioramaVisible(visible: boolean)
	local shop = getShopModel()
	if not shop then
		return
	end
	for _, desc in shop:GetDescendants() do
		if desc:IsA("BasePart") then
			local shownTrans = desc:GetAttribute("ShownTransparency")
			local targetTrans = if type(shownTrans) == "number" then shownTrans else 0
			desc.Transparency = if visible then targetTrans else 1
		elseif desc:IsA("SurfaceGui") then
			desc.Enabled = visible
		elseif desc:IsA("PointLight") then
			desc.Enabled = visible
			desc.Brightness = if visible then 2.1 else 0
		end
	end
end

local function clearCards3D()
	for _, item in _cards do
		if item.part.Parent then item.part:Destroy() end
		if item.tagPart.Parent then item.tagPart:Destroy() end
	end
	table.clear(_cards)
	local shop = getShopModel()
	local folder = if shop then shop:FindFirstChild("ShopCards3D") else nil
	if folder then
		folder:ClearAllChildren()
	end
end

local function formatCostText(offer: ShopOffer): string
	if offer.card.resourceType == "Blood" and offer.card.cost > 0 then
		return `{offer.card.cost} Sangue`
	elseif offer.card.resourceType == "Bones" and offer.card.cost > 0 then
		return `{offer.card.cost} Ossos`
	end
	return "Grátis"
end

local function updateInspectorFor(item: ShopCard3D?, playerGold: number)
	if not _inspectorLabel then
		return
	end
	if not item then
		_inspectorLabel.Text = "Passe o mouse sobre uma carta na mesa para ver custo, ataque, vida e selos. Clique para comprar."
		_inspectorLabel.TextColor3 = ThemeConfig.Colors.AgedPaper
		return
	end
	local o = item.offer
	if o.purchased then
		_inspectorLabel.Text = `{o.card.name} — JÁ ADQUIRIDA`
		_inspectorLabel.TextColor3 = ThemeConfig.Colors.MutedAsh
		return
	end
	local sigTxt = if #o.card.sigils > 0 then table.concat(o.card.sigils, ", ") else "Sem selo"
	local affordTxt = if playerGold >= o.price then `Preço: {o.price}🪙 (Clique para comprar)` else `Preço: {o.price}🪙 (Ouro insuficiente!)`
	_inspectorLabel.Text = `{o.card.name}  •  Custo: {formatCostText(o)}  •  ⚔ {o.card.attack}  ♥ {o.card.maxHealth}  •  Selos: {sigTxt}  •  {affordTxt}`
	_inspectorLabel.TextColor3 = if playerGold >= o.price then ThemeConfig.Colors.CandleAmber else Color3.fromRGB(240, 108, 108)
end

local function raycastShopCard(screenPos: Vector2): number?
	local cam = Workspace.CurrentCamera
	if not cam or #_cards == 0 then
		return nil
	end
	local filterList: { Instance } = {}
	for _, item in _cards do
		if item.part.Parent and not item.offer.purchased then
			table.insert(filterList, item.part)
		end
	end
	if #filterList == 0 then
		return nil
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = filterList
	params.IgnoreWater = true

	local ray = cam:ViewportPointToRay(screenPos.X, screenPos.Y)
	local res = Workspace:Raycast(ray.Origin, ray.Direction * 40, params)
	if res and res.Instance then
		local idxAttr = res.Instance:GetAttribute("ShopOfferIndex")
		if type(idxAttr) == "number" then
			return idxAttr
		end
	end
	return nil
end

function Shop3DView.Cleanup()
	if _shopSigilsProvider then
		GamepadController.ClearExternalSigilsProvider(_shopSigilsProvider)
		_shopSigilsProvider = nil
	end
	if _hoverConn then
		_hoverConn:Disconnect()
		_hoverConn = nil
	end
	if _clickConn then
		_clickConn:Disconnect()
		_clickConn = nil
	end
	_hoveredIdx = nil
	_buying = false
	_goldValueLabel = nil
	_goldBadgeFrame = nil
	_inspectorLabel = nil
	_statusBannerLabel = nil
	clearCards3D()
	Shop3DView.SetDioramaVisible(false)
end

function Shop3DView.Render(
	stageContainer: Frame,
	snap: ActiveEventSnapshot,
	sendAction: (payload: { [string]: any }) -> ActiveEventSnapshot?,
	onExitDone: () -> ()
)
	Shop3DView.Cleanup()
	clearCards3D()
	stageContainer:ClearAllChildren()
	stageContainer.Visible = true
	Shop3DView.SetDioramaVisible(true)
	CameraController.SetMode("ShopTopDown")
	GamepadController.ClearFocus()

	local shop = getShopModel()
	local cardsFolder = if shop then shop:FindFirstChild("ShopCards3D") else nil

	-- Top bar: Title + Clear Stylized Gold UI Badge in top-left/top-right (aligned near the Coin Pot!)
	local topBanner = Instance.new("Frame")
	topBanner.Size = UDim2.new(0.54, 0, 0, 44)
	topBanner.Position = UDim2.new(0.5, 0, 0.02, 0)
	topBanner.AnchorPoint = Vector2.new(0.5, 0)
	UIStyleUtil.StyleParchmentPanel(topBanner, ThemeConfig.Colors.CandleAmber)
	topBanner.BackgroundTransparency = 0.16
	topBanner.Parent = stageContainer

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(0.94, 0, 0.85, 0)
	titleLbl.Position = UDim2.fromScale(0.5, 0.5)
	titleLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = ThemeConfig.Fonts.Title
	titleLbl.Text = if snap.resultMessage and snap.resultMessage ~= "" then snap.resultMessage else "VENDEDORA DE ESPÓLIOS"
	titleLbl.TextColor3 = ThemeConfig.Colors.CandleAmber
	titleLbl.TextScaled = true
	titleLbl.Parent = topBanner
	_statusBannerLabel = titleLbl

	-- Improved Gold Pouch UI right near the 3D Coin Pot on the left + legible numeric display
	local goldCard = Instance.new("Frame")
	goldCard.Name = "ShopGoldBadge"
	goldCard.Size = UDim2.new(0, 178, 0, 56)
	goldCard.Position = UDim2.new(0.03, 0, 0.16, 0)
	goldCard.BackgroundColor3 = ThemeConfig.Colors.DarkWood
	goldCard.BorderSizePixel = 0
	goldCard.Parent = stageContainer
	Instance.new("UICorner", goldCard).CornerRadius = UDim.new(0, 8)
	local gStroke = Instance.new("UIStroke")
	gStroke.Color = Color3.fromRGB(244, 198, 72)
	gStroke.Thickness = 2.2
	gStroke.Parent = goldCard
	_goldBadgeFrame = goldCard

	local gCaption = Instance.new("TextLabel")
	gCaption.Size = UDim2.new(0.88, 0, 0, 16)
	gCaption.Position = UDim2.new(0.5, 0, 0.12, 0)
	gCaption.AnchorPoint = Vector2.new(0.5, 0)
	gCaption.BackgroundTransparency = 1
	gCaption.Font = ThemeConfig.Fonts.Mono
	gCaption.Text = "POTE DE MOEDAS"
	gCaption.TextColor3 = ThemeConfig.Colors.AgedPaper
	gCaption.TextScaled = true
	gCaption.Parent = goldCard

	local gVal = Instance.new("TextLabel")
	gVal.Name = "GoldAmount"
	gVal.Size = UDim2.new(0.9, 0, 0, 28)
	gVal.Position = UDim2.new(0.5, 0, 0.44, 0)
	gVal.AnchorPoint = Vector2.new(0.5, 0)
	gVal.BackgroundTransparency = 1
	gVal.Font = ThemeConfig.Fonts.Title
	gVal.Text = `🪙 {snap.gold} OURO`
	gVal.TextColor3 = Color3.fromRGB(255, 224, 108)
	gVal.TextScaled = true
	gVal.Parent = goldCard
	_goldValueLabel = gVal

	-- Bottom inspector bar + Leave Shop button
	local botBar = Instance.new("Frame")
	botBar.Size = UDim2.new(0.76, 0, 0, 44)
	botBar.Position = UDim2.new(0.42, 0, 0.93, 0)
	botBar.AnchorPoint = Vector2.new(0.5, 0.5)
	UIStyleUtil.StyleParchmentPanel(botBar, ThemeConfig.Colors.AgedPaperDark)
	botBar.BackgroundTransparency = 0.15
	botBar.Parent = stageContainer

	local inspLbl = Instance.new("TextLabel")
	inspLbl.Size = UDim2.new(0.95, 0, 0.82, 0)
	inspLbl.Position = UDim2.fromScale(0.5, 0.5)
	inspLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	inspLbl.BackgroundTransparency = 1
	inspLbl.Font = ThemeConfig.Fonts.Body
	inspLbl.TextScaled = true
	inspLbl.Parent = botBar
	_inspectorLabel = inspLbl
	updateInspectorFor(nil, snap.gold)

	local exitBtn = UIStyleUtil.CreateActionButton(stageContainer, "SAIR DA LOJA", UDim2.new(0, 172, 0, 44), UDim2.new(0.90, 0, 0.93, 0), {
		onHover = function() AudioController.PlaySFX("Hover", 0.95, 0.25) end,
		onClick = function()
			AudioController.PlaySFX("Confirm", 1.0, 0.4)
			local nextSnap = sendAction({ action = "Leave" })
			Shop3DView.Cleanup()
			if nextSnap and nextSnap.completed then
				onExitDone()
			else
				onExitDone()
			end
		end,
	})
	exitBtn.Selectable = false

	-- Build 3D physical cards on ShopSlot_1..8
	if shop and cardsFolder and snap.shopOffers then
		for idx, offer in snap.shopOffers do
			local slot = shop:FindFirstChild(`ShopSlot_{idx}`) :: BasePart?
			if slot then
				local baseCF = (slot.CFrame + Vector3.new(0, 0.042, 0)) * CFrame.Angles(0, math.rad(-90), 0)
				local part = Instance.new("Part")
				part.Name = `ShopCard_{idx}_{offer.card.id}`
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = not offer.purchased
				part.CastShadow = true
				part.Material = Enum.Material.SmoothPlastic
				part.Color = if offer.purchased then Color3.fromRGB(32, 26, 20) else Color3.fromRGB(204, 168, 122)
				-- Oriented with -90° Y so local X maps along Z (tall card) and local Z maps along X (width)
				part.Size = Vector3.new(1.32, 0.045, 0.98)
				part.CFrame = baseCF
				part:SetAttribute("ShopOfferIndex", idx)
				part.Parent = cardsFolder

				local sgui = Instance.new("SurfaceGui")
				sgui.Face = Enum.NormalId.Top
				sgui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
				sgui.CanvasSize = Vector2.new(236, 316)
				sgui.LightInfluence = 0.05
				sgui.Brightness = 1.18
				sgui.Parent = part

				local cardView = CardView.Create(sgui, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), false)
				cardView.setData({
					name = offer.card.name,
					species = offer.card.species,
					race = offer.card.race,
					illustrationId = offer.card.illustrationId,
					attack = offer.card.attack,
					health = offer.card.maxHealth,
					cost = offer.card.cost,
					resourceType = offer.card.resourceType,
					sigils = offer.card.sigils,
				})
				if not offer.purchased then
					CardView.Register3DCard(part, sgui, cardView.root)
				end

				if offer.purchased then
					local soldBanner = Instance.new("TextLabel")
					soldBanner.Size = UDim2.fromScale(1, 0.34)
					soldBanner.Position = UDim2.fromScale(0.5, 0.5)
					soldBanner.AnchorPoint = Vector2.new(0.5, 0.5)
					soldBanner.BackgroundColor3 = Color3.fromRGB(20, 14, 12)
					soldBanner.BackgroundTransparency = 0.22
					soldBanner.Font = ThemeConfig.Fonts.Title
					soldBanner.Text = "COMPRADO"
					soldBanner.TextColor3 = ThemeConfig.Colors.MutedAsh
					soldBanner.TextScaled = true
					soldBanner.ZIndex = 12
					soldBanner.Parent = cardView.root
				end

				-- Price Tag Plaque right below each card, rotated -90° Y so text reads horizontally toward player
				local tagPart = Instance.new("Part")
				tagPart.Name = `ShopPriceTag_{idx}`
				tagPart.Anchored = true
				tagPart.CanCollide = false
				tagPart.CanQuery = false
				tagPart.Material = Enum.Material.WoodPlanks
				tagPart.Color = Color3.fromRGB(30, 22, 16)
				tagPart.Size = Vector3.new(0.32, 0.03, 0.96)
				tagPart.CFrame = (slot.CFrame + Vector3.new(0, 0.035, 0.85)) * CFrame.Angles(0, math.rad(-90), 0)
				tagPart.Parent = cardsFolder

				local tGui = Instance.new("SurfaceGui")
				tGui.Face = Enum.NormalId.Top
				tGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
				tGui.CanvasSize = Vector2.new(240, 78)
				tGui.LightInfluence = 0.05
				tGui.Brightness = 1.25
				tGui.Parent = tagPart

				local pLbl = Instance.new("TextLabel")
				pLbl.Size = UDim2.fromScale(1, 1)
				pLbl.BackgroundColor3 = Color3.fromRGB(22, 17, 13)
				pLbl.BorderSizePixel = 0
				pLbl.Font = ThemeConfig.Fonts.Title
				pLbl.Text = if offer.purchased then "VENDIDA" else `{offer.price} OURO`
				local canAfford = snap.gold >= offer.price
				pLbl.TextColor3 = if offer.purchased
					then ThemeConfig.Colors.MutedAsh
					elseif canAfford
					then Color3.fromRGB(255, 224, 108)
					else Color3.fromRGB(235, 96, 96)
				pLbl.TextStrokeTransparency = 0.25
				pLbl.TextScaled = true
				pLbl.Parent = tGui
				local tagStroke = Instance.new("UIStroke")
				tagStroke.Color = if offer.purchased
					then ThemeConfig.Colors.MutedAsh
					elseif canAfford
					then Color3.fromRGB(222, 178, 72)
					else ThemeConfig.Colors.BloodCrimson
				tagStroke.Thickness = 2
				tagStroke.Parent = pLbl

				table.insert(_cards, {
					part = part,
					tagPart = tagPart,
					cardRoot = cardView.root,
					baseCFrame = baseCF,
					offer = offer,
					hovered = false,
				})
			end
		end
	end

	local currentGold = snap.gold
	local padIdx = 1
	for idx, it in _cards do
		if not it.offer.purchased then
			padIdx = idx
			break
		end
	end

	local function applyHoverToIndex(targetIdx: number?)
		if targetIdx ~= _hoveredIdx then
			if _hoveredIdx and _cards[_hoveredIdx] then
				local prev = _cards[_hoveredIdx]
				prev.hovered = false
				if prev.part.Parent then
					TweenService:Create(prev.part, TweenInfo.new(0.14), { CFrame = prev.baseCFrame }):Play()
				end
			end
			_hoveredIdx = targetIdx
			if targetIdx and _cards[targetIdx] then
				local cur = _cards[targetIdx]
				cur.hovered = true
				if cur.part.Parent then
					TweenService:Create(cur.part, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
						CFrame = cur.baseCFrame + Vector3.new(0, 0.11, -0.04),
					}):Play()
				end
				AudioController.PlaySFX("Hover", 1.05, 0.2)
				updateInspectorFor(cur, currentGold)
			else
				updateInspectorFor(nil, currentGold)
			end
		end
	end

	local function tryBuyCardAt(hitIdx: number?)
		if not hitIdx or not _cards[hitIdx] or _buying then
			return
		end
		local item = _cards[hitIdx]
		if item.offer.purchased then
			return
		end
		if currentGold < item.offer.price then
			AudioController.PlaySFX("Cancel", 0.85, 0.35)
			if _statusBannerLabel then
				_statusBannerLabel.Text = `Ouro insuficiente para {item.offer.card.name} ({currentGold}/{item.offer.price}🪙)!`
				_statusBannerLabel.TextColor3 = ThemeConfig.Colors.BloodCrimson
			end
			if _goldBadgeFrame then
				local origPos = _goldBadgeFrame.Position
				TweenService:Create(_goldBadgeFrame, TweenInfo.new(0.06), { Position = origPos + UDim2.fromOffset(8, 0) }):Play()
				task.delay(0.07, function()
					if _goldBadgeFrame then
						TweenService:Create(_goldBadgeFrame, TweenInfo.new(0.08), { Position = origPos }):Play()
					end
				end)
			end
			return
		end

		_buying = true
		AudioController.PlaySFX("Confirm", 1.15, 0.45)
		CardView.AnimateGoldUpgrade(item.cardRoot)
		local nextSnap = sendAction({ action = "Buy", offerId = item.offer.offerId })
		_buying = false
		if nextSnap then
			Shop3DView.Render(stageContainer, nextSnap, sendAction, onExitDone)
		end
	end

	local stickCooldown = 0
	_shopSigilsProvider = function(): { string }
		if not stageContainer.Visible or _buying then
			return {}
		end
		local idx = _hoveredIdx or padIdx
		local item = _cards[idx]
		if item and item.offer and item.offer.card and item.offer.card.sigils and #item.offer.card.sigils > 0 then
			return item.offer.card.sigils
		end
		return {}
	end
	GamepadController.SetExternalSigilsProvider(_shopSigilsProvider)

	_hoverConn = RunService.RenderStepped:Connect(function()
		if not stageContainer.Visible or _buying then
			return
		end
		if GamepadController.IsGamepadActive() then
			applyHoverToIndex(padIdx)
			local now = os.clock()
			if #_cards > 0 and now >= stickCooldown then
				for _, state in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
					if state.KeyCode == Enum.KeyCode.Thumbstick1 then
						local x, y = state.Position.X, state.Position.Y
						if math.abs(x) > 0.6 or math.abs(y) > 0.6 then
							local delta = if math.abs(x) >= math.abs(y)
								then (if x < 0 then -1 else 1)
								else (if y > 0 then -4 else 4)
							padIdx = ((padIdx - 1 + delta) % #_cards) + 1
							applyHoverToIndex(padIdx)
							stickCooldown = now + 0.24
						end
						break
					end
				end
			end
			return
		end
		local pos = UserInputService:GetMouseLocation()
		local hitIdx = raycastShopCard(pos)
		applyHoverToIndex(hitIdx)
	end)

	_clickConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if not stageContainer.Visible or _buying then
			return
		end
		local kc = input.KeyCode
		if kc == Enum.KeyCode.ButtonB then
			AudioController.PlaySFX("Confirm", 1.0, 0.4)
			sendAction({ action = "Leave" })
			Shop3DView.Cleanup()
			onExitDone()
			return
		elseif kc == Enum.KeyCode.ButtonA then
			tryBuyCardAt(padIdx)
			return
		elseif #_cards > 0 and (kc == Enum.KeyCode.DPadLeft or kc == Enum.KeyCode.DPadRight or kc == Enum.KeyCode.DPadUp or kc == Enum.KeyCode.DPadDown or kc == Enum.KeyCode.ButtonL1 or kc == Enum.KeyCode.ButtonR1) then
			local delta = if kc == Enum.KeyCode.DPadLeft or kc == Enum.KeyCode.ButtonL1
				then -1
				elseif kc == Enum.KeyCode.DPadRight or kc == Enum.KeyCode.ButtonR1
				then 1
				elseif kc == Enum.KeyCode.DPadUp
				then -4
				else 4
			padIdx = ((padIdx - 1 + delta) % #_cards) + 1
			applyHoverToIndex(padIdx)
			return
		end
		if gameProcessed then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if SeloJournalController.IsBlockingClick() or CardView.HasHoveredSelo() then
			return
		end
		local pos = UserInputService:GetMouseLocation()
		local pg = game:GetService("Players").LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if pg then
			local inset = GuiService:GetGuiInset()
			for _, obj in pg:GetGuiObjectsAtPosition(pos.X - inset.X, pos.Y - inset.Y) do
				if obj:IsDescendantOf(stageContainer) and obj:IsA("GuiButton") and obj.Visible then
					return
				end
			end
		end

		local hitIdx = raycastShopCard(pos)
		tryBuyCardAt(hitIdx)
	end)
end

return Shop3DView
