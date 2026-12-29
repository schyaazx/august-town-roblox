--[[
	Poses — ระบบอนิเมชัน FiveM แบบ Full-Body 15 ข้อต่อ (R15)
	รองรับครบทั้ง:
	  - Idle FiveM (มือเปล่า / แบกไม้ / ตั้งการ์ดปากฉลาม)
	  - Walk FiveM (เดินก้าวโยกไหล่สไตล์ GTA V)
	  - Running FiveM (วิ่งสปรินต์โน้มตัวแกว่งแขน)
	  - Jumping FiveM (กระโดดพับเข่าเก็บขา ไม่ชูมือแบบ Roblox)
	  - Crouching FiveM (ย่อตัวนิ่ง + ย่องเดิน Stealth)
	  - BatSwing (ง้างไม้บิดเอวฟาดหัว) / KnifeStab (บิดไหล่จ้วงปากฉลาม)
	  - KnifeEmoteAttacker + KnifeEmoteVictim (อนิเมชันคู่ "ติดอีโม!" ล็อคตัวจ้วงซ้ำทีเดียวสลบ)

	หากใส่ rbxassetid:// ใน Config.Animations ระบบจะเล่น AnimationTrack นั้นแทนอัตโนมัติ
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)

local Poses = {}

local LocalPlayer = Players.LocalPlayer
local rad = math.rad
local A = CFrame.Angles
local CF = CFrame.new
local ID = CFrame.identity

type Offsets = { [string]: CFrame }
type Key = { t: number, o: Offsets }
type Active = {
	name: string,
	keys: { Key },
	start: number,
	total: number,
	fullBody: boolean,
}

local ALL_JOINTS = {
	"Root",
	"Waist",
	"Neck",
	"RightShoulder",
	"RightElbow",
	"RightWrist",
	"LeftShoulder",
	"LeftElbow",
	"LeftWrist",
	"RightHip",
	"RightKnee",
	"RightAnkle",
	"LeftHip",
	"LeftKnee",
	"LeftAnkle",
}

local UPPER_JOINTS = {
	Waist = true,
	Neck = true,
	RightShoulder = true,
	RightElbow = true,
	RightWrist = true,
	LeftShoulder = true,
	LeftElbow = true,
	LeftWrist = true,
}

-- ท่าที่ใช้ทั้งตัว (รวมขาและสะโพก)
local FULL_BODY_ACTIONS = {
	BatSwing = true,
	KnifeStab = true,
	KnifeEmoteAttacker = true,
	KnifeEmoteVictim = true,
	HeadshotVictim = true,
	Dodge = true,
}

local TRAIL_POSES = {
	BatSwing = true,
	KnifeStab = true,
	KnifeEmoteAttacker = true,
}

-- =========================================================
-- นิยามท่าต่อสู้และท่าทาง (Action Keyframes)
-- =========================================================

local builders: { [string]: (d: number) -> { Key } } = {
	-- ไม้ตีแบบ FiveM: บิดสะโพกง้างไม้ข้ามไหล่ขวา แล้วเหวี่ยงฟาดเฉียงระดับหัวเต็มวง
	BatSwing = function(d)
		local coil = math.max(0.06, d * 0.86)
		return {
			{ t = 0, o = {} },
			{
				t = coil,
				o = {
					Root = CF(0, -0.06, 0.1) * A(rad(4), rad(-24), 0),
					Waist = A(rad(10), rad(-46), rad(-8)),
					Neck = A(rad(-6), rad(52), 0),
					RightShoulder = A(rad(142), rad(-24), rad(24)),
					RightElbow = A(rad(92), 0, 0),
					RightWrist = A(rad(12), 0, 0),
					LeftShoulder = A(rad(76), rad(22), rad(-16)),
					LeftElbow = A(rad(52), 0, 0),
					RightHip = A(rad(-18), 0, rad(6)),
					RightKnee = A(rad(-18), 0, 0),
					LeftHip = A(rad(22), 0, rad(-6)),
					LeftKnee = A(rad(-24), 0, 0),
				},
			},
			{
				t = d + 0.09,
				o = {
					Root = CF(0, -0.12, -0.22) * A(rad(-12), rad(30), 0),
					Waist = A(rad(-22), rad(54), rad(10)),
					Neck = A(rad(10), rad(-42), 0),
					RightShoulder = A(rad(76), rad(42), rad(-34)),
					RightElbow = A(rad(14), 0, 0),
					RightWrist = A(rad(-28), 0, 0),
					LeftShoulder = A(rad(-18), rad(-15), rad(-26)),
					LeftElbow = A(rad(46), 0, 0),
					RightHip = A(rad(28), 0, rad(5)),
					RightKnee = A(rad(-32), 0, 0),
					LeftHip = A(rad(-22), 0, rad(-5)),
					LeftKnee = A(rad(-16), 0, 0),
				},
			},
			{
				t = d + 0.22,
				o = {
					Root = CF(0, -0.10, -0.15) * A(rad(-8), rad(36), 0),
					Waist = A(rad(-16), rad(62), rad(6)),
					RightShoulder = A(rad(52), rad(55), rad(-44)),
					RightElbow = A(rad(26), 0, 0),
					LeftShoulder = A(rad(-24), 0, rad(-20)),
					LeftElbow = A(rad(50), 0, 0),
				},
			},
			{ t = d + 0.46, o = {} },
		}
	end,

	-- ปากฉลามแทงแบบ FiveM: หดศอกขวาเข้าเอวแล้วพุ่งจ้วงตรงเข้าคอ/อกอย่างไว
	KnifeStab = function(d)
		local coil = math.max(0.04, d * 0.8)
		return {
			{ t = 0, o = {} },
			{
				t = coil,
				o = {
					Root = CF(0, -0.12, 0.08) * A(rad(-6), rad(-22), 0),
					Waist = A(rad(-10), rad(-38), 0),
					Neck = A(rad(10), rad(46), 0),
					RightShoulder = A(rad(-24), rad(-18), rad(18)),
					RightElbow = A(rad(92), 0, 0),
					LeftShoulder = A(rad(68), rad(16), rad(-12)),
					LeftElbow = A(rad(42), 0, 0),
					RightHip = A(rad(-16), 0, rad(5)),
					RightKnee = A(rad(-22), 0, 0),
					LeftHip = A(rad(24), 0, rad(-5)),
					LeftKnee = A(rad(-32), 0, 0),
				},
			},
			{
				t = d + 0.08,
				o = {
					Root = CF(0, -0.16, -0.28) * A(rad(-14), rad(24), 0),
					Waist = A(rad(-18), rad(46), rad(6)),
					Neck = A(rad(16), rad(-36), 0),
					RightShoulder = A(rad(96), rad(10), rad(-8)),
					RightElbow = A(rad(6), 0, 0),
					RightWrist = A(rad(-20), 0, 0),
					LeftShoulder = A(rad(-28), 0, rad(-24)),
					LeftElbow = A(rad(54), 0, 0),
					RightHip = A(rad(34), 0, rad(5)),
					RightKnee = A(rad(-42), 0, 0),
					LeftHip = A(rad(-26), 0, rad(-5)),
					LeftKnee = A(rad(-18), 0, 0),
				},
			},
			{ t = d + 0.30, o = {} },
		}
	end,

	-- ปากฉลาม "ติดอีโม!" (ฝั่งคนแทง): มือซ้ายคว้าคอเสื้อดึงเข้ามา + มือขวาจ้วงซ้ำ 2 จังหวะปลิดชีพ
	KnifeEmoteAttacker = function(d)
		local total = math.max(d, 0.56)
		return {
			{ t = 0, o = {} },
			{
				t = total * 0.16,
				o = {
					Root = CF(0, -0.10, -0.12) * A(rad(-8), rad(-16), 0),
					Waist = A(rad(-10), rad(-28), 0),
					Neck = A(rad(8), rad(24), 0),
					LeftShoulder = A(rad(98), rad(-14), rad(8)),
					LeftElbow = A(rad(20), 0, 0),
					RightShoulder = A(rad(-32), rad(-22), rad(22)),
					RightElbow = A(rad(96), 0, 0),
					RightHip = A(rad(-14), 0, rad(6)),
					RightKnee = A(rad(-20), 0, 0),
					LeftHip = A(rad(24), 0, rad(-6)),
					LeftKnee = A(rad(-30), 0, 0),
				},
			},
			{
				t = total * 0.38,
				o = {
					Root = CF(0, -0.16, -0.24) * A(rad(-14), rad(20), 0),
					Waist = A(rad(-18), rad(42), rad(6)),
					Neck = A(rad(14), rad(-26), 0),
					LeftShoulder = A(rad(84), rad(-18), rad(12)),
					LeftElbow = A(rad(42), 0, 0),
					RightShoulder = A(rad(88), rad(12), rad(-10)),
					RightElbow = A(rad(8), 0, 0),
					RightWrist = A(rad(-22), 0, 0),
					RightHip = A(rad(28), 0, rad(5)),
					RightKnee = A(rad(-36), 0, 0),
					LeftHip = A(rad(-18), 0, rad(-5)),
					LeftKnee = A(rad(-18), 0, 0),
				},
			},
			{
				t = total * 0.56,
				o = {
					Root = CF(0, -0.12, -0.16) * A(rad(-8), rad(-18), 0),
					Waist = A(rad(-10), rad(-32), 0),
					LeftShoulder = A(rad(90), rad(-14), rad(10)),
					LeftElbow = A(rad(35), 0, 0),
					RightShoulder = A(rad(-22), rad(-24), rad(24)),
					RightElbow = A(rad(94), 0, 0),
				},
			},
			{
				t = total * 0.80,
				o = {
					Root = CF(0, -0.18, -0.30) * A(rad(-18), rad(28), 0),
					Waist = A(rad(-22), rad(52), rad(10)),
					Neck = A(rad(18), rad(-34), 0),
					LeftShoulder = A(rad(106), rad(10), rad(-18)),
					LeftElbow = A(rad(12), 0, 0),
					RightShoulder = A(rad(110), rad(28), rad(-24)),
					RightElbow = A(rad(6), 0, 0),
					RightWrist = A(rad(-26), 0, 0),
					RightHip = A(rad(34), 0, rad(5)),
					RightKnee = A(rad(-42), 0, 0),
					LeftHip = A(rad(-24), 0, rad(-5)),
					LeftKnee = A(rad(-16), 0, 0),
				},
			},
			{ t = total + 0.16, o = {} },
		}
	end,

	-- ปากฉลาม "ติดอีโม!" (ฝั่งเหยื่อ): โดนกระชากคอ สะดุ้งกุมท้องแล้วหงายทรุดก่อนล้ม Ragdoll
	KnifeEmoteVictim = function(d)
		local total = math.max(d, 0.56)
		return {
			{ t = 0, o = {} },
			{
				t = total * 0.18,
				o = {
					Root = CF(0, -0.04, 0) * A(rad(8), 0, 0),
					Waist = A(rad(12), 0, 0),
					Neck = A(rad(18), 0, 0),
					RightShoulder = A(rad(36), 0, rad(34)),
					LeftShoulder = A(rad(36), 0, rad(-34)),
				},
			},
			{
				t = total * 0.44,
				o = {
					Root = CF(0, -0.22, 0.08) * A(rad(-16), 0, 0),
					Waist = A(rad(-32), rad(-10), 0),
					Neck = A(rad(-20), 0, 0),
					RightShoulder = A(rad(56), 0, rad(-24)),
					RightElbow = A(rad(88), 0, 0),
					LeftShoulder = A(rad(54), 0, rad(24)),
					LeftElbow = A(rad(86), 0, 0),
					RightHip = A(rad(24), 0, 0),
					RightKnee = A(rad(-44), 0, 0),
					LeftHip = A(rad(28), 0, 0),
					LeftKnee = A(rad(-48), 0, 0),
				},
			},
			{
				t = total * 0.85,
				o = {
					Root = CF(0, -0.48, 0.22) * A(rad(14), rad(18), rad(-12)),
					Waist = A(rad(26), rad(24), rad(14)),
					Neck = A(rad(32), rad(-22), 0),
					RightShoulder = A(rad(18), 0, rad(52)),
					RightElbow = A(rad(25), 0, 0),
					LeftShoulder = A(rad(24), 0, rad(-48)),
					LeftElbow = A(rad(30), 0, 0),
					RightHip = A(rad(32), 0, rad(6)),
					RightKnee = A(rad(-68), 0, 0),
					LeftHip = A(rad(38), 0, rad(-6)),
					LeftKnee = A(rad(-74), 0, 0),
				},
			},
			{ t = total + 0.1, o = {} },
		}
	end,

	-- ท่าหุ่นซ้อม/เป้าหมายโดนไม้หวดหัวติด 100 (หัวสะบัดทรุดฮวบ)
	HeadshotVictim = function(d)
		local total = math.max(d, 0.5)
		return {
			{ t = 0, o = {} },
			{
				t = 0.08,
				o = {
					Root = CF(0, -0.25, 0.2) * A(rad(18), rad(24), rad(-14)),
					Waist = A(rad(28), rad(34), rad(-18)),
					Neck = A(rad(38), rad(35), rad(-22)),
					RightShoulder = A(rad(30), 0, rad(65)),
					LeftShoulder = A(rad(40), 0, rad(-60)),
					RightHip = A(rad(26), 0, 0),
					RightKnee = A(rad(-56), 0, 0),
					LeftHip = A(rad(30), 0, 0),
					LeftKnee = A(rad(-64), 0, 0),
				},
			},
			{ t = total * 0.75, o = {
				Root = CF(0, -0.45, 0.25) * A(rad(22), rad(20), rad(-16)),
				Waist = A(rad(30), rad(25), 0),
				Neck = A(rad(34), 0, 0),
				RightHip = A(rad(36), 0, 0),
				RightKnee = A(rad(-75), 0, 0),
				LeftHip = A(rad(40), 0, 0),
				LeftKnee = A(rad(-80), 0, 0),
			} },
			{ t = total, o = {} },
		}
	end,

	Punch = function(d)
		return {
			{ t = 0, o = {} },
			{
				t = d,
				o = {
					RightShoulder = A(rad(-18), 0, rad(12)),
					RightElbow = A(rad(95), 0, 0),
					LeftShoulder = A(rad(68), 0, rad(-10)),
					LeftElbow = A(rad(88), 0, 0),
					Waist = A(rad(-8), rad(-28), 0),
				},
			},
			{
				t = d + 0.08,
				o = {
					RightShoulder = A(rad(94), 0, rad(-8)),
					RightElbow = A(rad(6), 0, 0),
					LeftShoulder = A(rad(42), 0, rad(-14)),
					LeftElbow = A(rad(96), 0, 0),
					Waist = A(rad(-12), rad(34), 0),
				},
			},
			{ t = d + 0.28, o = {} },
		}
	end,

	Stagger = function(d)
		local o = {
			Waist = A(rad(-22), rad(-12), rad(8)),
			Neck = A(rad(-24), 0, 0),
			RightShoulder = A(rad(24), 0, rad(42)),
			LeftShoulder = A(rad(24), 0, rad(-42)),
		}
		return { { t = 0, o = {} }, { t = 0.09, o = o }, { t = math.max(0.15, d - 0.15), o = o }, { t = d, o = {} } }
	end,

	UseItem = function(d)
		local o = {
			RightShoulder = A(rad(58), 0, rad(-14)),
			LeftShoulder = A(rad(58), 0, rad(14)),
			RightElbow = A(rad(66), 0, 0),
			LeftElbow = A(rad(66), 0, 0),
			Neck = A(rad(-24), 0, 0),
		}
		return { { t = 0, o = {} }, { t = 0.22, o = o }, { t = math.max(0.3, d - 0.2), o = o }, { t = d, o = {} } }
	end,

	HandsUp = function(d)
		local o = {
			RightShoulder = A(rad(168), 0, rad(18)),
			LeftShoulder = A(rad(168), 0, rad(-18)),
			RightElbow = A(rad(36), 0, 0),
			LeftElbow = A(rad(36), 0, 0),
		}
		return { { t = 0, o = {} }, { t = 0.22, o = o }, { t = d - 0.22, o = o }, { t = d, o = {} } }
	end,

	Wave = function(d)
		local keys = { { t = 0, o = {} } }
		local tt = 0.22
		local i = 0
		while tt < d - 0.28 do
			i += 1
			local side = if i % 2 == 0 then 26 else -8
			table.insert(keys, {
				t = tt,
				o = { RightShoulder = A(rad(158), 0, rad(side)), RightElbow = A(rad(24), 0, 0) },
			})
			tt += 0.24
		end
		table.insert(keys, { t = d, o = {} })
		return keys
	end,

	Salute = function(d)
		local o = {
			RightShoulder = A(rad(115), 0, rad(24)),
			RightElbow = A(rad(118), 0, rad(-35)),
			Neck = A(rad(4), 0, 0),
		}
		return { { t = 0, o = {} }, { t = 0.2, o = o }, { t = d - 0.2, o = o }, { t = d, o = {} } }
	end,

	Dodge = function(d)
		local o = {
			Root = CF(0, -0.35, 0) * A(rad(-22), 0, 0),
			Waist = A(rad(-24), 0, 0),
			Neck = A(rad(26), 0, 0),
			RightShoulder = A(rad(-18), 0, rad(32)),
			RightElbow = A(rad(48), 0, 0),
			LeftShoulder = A(rad(-18), 0, rad(-32)),
			LeftElbow = A(rad(48), 0, 0),
			RightHip = A(rad(38), 0, 0),
			RightKnee = A(rad(-64), 0, 0),
			LeftHip = A(rad(24), 0, 0),
			LeftKnee = A(rad(-52), 0, 0),
		}
		return { { t = 0, o = {} }, { t = 0.06, o = o }, { t = d, o = o }, { t = d + 0.14, o = {} } }
	end,
}

-- =========================================================
-- FiveM Locomotion Pose Generators (Idle / Walk / Run / Jump / Crouch)
-- =========================================================

local function weaponCarryArms(equipped: string?, b: number, swing: number): Offsets
	if equipped == "Bat" then
		return {
			RightShoulder = A(rad(76 + 3 * b - 6 * swing), rad(-12), rad(18)),
			RightElbow = A(rad(80 + 4 * swing), 0, 0),
			RightWrist = A(rad(-14), 0, 0),
			LeftShoulder = A(rad(18 + 20 * swing), 0, rad(-10)),
			LeftElbow = A(rad(30 + 10 * math.max(0, swing)), 0, 0),
		}
	elseif equipped == "Knife" then
		return {
			RightShoulder = A(rad(16 + 3 * b - 8 * swing), rad(-16), rad(16)),
			RightElbow = A(rad(62), 0, 0),
			RightWrist = A(rad(-10), 0, 0),
			LeftShoulder = A(rad(46 + 10 * swing), rad(16), rad(-14)),
			LeftElbow = A(rad(68), 0, 0),
		}
	end
	return {
		RightShoulder = A(rad(4 + 2 * b - 24 * swing), 0, rad(7)),
		RightElbow = A(rad(16 + 14 * math.max(0, -swing)), 0, 0),
		LeftShoulder = A(rad(5 - 2 * b + 24 * swing), 0, rad(-7)),
		LeftElbow = A(rad(18 + 14 * math.max(0, swing)), 0, 0),
	}
end

local function idleFiveM(t: number, equipped: string?): Offsets
	local b = math.sin(t * 2.2)
	local sw = math.sin(t * 1.1)
	local low = if equipped == "Knife" then -0.13 else -0.04
	local yaw = if equipped == "Knife" then -16 else -6
	local out: Offsets = {
		Root = CF(0, low + 0.02 * b, 0) * A(0, rad(yaw), rad(1.5 * sw)),
		Waist = A(rad((if equipped == "Knife" then -10 else -4) + 1.4 * b), rad(-yaw), rad(-1.5 * sw)),
		Neck = A(rad((if equipped == "Knife" then 10 else 3) - 1.2 * b), 0, 0),
		RightHip = A(rad(if equipped == "Knife" then 12 else -4), rad(-5), rad(4)),
		RightKnee = A(rad(if equipped == "Knife" then -24 else -6), 0, 0),
		RightAnkle = A(rad(if equipped == "Knife" then 12 else 10), 0, 0),
		LeftHip = A(rad(if equipped == "Knife" then 18 else 6), rad(5), rad(-4)),
		LeftKnee = A(rad(if equipped == "Knife" then -28 else -10), 0, 0),
		LeftAnkle = A(rad(if equipped == "Knife" then 10 else 4), 0, 0),
	}
	for k, v in weaponCarryArms(equipped, b, 0) do
		out[k] = v
	end
	return out
end

local function walkFiveM(phase: number, equipped: string?): Offsets
	local s = math.sin(phase)
	local c = math.cos(phase)
	local bob = math.abs(s) * 0.08
	local rKnee = math.max(0, -c) * 32 + 8
	local lKnee = math.max(0, c) * 32 + 8
	local out: Offsets = {
		Root = CF(0, -0.06 + bob, 0) * A(rad(-4), rad(-5 * s), rad(2.5 * s)),
		Waist = A(rad(-5), rad(9 * s), rad(-2.5 * s)),
		Neck = A(rad(5), rad(-4 * s), 0),
		RightHip = A(rad(28 * s + 2), 0, rad(2.5)),
		RightKnee = A(rad(-rKnee), 0, 0),
		RightAnkle = A(rad(rKnee * 0.42 - 10 * s), 0, 0),
		LeftHip = A(rad(-28 * s + 2), 0, rad(-2.5)),
		LeftKnee = A(rad(-lKnee), 0, 0),
		LeftAnkle = A(rad(lKnee * 0.42 + 10 * s), 0, 0),
	}
	for k, v in weaponCarryArms(equipped, 0, s) do
		out[k] = v
	end
	return out
end

local function runFiveM(phase: number, equipped: string?): Offsets
	local s = math.sin(phase)
	local c = math.cos(phase)
	local bob = math.abs(s) * 0.15
	local rKnee = math.max(0, -c) * 64 + 16
	local lKnee = math.max(0, c) * 64 + 16
	local out: Offsets = {
		Root = CF(0, -0.10 + bob, 0) * A(rad(-10), rad(-7 * s), rad(3 * s)),
		Waist = A(rad(-14), rad(13 * s), rad(-3 * s)),
		Neck = A(rad(20), rad(-6 * s), 0),
		RightHip = A(rad(50 * s + 8), 0, rad(2)),
		RightKnee = A(rad(-rKnee), 0, 0),
		RightAnkle = A(rad(rKnee * 0.35 - 14 * s), 0, 0),
		LeftHip = A(rad(-50 * s + 8), 0, rad(-2)),
		LeftKnee = A(rad(-lKnee), 0, 0),
		LeftAnkle = A(rad(lKnee * 0.35 + 14 * s), 0, 0),
	}
	if equipped == "Bat" then
		out.RightShoulder = A(rad(48 - 18 * s), rad(-10), rad(16))
		out.RightElbow = A(rad(82), 0, 0)
		out.LeftShoulder = A(rad(46 * s + 12), rad(-10 * s), rad(-8))
		out.LeftElbow = A(rad(82), 0, 0)
	elseif equipped == "Knife" then
		out.RightShoulder = A(rad(10 - 26 * s), rad(-12), rad(14))
		out.RightElbow = A(rad(76), 0, 0)
		out.LeftShoulder = A(rad(44 * s + 14), rad(-10 * s), rad(-10))
		out.LeftElbow = A(rad(82), 0, 0)
	else
		out.RightShoulder = A(rad(-46 * s + 12), rad(10 * s), rad(8))
		out.RightElbow = A(rad(82), 0, 0)
		out.LeftShoulder = A(rad(46 * s + 12), rad(-10 * s), rad(-8))
		out.LeftElbow = A(rad(82), 0, 0)
	end
	return out
end

local function jumpFiveM(equipped: string?): Offsets
	local out: Offsets = {
		Root = CF(0, 0.06, 0) * A(rad(-8), 0, 0),
		Waist = A(rad(-10), 0, 0),
		Neck = A(rad(14), 0, 0),
		RightHip = A(rad(42), 0, rad(5)),
		RightKnee = A(rad(-68), 0, 0),
		RightAnkle = A(rad(-12), 0, 0),
		LeftHip = A(rad(24), 0, rad(-5)),
		LeftKnee = A(rad(-48), 0, 0),
		LeftAnkle = A(rad(-14), 0, 0),
		LeftShoulder = A(rad(26), 0, rad(-26)),
		LeftElbow = A(rad(52), 0, 0),
	}
	if equipped == "Bat" then
		out.RightShoulder = A(rad(88), rad(-14), rad(22))
		out.RightElbow = A(rad(78), 0, 0)
	elseif equipped == "Knife" then
		out.RightShoulder = A(rad(24), rad(-14), rad(22))
		out.RightElbow = A(rad(66), 0, 0)
	else
		out.RightShoulder = A(rad(24), 0, rad(26))
		out.RightElbow = A(rad(50), 0, 0)
	end
	return out
end

local function crouchFiveM(phase: number, moving: boolean, t: number, equipped: string?): Offsets
	local b = math.sin(t * 2.4)
	if not moving then
		local out: Offsets = {
			Root = CF(0, -1.04 + 0.02 * b, 0) * A(rad(-8), rad(-10), 0),
			Waist = A(rad(-22 + 1.5 * b), rad(10), 0),
			Neck = A(rad(28), 0, 0),
			RightHip = A(rad(52), 0, rad(8)),
			RightKnee = A(rad(-96), 0, 0),
			RightAnkle = A(rad(44), 0, 0),
			LeftHip = A(rad(60), 0, rad(-8)),
			LeftKnee = A(rad(-102), 0, 0),
			LeftAnkle = A(rad(42), 0, 0),
		}
		for k, v in weaponCarryArms(equipped, b, 0) do
			out[k] = v
		end
		if not equipped then
			out.RightShoulder = A(rad(22), 0, rad(12))
			out.RightElbow = A(rad(48), 0, 0)
			out.LeftShoulder = A(rad(26), 0, rad(-12))
			out.LeftElbow = A(rad(52), 0, 0)
		end
		return out
	end

	local s = math.sin(phase)
	local c = math.cos(phase)
	local rKnee = 90 + 18 * math.max(0, -c)
	local lKnee = 90 + 18 * math.max(0, c)
	local out: Offsets = {
		Root = CF(0, -0.94 + 0.05 * math.abs(s), 0) * A(rad(-10), rad(-5 * s), 0),
		Waist = A(rad(-22), rad(8 * s), 0),
		Neck = A(rad(30), 0, 0),
		RightHip = A(rad(52 + 22 * s), 0, rad(7)),
		RightKnee = A(rad(-rKnee), 0, 0),
		RightAnkle = A(rad(38 - 10 * s), 0, 0),
		LeftHip = A(rad(52 - 22 * s), 0, rad(-7)),
		LeftKnee = A(rad(-lKnee), 0, 0),
		LeftAnkle = A(rad(38 + 10 * s), 0, 0),
	}
	for k, v in weaponCarryArms(equipped, 0, s * 0.55) do
		out[k] = v
	end
	if not equipped then
		out.RightShoulder = A(rad(20 - 14 * s), 0, rad(11))
		out.RightElbow = A(rad(52), 0, 0)
		out.LeftShoulder = A(rad(20 + 14 * s), 0, rad(-11))
		out.LeftElbow = A(rad(52), 0, 0)
	end
	return out
end

local function ramUpperOffsets(t: number, equipped: string?): Offsets
	local s = math.sin(t * 7.5)
	local c = math.cos(t * 7.5)
	if equipped == "Knife" then
		-- รำปากฉลามแบบ FiveM: โยกหลอกซ้ายขวา ควงมีดระดับเอวพร้อมจ้วงติดอีโม
		return {
			Waist = A(rad(-12), rad(24 * s), rad(6 * c)),
			RightShoulder = A(rad(36 + 22 * c), rad(-12 * s), rad(22 + 14 * s)),
			RightElbow = A(rad(58 + 18 * s), 0, 0),
			RightWrist = A(rad(25 * c), rad(20 * s), 0),
			LeftShoulder = A(rad(68 - 14 * c), rad(15), rad(-22 + 12 * s)),
			LeftElbow = A(rad(62 - 14 * s), 0, 0),
			Neck = A(rad(10), rad(-16 * s), 0),
		}
	end
	return {
		Waist = A(rad(-6), rad(22 * s), rad(5 * c)),
		RightShoulder = A(rad(78 + 16 * c), 0, rad(24 + 14 * s)),
		LeftShoulder = A(rad(74 - 16 * c), 0, rad(-24 + 14 * s)),
		RightElbow = A(rad(54 + 20 * s), 0, 0),
		LeftElbow = A(rad(54 - 20 * s), 0, 0),
		Neck = A(rad(4), rad(-14 * s), 0),
	}
end

-- =========================================================
-- สถานะตัวละคร & การคำนวณต่อเฟรม
-- =========================================================

type CharRuntime = {
	motors: { [string]: Motor6D },
	baseC0: { [Motor6D]: CFrame },
	current: { [string]: CFrame },
	phase: number,
	trailOn: boolean,
}

local active: { [Model]: Active } = {}
local runtimes: { [Model]: CharRuntime } = {}
local trackedChars: { [Model]: boolean } = {}
local animTracks: { [string]: AnimationTrack } = {}
local currentLocoTrackName: string? = nil

local function getRuntime(char: Model): CharRuntime
	local rt = runtimes[char]
	if not rt then
		local motors: { [string]: Motor6D } = {}
		local baseC0: { [Motor6D]: CFrame } = {}
		for _, inst in char:GetDescendants() do
			if inst:IsA("Motor6D") then
				motors[inst.Name] = inst
				baseC0[inst] = inst.C0
			end
		end
		rt = {
			motors = motors,
			baseC0 = baseC0,
			current = {},
			phase = 0,
			trailOn = false,
		}
		runtimes[char] = rt
	end
	return rt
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
			alpha = alpha * alpha * (3 - 2 * alpha)
			local out: Offsets = {}
			for _, j in ALL_JOINTS do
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

local function playCustomTrack(char: Model, name: string, duration: number, looped: boolean, priority: Enum.AnimationPriority): boolean
	local id = animId(name)
	if id == "" then
		return false
	end
	if char ~= LocalPlayer.Character then
		return true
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
	t.Priority = priority
	t.Looped = looped
	if not t.IsPlaying then
		t:Play(0.12)
	end
	if duration > 0 and t.Length > 0 and not looped then
		t:AdjustSpeed(math.max(0.25, t.Length / math.max(duration + 0.25, 0.1)))
	end
	return true
end

function Poses.Play(char: Model?, name: string, duration: number?)
	if not char or not char.Parent then
		return
	end
	trackedChars[char] = true
	local d = math.max(duration or 0.3, 0.05)
	if playCustomTrack(char, name, d, false, Enum.AnimationPriority.Action) then
		return
	end
	local builder = builders[name]
	if not builder then
		return
	end
	local keys = builder(d)
	active[char] = {
		name = name,
		keys = keys,
		start = os.clock(),
		total = keys[#keys].t,
		fullBody = FULL_BODY_ACTIONS[name] == true,
	}
end

function Poses.Stop(char: Model)
	active[char] = nil
	setWeaponTrail(char, false)
end

local function watchCharacter(char: Model)
	trackedChars[char] = true
	char.DescendantAdded:Connect(function(inst)
		if inst:IsA("Motor6D") then
			local rt = runtimes[char]
			if rt and not rt.baseC0[inst] then
				rt.motors[inst.Name] = inst
				rt.baseC0[inst] = inst.C0
			end
		end
	end)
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
		if p == LocalPlayer then
			table.clear(animTracks)
			currentLocoTrackName = nil
		end
		watchCharacter(char)
	end)
end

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

-- อัปเดตสมูททุกเฟรม (60+ FPS)
RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	local blendAlpha = 1 - math.exp(-18 * math.min(dt, 0.1))
	local actionAlpha = 1 - math.exp(-32 * math.min(dt, 0.1))

	for char in trackedChars do
		if not char.Parent then
			trackedChars[char] = nil
			runtimes[char] = nil
			active[char] = nil
			continue
		end

		local rt = getRuntime(char)
		local hum = char:FindFirstChildOfClass("Humanoid")
		local rootPart = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hum or not rootPart then
			continue
		end

		-- ตอนสลบ Ragdoll: คืนค่า C0 มาตรฐานให้ BallSocket ทำงานธรรมชาติ
		if char:GetAttribute("Downed") == true then
			active[char] = nil
			if rt.trailOn then
				rt.trailOn = false
				setWeaponTrail(char, false)
			end
			for _, j in ALL_JOINTS do
				local m = rt.motors[j]
				if m and rt.baseC0[m] then
					m.C0 = rt.baseC0[m]
					m.Transform = ID
				end
			end
			table.clear(rt.current)
			continue
		end

		-- 1) คำนวณท่าเคลื่อนไหวพื้นฐาน FiveM
		local vel = rootPart.AssemblyLinearVelocity
		local flatSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
		local humState = hum:GetState()
		local inAir = (humState == Enum.HumanoidStateType.Jumping or humState == Enum.HumanoidStateType.Freefall)
			and math.abs(vel.Y) > 1.5
		local crouching = char:GetAttribute("Crouching") == true
		local sprinting = char:GetAttribute("Sprinting") == true
		local equipped = char:GetAttribute("Equipped") :: string?

		local locoName = "Idle"
		local targetOffsets: Offsets
		if inAir then
			locoName = "Jump"
			targetOffsets = jumpFiveM(equipped)
		elseif crouching then
			if flatSpeed >= 0.8 then
				locoName = "CrouchWalk"
				rt.phase += dt * math.clamp(flatSpeed * 1.05, 5, 10)
				targetOffsets = crouchFiveM(rt.phase, true, now, equipped)
			else
				locoName = "CrouchIdle"
				targetOffsets = crouchFiveM(rt.phase, false, now, equipped)
			end
		elseif flatSpeed >= 0.8 then
			if sprinting and flatSpeed >= Config.Movement.WalkSpeed + 2 then
				locoName = "Run"
				rt.phase += dt * math.clamp(flatSpeed * 0.65, 11, 16.5)
				targetOffsets = runFiveM(rt.phase, equipped)
			else
				locoName = "Walk"
				rt.phase += dt * math.clamp(flatSpeed * 0.72, 4.5, 10.5)
				targetOffsets = walkFiveM(rt.phase, equipped)
			end
		else
			locoName = "Idle"
			targetOffsets = idleFiveM(now, equipped)
		end

		-- รองรับกรณีผู้ใช้ใส่ Custom Animation ID ใน Config.Animations
		local useCustomLoco = animId(locoName) ~= ""
		if char == LocalPlayer.Character then
			if useCustomLoco then
				if currentLocoTrackName ~= locoName then
					if currentLocoTrackName and animTracks[currentLocoTrackName] then
						animTracks[currentLocoTrackName]:Stop(0.15)
					end
					currentLocoTrackName = locoName
				end
				playCustomTrack(char, locoName, 0, true, Enum.AnimationPriority.Movement)
			elseif currentLocoTrackName then
				if animTracks[currentLocoTrackName] then
					animTracks[currentLocoTrackName]:Stop(0.15)
				end
				currentLocoTrackName = nil
			end
		end
		if useCustomLoco then
			targetOffsets = {}
		end

		-- 2) ท่ารำ FiveM (ทับท่อนบน)
		if char:GetAttribute("Ram") == true and animId("Ram") == "" then
			for joint, cf in ramUpperOffsets(now, equipped) do
				targetOffsets[joint] = cf
			end
		end

		-- 3) ท่าโจมตี / ติดอีโม / ท่าทาง (ทับเฉพาะท่อนบน หรือทั้งตัวตามชนิดท่า)
		local act = active[char]
		local wantTrail = false
		if act then
			local elapsed = now - act.start
			local actOffsets = sample(act, elapsed)
			wantTrail = TRAIL_POSES[act.name] == true and elapsed <= act.total * 0.75
			if act.fullBody then
				for _, j in ALL_JOINTS do
					if actOffsets[j] then
						targetOffsets[j] = actOffsets[j]
					end
				end
			else
				for j in UPPER_JOINTS do
					if actOffsets[j] then
						targetOffsets[j] = actOffsets[j]
					end
				end
			end
			if elapsed >= act.total then
				active[char] = nil
			end
		end

		if wantTrail ~= rt.trailOn then
			rt.trailOn = wantTrail
			setWeaponTrail(char, wantTrail)
		end

		-- 4) อัปเดตข้อต่อแบบ Smooth Lerp
		local alpha = if act then actionAlpha else blendAlpha
		for _, j in ALL_JOINTS do
			local motor = rt.motors[j]
			if motor then
				local base = rt.baseC0[motor] or motor.C0
				local goal = targetOffsets[j] or ID
				local prev = rt.current[j] or ID
				local nextCf = prev:Lerp(goal, alpha)
				rt.current[j] = nextCf
				if not useCustomLoco then
					motor.Transform = ID
				end
				motor.C0 = base * nextCf
			end
		end
	end
end)

return Poses
