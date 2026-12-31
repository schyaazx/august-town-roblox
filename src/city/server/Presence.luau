--[[
	Presence — บอก Lobby ว่าเซิร์ฟนี้มีคนกี่คน + ระบุตัวตนเซิร์ฟเมื่อใช้ CityPlaceId ร่วมกัน
	- เช็คว่าตัวเองเป็นเซิร์ฟไหนจาก:
	  1) PlaceId แยกไม่ซ้ำกัน
	  2) PrivateServerId (lookup จาก DataStore SaimaiCityAccess_v2)
	  3) TeleportData.cityId ของผู้เล่นคนแรกที่เข้ามา
	- ส่งจำนวนคนไป CityDirectory ทุก HeartbeatInterval วิ
	- บังคับส่งกลับ Lobby เฉพาะเมื่อ Config.RequireReservedServer = true
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local CityDirectory = require(ServerScriptService.ServerShared.CityDirectory)

local Presence = {}

local IS_STUDIO = RunService:IsStudio()

local uniqueCity = CityDirectory.GetUniqueCityByPlaceId(game.PlaceId)
local cityResolved = uniqueCity ~= nil
local city = uniqueCity or CityDirectory.GetCityConfig(Config.StudioCityId) or Config.Cities[1]
Presence.City = city

local function applyAttributes()
	ReplicatedStorage:SetAttribute("CityId", city.Id)
	ReplicatedStorage:SetAttribute("CityName", city.Name)
	ReplicatedStorage:SetAttribute("MaxPlayers", city.MaxPlayers)
	ReplicatedStorage:SetAttribute("GameName", Config.GameName)
end

function Presence.SetCity(newCity: any)
	if not newCity then
		return
	end
	local changed = (city.Id ~= newCity.Id)
	city = newCity
	cityResolved = true
	Presence.City = newCity
	applyAttributes()
	if changed then
		print(
			"[Presence] อัปเดตตัวตนเซิร์ฟเป็น",
			city.Name,
			"(Id:",
			city.Id,
			")"
		)
	end
end

local function isReservedServer(): boolean
	return game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
end

local function report()
	local ids = {}
	local infos = {}
	for _, p in Players:GetPlayers() do
		table.insert(ids, p.UserId)
		table.insert(infos, {
			id = p.UserId,
			name = p.Name,
			isAdmin = p:GetAttribute("IsAdmin") == true,
		})
	end
	CityDirectory.ReportPresence(city.Id, ids, city.MaxPlayers, infos)
end

-- คืน false ถ้าผู้เล่นคนนี้ถูกส่งกลับ Lobby
function Presence.CheckPlayer(player: Player): boolean
	-- ถ้าหลายเซิร์ฟใช้ CityPlaceId เดียวกัน ให้อ่าน cityId จาก TeleportData ของผู้เล่นคนแรก
	if not cityResolved then
		local ok, joinData = pcall(function()
			return player:GetJoinData()
		end)
		if ok and type(joinData) == "table" and type(joinData.TeleportData) == "table" then
			local tdCityId = joinData.TeleportData.cityId
			if type(tdCityId) == "number" then
				local found = CityDirectory.GetCityConfig(tdCityId)
				if found then
					Presence.SetCity(found)
					task.defer(report)
				end
			end
		end
	end

	if IS_STUDIO or Config.LobbyPlaceId == 0 then
		return true
	end
	if Config.RequireReservedServer == true and not isReservedServer() then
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

function Presence.Start()
	applyAttributes()

	if not cityResolved and not IS_STUDIO and game.PrivateServerId ~= "" then
		task.spawn(function()
			local mappedId = CityDirectory.GetCityIdByPrivateServerId(game.PrivateServerId)
			if mappedId then
				local found = CityDirectory.GetCityConfig(mappedId)
				if found then
					Presence.SetCity(found)
					report()
				end
			end
		end)
	end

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
