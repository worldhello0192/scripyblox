--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local ThemeConfig = require(ReplicatedStorage.Shared.Configs.ThemeConfig)
local RemoteRegistry = require(ReplicatedStorage.Shared.Remotes.RemoteRegistry)
local GameTypes = require(ReplicatedStorage.Shared.Types.GameTypes)

local AudioController = require(script.Parent.AudioController)
local AdminController = require(script.Parent.AdminController)
local CameraController = require(script.Parent.CameraController)
local CombatController = require(script.Parent.CombatController)
local DeckBuilderController = require(script.Parent.DeckBuilderController)
local DialogueController = require(script.Parent.DialogueController)
local DifficultyController = require(script.Parent.DifficultyController)
local EventController = require(script.Parent.EventController)
local GamepadController = require(script.Parent.GamepadController)
local SinSelectionView = require(script.Parent.SinSelectionView)
local HandDeckController = require(script.Parent.HandDeckController)
local MapController = require(script.Parent.MapController)
local MenuController = require(script.Parent.MenuController)
local SeloJournalController = require(script.Parent.SeloJournalController)
local SettingsController = require(script.Parent.SettingsController)
local TutorialController = require(script.Parent.TutorialController)
local VFXController = require(script.Parent.VFXController)

type DifficultyId = GameTypes.DifficultyId
type PlayerSettings = GameTypes.PlayerSettings

local MainController = {}

