--!strict

local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RoomConfig = require(ReplicatedStorage.Config.RoomConfig)

type MemberSnapshot = {
	UserId: number,
	Name: string,
	DisplayName: string,
	IsReady: boolean,
}

type ManagedRoom = {
	Id: string,
	HostUserId: number,
	HostName: string,
	Capacity: number,
	Visibility: string,
	Status: string,
	Members: { MemberSnapshot },
	CurrentPlayers: number,
	CreatedAt: number,
}

type DirectoryRoom = {
	Id: string,
	HostUserId: number,
	HostName: string,
	Capacity: number,
	CurrentPlayers: number,
	Visibility: string,
	Status: string,
	GameId: number,
	PlaceId: number,
	JobId: string,
	UpdatedAt: number,
}

local directory = MemoryStoreService:GetSortedMap("ChromaClashRooms_v1")
local entryLifetimeSeconds = 75
local publishedIds: { [string]: boolean } = {}
local cachedPublicRooms: { DirectoryRoom } = {}
local cacheExpiresAt = 0

local RoomDiscoveryService = {}

local function isDirectoryRoom(value: unknown): boolean
	if typeof(value) ~= "table" then
		return false
	end

	return typeof(value.Id) == "string"
		and typeof(value.HostUserId) == "number"
		and typeof(value.HostName) == "string"
		and typeof(value.Capacity) == "number"
		and typeof(value.CurrentPlayers) == "number"
		and typeof(value.Visibility) == "string"
		and typeof(value.Status) == "string"
		and typeof(value.GameId) == "number"
		and typeof(value.PlaceId) == "number"
		and typeof(value.JobId) == "string"
		and typeof(value.UpdatedAt) == "number"
end

function RoomDiscoveryService.SyncRooms(rooms: { ManagedRoom }): (boolean, string?)
	if game.JobId == "" then
		return true, nil
	end

	local retainedIds: { [string]: boolean } = {}
	local failures = {}
	for _, room in ipairs(rooms) do
		if room.Status == "Waiting" then
			local record: DirectoryRoom = {
				Id = room.Id,
				HostUserId = room.HostUserId,
				HostName = room.HostName,
				Capacity = room.Capacity,
				CurrentPlayers = room.CurrentPlayers,
				Visibility = room.Visibility,
				Status = room.Status,
				GameId = game.GameId,
				PlaceId = game.PlaceId,
				JobId = game.JobId,
				UpdatedAt = os.time(),
			}
			local succeeded, errorMessage = pcall(function()
				directory:SetAsync(room.Id, record, entryLifetimeSeconds, room.CreatedAt)
			end)
			if succeeded then
				retainedIds[room.Id] = true
			else
				table.insert(failures, tostring(errorMessage))
				if publishedIds[room.Id] then
					retainedIds[room.Id] = true
				end
			end
		end
	end

	for roomId in pairs(publishedIds) do
		if not retainedIds[roomId] then
			local succeeded, errorMessage = pcall(function()
				directory:RemoveAsync(roomId)
			end)
			if succeeded then
				publishedIds[roomId] = nil
			else
				table.insert(failures, tostring(errorMessage))
				retainedIds[roomId] = true
			end
		end
	end

	publishedIds = retainedIds
	cacheExpiresAt = 0
	if #failures > 0 then
		local message = "MemoryStore room directory update failed: " .. table.concat(failures, "; ")
		warn(message)
		return false, message
	end
	return true, nil
end

function RoomDiscoveryService.ListPublicRooms(): ({ DirectoryRoom }?, string?)
	if game.JobId == "" then
		return {}, nil
	end
	if os.clock() < cacheExpiresAt then
		return table.clone(cachedPublicRooms), nil
	end

	local succeeded, items = pcall(function()
		return directory:GetRangeAsync(Enum.SortDirection.Descending, 100)
	end)
	if not succeeded then
		local message = "Could not read the global room directory: " .. tostring(items)
		warn(message)
		return nil, message
	end

	local rooms = {}
	for _, item in ipairs(items) do
		local value = item.value
		if
			isDirectoryRoom(value)
			and value.Visibility == "Public"
			and value.Status == "Waiting"
			and value.CurrentPlayers < value.Capacity
			and value.JobId ~= game.JobId
		then
			table.insert(rooms, value)
		end
	end

	cachedPublicRooms = rooms
	cacheExpiresAt = os.clock() + RoomConfig.RoomDiscoveryRefreshSeconds
	return table.clone(rooms), nil
end

function RoomDiscoveryService.FindRoom(roomId: unknown): (DirectoryRoom?, string?)
	if typeof(roomId) ~= "string" or #roomId ~= 12 or string.match(roomId, "^%w+$") == nil then
		return nil, nil
	end
	if game.JobId == "" then
		return nil, nil
	end

	local succeeded, value = pcall(function()
		return directory:GetAsync(string.upper(roomId))
	end)
	if not succeeded then
		local message = "Could not look up the requested room: " .. tostring(value)
		warn(message)
		return nil, message
	end
	if not isDirectoryRoom(value) or value.JobId == game.JobId then
		return nil, nil
	end

	return value, nil
end

return RoomDiscoveryService
