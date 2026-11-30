--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Constants = require(ReplicatedStorage.Constants)
local GameConfig = require(ReplicatedStorage.Config.GameConfig)
local PlaceConfig = require(ReplicatedStorage.Config.PlaceConfig)
local EliminationService = require(script.Parent.EliminationService)
local RoundService = require(script.Parent.RoundService)
local TileService = require(script.Parent.TileService)

local MatchService = {}
local started = false
local rosterLocked = false
local returnedPlayers: { [number]: boolean } = {}
local returnRequestTimes: { [number]: number } = {}

local function getOrCreateStateRemote(): RemoteEvent
	local folder = ReplicatedStorage:FindFirstChild(Constants.RemoteFolderName)
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = Constants.RemoteFolderName
		folder.Parent = ReplicatedStorage
	elseif not folder:IsA("Folder") then
		error(Constants.RemoteFolderName .. " must be a Folder")
	end

	local function getOrCreateActionRemote(): RemoteEvent
		local folder = ReplicatedStorage:FindFirstChild(Constants.RemoteFolderName)
		if folder == nil or not folder:IsA("Folder") then
			error(Constants.RemoteFolderName .. " must be a Folder")
		end

		local existingRemote = folder:FindFirstChild(Constants.ArenaActionRemoteName)
		if existingRemote ~= nil then
			if not existingRemote:IsA("RemoteEvent") then
				error(Constants.ArenaActionRemoteName .. " must be a RemoteEvent")
			end
			return existingRemote
		end

		local remote = Instance.new("RemoteEvent")
		remote.Name = Constants.ArenaActionRemoteName
		remote.Parent = folder
		return remote
	end

	local existingRemote = folder:FindFirstChild(Constants.ArenaStateRemoteName)
	if existingRemote ~= nil then
		if not existingRemote:IsA("RemoteEvent") then
			error(Constants.ArenaStateRemoteName .. " must be a RemoteEvent")
		end
		return existingRemote
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = Constants.ArenaStateRemoteName
	remote.Parent = folder
	return remote
end

local function sendToSpectator(player: Player, index: number)
	local destination = TileService.GetSpectatorCFrame(index)
	local function moveCharacter(character: Model)
		if player.Parent == Players then
			EliminationService.MoveToSpectator(player, destination)
		end
	end

	if player.Character ~= nil then
		moveCharacter(player.Character)
	else
		local connection: RBXScriptConnection?
		connection = player.CharacterAdded:Connect(function(character)
			if connection ~= nil then
				connection:Disconnect()
			end
			moveCharacter(character)
		end)
	end
end

function MatchService.Start()
	assert(not started, "MatchService.Start can only be called once")
	started = true
	TileService.Initialize()
	local stateRemote = getOrCreateStateRemote()
	local actionRemote = getOrCreateActionRemote()

	actionRemote.OnServerEvent:Connect(function(player, action)
		if action ~= "ReturnToLobby" or not RoundService.IsFinished() then
			return
		end
		local now = os.clock()
		local previousRequest = returnRequestTimes[player.UserId]
		if previousRequest ~= nil and now - previousRequest < 5 then
			return
		end
		returnRequestTimes[player.UserId] = now
		if PlaceConfig.LobbyPlaceId <= 0 or returnedPlayers[player.UserId] then
			return
		end

		returnedPlayers[player.UserId] = true
		local success, teleportError = pcall(function()
			TeleportService:TeleportAsync(PlaceConfig.LobbyPlaceId, { player })
		end)
		if not success then
			returnedPlayers[player.UserId] = nil
			warn("Could not return player to the lobby: " .. tostring(teleportError))
			stateRemote:FireClient(player, {
				Notice = "Return teleport failed. Please try again.",
			})
		end
	end)

	TeleportService.TeleportInitFailed:Connect(function(player, _, errorMessage, placeId)
		if placeId == PlaceConfig.LobbyPlaceId then
			returnedPlayers[player.UserId] = nil
			stateRemote:FireClient(player, {
				Notice = "Return teleport failed: " .. errorMessage,
			})
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		returnedPlayers[player.UserId] = nil
		returnRequestTimes[player.UserId] = nil
	end)

	local rosterDeadline = os.clock() + GameConfig.ArenaRosterWaitSeconds
	while os.clock() < rosterDeadline and #Players:GetPlayers() < GameConfig.MaximumPlayers do
		task.wait(0.25)
	end

	local players = Players:GetPlayers()
	table.sort(players, function(left, right)
		return left.UserId < right.UserId
	end)
	if #players == 0 then
		warn("Arena match did not start because no players joined the roster window")
		return
	end

	local roster = {}
	for index, player in ipairs(players) do
		if index <= GameConfig.MaximumPlayers then
			table.insert(roster, player)
		else
			sendToSpectator(player, index)
		end
	end
	rosterLocked = true

	Players.PlayerAdded:Connect(function(player)
		if rosterLocked then
			sendToSpectator(player, #Players:GetPlayers())
			task.defer(function()
				stateRemote:FireClient(player, RoundService.GetState())
			end)
		end
	end)

	RoundService.Start(roster, stateRemote, HttpService:GenerateGUID(false))
end

return MatchService
