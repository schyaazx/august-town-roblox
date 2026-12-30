--[[
	Config — ตั้งค่าหลักของเกมทั้งหมดอยู่ที่ไฟล์นี้
	ใช้ร่วมกันทั้ง Lobby และเมือง (เซิร์ฟ 1/2/3)

	!! วิธีตั้งค่าก่อนเปิดเกมจริง (รองรับ 2 แบบ) !!
	แบบง่ายที่สุด (แนะนำ):
	  1) ใส่ LobbyPlaceId = เลข PlaceId ของ Lobby (Start Place)
	  2) ใส่ CityPlaceId  = เลข PlaceId ของ Place เมืองเพียงอันเดียว
	     → เซิร์ฟ 1/2/3 จะแยกห้องเป็น Reserved Server คนละห้องให้อัตโนมัติ!
	แบบแยก Place / ข้ามแมพ:
	  - ใส่ PlaceId แยกในแต่ละแถวของ Cities (ถ้าไม่ใส่จะใช้ CityPlaceId แทน)
	  - UseReservedServer = "auto" (ค่าเริ่มต้น) จะใช้ Reserved Server ถ้าอยู่ใน Experience เดียวกัน
	    และสลับเป็น Teleport ปกติอัตโนมัติถ้าเป็น Place แยก / ต่าง Experience
	  - หรือตั้ง UseReservedServer = false เพื่อวาปเข้าเซิร์ฟสาธารณะของ Place นั้นตรง ๆ
	  - สามารถเพิ่มแมพเสริมใน Config.ExtraPlaces ได้
]]

local Config = {}

Config.GameName = "AUGUST TOWN"
Config.Version = "0.2.0"

-- Lobby (Start Place ของ Experience)
Config.LobbyPlaceId = 0

-- Place เมืองหลัก (ใส่แค่อันนี้ เซิร์ฟ 1/2/3 ก็แยกห้องเล่นได้เลย!)
Config.CityPlaceId = 0

-- รายชื่อเซิร์ฟ (ไม่จำเป็นต้องใส่ PlaceId แยกถ้าใส่ Config.CityPlaceId ไว้แล้ว)
-- UseReservedServer: "auto" (แนะนำ) | true (บังคับห้องส่วนตัวประจำเซิร์ฟ) | false (เซิร์ฟสาธารณะตรง ๆ)
Config.Cities = {
	{ Id = 1, Name = "เซิร์ฟ 1", Description = "เมืองหลัก • RP ทั่วไป", PlaceId = 0, MaxPlayers = 50, UseReservedServer = "auto" },
	{ Id = 2, Name = "เซิร์ฟ 2", Description = "เมืองสำรอง • ปะทะ/ซ้อม", PlaceId = 0, MaxPlayers = 50, UseReservedServer = "auto" },
	{ Id = 3, Name = "เซิร์ฟ 3", Description = "เมืองสำรอง • กิจกรรม", PlaceId = 0, MaxPlayers = 50, UseReservedServer = "auto" },
}

-- รายชื่อ Place พิเศษเพิ่มเติม (เช่น แมพย่อย / กิจกรรม / เมืองใหม่)
-- ตัวอย่าง: { { Name = "สนามประลอง", Description = "โหมด 1v1", PlaceId = 123456789 } }
Config.ExtraPlaces = {} :: { { Name: string, Description: string?, PlaceId: number } }

-- ถ้า true จะเตะ/ส่งกลับ Lobby เมื่อผู้เล่นเข้าเมืองแบบไม่ผ่าน Reserved Server
-- ค่าเริ่มต้น false เพื่อรองรับทั้งการวาปข้าม Place แบบสาธารณะและการกด Join ตรง ๆ
Config.RequireReservedServer = false

-- อนุญาตให้กรอกเลข PlaceId วาปตรงจากหน้าเลือกเซิร์ฟ: "admin" | "all" | false
Config.AllowDirectPlaceIdWarp = "admin"

-- เวลาทดสอบใน Studio (PlaceId ยังไม่ตรงกับเซิร์ฟไหน) ให้ถือว่าเป็นเซิร์ฟนี้
Config.StudioCityId = 1

-- รายชื่อแอดมินเพิ่มเติม (ใส่เลข UserId หรือชื่อ Username ใน Roblox ได้เลย)
-- เจ้าของแมพ (Creator) และโหมดทดสอบใน Studio จะได้แอดมินอัตโนมัติอยู่แล้ว
Config.Admins = {
	"Selmaya",
}

