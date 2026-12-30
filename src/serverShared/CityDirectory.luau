--[[
	CityDirectory — ทะเบียนเซิร์ฟและระบบวาปข้าม Place (ใช้ทั้ง Lobby และเมือง)

	เก็บข้อมูลใน MemoryStore (แชร์ข้ามทุกเซิร์ฟเวอร์ใน Experience):
	  city_<id> = { players, max, heartbeat, pending = { [userId] = expireTime } }

	ฟีเจอร์ใหม่:
	- รองรับ Config.CityPlaceId อันเดียว (เซิร์ฟ 1/2/3 แยกเป็น Reserved Server คนละห้องอัตโนมัติ)
	- รองรับใส่ PlaceId แยกรายเซิร์ฟ หรือ Place ต่าง Experience (สลับเป็น Teleport ปกติอัตโนมัติเมื่อ UseReservedServer = "auto")
	- เก็บ mapping privateServerId -> cityId ใน DataStore ("SaimaiCityAccess_v2") เพื่อให้เมืองรู้ว่าตัวเองคือเซิร์ฟไหน
	- มี TeleportToPlaceId และ FormatTeleportError ให้ข้อความแจ้งเตือนชัดเจน

	ใน Studio: MemoryStore/Teleport ใช้ไม่ได้ → เข้าโหมดจำลอง (Mock) ให้อัตโนมัติ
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
		accessStoreCache = DataStoreService:GetDataStore("SaimaiCityAccess_v2")
	end
	return accessStoreCache :: DataStore
end

local accessCache: { [number]: string } = {}
local psidCache: { [number]: string } = {}

-- ข้อมูลจำลองสำหรับ Studio:
-- เซิร์ฟ 1 = 18/50 (ทดสอบเข้าแล้ววาปทันที), เซิร์ฟ 2 = 7/50, เซิร์ฟ 3 = เต็ม (ทดสอบระบบคิว)
local mockState: { [number]: { players: number, pending: { [string]: number } } } = {}
for _, city in Config.Cities do
	local start = 0
	if city.Id == 1 then
		start = math.min(18, city.MaxPlayers)
	elseif city.Id == 2 then
		start = math.min(7, city.MaxPlayers)
	elseif city.Id == 3 then
		start = city.MaxPlayers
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

function CityDirectory.ResolvePlaceId(cfg: any): number
	if not cfg then
		return 0
	end
	local pid = cfg.PlaceId
	if type(pid) == "number" and pid ~= 0 then
		return pid
	end
	local shared = Config.CityPlaceId
	if type(shared) == "number" and shared ~= 0 then
		return shared
	end
	return 0
end

-- คืนเซิร์ฟเมื่อ placeId ตรงกับเมืองเพียงเซิร์ฟเดียวเท่านั้น (ถ้าหลายเซิร์ฟใช้ CityPlaceId เดียวกันให้คืน nil เพื่อไปเช็ค PrivateServerId / TeleportData ต่อ)
function CityDirectory.GetUniqueCityByPlaceId(placeId: number)
	if placeId == 0 then
		return nil
	end
	local matched = nil
	local count = 0
	for _, city in Config.Cities do
		if CityDirectory.ResolvePlaceId(city) == placeId then
			matched = city
			count += 1
		end
	end
	if count == 1 then
		return matched
	end
	return nil
end

function CityDirectory.GetCityByPlaceId(placeId: number)
	if placeId == 0 then
		return nil
	end
	for _, city in Config.Cities do
		if CityDirectory.ResolvePlaceId(city) == placeId then
			return city
		end
	end
	return nil
end

function CityDirectory.FormatTeleportError(result: Enum.TeleportResult?, raw: string?): string
	local msg = tostring(raw or "")
	local lower = string.lower(msg)
	if result == Enum.TeleportResult.Unauthorized or string.find(lower, "unauthorized", 1, true) or string.find(lower, "third party", 1, true) then
		return "วาปข้าม Place ไม่ได้รับอนุญาต — กรุณาเปิด Allow Third Party Teleports ใน Game Settings > Security"
	elseif result == Enum.TeleportResult.GameFull or string.find(lower, "full", 1, true) then
		return "เซิร์ฟปลายทางเต็ม กรุณาลองใหม่อีกครั้ง"
	elseif result == Enum.TeleportResult.Flooded or string.find(lower, "flood", 1, true) then
		return "ส่งคำขอวาปถี่เกินไป กรุณารอสักครู่แล้วลองใหม่"
	elseif result == Enum.TeleportResult.IsTeleporting or string.find(lower, "already teleporting", 1, true) then
		return "กำลังอยู่ในระหว่างการเดินทางไปเซิร์ฟอื่น..."
	elseif result == Enum.TeleportResult.GameEnded or string.find(lower, "ended", 1, true) then
		return "ห้องปลายทางปิดไปแล้ว กรุณาลองกดเข้าใหม่อีกครั้ง"
	elseif result == Enum.TeleportResult.GameNotFound or string.find(lower, "not found", 1, true) then
		return "ไม่พบ PlaceId ปลายทาง หรือแมพยังไม่ถูก Publish"
	elseif msg ~= "" then
		return msg
	end
	return "ไม่สามารถเดินทางไปยังเซิร์ฟปลายทางได้ กรุณาลองใหม่"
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

function CityDirectory.GetCityIdByPrivateServerId(privateServerId: string): number?
	if CityDirectory.Mock or privateServerId == "" then
		return nil
	end
	local ok, value = pcall(function()
		return getAccessStore():GetAsync("psid_" .. privateServerId)
	end)
	if ok and type(value) == "number" then
		return value
	end
	if ok and type(value) == "table" and type(value.cityId) == "number" then
		return value.cityId
	end
	return nil
end

-- =========================================================
-- ฝั่ง Lobby / ข้อมูลเซิร์ฟ
-- =========================================================

export type CityStatus = {
	Id: number,
	Name: string,
	Description: string,
	Players: number,
	Pending: number,
	Max: number,
	Online: boolean,
	PlaceId: number,
	Configured: boolean,
}

function CityDirectory.GetStatus(cityId: number): CityStatus?
	local cfg = CityDirectory.GetCityConfig(cityId)
	if not cfg then
		return nil
	end
	local placeId = CityDirectory.ResolvePlaceId(cfg)
	local configured = placeId ~= 0
	local t = os.time()

	if CityDirectory.Mock then
		local m = mockState[cityId]
		-- ขยับจำนวนคนเล็กน้อยให้เห็นการอัปเดตสด และทดสอบคิวได้
		if math.random() < 0.15 then
			local minP = if cityId == 3 then math.max(0, cfg.MaxPlayers - 2) else 1
			local maxP = if cityId == 1 then math.min(cfg.MaxPlayers - 1, 35) else cfg.MaxPlayers
			m.players = math.clamp(m.players + math.random(-1, 1), minP, maxP)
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
			PlaceId = placeId,
			Configured = configured,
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
		PlaceId = placeId,
		Configured = configured,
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
function CityDirectory.InvalidateAccessCode(cityId: number)
	local cfg = CityDirectory.GetCityConfig(cityId)
	local oldPsid = psidCache[cityId]
	accessCache[cityId] = nil
	psidCache[cityId] = nil
	if not cfg or CityDirectory.Mock then
		return
	end
	local placeId = CityDirectory.ResolvePlaceId(cfg)
	if placeId == 0 then
		return
	end
	local storeKey = string.format("city_%d_place_%d", cityId, placeId)
	pcall(function()
		getAccessStore():RemoveAsync(storeKey)
	end)
	if oldPsid and oldPsid ~= "" then
		pcall(function()
			getAccessStore():RemoveAsync("psid_" .. oldPsid)
		end)
	end
end

function CityDirectory.GetAccessCode(cityId: number): string?
	if accessCache[cityId] then
		return accessCache[cityId]
	end
	local cfg = CityDirectory.GetCityConfig(cityId)
	local placeId = CityDirectory.ResolvePlaceId(cfg)
	if not cfg or placeId == 0 then
		return nil
	end
	local storeKey = string.format("city_%d_place_%d", cityId, placeId)

	local ok, existing = pcall(function()
		return getAccessStore():GetAsync(storeKey)
	end)
	if ok then
		if type(existing) == "string" and existing ~= "" then
			accessCache[cityId] = existing
			return existing
		elseif type(existing) == "table" and type(existing.code) == "string" and existing.code ~= "" then
			accessCache[cityId] = existing.code
			if type(existing.privateServerId) == "string" then
				psidCache[cityId] = existing.privateServerId
			end
			return existing.code
		end
	end

	local okReserve, code, privateServerId = pcall(function()
		return TeleportService:ReserveServer(placeId)
	end)
	if not okReserve or type(code) ~= "string" or code == "" then
		warn("[CityDirectory] ReserveServer failed:", code)
		return nil
	end

	local psid = if type(privateServerId) == "string" then privateServerId else ""
	local record = {
		code = code,
		privateServerId = psid,
		cityId = cityId,
	}

	local okSave, final = pcall(function()
		return getAccessStore():UpdateAsync(storeKey, function(old)
			if type(old) == "string" and old ~= "" then
				return old
			elseif type(old) == "table" and type(old.code) == "string" and old.code ~= "" then
				return old
			end
			return record
		end)
	end)
	if not okSave then
		warn("[CityDirectory] Save access code failed:", final)
		-- ใช้ code ที่เพิ่งสร้างได้ชั่วคราวแทนการล้มเหลวทั้งหมด
		accessCache[cityId] = code
		if psid ~= "" then
			psidCache[cityId] = psid
		end
		return code
	end

	local finalCode = code
	local finalPsid = psid
	if type(final) == "string" and final ~= "" then
		finalCode = final
	elseif type(final) == "table" and type(final.code) == "string" and final.code ~= "" then
		finalCode = final.code
		if type(final.privateServerId) == "string" then
			finalPsid = final.privateServerId
		end
	end

	if finalPsid ~= "" then
		task.spawn(function()
			pcall(function()
				getAccessStore():SetAsync("psid_" .. finalPsid, cityId)
			end)
		end)
		psidCache[cityId] = finalPsid
	end
	accessCache[cityId] = finalCode
	return finalCode
end

local function makeCityTeleportOptions(cityId: number, cityName: string, accessCode: string?): TeleportOptions
	local options = Instance.new("TeleportOptions")
	if accessCode and accessCode ~= "" then
		options.ReservedServerAccessCode = accessCode
	end
	options:SetTeleportData({
		cityId = cityId,
		cityName = cityName,
		fromPlaceId = game.PlaceId,
	})
	return options
end

-- ส่งผู้เล่นไปเซิร์ฟ (รองรับทั้ง Reserved Server และ Cross-Place Teleport ปกติ)
function CityDirectory.Teleport(player: Player, cityId: number): (boolean, string?)
	local cfg = CityDirectory.GetCityConfig(cityId)
	if not cfg then
		return false, "ไม่พบเซิร์ฟ"
	end
	if CityDirectory.Mock then
		return false, "MOCK"
	end
	local placeId = CityDirectory.ResolvePlaceId(cfg)
	if placeId == 0 then
		return false, "ยังไม่ได้ใส่ PlaceId ของ " .. cfg.Name .. " ใน Config.luau (ใส่ Config.CityPlaceId หรือ Cities.PlaceId)"
	end

	local mode: any = (cfg :: any).UseReservedServer
	if mode == nil then
		mode = "auto"
	end

	local accessCode: string? = nil
	if mode ~= false then
		accessCode = CityDirectory.GetAccessCode(cityId)
		if not accessCode then
			if mode == true then
				return false, "สร้างห้อง Reserved Server ไม่สำเร็จ (ตรวจสอบว่า PlaceId อยู่ใน Experience เดียวกัน)"
			end
			warn("[CityDirectory] Fallback เป็น Teleport ปกติสำหรับ", cfg.Name, "placeId:", placeId)
		end
	end

	local options = makeCityTeleportOptions(cityId, cfg.Name, accessCode)
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(placeId, { player }, options)
	end)
	if not ok and accessCode and mode == "auto" then
		warn("[CityDirectory] Teleport with ReservedServer failed, retrying public teleport:", err)
		CityDirectory.InvalidateAccessCode(cityId)
		local fallbackOptions = makeCityTeleportOptions(cityId, cfg.Name, nil)
		ok, err = pcall(function()
			TeleportService:TeleportAsync(placeId, { player }, fallbackOptions)
		end)
	end
	if not ok then
		return false, CityDirectory.FormatTeleportError(nil, tostring(err))
	end
	return true, nil
end

-- วาปตรงไปยังเลข PlaceId ใด ๆ (รองรับ Place ใน Experience เดียวกัน และต่าง Experience)
function CityDirectory.TeleportToPlaceId(player: Player, placeId: number, label: string?): (boolean, string?)
	if type(placeId) ~= "number" or placeId <= 0 or math.floor(placeId) ~= placeId then
		return false, "เลข PlaceId ไม่ถูกต้อง"
	end
	if CityDirectory.Mock then
		return false, "MOCK"
	end
	local options = Instance.new("TeleportOptions")
	options:SetTeleportData({
		customPlace = true,
		targetName = label or ("Place #" .. tostring(placeId)),
		fromPlaceId = game.PlaceId,
	})
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(placeId, { player }, options)
	end)
	if not ok then
		return false, CityDirectory.FormatTeleportError(nil, tostring(err))
	end
	return true, nil
end

function CityDirectory.TeleportToLobby(players: { Player }): (boolean, string?)
	if CityDirectory.Mock then
		return false, "MOCK"
	end
	if Config.LobbyPlaceId == 0 then
		return false, "ยังไม่ได้ตั้งค่า Config.LobbyPlaceId"
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(Config.LobbyPlaceId, players)
	end)
	if not ok then
		local friendly = CityDirectory.FormatTeleportError(nil, tostring(err))
		warn("[CityDirectory] TeleportToLobby failed:", err)
		return false, friendly
	end
	return true, nil
end

return CityDirectory
