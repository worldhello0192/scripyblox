--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RemoteRegistry = {}

local FOLDER_NAME = "Remotes"

local REMOTE_SPECS = {
	GetProfile = "RemoteFunction",
	UpdateSettings = "RemoteFunction",
	SelectDifficulty = "RemoteFunction",
	GetStarterIllustrations = "RemoteFunction",
	ConfirmStarterDeck = "RemoteFunction",
	StartingBoon = "RemoteFunction",
	SelectStartingSin = "RemoteFunction",
	GetDeckState = "RemoteFunction",
	StartCombat = "RemoteFunction",
	DrawCard = "RemoteFunction",
	SacrificeLane = "RemoteFunction",
	PlayCard = "RemoteFunction",
	EndTurn = "RemoteFunction",
	CombatBossAction = "RemoteFunction",
	InitRunMaps = "RemoteFunction",
	GetMapState = "RemoteFunction",
	SelectMapNode = "RemoteFunction",
	CompleteMapNode = "RemoteFunction",
	ReportCombatDefeat = "RemoteFunction",
	StartEvent = "RemoteFunction",
	PerformEventAction = "RemoteFunction",
	AdminAction = "RemoteFunction",
	TutorialStart = "RemoteFunction",
	TutorialAction = "RemoteFunction",
	TutorialExit = "RemoteFunction",
}

local function getOrCreateFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end

	assert(RunService:IsServer(), "RemoteRegistry folder must be created by the server")
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = ReplicatedStorage
	return folder
end

function RemoteRegistry.InitServer()
	assert(RunService:IsServer(), "InitServer can only run on the server")
	local folder = getOrCreateFolder()

	for name, className in REMOTE_SPECS do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new(className)
			remote.Name = name
			remote.Parent = folder
		end
	end
end

function RemoteRegistry.GetFunction(name: string): RemoteFunction
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	local remote = folder:WaitForChild(name)
	assert(remote:IsA("RemoteFunction"), `Expected RemoteFunction for {name}`)
	return remote
end

function RemoteRegistry.GetEvent(name: string): RemoteEvent
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	local remote = folder:WaitForChild(name)
	assert(remote:IsA("RemoteEvent"), `Expected RemoteEvent for {name}`)
	return remote
end

return RemoteRegistry
