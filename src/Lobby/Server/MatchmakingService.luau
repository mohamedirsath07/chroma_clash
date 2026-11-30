--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Constants = require(ReplicatedStorage.Constants)
local PlaceConfig = require(ReplicatedStorage.Config.PlaceConfig)
local RoomDiscoveryService = require(script.Parent.RoomDiscoveryService)
local RoomService = require(script.Parent.RoomService)

local MatchmakingService = {}
local stateRemote: RemoteEvent? = nil

local function broadcastState()
	local remote = stateRemote
	if remote == nil then
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		remote:FireClient(player, RoomService.GetState(player))
	end
end

local function syncRoomDirectory()
	local succeeded, errorMessage = RoomDiscoveryService.SyncRooms(RoomService.GetManagedRooms())
	if not succeeded then
		warn(errorMessage)
	end
end

function MatchmakingService.Initialize(lobbyStateRemote: RemoteEvent)
	stateRemote = lobbyStateRemote
	TeleportService.TeleportInitFailed:Connect(function(player, teleportResult, errorMessage, placeId)
		if placeId == PlaceConfig.ArenaPlaceId then
			warn(
				string.format(
					"Arena teleport failed for %s (%s): %s",
					player.Name,
					tostring(teleportResult),
					errorMessage
				)
			)
			local handled, message = RoomService.HandleTeleportFailure(player)
			if not handled then
				warn(message)
			end
			syncRoomDirectory()
			local remote = stateRemote
			if remote ~= nil then
				local state = RoomService.GetState(player)
				remote:FireClient(player, {
					Rooms = state.Rooms,
					CurrentRoom = state.CurrentRoom,
					Notice = message,
				})
				broadcastState()
			end
		elseif placeId == game.PlaceId then
			local remote = stateRemote
			if remote ~= nil then
				remote:FireClient(player, {
					Notice = "Could not join that lobby server. Please try again.",
				})
			end
		end
	end)
end

function MatchmakingService.JoinRoom(player: Player, roomId: unknown): (boolean, string)
	local joined, message = RoomService.Join(player, roomId)
	if joined then
		return true, message
	end
	if RoomService.GetState(player).CurrentRoom ~= nil then
		return false, message
	end

	local remoteRoom, lookupError = RoomDiscoveryService.FindRoom(roomId)
	if lookupError ~= nil then
		return false, "Global room lookup failed. Please try again."
	end
	if remoteRoom == nil then
		return false, message
	end
	if remoteRoom.GameId ~= game.GameId
		or remoteRoom.Status ~= "Waiting"
		or remoteRoom.CurrentPlayers >= remoteRoom.Capacity
		or remoteRoom.PlaceId <= 0
		or remoteRoom.JobId == ""
	then
		return false, "That room is no longer available."
	end

	local options = Instance.new("TeleportOptions")
	options.ServerInstanceId = remoteRoom.JobId
	options:SetTeleportData({
		JoinRoomId = remoteRoom.Id,
	})

	local succeeded, teleportError = pcall(function()
		TeleportService:TeleportAsync(remoteRoom.PlaceId, { player }, options)
	end)
	if not succeeded then
		warn("Could not route player to remote room: " .. tostring(teleportError))
		return false, "Could not join that room's server. Please try again."
	end

	return true, string.format("Joining room %s on another lobby server...", remoteRoom.Id)
end

function MatchmakingService.HandlePlayerAdded(player: Player)
	local succeeded, joinData = pcall(function()
		return player:GetJoinData()
	end)
	if not succeeded then
		warn("Could not read join data for " .. player.Name .. ": " .. tostring(joinData))
		return
	end
	if typeof(joinData) ~= "table"
		or joinData.SourceGameId ~= game.GameId
		or joinData.SourcePlaceId ~= game.PlaceId
		or typeof(joinData.TeleportData) ~= "table"
	then
		return
	end

	local teleportData = joinData.TeleportData
	local roomId = teleportData.JoinRoomId
	if typeof(roomId) ~= "string" then
		return
	end

	task.defer(function()
		if player.Parent ~= Players then
			return
		end
		local joined, message = RoomService.Join(player, roomId)
		if not joined then
			warn(string.format("Rejected remote room join for %s: %s", player.Name, message))
			local remote = stateRemote
			if remote ~= nil then
				local state = RoomService.GetState(player)
				remote:FireClient(player, {
					Rooms = state.Rooms,
					CurrentRoom = state.CurrentRoom,
					Notice = message,
				})
			end
		end
		syncRoomDirectory()
		broadcastState()
	end)
end

function MatchmakingService.StartMatch(player: Player): (boolean, string)
	if PlaceConfig.ArenaPlaceId <= 0 then
		return false, "Arena PlaceId is not configured yet."
	end

	local canStart, message, room = RoomService.PrepareStart(player)
	if not canStart or room == nil then
		return false, message
	end

	local participants = {}
	for _, member in ipairs(room.Members) do
		local participant = Players:GetPlayerByUserId(member.UserId)
		if participant == nil then
			RoomService.CancelStart(room.Id)
			return false, "A room member left before the match could start."
		end
		table.insert(participants, participant)
	end

	local matchId = HttpService:GenerateGUID(false)
	local teleportOptions = Instance.new("TeleportOptions")
	teleportOptions.ReservedServerId = matchId
	teleportOptions:SetTeleportData({
		MatchId = matchId,
		RoomId = room.Id,
		LobbyPlaceId = game.PlaceId,
	})

	local success, teleportError = pcall(function()
		TeleportService:TeleportAsync(PlaceConfig.ArenaPlaceId, participants, teleportOptions)
	end)
	if not success then
		RoomService.CancelStart(room.Id)
		warn("Could not start reserved arena match: " .. tostring(teleportError))
		return false, "The arena teleport failed. The room is available again; please retry."
	end

	RoomService.MarkInProgress(room.Id)
	return true, message
end

return MatchmakingService
