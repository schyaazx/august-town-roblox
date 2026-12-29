--[[
	Combat — ระบบตีแบบ FiveM (server-authoritative)

	ไม้ (Bat)        : ง้างนาน ระยะไกล ดาเมจสูง คริแล้วตีล้ม (stagger)
	ปากฉลาม (Knife)  : แทงเร็ว ระยะสั้น ดาเมจต่ำ
	                   ถ้าแทงโดนคนที่ "กำลังง้างไม้" = สวน! (ดาเมจพิเศษ + ยกเลิกไม้ + ศัตรูชะงัก)
	หลบ (Dodge)      : มีช่วงอมตะสั้น ๆ ตีไม่เข้า
	รำ (Ram)         : ท่ารำแบบ FiveM ออกท่าแล้วตีภายในเวลาสั้น ๆ จะง้างเร็วขึ้น
	ล็อคเป้า         : Client หันหาเป้า แล้วส่ง targetHint มาให้ Server ช่วยเลือกเป้า
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local WeaponDefs = require(ReplicatedStorage.Shared.WeaponDefs)
local Remotes = require(script.Parent.Remotes)
local Health = require(script.Parent.Health)
local Inventory = require(script.Parent.Inventory)
local State = require(script.Parent.State)

local Combat = {}

local C = Config.Combat
local LATENCY_PAD = 2 -- เผื่อระยะจาก lag
local EMOTES = { HandsUp = true, Wave = true, Salute = true }

local rng = Random.new()

local function rootOf(char: Model?): BasePart?
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- รายชื่อเป้าที่ตีได้ (ผู้เล่น + หุ่นซ้อม)
local function getTargets(): { Model }
	local list = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	for _, dummy in CollectionService:GetTagged("Dummy") do
		if dummy:IsA("Model") then
			table.insert(list, dummy)
		end
	end
	return list
end

local function inFront(attackerRoot: BasePart, targetRoot: BasePart, range: number): (boolean, number)
	local offset = targetRoot.Position - attackerRoot.Position
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local dist = flat.Magnitude
	if dist > range or math.abs(offset.Y) > 6 then
		return false, dist
	end
	if dist < 1.5 then
		return true, dist
	end
	local look = attackerRoot.CFrame.LookVector
	local lookFlat = Vector3.new(look.X, 0, look.Z).Unit
	return lookFlat:Dot(flat.Unit) >= C.HitAngleDot, dist
end

local function findTarget(attackerChar: Model, range: number, hint: Instance?): Model?
	local aRoot = rootOf(attackerChar)
	if not aRoot then
		return nil
	end
	local reach = range + LATENCY_PAD

	-- เป้าที่ล็อคไว้ก่อน
	if typeof(hint) == "Instance" and hint:IsA("Model") and hint ~= attackerChar then
		local tRoot = rootOf(hint)
		if tRoot and Health.IsAlive(hint) then
			local ok = inFront(aRoot, tRoot, reach)
			if ok then
				return hint
			end
		end
	end

	local best, bestDist = nil, math.huge
	for _, char in getTargets() do
		if char ~= attackerChar and Health.IsAlive(char) then
			local tRoot = rootOf(char)
			if tRoot then
				local ok, dist = inFront(aRoot, tRoot, reach)
				if ok and dist < bestDist then
					best, bestDist = char, dist
				end
			end
		end
	end
	return best
end

local function stagger(target: Model, duration: number)
	local key = State.keyFromCharacter(target)
	local s = State.get(key)
	s.staggerUntil = math.max(s.staggerUntil, os.clock() + duration)
	-- ยกเลิกการง้าง/ใช้ของของเป้า
	s.winding = nil
	s.windToken += 1
	Remotes.Pose:FireAllClients(target, "Stagger", duration)
	if key:IsA("Player") then
		Inventory.CancelUse(key)
		State.refreshSpeed(key)
		task.delay(duration + 0.05, function()
			if key.Parent then
				State.refreshSpeed(key)
			end
		end)
	end
end

local function knockback(target: Model, fromRoot: BasePart, force: number)
	local tRoot = rootOf(target)
	if not tRoot then
		return
	end
	local dir = tRoot.Position - fromRoot.Position
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude < 0.01 then
		return
	end
	-- เจ้าของฟิสิกส์คือ client ของเป้า → ใช้ AssemblyLinearVelocity ได้เฉพาะ NPC
	if not Players:GetPlayerFromCharacter(target) then
		tRoot.AssemblyLinearVelocity = dir.Unit * force + Vector3.new(0, 8, 0)
	end
end

-- ======================== ตี ========================

function Combat.Attack(player: Player, hint: Instance?)
	local char = player.Character
	local root = rootOf(char)
	if not char or not root or not Health.IsAlive(char) then
		return
	end
	local s = State.get(player)
	local t = os.clock()
	if s.winding or s.staggerUntil > t or s.busyUntil > t then
		return
	end
	if t - s.lastAttack < s.cooldown then
		return
	end

	local weaponId = Inventory.GetEquipped(player) or "Fists"
	local def = WeaponDefs[weaponId] or WeaponDefs.Fists

	-- ออกจากท่ารำแล้วตีทันที = ง้างเร็วขึ้น
	local windup = def.Windup
	if s.ram or (t - s.ramEnd) <= C.RamCancelWindow then
		windup *= C.RamWindupMultiplier
	end
	if s.ram then
		s.ram = false
		s.ramEnd = t
		char:SetAttribute("Ram", nil)
	end

	s.lastAttack = t
	s.cooldown = def.Cooldown
	s.windToken += 1
	local token = s.windToken
	s.winding = { weapon = weaponId, token = token, endsAt = t + windup }
	State.refreshSpeed(player)

	Remotes.Pose:FireAllClients(char, def.Pose, windup)
	Health.PlaySound(root, Config.Sounds.Swing, 0.5)

	task.delay(windup, function()
		if s.windToken ~= token or not s.winding then
			return -- โดนสวน / ล้ม / ชะงัก ระหว่างง้าง
		end
		s.winding = nil
		State.refreshSpeed(player)
		if player.Character ~= char or not Health.IsAlive(char) then
			return
		end
		Combat.ResolveHit(player, char, weaponId, def, hint)
	end)
end

function Combat.ResolveHit(player: Player, char: Model, weaponId: string, def: any, hint: Instance?)
	local root = rootOf(char) :: BasePart
	local target = findTarget(char, def.Range, hint)
	if not target then
		return
	end
	local tKey = State.keyFromCharacter(target)
	local ts = State.get(tKey)
	local t = os.clock()

	-- หลบทัน
	if ts.dodgeUntil > t then
		Remotes.HitFx:FireAllClients(char, target, 0, "dodge")
		return
	end

	local damage: number
	local kind = "hit"
	local staggerTime = 0

	local targetWinding = ts.winding
	local targetDef = targetWinding and WeaponDefs[targetWinding.weapon]
	if def.CanCounter and targetDef and targetDef.Counterable then
		-- สวน! ปากฉลามแทงตอนอีกฝ่ายง้างไม้
		damage = def.CounterDamage
		staggerTime = def.CounterStagger
		kind = "counter"
	elseif rng:NextNumber() < def.CritChance then
		damage = def.CritDamage
		staggerTime = def.CritStagger
		kind = "crit"
	else
		damage = rng:NextInteger(def.Damage[1], def.Damage[2])
	end

	local dealt, downed = Health.Damage(target, damage, player)
	if dealt <= 0 then
		return
	end

	if tKey:IsA("Player") then
		Inventory.CancelUse(tKey)
	end
	if staggerTime > 0 and not downed then
		stagger(target, staggerTime)
	end
	knockback(target, root, if kind == "hit" then 10 else 28)

	local tRoot = rootOf(target)
	if tRoot then
		Health.PlaySound(tRoot, if kind == "hit" then Config.Sounds.Hit else Config.Sounds.Crit, if kind == "hit" then 0.7 else 1)
	end
	Remotes.HitFx:FireAllClients(char, target, dealt, kind)
	if kind == "counter" then
		Remotes.Notify:FireClient(player, "สวนสำเร็จ!", "good")
		if tKey:IsA("Player") then
			Remotes.Notify:FireClient(tKey, "โดนสวน!", "bad")
		end
	end
end

-- ======================== หลบ ========================

function Combat.Dodge(player: Player)
	local char = player.Character
	if not char or not Health.IsAlive(char) then
		return
	end
	local s = State.get(player)
	local t = os.clock()
	if t - s.lastDodge < C.DodgeCooldown - 0.15 or s.staggerUntil > t or s.busyUntil > t then
		return
	end
	s.lastDodge = t
	s.dodgeUntil = t + C.DodgeDuration
	if s.ram then
		s.ram = false
		s.ramEnd = t
		char:SetAttribute("Ram", nil)
		State.refreshSpeed(player)
	end
end

-- ======================== รำ / ท่าทาง ========================

function Combat.SetRam(player: Player, active: boolean)
	local char = player.Character
	if not char or not Health.IsAlive(char) then
		return
	end
	local s = State.get(player)
	local t = os.clock()
	if active and (s.winding or s.busyUntil > t or s.staggerUntil > t) then
		return
	end
	if s.ram == active then
		return
	end
	s.ram = active
	if not active then
		s.ramEnd = t
	end
	char:SetAttribute("Ram", if active then true else nil)
	State.refreshSpeed(player)
end

function Combat.Emote(player: Player, name: string)
	local char = player.Character
	if not char or not Health.IsAlive(char) or not EMOTES[name] then
		return
	end
	local s = State.get(player)
	if s.winding or s.ram then
		return
	end
	Remotes.Pose:FireAllClients(char, name, 2.5)
end

-- ======================== Remote ========================

Remotes.Attack.OnServerEvent:Connect(function(player, hint)
	Combat.Attack(player, if typeof(hint) == "Instance" then hint else nil)
end)

Remotes.Dodge.OnServerEvent:Connect(function(player)
	Combat.Dodge(player)
end)

Remotes.Ram.OnServerEvent:Connect(function(player, active)
	Combat.SetRam(player, active == true)
end)

Remotes.Emote.OnServerEvent:Connect(function(player, name)
	if type(name) == "string" then
		Combat.Emote(player, name)
	end
end)

return Combat
