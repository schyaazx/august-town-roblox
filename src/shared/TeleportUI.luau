--[[
	TeleportUI — หน้าโหลดเข้าเกมและวาปข้าม Place (ดีไซน์ตามภาพ 3)
	- โทนเข้ม spotlight + วงแหวน cyan + ดาว 4 แฉก + โลโก้ AUGUST / R O L E P L A Y
	- แถบโหลดล่างจอ: สถานะภาษาไทยด้านซ้าย, เปอร์เซ็นต์ 0%..100% ด้านขวา
	- ค้าง 0% ระหว่างวาปและจนกว่า game:IsLoaded() จะเป็นจริง แล้วค่อยเดินหน้าจนครบ 100%
]]

local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")

local TeleportUI = {}

local activeGui: ScreenGui? = nil
local backdropRef: Frame? = nil
local statusRef: TextLabel? = nil
local percentRef: TextLabel? = nil
local barFillRef: Frame? = nil
local ringPulseRef: Frame? = nil
local targetChipRef: TextLabel? = nil
local mockToken = 0
local barTween: Tween? = nil
local pulseStarted = false
local arrivingHooked = false

local BG_DARK = Color3.fromRGB(3, 6, 13)
local CYAN = Color3.fromRGB(145, 220, 255)
local CYAN_BRIGHT = Color3.fromRGB(220, 246, 255)
local CYAN_DEEP = Color3.fromRGB(48, 128, 198)
local TRACK = Color3.fromRGB(12, 22, 36)

