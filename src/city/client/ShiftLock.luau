--[[
	ShiftLock — ระบบล็อคมุมมองข้ามไหล่ด้วยปุ่ม Alt (LeftAlt / RightAlt)
	- แยกออกจากปุ่ม LeftShift (วิ่งสปรินต์) 100% ไม่ตีกัน
	- มีจุดเป้าเล็งกลางจอแบบ FiveM
	- ปลดล็อคเมาส์ให้อัตโนมัติเวลาเปิดหน้าต่างกระเป๋า / ร้านค้า / เมนู / Admin Panel หรือตอนสลบ
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ClientState = require(script.Parent.ClientState)

local ShiftLock = {}

local LocalPlayer = Players.LocalPlayer
local enabled = false
local offsetX = 0
local crosshair: Frame? = nil

function ShiftLock.IsEnabled(): boolean
	return enabled
end

function ShiftLock.IsActiveLock(): boolean
	return enabled
		and not UserInputService.TouchEnabled
		and ClientState.openPanel == nil
		and not ClientState.downed
end

function ShiftLock.GetOffsetX(): number
	return offsetX
end

function ShiftLock.SetEnabled(on: boolean)
	if UserInputService.TouchEnabled then
		return
	end
	enabled = on
	if not enabled then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

function ShiftLock.Toggle()
	ShiftLock.SetEnabled(not enabled)
end

-- ปิด ShiftLock เดิมของ Roblox ที่ผูกกับ LeftShift ทิ้งถาวร
local function disableDefaultRobloxShiftLock()
	task.spawn(function()
		ContextActionService:UnbindAction("MouseLockSwitchAction")
		local ps = LocalPlayer:WaitForChild("PlayerScripts", 10)
		local pm = ps and ps:WaitForChild("PlayerModule", 10)
		if pm then
			local boundKeys = pm:FindFirstChild("BoundKeys", true)
			if boundKeys and boundKeys:IsA("StringValue") then
				boundKeys.Value = ""
			end
		end
		ContextActionService:UnbindAction("MouseLockSwitchAction")
	end)
end

function ShiftLock.Init(screen: ScreenGui)
	disableDefaultRobloxShiftLock()

	-- จุดเล็งกลางจอเล็ก ๆ สไตล์ FiveM
	local dot = Instance.new("Frame")
	dot.Name = "ShiftLockReticle"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(6, 6)
	dot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	dot.BorderSizePixel = 0
	dot.Visible = false
	dot.ZIndex = 40
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = dot
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(15, 15, 20)
	stroke.Thickness = 1.5
	stroke.Transparency = 0.2
	stroke.Parent = dot
	dot.Parent = screen
	crosshair = dot

	-- ผูกปุ่ม LeftAlt / RightAlt
	ContextActionService:BindActionAtPriority(
		"AugustAltShiftLock",
		function(_, state)
			if state == Enum.UserInputState.Begin then
				ShiftLock.Toggle()
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.LeftAlt,
		Enum.KeyCode.RightAlt
	)

	-- อัปเดตมุมมองและการหันตัวละครทุกเฟรม
	RunService.RenderStepped:Connect(function(dt)
		local active = ShiftLock.IsActiveLock()
		local targetX = if active then 1.75 else 0
		offsetX += (targetX - offsetX) * math.min(1, dt * 16)

		if crosshair then
			(crosshair :: Frame).Visible = active
		end

		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?

		if active then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
			UserInputService.MouseIconEnabled = false

			-- ถ้าไม่ได้กดคลิกขวา Lock-on เป้าอยู่ ให้หันตัวตามทิศกล้องแบบ ShiftLock
			if hum and root and not root.Anchored and ClientState.locked == nil then
				hum.AutoRotate = false
				local cam = Workspace.CurrentCamera
				if cam then
					local look = cam.CFrame.LookVector
					local flat = Vector3.new(look.X, 0, look.Z)
					if flat.Magnitude > 0.01 then
						root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
					end
				end
			end
		else
			if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
				UserInputService.MouseBehavior = Enum.MouseBehavior.Default
				UserInputService.MouseIconEnabled = true
			end
			if hum and ClientState.locked == nil and not (char and char:GetAttribute("Downed")) then
				hum.AutoRotate = true
			end
		end
	end)
end

return ShiftLock
