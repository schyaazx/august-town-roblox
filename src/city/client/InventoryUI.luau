--[[
	InventoryUI — คลังสินค้าดีไซน์ใหม่ (ตามภาพ 5)
	- แถบซ้ายแนวตั้ง: ช่องลัด 1-7 (คลิกหรือลากของมาวางได้)
	- หน้าต่างขวาหลัก: "คลังสินค้า" + @username + 4 แท็บกรอง + SEARCH...
	- ตาราง 6x4 มีมุมกรอบ L-bracket สีฟ้า + การ์ดเงินสดสีเขียว "$เงินสด • Give"
	- แถบล่าง: สวิตช์ "รับมอบของ", ปุ่ม "ใช้งาน", ปุ่ม "ส่งให้เพื่อน" (Popup รายชื่อคนใกล้ตัว + จำนวน),
	           ปุ่ม "ทิ้ง", และป้าย AUGUST TOWN
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local ItemDefs = require(ReplicatedStorage.Shared.ItemDefs)
local Net = require(ReplicatedStorage.Shared.Net)
local UI = require(ReplicatedStorage.Shared.UI)
local ClientState = require(script.Parent.ClientState)

local InvAction = Net.Event("InvAction")
local LocalPlayer = Players.LocalPlayer

local InventoryUI = {}

local C = {
	Bg = Color3.fromRGB(10, 19, 32),
	Cell = Color3.fromRGB(15, 28, 46),
	CellHover = Color3.fromRGB(22, 42, 66),
	Border = Color3.fromRGB(82, 168, 224),
	BorderDim = Color3.fromRGB(42, 74, 108),
	Cyan = Color3.fromRGB(110, 206, 255),
	CyanBtn = Color3.fromRGB(102, 186, 238),
	Green = Color3.fromRGB(108, 236, 138),
	Gold = Color3.fromRGB(246, 206, 98),
	DropBg = Color3.fromRGB(68, 20, 34),
	DropStroke = Color3.fromRGB(190, 68, 88),
	Text = Color3.fromRGB(238, 245, 255),
	Sub = Color3.fromRGB(142, 168, 198),
}

local function addCornerBrackets(parent: Instance, color: Color3, len: number, thick: number, z: number)
	local specs = {
		{ Vector2.new(0, 0), UDim2.fromOffset(0, 0), len, thick },
		{ Vector2.new(0, 0), UDim2.fromOffset(0, 0), thick, len },
		{ Vector2.new(1, 0), UDim2.fromScale(1, 0), len, thick },
		{ Vector2.new(1, 0), UDim2.fromScale(1, 0), thick, len },
		{ Vector2.new(0, 1), UDim2.fromScale(0, 1), len, thick },
		{ Vector2.new(0, 1), UDim2.fromScale(0, 1), thick, len },
		{ Vector2.new(1, 1), UDim2.fromScale(1, 1), len, thick },
		{ Vector2.new(1, 1), UDim2.fromScale(1, 1), thick, len },
	}
	for _, s in specs do
		UI.new("Frame", {
			AnchorPoint = s[1],
			Position = s[2],
			Size = UDim2.fromOffset(s[3], s[4]),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			ZIndex = z,
			Parent = parent,
		})
	end
end

function InventoryUI.Init(screen: ScreenGui)
	local selectedSlot: number? = nil
	local selectedMoney = false
	local moveMode = false
	local filterCat = "All" -- "All" | "Consumable" | "Misc" | "Weapon"
	local searchQuery = ""
	local allowReceive = LocalPlayer:GetAttribute("AllowReceiveItems") ~= false

	-- Wrapper กลางจอ (รองรับ UIScale บนจอเล็ก/มือถือ)
	local root = UI.new("Frame", {
		Name = "InventoryRoot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.49),
		Size = UDim2.fromOffset(768, 466),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 20,
		Parent = screen,
	})

	local uiScale = Instance.new("UIScale")
	uiScale.Parent = root
	local function updateScale()
		local vp = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		local s = math.min(1, (vp.X - 24) / 768, (vp.Y - 48) / 466)
		uiScale.Scale = math.max(0.55, s)
	end
	updateScale()
	if Workspace.CurrentCamera then
		Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	-- =========================================================
	-- 1) LEFT PANEL: ช่องลัดแนวตั้ง 1-7
	-- =========================================================
	local quickPanel = UI.new("Frame", {
		Name = "QuickPanel",
		Size = UDim2.fromOffset(92, 466),
		BackgroundColor3 = C.Bg,
		BackgroundTransparency = 0.08,
		ZIndex = 21,
		Parent = root,
	}, {
		UI.corner(12),
		UI.stroke(C.Border, 1.5, 0.25),
		UI.padding(6),
		UI.new("UIListLayout", {
			Padding = UDim.new(0, 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	type QuickCell = {
		btn: TextButton,
		stroke: UIStroke,
		badge: TextLabel,
		icon: TextLabel,
		name: TextLabel,
	}
	local quickCells: { QuickCell } = {}

	-- =========================================================
	-- 2) RIGHT PANEL: หน้าต่างหลัก "คลังสินค้า"
	-- =========================================================
	local mainPanel = UI.new("Frame", {
		Name = "MainInventoryPanel",
		Position = UDim2.fromOffset(104, 0),
		Size = UDim2.fromOffset(664, 466),
		BackgroundColor3 = C.Bg,
		BackgroundTransparency = 0.08,
		ZIndex = 21,
		Parent = root,
	}, {
		UI.corner(14),
		UI.stroke(C.Border, 1.5, 0.25),
		UI.padding(14),
	})

	-- Header: Badge + ชื่อ "คลังสินค้า" + @username
	local brandMini = UI.new("Frame", {
		Size = UDim2.fromOffset(42, 38),
		BackgroundColor3 = Color3.fromRGB(16, 40, 68),
		ZIndex = 22,
		Parent = mainPanel,
	}, {
		UI.corner(9),
		UI.stroke(C.Cyan, 1.2, 0.25),
	})
	UI.label({
		Size = UDim2.fromScale(1, 1),
		Text = "AT",
		TextSize = 15,
		TextColor3 = C.Cyan,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 23,
		Parent = brandMini,
	})

	UI.label({
		Position = UDim2.fromOffset(52, 0),
		Size = UDim2.fromOffset(150, 22),
		Text = "คลังสินค้า",
		TextSize = 18,
		TextColor3 = C.Text,
		ZIndex = 22,
		Parent = mainPanel,
	})
	UI.label({
		Position = UDim2.fromOffset(52, 21),
		Size = UDim2.fromOffset(150, 16),
		Text = "@" .. LocalPlayer.Name,
		TextSize = 11,
		Font = UI.FontRegular,
		TextColor3 = C.Sub,
		ZIndex = 22,
		Parent = mainPanel,
	})

	-- แท็บหมวดหมู่ 4 ปุ่มตรงกลาง
	local tabBar = UI.new("Frame", {
		Position = UDim2.fromOffset(212, 2),
		Size = UDim2.fromOffset(176, 36),
		BackgroundTransparency = 1,
		ZIndex = 22,
		Parent = mainPanel,
	}, {
		UI.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	local catDefs = {
		{ id = "All", icon = "⊞" },
		{ id = "Consumable", icon = "🩹" },
		{ id = "Misc", icon = "💵" },
		{ id = "Weapon", icon = "🗡️" },
	}
	local catButtons: { [string]: { btn: TextButton, stroke: UIStroke } } = {}

	-- Search bar + Close button
	local searchBox = UI.new("TextBox", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -36, 0, 2),
		Size = UDim2.fromOffset(194, 34),
		BackgroundColor3 = Color3.fromRGB(6, 13, 24),
		Text = "",
		PlaceholderText = "SEARCH...   🔍",
		PlaceholderColor3 = C.Sub,
		TextColor3 = C.Text,
		TextSize = 12,
		Font = UI.FontRegular,
		ClearTextOnFocus = false,
		ZIndex = 22,
		Parent = mainPanel,
	}, {
		UI.corner(8),
		UI.stroke(C.BorderDim, 1.1, 0.2),
		UI.new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }),
	})

	local closeBtn = UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 2),
		Size = UDim2.fromOffset(30, 34),
		BackgroundColor3 = C.Cell,
		Text = "✕",
		TextSize = 14,
		TextColor3 = C.Text,
		ZIndex = 22,
		Parent = mainPanel,
	})
	closeBtn.Activated:Connect(function()
		ClientState.SetPanel(nil)
	end)

	-- กรอบตาราง 6x4 พร้อมมุม L-Bracket สีฟ้า
	local gridWrap = UI.new("Frame", {
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 1, -104),
		BackgroundColor3 = Color3.fromRGB(7, 15, 26),
		BackgroundTransparency = 0.25,
		ZIndex = 22,
		Parent = mainPanel,
	}, {
		UI.corner(8),
		UI.padding(8),
	})
	addCornerBrackets(gridWrap, C.Cyan, 14, 2, 26)

	local gridScroll = UI.new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.BorderDim,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 23,
		Parent = gridWrap,
	}, {
		UI.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(96, 76),
			CellPadding = UDim2.fromOffset(8, 7),
			SortOrder = Enum.SortOrder.LayoutOrder,
			FillDirectionMaxCells = 6,
		}),
	})

	-- =========================================================
	-- 3) BOTTOM BAR (รับมอบของ / ใช้งาน / ส่งให้เพื่อน / ทิ้ง / AUGUST TOWN)
	-- =========================================================
	local bottomBar = UI.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 42),
		BackgroundTransparency = 1,
		ZIndex = 22,
		Parent = mainPanel,
	})

	-- สวิตช์ "รับมอบของ"
	local toggleBtn = UI.new("TextButton", {
		Position = UDim2.fromOffset(0, 5),
		Size = UDim2.fromOffset(128, 32),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 23,
		Parent = bottomBar,
	})
	local toggleTrack = UI.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(42, 22),
		BackgroundColor3 = C.CyanBtn,
		ZIndex = 23,
		Parent = toggleBtn,
	}, {
		UI.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UI.stroke(C.Cyan, 1, 0.35),
	})
	local toggleKnob = UI.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 22, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 24,
		Parent = toggleTrack,
	}, {
		UI.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})
	UI.label({
		Position = UDim2.fromOffset(50, 0),
		Size = UDim2.fromOffset(78, 32),
		Text = "รับมอบของ",
		TextSize = 12,
		TextColor3 = C.Text,
		ZIndex = 23,
		Parent = toggleBtn,
	})

	local useBtn = UI.button({
		Position = UDim2.fromOffset(142, 3),
		Size = UDim2.fromOffset(92, 36),
		BackgroundColor3 = C.CyanBtn,
		Text = "ใช้งาน",
		TextSize = 13,
		TextColor3 = Color3.fromRGB(10, 24, 38),
		ZIndex = 23,
		Parent = bottomBar,
	})

	local giveBtn = UI.button({
		Position = UDim2.fromOffset(244, 3),
		Size = UDim2.fromOffset(96, 36),
		BackgroundColor3 = C.Cell,
		Text = "ส่งให้เพื่อน",
		TextSize = 12,
		TextColor3 = C.Text,
		ZIndex = 23,
		Parent = bottomBar,
	})
	UI.stroke(C.BorderDim, 1, 0.15).Parent = giveBtn

	local dropBtn = UI.button({
		Position = UDim2.fromOffset(350, 3),
		Size = UDim2.fromOffset(74, 36),
		BackgroundColor3 = C.DropBg,
		Text = "ทิ้ง",
		TextSize = 13,
		TextColor3 = Color3.fromRGB(255, 166, 180),
		ZIndex = 23,
		Parent = bottomBar,
	})
	UI.stroke(C.DropStroke, 1.1, 0.15).Parent = dropBtn

	local brandPlate = UI.new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(186, 34),
		BackgroundColor3 = Color3.fromRGB(6, 13, 24),
		ZIndex = 23,
		Parent = bottomBar,
	}, {
		UI.corner(8),
		UI.stroke(C.BorderDim, 1.1, 0.25),
	})
	UI.label({
		Size = UDim2.fromScale(1, 1),
		Text = "A U G U S T   T O W N",
		TextSize = 11,
		TextColor3 = C.Sub,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 24,
		Parent = brandPlate,
	})

	-- =========================================================
	-- 4) POPUP ส่งให้เพื่อน (Nearby players + Qty)
	-- =========================================================
	local givePopup = UI.new("Frame", {
		Name = "GivePopup",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(300, 260),
		BackgroundColor3 = C.Bg,
		Visible = false,
		ZIndex = 40,
		Parent = mainPanel,
	}, {
		UI.corner(12),
		UI.stroke(C.Cyan, 1.5, 0.15),
		UI.padding(12),
	})
	local giveTitle = UI.label({
		Size = UDim2.new(1, -30, 0, 22),
		Text = "ส่งของให้เพื่อนใกล้ตัว",
		TextSize = 14,
		ZIndex = 41,
		Parent = givePopup,
	})
	local giveClose = UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(24, 24),
		BackgroundColor3 = C.Cell,
		Text = "✕",
		TextSize = 12,
		ZIndex = 41,
		Parent = givePopup,
	})
	giveClose.Activated:Connect(function()
		givePopup.Visible = false
	end)

	local qtyInput = UI.new("TextBox", {
		Position = UDim2.fromOffset(0, 28),
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundColor3 = Color3.fromRGB(6, 13, 24),
		Text = "1",
		PlaceholderText = "จำนวนที่จะส่ง...",
		TextColor3 = C.Text,
		TextSize = 13,
		ZIndex = 41,
		Parent = givePopup,
	}, {
		UI.corner(7),
		UI.stroke(C.BorderDim, 1, 0.25),
		UI.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
	})

	local nearbyScroll = UI.new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 66),
		Size = UDim2.new(1, 0, 1, -68),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 41,
		Parent = givePopup,
	}, {
		UI.new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	-- =========================================================
	-- BUILD CELLS & REFRESH
	-- =========================================================
	local refresh: () -> ()

	local function handleSlotClick(slotIdx: number)
		selectedMoney = false
		if selectedSlot and moveMode and selectedSlot ~= slotIdx then
			InvAction:FireServer("Swap", selectedSlot, slotIdx)
			selectedSlot = slotIdx
			moveMode = false
			refresh()
			return
		end
		if selectedSlot == slotIdx then
			moveMode = not moveMode
		else
			selectedSlot = slotIdx
			moveMode = false
		end
		refresh()
	end

	-- Drag state (ลากวางระหว่างช่องกระเป๋า & ช่องลัด 1-7)
	local dragFromSlot: number? = nil
	local dragGhost = UI.new("TextLabel", {
		Size = UDim2.fromOffset(56, 56),
		BackgroundColor3 = C.CellHover,
		BackgroundTransparency = 0.2,
		Text = "",
		TextSize = 24,
		Visible = false,
		ZIndex = 60,
		Parent = screen,
	}, {
		UI.corner(10),
		UI.stroke(C.Cyan, 1.5, 0.1),
	})

	local function isInside(guiObj: GuiObject, pos: Vector2): boolean
		local ap = guiObj.AbsolutePosition
		local sz = guiObj.AbsoluteSize
		return pos.X >= ap.X and pos.X <= ap.X + sz.X and pos.Y >= ap.Y and pos.Y <= ap.Y + sz.Y
	end

	local gridCells: { [number]: TextButton } = {}

	UserInputService.InputChanged:Connect(function(input)
		if
			dragFromSlot
			and (
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			dragGhost.Position = UDim2.fromOffset(input.Position.X - 28, input.Position.Y - 28)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if not dragFromSlot then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			local src = dragFromSlot
			dragFromSlot = nil
			dragGhost.Visible = false
			local dropPos = Vector2.new(input.Position.X, input.Position.Y)
			for i = 1, Config.Player.HotbarSlots do
				if isInside(quickCells[i].btn, dropPos) then
					if src ~= i then
						InvAction:FireServer("Swap", src, i)
						selectedSlot = i
					end
					return
				end
			end
			for slotIdx, btn in gridCells do
				if btn.Parent and isInside(btn, dropPos) then
					if src ~= slotIdx then
						InvAction:FireServer("Swap", src, slotIdx)
						selectedSlot = slotIdx
					end
					return
				end
			end
		end
	end)

	-- สร้าง Left Quick-Slots 1..7
	for i = 1, Config.Player.HotbarSlots do
		local btn = UI.new("TextButton", {
			LayoutOrder = i,
			Size = UDim2.new(1, 0, 0, 60),
			BackgroundColor3 = C.Cell,
			Text = "",
			AutoButtonColor = true,
			ZIndex = 22,
			Parent = quickPanel,
		}, { UI.corner(8) })
		local st = UI.stroke(C.BorderDim, 1.1, 0.25)
		st.Parent = btn

		UI.label({
			Position = UDim2.fromOffset(5, 2),
			Size = UDim2.fromOffset(18, 13),
			Text = tostring(i),
			TextSize = 10,
			TextColor3 = C.Cyan,
			ZIndex = 23,
			Parent = btn,
		})
		local badge = UI.label({
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -4, 0, 2),
			Size = UDim2.fromOffset(48, 13),
			Text = "",
			TextSize = 9,
			TextColor3 = C.Gold,
			TextXAlignment = Enum.TextXAlignment.Right,
			ZIndex = 23,
			Parent = btn,
		})
		local icon = UI.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.48),
			Size = UDim2.fromOffset(36, 26),
			Text = "",
			TextSize = 21,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 23,
			Parent = btn,
		})
		local name = UI.label({
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -2),
			Size = UDim2.new(1, -6, 0, 12),
			Text = "",
			TextSize = 9,
			Font = UI.FontRegular,
			TextColor3 = C.Text,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 23,
			Parent = btn,
		})

		btn.Activated:Connect(function()
			handleSlotClick(i)
		end)
		quickCells[i] = { btn = btn, stroke = st, badge = badge, icon = icon, name = name }
	end

	-- สร้าง 4 แท็บหมวดหมู่
	for idx, cd in catDefs do
		local btn = UI.new("TextButton", {
			LayoutOrder = idx,
			Size = UDim2.fromOffset(38, 34),
			BackgroundColor3 = C.Cell,
			Text = cd.icon,
			TextSize = 16,
			TextColor3 = C.Text,
			ZIndex = 22,
			Parent = tabBar,
		}, { UI.corner(8) })
		local st = UI.stroke(C.BorderDim, 1, 0.25)
		st.Parent = btn
		btn.Activated:Connect(function()
			filterCat = cd.id
			refresh()
		end)
		catButtons[cd.id] = { btn = btn, stroke = st }
	end

	toggleBtn.Activated:Connect(function()
		allowReceive = not allowReceive
		InvAction:FireServer("SetAllowReceive", allowReceive)
		refresh()
	end)

	useBtn.Activated:Connect(function()
		if not selectedSlot then
			return
		end
		local slot = ClientState.inv[tostring(selectedSlot)]
		local def = slot and ItemDefs[slot.Id]
		if not slot or not def then
			return
		end
		if def.Type == "Weapon" then
			InvAction:FireServer("Equip", selectedSlot)
		else
			InvAction:FireServer("Use", selectedSlot)
		end
	end)

	dropBtn.Activated:Connect(function()
		if not selectedSlot then
			return
		end
		local slot = ClientState.inv[tostring(selectedSlot)]
		if not slot then
			return
		end
		InvAction:FireServer("Drop", selectedSlot, 1)
	end)

	giveBtn.Activated:Connect(function()
		if not selectedMoney and (not selectedSlot or not ClientState.inv[tostring(selectedSlot)]) then
			return
		end
		givePopup.Visible = not givePopup.Visible
		if not givePopup.Visible then
			return
		end
		for _, ch in nearbyScroll:GetChildren() do
			if ch:IsA("TextButton") or ch:IsA("TextLabel") then
				ch:Destroy()
			end
		end
		if selectedMoney then
			giveTitle.Text = "💵 ส่งเงินสดให้เพื่อนใกล้ตัว"
			qtyInput.Text = "500"
		else
			local sl = selectedSlot and ClientState.inv[tostring(selectedSlot)]
			local d = sl and ItemDefs[sl.Id]
			giveTitle.Text = "ส่ง " .. (if d then d.Name else "ไอเทม") .. " ให้เพื่อน"
			qtyInput.Text = "1"
		end

		local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local found = 0
		for _, p in Players:GetPlayers() do
			if p ~= LocalPlayer and p.Character then
				local r = p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if myRoot and r and (myRoot.Position - r.Position).Magnitude <= 22 then
					found += 1
					local b = UI.button({
						LayoutOrder = found,
						Size = UDim2.new(1, -4, 0, 34),
						BackgroundColor3 = C.Cell,
						Text = "ส่งให้ " .. p.DisplayName .. " (@" .. p.Name .. ")",
						TextSize = 12,
						ZIndex = 42,
						Parent = nearbyScroll,
					})
					b.Activated:Connect(function()
						local amt = math.max(1, math.floor(tonumber(qtyInput.Text) or 1))
						if selectedMoney then
							InvAction:FireServer("Give", p.UserId, "Money", amt)
						elseif selectedSlot then
							InvAction:FireServer("Give", p.UserId, selectedSlot, amt)
						end
						givePopup.Visible = false
					end)
				end
			end
		end
		if found == 0 then
			UI.label({
				Size = UDim2.new(1, 0, 0, 38),
				Text = "ไม่มีผู้เล่นอยู่ใกล้ตัวในระยะ 20 ม.",
				TextSize = 12,
				Font = UI.FontRegular,
				TextColor3 = C.Sub,
				TextXAlignment = Enum.TextXAlignment.Center,
				ZIndex = 42,
				Parent = nearbyScroll,
			})
		end
	end)

	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		searchQuery = searchBox.Text or ""
		refresh()
	end)

	function refresh()
		-- อัปเดตสวิตช์รับมอบของ
		toggleTrack.BackgroundColor3 = if allowReceive then C.CyanBtn else Color3.fromRGB(36, 48, 66)
		toggleKnob.Position = if allowReceive then UDim2.new(0, 22, 0.5, 0) else UDim2.new(0, 4, 0.5, 0)

		-- อัปเดตปุ่มหมวดหมู่
		for id, ref in catButtons do
			local active = (filterCat == id)
			ref.btn.BackgroundColor3 = if active then Color3.fromRGB(22, 48, 76) else C.Cell
			ref.stroke.Color = if active then C.Cyan else C.BorderDim
			ref.stroke.Thickness = if active then 1.6 else 1
		end

		-- อัปเดตแถบซ้าย Quick-Slots 1..7
		for i = 1, Config.Player.HotbarSlots do
			local qc = quickCells[i]
			local slot = ClientState.inv[tostring(i)]
			local def = slot and ItemDefs[slot.Id]
			local isEq = slot and def and def.Type == "Weapon" and ClientState.equipped == slot.Id
			local isSel = (not selectedMoney and selectedSlot == i)
			if slot and def then
				qc.icon.Text = def.Icon
				qc.name.Text = def.Name
				qc.badge.Text = if def.Permanent
					then "ถาวร"
					else (tostring(slot.Count) .. "/" .. tostring(def.Stack))
			else
				qc.icon.Text = ""
				qc.name.Text = ""
				qc.badge.Text = ""
			end
			if isSel then
				qc.stroke.Color = if moveMode then C.Gold else C.Cyan
				qc.stroke.Thickness = 2
			elseif isEq then
				qc.stroke.Color = C.Green
				qc.stroke.Thickness = 1.8
			else
				qc.stroke.Color = C.BorderDim
				qc.stroke.Thickness = 1.1
			end
		end

		-- อัปเดตตารางหลัก 6x4
		for _, ch in gridScroll:GetChildren() do
			if ch:IsA("TextButton") then
				ch:Destroy()
			end
		end
		table.clear(gridCells)

		local q = string.lower(searchQuery)
		local order = 0

		-- การ์ดเงินสดสีเขียว ("$เงินสด • Give")
		local showCash = (filterCat == "All" or filterCat == "Misc")
			and (q == "" or string.find("เงินสด money give cash", q, 1, true) ~= nil)
		if showCash then
			order += 1
			local cashBtn = UI.new("TextButton", {
				LayoutOrder = order,
				BackgroundColor3 = Color3.fromRGB(16, 40, 34),
				Text = "",
				AutoButtonColor = true,
				ZIndex = 24,
				Parent = gridScroll,
			}, {
				UI.corner(8),
				UI.stroke(
					if selectedMoney then C.Green else Color3.fromRGB(52, 132, 86),
					if selectedMoney then 2 else 1.2,
					0.15
				),
			})
			UI.label({
				Position = UDim2.fromOffset(0, 4),
				Size = UDim2.new(1, 0, 0, 15),
				Text = "$" .. UI.formatNumber(ClientState.money),
				TextSize = 11,
				TextColor3 = C.Green,
				TextXAlignment = Enum.TextXAlignment.Center,
				ZIndex = 25,
				Parent = cashBtn,
			})
			UI.label({
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.49),
				Size = UDim2.fromOffset(44, 30),
				Text = "💵",
				TextSize = 26,
				TextXAlignment = Enum.TextXAlignment.Center,
				ZIndex = 25,
				Parent = cashBtn,
			})
			UI.label({
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -4),
				Size = UDim2.new(1, -6, 0, 14),
				Text = "เงินสด • Give",
				TextSize = 10,
				TextColor3 = C.Green,
				TextXAlignment = Enum.TextXAlignment.Center,
				ZIndex = 25,
				Parent = cashBtn,
			})
			cashBtn.Activated:Connect(function()
				selectedMoney = true
				selectedSlot = nil
				moveMode = false
				refresh()
			end)
		end

		for i = 1, Config.Player.InventorySlots do
			local slot = ClientState.inv[tostring(i)]
			local def = slot and ItemDefs[slot.Id]
			local matchesFilter = false
			if slot and def then
				local cat = def.Category or def.Type
				matchesFilter = (filterCat == "All" or cat == filterCat)
				if matchesFilter and q ~= "" then
					matchesFilter = string.find(string.lower(def.Name), q, 1, true) ~= nil
						or string.find(string.lower(slot.Id), q, 1, true) ~= nil
				end
			elseif filterCat == "All" and q == "" then
				matchesFilter = true -- แสดงช่องว่างให้ครบตาราง 6x4 สวยงาม
			end

			if not matchesFilter then
				continue
			end

			order += 1
			local isSel = (not selectedMoney and selectedSlot == i)
			local isEq = slot and def and def.Type == "Weapon" and ClientState.equipped == slot.Id
			local cellBtn = UI.new("TextButton", {
				LayoutOrder = order,
				BackgroundColor3 = if isSel then C.CellHover else C.Cell,
				Text = "",
				AutoButtonColor = true,
				ZIndex = 24,
				Parent = gridScroll,
			}, {
				UI.corner(8),
				UI.stroke(
					if isSel then (if moveMode then C.Gold else C.Cyan) elseif isEq then C.Green else C.BorderDim,
					if isSel then 2 else 1.1,
					0.2
				),
			})
			gridCells[i] = cellBtn

			if i <= Config.Player.HotbarSlots then
				UI.label({
					Position = UDim2.fromOffset(5, 3),
					Size = UDim2.fromOffset(22, 12),
					Text = "#" .. tostring(i),
					TextSize = 9,
					TextColor3 = C.Cyan,
					ZIndex = 25,
					Parent = cellBtn,
				})
			end

			if slot and def then
				UI.label({
					Position = UDim2.fromOffset(0, 4),
					Size = UDim2.new(1, 0, 0, 13),
					Text = if def.Permanent
						then "ถาวร"
						else (tostring(slot.Count) .. "/" .. tostring(def.Stack)),
					TextSize = 10,
					TextColor3 = if def.Permanent then C.Gold else C.Sub,
					TextXAlignment = Enum.TextXAlignment.Center,
					ZIndex = 25,
					Parent = cellBtn,
				})
				UI.label({
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.49),
					Size = UDim2.fromOffset(42, 30),
					Text = def.Icon,
					TextSize = 24,
					TextXAlignment = Enum.TextXAlignment.Center,
					ZIndex = 25,
					Parent = cellBtn,
				})
				UI.label({
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.new(0.5, 0, 1, -4),
					Size = UDim2.new(1, -6, 0, 14),
					Text = def.Name,
					TextSize = 10,
					Font = UI.FontRegular,
					TextColor3 = C.Text,
					TextXAlignment = Enum.TextXAlignment.Center,
					TextTruncate = Enum.TextTruncate.AtEnd,
					ZIndex = 25,
					Parent = cellBtn,
				})

				cellBtn.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 then
						dragFromSlot = i
						dragGhost.Text = def.Icon
						dragGhost.Position = UDim2.fromOffset(input.Position.X - 28, input.Position.Y - 28)
						dragGhost.Visible = true
					end
				end)
			end

			cellBtn.Activated:Connect(function()
				handleSlotClick(i)
			end)
		end

		-- สถานะปุ่ม "ใช้งาน" / "ทิ้ง"
		local selSlot = selectedSlot and ClientState.inv[tostring(selectedSlot)]
		local selDef = selSlot and ItemDefs[selSlot.Id]
		if selSlot and selDef then
			useBtn.Text = if selDef.Type == "Weapon"
				then (if ClientState.equipped == selSlot.Id then "เก็บ" else "ใช้งาน")
				else "ใช้งาน"
			useBtn.BackgroundColor3 = C.CyanBtn
			useBtn.TextColor3 = Color3.fromRGB(10, 24, 38)
			dropBtn.Visible = true
		else
			useBtn.Text = "ใช้งาน"
			useBtn.BackgroundColor3 = Color3.fromRGB(40, 62, 86)
			useBtn.TextColor3 = C.Sub
			dropBtn.Visible = not selectedMoney
		end
	end

	ClientState.Changed:Connect(function(what)
		if what == "inv" then
			refresh()
		elseif what == "panel" then
			local open = (ClientState.openPanel == "inventory")
			root.Visible = open
			if not open then
				moveMode = false
				givePopup.Visible = false
				dragFromSlot = nil
				dragGhost.Visible = false
			else
				refresh()
			end
		end
	end)
end

return InventoryUI
