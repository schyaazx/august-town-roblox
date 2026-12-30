--[[
	WeaponModels — สร้างโมเดลอาวุธติดมือขวา
	ถ้ามีโมเดลของคุณเองใน ServerStorage/WeaponModels/<ItemId> (Model ที่มี PrimaryPart = ด้ามจับ)
	ระบบจะใช้โมเดลนั้นแทนของที่สร้างจากโค้ด
]]

local ServerStorage = game:GetService("ServerStorage")

local WeaponModels = {}

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Anchored = false
	return p
end

local function weld(a: BasePart, b: BasePart, c0: CFrame)
	local w = Instance.new("Weld")
	w.Part0 = a
	w.Part1 = b
	w.C0 = c0
	w.Parent = b
end

local function addTrail(part: BasePart, p0: Vector3, p1: Vector3, color: Color3, lifetime: number)
	local a0 = Instance.new("Attachment")
	a0.Name = "TrailA0"
	a0.Position = p0
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Name = "TrailA1"
	a1.Position = p1
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Name = "SwingTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(color)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = lifetime
	trail.MinLength = 0.15
	trail.FaceCamera = true
	trail.LightEmission = 0.4
	trail.Enabled = false
	trail.Parent = part
end

local builders: { [string]: () -> Model } = {
	Bat = function()
		local model = Instance.new("Model")
		local handle = makePart("Handle", Vector3.new(0.28, 1.1, 0.28), Color3.fromRGB(40, 30, 25), Enum.Material.Fabric)
		handle.Shape = Enum.PartType.Cylinder
		handle.Size = Vector3.new(1.1, 0.28, 0.28)
		handle.Parent = model
		local body = makePart("Body", Vector3.new(2.6, 0.42, 0.42), Color3.fromRGB(170, 120, 70), Enum.Material.Wood)
		body.Shape = Enum.PartType.Cylinder
		body.Parent = model
		weld(handle, body, CFrame.new(1.8, 0, 0))
		addTrail(body, Vector3.new(0.3, 0, 0), Vector3.new(1.3, 0, 0), Color3.fromRGB(255, 220, 170), 0.14)
		model.PrimaryPart = handle
		return model
	end,
	Knife = function()
		local model = Instance.new("Model")
		local handle = makePart("Handle", Vector3.new(0.22, 0.6, 0.3), Color3.fromRGB(25, 25, 25), Enum.Material.SmoothPlastic)
		handle.Parent = model
		local blade = makePart("Blade", Vector3.new(0.06, 1.05, 0.32), Color3.fromRGB(210, 215, 225), Enum.Material.Metal)
		blade.Parent = model
		weld(handle, blade, CFrame.new(0, 0.82, 0))
		local guard = makePart("Guard", Vector3.new(0.3, 0.08, 0.5), Color3.fromRGB(60, 60, 60), Enum.Material.Metal)
		guard.Parent = model
		weld(handle, guard, CFrame.new(0, 0.32, 0))
		addTrail(blade, Vector3.new(0, -0.2, 0), Vector3.new(0, 0.52, 0), Color3.fromRGB(255, 70, 100), 0.11)
		model.PrimaryPart = handle
		return model
	end,
}

-- มุมการถือแยกตาม Rig (R15 RightHand กับ R6 Right Arm ยาวและตำแหน่งมือต่างกัน)
local gripsR15: { [string]: CFrame } = {
	Bat = CFrame.new(0, -0.18, -0.05) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(-30)),
	Knife = CFrame.new(0, -0.18, -0.12) * CFrame.Angles(math.rad(-135), 0, 0),
}

local gripsR6: { [string]: CFrame } = {
	Bat = CFrame.new(0, -0.95, -0.05) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(-30)),
	Knife = CFrame.new(0, -0.95, -0.15) * CFrame.Angles(math.rad(-135), 0, 0),
}

function WeaponModels.Remove(char: Model)
	local existing = char:FindFirstChild("HeldWeapon")
	if existing then
		existing:Destroy()
	end
end

function WeaponModels.Attach(char: Model, itemId: string)
	WeaponModels.Remove(char)
	local hand = (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")) :: BasePart?
	if not hand then
		return
	end
	local model: Model? = nil
	local folder = ServerStorage:FindFirstChild("WeaponModels")
	local custom = folder and folder:FindFirstChild(itemId)
	if custom and custom:IsA("Model") and custom.PrimaryPart then
		model = custom:Clone()
		for _, d in (model :: Model):GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.CanCollide = false
				d.Massless = true
			end
		end
	elseif builders[itemId] then
		model = builders[itemId]()
	end
	if not model or not model.PrimaryPart then
		return
	end
	local isR6 = hand.Name == "Right Arm"
	local grips = if isR6 then gripsR6 else gripsR15
	local fallbackGrip = if isR6 then CFrame.new(0, -0.95, 0) else CFrame.new(0, -0.18, 0)
	model.Name = "HeldWeapon"
	weld(hand, model.PrimaryPart, grips[itemId] or fallbackGrip)
	model.Parent = char
end

return WeaponModels
