--[[
	CityDirectory — ทะเบียนเซิร์ฟ (ใช้ทั้ง Lobby และเมือง)

	เก็บข้อมูลใน MemoryStore (แชร์ข้ามทุกเซิร์ฟเวอร์ใน Experience):
	  city_<id> = { players, max, heartbeat, pending = { [userId] = expireTime } }

	- เมืองส่ง "จำนวนคน" มาทุก HeartbeatInterval วิ
	- Lobby "จองที่นั่ง" (Claim) แบบ atomic ก่อน Teleport ทุกครั้ง → ไม่มีทางเกิน MaxPlayers
	- แต่ละเซิร์ฟใช้ Reserved Server ตัวเดียว (Access Code เก็บใน DataStore)
	  → คนที่เข้าเซิร์ฟ 1 จะไปอยู่เซิร์ฟเวอร์เดียวกันเสมอ ไม่แตกเป็นหลายห้อง

	ใน Studio: MemoryStore/Teleport ใช้ไม่ได้ → จะเข้าโหมดจำลอง (Mock) ให้อัตโนมัติ
]]

local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Config = require(ReplicatedStorage.Shared.Config)

local CityDirectory = {}

CityDirectory.Mock = RunService:IsStudio()

local cityMapCache: MemoryStoreHashMap? = nil
local accessStoreCache: DataStore? = nil

local function getCityMap(): MemoryStoreHashMap
	if not cityMapCache then
		cityMapCache = MemoryStoreService:GetHashMap("SaimaiCities_v1")
	end
	return cityMapCache :: MemoryStoreHashMap
end

local function getAccessStore(): DataStore
	if not accessStoreCache then
		accessStoreCache = DataStoreService:GetDataStore("SaimaiCityAccess_v1")
	end
	return accessStoreCache :: DataStore
end

local accessCache: { [number]: string } = {}

-- ข้อมูลจำลองสำหรับ Studio (เซิร์ฟ 1 เต็ม ให้ลองระบบคิวได้)
local mockState: { [number]: { players: number, pending: { [string]: number } } } = {}
for _, city in Config.Cities do
	local start = 0
	if city.Id == 1 then
		start = city.MaxPlayers
	elseif city.Id == 2 then
		start = math.floor(city.MaxPlayers * 0.2)
	end
	mockState[city.Id] = { players = start, pending = {} }
end

local function key(cityId: number): string
	return "city_" .. tostring(cityId)
end

function CityDirectory.GetCityConfig(cityId: number)
	for _, city in Config.Cities do
		if city.Id == cityId then
			return city
		end
	end
	return nil
end

function CityDirectory.GetCityByPlaceId(placeId: number)
	for _, city in Config.Cities do
		if city.PlaceId ~= 0 and city.PlaceId == placeId then
			return city
		end
	end
	return nil
end

local function cleanPending(entry, t: number): number
	local pending = {}
	local count = 0
	for uid, expire in entry.pending or {} do
		if expire > t then
			pending[uid] = expire
			count += 1
		end
	end
	entry.pending = pending
	return count
end

local function livePlayers(entry, t: number): number
	if not entry or not entry.heartbeat then
		return 0
	end
	if t - entry.heartbeat > Config.Directory.StaleAfter then
		return 0 -- เซิร์ฟหลับอยู่ (ไม่มีคน) แต่ยังเข้าได้
	end
	return entry.players or 0
end

-- =========================================================
-- ฝั่งเมือง
-- =========================================================

function CityDirectory.ReportPresence(cityId: number, userIds: { number }, maxPlayers: number)
	if CityDirectory.Mock then
		return true
	end
	local t = os.time()
	local ok, err = pcall(function()
		getCityMap():UpdateAsync(key(cityId), function(old)
			local entry = old or {}
			entry.players = #userIds
			entry.max = maxPlayers
			entry.heartbeat = t
			entry.jobId = game.JobId
			entry.pending = entry.pending or {}
			for _, uid in userIds do
				entry.pending[tostring(uid)] = nil -- มาถึงแล้ว ลบการจอง
			end
			cleanPending(entry, t)
			return entry
		end, Config.Directory.KeyTTL)
	end)
	if not ok then
		warn("[CityDirectory] ReportPresence failed:", err)
	end
	return ok
end

-- =========================================================
-- ฝั่ง Lobby
-- =========================================================

export type CityStatus = {
	Id: number,
	Name: string,
	Description: string,
	Players: number,
	Pending: number,
	Max: number,
	Online: boolean,
}

function CityDirectory.GetStatus(cityId: number): CityStatus?
	local cfg = CityDirectory.GetCityConfig(cityId)
	if not cfg then
		return nil
	end
	local t = os.time()

	if CityDirectory.Mock then
		local m = mockState[cityId]
		-- ขยับจำนวนคนเล่นๆ ให้คิวขยับได้
		if math.random() < 0.15 then
			m.players = math.clamp(m.players + math.random(-1, 1), 0, cfg.MaxPlayers)
		end
		local entry = { pending = m.pending }
		local pendingCount = cleanPending(entry, t)
		m.pending = entry.pending
		return {
			Id = cfg.Id,
			Name = cfg.Name,
			Description = cfg.Description,
			Players = m.players,
			Pending = pendingCount,
			Max = cfg.MaxPlayers,
			Online = true,
		}
	end

	local ok, entry = pcall(function()
		return getCityMap():GetAsync(key(cityId))
	end)
	if not ok then
		warn("[CityDirectory] GetStatus failed:", entry)
		entry = nil
	end
	local pendingCount = 0
	if entry then
		pendingCount = cleanPending(entry, t)
	end
	return {
		Id = cfg.Id,
		Name = cfg.Name,
		Description = cfg.Description,
		Players = livePlayers(entry, t),
		Pending = pendingCount,
		Max = cfg.MaxPlayers,
		Online = entry ~= nil and (t - (entry.heartbeat or 0) <= Config.Directory.StaleAfter),
	}
