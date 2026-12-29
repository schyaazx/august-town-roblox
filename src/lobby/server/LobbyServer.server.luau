--[[
	LobbyServer — หน้าเลือกเซิร์ฟ + ระบบคิว
	ทุกครั้งที่กด "เข้าเซิร์ฟ" ผู้เล่นจะเข้าคิวก่อนเสมอ (คิวว่าง = เข้าทันที)
	ถึงคิว + มีที่ว่าง → จองที่นั่ง (atomic) → Teleport
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local CityDirectory = require(ServerScriptService.ServerShared.CityDirectory)
local QueueService = require(script.Parent.QueueService)

local JoinRemote = Net.Event("LobbyJoin")
local LeaveRemote = Net.Event("LobbyLeave")
local StateRemote = Net.Event("LobbyState")
local NoticeRemote = Net.Event("LobbyNotice")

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
		table.insert(cities, {
			Id = cfg.Id,
			Name = cfg.Name,
			Description = cfg.Description,
			Players = s and s.Players or 0,
			Pending = s and s.Pending or 0,
			Max = cfg.MaxPlayers,
			Online = s and s.Online or false,
			Queue = queueLength[cfg.Id] or 0,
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
	return { cities = cities, myQueue = mine, mock = CityDirectory.Mock }
end

local function broadcast()
	for _, player in Players:GetPlayers() do
		StateRemote:FireClient(player, buildState(player))
	end
end

local function doTeleport(player: Player, state: QueueState)
	local cfg = CityDirectory.GetCityConfig(state.cityId)
	local ok, err = CityDirectory.Teleport(player, state.cityId)
	if ok then
		notice(player, "กำลังพาไป " .. cfg.Name .. " ...", "success")
		return
	end

	if err == "MOCK" then
		-- Studio: Teleport ใช้ไม่ได้ จำลองว่าได้ที่แล้ว
		notice(player, "[ทดสอบใน Studio] ถึงคิวแล้ว! เกมจริงจะ Teleport ไป " .. cfg.Name, "success")
		task.delay(3, function()
			CityDirectory.ReleaseClaim(state.cityId, player.UserId)
			if queued[player] == state then
				queued[player] = nil
			end
		end)
		return
	end

	-- ล้มเหลว: คืนที่นั่ง แล้วกลับเข้าคิวตำแหน่งเดิม
	CityDirectory.ReleaseClaim(state.cityId, player.UserId)
	if queued[player] == state and player.Parent then
		state.teleporting = false
		QueueService.Set(state.cityId, player.UserId, state.sortKey)
		notice(player, "เข้าเซิร์ฟไม่สำเร็จ: " .. tostring(err) .. " (ยังอยู่ในคิว)", "error")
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
		StateRemote:FireClient(player, buildState(player))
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

TeleportService.TeleportInitFailed:Connect(function(player: Player, result, message: string)
	local state = queued[player]
	if not state or not state.teleporting then
		return
	end
	CityDirectory.ReleaseClaim(state.cityId, player.UserId)
	state.teleporting = false
	QueueService.Set(state.cityId, player.UserId, state.sortKey)
	notice(player, "Teleport ล้มเหลว (" .. tostring(result) .. ") — กลับเข้าคิวตำแหน่งเดิม", "error")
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
	print("[Lobby] Studio mode: ใช้ข้อมูลจำลอง (เซิร์ฟ 1 เต็ม เพื่อทดสอบคิว)")
end
