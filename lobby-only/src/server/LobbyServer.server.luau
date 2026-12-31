--[[
	LobbyServer — Server Portal + Queue System (ภาพ 1 & ภาพ 2)
	- กดเลือกห้อง -> เข้าคิวทันที -> แสดง "กำลังเข้า..." บนการ์ด + เปิด GUI Queue System พร้อมปุ่ม Cancel
	- หน่วงเวลาขั้นต่ำ Config.Queue.MinDisplaySeconds (1.4s) เพื่อให้เห็นหน้าคิวและกด Cancel ทันแม้ห้องว่าง
	- ถึงคิว + มีที่ว่าง -> จองที่นั่ง atomic -> ส่งหน้าโหลด 0% -> Teleport ไป Place ปลายทาง
]]

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local CityDirectory = require(ServerScriptService.ServerShared.CityDirectory)
local QueueService = require(script.Parent.QueueService)

local JoinRemote = Net.Event("LobbyJoin")
local LeaveRemote = Net.Event("LobbyLeave")
local RefreshRemote = Net.Event("LobbyRefresh")
local DirectWarpRemote = Net.Event("LobbyDirectWarp")
local StateRemote = Net.Event("LobbyState")
local NoticeRemote = Net.Event("LobbyNotice")
local TeleportStateRemote = Net.Event("LobbyTeleportState")

Players.CharacterAutoLoads = false

type QueueState = {
	cityId: number,
	sortKey: number,
	joinedAt: number,
	lastRefresh: number,
	position: number?,
	total: number?,
	teleporting: boolean,
}

local queued: { [Player]: QueueState } = {}
local lastAction: { [Player]: number } = {}
local cityStatus: { [number]: CityDirectory.CityStatus } = {}
local queueLength: { [number]: number } = {}
local pollCycle = 0

local MIN_DISPLAY = Config.Queue.MinDisplaySeconds or 1.4

local function notice(player: Player, text: string, kind: string?)
	NoticeRemote:FireClient(player, text, kind or "info")
end

local function isAdmin(player: Player): boolean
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

local function canDirectWarp(player: Player): boolean
	local mode: any = Config.AllowDirectPlaceIdWarp
	if mode == "all" then
		return true
	elseif mode == "admin" then
		return isAdmin(player)
	end
	return false
end

local function leaveQueue(player: Player)
	local state = queued[player]
	if not state then
		return
	end
	queued[player] = nil
	if not state.teleporting then
		task.spawn(QueueService.Remove, state.cityId, player.UserId)
	end
end

local function collectOnlineAdmins(): { { id: number, name: string } }
	local seen: { [number]: boolean } = {}
	local out: { { id: number, name: string } } = {}
	for _, s in cityStatus do
		if s.Online and s.SamplePlayers then
			for _, p in s.SamplePlayers do
				if p.isAdmin and not seen[p.id] then
					seen[p.id] = true
					table.insert(out, { id = p.id, name = p.name })
				end
			end
		end
	end
	return out
end

local function buildState(player: Player)
	local cities = {}
	for _, cfg in Config.Cities do
		local s = cityStatus[cfg.Id]
		local placeId = CityDirectory.ResolvePlaceId(cfg)
		table.insert(cities, {
			Id = cfg.Id,
			Name = cfg.Name,
			Category = cfg.Category or "Roleplay",
			Tag = cfg.Tag,
			Description = cfg.Description,
			Players = if s then s.Players else 0,
			Pending = if s then s.Pending else 0,
			Max = cfg.MaxPlayers,
			Online = if s then s.Online else false,
			Queue = queueLength[cfg.Id] or 0,
			PlaceId = placeId,
			Configured = placeId ~= 0,
			SamplePlayers = if s then s.SamplePlayers else {},
		})
	end
	local mine = nil
	local state = queued[player]
	if state then
		mine = {
			cityId = state.cityId,
			position = state.position or 1,
			total = state.total or math.max(1, queueLength[state.cityId] or 1),
			joinedAt = state.joinedAt,
			teleporting = state.teleporting,
		}
	end
	return {
		cities = cities,
		extraPlaces = Config.ExtraPlaces or {},
		adminsOnline = collectOnlineAdmins(),
		myQueue = mine,
		mock = CityDirectory.Mock,
		canDirectWarp = canDirectWarp(player),
	}
