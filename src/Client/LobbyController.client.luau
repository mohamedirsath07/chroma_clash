--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage.Constants)
local RoomConfig = require(ReplicatedStorage.Config.RoomConfig)
local LobbyUI = require(script.Parent.LobbyUI)

type LobbyUIController = LobbyUI.Controller

local remoteFolder = ReplicatedStorage:WaitForChild(Constants.RemoteFolderName)
local requestRemote = remoteFolder:WaitForChild(Constants.LobbyRequestRemoteName)
local stateRemote = remoteFolder:WaitForChild(Constants.LobbyStateRemoteName)

if not requestRemote:IsA("RemoteFunction") then
	error(Constants.LobbyRequestRemoteName .. " must be a RemoteFunction")
end
if not stateRemote:IsA("RemoteEvent") then
	error(Constants.LobbyStateRemoteName .. " must be a RemoteEvent")
end

local busy = false
local ui: LobbyUIController

local function sendRequest(action: string, fields: { [string]: unknown }?)
	if busy then
		return
	end
	busy = true
	ui.SetBusy(true)

	local request = fields or {}
	request.Action = action
	local succeeded, response = pcall(function()
		return requestRemote:InvokeServer(request)
	end)

	busy = false
	ui.SetBusy(false)
	if not succeeded then
		warn("Lobby request failed: " .. tostring(response))
		ui.SetMessage("Couldn't reach the lobby. Please try again.", true)
		return
	end
	if typeof(response) ~= "table" then
		warn("Lobby server returned an invalid response")
		ui.SetMessage("The lobby returned an invalid response.", true)
		return
	end

	if response.State ~= nil then
		ui.Render(response.State)
	end
	if typeof(response.Profile) == "table" then
		ui.RenderProfile(response.Profile)
	end
	if typeof(response.Message) == "string" then
		ui.SetMessage(response.Message, not response.Success)
	end
	if typeof(response.Notice) == "string" then
		ui.SetMessage(response.Notice, true)
	end
end

ui = LobbyUI.new({
	CreateRoom = function(capacity, visibility)
		sendRequest("CreateRoom", {
			Capacity = capacity,
			Visibility = visibility,
		})
	end,
	JoinRoom = function(roomId)
		sendRequest("JoinRoom", {
			RoomId = roomId,
		})
	end,
	LeaveRoom = function()
		sendRequest("LeaveRoom")
	end,
	ToggleReady = function()
		sendRequest("ToggleReady")
	end,
	StartMatch = function()
		sendRequest("StartMatch")
	end,
	SetSetting = function(settingName, value)
		sendRequest("SetSetting", {
			SettingName = settingName,
			Value = value,
		})
	end,
	Refresh = function()
		sendRequest("GetState")
		sendRequest("GetProfile")
	end,
})

stateRemote.OnClientEvent:Connect(function(state)
	if typeof(state) == "table" then
		ui.Render(state)
		if typeof(state.Notice) == "string" then
			ui.SetMessage(state.Notice, true)
		end
	end
end)

sendRequest("GetState")
sendRequest("GetProfile")
task.spawn(function()
	while true do
		task.wait(RoomConfig.RoomDiscoveryRefreshSeconds)
		sendRequest("GetState")
	end
end)
task.spawn(function()
	while true do
		task.wait(10)
		sendRequest("GetProfile")
	end
end)
