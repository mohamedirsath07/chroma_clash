--!strict

type MovementSettings = {
	WalkSpeed: number,
	JumpPower: number,
	JumpHeight: number,
	AutoRotate: boolean,
}

local EliminationService = {}
local savedMovement: { [number]: MovementSettings } = {}

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	if character == nil then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

function EliminationService.SetFrozen(player: Player, frozen: boolean)
	local humanoid = getHumanoid(player)
	if humanoid == nil then
		return
	end

	if frozen then
		if savedMovement[player.UserId] == nil then
			savedMovement[player.UserId] = {
				WalkSpeed = humanoid.WalkSpeed,
				JumpPower = humanoid.JumpPower,
				JumpHeight = humanoid.JumpHeight,
				AutoRotate = humanoid.AutoRotate,
			}
		end
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
		humanoid.AutoRotate = false
		return
	end

	local settings = savedMovement[player.UserId]
	if settings ~= nil then
		humanoid.WalkSpeed = settings.WalkSpeed
		humanoid.JumpPower = settings.JumpPower
		humanoid.JumpHeight = settings.JumpHeight
		humanoid.AutoRotate = settings.AutoRotate
		savedMovement[player.UserId] = nil
	end
end

function EliminationService.MoveToSpectator(player: Player, destination: CFrame)
	EliminationService.SetFrozen(player, true)
	local character = player.Character
	if character ~= nil then
		character:PivotTo(destination)
	end
end

function EliminationService.Clear(player: Player)
	savedMovement[player.UserId] = nil
end

return EliminationService
