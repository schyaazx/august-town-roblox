--[[
	QueueService — คิวเข้าเซิร์ฟ (กันแย่งกันเข้า)

	ใช้ MemoryStore SortedMap ต่อ 1 เซิร์ฟ: key = userId, sortKey = เวลาที่กดเข้าคิว (ms)
	→ คิวเดียวกันทุก Lobby ใครกดก่อนได้ก่อน ไม่ว่าจะอยู่ Lobby ห้องไหน
	คิวมีอายุ (EntryTTL) ถ้าผู้เล่นออกเกม/Lobby ล่ม คิวจะหายเองไม่ค้างขวางคนอื่น
]]

local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local CityDirectory = require(game:GetService("ServerScriptService").ServerShared.CityDirectory)

local QueueService = {}

export type Entry = { key: string, sortKey: number }

local maps: { [number]: MemoryStoreSortedMap } = {}
local mockQueues: { [number]: { Entry } } = {}

local function getMap(cityId: number): MemoryStoreSortedMap
	local map = maps[cityId]
	if not map then
		map = MemoryStoreService:GetSortedMap("SaimaiQueue_v1_" .. tostring(cityId))
		maps[cityId] = map
	end
	return map
end

local function mockQueue(cityId: number): { Entry }
	local q = mockQueues[cityId]
	if not q then
		q = {}
		mockQueues[cityId] = q
	end
	return q
end

function QueueService.Now(): number
	return DateTime.now().UnixTimestampMillis
end

function QueueService.Set(cityId: number, userId: number, sortKey: number): boolean
	local k = tostring(userId)
	if CityDirectory.Mock then
		local q = mockQueue(cityId)
		for _, e in q do
			if e.key == k then
				e.sortKey = sortKey
				table.sort(q, function(a, b)
					return a.sortKey < b.sortKey
				end)
				return true
			end
		end
		table.insert(q, { key = k, sortKey = sortKey })
		table.sort(q, function(a, b)
			return a.sortKey < b.sortKey
		end)
		return true
	end
	local ok, err = pcall(function()
		getMap(cityId):SetAsync(k, { jobId = game.JobId }, Config.Queue.EntryTTL, sortKey)
	end)
	if not ok then
		warn("[Queue] Set failed:", err)
	end
	return ok
end

function QueueService.Remove(cityId: number, userId: number)
	local k = tostring(userId)
	if CityDirectory.Mock then
		local q = mockQueue(cityId)
		for i, e in q do
			if e.key == k then
				table.remove(q, i)
				break
			end
		end
		return
	end
	pcall(function()
		getMap(cityId):RemoveAsync(k)
	end)
end

-- คืนรายการคิวเรียงจากคนแรก
function QueueService.GetRange(cityId: number): { Entry }
	if CityDirectory.Mock then
		return table.clone(mockQueue(cityId))
	end
	local ok, result = pcall(function()
		return getMap(cityId):GetRangeAsync(Enum.SortDirection.Ascending, Config.Queue.MaxScan)
	end)
	if not ok then
		warn("[Queue] GetRange failed:", result)
		return {}
	end
	local entries: { Entry } = {}
	for _, item in result do
		table.insert(entries, { key = item.key, sortKey = item.sortKey })
	end
	return entries
end

return QueueService
