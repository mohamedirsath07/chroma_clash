--!strict

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Config.GameConfig)
local ColorConfig = require(ReplicatedStorage.Config.ColorConfig)

local TileService = {}
local tileFolder: Folder? = nil
local tiles: { BasePart } = {}
local colorByName: { [string]: Color3 } = {}
local boardHalfRows = 0
local boardHalfColumns = 0

for _, color in ipairs(ColorConfig) do
	colorByName[color.Name] = color.Color
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	position: Vector3,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = true
	part.CanTouch = false
	part.CanQuery = true
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

function TileService.Initialize()
	local existingArena = Workspace:FindFirstChild("ChromaClashArena")
	if existingArena ~= nil then
		existingArena:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "ChromaClashArena"
	folder.Parent = Workspace

	local grid = Instance.new("Folder")
	grid.Name = "Tiles"
	grid.Parent = folder
	tileFolder = grid
	table.clear(tiles)

	local stride = GameConfig.TileSize + GameConfig.TileSpacing
	local spanRows = GameConfig.TileRows * GameConfig.TileSize + (GameConfig.TileRows - 1) * GameConfig.TileSpacing
	local spanColumns = GameConfig.TileColumns * GameConfig.TileSize
		+ (GameConfig.TileColumns - 1) * GameConfig.TileSpacing
	boardHalfRows = spanRows / 2
	boardHalfColumns = spanColumns / 2

	makePart(
		folder,
		"Underfloor",
		Vector3.new(spanRows + 2, 1, spanColumns + 2),
		Vector3.new(0, -1, 0),
		Color3.fromRGB(17, 25, 43),
		Enum.Material.Slate
	)

	for row = 1, GameConfig.TileRows do
		for column = 1, GameConfig.TileColumns do
			local x = (row - (GameConfig.TileRows + 1) / 2) * stride
			local z = (column - (GameConfig.TileColumns + 1) / 2) * stride
			local tile = makePart(
				grid,
				string.format("Tile_%02d_%02d", row, column),
				Vector3.new(GameConfig.TileSize, 1, GameConfig.TileSize),
				Vector3.new(x, 0, z),
				Color3.fromRGB(52, 62, 82),
				Enum.Material.Neon
			)
			tile:SetAttribute("TileColor", "")
			table.insert(tiles, tile)
		end
	end

	local wallHeight = 16
	local wallColor = Color3.fromRGB(27, 38, 63)
	makePart(
		folder,
		"BoundaryNorth",
		Vector3.new(spanRows + 2, wallHeight, 1),
		Vector3.new(0, wallHeight / 2 - 0.5, -boardHalfColumns - 0.5),
		wallColor,
		Enum.Material.Metal
	)
	makePart(
		folder,
		"BoundarySouth",
		Vector3.new(spanRows + 2, wallHeight, 1),
		Vector3.new(0, wallHeight / 2 - 0.5, boardHalfColumns + 0.5),
		wallColor,
		Enum.Material.Metal
	)
	makePart(
		folder,
		"BoundaryWest",
		Vector3.new(1, wallHeight, spanColumns + 2),
		Vector3.new(-boardHalfRows - 0.5, wallHeight / 2 - 0.5, 0),
		wallColor,
		Enum.Material.Metal
	)
	makePart(
		folder,
		"BoundaryEast",
		Vector3.new(1, wallHeight, spanColumns + 2),
		Vector3.new(boardHalfRows + 0.5, wallHeight / 2 - 0.5, 0),
		wallColor,
		Enum.Material.Metal
	)

	makePart(
		folder,
		"SpectatorPlatform",
		Vector3.new(26, 1, 20),
		Vector3.new(0, 18, 0),
		Color3.fromRGB(34, 43, 69),
		Enum.Material.Metal
	)
end

function TileService.SetRoundColors(activeColorNames: { string })
	assert(tileFolder ~= nil, "TileService.Initialize must run before assigning tile colours")
	assert(#activeColorNames > 0, "At least one active player colour is required")
	assert(#tiles >= #activeColorNames * 2, "There must be at least two reachable tiles per player colour")

	local assignments = table.create(#tiles)
	for index = 1, #tiles do
		assignments[index] = activeColorNames[math.random(1, #activeColorNames)]
	end

	local nextIndex = 1
	for _, colorName in ipairs(activeColorNames) do
		assert(colorByName[colorName] ~= nil, string.format("Unknown tile colour: %s", colorName))
		assignments[nextIndex] = colorName
		assignments[nextIndex + 1] = colorName
		nextIndex += 2
	end

	for index = #assignments, 2, -1 do
		local swapIndex = math.random(1, index)
		assignments[index], assignments[swapIndex] = assignments[swapIndex], assignments[index]
	end

	for index, tile in ipairs(tiles) do
		local colorName = assignments[index]
		local color = colorByName[colorName]
		assert(color ~= nil, string.format("Missing colour definition: %s", colorName))
		tile.Color = color
		tile:SetAttribute("TileColor", colorName)
	end
end

function TileService.GetSpawnCFrame(playerIndex: number): CFrame
	assert(#tiles > 0, "TileService.Initialize must run before requesting spawn positions")
	local index = ((playerIndex - 1) % #tiles) + 1
	return CFrame.new(tiles[index].Position + Vector3.new(0, 4, 0))
end

function TileService.GetSpectatorCFrame(playerIndex: number): CFrame
	local column = (playerIndex - 1) % 2
	local row = math.floor((playerIndex - 1) / 2)
	return CFrame.new((column - 0.5) * 6, 22, (row - 1) * 4)
end

function TileService.GetStandingColor(player: Player): string?
	if tileFolder == nil then
		return nil
	end

	local character = player.Character
	if character == nil then
		return nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or humanoid.FloorMaterial == Enum.Material.Air then
		return nil
	end
	if root == nil or not root:IsA("BasePart") then
		return nil
	end

	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(root.Position, Vector3.new(0, -8, 0), raycastParams)
	if result == nil or not result.Instance:IsDescendantOf(tileFolder) then
		return nil
	end

	local colorName = result.Instance:GetAttribute("TileColor")
	if typeof(colorName) ~= "string" or colorName == "" then
		return nil
	end
	return colorName
end

return TileService
