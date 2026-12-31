--[[
	DestPresence — สคริปต์ฝั่ง Server แบบเบา ๆ (ไม่มีระบบต่อสู้)
	สำหรับใส่ใน Place ปลายทาง (ServerScriptService) เพื่อส่งจำนวนคนและรายชื่อ/รูปหัว
	กลับไปยังหน้า Server Portal (Lobby) ให้วงแหวนและปุ่ม "รายชื่อ" อัปเดตสด
]]

local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local DEFAULT_CITY_ID = 101 -- ค่าเริ่มต้นถ้าทดสอบใน Studio หรือไม่พบ TeleportData
local MAX_PLAYERS = 50
local HEARTBEAT_INTERVAL = 5
local KEY_TTL = 3600

if RunService:IsStudio() then
	return
end

local cityMap = MemoryStoreService:GetHashMap("SaimaiCities_v1")
local accessStore = DataStoreService:GetDataStore("SaimaiCityAccess_v2")

local cityId = DEFAULT_CITY_ID
local resolved = false

-- ลองระบุเลขห้องจาก PrivateServerId (กรณีแยกห้อง Reserved Server ด้วย PlaceId เดียวกัน)
if game.PrivateServerId ~= "" then
	task.spawn(function()
		local ok, val = pcall(function()
			return accessStore:GetAsync("psid_" .. game.PrivateServerId)
		end)
		if ok then
			if type(val) == "number" then
				cityId = val
				resolved = true
			elseif type(val) == "table" and type(val.cityId) == "number" then
				cityId = val.cityId
				resolved = true
			end
		end
	end)
end

local function report()
	local players = Players:GetPlayers()
	local infos = {}
	for i = 1, math.min(#players, 12) do
		local p = players[i]
		table.insert(infos, {
			id = p.UserId,
			name = string.sub(p.Name, 1, 24),
			isAdmin = p:GetAttribute("IsAdmin") == true,
		})
	end
	local t = os.time()
	pcall(function()
		cityMap:UpdateAsync("city_" .. tostring(cityId), function(old)
			local entry = old or {}
			entry.players = #players
			entry.max = MAX_PLAYERS
			entry.heartbeat = t
			entry.jobId = game.JobId
			entry.playersList = infos
			entry.pending = entry.pending or {}
			for _, p in players do
				entry.pending[tostring(p.UserId)] = nil
			end
			return entry
		end, KEY_TTL)
	end)
end

Players.PlayerAdded:Connect(function(player)
	if not resolved then
		local ok, joinData = pcall(function()
			return player:GetJoinData()
		end)
		if ok and type(joinData) == "table" and type(joinData.TeleportData) == "table" then
			local tdId = joinData.TeleportData.cityId
			if type(tdId) == "number" then
				cityId = tdId
				resolved = true
			end
		end
	end
	task.defer(report)
end)

Players.PlayerRemoving:Connect(function()
	task.defer(report)
end)

game:BindToClose(function()
	pcall(function()
		cityMap:UpdateAsync("city_" .. tostring(cityId), function(old)
			local entry = old or {}
			entry.players = 0
			entry.max = MAX_PLAYERS
			entry.heartbeat = os.time()
			entry.playersList = {}
			return entry
		end, KEY_TTL)
	end)
end)

task.spawn(function()
	while true do
		report()
		task.wait(HEARTBEAT_INTERVAL)
	end
end)