end

local function broadcast()
	for _, player in Players:GetPlayers() do
		StateRemote:FireClient(player, buildState(player))
	end
end

local function doTeleport(player: Player, state: QueueState)
	local cfg = CityDirectory.GetCityConfig(state.cityId)
	if not cfg then
		CityDirectory.ReleaseClaim(state.cityId, player.UserId)
		if queued[player] == state then
			queued[player] = nil
		end
		return
	end

	local placeId = CityDirectory.ResolvePlaceId(cfg)
	if not CityDirectory.Mock and placeId ~= 0 then
		TeleportStateRemote:FireClient(
			player,
			"starting",
			cfg.Name,
			"กำลังเชื่อมต่อเข้าสู่เซิร์ฟเวอร์..."
		)
	end

	local ok, err = CityDirectory.Teleport(player, state.cityId)
	if ok then
		notice(player, "กำลังวาปไป " .. cfg.Name .. " ...", "success")
		return
	end

	if err == "MOCK" then
		local detail = if placeId ~= 0
			then ("PlaceId: " .. tostring(placeId))
			else "โหมดทดสอบ Studio (ตั้งค่า Config.CityPlaceId เพื่อวาปจริง)"
		TeleportStateRemote:FireClient(player, "mock", cfg.Name, detail)
		notice(
			player,
			"[ทดสอบใน Studio] ถึงคิวแล้ว! กำลังจำลองหน้าโหลดไป "
				.. cfg.Name,
			"success"
		)
		task.delay(2.4, function()
			CityDirectory.ReleaseClaim(state.cityId, player.UserId)
			if queued[player] == state then
				queued[player] = nil
			end
			if player.Parent then
				StateRemote:FireClient(player, buildState(player))
			end
		end)
		return
	end

	local friendly = CityDirectory.FormatTeleportError(nil, tostring(err))
	CityDirectory.ReleaseClaim(state.cityId, player.UserId)
	TeleportStateRemote:FireClient(player, "failed", cfg.Name, friendly)

	if placeId == 0 then
		if queued[player] == state then
			queued[player] = nil
		end
		notice(player, friendly, "error")
		if player.Parent then
			StateRemote:FireClient(player, buildState(player))
		end
		return
	end

	if queued[player] == state and player.Parent then
		state.teleporting = false
		QueueService.Set(state.cityId, player.UserId, state.sortKey)
		notice(
			player,
			"เข้าเซิร์ฟไม่สำเร็จ: "
				.. friendly
				.. " (ยังอยู่ในคิว)",
			"error"
		)
		StateRemote:FireClient(player, buildState(player))
	end
end

local processing: { [number]: boolean } = {}

local function processCityInner(cityId: number, forceQueuePoll: boolean)
	local status = CityDirectory.GetStatus(cityId)
	if status then
		cityStatus[cityId] = status
	end

	-- หา player ในห้อง Lobby นี้ที่อยู่ในคิวเซิร์ฟนี้
	local localByKey: { [string]: Player } = {}
	local hasLocalQueued = false
	for player, state in queued do
		if state.cityId == cityId then
			localByKey[tostring(player.UserId)] = player
			hasLocalQueued = true
		end
	end

	local isNearFull = status ~= nil and (status.Players + status.Pending) >= (status.Max - 5)
	if not hasLocalQueued and not isNearFull and not forceQueuePoll and (pollCycle % 3 ~= 0) then
		return
	end

	local entries = QueueService.GetRange(cityId)
	queueLength[cityId] = #entries

	if not status then
		return
	end

	local free = status.Max - status.Players - status.Pending
	local now = os.clock()
	local seen: { [string]: boolean } = {}

	for index, entry in entries do
		local player = localByKey[entry.key]
		if player then
			seen[entry.key] = true
			local state = queued[player]
			if state and not state.teleporting then
				state.position = index
				state.total = #entries
				local waited = now - state.joinedAt
				-- ถึงคิว + มีที่ว่าง + โชว์ Queue GUI ครบเวลาขั้นต่ำแล้ว
				if index <= free and waited >= MIN_DISPLAY then
					if CityDirectory.TryClaim(cityId, player.UserId) then
						state.teleporting = true
						QueueService.Remove(cityId, player.UserId)
						StateRemote:FireClient(player, buildState(player))
						task.spawn(doTeleport, player, state)
					end
				end
			end
		end
	end

	for k, player in localByKey do
		local state = queued[player]
		if state and not state.teleporting then
			if not seen[k] or now - state.lastRefresh >= Config.Queue.RefreshInterval then
				state.lastRefresh = now
				task.spawn(QueueService.Set, cityId, player.UserId, state.sortKey)
			end
		end
	end
