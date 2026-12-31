--[[
	BootLoading — ทำงานทันทีใน ReplicatedFirst ก่อนแมพโหลดเสร็จ
	- ลบหน้าโหลดเริ่มต้นของ Roblox
	- ขึ้นหน้ามืดค้างที่ 0% ทันทีเพื่อไม่ให้เห็นฉากว่าง/แมพยังไม่โหลด
	- พอ ReplicatedStorage.Shared.TeleportUI มาถึง จะส่งต่อให้หน้าโหลด AUGUST ROLEPLAY ทำงานต่อที่ 0% -> 100%
]]

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

local lp = Players.LocalPlayer or Players.PlayerAdded:Wait()
local playerGui = lp:WaitForChild("PlayerGui")

-- สร้างหน้ากากสีดำชั่วคราวกันจอกระพริบก่อน TeleportUI โหลดเสร็จ
local cover = Instance.new("ScreenGui")
cover.Name = "AugustBootCover"
cover.IgnoreGuiInset = true
cover.ResetOnSpawn = false
cover.DisplayOrder = 999
cover.Parent = playerGui

local bg = Instance.new("Frame")
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundColor3 = Color3.fromRGB(3, 6, 13)
bg.BorderSizePixel = 0
bg.Parent = cover

local lbl = Instance.new("TextLabel")
lbl.AnchorPoint = Vector2.new(0, 1)
lbl.Position = UDim2.new(0, 32, 1, -36)
lbl.Size = UDim2.fromOffset(320, 26)
lbl.BackgroundTransparency = 1
lbl.Font = Enum.Font.GothamBold
lbl.Text = "กำลังรอเข้าเซิร์ฟเวอร์..."
lbl.TextSize = 17
lbl.TextXAlignment = Enum.TextXAlignment.Left
lbl.TextColor3 = Color3.fromRGB(220, 240, 255)
lbl.Parent = bg

local pct = Instance.new("TextLabel")
pct.AnchorPoint = Vector2.new(1, 1)
pct.Position = UDim2.new(1, -32, 1, -34)
pct.Size = UDim2.fromOffset(100, 34)
pct.BackgroundTransparency = 1
pct.Font = Enum.Font.GothamBlack
pct.Text = "0%"
pct.TextSize = 30
pct.TextXAlignment = Enum.TextXAlignment.Right
pct.TextColor3 = Color3.fromRGB(200, 240, 255)
pct.Parent = bg

task.spawn(function()
	local shared = ReplicatedStorage:WaitForChild("Shared", 15)
	local mod = shared and shared:WaitForChild("TeleportUI", 15)
	if mod and mod:IsA("ModuleScript") then
		local ok, TeleportUI = pcall(require, mod)
		if ok and TeleportUI then
			TeleportUI.SetProgress(0, "กำลังรอเข้าเซิร์ฟเวอร์...")
		end
	end
	if cover.Parent then
		cover:Destroy()
	end
end)
