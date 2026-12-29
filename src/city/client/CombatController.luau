--[[
	CombatController — ควบคุมการต่อสู้ฝั่ง Client (PC + มือถือ)

	PC:
	  คลิกซ้าย   = ตี / แทง
	  คลิกขวาค้าง = ล็อคเป้า (หันหาเป้าตลอด)
	  C          = หลบ
	  Z          = รำ (เปิด/ปิด)
	  X          = ท่าทาง
	  1-5        = ถืออาวุธ / ใช้ของ ในช่องลัด
	  I / B      = กระเป๋า
	  H          = ไปโรงพยาบาล (ตอนล้มครบเวลา)
	มือถือ: ใช้ปุ่มบนจอ (MobileControls เรียกฟังก์ชันในนี้)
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

local Remotes = {
	Attack = Net.Event("Attack"),
	Dodge = Net.Event("Dodge"),
	Ram = Net.Event("Ram"),
	Emote = Net.Event("Emote"),
	InvAction = Net.Event("InvAction"),
	RequestRespawn = Net.Event("RequestRespawn"),
}

local CombatController = {}

local LocalPlayer = Players.LocalPlayer
local C = Config.Combat

local lastAttack = 0
local lastDodge = 0
local lockHeld = false -- PC: คลิกขวาค้าง / มือถือ: กดสลับ
local marker: BillboardGui? = nil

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
				-- ให้คะแนนตามทิศกล้อง + ระยะใกล้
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
		hum.AutoRotate = not lockHeld
	end
	setMarker(ClientState.locked)
	ClientState.Fire("lock")
end

function CombatController.ToggleLock()
	CombatController.SetLock(not lockHeld)
end

-- ======================== ตี ========================

function CombatController.Attack()
	if not canAct() then
		return
	end
	local char = LocalPlayer.Character :: Model
	local weaponId = char:GetAttribute("Equipped") or "Fists"
	local def = WeaponDefs[weaponId] or WeaponDefs.Fists
	local t = os.clock()
	if t - lastAttack < def.Cooldown then
		return
	end
	lastAttack = t
	local target = if validTarget(ClientState.locked) then ClientState.locked else nil
	Remotes.Attack:FireServer(target)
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
		return -- โดนชะงัก / ใช้ของอยู่
	end
	lastDodge = t
	Remotes.Dodge:FireServer()

	local dir = hum.MoveDirection
	if dir.Magnitude < 0.1 then
		dir = -root.CFrame.LookVector -- ไม่กดทิศ = ถอยหลัง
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
		elseif input.KeyCode == Enum.KeyCode.C then
			CombatController.Dodge()
		elseif input.KeyCode == Enum.KeyCode.Z then
			CombatController.ToggleRam()
		elseif input.KeyCode == Enum.KeyCode.X then
			ClientState.TogglePanel("emote")
		elseif input.KeyCode == Enum.KeyCode.I or input.KeyCode == Enum.KeyCode.B then
			ClientState.TogglePanel("inventory")
		elseif input.KeyCode == Enum.KeyCode.H then
			if ClientState.downed then
				CombatController.RequestRespawn()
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
		end
	end)

	-- หันหาเป้าทุกเฟรมตอนล็อค
	RunService.RenderStepped:Connect(function()
		if not lockHeld then
			return
		end
		local target = ClientState.locked
		if not validTarget(target) then
			CombatController.SetLock(false)
			return
		end
		local _, hum, root = getChar()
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
