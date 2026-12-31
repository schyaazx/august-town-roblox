--[[
	CityClient — จุดเริ่มฝั่ง Client ของเซิร์ฟเมือง
	- ปิด Backpack มาตรฐานของ Roblox และปิดปุ่ม Reset Character (กันกดฆ่าตัวตายหนี RP)
	- เชื่อมข้อมูล Sync / Downed เข้า ClientState
	- เริ่มระบบ ShiftLock (ปุ่ม Alt), Effects, CombatController, HUD, InventoryUI, ShopUI, AdminUI, MobileControls
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Net = require(ReplicatedStorage.Shared.Net)
local UI = require(ReplicatedStorage.Shared.UI)

local Client = script.Parent
local ClientState = require(Client.ClientState)
local ShiftLock = require(Client.ShiftLock)
local Poses = require(Client.Poses)
local Effects = require(Client.Effects)
local CombatController = require(Client.CombatController)
local HUD = require(Client.HUD)
local InventoryUI = require(Client.InventoryUI)
local ShopUI = require(Client.ShopUI)
local AdminUI = require(Client.AdminUI)
local ServerBrowserUI = require(Client.ServerBrowserUI)
local MobileControls = require(Client.MobileControls)
local LoadingScreen = require(Client.LoadingScreen)

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- ปิด CoreGui ที่ไม่ใช้ + ปิดปุ่ม Reset ตัวละคร
task.spawn(function()
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	end)
	for _ = 1, 15 do
		local ok = pcall(function()
			StarterGui:SetCore("ResetButtonCallback", false)
		end)
		if ok then
			break
		end
		task.wait(0.5)
	end
end)

-- ScreenGui หลักของเมือง (ซ่อนไว้จนหน้าโหลด 0%->100% เสร็จ)
local screen = UI.new("ScreenGui", {
	Name = "CityGui",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Enabled = false,
	Parent = PlayerGui,
})

-- รับข้อมูลกระเป๋า / เงิน / อาวุธที่ถือ จาก Server
Net.Event("Sync").OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then
		return
	end
	ClientState.inv = if type(payload.inv) == "table" then payload.inv else {}
	ClientState.equipped = payload.equipped
	ClientState.money = if type(payload.money) == "number" then payload.money else 0
	ClientState.Fire("inv")
end)

-- รับสถานะล้ม / ชุบ (อนุญาตให้แอดมินยังเปิดหน้า Admin Panel ได้แม้ตัวเองสลบอยู่)
Net.Event("Downed").OnClientEvent:Connect(function(isDowned: boolean, bleedEnd: number?)
	ClientState.downed = (isDowned == true)
	ClientState.bleedEnd = bleedEnd or 0
	if ClientState.downed and ClientState.openPanel ~= "admin" then
		ClientState.SetPanel(nil)
	end
	ClientState.Fire("downed")
end)

ShiftLock.Init(screen)
Poses.Init()
Effects.Init(screen)
CombatController.Init()
HUD.Init(screen)
InventoryUI.Init(screen)
ShopUI.Init(screen)
AdminUI.Init(screen)
ServerBrowserUI.Init(screen)
MobileControls.Init(screen)

-- ขอข้อมูลรอบแรก + เริ่มหน้าโหลด 0% -> 100%
Net.Event("InvAction"):FireServer("Request")
task.spawn(LoadingScreen.Run, screen)
