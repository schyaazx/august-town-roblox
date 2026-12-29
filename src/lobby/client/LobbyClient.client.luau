--[[
	LobbyClient — หน้าเลือกเซิร์ฟ
	แสดง: รายชื่อเซิร์ฟ, จำนวนคน x/Max, จำนวนคิว, ปุ่มเข้า/เข้าคิว/ออกคิว, สถานะคิวของเรา
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local UI = require(ReplicatedStorage.Shared.UI)

local T = UI.Theme
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local JoinRemote = Net.Event("LobbyJoin")
local LeaveRemote = Net.Event("LobbyLeave")
local StateRemote = Net.Event("LobbyState")
local NoticeRemote = Net.Event("LobbyNotice")

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
end)

-- กล้องหมุนช้าๆ เป็นฉากหลัง
local camera = workspace.CurrentCamera
local camAngle = 0
RunService.RenderStepped:Connect(function(dt)
	camera.CameraType = Enum.CameraType.Scriptable
	camAngle += dt * 0.05
	local pos = Vector3.new(math.cos(camAngle) * 80, 45, math.sin(camAngle) * 80)
	camera.CFrame = CFrame.lookAt(pos, Vector3.new(0, 5, 0))
end)

-- =========================================================
-- สร้าง GUI
-- =========================================================

local gui = UI.new("ScreenGui", {
	Name = "LobbyGui",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = playerGui,
})

local backdrop = UI.new("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = T.Bg,
	BackgroundTransparency = 0.25,
	Parent = gui,
}, {
	UI.gradient(Color3.fromRGB(30, 10, 25), Color3.fromRGB(8, 8, 18), 90),
})

local header = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 40),
	Size = UDim2.new(0, 700, 0, 110),
	BackgroundTransparency = 1,
	Parent = backdrop,
})

UI.label({
	Size = UDim2.new(1, 0, 0, 64),
	Text = Config.GameName,
	TextSize = 56,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextColor3 = T.Text,
	Parent = header,
}, nil)
local titleStroke = UI.stroke(T.Accent, 2, 0.3)
titleStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
titleStroke.Parent = header:FindFirstChildOfClass("TextLabel")

UI.label({
	Position = UDim2.new(0, 0, 0, 68),
	Size = UDim2.new(1, 0, 0, 24),
	Text = "เลือกเซิร์ฟเวอร์ที่ต้องการเข้า",
	TextSize = 18,
	Font = UI.FontRegular,
	TextColor3 = T.SubText,
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = header,
})

local mockBadge = UI.label({
	Position = UDim2.new(0, 0, 0, 92),
	Size = UDim2.new(1, 0, 0, 18),
	Text = "โหมดทดสอบ Studio — ข้อมูลจำลอง (Teleport ใช้ได้เฉพาะในเกมจริง)",
	TextSize = 13,
	TextColor3 = T.Yellow,
	TextXAlignment = Enum.TextXAlignment.Center,
	Visible = false,
	Parent = header,
})

local list = UI.new("ScrollingFrame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 170),
	Size = UDim2.new(0, 720, 1, -320),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	Parent = backdrop,
}, {
	UI.new("UIListLayout", {
		Padding = UDim.new(0, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}),
	UI.new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }),
})

local sizeConstraint = UI.new("UISizeConstraint", { MaxSize = Vector2.new(720, math.huge) })
sizeConstraint.Parent = list
list.Size = UDim2.new(0.94, 0, 1, -320)

-- แถบคิวด้านล่าง
local queueBar = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -40),
	Size = UDim2.new(0.94, 0, 0, 90),
	BackgroundColor3 = T.Panel,
	Visible = false,
	Parent = backdrop,
}, {
	UI.corner(14),
	UI.stroke(T.Accent, 1.5, 0.2),
	UI.new("UISizeConstraint", { MaxSize = Vector2.new(720, 90) }),
})

