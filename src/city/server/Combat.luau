--[[
	Combat — ระบบตีแบบ FiveM (server-authoritative)

	ไม้ (Bat)        : ง้างบิดเอวฟาดแรง ระยะไกล
	                   - ตีโดนหัว (เล็งหัว / รำฟาด / กระโดดหวด) = คริติด 100 สลบทันที (ทะลุเกราะ!)
	                   - คริลำตัวปกติ = ดาเมจหนัก + ศัตรูชะงัก (stagger)
	ปากฉลาม (Knife)  : แทงไว ระยะประชิด
	                   - แทงสวนตอนอีกฝ่ายกำลังง้างไม้ = ติดอีโม 100%!
	                   - อ้อมแทงด้านหลัง = ติดอีโม 100%!
	                   - ย่อง (Crouch) หรือ รำ (Z) พุ่งแทงประชิด = โอกาสติดอีโมสูง ล็อคท่าจ้วงทีเดียวสลบ!
	การเคลื่อนไหว     : เดิน FiveM / วิ่งสปรินต์ (Shift) / ย่อง (Ctrl, V) / หลบ (C) / รำ (Z)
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
	if dist > range or math.abs(offset.Y) > 6.5 then
		return false, dist
	end
	if dist < 1.6 then
		return true, dist
	end
	local look = attackerRoot.CFrame.LookVector
	local lookFlat = Vector3.new(look.X, 0, look.Z).Unit
	return lookFlat:Dot(flat.Unit) >= C.HitAngleDot, dist
end

local function findTarget(attackerChar: Model, range: number, hint: Instance?): (Model?, number)
	local aRoot = rootOf(attackerChar)
	if not aRoot then
		return nil, math.huge
	end
	local reach = range + LATENCY_PAD

	-- เป้าที่ล็อคไว้ก่อน
	if typeof(hint) == "Instance" and hint:IsA("Model") and hint ~= attackerChar then
		local tRoot = rootOf(hint)
		if tRoot and Health.IsAlive(hint) then
			local ok, dist = inFront(aRoot, tRoot, reach)
			if ok then
				return hint, dist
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
	return best, bestDist
end

-- เช็คว่าผู้ตีเล็งไปที่ระดับหัวของเป้าหมายหรือไม่
local function isAimingAtHead(attackerChar: Model, targetChar: Model, aimPoint: Vector3?, radius: number): boolean
	local head = targetChar:FindFirstChild("Head") :: BasePart?
	if not head or typeof(aimPoint) ~= "Vector3" then
		return false
	end
	local headPos = head.Position
	if (aimPoint - headPos).Magnitude <= radius then
		return true
	end
	local aHead = (attackerChar:FindFirstChild("Head") or rootOf(attackerChar)) :: BasePart?
	if not aHead then
		return false
	end
	local rayDir = aimPoint - aHead.Position
	if rayDir.Magnitude < 0.1 then
		return false
	end
	local unit = rayDir.Unit
	local toHead = headPos - aHead.Position
	local proj = toHead:Dot(unit)
	if proj <= 0 or proj > 20 then
		return false
	end
	local closest = aHead.Position + unit * proj
	return (closest - headPos).Magnitude <= radius
end

local function stagger(target: Model, duration: number)
	local key = State.keyFromCharacter(target)
	local s = State.get(key)
	s.staggerUntil = math.max(s.staggerUntil, os.clock() + duration)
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
	if not Players:GetPlayerFromCharacter(target) then
		tRoot.AssemblyLinearVelocity = dir.Unit * force + Vector3.new(0, 8, 0)
	end
end

-- ======================== ปากฉลาม "ติดอีโม!" ทีเดียวสลบ ========================

function Combat.ExecuteKnifeEmote(player: Player, char: Model, target: Model, def: any, isCounter: boolean)
	local root = rootOf(char)
	local tRoot = rootOf(target)
	if not root or not tRoot then
		return
	end

	local s = State.get(player)
	local tKey = State.keyFromCharacter(target)
	local ts = State.get(tKey)
	local now = os.clock()
	local dur = def.EmoteDuration or 0.58

	-- ยกเลิกการโจมตี/การใช้ยาของเหยื่อทันที และล็อคทั้งสองฝ่ายเข้าอนิเมชันคู่
	ts.winding = nil
	ts.windToken += 1
	ts.execUntil = now + dur + 0.15
	ts.staggerUntil = now + dur + 0.2
	ts.ram = false
	ts.sprinting = false
	ts.crouching = false
	target:SetAttribute("Ram", nil)
	target:SetAttribute("Sprinting", nil)
	target:SetAttribute("Crouching", nil)

	s.execUntil = now + dur
	s.dodgeUntil = now + dur -- อมตะระหว่างติดท่าอีโมแบบ FiveM
	s.sprinting = false
	s.crouching = false
	char:SetAttribute("Sprinting", nil)
	char:SetAttribute("Crouching", nil)

	State.refreshSpeed(player)
	if tKey:IsA("Player") then
		Inventory.CancelUse(tKey)
		State.refreshSpeed(tKey)
	end

	-- จัดตำแหน่งให้คนแทงดึงคอเหยื่อเข้ามาประชิดตรงหน้าพอดี
	local delta = Vector3.new(tRoot.Position.X - root.Position.X, 0, tRoot.Position.Z - root.Position.Z)
	local dir = if delta.Magnitude > 0.05 then delta.Unit else root.CFrame.LookVector
	dir = Vector3.new(dir.X, 0, dir.Z).Unit
	local attackerPos = Vector3.new(tRoot.Position.X, root.Position.Y, tRoot.Position.Z) - dir * 1.85
	char:PivotTo(CFrame.lookAt(attackerPos, Vector3.new(tRoot.Position.X, attackerPos.Y, tRoot.Position.Z)))
	target:PivotTo(CFrame.lookAt(tRoot.Position, Vector3.new(attackerPos.X, tRoot.Position.Y, attackerPos.Z)))

	-- เล่นอนิเมชันคู่ + เสียงจ้วงซ้ำ + ตัวเลข "ติดอีโม! 100"
	Remotes.Pose:FireAllClients(char, "KnifeEmoteAttacker", dur)
	Remotes.Pose:FireAllClients(target, "KnifeEmoteVictim", dur)

	local fxKind = if isCounter then "emote_counter" else "emote_kill"
	Remotes.HitFx:FireAllClients(char, target, 100, fxKind)
	Health.PlaySound(tRoot, Config.Sounds.Crit, 0.95)
	task.delay(dur * 0.52, function()
		if tRoot.Parent then
			Health.PlaySound(tRoot, Config.Sounds.Crit, 1.0)
		end
	end)

	if isCounter then
		Remotes.Notify:FireClient(player, "🔪 สวนไม้ติดอีโม! ทีเดียวสลบ!", "good")
	else
		Remotes.Notify:FireClient(player, "🔪 ติดอีโม! แทงทีเดียวสลบ!", "good")
	end
	if tKey:IsA("Player") then
		Remotes.Notify:FireClient(tKey, "🔪 โดนปากฉลามแทงติดอีโม!", "bad")
	end

	-- จังหวะดึงมีดออกในเฟรมสุดท้าย -> สั่งเหยื่อสลบ Ragdoll ทันที (ทะลุเกราะ)
	task.delay(dur * 0.78, function()
		if target.Parent and Health.IsAlive(target) then
			Health.InstaDown(target, player)
			knockback(target, root, 22)
		end
	end)

	task.delay(dur + 0.04, function()
		if player.Parent then
			State.refreshSpeed(player)
		end
		if tKey:IsA("Player") and tKey.Parent then
			State.refreshSpeed(tKey)
		end
	end)
end

-- ======================== ตี ========================

function Combat.Attack(player: Player, hint: Instance?, aimPoint: Vector3?)
	local char = player.Character
	local root = rootOf(char)
	if not char or not root or not Health.IsAlive(char) then
		return
	end
	local s = State.get(player)
	local t = os.clock()
	if s.winding or s.staggerUntil > t or s.execUntil > t or s.busyUntil > t then
		return
	end
	if t - s.lastAttack < s.cooldown then
		return
	end

	local weaponId = Inventory.GetEquipped(player) or "Fists"
	local def = WeaponDefs[weaponId] or WeaponDefs.Fists

	local wasCrouching = s.crouching
	local usedRam = s.ram or (t - s.ramEnd) <= C.RamCancelWindow

	-- ออกจากท่ารำแล้วตีทันที = ง้างเร็วขึ้น + โอกาสติดหัว/ติดอีโมสูงขึ้น
	local windup = def.Windup
	if usedRam then
		windup *= C.RamWindupMultiplier
	end
	if s.ram then
		s.ram = false
		s.ramEnd = t
		char:SetAttribute("Ram", nil)
	end
	if s.sprinting then
		s.sprinting = false
		char:SetAttribute("Sprinting", nil)
	end
	if s.crouching and weaponId == "Bat" then
		s.crouching = false
		char:SetAttribute("Crouching", nil)
	end

	s.lastAttack = t
	s.cooldown = def.Cooldown
	s.windToken += 1
	local token = s.windToken
	s.winding = { weapon = weaponId, token = token, endsAt = t + windup }
	State.refreshSpeed(player)

	Remotes.Pose:FireAllClients(char, def.Pose, windup)
	Health.PlaySound(root, Config.Sounds.Swing, 0.55)

	task.delay(windup, function()
		if s.windToken ~= token or not s.winding then
			return -- โดนสวน / ล้ม / ชะงัก ระหว่างง้าง
		end
		s.winding = nil
		State.refreshSpeed(player)
		if player.Character ~= char or not Health.IsAlive(char) or s.execUntil > os.clock() then
			return
		end
		Combat.ResolveHit(player, char, weaponId, def, hint, aimPoint, usedRam, wasCrouching)
	end)
end

function Combat.ResolveHit(
	player: Player,
	char: Model,
	_weaponId: string,
	def: any,
	hint: Instance?,
	aimPoint: Vector3?,
	usedRam: boolean,
	wasCrouching: boolean
)
	local root = rootOf(char) :: BasePart
	local target, flatDist = findTarget(char, def.Range, hint)
	if not target then
		return
	end
	local tRoot = rootOf(target)
	if not tRoot then
		return
	end
	local tKey = State.keyFromCharacter(target)
	local ts = State.get(tKey)
	local t = os.clock()

	-- เป้ากำลังติดอนิเมชันประหารอยู่
	if ts.execUntil > t then
		return
	end

	-- หลบทัน
	if ts.dodgeUntil > t then
		Remotes.HitFx:FireAllClients(char, target, 0, "dodge")
		return
	end

	local targetWinding = ts.winding
	local targetDef = targetWinding and WeaponDefs[targetWinding.weapon]

	-- 1) ระบบปากฉลาม "ติดอีโม" ทีเดียวสลบ
	if def.EmoteKill and flatDist <= (def.EmoteRange or 4.6) + 1.4 then
		local isCounter = (def.CanCounter == true and targetDef ~= nil and targetDef.Counterable == true)
		local aLook = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
		local tLook = Vector3.new(tRoot.CFrame.LookVector.X, 0, tRoot.CFrame.LookVector.Z)
		local isBackstab = (aLook.Magnitude > 0.1 and tLook.Magnitude > 0.1 and aLook.Unit:Dot(tLook.Unit) >= 0.30)

		local emoteChance = 0
		if wasCrouching or usedRam then
			emoteChance = def.EmoteChanceRamOrCrouch or 0.75
		elseif flatDist <= 3.5 then
			emoteChance = def.EmoteChanceClose or 0.28
		end

		if isCounter or isBackstab or rng:NextNumber() < emoteChance then
			Combat.ExecuteKnifeEmote(player, char, target, def, isCounter)
			return
		end
	end

	-- 2) ระบบไม้ตีโดนหัว "ติด 100" สลบทันที (Headshot Crit 100%)
	if def.HeadshotOneShot then
		local aimedHead = isAimingAtHead(char, target, aimPoint, def.HeadshotAimRadius or 2.1)
		local airSwing = (root.Position.Y > tRoot.Position.Y + 0.85) or math.abs(root.AssemblyLinearVelocity.Y) > 3.5
		local hsChance = def.HeadshotChanceBase or 0.25
		if aimedHead and (usedRam or airSwing) then
			hsChance = def.HeadshotChanceRam or 0.88
		elseif aimedHead then
			hsChance = def.HeadshotChanceAimed or 0.65
		elseif usedRam or airSwing then
			hsChance = 0.45
		end

		if rng:NextNumber() < hsChance then
			ts.winding = nil
			ts.windToken += 1
			if tKey:IsA("Player") then
				Inventory.CancelUse(tKey)
			end
			local dealt = Health.InstaDown(target, player)
			if dealt > 0 then
				knockback(target, root, 34)
				Health.PlaySound(tRoot, Config.Sounds.Headshot, 1.0)
				Health.PlaySound(tRoot, Config.Sounds.Crit, 0.9)
				Remotes.HitFx:FireAllClients(char, target, 100, "headshot")
				Remotes.Notify:FireClient(player, "💥 หัวแตก! ไม้ตีติด 100!", "good")
				if tKey:IsA("Player") then
					Remotes.Notify:FireClient(tKey, "💥 โดนไม้ฟาดหัวติด 100!", "bad")
				end
			end
			return
		end
	end

	-- 3) ดาเมจปกติ / คริลำตัว
	local damage: number
	local kind = "hit"
	local staggerTime = 0

	if rng:NextNumber() < def.CritChance then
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
	knockback(target, root, if kind == "hit" then 10 else 26)

	Health.PlaySound(tRoot, if kind == "hit" then Config.Sounds.Hit else Config.Sounds.Crit, if kind == "hit" then 0.7 else 1)
	Remotes.HitFx:FireAllClients(char, target, dealt, kind)
