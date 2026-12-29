--[[
	Presence — บอก Lobby ว่าเซิร์ฟนี้มีคนกี่คน + กันคนเข้าผิดทาง
	- ส่งจำนวนคนไป CityDirectory ทุก HeartbeatInterval วิ
	- ถ้าเซิร์ฟนี้ไม่ใช่ Reserved Server (เช่นมีคนกด Join ตรง ๆ) → ส่งกลับ Lobby
	- ถ้าคนเกิน MaxPlayers (ไม่ควรเกิด) → ส่งคนล่าสุดกลับ Lobby
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local CityDirectory = require(ServerScriptService.ServerShared.CityDirectory)

local Presence = {}

local IS_STUDIO = RunService:IsStudio()

local city = CityDirectory.GetCityByPlaceId(game.PlaceId)
	or CityDirectory.GetCityConfig(Config.StudioCityId)
	or Config.Cities[1]
Presence.City = city

local function isReservedServer(): boolean
	return game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
end

-- คืน false ถ้าผู้เล่นคนนี้ถูกส่งกลับ Lobby
function Presence.CheckPlayer(player: Player): boolean
	if IS_STUDIO or Config.LobbyPlaceId == 0 then
		return true
	end
	if not isReservedServer() then
		CityDirectory.TeleportToLobby({ player })
		task.delay(15, function()
			if player.Parent then
				player:Kick("กรุณาเข้าเซิร์ฟผ่านหน้า Lobby")
			end
		end)
		return false
	end
	if #Players:GetPlayers() > city.MaxPlayers then
		CityDirectory.TeleportToLobby({ player })
		return false
	end
	return true
end

local function report()
	local ids = {}
	for _, p in Players:GetPlayers() do
		table.insert(ids, p.UserId)
	end
	CityDirectory.ReportPresence(city.Id, ids, city.MaxPlayers)
end

function Presence.Start()
	ReplicatedStorage:SetAttribute("CityId", city.Id)
	ReplicatedStorage:SetAttribute("CityName", city.Name)
	ReplicatedStorage:SetAttribute("MaxPlayers", city.MaxPlayers)
	ReplicatedStorage:SetAttribute("GameName", Config.GameName)

	task.spawn(function()
		while true do
			report()
			task.wait(Config.Directory.HeartbeatInterval)
		end
	end)
	Players.PlayerAdded:Connect(function()
		task.defer(report)
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(report)
	end)
	game:BindToClose(function()
		-- เซิร์ฟปิด: บอกว่าเหลือ 0 คน
		CityDirectory.ReportPresence(city.Id, {}, city.MaxPlayers)
	end)
end

return Presence
