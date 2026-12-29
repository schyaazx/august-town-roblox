--[[
	Shop — ร้านค้า
	วาง Part ในแมพแล้วใส่ Tag "Shop" (หรือชื่อ "ShopPoint") → ระบบใส่ปุ่ม "เปิดร้าน" ให้อัตโนมัติ
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ItemDefs = require(ReplicatedStorage.Shared.ItemDefs)
local Remotes = require(script.Parent.Remotes)
local Health = require(script.Parent.Health)
local Inventory = require(script.Parent.Inventory)

local Shop = {}

local SHOP_RANGE = 14
local shopParts: { BasePart } = {}

local function shopItems()
	local items = {}
	for id, def in ItemDefs do
		if def.Price and def.Price > 0 then
			table.insert(items, { Id = id, Price = def.Price })
		end
	end
	table.sort(items, function(a, b)
		return a.Price < b.Price
	end)
	return items
end

local function register(part: Instance)
	if not part:IsA("BasePart") or part:FindFirstChild("ShopPrompt") then
		return
	end
	table.insert(shopParts, part)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = "เปิดร้าน"
	prompt.ObjectText = part:GetAttribute("ShopName") or "ร้านค้า"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		if Health.IsAlive(player.Character) then
			Remotes.OpenShop:FireClient(player, shopItems())
		end
	end)
end

local function nearShop(player: Player): boolean
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	for _, part in shopParts do
		if part.Parent and (part.Position - root.Position).Magnitude <= SHOP_RANGE then
			return true
		end
	end
	return false
end

Remotes.Buy.OnServerInvoke = function(player, itemId, count)
	if type(itemId) ~= "string" or type(count) ~= "number" then
		return false, "ข้อมูลไม่ถูกต้อง"
	end
	count = math.clamp(math.floor(count), 1, 10)
	local def = ItemDefs[itemId]
	if not def or not def.Price then
		return false, "ไม่มีสินค้านี้"
	end
	if not Health.IsAlive(player.Character) then
		return false, "ตอนนี้ซื้อไม่ได้"
	end
	if not nearShop(player) then
		return false, "อยู่ไกลร้านเกินไป"
	end
	local total = def.Price * count
	if Inventory.GetMoney(player) < total then
		return false, "เงินไม่พอ"
	end
	if not Inventory.CanAdd(player, itemId, count) then
		return false, "กระเป๋าเต็ม"
	end
	Inventory.AddMoney(player, -total)
	Inventory.AddItem(player, itemId, count)
	return true, "ซื้อ " .. def.Name .. " x" .. count .. " แล้ว"
end

function Shop.Init()
	for _, part in CollectionService:GetTagged("Shop") do
		register(part)
	end
	CollectionService:GetInstanceAddedSignal("Shop"):Connect(register)
	for _, inst in Workspace:GetDescendants() do
		if inst.Name == "ShopPoint" then
			register(inst)
		end
	end
end

return Shop