end

-- ======================== หลบ / วิ่ง / ย่อ / รำ ========================

function Combat.Dodge(player: Player)
	local char = player.Character
	if not char or not Health.IsAlive(char) then
		return
	end
	local s = State.get(player)
	local t = os.clock()
	if t - s.lastDodge < C.DodgeCooldown - 0.15 or s.staggerUntil > t or s.execUntil > t or s.busyUntil > t then
		return
	end
	s.lastDodge = t
	s.dodgeUntil = t + C.DodgeDuration
	local changed = false
	if s.ram then
		s.ram = false
		s.ramEnd = t
		char:SetAttribute("Ram", nil)
		changed = true
	end
	if s.crouching then
		s.crouching = false
		char:SetAttribute("Crouching", nil)
		changed = true
	end
	if changed then
		State.refreshSpeed(player)
	end
end

function Combat.SetMoveState(player: Player, mode: string, active: boolean)
	local char = player.Character
	if not char or not Health.IsAlive(char) then
		return
	end
	local s = State.get(player)
	local t = os.clock()
	if s.execUntil > t or s.staggerUntil > t then
		return
	end

	if mode == "Sprint" then
		if active and s.busyUntil > t then
			return
		end
		s.sprinting = active
		char:SetAttribute("Sprinting", if active then true else nil)
		if active then
			if s.crouching then
				s.crouching = false
				char:SetAttribute("Crouching", nil)
			end
			if s.ram then
				s.ram = false
				s.ramEnd = t
				char:SetAttribute("Ram", nil)
			end
		end
		State.refreshSpeed(player)
	elseif mode == "Crouch" then
		s.crouching = active
		char:SetAttribute("Crouching", if active then true else nil)
		if active then
			if s.sprinting then
				s.sprinting = false
				char:SetAttribute("Sprinting", nil)
			end
			if s.ram then
				s.ram = false
				s.ramEnd = t
				char:SetAttribute("Ram", nil)
			end
		end
		State.refreshSpeed(player)
	end
