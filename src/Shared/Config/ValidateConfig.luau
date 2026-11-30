--!strict

local GameConfig = require(script.Parent.GameConfig)
local ColorConfig = require(script.Parent.ColorConfig)
local RoomConfig = require(script.Parent.RoomConfig)

local function validate()
	assert(#ColorConfig >= GameConfig.MaximumPlayers, "Every player needs a distinct colour")
	assert(
		RoomConfig.AllowedCapacities[#RoomConfig.AllowedCapacities] == GameConfig.MaximumPlayers,
		"Room capacities must include the maximum player count"
	)
	assert(GameConfig.TileRows > 0 and GameConfig.TileColumns > 0, "Tile grid dimensions must be positive")
	assert(GameConfig.SurvivalDurationSeconds > 0, "Survival duration must be positive")
	assert(
		GameConfig.TileRows * GameConfig.TileColumns >= GameConfig.MaximumPlayers * 2,
		"The tile grid must have at least two tiles per player"
	)
end

return validate
