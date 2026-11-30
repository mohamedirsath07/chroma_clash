--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ColorConfig = require(ReplicatedStorage.Config.ColorConfig)

export type AssignedColor = {
	Name: string,
	Color: Color3,
}

local ColorService = {}

function ColorService.AssignPlayers(players: { Player }): { [number]: AssignedColor }
	assert(#players <= #ColorConfig, "The roster exceeds the number of unique player colours")

	local available = table.clone(ColorConfig)
	for index = #available, 2, -1 do
		local swapIndex = math.random(1, index)
		available[index], available[swapIndex] = available[swapIndex], available[index]
	end

	local assignments: { [number]: AssignedColor } = {}
	for index, player in ipairs(players) do
		local color = available[index]
		assignments[player.UserId] = {
			Name = color.Name,
			Color = color.Color,
		}
	end

	return assignments
end

return ColorService
