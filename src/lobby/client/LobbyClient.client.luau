--[[
	LobbyClient — Server Portal + Queue System GUI (ออกแบบตามภาพ 1 และ ภาพ 2)
	- ภาพ 1: Top bar, Hero emblem + ปุ่มชมพู "เข้าห้องที่ดีที่สุดทันที", การ์ด Stats ขวา,
	         2 แท็บโหมด (เทรนนิ่ง / August Roleplay), แถบเรียง/ซ่อนห้องเต็ม/ค้นหา,
	         ตารางการ์ด 5 คอลัมน์พร้อมวงแหวน Circular Progress Gauge + รูปหัวผู้เล่น + ปุ่มรายชื่อ/เข้าร่วม
	- ภาพ 2: พอกดเข้าห้อง -> การ์ดเปลี่ยนกรอบฟ้าและขึ้น "กำลังเข้า..." + เด้งหน้า QUEUE SYSTEM
	         แสดงเลขคิว, จำนวนคน, เวลาที่รอ, และปุ่ม Cancel / ยกเลิก ก่อนวาปเข้าหน้าโหลด 0% (ภาพ 3)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local TeleportUI = require(ReplicatedStorage.Shared.TeleportUI)
local UI = require(ReplicatedStorage.Shared.UI)

local LocalPlayer = Players.LocalPlayer
local playerGui = LocalPlayer:WaitForChild("PlayerGui")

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

-- ธีมสีตามภาพ 1 & ภาพ 2
local P = {
	Bg = Color3.fromRGB(7, 6, 12),
	Card = Color3.fromRGB(14, 15, 24),
	CardAlt = Color3.fromRGB(18, 19, 30),
	CardStroke = Color3.fromRGB(36, 38, 56),
	Pink = Color3.fromRGB(244, 92, 162),
	Cyan = Color3.fromRGB(78, 208, 245),
	Purple = Color3.fromRGB(178, 134, 255),
	Gold = Color3.fromRGB(238, 188, 72),
	Red = Color3.fromRGB(240, 74, 92),
	Text = Color3.fromRGB(242, 244, 252),
	Sub = Color3.fromRGB(152, 158, 180),
	Track = Color3.fromRGB(24, 26, 40),
}

local function avatarThumb(userId: number): string
	return "rbxthumb://type=AvatarHeadShot&id=" .. tostring(userId) .. "&w=100&h=100"
end

-- ฉากกล้องนิ่งมืด ๆ เบื้องหลัง
local cam = Workspace.CurrentCamera
if cam then
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.new(0, 60, 0) * CFrame.Angles(math.rad(-25), 0, 0)
end

-- =========================================================
-- สร้าง ScreenGui หลัก (Responsive ด้วย UIScale)
-- =========================================================
local gui = UI.new("ScreenGui", {
	Name = "LobbyGui",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = playerGui,
})

local bg = UI.new("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = P.Bg,
	BorderSizePixel = 0,
	Parent = gui,
}, {
	UI.gradient(Color3.fromRGB(18, 9, 26), Color3.fromRGB(5, 5, 10), 125),
})

-- แสง Ambient ม่วง/ชมพูจาง ๆ ด้านหลัง
UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.28, 0.25),
	Size = UDim2.fromOffset(720, 420),
	Rotation = -18,
	BackgroundColor3 = Color3.fromRGB(110, 42, 120),
	BackgroundTransparency = 0.90,
	BorderSizePixel = 0,
	Parent = bg,
}, { UI.new("UICorner", { CornerRadius = UDim.new(1, 0) }) })

UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.75, 0.55),
	Size = UDim2.fromOffset(620, 480),
	Rotation = 22,
	BackgroundColor3 = Color3.fromRGB(48, 86, 150),
	BackgroundTransparency = 0.92,
	BorderSizePixel = 0,
	Parent = bg,
}, { UI.new("UICorner", { CornerRadius = UDim.new(1, 0) }) })

-- Wrapper กลางจอ (กว้างสูงสุด 1080, ย่ออัตโนมัติบนจอเล็ก)
local container = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0),
	Size = UDim2.new(0, 1060, 1, 0),
	BackgroundTransparency = 1,
	Parent = bg,
})

local uiScale = Instance.new("UIScale")
uiScale.Parent = container
local function updateScale()
	local vp = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	local s = math.min(1, (vp.X - 24) / 1060)
	uiScale.Scale = math.max(0.55, s)
end
updateScale()
if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
end

-- =========================================================
-- 1) TOP BAR
-- =========================================================
local topBar = UI.new("Frame", {
	Position = UDim2.fromOffset(0, 16),
	Size = UDim2.new(1, 0, 0, 44),
	BackgroundTransparency = 1,
	Parent = container,
})

local brandPill = UI.new("Frame", {
	Position = UDim2.fromOffset(0, 4),
	Size = UDim2.fromOffset(108, 34),
	BackgroundColor3 = Color3.fromRGB(18, 34, 58),
	Parent = topBar,
}, {
	UI.corner(10),
	UI.stroke(P.Cyan, 1.3, 0.2),
})
UI.label({
	Size = UDim2.fromScale(1, 1),
	Text = "AUGUST",
	TextSize = 15,
	TextColor3 = P.Cyan,
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = brandPill,
})

UI.label({
	Position = UDim2.fromOffset(120, 6),
	Size = UDim2.fromOffset(180, 30),
	Text = "Server Portal",
	TextSize = 16,
	Font = UI.FontRegular,
	TextColor3 = P.Text,
	Parent = topBar,
})

local playerPill = UI.new("Frame", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.fromScale(1, 0.5),
	Size = UDim2.fromOffset(162, 36),
	BackgroundColor3 = P.Card,
	Parent = topBar,
}, {
	UI.corner(18),
	UI.stroke(P.CardStroke, 1, 0.15),
})

UI.new("ImageLabel", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 4, 0.5, 0),
	Size = UDim2.fromOffset(28, 28),
	BackgroundColor3 = P.Track,
	Image = avatarThumb(LocalPlayer.UserId),
	Parent = playerPill,
}, { UI.new("UICorner", { CornerRadius = UDim.new(1, 0) }) })

UI.label({
	Position = UDim2.fromOffset(40, 0),
	Size = UDim2.new(1, -50, 1, 0),
	Text = LocalPlayer.DisplayName,
	TextSize = 13,
	TextColor3 = P.Text,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = playerPill,
})

