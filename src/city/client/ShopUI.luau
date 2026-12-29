--[[
	ShopUI — หน้าต่างร้านค้าเมื่อกด E ที่เคาน์เตอร์ร้านสะดวกซื้อ
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemDefs = require(ReplicatedStorage.Shared.ItemDefs)
local Net = require(ReplicatedStorage.Shared.Net)
local UI = require(ReplicatedStorage.Shared.UI)
local ClientState = require(script.Parent.ClientState)
local HUD = require(script.Parent.HUD)

local T = UI.Theme
local OpenShop = Net.Event("OpenShop")
local Buy = Net.Function("Buy")

local ShopUI = {}

function ShopUI.Init(screen: ScreenGui)
	local modal = UI.new("Frame", {
		Name = "ShopModal",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromOffset(440, 360),
		BackgroundColor3 = T.Panel,
		Visible = false,
		ZIndex = 20,
		Parent = screen,
	}, {
		UI.corner(14),
		UI.stroke(T.Stroke, 1.5, 0.15),
		UI.padding(16),
	})

	UI.label({
		Size = UDim2.new(1, -40, 0, 26),
		Text = "🏪 ร้านสะดวกซื้อ 24 ชม.",
		TextSize = 18,
		ZIndex = 21,
		Parent = modal,
	})

	local closeBtn = UI.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = T.PanelLight,
		Text = "✕",
		TextSize = 14,
		ZIndex = 21,
		Parent = modal,
	})
	closeBtn.Activated:Connect(function()
		ClientState.SetPanel(nil)
	end)

	local list = UI.new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 38),
		Size = UDim2.new(1, 0, 1, -38),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 21,
		Parent = modal,
	}, {
		UI.new("UIListLayout", {
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	local busy = false

	local function renderItems(items: { { Id: string, Price: number } })
		for _, child in list:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end

		for idx, entry in items do
			local def = ItemDefs[entry.Id]
			if def then
				local row = UI.new("Frame", {
					LayoutOrder = idx,
					Size = UDim2.new(1, -6, 0, 66),
					BackgroundColor3 = T.PanelLight,
					ZIndex = 22,
					Parent = list,
				}, {
					UI.corner(10),
					UI.stroke(T.Stroke, 1, 0.35),
					UI.padding(10),
				})

				UI.label({
					Size = UDim2.fromOffset(38, 44),
					Text = def.Icon,
					TextSize = 26,
					TextXAlignment = Enum.TextXAlignment.Center,
					ZIndex = 23,
					Parent = row,
				})

				UI.label({
					Position = UDim2.fromOffset(46, 2),
					Size = UDim2.new(1, -150, 0, 20),
					Text = def.Name .. "  •  $" .. UI.formatNumber(entry.Price),
					TextSize = 14,
					TextColor3 = T.Text,
					ZIndex = 23,
					Parent = row,
				})

				UI.label({
					Position = UDim2.fromOffset(46, 24),
					Size = UDim2.new(1, -150, 0, 22),
					Text = def.Description,
					TextSize = 12,
					Font = UI.FontRegular,
					TextColor3 = T.SubText,
					TextTruncate = Enum.TextTruncate.AtEnd,
					ZIndex = 23,
					Parent = row,
				})

				local buyBtn = UI.button({
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.fromScale(1, 0.5),
					Size = UDim2.fromOffset(88, 36),
					BackgroundColor3 = T.Green,
					TextColor3 = T.Bg,
					Text = "ซื้อ",
					TextSize = 14,
					ZIndex = 23,
					Parent = row,
				})

				buyBtn.Activated:Connect(function()
					if busy then
						return
					end
					busy = true
					local ok, msg = Buy:InvokeServer(entry.Id, 1)
					busy = false
					HUD.Notify(tostring(msg), if ok then "good" else "bad")
				end)
			end
		end
	end

	OpenShop.OnClientEvent:Connect(function(items)
		if type(items) == "table" then
			renderItems(items)
			ClientState.SetPanel("shop")
		end
	end)

	ClientState.Changed:Connect(function(what)
		if what == "panel" then
			modal.Visible = (ClientState.openPanel == "shop")
		end
	end)
end

return ShopUI