end

-- จองที่นั่งแบบ atomic: คืนค่า true ถ้าได้ที่
function CityDirectory.TryClaim(cityId: number, userId: number): boolean
	local cfg = CityDirectory.GetCityConfig(cityId)
	if not cfg then
		return false
	end
	local t = os.time()
	local uid = tostring(userId)

	if CityDirectory.Mock then
		local m = mockState[cityId]
		local entry = { pending = m.pending }
		local pendingCount = cleanPending(entry, t)
		m.pending = entry.pending
		if m.pending[uid] then
			return true
		end
		if m.players + pendingCount >= cfg.MaxPlayers then
			return false
		end
		m.pending[uid] = t + Config.Directory.ClaimTTL
		return true
	end

	local claimed = false
	local ok, err = pcall(function()
		getCityMap():UpdateAsync(key(cityId), function(old)
			local entry = old or { players = 0, max = cfg.MaxPlayers, heartbeat = 0, pending = {} }
			local pendingCount = cleanPending(entry, t)
			if entry.pending[uid] then
				entry.pending[uid] = t + Config.Directory.ClaimTTL
				claimed = true
				return entry
			end
			if livePlayers(entry, t) + pendingCount >= cfg.MaxPlayers then
				claimed = false
				return nil -- เต็ม: ยกเลิกการอัปเดต
			end
			entry.pending[uid] = t + Config.Directory.ClaimTTL
			claimed = true
			return entry
		end, Config.Directory.KeyTTL)
	end)
	if not ok then
		warn("[CityDirectory] TryClaim failed:", err)
		return false
	end
	return claimed
end

function CityDirectory.ReleaseClaim(cityId: number, userId: number)
	local uid = tostring(userId)
	if CityDirectory.Mock then
		local m = mockState[cityId]
		if m then
			m.pending[uid] = nil
		end
		return
	end
	pcall(function()
		getCityMap():UpdateAsync(key(cityId), function(old)
			if not old or not old.pending or not old.pending[uid] then
				return nil
			end
			old.pending[uid] = nil
			return old
		end, Config.Directory.KeyTTL)
	end)
end

-- Access Code ของ Reserved Server ประจำเซิร์ฟ (สร้างครั้งเดียว ใช้ตลอด)
function CityDirectory.GetAccessCode(cityId: number): string?
	if accessCache[cityId] then
		return accessCache[cityId]
	end
	local cfg = CityDirectory.GetCityConfig(cityId)
	if not cfg or cfg.PlaceId == 0 then
		return nil
	end
	local storeKey = string.format("city_%d_place_%d", cityId, cfg.PlaceId)

	local ok, existing = pcall(function()
		return getAccessStore():GetAsync(storeKey)
	end)
	if ok and type(existing) == "string" then
		accessCache[cityId] = existing
		return existing
	end

	local okReserve, code = pcall(function()
		return TeleportService:ReserveServer(cfg.PlaceId)
	end)
	if not okReserve then
		warn("[CityDirectory] ReserveServer failed:", code)
		return nil
	end

	local okSave, final = pcall(function()
		return getAccessStore():UpdateAsync(storeKey, function(old)
			if type(old) == "string" then
				return old -- มี Lobby อื่นสร้างไว้ก่อนแล้ว ใช้ของเดิม
			end
			return code
		end)
	end)
	if not okSave then
		warn("[CityDirectory] Save access code failed:", final)
		return nil
	end
	accessCache[cityId] = final
	return final
end

-- ส่งผู้เล่นไปเซิร์ฟ (ต้อง TryClaim ผ่านก่อน)
function CityDirectory.Teleport(player: Player, cityId: number): (boolean, string?)
	local cfg = CityDirectory.GetCityConfig(cityId)
	if not cfg then
		return false, "ไม่พบเซิร์ฟ"
	end
	if CityDirectory.Mock then
		return false, "MOCK"
	end
	if cfg.PlaceId == 0 then
		return false, "ยังไม่ได้ตั้งค่า PlaceId ของ " .. cfg.Name .. " ใน Config"
	end
	local code = CityDirectory.GetAccessCode(cityId)
	if not code then
		return false, "สร้างเซิร์ฟไม่สำเร็จ ลองใหม่อีกครั้ง"
	end
	local options = Instance.new("TeleportOptions")
	options.ReservedServerAccessCode = code
	options:SetTeleportData({ cityId = cityId })
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(cfg.PlaceId, { player }, options)
	end)
	if not ok then
		return false, tostring(err)
	end
	return true, nil
end

function CityDirectory.TeleportToLobby(players: { Player }): boolean
	if CityDirectory.Mock or Config.LobbyPlaceId == 0 then
		return false
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(Config.LobbyPlaceId, players)
	end)
	if not ok then
		warn("[CityDirectory] TeleportToLobby failed:", err)
	end
	return ok
end

return CityDirectory
