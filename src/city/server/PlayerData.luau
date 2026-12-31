--[[
	PlayerData — โหลด/เซฟข้อมูลผู้เล่นด้วย ProfileStore (MadStudioRoblox/ProfileStore)
	- Session locking อัตโนมัติ กันดูปของ/ข้อมูลทับกันเวลาย้ายเซิร์ฟเร็ว ๆ
	- Autosave อัตโนมัติ + OnSave / EndSession ตอนออก + BindToClose ภายใน ProfileStore
	- ใน Studio ถ้ายังไม่ได้ Publish หรือ API ปิดอยู่ จะสลับไปใช้ PlayerStore.Mock อัตโนมัติ
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local ItemDefs = require(ReplicatedStorage.Shared.ItemDefs)
local ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore)

local PlayerData = {}

local IS_STUDIO = RunService:IsStudio()
local DATA_VERSION = 1

export type Slot = { Id: string, Count: number }
export type Data = {
	Version: number,
	Money: number,
	Health: number,
	Armor: number,
	Inventory: { [string]: Slot },
	LastPos: { number }?, -- { x, y, z, yaw }
}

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

-- เติม field ที่ขาด / ลบไอเทมที่ไม่มีแล้ว / ตรวจพิกัด LastPos
local function reconcile(data: any): Data
	local def = defaultData()
	if type(data) ~= "table" then
		return def
	end
	data.Version = DATA_VERSION
	data.Money = if type(data.Money) == "number" then math.max(0, math.floor(data.Money)) else def.Money
	data.Health = if type(data.Health) == "number"
		then math.clamp(data.Health, 0, Config.Player.MaxHealth)
		else def.Health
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
				inv[tostring(index)] =
					{ Id = slot.Id, Count = math.min(math.floor(slot.Count), ItemDefs[slot.Id].Stack) }
			end
		end
	end
	data.Inventory = inv
	return data
end

local PlayerStore = ProfileStore.New(Config.DataStoreName, defaultData())

local activeProfiles: { [Player]: ProfileStore.Profile<Data> } = {}
local usingMockWarned = false

-- ให้โมดูลอื่นเติมค่าล่าสุด (เลือด/เกราะ/ตำแหน่ง) ก่อนเซฟทุกครั้ง
PlayerData.BeforeSave = nil :: ((player: Player, data: Data) -> ())?

local function dataKey(player: Player): string
	return "p_" .. tostring(player.UserId)
end

local function startSessionWithFallback(player: Player): ProfileStore.Profile<Data>?
	local key = dataKey(player)
	local params = {
		Cancel = function()
			return player.Parent ~= Players
		end,
	}

	if IS_STUDIO and game.GameId == 0 then
		if not usingMockWarned then
			usingMockWarned = true
			warn(
				"[PlayerData] Studio unpublished place: ใช้ ProfileStore.Mock (ข้อมูลจะรีเซ็ตเมื่อหยุด Play)"
			)
		end
		return PlayerStore.Mock:StartSessionAsync(key, params)
	end

	local ok, profile = pcall(function()
		return PlayerStore:StartSessionAsync(key, params)
	end)
	if ok and profile then
		return profile
	end

	if IS_STUDIO then
		if not usingMockWarned then
			usingMockWarned = true
			warn(
				"[PlayerData] Studio DataStore ปิดอยู่ — สลับใช้ ProfileStore.Mock อัตโนมัติ"
			)
		end
		return PlayerStore.Mock:StartSessionAsync(key, params)
	end

	warn("[PlayerData] ProfileStore:StartSessionAsync ล้มเหลว:", player.Name, profile)
	return nil
end

function PlayerData.Get(player: Player): Data?
	local profile = activeProfiles[player]
	return if profile then profile.Data else nil
end

-- โหลดข้อมูล (yield) คืน true ถ้าสำเร็จ
function PlayerData.Load(player: Player): boolean
	local profile = startSessionWithFallback(player)
	if not profile then
		if player.Parent == Players then
			player:Kick(
				"โหลดข้อมูลไม่สำเร็จ (Session Lock / DataStore) กรุณาเข้าเกมใหม่อีกครั้ง"
			)
		end
		return false
	end

	profile:AddUserId(player.UserId)
	profile:Reconcile()
	reconcile(profile.Data)

	profile.OnSave:Connect(function()
		if PlayerData.BeforeSave then
			local ok, err = pcall(PlayerData.BeforeSave, player, profile.Data)
			if not ok then
				warn("[PlayerData] BeforeSave error:", err)
			end
		end
	end)

	profile.OnSessionEnd:Connect(function()
		if activeProfiles[player] == profile then
			activeProfiles[player] = nil
		end
		if player.Parent == Players and not IS_STUDIO then
			player:Kick(
				"เซสชันข้อมูลถูกเปิดจากเซิร์ฟเวอร์อื่น กรุณาเข้าเกมใหม่อีกครั้ง"
			)
		end
	end)

	if player.Parent ~= Players then
		profile:EndSession()
		return false
	end

	activeProfiles[player] = profile
	return true
end

-- เซฟข้อมูล release = ปิด session lock (ตอนออก/ย้ายเซิร์ฟ)
function PlayerData.Save(player: Player, release: boolean?): boolean
	local profile = activeProfiles[player]
	if not profile then
		return false
	end
	if PlayerData.BeforeSave then
		local ok, err = pcall(PlayerData.BeforeSave, player, profile.Data)
		if not ok then
			warn("[PlayerData] BeforeSave error:", err)
		end
	end
	if release then
		activeProfiles[player] = nil
		profile:EndSession()
		return true
	end
	profile:Save()
	return true
end

function PlayerData.Release(player: Player)
	PlayerData.Save(player, true)
end

Players.PlayerRemoving:Connect(function(player)
	if activeProfiles[player] then
		PlayerData.Release(player)
	end
end)

return PlayerData
