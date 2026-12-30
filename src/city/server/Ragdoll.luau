--[[
	Ragdoll — ทำตัวละครล้มแบบฟิสิกส์ (R15 AnimationConstraint/Motor6D และ R6 Motor6D)
	เซิร์ฟเวอร์ปิดข้อต่อและใช้ BallSocketConstraint (รองรับทั้ง Avatar Joint Upgrade และแบบเก่า)
	แล้ว Client เจ้าของตัวละครจะเปลี่ยน Humanoid เป็น Physics (ส่วน NPC/Dummy จะใช้ PlatformStand)
]]

local Players = game:GetService("Players")

local Ragdoll = {}

local function partFromAttachment(att: Attachment?): BasePart?
	if not att then
		return nil
	end
	local parent = att.Parent
	if parent and parent:IsA("BasePart") then
		return parent
	end
	return att:FindFirstAncestorOfClass("BasePart")
end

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

	for _, inst in char:GetDescendants() do
		if inst:IsA("Motor6D") and inst.Part0 and inst.Part1 and inst.Name ~= "Root" and inst.Name ~= "RootJoint" then
			local a0 = Instance.new("Attachment")
			a0.Name = "RagA0"
			a0.CFrame = inst.C0
			a0.Parent = inst.Part0
			local a1 = Instance.new("Attachment")
			a1.Name = "RagA1"
			a1.CFrame = inst.C1
			a1.Parent = inst.Part1
			local socket = Instance.new("BallSocketConstraint")
			socket.Name = "RagSocket"
			socket.Attachment0 = a0
			socket.Attachment1 = a1
			socket.LimitsEnabled = true
			socket.UpperAngle = 50
			socket.TwistLimitsEnabled = true
			socket.TwistLowerAngle = -40
			socket.TwistUpperAngle = 40
			socket.Parent = inst.Parent
			inst.Enabled = false
		elseif inst:IsA("AnimationConstraint") then
			local part0 = partFromAttachment(inst.Attachment0)
			local part1 = partFromAttachment(inst.Attachment1)
			local isRoot = inst.Name == "Root" or (part0 ~= nil and part0.Name == "HumanoidRootPart")
			if not isRoot then
				inst.Enabled = false
				if inst.Attachment0 and inst.Attachment1 and part1 then
					local parent = inst.Parent
					if not (parent and parent:FindFirstChildOfClass("BallSocketConstraint")) then
						local socket = Instance.new("BallSocketConstraint")
						socket.Name = "RagSocket"
						socket.Attachment0 = inst.Attachment0
						socket.Attachment1 = inst.Attachment1
						socket.LimitsEnabled = true
						socket.UpperAngle = 50
						socket.TwistLimitsEnabled = true
						socket.TwistLowerAngle = -40
						socket.TwistUpperAngle = 40
						socket.Parent = parent or part1
					end
				end
			end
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

	if hum and Players:GetPlayerFromCharacter(char) == nil then
		hum.PlatformStand = true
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
		elseif inst:IsA("AnimationConstraint") then
			inst.Enabled = true
			inst.IsKinematic = true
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
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum and Players:GetPlayerFromCharacter(char) == nil then
		hum.PlatformStand = false
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

return Ragdoll
