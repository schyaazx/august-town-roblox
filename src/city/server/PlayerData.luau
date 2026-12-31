--[[
	PlayerData — โหลด/เซฟข้อมูลผู้เล่นด้วย DataStore
	- Session lock: กันข้อมูลซ้อน/ดูปของเวลาย้ายเซิร์ฟเร็ว ๆ
	- Autosave ทุก Config.Player.AutosaveInterval วิ + เซฟตอนออก + เซฟตอนปิดเซิร์ฟ
	- ใน Studio ถ้ายังไม่เปิด "Enable Studio Access to API Services" จะใช้ข้อมูลเริ่มต้น (ไม่เซฟ)
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local ItemDefs = require(ReplicatedStorage.Shared.ItemDefs)

local PlayerData = {}

local IS_STUDIO = RunService:IsStudio()
local SESSION_TIMEOUT = Config.Player.AutosaveInterval * 2.5
local DATA_VERSION = 1

export type Slot = { Id: string, Count: number }
export type Data = {
	Version: number,
	Money: number,
	Health: number,
	Armor: number,
	Inventory: { [string]: Slot },
	LastPos: { number }?, -- { x, y, z, yaw }
	SessionJob: string?,
	SessionTime: number?,
}

local store: DataStore? = nil
if not (IS_STUDIO and game.GameId == 0) then
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[PlayerData] DataStore ใช้ไม่ได้:", result)
	end
end

local profiles: { [Player]: Data } = {}
local canSave: { [Player]: boolean } = {}
local saving: { [Player]: boolean } = {}

-- ให้โมดูลอื่นเติมค่าล่าสุด (เลือด/เกราะ/ตำแหน่ง) ก่อนเซฟ
PlayerData.BeforeSave = nil :: ((player: Player, data: Data) -> ())?

local function defaultData(): Data
	local inv: { [string]: Slot } = {}
	local slot = 1
	for _, item in Config.Player.StartItems do
		if ItemDefs[item.Id] and slot <= Config.Player.InventorySlots then
			inv[tostring(slot)] = { Id = item.Id, Count = item.Count }
			slot += 1
		end
	end
	return {
		Version = DATA_VERSION,
		Money = Config.Player.StartMoney,
		Health = Config.Player.MaxHealth,
		Armor = 0,
		Inventory = inv,
		LastPos = nil,
	}
end

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n > -math.huge and n < math.huge
end

-- เติม field ที่ขาด / ลบไอเทมที่ไม่มีแล้ว
local function reconcile(data: any): Data
	local def = defaultData()
	if type(data) ~= "table" then
		return def
	end
	data.Version = DATA_VERSION
	data.Money = if type(data.Money) == "number" then math.max(0, math.floor(data.Money)) else def.Money
	data.Health = if type(data.Health) == "number" then math.clamp(data.Health, 0, Config.Player.MaxHealth) else def.Health
	data.Armor = if type(data.Armor) == "number" then math.clamp(data.Armor, 0, Config.Player.MaxArmor) else 0
	if
		type(data.LastPos) == "table"
		and isFinite(data.LastPos[1])
		and isFinite(data.LastPos[2])
		and isFinite(data.LastPos[3])
		and data.LastPos[2] > -15
		and math.abs(data.LastPos[1]) < 50000
		and math.abs(data.LastPos[3]) < 50000
	then
		local yaw = if isFinite(data.LastPos[4]) then data.LastPos[4] else 0
		data.LastPos = { data.LastPos[1], data.LastPos[2], data.LastPos[3], yaw }
	else
		data.LastPos = nil
	end
	local inv = {}
	if type(data.Inventory) == "table" then
		for key, slot in data.Inventory do
			local index = tonumber(key)
			if
				index
				and index >= 1
				and index <= Config.Player.InventorySlots
				and type(slot) == "table"
				and ItemDefs[slot.Id]
				and type(slot.Count) == "number"
				and slot.Count > 0
			then
				inv[tostring(index)] = { Id = slot.Id, Count = math.min(math.floor(slot.Count), ItemDefs[slot.Id].Stack) }
			end
		end
	end
	data.Inventory = inv
	return data
end

local function dataKey(player: Player): string
	return "p_" .. player.UserId
end

function PlayerData.Get(player: Player): Data?
	return profiles[player]
end

-- โหลดข้อมูล (yield) คืน true ถ้าสำเร็จ
function PlayerData.Load(player: Player): boolean
	if not store then
		profiles[player] = defaultData()
		canSave[player] = false
		return true
	end

	local loaded: Data? = nil
	local lastErr: string? = nil
	local maxAttempts = 8
	for attempt = 1, maxAttempts do
		if not player.Parent then
			return false
		end
		local locked = false
		local ok, result = pcall(function()
			return (store :: DataStore):UpdateAsync(dataKey(player), function(old)
				local now = os.time()
				if
					type(old) == "table"
					and old.SessionJob
					and old.SessionJob ~= game.JobId
					and now - (old.SessionTime or 0) < SESSION_TIMEOUT
					and attempt < maxAttempts -- ครั้งสุดท้ายยอมยึด lock (กันค้างตลอดไป)
				then
					locked = true
					return nil
				end
				local data = reconcile(old)
				data.SessionJob = game.JobId
				data.SessionTime = now
				return data
			end)
		end)
		if ok and result then
			loaded = reconcile(result)
			break
		elseif ok and locked then
			lastErr = "locked"
			task.wait(4)
		else
			lastErr = tostring(result)
			if IS_STUDIO then
				break -- Studio ยังไม่เปิด API → ใช้ค่าเริ่มต้น
			end
			task.wait(2 ^ math.min(attempt, 4))
		end
	end

	if loaded then
		profiles[player] = loaded
		canSave[player] = true
		return true
	end

	if IS_STUDIO then
		warn("[PlayerData] Studio: ใช้ข้อมูลเริ่มต้น ไม่เซฟ (", lastErr, ")")
		profiles[player] = defaultData()
		canSave[player] = false
		return true
	end

	warn("[PlayerData] โหลดไม่สำเร็จ:", player.Name, lastErr)
	player:Kick("โหลดข้อมูลไม่สำเร็จ กรุณาเข้าเกมใหม่อีกครั้ง")
	return false
end

-- เซฟข้อมูล release = ปลด session lock (ตอนออก)
function PlayerData.Save(player: Player, release: boolean?): boolean
	local data = profiles[player]
	if not data or not canSave[player] or not store then
		return false
	end
	if saving[player] and not release then
		return false
	end
	saving[player] = true

	if PlayerData.BeforeSave then
		local ok, err = pcall(PlayerData.BeforeSave, player, data)
		if not ok then
			warn("[PlayerData] BeforeSave error:", err)
		end
	end

	local success = false
	for attempt = 1, 3 do
		local ok, err = pcall(function()
			(store :: DataStore):UpdateAsync(dataKey(player), function(old)
				if type(old) == "table" and old.SessionJob and old.SessionJob ~= game.JobId then
					return nil -- มีเซิร์ฟอื่นยึดไปแล้ว ห้ามเขียนทับ
				end
				local out = table.clone(data)
				out.Inventory = table.clone(data.Inventory)
				if release then
					out.SessionJob = nil
					out.SessionTime = nil
				else
					out.SessionJob = game.JobId
					out.SessionTime = os.time()
				end
				return out
			end)
		end)
		if ok then
			success = true
			break
		end
		warn("[PlayerData] Save failed (" .. attempt .. "):", err)
		task.wait(attempt)
	end

	saving[player] = false
	return success
end

function PlayerData.Release(player: Player)
	PlayerData.Save(player, true)
	profiles[player] = nil
	canSave[player] = nil
	saving[player] = nil
end

-- autosave
task.spawn(function()
	while true do
		task.wait(Config.Player.AutosaveInterval)
		for player in profiles do
			task.spawn(PlayerData.Save, player, false)
		end
	end
end)

game:BindToClose(function()
	local pending = 0
	for player in profiles do
		pending += 1
		task.spawn(function()
			PlayerData.Save(player, true)
			pending -= 1
		end)
	end
	local start = os.clock()
	while pending > 0 and os.clock() - start < 25 do
		task.wait(0.2)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	if profiles[player] then
		PlayerData.Release(player)
	end
end)

return PlayerData
