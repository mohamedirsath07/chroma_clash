--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage.Constants)
local MatchmakingService = require(script.Parent.MatchmakingService)
local RoomDiscoveryService = require(script.Parent.RoomDiscoveryService)
local RoomService = require(script.Parent.RoomService)
local DataService = require(script.Parent.SharedServices.DataService)

local LobbyService = {}

local requestWindows: { [number]: { StartedAt: number, Count: number } } = {}
local windowDuration = 2
local maximumRequestsPerWindow = 12

local function getRemoteFolder(): Folder
	local existingFolder = ReplicatedStorage:FindFirstChild(Constants.RemoteFolderName)
	if existingFolder ~= nil then
		if not existingFolder:IsA("Folder") then
			error(string.format("%s must be a Folder", Constants.RemoteFolderName))
		end
		return existingFolder
	end

	local folder = Instance.new("Folder")
	folder.Name = Constants.RemoteFolderName
	folder.Parent = ReplicatedStorage
	return folder
end

local function getOrCreateRemote<T>(folder: Folder, name: string, className: string): T
	local existingRemote = folder:FindFirstChild(name)
	if existingRemote ~= nil then
		if existingRemote.ClassName ~= className then
			error(string.format("%s must be a %s", name, className))
		end
		return existingRemote :: T
	end

	local remote = Instance.new(className)
	remote.Name = name
	remote.Parent = folder
	return remote :: T
end

local function isRateLimited(player: Player): boolean
	local now = os.clock()
	local window = requestWindows[player.UserId]
	if window == nil or now - window.StartedAt >= windowDuration then
		requestWindows[player.UserId] = {
			StartedAt = now,
			Count = 1,
		}
		return false
	end

	window.Count += 1
	return window.Count > maximumRequestsPerWindow
end

local function getState(player: Player)
	local localState = RoomService.GetState(player)
	local remoteRooms, directoryError = RoomDiscoveryService.ListPublicRooms()
	local notice: string? = nil

	if remoteRooms == nil then
		notice = "Global room discovery is temporarily unavailable; showing local rooms."
		warn(directoryError)
	else
		local knownRoomIds = {}
		for _, room in ipairs(localState.Rooms) do
			knownRoomIds[room.Id] = true
		end
		for _, room in ipairs(remoteRooms) do
			if not knownRoomIds[room.Id] then
				table.insert(localState.Rooms, {
					Id = room.Id,
					HostUserId = room.HostUserId,
					HostName = room.HostName,
					Capacity = room.Capacity,
					Visibility = room.Visibility,
					Status = room.Status,
					Members = {
						{
							UserId = room.HostUserId,
							Name = room.HostName,
							DisplayName = room.HostName,
							IsReady = false,
						},
					},
					CurrentPlayers = room.CurrentPlayers,
					CreatedAt = room.UpdatedAt,
					IsRemote = true,
				})
				knownRoomIds[room.Id] = true
			end
		end
	end

	return {
		Rooms = localState.Rooms,
		CurrentRoom = localState.CurrentRoom,
		Notice = notice,
	}
end

local function broadcastState(stateRemote: RemoteEvent)
	for _, player in ipairs(Players:GetPlayers()) do
		stateRemote:FireClient(player, getState(player))
	end
end

local function syncRoomDirectory(): string?
	local succeeded, errorMessage = RoomDiscoveryService.SyncRooms(RoomService.GetManagedRooms())
	if not succeeded then
		return errorMessage
	end
	return nil
end

local function runRequest(player: Player, request: unknown)
	if typeof(request) ~= "table" then
		return {
			Success = false,
			Message = "Invalid lobby request.",
			State = getState(player),
		}
	end

	local requestFields = request :: { [string]: unknown }
	local action = requestFields.Action
	if typeof(action) ~= "string" then
		return {
			Success = false,
			Message = "Invalid lobby request.",
			State = getState(player),
		}
	end

	local success: boolean
	local message: string
	if action == "GetState" then
		return {
			Success = true,
			State = getState(player),
		}
	elseif action == "GetProfile" then
		return {
			Success = true,
			Profile = DataService.GetSnapshot(player),
		}
	elseif action == "SetSetting" then
		local saved, settingMessage = DataService.SetSetting(
			player,
			requestFields.SettingName,
			requestFields.Value
		)
		return {
			Success = saved,
			Message = settingMessage,
			Profile = DataService.GetSnapshot(player),
		}
	elseif action == "CreateRoom" then
		success, message = RoomService.Create(player, requestFields.Capacity, requestFields.Visibility)
	elseif action == "JoinRoom" then
		success, message = MatchmakingService.JoinRoom(player, requestFields.RoomId)
	elseif action == "LeaveRoom" then
		success, message = RoomService.Leave(player)
	elseif action == "ToggleReady" then
		success, message = RoomService.ToggleReady(player)
	elseif action == "StartMatch" then
		success, message = MatchmakingService.StartMatch(player)
	else
		return {
			Success = false,
			Message = "Unknown lobby action.",
			State = getState(player),
		}
	end

	return {
		Success = success,
		Message = message,
		State = getState(player),
	}
end

function LobbyService.Start()
	local remoteFolder = getRemoteFolder()
	local requestRemote = getOrCreateRemote<RemoteFunction>(
		remoteFolder,
		Constants.LobbyRequestRemoteName,
		"RemoteFunction"
	)
	local stateRemote = getOrCreateRemote<RemoteEvent>(
		remoteFolder,
		Constants.LobbyStateRemoteName,
		"RemoteEvent"
	)
	MatchmakingService.Initialize(stateRemote)
	Players.PlayerAdded:Connect(MatchmakingService.HandlePlayerAdded)
	for _, player in ipairs(Players:GetPlayers()) do
		task.defer(MatchmakingService.HandlePlayerAdded, player)
	end

	requestRemote.OnServerInvoke = function(player: Player, request: unknown)
		if isRateLimited(player) then
			return {
				Success = false,
				Message = "You're sending requests too quickly. Please wait a moment.",
				State = getState(player),
			}
		end

		local action: string? = nil
		if typeof(request) == "table" then
			local requestFields = request :: { [string]: unknown }
			if typeof(requestFields.Action) == "string" then
				action = requestFields.Action
			end
		end

		local response = runRequest(player, request)
		if
			action ~= nil
			and action ~= "GetState"
			and action ~= "GetProfile"
			and action ~= "SetSetting"
		then
			local directoryError = syncRoomDirectory()
			if directoryError ~= nil and response.Success then
				response.Message = (response.Message or "") .. " Global discovery may update shortly."
			end
			broadcastState(stateRemote)
		end
		return response
	end

	Players.PlayerRemoving:Connect(function(player)
		RoomService.RemovePlayer(player)
		requestWindows[player.UserId] = nil
		task.defer(function()
			syncRoomDirectory()
			broadcastState(stateRemote)
		end)
	end)

	task.spawn(function()
		while true do
			task.wait(25)
			syncRoomDirectory()
		end
	end)

	game:BindToClose(function()
		RoomDiscoveryService.SyncRooms({})
	end)
end

return LobbyService
