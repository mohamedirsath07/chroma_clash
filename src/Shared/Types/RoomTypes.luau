--!strict

export type RoomStatus =
	"Creating"
	| "Waiting"
	| "Countdown"
	| "Starting"
	| "InProgress"
	| "Completed"
	| "Cancelled"
	| "Expired"

export type RoomVisibility = "Public" | "Private"

export type RoomMember = {
	UserId: number,
	DisplayName: string,
	IsReady: boolean,
}

export type Room = {
	Id: string,
	HostUserId: number,
	Capacity: number,
	Visibility: RoomVisibility,
	Status: RoomStatus,
	Members: { RoomMember },
	CreatedAt: number,
}

return {}