local refreshBtn = UI.button({
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -172, 0.5, 0),
	Size = UDim2.fromOffset(36, 36),
	BackgroundColor3 = P.Card,
	Text = "↻",
	TextSize = 19,
	TextColor3 = P.Text,
	Parent = topBar,
})
UI.corner(18).Parent = refreshBtn
UI.stroke(P.CardStroke, 1, 0.15).Parent = refreshBtn

local warpTopBtn = UI.button({
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -216, 0.5, 0),
	Size = UDim2.fromOffset(92, 34),
	BackgroundColor3 = P.Card,
	Text = "🧭 PlaceId",
	TextSize = 12,
	TextColor3 = P.Purple,
	Visible = false,
	Parent = topBar,
})
UI.corner(17).Parent = warpTopBtn
UI.stroke(P.Purple, 1, 0.35).Parent = warpTopBtn

-- =========================================================
-- 2) SCROLL CONTENT (Hero + Mode Tabs + Filter + 5-Col Grid)
-- =========================================================
local pageScroll = UI.new("ScrollingFrame", {
	Position = UDim2.fromOffset(0, 70),
	Size = UDim2.new(1, 0, 1, -80),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 5,
	ScrollBarImageColor3 = P.CardStroke,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	Parent = container,
}, {
	UI.new("UIListLayout", {
		Padding = UDim.new(0, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
	UI.new("UIPadding", { PaddingBottom = UDim.new(0, 28) }),
})

-- Hero Row
local hero = UI.new("Frame", {
	LayoutOrder = 1,
	Size = UDim2.new(1, 0, 0, 200),
	BackgroundTransparency = 1,
	Parent = pageScroll,
})

-- โลโก้ AUGUST TOWN ซ้ายมือ
local logoCard = UI.new("Frame", {
	Position = UDim2.fromOffset(0, 14),
	Size = UDim2.fromOffset(210, 168),
	BackgroundColor3 = Color3.fromRGB(14, 24, 42),
	BackgroundTransparency = 0.25,
	Parent = hero,
}, {
	UI.corner(22),
	UI.stroke(P.Cyan, 1.8, 0.35),
	UI.gradient(Color3.fromRGB(24, 42, 76), Color3.fromRGB(28, 12, 34), 135),
})

UI.label({
	Position = UDim2.fromOffset(0, 28),
	Size = UDim2.new(1, 0, 0, 48),
	Text = "AUGUST",
	TextSize = 36,
	Font = Enum.Font.GothamBlack,
	TextColor3 = Color3.fromRGB(215, 242, 255),
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = logoCard,
})
UI.label({
	Position = UDim2.fromOffset(0, 72),
	Size = UDim2.new(1, 0, 0, 44),
	Text = "TOWN",
	TextSize = 38,
	Font = Enum.Font.GothamBlack,
	TextColor3 = P.Pink,
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = logoCard,
})
UI.label({
	Position = UDim2.fromOffset(0, 124),
	Size = UDim2.new(1, 0, 0, 20),
	Text = "✦ ROLEPLAY • FIVE M ✦",
	TextSize = 11,
	TextColor3 = P.Cyan,
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = logoCard,
})

-- ข้อความกลาง Hero
local heroMid = UI.new("Frame", {
	Position = UDim2.fromOffset(240, 8),
	Size = UDim2.new(1, -550, 1, -8),
	BackgroundTransparency = 1,
	Parent = hero,
})

local modeStatusPill = UI.new("Frame", {
	Position = UDim2.fromOffset(0, 0),
	Size = UDim2.fromOffset(170, 26),
	BackgroundColor3 = Color3.fromRGB(16, 40, 52),
	Parent = heroMid,
}, {
	UI.corner(13),
	UI.stroke(P.Cyan, 1, 0.35),
})
local modeStatusText = UI.label({
	Size = UDim2.fromScale(1, 1),
	Text = "● โหมดเทรนนิ่ง เปิดอยู่",
	TextSize = 12,
	TextColor3 = P.Cyan,
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = modeStatusPill,
})

local heroHeadline = UI.label({
	Position = UDim2.fromOffset(0, 34),
	Size = UDim2.new(1, 0, 0, 76),
	Text = "เลือกเซิร์ฟเวอร์เทรนนิ่ง\nที่ต้องการเข้าเล่น",
	TextSize = 30,
	TextWrapped = true,
	TextColor3 = P.Text,
	Parent = heroMid,
})

local heroSub = UI.label({
	Position = UDim2.fromOffset(0, 114),
	Size = UDim2.new(1, 0, 0, 20),
	Text = "5 ห้อง ห้องละ 50 คน • ซ้อมคอมโบและดวล 1v1 ถึง 5v5",
	TextSize = 13,
	Font = UI.FontRegular,
	TextColor3 = P.Sub,
	Parent = heroMid,
})

local bestRoomBtn = UI.button({
	Position = UDim2.fromOffset(0, 142),
	Size = UDim2.fromOffset(238, 48),
	BackgroundColor3 = P.Pink,
	Text = "",
	Parent = heroMid,
})
UI.new("UICorner", { CornerRadius = UDim.new(1, 0) }).Parent = bestRoomBtn

UI.label({
	Position = UDim2.fromOffset(20, 7),
	Size = UDim2.fromOffset(170, 18),
	Text = "เข้าห้องที่ดีที่สุดทันที",
	TextSize = 14,
	TextColor3 = Color3.fromRGB(20, 8, 16),
	Parent = bestRoomBtn,
})
local bestRoomSub = UI.label({
	Position = UDim2.fromOffset(20, 25),
	Size = UDim2.fromOffset(170, 16),
	Text = "ห้อง #1 มี 0/50 คน",
	TextSize = 11,
	Font = UI.FontRegular,
	TextColor3 = Color3.fromRGB(48, 18, 36),
	Parent = bestRoomBtn,
})
local bestArrow = UI.new("Frame", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -8, 0.5, 0),
	Size = UDim2.fromOffset(32, 32),
	BackgroundColor3 = Color3.fromRGB(255, 255, 255),
	BackgroundTransparency = 0.72,
	Parent = bestRoomBtn,
}, { UI.new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
UI.label({
	Size = UDim2.fromScale(1, 1),
	Text = "›",
	TextSize = 22,
	TextColor3 = Color3.fromRGB(20, 8, 16),
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = bestArrow,
})

-- การ์ด Stats ขวามือ
local statsCard = UI.new("Frame", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.fromScale(1, 0.5),
	Size = UDim2.fromOffset(290, 182),
	BackgroundColor3 = P.Card,
	BackgroundTransparency = 0.08,
	Parent = hero,
}, {
	UI.corner(18),
	UI.stroke(P.CardStroke, 1.2, 0.15),
	UI.padding(18),
})

local totalPlayersNum = UI.label({
	Size = UDim2.fromOffset(120, 34),
	Text = "0",
	TextSize = 28,
	TextColor3 = P.Pink,
	Parent = statsCard,
})
UI.label({
	Position = UDim2.fromOffset(0, 34),
	Size = UDim2.fromOffset(120, 18),
	Text = "ผู้เล่นออนไลน์",
	TextSize = 12,
	Font = UI.FontRegular,
	TextColor3 = P.Sub,
	Parent = statsCard,
})

local availRoomsNum = UI.label({
	Position = UDim2.fromOffset(132, 0),
	Size = UDim2.fromOffset(120, 34),
	Text = "0",
	TextSize = 28,
	TextColor3 = P.Cyan,
	Parent = statsCard,
})
UI.label({
	Position = UDim2.fromOffset(132, 34),
	Size = UDim2.fromOffset(120, 18),
	Text = "ห้องที่ยังเข้าได้",
	TextSize = 12,
	Font = UI.FontRegular,
	TextColor3 = P.Sub,
	Parent = statsCard,
})

UI.new("Frame", {
	Position = UDim2.fromOffset(0, 66),
	Size = UDim2.new(1, 0, 0, 1),
	BackgroundColor3 = P.CardStroke,
	BorderSizePixel = 0,
	Parent = statsCard,
})

UI.label({
	Position = UDim2.fromOffset(0, 78),
	Size = UDim2.new(1, 0, 0, 18),
	Text = "ทีมงานออนไลน์",
	TextSize = 12,
	TextColor3 = P.Text,
	Parent = statsCard,
})

local adminListLabel = UI.label({
	Position = UDim2.fromOffset(0, 100),
	Size = UDim2.new(1, 0, 0, 46),
	Text = "ยังไม่มีทีมงานออนไลน์ในขณะนี้",
	TextSize = 12,
	Font = UI.FontRegular,
	TextColor3 = P.Sub,
	TextWrapped = true,
	TextYAlignment = Enum.TextYAlignment.Top,
	Parent = statsCard,
})

-- =========================================================
-- 3) MODE TABS (เทรนนิ่ง / August Roleplay)
-- =========================================================
local modeRow = UI.new("Frame", {
	LayoutOrder = 2,
	Size = UDim2.new(1, 0, 0, 74),
	BackgroundTransparency = 1,
	Parent = pageScroll,
})

local function makeModeTab(xScale: number, xOffset: number, icon: string, title: string, desc: string, accent: Color3)
	local btn = UI.new("TextButton", {
		Position = UDim2.new(xScale, xOffset, 0, 0),
		Size = UDim2.new(0.5, -8, 1, 0),
		BackgroundColor3 = P.Card,
		Text = "",
		AutoButtonColor = true,
		Parent = modeRow,
	}, {
		UI.corner(14),
	})
	local st = UI.stroke(P.CardStroke, 1.4, 0.2)
	st.Parent = btn

	local iconBox = UI.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 16, 0.5, 0),
		Size = UDim2.fromOffset(44, 44),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.82,
		Parent = btn,
	}, {
		UI.corner(12),
		UI.stroke(accent, 1, 0.45),
	})
	UI.label({
		Size = UDim2.fromScale(1, 1),
		Text = icon,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = iconBox,
	})

	UI.label({
		Position = UDim2.fromOffset(72, 16),
		Size = UDim2.new(1, -210, 0, 22),
		Text = title,
		TextSize = 16,
		TextColor3 = P.Text,
		Parent = btn,
	})
	UI.label({
		Position = UDim2.fromOffset(72, 38),
		Size = UDim2.new(1, -210, 0, 18),
		Text = desc,
		TextSize = 12,
		Font = UI.FontRegular,
		TextColor3 = P.Sub,
		Parent = btn,
	})

	local badge = UI.new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(118, 28),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.84,
		Parent = btn,
	}, {
		UI.corner(8),
		UI.stroke(accent, 1, 0.35),
	})
	local badgeText = UI.label({
		Size = UDim2.fromScale(1, 1),
		Text = "เปิดอยู่",
		TextSize = 11,
		TextColor3 = accent,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = badge,
	})

	return btn, st, badgeText
