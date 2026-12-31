--[[
	ItemDefs — รายการไอเทม / อาวุธทั้งหมด
	Type:
	  "Weapon"     = ถือได้ (ไปผูกกับ WeaponDefs ด้วย Id เดียวกัน)
	  "Consumable" = กดใช้แล้วหมดไป
]]

local ItemDefs = {
	Bat = {
		Name = "ไม้เบสบอล",
		Type = "Weapon",
		Category = "Weapon",
		Permanent = true,
		Icon = "🏏",
		Stack = 1,
		Price = 1500,
		Description = "หันหน้าประจันกันตีติด 100 ทันที (มุมอื่นสุ่มติด)",
	},
	Knife = {
		Name = "ปากฉลาม",
		Type = "Weapon",
		Category = "Weapon",
		Permanent = true,
		Icon = "🔪",
		Stack = 1,
		Price = 2000,
		Description = "แทงไว สวนไม้ได้ มีโอกาสสุ่มติดอีโมทีเดียวสลบ",
	},
	Bandage = {
		Name = "ผ้าพันแผล",
		Type = "Consumable",
		Category = "Consumable",
		Permanent = false,
		Icon = "🩹",
		Stack = 10,
		Price = 150,
		UseTime = 2.5,
		Heal = 35,
		Description = "ฟื้นเลือด 35",
	},
	Armor = {
		Name = "ชุดเกราะ",
		Type = "Consumable",
		Category = "Consumable",
		Permanent = false,
		Icon = "🦺",
		Stack = 5,
		Price = 800,
		UseTime = 3,
		Armor = 50,
		Description = "เพิ่มเกราะ 50",
	},
}

return ItemDefs
