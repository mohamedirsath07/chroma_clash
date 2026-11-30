--!strict

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Config.GameConfig)
local profileStore = DataStoreService:GetDataStore("ChromaClashProfiles_v1")
local schemaVersion = 2
local sessionLeaseSeconds = 120
local maximumAttempts = 5

type Settings = {
	MusicEnabled: boolean,
	SoundEffectsEnabled: boolean,
}

type Profile = {
	SchemaVersion: number,
	Coins: number,
	TotalWins: number,
	TotalMatches: number,
	TotalEliminations: number,
	TotalSurvivalRounds: number,
	CurrentWinStreak: number,
	BestWinStreak: number,
	PurchasedCosmetics: { [string]: boolean },
	EquippedCosmetics: { [string]: string },
	Settings: Settings,
	ProcessedReceipts: { [string]: boolean },
	ProcessedMatches: { [string]: boolean },
	SessionId: string?,
	SessionExpiresAt: number,
}

type MatchResult = {
	MatchId: string,
	IsCompetitive: boolean,
	DidWin: boolean,
	IsDraw: boolean,
	Eliminations: number,
	SurvivalRounds: number,
}

local profiles: { [number]: Profile } = {}
local loadedProfiles: { [number]: boolean } = {}
local locks: { [number]: boolean } = {}
local started = false
local serverSessionId = string.format("%s:%s", game.JobId, HttpService:GenerateGUID(false))

local DataService = {}

local function makeDefaultProfile(): Profile
	return {
		SchemaVersion = schemaVersion,
		Coins = 0,
		TotalWins = 0,
		TotalMatches = 0,
		TotalEliminations = 0,
		TotalSurvivalRounds = 0,
		CurrentWinStreak = 0,
		BestWinStreak = 0,
		PurchasedCosmetics = {},
		EquippedCosmetics = {
			Trail = "None",
			VictoryEffect = "None",
			Emote = "None",
		},
		Settings = {
			MusicEnabled = true,
			SoundEffectsEnabled = true,
		},
		ProcessedReceipts = {},
		ProcessedMatches = {},
		SessionId = nil,
		SessionExpiresAt = 0,
	}
end

local function nonnegativeInteger(value: unknown, fallback: number): number
	if typeof(value) ~= "number" or value < 0 or value % 1 ~= 0 then
		return fallback
	end
	return value
end

local function copyBooleanMap(value: unknown): { [string]: boolean }
	local result: { [string]: boolean } = {}
	if typeof(value) == "table" then
		for key, enabled in pairs(value) do
			if typeof(key) == "string" and enabled == true then
				result[key] = true
			end
		end
	end
	return result
end

local function copyStringMap(value: unknown, defaults: { [string]: string }): { [string]: string }
	local result = table.clone(defaults)
	if typeof(value) == "table" then
		for key, item in pairs(value) do
			if typeof(key) == "string" and typeof(item) == "string" then
				result[key] = item
			end
		end
	end
	return result
end

local function normalizeProfile(value: unknown): Profile
	local profile = makeDefaultProfile()
	if typeof(value) ~= "table" then
		return profile
	end

	local source = value :: { [string]: unknown }
	profile.SchemaVersion = schemaVersion
	profile.Coins = nonnegativeInteger(source.Coins, 0)
	profile.TotalWins = nonnegativeInteger(source.TotalWins, 0)
	profile.TotalMatches = nonnegativeInteger(source.TotalMatches, 0)
	profile.TotalEliminations = nonnegativeInteger(source.TotalEliminations, 0)
	profile.TotalSurvivalRounds =
		nonnegativeInteger(source.TotalSurvivalRounds, nonnegativeInteger(source.SurvivalRounds, 0))
	profile.CurrentWinStreak = nonnegativeInteger(source.CurrentWinStreak, 0)
	profile.BestWinStreak = nonnegativeInteger(source.BestWinStreak, 0)
	profile.PurchasedCosmetics = copyBooleanMap(source.PurchasedCosmetics)
	profile.EquippedCosmetics = copyStringMap(source.EquippedCosmetics, profile.EquippedCosmetics)
	profile.ProcessedReceipts = copyBooleanMap(source.ProcessedReceipts)
	profile.ProcessedMatches = copyBooleanMap(source.ProcessedMatches)

	if typeof(source.Settings) == "table" then
		local settings = source.Settings :: { [string]: unknown }
		profile.Settings.MusicEnabled = settings.MusicEnabled ~= false
		profile.Settings.SoundEffectsEnabled = settings.SoundEffectsEnabled ~= false
	end
	if typeof(source.SessionId) == "string" then
		profile.SessionId = source.SessionId
	end
	profile.SessionExpiresAt = nonnegativeInteger(source.SessionExpiresAt, 0)
	return profile