end

local tabTrainBtn, tabTrainStroke, tabTrainBadge = makeModeTab(
	0,
	0,
	"⚔️",
	"เทรนนิ่ง",
	"ซ้อมคอมโบและดวล 1v1 ถึง 5v5",
	P.Cyan
)
local tabRpBtn, tabRpStroke, tabRpBadge = makeModeTab(
	0.5,
	8,
	"🏠",
	"August Roleplay",
	"เมืองหลัก • โซน RP & ทำงาน",
	P.Gold
)

-- =========================================================
-- 4) SORT / HIDE FULL / SEARCH BAR
-- =========================================================
local filterRow = UI.new("Frame", {
	LayoutOrder = 3,
	Size = UDim2.new(1, 0, 0, 38),
	BackgroundTransparency = 1,
	Parent = pageScroll,
})

local sortPillBar = UI.new("Frame", {
	Size = UDim2.fromOffset(252, 36),
	BackgroundColor3 = P.Card,
	Parent = filterRow,
}, {
	UI.corner(10),
	UI.stroke(P.CardStroke, 1, 0.25),
	UI.padding(3),
	UI.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 3),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})

local function makeSortBtn(order: number, text: string, width: number)
	return UI.button({
		LayoutOrder = order,
		Size = UDim2.fromOffset(width, 30),
		BackgroundColor3 = P.Card,
		Text = text,
		TextSize = 12,
		TextColor3 = P.Sub,
		Parent = sortPillBar,
	})
end

local sortIdBtn = makeSortBtn(1, "เลขห้อง", 74)
local sortHighBtn = makeSortBtn(2, "คนเยอะสุด", 88)
local sortFreeBtn = makeSortBtn(3, "ว่างมาก", 78)

local hideFullBtn = UI.button({
	Position = UDim2.fromOffset(266, 1),
	Size = UDim2.fromOffset(124, 34),
	BackgroundColor3 = P.Card,
	Text = "☐ ซ่อนห้องเต็ม",
	TextSize = 12,
	TextColor3 = P.Text,
	Parent = filterRow,
})
UI.stroke(P.CardStroke, 1, 0.25).Parent = hideFullBtn

