--[[
	Health — เลือด / เกราะ / ล้ม (Downed) / ชุบ / เกิดที่โรงพยาบาล
	- ห้ามตัวละครตายจริง: เลือดหมด = ล้ม รอหมอ/เพื่อนชุบ (กดค้าง E) หรือรอครบเวลาแล้วไปโรงพยาบาล
	- เกราะรับดาเมจก่อนเลือด
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(script.Parent.Remotes)
local Ragdoll = require(script.Parent.Ragdoll)
local State = require(script.Parent.State)

local Health = {}

-- callback ให้โมดูลอื่นผูก (หลีกเลี่ยง require วน)
Health.OnDowned = {} :: { (player: Player, attacker: Player?) -> () }
Health.OnRespawnRequest = nil :: ((player: Player) -> ())?

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function getHumanoid(char: Model?): Humanoid?
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function playSound(parent: Instance, soundId: string, volume: number?)
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume or 0.8
	sound.RollOffMaxDistance = 80
	sound.Parent = parent
	sound:Play()
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	task.delay(6, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end
Health.PlaySound = playSound

function Health.GetArmor(player: Player): number
	return player:GetAttribute("Armor") or 0
end

function Health.SetArmor(player: Player, value: number)
	player:SetAttribute("Armor", math.clamp(math.floor(value + 0.5), 0, Config.Player.MaxArmor))
end

function Health.IsDowned(char: Model?): boolean
	return char ~= nil and char:GetAttribute("Downed") == true
end

function Health.IsAlive(char: Model?): boolean
	local hum = getHumanoid(char)
	return hum ~= nil and hum.Health > 0 and not Health.IsDowned(char)
end

-- ======================== ล้ม / ชุบ ========================

local function removePrompt(char: Model)
	local root = char:FindFirstChild("HumanoidRootPart")
	local prompt = root and root:FindFirstChild("RevivePrompt")
	if prompt then
		prompt:Destroy()
	end
end

function Health.Revive(player: Player, rescuer: Player?)
	local char = player.Character
	local hum = getHumanoid(char)
	if not char or not hum or not Health.IsDowned(char) then
		return
	end
	removePrompt(char)
	char:SetAttribute("Downed", nil)
	char:SetAttribute("BleedEnd", nil)
	Ragdoll.Disable(char)
	hum.Health = Config.Downed.ReviveHealth
	State.resetCombat(player)
	State.refreshSpeed(player)
	Remotes.Downed:FireClient(player, false, 0)
	if rescuer then
		Remotes.Notify:FireClient(player, rescuer.DisplayName .. " ชุบคุณแล้ว", "good")
		Remotes.Notify:FireClient(rescuer, "ชุบ " .. player.DisplayName .. " สำเร็จ", "good")
	end
end

function Health.SetDowned(player: Player, attacker: Player?)
	local char = player.Character
	local hum = getHumanoid(char)
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not hum or not root or Health.IsDowned(char) then
		return
	end
	hum.Health = 1
	local bleedEnd = now() + Config.Downed.BleedOutTime
	char:SetAttribute("Downed", true)
	char:SetAttribute("BleedEnd", bleedEnd)

	local s = State.get(player)
	s.winding = nil
	s.windToken += 1
	s.busyToken += 1
	s.busyUntil = 0
	s.execUntil = 0
	s.ram = false
	s.sprinting = false
	s.crouching = false
	char:SetAttribute("Ram", nil)
	char:SetAttribute("Sprinting", nil)
	char:SetAttribute("Crouching", nil)

	for _, callback in Health.OnDowned do
		task.spawn(callback, player, attacker)
	end

	Ragdoll.Enable(char)
	State.refreshSpeed(player)
	playSound(root, Config.Sounds.Downed, 1)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RevivePrompt"
	prompt.ActionText = "ช่วยชุบ"
	prompt.ObjectText = player.DisplayName
	prompt.HoldDuration = Config.Downed.ReviveHoldTime
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = root
	prompt.Triggered:Connect(function(rescuer)
		if rescuer == player then
			return
		end
		if not Health.IsAlive(rescuer.Character) then
			return
		end
		Health.Revive(player, rescuer)
	end)

	Remotes.Downed:FireClient(player, true, bleedEnd)
	if attacker then
		Remotes.Notify:FireClient(attacker, "คุณล้ม " .. player.DisplayName, "info")
	end
end

-- ======================== ดาเมจ / ฮีล ========================

local function knockDownDummy(char: Model, hum: Humanoid)
	if Health.IsDowned(char) then
		return
	end
	local spawnCf = char:GetAttribute("SpawnCF") :: CFrame?
	local ds = State.get(char)
	ds.winding = nil
	ds.windToken += 1
	ds.execUntil = 0
	char:SetAttribute("Downed", true)
	Ragdoll.Enable(char)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		playSound(root, Config.Sounds.Downed, 0.9)
	end
	task.delay(1.7, function()
		if not char.Parent then
			return
		end
		Ragdoll.Disable(char)
		char:SetAttribute("Downed", nil)
		hum.Health = hum.MaxHealth
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
		if typeof(spawnCf) == "CFrame" then
			char:PivotTo(spawnCf)
		end
	end)
end

-- ล้มทันทีในทีเดียว (ทะลุเกราะ) ใช้กับ "ไม้ตีหัวติด 100" และ "ปากฉลามแทงติดอีโม"
function Health.InstaDown(char: Model, attacker: Player?): (number, boolean)
	local hum = getHumanoid(char)
	if not hum or hum.Health <= 0 or Health.IsDowned(char) then
		return 0, false
	end
	local player = Players:GetPlayerFromCharacter(char)
	if player then
		Health.SetDowned(player, attacker)
	else
		knockDownDummy(char, hum)
	end
	return 100, true
end

-- คืนค่า (ดาเมจที่โดนจริง, ล้มไหม)
function Health.Damage(char: Model, amount: number, attacker: Player?): (number, boolean)
	local hum = getHumanoid(char)
	if not hum or hum.Health <= 0 or Health.IsDowned(char) then
		return 0, false
	end
	local player = Players:GetPlayerFromCharacter(char)
	local remaining = amount

	if player then
		local armor = Health.GetArmor(player)
		if armor > 0 then
			local absorbed = math.min(armor, remaining)
			Health.SetArmor(player, armor - absorbed)
			remaining -= absorbed
		end
	end

	if hum.Health - remaining <= 0 then
		if player then
			Health.SetDowned(player, attacker)
		else
			knockDownDummy(char, hum)
		end
		return amount, true
	end
	hum.Health -= remaining
	return amount, false
end

function Health.Heal(player: Player, amount: number): boolean
	local hum = getHumanoid(player.Character)
	if not hum or not Health.IsAlive(player.Character) then
		return false
	end
	hum.Health = math.min(hum.MaxHealth, hum.Health + amount)
	return true
end

function Health.AddArmor(player: Player, amount: number): boolean
	if not Health.IsAlive(player.Character) then
		return false
	end
	Health.SetArmor(player, Health.GetArmor(player) + amount)
	return true
end

-- ค่าเลือดตอนนี้ (สำหรับเซฟ) ล้มอยู่ = 0
function Health.GetSaveHealth(player: Player): number
	local char = player.Character
	local hum = getHumanoid(char)
	if not hum then
		return Config.Player.MaxHealth
	end
	if Health.IsDowned(char) then
		return 0
	end
	return math.floor(hum.Health)
end

-- ======================== ตั้งค่าตัวละคร ========================

function Health.SetupCharacter(player: Player, char: Model, startHealth: number)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then
		return
	end
	hum.BreakJointsOnDeath = false
	hum.RequiresNeck = false
	hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	hum.MaxHealth = Config.Player.MaxHealth
	hum.Health = math.clamp(startHealth, 1, hum.MaxHealth)
	State.resetCombat(player)
	State.refreshSpeed(player)

	-- กันเลือดหมดจากแหล่งอื่น (เช่นสคริปต์แมพ)
	hum.HealthChanged:Connect(function(hp)
		if hp <= 0 and char.Parent and not Health.IsDowned(char) then
			hum.Health = 1
			Health.SetDowned(player, nil)
		end
	end)
end

Remotes.RequestRespawn.OnServerEvent:Connect(function(player)
	local char = player.Character
	if not char or not Health.IsDowned(char) then
		return
	end
	local bleedEnd = char:GetAttribute("BleedEnd") or 0
	if now() + 0.5 < bleedEnd then
		Remotes.Notify:FireClient(
			player,
			"ยังไปโรงพยาบาลไม่ได้ รออีก "
				.. math.ceil(bleedEnd - now())
				.. " วิ",
			"bad"
		)
		return
	end
	if Health.OnRespawnRequest then
		Health.OnRespawnRequest(player)
	end
end)

return Health
