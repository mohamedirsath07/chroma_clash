--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Config.GameConfig)
local ColorService = require(script.Parent.ColorService)
local EliminationService = require(script.Parent.EliminationService)
local TileService = require(script.Parent.TileService)
local WinnerService = require(script.Parent.WinnerService)
local DataService = require(script.Parent.SharedServices.DataService)
local LeaderboardService = require(script.Parent.SharedServices.LeaderboardService)

type Member = {
	Player: Player,
	UserId: number,
	DisplayName: string,
	ColorName: string,
	Status: string,
	Eliminations: number,
	SurvivalRounds: number,
	Index: number,
	CharacterConnection: RBXScriptConnection?,
}

local RoundService = {}
local membersByUserId: { [number]: Member } = {}
local memberOrder: { Member } = {}
local stateRemote: RemoteEvent? = nil
local removalConnection: RBXScriptConnection? = nil
local currentRound = 0
local isSoloPractice = false
local matchStarted = false
local currentPhase = "Waiting"
local currentMessage = "Waiting for players..."
local remainingSeconds = 0

local function getActiveMembers(): { Member }
	local active = {}
	for _, member in ipairs(memberOrder) do
		if member.Status == "Active" and member.Player.Parent == Players then
			table.insert(active, member)
		end
	end
	return active
end

local function buildState()
	local playerStates = {}
	for _, member in ipairs(memberOrder) do
		table.insert(playerStates, {
			UserId = member.UserId,
			DisplayName = member.DisplayName,
			ColorName = member.ColorName,
			Status = member.Status,
			Eliminations = member.Eliminations,
		})
	end

	return {
		Phase = currentPhase,
		RoundNumber = currentRound,
		StandardRoundCount = GameConfig.MaximumStandardRounds,
		IsSuddenDeath = currentRound > GameConfig.MaximumStandardRounds,
		IsSoloPractice = isSoloPractice,
		RemainingSeconds = remainingSeconds,
		Message = currentMessage,
		Players = playerStates,
	}
end

local function publish(phase: string, message: string, seconds: number?)
	currentPhase = phase
	currentMessage = message
	remainingSeconds = seconds or 0
	local remote = stateRemote
	if remote ~= nil then
		remote:FireAllClients(buildState())
	end
end

local function moveToSpectator(member: Member)
	EliminationService.MoveToSpectator(
		member.Player,
		TileService.GetSpectatorCFrame(member.Index)
	)
end

local function onCharacterAdded(member: Member, character: Model)
	task.defer(function()
		if character.Parent == nil then
			return
		end

		if member.Status == "Active" then
			member.Status = "Eliminated"
			member.Eliminations += 1
		end
		moveToSpectator(member)
		publish("Eliminated", member.DisplayName .. " is spectating.")
	end)
end

local function startRoundCountdown(phase: string, duration: number, message: string)
	local deadline = os.clock() + duration
	local previousSeconds = -1

	while true do
		local seconds = math.max(0, math.ceil(deadline - os.clock()))
		if seconds ~= previousSeconds then
			previousSeconds = seconds
			publish(phase, message, seconds)
		end
		if seconds == 0 then
			return
		end
		task.wait(math.min(0.1, deadline - os.clock()))
	end
end

local function playRound()
	currentRound += 1
	local active = getActiveMembers()
	if #active == 0 then
		return
	end

	local activeColors = {}
	for _, member in ipairs(active) do
		table.insert(activeColors, member.ColorName)
	end
	TileService.SetRoundColors(activeColors)

	local roundName = if currentRound > GameConfig.MaximumStandardRounds
		then string.format("SUDDEN DEATH %d", currentRound - GameConfig.MaximumStandardRounds)
		else string.format("ROUND %d", currentRound)
	publish("Positioning", roundName .. " - get ready.")
	startRoundCountdown(
		"Positioning",
		GameConfig.PositioningDurationSeconds,
		roundName .. " - find your tile."
	)

	publish("Announcement", "Find the tile matching your assigned colour.", GameConfig.RoundAnnouncementSeconds)
	task.wait(GameConfig.RoundAnnouncementSeconds)

	startRoundCountdown(
		"Survival",
		GameConfig.SurvivalDurationSeconds,
		"Move to a tile matching your colour!"
	)

	active = getActiveMembers()
	for _, member in ipairs(active) do
		EliminationService.SetFrozen(member.Player, true)
	end
	publish("Validation", "Checking tile positions...")

	for _, member in ipairs(active) do
		if member.Status == "Active" then
			local standingColor = TileService.GetStandingColor(member.Player)
			if standingColor == member.ColorName then
				EliminationService.SetFrozen(member.Player, false)
			else
				member.Status = "Eliminated"
				member.Eliminations += 1
				moveToSpectator(member)
			end
		end
	end

	local survivors = getActiveMembers()
	local survivorNames = {}
	for _, member in ipairs(survivors) do
		member.SurvivalRounds += 1
		table.insert(survivorNames, member.DisplayName)
	end
	local message = if #survivors == 0
		then "No players survived this round."
		else "Still in: " .. table.concat(survivorNames, ", ")
	publish("RoundComplete", message)
	task.wait(GameConfig.EliminationPauseSeconds)