local foundCountLabel = UI.label({
	Position = UDim2.fromOffset(404, 0),
	Size = UDim2.fromOffset(110, 36),
	Text = "พบ 0 ห้อง",
	TextSize = 12,
	Font = UI.FontRegular,
	TextColor3 = P.Sub,
	Parent = filterRow,
})

local searchInput = UI.new("TextBox", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.fromScale(1, 0.5),
	Size = UDim2.fromOffset(268, 36),
	BackgroundColor3 = P.Card,
	Text = "",
	PlaceholderText = "🔍 ค้นหาเลขห้อง หรือชื่อเพื่อน",
	PlaceholderColor3 = P.Sub,
	TextColor3 = P.Text,
	TextSize = 13,
	Font = UI.FontRegular,
	ClearTextOnFocus = false,
	Parent = filterRow,
}, {
	UI.corner(18),
	UI.stroke(P.CardStroke, 1, 0.2),
	UI.new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }),
})

-- =========================================================
-- 5) 5-COLUMN ROOM CARD GRID
-- =========================================================
local grid = UI.new("Frame", {
	LayoutOrder = 4,
	Size = UDim2.fromScale(1, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
	Parent = pageScroll,
}, {
	UI.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(202, 248),
		CellPadding = UDim2.fromOffset(12, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirectionMaxCells = 5,
	}),
})

-- =========================================================
-- 6) MODAL: QUEUE SYSTEM GUI (ภาพ 2)
-- =========================================================
local queueOverlay = UI.new("Frame", {
	Name = "QueueOverlay",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(0, 0, 0),
	BackgroundTransparency = 0.45,
	Visible = false,
	ZIndex = 40,
	Parent = gui,
})

local queueModal = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(440, 290),
	BackgroundColor3 = Color3.fromRGB(12, 16, 28),
	ZIndex = 41,
	Parent = queueOverlay,
}, {
	UI.corner(18),
	UI.stroke(P.Cyan, 2, 0.15),
	UI.padding(22),
})

local qBadge = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0),
	Size = UDim2.fromOffset(156, 26),
	BackgroundColor3 = Color3.fromRGB(16, 44, 62),
	ZIndex = 42,
	Parent = queueModal,
}, {
	UI.corner(13),
	UI.stroke(P.Cyan, 1, 0.3),
})
UI.label({
	Size = UDim2.fromScale(1, 1),
	Text = "QUEUE SYSTEM",
	TextSize = 12,
	TextColor3 = P.Cyan,
	TextXAlignment = Enum.TextXAlignment.Center,
	ZIndex = 43,
	Parent = qBadge,
})

local qSpinner = UI.label({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 36),
	Size = UDim2.fromOffset(44, 40),
	Text = "◐",
	TextSize = 34,
	TextColor3 = P.Cyan,
	TextXAlignment = Enum.TextXAlignment.Center,
	ZIndex = 42,
	Parent = queueModal,
})

local qTitle = UI.label({
	Position = UDim2.fromOffset(0, 82),
	Size = UDim2.new(1, 0, 0, 28),
	Text = "กำลังเข้าเซิร์ฟ...",
	TextSize = 21,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextColor3 = P.Text,
	ZIndex = 42,
	Parent = queueModal,
})

local qInfoBox = UI.new("Frame", {
	Position = UDim2.fromOffset(0, 120),
	Size = UDim2.new(1, 0, 0, 56),
	BackgroundColor3 = P.Bg,
	ZIndex = 42,
	Parent = queueModal,
}, {
	UI.corner(12),
	UI.stroke(P.CardStroke, 1, 0.2),
})

local qPosLabel = UI.label({
	Position = UDim2.fromOffset(0, 8),
	Size = UDim2.new(0.34, 0, 0, 22),
	Text = "1 / 1",
	TextSize = 18,
	TextColor3 = P.Pink,
	TextXAlignment = Enum.TextXAlignment.Center,
	ZIndex = 43,
	Parent = qInfoBox,
})
UI.label({
	Position = UDim2.fromOffset(0, 32),
	Size = UDim2.new(0.34, 0, 0, 16),
	Text = "ลำดับคิว",
	TextSize = 11,
	Font = UI.FontRegular,
	TextColor3 = P.Sub,
	TextXAlignment = Enum.TextXAlignment.Center,
	ZIndex = 43,
	Parent = qInfoBox,
})

local qPlayersLabel = UI.label({
	Position = UDim2.new(0.33, 0, 0, 8),
	Size = UDim2.new(0.34, 0, 0, 22),
	Text = "0/50",
	TextSize = 18,
	TextColor3 = P.Cyan,
	TextXAlignment = Enum.TextXAlignment.Center,
	ZIndex = 43,
	Parent = qInfoBox,
})
UI.label({
	Position = UDim2.new(0.33, 0, 0, 32),
	Size = UDim2.new(0.34, 0, 0, 16),
	Text = "ผู้เล่นในห้อง",
	TextSize = 11,
	Font = UI.FontRegular,
	TextColor3 = P.Sub,
	TextXAlignment = Enum.TextXAlignment.Center,
	ZIndex = 43,
	Parent = qInfoBox,
})

local qTimerLabel = UI.label({
	Position = UDim2.new(0.66, 0, 0, 8),
	Size = UDim2.new(0.34, 0, 0, 22),
	Text = "00:00",
	TextSize = 18,
	TextColor3 = P.Text,
	TextXAlignment = Enum.TextXAlignment.Center,
	ZIndex = 43,
	Parent = qInfoBox,
})
UI.label({
	Position = UDim2.new(0.66, 0, 0, 32),
	Size = UDim2.new(0.34, 0, 0, 16),
	Text = "เวลารอคิว",
	TextSize = 11,
	Font = UI.FontRegular,
	TextColor3 = P.Sub,
	TextXAlignment = Enum.TextXAlignment.Center,
	ZIndex = 43,
	Parent = qInfoBox,
})

local qSub = UI.label({
	Position = UDim2.fromOffset(0, 184),
	Size = UDim2.new(1, 0, 0, 20),
	Text = "เมื่อถึงคิว ระบบจะวาปไปยัง Place ปลายทางอัตโนมัติ",
	TextSize = 12,
	Font = UI.FontRegular,
	TextColor3 = P.Sub,
	TextXAlignment = Enum.TextXAlignment.Center,
	ZIndex = 42,
	Parent = queueModal,
})