end

local function processCity(cityId: number, forceQueuePoll: boolean?)
	if processing[cityId] then
		return
	end
	processing[cityId] = true
	local ok, err = pcall(processCityInner, cityId, forceQueuePoll == true)
	processing[cityId] = nil
	if not ok then
		warn("[Lobby] processCity error:", err)
	end
end

JoinRemote.OnServerEvent:Connect(function(player: Player, cityId: any)
	if typeof(cityId) ~= "number" then
		return
	end
	local cfg = CityDirectory.GetCityConfig(cityId)
	if not cfg then
		return
	end
	local t = os.clock()
	if lastAction[player] and t - lastAction[player] < 0.6 then
		return
	end
	lastAction[player] = t

	local current = queued[player]
	if current and current.teleporting then
		return
	end
	if current and current.cityId == cityId then
		return
	end
	leaveQueue(player)

	local placeId = CityDirectory.ResolvePlaceId(cfg)
	if not CityDirectory.Mock and placeId == 0 then
		notice(
			player,
			"ยังไม่ได้ใส่ PlaceId ของ "
				.. cfg.Name
				.. " ใน Config.luau (ใส่ Config.CityPlaceId)",
			"error"
		)
		return
	end

	local state: QueueState = {
		cityId = cityId,
		sortKey = QueueService.Now(),
		joinedAt = os.clock(),
		lastRefresh = os.clock(),
		position = 1,
		total = math.max(1, (queueLength[cityId] or 0) + 1),
		teleporting = false,
	}
	queued[player] = state
	if not QueueService.Set(cityId, player.UserId, state.sortKey) then
		queued[player] = nil
		notice(
			player,
			"เข้าคิวไม่สำเร็จ ลองใหม่อีกครั้ง",
			"error"
		)
		return
	end

	-- ส่งสถานะให้ client เปลี่ยนการ์ดเป็น "กำลังเข้า..." + เปิด Queue System GUI ทันที
	StateRemote:FireClient(player, buildState(player))
	notice(player, "กำลังเข้า " .. cfg.Name .. " — อยู่ในระบบคิว", "info")

	-- ตั้งเวลาตรวจซ้ำหลังพ้นช่วงโชว์ขั้นต่ำ MIN_DISPLAY เพื่อให้วาปลื่นไม่รอ poll รอบถัดไปนาน
	task.delay(MIN_DISPLAY + 0.05, function()
		if queued[player] == state and not state.teleporting and player.Parent then
			processCity(cityId, true)
			if player.Parent then
				StateRemote:FireClient(player, buildState(player))
			end
		end
	end)
end)

LeaveRemote.OnServerEvent:Connect(function(player: Player)
	local state = queued[player]
	if state and not state.teleporting then
		local cfg = CityDirectory.GetCityConfig(state.cityId)
		leaveQueue(player)
		notice(
			player,
			"ยกเลิกการเข้า "
				.. (if cfg then cfg.Name else "เซิร์ฟ")
				.. " แล้ว",
			"info"
		)
		StateRemote:FireClient(player, buildState(player))
	end
end)