end

function Combat.SetRam(player: Player, active: boolean)
	local char = player.Character
	if not char or not Health.IsAlive(char) then
		return
	end
	local s = State.get(player)
	local t = os.clock()
	if active and (s.winding or s.busyUntil > t or s.staggerUntil > t or s.execUntil > t) then
		return
	end
	if s.ram == active then
		return
	end
	s.ram = active
	if active then
		if s.sprinting then
			s.sprinting = false
			char:SetAttribute("Sprinting", nil)
		end
		if s.crouching then
			s.crouching = false
			char:SetAttribute("Crouching", nil)
		end
	else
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
	if s.winding or s.ram or s.execUntil > os.clock() then
		return
	end
	Remotes.Pose:FireAllClients(char, name, 2.5)
end

-- ======================== Remote ========================

Remotes.Attack.OnServerEvent:Connect(function(player, hint, aimPoint)
	Combat.Attack(
		player,
		if typeof(hint) == "Instance" then hint else nil,
		if typeof(aimPoint) == "Vector3" then aimPoint else nil
	)
end)

Remotes.Dodge.OnServerEvent:Connect(function(player)
	Combat.Dodge(player)
end)

Remotes.MoveState.OnServerEvent:Connect(function(player, mode, active)
	if (mode == "Sprint" or mode == "Crouch") and type(active) == "boolean" then
		Combat.SetMoveState(player, mode, active)
	end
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