local qCancelBtn = UI.button({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 1),
	Size = UDim2.new(1, 0, 0, 42),
	BackgroundColor3 = Color3.fromRGB(72, 22, 34),
	Text = "✕ ยกเลิก (Cancel)",
	TextSize = 15,
	TextColor3 = Color3.fromRGB(255, 168, 182),
	ZIndex = 42,
	Parent = queueModal,
})
UI.stroke(P.Red, 1.2, 0.2).Parent = qCancelBtn
qCancelBtn.Activated:Connect(function()
	LeaveRemote:FireServer()
end)

-- =========================================================
-- 7) MODAL: รายชื่อผู้เล่นในห้อง
-- =========================================================
local rosterOverlay = UI.new("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(0, 0, 0),
	BackgroundTransparency = 0.5,
	Visible = false,
	ZIndex = 35,
	Parent = gui,
})

local rosterModal = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(380, 400),
	BackgroundColor3 = P.Card,
	ZIndex = 36,
	Parent = rosterOverlay,
}, {
	UI.corner(16),
	UI.stroke(P.Cyan, 1.4, 0.25),
	UI.padding(16),
})

local rosterTitle = UI.label({
	Size = UDim2.new(1, -36, 0, 26),
	Text = "รายชื่อผู้เล่น",
	TextSize = 17,
	ZIndex = 37,
	Parent = rosterModal,
})
local rosterClose = UI.button({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.fromScale(1, 0),
	Size = UDim2.fromOffset(28, 28),
	BackgroundColor3 = P.CardAlt,
	Text = "✕",
	TextSize = 13,
	ZIndex = 37,
	Parent = rosterModal,
})
rosterClose.Activated:Connect(function()
	rosterOverlay.Visible = false
end)

local rosterScroll = UI.new("ScrollingFrame", {
	Position = UDim2.fromOffset(0, 38),
	Size = UDim2.new(1, 0, 1, -40),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	ZIndex = 37,
	Parent = rosterModal,
}, {
	UI.new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
})

local function openRoster(city: any)
	rosterTitle.Text = string.format(
		"รายชื่อผู้เล่น • %s (%d/%d)",
		city.Name,
		city.Players + city.Pending,
		city.Max
	)
	for _, ch in rosterScroll:GetChildren() do
		if ch:IsA("Frame") or ch:IsA("TextLabel") then
			ch:Destroy()
		end
	end
	local samples = city.SamplePlayers or {}
	if #samples == 0 then
		UI.label({
			Size = UDim2.new(1, 0, 0, 40),
			Text = "ยังไม่มีรายชื่อผู้เล่นออนไลน์ในห้องนี้",
			TextSize = 13,
			Font = UI.FontRegular,
			TextColor3 = P.Sub,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 38,
			Parent = rosterScroll,
		})
	else
		for idx, sp in samples do
			local row = UI.new("Frame", {
				LayoutOrder = idx,
				Size = UDim2.new(1, -6, 0, 42),
				BackgroundColor3 = P.CardAlt,
				ZIndex = 38,
				Parent = rosterScroll,
			}, { UI.corner(10) })
			UI.new("ImageLabel", {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 6, 0.5, 0),
				Size = UDim2.fromOffset(30, 30),
				BackgroundColor3 = P.Track,
				Image = avatarThumb(sp.id),
				ZIndex = 39,
				Parent = row,
			}, { UI.new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
			UI.label({
				Position = UDim2.fromOffset(44, 0),
				Size = UDim2.new(1, -120, 1, 0),
				Text = sp.name,
				TextSize = 13,
				TextColor3 = P.Text,
				ZIndex = 39,
				Parent = row,
			})
			if sp.isAdmin then
				UI.label({
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -10, 0.5, 0),
					Size = UDim2.fromOffset(66, 20),
					Text = "🛡️ ทีมงาน",
					TextSize = 11,
					TextColor3 = P.Gold,
					TextXAlignment = Enum.TextXAlignment.Right,
					ZIndex = 39,
					Parent = row,
				})
			end
		end
	end
	rosterOverlay.Visible = true
end

-- =========================================================
-- 8) POPUP: Admin Direct PlaceId Warp
-- =========================================================
local warpPopup = UI.new("Frame", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, 0, 0, 58),
	Size = UDim2.fromOffset(320, 102),
	BackgroundColor3 = P.Card,
	Visible = false,
	ZIndex = 32,
	Parent = container,
}, {
	UI.corner(12),
	UI.stroke(P.Purple, 1.3, 0.25),
	UI.padding(12),
})
UI.label({
	Size = UDim2.new(1, -24, 0, 20),
	Text = "🧭 วาปตรงด้วย PlaceId",
	TextSize = 13,
	ZIndex = 33,
	Parent = warpPopup,
})
local warpInput = UI.new("TextBox", {
	Position = UDim2.fromOffset(0, 30),
	Size = UDim2.new(1, -92, 0, 38),
	BackgroundColor3 = P.Bg,
	Text = "",
	PlaceholderText = "กรอกเลข PlaceId...",
	PlaceholderColor3 = P.Sub,
	TextColor3 = P.Text,
	TextSize = 13,
	Font = UI.FontRegular,
	ClearTextOnFocus = false,
	ZIndex = 33,
	Parent = warpPopup,
}, {
	UI.corner(8),
	UI.stroke(P.CardStroke, 1, 0.2),
	UI.new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }),
})
local warpGo = UI.button({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, 0, 0, 30),
	Size = UDim2.fromOffset(84, 38),
	BackgroundColor3 = P.Purple,
	Text = "วาปเลย",
	TextSize = 13,
	ZIndex = 33,
	Parent = warpPopup,
})
warpGo.Activated:Connect(function()
	local raw = (warpInput.Text or ""):gsub("%D", "")
	local id = tonumber(raw)
	if id and id > 0 then
		warpPopup.Visible = false
		DirectWarpRemote:FireServer(id)
	end
end)
warpTopBtn.Activated:Connect(function()
	warpPopup.Visible = not warpPopup.Visible
end)