end

local function cloneProfile(profile: Profile): Profile
	return {
		SchemaVersion = profile.SchemaVersion,
		Coins = profile.Coins,
		TotalWins = profile.TotalWins,
		TotalMatches = profile.TotalMatches,
		TotalEliminations = profile.TotalEliminations,
		TotalSurvivalRounds = profile.TotalSurvivalRounds,
		CurrentWinStreak = profile.CurrentWinStreak,
		BestWinStreak = profile.BestWinStreak,
		PurchasedCosmetics = table.clone(profile.PurchasedCosmetics),
		EquippedCosmetics = table.clone(profile.EquippedCosmetics),
		Settings = table.clone(profile.Settings),
		ProcessedReceipts = table.clone(profile.ProcessedReceipts),
		ProcessedMatches = table.clone(profile.ProcessedMatches),
		SessionId = profile.SessionId,
		SessionExpiresAt = profile.SessionExpiresAt,
	}
end

local function acquireLock(userId: number)
	while locks[userId] do
		task.wait(0.05)
	end
	locks[userId] = true
end

local function releaseLock(userId: number)
	locks[userId] = nil
end

local function dataKey(userId: number): string
	return "player_" .. tostring(userId)
end

local function saveLocked(userId: number, profile: Profile): (boolean, string?)
	local lastError = "Unknown DataStore error"
	for attempt = 1, maximumAttempts do
		local now = os.time()
		local storedProfile = cloneProfile(profile)
		storedProfile.SessionId = serverSessionId
		storedProfile.SessionExpiresAt = now + sessionLeaseSeconds
		local sessionConflict = false
		local invalidRecord = false

		local succeeded, updated = pcall(function()
			return profileStore:UpdateAsync(dataKey(userId), function(rawValue)
				sessionConflict = false
				invalidRecord = false
				if rawValue ~= nil and typeof(rawValue) ~= "table" then
					invalidRecord = true
					return nil
				end

				local current = normalizeProfile(rawValue)
				if
					current.SessionId ~= nil
					and current.SessionId ~= serverSessionId
					and current.SessionExpiresAt > now
				then
					sessionConflict = true
					return nil
				end
				return storedProfile
			end)
		end)

		if succeeded and updated ~= nil then
			profiles[userId] = normalizeProfile(updated)
			return true, nil
		elseif succeeded and sessionConflict then
			lastError = "Profile is still active in another server"
		elseif succeeded and invalidRecord then
			lastError = "Stored profile has an invalid format; refusing to overwrite it"
			break
		elseif succeeded then
			lastError = "Profile save was cancelled because its session lease changed"
		else
			lastError = tostring(updated)
		end

		if attempt < maximumAttempts then
			task.wait(0.5 * 2 ^ (attempt - 1))
		end
	end

	return false, lastError
end

local function releaseSessionLocked(userId: number): (boolean, string?)
	local lastError = "Unknown session release error"
	for attempt = 1, maximumAttempts do
		local succeeded, updated = pcall(function()
			return profileStore:UpdateAsync(dataKey(userId), function(rawValue)
				if typeof(rawValue) ~= "table" then
					return nil
				end
				local current = normalizeProfile(rawValue)
				if current.SessionId ~= serverSessionId then
					return nil
				end
				current.SessionId = nil
				current.SessionExpiresAt = 0
				return current
			end)
		end)
		if succeeded and updated ~= nil then
			return true, nil
		end
		lastError = if succeeded then "Session lease could not be released" else tostring(updated)
		if attempt < maximumAttempts then
			task.wait(0.5 * 2 ^ (attempt - 1))
		end
	end
	return false, lastError
end

