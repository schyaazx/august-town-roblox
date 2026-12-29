--[[
	AdminUI — หน้าต่างจัดการเซิร์ฟเวอร์สำหรับแอดมิน (กด F2 หรือปุ่ม 🛡️ แอดมิน มุมขวาบน)
	- มีปุ่มหลัก "ชุบทั้งเซิร์ฟ (Revive All)" + "รีเลือด/เกราะทั้งเซิร์ฟ"
	- มีรายชื่อผู้เล่นสดพร้อมสถานะสลบและปุ่มชุบรายคน
	- โครงสร้างแยกส่วนพร้อมเพิ่มปุ่มคำสั่งแอดมินอื่น ๆ ต่อได้ทันที
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local UI = require(ReplicatedStorage.Shared.UI)
local ClientState = require(script.Parent.ClientState)

local T = UI.Theme
local AdminAction = Net.Event("AdminAction")

local AdminUI = {}

local function playClick()
	local s = Instance.new("Sound")
	s.SoundId = Config.Sounds.Click
	s.Volume = 0.4
	s.Parent = SoundService
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
end

function AdminUI.Init(screen: ScreenGui)
	local modal = UI.new("Frame", {
		Name = "AdminModal",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromOffset(450, 410),
		BackgroundColor3 = T.Panel,
		Visible = false,
		ZIndex = 30,
		Parent = screen,
	}, {
		UI.corner(14),
		UI.stroke(T.Accent2, 1.8, 0.1),
		UI.padding(16),
	})

	UI.label({
		Size = UDim2.new(1, -40, 0, 26),
		Text = "🛡️ ADMIN PANEL",
		TextSize = 18,
		TextColor3 = T.Text,
		ZIndex = 31,
		Parent = modal,
	})

	local closeBtn = UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = T.PanelLight,
		Text = "✕",
		TextSize = 14,
		ZIndex = 31,
		Parent = modal,
	})
	closeBtn.Activated:Connect(function()
		ClientState.SetPanel(nil)
	end)

	-- ปุ่มคำสั่งรวมทั้งเซิร์ฟ (เพิ่มปุ่มใหม่ในอนาคตในตารางนี้ได้เลย)
	local globalActions = UI.new("Frame", {
		Position = UDim2.fromOffset(0, 38),
		Size = UDim2.new(1, 0, 0, 96),
		BackgroundTransparency = 1,
		ZIndex = 31,
		Parent = modal,
	}, {
		UI.new("UIListLayout", {
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	local reviveAllBtn = UI.button({
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundColor3 = T.Green,
		TextColor3 = T.Bg,
		Text = "💚 ชุบผู้เล่นที่สลบทั้งเซิร์ฟ (Revive All)",
		TextSize = 15,
		ZIndex = 32,
		Parent = globalActions,
	})
	reviveAllBtn.Activated:Connect(function()
		playClick()
		AdminAction:FireServer("ReviveAll")
	end)

	local healAllBtn = UI.button({
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = T.PanelLight,
		TextColor3 = T.Text,
		Text = "❤️ ชุบ + รีเลือด/เกราะเต็มทั้งเซิร์ฟ (Heal All)",
		TextSize = 14,
		ZIndex = 32,
		Parent = globalActions,
	})
	UI.stroke(T.Stroke, 1, 0.25).Parent = healAllBtn
	healAllBtn.Activated:Connect(function()
		playClick()
		AdminAction:FireServer("HealAll")
	end)

	UI.label({
		Position = UDim2.fromOffset(0, 144),
		Size = UDim2.new(1, 0, 0, 20),
		Text = "ผู้เล่นในเซิร์ฟเวอร์ (ชุบรายคน)",
		TextSize = 13,
		TextColor3 = T.SubText,
		ZIndex = 31,
		Parent = modal,
	})

	local playerList = UI.new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 168),
		Size = UDim2.new(1, 0, 1, -196),
		BackgroundColor3 = T.Bg,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 31,
		Parent = modal,
	}, {
		UI.corner(10),
		UI.padding(8),
		UI.new("UIListLayout", {
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	UI.label({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 18),
		Text = "คีย์ลัด: กด F2 เปิด/ปิดหน้านี้ หรือพิมพ์ /reviveall ในแชท",
		TextSize = 12,
		Font = UI.FontRegular,
		TextColor3 = T.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 31,
		Parent = modal,
	})

	local function refreshPlayers()
		for _, child in playerList:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		if not modal.Visible then
			return
		end

		for idx, p in Players:GetPlayers() do
			local downed = p.Character ~= nil and p.Character:GetAttribute("Downed") == true
			local row = UI.new("Frame", {
				LayoutOrder = if downed then idx else idx + 100,
				Size = UDim2.new(1, -4, 0, 42),
				BackgroundColor3 = T.PanelLight,
				ZIndex = 32,
				Parent = playerList,
			}, {
				UI.corner(8),
				UI.padding(8),
			})

			local statusTag = if downed then "  •  ☠ สลบอยู่" else ""
			UI.label({
				Size = UDim2.new(1, -86, 1, 0),
				Text = p.DisplayName .. " [" .. tostring(p.UserId % 1000) .. "]" .. statusTag,
				TextSize = 13,
				TextColor3 = if downed then T.Red else T.Text,
				TextTruncate = Enum.TextTruncate.AtEnd,
				ZIndex = 33,
				Parent = row,
			})

			local revBtn = UI.button({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.fromScale(1, 0.5),
				Size = UDim2.fromOffset(74, 28),
				BackgroundColor3 = if downed then T.Green else T.Panel,
				TextColor3 = if downed then T.Bg else T.Text,
				Text = if downed then "ชุบทันที" else "รีเลือด",
				TextSize = 12,
				ZIndex = 33,
				Parent = row,
			})
			revBtn.Activated:Connect(function()
				playClick()
				AdminAction:FireServer("RevivePlayer", p.UserId)
				task.delay(0.15, refreshPlayers)
			end)
		end
	end

	ClientState.Changed:Connect(function(what)
		if what == "panel" then
			local open = (ClientState.openPanel == "admin")
			modal.Visible = open
			if open then
				refreshPlayers()
			end
		end
	end)

	Players.PlayerAdded:Connect(refreshPlayers)
	Players.PlayerRemoving:Connect(refreshPlayers)

	-- อัปเดตสถานะสลบในรายการทุก 1 วิเฉพาะตอนเปิดหน้าต่างแอดมินอยู่
	task.spawn(function()
		while true do
			task.wait(1)
			if modal.Visible then
				refreshPlayers()
			end
		end
	end)
end

return AdminUI
