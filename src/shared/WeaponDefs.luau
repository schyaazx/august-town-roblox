--[[
	WeaponDefs — ค่าการต่อสู้ของแต่ละอาวุธแบบ FiveM (ปรับสมดุลที่นี่)

	Bat (ไม้)       : ฟาดโดนหัว = คริติด 100 สลบทันที (ทะลุเกราะ)
	Knife (ปากฉลาม) : แทงสวนง้างไม้ / แทงข้างหลัง / ย่องหรือรำประชิด = ติดอีโมล็อคท่าแทงทีเดียวสลบ!
]]

local WeaponDefs = {
	Fists = {
		Name = "หมัด",
		Damage = { 5, 8 },
		Range = 4.6,
		Windup = 0.15,
		Cooldown = 0.48,
		CritChance = 0.08,
		CritDamage = 14,
		CritStagger = 0.4,
		LungeSpeed = 10,
		Pose = "Punch",
	},
	Bat = {
		Name = "ไม้",
		Damage = { 20, 26 },
		Range = 7.6,
		Windup = 0.36,
		Cooldown = 0.92,
		CritChance = 0.16,
		CritDamage = 48,
		CritStagger = 1.5,
		LungeSpeed = 18,
		Pose = "BatSwing",
		Counterable = true, -- โดนปากฉลามสวนติดอีโมได้ระหว่างง้าง
		-- ระบบตีโดนหัวติดร้อย (Headshot Crit 100%)
		HeadshotOneShot = true,
		HeadshotAimRadius = 2.1, -- เล็งใกล้หัวในรัศมีนี้จะคิดเป็นเล็งหัว
		HeadshotChanceAimed = 0.65, -- โอกาสติด 100 เมื่อเล็งหัวตรง ๆ
		HeadshotChanceRam = 0.88, -- โอกาสติด 100 เมื่อออกรำ/กระโดดฟาดเล็งหัว
		HeadshotChanceBase = 0.25, -- โอกาสหวดเฉี่ยวหัวติด 100 ในระยะกลางปกติ
	},
	Knife = {
		Name = "ปากฉลาม",
		Damage = { 10, 14 },
		Range = 5.2,
		Windup = 0.13,
		Cooldown = 0.40,
		CritChance = 0.08,
		CritDamage = 24,
		CritStagger = 0.35,
		LungeSpeed = 24,
		Pose = "KnifeStab",
		CanCounter = true,
		-- ระบบแทงติดอีโมทีเดียวตาย (One-Shot Emote Execution)
		EmoteKill = true,
		EmoteRange = 4.6, -- ระยะคว้าตัวติดอีโม
		EmoteDuration = 0.58, -- เวลาล็อคท่าแทงคู่ก่อนเหยื่อล้มพับ
		EmoteChanceRamOrCrouch = 0.75, -- โอกาสติดอีโมเมื่อรำเข้าแทงหรือย่องแทงระยะประชิด
		EmoteChanceClose = 0.28, -- โอกาสติดอีโมเมื่อแทงจ่อตัวระยะเผาขน (< 3.3 stud)
	},
}

return WeaponDefs