local function loadProfile(player: Player)
	if player.Parent ~= Players then
		return
	end
	acquireLock(player.UserId)
	if loadedProfiles[player.UserId] then
		releaseLock(player.UserId)
		return
	end

	local lastError = "Profile load failed"
	for attempt = 1, maximumAttempts do
		local now = os.time()
		local sessionConflict = false
		local invalidRecord = false
		local succeeded, stored = pcall(function()
			return profileStore:UpdateAsync(dataKey(player.UserId), function(rawValue)
				sessionConflict = false
				invalidRecord = false
				if rawValue ~= nil and typeof(rawValue) ~= "table" then
					invalidRecord = true
					return nil
				end

				local profile = normalizeProfile(rawValue)
				if
					profile.SessionId ~= nil
					and profile.SessionId ~= serverSessionId
					and profile.SessionExpiresAt > now
				then
					sessionConflict = true
					return nil
				end
				profile.SessionId = serverSessionId
				profile.SessionExpiresAt = now + sessionLeaseSeconds
				return profile
			end)
		end)

		if succeeded and stored ~= nil then
			profiles[player.UserId] = normalizeProfile(stored)
			loadedProfiles[player.UserId] = true
			player:SetAttribute("ProfileLoaded", true)
			releaseLock(player.UserId)
			return
		elseif succeeded and sessionConflict then
			lastError = "Profile is still active in another server"
		elseif succeeded and invalidRecord then
			lastError = "Stored profile has an invalid format; refusing to overwrite it"
			break
		elseif succeeded then
			lastError = "Profile load was cancelled because its session lease changed"
		else
			lastError = tostring(stored)
		end

		if attempt < maximumAttempts then
			task.wait(0.5 * 2 ^ (attempt - 1))
		end
		if player.Parent ~= Players then
			releaseLock(player.UserId)
			return
		end
	end

	player:SetAttribute("ProfileLoaded", false)
	warn(string.format("Could not load profile for %s (%d): %s", player.Name, player.UserId, lastError))
	releaseLock(player.UserId)
end

local function saveAndRelease(player: Player)
	acquireLock(player.UserId)
	local profile = profiles[player.UserId]
	if profile == nil or not loadedProfiles[player.UserId] then
		releaseLock(player.UserId)
		return
	end

	local saved, saveError = saveLocked(player.UserId, profile)
	if not saved then
		warn(string.format("Could not save profile for %s: %s", player.Name, tostring(saveError)))
		releaseLock(player.UserId)
		return
	end

	local released, releaseError = releaseSessionLocked(player.UserId)
	if not released then
		warn(string.format("Could not release profile session for %s: %s", player.Name, tostring(releaseError)))
		releaseLock(player.UserId)
		return
	end

	profiles[player.UserId] = nil
	loadedProfiles[player.UserId] = nil
	releaseLock(player.UserId)
end

local function snapshot(profile: Profile?, loaded: boolean)
	local data = profile or makeDefaultProfile()
	return {
		Loaded = loaded,
		Coins = data.Coins,
		TotalWins = data.TotalWins,
		TotalMatches = data.TotalMatches,
		TotalEliminations = data.TotalEliminations,
		TotalSurvivalRounds = data.TotalSurvivalRounds,
		BestWinStreak = data.BestWinStreak,
		PurchasedCosmetics = table.clone(data.PurchasedCosmetics),
		EquippedCosmetics = table.clone(data.EquippedCosmetics),
		Settings = table.clone(data.Settings),
	}
end

function DataService.Start()
	if started then
		return
	end
	started = true

	Players.PlayerAdded:Connect(function(player)
		task.spawn(loadProfile, player)
	end)
	Players.PlayerRemoving:Connect(saveAndRelease)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(loadProfile, player)
	end

	task.spawn(function()
		while true do
			task.wait(GameConfig.ProfileSaveIntervalSeconds)
			for userId, profile in pairs(profiles) do
				if loadedProfiles[userId] then
					local player = Players:GetPlayerByUserId(userId)
					if player ~= nil then
						task.spawn(function()
							acquireLock(userId)
							local current = profiles[userId]
							if current ~= nil then
								local saved, saveError = saveLocked(userId, current)
								if not saved then
									warn(string.format("Periodic profile save failed for %d: %s", userId, tostring(saveError)))
								end
							end
							releaseLock(userId)
						end)
					end
				end
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		local finished = Instance.new("BindableEvent")
		for _, player in ipairs(Players:GetPlayers()) do
			pending += 1
			task.spawn(function()
				saveAndRelease(player)
				pending -= 1
				if pending == 0 then
					finished:Fire()
				end
			end)
		end
		if pending > 0 then
			finished.Event:Wait()
		end
		finished:Destroy()
	end)
