--[[
	NameTags — ป้ายชื่อเหนือหัว (ชื่อ + สถานะล้ม)
]]

local NameTags = {}

function NameTags.Attach(player: Player, char: Model)
	local head = char:WaitForChild("Head", 10) :: BasePart?
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not head then
		return
	end
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	local old = head:FindFirstChild("NameTag")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "NameTag"
	gui.Size = UDim2.fromOffset(200, 44)
	gui.StudsOffset = Vector3.new(0, 2.4, 0)
	gui.MaxDistance = 45
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0

	local name = Instance.new("TextLabel")
	name.Name = "PlayerName"
	name.BackgroundTransparency = 1
	name.Size = UDim2.new(1, 0, 0, 22)
	name.Font = Enum.Font.GothamBold
	name.TextSize = 16
	name.TextColor3 = Color3.new(1, 1, 1)
	name.TextStrokeTransparency = 0.4
	name.Text = player.DisplayName .. "  [" .. player.UserId % 1000 .. "]"
	name.Parent = gui

	local status = Instance.new("TextLabel")
	status.Name = "Status"
	status.BackgroundTransparency = 1
	status.Position = UDim2.fromOffset(0, 22)
	status.Size = UDim2.new(1, 0, 0, 18)
	status.Font = Enum.Font.GothamBold
	status.TextSize = 14
	status.TextColor3 = Color3.fromRGB(255, 80, 80)
	status.TextStrokeTransparency = 0.4
	status.Text = ""
	status.Parent = gui

	gui.Parent = head

	local function update()
		status.Text = if char:GetAttribute("Downed")
			then "☠ ล้ม — ต้องการความช่วยเหลือ"
			else ""
	end
	char:GetAttributeChangedSignal("Downed"):Connect(update)
	update()
end

return NameTags
