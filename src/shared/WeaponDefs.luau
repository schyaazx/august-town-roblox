--[[
	WeaponDefs — ค่าการต่อสู้ของแต่ละอาวุธ (ปรับสมดุลที่นี่)

	Damage      = {ต่ำสุด, สูงสุด}
	Range       = ระยะตี (stud)
	Windup      = เวลาง้างก่อนโดน (วิ) — ช่วงนี้โดนสวนได้
	Cooldown    = เวลาระหว่างตีแต่ละครั้ง (วิ)
	CritChance  = โอกาสคริ (0-1)
	CritDamage  = ดาเมจตอนคริ
	CritStagger = คริแล้วศัตรูล้มกี่วิ (0 = ไม่ล้ม)
	CanCounter  = แทงโดนคนที่กำลังง้าง "ไม้" = สวน
]]

local WeaponDefs = {
	Fists = {
		Name = "หมัด",
		Damage = { 4, 6 },
		Range = 4.5,
		Windup = 0.16,
		Cooldown = 0.5,
		CritChance = 0.05,
		CritDamage = 10,
		CritStagger = 0,
		Pose = "Punch",
	},
	Bat = {
		Name = "ไม้",
		Damage = { 16, 22 },
		Range = 7.5,
		Windup = 0.38,
		Cooldown = 0.95,
		CritChance = 0.18,
		CritDamage = 45,
		CritStagger = 1.6,
		Pose = "BatSwing",
		Counterable = true, -- โดนปากฉลามสวนได้ระหว่างง้าง
	},
	Knife = {
		Name = "ปากฉลาม",
		Damage = { 8, 12 },
		Range = 5,
		Windup = 0.14,
		Cooldown = 0.42,
		CritChance = 0.06,
		CritDamage = 22,
		CritStagger = 0,
		Pose = "KnifeStab",
		CanCounter = true,
		CounterDamage = 24,
		CounterStagger = 1.2,
	},
}

return WeaponDefs
