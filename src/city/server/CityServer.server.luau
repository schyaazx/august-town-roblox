--[[
	CityServer — จุดเริ่มของเซิร์ฟเมือง (เซิร์ฟ 1/2/3 ใช้สคริปต์ชุดเดียวกัน)
]]

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

Players.PlayerRemoving:Connect(function(player)
	nextSpawn[player] = nil
end)

-- กลับ Lobby
Remotes.BackToLobby.OnServerEvent:Connect(function(player)
	if CityDirectory.Mock or Config.LobbyPlaceId == 0 then
		Remotes.Notify:FireClient(player, "ทดสอบใน Studio: กลับ Lobby ไม่ได้ (ต้อง Publish ก่อน)", "bad")
		return
	end
	PlayerData.Save(player, false)
	if not CityDirectory.TeleportToLobby({ player }) then
		Remotes.Notify:FireClient(player, "กลับ Lobby ไม่สำเร็จ ลองใหม่", "bad")
	end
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