end

function DataService.GetSnapshot(player: Player)
	return snapshot(profiles[player.UserId], loadedProfiles[player.UserId] == true)
end

function DataService.SetSetting(player: Player, settingName: unknown, value: unknown): (boolean, string)
	if typeof(settingName) ~= "string" or typeof(value) ~= "boolean" then
		return false, "Invalid setting request."
	end
	if settingName ~= "MusicEnabled" and settingName ~= "SoundEffectsEnabled" then
		return false, "Unknown player setting."
	end
	if not loadedProfiles[player.UserId] then
		return false, "Your profile is still loading; try again shortly."
	end

	acquireLock(player.UserId)
	local profile = profiles[player.UserId]
	if profile == nil then
		releaseLock(player.UserId)
		return false, "Your profile is unavailable."
	end

	local updated = cloneProfile(profile)
	updated.Settings[settingName] = value
	local saved, saveError = saveLocked(player.UserId, updated)
	releaseLock(player.UserId)
	if not saved then
		return false, "Could not save that setting: " .. tostring(saveError)
	end
	return true, "Setting saved."
end

function DataService.RecordMatchResult(player: Player, result: MatchResult): (boolean, string, number)
	if not loadedProfiles[player.UserId] then
		return false, "Profile is unavailable; match rewards were not saved.", 0
	end
	if typeof(result.MatchId) ~= "string" or result.MatchId == "" then
		return false, "Invalid match result identifier.", 0
	end

	acquireLock(player.UserId)
	local profile = profiles[player.UserId]
	if profile == nil then
		releaseLock(player.UserId)
		return false, "Profile is unavailable; match rewards were not saved.", 0
	end
	if profile.ProcessedMatches[result.MatchId] then
		releaseLock(player.UserId)
		return true, "Match result was already processed.", 0
	end

	local updated = cloneProfile(profile)
	updated.TotalMatches += 1
	updated.TotalEliminations += nonnegativeInteger(result.Eliminations, 0)
	updated.TotalSurvivalRounds += nonnegativeInteger(result.SurvivalRounds, 0)
	local reward = 0
	if result.IsCompetitive then
		if result.DidWin then
			updated.TotalWins += 1
			updated.CurrentWinStreak += 1
			updated.BestWinStreak = math.max(updated.BestWinStreak, updated.CurrentWinStreak)
			reward = GameConfig.CompetitiveWinRewardCoins
		elseif result.IsDraw then
			updated.CurrentWinStreak = 0
			reward = GameConfig.DrawRewardCoins
		else
			updated.CurrentWinStreak = 0
			reward = GameConfig.CompetitiveParticipationRewardCoins
		end
	end
	updated.Coins += reward
	updated.ProcessedMatches[result.MatchId] = true

	local saved, saveError = saveLocked(player.UserId, updated)
	releaseLock(player.UserId)
	if not saved then
		return false, "Could not save match result: " .. tostring(saveError), 0
	end
	return true, "Match result saved.", reward
end

function DataService.ApplyReceipt(player: Player, purchaseId: unknown, coinAmount: number): (boolean, string)
	if typeof(purchaseId) ~= "string" or purchaseId == "" then
		return false, "Invalid purchase receipt."
	end
	if not loadedProfiles[player.UserId] then
		return false, "Profile is not loaded yet."
	end

	acquireLock(player.UserId)
	local profile = profiles[player.UserId]
	if profile == nil then
		releaseLock(player.UserId)
		return false, "Profile is unavailable."
	end
	if profile.ProcessedReceipts[purchaseId] then
		releaseLock(player.UserId)
		return true, "Purchase receipt was already processed."
	end

	local updated = cloneProfile(profile)
	updated.Coins += nonnegativeInteger(coinAmount, 0)
	updated.ProcessedReceipts[purchaseId] = true
	local saved, saveError = saveLocked(player.UserId, updated)
	releaseLock(player.UserId)
	if not saved then
		return false, "Could not save purchase receipt: " .. tostring(saveError)
	end
	return true, "Purchase granted."
end

function DataService.SaveAll()
	local players = Players:GetPlayers()
	for _, player in ipairs(players) do
		task.spawn(saveAndRelease, player)
	end
end

return DataService
