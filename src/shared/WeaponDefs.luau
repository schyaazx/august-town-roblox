--[[
	WeaponDefs — ค่าการต่อสู้ของแต่ละอาวุธแบบ FiveM (ปรับสมดุลที่นี่)

	Bat (ไม้)       : Hitbox กล่อง 3 มิติข้างหน้าตัว
	                  - ยืนหันหน้าประจันกันตรง ๆ (Face-to-Face) ในระยะไม้ = ตีติด 100 ทันที!
	                  - มุมอื่น ๆ (ด้านข้าง/หลัง/เฉียง) = สุ่มโอกาสติด 100
	Knife (ปากฉลาม) : แทงไว สุ่มโอกาส "ติดอีโม" (ไม่มีการันตี 100% แล้ว)
	                  ถ้าแทงสวนจังหวะง้างไม้แต่สุ่มไม่ติดอีโม จะได้ดาเมจ "สวน!" + ยกเลิกไม้ศัตรูแทน
]]

local WeaponDefs = {
	Fists = {
		Name = "หมัด",
		Damage = { 5, 8 },
		Range = 4.6,
		HitboxSize = Vector3.new(3.8, 4.8, 4.8),
		HitboxForward = 2.4,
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
		Range = 7.2,
		HitboxSize = Vector3.new(4.8, 5.4, 7.2), -- กล่อง Hitbox 3D ด้านหน้าตัว
		HitboxForward = 3.5,
		Windup = 0.36,
		Cooldown = 0.92,
		CritChance = 0.16,
		CritDamage = 48,
		CritStagger = 1.5,
		LungeSpeed = 18,
		Pose = "BatSwing",
		Counterable = true,
		-- ยืนหันหน้าเข้าหากันตรง ๆ แบบในรูป = ตีติด 100 / มุมอื่น = สุ่มเอา
		HeadshotOneShot = true,
		FaceToFaceMinDist = 1.4,
		FaceToFaceMaxDist = 6.5, -- ระยะหน้าไม้ประจันหน้ากัน
		FaceToFaceAttackerDot = 0.78, -- เราหันหน้าตรงใส่เป้า (~38 องศา)
		FaceToFaceTargetDot = 0.72, -- เป้าหันหน้ามองกลับมาหาเรา (~43 องศา)
		HeadshotRandomChance = 0.14, -- มุมอื่น ๆ สุ่มติดร้อย 14%
		HeadshotRandomRamChance = 0.22, -- มุมอื่น ๆ ถ้าออกรำตี สุ่มติดร้อย 22%
	},
	Knife = {
		Name = "ปากฉลาม",
		Damage = { 10, 14 },
		Range = 5.0,
		HitboxSize = Vector3.new(3.8, 4.8, 5.2),
		HitboxForward = 2.5,
		Windup = 0.13,
		Cooldown = 0.40,
		CritChance = 0.08,
		CritDamage = 24,
		CritStagger = 0.35,
		LungeSpeed = 24,
		Pose = "KnifeStab",
		CanCounter = true,
		CounterDamage = 28, -- ดาเมจสวนไม้กรณีสุ่มไม่ติดอีโม
		CounterStagger = 1.0,
		-- สุ่มติดอีโมเท่านั้น (ไม่ติด 100% แล้ว)
		EmoteKill = true,
		EmoteRange = 4.6,
		EmoteDuration = 0.58,
		EmoteChanceBase = 0.12, -- แทงประชิดปกติ สุ่มติดอีโม 12%
		EmoteChanceBonus = 0.24, -- สวนไม้ / เข้าหลัง / รำหรือย่องแทง สุ่มติดอีโม 24%
	},
}

return WeaponDefs