-- แจ้งเตือน Toast
local toastHolder = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 14),
	Size = UDim2.fromOffset(480, 160),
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
	local col = P.Cyan
	if kind == "success" then
		col = Color3.fromRGB(70, 220, 130)
	elseif kind == "error" then
		col = P.Red
	end
	local frame = UI.new("Frame", {
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = P.Card,
		BackgroundTransparency = 0.04,
		ZIndex = 121,
		Parent = toastHolder,
	}, {
		UI.corner(10),
		UI.stroke(col, 1.4, 0.1),
		UI.label({
			Size = UDim2.new(1, -20, 1, 0),
			Position = UDim2.fromOffset(10, 0),
			Text = text,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
			ZIndex = 122,
		}),
	})
	task.delay(4, function()
		if not frame.Parent then
			return
		end
		TweenService:Create(frame, TweenInfo.new(0.28), { BackgroundTransparency = 1 }):Play()
		task.wait(0.3)
		frame:Destroy()
	end)
end

-- =========================================================
-- RENDER STATE & EVENTS
-- =========================================================
local activeCategory = "Training"
local sortMode = "id" -- "id" | "high" | "free"
local hideFull = false
local searchText = ""
local latestState: any = nil
local queueLocalStart = 0
local lastQueueCityId: number? = nil

local roomCards: { [number]: any } = {}

local function getOrMakeCard(city: any)
	local existing = roomCards[city.Id]
	if existing then
		return existing
	end
	local card = UI.new("Frame", {
		BackgroundColor3 = P.Card,
		BackgroundTransparency = 0.04,
		Parent = grid,
	}, {
		UI.corner(16),
	})
	local st = UI.stroke(P.CardStroke, 1.2, 0.2)
	st.Parent = card

	local nameLbl = UI.label({
		Position = UDim2.fromOffset(14, 12),
		Size = UDim2.fromOffset(106, 22),
		Text = city.Name,
		TextSize = 16,
		TextColor3 = P.Text,
		Parent = card,
	})

	local tagLbl = UI.label({
		Position = UDim2.fromOffset(14, 33),
		Size = UDim2.fromOffset(106, 14),
		Text = city.Tag or "",
		TextSize = 10,
		Font = UI.FontRegular,
		TextColor3 = P.Gold,
		Parent = card,
	})

	local pill = UI.new("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(64, 22),
		BackgroundColor3 = P.Cyan,
		BackgroundTransparency = 0.84,
		Parent = card,
	}, { UI.corner(7) })
	local pillStroke = UI.stroke(P.Cyan, 1, 0.45)
	pillStroke.Parent = pill
	local pillText = UI.label({
		Size = UDim2.fromScale(1, 1),
		Text = "คนน้อย",
		TextSize = 11,
		TextColor3 = P.Cyan,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = pill,
	})

	local gauge = UI.circularGauge(96, 8, P.Card, P.Track, P.Cyan)
	gauge.root.AnchorPoint = Vector2.new(0.5, 0)
	gauge.root.Position = UDim2.new(0.5, 0, 0, 52)
	gauge.root.Parent = card

	-- แถวรูปหัวผู้เล่น
	local avatarRow = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 160),
		Size = UDim2.new(1, -24, 0, 26),
		BackgroundTransparency = 1,
		Parent = card,
	})

	local avatarImgs: { ImageLabel } = {}
	for i = 1, 5 do
		local img = UI.new("ImageLabel", {
			Position = UDim2.fromOffset(8 + (i - 1) * 19, 1),
			Size = UDim2.fromOffset(24, 24),
			BackgroundColor3 = P.Track,
			Visible = false,
			ZIndex = 10 - i,
			Parent = avatarRow,
		}, {
			UI.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
			UI.stroke(P.Card, 1.5, 0),
		})
		avatarImgs[i] = img
	end
	local plusLabel = UI.label({
		Position = UDim2.fromOffset(112, 0),
		Size = UDim2.fromOffset(56, 26),
		Text = "",
		TextSize = 11,
		TextColor3 = P.Text,
		Parent = avatarRow,
	})

	-- ปุ่มล่าง 2 ปุ่ม: รายชื่อ / เข้าร่วม
	local rosterBtn = UI.button({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -12),
		Size = UDim2.new(0.42, -4, 0, 34),
		BackgroundColor3 = P.Bg,
		Text = "รายชื่อ",
		TextSize = 12,
		TextColor3 = P.Text,
		Parent = card,
	})
	UI.stroke(P.CardStroke, 1, 0.2).Parent = rosterBtn

	local joinBtn = UI.button({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -12),
		Size = UDim2.new(0.58, -8, 0, 34),
		BackgroundColor3 = P.CardAlt,
		Text = "เข้าร่วม",
		TextSize = 12,
		TextColor3 = P.Text,
		Parent = card,
	})
	local joinStroke = UI.stroke(P.CardStroke, 1, 0.25)
	joinStroke.Parent = joinBtn

	local entry = {
		cityId = city.Id,
		data = city,
		frame = card,
		stroke = st,
		nameLbl = nameLbl,
		tagLbl = tagLbl,
		pill = pill,
		pillStroke = pillStroke,
		pillText = pillText,
		gauge = gauge,
		avatarImgs = avatarImgs,
		plusLabel = plusLabel,
		rosterBtn = rosterBtn,
		joinBtn = joinBtn,
		joinStroke = joinStroke,
	}

	rosterBtn.Activated:Connect(function()
		openRoster(entry.data)
	end)
	joinBtn.Activated:Connect(function()
		if not latestState then
			return
		end
		local mine = latestState.myQueue
		if mine and mine.cityId == entry.cityId then
			if not mine.teleporting then
				LeaveRemote:FireServer()
			end
		else
			JoinRemote:FireServer(entry.cityId)
		end
	end)

	roomCards[city.Id] = entry
	return entry
end

local function roomStatusStyle(players: number, maxP: number): (string, Color3)
	local ratio = if maxP > 0 then players / maxP else 0
	if players >= maxP then
		return "เต็ม", P.Red
	elseif ratio >= 0.80 then
		return "ใกล้เต็ม", P.Pink
	elseif ratio >= 0.55 then
		return "กำลังดี", P.Purple
	else
		return "คนน้อย", P.Cyan
	end
end

local function findBestCity(cities: { any }, category: string)
	local best = nil
	local bestPlayers = -1
	for _, c in cities do
		if (c.Category or "Roleplay") == category then
			local p = c.Players + c.Pending
			if p < c.Max and p > bestPlayers then
				bestPlayers = p
				best = c
			end
		end
	end
	if not best then
		for _, c in cities do
			if (c.Category or "Roleplay") == category then
				best = c
				break
			end
		end
	end
	return best
end

local render: (state: any) -> ()

