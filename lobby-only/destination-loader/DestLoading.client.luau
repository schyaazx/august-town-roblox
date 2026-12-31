--[[
	DestLoading — สคริปต์โหลด 0% -> 100% แบบเบา ๆ สำหรับใส่ใน Place ปลายทาง (ไม่มีระบบต่อสู้)
	ค้าง 0% จนกว่า game:IsLoaded() จะเป็นจริง แล้วค่อยโหลด ContentProvider + ตัวละครจนครบ 100%
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local TeleportUI = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TeleportUI") :: ModuleScript)

local function preloadBatch(assets: { Instance }, timeoutSec: number)
	if #assets == 0 then
		return
	end
	local done = false
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(assets)
		end)
		done = true
	end)
	local start = os.clock()
	while not done and os.clock() - start < timeoutSec do
		task.wait(0.05)
	end
end

TeleportUI.SetProgress(0, "กำลังรอเข้าเซิร์ฟเวอร์...")

-- ค้างไว้ที่ 0% จนกว่าตัวเกมจะเข้าเซิร์ฟเสร็จจริง
while not game:IsLoaded() do
	task.wait(0.05)
end

TeleportUI.SetProgress(20, "กำลังโหลดแผนที่และโมเดล...")

local assets: { Instance } = {}
for _, inst in Workspace:GetDescendants() do
	if inst:IsA("Decal") or inst:IsA("Texture") or inst:IsA("MeshPart") or inst:IsA("SpecialMesh") then
		table.insert(assets, inst)
	end
	if #assets >= 140 then
		break
	end
end

local batches = 5
local perBatch = math.max(1, math.ceil(#assets / batches))
for b = 1, batches do
	local first = (b - 1) * perBatch + 1
	local last = math.min(#assets, b * perBatch)
	if first <= last then
		local slice: { Instance } = {}
		for i = first, last do
			table.insert(slice, assets[i])
		end
		preloadBatch(slice, 1.0)
	else
		task.wait(0.08)
	end
	TeleportUI.SetProgress(20 + math.floor((b / batches) * 50), "กำลังโหลดทรัพยากรในแผนที่...")
end

TeleportUI.SetProgress(76, "กำลังเตรียมตัวละคร...")
local lp = Players.LocalPlayer
local startWait = os.clock()
local char = lp.Character
while (not char or not char:FindFirstChild("HumanoidRootPart")) and os.clock() - startWait < 8.0 do
	task.wait(0.1)
	char = lp.Character
end

if char then
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		TeleportUI.SetProgress(90, "กำลังจัดเตรียมพื้นที่รอบตัว...")
		pcall(function()
			Workspace:RequestStreamAroundAsync(root.Position, 3)
		end)
	end
end

TeleportUI.SetProgress(100, "เข้าสู่เมืองเรียบร้อย!")
task.wait(0.28)
TeleportUI.Hide()