local queueTitle = UI.label({
	Position = UDim2.new(0, 70, 0, 14),
	Size = UDim2.new(1, -240, 0, 28),
	Text = "",
	TextSize = 22,
	Parent = queueBar,
})
local queueSub = UI.label({
	Position = UDim2.new(0, 70, 0, 48),
	Size = UDim2.new(1, -240, 0, 22),
	Text = "",
	TextSize = 15,
	Font = UI.FontRegular,
	TextColor3 = T.SubText,
	Parent = queueBar,
})
local spinner = UI.label({
	Position = UDim2.new(0, 18, 0.5, -20),
	Size = UDim2.new(0, 40, 0, 40),
	Text = "◐",
	TextSize = 34,
	TextColor3 = T.Accent,
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = queueBar,
})
local leaveBtn = UI.button({
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -18, 0.5, 0),
	Size = UDim2.new(0, 140, 0, 46),
	Text = "ออกจากคิว",
	BackgroundColor3 = T.PanelLight,
	Parent = queueBar,
})
leaveBtn.MouseButton1Click:Connect(function()
	LeaveRemote:FireServer()
end)

local spinFrames = { "◐", "◓", "◑", "◒" }
task.spawn(function()
	local i = 1
	while true do
		task.wait(0.15)
		i = i % #spinFrames + 1
		spinner.Text = spinFrames[i]
	end
end)

-- แจ้งเตือน
local toastHolder = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 12),
	Size = UDim2.new(0, 520, 0, 200),
	BackgroundTransparency = 1,
	Parent = gui,
}, {
	UI.new("UIListLayout", {
		Padding = UDim.new(0, 6),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})

local function toast(text: string, kind: string)
	local color = T.Blue
	if kind == "success" then
		color = T.Green
	elseif kind == "error" then
		color = T.Red
	end
	local frame = UI.new("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = T.Panel,
		BackgroundTransparency = 0.05,
		Parent = toastHolder,
	}, {
		UI.corner(10),
		UI.stroke(color, 1.5, 0),
		UI.label({
			Size = UDim2.new(1, -20, 1, 0),
			Position = UDim2.new(0, 10, 0, 0),
			Text = text,
			TextSize = 15,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
		}),
	})
	task.delay(4, function()
		TweenService:Create(frame, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
		task.wait(0.3)
		frame:Destroy()
	end)
end

-- การ์ดเซิร์ฟ
type Card = {
	frame: Frame,
	name: TextLabel,
	desc: TextLabel,
	count: TextLabel,
	fill: Frame,
	queue: TextLabel,
	status: TextLabel,
	dot: Frame,
	button: TextButton,
}

local cards: { [number]: Card } = {}
local latestState: any = nil

local function makeCard(cityId: number, order: number): Card
	local frame = UI.new("Frame", {
		Size = UDim2.new(1, -8, 0, 110),
		BackgroundColor3 = T.Panel,
		LayoutOrder = order,
		Parent = list,
	}, {
		UI.corner(14),
		UI.stroke(T.Stroke, 1, 0.2),
	})

	local dot = UI.new("Frame", {
		Position = UDim2.new(0, 20, 0, 24),
		Size = UDim2.new(0, 12, 0, 12),
		BackgroundColor3 = T.Green,
		Parent = frame,
	}, { UI.corner(6) })

	local name = UI.label({
		Position = UDim2.new(0, 42, 0, 14),
		Size = UDim2.new(0.5, 0, 0, 30),
		Text = "",
		TextSize = 24,
		Parent = frame,
	})
	local status = UI.label({
		Position = UDim2.new(0.5, 0, 0, 18),
		Size = UDim2.new(0.5, -190, 0, 22),
		Text = "",
		TextSize = 14,
		TextColor3 = T.SubText,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = frame,
	})
	local desc = UI.label({
		Position = UDim2.new(0, 42, 0, 44),
		Size = UDim2.new(0.6, 0, 0, 20),
		Text = "",
		TextSize = 14,
		Font = UI.FontRegular,
		TextColor3 = T.SubText,
		Parent = frame,
	})

	local barBg = UI.new("Frame", {
		Position = UDim2.new(0, 20, 0, 76),
		Size = UDim2.new(1, -230, 0, 12),
		BackgroundColor3 = T.PanelLight,
		Parent = frame,
	}, { UI.corner(6) })
	local fill = UI.new("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = T.Green,
		Parent = barBg,
	}, { UI.corner(6) })

	local count = UI.label({
		Position = UDim2.new(1, -205, 0, 58),
		Size = UDim2.new(0, 0, 0, 20),
		Text = "",
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = frame,
	})
	count.Position = UDim2.new(0, 20, 0, 52)
	count.Size = UDim2.new(1, -230, 0, 20)

	local queue = UI.label({
		Position = UDim2.new(0, 20, 0, 90),
		Size = UDim2.new(1, -230, 0, 16),
		Text = "",
		TextSize = 12,
		Font = UI.FontRegular,
		TextColor3 = T.SubText,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = frame,
	})

	local button = UI.button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.5, 0),
		Size = UDim2.new(0, 170, 0, 54),
		Text = "เข้าเซิร์ฟ",
		TextSize = 18,
		Parent = frame,
	})
	button.MouseButton1Click:Connect(function()
		if not latestState then
			return
		end
		local mine = latestState.myQueue
		if mine and mine.cityId == cityId then
			if not mine.teleporting then
				LeaveRemote:FireServer()
			end
		else
			JoinRemote:FireServer(cityId)
		end
	end)

	return {
		frame = frame,
		name = name,
		desc = desc,
		count = count,
		fill = fill,
		queue = queue,
		status = status,
		dot = dot,
		button = button,
	}
