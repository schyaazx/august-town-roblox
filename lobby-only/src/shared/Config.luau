--[[
	Config (Lobby Only) — ตั้งค่าเฉพาะระบบ Lobby, คิว และวาปข้าม Place
	ไม่มีระบบต่อสู้ / อาวุธ / กระเป๋า / อนิเมชัน ปะปน

	วิธีใช้งาน:
	  1) ใส่ LobbyPlaceId = PlaceId ของหน้า Lobby (Start Place)
	  2) ใส่ CityPlaceId  = PlaceId ของ Place ปลายทาง (ใช้ร่วมกันทั้ง 15 ห้องได้!)
	  3) (ตัวเลือก) ใส่ TrainingPlaceId ถ้าแยก Place สำหรับโหมดเทรนนิ่ง
	  4) หรือใส่ PlaceId แยกรายห้องใน Config.Cities ถ้าแต่ละห้องอยู่คนละแมพ
]]

local Config = {}

Config.GameName = "AUGUST TOWN"
Config.Version = "0.2.0"

-- PlaceId ของ Lobby (Start Place)
Config.LobbyPlaceId = 0

-- PlaceId ของเมืองหลัก (Roleplay)
Config.CityPlaceId = 0

-- PlaceId ของโหมดเทรนนิ่ง (ถ้าเว้น 0 จะใช้ CityPlaceId แทน)
Config.TrainingPlaceId = 0

-- รายชื่อห้องทั้งหมด (Training 5 ห้อง + Roleplay 10 ห้อง)
-- UseReservedServer: "auto" (แนะนำ) | true (บังคับห้องส่วนตัวประจำเซิร์ฟ) | false (เซิร์ฟสาธารณะตรง ๆ)
Config.Cities = {
	-- โหมดเทรนนิ่ง
	{
		Id = 1,
		Name = "ห้อง #1",
		Category = "Training",
		Description = "ซ้อมคอมโบและดวล 1v1 ถึง 5v5",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
	{
		Id = 2,
		Name = "ห้อง #2",
		Category = "Training",
		Description = "ซ้อมคอมโบและดวล 1v1 ถึง 5v5",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
	{
		Id = 3,
		Name = "ห้อง #3",
		Category = "Training",
		Description = "ซ้อมคอมโบและดวล 1v1 ถึง 5v5",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
	{
		Id = 4,
		Name = "ห้อง #4",
		Category = "Training",
		Description = "ซ้อมคอมโบและดวล 1v1 ถึง 5v5",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
	{
		Id = 5,
		Name = "ห้อง #5",
		Category = "Training",
		Description = "ซ้อมคอมโบและดวล 1v1 ถึง 5v5",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},

	-- โหมด Roleplay
	{
		Id = 101,
		Name = "RP #01",
		Category = "Roleplay",
		Tag = "ทำงานดำได้",
		Description = "เมืองหลัก • โซน RP & ทำงาน",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
	{
		Id = 102,
		Name = "RP #02",
		Category = "Roleplay",
		Tag = "ทำงานดำได้",
		Description = "เมืองหลัก • โซน RP & ทำงาน",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
	{
		Id = 103,
		Name = "RP #03",
		Category = "Roleplay",
		Tag = "ทำงานดำได้",
		Description = "เมืองหลัก • โซน RP & ทำงาน",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
	{
		Id = 104,
		Name = "RP #04",
		Category = "Roleplay",
		Tag = "ทำงานดำได้",
		Description = "เมืองหลัก • โซน RP & ทำงาน",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
	{
		Id = 105,
		Name = "RP #05",
		Category = "Roleplay",
		Tag = "ทำงานดำได้",
		Description = "เมืองหลัก • โซน RP & ทำงาน",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
	{
		Id = 106,
		Name = "RP #06",
		Category = "Roleplay",
		Tag = "ทำงานดำได้",
		Description = "เมืองหลัก • โซน RP & ทำงาน",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
	{
		Id = 107,
		Name = "RP #07",
		Category = "Roleplay",
		Tag = "ทำงานดำได้",
		Description = "เมืองหลัก • โซน RP & ทำงาน",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
	{
		Id = 108,
		Name = "RP #08",
		Category = "Roleplay",
		Tag = "ทำงานดำได้",
		Description = "เมืองหลัก • โซน RP & ทำงาน",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
	{
		Id = 109,
		Name = "RP #09",
		Category = "Roleplay",
		Tag = "ทำงานดำได้",
		Description = "เมืองหลัก • โซน RP & ทำงาน",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
	{
		Id = 110,
		Name = "RP #10",
		Category = "Roleplay",
		Tag = "ทำงานดำได้",
		Description = "เมืองหลัก • โซน RP & ทำงาน",
		PlaceId = 0,
		MaxPlayers = 50,
		UseReservedServer = "auto",
	},
} :: {
	{
		Id: number,
		Name: string,
		Category: string?,
		Tag: string?,
		Description: string,
		PlaceId: number,
		MaxPlayers: number,
		UseReservedServer: (string | boolean)?,
	}
}

-- แมพพิเศษเพิ่มเติม (เว้นว่างได้)
Config.ExtraPlaces = {} :: { { Name: string, Description: string?, PlaceId: number } }

-- สิทธิ์กรอกเลข PlaceId วาปตรงจากมุมขวาบน: "admin" | "all" | false
Config.AllowDirectPlaceIdWarp = "admin"

-- รายชื่อแอดมิน (UserId หรือ Username)
Config.Admins = {
	"Selmaya",
}

-- ระบบเซิร์ฟ / คิว (หน่วย: วินาที)
Config.Directory = {
	HeartbeatInterval = 5,
	StaleAfter = 20,
	ClaimTTL = 45,
	KeyTTL = 3600,
}

Config.Queue = {
	PollInterval = 1.5,
	EntryTTL = 40,
	RefreshInterval = 10,
	MaxScan = 200,
	MinDisplaySeconds = 1.4,
}

return Config
