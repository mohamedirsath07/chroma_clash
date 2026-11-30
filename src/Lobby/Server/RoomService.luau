--!strict

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RoomConfig = require(ReplicatedStorage.Config.RoomConfig)

type Member = {
	UserId: number,
	Name: string,
	DisplayName: string,
	IsReady: boolean,
}

type Room = {
	Id: string,
	HostUserId: number,
	Capacity: number,
	Visibility: string,
	Status: string,
	Members: { Member },
	CreatedAt: number,
}

local roomsById: { [string]: Room } = {}
local playerRooms: { [number]: string } = {}

local RoomService = {}

local function findMember(room: Room, userId: number): number?
	for index, member in ipairs(room.Members) do
		if member.UserId == userId then
			return index
		end
	end

	return nil
end

local function makeRoomId(): string
	for _ = 1, 5 do
		local candidate = string.sub(string.gsub(HttpService:GenerateGUID(false), "%-", ""), 1, 12)
		candidate = string.upper(candidate)
		if roomsById[candidate] == nil then
			return candidate
		end
	end

	error("Could not generate a unique room ID after five attempts")
end

local function makeSnapshot(room: Room)
	local members = {}
	local hostName = "Host"
	for _, member in ipairs(room.Members) do
		if member.UserId == room.HostUserId then
			hostName = member.DisplayName
		end
		table.insert(members, {
			UserId = member.UserId,
			Name = member.Name,
			DisplayName = member.DisplayName,
			IsReady = member.IsReady,
		})
	end

	return {
		Id = room.Id,
		HostUserId = room.HostUserId,
		Capacity = room.Capacity,
		Visibility = room.Visibility,
		Status = room.Status,
		Members = members,
		CurrentPlayers = #room.Members,
		HostName = hostName,
		CreatedAt = room.CreatedAt,
	}
end

local function validCapacity(capacity: unknown): boolean
	if typeof(capacity) ~= "number" or capacity % 1 ~= 0 then
		return false
	end

	return table.find(RoomConfig.AllowedCapacities, capacity) ~= nil
end

local function currentRoomFor(userId: number): Room?
	local roomId = playerRooms[userId]
	if roomId == nil then
		return nil
	end

	local room = roomsById[roomId]
	if room == nil then
		playerRooms[userId] = nil
	end
	return room
end

local function addMember(room: Room, player: Player)
	table.insert(room.Members, {
		UserId = player.UserId,
		Name = player.Name,
		DisplayName = player.DisplayName,
		IsReady = false,
	})
	playerRooms[player.UserId] = room.Id
end

function RoomService.GetState(player: Player)
	local publicRooms = {}
	for _, room in pairs(roomsById) do
		if room.Visibility == "Public" and room.Status == "Waiting" and #room.Members < room.Capacity then
			table.insert(publicRooms, makeSnapshot(room))
		end
	end
	table.sort(publicRooms, function(left, right)
		return left.Id < right.Id
	end)

	local currentRoom = currentRoomFor(player.UserId)
	return {
		Rooms = publicRooms,
		CurrentRoom = if currentRoom then makeSnapshot(currentRoom) else nil,
	}
end

function RoomService.GetManagedRooms()
	local rooms = {}
	for _, room in pairs(roomsById) do
		table.insert(rooms, makeSnapshot(room))
	end
	table.sort(rooms, function(left, right)
		return left.Id < right.Id
	end)
	return rooms
end

function RoomService.Create(player: Player, capacity: unknown, visibility: unknown): (boolean, string)
	if currentRoomFor(player.UserId) ~= nil then
		return false, "Leave your current room before creating another."
	end
	if typeof(capacity) ~= "number" or capacity % 1 ~= 0 or not validCapacity(capacity) then
		return false, "Choose a room capacity from 1 to 6."
	end
	if visibility ~= "Public" and visibility ~= "Private" then
		return false, "Choose a valid room visibility."
	end

	local room: Room = {
		Id = makeRoomId(),
		HostUserId = player.UserId,
		Capacity = capacity,
		Visibility = visibility,
		Status = "Waiting",
		Members = {},
		CreatedAt = os.time(),
	}
	roomsById[room.Id] = room
	addMember(room, player)

	return true, string.format("Room %s created.", room.Id)
end

