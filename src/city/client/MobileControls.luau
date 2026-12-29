--[[
	MobileControls — ปุ่มกดบนหน้าจอสำหรับผู้เล่นมือถือ / แท็บเล็ต
	แสดงอัตโนมัติเมื่ออุปกรณ์มี TouchEnabled
	วางเหนือปุ่มกระโดดของ Roblox ไม่ทับคันโยกเดินและปุ่มกระโดด
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local UI = require(ReplicatedStorage.Shared.UI)
local ClientState = require(script.Parent.ClientState)
local CombatController = require(script.Parent.CombatController)

local T = UI.Theme
local LocalPlayer = Players.LocalPlayer

local MobileControls = {}

local function makeCircleBtn(
	parent: Instance,
	pos: UDim2,
	sizePx: number,
	text: string,
	bgColor: Color3,
	strokeColor: Color3
): (TextButton, UIStroke)
	local btn = UI.new("TextButton", {
		AnchorPoint = Vector2.new(1, 1),
		Position = pos,
		Size = UDim2.fromOffset(sizePx, sizePx),
		BackgroundColor3 = bgColor,
		BackgroundTransparency = 0.18,
		Font = UI.Font,
		Text = text,
		TextColor3 = T.Text,
		TextSize = if sizePx >= 72 then 16 else 13,
		AutoButtonColor = true,
		Parent = parent,
	}, {
		UI.corner(math.floor(sizePx / 2)),
	})
	local st = UI.stroke(strokeColor, 2, 0.15)
	st.Parent = btn
	return btn, st
end

function MobileControls.Init(screen: ScreenGui)
	if not UserInputService.TouchEnabled then
		return
	end

	local holder = UI.new("Frame", {
		Name = "MobileControls",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -18, 1, -128),
		Size = UDim2.fromOffset(210, 190),
		BackgroundTransparency = 1,
		Parent = screen,
	})

	-- ปุ่มหลัก: ตี / แทง
	local attackBtn = makeCircleBtn(
		holder,
		UDim2.new(1, 0, 1, 0),
		78,
		"⚔️\nตี",
		T.Accent,
		Color3.fromRGB(255, 160, 180)
	)
	attackBtn.Activated:Connect(function()
		CombatController.Attack()
	end)

	-- ปุ่มหลบ (ซ้ายของปุ่มตี)
	local dodgeBtn = makeCircleBtn(
		holder,
		UDim2.new(1, -90, 1, -6),
		60,
		"💨\nหลบ",
		T.Panel,
		T.Blue
	)
	dodgeBtn.Activated:Connect(function()
		CombatController.Dodge()
	end)

	-- ปุ่มล็อคเป้า (เหนือปุ่มตี)
	local lockBtn, lockStroke = makeCircleBtn(
		holder,
		UDim2.new(1, -6, 1, -90),
		60,
		"🎯\nล็อค",
		T.Panel,
		T.Stroke
	)
	lockBtn.Activated:Connect(function()
		CombatController.ToggleLock()
	end)

	-- ปุ่มรำ FiveM (เฉียงซ้ายบน)
	local ramBtn, ramStroke = makeCircleBtn(
		holder,
		UDim2.new(1, -82, 1, -80),
		56,
		"🕺\nรำ",
		T.Panel,
		T.Stroke
	)
	ramBtn.Activated:Connect(function()
		CombatController.ToggleRam()
	end)

	RunService.RenderStepped:Connect(function()
		holder.Visible = not ClientState.downed and ClientState.openPanel == nil

		local locked = ClientState.locked ~= nil
		lockBtn.BackgroundColor3 = if locked then T.Accent else T.Panel
		lockStroke.Color = if locked then Color3.new(1, 1, 1) else T.Stroke

		local char = LocalPlayer.Character
		local ramOn = char ~= nil and char:GetAttribute("Ram") == true
		ramBtn.BackgroundColor3 = if ramOn then T.Accent2 else T.Panel
		ramStroke.Color = if ramOn then Color3.new(1, 1, 1) else T.Stroke
	end)
end

return MobileControls
