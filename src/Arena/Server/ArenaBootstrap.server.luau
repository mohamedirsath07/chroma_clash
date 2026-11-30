--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local validateConfig = require(ReplicatedStorage.Config.ValidateConfig)
local MatchService = require(script.Parent.MatchService)

validateConfig()
MatchService.Start()