function RoomService.Join(player: Player, roomId: unknown): (boolean, string)
	if typeof(roomId) ~= "string" or #roomId ~= 12 or string.match(roomId, "^%w+$") == nil then
		return false, "Enter a valid 12-character room code."
	end
	if currentRoomFor(player.UserId) ~= nil then
		return false, "Leave your current room before joining another."
	end

	local room = roomsById[string.upper(roomId)]
	if room == nil or room.Status ~= "Waiting" then
		return false, "That room is no longer available."
	end
	if #room.Members >= room.Capacity then
		return false, "That room is full."
	end

	addMember(room, player)
	return true, string.format("Joined room %s.", room.Id)
end

function RoomService.Leave(player: Player): (boolean, string)
	local room = currentRoomFor(player.UserId)
	if room == nil then
		return false, "You are not in a room."
	end
	if room.Status ~= "Waiting" then
		return false, "You cannot leave while a match is starting."
	end

	local memberIndex = findMember(room, player.UserId)
	if memberIndex == nil then
		playerRooms[player.UserId] = nil
		return false, "Your room membership was already cleared."
	end

	table.remove(room.Members, memberIndex)
	playerRooms[player.UserId] = nil
	if #room.Members == 0 then
		roomsById[room.Id] = nil
	elseif room.HostUserId == player.UserId then
		room.HostUserId = room.Members[1].UserId
		for _, member in ipairs(room.Members) do
			member.IsReady = false
		end
	end

	return true, "You left the room."
end

function RoomService.ToggleReady(player: Player): (boolean, string)
	local room = currentRoomFor(player.UserId)
	if room == nil then
		return false, "Join a room before changing your ready status."
	end
	if room.Status ~= "Waiting" then
		return false, "Ready status cannot change while a match is starting."
	end

	local memberIndex = findMember(room, player.UserId)
	if memberIndex == nil then
		playerRooms[player.UserId] = nil
		return false, "Your room membership was already cleared."
	end

	local member = room.Members[memberIndex]
	member.IsReady = not member.IsReady
	return true, if member.IsReady then "You are ready." else "You are not ready."
end

function RoomService.PrepareStart(player: Player): (boolean, string, Room?)
	local room = currentRoomFor(player.UserId)
	if room == nil then
		return false, "Create or join a room before starting a match.", nil
	end
	if room.HostUserId ~= player.UserId then
		return false, "Only the room host can start the match.", nil
	end
	if room.Status ~= "Waiting" then
		return false, "This room is already starting.", nil
	end
	if room.Capacity > 1 and #room.Members < RoomConfig.MinimumCompetitivePlayers then
		return false, "At least two players are required for a competitive match.", nil
	end

	room.Status = "Starting"
	return true, "Match is launching.", room
end

function RoomService.MarkInProgress(roomId: string)
	local room = roomsById[roomId]
	if room ~= nil and room.Status == "Starting" then
		room.Status = "InProgress"
	end
end

function RoomService.CancelStart(roomId: string)
	local room = roomsById[roomId]
	if room ~= nil and room.Status == "Starting" then
		room.Status = "Waiting"
	end
end

function RoomService.HandleTeleportFailure(player: Player): (boolean, string)
	local room = currentRoomFor(player.UserId)
	if room == nil or (room.Status ~= "Starting" and room.Status ~= "InProgress") then
		return false, "The failed teleport was not associated with a room."
	end

	local memberIndex = findMember(room, player.UserId)
	if memberIndex == nil then
		playerRooms[player.UserId] = nil
		return false, "Room membership was already cleared."
	end

	table.remove(room.Members, memberIndex)
	playerRooms[player.UserId] = nil
	if #room.Members == 0 then
		roomsById[room.Id] = nil
	else
		room.Status = "Waiting"
		if room.HostUserId == player.UserId then
			room.HostUserId = room.Members[1].UserId
		end
		for _, member in ipairs(room.Members) do
			member.IsReady = false
		end
	end

	return true, "Teleport failed. You were removed from the room; you can create or join another."
end

function RoomService.RemovePlayer(player: Player)
	local room = currentRoomFor(player.UserId)
	if room ~= nil then
		local memberIndex = findMember(room, player.UserId)
		if memberIndex ~= nil then
			table.remove(room.Members, memberIndex)
			if #room.Members == 0 then
				roomsById[room.Id] = nil
			elseif room.HostUserId == player.UserId then
				room.HostUserId = room.Members[1].UserId
				for _, member in ipairs(room.Members) do
					member.IsReady = false
				end
			end
		end
	end

	playerRooms[player.UserId] = nil
end

return RoomService
