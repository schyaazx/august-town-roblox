--[[
	CombatController — ควบคุมการต่อสู้และการเคลื่อนไหวแบบ FiveM ฝั่ง Client (PC + มือถือ)

	PC:
	  คลิกซ้าย         = ตี / แทง (ส่งตำแหน่งเล็งเมาส์เพื่อเช็คตีเข้าหัวติด 100)
	  คลิกขวาค้าง       = ล็อคเป้า (หันหาเป้าตลอด)
	  LeftShift ค้าง   = วิ่งสปรินต์ FiveM
	  LeftCtrl หรือ V  = ย่อตัว / ย่อง Stealth FiveM (กดสลับ)
	  C                = พุ่งหลบ (อมตะชั่วคราว)
	  Z                = รำ FiveM (ออกรำแล้วตีทันที = ง้างไว + โอกาสติดหัว/ติดอีโมพุ่ง!)
	  X                = เมนูท่าทาง
	  1-5              = ถืออาวุธ / ใช้ของ ในช่องลัด
	  I / B            = กระเป๋า
	  H                = ไปโรงพยาบาล (ตอนล้มครบเวลา)
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local WeaponDefs = require(ReplicatedStorage.Shared.WeaponDefs)
local ClientState = require(script.Parent.ClientState)
local Poses = require(script.Parent.Poses)
local ShiftLock = require(script.Parent.ShiftLock)

local Remotes = {
	Attack = Net.Event("Attack"),
	Dodge = Net.Event("Dodge"),
	Ram = Net.Event("Ram"),
	MoveState = Net.Event("MoveState"),
	Emote = Net.Event("Emote"),
	InvAction = Net.Event("InvAction"),
	RequestRespawn = Net.Event("RequestRespawn"),
}

local CombatController = {}

local LocalPlayer = Players.LocalPlayer
local C = Config.Combat

local lastAttack = 0
local lastDodge = 0
local lockHeld = false
local marker: BillboardGui? = nil
local crouchCameraY = 0

local function getChar(): (Model?, Humanoid?, BasePart?)
	local char = LocalPlayer.Character
	if not char then
		return nil, nil, nil
	end
	return char, char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function canAct(): boolean
	local char, hum = getChar()
	if not char or not hum or hum.Health <= 0 then
		return false
	end
	if char:GetAttribute("Downed") then
		return false
	end
	return true
end

-- หาตำแหน่ง 3D ที่ผู้เล่นกำลังเล็งเมาส์/กล้องอยู่ (ใช้เช็คไม้ตีเข้าหัวติด 100)
local function getAimPoint(lockedTarget: Model?): Vector3?
	local cam = Workspace.CurrentCamera
	local char = LocalPlayer.Character
	if not cam or not char then
		return nil
	end
	local mousePos = UserInputService:GetMouseLocation()
	local unitRay = cam:ViewportPointToRay(mousePos.X, mousePos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local hit = Workspace:Raycast(unitRay.Origin, unitRay.Direction * 45, params)
	if hit then
		return hit.Position
	end
	-- ถ้าล็อคเป้าอยู่และกล้องเชิดขึ้นระดับหัว ให้ช่วยเล็งจุดหัวของเป้าที่ล็อค
	if lockedTarget and cam.CFrame.LookVector.Y > -0.18 then
		local head = lockedTarget:FindFirstChild("Head") :: BasePart?
		if head then
			return head.Position
		end
	end
	return unitRay.Origin + unitRay.Direction * 14
end

-- ======================== ล็อคเป้า ========================

local function candidates(): { Model }
	local list = {}
	for _, p in Players:GetPlayers() do
		if p ~= LocalPlayer and p.Character then
			table.insert(list, p.Character)
		end
	end
	for _, d in CollectionService:GetTagged("Dummy") do
		if d:IsA("Model") then
			table.insert(list, d)
		end
	end
	return list
end

local function validTarget(target: Model?): boolean
	if not target or not target.Parent then
		return false
	end
	local hum = target:FindFirstChildOfClass("Humanoid")
	local root = target:FindFirstChild("HumanoidRootPart") :: BasePart?
	local _, _, myRoot = getChar()
	if not hum or hum.Health <= 0 or not root or not myRoot or target:GetAttribute("Downed") then
		return false
	end
	return (root.Position - myRoot.Position).Magnitude <= C.LockRange + 5
end

local function findLockTarget(): Model?
	local _, _, myRoot = getChar()
	local cam = Workspace.CurrentCamera
	if not myRoot or not cam then
		return nil
	end
	local camLook = cam.CFrame.LookVector
	local best, bestScore = nil, -math.huge
	for _, char in candidates() do
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 and not char:GetAttribute("Downed") then
			local offset = root.Position - myRoot.Position
			local dist = offset.Magnitude
			if dist <= C.LockRange and dist > 0.1 then
				local dot = camLook:Dot(offset.Unit)
				local score = dot * 2 - dist / C.LockRange
				if dot > 0.2 and score > bestScore then
					best, bestScore = char, score
				end
			end
		end
	end
	return best
end

local function setMarker(target: Model?)
	if marker then
		marker:Destroy()
		marker = nil
	end
	if not target then
		return
	end
	local head = target:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "LockMarker"
	gui.Size = UDim2.fromOffset(34, 34)
	gui.StudsOffset = Vector3.new(0, 3.6, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "▼"
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 60, 90)
	label.TextStrokeTransparency = 0.3
	label.Parent = gui
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	marker = gui
end

function CombatController.SetLock(on: boolean)
	local _, hum = getChar()
	if on and canAct() then
		local target = findLockTarget()
		ClientState.locked = target
		lockHeld = target ~= nil
	else
		ClientState.locked = nil
		lockHeld = false
	end
	if hum then
		hum.AutoRotate = not lockHeld and not ShiftLock.IsActiveLock()
	end
	setMarker(ClientState.locked)
	ClientState.Fire("lock")
end

function CombatController.ToggleLock()
	CombatController.SetLock(not lockHeld)
end

-- ======================== ตี + ก้าวส่งตัวแบบ FiveM ========================

local function stepLunge(root: BasePart, speed: number)
	if speed <= 0 then
		return
	end
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then
		return
	end
	local dir = flat.Unit
	local att = Instance.new("Attachment")
	att.Name = "LungeAtt"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	lv.PlaneVelocity = Vector2.new(dir.X, dir.Z) * speed
	lv.MaxForce = 6e5
	lv.Parent = root
	task.delay(0.11, function()
		lv:Destroy()
		att:Destroy()
	end)
end

function CombatController.Attack()
	if not canAct() then
		return
	end
	local char, hum, root = getChar()
	if not char or not hum or not root or hum.WalkSpeed <= 0.5 then
		return
	end
	local weaponId = (char:GetAttribute("Equipped") :: string?) or "Fists"
	local def = WeaponDefs[weaponId] or WeaponDefs.Fists
	local t = os.clock()
	if t - lastAttack < def.Cooldown then
		return
	end
	lastAttack = t
	local target = if validTarget(ClientState.locked) then ClientState.locked else nil
	local aimPoint = getAimPoint(target)
	Remotes.Attack:FireServer(target, aimPoint)

	-- ก้าวพุ่งเข้าหาเป้าสั้น ๆ จังหวะออกอาวุธแบบ FiveM
	if def.LungeSpeed and (target ~= nil or hum.MoveDirection.Magnitude > 0.15) then
		task.delay(math.max(0.02, def.Windup * 0.55), function()
			if root.Parent and canAct() and hum.WalkSpeed > 0.5 then
				stepLunge(root, def.LungeSpeed)
			end
		end)
	end
end

-- ======================== วิ่งสปรินต์ / ย่อตัว FiveM ========================

function CombatController.SetSprint(on: boolean)
	if on and not canAct() then
		return
	end
	Remotes.MoveState:FireServer("Sprint", on)
end

function CombatController.ToggleSprint()
	local char = LocalPlayer.Character
	local cur = char ~= nil and char:GetAttribute("Sprinting") == true
	CombatController.SetSprint(not cur)
end

function CombatController.ToggleCrouch()
	if not canAct() then
		return
	end
	local char = LocalPlayer.Character :: Model
	local cur = char:GetAttribute("Crouching") == true
	Remotes.MoveState:FireServer("Crouch", not cur)
end

function CombatController.GetBaseCameraY(): number
	return crouchCameraY
end

-- ======================== หลบ ========================

function CombatController.Dodge()
	if not canAct() then
		return
	end
	local _, hum, root = getChar()
	if not hum or not root then
		return
	end
	local t = os.clock()
	if t - lastDodge < C.DodgeCooldown then
		return
	end
	if hum.WalkSpeed <= 0.5 then
		return
	end
	lastDodge = t
	Remotes.Dodge:FireServer()

	local dir = hum.MoveDirection
	if dir.Magnitude < 0.1 then
		dir = -root.CFrame.LookVector
	end
	dir = Vector3.new(dir.X, 0, dir.Z).Unit

	local att = Instance.new("Attachment")
	att.Name = "DodgeAttachment"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	lv.PlaneVelocity = Vector2.new(dir.X, dir.Z) * C.DodgeSpeed
	lv.MaxForce = 1e6
	lv.Parent = root
	Poses.Play(LocalPlayer.Character, "Dodge", C.DodgeDuration * 0.7)
	task.delay(C.DodgeDuration * 0.6, function()
		lv:Destroy()
		att:Destroy()
	end)
end

-- ======================== รำ / ท่าทาง ========================

function CombatController.ToggleRam()
	if not canAct() then
		return
	end
	local char = LocalPlayer.Character :: Model
	Remotes.Ram:FireServer(not char:GetAttribute("Ram"))
end

function CombatController.Emote(name: string)
	if canAct() then
		Remotes.Emote:FireServer(name)
	end
end

function CombatController.Equip(slot: number)
	Remotes.InvAction:FireServer("Equip", slot)
end

function CombatController.RequestRespawn()
	Remotes.RequestRespawn:FireServer()
end

-- ======================== ล้ม (ragdoll ฝั่ง Client) ========================

local function hookCharacter(char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then
		return
	end
	local h = hum :: Humanoid
	h:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	local function update()
		local downed = char:GetAttribute("Downed") == true
		if downed then
			CombatController.SetLock(false)
			h:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
			h:ChangeState(Enum.HumanoidStateType.Physics)
		else
			h:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true)
			if h:GetState() == Enum.HumanoidStateType.Physics then
				h:ChangeState(Enum.HumanoidStateType.GettingUp)
			end
		end
	end
	char:GetAttributeChangedSignal("Downed"):Connect(update)
	update()
end

-- ======================== Init ========================

function CombatController.Init()
	if LocalPlayer.Character then
		task.spawn(hookCharacter, LocalPlayer.Character)
	end
	LocalPlayer.CharacterAdded:Connect(function(char)
		lockHeld = false
		crouchCameraY = 0
		ClientState.locked = nil
		setMarker(nil)
		task.spawn(hookCharacter, char)
	end)

	local hotkeys = {
		[Enum.KeyCode.One] = 1,
		[Enum.KeyCode.Two] = 2,
		[Enum.KeyCode.Three] = 3,
		[Enum.KeyCode.Four] = 4,
		[Enum.KeyCode.Five] = 5,
		[Enum.KeyCode.Six] = 6,
		[Enum.KeyCode.Seven] = 7,
	}

	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseButton2 and not processed then
			CombatController.SetLock(true)
			return
		end
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if ClientState.openPanel == nil or ClientState.openPanel == "emote" then
				CombatController.Attack()
			end
		elseif input.KeyCode == Enum.KeyCode.LeftShift then
			CombatController.SetSprint(true)
		elseif input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.V then
			CombatController.ToggleCrouch()
		elseif input.KeyCode == Enum.KeyCode.C then
			CombatController.Dodge()
		elseif input.KeyCode == Enum.KeyCode.Z then
			CombatController.ToggleRam()
		elseif input.KeyCode == Enum.KeyCode.X then
			ClientState.TogglePanel("emote")
		elseif input.KeyCode == Enum.KeyCode.I or input.KeyCode == Enum.KeyCode.B then
			ClientState.TogglePanel("inventory")
		elseif input.KeyCode == Enum.KeyCode.M then
			ClientState.TogglePanel("servers")
		elseif input.KeyCode == Enum.KeyCode.H then
			if ClientState.downed then
				CombatController.RequestRespawn()
			end
		elseif input.KeyCode == Enum.KeyCode.F2 then
			if LocalPlayer:GetAttribute("IsAdmin") == true then
				ClientState.TogglePanel("admin")
			end
		elseif input.KeyCode == Enum.KeyCode.Escape then
			ClientState.SetPanel(nil)
		elseif hotkeys[input.KeyCode] then
			CombatController.Equip(hotkeys[input.KeyCode])
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 and not UserInputService.TouchEnabled then
			CombatController.SetLock(false)
		elseif input.KeyCode == Enum.KeyCode.LeftShift and not UserInputService.TouchEnabled then
			CombatController.SetSprint(false)
		end
	end)

	-- หันหาเป้าทุกเฟรมตอนล็อค + ผสมมุมกล้อง ShiftLock (Alt) และย่อตัวแบบสมูท
	RunService.RenderStepped:Connect(function(dt)
		local char, hum, root = getChar()
		if char and hum then
			local targetY = if char:GetAttribute("Crouching") == true then -0.95 else 0
			crouchCameraY += (targetY - crouchCameraY) * math.min(1, dt * 14)
			hum.CameraOffset = Vector3.new(ShiftLock.GetOffsetX(), crouchCameraY, 0)
		end

		if not lockHeld then
			return
		end
		local target = ClientState.locked
		if not validTarget(target) then
			CombatController.SetLock(false)
			return
		end
		local tRoot = (target :: Model):FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hum or not root or not tRoot or root.Anchored then
			return
		end
		local flat = Vector3.new(tRoot.Position.X, root.Position.Y, tRoot.Position.Z)
		if (flat - root.Position).Magnitude > 0.5 then
			root.CFrame = CFrame.lookAt(root.Position, flat)
		end
	end)
end

return CombatController
