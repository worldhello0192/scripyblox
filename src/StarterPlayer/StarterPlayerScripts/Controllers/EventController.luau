--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)

type ActiveEventSnapshot = GameTypes.ActiveEventSnapshot

local EventController = {}

local _gui: ScreenGui? = nil
local _titleLabel: TextLabel? = nil
local _descLabel: TextLabel? = nil
local _goldLabel: TextLabel? = nil
local _contentFrame: Frame? = nil
local _resultLabel: TextLabel? = nil
local _continueBtn: TextButton? = nil
local _selectedUidA: string? = nil
local _selectedUidB: string? = nil
local _onDone: () -> ()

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

local function renderEvent(snap: ActiveEventSnapshot)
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

	if snap.kind == "Campfire" then
		local riskText = Instance.new("TextLabel")
		riskText.Size = UDim2.new(1, 0, 0, 28)
		riskText.BackgroundTransparency = 1
		riskText.Font = ThemeConfig.Fonts.Mono
		riskText.TextColor3 = ThemeConfig.Colors.CandleAmber
		riskText.TextScaled = true
		riskText.Text = `Tentativa #{(snap.campfireAttempt or 0) + 1} — Risco de perder a carta: {snap.campfireRiskPercent or 15}%`
		riskText.Parent = _contentFrame

		for _, card in snap.deck do
			if _selectedUidA == nil or _selectedUidA == card.uid then
				local row = Instance.new("Frame")
				row.Size = UDim2.new(1, 0, 0, 40)
				row.BackgroundColor3 = ThemeConfig.Colors.DarkWood
				row.BorderSizePixel = 0
				row.Parent = _contentFrame

				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.new(0.45, 0, 1, 0)
				lbl.Position = UDim2.new(0.02, 0, 0, 0)
				lbl.BackgroundTransparency = 1
				lbl.Font = ThemeConfig.Fonts.Body
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextColor3 = ThemeConfig.Colors.BoneWhite
				lbl.TextScaled = true
				lbl.Text = `{card.name} (⚔{card.attack} ♥{card.maxHealth})`
				lbl.Parent = row

				UIStyleUtil.CreateActionButton(row, "+1 ATQ", UDim2.new(0, 96, 0, 32), UDim2.new(0.62, 0, 0.5, 0), {
					onClick = function()
						_selectedUidA = card.uid
						AudioController.PlaySFX("Confirm", 1.0, 0.35)
						local nextSnap = sendAction({ action = "Warm", cardUid = card.uid, stat = "Attack" })
						if nextSnap then renderEvent(nextSnap) end
					end,
				})

				UIStyleUtil.CreateActionButton(row, "+2 VIDA", UDim2.new(0, 96, 0, 32), UDim2.new(0.84, 0, 0.5, 0), {
					onClick = function()
						_selectedUidA = card.uid
						AudioController.PlaySFX("Confirm", 1.0, 0.35)
						local nextSnap = sendAction({ action = "Warm", cardUid = card.uid, stat = "Health" })
						if nextSnap then renderEvent(nextSnap) end
					end,
				})
			end
		end

		if (snap.campfireAttempt or 0) > 0 then
			UIStyleUtil.CreateActionButton(_contentFrame, "PARAR E RECOLHER CARTA", UDim2.new(0, 260, 0, 38), UDim2.fromScale(0.5, 0.5), {
				onClick = function()
					AudioController.PlaySFX("Cancel", 1.0, 0.35)
					local nextSnap = sendAction({ action = "Stop" })
					if nextSnap then renderEvent(nextSnap) end
				end,
			})
		end
	elseif snap.kind == "Shop" and snap.shopOffers then
		for _, offer in snap.shopOffers do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, 0, 0, 40)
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
	elseif snap.kind == "SacrificeSigil" or snap.kind == "Merge" then
		local hint = Instance.new("TextLabel")
		hint.Size = UDim2.new(1, 0, 0, 26)
		hint.BackgroundTransparency = 1
		hint.Font = ThemeConfig.Fonts.Mono
		hint.TextColor3 = ThemeConfig.Colors.CandleAmber
		hint.TextScaled = true
		hint.Text = if snap.kind == "SacrificeSigil"
			then (if not _selectedUidA then "1) Escolha a carta com sigilos para SACRIFICAR:" else "2) Escolha a carta que RECEBERÁ os sigilos:")
			else (if not _selectedUidA then "1) Escolha a 1ª carta da espécie:" else "2) Escolha a 2ª carta da MESMA espécie para fundir:")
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
						local payload = if snap.kind == "SacrificeSigil"
							then { action = "Transfer", donorUid = _selectedUidA, targetUid = _selectedUidB }
							else { action = "MergeCards", uidA = _selectedUidA, uidB = _selectedUidB }
						_selectedUidA = nil
						_selectedUidB = nil
						local nextSnap = sendAction(payload)
						if nextSnap then renderEvent(nextSnap) end
					end
				end,
			})
		end
	elseif snap.kind == "Trophy" or snap.kind == "StatLoss" then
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

			if snap.kind == "Trophy" then
				UIStyleUtil.CreateActionButton(row, "ENTREGAR", UDim2.new(0, 130, 0, 30), UDim2.new(0.84, 0, 0.5, 0), {
					onClick = function()
						local nextSnap = sendAction({ action = "GiveTrophy", cardUid = card.uid })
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
		-- Shred / NegativeSigil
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
	panel.Size = UDim2.new(0.78, 0, 0.82, 0)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	UIStyleUtil.StyleParchmentPanel(panel, ThemeConfig.Colors.CandleAmber)
	panel.Parent = gui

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

	gui.Parent = playerGui
	_gui = gui
end

function EventController.Show(snap: ActiveEventSnapshot)
	if not _gui then
		return
	end
	_selectedUidA = nil
	_selectedUidB = nil
	renderEvent(snap)
	_gui.Enabled = true
end

function EventController.Hide()
	if _gui then
		_gui.Enabled = false
	end
end

return EventController