-- ระบบเซิร์ฟ / คิว (หน่วย: วินาที)
Config.Directory = {
	HeartbeatInterval = 5, -- เมืองส่งจำนวนคนทุกกี่วิ
	StaleAfter = 20, -- ถ้าเมืองไม่ส่งข้อมูลเกินนี้ ถือว่าเซิร์ฟหลับ (0 คน)
	ClaimTTL = 45, -- จองที่นั่งไว้ให้คนที่กำลัง Teleport กี่วิ
	KeyTTL = 3600,
}

Config.Queue = {
	PollInterval = 2, -- Lobby เช็คคิวทุกกี่วิ
	EntryTTL = 40, -- คิวหมดอายุถ้า Lobby ไม่ต่ออายุ (กันคิวค้าง)
	RefreshInterval = 10, -- ต่ออายุคิวทุกกี่วิ
	MaxScan = 200, -- อ่านคิวสูงสุดกี่คน
}

-- ข้อมูลผู้เล่น
Config.DataStoreName = "SaimaiPlayerData_v1"

Config.Player = {
	MaxHealth = 100,
	MaxArmor = 100,
	StartMoney = 5000,
	StartItems = {
		{ Id = "Bat", Count = 1 },
		{ Id = "Knife", Count = 1 },
		{ Id = "Bandage", Count = 5 },
		{ Id = "Armor", Count = 1 },
	},
	InventorySlots = 15, -- ช่องกระเป๋าทั้งหมด
	HotbarSlots = 5, -- ช่องลัด (กด 1-5)
	Paycheck = 500, -- เงินเดือน
	PaycheckInterval = 600, -- ทุก 10 นาที
	AutosaveInterval = 120,
}

-- ระบบล้ม / สลบ
Config.Downed = {
	BleedOutTime = 120, -- ต้องรอกี่วิถึงจะกดไปโรงพยาบาลได้
	ReviveHoldTime = 5, -- คนช่วยต้องกดค้างกี่วิ
	ReviveHealth = 40,
	RespawnHealth = 100,
}

-- การเคลื่อนไหวสไตล์ FiveM
Config.Movement = {
	WalkSpeed = 14, -- เดินปกติแบบ FiveM
	RunSpeed = 23, -- วิ่งสปรินต์ (กด LeftShift / ปุ่มวิ่ง)
	CrouchSpeed = 8.5, -- ย่อง / ย่อเดิน (กด LeftCtrl หรือ V / ปุ่มย่อ)
	JumpPower = 48,
}

-- ระบบต่อสู้ทั่วไป
Config.Combat = {
	LockRange = 30, -- ระยะล็อคเป้า
	DodgeDuration = 0.35, -- ช่วงอมตะตอนหลบ
	DodgeCooldown = 1.1,
	DodgeSpeed = 42,
	RamCancelWindow = 0.6, -- ออกจากท่ารำแล้วตีภายในกี่วิ จะง้างไวขึ้น + โอกาสติดหัว/ติดอีโมสูงขึ้น
	RamWindupMultiplier = 0.68,
	HitAngleDot = 0.25, -- ต้องหันไปทางเป้าแค่ไหน (0 = 90 องศา)
}

--[[
	ใส่ Animation ID ของคุณเองได้ (rbxassetid://xxxx)
	ถ้าเว้นว่าง ระบบจะเล่นไฟล์อนิเมชัน KeyframeSequence (.rbxmx) จาก src/city/animations/{R15,R6} (รองรับทั้ง R15 และ R6)
	ใน Studio จะถูกคัดลอกเข้า ServerStorage/AnimSaves เพื่อให้เปิดแก้ใน Animation Editor ได้ทันที
]]
Config.Animations = {
	Idle = "",
	Walk = "",
	Run = "",
	Jump = "",
	CrouchIdle = "",
	CrouchWalk = "",
	BatSwing = "",
	BatSwing2 = "",
	BatSwing3 = "",
	BatJawSwing = "",
	BatSprintSwing = "",
	BatLowSwing = "",
	KnifeStab = "",
	KnifeEmoteAttacker = "",
	KnifeEmoteVictim = "",
	Punch = "",
	Ram = "",
	HandsUp = "",
	Wave = "",
	Salute = "",
}

-- เสียง (ใช้เสียงในตัว Roblox เป็นค่าเริ่มต้น เปลี่ยนเป็น rbxassetid:// ได้)
Config.Sounds = {
	Swing = "rbxasset://sounds/swordlunge.wav",
	Hit = "rbxasset://sounds/swordslash.wav",
	Crit = "rbxasset://sounds/swordslash.wav",
	Headshot = "rbxasset://sounds/metal.ogg",
	Equip = "rbxasset://sounds/unsheath.wav",
	Downed = "rbxasset://sounds/uuhhh.mp3",
	Notify = "rbxasset://sounds/electronicpingshort.wav",
	Click = "rbxasset://sounds/button.wav",
}

return Config
