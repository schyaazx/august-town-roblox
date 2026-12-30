--[[
	TeleportUI — หน้าจอโหลดสไตล์ FiveM สำหรับตอนวาปข้าม Place / ย้ายเซิร์ฟ
	ใช้ TeleportService:SetTeleportGui เพื่อให้หน้าโหลดนี้แสดงต่อเนื่องไปจนถึงแมพปลายทาง
	รองรับโหมดจำลองใน Studio (mock preview) โดยขึ้นแถบโหลดจน 100% แล้วจางออกอัตโนมัติ
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local UI = require(ReplicatedStorage.Shared.UI)

local T = UI.Theme
local LocalPlayer = Players.LocalPlayer

local TeleportUI = {}

local activeGui: ScreenGui? = nil
local backdropRef: Frame? = nil
local titleRef: TextLabel? = nil
local targetRef: TextLabel? = nil
local subRef: TextLabel? = nil
local barFillRef: Frame? = nil
local tipRef: TextLabel? = nil
local mockToken = 0
local barTween: Tween? = nil
local arrivingHooked = false

local TIPS = {
	"💡 กด Alt เพื่อเปิด/ปิด ShiftLock สำหรับการปะทะระยะประชิด",
	"💡 ไม้เบสบอล: ยืนหันหน้าประจันกันตรง ๆ = ตีติด 100 ทันที!",
	"💡 คอมโบไม้ 3 จังหวะ + วิ่งตี + หลบแล้วเสยคาง + ย่อตีต่ำ",
	"💡 กด M หรือกดแถบชื่อเซิร์ฟมุมขวาบน เพื่อสลับเซิร์ฟหรือกลับ Lobby",
}

local function ensureGui(): ScreenGui
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	if activeGui and activeGui.Parent == playerGui then
		return activeGui
	end

	local existing = playerGui:FindFirstChild("AugustTeleportGui")
	if existing and existing:IsA("ScreenGui") then
		existing:Destroy()
	end

	local gui = UI.new("ScreenGui", {
		Name = "AugustTeleportGui",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 100,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
		Parent = playerGui,
	})

	local backdrop = UI.new("Frame", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(10, 10, 16),
		BackgroundTransparency = 0,
		Parent = gui,
	}, {
		UI.gradient(Color3.fromRGB(28, 12, 26), Color3.fromRGB(8, 8, 15), 135),
	})

	local center = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0.86, 0, 0, 260),
		BackgroundTransparency = 1,
		Parent = backdrop,
	}, {
		UI.new("UISizeConstraint", { MaxSize = Vector2.new(560, 260) }),
	})

	local brand = UI.label({
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, 56),
		Text = Config.GameName,
		TextSize = 46,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = T.Text,
		Parent = center,
	})
	local brandStroke = UI.stroke(T.Accent, 2, 0.3)
	brandStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	brandStroke.Parent = brand

	local target = UI.label({
		Position = UDim2.fromOffset(0, 68),
		Size = UDim2.new(1, 0, 0, 34),
		Text = "กำลังเดินทาง...",
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = T.Accent,
		Parent = center,
	})

	local sub = UI.label({
		Position = UDim2.fromOffset(0, 106),
		Size = UDim2.new(1, 0, 0, 26),
		Text = "กรุณารอสักครู่ กำลังเชื่อมต่อเซิร์ฟเวอร์",
		TextSize = 15,
		Font = UI.FontRegular,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = T.SubText,
		TextWrapped = true,
		Parent = center,
	})

	local barBg = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 158),
		Size = UDim2.new(1, -40, 0, 12),
		BackgroundColor3 = T.PanelLight,
		Parent = center,
	}, {
		UI.corner(6),
		UI.stroke(T.Stroke, 1, 0.2),
	})

	local barFill = UI.new("Frame", {
		Size = UDim2.fromScale(0.1, 1),
		BackgroundColor3 = T.Accent,
		Parent = barBg,
	}, {
		UI.corner(6),
		UI.gradient(T.Accent, T.Accent2, 0),
	})

	local tip = UI.label({
		Position = UDim2.fromOffset(0, 198),
		Size = UDim2.new(1, 0, 0, 44),
		Text = TIPS[1],
		TextSize = 13,
		Font = UI.FontRegular,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = T.SubText,
		TextWrapped = true,
		Parent = center,
	})

	activeGui = gui
	backdropRef = backdrop
	titleRef = brand
	targetRef = target
	subRef = sub
	barFillRef = barFill
	tipRef = tip
	return gui
end

local function fadeOutAndDisable(gui: ScreenGui, backdrop: Frame)
	if barTween then
		barTween:Cancel()
		barTween = nil
	end
	local tw = TweenService:Create(backdrop, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 1,
	})
	tw:Play()
	task.delay(0.36, function()
		if activeGui == gui and backdrop.BackgroundTransparency >= 0.99 then
			gui.Enabled = false
		end
	end)
end

function TeleportUI.Show(targetName: string, subtitle: string?, isMockPreview: boolean?)
	local gui = ensureGui()
	local backdrop = backdropRef :: Frame
	local title = titleRef :: TextLabel
	local target = targetRef :: TextLabel
	local sub = subRef :: TextLabel
	local barFill = barFillRef :: Frame
	local tip = tipRef :: TextLabel

	mockToken += 1
	local myToken = mockToken

	title.Text = Config.GameName
	target.Text = "กำลังเดินทางไป " .. targetName
	target.TextColor3 = if isMockPreview then T.Yellow else T.Accent
	sub.Text = subtitle or "กำลังเชื่อมต่อเซิร์ฟเวอร์และโหลดข้อมูลผู้เล่น..."
	tip.Text = TIPS[math.random(1, #TIPS)]

	backdrop.BackgroundTransparency = 0
	barFill.Size = UDim2.fromScale(0.08, 1)
	gui.Enabled = true

	pcall(function()
		TeleportService:SetTeleportGui(gui)
	end)

	if barTween then
		barTween:Cancel()
	end

	if isMockPreview then
		barTween = TweenService:Create(barFill, TweenInfo.new(1.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = UDim2.fromScale(1, 1),
		})
		barTween:Play()
		task.delay(1.85, function()
			if mockToken ~= myToken then
				return
			end
			sub.Text = "[โหมดจำลอง Studio] ทดสอบระบบวาปสำเร็จ — ในเกมจริงจะย้ายไป Place ปลายทางทันที"
			target.TextColor3 = T.Green
		end)
		task.delay(3.0, function()
			if mockToken ~= myToken then
				return
			end
			TeleportUI.Hide()
		end)
	else
		barTween = TweenService:Create(barFill, TweenInfo.new(8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = UDim2.fromScale(0.92, 1),
		})
		barTween:Play()
	end
end

function TeleportUI.Hide()
	mockToken += 1
	if barTween then
		barTween:Cancel()
		barTween = nil
	end
	pcall(function()
		TeleportService:SetTeleportGui(nil)
	end)
	if activeGui and backdropRef then
		fadeOutAndDisable(activeGui, backdropRef)
	end
end

-- ถ้าเพิ่งวาปมาจาก Place อื่นพร้อม custom TeleportGui ให้ค่อย ๆ จางออกเมื่อฝั่งปลายทางพร้อม
if not arrivingHooked then
	arrivingHooked = true
	pcall(function()
		TeleportService.LocalPlayerArrivingFromTeleport:Connect(function(customGui)
			if customGui and customGui:IsA("ScreenGui") then
				task.delay(0.6, function()
					if customGui.Parent then
						customGui:Destroy()
					end
				end)
			end
		end)
	end)
end

return TeleportUI
