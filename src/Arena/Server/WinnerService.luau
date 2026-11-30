--!strict

local WinnerService = {}

function WinnerService.Resolve(activePlayerCount: number, isSoloPractice: boolean, roundNumber: number, standardRoundCount: number): string?
	if isSoloPractice then
		if activePlayerCount == 0 then
			return "PracticeOver"
		end
		if roundNumber >= standardRoundCount then
			return "PracticeComplete"
		end
		return nil
	end

	if activePlayerCount == 0 then
		return "Draw"
	end
	if activePlayerCount == 1 then
		return "Winner"
	end

	return nil
end

return WinnerService
