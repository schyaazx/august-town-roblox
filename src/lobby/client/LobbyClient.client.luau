--[[
	LobbyClient — หน้าเลือกเซิร์ฟสไตล์ FiveM + ฉากหลังเมืองกลางคืน + วาปข้าม Place
	แสดง: จำนวนคนออนไลน์รวม, ปุ่มเข้าด่วน, ปุ่มรีเฟรช, การ์ดเซิร์ฟพร้อมสถานะ PlaceId,
	       ExtraPlaces, ช่องกรอก PlaceId วาปตรง (Admin/Studio), แถบคิว และหน้าโหลด TeleportUI
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local TeleportUI = require(ReplicatedStorage.Shared.TeleportUI)
local UI = require(ReplicatedStorage.Shared.UI)

local T = UI.Theme
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local JoinRemote = Net.Event("LobbyJoin")
local LeaveRemote = Net.Event("LobbyLeave")
local RefreshRemote = Net.Event("LobbyRefresh")
local DirectWarpRemote = Net.Event("LobbyDirectWarp")
local StateRemote = Net.Event("LobbyState")
local NoticeRemote = Net.Event("LobbyNotice")
local TeleportStateRemote = Net.Event("LobbyTeleportState")

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
end)

-- =========================================================
-- ฉากเมืองกลางคืนสไตล์ FiveM (เบาและหมุนกล้องสวย ๆ)
-- =========================================================
local function buildBackdropScene()
	if Workspace:FindFirstChild("LobbyBackdropScene") then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "LobbyBackdropScene"
	folder.Parent = Workspace

	local function makeBox(size: Vector3, pos: Vector3, color: Color3, mat: Enum.Material)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.Size = size
		p.Position = pos
		p.Color = color
		p.Material = mat
		p.Parent = folder
		return p
	end

	-- ถนนกากบาทกลางฉาก
	makeBox(Vector3.new(26, 0.25, 260), Vector3.new(0, 0.12, 0), Color3.fromRGB(24, 24, 30), Enum.Material.Asphalt)
	makeBox(Vector3.new(260, 0.25, 26), Vector3.new(0, 0.12, 0), Color3.fromRGB(24, 24, 30), Enum.Material.Asphalt)
	for i = -110, 110, 18 do
		if math.abs(i) > 16 then
			makeBox(Vector3.new(0.5, 0.06, 7), Vector3.new(0, 0.27, i), Color3.fromRGB(255, 195, 70), Enum.Material.Neon)
			makeBox(Vector3.new(7, 0.06, 0.5), Vector3.new(i, 0.27, 0), Color3.fromRGB(255, 195, 70), Enum.Material.Neon)
		end
	end

	-- อาคาร + ป้ายไฟนีออนล้อมรอบ
	local accentColors = {
		Color3.fromRGB(255, 70, 110),
		Color3.fromRGB(140, 90, 255),
		Color3.fromRGB(70, 190, 255),
		Color3.fromRGB(255, 180, 60),
	}
	local rings = {
		{ -52, -52, 26, 38, 26 },
		{ 52, -52, 28, 52, 24 },
		{ -52, 52, 24, 46, 28 },
		{ 52, 52, 30, 34, 24 },
		{ -92, -32, 26, 62, 26 },
		{ 92, -34, 28, 44, 28 },
		{ -92, 34, 28, 50, 26 },
		{ 92, 32, 24, 68, 26 },
		{ -34, -92, 26, 56, 24 },
		{ 34, -92, 26, 40, 24 },
		{ -34, 92, 24, 48, 26 },
		{ 34, 92, 28, 60, 26 },
	}
	for i, b in rings do
		local x, z, w, h, d = b[1], b[2], b[3], b[4], b[5]
		makeBox(Vector3.new(w, h, d), Vector3.new(x, h * 0.5, z), Color3.fromRGB(22 + (i % 3) * 6, 22 + (i % 2) * 8, 34 + (i % 4) * 5), Enum.Material.Concrete)
		local col = accentColors[(i % #accentColors) + 1]
		makeBox(Vector3.new(w + 0.4, 0.8, d + 0.4), Vector3.new(x, h - 1.5, z), col, Enum.Material.Neon)
	end

	-- เสาไฟถนนนีออน
	for _, x in { -15, 15 } do
		for _, z in { -55, -25, 25, 55 } do
			makeBox(Vector3.new(0.45, 10, 0.45), Vector3.new(x, 5, z), Color3.fromRGB(45, 48, 58), Enum.Material.Metal)
			makeBox(Vector3.new(1.2, 0.35, 1.2), Vector3.new(x, 10.1, z), Color3.fromRGB(255, 220, 175), Enum.Material.Neon)
		end
	end
end

buildBackdropScene()

-- กล้องหมุนช้าๆ เหนือฉากเมือง
local camera = workspace.CurrentCamera
local camAngle = 0.6
RunService.RenderStepped:Connect(function(dt)
	camera.CameraType = Enum.CameraType.Scriptable
	camAngle += dt * 0.045
	local pos = Vector3.new(math.cos(camAngle) * 78, 42, math.sin(camAngle) * 78)
	camera.CFrame = CFrame.lookAt(pos, Vector3.new(0, 10, 0))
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
	BackgroundTransparency = 0.32,
	Parent = gui,
}, {
	UI.gradient(Color3.fromRGB(26, 10, 26), Color3.fromRGB(8, 8, 16), 120),
})

local header = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 26),
	Size = UDim2.new(0.94, 0, 0, 114),
	BackgroundTransparency = 1,
	Parent = backdrop,
}, {
	UI.new("UISizeConstraint", { MaxSize = Vector2.new(760, 114) }),
})

