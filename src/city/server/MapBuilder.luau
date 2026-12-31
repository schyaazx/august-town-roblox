--[[
	MapBuilder — สร้างเมืองตัวอย่างให้ทดสอบระบบได้ทันที
	ถ้าคุณทำแมพเองแล้ว ให้ใส่ทุกอย่างไว้ใน Workspace/Map → ระบบจะไม่สร้างของตัวอย่าง

	จุดสำคัญที่แมพของคุณควรมี:
	  - SpawnLocation             = จุดเกิด
	  - Part ชื่อ "HospitalSpawn" = จุดเกิดหลังไปโรงพยาบาล
	  - Part ที่ใส่ Tag "Shop"     = ร้านค้า
	  - Model ที่ใส่ Tag "Dummy"   = หุ่นซ้อมตี (ไม่บังคับ)
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local MapBuilder = {}

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function sign(text: string, color: Color3, cf: CFrame, parent: Instance)
	local board = part({
		Name = "Sign",
		Size = Vector3.new(14, 4, 0.5),
		CFrame = cf,
		Color = Color3.fromRGB(20, 20, 28),
		Material = Enum.Material.SmoothPlastic,
	}, parent)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
end

local function building(name: string, pos: Vector3, size: Vector3, color: Color3, parent: Instance)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	local h = size.Y
	-- ผนัง 4 ด้าน (เว้นประตูด้านหน้า)
	local t = 1
	part({
		Name = "Back",
		Size = Vector3.new(size.X, h, t),
		Position = pos + Vector3.new(0, h / 2, size.Z / 2),
		Color = color,
		Material = Enum.Material.Brick,
	}, model)
	part({
		Name = "Left",
		Size = Vector3.new(t, h, size.Z),
		Position = pos + Vector3.new(-size.X / 2, h / 2, 0),
		Color = color,
		Material = Enum.Material.Brick,
	}, model)
	part({
		Name = "Right",
		Size = Vector3.new(t, h, size.Z),
		Position = pos + Vector3.new(size.X / 2, h / 2, 0),
		Color = color,
		Material = Enum.Material.Brick,
	}, model)
	local side = (size.X - 8) / 2
	part({
		Name = "FrontL",
		Size = Vector3.new(side, h, t),
		Position = pos + Vector3.new(-size.X / 2 + side / 2, h / 2, -size.Z / 2),
		Color = color,
		Material = Enum.Material.Brick,
	}, model)
	part({
		Name = "FrontR",
		Size = Vector3.new(side, h, t),
		Position = pos + Vector3.new(size.X / 2 - side / 2, h / 2, -size.Z / 2),
		Color = color,
		Material = Enum.Material.Brick,
	}, model)
	part({
		Name = "FrontTop",
		Size = Vector3.new(8, h - 10, t),
		Position = pos + Vector3.new(0, 10 + (h - 10) / 2, -size.Z / 2),
		Color = color,
		Material = Enum.Material.Brick,
	}, model)
	part({
		Name = "Roof",
		Size = Vector3.new(size.X + 2, 1, size.Z + 2),
		Position = pos + Vector3.new(0, h + 0.5, 0),
		Color = Color3.fromRGB(50, 50, 55),
		Material = Enum.Material.Concrete,
	}, model)
	part({
		Name = "Floor",
		Size = Vector3.new(size.X, 0.4, size.Z),
		Position = pos + Vector3.new(0, 0.2, 0),
		Color = Color3.fromRGB(200, 200, 200),
		Material = Enum.Material.Marble,
	}, model)
	return model
end

local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)
local WeaponModels = require(script.Parent.WeaponModels)

local function dummy(pos: Vector3, parent: Instance, swingBat: boolean?, rigType: Enum.HumanoidRigType?)
	local targetRig = rigType or Enum.HumanoidRigType.R15
	local ok, model = pcall(function()
		local desc = Instance.new("HumanoidDescription")
		return Players:CreateHumanoidModelFromDescriptionAsync(desc, targetRig)
	end)
	if not ok or not model then
		return
	end
	local spawnCf = CFrame.new(pos + Vector3.new(0, 3, 0)) * CFrame.Angles(0, math.rad(180), 0)
	local rigLabel = if targetRig == Enum.HumanoidRigType.R6 then "R6" else "R15"
	model.Name = if swingBat
		then "หุ่นซ้อมสวนไม้"
		else ("หุ่นซ้อม " .. rigLabel)
	model:SetAttribute("SpawnCF", spawnCf)
	model:PivotTo(spawnCf)
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayName = if swingBat
		then "หุ่นซ้อมง้างไม้ (ซ้อมสวนอีโม)"
		else ("หุ่นซ้อม " .. rigLabel .. " (เล็งหัว/แทงหลัง)")
	hum.MaxHealth = 150
	hum.Health = 150
	hum.WalkSpeed = 0
	hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	hum.BreakJointsOnDeath = false
	local defaultAnimate = model:FindFirstChild("Animate")
	if defaultAnimate then
		defaultAnimate:Destroy()
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in animator:GetPlayingAnimationTracks() do
			track:Stop(0)
		end
	end
	model.Parent = parent
	CollectionService:AddTag(model, "Dummy")
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root:SetNetworkOwner(nil)
	end

	if swingBat then
		model:SetAttribute("Equipped", "Bat")
		WeaponModels.Attach(model, "Bat")
		local dummyPoses = { "BatSwing", "BatSwing2", "BatSwing3", "BatJawSwing" }
		local dummyPoseIdx = 0
		task.spawn(function()
			while model.Parent do
				task.wait(3.2)
				local ds = State.get(model)
				local now = os.clock()
				if not model:GetAttribute("Downed") and ds.execUntil <= now and ds.staggerUntil <= now then
					local windup = 0.85 -- ง้างให้เห็นชัด ๆ สำหรับฝึกจังหวะปากฉลามแทงสวนติดอีโม
					ds.windToken += 1
					local tok = ds.windToken
					ds.winding = { weapon = "Bat", token = tok, endsAt = now + windup }
					dummyPoseIdx = (dummyPoseIdx % #dummyPoses) + 1
					Remotes.Pose:FireAllClients(model, dummyPoses[dummyPoseIdx], windup)
					task.delay(windup, function()
						if ds.windToken == tok then
							ds.winding = nil
						end
					end)
				end
			end
		end)
	end
end

function MapBuilder.Build()
	if Workspace:FindFirstChild("Map") then
		return -- ใช้แมพของผู้สร้าง
	end

	-- ลบ SpawnLocation / ลายตารางเริ่มต้นของเทมเพลต Baseplate ไม่ให้ขวางสี่แยกถนน
	local defaultSpawn = Workspace:FindFirstChild("SpawnLocation")
	if defaultSpawn and defaultSpawn:IsA("SpawnLocation") then
		defaultSpawn:Destroy()
	end
	local bp = Workspace:FindFirstChild("Baseplate")
	if bp then
		for _, child in bp:GetChildren() do
			if child:IsA("Texture") then
				child:Destroy()
			end
		end
	end

	local map = Instance.new("Folder")
	map.Name = "Map"
	map.Parent = Workspace

	-- ถนน
	part({
		Name = "RoadNS",
		Size = Vector3.new(24, 0.2, 400),
		Position = Vector3.new(0, 0.1, 0),
		Color = Color3.fromRGB(35, 35, 38),
		Material = Enum.Material.Asphalt,
	}, map)
	part({
		Name = "RoadEW",
		Size = Vector3.new(400, 0.2, 24),
		Position = Vector3.new(0, 0.1, 0),
		Color = Color3.fromRGB(35, 35, 38),
		Material = Enum.Material.Asphalt,
	}, map)
	for i = -190, 190, 20 do
		if math.abs(i) > 14 then
			part({
				Name = "Line",
				Size = Vector3.new(0.6, 0.05, 8),
				Position = Vector3.new(0, 0.23, i),
				Color = Color3.fromRGB(240, 200, 40),
				Material = Enum.Material.Neon,
				CanCollide = false,
			}, map)
			part({
				Name = "Line",
				Size = Vector3.new(8, 0.05, 0.6),
				Position = Vector3.new(i, 0.23, 0),
				Color = Color3.fromRGB(240, 200, 40),
				Material = Enum.Material.Neon,
				CanCollide = false,
			}, map)
		end
	end

	-- จุดเกิด
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "SpawnLocation"
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.Position = Vector3.new(-30, 0.5, -30)
	spawn.Color = Color3.fromRGB(255, 70, 110)
	spawn.Material = Enum.Material.Neon
	spawn.Duration = 0
	spawn.Neutral = true
	spawn.Parent = map

	-- ร้านค้า
	local shop = building(
		"ร้านสะดวกซื้อ",
		Vector3.new(45, 0, -45),
		Vector3.new(30, 14, 24),
		Color3.fromRGB(70, 160, 90),
		map
	)
	sign("24 ชม.", Color3.fromRGB(90, 255, 140), CFrame.new(45, 16, -57.6), shop)
	local counter = part({
		Name = "ShopCounter",
		Size = Vector3.new(10, 3.5, 3),
		Position = Vector3.new(45, 1.75, -40),
		Color = Color3.fromRGB(240, 240, 240),
		Material = Enum.Material.SmoothPlastic,
	}, shop)
	counter:SetAttribute("ShopName", "ร้านสะดวกซื้อ")
	CollectionService:AddTag(counter, "Shop")

	-- โรงพยาบาล
	local hospital = building(
		"โรงพยาบาล",
		Vector3.new(-50, 0, 50),
		Vector3.new(36, 18, 30),
		Color3.fromRGB(230, 230, 235),
		map
	)
	sign("โรงพยาบาล", Color3.fromRGB(255, 60, 60), CFrame.new(-50, 20, 34.4), hospital)
	part({
		Name = "HospitalSpawn",
		Size = Vector3.new(8, 0.4, 8),
		Position = Vector3.new(-50, 0.6, 50),
		Color = Color3.fromRGB(255, 90, 90),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Transparency = 0.5,
	}, hospital)

	-- ลานซ้อมตี
	local arena = Instance.new("Folder")
	arena.Name = "ลานซ้อม"
	arena.Parent = map
	part({
		Name = "ArenaFloor",
		Size = Vector3.new(40, 0.4, 40),
		Position = Vector3.new(50, 0.2, 50),
		Color = Color3.fromRGB(120, 60, 60),
		Material = Enum.Material.Concrete,
	}, arena)
	sign("ลานซ้อมตี", Color3.fromRGB(255, 200, 60), CFrame.new(50, 6, 29.6), arena)
	for i = -1, 1 do
		local rigType = if i == -1 then Enum.HumanoidRigType.R6 else Enum.HumanoidRigType.R15
		task.spawn(dummy, Vector3.new(50 + i * 10, 0.4, 58), arena, i == 0, rigType)
	end

	-- ตึกประกอบฉาก
	local colors = {
		Color3.fromRGB(180, 140, 100),
		Color3.fromRGB(120, 130, 160),
		Color3.fromRGB(200, 180, 140),
		Color3.fromRGB(150, 90, 90),
	}
	local idx = 0
	for _, x in { -110, 110 } do
		for _, z in { -110, -170, 110, 170 } do
			idx += 1
			building(
				"ตึก" .. idx,
				Vector3.new(x, 0, z),
				Vector3.new(40, 24 + (idx % 3) * 8, 34),
				colors[(idx % #colors) + 1],
				map
			)
		end
	end
end

function MapBuilder.GetHospitalCFrame(): CFrame?
	local spawnPart = Workspace:FindFirstChild("HospitalSpawn", true)
	if spawnPart and spawnPart:IsA("BasePart") then
		return spawnPart.CFrame + Vector3.new(0, 3.5, 0)
	end
	return nil
end

return MapBuilder