RefreshRemote.OnServerEvent:Connect(function(player: Player)
	local t = os.clock()
	if lastAction[player] and t - lastAction[player] < 0.6 then
		return
	end
	lastAction[player] = t
	task.spawn(function()
		for _, cfg in Config.Cities do
			processCity(cfg.Id, true)
		end
		if player.Parent then
			StateRemote:FireClient(player, buildState(player))
			notice(player, "รีเฟรชรายการห้องเรียบร้อย", "info")
		end
	end)
end)

DirectWarpRemote.OnServerEvent:Connect(function(player: Player, placeId: any, label: any)
	if not canDirectWarp(player) then
		notice(player, "คุณไม่มีสิทธิ์วาปตรงด้วย PlaceId", "error")
		return
	end
	local t = os.clock()
	if lastAction[player] and t - lastAction[player] < 1.2 then
		return
	end
	lastAction[player] = t

	local numericId = tonumber(placeId)
	if not numericId or numericId <= 0 or math.floor(numericId) ~= numericId then
		notice(player, "กรุณาใส่เลข PlaceId ที่ถูกต้อง", "error")
		return
	end

	leaveQueue(player)
	local targetLabel = if type(label) == "string" and label ~= "" then label else ("Place #" .. tostring(numericId))
	if not CityDirectory.Mock then
		TeleportStateRemote:FireClient(player, "starting", targetLabel, "PlaceId: " .. tostring(numericId))
	end
	local ok, err = CityDirectory.TeleportToPlaceId(player, numericId, targetLabel)
	if ok then
		notice(player, "กำลังวาปไป " .. targetLabel .. " ...", "success")
	elseif err == "MOCK" then
		TeleportStateRemote:FireClient(player, "mock", targetLabel, "PlaceId: " .. tostring(numericId))
		notice(
			player,
			"[ทดสอบใน Studio] จำลองการวาปไป " .. targetLabel,
			"success"
		)
	else
		local friendly = tostring(err)
		TeleportStateRemote:FireClient(player, "failed", targetLabel, friendly)
		notice(player, "วาปไม่สำเร็จ: " .. friendly, "error")
	end
end)

TeleportService.TeleportInitFailed:Connect(function(player: Player, result, message: string)
	local friendly = CityDirectory.FormatTeleportError(result, message)
	local state = queued[player]
	if state and state.teleporting then
		local cfg = CityDirectory.GetCityConfig(state.cityId)
		CityDirectory.ReleaseClaim(state.cityId, player.UserId)
		state.teleporting = false
		QueueService.Set(state.cityId, player.UserId, state.sortKey)
		TeleportStateRemote:FireClient(
			player,
			"failed",
			if cfg then cfg.Name else "เซิร์ฟปลายทาง",
			friendly
		)
		notice(
			player,
			"Teleport ล้มเหลว: "
				.. friendly
				.. " (กลับเข้าคิวตำแหน่งเดิม)",
			"error"
		)
		StateRemote:FireClient(player, buildState(player))
	else
		TeleportStateRemote:FireClient(player, "failed", "Place ปลายทาง", friendly)
		notice(player, "Teleport ล้มเหลว: " .. friendly, "error")
	end
	warn("[Lobby] TeleportInitFailed", player.Name, result, message)
end)

Players.PlayerRemoving:Connect(function(player)
	leaveQueue(player)
	lastAction[player] = nil
end)

-- ลูปหลัก (poll 15 ห้องอย่างลื่นไหล)
task.spawn(function()
	while true do
		pollCycle += 1
		for _, cfg in Config.Cities do
			task.spawn(processCity, cfg.Id, pollCycle == 1)
		end
		task.wait(Config.Queue.PollInterval)
		broadcast()
	end
end)

Players.PlayerAdded:Connect(function(player)
	task.defer(function()
		StateRemote:FireClient(player, buildState(player))
	end)
end)

if CityDirectory.Mock then
	print(
		"[Lobby] Studio Server Portal mode: 5 ห้องเทรนนิ่ง + 10 ห้อง RP พร้อมทดสอบคิวและหน้าโหลด 0%->100%"
	)
end
