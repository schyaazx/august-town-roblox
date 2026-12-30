--[[
	ServerBrowserUI — หน้าต่างเลือกเซิร์ฟ / ย้ายเมือง / วาปข้าม Place ภายในเกม (กด M หรือกดแถบเซิร์ฟมุมขวาบน)
	- แสดงสถานะเซิร์ฟ 1/2/3 สด พร้อมหลอดจำนวนคนและป้าย "อยู่เซิร์ฟนี้"
	- แสดง ExtraPlaces (ถ้าตั้งค่าไว้ใน Config.ExtraPlaces)
	- ปุ่มกลับหน้า Lobby + ช่องกรอกเลข PlaceId เพื่อวาปข้ามแมพ (Admin / Studio / AllowDirectPlaceIdWarp = "all")
	- เชื่อม TeleportStatus เข้ากับ TeleportUI เพื่อให้หน้าโหลด FiveM ขึ้นต่อเนื่อง
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local TeleportUI = require(ReplicatedStorage.Shared.TeleportUI)
local UI = require(ReplicatedStorage.Shared.UI)
local ClientState = require(script.Parent.ClientState)

local T = UI.Theme
local GetServers = Net.Function("GetServers")
local SwitchServer = Net.Event("SwitchServer")
local TeleportStatus = Net.Event("TeleportStatus")

local ServerBrowserUI = {}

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

function ServerBrowserUI.Init(screen: ScreenGui)
	local modal = UI.new("Frame", {
		Name = "ServerBrowserModal",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.49),
		Size = UDim2.fromOffset(540, 440),
		BackgroundColor3 = T.Panel,
		Visible = false,
		ZIndex = 28,
		Parent = screen,
	}, {
		UI.corner(14),
		UI.stroke(T.Accent2, 1.6, 0.15),
		UI.padding(16),
	})

	UI.label({
		Size = UDim2.new(1, -135, 0, 28),
		Text = "🌐 เลือกเซิร์ฟ / วาปข้าม Place",
		TextSize = 18,
		ZIndex = 29,
		Parent = modal,
	})

	local refreshBtn = UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -38, 0, 0),
		Size = UDim2.fromOffset(88, 28),
		BackgroundColor3 = T.PanelLight,
		Text = "🔄 รีเฟรช",
		TextSize = 12,
		ZIndex = 29,
		Parent = modal,
	})
	UI.stroke(T.Stroke, 1, 0.25).Parent = refreshBtn

	local closeBtn = UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(30, 28),
		BackgroundColor3 = T.PanelLight,
		Text = "✕",
		TextSize = 14,
		ZIndex = 29,
		Parent = modal,
	})
	closeBtn.Activated:Connect(function()
		playClick()
		ClientState.SetPanel(nil)
	end)

	local infoLbl = UI.label({
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 0, 18),
		Text = "กำลังโหลดข้อมูลเซิร์ฟ...",
		TextSize = 12,
		Font = UI.FontRegular,
		TextColor3 = T.SubText,
		ZIndex = 29,
		Parent = modal,
	})

	local scroll = UI.new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.new(1, 0, 1, -162),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 29,
		Parent = modal,
	}, {
		UI.new("UIListLayout", {
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		UI.new("UIPadding", { PaddingRight = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }),
	})

	-- ส่วนด้านล่าง: ช่องวาป PlaceId + ปุ่มกลับ Lobby
	local warpRow = UI.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -50),
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 29,
		Parent = modal,
	})

	local warpInput = UI.new("TextBox", {
		Size = UDim2.new(1, -118, 1, 0),
		BackgroundColor3 = T.Bg,
		Text = "",
		PlaceholderText = "🧭 ใส่เลข PlaceId เพื่อวาปไปแมพอื่นโดยตรง...",
		PlaceholderColor3 = T.SubText,
		TextColor3 = T.Text,
		TextSize = 13,
		Font = UI.FontRegular,
		ClearTextOnFocus = false,
		ZIndex = 30,
		Parent = warpRow,
	}, {
		UI.corner(8),
		UI.stroke(T.Stroke, 1, 0.25),
		UI.new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }),
	})

	local warpBtn = UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(110, 38),
		BackgroundColor3 = T.Accent2,
		Text = "วาปเลย",
		TextSize = 14,
		ZIndex = 30,
		Parent = warpRow,
	})
	warpBtn.Activated:Connect(function()
		playClick()
		local raw = (warpInput.Text or ""):gsub("%D", "")
		local id = tonumber(raw)
		if id and id > 0 then
			ClientState.SetPanel(nil)
			SwitchServer:FireServer("place", id, "Place #" .. tostring(id))
		else
			infoLbl.Text = "⚠️ กรุณาใส่เลข PlaceId ที่เป็นตัวเลขเท่านั้น"
			infoLbl.TextColor3 = T.Yellow
		end
	end)

	local lobbyBtn = UI.button({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = T.Accent,
		Text = "🚪 กลับหน้าเลือกเซิร์ฟ (Lobby)",
		TextSize = 14,
		ZIndex = 29,
		Parent = modal,
	})
	lobbyBtn.Activated:Connect(function()
		playClick()
		ClientState.SetPanel(nil)
		SwitchServer:FireServer("lobby")
	end)

	local function clearList()
		for _, child in scroll:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
	end

	local function renderServers(data: any)
		clearList()
		if type(data) ~= "table" then
			infoLbl.Text = "โหลดข้อมูลเซิร์ฟไม่สำเร็จ กรุณากดรีเฟรช"
			infoLbl.TextColor3 = T.Red
			return
		end

		local isMock = data.mock == true
		warpRow.Visible = data.canDirectWarp == true
		scroll.Size = UDim2.new(1, 0, 1, if warpRow.Visible then -162 else -118)

		if isMock then
			infoLbl.Text = "โหมดทดสอบ Studio — กดย้ายเซิร์ฟเพื่อทดสอบหน้าโหลดวาปได้ทันที"
			infoLbl.TextColor3 = T.Yellow
		else
			infoLbl.Text = "ข้อมูลผู้เล่นจะถูกบันทึกอัตโนมัติก่อนวาปย้ายเซิร์ฟ"
			infoLbl.TextColor3 = T.SubText
		end

		local cities = data.cities or {}
		local currentId = data.currentCityId
		for idx, city in cities do
			local isCurrent = city.Id == currentId
			local players = math.min((city.Players or 0) + (city.Pending or 0), city.Max or 50)
			local maxP = math.max(1, city.Max or 50)
			local ratio = math.clamp(players / maxP, 0, 1)
			local full = players >= maxP

			local card = UI.new("Frame", {
				LayoutOrder = idx,
				Size = UDim2.new(1, 0, 0, 74),
				BackgroundColor3 = T.PanelLight,
				ZIndex = 30,
				Parent = scroll,
			}, {
				UI.corner(10),
				UI.stroke(if isCurrent then T.Green else T.Stroke, 1.2, if isCurrent then 0.1 else 0.35),
			})

			local dotCol = if full then T.Red elseif ratio >= 0.8 then T.Yellow else T.Green
			UI.new("Frame", {
				Position = UDim2.fromOffset(12, 16),
				Size = UDim2.fromOffset(10, 10),
				BackgroundColor3 = dotCol,
				ZIndex = 31,
				Parent = card,
			}, { UI.corner(5) })

			UI.label({
				Position = UDim2.fromOffset(28, 8),
				Size = UDim2.new(1, -180, 0, 22),
				Text = tostring(city.Name) .. (if isCurrent then "  (📍 อยู่เซิร์ฟนี้)" else ""),
				TextSize = 16,
				TextColor3 = if isCurrent then T.Green else T.Text,
				ZIndex = 31,
				Parent = card,
			})

			local statusHint = if city.Configured
				then ("ID " .. tostring(city.PlaceId))
				elseif isMock then "Studio"
				else "รอตั้ง PlaceId"
			UI.label({
				Position = UDim2.fromOffset(28, 30),
				Size = UDim2.new(1, -180, 0, 16),
				Text = tostring(city.Description or "") .. " • " .. statusHint,
				TextSize = 11,
				Font = UI.FontRegular,
				TextColor3 = T.SubText,
				ZIndex = 31,
				Parent = card,
			})

			local barBg = UI.new("Frame", {
				Position = UDim2.fromOffset(12, 54),
				Size = UDim2.new(1, -210, 0, 8),
				BackgroundColor3 = T.Bg,
				ZIndex = 31,
				Parent = card,
			}, { UI.corner(4) })
			UI.new("Frame", {
				Size = UDim2.fromScale(ratio, 1),
				BackgroundColor3 = dotCol,
				ZIndex = 32,
				Parent = barBg,
			}, { UI.corner(4) })

			UI.label({
				Position = UDim2.new(1, -190, 0, 48),
				Size = UDim2.fromOffset(58, 18),
				Text = string.format("%d/%d", players, maxP),
				TextSize = 11,
				TextColor3 = T.SubText,
				TextXAlignment = Enum.TextXAlignment.Right,
				ZIndex = 31,
				Parent = card,
			})

			local actionBtn = UI.button({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -10, 0.5, 0),
				Size = UDim2.fromOffset(116, 40),
				Text = if isCurrent
					then "เซิร์ฟปัจจุบัน"
					elseif (not city.Configured and not isMock) then "รอตั้ง ID"
					elseif full then "เซิร์ฟเต็ม"
					else "วาปย้ายเซิร์ฟ",
				TextSize = 13,
				BackgroundColor3 = if isCurrent or (not city.Configured and not isMock) or full then T.Bg else T.Accent,
				AutoButtonColor = not isCurrent and (city.Configured or isMock) and not full,
				ZIndex = 31,
				Parent = card,
			})
			if not isCurrent and (city.Configured or isMock) and not full then
				actionBtn.Activated:Connect(function()
					playClick()
					ClientState.SetPanel(nil)
					SwitchServer:FireServer("city", city.Id)
				end)
			end
		end

		local extras = data.extraPlaces
		if type(extras) == "table" then
			for idx, item in extras do
				if type(item) == "table" and type(item.PlaceId) == "number" and item.PlaceId > 0 then
					local card = UI.new("Frame", {
						LayoutOrder = 100 + idx,
						Size = UDim2.new(1, 0, 0, 58),
						BackgroundColor3 = T.PanelLight,
						ZIndex = 30,
						Parent = scroll,
					}, {
						UI.corner(10),
						UI.stroke(T.Accent2, 1, 0.3),
					})
					UI.label({
						Position = UDim2.fromOffset(14, 10),
						Size = UDim2.new(1, -140, 0, 20),
						Text = "🧭 " .. tostring(item.Name),
						TextSize = 14,
						ZIndex = 31,
						Parent = card,
					})
					UI.label({
						Position = UDim2.fromOffset(14, 30),
						Size = UDim2.new(1, -140, 0, 16),
						Text = tostring(item.Description or "Place พิเศษ") .. " • ID " .. tostring(item.PlaceId),
						TextSize = 11,
						Font = UI.FontRegular,
						TextColor3 = T.SubText,
						ZIndex = 31,
						Parent = card,
					})
					local goBtn = UI.button({
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, -10, 0.5, 0),
						Size = UDim2.fromOffset(116, 36),
						Text = "วาปไปแมพนี้",
						TextSize = 13,
						BackgroundColor3 = T.Accent2,
						ZIndex = 31,
						Parent = card,
					})
					goBtn.Activated:Connect(function()
						playClick()
						ClientState.SetPanel(nil)
						SwitchServer:FireServer("place", item.PlaceId, item.Name)
					end)
				end
			end
		end
	end

	local loading = false
	local function fetch()
		if loading then
			return
		end
		loading = true
		infoLbl.Text = "กำลังโหลดข้อมูลเซิร์ฟ..."
		infoLbl.TextColor3 = T.SubText
		local ok, result = pcall(function()
			return GetServers:InvokeServer()
		end)
		loading = false
		if ok then
			renderServers(result)
		else
			infoLbl.Text = "เชื่อมต่อเซิร์ฟเวอร์ไม่สำเร็จ"
			infoLbl.TextColor3 = T.Red
		end
	end

	refreshBtn.Activated:Connect(function()
		playClick()
		task.spawn(fetch)
	end)

	ClientState.Changed:Connect(function(what)
		if what == "panel" then
			local open = ClientState.openPanel == "servers"
			modal.Visible = open
			if open then
				task.spawn(fetch)
			end
		end
	end)

	TeleportStatus.OnClientEvent:Connect(function(status: string, title: string, detail: string?)
		if status == "starting" then
			TeleportUI.Show(title, detail, false)
		elseif status == "mock" then
			TeleportUI.Show(title, detail, true)
		elseif status == "failed" then
			TeleportUI.Hide()
		end
	end)
end

return ServerBrowserUI
