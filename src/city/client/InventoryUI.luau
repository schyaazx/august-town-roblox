--[[
	InventoryUI — หน้าต่างกระเป๋า 15 ช่อง (รองรับทั้งเมาส์และจอสัมผัส)
	- ช่อง 1-5 คือช่องลัด (Hotbar)
	- แตะช่องแรกเพื่อเลือกดูรายละเอียด + กด "ถือ/ใช้" หรือแตะอีกช่องเพื่อสลับตำแหน่ง/รวมกอง
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ItemDefs = require(ReplicatedStorage.Shared.ItemDefs)
local Net = require(ReplicatedStorage.Shared.Net)
local UI = require(ReplicatedStorage.Shared.UI)
local ClientState = require(script.Parent.ClientState)

local T = UI.Theme
local InvAction = Net.Event("InvAction")

local InventoryUI = {}

function InventoryUI.Init(screen: ScreenGui)
	local selectedSlot: number? = nil
	local moveMode = false

	local modal = UI.new("Frame", {
		Name = "InventoryModal",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromOffset(480, 390),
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
		Text = "🎒 กระเป๋าสัมภาระ (ช่อง 1-5 คือช่องลัด)",
		TextSize = 17,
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

	local grid = UI.new("Frame", {
		Position = UDim2.fromOffset(0, 38),
		Size = UDim2.new(1, 0, 0, 222),
		BackgroundTransparency = 1,
		ZIndex = 21,
		Parent = modal,
	}, {
		UI.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(82, 68),
			CellPadding = UDim2.fromOffset(9, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	-- แถบรายละเอียดด้านล่าง
	local detail = UI.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 88),
		BackgroundColor3 = T.Bg,
		ZIndex = 21,
		Parent = modal,
	}, {
		UI.corner(10),
		UI.stroke(T.Stroke, 1, 0.35),
		UI.padding(10),
	})

	local detailTitle = UI.label({
		Size = UDim2.new(0.6, 0, 0, 22),
		Text = "แตะเลือกช่องในกระเป๋า",
		TextSize = 15,
		ZIndex = 22,
		Parent = detail,
	})

	local detailDesc = UI.label({
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(0.58, 0, 0, 42),
		Text = "สามารถกดสลับช่องเพื่อจัดอาวุธไว้ช่อง 1-5 ได้",
		TextSize = 12,
		Font = UI.FontRegular,
		TextColor3 = T.SubText,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 22,
		Parent = detail,
	})

	local useBtn = UI.button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -92, 0.5, 0),
		Size = UDim2.fromOffset(84, 38),
		BackgroundColor3 = T.Accent,
		Text = "ใช้ / ถือ",
		TextSize = 14,
		Visible = false,
		ZIndex = 22,
		Parent = detail,
	})

	local moveBtn = UI.button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(84, 38),
		BackgroundColor3 = T.PanelLight,
		Text = "ย้ายช่อง",
		TextSize = 13,
		Visible = false,
		ZIndex = 22,
		Parent = detail,
	})

	type CellUI = {
		btn: TextButton,
		stroke: UIStroke,
		icon: TextLabel,
		name: TextLabel,
		count: TextLabel,
	}
	local cells: { CellUI } = {}

	local refresh: () -> ()

	for i = 1, Config.Player.InventorySlots do
		local btn = UI.new("TextButton", {
			LayoutOrder = i,
			BackgroundColor3 = T.PanelLight,
			Text = "",
			AutoButtonColor = true,
			ZIndex = 22,
			Parent = grid,
		}, {
			UI.corner(10),
		})
		local st = UI.stroke(T.Stroke, 1.2, 0.2)
		st.Parent = btn

		UI.label({
			Position = UDim2.fromOffset(6, 3),
			Size = UDim2.fromOffset(32, 14),
			Text = if i <= Config.Player.HotbarSlots then "[" .. tostring(i) .. "]" else tostring(i),
			TextSize = 11,
			TextColor3 = if i <= Config.Player.HotbarSlots then T.Accent else T.SubText,
			ZIndex = 23,
			Parent = btn,
		})

		local icon = UI.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.45, 0),
			Size = UDim2.fromOffset(40, 28),
			Text = "",
			TextSize = 22,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 23,
			Parent = btn,
		})

		local name = UI.label({
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -4),
			Size = UDim2.new(1, -8, 0, 14),
			Text = "",
			TextSize = 11,
			Font = UI.FontRegular,
			TextColor3 = T.Text,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 23,
			Parent = btn,
		})

		local count = UI.label({
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 3),
			Size = UDim2.fromOffset(34, 14),
			Text = "",
			TextSize = 11,
			TextColor3 = T.Yellow,
			TextXAlignment = Enum.TextXAlignment.Right,
			ZIndex = 23,
			Parent = btn,
		})

		btn.Activated:Connect(function()
			if selectedSlot and moveMode and selectedSlot ~= i then
				InvAction:FireServer("Swap", selectedSlot, i)
				selectedSlot = i
				moveMode = false
				refresh()
				return
			end
			selectedSlot = i
			moveMode = false
			refresh()
		end)

		cells[i] = { btn = btn, stroke = st, icon = icon, name = name, count = count }
	end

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

	moveBtn.Activated:Connect(function()
		if not selectedSlot then
			return
		end
		moveMode = not moveMode
		refresh()
	end)

	function refresh()
		for i = 1, Config.Player.InventorySlots do
			local c = cells[i]
			local slot = ClientState.inv[tostring(i)]
			local def = slot and ItemDefs[slot.Id]
			local isSel = (selectedSlot == i)
			local isEq = slot and def and def.Type == "Weapon" and ClientState.equipped == slot.Id

			if slot and def then
				c.icon.Text = def.Icon
				c.name.Text = def.Name
				c.count.Text = if slot.Count > 1 then "x" .. tostring(slot.Count) else ""
			else
				c.icon.Text = ""
				c.name.Text = ""
				c.count.Text = ""
			end

			if isSel then
				c.stroke.Color = if moveMode then T.Yellow else T.Accent2
				c.stroke.Thickness = 2.4
			elseif isEq then
				c.stroke.Color = T.Accent
				c.stroke.Thickness = 2
			else
				c.stroke.Color = T.Stroke
				c.stroke.Thickness = 1.2
			end
		end

		local slot = selectedSlot and ClientState.inv[tostring(selectedSlot)]
		local def = slot and ItemDefs[slot.Id]
		if selectedSlot and slot and def then
			detailTitle.Text = def.Icon .. " " .. def.Name .. (if slot.Count > 1 then " (x" .. slot.Count .. ")" else "")
			detailDesc.Text = if moveMode
				then "👉 แตะช่องปลายทางที่ต้องการย้ายไป..."
				else def.Description
			useBtn.Visible = true
			moveBtn.Visible = true
			if def.Type == "Weapon" then
				useBtn.Text = if ClientState.equipped == slot.Id then "เก็บอาวุธ" else "ถืออาวุธ"
			else
				useBtn.Text = "กดใช้"
			end
			moveBtn.Text = if moveMode then "ยกเลิกย้าย" else "ย้ายช่อง"
			moveBtn.BackgroundColor3 = if moveMode then T.Yellow else T.PanelLight
			moveBtn.TextColor3 = if moveMode then T.Bg else T.Text
		else
			moveMode = false
			detailTitle.Text = "แตะเลือกไอเทมในกระเป๋า"
			detailDesc.Text = "จัดอาวุธหรือผ้าพันแผลไว้ช่อง 1-5 เพื่อกดใช้งานเร็ว"
			useBtn.Visible = false
			moveBtn.Visible = false
		end
	end

	ClientState.Changed:Connect(function(what)
		if what == "inv" then
			refresh()
		elseif what == "panel" then
			local open = (ClientState.openPanel == "inventory")
			modal.Visible = open
			if not open then
				moveMode = false
			else
				refresh()
			end
		end
	end)
end

return InventoryUI
