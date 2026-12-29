--[[
	Poses — ท่าทางแบบ Procedural (ไม่ต้องมี Animation ID)
	ทุก Client เล่นท่าให้ทุกตัวละครเอง → ลื่น ไม่กินเน็ต
	ถ้าใส่ Animation ID ใน Config.Animations ระบบจะเล่น Animation จริงแทน (เฉพาะตัวเอง แล้ว Roblox replicate ให้)
	รองรับ R15
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)

local Poses = {}

local LocalPlayer = Players.LocalPlayer
local rad = math.rad
local A = CFrame.Angles
local ID = CFrame.identity

type Offsets = { [string]: CFrame }
type Key = { t: number, o: Offsets }
type Active = { keys: { Key }, start: number, total: number, loop: boolean? }

local JOINTS = { "RightShoulder", "LeftShoulder", "Waist", "Neck", "RightElbow", "LeftElbow" }

-- ===== นิยามท่า (d = ระยะเวลาง้าง/ท่า) =====
local builders: { [string]: (d: number) -> { Key } } = {
	BatSwing = function(d)
		return {
			{ t = 0, o = {} },
			{ t = d, o = { RightShoulder = A(rad(165), rad(10), rad(-35)), LeftShoulder = A(rad(120), 0, rad(40)), Waist = A(0, rad(45), 0), RightElbow = A(rad(30), 0, 0) } },
			{ t = d + 0.14, o = { RightShoulder = A(rad(70), rad(-20), rad(70)), LeftShoulder = A(rad(60), 0, rad(60)), Waist = A(rad(-10), rad(-40), 0) } },
			{ t = d + 0.45, o = {} },
		}
	end,
	KnifeStab = function(d)
		return {
			{ t = 0, o = {} },
			{ t = d, o = { RightShoulder = A(rad(35), 0, rad(-15)), RightElbow = A(rad(80), 0, 0), Waist = A(0, rad(25), 0) } },
			{ t = d + 0.08, o = { RightShoulder = A(rad(95), 0, rad(10)), RightElbow = A(rad(5), 0, 0), Waist = A(rad(-8), rad(-20), 0) } },
			{ t = d + 0.3, o = {} },
		}
	end,
	Punch = function(d)
		return {
			{ t = 0, o = {} },
			{ t = d, o = { RightShoulder = A(rad(40), 0, 0), RightElbow = A(rad(90), 0, 0), LeftShoulder = A(rad(60), 0, 0), LeftElbow = A(rad(100), 0, 0), Waist = A(0, rad(20), 0) } },
			{ t = d + 0.08, o = { RightShoulder = A(rad(90), 0, rad(10)), RightElbow = A(0, 0, 0), LeftShoulder = A(rad(60), 0, 0), LeftElbow = A(rad(100), 0, 0), Waist = A(0, rad(-25), 0) } },
			{ t = d + 0.28, o = {} },
		}
	end,
	Stagger = function(d)
		local o = { Waist = A(rad(-18), 0, rad(8)), Neck = A(rad(-20), 0, 0), RightShoulder = A(rad(20), 0, rad(40)), LeftShoulder = A(rad(20), 0, rad(-40)) }
		return { { t = 0, o = {} }, { t = 0.1, o = o }, { t = math.max(0.15, d - 0.15), o = o }, { t = d, o = {} } }
	end,
	UseItem = function(d)
		local o = { RightShoulder = A(rad(55), 0, rad(15)), LeftShoulder = A(rad(55), 0, rad(-15)), RightElbow = A(rad(60), 0, 0), LeftElbow = A(rad(60), 0, 0), Neck = A(rad(-25), 0, 0) }
		return { { t = 0, o = {} }, { t = 0.25, o = o }, { t = math.max(0.3, d - 0.2), o = o }, { t = d, o = {} } }
	end,
	HandsUp = function(d)
		local o = { RightShoulder = A(rad(170), 0, rad(-20)), LeftShoulder = A(rad(170), 0, rad(20)), RightElbow = A(rad(40), 0, 0), LeftElbow = A(rad(40), 0, 0) }
		return { { t = 0, o = {} }, { t = 0.25, o = o }, { t = d - 0.25, o = o }, { t = d, o = {} } }
	end,
	Wave = function(d)
		local keys = { { t = 0, o = {} } }
		local tt = 0.25
		local i = 0
		while tt < d - 0.3 do
			i += 1
			local side = if i % 2 == 0 then 25 else -10
			table.insert(keys, { t = tt, o = { RightShoulder = A(rad(160), 0, rad(side)), RightElbow = A(rad(20), 0, 0) } })
			tt += 0.25
		end
		table.insert(keys, { t = d, o = {} })
		return keys
	end,
	Salute = function(d)
		local o = { RightShoulder = A(rad(110), 0, rad(-70)), RightElbow = A(rad(120), 0, 0), Neck = A(rad(5), 0, 0) }
		return { { t = 0, o = {} }, { t = 0.2, o = o }, { t = d - 0.2, o = o }, { t = d, o = {} } }
	end,
	Dodge = function(d)
		local o = { Waist = A(rad(-25), 0, 0), RightShoulder = A(rad(30), 0, rad(30)), LeftShoulder = A(rad(30), 0, rad(-30)) }
		return { { t = 0, o = {} }, { t = 0.06, o = o }, { t = d, o = o }, { t = d + 0.15, o = {} } }
	end,
}

-- ===== สถานะ =====
local active: { [Model]: Active } = {}
local baseC0: { [Motor6D]: CFrame } = {}
local animTracks: { [string]: AnimationTrack } = {}

local function getMotor(char: Model, name: string): Motor6D?
	local m = char:FindFirstChild(name, true)
	if m and m:IsA("Motor6D") then
		return m
	end
	return nil
end

local function base(motor: Motor6D): CFrame
	local b = baseC0[motor]
	if not b then
		b = motor.C0
		baseC0[motor] = b
	end
	return b
end

local function ramOffsets(t: number): Offsets
	-- ท่ารำ FiveM: โยกตัว แกว่งแขนเป็นจังหวะ
	local s = math.sin(t * 7)
	local c = math.cos(t * 7)
	return {
		Waist = A(0, rad(18 * s), rad(4 * c)),
		RightShoulder = A(rad(75 + 15 * c), 0, rad(25 + 15 * s)),
		LeftShoulder = A(rad(75 - 15 * c), 0, rad(-25 + 15 * s)),
		RightElbow = A(rad(50 + 20 * s), 0, 0),
		LeftElbow = A(rad(50 - 20 * s), 0, 0),
		Neck = A(0, rad(-10 * s), 0),
	}
end

local function sample(a: Active, elapsed: number): Offsets
	local keys = a.keys
	if elapsed >= a.total then
		return keys[#keys].o
	end
	for i = 1, #keys - 1 do
		local k0, k1 = keys[i], keys[i + 1]
		if elapsed >= k0.t and elapsed <= k1.t then
			local span = k1.t - k0.t
			local alpha = if span > 0 then (elapsed - k0.t) / span else 1
			alpha = alpha * alpha * (3 - 2 * alpha) -- smoothstep
			local out = {}
			for _, j in JOINTS do
				local c0 = k0.o[j]
				local c1 = k1.o[j]
				if c0 or c1 then
					out[j] = (c0 or ID):Lerp(c1 or ID, alpha)
				end
			end
			return out
		end
	end
	return {}
end

local function animId(name: string): string
	local ids = (Config.Animations :: any)
	return ids[name] or ""
end

local function playAnimation(char: Model, name: string, duration: number): boolean
	local id = animId(name)
	if id == "" then
		return false
	end
	if char ~= LocalPlayer.Character then
		return true -- Animation จริงจะ replicate มาจากเจ้าของตัวละครเอง
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not animator then
		return true
	end
	local track = animTracks[name]
	if not track or track.Parent == nil then
		local anim = Instance.new("Animation")
		anim.AnimationId = id
		track = (animator :: Animator):LoadAnimation(anim)
		animTracks[name] = track
	end
	local t = track :: AnimationTrack
	t.Priority = Enum.AnimationPriority.Action
	t:Play(0.1)
	if duration > 0 and t.Length > 0 then
		t:AdjustSpeed(math.max(0.2, t.Length / math.max(duration + 0.3, 0.1)))
	end
	return true
end

function Poses.Play(char: Model?, name: string, duration: number?)
	if not char or not char.Parent then
		return
	end
	local d = math.max(duration or 0.3, 0.05)
	if playAnimation(char, name, d) then
		return
	end
	local builder = builders[name]
	if not builder then
		return
	end
	local keys = builder(d)
	active[char] = { keys = keys, start = os.clock(), total = keys[#keys].t }
end

function Poses.Stop(char: Model)
	active[char] = nil
end

-- เล่นท่ารำแบบวน (อ่านจาก Attribute "Ram" ของตัวละคร)
local ramChars: { [Model]: boolean } = {}
local function watchCharacter(char: Model)
	local function update()
		ramChars[char] = if char:GetAttribute("Ram") then true else nil
		if char == LocalPlayer.Character and animId("Ram") ~= "" then
			if char:GetAttribute("Ram") then
				playAnimation(char, "Ram", 0)
				local tr = animTracks.Ram
				if tr then
					tr.Looped = true
				end
			elseif animTracks.Ram then
				animTracks.Ram:Stop(0.2)
			end
		end
	end
	char:GetAttributeChangedSignal("Ram"):Connect(update)
	update()
	char.AncestryChanged:Connect(function(_, parent)
		if not parent then
			ramChars[char] = nil
			active[char] = nil
		end
	end)
end

local function hookPlayer(p: Player)
	if p.Character then
		watchCharacter(p.Character)
	end
	p.CharacterAdded:Connect(function(char)
		if p == LocalPlayer then
			table.clear(animTracks)
		end
		watchCharacter(char)
	end)
end
for _, p in Players:GetPlayers() do
	hookPlayer(p)
end
Players.PlayerAdded:Connect(hookPlayer)

-- ===== อัปเดตทุกเฟรม =====
local touched: { [Model]: boolean } = {}
RunService.RenderStepped:Connect(function()
	local now = os.clock()
	local chars: { [Model]: boolean } = {}
	for char in active do
		chars[char] = true
	end
	if animId("Ram") == "" then
		for char in ramChars do
			chars[char] = true
		end
	end
	for char in touched do
		chars[char] = true
	end

	for char in chars do
		local offsets: Offsets = {}
		local a = active[char]
		if a then
			local elapsed = now - a.start
			offsets = sample(a, elapsed)
			if elapsed > a.total then
				active[char] = nil
			end
		end
		if ramChars[char] and not a and animId("Ram") == "" then
			offsets = ramOffsets(now)
		end
		local stop = char.Parent == nil or char:GetAttribute("Downed") == true
		if stop then
			offsets = {}
			active[char] = nil
		end
		local any = false
		for _, j in JOINTS do
			local motor = getMotor(char, j)
			if motor then
				local o = offsets[j]
				if o then
					any = true
					motor.C0 = base(motor) * o
				elseif baseC0[motor] then
					motor.C0 = baseC0[motor]
				end
			end
		end
		touched[char] = if any and not stop then true else nil
	end
end)

return Poses
