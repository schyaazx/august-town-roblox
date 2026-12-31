--[[
	HUD — หน้าจอหลักสไตล์ FiveM
	- มุมซ้ายล่าง : ชื่อ + เลขประจำตัว, เงินสด, หลอดเลือด, หลอดเกราะ
	- มุมขวาบน  : ชื่อเซิร์ฟ + จำนวนคน x/Max + ปุ่มกระเป๋า / ท่าทาง / เมนู
	- ล่างกลาง  : ช่องลัด 1-5 (กดคลิกหรือแตะได้ทั้ง PC และมือถือ)
	- กลางจอ    : หลอดกำลังใช้ไอเทม, หน้าจอล้ม/รอชุบ/ไปโรงพยาบาล, หน้าต่างท่าทาง และเมนูช่วยเหลือ
	- ขวากลาง   : แจ้งเตือน (Toast)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local ItemDefs = require(ReplicatedStorage.Shared.ItemDefs)
local Net = require(ReplicatedStorage.Shared.Net)
local UI = require(ReplicatedStorage.Shared.UI)
local ClientState = require(script.Parent.ClientState)
local CombatController = require(script.Parent.CombatController)

local T = UI.Theme
local LocalPlayer = Players.LocalPlayer

local HUD = {}

local function playUiSound(id: string, volume: number?)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.45
	s.Parent = SoundService
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
end

function HUD.Init(screen: ScreenGui)
	-- =========================================================
	-- 1) แถบข้อมูลเซิร์ฟ + ปุ่มลัด (มุมขวาบน)
	-- =========================================================
	local topRight = UI.new("Frame", {
		Name = "TopRight",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 14),
		Size = UDim2.fromOffset(330, 82),
		BackgroundTransparency = 1,
		Parent = screen,
	})

	local serverCard = UI.new("TextButton", {
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = T.Panel,
		BackgroundTransparency = 0.12,
		Text = "",
		AutoButtonColor = true,
		Parent = topRight,
	}, {
		UI.corner(10),
		UI.stroke(T.Stroke, 1, 0.25),
		UI.padding(10),
	})
	serverCard.Activated:Connect(function()
		playUiSound(Config.Sounds.Click, 0.35)
		ClientState.TogglePanel("servers")
	end)

	local serverTitle = UI.label({
		Size = UDim2.fromScale(0.68, 1),
		Text = Config.GameName,
		TextSize = 14,
		TextColor3 = T.Text,
		Parent = serverCard,
	})

	local playerCountLabel = UI.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromScale(0.32, 1),
		Text = "0/50 คน",
		TextSize = 13,
		TextColor3 = T.Green,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = serverCard,
	})

	local quickRow = UI.new("Frame", {
		Position = UDim2.fromOffset(0, 44),
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
		Parent = topRight,
	}, {
		UI.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	local function makeTopBtn(order: number, text: string, panelName: string, width: number?)
		local btn = UI.button({
			LayoutOrder = order,
			Size = UDim2.fromOffset(width or 102, 34),
			BackgroundColor3 = T.PanelLight,
			Text = text,
			TextSize = 13,
			Parent = quickRow,
		})
		UI.stroke(T.Stroke, 1, 0.3).Parent = btn
		btn.Activated:Connect(function()
			playUiSound(Config.Sounds.Click, 0.35)
			ClientState.TogglePanel(panelName)
		end)
		return btn
	end

	local adminTopBtn = makeTopBtn(0, "🛡️ แอดมิน [F2]", "admin", 112)
	adminTopBtn.Visible = false
	local serversTopBtn = makeTopBtn(1, "🌐 เซิร์ฟ [M]", "servers", 96)
	local invTopBtn = makeTopBtn(2, "🎒 กระเป๋า [I]", "inventory", 104)
	local emoteTopBtn = makeTopBtn(3, "💃 ท่าทาง [X]", "emote", 102)
	local menuTopBtn = makeTopBtn(4, "⚙️ เมนู", "menu", 84)

	local function updateAdminVisibility()
		local isAdmin = LocalPlayer:GetAttribute("IsAdmin") == true
		adminTopBtn.Visible = isAdmin
		topRight.Size = UDim2.fromOffset(if isAdmin then 522 else 404, 82)
	end
	LocalPlayer:GetAttributeChangedSignal("IsAdmin"):Connect(updateAdminVisibility)
	updateAdminVisibility()

	-- =========================================================
	-- 2) การ์ดสถานะผู้เล่น: ชื่อ, เงิน, เลือด, เกราะ (มุมซ้ายล่าง)
	-- =========================================================
	local statusCard = UI.new("Frame", {
		Name = "StatusCard",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -16),
		Size = UDim2.fromOffset(270, 114),
		BackgroundColor3 = T.Panel,
		BackgroundTransparency = 0.12,
		Parent = screen,
	}, {
		UI.corner(12),
		UI.stroke(T.Stroke, 1, 0.2),
		UI.padding(12),
	})

	UI.label({
		Size = UDim2.new(0.6, 0, 0, 20),
		Text = LocalPlayer.DisplayName .. "  #" .. tostring(LocalPlayer.UserId % 1000),
		TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = statusCard,
	})

	local moneyLabel = UI.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.45, 0, 0, 20),
		Text = "$0",
		TextSize = 15,
		TextColor3 = T.Green,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = statusCard,
	})

	local function makeBar(yOffset: number, icon: string, fillColor: Color3)
		local row = UI.new("Frame", {
			Position = UDim2.fromOffset(0, yOffset),
			Size = UDim2.new(1, 0, 0, 26),
			BackgroundTransparency = 1,
			Parent = statusCard,
		})
		UI.label({
			Size = UDim2.fromOffset(22, 26),
			Text = icon,
			TextSize = 15,
			Parent = row,
		})
		local bg = UI.new("Frame", {
			Position = UDim2.fromOffset(26, 4),
			Size = UDim2.new(1, -26, 0, 18),
			BackgroundColor3 = T.Bg,
			Parent = row,
		}, {
			UI.corner(6),
			UI.stroke(T.Stroke, 1, 0.45),
		})
		local fill = UI.new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = fillColor,
			Parent = bg,
		}, {
			UI.corner(6),
		})
		local valText = UI.label({
			Size = UDim2.fromScale(1, 1),
			Text = "100 / 100",
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 2,
			Parent = bg,
		})
		return fill, valText
	end

	local hpFill, hpText = makeBar(30, "❤️", T.Health)
	local armorFill, armorText = makeBar(62, "🛡️", T.Armor)

	-- =========================================================
	-- 3) Hotbar 1-7 (ล่างกลาง)
	-- =========================================================
	local hotbar = UI.new("Frame", {
		Name = "Hotbar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(Config.Player.HotbarSlots * 56 + 12, 62),
		BackgroundColor3 = T.Panel,
		BackgroundTransparency = 0.15,
		Parent = screen,
	}, {
		UI.corner(12),
		UI.stroke(T.Stroke, 1, 0.25),
		UI.padding(6),
		UI.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	type HotSlotUI = {
		btn: TextButton,
		stroke: UIStroke,
		icon: TextLabel,
		name: TextLabel,
		count: TextLabel,
	}
	local hotSlots: { HotSlotUI } = {}

	for i = 1, Config.Player.HotbarSlots do
		local btn = UI.new("TextButton", {
			LayoutOrder = i,
			Size = UDim2.fromOffset(50, 50),
			BackgroundColor3 = T.PanelLight,
			Text = "",
			AutoButtonColor = true,
			Parent = hotbar,
		}, {
			UI.corner(10),
		})
		local st = UI.stroke(T.Stroke, 1.5, 0.2)
		st.Parent = btn

		UI.label({
			Position = UDim2.fromOffset(5, 2),
			Size = UDim2.fromOffset(16, 14),
			Text = tostring(i),
			TextSize = 11,
			TextColor3 = T.SubText,
			Parent = btn,
		})
		local icon = UI.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.45),
			Size = UDim2.fromOffset(36, 28),
			Text = "",
			TextSize = 22,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = btn,
		})
		local name = UI.label({
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -3),
			Size = UDim2.new(1, -6, 0, 13),
			Text = "",
			TextSize = 10,
			Font = UI.FontRegular,
			TextColor3 = T.SubText,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = btn,
		})
		local count = UI.label({
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -4, 0, 2),
			Size = UDim2.fromOffset(26, 14),
			Text = "",
			TextSize = 11,
			TextColor3 = T.Yellow,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = btn,
		})

		btn.Activated:Connect(function()
			CombatController.Equip(i)
		end)

		hotSlots[i] = { btn = btn, stroke = st, icon = icon, name = name, count = count }
	end

	local function refreshHotbar()
		moneyLabel.Text = "$" .. UI.formatNumber(ClientState.money)
		for i = 1, Config.Player.HotbarSlots do
			local ui = hotSlots[i]
			local slot = ClientState.inv[tostring(i)]
			local def = slot and ItemDefs[slot.Id]
			if slot and def then
				ui.icon.Text = def.Icon
				ui.name.Text = def.Name
				ui.count.Text = if slot.Count > 1 then "x" .. tostring(slot.Count) else ""
				local isEq = def.Type == "Weapon" and ClientState.equipped == slot.Id
				ui.stroke.Color = if isEq then T.Accent else T.Stroke
				ui.stroke.Thickness = if isEq then 2.2 else 1.2
				ui.btn.BackgroundColor3 = if isEq then Color3.fromRGB(52, 28, 42) else T.PanelLight
			else
				ui.icon.Text = ""
				ui.name.Text = ""
				ui.count.Text = ""
				ui.stroke.Color = T.Stroke
				ui.stroke.Thickness = 1.2
				ui.btn.BackgroundColor3 = T.PanelLight
			end
		end
	end

	-- =========================================================
	-- 4) หลอดกำลังใช้ไอเทม (UseProgress)
	-- =========================================================
	local useBox = UI.new("Frame", {
		Name = "UseProgress",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -96),
		Size = UDim2.fromOffset(260, 44),
		BackgroundColor3 = T.Panel,
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = screen,
	}, {
		UI.corner(10),
		UI.stroke(T.Accent2, 1.5, 0.2),
		UI.padding(8),
	})

	local useLabel = UI.label({
		Size = UDim2.new(1, 0, 0, 16),
		Text = "กำลังใช้ไอเทม...",
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = useBox,
	})

	local useBarBg = UI.new("Frame", {
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.new(1, 0, 0, 8),
		BackgroundColor3 = T.Bg,
		Parent = useBox,
	}, { UI.corner(4) })

	local useBarFill = UI.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = T.Accent2,
		Parent = useBarBg,
	}, { UI.corner(4) })

	local useTween: Tween? = nil
	local useToken = 0
	Net.Event("UseProgress").OnClientEvent:Connect(function(duration: number, label: string?)
		useToken += 1
		local myToken = useToken
		if useTween then
			useTween:Cancel()
			useTween = nil
		end
		if not duration or duration <= 0 then
			useBox.Visible = false
			return
		end
		useLabel.Text = label or "กำลังใช้ไอเทม..."
		useBarFill.Size = UDim2.fromScale(0, 1)
		useBox.Visible = true
		local tw = TweenService:Create(useBarFill, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
			Size = UDim2.fromScale(1, 1),
		})
		useTween = tw
		tw:Play()
		task.delay(duration, function()
			if useToken == myToken then
				useBox.Visible = false
			end
		end)
	end)

	-- =========================================================
	-- 5) หน้าจอตอนสลบ / ล้ม (Downed Overlay)
	-- =========================================================
	local downedFrame = UI.new("Frame", {
		Name = "DownedOverlay",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -104),
		Size = UDim2.fromOffset(380, 126),
		BackgroundColor3 = Color3.fromRGB(30, 12, 16),
		BackgroundTransparency = 0.08,
		Visible = false,
		ZIndex = 20,
		Parent = screen,
	}, {
		UI.corner(12),
		UI.stroke(T.Red, 2, 0.15),
		UI.padding(12),
	})

	UI.label({
		Size = UDim2.new(1, 0, 0, 22),
		Text = "☠ คุณสลบอยู่!",
		TextSize = 18,
		TextColor3 = T.Red,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 21,
		Parent = downedFrame,
	})

	UI.label({
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 0, 18),
		Text = "รอเพื่อนหรือหมอมาชุบ (กด E ค้างใกล้ตัวคุณ)",
		TextSize = 13,
		Font = UI.FontRegular,
		TextColor3 = T.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 21,
		Parent = downedFrame,
	})

	local respawnBtn = UI.button({
		Position = UDim2.fromOffset(0, 52),
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = T.PanelLight,
		Text = "รอไปโรงพยาบาล...",
		TextSize = 15,
		AutoButtonColor = false,
		ZIndex = 21,
		Parent = downedFrame,
	})

	respawnBtn.Activated:Connect(function()
		local remain = ClientState.bleedEnd - Workspace:GetServerTimeNow()
		if ClientState.downed and remain <= 0 then
			playUiSound(Config.Sounds.Click, 0.5)
			CombatController.RequestRespawn()
		end
	end)

	-- =========================================================
	-- 6) หน้าต่างท่าทาง (Emote Popup)
	-- =========================================================
	local emotePopup = UI.new("Frame", {
		Name = "EmotePanel",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 104),
		Size = UDim2.fromOffset(200, 198),
		BackgroundColor3 = T.Panel,
		BackgroundTransparency = 0.06,
		Visible = false,
		ZIndex = 15,
		Parent = screen,
	}, {
		UI.corner(12),
		UI.stroke(T.Stroke, 1.2, 0.2),
		UI.padding(10),
		UI.new("UIListLayout", {
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	UI.label({
		LayoutOrder = 0,
		Size = UDim2.new(1, 0, 0, 20),
		Text = "ท่าทาง / รำ",
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = emotePopup,
	})

	local emotes = {
		{ label = "🕺 รำ FiveM [Z]", action = "RAM" },
		{ label = "🙌 ยกมือยอมแพ้", action = "HandsUp" },
		{ label = "👋 โบกมือทักทาย", action = "Wave" },
		{ label = "🫡 วันทยหัตถ์", action = "Salute" },
	}
	for idx, em in emotes do
		local b = UI.button({
			LayoutOrder = idx,
			Size = UDim2.new(1, 0, 0, 32),
			BackgroundColor3 = T.PanelLight,
			Text = em.label,
			TextSize = 13,
			Parent = emotePopup,
		})
		b.Activated:Connect(function()
			playUiSound(Config.Sounds.Click, 0.35)
			if em.action == "RAM" then
				CombatController.ToggleRam()
			else
				CombatController.Emote(em.action)
			end
			ClientState.SetPanel(nil)
		end)
	end

	-- =========================================================
	-- 7) หน้าต่างเมนู + วิธีเล่น + กลับ Lobby
	-- =========================================================
	local menuModal = UI.new("Frame", {
		Name = "MenuModal",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(450, 396),
		BackgroundColor3 = T.Panel,
		Visible = false,
		ZIndex = 25,
		Parent = screen,
	}, {
		UI.corner(14),
		UI.stroke(T.Stroke, 1.5, 0.15),
		UI.padding(16),
	})

	UI.label({
		Size = UDim2.new(1, -40, 0, 26),
		Text = "⚙️ เมนู & วิธีควบคุม",
		TextSize = 18,
		ZIndex = 26,
		Parent = menuModal,
	})

	local closeMenu = UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = T.PanelLight,
		Text = "✕",
		TextSize = 14,
		ZIndex = 26,
		Parent = menuModal,
	})
	closeMenu.Activated:Connect(function()
		ClientState.SetPanel(nil)
	end)

	local helpText = table.concat({
		"• Alt = เปิด/ปิด ShiftLock | Shift ค้าง = วิ่งสปรินต์ | Ctrl หรือ V = ย่อตัว",
		"• คลิกซ้าย = ตี/แทง (ไม้คอมโบ 3 จังหวะ + วิ่ง/หลบ/ย่อตี) | คลิกขวาค้าง = ล็อคเป้า",
		"• C = พุ่งหลบ | Z = รำ FiveM | X = ท่าทาง",
		"• 💥 ไม้ตีติด 100 : ยืนหันหน้าประจันกันตรง ๆ ในระยะไม้ = ตีติด 100 ทันที! (มุมอื่นสุ่มติด)",
		"• 🔪 ปากฉลาม : แทงไว สวนไม้ได้ และมีโอกาสสุ่มติดอีโมทีเดียวสลบ",
		"• เลข 1-7 : ช่องลัด | I : กระเป๋า | M : ย้ายเซิร์ฟ / วาปข้าม Place | F2 : แอดมิน",
	}, "\n")

	UI.label({
		Position = UDim2.fromOffset(0, 38),
		Size = UDim2.new(1, 0, 1, -150),
		Text = helpText,
		TextSize = 13,
		Font = UI.FontRegular,
		TextColor3 = T.SubText,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 26,
		Parent = menuModal,
	})

	local switchServerBtn = UI.button({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -52),
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = T.Accent2,
		Text = "🌐 เลือกเซิร์ฟ / วาปไป Place อื่น [M]",
		TextSize = 14,
		ZIndex = 26,
		Parent = menuModal,
	})
	switchServerBtn.Activated:Connect(function()
		playUiSound(Config.Sounds.Click, 0.4)
		ClientState.SetPanel("servers")
	end)

	local lobbyBtn = UI.button({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = T.Accent,
		Text = "🚪 กลับหน้าเลือกเซิร์ฟ (Lobby)",
		TextSize = 15,
		ZIndex = 26,
		Parent = menuModal,
	})
	lobbyBtn.Activated:Connect(function()
		playUiSound(Config.Sounds.Click, 0.45)
		ClientState.SetPanel(nil)
		Net.Event("BackToLobby"):FireServer()
	end)

	-- =========================================================
	-- 8) แจ้งเตือน (Toast Notifications)
	-- =========================================================
	local toastStack = UI.new("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 108),
		Size = UDim2.fromOffset(290, 260),
		BackgroundTransparency = 1,
		Active = false,
		Parent = screen,
	}, {
		UI.new("UIListLayout", {
			Padding = UDim.new(0, 6),
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Top,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	local toastOrder = 0
	function HUD.Notify(text: string, kind: string?)
		toastOrder += 1
		local accent = T.Accent2
		if kind == "good" then
			accent = T.Green
		elseif kind == "bad" then
			accent = T.Red
		end
		playUiSound(Config.Sounds.Notify, 0.3)

		local item = UI.new("Frame", {
			LayoutOrder = toastOrder,
			Size = UDim2.fromOffset(280, 38),
			BackgroundColor3 = T.Panel,
			BackgroundTransparency = 0.08,
			Parent = toastStack,
		}, {
			UI.corner(9),
			UI.stroke(accent, 1.5, 0.15),
			UI.padding(8),
		})
		local lbl = UI.label({
			Size = UDim2.fromScale(1, 1),
			Text = text,
			TextSize = 13,
			TextWrapped = true,
			Parent = item,
		})

		task.delay(3.5, function()
			if not item.Parent then
				return
			end
			TweenService:Create(item, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(lbl, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			task.delay(0.32, function()
				item:Destroy()
			end)
		end)
	end

	Net.Event("Notify").OnClientEvent:Connect(HUD.Notify)

	-- =========================================================
	-- อัปเดตสถานะต่อเนื่อง
	-- =========================================================
	local function updatePanels()
		local p = ClientState.openPanel
		emotePopup.Visible = (p == "emote")
		menuModal.Visible = (p == "menu")
		adminTopBtn.BackgroundColor3 = if p == "admin" then T.Accent2 else T.PanelLight
		serversTopBtn.BackgroundColor3 = if p == "servers" then T.Accent2 else T.PanelLight
		invTopBtn.BackgroundColor3 = if p == "inventory" then T.Accent else T.PanelLight
		emoteTopBtn.BackgroundColor3 = if p == "emote" then T.Accent else T.PanelLight
		menuTopBtn.BackgroundColor3 = if p == "menu" then T.Accent else T.PanelLight
	end

	ClientState.Changed:Connect(function(what)
		if what == "inv" then
			refreshHotbar()
		elseif what == "panel" then
			updatePanels()
		elseif what == "downed" then
			downedFrame.Visible = ClientState.downed
		end
	end)

	refreshHotbar()
	updatePanels()

	RunService.RenderStepped:Connect(function()
		-- ข้อมูลเซิร์ฟ
		local cityName = ReplicatedStorage:GetAttribute("CityName") or "เซิร์ฟ 1"
		local maxP = ReplicatedStorage:GetAttribute("MaxPlayers") or 50
		serverTitle.Text = Config.GameName .. " • " .. tostring(cityName)
		playerCountLabel.Text = tostring(#Players:GetPlayers()) .. "/" .. tostring(maxP) .. " คน"

		-- เลือด & เกราะ
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hp = if hum then math.clamp(math.floor(hum.Health + 0.5), 0, math.floor(hum.MaxHealth)) else 0
		local maxHp = if hum then math.max(1, math.floor(hum.MaxHealth)) else Config.Player.MaxHealth
		if ClientState.downed then
			hp = 0
		end
		hpFill.Size = UDim2.fromScale(math.clamp(hp / maxHp, 0, 1), 1)
		hpText.Text = tostring(hp) .. " / " .. tostring(maxHp)

		local armor = math.clamp(math.floor((LocalPlayer:GetAttribute("Armor") or 0) + 0.5), 0, Config.Player.MaxArmor)
		armorFill.Size = UDim2.fromScale(math.clamp(armor / Config.Player.MaxArmor, 0, 1), 1)
		armorText.Text = tostring(armor) .. " / " .. tostring(Config.Player.MaxArmor)

		-- นับถอยหลังตอนสลบ
		if ClientState.downed then
			downedFrame.Visible = true
			local remain = math.ceil(ClientState.bleedEnd - Workspace:GetServerTimeNow())
			if remain > 0 then
				respawnBtn.Text = "ไปโรงพยาบาลได้ในอีก "
					.. tostring(remain)
					.. " วิ"
				respawnBtn.BackgroundColor3 = T.PanelLight
				respawnBtn.AutoButtonColor = false
			else
				respawnBtn.Text =
					"🏥 ไปโรงพยาบาล [กด H หรือแตะปุ่มนี้]"
				respawnBtn.BackgroundColor3 = T.Red
				respawnBtn.AutoButtonColor = true
			end
		else
			downedFrame.Visible = false
		end
	end)
end

return HUD
