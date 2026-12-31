--[[
	Combat — ระบบตีแบบ FiveM (server-authoritative)

	ไม้ (Bat)        : ใช้กล่อง Hitbox 3 มิติข้างหน้าตัวจริง (GetPartBoundsInBox)
	                   - ยืนหันหน้าประจันกันตรง ๆ (Face-to-Face) ในระยะหน้าไม้ = ตีติด 100 สลบทันที!
	                   - มุมอื่น ๆ (ด้านข้าง/หลัง/เฉียง) = สุ่มโอกาสติด 100
	ปากฉลาม (Knife)  : แทงไว สุ่มโอกาส "ติดอีโม" เท่านั้น (ไม่ติด 100% ทุกครั้งแล้ว)
	                   - ถ้าแทงสวนตอนอีกฝ่ายง้างไม้แต่สุ่มไม่ติดอีโม จะขึ้น "สวน!" ยกเลิกไม้ + ทำอีกฝ่ายชะงัก
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local WeaponDefs = require(ReplicatedStorage.Shared.WeaponDefs)
local Remotes = require(script.Parent.Remotes)
local Health = require(script.Parent.Health)
local Inventory = require(script.Parent.Inventory)
local State = require(script.Parent.State)

local Combat = {}

local C = Config.Combat
local LATENCY_PAD = 1.4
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

-- ตรวจเป้าด้วยกล่อง 3D Hitbox ด้านหน้าผู้ตี + เผื่อ Latency เล็กน้อยให้ตีผู้เล่นที่กำลังขยับได้แม่นยำ
local function findTarget(attackerChar: Model, def: any, hint: Instance?): (Model?, number)
	local aRoot = rootOf(attackerChar)
	if not aRoot then
		return nil, math.huge
	end

	local boxSize: Vector3 = (def.HitboxSize or Vector3.new(4.2, 5, def.Range)) + Vector3.new(0.8, 0.4, LATENCY_PAD)
	local forward: number = (def.HitboxForward or (def.Range * 0.5))
	local boxCf = aRoot.CFrame * CFrame.new(0, 0.4, -forward)

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { attackerChar }

	local hitModels: { [Model]: boolean } = {}
	for _, part in Workspace:GetPartBoundsInBox(boxCf, boxSize, params) do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and model ~= attackerChar and model:FindFirstChildOfClass("Humanoid") and Health.IsAlive(model) then
			hitModels[model] = true
		end
	end

	-- Fallback ระยะประชิดเผื่อตัวซ้อนกันสนิท
	local reach = (def.Range or 5) + LATENCY_PAD
	for _, char in getTargets() do
		if char ~= attackerChar and not hitModels[char] and Health.IsAlive(char) then
			local tRoot = rootOf(char)
			if tRoot then
				local offset = tRoot.Position - aRoot.Position
				local flat = Vector3.new(offset.X, 0, offset.Z)
				local dist = flat.Magnitude
				if dist <= reach and math.abs(offset.Y) <= 5.5 then
					if dist < 1.8 then
						hitModels[char] = true
					else
						local look = Vector3.new(aRoot.CFrame.LookVector.X, 0, aRoot.CFrame.LookVector.Z)
						if look.Magnitude > 0.1 and look.Unit:Dot(flat.Unit) >= 0.55 then
							hitModels[char] = true
						end
					end
				end
			end
		end
	end

	-- ถ้าล็อคเป้าไว้และเป้านั้นอยู่ใน Hitbox ให้ตีเป้านั้นก่อน
	if typeof(hint) == "Instance" and hint:IsA("Model") and hitModels[hint] then
		local tRoot = rootOf(hint)
		if tRoot then
			local d = Vector3.new(tRoot.Position.X - aRoot.Position.X, 0, tRoot.Position.Z - aRoot.Position.Z).Magnitude
			return hint, d
		end
	end

	local best: Model? = nil
	local bestScore = -math.huge
	local aLook = Vector3.new(aRoot.CFrame.LookVector.X, 0, aRoot.CFrame.LookVector.Z)
	local aLookUnit = if aLook.Magnitude > 0.1 then aLook.Unit else Vector3.new(0, 0, -1)

	for model in hitModels do
		local tRoot = rootOf(model)
		if tRoot then
			local flat = Vector3.new(tRoot.Position.X - aRoot.Position.X, 0, tRoot.Position.Z - aRoot.Position.Z)
			local dist = flat.Magnitude
			local dot = if dist > 0.1 then aLookUnit:Dot(flat.Unit) else 1
			local score = dot * 4 - dist * 0.5
			if score > bestScore then
				bestScore = score
				best = model
			end
		end
	end

	if best then
		local tRoot = rootOf(best) :: BasePart
		local dist = Vector3.new(tRoot.Position.X - aRoot.Position.X, 0, tRoot.Position.Z - aRoot.Position.Z).Magnitude
		return best, dist
	end
	return nil, math.huge
end

-- เช็คว่ายืนหันหน้าประจันกันตรง ๆ แบบในรูปไหม (เราหันใส่เป้า + เป้าหันหน้ามาหาเรา ในระยะหน้าไม้)
local function isFaceToFace(aRoot: BasePart, tRoot: BasePart, flatDist: number, def: any): boolean
	local minDist = def.FaceToFaceMinDist or 1.4
	local maxDist = def.FaceToFaceMaxDist or 6.5
	if flatDist < minDist or flatDist > maxDist then
		return false
	end
	local toTarget = Vector3.new(tRoot.Position.X - aRoot.Position.X, 0, tRoot.Position.Z - aRoot.Position.Z)
	if toTarget.Magnitude < 0.15 then
		return false
	end
	local dirToTarget = toTarget.Unit
	local aLook = Vector3.new(aRoot.CFrame.LookVector.X, 0, aRoot.CFrame.LookVector.Z)
	local tLook = Vector3.new(tRoot.CFrame.LookVector.X, 0, tRoot.CFrame.LookVector.Z)
	if aLook.Magnitude < 0.1 or tLook.Magnitude < 0.1 then
		return false
	end
	local attackerFacingTarget = aLook.Unit:Dot(dirToTarget) >= (def.FaceToFaceAttackerDot or 0.78)
	local targetFacingAttacker = tLook.Unit:Dot(-dirToTarget) >= (def.FaceToFaceTargetDot or 0.72)
	return attackerFacingTarget and targetFacingAttacker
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
	s.dodgeUntil = now + dur
	s.sprinting = false
	s.crouching = false
	char:SetAttribute("Sprinting", nil)
	char:SetAttribute("Crouching", nil)

	State.refreshSpeed(player)
	if tKey:IsA("Player") then
		Inventory.CancelUse(tKey)
		State.refreshSpeed(tKey)
	end

	local delta = Vector3.new(tRoot.Position.X - root.Position.X, 0, tRoot.Position.Z - root.Position.Z)
	local dir = if delta.Magnitude > 0.05 then delta.Unit else root.CFrame.LookVector
	dir = Vector3.new(dir.X, 0, dir.Z).Unit
	local attackerPos = Vector3.new(tRoot.Position.X, root.Position.Y, tRoot.Position.Z) - dir * 1.85
	char:PivotTo(CFrame.lookAt(attackerPos, Vector3.new(tRoot.Position.X, attackerPos.Y, tRoot.Position.Z)))
	target:PivotTo(CFrame.lookAt(tRoot.Position, Vector3.new(attackerPos.X, tRoot.Position.Y, attackerPos.Z)))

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
		Remotes.Notify:FireClient(player, "🔪 สุ่มติดอีโมสวนไม้!", "good")
	else
		Remotes.Notify:FireClient(
			player,
			"🔪 สุ่มติดอีโม! ทีเดียวสลบ!",
			"good"
		)
	end
	if tKey:IsA("Player") then
		Remotes.Notify:FireClient(tKey, "🔪 โดนปากฉลามแทงติดอีโม!", "bad")
	end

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

function Combat.Attack(player: Player, hint: Instance?, _aimPoint: Vector3?)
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
	local wasSprinting = s.sprinting
	local wasPostDodge = (t - s.lastDodge) <= 0.85
	local flatSpeed = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
	local usedRam = s.ram or (t - s.ramEnd) <= C.RamCancelWindow

	local windup = def.Windup
	local poseName: string = def.Pose
	if weaponId == "Bat" then
		if wasSprinting or flatSpeed >= Config.Movement.WalkSpeed + 3.0 then
			poseName = "BatSprintSwing"
			s.comboStep = 1
		elseif wasPostDodge or usedRam then
			poseName = "BatJawSwing"
			s.comboStep = 1
		elseif wasCrouching then
			poseName = "BatLowSwing"
			s.comboStep = 1
		else
			if (t - s.lastAttack) <= 1.85 and s.lastComboWeapon == "Bat" then
				s.comboStep = (s.comboStep % 3) + 1
			else
				s.comboStep = 1
			end
			if s.comboStep == 1 then
				poseName = "BatSwing"
			elseif s.comboStep == 2 then
				poseName = "BatSwing2"
				windup *= 0.90
			else
				poseName = "BatSwing3"
				windup *= 1.05
			end
		end
	else
		s.comboStep = 0
	end
	s.lastComboWeapon = weaponId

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

	Remotes.Pose:FireAllClients(char, poseName, windup)
	Health.PlaySound(root, Config.Sounds.Swing, 0.55)

	task.delay(windup, function()
		if s.windToken ~= token or not s.winding then
			return
		end
		s.winding = nil
		State.refreshSpeed(player)
		if player.Character ~= char or not Health.IsAlive(char) or s.execUntil > os.clock() then
			return
		end
		Combat.ResolveHit(player, char, def, hint, usedRam, wasCrouching)
	end)
end

function Combat.ResolveHit(
	player: Player,
	char: Model,
	def: any,
	hint: Instance?,
	usedRam: boolean,
	wasCrouching: boolean
)
	local root = rootOf(char) :: BasePart
	local target, flatDist = findTarget(char, def, hint)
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

	if ts.execUntil > t then
		return
	end

	if ts.dodgeUntil > t then
		Remotes.HitFx:FireAllClients(char, target, 0, "dodge")
		return
	end

	local targetWinding = ts.winding
	local targetDef = targetWinding and WeaponDefs[targetWinding.weapon]
	local isCounter = (def.CanCounter == true and targetDef ~= nil and targetDef.Counterable == true)

	-- 1) ปากฉลาม: สุ่มติดอีโมเท่านั้น (ไม่มีการันตี 100%)
	if def.EmoteKill and flatDist <= (def.EmoteRange or 4.6) + 1.0 then
		local aLook = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
		local tLook = Vector3.new(tRoot.CFrame.LookVector.X, 0, tRoot.CFrame.LookVector.Z)
		local isBackstab = (aLook.Magnitude > 0.1 and tLook.Magnitude > 0.1 and aLook.Unit:Dot(tLook.Unit) >= 0.35)

		local emoteChance = def.EmoteChanceBase or 0.12
		if isCounter or isBackstab or wasCrouching or usedRam then
			emoteChance = def.EmoteChanceBonus or 0.24
		end

		if rng:NextNumber() < emoteChance then
			Combat.ExecuteKnifeEmote(player, char, target, def, isCounter)
			return
		end
	end

	-- 2) ไม้: ยืนหันหน้าประจันกันแบบในรูป = ตีติด 100 ทันที / มุมอื่น = สุ่มเอา
	if def.HeadshotOneShot then
		local faceToFace = isFaceToFace(root, tRoot, flatDist, def)
		local randChance = if usedRam then (def.HeadshotRandomRamChance or 0.22) else (def.HeadshotRandomChance or 0.14)

		if faceToFace or rng:NextNumber() < randChance then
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
				local msg = if faceToFace
					then "💥 ดักหน้าไม้! ตีติด 100!"
					else "💥 คริเข้าหัว! ตีติด 100!"
				Remotes.Notify:FireClient(player, msg, "good")
				if tKey:IsA("Player") then
					Remotes.Notify:FireClient(tKey, "💥 โดนไม้ตีติด 100!", "bad")
				end
			end
			return
		end
	end

	-- 3) ดาเมจสวนไม้ปกติ (เมื่อปากฉลามแทงจังหวะง้างไม้ แต่สุ่มไม่ติดอีโม) หรือคริ/ตีปกติ
	local damage: number
	local kind = "hit"
	local staggerTime = 0

	if isCounter then
		damage = def.CounterDamage or 28
		staggerTime = def.CounterStagger or 1.0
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
	knockback(target, root, if kind == "hit" then 10 else 26)

	Health.PlaySound(
		tRoot,
		if kind == "hit" then Config.Sounds.Hit else Config.Sounds.Crit,
		if kind == "hit" then 0.7 else 1
	)
	Remotes.HitFx:FireAllClients(char, target, dealt, kind)
	if kind == "counter" then
		Remotes.Notify:FireClient(player, "⚡ สวนไม้สำเร็จ!", "good")
		if tKey:IsA("Player") then
			Remotes.Notify:FireClient(
				tKey,
				"⚡ โดนแทงสวนจังหวะง้างไม้!",
				"bad"
			)
		end
	end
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
