--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local validateConfig = require(ReplicatedStorage.Config.ValidateConfig)
local LobbyService = require(script.Parent.LobbyService)

validateConfig()
LobbyService.Start()
