--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RoomConfig = require(ReplicatedStorage.Config.RoomConfig)
local PlaceConfig = require(ReplicatedStorage.Config.PlaceConfig)

local COLORS = {
	Background = Color3.fromRGB(9, 14, 30),
	Panel = Color3.fromRGB(18, 27, 49),
	PanelLight = Color3.fromRGB(26, 38, 67),
	Cyan = Color3.fromRGB(76, 222, 255),
	Violet = Color3.fromRGB(173, 105, 255),
	Text = Color3.fromRGB(239, 244, 255),
	Muted = Color3.fromRGB(153, 170, 197),
	Red = Color3.fromRGB(255, 108, 121),
}

local LobbyUI = {}

type RoomMember = {
	UserId: number,
	Name: string,
	DisplayName: string,
	IsReady: boolean,
}

type Room = {
	Id: string,
	HostUserId: number,
	HostName: string?,
	Capacity: number,
	CurrentPlayers: number?,
	Visibility: string,
	IsRemote: boolean?,
	Members: { RoomMember },
}

type Profile = {
	Loaded: boolean,
	Coins: number,
	TotalWins: number,
	TotalMatches: number,
	TotalSurvivalRounds: number,
	BestWinStreak: number,
	Settings: {
		MusicEnabled: boolean,
		SoundEffectsEnabled: boolean,
	},
}

type LobbyState = {
	Rooms: { Room },
	CurrentRoom: Room?,
}

type Callbacks = {
	CreateRoom: (number, string) -> (),
	JoinRoom: (string) -> (),
	LeaveRoom: () -> (),
	ToggleReady: () -> (),
	StartMatch: () -> (),
	SetSetting: (string, boolean) -> (),
	Refresh: () -> (),
}

export type Controller = {
	Render: (LobbyState) -> (),
	RenderProfile: (Profile) -> (),
	SetMessage: (string, boolean) -> (),
	SetBusy: (boolean) -> (),
}

