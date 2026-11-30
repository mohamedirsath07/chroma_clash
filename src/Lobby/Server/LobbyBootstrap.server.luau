--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local validateConfig = require(ReplicatedStorage.Config.ValidateConfig)
local DataService = require(script.Parent.SharedServices.DataService)
local LobbyService = require(script.Parent.LobbyService)

validateConfig()
DataService.Start()
LobbyService.Start()