end

local function finish(outcome: string, matchId: string)
	local active = getActiveMembers()
	local finishedMessage: string
	if outcome == "Winner" then
		local winner = active[1]
		if winner ~= nil then
			winner.Status = "Winner"
		end
		finishedMessage = if winner then winner.DisplayName .. " wins!" else "Match finished."
	elseif outcome == "Draw" then
		finishedMessage = "It's a draw - no players remain."
	elseif outcome == "PracticeComplete" then
		for _, member in ipairs(active) do
			member.Status = "PracticeComplete"
		end
		finishedMessage = "Practice complete! You survived all five rounds."
	else
		finishedMessage = "Practice over. Try again!"
	end

	for _, member in ipairs(memberOrder) do
		if member.Player.Parent == Players then
			local saved, message = DataService.RecordMatchResult(member.Player, {
				MatchId = matchId,
				IsCompetitive = not isSoloPractice,
				DidWin = member.Status == "Winner",
				IsDraw = outcome == "Draw",
				Eliminations = member.Eliminations,
				SurvivalRounds = member.SurvivalRounds,
			})
			if not saved then
				warn(string.format("Could not save match result for %s: %s", member.Player.Name, message))
			else
				local profile = DataService.GetSnapshot(member.Player)
				if profile.Loaded then
					LeaderboardService.UpdatePlayer(member.UserId, profile.TotalWins, profile.Coins)
				end
			end
		end
	end

	publish("Finished", finishedMessage)
	for _, member in ipairs(memberOrder) do
		if member.Status == "Active" or member.Status == "Winner" or member.Status == "PracticeComplete" then
			EliminationService.SetFrozen(member.Player, true)
		end
	end
end

local function removePlayer(player: Player)
	local member = membersByUserId[player.UserId]
	if member == nil then
		return
	end

	member.Status = "Disconnected"
	EliminationService.Clear(player)
	publish(currentPhase, member.DisplayName .. " disconnected.")
end

function RoundService.Start(players: { Player }, remote: RemoteEvent, matchId: string)
	assert(not matchStarted, "A match is already running in this server")
	assert(#players > 0, "A match requires at least one player")
	assert(#players <= GameConfig.MaximumPlayers, "The roster exceeds the configured player limit")
	matchStarted = true
	stateRemote = remote
	isSoloPractice = #players == 1
	currentRound = 0
	table.clear(membersByUserId)
	table.clear(memberOrder)

	local assignments = ColorService.AssignPlayers(players)
	for index, player in ipairs(players) do
		local assignedColor = assignments[player.UserId]
		assert(assignedColor ~= nil, "A player has no assigned colour")
		local member: Member = {
			Player = player,
			UserId = player.UserId,
			DisplayName = player.DisplayName,
			ColorName = assignedColor.Name,
			Status = "Active",
			Eliminations = 0,
			SurvivalRounds = 0,
			Index = index,
			CharacterConnection = nil,
		}
		membersByUserId[player.UserId] = member
		table.insert(memberOrder, member)

		local character = player.Character
		if character ~= nil then
			character:PivotTo(TileService.GetSpawnCFrame(index))
		else
			member.Status = "Eliminated"
		end
		member.CharacterConnection = player.CharacterAdded:Connect(function(newCharacter)
			onCharacterAdded(member, newCharacter)
		end)
	end

	removalConnection = Players.PlayerRemoving:Connect(removePlayer)

	local modeText = if isSoloPractice then "Solo practice" else "Match starting"
	startRoundCountdown("MatchStarting", GameConfig.PreparationDurationSeconds, modeText)

	while true do
		playRound()
		local outcome = WinnerService.Resolve(
			#getActiveMembers(),
			isSoloPractice,
			currentRound,
			GameConfig.MaximumStandardRounds
		)
		if outcome ~= nil then
			finish(outcome, matchId)
			break
		end
	end

	if removalConnection ~= nil then
		removalConnection:Disconnect()
		removalConnection = nil
	end
	for _, member in ipairs(memberOrder) do
		if member.CharacterConnection ~= nil then
			member.CharacterConnection:Disconnect()
			member.CharacterConnection = nil
		end
	end
end

function RoundService.GetState()
	return buildState()
end

function RoundService.IsFinished(): boolean
	return currentPhase == "Finished"
end

return RoundService