function MainController.Start()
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
	DialogueController.Init()
	SeloJournalController.Init()
	GamepadController.Init()

	local getProfileFn = RemoteRegistry.GetFunction("GetProfile")
	local updateSettingsFn = RemoteRegistry.GetFunction("UpdateSettings")
	local selectDifficultyFn = RemoteRegistry.GetFunction("SelectDifficulty")
	local getStarterIllFn = RemoteRegistry.GetFunction("GetStarterIllustrations")
	local confirmStarterDeckFn = RemoteRegistry.GetFunction("ConfirmStarterDeck")
	local startCombatFn = RemoteRegistry.GetFunction("StartCombat")
	local initRunMapsFn = RemoteRegistry.GetFunction("InitRunMaps")
	local selectMapNodeFn = RemoteRegistry.GetFunction("SelectMapNode")
	local completeMapNodeFn = RemoteRegistry.GetFunction("CompleteMapNode")
	local reportCombatDefeatFn = RemoteRegistry.GetFunction("ReportCombatDefeat")
	local startEventFn = RemoteRegistry.GetFunction("StartEvent")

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

	MenuController.Init({
		onPlay = function()
			MenuController.Hide()
			CameraController.SetMode("TableCombat")
			DifficultyController.Show()
		end,
		onTutorial = function()
			MenuController.Hide()
			TutorialController.Start()
		end,
		onSettings = function()
			MenuController.Hide()
			SettingsController.Show()
		end,
	})

	TutorialController.Init({
		onReturnMenu = function()
			CameraController.SetMode("Seated")
			MenuController.Show()
		end,
		onStartCampaign = function()
			CameraController.SetMode("TableCombat")
			DifficultyController.Show()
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

	local function finishActiveNode()
		local res = completeMapNodeFn:InvokeServer()
		if res and res.ok and res.data then
			local st = res.data.state
			if st.runCompleted then
				MenuController.Show()
			elseif res.data.advancedMap then
				MapController.PlayMapTransition(st)
			else
				MapController.Show(st)
			end
		else
			MenuController.Show()
		end
	end

	EventController.Init({
		onDone = function()
			finishActiveNode()
		end,
	})

	MapController.Init({
		onSelectNode = function(node)
			local res = selectMapNodeFn:InvokeServer(node.id)
			if not (res and res.ok) then
				return
			end
			MapController.RollUpAndHide()
			if node.kind == "Combat" or node.kind == "ModifiedCombat" or node.kind == "Boss" then
				local cRes = startCombatFn:InvokeServer()
				if cRes and cRes.ok and cRes.snapshot then
					CombatController.Show(cRes.snapshot)
				else
					MapController.Show(res.data.state)
				end
			else
				local eRes = startEventFn:InvokeServer(node.kind)
				if eRes and eRes.ok and eRes.event then
					EventController.Show(eRes.event)
				else
					finishActiveNode()
				end
			end
		end,
	})

	CombatController.Init({
		onExit = function(won: boolean)
			if won then
				finishActiveNode()
			else
				local dRes = reportCombatDefeatFn:InvokeServer()
				if dRes and dRes.ok and dRes.data and not dRes.data.gameOver and dRes.data.state then
					DialogueController.PlaySequence(
						"As Sombras",
						ThemeConfig.Colors.CandleAmber,
						{ `Uma de suas velas se apagou. Restam {dRes.data.candles} de {dRes.data.maxCandles} velas.` }
					)
					MapController.Show(dRes.data.state)
				else
					CameraController.SetMode("Seated")
					DialogueController.PlaySequence(
						"As Sombras",
						ThemeConfig.Colors.BloodCrimson,
						{ "Todas as suas velas se apagaram. O jogo recomeça." }
					)
					MenuController.Show()
				end
			end
		end,
	})

	HandDeckController.Init({
		onBackToMenu = function()
			CameraController.SetMode("Seated")
			MenuController.Show()
		end,
		onStartCombat = function()
			-- 7 Floating Sin Cards selection -> burn -> proportional unique Sin deck reveal -> open chosen Sin's map
			local sinOk, chosenMapState = pcall(SinSelectionView.Play)
			if sinOk and chosenMapState then
				MapController.PlayMapTransition(chosenMapState)
				return
			end
			if not sinOk then
				warn("[MainController] Sin selection failed:", chosenMapState)
			end
			local mapRes = initRunMapsFn:InvokeServer()
			if mapRes and mapRes.ok and mapRes.state then
				MapController.PlayMapTransition(mapRes.state)
			else
				local res = startCombatFn:InvokeServer()
				if res and res.ok and res.snapshot then
					CombatController.Show(res.snapshot)
				else
					MenuController.Show()
				end
			end
		end,
	})

	DeckBuilderController.Init({
		onConfirm = function(drafts)
			local res = confirmStarterDeckFn:InvokeServer(drafts)
			if res and res.ok and res.deckState then
				DeckBuilderController.Hide()
				HandDeckController.Show(res.deckState.hand, #res.deckState.drawPile)
			else
				warn("[MainController] Deck confirmation rejected:", res and res.reason)
			end
		end,
		onBack = function()
			DeckBuilderController.Hide()
			DifficultyController.Show()
		end,
	})

	DifficultyController.Init({
		onSelect = function(difficultyId: DifficultyId)
			local res = selectDifficultyFn:InvokeServer(difficultyId)
			DifficultyController.Hide()
			if res and res.ok then
				-- Skip DeckBuilder & HandDeck directly to the 7 Sin Cards selection
				local sinOk, chosenMapState = pcall(SinSelectionView.Play)
				if sinOk and chosenMapState then
					MapController.PlayMapTransition(chosenMapState)
					return
				end
				if not sinOk then
					warn("[MainController] Sin selection failed:", chosenMapState)
				end
				local mapRes = initRunMapsFn:InvokeServer()
				if mapRes and mapRes.ok and mapRes.state then
					MapController.PlayMapTransition(mapRes.state)
				else
					MenuController.Show()
				end
			else
				warn("[MainController] Failed to select difficulty:", res and res.reason)
				MenuController.Show()
			end
		end,
		onBack = function()
			DifficultyController.Hide()
			CameraController.SetMode("Seated")
			MenuController.Show()
		end,
	})

	AdminController.Init()
	MenuController.Show()
	print("[DARK OMENS] Client Stage 2 initialized.")
end

return MainController