end

local function render(state)
	latestState = state
	mockBadge.Visible = state.mock == true

	for order, city in state.cities do
		local card = cards[city.Id]
		if not card then
			card = makeCard(city.Id, order)
			cards[city.Id] = card
		end
		local players = math.min(city.Players + city.Pending, city.Max)
		local ratio = if city.Max > 0 then players / city.Max else 0
		local full = players >= city.Max

		card.name.Text = city.Name
		card.desc.Text = city.Description or ""
		card.count.Text = string.format("👥 %d / %d", players, city.Max)
		TweenService:Create(card.fill, TweenInfo.new(0.4), { Size = UDim2.new(ratio, 0, 1, 0) }):Play()

		local color = T.Green
		local statusText = "ว่าง"
		if full then
			color = T.Red
			statusText = "เต็ม"
		elseif ratio >= 0.8 then
			color = T.Yellow
			statusText = "ใกล้เต็ม"
		end
		if not city.Online and players == 0 then
			statusText = "ว่าง (พร้อมเปิด)"
		end
		card.fill.BackgroundColor3 = color
		card.dot.BackgroundColor3 = color
		card.status.Text = statusText
		card.queue.Text = if city.Queue > 0 then string.format("คิวรอ %d คน", city.Queue) else ""

		local mine = state.myQueue
		if mine and mine.cityId == city.Id then
			if mine.teleporting then
				card.button.Text = "กำลังเข้า..."
				card.button.BackgroundColor3 = T.Green
			else
				card.button.Text = "ออกจากคิว"
				card.button.BackgroundColor3 = T.PanelLight
			end
		elseif full or city.Queue > 0 then
			card.button.Text = "เข้าคิว"
			card.button.BackgroundColor3 = T.Accent2
		else
			card.button.Text = "เข้าเซิร์ฟ"
			card.button.BackgroundColor3 = T.Accent
		end
	end

	local mine = state.myQueue
	if mine then
		queueBar.Visible = true
		local cityName = "?"
		for _, city in state.cities do
			if city.Id == mine.cityId then
				cityName = city.Name
			end
		end
		if mine.teleporting then
			queueTitle.Text = "ถึงคิวแล้ว! กำลังเข้า " .. cityName
			queueSub.Text = "กรุณารอสักครู่..."
			leaveBtn.Visible = false
		else
			if mine.position then
				queueTitle.Text = string.format("คิวที่ %d / %d  •  %s", mine.position, mine.total or mine.position, cityName)
			else
				queueTitle.Text = "กำลังเข้าคิว " .. cityName .. " ..."
			end
			queueSub.Text = "เมื่อมีที่ว่าง ระบบจะพาเข้าเซิร์ฟให้อัตโนมัติ"
			leaveBtn.Visible = true
		end
	else
		queueBar.Visible = false
	end
end

StateRemote.OnClientEvent:Connect(render)
NoticeRemote.OnClientEvent:Connect(function(text, kind)
	toast(text, kind)
end)
