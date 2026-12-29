--[[
	Remotes — รวม RemoteEvent / RemoteFunction ของเมืองไว้ที่เดียว
	(ฝั่ง Client เรียกชื่อเดียวกันผ่าน Shared.Net)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Net)

return {
	-- Server -> Client
	Sync = Net.Event("Sync"), -- { inv, equipped, money }
	Notify = Net.Event("Notify"), -- (text, kind)
	UseProgress = Net.Event("UseProgress"), -- (duration, label) / (0) = ยกเลิก
	Pose = Net.Event("Pose"), -- (character, poseName, duration) ส่งให้ทุกคน
	HitFx = Net.Event("HitFx"), -- (attackerChar, victimChar, damage, kind)
	Downed = Net.Event("Downed"), -- (isDowned, bleedEndServerTime)
	OpenShop = Net.Event("OpenShop"), -- (items)

	-- Client -> Server
	InvAction = Net.Event("InvAction"), -- (action, a, b)
	Attack = Net.Event("Attack"), -- (targetHint: Model?, aimPoint: Vector3?)
	Dodge = Net.Event("Dodge"),
	Ram = Net.Event("Ram"), -- (active: boolean)
	MoveState = Net.Event("MoveState"), -- (mode: "Sprint" | "Crouch", active: boolean)
	Emote = Net.Event("Emote"), -- (name)
	RequestRespawn = Net.Event("RequestRespawn"),
	BackToLobby = Net.Event("BackToLobby"),
	AdminAction = Net.Event("AdminAction"), -- (command: string, targetUserId: number?)
	Buy = Net.Function("Buy"), -- (itemId, count) -> (ok, message)
}
