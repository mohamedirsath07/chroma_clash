--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage.Constants)
local ArenaUI = require(script.Parent.ArenaUI)

local remoteFolder = ReplicatedStorage:WaitForChild(Constants.RemoteFolderName)
local stateRemote = remoteFolder:WaitForChild(Constants.ArenaStateRemoteName)
local actionRemote = remoteFolder:WaitForChild(Constants.ArenaActionRemoteName)
if not stateRemote:IsA("RemoteEvent") then
	error(Constants.ArenaStateRemoteName .. " must be a RemoteEvent")
end
if not actionRemote:IsA("RemoteEvent") then
	error(Constants.ArenaActionRemoteName .. " must be a RemoteEvent")
end

local ui = ArenaUI.new(function()
	actionRemote:FireServer("ReturnToLobby")
end)
stateRemote.OnClientEvent:Connect(function(state)
	if typeof(state) == "table" then
		if typeof(state.Phase) == "string" then
			ui.Render(state)
		end
		if typeof(state.Notice) == "string" then
			ui.SetMessage(state.Notice)
		end
	end
end)
