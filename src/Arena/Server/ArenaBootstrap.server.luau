--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local validateConfig = require(ReplicatedStorage.Config.ValidateConfig)
local DataService = require(script.Parent.SharedServices.DataService)
local MatchService = require(script.Parent.MatchService)

validateConfig()
DataService.Start()
MatchService.Start()