local titleLabel = UI.label({
	Size = UDim2.new(1, 0, 0, 56),
	Text = Config.GameName,
	TextSize = 50,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextColor3 = T.Text,
	Parent = header,
})
local titleStroke = UI.stroke(T.Accent, 2, 0.25)
titleStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
titleStroke.Parent = titleLabel

local summaryPill = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 60),
	Size = UDim2.fromOffset(330, 28),
	BackgroundColor3 = T.Panel,
	BackgroundTransparency = 0.15,
	Parent = header,
}, {
	UI.corner(14),
	UI.stroke(T.Stroke, 1, 0.2),
})
local summaryLabel = UI.label({
	Size = UDim2.fromScale(1, 1),
	Text = "กำลังโหลดสถานะเซิร์ฟ...",
	TextSize = 13,
	TextColor3 = T.SubText,
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = summaryPill,
})

local mockBadge = UI.label({
	Position = UDim2.new(0, 0, 0, 92),
	Size = UDim2.new(1, 0, 0, 18),
	Text = "โหมดทดสอบ Studio — ข้อมูลจำลอง (คลิกเข้าเซิร์ฟเพื่อทดสอบหน้าโหลดวาปได้)",
	TextSize = 12,
	TextColor3 = T.Yellow,
	TextXAlignment = Enum.TextXAlignment.Center,
	Visible = false,
	Parent = header,
})

-- แถบเครื่องมือ: เข้าด่วน + รีเฟรช
local toolbar = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 146),
	Size = UDim2.new(0.94, 0, 0, 42),
	BackgroundTransparency = 1,
	Parent = backdrop,
}, {
	UI.new("UISizeConstraint", { MaxSize = Vector2.new(760, 42) }),
})

local quickJoinBtn = UI.button({
	Position = UDim2.fromOffset(0, 0),
	Size = UDim2.fromOffset(220, 40),
	Text = "⚡ เข้าด่วน (Quick Join)",
	TextSize = 15,
	BackgroundColor3 = T.Accent,
	Parent = toolbar,
})
UI.stroke(T.Accent, 1, 0.2).Parent = quickJoinBtn

local refreshBtn = UI.button({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.fromScale(1, 0),
	Size = UDim2.fromOffset(130, 40),
	Text = "🔄 รีเฟรช",
	TextSize = 14,
	BackgroundColor3 = T.PanelLight,
	Parent = toolbar,
})
UI.stroke(T.Stroke, 1, 0.2).Parent = refreshBtn

-- รายการเซิร์ฟเวอร์
local list = UI.new("ScrollingFrame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 198),
	Size = UDim2.new(0.94, 0, 1, -338),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	Parent = backdrop,
}, {
	UI.new("UISizeConstraint", { MaxSize = Vector2.new(760, math.huge) }),
	UI.new("UIListLayout", {
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}),
	UI.new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 8) }),
})

-- แถบวาปตรงด้วย PlaceId (เฉพาะแอดมิน / Studio / AllowDirectPlaceIdWarp = "all")
local warpBar = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -18),
	Size = UDim2.new(0.94, 0, 0, 48),
	BackgroundColor3 = T.Panel,
	BackgroundTransparency = 0.08,
	Visible = false,
	Parent = backdrop,
}, {
	UI.corner(12),
	UI.stroke(T.Stroke, 1, 0.2),
	UI.new("UISizeConstraint", { MaxSize = Vector2.new(760, 48) }),
	UI.padding(8),
})

