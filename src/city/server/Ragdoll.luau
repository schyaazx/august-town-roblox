--[[
	Ragdoll — ทำตัวละครล้มแบบฟิสิกส์ (R15/R6)
	เซิร์ฟเวอร์สร้าง BallSocket แทน Motor6D แล้ว Client เจ้าของตัวละครจะเปลี่ยน Humanoid เป็น Physics
]]

local Ragdoll = {}

function Ragdoll.Enable(char: Model)
	if char:GetAttribute("Ragdolled") then
		return
	end
	char:SetAttribute("Ragdolled", true)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.RequiresNeck = false
		hum.BreakJointsOnDeath = false
	end
	for _, motor in char:GetDescendants() do
		if motor:IsA("Motor6D") and motor.Part0 and motor.Part1 and motor.Name ~= "Root" and motor.Name ~= "RootJoint" then
			local a0 = Instance.new("Attachment")
			a0.Name = "RagA0"
			a0.CFrame = motor.C0
			a0.Parent = motor.Part0
			local a1 = Instance.new("Attachment")
			a1.Name = "RagA1"
			a1.CFrame = motor.C1
			a1.Parent = motor.Part1
			local socket = Instance.new("BallSocketConstraint")
			socket.Name = "RagSocket"
			socket.Attachment0 = a0
			socket.Attachment1 = a1
			socket.LimitsEnabled = true
			socket.UpperAngle = 50
			socket.TwistLimitsEnabled = true
			socket.TwistLowerAngle = -40
			socket.TwistUpperAngle = 40
			socket.Parent = motor.Parent
			motor.Enabled = false
		end
	end
	for _, part in char:GetChildren() do
		if part:IsA("BasePart") then
			if part.Name == "HumanoidRootPart" then
				part.CanCollide = false
			elseif part.Name ~= "Head" then
				part.CanCollide = true
			end
		end
	end
end

function Ragdoll.Disable(char: Model)
	if not char:GetAttribute("Ragdolled") then
		return
	end
	char:SetAttribute("Ragdolled", nil)
	for _, inst in char:GetDescendants() do
		if inst.Name == "RagSocket" or inst.Name == "RagA0" or inst.Name == "RagA1" then
			inst:Destroy()
		elseif inst:IsA("Motor6D") then
			inst.Enabled = true
		end
	end
	for _, part in char:GetChildren() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			part.CanCollide = false
		end
	end
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CanCollide = true
	end
end

return Ragdoll
