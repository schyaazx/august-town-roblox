--[[
	Inventory — กระเป๋า / ช่องลัด / ถืออาวุธ / ใช้ของ / เงิน
	ข้อมูลเก็บใน PlayerData (Inventory = { ["1"] = {Id, Count}, ... })
	ช่อง 1-5 = Hotbar
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ItemDefs = require(ReplicatedStorage.Shared.ItemDefs)
local Remotes = require(script.Parent.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Health = require(script.Parent.Health)
local State = require(script.Parent.State)
local WeaponModels = require(script.Parent.WeaponModels)

local Inventory = {}

local SLOTS = Config.Player.InventorySlots

function Inventory.Sync(player: Player)
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	local s = State.get(player)
	player:SetAttribute("Money", data.Money)
	Remotes.Sync:FireClient(player, {
		inv = data.Inventory,
		equipped = s.equipped,
		money = data.Money,
	})
end

function Inventory.Notify(player: Player, text: string, kind: string?)
	Remotes.Notify:FireClient(player, text, kind or "info")
end

-- ======================== เงิน ========================

function Inventory.GetMoney(player: Player): number
	local data = PlayerData.Get(player)
	return data and data.Money or 0
end

function Inventory.AddMoney(player: Player, amount: number): boolean
	local data = PlayerData.Get(player)
	if not data then
		return false
	end
	if data.Money + amount < 0 then
		return false
	end
	data.Money += amount
	Inventory.Sync(player)
	return true
end

-- ======================== ไอเทม ========================

function Inventory.CountItem(player: Player, itemId: string): number
	local data = PlayerData.Get(player)
	if not data then
		return 0
	end
	local total = 0
	for _, slot in data.Inventory do
		if slot.Id == itemId then
			total += slot.Count
		end
	end
	return total
end

-- เช็คว่าใส่ได้ไหม (ไม่แก้ข้อมูล)
function Inventory.CanAdd(player: Player, itemId: string, count: number): boolean
	local data = PlayerData.Get(player)
	local def = ItemDefs[itemId]
	if not data or not def then
		return false
	end
	local space = 0
	for i = 1, SLOTS do
		local slot = data.Inventory[tostring(i)]
		if not slot then
			space += def.Stack
		elseif slot.Id == itemId then
			space += def.Stack - slot.Count
		end
		if space >= count then
			return true
		end
	end
	return space >= count
end

function Inventory.AddItem(player: Player, itemId: string, count: number): boolean
	if not Inventory.CanAdd(player, itemId, count) then
		return false
	end
	local data = PlayerData.Get(player) :: PlayerData.Data
	local def = ItemDefs[itemId]
	local left = count
	-- เติมกองเดิมก่อน
	for i = 1, SLOTS do
		local slot = data.Inventory[tostring(i)]
		if slot and slot.Id == itemId and slot.Count < def.Stack then
			local add = math.min(left, def.Stack - slot.Count)
			slot.Count += add
			left -= add
			if left <= 0 then
				break
			end
		end
	end
	-- แล้วค่อยลงช่องว่าง
	for i = 1, SLOTS do
		if left <= 0 then
			break
		end
		local key = tostring(i)
		if not data.Inventory[key] then
			local add = math.min(left, def.Stack)
			data.Inventory[key] = { Id = itemId, Count = add }
			left -= add
		end
	end
	Inventory.Sync(player)
	return true
end

local function takeFromSlot(player: Player, slotIndex: number, itemId: string): boolean
	local data = PlayerData.Get(player)
	if not data then
		return false
	end
	local key = tostring(slotIndex)
	local slot = data.Inventory[key]
	if not slot or slot.Id ~= itemId then
		return false
	end
	slot.Count -= 1
	if slot.Count <= 0 then
		data.Inventory[key] = nil
	end
	return true
end

-- ======================== ถืออาวุธ ========================

function Inventory.GetEquipped(player: Player): string?
	return State.get(player).equipped
end

function Inventory.Unequip(player: Player)
	local s = State.get(player)
	if not s.equipped then
		return
	end
	s.equipped = nil
	if player.Character then
		WeaponModels.Remove(player.Character)
		player.Character:SetAttribute("Equipped", nil)
	end
	Inventory.Sync(player)
end

function Inventory.Equip(player: Player, slotIndex: number)
	local data = PlayerData.Get(player)
	local char = player.Character
	if not data or not char or not Health.IsAlive(char) then
		return
	end
	local s = State.get(player)
	if s.busyUntil > os.clock() or s.winding then
		return
	end
	local slot = data.Inventory[tostring(slotIndex)]
	if not slot then
		Inventory.Unequip(player)
		return
	end
	local def = ItemDefs[slot.Id]
	if not def then
		return
	end
	if def.Type ~= "Weapon" then
		-- กดเลขช่องที่เป็นของใช้ = ใช้เลย
		Inventory.Use(player, slotIndex)
		return
	end
	if s.equipped == slot.Id then
		Inventory.Unequip(player)
		return
	end
	s.equipped = slot.Id
	WeaponModels.Attach(char, slot.Id)
	char:SetAttribute("Equipped", slot.Id)
	local root = char:FindFirstChild("HumanoidRootPart")
	if root then
		Health.PlaySound(root, Config.Sounds.Equip, 0.6)
	end
	Inventory.Sync(player)
end

-- ======================== ใช้ของ ========================

function Inventory.Use(player: Player, slotIndex: number)
	local data = PlayerData.Get(player)
	local char = player.Character
	if not data or not char or not Health.IsAlive(char) then
		return
	end
	local slot = data.Inventory[tostring(slotIndex)]
	if not slot then
		return
	end
	local def = ItemDefs[slot.Id]
	if not def or def.Type ~= "Consumable" then
		return
	end
	local s = State.get(player)
	local t = os.clock()
	if s.busyUntil > t or s.winding then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid") :: Humanoid
	if def.Heal and hum.Health >= hum.MaxHealth then
		Inventory.Notify(player, "เลือดเต็มแล้ว", "bad")
		return
	end
	if def.Armor and Health.GetArmor(player) >= Config.Player.MaxArmor then
		Inventory.Notify(player, "เกราะเต็มแล้ว", "bad")
		return
	end

	local itemId = slot.Id
	local useTime = def.UseTime or 1
	s.busyToken += 1
	local token = s.busyToken
	s.busyUntil = t + useTime
	State.refreshSpeed(player)
	Remotes.UseProgress:FireClient(player, useTime, "กำลังใช้ " .. def.Name)
	Remotes.Pose:FireAllClients(char, "UseItem", useTime)

	task.delay(useTime, function()
		if s.busyToken ~= token or player.Character ~= char or not Health.IsAlive(char) then
			return
		end
		s.busyUntil = 0
		State.refreshSpeed(player)
		if not takeFromSlot(player, slotIndex, itemId) then
			Inventory.Sync(player)
			return
		end
		if def.Heal then
			Health.Heal(player, def.Heal)
		end
		if def.Armor then
			Health.AddArmor(player, def.Armor)
		end
		Inventory.Notify(player, "ใช้ " .. def.Name .. " แล้ว", "good")
		Inventory.Sync(player)
	end)
end

-- ยกเลิกการใช้ของ (โดนตี / ล้ม)
function Inventory.CancelUse(player: Player)
	local s = State.get(player)
	if s.busyUntil > os.clock() then
		s.busyToken += 1
		s.busyUntil = 0
		State.refreshSpeed(player)
		Remotes.UseProgress:FireClient(player, 0)
	end
end

-- ======================== ย้ายช่อง ========================

function Inventory.Swap(player: Player, a: number, b: number)
	local data = PlayerData.Get(player)
	if not data or a == b then
		return
	end
	local ka, kb = tostring(a), tostring(b)
	local sa, sb = data.Inventory[ka], data.Inventory[kb]
	if sa and sb and sa.Id == sb.Id then
		-- รวมกอง
		local stack = ItemDefs[sa.Id].Stack
		local move = math.min(sa.Count, stack - sb.Count)
		if move > 0 then
			sb.Count += move
			sa.Count -= move
			if sa.Count <= 0 then
				data.Inventory[ka] = nil
			end
			Inventory.Sync(player)
			return
		end
	end
	data.Inventory[ka], data.Inventory[kb] = sb, sa
	Inventory.Sync(player)
end

-- ======================== Remote ========================

local function validSlot(n: any): boolean
	return type(n) == "number" and n == math.floor(n) and n >= 1 and n <= SLOTS
end

Remotes.InvAction.OnServerEvent:Connect(function(player, action, a, b)
	if action == "Equip" and validSlot(a) then
		Inventory.Equip(player, a)
	elseif action == "Unequip" then
		Inventory.Unequip(player)
	elseif action == "Use" and validSlot(a) then
		Inventory.Use(player, a)
	elseif action == "Swap" and validSlot(a) and validSlot(b) then
		Inventory.Swap(player, a, b)
	elseif action == "Request" then
		Inventory.Sync(player)
	end
end)

table.insert(Health.OnDowned, function(player)
	Inventory.CancelUse(player)
	Inventory.Unequip(player)
end)

return Inventory