local warpInput = UI.new("TextBox", {
	Position = UDim2.fromOffset(4, 0),
	Size = UDim2.new(1, -158, 1, 0),
	BackgroundColor3 = T.Bg,
	Text = "",
	PlaceholderText = "🧭 ใส่เลข PlaceId เพื่อวาปข้ามแมพโดยตรง...",
	PlaceholderColor3 = T.SubText,
	TextColor3 = T.Text,
	TextSize = 14,
	Font = UI.FontRegular,
	ClearTextOnFocus = false,
	Parent = warpBar,
}, {
	UI.corner(8),
	UI.stroke(T.Stroke, 1, 0.3),
	UI.new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }),
})

local warpGoBtn = UI.button({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.fromScale(1, 0),
	Size = UDim2.new(0, 146, 1, 0),
	Text = "วาปไป Place นี้",
	TextSize = 14,
	BackgroundColor3 = T.Accent2,
	Parent = warpBar,
})
warpGoBtn.Activated:Connect(function()
	local raw = (warpInput.Text or ""):gsub("%D", "")
	local id = tonumber(raw)
	if id and id > 0 then
		DirectWarpRemote:FireServer(id)
	end
end)

-- แถบคิวด้านล่าง
local queueBar = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -76),
	Size = UDim2.new(0.94, 0, 0, 82),
	BackgroundColor3 = T.Panel,
	Visible = false,
	Parent = backdrop,
}, {
	UI.corner(14),
	UI.stroke(T.Accent, 1.5, 0.15),
	UI.new("UISizeConstraint", { MaxSize = Vector2.new(760, 82) }),
})

local queueTitle = UI.label({
	Position = UDim2.new(0, 68, 0, 12),
	Size = UDim2.new(1, -230, 0, 28),
	Text = "",
	TextSize = 20,
	Parent = queueBar,
})
local queueSub = UI.label({
	Position = UDim2.new(0, 68, 0, 44),
	Size = UDim2.new(1, -230, 0, 22),
	Text = "",
	TextSize = 14,
	Font = UI.FontRegular,
	TextColor3 = T.SubText,
	Parent = queueBar,
})
local spinner = UI.label({
	Position = UDim2.new(0, 18, 0.5, -20),
	Size = UDim2.new(0, 38, 0, 38),
	Text = "◐",
	TextSize = 32,
	TextColor3 = T.Accent,
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = queueBar,
})
local leaveBtn = UI.button({
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -18, 0.5, 0),
	Size = UDim2.new(0, 136, 0, 44),
	Text = "ออกจากคิว",
	TextSize = 15,
	BackgroundColor3 = T.PanelLight,
	Parent = queueBar,
})
leaveBtn.Activated:Connect(function()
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
	Size = UDim2.new(0, 520, 0, 180),
	BackgroundTransparency = 1,
	ZIndex = 120,
	Parent = gui,
}, {
	UI.new("UIListLayout", {
		Padding = UDim.new(0, 6),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})

local function toast(text: string, kind: string?)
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
		ZIndex = 121,
		Parent = toastHolder,
	}, {
		UI.corner(10),
		UI.stroke(color, 1.5, 0),
		UI.label({
			Size = UDim2.new(1, -20, 1, 0),
			Position = UDim2.new(0, 10, 0, 0),
			Text = text,
			TextSize = 14,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 122,
		}),
	})
	task.delay(4.2, function()
		if not frame.Parent then
			return
		end
		TweenService:Create(frame, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
		task.wait(0.32)
		frame:Destroy()
	end)
end

-- การ์ดเซิร์ฟ
type Card = {
	frame: Frame,
	name: TextLabel,
	desc: TextLabel,
	placeTag: TextLabel,
	count: TextLabel,
	fill: Frame,
	queue: TextLabel,
	status: TextLabel,
	dot: Frame,
	button: TextButton,
}

local cards: { [number]: Card } = {}
local extraCards: { [number]: Frame } = {}
local latestState: any = nil

local function makeCard(cityId: number, order: number): Card
	local frame = UI.new("Frame", {
		Size = UDim2.new(1, -8, 0, 112),
		BackgroundColor3 = T.Panel,
		BackgroundTransparency = 0.06,
		LayoutOrder = order,
		Parent = list,
	}, {
		UI.corner(14),
		UI.stroke(T.Stroke, 1, 0.2),
	})

	local dot = UI.new("Frame", {
		Position = UDim2.new(0, 20, 0, 22),
		Size = UDim2.new(0, 12, 0, 12),
		BackgroundColor3 = T.Green,
		Parent = frame,
	}, { UI.corner(6) })

	local name = UI.label({
		Position = UDim2.new(0, 40, 0, 12),
		Size = UDim2.new(0.36, 0, 0, 28),
		Text = "",
		TextSize = 22,
		Parent = frame,
	})

	local placeTag = UI.label({
		Position = UDim2.new(0.38, 0, 0, 16),
		Size = UDim2.new(0.28, 0, 0, 20),
		Text = "",
		TextSize = 11,
		TextColor3 = T.SubText,
		Parent = frame,
	})

	local status = UI.label({
		Position = UDim2.new(0.55, 0, 0, 16),
		Size = UDim2.new(0.45, -200, 0, 20),
		Text = "",
		TextSize = 13,
		TextColor3 = T.SubText,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = frame,
	})

	local desc = UI.label({
		Position = UDim2.new(0, 40, 0, 40),
		Size = UDim2.new(1, -240, 0, 18),
		Text = "",
		TextSize = 13,
		Font = UI.FontRegular,
		TextColor3 = T.SubText,
		Parent = frame,
	})

	local count = UI.label({
		Position = UDim2.new(0, 20, 0, 62),
		Size = UDim2.new(1, -230, 0, 18),
		Text = "",
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = frame,
	})

	local queue = UI.label({
		Position = UDim2.new(0, 20, 0, 62),
		Size = UDim2.new(1, -230, 0, 18),
		Text = "",
		TextSize = 12,
		Font = UI.FontRegular,
		TextColor3 = T.Yellow,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = frame,
	})

	local barBg = UI.new("Frame", {
		Position = UDim2.new(0, 20, 0, 86),
		Size = UDim2.new(1, -230, 0, 10),
		BackgroundColor3 = T.PanelLight,
		Parent = frame,
	}, { UI.corner(5) })
	local fill = UI.new("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = T.Green,
		Parent = barBg,
	}, { UI.corner(5) })

	local button = UI.button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.5, 0),
		Size = UDim2.new(0, 172, 0, 52),
		Text = "เข้าเซิร์ฟ",
		TextSize = 17,
		Parent = frame,
	})
	button.Activated:Connect(function()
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
		placeTag = placeTag,
		count = count,
		fill = fill,
		queue = queue,
		status = status,
		dot = dot,
		button = button,
	}