local function addCorner(instance: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function addStroke(instance: GuiObject, color: Color3, transparency: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Transparency = transparency
	stroke.Thickness = 1
	stroke.Parent = instance
end

local function makeLabel(
	parent: Instance,
	text: string,
	position: UDim2,
	size: UDim2,
	textSize: number,
	color: Color3,
	bold: boolean?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = position
	label.Size = size
	label.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	label.Text = text
	label.TextColor3 = color
	label.TextSize = textSize
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Parent = parent
	return label
end

local function makeButton(parent: Instance, text: string, size: UDim2): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = true
	button.BackgroundColor3 = COLORS.PanelLight
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamMedium
	button.Size = size
	button.Text = text
	button.TextColor3 = COLORS.Text
	button.TextSize = 14
	button.Parent = parent
	addCorner(button, 8)
	return button
end

local function makePanel(parent: Instance, title: string, height: number): Frame
	local panel = Instance.new("Frame")
	panel.BackgroundColor3 = COLORS.Panel
	panel.BorderSizePixel = 0
	panel.Size = UDim2.new(1, 0, 0, height)
	panel.Parent = parent
	addCorner(panel, 12)
	addStroke(panel, COLORS.Cyan, 0.86)
	makeLabel(panel, title, UDim2.fromOffset(14, 8), UDim2.new(1, -28, 0, 22), 16, COLORS.Text, true)
	return panel
end

local function clearGuiChildren(parent: Instance, keep: Instance)
	for _, child in ipairs(parent:GetChildren()) do
		if child ~= keep then
			child:Destroy()
		end
	end
end

function LobbyUI.new(callbacks: Callbacks): Controller
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screen = Instance.new("ScreenGui")
	screen.Name = "ChromaClashLobby"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = false
	screen.DisplayOrder = 10
	screen.Parent = playerGui

	local root = Instance.new("Frame")
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.BackgroundColor3 = COLORS.Background
	root.BorderSizePixel = 0
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromScale(0.94, 0.9)
	root.Parent = screen
	addCorner(root, 18)
	addStroke(root, COLORS.Violet, 0.48)

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = Vector2.new(920, 820)
	sizeConstraint.MinSize = Vector2.new(310, 400)
	sizeConstraint.Parent = root

	local header = Instance.new("Frame")
	header.BackgroundTransparency = 1
	header.Position = UDim2.fromOffset(22, 12)
	header.Size = UDim2.new(1, -44, 0, 62)
	header.Parent = root

	makeLabel(header, "CHROMA CLASH", UDim2.fromOffset(0, 0), UDim2.new(1, -100, 0, 32), 25, COLORS.Text, true)
	makeLabel(
		header,
		"FIND YOUR COLOUR. BEAT THE CLOCK.",
		UDim2.fromOffset(1, 34),
		UDim2.new(1, -100, 0, 20),
		11,
		COLORS.Cyan
	)
	makeLabel(
		header,
		player.DisplayName,
		UDim2.new(1, -100, 0, 8),
		UDim2.fromOffset(100, 28),
		13,
		COLORS.Muted
	).TextXAlignment = Enum.TextXAlignment.Right

	local messageLabel = makeLabel(
		root,
		"Connecting to lobby...",
		UDim2.new(0, 22, 0, 78),
		UDim2.new(1, -44, 0, 24),
		13,
		COLORS.Cyan
	)

	local content = Instance.new("ScrollingFrame")
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.CanvasSize = UDim2.new()
	content.AutomaticCanvasSize = Enum.AutomaticSize.Y
	content.ScrollBarThickness = 4
	content.ScrollBarImageColor3 = COLORS.Cyan
	content.ScrollingDirection = Enum.ScrollingDirection.Y
	content.Position = UDim2.new(0, 18, 0, 110)
	content.Size = UDim2.new(1, -36, 1, -126)
	content.Parent = root

	local contentPadding = Instance.new("UIPadding")
	contentPadding.PaddingBottom = UDim.new(0, 8)
	contentPadding.PaddingLeft = UDim.new(0, 2)
	contentPadding.PaddingRight = UDim.new(0, 6)
	contentPadding.PaddingTop = UDim.new(0, 2)
	contentPadding.Parent = content

	local contentLayout = Instance.new("UIListLayout")
	contentLayout.Padding = UDim.new(0, 12)
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.Parent = content

	local profilePanel = makePanel(content, "YOUR PROFILE", 142)
	profilePanel.LayoutOrder = 1
	local profileSummary = makeLabel(
		profilePanel,
		"Loading profile...",
		UDim2.fromOffset(14, 36),
		UDim2.new(1, -28, 0, 44),
		12,
		COLORS.Muted
	)
	profileSummary.TextWrapped = true
	local musicButton = makeButton(profilePanel, "MUSIC", UDim2.new(0.48, -18, 0, 34))
	musicButton.Position = UDim2.fromOffset(14, 94)
	local soundButton = makeButton(profilePanel, "SOUND EFFECTS", UDim2.new(0.48, -18, 0, 34))
	soundButton.Position = UDim2.new(0.52, 4, 0, 94)
	local latestProfile: Profile? = nil

	local function renderProfile(profile: Profile)
		latestProfile = profile
		if not profile.Loaded then
			profileSummary.Text = "Profile is loading. Stats and preferences will appear shortly."
			profileSummary.TextColor3 = COLORS.Muted
			musicButton.Text = "MUSIC: ..."
			soundButton.Text = "SOUND: ..."
			musicButton.Active = false
			soundButton.Active = false
			return
		end

		profileSummary.Text = string.format(
			"Coins: %d  •  Wins: %d  •  Matches: %d\nSurvival rounds: %d  •  Best streak: %d",
			profile.Coins,
			profile.TotalWins,
			profile.TotalMatches,
			profile.TotalSurvivalRounds,
			profile.BestWinStreak
		)
		profileSummary.TextColor3 = COLORS.Text
		musicButton.Text = if profile.Settings.MusicEnabled then "MUSIC: ON" else "MUSIC: OFF"
		soundButton.Text = if profile.Settings.SoundEffectsEnabled then "SOUND: ON" else "SOUND: OFF"
		musicButton.Active = true
		soundButton.Active = true
	end

	musicButton.Activated:Connect(function()
		if latestProfile ~= nil and latestProfile.Loaded then
			callbacks.SetSetting("MusicEnabled", not latestProfile.Settings.MusicEnabled)
		end
	end)
	soundButton.Activated:Connect(function()
		if latestProfile ~= nil and latestProfile.Loaded then
			callbacks.SetSetting("SoundEffectsEnabled", not latestProfile.Settings.SoundEffectsEnabled)
		end
	end)

	local createPanel = makePanel(content, "CREATE A ROOM", 234)
	createPanel.LayoutOrder = 2

	local selectedCapacity = RoomConfig.AllowedCapacities[2]
	local selectedVisibility = "Public"
	local capacityButtons: { [number]: TextButton } = {}
	local visibilityButtons: { [string]: TextButton } = {}

	makeLabel(
		createPanel,
		"MAX PLAYERS",
		UDim2.fromOffset(14, 34),
		UDim2.new(1, -28, 0, 18),
		10,
		COLORS.Muted,
		true
	)

	local capacityRow = Instance.new("Frame")
	capacityRow.BackgroundTransparency = 1
	capacityRow.Position = UDim2.fromOffset(14, 54)
	capacityRow.Size = UDim2.new(1, -28, 0, 36)
	capacityRow.Parent = createPanel

	local capacityLayout = Instance.new("UIListLayout")
	capacityLayout.FillDirection = Enum.FillDirection.Horizontal
	capacityLayout.Padding = UDim.new(0, 6)
	capacityLayout.SortOrder = Enum.SortOrder.LayoutOrder
	capacityLayout.Parent = capacityRow

	local function updateCapacityButtons()
		for capacity, button in pairs(capacityButtons) do
			button.BackgroundColor3 = if capacity == selectedCapacity then COLORS.Violet else COLORS.PanelLight
		end
	end

	for _, capacity in ipairs(RoomConfig.AllowedCapacities) do
		local button = makeButton(
			capacityRow,
			tostring(capacity),
			UDim2.new(1 / #RoomConfig.AllowedCapacities, -6, 1, 0)
		)
		capacityButtons[capacity] = button
		button.LayoutOrder = capacity
		button.Activated:Connect(function()
			selectedCapacity = capacity
			updateCapacityButtons()
		end)
	end
	updateCapacityButtons()

	makeLabel(
		createPanel,
		"ROOM VISIBILITY",
		UDim2.fromOffset(14, 94),
		UDim2.new(1, -28, 0, 18),
		10,
		COLORS.Muted,
		true
	)

	local visibilityRow = Instance.new("Frame")
	visibilityRow.BackgroundTransparency = 1
	visibilityRow.Position = UDim2.fromOffset(14, 114)
	visibilityRow.Size = UDim2.new(0.48, -14, 0, 34)
	visibilityRow.Parent = createPanel

	local visibilityLayout = Instance.new("UIListLayout")
	visibilityLayout.FillDirection = Enum.FillDirection.Horizontal
	visibilityLayout.Padding = UDim.new(0, 6)
	visibilityLayout.Parent = visibilityRow

	local function updateVisibilityButtons()
		for visibility, button in pairs(visibilityButtons) do
			button.BackgroundColor3 = if visibility == selectedVisibility then COLORS.Violet else COLORS.PanelLight
		end
	end

	for _, visibility in ipairs({ "Public", "Private" }) do
		local button = makeButton(visibilityRow, visibility, UDim2.new(0.5, -3, 1, 0))
		visibilityButtons[visibility] = button
		button.Activated:Connect(function()
			selectedVisibility = visibility
			updateVisibilityButtons()
		end)
	end
	updateVisibilityButtons()

	local createButton = makeButton(
		createPanel,
		"CREATE ROOM",
		UDim2.new(0.48, -14, 0, 36)
	)
	createButton.Position = UDim2.new(0.52, 0, 0, 114)
	createButton.BackgroundColor3 = COLORS.Cyan
	createButton.TextColor3 = COLORS.Background
	createButton.Font = Enum.Font.GothamBold
	createButton.Activated:Connect(function()
		callbacks.CreateRoom(selectedCapacity, selectedVisibility)
	end)

	local codeBox = Instance.new("TextBox")
	codeBox.BackgroundColor3 = COLORS.PanelLight
	codeBox.BorderSizePixel = 0
	codeBox.ClearTextOnFocus = false
	codeBox.Font = Enum.Font.Gotham
	codeBox.PlaceholderColor3 = COLORS.Muted
	codeBox.PlaceholderText = "12-character room code"
	codeBox.Position = UDim2.new(0, 14, 0, 158)
	codeBox.Size = UDim2.new(0.64, -20, 0, 36)
	codeBox.Text = ""
	codeBox.TextColor3 = COLORS.Text
	codeBox.TextSize = 13
	codeBox.Parent = createPanel
	addCorner(codeBox, 8)
	codeBox:GetPropertyChangedSignal("Text"):Connect(function()
		local filtered = string.upper(string.gsub(codeBox.Text, "[^%w]", ""))
		if codeBox.Text ~= filtered then
			codeBox.Text = filtered
		end
	end)

	local joinCodeButton = makeButton(createPanel, "JOIN CODE", UDim2.new(0.32, -12, 0, 36))
	joinCodeButton.Position = UDim2.new(0.68, 0, 0, 158)
	joinCodeButton.BackgroundColor3 = COLORS.PanelLight
	joinCodeButton.Activated:Connect(function()
		callbacks.JoinRoom(codeBox.Text)
	end)

	local currentPanel = makePanel(content, "YOUR ROOM", 160)
	currentPanel.LayoutOrder = 3
	local roomSummary = makeLabel(
		currentPanel,
		"You're not in a room yet.",
		UDim2.fromOffset(14, 36),
		UDim2.new(1, -28, 0, 24),
		13,
		COLORS.Muted
	)
	local memberSummary = makeLabel(
		currentPanel,
		"",
		UDim2.fromOffset(14, 64),
		UDim2.new(1, -28, 0, 38),
		12,
		COLORS.Text
	)

	local readyButton = makeButton(currentPanel, "READY", UDim2.new(0.32, -20, 0, 34))
	readyButton.TextSize = 11
	readyButton.Position = UDim2.new(0, 14, 1, -46)
	readyButton.Visible = false
	readyButton.Activated:Connect(callbacks.ToggleReady)

	local leaveButton = makeButton(currentPanel, "LEAVE", UDim2.new(0.32, -20, 0, 34))
	leaveButton.TextSize = 11
	leaveButton.Position = UDim2.new(0.34, 4, 1, -46)
	leaveButton.BackgroundColor3 = Color3.fromRGB(75, 38, 55)
	leaveButton.Visible = false
	leaveButton.Activated:Connect(callbacks.LeaveRoom)

	local startButton = makeButton(currentPanel, "START MATCH", UDim2.new(0.32, -20, 0, 34))
	startButton.Position = UDim2.new(0.68, 0, 1, -46)
	startButton.BackgroundColor3 = COLORS.Cyan
	startButton.TextColor3 = COLORS.Background
	startButton.TextSize = 11
	startButton.Visible = false
	startButton.Active = PlaceConfig.ArenaPlaceId > 0
	startButton.AutoButtonColor = PlaceConfig.ArenaPlaceId > 0
	if PlaceConfig.ArenaPlaceId <= 0 then
		startButton.Text = "ARENA UNSET"
	end
	startButton.Activated:Connect(callbacks.StartMatch)

	local browsePanel = makePanel(content, "PUBLIC ROOMS", 310)
	browsePanel.LayoutOrder = 4

	local refreshButton = makeButton(browsePanel, "REFRESH", UDim2.fromOffset(86, 28))
	refreshButton.Position = UDim2.new(1, -100, 0, 6)
	refreshButton.TextSize = 11
	refreshButton.Activated:Connect(callbacks.Refresh)

	local roomList = Instance.new("ScrollingFrame")
	roomList.BackgroundTransparency = 1
	roomList.BorderSizePixel = 0
	roomList.CanvasSize = UDim2.new()
	roomList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	roomList.ScrollBarThickness = 3
	roomList.ScrollBarImageColor3 = COLORS.Cyan
	roomList.ScrollingDirection = Enum.ScrollingDirection.Y
	roomList.Position = UDim2.fromOffset(12, 38)
	roomList.Size = UDim2.new(1, -24, 1, -48)
	roomList.Parent = browsePanel

	local roomListLayout = Instance.new("UIListLayout")
	roomListLayout.Padding = UDim.new(0, 8)
	roomListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	roomListLayout.Parent = roomList

	local function renderRooms(rooms: { Room })
		clearGuiChildren(roomList, roomListLayout)
		if #rooms == 0 then
			local empty = Instance.new("Frame")
			empty.BackgroundTransparency = 1
			empty.Size = UDim2.new(1, -4, 0, 42)
			empty.Parent = roomList
			local emptyLabel = makeLabel(
				empty,
				"No public rooms right now. Create one to get started.",
				UDim2.fromOffset(6, 2),
				UDim2.new(1, -12, 1, -4),
				12,
				COLORS.Muted
			)
			emptyLabel.TextWrapped = true
			return
		end

		for index, room in ipairs(rooms) do
			local card = Instance.new("Frame")
			card.BackgroundColor3 = COLORS.PanelLight
			card.BorderSizePixel = 0
			card.LayoutOrder = index
			card.Size = UDim2.new(1, -4, 0, 62)
			card.Parent = roomList
			addCorner(card, 9)

			makeLabel(
				card,
				string.format("ROOM %s", room.Id),
				UDim2.fromOffset(10, 6),
				UDim2.new(1, -110, 0, 20),
				13,
				COLORS.Text,
				true
			)
			makeLabel(
				card,
				string.format(
					"%s  •  %d/%d players",
					room.HostName or (room.Members[1] and room.Members[1].DisplayName or "Host"),
					room.CurrentPlayers or #room.Members,
					room.Capacity
				),
				UDim2.fromOffset(10, 29),
				UDim2.new(1, -110, 0, 18),
				11,
				COLORS.Muted
			)

			local joinButton = makeButton(card, "JOIN", UDim2.fromOffset(76, 34))
			joinButton.Position = UDim2.new(1, -88, 0.5, -17)
			joinButton.BackgroundColor3 = COLORS.Cyan
			joinButton.TextColor3 = COLORS.Background
			joinButton.TextSize = 12
			joinButton.Activated:Connect(function()
				callbacks.JoinRoom(room.Id)
			end)
		end
	end

	local controller: Controller = {
		SetMessage = function(message, isError)
			messageLabel.Text = message
			messageLabel.TextColor3 = if isError then COLORS.Red else COLORS.Cyan
		end,
		SetBusy = function(isBusy)
			createButton.Active = not isBusy
			createButton.AutoButtonColor = not isBusy
			joinCodeButton.Active = not isBusy
			refreshButton.Active = not isBusy
			readyButton.Active = not isBusy
			leaveButton.Active = not isBusy
			startButton.Active = not isBusy and PlaceConfig.ArenaPlaceId > 0
			startButton.AutoButtonColor = startButton.Active
			musicButton.Active = not isBusy and latestProfile ~= nil and latestProfile.Loaded
			soundButton.Active = not isBusy and latestProfile ~= nil and latestProfile.Loaded
		end,
		RenderProfile = renderProfile,
		Render = function(state)
			renderRooms(state.Rooms)
			local room = state.CurrentRoom
			if room == nil then
				roomSummary.Text = "You're not in a room yet."
				memberSummary.Text = "Choose a public room or create a private one."
				readyButton.Visible = false
				leaveButton.Visible = false
				startButton.Visible = false
				return
			end

			roomSummary.Text = string.format(
				"Code %s  •  %d/%d players  •  %s",
				room.Id,
				room.CurrentPlayers or #room.Members,
				room.Capacity,
				room.Visibility
			)

			local memberLines = {}
			for _, member in ipairs(room.Members) do
				local hostText = if member.UserId == room.HostUserId then " (Host)" else ""
				local readyText = if member.IsReady then "  •  Ready" else ""
				table.insert(memberLines, member.DisplayName .. hostText .. readyText)
			end
			memberSummary.Text = table.concat(memberLines, "    ")
			memberSummary.TextWrapped = true

			local localMember: RoomMember? = nil
			for _, member in ipairs(room.Members) do
				if member.UserId == player.UserId then
					localMember = member
					break
				end
			end
			readyButton.Text = if localMember and localMember.IsReady then "NOT READY" else "READY"
			readyButton.Visible = true
			leaveButton.Visible = true
			local isHost = room.HostUserId == player.UserId
			startButton.Visible = isHost
			startButton.Active = isHost and room.Status == "Waiting" and PlaceConfig.ArenaPlaceId > 0
			startButton.AutoButtonColor = startButton.Active
			if isHost and room.Status ~= "Waiting" then
				startButton.Text = "STARTING"
			elseif PlaceConfig.ArenaPlaceId <= 0 then
				startButton.Text = "ARENA UNSET"
			else
				startButton.Text = "START MATCH"
			end
		end,
	}

	return controller
end

return LobbyUI
