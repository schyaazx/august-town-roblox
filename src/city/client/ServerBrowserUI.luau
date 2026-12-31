--[[
	ServerBrowserUI — หน้าต่างย้ายเซิร์ฟ / วาปข้าม Place ในเมือง (กด M หรือคลิกชื่อเซิร์ฟมุมขวาบน)
	- มีแท็บ โหมดเทรนนิ่ง / August Roleplay + วงแหวนจำนวนคน
	- กดย้ายห้อง -> ขึ้นแถบคิว Queue System พร้อมปุ่มยกเลิก (Cancel) 1.0 วิ ก่อนวาปเข้าหน้าโหลด 0%
	- รองรับปุ่มกลับ Lobby และช่องวาปตรงด้วยเลข PlaceId (Admin/Studio)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local TeleportUI = require(ReplicatedStorage.Shared.TeleportUI)
local UI = require(ReplicatedStorage.Shared.UI)
local ClientState = require(script.Parent.ClientState)

local GetServers = Net.Function("GetServers")
local SwitchServer = Net.Event("SwitchServer")
local TeleportStatus = Net.Event("TeleportStatus")

local ServerBrowserUI = {}

local P = {
	Card = Color3.fromRGB(13, 16, 26),
	CardAlt = Color3.fromRGB(20, 24, 38),
	Stroke = Color3.fromRGB(40, 48, 70),
	Cyan = Color3.fromRGB(78, 208, 245),
	Pink = Color3.fromRGB(244, 92, 162),
	Purple = Color3.fromRGB(178, 134, 255),
	Gold = Color3.fromRGB(238, 188, 72),
	Red = Color3.fromRGB(240, 74, 92),
	Text = Color3.fromRGB(242, 244, 252),
	Sub = Color3.fromRGB(152, 160, 184),
	Track = Color3.fromRGB(26, 30, 46),
}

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
	local activeTab = "Roleplay"
	local pendingToken = 0
	local pendingCityId: number? = nil
	local lastData: any = nil

	local modal = UI.new("Frame", {
		Name = "ServerBrowserModal",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.49),
		Size = UDim2.fromOffset(660, 470),
		BackgroundColor3 = P.Card,
		Visible = false,
		ZIndex = 28,
		Parent = screen,
	}, {
		UI.corner(16),
		UI.stroke(P.Cyan, 1.5, 0.25),
		UI.padding(16),
	})

	UI.label({
		Size = UDim2.new(1, -140, 0, 26),
		Text = "🌐 Server Portal • ย้ายเซิร์ฟ / วาปข้าม Place",
		TextSize = 17,
		ZIndex = 29,
		Parent = modal,
	})

	local refreshBtn = UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -38, 0, 0),
		Size = UDim2.fromOffset(88, 28),
		BackgroundColor3 = P.CardAlt,
		Text = "↻ รีเฟรช",
		TextSize = 12,
		ZIndex = 29,
		Parent = modal,
	})
	UI.stroke(P.Stroke, 1, 0.25).Parent = refreshBtn

	local closeBtn = UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(30, 28),
		BackgroundColor3 = P.CardAlt,
		Text = "✕",
		TextSize = 14,
		ZIndex = 29,
		Parent = modal,
	})
	closeBtn.Activated:Connect(function()
		playClick()
		pendingToken += 1
		pendingCityId = nil
		ClientState.SetPanel(nil)
	end)

	-- แท็บโหมด
	local tabRow = UI.new("Frame", {
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundTransparency = 1,
		ZIndex = 29,
		Parent = modal,
	})
	local tabRp = UI.button({
		Size = UDim2.fromOffset(160, 30),
		BackgroundColor3 = P.CardAlt,
		Text = "🏠 August Roleplay",
		TextSize = 12,
		ZIndex = 29,
		Parent = tabRow,
	})
	local tabTrain = UI.button({
		Position = UDim2.fromOffset(168, 0),
		Size = UDim2.fromOffset(130, 30),
		BackgroundColor3 = P.CardAlt,
		Text = "⚔️ เทรนนิ่ง",
		TextSize = 12,
		ZIndex = 29,
		Parent = tabRow,
	})
	local infoLbl = UI.label({
		Position = UDim2.fromOffset(312, 0),
		Size = UDim2.new(1, -312, 0, 30),
		Text = "กำลังโหลด...",
		TextSize = 11,
		Font = UI.FontRegular,
		TextColor3 = P.Sub,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 29,
		Parent = tabRow,
	})

	local scroll = UI.new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 74),
		Size = UDim2.new(1, 0, 1, -176),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 29,
		Parent = modal,
	}, {
		UI.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(196, 134),
			CellPadding = UDim2.fromOffset(10, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		UI.new("UIPadding", { PaddingBottom = UDim.new(0, 6) }),
	})

	-- แถบ Queue / Cancel ชั่วคราวก่อนส่งคำขอวาป
	local queueStrip = UI.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -94),
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = Color3.fromRGB(16, 40, 56),
		Visible = false,
		ZIndex = 30,
		Parent = modal,
	}, {
		UI.corner(9),
		UI.stroke(P.Cyan, 1.2, 0.15),
	})
	local queueStripText = UI.label({
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -120, 1, 0),
		Text = "",
		TextSize = 12,
		TextColor3 = P.Cyan,
		ZIndex = 31,
		Parent = queueStrip,
	})
	local queueCancelBtn = UI.button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(92, 26),
		BackgroundColor3 = Color3.fromRGB(72, 22, 34),
		Text = "ยกเลิก",
		TextSize = 12,
		TextColor3 = Color3.fromRGB(255, 168, 182),
		ZIndex = 31,
		Parent = queueStrip,
	})

	-- ช่อง PlaceId วาปตรง
	local warpRow = UI.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -48),
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 29,
		Parent = modal,
	})
	local warpInput = UI.new("TextBox", {
		Size = UDim2.new(1, -116, 1, 0),
		BackgroundColor3 = Color3.fromRGB(8, 10, 18),
		Text = "",
		PlaceholderText = "🧭 ใส่เลข PlaceId เพื่อวาปไปแมพอื่นโดยตรง...",
		PlaceholderColor3 = P.Sub,
		TextColor3 = P.Text,
		TextSize = 12,
		Font = UI.FontRegular,
		ClearTextOnFocus = false,
		ZIndex = 30,
		Parent = warpRow,
	}, {
		UI.corner(8),
		UI.stroke(P.Stroke, 1, 0.25),
		UI.new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }),
	})
	local warpBtn = UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(108, 36),
		BackgroundColor3 = P.Purple,
		Text = "วาปเลย",
		TextSize = 13,
		TextColor3 = Color3.fromRGB(20, 12, 30),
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
		end
	end)

	local lobbyBtn = UI.button({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = P.Pink,
		Text = "🚪 กลับหน้า Server Portal (Lobby)",
		TextSize = 14,
		TextColor3 = Color3.fromRGB(24, 10, 18),
		ZIndex = 29,
		Parent = modal,
	})
	lobbyBtn.Activated:Connect(function()
		playClick()
		pendingToken += 1
		pendingCityId = nil
		queueStrip.Visible = false
		ClientState.SetPanel(nil)
		SwitchServer:FireServer("lobby")
	end)

	local render: () -> ()

	queueCancelBtn.Activated:Connect(function()
		playClick()
		pendingToken += 1
		pendingCityId = nil
		queueStrip.Visible = false
		render()
	end)

	local function clearGrid()
		for _, ch in scroll:GetChildren() do
			if ch:IsA("Frame") then
				ch:Destroy()
			end
		end
	end

	local function startQueueWarp(city: any)
		pendingToken += 1
		local tok = pendingToken
		pendingCityId = city.Id
		queueStrip.Visible = true
		queueStripText.Text = "QUEUE SYSTEM • กำลังเข้า "
			.. tostring(city.Name)
			.. " (คิวที่ 1/1)"
		render()
		task.delay(1.1, function()
			if pendingToken ~= tok then
				return
			end
			pendingCityId = nil
			queueStrip.Visible = false
			ClientState.SetPanel(nil)
			SwitchServer:FireServer("city", city.Id)
		end)
	end

	function render()
		clearGrid()
		local isRp = (activeTab == "Roleplay")
		tabRp.BackgroundColor3 = if isRp then P.Gold else P.CardAlt
		tabRp.TextColor3 = if isRp then Color3.fromRGB(24, 16, 4) else P.Sub
		tabTrain.BackgroundColor3 = if not isRp then P.Cyan else P.CardAlt
		tabTrain.TextColor3 = if not isRp then Color3.fromRGB(8, 22, 30) else P.Sub

		if type(lastData) ~= "table" then
			return
		end

		local isMock = lastData.mock == true
		warpRow.Visible = (lastData.canDirectWarp == true)
		local bottomH = 128 + (if warpRow.Visible then 46 else 0) + (if queueStrip.Visible then 42 else 0)
		scroll.Size = UDim2.new(1, 0, 1, -bottomH)
		infoLbl.Text = if isMock
			then "โหมด Studio • ข้อมูลจำลอง"
			else "บันทึกข้อมูลอัตโนมัติก่อนวาป"

		local currentId = lastData.currentCityId
		local order = 0
		for _, city in lastData.cities or {} do
			if (city.Category or "Roleplay") ~= activeTab then
				continue
			end
			order += 1
			local isCurrent = (city.Id == currentId)
			local isPending = (pendingCityId == city.Id)
			local players = math.min((city.Players or 0) + (city.Pending or 0), city.Max or 50)
			local maxP = math.max(1, city.Max or 50)
			local ratio = players / maxP
			local full = players >= maxP
			local color = if full
				then P.Red
				elseif ratio >= 0.8 then P.Pink
				elseif ratio >= 0.55 then P.Purple
				else P.Cyan

			local card = UI.new("Frame", {
				LayoutOrder = order,
				BackgroundColor3 = P.CardAlt,
				ZIndex = 30,
				Parent = scroll,
			}, {
				UI.corner(12),
				UI.stroke(
					if isPending then P.Cyan elseif isCurrent then Color3.fromRGB(80, 220, 130) else P.Stroke,
					if isPending then 1.8 else 1.2,
					0.2
				),
			})

			local g = UI.circularGauge(58, 6, P.CardAlt, P.Track, color)
			g.root.Position = UDim2.fromOffset(10, 18)
			g.root.ZIndex = 31
			g.root.Parent = card
			g.centerLabel.Text = tostring(players)
			g.centerLabel.TextSize = 14
			g.subLabel.Text = "/" .. tostring(maxP)
			g.subLabel.TextSize = 9
			g.setProgress(ratio, color)

			UI.label({
				Position = UDim2.fromOffset(78, 16),
				Size = UDim2.new(1, -86, 0, 22),
				Text = tostring(city.Name),
				TextSize = 15,
				ZIndex = 31,
				Parent = card,
			})
			UI.label({
				Position = UDim2.fromOffset(78, 38),
				Size = UDim2.new(1, -86, 0, 34),
				Text = if isCurrent
					then "📍 อยู่เซิร์ฟนี้"
					else (if full
						then "เต็มแล้ว"
						else (city.Tag or "พร้อมเข้าเล่น")),
				TextSize = 11,
				Font = UI.FontRegular,
				TextColor3 = if isCurrent then Color3.fromRGB(80, 220, 130) elseif full then P.Red else P.Sub,
				ZIndex = 31,
				Parent = card,
			})

			local btn = UI.button({
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 10, 1, -10),
				Size = UDim2.new(1, -20, 0, 32),
				BackgroundColor3 = if isPending
					then Color3.fromRGB(22, 46, 62)
					elseif isCurrent or full or (not city.Configured and not isMock) then Color3.fromRGB(
						10,
						12,
						20
					)
					else P.Pink,
				Text = if isPending
					then "กำลังเข้า..."
					elseif isCurrent then "เซิร์ฟปัจจุบัน"
					elseif full then "เต็ม"
					elseif not city.Configured and not isMock then "รอตั้ง PlaceId"
					else "เข้าร่วม",
				TextSize = 12,
				TextColor3 = if isPending
					then P.Cyan
					elseif isCurrent or full or (not city.Configured and not isMock) then P.Sub
					else Color3.fromRGB(22, 8, 18),
				ZIndex = 31,
				Parent = card,
			})
			if not isCurrent and not full and (city.Configured or isMock) and not isPending then
				btn.Activated:Connect(function()
					playClick()
					startQueueWarp(city)
				end)
			end
		end
	end

	local loading = false
	local function fetch()
		if loading then
			return
		end
		loading = true
		infoLbl.Text = "กำลังโหลด..."
		local ok, res = pcall(function()
			return GetServers:InvokeServer()
		end)
		loading = false
		if ok then
			lastData = res
			render()
		else
			infoLbl.Text = "โหลดไม่สำเร็จ"
		end
	end

	tabRp.Activated:Connect(function()
		activeTab = "Roleplay"
		render()
	end)
	tabTrain.Activated:Connect(function()
		activeTab = "Training"
		render()
	end)
	refreshBtn.Activated:Connect(function()
		playClick()
		task.spawn(fetch)
	end)

	ClientState.Changed:Connect(function(what)
		if what == "panel" then
			local open = (ClientState.openPanel == "servers")
			modal.Visible = open
			if open then
				task.spawn(fetch)
			else
				pendingToken += 1
				pendingCityId = nil
				queueStrip.Visible = false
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
