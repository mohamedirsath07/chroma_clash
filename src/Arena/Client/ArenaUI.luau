--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ColorConfig = require(ReplicatedStorage.Config.ColorConfig)

type PlayerState = {
	UserId: number,
	DisplayName: string,
	ColorName: string,
	Status: string,
	Eliminations: number,
}

type MatchState = {
	Phase: string,
	RoundNumber: number,
	StandardRoundCount: number,
	IsSuddenDeath: boolean,
	IsSoloPractice: boolean,
	RemainingSeconds: number,
	Message: string,
	Players: { PlayerState },
}

export type Controller = {
	Render: (MatchState) -> (),
	SetMessage: (string) -> (),
}

local PALETTE = {
	Background = Color3.fromRGB(9, 14, 30),
	Panel = Color3.fromRGB(17, 26, 48),
	Text = Color3.fromRGB(241, 245, 255),
	Muted = Color3.fromRGB(170, 183, 207),
	Cyan = Color3.fromRGB(76, 222, 255),
}
local PlaceConfig = require(ReplicatedStorage.Config.PlaceConfig)

local colorByName: { [string]: Color3 } = {}
for _, color in ipairs(ColorConfig) do
	colorByName[color.Name] = color.Color
end

local ArenaUI = {}

local function makeLabel(parent: Instance, size: UDim2, position: UDim2, textSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Position = position
	label.Size = size
	label.TextColor3 = PALETTE.Text
	label.TextSize = textSize
	label.TextWrapped = true
	label.Parent = parent
	return label
end

local function makePanel(parent: Instance, size: UDim2, position: UDim2): Frame
	local panel = Instance.new("Frame")
	panel.BackgroundColor3 = PALETTE.Panel
	panel.BackgroundTransparency = 0.1
	panel.BorderSizePixel = 0
	panel.Position = position
	panel.Size = size
	panel.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = panel
	return panel
end

function ArenaUI.new(onReturnToLobby: () -> ()): Controller
	local screen = Instance.new("ScreenGui")
	screen.Name = "ChromaClashArena"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = false
	screen.DisplayOrder = 10
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local roundPanel = makePanel(screen, UDim2.new(0.42, 0, 0, 58), UDim2.new(0.5, 0, 0.025, 0))
	roundPanel.AnchorPoint = Vector2.new(0.5, 0)
	local roundLabel = makeLabel(roundPanel, UDim2.new(1, -24, 1, -12), UDim2.fromOffset(12, 6), 20)
	roundLabel.TextXAlignment = Enum.TextXAlignment.Center
	roundLabel.Text = "CHROMA CLASH"

	local colorPanel = makePanel(screen, UDim2.new(0.3, 0, 0, 96), UDim2.new(0.5, 0, 0.105, 0))
	colorPanel.AnchorPoint = Vector2.new(0.5, 0)
	local colorLabel = makeLabel(colorPanel, UDim2.new(1, -20, 1, -16), UDim2.fromOffset(10, 8), 18)
	colorLabel.TextXAlignment = Enum.TextXAlignment.Center
	colorLabel.Text = "WAITING FOR YOUR COLOUR"

	local colorSizeConstraint = Instance.new("UISizeConstraint")
	colorSizeConstraint.MaxSize = Vector2.new(500, 96)
	colorSizeConstraint.MinSize = Vector2.new(250, 96)
	colorSizeConstraint.Parent = colorPanel

	local countdownLabel = makeLabel(
		screen,
		UDim2.new(0.24, 0, 0, 96),
		UDim2.new(0.5, 0, 0.24, 0),
		58
	)
	countdownLabel.AnchorPoint = Vector2.new(0.5, 0)
	countdownLabel.TextXAlignment = Enum.TextXAlignment.Center
	countdownLabel.TextStrokeTransparency = 0.55
	local countdownSizeConstraint = Instance.new("UISizeConstraint")
	countdownSizeConstraint.MaxSize = Vector2.new(240, 96)
	countdownSizeConstraint.MinSize = Vector2.new(100, 96)
	countdownSizeConstraint.Parent = countdownLabel

	local messagePanel = makePanel(screen, UDim2.new(0.56, 0, 0, 54), UDim2.new(0.5, 0, 0.39, 0))
	messagePanel.AnchorPoint = Vector2.new(0.5, 0)
	local messageLabel = makeLabel(messagePanel, UDim2.new(1, -24, 1, -10), UDim2.fromOffset(12, 5), 15)
	messageLabel.TextColor3 = PALETTE.Cyan
	messageLabel.TextXAlignment = Enum.TextXAlignment.Center

	local returnButton = Instance.new("TextButton")
	returnButton.AnchorPoint = Vector2.new(0.5, 0)
	returnButton.BackgroundColor3 = PALETTE.Cyan
	returnButton.BorderSizePixel = 0
	returnButton.Font = Enum.Font.GothamBold
	returnButton.Position = UDim2.new(0.5, 0, 0.49, 0)
	returnButton.Size = UDim2.fromOffset(200, 42)
	returnButton.Text = if PlaceConfig.LobbyPlaceId > 0 then "RETURN TO LOBBY" else "LOBBY PLACE UNSET"
	returnButton.TextColor3 = PALETTE.Background
	returnButton.TextSize = 13
	returnButton.Visible = false
	returnButton.Active = PlaceConfig.LobbyPlaceId > 0
	returnButton.AutoButtonColor = PlaceConfig.LobbyPlaceId > 0
	returnButton.Parent = screen
	local returnCorner = Instance.new("UICorner")
	returnCorner.CornerRadius = UDim.new(0, 8)
	returnCorner.Parent = returnButton
	returnButton.Activated:Connect(onReturnToLobby)

	local rosterPanel = makePanel(screen, UDim2.new(0.32, 0, 0.32, 0), UDim2.new(0, 12, 0.64, 0))
	local rosterSizeConstraint = Instance.new("UISizeConstraint")
	rosterSizeConstraint.MaxSize = Vector2.new(420, 320)
	rosterSizeConstraint.MinSize = Vector2.new(250, 150)
	rosterSizeConstraint.Parent = rosterPanel
	local rosterTitle = makeLabel(rosterPanel, UDim2.new(1, -20, 0, 24), UDim2.fromOffset(10, 8), 13)
	rosterTitle.Text = "PLAYERS"

	local rosterList = Instance.new("Frame")
	rosterList.BackgroundTransparency = 1
	rosterList.Position = UDim2.fromOffset(10, 38)
	rosterList.Size = UDim2.new(1, -20, 1, -48)
	rosterList.Parent = rosterPanel
	local rosterLayout = Instance.new("UIListLayout")
	rosterLayout.Padding = UDim.new(0, 4)
	rosterLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rosterLayout.Parent = rosterList

	local roundSizeConstraint = Instance.new("UISizeConstraint")
	roundSizeConstraint.MaxSize = Vector2.new(580, 120)
	roundSizeConstraint.MinSize = Vector2.new(250, 58)
	roundSizeConstraint.Parent = roundPanel

	local controller: Controller = {
		SetMessage = function(message)
			messageLabel.Text = message
		end,
		Render = function(state)
			if state.IsSuddenDeath then
				roundLabel.Text = string.format("SUDDEN DEATH  •  ROUND %d", state.RoundNumber)
			elseif state.RoundNumber > 0 then
				roundLabel.Text = string.format("ROUND %d / %d", state.RoundNumber, state.StandardRoundCount)
			else
				roundLabel.Text = if state.IsSoloPractice then "SOLO PRACTICE" else "MATCH STARTING"
			end

			local localState = nil
			for _, playerState in ipairs(state.Players) do
				if playerState.UserId == Players.LocalPlayer.UserId then
					localState = playerState
					break
				end
			end

			if localState == nil then
				colorPanel.BackgroundColor3 = PALETTE.Panel
				colorLabel.Text = "SPECTATING"
			elseif localState.Status == "Winner" then
				colorPanel.BackgroundColor3 = colorByName[localState.ColorName] or PALETTE.Panel
				colorLabel.Text = "WINNER\n" .. string.upper(localState.ColorName)
			elseif localState.Status == "PracticeComplete" then
				colorPanel.BackgroundColor3 = colorByName[localState.ColorName] or PALETTE.Panel
				colorLabel.Text = "PRACTICE COMPLETE\n" .. string.upper(localState.ColorName)
			elseif localState.Status ~= "Active" then
				colorPanel.BackgroundColor3 = PALETTE.Panel
				colorLabel.Text = "ELIMINATED  •  SPECTATING"
			else
				colorPanel.BackgroundColor3 = colorByName[localState.ColorName] or PALETTE.Panel
				colorLabel.Text = "YOUR COLOUR\n" .. string.upper(localState.ColorName)
			end
			colorLabel.TextColor3 = if localState and localState.ColorName == "Yellow"
				then PALETTE.Background
				else PALETTE.Text

			if state.Phase == "Survival" or state.Phase == "Positioning" or state.Phase == "MatchStarting" then
				countdownLabel.Text = tostring(state.RemainingSeconds)
			elseif state.Phase == "Validation" then
				countdownLabel.Text = "..."
			else
				countdownLabel.Text = ""
			end
			messageLabel.Text = state.Message
			returnButton.Visible = state.Phase == "Finished"

			for _, child in ipairs(rosterList:GetChildren()) do
				if child:IsA("TextLabel") then
					child:Destroy()
				end
			end
			for index, playerState in ipairs(state.Players) do
				local row = makeLabel(
					rosterList,
					UDim2.new(1, 0, 0, 24),
					UDim2.new(),
					11
				)
				row.LayoutOrder = index
				row.TextXAlignment = Enum.TextXAlignment.Left
				local status = if playerState.Status == "Active" then "ACTIVE" else string.upper(playerState.Status)
				row.Text = string.format("%s  •  %s  •  %s", playerState.DisplayName, playerState.ColorName, status)
				row.TextColor3 = colorByName[playerState.ColorName] or PALETTE.Muted
			end
		end,
	}

	return controller
end

return ArenaUI
