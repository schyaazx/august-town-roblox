--[[
	Poses — ตัวเล่นไฟล์อนิเมชัน Roblox KeyframeSequence (.rbxmx) จาก ReplicatedStorage.Animations
	รองรับทั้งตัวละคร R6 และ R15 โดยไม่ต้องเขียนตารางท่า CFrame ในไฟล์ .luau

	โครงสร้างไฟล์อนิเมชัน (ซิงก์จาก Rojo):
	  - ReplicatedStorage/Animations/R15/<ClipName>  (KeyframeSequence)
	  - ReplicatedStorage/Animations/R6/<ClipName>   (KeyframeSequence)

	ใน Studio จะถูกคัดลอกเข้า ServerStorage/AnimSaves ด้วยเพื่อให้เปิดแก้ใน Animation Editor ได้ทันที
	หากใส่ rbxassetid:// ใน Config.Animations ระบบจะเล่น AnimationTrack นั้นแทนอัตโนมัติ
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)

local Poses = {}

local ID = CFrame.identity

type RigName = "R6" | "R15"

type JointKey = {
	t: number,
	cf: CFrame,
	style: Enum.PoseEasingStyle,
	dir: Enum.PoseEasingDirection,
}

type ParsedClip = {
	name: string,
	loop: boolean,
	length: number,
	joints: { [string]: { JointKey } },
}

type ActiveAction = {
	name: string,
	clip: ParsedClip,
	start: number,
	windup: number,
	impactAt: number?,
	total: number,
	basePriority: boolean,
}

type AnimJoint = Motor6D | AnimationConstraint

type CharRuntime = {
	rig: RigName,
	motors: { [string]: AnimJoint },
	current: { [string]: CFrame },
	motorCount: number,
	dirty: boolean,
	locoName: string,
	locoTime: number,
	carryBlend: number,
	ramBlend: number,
	trailOn: boolean,
	tracks: { [string]: AnimationTrack },
	currentLocoTrack: string?,
}

-- จุดกระทบ (Impact Time) ในไฟล์ KeyframeSequence สำหรับสเกล 2 ช่วง (ง้าง -> กระทบ -> เก็บอาวุธ)
local IMPACT_TIMES: { [string]: number } = {
	BatSwing = 0.44,
	BatSwing2 = 0.38,
	BatSwing3 = 0.46,
	BatJawSwing = 0.38,
	BatSprintSwing = 0.42,
	BatLowSwing = 0.40,
	KnifeStab = 0.18,
	Punch = 0.16,
}

local TRAIL_POSES: { [string]: boolean } = {
	BatSwing = true,
	BatSwing2 = true,
	BatSwing3 = true,
	BatJawSwing = true,
	BatSprintSwing = true,
	BatLowSwing = true,
	KnifeStab = true,
	KnifeEmoteAttacker = true,
}

local clipCache: { R6: { [string]: ParsedClip }, R15: { [string]: ParsedClip } } = {
	R6 = {},
	R15 = {},
}
local loadedRigs: { [string]: boolean } = {}
local active: { [Model]: ActiveAction } = {}
local runtimes: { [Model]: CharRuntime } = {}
local trackedChars: { [Model]: boolean } = {}
local initialized = false
local animRootCache: Instance? = nil

-- =========================================================
-- โหลดและแปลง KeyframeSequence (.rbxmx)
-- =========================================================

local function easeAlpha(a: number, style: Enum.PoseEasingStyle, dir: Enum.PoseEasingDirection): number
	if a <= 0 then
		return 0
	elseif a >= 1 then
		return 1
	end
	if style == Enum.PoseEasingStyle.Constant then
		return 0
	elseif style == Enum.PoseEasingStyle.Cubic or style == Enum.PoseEasingStyle.CubicV2 then
		if dir == Enum.PoseEasingDirection.In then
			return a * a * a
		elseif dir == Enum.PoseEasingDirection.Out then
			local inv = 1 - a
			return 1 - inv * inv * inv
		else
			if a < 0.5 then
				return 4 * a * a * a
			else
				local f = -2 * a + 2
				return 1 - (f * f * f) / 2
			end
		end
	elseif style == Enum.PoseEasingStyle.Elastic or style == Enum.PoseEasingStyle.Bounce then
		return a * a * (3 - 2 * a)
	end
	return a
end

local function parseKeyframeSequence(ks: KeyframeSequence): ParsedClip
	local keyframes: { Keyframe } = {}
	for _, child in ks:GetChildren() do
		if child:IsA("Keyframe") then
			table.insert(keyframes, child)
		end
	end
	table.sort(keyframes, function(a, b)
		return a.Time < b.Time
	end)

	local joints: { [string]: { JointKey } } = {}
	local length = 0

	for _, kf in keyframes do
		if kf.Time > length then
			length = kf.Time
		end
		local function walkPose(inst: Instance)
			for _, child in inst:GetChildren() do
				if child:IsA("Pose") then
					if child.Weight > 0 then
						local list = joints[child.Name]
						if not list then
							list = {}
							joints[child.Name] = list
						end
						table.insert(list, {
							t = kf.Time,
							cf = child.CFrame,
							style = child.EasingStyle,
							dir = child.EasingDirection,
						})
					end
					walkPose(child)
				end
			end
		end
		walkPose(kf)
	end

	return {
		name = ks.Name,
		loop = ks.Loop,
		length = math.max(length, 0.01),
		joints = joints,
	}
end

local function getAnimRoot(): Instance?
	if animRootCache and animRootCache.Parent then
		return animRootCache
	end
	animRootCache = ReplicatedStorage:FindFirstChild("Animations")
	return animRootCache
end

local function ensureRigLoaded(rig: RigName)
	if loadedRigs[rig] then
		return
	end
	local animRoot = getAnimRoot()
	if not animRoot then
		return
	end
	local folder = animRoot:FindFirstChild(rig)
	if not folder then
		return
	end
	loadedRigs[rig] = true
	local bucket = clipCache[rig]
	for _, inst in folder:GetChildren() do
		if inst:IsA("KeyframeSequence") then
			bucket[inst.Name] = parseKeyframeSequence(inst)
		end
	end
end

local function getClip(rig: RigName, name: string): ParsedClip?
	ensureRigLoaded(rig)
	return clipCache[rig][name]
end

local function sampleTrack(keys: { JointKey }, sampleTime: number): CFrame
	local count = #keys
	if count == 0 then
		return ID
	elseif count == 1 or sampleTime <= keys[1].t then
		return keys[1].cf
	elseif sampleTime >= keys[count].t then
		return keys[count].cf
	end

	-- Binary/linear search (จำนวนคีย์ต่อคลิปไม่เยอะ เดินตรง ๆ เร็วและไม่สร้างขยะ)
	for i = 1, count - 1 do
		local k0 = keys[i]
		local k1 = keys[i + 1]
		if sampleTime >= k0.t and sampleTime <= k1.t then
			local span = k1.t - k0.t
			if span <= 1e-6 then
				return k1.cf
			end
			local raw = (sampleTime - k0.t) / span
			local alpha = easeAlpha(raw, k0.style, k0.dir)
			return k0.cf:Lerp(k1.cf, alpha)
		end
	end
	return keys[count].cf
end

local function sampleClipInto(clip: ParsedClip, sampleTime: number, out: { [string]: CFrame }, alpha: number?)
	local t = if clip.loop then (sampleTime % clip.length) else math.clamp(sampleTime, 0, clip.length)
	local w = alpha or 1
	for partName, keys in clip.joints do
		local cf = sampleTrack(keys, t)
		if w >= 0.999 or out[partName] == nil then
			if w >= 0.999 then
				out[partName] = cf
			else
				out[partName] = ID:Lerp(cf, w)
			end
		else
			out[partName] = out[partName]:Lerp(cf, w)
		end
	end
end

-- =========================================================
-- ตรวจ Rig / Motor6D / Custom rbxassetid Track
-- =========================================================

local function detectRig(char: Model, hum: Humanoid): RigName
	if hum.RigType == Enum.HumanoidRigType.R6 or char:FindFirstChild("Torso") ~= nil then
		return "R6"
	end
	return "R15"
end

local function partFromAttachment(att: Attachment?): BasePart?
	if not att then
		return nil
	end
	local parent = att.Parent
	if parent and parent:IsA("BasePart") then
		return parent
	end
	return att:FindFirstAncestorOfClass("BasePart")
end

local function scanMotors(char: Model, rt: CharRuntime)
	table.clear(rt.motors)
	local count = 0
	local held = char:FindFirstChild("HeldWeapon")
	local descendants = char:GetDescendants()

	-- Pass 1: AnimationConstraint (Roblox Avatar Joint Upgrade สำหรับ R15)
	for _, inst in descendants do
		if inst:IsA("AnimationConstraint") then
			if held and inst:IsDescendantOf(held) then
				continue
			end
			local part0 = partFromAttachment(inst.Attachment0)
			local part1 = partFromAttachment(inst.Attachment1)
			if part0 and part1 and part1:FindFirstAncestorOfClass("Accessory") == nil then
				local part1Name = part1.Name
				if not rt.motors[part1Name] then
					rt.motors[part1Name] = inst
					count += 1
				end
			end
		end
	end

	-- Pass 2: Motor6D (R6 และ R15 แบบเก่า)
	for _, inst in descendants do
		if inst:IsA("Motor6D") and inst.Part0 ~= nil and inst.Part1 ~= nil then
			if held and inst:IsDescendantOf(held) then
				continue
			end
			local part1 = inst.Part1 :: BasePart
			if part1:FindFirstAncestorOfClass("Accessory") == nil then
				local part1Name = part1.Name
				if not rt.motors[part1Name] then
					rt.motors[part1Name] = inst
					count += 1
				end
			end
		end
	end

	rt.motorCount = count
	rt.dirty = false
end

local function getRuntime(char: Model, hum: Humanoid): CharRuntime
	local rt = runtimes[char]
	local rig = detectRig(char, hum)
	if not rt then
		rt = {
			rig = rig,
			motors = {},
			current = {},
			motorCount = 0,
			dirty = true,
			locoName = "Idle",
			locoTime = 0,
			carryBlend = 0,
			ramBlend = 0,
			trailOn = false,
			tracks = {},
			currentLocoTrack = nil,
		}
		runtimes[char] = rt
		scanMotors(char, rt)
	else
		if rt.rig ~= rig then
			rt.dirty = true
		end
		rt.rig = rig
		local expected = if rig == "R6" then 6 else 15
		if rt.dirty or rt.motorCount < expected then
			scanMotors(char, rt)
		end
	end
	return rt
end

local BAT_VARIANTS: { [string]: boolean } = {
	BatSwing2 = true,
	BatSwing3 = true,
	BatJawSwing = true,
	BatSprintSwing = true,
	BatLowSwing = true,
}

local function animId(name: string): string
	local ids = Config.Animations :: any
	local direct = ids[name]
	if type(direct) == "string" and direct ~= "" then
		return direct
	end
	if BAT_VARIANTS[name] then
		local fallback = ids.BatSwing
		if type(fallback) == "string" and fallback ~= "" then
			return fallback
		end
	end
	return ""
end

local function playCustomTrack(
	_char: Model,
	rt: CharRuntime,
	hum: Humanoid,
	name: string,
	duration: number,
	looped: boolean,
	priority: Enum.AnimationPriority
): boolean
	local id = animId(name)
	if id == "" then
		return false
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		return false
	end
	local track = rt.tracks[name]
	if not track or track.Parent == nil then
		local anim = Instance.new("Animation")
		anim.Name = "AugustCustom_" .. name
		anim.AnimationId = id
		anim:SetAttribute("AugustCustomTrack", true)
		local ok, loaded = pcall(animator.LoadAnimation, animator, anim)
		if not ok or not loaded then
			return false
		end
		track = loaded
		rt.tracks[name] = loaded
	end
	local t = track :: AnimationTrack
	t.Priority = priority
	t.Looped = looped
	if not t.IsPlaying then
		t:Play(0.12)
	end
	if duration > 0 and t.Length > 0 and not looped then
		t:AdjustSpeed(math.max(0.25, t.Length / math.max(duration, 0.1)))
	end
	return true
end

local function setWeaponTrail(char: Model, enabled: boolean)
	local held = char:FindFirstChild("HeldWeapon")
	if not held then
		return
	end
	for _, d in held:GetDescendants() do
		if d:IsA("Trail") then
			d.Enabled = enabled
		end
	end
end

-- =========================================================
-- คำนวณเวลาคลิปแบบ 2 ช่วงสำหรับท่าต่อสู้ (ง้าง -> กระทบ -> เก็บ)
-- =========================================================

local function actionSampleTime(act: ActiveAction, elapsed: number): number
	local clip = act.clip
	local impactAt = act.impactAt
	if not impactAt then
		local scale = clip.length / math.max(act.total, 0.05)
		return math.clamp(elapsed * scale, 0, clip.length)
	end
	if elapsed <= act.windup then
		local k = if act.windup > 0 then math.clamp(elapsed / act.windup, 0, 1) else 1
		return k * impactAt
	else
		local recoveryElapsed = elapsed - act.windup
		return math.min(clip.length, impactAt + recoveryElapsed)
	end
end

-- =========================================================
-- Public API
-- =========================================================

function Poses.Play(char: Model?, name: string, duration: number?)
	if not char or not char.Parent then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	trackedChars[char] = true
	local rt = getRuntime(char, hum)
	local d = math.max(duration or 0.35, 0.05)

	if playCustomTrack(char, rt, hum, name, d, false, Enum.AnimationPriority.Action) then
		return
	end

	local clip = getClip(rt.rig, name)
	if not clip then
		return
	end

	local impactAt = IMPACT_TIMES[name]
	local total: number
	if impactAt then
		total = d + math.max(0.18, clip.length - impactAt)
	else
		total = d
	end

	active[char] = {
		name = name,
		clip = clip,
		start = os.clock(),
		windup = d,
		impactAt = impactAt,
		total = total,
		basePriority = true,
	}
end

function Poses.Stop(char: Model)
	active[char] = nil
	local rt = runtimes[char]
	if rt then
		rt.trailOn = false
		for _, track in rt.tracks do
			if track.IsPlaying then
				track:Stop(0.1)
			end
		end
		rt.currentLocoTrack = nil
	end
	setWeaponTrail(char, false)
end

-- =========================================================
-- ติดตามตัวละคร (Players + Dummies) & Step ใน PreSimulation
-- =========================================================

local function watchCharacter(char: Model)
	if trackedChars[char] then
		return
	end
	trackedChars[char] = true
	local function markDirtyIfJoint(inst: Instance)
		if inst:IsA("AnimationConstraint") or inst:IsA("Motor6D") or inst:IsA("Attachment") or inst:IsA("BasePart") then
			local rt = runtimes[char]
			if rt then
				rt.dirty = true
			end
		end
	end
	char.DescendantAdded:Connect(markDirtyIfJoint)
	char.DescendantRemoving:Connect(markDirtyIfJoint)
	char.AncestryChanged:Connect(function(_, parent)
		if not parent then
			trackedChars[char] = nil
			active[char] = nil
			runtimes[char] = nil
		end
	end)
end

local function hookPlayer(p: Player)
	if p.Character then
		watchCharacter(p.Character)
	end
	p.CharacterAdded:Connect(function(char)
		watchCharacter(char)
	end)
end

local function stepAll(dt: number)
	local now = os.clock()
	local clampedDt = math.min(dt, 0.1)
	local targetBuffer: { [string]: CFrame } = {}

	for char in trackedChars do
		if not char.Parent then
			trackedChars[char] = nil
			active[char] = nil
			runtimes[char] = nil
			continue
		end

		local hum = char:FindFirstChildOfClass("Humanoid")
		local rootPart = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hum or not rootPart then
			continue
		end

		local rt = getRuntime(char, hum)

		-- ตอนสลบ Ragdoll: รีเซ็ต Transform ให้ BallSocket ทำงานเต็มที่
		if char:GetAttribute("Downed") == true then
			active[char] = nil
			if rt.trailOn then
				rt.trailOn = false
				setWeaponTrail(char, false)
			end
			for _, joint in rt.motors do
				joint.Transform = ID
			end
			table.clear(rt.current)
			continue
		end

		local vel = rootPart.AssemblyLinearVelocity
		local flatSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
		local humState = hum:GetState()
		local inAir = (humState == Enum.HumanoidStateType.Jumping or humState == Enum.HumanoidStateType.Freefall)
			and math.abs(vel.Y) > 1.5
		local crouching = char:GetAttribute("Crouching") == true
		local sprinting = char:GetAttribute("Sprinting") == true
		local equipped = char:GetAttribute("Equipped") :: string?
		local isRam = char:GetAttribute("Ram") == true

		-- 1) เลือกคลิปการเคลื่อนไหว (Idle / Walk / Run / Jump / CrouchIdle / CrouchWalk)
		local locoName = "Idle"
		local locoRate = 1
		if inAir then
			locoName = "Jump"
			locoRate = 1
		elseif crouching then
			if flatSpeed >= 0.75 then
				locoName = "CrouchWalk"
				locoRate = math.clamp(flatSpeed / math.max(Config.Movement.CrouchSpeed, 1), 0.75, 1.45)
			else
				locoName = "CrouchIdle"
				locoRate = 1
			end
		elseif flatSpeed >= 0.75 then
			if sprinting and flatSpeed >= Config.Movement.WalkSpeed - 1.5 then
				locoName = "Run"
				locoRate = math.clamp(flatSpeed / math.max(Config.Movement.RunSpeed, 1), 0.85, 1.4)
			else
				locoName = "Walk"
				locoRate = math.clamp(flatSpeed / math.max(Config.Movement.WalkSpeed, 1), 0.7, 1.45)
			end
		else
			locoName = "Idle"
			locoRate = 1
		end

		if rt.locoName ~= locoName then
			rt.locoName = locoName
			rt.locoTime = 0
		else
			rt.locoTime += clampedDt * locoRate
		end

		-- รองรับกรณีผู้ใช้ใส่ rbxassetid:// ใน Config.Animations
		local useCustomLoco = animId(locoName) ~= ""
		if useCustomLoco then
			if rt.currentLocoTrack ~= locoName then
				if rt.currentLocoTrack and rt.tracks[rt.currentLocoTrack] then
					rt.tracks[rt.currentLocoTrack]:Stop(0.15)
				end
				rt.currentLocoTrack = locoName
			end
			playCustomTrack(char, rt, hum, locoName, 0, true, Enum.AnimationPriority.Movement)
			continue
		elseif rt.currentLocoTrack then
			if rt.tracks[rt.currentLocoTrack] then
				rt.tracks[rt.currentLocoTrack]:Stop(0.15)
			end
			rt.currentLocoTrack = nil
		end

		table.clear(targetBuffer)

		local locoClip = getClip(rt.rig, locoName)
		if locoClip then
			sampleClipInto(locoClip, rt.locoTime, targetBuffer, 1)
		end

		-- 2) ท่าถืออาวุธ (CarryBat / CarryKnife)
		local carryClipName: string? = nil
		if equipped == "Bat" then
			carryClipName = "CarryBat"
		elseif equipped == "Knife" then
			carryClipName = "CarryKnife"
		end
		local carryTargetAlpha = if carryClipName then (if locoName == "Run" then 0.75 else 1) else 0
		rt.carryBlend += (carryTargetAlpha - rt.carryBlend) * (1 - math.exp(-14 * clampedDt))
		if carryClipName and rt.carryBlend > 0.02 then
			local carryClip = getClip(rt.rig, carryClipName)
			if carryClip then
				sampleClipInto(carryClip, now, targetBuffer, rt.carryBlend)
			end
		end

		-- 3) ท่ารำ FiveM (RamUnarmed / RamBat / RamKnife)
		local ramTargetAlpha = if isRam and animId("Ram") == "" then 1 else 0
		rt.ramBlend += (ramTargetAlpha - rt.ramBlend) * (1 - math.exp(-16 * clampedDt))
		if rt.ramBlend > 0.02 then
			local ramName = if equipped == "Knife"
				then "RamKnife"
				elseif equipped == "Bat" then "RamBat"
				else "RamUnarmed"
			local ramClip = getClip(rt.rig, ramName)
			if ramClip then
				sampleClipInto(ramClip, now, targetBuffer, rt.ramBlend)
			end
		end

		-- 4) คลิปแอ็กชันหนึ่งครั้ง (ตี / แทง / ติดอีโม / หลบ / ท่าทาง)
		local act = active[char]
		local wantTrail = false
		if act then
			local elapsed = now - act.start
			local sTime = actionSampleTime(act, elapsed)
			sampleClipInto(act.clip, sTime, targetBuffer, 1)
			wantTrail = TRAIL_POSES[act.name] == true and elapsed <= act.total * 0.75
			if elapsed >= act.total then
				active[char] = nil
			end
		end

		if wantTrail ~= rt.trailOn then
			rt.trailOn = wantTrail
			setWeaponTrail(char, wantTrail)
		end

		-- 5) Cross-fade สมูทแล้วส่งค่าเข้า Motor6D / AnimationConstraint.Transform เท่านั้น (ไม่แตะ C0 เด็ดขาด!)
		local blendRate = if act then 32 else 18
		local smoothAlpha = 1 - math.exp(-blendRate * clampedDt)
		for partName, joint in rt.motors do
			local goal = targetBuffer[partName] or ID
			local prev = rt.current[partName] or ID
			local nextCf = prev:Lerp(goal, smoothAlpha)
			rt.current[partName] = nextCf
			joint.Transform = nextCf
		end
	end
end

function Poses.Init()
	if initialized then
		return
	end
	initialized = true

	-- โหลดไฟล์อนิเมชันล่วงหน้าเมื่อ ReplicatedStorage.Animations พร้อม
	task.spawn(function()
		animRootCache = ReplicatedStorage:WaitForChild("Animations", 10)
		ensureRigLoaded("R15")
		ensureRigLoaded("R6")
	end)

	for _, p in Players:GetPlayers() do
		hookPlayer(p)
	end
	Players.PlayerAdded:Connect(hookPlayer)

	for _, dummy in CollectionService:GetTagged("Dummy") do
		if dummy:IsA("Model") then
			watchCharacter(dummy)
		end
	end
	CollectionService:GetInstanceAddedSignal("Dummy"):Connect(function(inst)
		if inst:IsA("Model") then
			watchCharacter(inst)
		end
	end)

	RunService.PreSimulation:Connect(stepAll)
end

-- เริ่มทำงานอัตโนมัติทันทีที่ถูก require เผื่อสคริปต์อื่นเรียกใช้ก่อน Init
Poses.Init()

return Poses