end

local function makeExtraCard(index: number, item: { Name: string, Description: string?, PlaceId: number }, order: number): Frame
	local frame = UI.new("Frame", {
		Size = UDim2.new(1, -8, 0, 74),
		BackgroundColor3 = T.Panel,
		BackgroundTransparency = 0.08,
		LayoutOrder = order,
		Parent = list,
	}, {
		UI.corner(12),
		UI.stroke(T.Accent2, 1, 0.35),
	})

	UI.label({
		Position = UDim2.fromOffset(20, 14),
		Size = UDim2.new(1, -220, 0, 24),
		Text = "🧭 " .. item.Name,
		TextSize = 18,
		TextColor3 = T.Text,
		Parent = frame,
	})
	UI.label({
		Position = UDim2.fromOffset(20, 40),
		Size = UDim2.new(1, -220, 0, 20),
		Text = (item.Description or "แมพพิเศษ") .. "  •  PlaceId: " .. tostring(item.PlaceId),
		TextSize = 12,
		Font = UI.FontRegular,
		TextColor3 = T.SubText,
		Parent = frame,
	})
	local btn = UI.button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.5, 0),
		Size = UDim2.fromOffset(162, 42),
		Text = "วาปไปแมพนี้",
		TextSize = 15,
		BackgroundColor3 = T.Accent2,
		Parent = frame,
	})
	btn.Activated:Connect(function()
		DirectWarpRemote:FireServer(item.PlaceId, item.Name)
	end)
	extraCards[index] = frame
	return frame
end

quickJoinBtn.Activated:Connect(function()
	if not latestState or not latestState.cities then
		return
	end
	local bestId: number? = nil
	local bestPlayers = -1
	for _, city in latestState.cities do
		local playersNow = city.Players + city.Pending
		local canJoin = playersNow < city.Max and (latestState.mock == true or city.Configured)
		if canJoin and playersNow > bestPlayers then
			bestPlayers = playersNow
			bestId = city.Id
		end
	end
	if not bestId and #latestState.cities > 0 then
		bestId = latestState.cities[1].Id
	end
	if bestId then
		JoinRemote:FireServer(bestId)
	end
end)

refreshBtn.Activated:Connect(function()
	RefreshRemote:FireServer()
end)