local function updateFilterChrome()
	local isTrain = (activeCategory == "Training")
	tabTrainStroke.Color = if isTrain then P.Cyan else P.CardStroke
	tabTrainStroke.Thickness = if isTrain then 1.8 else 1.2
	tabTrainBtn.BackgroundColor3 = if isTrain then Color3.fromRGB(16, 28, 38) else P.Card

	tabRpStroke.Color = if not isTrain then P.Gold else P.CardStroke
	tabRpStroke.Thickness = if not isTrain then 1.8 else 1.2
	tabRpBtn.BackgroundColor3 = if not isTrain then Color3.fromRGB(26, 22, 34) else P.Card

	if isTrain then
		modeStatusText.Text = "● โหมดเทรนนิ่ง เปิดอยู่"
		modeStatusText.TextColor3 = P.Cyan
		heroHeadline.Text =
			"เลือกเซิร์ฟเวอร์เทรนนิ่ง\nที่ต้องการเข้าเล่น"
	else
		modeStatusText.Text = "● August Roleplay เปิดอยู่"
		modeStatusText.TextColor3 = P.Gold
		heroHeadline.Text =
			"เลือกเซิร์ฟเวอร์ Roleplay\nที่ต้องการเข้าเล่น"
	end

	sortIdBtn.BackgroundColor3 = if sortMode == "id" then P.Pink else P.Card
	sortIdBtn.TextColor3 = if sortMode == "id" then Color3.fromRGB(20, 8, 16) else P.Sub
	sortHighBtn.BackgroundColor3 = if sortMode == "high" then P.Pink else P.Card
	sortHighBtn.TextColor3 = if sortMode == "high" then Color3.fromRGB(20, 8, 16) else P.Sub
	sortFreeBtn.BackgroundColor3 = if sortMode == "free" then P.Pink else P.Card
	sortFreeBtn.TextColor3 = if sortMode == "free" then Color3.fromRGB(20, 8, 16) else P.Sub

	hideFullBtn.Text = if hideFull
		then "☑ ซ่อนห้องเต็ม"
		else "☐ ซ่อนห้องเต็ม"
	hideFullBtn.TextColor3 = if hideFull then P.Cyan else P.Text
end

