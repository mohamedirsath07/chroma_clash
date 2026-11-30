--!strict

local GameConfig = {
	GameName = "CHROMA CLASH",
	MaximumPlayers = 6,
	MaximumStandardRounds = 5,
	ArenaRosterWaitSeconds = 8,
	ProfileSaveIntervalSeconds = 60,
	SurvivalDurationSeconds = 5,
	PositioningDurationSeconds = 3,
	PreparationDurationSeconds = 5,
	EliminationPauseSeconds = 2,
	RoundAnnouncementSeconds = 1,
	TileRows = 10,
	TileColumns = 10,
	TileSize = 8,
	TileSpacing = 0.35,
	CompetitiveWinRewardCoins = 100,
	CompetitiveParticipationRewardCoins = 10,
	DrawRewardCoins = 5,
}

return table.freeze(GameConfig)
