--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local winsStore = DataStoreService:GetOrderedDataStore("ChromaClashWins_v1")
local coinsStore = DataStoreService:GetOrderedDataStore("ChromaClashCoins_v1")

local LeaderboardService = {}

function LeaderboardService.UpdatePlayer(userId: number, wins: number, coins: number)
	local key = tostring(userId)
	local winsSaved, winsError = pcall(function()
		winsStore:SetAsync(key, wins)
	end)
	if not winsSaved then
		warn(string.format("Could not update wins leaderboard for %d: %s", userId, tostring(winsError)))
	end

	local coinsSaved, coinsError = pcall(function()
		coinsStore:SetAsync(key, coins)
	end)
	if not coinsSaved then
		warn(string.format("Could not update coins leaderboard for %d: %s", userId, tostring(coinsError)))
	end

	return winsSaved and coinsSaved
end

function LeaderboardService.GetTop(category: unknown, requestedCount: unknown)
	if category ~= "Wins" and category ~= "Coins" then
		return nil, "Choose Wins or Coins."
	end
	if typeof(requestedCount) ~= "number" or requestedCount % 1 ~= 0 then
		return nil, "Leaderboard count must be a whole number."
	end

	local count = math.clamp(requestedCount, 1, 50)
	local store = if category == "Wins" then winsStore else coinsStore
	local succeeded, pages = pcall(function()
		return store:GetSortedAsync(false, count)
	end)
	if not succeeded then
		local message = "Could not load the leaderboard: " .. tostring(pages)
		warn(message)
		return nil, message
	end

	local results = {}
	for _, entry in ipairs(pages:GetCurrentPage()) do
		local userId = tonumber(entry.key)
		if userId ~= nil then
			local name = tostring(userId)
			local nameSucceeded, resolvedName = pcall(function()
				return Players:GetNameFromUserIdAsync(userId)
			end)
			if nameSucceeded then
				name = resolvedName
			else
				warn(string.format("Could not resolve leaderboard name for %d: %s", userId, tostring(resolvedName)))
			end
			table.insert(results, {
				UserId = userId,
				Name = name,
				Value = entry.value,
			})
		end
	end

	return results, nil
end

return LeaderboardService
