--[[
	LoadingScreen — ตัวจัดการโหลดเข้าเมืองจริง (0% -> 100%)
	1) ค้าง 0% จนกว่า game:IsLoaded() จะเป็นจริง
	2) ซิงก์ข้อมูลกระเป๋าและแผนที่ (8% -> 25%)
	3) Preload อนิเมชัน เสียง และแผนที่ด้วย ContentProvider (25% -> 68%)
	4) รอตัวละคร + HumanoidRootPart + Stream พื้นที่รอบตัว (68% -> 94%)
	5) ครบ 100% -> เปิด HUD และแจ้ง Server (ClientLoaded) แล้วค่อยจางออก
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local TeleportUI = require(ReplicatedStorage.Shared.TeleportUI)
local ClientState = require(script.Parent.ClientState)

local LoadingScreen = {}

local function preloadBatchWithTimeout(assets: { Instance }, timeoutSec: number)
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

function LoadingScreen.Run(cityScreenGui: ScreenGui)
	cityScreenGui.Enabled = false
	TeleportUI.SetProgress(0, "กำลังรอเข้าเซิร์ฟเวอร์...")

	-- ค้างไว้ที่ 0% จนกว่าตัวเกมจะเข้าเซิร์ฟเสร็จจริง
	while not game:IsLoaded() do
		task.wait(0.05)
	end

	-- ขั้น 1: รอ Map และซิงก์ข้อมูลผู้เล่น
	TeleportUI.SetProgress(10, "กำลังเชื่อมต่อข้อมูลผู้เล่น...")
	Net.Event("InvAction"):FireServer("Request")

	local syncStart = os.clock()
	while os.clock() - syncStart < 4.0 do
		local hasMap = Workspace:FindFirstChild("Map") ~= nil
		local hasInv = next(ClientState.inv) ~= nil or ClientState.money > 0
		if hasMap and hasInv then
			break
		end
		task.wait(0.1)
	end
	TeleportUI.SetProgress(25, "กำลังโหลดแผนที่และโมเดล...")

	-- ขั้น 2: รวบรวม Animations + Map parts เพื่อ Preload เป็นชุด (ไม่ค้างนานเกิน timeout)
	local assets: { Instance } = {}
	local animRoot = ReplicatedStorage:FindFirstChild("Animations")
	if animRoot then
		for _, inst in animRoot:GetDescendants() do
			if inst:IsA("KeyframeSequence") then
				table.insert(assets, inst)
			end
		end
	end
	local mapFolder = Workspace:FindFirstChild("Map")
	if mapFolder then
		for _, inst in mapFolder:GetDescendants() do
			if inst:IsA("Decal") or inst:IsA("Texture") or inst:IsA("MeshPart") or inst:IsA("SpecialMesh") then
				table.insert(assets, inst)
			end
			if #assets >= 160 then
				break
			end
		end
	end

	local batches = 6
	local perBatch = math.max(1, math.ceil(#assets / batches))
	for b = 1, batches do
		local first = (b - 1) * perBatch + 1
		local last = math.min(#assets, b * perBatch)
		if first <= last then
			local slice: { Instance } = {}
			for i = first, last do
				table.insert(slice, assets[i])
			end
			preloadBatchWithTimeout(slice, 1.1)
		else
			task.wait(0.08)
		end
		local pct = 25 + math.floor((b / batches) * 43)
		TeleportUI.SetProgress(
			pct,
			if b < 4
				then "กำลังโหลดแผนที่และอนิเมชัน..."
				else "กำลังเตรียมทรัพยากรในเมือง..."
		)
	end

	-- ขั้น 3: รอตัวละคร + Stream พื้นที่รอบตัวผู้เล่น (รองรับจุดเกิดล่าสุด เช่น โรงพยาบาล)
	TeleportUI.SetProgress(72, "กำลังเตรียมตัวละคร...")
	local lp = Players.LocalPlayer
	local charStart = os.clock()
	local char = lp.Character
	while
		(not char or not char:FindFirstChild("HumanoidRootPart") or not char:FindFirstChildOfClass("Humanoid"))
		and os.clock() - charStart < 8.0
	do
		task.wait(0.1)
		char = lp.Character
	end

	if char then
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			TeleportUI.SetProgress(
				88,
				"กำลังจัดเตรียมพื้นที่รอบตัว..."
			)
			pcall(function()
				Workspace:RequestStreamAroundAsync(root.Position, 3)
			end)
		end
	end

	TeleportUI.SetProgress(95, "กำลังเปิดหน้าจอเข้าสู่เมือง...")
	task.wait(0.22)
	TeleportUI.SetProgress(100, "เข้าสู่เมืองเรียบร้อย!")
	task.wait(0.25)

	cityScreenGui.Enabled = true
	Net.Event("ClientLoaded"):FireServer()
	TeleportUI.Hide()
end

return LoadingScreen
