--[[
	Admin — ระบบแอดมินฝั่ง Server (ตรวจสอบสิทธิ์จริงทุกครั้ง)
	ออกแบบเป็นตาราง Admin.Commands เพื่อให้เพิ่มคำสั่งใหม่ในอนาคตได้ง่าย ๆ

	สิทธิ์แอดมินได้จาก:
	  1) เจ้าของแมพ (CreatorId) หรือยศ Group Owner (>= 250)
	  2) รายชื่อ UserId / Username ใน Config.Admins
	  3) โหมดทดสอบใน Roblox Studio
]]

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Health = require(script.Parent.Health)
local Remotes = require(script.Parent.Remotes)

local Admin = {}

function Admin.IsAdmin(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	if game.CreatorType == Enum.CreatorType.Group and game.CreatorId ~= 0 then
		local ok, groups = pcall(GroupService.GetGroupsAsync, GroupService, player.UserId)
		if ok and type(groups) == "table" then
			for _, group in groups do
				if group.Id == game.CreatorId and (group.Rank or 0) >= 250 then
					return true
				end
			end
		end
	end
	local list = Config.Admins
	if type(list) == "table" then
		local uname = string.lower(player.Name)
		local dname = string.lower(player.DisplayName)
		for _, entry in list do
			if type(entry) == "number" and player.UserId == entry then
				return true
			elseif type(entry) == "string" then
				local target = string.lower(entry)
				if uname == target or dname == target then
					return true
				end
			end
		end
	end
	return false
end

local function reviveFull(target: Player)
	local char = target.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum then
		return false
	end
	local wasDowned = Health.IsDowned(char)
	if wasDowned then
		Health.Revive(target, nil)
	end
	hum.Health = hum.MaxHealth
	return wasDowned
end

-- =========================================================
-- ตารางคำสั่งแอดมิน (เพิ่มคำสั่งใหม่ในอนาคตตรงนี้ได้เลย)
-- =========================================================

Admin.Commands = {
	-- ชุบผู้เล่นที่สลบอยู่ทั้งเซิร์ฟ (พร้อมเลือดเต็ม 100)
	ReviveAll = function(admin: Player)
		local count = 0
		for _, p in Players:GetPlayers() do
			if p.Character and Health.IsDowned(p.Character) then
				reviveFull(p)
				count += 1
				if p ~= admin then
					Remotes.Notify:FireClient(
						p,
						"⚡ แอดมิน "
							.. admin.DisplayName
							.. " ชุบทั้งเซิร์ฟแล้ว!",
						"good"
					)
				end
			end
		end
		if count > 0 then
			Remotes.Notify:FireClient(
				admin,
				"💚 ชุบผู้เล่นทั้งเซิร์ฟแล้ว ("
					.. tostring(count)
					.. " คน)",
				"good"
			)
		else
			Remotes.Notify:FireClient(
				admin,
				"ไม่มีผู้เล่นที่สลบอยู่ในตอนนี้",
				"info"
			)
		end
	end,

	-- ชุบ + รีเลือด 100 & เกราะ 100 ทั้งเซิร์ฟ
	HealAll = function(admin: Player)
		local count = 0
		for _, p in Players:GetPlayers() do
			if p.Character then
				reviveFull(p)
				Health.SetArmor(p, Config.Player.MaxArmor)
				count += 1
				if p ~= admin then
					Remotes.Notify:FireClient(
						p,
						"❤️ แอดมินรีเลือดและเกราะเต็มทั้งเซิร์ฟ!",
						"good"
					)
				end
			end
		end
		Remotes.Notify:FireClient(
			admin,
			"❤️ รีเลือด+เกราะทั้งเซิร์ฟแล้ว ("
				.. tostring(count)
				.. " คน)",
			"good"
		)
	end,

	-- ชุบรายคน
	RevivePlayer = function(admin: Player, target: Player?)
		if not target or not target.Character then
			Remotes.Notify:FireClient(
				admin,
				"ไม่พบตัวผู้เล่นเป้าหมาย",
				"bad"
			)
			return
		end
		reviveFull(target)
		Remotes.Notify:FireClient(admin, "💚 ชุบ " .. target.DisplayName .. " แล้ว", "good")
		if target ~= admin then
			Remotes.Notify:FireClient(
				target,
				"⚡ แอดมิน " .. admin.DisplayName .. " ชุบคุณแล้ว!",
				"good"
			)
		end
	end,
}

local CHAT_ALIASES: { [string]: string } = {
	["/reviveall"] = "ReviveAll",
	["!reviveall"] = "ReviveAll",
	["/healall"] = "HealAll",
	["!healall"] = "HealAll",
}

local function setupPlayer(player: Player)
	local isAdmin = Admin.IsAdmin(player)
	player:SetAttribute("IsAdmin", if isAdmin then true else nil)
	if not isAdmin then
		return
	end
	player.Chatted:Connect(function(msg)
		local lower = string.lower((msg:gsub("^%s+", ""):gsub("%s+$", "")))
		local cmdName = CHAT_ALIASES[lower]
		if cmdName and Admin.Commands[cmdName] then
			Admin.Commands[cmdName](player, nil)
		end
	end)
end

function Admin.Init()
	Remotes.AdminAction.OnServerEvent:Connect(function(player, command, targetUserId)
		if not Admin.IsAdmin(player) then
			return
		end
		if type(command) ~= "string" then
			return
		end
		local fn = Admin.Commands[command]
		if not fn then
			return
		end
		local target: Player? = nil
		if type(targetUserId) == "number" then
			target = Players:GetPlayerByUserId(targetUserId)
		end
		fn(player, target)
	end)

	Players.PlayerAdded:Connect(setupPlayer)
	for _, p in Players:GetPlayers() do
		task.spawn(setupPlayer, p)
	end
end

return Admin