local function render(state)
	latestState = state
	mockBadge.Visible = state.mock == true
	warpBar.Visible = state.canDirectWarp == true

	local totalOnline = 0
	local totalMax = 0
	local readyCount = 0

	for order, city in state.cities do
		local card = cards[city.Id]
		if not card then
			card = makeCard(city.Id, order)
			cards[city.Id] = card
		end
		local players = math.min(city.Players + city.Pending, city.Max)
		local ratio = if city.Max > 0 then players / city.Max else 0
		local full = players >= city.Max

		totalOnline += players
		totalMax += city.Max
		if city.Configured or state.mock then
			readyCount += 1
		end

		card.name.Text = city.Name
		card.desc.Text = city.Description or ""
		card.count.Text = string.format("👥 %d / %d คน", players, city.Max)
		TweenService:Create(card.fill, TweenInfo.new(0.35), { Size = UDim2.new(ratio, 0, 1, 0) }):Play()

		if city.Configured then
			card.placeTag.Text = "พร้อมวาป • ID " .. tostring(city.PlaceId)
			card.placeTag.TextColor3 = T.Green
		elseif state.mock then
			card.placeTag.Text = "โหมด Studio"
			card.placeTag.TextColor3 = T.Yellow
		else
			card.placeTag.Text = "รอใส่ PlaceId"
			card.placeTag.TextColor3 = T.Red
		end

		local color = T.Green
		local statusText = "ว่าง"
		if not city.Configured and not state.mock then
			color = T.Yellow
			statusText = "ยังไม่ตั้ง PlaceId"
		elseif full then
			color = T.Red
			statusText = "เต็ม"
		elseif ratio >= 0.8 then
			color = T.Yellow
			statusText = "ใกล้เต็ม"
		elseif not city.Online and players == 0 then
			statusText = "พร้อมเปิด"
		end
		card.fill.BackgroundColor3 = color
		card.dot.BackgroundColor3 = color
		card.status.Text = statusText
		card.queue.Text = if city.Queue > 0 then string.format("คิวรอ %d คน", city.Queue) else ""

		local mine = state.myQueue
		if mine and mine.cityId == city.Id then
			if mine.teleporting then
				card.button.Text = "กำลังวาป..."
				card.button.BackgroundColor3 = T.Green
			else
				card.button.Text = "ออกจากคิว"
				card.button.BackgroundColor3 = T.PanelLight
			end
		elseif not city.Configured and not state.mock then
			card.button.Text = "รอตั้ง PlaceId"
			card.button.BackgroundColor3 = T.PanelLight
		elseif full or city.Queue > 0 then
			card.button.Text = "เข้าคิว"
			card.button.BackgroundColor3 = T.Accent2
		else
			card.button.Text = "เข้าเซิร์ฟ"
			card.button.BackgroundColor3 = T.Accent
		end
	end

	-- แสดง ExtraPlaces (ถ้าตั้งค่าไว้ใน Config.ExtraPlaces)
	for i, frame in extraCards do
		frame:Destroy()
		extraCards[i] = nil
	end
	if type(state.extraPlaces) == "table" then
		for idx, item in state.extraPlaces do
			if type(item) == "table" and type(item.PlaceId) == "number" and item.PlaceId > 0 then
				makeExtraCard(idx, item :: any, 100 + idx)
			end
		end
	end

	summaryLabel.Text = string.format("ออนไลน์รวม %d/%d คน  •  พร้อมใช้งาน %d เซิร์ฟ", totalOnline, totalMax, readyCount)

	local mine = state.myQueue
	if mine then
		queueBar.Visible = true
		queueBar.Position = UDim2.new(0.5, 0, 1, if warpBar.Visible then -74 else -24)
		local cityName = "?"
		for _, city in state.cities do
			if city.Id == mine.cityId then
				cityName = city.Name
			end
		end
		if mine.teleporting then
			queueTitle.Text = "ถึงคิวแล้ว! กำลังเดินทางไป " .. cityName
			queueSub.Text = "กำลังเชื่อมต่อและเปิดหน้าโหลด..."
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

	local bottomReserve = 30
	if warpBar.Visible then
		bottomReserve += 58
	end
	if queueBar.Visible then
		bottomReserve += 92
	end
	list.Size = UDim2.new(0.94, 0, 1, -(198 + bottomReserve))
end

StateRemote.OnClientEvent:Connect(render)
NoticeRemote.OnClientEvent:Connect(function(text, kind)
	toast(text, kind)
end)
TeleportStateRemote.OnClientEvent:Connect(function(status: string, title: string, detail: string?)
	if status == "starting" then
		TeleportUI.Show(title, detail, false)
	elseif status == "mock" then
		TeleportUI.Show(title, detail, true)
	elseif status == "failed" then
		TeleportUI.Hide()
		toast("วาปไม่สำเร็จ: " .. tostring(detail or title), "error")
	end
end)