local function ensureGui(): ScreenGui
	local lp = Players.LocalPlayer
	local playerGui = lp:WaitForChild("PlayerGui") :: PlayerGui
	if activeGui and activeGui.Parent == playerGui then
		return activeGui
	end

	local existing = playerGui:FindFirstChild("AugustTeleportGui")
	if existing and existing:IsA("ScreenGui") then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "AugustTeleportGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 1000
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = BG_DARK
	backdrop.BorderSizePixel = 0
	backdrop.Parent = gui

	local bgGrad = Instance.new("UIGradient")
	bgGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(4, 10, 22)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(7, 22, 42)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(3, 6, 13)),
	})
	bgGrad.Rotation = 90
	bgGrad.Parent = backdrop

	-- แสง Spotlight เฉียงซ้าย-ขวาแบบในภาพ 3
	local beamSpecs = {
		{ x = 0.28, rot = 18, w = 260, tr = 0.91 },
		{ x = 0.72, rot = -18, w = 260, tr = 0.91 },
		{ x = 0.5, rot = 0, w = 420, tr = 0.89 },
	}
	for i, sp in beamSpecs do
		local beam = Instance.new("Frame")
		beam.Name = "Beam" .. i
		beam.AnchorPoint = Vector2.new(0.5, 0.5)
		beam.Position = UDim2.fromScale(sp.x, 0.45)
		beam.Size = UDim2.new(0, sp.w, 1.5, 0)
		beam.Rotation = sp.rot
		beam.BackgroundColor3 = Color3.fromRGB(95, 185, 255)
		beam.BackgroundTransparency = sp.tr
		beam.BorderSizePixel = 0
		beam.Parent = backdrop

		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Parent = beam
	end

	-- จุดดาวละอองบาง ๆ
	local starCoords = {
		{ 0.14, 0.22, 3 },
		{ 0.22, 0.68, 2 },
		{ 0.34, 0.16, 2 },
		{ 0.41, 0.74, 3 },
		{ 0.58, 0.12, 3 },
		{ 0.66, 0.28, 2 },
		{ 0.77, 0.62, 3 },
		{ 0.86, 0.24, 2 },
		{ 0.91, 0.75, 2 },
		{ 0.11, 0.54, 2 },
		{ 0.72, 0.18, 2 },
		{ 0.48, 0.20, 2 },
	}
	for idx, sc in starCoords do
		local dot = Instance.new("Frame")
		dot.Name = "Star" .. idx
		dot.Position = UDim2.fromScale(sc[1], sc[2])
		dot.Size = UDim2.fromOffset(sc[3], sc[3])
		dot.BackgroundColor3 = CYAN_BRIGHT
		dot.BackgroundTransparency = 0.55
		dot.BorderSizePixel = 0
		dot.Parent = backdrop
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = dot
	end

	-- โลโก้กลางจอ (วงแหวนซ้อน + ดาว 4 แฉก + AUGUST / ROLEPLAY)
	local center = Instance.new("Frame")
	center.AnchorPoint = Vector2.new(0.5, 0.5)
	center.Position = UDim2.fromScale(0.5, 0.46)
	center.Size = UDim2.fromOffset(480, 210)
	center.BackgroundTransparency = 1
	center.Parent = backdrop

	local emblemWrap = Instance.new("Frame")
	emblemWrap.AnchorPoint = Vector2.new(0.5, 0)
	emblemWrap.Position = UDim2.fromScale(0.5, 0)
	emblemWrap.Size = UDim2.fromOffset(82, 82)
	emblemWrap.BackgroundTransparency = 1
	emblemWrap.Parent = center

	local outerRing = Instance.new("Frame")
	outerRing.AnchorPoint = Vector2.new(0.5, 0.5)
	outerRing.Position = UDim2.fromScale(0.5, 0.5)
	outerRing.Size = UDim2.fromOffset(80, 80)
	outerRing.BackgroundColor3 = Color3.fromRGB(28, 70, 112)
	outerRing.BackgroundTransparency = 0.72
	outerRing.BorderSizePixel = 0
	outerRing.Parent = emblemWrap
	local outerCorner = Instance.new("UICorner")
	outerCorner.CornerRadius = UDim.new(1, 0)
	outerCorner.Parent = outerRing
	local outerStroke = Instance.new("UIStroke")
	outerStroke.Color = CYAN
	outerStroke.Thickness = 1.6
	outerStroke.Transparency = 0.45
	outerStroke.Parent = outerRing

	local innerRing = Instance.new("Frame")
	innerRing.AnchorPoint = Vector2.new(0.5, 0.5)
	innerRing.Position = UDim2.fromScale(0.5, 0.5)
	innerRing.Size = UDim2.fromOffset(60, 60)
	innerRing.BackgroundColor3 = Color3.fromRGB(16, 48, 82)
	innerRing.BackgroundTransparency = 0.35
	innerRing.BorderSizePixel = 0
	innerRing.Parent = emblemWrap
	local innerCorner = Instance.new("UICorner")
	innerCorner.CornerRadius = UDim.new(1, 0)
	innerCorner.Parent = innerRing
	local innerStroke = Instance.new("UIStroke")
	innerStroke.Color = CYAN_BRIGHT
	innerStroke.Thickness = 2
	innerStroke.Transparency = 0.15
	innerStroke.Parent = innerRing

	local starIcon = Instance.new("TextLabel")
	starIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	starIcon.Position = UDim2.fromScale(0.5, 0.5)
	starIcon.Size = UDim2.fromOffset(50, 50)
	starIcon.BackgroundTransparency = 1
	starIcon.Font = Enum.Font.GothamBlack
	starIcon.Text = "✦"
	starIcon.TextSize = 36
	starIcon.TextColor3 = CYAN_BRIGHT
	starIcon.Parent = emblemWrap

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(0, 92)
	title.Size = UDim2.new(1, 0, 0, 56)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.Text = "AUGUST"
	title.TextSize = 54
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Parent = center

	local titleGrad = Instance.new("UIGradient")
	titleGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.65, Color3.fromRGB(215, 242, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(142, 215, 255)),
	})
	titleGrad.Rotation = 90
	titleGrad.Parent = title

	-- เส้นขีดซ้าย/ขวา + R O L E P L A Y
	local subRow = Instance.new("Frame")
	subRow.AnchorPoint = Vector2.new(0.5, 0)
	subRow.Position = UDim2.new(0.5, 0, 0, 152)
	subRow.Size = UDim2.fromOffset(320, 22)
	subRow.BackgroundTransparency = 1
	subRow.Parent = center

	local lineL = Instance.new("Frame")
	lineL.AnchorPoint = Vector2.new(0, 0.5)
	lineL.Position = UDim2.fromScale(0, 0.5)
	lineL.Size = UDim2.fromOffset(72, 1)
	lineL.BackgroundColor3 = CYAN
	lineL.BackgroundTransparency = 0.55
	lineL.BorderSizePixel = 0
	lineL.Parent = subRow

	local lineR = Instance.new("Frame")
	lineR.AnchorPoint = Vector2.new(1, 0.5)
	lineR.Position = UDim2.fromScale(1, 0.5)
	lineR.Size = UDim2.fromOffset(72, 1)
	lineR.BackgroundColor3 = CYAN
	lineR.BackgroundTransparency = 0.55
	lineR.BorderSizePixel = 0
	lineR.Parent = subRow

	local subLabel = Instance.new("TextLabel")
	subLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	subLabel.Position = UDim2.fromScale(0.5, 0.5)
	subLabel.Size = UDim2.fromOffset(170, 22)
	subLabel.BackgroundTransparency = 1
	subLabel.Font = Enum.Font.GothamMedium
	subLabel.Text = "R O L E P L A Y"
	subLabel.TextSize = 14
	subLabel.TextColor3 = Color3.fromRGB(205, 232, 250)
	subLabel.Parent = subRow

	local underline = Instance.new("Frame")
	underline.AnchorPoint = Vector2.new(0.5, 0)
	underline.Position = UDim2.new(0.5, 0, 0, 180)
	underline.Size = UDim2.fromOffset(160, 2)
	underline.BackgroundColor3 = CYAN_BRIGHT
	underline.BorderSizePixel = 0
	underline.Parent = center
	local uGrad = Instance.new("UIGradient")
	uGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0),
		NumberSequenceKeypoint.new(0.75, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	uGrad.Parent = underline

	local targetChip = Instance.new("TextLabel")
	targetChip.AnchorPoint = Vector2.new(0.5, 0)
	targetChip.Position = UDim2.new(0.5, 0, 0, 190)
	targetChip.Size = UDim2.fromOffset(320, 20)
	targetChip.BackgroundTransparency = 1
	targetChip.Font = Enum.Font.Gotham
	targetChip.Text = ""
	targetChip.TextSize = 12
	targetChip.TextColor3 = Color3.fromRGB(145, 185, 220)
	targetChip.Parent = center

	-- Footer ล่างจอ (สถานะซ้าย / % ขวา / แถบโหลดเต็มจอ)
	local footer = Instance.new("Frame")
	footer.AnchorPoint = Vector2.new(0.5, 1)
	footer.Position = UDim2.new(0.5, 0, 1, -22)
	footer.Size = UDim2.new(1, -64, 0, 56)
	footer.BackgroundTransparency = 1
	footer.Parent = backdrop

	local statusLbl = Instance.new("TextLabel")
	statusLbl.Position = UDim2.fromOffset(0, 14)
	statusLbl.Size = UDim2.new(0.7, 0, 0, 26)
	statusLbl.BackgroundTransparency = 1
	statusLbl.Font = Enum.Font.GothamBold
	statusLbl.Text = "กำลังรอเข้าเซิร์ฟเวอร์..."
	statusLbl.TextSize = 17
	statusLbl.TextXAlignment = Enum.TextXAlignment.Left
	statusLbl.TextColor3 = Color3.fromRGB(235, 245, 255)
	statusLbl.Parent = footer

	local pctHolder = Instance.new("Frame")
	pctHolder.AnchorPoint = Vector2.new(1, 0)
	pctHolder.Position = UDim2.new(1, 0, 0, 4)
	pctHolder.Size = UDim2.fromOffset(120, 36)
	pctHolder.BackgroundTransparency = 1
	pctHolder.Parent = footer

	local pctSign = Instance.new("TextLabel")
	pctSign.AnchorPoint = Vector2.new(1, 1)
	pctSign.Position = UDim2.new(1, 0, 1, -3)
	pctSign.Size = UDim2.fromOffset(22, 22)
	pctSign.BackgroundTransparency = 1
	pctSign.Font = Enum.Font.GothamBold
	pctSign.Text = "%"
	pctSign.TextSize = 17
	pctSign.TextXAlignment = Enum.TextXAlignment.Left
	pctSign.TextColor3 = CYAN
	pctSign.Parent = pctHolder

	local pctNum = Instance.new("TextLabel")
	pctNum.AnchorPoint = Vector2.new(1, 1)
	pctNum.Position = UDim2.new(1, -20, 1, 0)
	pctNum.Size = UDim2.fromOffset(96, 36)
	pctNum.BackgroundTransparency = 1
	pctNum.Font = Enum.Font.GothamBlack
	pctNum.Text = "0"
	pctNum.TextSize = 34
	pctNum.TextXAlignment = Enum.TextXAlignment.Right
	pctNum.TextColor3 = CYAN_BRIGHT
	pctNum.Parent = pctHolder

	local barTrack = Instance.new("Frame")
	barTrack.AnchorPoint = Vector2.new(0, 1)
	barTrack.Position = UDim2.fromScale(0, 1)
	barTrack.Size = UDim2.new(1, 0, 0, 7)
	barTrack.BackgroundColor3 = TRACK
	barTrack.BorderSizePixel = 0
	barTrack.Parent = footer
	local tCorner = Instance.new("UICorner")
	tCorner.CornerRadius = UDim.new(1, 0)
	tCorner.Parent = barTrack

	local barFill = Instance.new("Frame")
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = Color3.new(1, 1, 1)
	barFill.BorderSizePixel = 0
	barFill.Parent = barTrack
	local fCorner = Instance.new("UICorner")
	fCorner.CornerRadius = UDim.new(1, 0)
	fCorner.Parent = barFill
	local fGrad = Instance.new("UIGradient")
	fGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, CYAN_DEEP),
		ColorSequenceKeypoint.new(0.75, CYAN),
		ColorSequenceKeypoint.new(1, CYAN_BRIGHT),
	})
	fGrad.Parent = barFill

	gui.Parent = playerGui
	activeGui = gui
	backdropRef = backdrop
	statusRef = statusLbl
	percentRef = pctNum
	barFillRef = barFill
	ringPulseRef = outerRing
	targetChipRef = targetChip

	if not pulseStarted then
		pulseStarted = true
		task.spawn(function()
			while true do
				if activeGui and activeGui.Enabled and ringPulseRef then
					local tw1 = TweenService:Create(
						ringPulseRef,
						TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
						{
							Size = UDim2.fromOffset(92, 92),
						}
					)
					tw1:Play()
					task.wait(1.1)
					if activeGui and activeGui.Enabled and ringPulseRef then
						local tw2 = TweenService:Create(
							ringPulseRef,
							TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
							{
								Size = UDim2.fromOffset(80, 80),
							}
						)
						tw2:Play()
					end
					task.wait(1.1)
				else
					task.wait(0.4)
				end
			end
		end)
	end

	return gui
