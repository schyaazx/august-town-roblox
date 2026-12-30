--[[
	CityServer — จุดเริ่มของเซิร์ฟเมือง (เซิร์ฟ 1/2/3 ใช้สคริปต์ชุดเดียวกัน)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local TeleportService = game:GetService("TeleportService")

local Config = require(ReplicatedStorage.Shared.Config)
local CityDirectory = require(ServerScriptService.ServerShared.CityDirectory)

local Server = script.Parent
local Remotes = require(Server.Remotes)
local Presence = require(Server.Presence)
local PlayerData = require(Server.PlayerData)
local Health = require(Server.Health)
local Inventory = require(Server.Inventory)
local Combat = require(Server.Combat)
local Shop = require(Server.Shop)
local NameTags = require(Server.NameTags)
local MapBuilder = require(Server.MapBuilder)
local Admin = require(Server.Admin)
local _ = Combat -- โหลดเพื่อผูก Remote

Players.CharacterAutoLoads = false

-- ใน Studio: คัดลอกไฟล์อนิเมชัน KeyframeSequence ทั้งหมดเข้า ServerStorage/AnimSaves เพื่อให้เปิดแก้ใน Animation Editor ได้ทันที
if RunService:IsStudio() then
	local animRoot = ReplicatedStorage:FindFirstChild("Animations")
	if animRoot then
		local animSaves = ServerStorage:FindFirstChild("AnimSaves")
		if not animSaves then
			local m = Instance.new("Model")
			m.Name = "AnimSaves"
			m.Parent = ServerStorage
			animSaves = m
		end
		for _, rigName in { "R15", "R6" } do
			local rigFolder = animRoot:FindFirstChild(rigName)
			if rigFolder then
				for _, child in rigFolder:GetChildren() do
					if child:IsA("KeyframeSequence") then
						local savedName = rigName .. "_" .. child.Name
						if not animSaves:FindFirstChild(savedName) then
							local clone = child:Clone()
							clone.Name = savedName
							clone.Parent = animSaves
						end
					end
				end
			end
		end
	end
end

MapBuilder.Build()
Shop.Init()
Admin.Init()
Presence.Start()

-- ค่าเลือดตอนเกิดครั้งถัดไป + เกิดที่โรงพยาบาลไหม
local nextSpawn: { [Player]: { health: number, hospital: boolean } } = {}

PlayerData.BeforeSave = function(player, data)
	if player.Character then
		data.Health = Health.GetSaveHealth(player)
	end
	data.Armor = Health.GetArmor(player)
end

local function spawnPlayer(player: Player, health: number, hospital: boolean)
	if not player.Parent then
		return
	end
	nextSpawn[player] = { health = health, hospital = hospital }
	player:LoadCharacterAsync()
end

local function onCharacter(player: Player, char: Model)
	local info = nextSpawn[player] or { health = Config.Player.MaxHealth, hospital = false }
	nextSpawn[player] = nil

	Health.SetupCharacter(player, char, info.health)
	if info.hospital then
		local cf = MapBuilder.GetHospitalCFrame()
		if cf then
			char:PivotTo(cf)
		end
	end
	task.spawn(NameTags.Attach, player, char)
	Inventory.Sync(player)

	-- ตกแมพ / ตัวละครหาย → เกิดใหม่ที่โรงพยาบาล
	local hum = char:FindFirstChildOfClass("Humanoid")
	local handled = false
	local function lost()
		if handled then
			return
		end
		handled = true
		task.wait(2)
		if player.Parent and (player.Character == char or player.Character == nil) then
			spawnPlayer(player, Config.Downed.RespawnHealth, true)
		end
	end
	if hum then
		hum.Died:Connect(lost)
	end
	char.AncestryChanged:Connect(function(_, parent)
		if parent == nil and player.Character == char then
			lost()
		end
	end)
end

Health.OnRespawnRequest = function(player)
	Inventory.Unequip(player)
	spawnPlayer(player, Config.Downed.RespawnHealth, true)
	Remotes.Notify:FireClient(player, "คุณถูกส่งตัวไปโรงพยาบาล", "info")
end

local function onPlayerAdded(player: Player)
	if not Presence.CheckPlayer(player) then
		return
	end
	player.CharacterAdded:Connect(function(char)
		onCharacter(player, char)
	end)
	if not PlayerData.Load(player) then
		return
	end
	local data = PlayerData.Get(player) :: PlayerData.Data
	player:SetAttribute("Armor", data.Armor)
	player:SetAttribute("Money", data.Money)
	if data.Health <= 0 then
		spawnPlayer(player, Config.Downed.RespawnHealth, true)
	else
		spawnPlayer(player, data.Health, false)
	end
	Remotes.Notify:FireClient(player, "ยินดีต้อนรับสู่ " .. Presence.City.Name, "info")
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, p in Players:GetPlayers() do
	task.spawn(onPlayerAdded, p)
end

local pendingCityClaims: { [Player]: number } = {}
local lastSwitchAt: { [Player]: number } = {}

local function canDirectWarp(player: Player): boolean
	local mode: any = Config.AllowDirectPlaceIdWarp
	if mode == "all" then
		return true
	elseif mode == "admin" then
		return Admin.IsAdmin(player)
	end
	return false
end

local function releasePendingClaim(player: Player)
	local cid = pendingCityClaims[player]
	if cid then
		pendingCityClaims[player] = nil
		CityDirectory.ReleaseClaim(cid, player.UserId)
	end
end

Players.PlayerRemoving:Connect(function(player)
	nextSpawn[player] = nil
	lastSwitchAt[player] = nil
	releasePendingClaim(player)
end)

Remotes.GetServers.OnServerInvoke = function(player: Player)
	local cities = {}
	for _, cfg in Config.Cities do
		local status = CityDirectory.GetStatus(cfg.Id)
		local placeId = CityDirectory.ResolvePlaceId(cfg)
		table.insert(cities, {
			Id = cfg.Id,
			Name = cfg.Name,
			Description = cfg.Description,
			Players = if status then status.Players else 0,
			Pending = if status then status.Pending else 0,
			Max = cfg.MaxPlayers,
			Online = if status then status.Online else false,
			PlaceId = placeId,
			Configured = placeId ~= 0,
		})
	end
	return {
		currentCityId = Presence.City.Id,
		lobbyPlaceId = Config.LobbyPlaceId,
		mock = CityDirectory.Mock,
		canDirectWarp = canDirectWarp(player),
		cities = cities,
		extraPlaces = Config.ExtraPlaces or {},
	}
end

local function doReturnToLobby(player: Player)
	if CityDirectory.Mock then
		Remotes.TeleportStatus:FireClient(player, "mock", "หน้าเลือกเซิร์ฟ (Lobby)", "Config.LobbyPlaceId: " .. tostring(Config.LobbyPlaceId))
		Remotes.Notify:FireClient(player, "[ทดสอบใน Studio] จำลองการกลับ Lobby", "good")
		return
	end
	if Config.LobbyPlaceId == 0 then
		Remotes.Notify:FireClient(player, "ยังไม่ได้ตั้งค่า Config.LobbyPlaceId ใน Config.luau", "bad")
		return
	end
	PlayerData.Save(player, false)
	Remotes.TeleportStatus:FireClient(player, "starting", "หน้าเลือกเซิร์ฟ (Lobby)", "กำลังบันทึกข้อมูลและย้ายกลับ Lobby...")
	local ok, err = CityDirectory.TeleportToLobby({ player })
	if not ok then
		local friendly = tostring(err or "กลับ Lobby ไม่สำเร็จ ลองใหม่")
		Remotes.TeleportStatus:FireClient(player, "failed", "Lobby", friendly)
		Remotes.Notify:FireClient(player, friendly, "bad")
	end
end

-- กลับ Lobby (รองรับปุ่มเดิมและ remote เดิม)
Remotes.BackToLobby.OnServerEvent:Connect(function(player)
	local t = os.clock()
	if lastSwitchAt[player] and t - lastSwitchAt[player] < 1.5 then
		return
	end
	lastSwitchAt[player] = t
	doReturnToLobby(player)
end)

-- สลับเซิร์ฟ / วาปข้าม Place จากในเมือง
Remotes.SwitchServer.OnServerEvent:Connect(function(player: Player, action: any, targetId: any, label: any)
	local t = os.clock()
	if lastSwitchAt[player] and t - lastSwitchAt[player] < 1.5 then
		return
	end
	lastSwitchAt[player] = t

	local char = player.Character
	if char and char:GetAttribute("Downed") == true and not Admin.IsAdmin(player) then
		Remotes.Notify:FireClient(player, "ไม่สามารถย้ายเซิร์ฟขณะกำลังสลบได้", "bad")
		return
	end

	if action == "lobby" then
		doReturnToLobby(player)
	elseif action == "city" then
		if typeof(targetId) ~= "number" then
			return
		end
		local cfg = CityDirectory.GetCityConfig(targetId)
		if not cfg then
			Remotes.Notify:FireClient(player, "ไม่พบเซิร์ฟที่เลือก", "bad")
			return
		end
		if targetId == Presence.City.Id then
			Remotes.Notify:FireClient(player, "คุณอยู่ที่ " .. cfg.Name .. " อยู่แล้ว", "info")
			return
		end
		local placeId = CityDirectory.ResolvePlaceId(cfg)
		if not CityDirectory.Mock and placeId == 0 then
			Remotes.Notify:FireClient(player, "ยังไม่ได้ใส่ PlaceId ของ " .. cfg.Name .. " ใน Config.luau", "bad")
			return
		end
		if not CityDirectory.TryClaim(targetId, player.UserId) then
			Remotes.Notify:FireClient(player, cfg.Name .. " เต็มแล้ว กรุณาลองใหม่อีกครั้ง", "bad")
			return
		end
		pendingCityClaims[player] = targetId
		PlayerData.Save(player, false)
		if not CityDirectory.Mock then
			Remotes.TeleportStatus:FireClient(player, "starting", cfg.Name, "บันทึกข้อมูลแล้ว กำลังเดินทาง...")
		end
		local ok, err = CityDirectory.Teleport(player, targetId)
		if ok then
			Remotes.Notify:FireClient(player, "กำลังย้ายไป " .. cfg.Name .. " ...", "good")
		elseif err == "MOCK" then
			local detail = if placeId ~= 0
				then ("PlaceId: " .. tostring(placeId))
				else "ยังไม่ได้ตั้งค่า Config.CityPlaceId / PlaceId (โหมดทดสอบ Studio)"
			Remotes.TeleportStatus:FireClient(player, "mock", cfg.Name, detail)
			Remotes.Notify:FireClient(player, "[ทดสอบใน Studio] จำลองการย้ายไป " .. cfg.Name, "good")
			task.delay(2.2, function()
				releasePendingClaim(player)
			end)
		else
			releasePendingClaim(player)
			local friendly = tostring(err or "ย้ายเซิร์ฟไม่สำเร็จ")
			Remotes.TeleportStatus:FireClient(player, "failed", cfg.Name, friendly)
			Remotes.Notify:FireClient(player, "ย้ายเซิร์ฟไม่สำเร็จ: " .. friendly, "bad")
		end
	elseif action == "place" then
		if not canDirectWarp(player) then
			Remotes.Notify:FireClient(player, "คุณไม่มีสิทธิ์วาปตรงด้วย PlaceId", "bad")
			return
		end
		local numericId = tonumber(targetId)
		if not numericId or numericId <= 0 or math.floor(numericId) ~= numericId then
			Remotes.Notify:FireClient(player, "เลข PlaceId ไม่ถูกต้อง", "bad")
			return
		end
		local targetLabel = if type(label) == "string" and label ~= "" then label else ("Place #" .. tostring(numericId))
		PlayerData.Save(player, false)
		if not CityDirectory.Mock then
			Remotes.TeleportStatus:FireClient(player, "starting", targetLabel, "PlaceId: " .. tostring(numericId))
		end
		local ok, err = CityDirectory.TeleportToPlaceId(player, numericId, targetLabel)
		if ok then
			Remotes.Notify:FireClient(player, "กำลังวาปไป " .. targetLabel .. " ...", "good")
		elseif err == "MOCK" then
			Remotes.TeleportStatus:FireClient(player, "mock", targetLabel, "PlaceId: " .. tostring(numericId))
			Remotes.Notify:FireClient(player, "[ทดสอบใน Studio] จำลองการวาปไป " .. targetLabel, "good")
		else
			local friendly = tostring(err or "วาปไม่สำเร็จ")
			Remotes.TeleportStatus:FireClient(player, "failed", targetLabel, friendly)
			Remotes.Notify:FireClient(player, "วาปไม่สำเร็จ: " .. friendly, "bad")
		end
	end
end)

TeleportService.TeleportInitFailed:Connect(function(player: Player, result, message: string)
	releasePendingClaim(player)
	local friendly = CityDirectory.FormatTeleportError(result, message)
	Remotes.TeleportStatus:FireClient(player, "failed", "วาปไม่สำเร็จ", friendly)
	Remotes.Notify:FireClient(player, "วาปไม่สำเร็จ: " .. friendly, "bad")
	warn("[City] TeleportInitFailed", player.Name, result, message)
end)

-- เงินเดือน
task.spawn(function()
	while true do
		task.wait(Config.Player.PaycheckInterval)
		for _, player in Players:GetPlayers() do
			if PlayerData.Get(player) then
				Inventory.AddMoney(player, Config.Player.Paycheck)
				Remotes.Notify:FireClient(player, "ได้รับเงินเดือน $" .. Config.Player.Paycheck, "good")
			end
		end
	end
end)

print("[City] เริ่มเซิร์ฟ", Presence.City.Name, "| Mock:", CityDirectory.Mock)
