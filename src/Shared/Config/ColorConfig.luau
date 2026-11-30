--!strict

export type GameColor = {
	Name: string,
	Color: Color3,
}

local Colors: { GameColor } = {
	{ Name = "Red", Color = Color3.fromRGB(242, 76, 82) },
	{ Name = "Blue", Color = Color3.fromRGB(67, 145, 255) },
	{ Name = "Green", Color = Color3.fromRGB(69, 204, 123) },
	{ Name = "Yellow", Color = Color3.fromRGB(255, 213, 74) },
	{ Name = "Purple", Color = Color3.fromRGB(173, 105, 255) },
	{ Name = "Orange", Color = Color3.fromRGB(255, 145, 64) },
}

return table.freeze(Colors)
