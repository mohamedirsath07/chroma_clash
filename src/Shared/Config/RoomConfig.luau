--!strict

local GameConfig = require(script.Parent.GameConfig)

local capacities = table.create(GameConfig.MaximumPlayers)
for capacity = 1, GameConfig.MaximumPlayers do
	table.insert(capacities, capacity)
end

local RoomConfig = {
	AllowedCapacities = table.freeze(capacities),
	MinimumCompetitivePlayers = 2,
	EmptyRoomExpirationSeconds = 120,
	RoomDiscoveryRefreshSeconds = 10,
}

return table.freeze(RoomConfig)
