--[[
	LobbyServer — หน้าเลือกเซิร์ฟ + ระบบคิว + วาปข้าม Place
	ทุกครั้งที่กด "เข้าเซิร์ฟ" ผู้เล่นจะเข้าคิวก่อนเสมอ (คิวว่าง = เข้าทันที)
	ถึงคิว + มีที่ว่าง → จองที่นั่ง (atomic) → ส่งหน้าโหลด → Teleport
	รองรับ: รีเฟรชทันที, PlaceId แชร์อันเดียว/แยกหลาย Place, ExtraPlaces, และวาปตรงด้วยเลข PlaceId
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
	lastRefresh: number,
	position: number?,
	total: number?,
	teleporting: boolean,
}

local queued: { [Player]: QueueState } = {}
local lastAction: { [Player]: number } = {}
local cityStatus: { [number]: any } = {}
local queueLength: { [number]: number } = {}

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

local function buildState(player: Player)
	local cities = {}
	for _, cfg in Config.Cities do
		local s = cityStatus[cfg.Id]
		local placeId = CityDirectory.ResolvePlaceId(cfg)
		table.insert(cities, {
			Id = cfg.Id,
			Name = cfg.Name,
			Description = cfg.Description,
			Players = s and s.Players or 0,
			Pending = s and s.Pending or 0,
			Max = cfg.MaxPlayers,
			Online = s and s.Online or false,
			Queue = queueLength[cfg.Id] or 0,
			PlaceId = placeId,
			Configured = placeId ~= 0,
		})
	end
	local mine = nil
	local state = queued[player]
	if state then
		mine = {
			cityId = state.cityId,
			position = state.position,
			total = state.total,
			teleporting = state.teleporting,
		}
	end
	return {
		cities = cities,
		extraPlaces = Config.ExtraPlaces or {},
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
		TeleportStateRemote:FireClient(player, "starting", cfg.Name, cfg.Description)
	end

	local ok, err = CityDirectory.Teleport(player, state.cityId)
	if ok then
		notice(player, "กำลังพาไป " .. cfg.Name .. " ...", "success")
		return
	end

	if err == "MOCK" then
		-- Studio: จำลองหน้าโหลด + วาปให้ดูสมจริง
		local detail = if placeId ~= 0
			then ("PlaceId: " .. tostring(placeId))
			else "ยังไม่ได้ตั้งค่า Config.CityPlaceId / PlaceId (โหมดทดสอบ Studio)"
		TeleportStateRemote:FireClient(player, "mock", cfg.Name, detail)
		notice(player, "[ทดสอบใน Studio] ถึงคิวแล้ว! เกมจริงจะ Teleport ไป " .. cfg.Name, "success")
		task.delay(2.2, function()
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

	-- ถ้ายังไม่ได้ตั้งค่า PlaceId ให้เอาออกจากคิวทันที (กันคิววนลูปไม่จบ)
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

	-- ล้มเหลวชั่วคราว: คืนที่นั่ง แล้วกลับเข้าคิวตำแหน่งเดิม
	if queued[player] == state and player.Parent then
		state.teleporting = false
		QueueService.Set(state.cityId, player.UserId, state.sortKey)
		notice(player, "เข้าเซิร์ฟไม่สำเร็จ: " .. friendly .. " (ยังอยู่ในคิว)", "error")
		StateRemote:FireClient(player, buildState(player))
	end
end

local processing: { [number]: boolean } = {}

local function processCityInner(cityId: number)
	local status = CityDirectory.GetStatus(cityId)
	if status then
		cityStatus[cityId] = status
	end

	local entries = QueueService.GetRange(cityId)
	queueLength[cityId] = #entries

	if not status then
		return
	end

	local free = status.Max - status.Players - status.Pending
	local now = os.clock()

	-- หา player ในห้อง Lobby นี้ที่อยู่ในคิวเซิร์ฟนี้
	local localByKey: { [string]: Player } = {}
	for player, state in queued do
		if state.cityId == cityId then
			localByKey[tostring(player.UserId)] = player
		end
	end

	local seen: { [string]: boolean } = {}
	for index, entry in entries do
		local player = localByKey[entry.key]
		if player then
			seen[entry.key] = true
			local state = queued[player]
			if state and not state.teleporting then
				state.position = index
				state.total = #entries
				-- ถึงคิว (อยู่ในกลุ่มแรกที่มีที่ว่างพอ)
				if index <= free then
					if CityDirectory.TryClaim(cityId, player.UserId) then
						state.teleporting = true
						QueueService.Remove(cityId, player.UserId)
						task.spawn(doTeleport, player, state)
					end
				end
			end
		end
	end

	-- ต่ออายุคิว / ใส่กลับถ้าหลุดจาก MemoryStore
	for key, player in localByKey do
		local state = queued[player]
		if state and not state.teleporting then
			if not seen[key] or now - state.lastRefresh >= Config.Queue.RefreshInterval then
				state.lastRefresh = now
				task.spawn(QueueService.Set, cityId, player.UserId, state.sortKey)
			end
		end
	end
end

local function processCity(cityId: number)
	if processing[cityId] then
		return
	end
	processing[cityId] = true
	local ok, err = pcall(processCityInner, cityId)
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
	if lastAction[player] and t - lastAction[player] < 1 then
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
		notice(player, "ยังไม่ได้ใส่ PlaceId ของ " .. cfg.Name .. " ใน Config.luau (ใส่ Config.CityPlaceId หรือ Cities.PlaceId)", "error")
		return
	end

	local state: QueueState = {
		cityId = cityId,
		sortKey = QueueService.Now(),
		lastRefresh = os.clock(),
		position = nil,
		total = nil,
		teleporting = false,
	}
	queued[player] = state
	if QueueService.Set(cityId, player.UserId, state.sortKey) then
		notice(player, "เข้าคิว " .. cfg.Name .. " แล้ว", "info")
	else
		queued[player] = nil
		notice(player, "เข้าคิวไม่สำเร็จ ลองใหม่อีกครั้ง", "error")
		return
	end
	task.spawn(function()
		processCity(cityId)
		if player.Parent then
			StateRemote:FireClient(player, buildState(player))
		end
	end)
end)

LeaveRemote.OnServerEvent:Connect(function(player: Player)
	local state = queued[player]
	if state and not state.teleporting then
		leaveQueue(player)
		notice(player, "ออกจากคิวแล้ว", "info")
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
			processCity(cfg.Id)
		end
		if player.Parent then
			StateRemote:FireClient(player, buildState(player))
			notice(player, "อัปเดตรายชื่อเซิร์ฟแล้ว", "info")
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
		notice(player, "[ทดสอบใน Studio] จำลองการวาปไป " .. targetLabel, "success")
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
		TeleportStateRemote:FireClient(player, "failed", if cfg then cfg.Name else "เซิร์ฟปลายทาง", friendly)
		notice(player, "Teleport ล้มเหลว: " .. friendly .. " (กลับเข้าคิวตำแหน่งเดิม)", "error")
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

-- ลูปหลัก
task.spawn(function()
	while true do
		for _, cfg in Config.Cities do
			task.spawn(processCity, cfg.Id)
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
	print("[Lobby] Studio mode: ใช้ข้อมูลจำลอง (เซิร์ฟ 1 = 18/50 ทดสอบวาป, เซิร์ฟ 3 = เต็ม ทดสอบคิว)")
end