function render(state: any)
	latestState = state
	updateFilterChrome()
	warpTopBtn.Visible = (state.canDirectWarp == true)

	local cities = state.cities or {}
	local totalOnline = 0
	local openRooms = 0
	local trainCount = 0
	local rpCount = 0

	for _, c in cities do
		local p = math.min((c.Players or 0) + (c.Pending or 0), c.Max or 50)
		totalOnline += p
		if p < (c.Max or 50) then
			openRooms += 1
		end
		if (c.Category or "Roleplay") == "Training" then
			trainCount += 1
		else
			rpCount += 1
		end
	end

	totalPlayersNum.Text = UI.formatNumber(totalOnline)
	availRoomsNum.Text = tostring(openRooms)
	tabTrainBadge.Text = string.format("เปิดอยู่ • %d ห้อง", trainCount)
	tabRpBadge.Text = string.format("เปิดอยู่ • %d ห้อง", rpCount)

	if activeCategory == "Training" then
		heroSub.Text = string.format(
			"%d ห้อง ห้องละ 50 คน • ซ้อมคอมโบและดวล 1v1 ถึง 5v5",
			trainCount
		)
	else
		heroSub.Text = string.format(
			"%d ห้อง ห้องละ 50 คน • เมืองหลัก โซน RP & ทำงานดำได้",
			rpCount
		)
	end

	local admins = state.adminsOnline or {}
	if #admins == 0 then
		adminListLabel.Text = "ยังไม่มีทีมงานออนไลน์ในขณะนี้"
		adminListLabel.TextColor3 = P.Sub
	else
		local names = {}
		for i = 1, math.min(#admins, 4) do
			table.insert(names, "🛡️ " .. admins[i].name)
		end
		adminListLabel.Text = table.concat(names, "  •  ")
		adminListLabel.TextColor3 = P.Gold
	end

	local best = findBestCity(cities, activeCategory)
	if best then
		local bp = math.min(best.Players + best.Pending, best.Max)
		bestRoomSub.Text = string.format("%s มี %d/%d คน", best.Name, bp, best.Max)
	end

	-- กรอง & เรียงห้องตามโหมด
	local q = string.lower(searchText)
	local visibleList = {}
	for _, c in cities do
		if (c.Category or "Roleplay") ~= activeCategory then
			continue
		end
		local p = math.min(c.Players + c.Pending, c.Max)
		if hideFull and p >= c.Max then
			continue
		end
		if q ~= "" then
			local match = string.find(string.lower(c.Name), q, 1, true) ~= nil
			if not match and c.SamplePlayers then
				for _, sp in c.SamplePlayers do
					if string.find(string.lower(sp.name), q, 1, true) ~= nil then
						match = true
						break
					end
				end
			end
			if not match then
				continue
			end
		end
		table.insert(visibleList, c)
	end

	table.sort(visibleList, function(a, b)
		local pa = a.Players + a.Pending
		local pb = b.Players + b.Pending
		if sortMode == "high" then
			if pa ~= pb then
				return pa > pb
			end
		elseif sortMode == "free" then
			local fa = a.Max - pa
			local fb = b.Max - pb
			if fa ~= fb then
				return fa > fb
			end
		end
		return a.Id < b.Id
	end)

	foundCountLabel.Text = string.format("พบ %d ห้อง", #visibleList)

	local shownSet: { [number]: boolean } = {}
	local mine = state.myQueue

	for order, c in visibleList do
		shownSet[c.Id] = true
		local entry = getOrMakeCard(c)
		entry.data = c
		entry.frame.Visible = true
		entry.frame.LayoutOrder = order

		local players = math.min(c.Players + c.Pending, c.Max)
		local ratio = if c.Max > 0 then players / c.Max else 0
		local statusText, statusColor = roomStatusStyle(players, c.Max)
		local isMine = (mine ~= nil and mine.cityId == c.Id)

		entry.nameLbl.Text = c.Name
		entry.tagLbl.Text = c.Tag or (if state.mock then "โหมดจำลอง Studio" else "")
		entry.tagLbl.TextColor3 = if c.Tag then P.Gold else P.Sub
		entry.pillText.Text = statusText
		entry.pillText.TextColor3 = statusColor
		entry.pill.BackgroundColor3 = statusColor
		entry.pillStroke.Color = statusColor

		entry.gauge.centerLabel.Text = tostring(players)
		entry.gauge.subLabel.Text = string.format("จาก %d คน", c.Max)
		entry.gauge.setProgress(ratio, statusColor)

		local samples = c.SamplePlayers or {}
		local shownAvatars = 0
		for i = 1, 5 do
			local sp = samples[i]
			if sp then
				entry.avatarImgs[i].Image = avatarThumb(sp.id)
				entry.avatarImgs[i].Visible = true
				shownAvatars += 1
			else
				entry.avatarImgs[i].Visible = false
			end
		end
		local extraCount = math.max(0, players - shownAvatars)
		entry.plusLabel.Text = if extraCount > 0 then ("+" .. tostring(extraCount)) else ""

		-- สถานะการ์ดเมื่อผู้เล่นกำลังเข้า (กรอบฟ้า + ปุ่ม "กำลังเข้า..." แบบภาพ 2!)
		if isMine then
			entry.stroke.Color = P.Cyan
			entry.stroke.Thickness = 2.0
			entry.joinBtn.Text = "กำลังเข้า..."
			entry.joinBtn.BackgroundColor3 = Color3.fromRGB(22, 42, 56)
			entry.joinBtn.TextColor3 = P.Cyan
			entry.joinStroke.Color = P.Cyan
		elseif players >= c.Max then
			entry.stroke.Color = P.CardStroke
			entry.stroke.Thickness = 1.2
			entry.joinBtn.Text = "เข้าคิว"
			entry.joinBtn.BackgroundColor3 = Color3.fromRGB(48, 22, 34)
			entry.joinBtn.TextColor3 = P.Pink
			entry.joinStroke.Color = P.Pink
		elseif statusColor == P.Pink then
			entry.stroke.Color = P.CardStroke
			entry.stroke.Thickness = 1.2
			entry.joinBtn.Text = "เข้าร่วม"
			entry.joinBtn.BackgroundColor3 = P.Pink
			entry.joinBtn.TextColor3 = Color3.fromRGB(20, 8, 16)
			entry.joinStroke.Color = P.Pink
		else
			entry.stroke.Color = P.CardStroke
			entry.stroke.Thickness = 1.2
			entry.joinBtn.Text = "เข้าร่วม"
			entry.joinBtn.BackgroundColor3 = P.CardAlt
			entry.joinBtn.TextColor3 = P.Text
			entry.joinStroke.Color = P.CardStroke
		end
	end

	for id, entry in roomCards do
		if not shownSet[id] then
			entry.frame.Visible = false
		end
	end

	-- อัปเดตหน้า QUEUE SYSTEM GUI (ภาพ 2)
	if mine then
		if lastQueueCityId ~= mine.cityId then
			lastQueueCityId = mine.cityId
			queueLocalStart = os.clock()
		end
		queueOverlay.Visible = true
		local targetCity = nil
		for _, c in cities do
			if c.Id == mine.cityId then
				targetCity = c
				break
			end
		end
		local cName = if targetCity then targetCity.Name else "เซิร์ฟเวอร์"
		local cPlayers = if targetCity then math.min(targetCity.Players + targetCity.Pending, targetCity.Max) else 0
		local cMax = if targetCity then targetCity.Max else 50

		if mine.teleporting then
			qTitle.Text = "ถึงคิวแล้ว! กำลังวาปเข้า " .. cName
			qSub.Text =
				"กำลังเปิดหน้าโหลดและเชื่อมต่อไปยัง Place ปลายทาง..."
			qCancelBtn.Visible = false
		else
			qTitle.Text = "กำลังเข้าเซิร์ฟ " .. cName
			qSub.Text =
				"เมื่อถึงคิว ระบบจะวาปไปยัง Place ปลายทางให้อัตโนมัติ"
			qCancelBtn.Visible = true
		end
		qPosLabel.Text = string.format("%d / %d", mine.position or 1, mine.total or math.max(1, mine.position or 1))
		qPlayersLabel.Text = string.format("%d/%d", cPlayers, cMax)
	else
		lastQueueCityId = nil
		queueOverlay.Visible = false
	end
end

-- Events ปุ่มกรอง/ค้นหา
tabTrainBtn.Activated:Connect(function()
	activeCategory = "Training"
	if latestState then
		render(latestState)
	end
end)
tabRpBtn.Activated:Connect(function()
	activeCategory = "Roleplay"
	if latestState then
		render(latestState)
	end
end)
sortIdBtn.Activated:Connect(function()
	sortMode = "id"
	if latestState then
		render(latestState)
	end
end)
sortHighBtn.Activated:Connect(function()
	sortMode = "high"
	if latestState then
		render(latestState)
	end
end)
sortFreeBtn.Activated:Connect(function()
	sortMode = "free"
	if latestState then
		render(latestState)
	end
end)
hideFullBtn.Activated:Connect(function()
	hideFull = not hideFull
	if latestState then
		render(latestState)
	end
end)
searchInput:GetPropertyChangedSignal("Text"):Connect(function()
	searchText = searchInput.Text or ""
	if latestState then
		render(latestState)
	end
end)
bestRoomBtn.Activated:Connect(function()
	if not latestState then
		return
	end
	local best = findBestCity(latestState.cities or {}, activeCategory)
	if best then
		JoinRemote:FireServer(best.Id)
	end
end)
refreshBtn.Activated:Connect(function()
	RefreshRemote:FireServer()
end)

-- ลูปหมุน spinner และนับเวลารอคิว
local spinFrames = { "◐", "◓", "◑", "◒" }
task.spawn(function()
	local i = 1
	while true do
		task.wait(0.16)
		i = (i % #spinFrames) + 1
		if queueOverlay.Visible then
			qSpinner.Text = spinFrames[i]
			local elapsed = math.max(0, math.floor(os.clock() - queueLocalStart))
			qTimerLabel.Text = string.format("%02d:%02d", math.floor(elapsed / 60), elapsed % 60)
		end
	end
end)

StateRemote.OnClientEvent:Connect(render)
NoticeRemote.OnClientEvent:Connect(function(text, kind)
	toast(text, kind)
end)
TeleportStateRemote.OnClientEvent:Connect(function(status: string, title: string, detail: string?)
	if status == "starting" then
		queueOverlay.Visible = false
		TeleportUI.Show(title, detail, false)
	elseif status == "mock" then
		queueOverlay.Visible = false
		TeleportUI.Show(title, detail, true)
	elseif status == "failed" then
		TeleportUI.Hide()
		toast("วาปไม่สำเร็จ: " .. tostring(detail or title), "error")
	end
end)