end

function TeleportUI.SetProgress(percent: number, statusText: string?, subtitle: string?)
	local gui = ensureGui()
	local pct = math.clamp(math.floor(percent + 0.5), 0, 100)
	if backdropRef then
		backdropRef.BackgroundTransparency = 0
		for _, child in backdropRef:GetDescendants() do
			if child:IsA("TextLabel") and child.Name ~= "" then
				child.TextTransparency = 0
			end
		end
	end
	if statusText and statusRef then
		statusRef.Text = statusText
	end
	if subtitle ~= nil and targetChipRef then
		targetChipRef.Text = subtitle
	end
	if percentRef then
		percentRef.Text = tostring(pct)
	end
	if barFillRef then
		if barTween then
			barTween:Cancel()
		end
		barTween =
			TweenService:Create(barFillRef, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = UDim2.fromScale(pct / 100, 1),
			})
		barTween:Play()
	end
	gui.Enabled = true
end

function TeleportUI.Show(targetName: string, subtitle: string?, isMockPreview: boolean?)
	local gui = ensureGui()
	mockToken += 1
	local myToken = mockToken

	-- เริ่มค้างที่ 0% เสมอจนกว่าฝั่งปลายทางจะเข้าเกมเสร็จ (game:IsLoaded)
	TeleportUI.SetProgress(0, "กำลังเข้าสู่ " .. targetName .. " ...", subtitle or "")

	pcall(function()
		TeleportService:SetTeleportGui(gui)
	end)

	if isMockPreview then
		task.spawn(function()
			task.wait(0.75)
			if mockToken ~= myToken then
				return
			end
			TeleportUI.SetProgress(
				24,
				"กำลังตรวจสอบข้อมูลผู้เล่น...",
				subtitle or "[โหมดจำลอง Studio]"
			)
			task.wait(0.55)
			if mockToken ~= myToken then
				return
			end
			TeleportUI.SetProgress(
				58,
				"กำลังโหลดแผนที่และอนิเมชัน...",
				subtitle or "[โหมดจำลอง Studio]"
			)
			task.wait(0.55)
			if mockToken ~= myToken then
				return
			end
			TeleportUI.SetProgress(
				82,
				"กำลังเตรียมตัวละคร...",
				subtitle or "[โหมดจำลอง Studio]"
			)
			task.wait(0.5)
			if mockToken ~= myToken then
				return
			end
			TeleportUI.SetProgress(
				100,
				"พร้อมเข้าสู่เมือง! [ทดสอบ Studio]",
				subtitle or ""
			)
			task.wait(0.55)
			if mockToken ~= myToken then
				return
			end
			TeleportUI.Hide()
		end)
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
		local gui = activeGui
		local backdrop = backdropRef
		local tw = TweenService:Create(backdrop, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		})
		for _, d in backdrop:GetDescendants() do
			if d:IsA("TextLabel") then
				TweenService:Create(d, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
			elseif d:IsA("Frame") and d.BackgroundTransparency < 1 then
				TweenService:Create(d, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
			elseif d:IsA("UIStroke") then
				TweenService:Create(d, TweenInfo.new(0.35), { Transparency = 1 }):Play()
			end
		end
		tw:Play()
		task.delay(0.46, function()
			if activeGui == gui then
				gui.Enabled = false
				gui:Destroy()
				activeGui = nil
				backdropRef = nil
				statusRef = nil
				percentRef = nil
				barFillRef = nil
				ringPulseRef = nil
				targetChipRef = nil
			end
		end)
	end
end

if not arrivingHooked then
	arrivingHooked = true
	pcall(function()
		TeleportService.LocalPlayerArrivingFromTeleport:Connect(function(customGui)
			if customGui and customGui:IsA("ScreenGui") and customGui ~= activeGui then
				customGui:Destroy()
			end
		end)
	end)
end

return TeleportUI
