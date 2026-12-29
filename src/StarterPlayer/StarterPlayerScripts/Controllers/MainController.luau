--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local DifficultyController = require(script.Parent.DifficultyController)
local MenuController = require(script.Parent.MenuController)
local SettingsController = require(script.Parent.SettingsController)
local UIStyleUtil = require(script.Parent.UIStyleUtil)
local VFXController = require(script.Parent.VFXController)

type DifficultyId = GameTypes.DifficultyId
type PlayerSettings = GameTypes.PlayerSettings

local MainController = {}

local _transitionGui: ScreenGui? = nil
local _transitionLabel: TextLabel? = nil

local function buildDeckStagePlaceholder()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = UIStyleUtil.CreateScreenGui("DarkOmensDeckPlaceholderGui", 14, false)
	gui.Enabled = false

	local panel = Instance.new("Frame")
	panel.Size = UDim2.new(0.56, 0, 0.36, 0)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	UIStyleUtil.StyleParchmentPanel(panel, ThemeConfig.Colors.CandleAmber)
	panel.Parent = gui

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -40, 0.55, 0)
	label.Position = UDim2.new(0.5, 0, 0.14, 0)
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.BackgroundTransparency = 1
	label.Font = ThemeConfig.Fonts.Title
	label.TextWrapped = true
	label.TextColor3 = ThemeConfig.Colors.BoneWhite
	label.TextScaled = true
	label.Text = "Presságio aceito."
	label.Parent = panel

	UIStyleUtil.CreateActionButton(
		panel,
		"VOLTAR AO MENU",
		UDim2.new(0, 220, 0, 44),
		UDim2.new(0.5, 0, 0.8, 0),
		{
			onHover = function()
				AudioController.PlaySFX("Hover", 1.0, 0.25)
			end,
			onClick = function()
				AudioController.PlaySFX("Cancel", 1.0, 0.4)
				gui.Enabled = false
				MenuController.Show()
			end,
		}
	)

	gui.Parent = playerGui
	_transitionGui = gui
	_transitionLabel = label
end

function MainController.Start()
	-- Keep mobile orientation landscape and hide default backpack clutter
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	if playerGui:IsA("PlayerGui") then
		playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
	end
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	end)

	AudioController.Init()
	VFXController.Start()
	CameraController.Start()

	local getProfileFn = RemoteRegistry.GetFunction("GetProfile")
	local updateSettingsFn = RemoteRegistry.GetFunction("UpdateSettings")
	local selectDifficultyFn = RemoteRegistry.GetFunction("SelectDifficulty")

	local profile = getProfileFn:InvokeServer()
	local settings: PlayerSettings = if profile and profile.settings
		then profile.settings
		else {
			masterVolume = 0.85,
			musicVolume = 0.7,
			sfxVolume = 0.85,
			graphicsQuality = 2,
			cameraSensitivity = 1.0,
			extraVisualEffects = true,
		}

	local function applyAllSettings(nextSettings: PlayerSettings)
		AudioController.ApplySettings(nextSettings)
		VFXController.ApplySettings(nextSettings)
		CameraController.ApplySettings(nextSettings)
	end
	applyAllSettings(settings)

	buildDeckStagePlaceholder()

	MenuController.Init({
		onPlay = function()
			MenuController.Hide()
			DifficultyController.Show()
		end,
		onSettings = function()
			MenuController.Hide()
			SettingsController.Show()
		end,
	})

	SettingsController.Init(settings, {
		onChange = function(nextSettings: PlayerSettings)
			applyAllSettings(nextSettings)
			task.spawn(function()
				local res = updateSettingsFn:InvokeServer(nextSettings)
				if res and res.ok and res.settings then
					applyAllSettings(res.settings)
				end
			end)
		end,
		onBack = function()
			SettingsController.Hide()
			MenuController.Show()
		end,
	})

	DifficultyController.Init({
		onSelect = function(difficultyId: DifficultyId)
			local res = selectDifficultyFn:InvokeServer(difficultyId)
			DifficultyController.Hide()
			if res and res.ok then
				if _transitionLabel and _transitionGui then
					_transitionLabel.Text = `Presságio: {res.tarotTitle}\nPronto para a Etapa 2: Construção do Baralho (10 Pontos).`
					_transitionGui.Enabled = true
				end
			else
				warn("[MainController] Failed to select difficulty:", res and res.reason)
				MenuController.Show()
			end
		end,
		onBack = function()
			DifficultyController.Hide()
			MenuController.Show()
		end,
	})

	MenuController.Show()
	print("[DARK OMENS] Client Stage 1 initialized.")
end

return MainController
