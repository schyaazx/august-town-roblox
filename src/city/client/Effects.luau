--[[
	Effects — เลขดาเมจ, เอฟเฟกต์ "หัวแตก! ติด 100", "ติดอีโม!", จอแดง, กล้องสั่น, ประกายปะทะ
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local CombatController = require(script.Parent.CombatController)
local Poses = require(script.Parent.Poses)
local ShiftLock = require(script.Parent.ShiftLock)

local Effects = {}

local LocalPlayer = Players.LocalPlayer
local flash: Frame? = nil

type Style = {
	color: Color3,
	stroke: Color3?,
	size: number,
	prefix: string,
	suffix: string?,
}

local KIND_STYLE: { [string]: Style } = {
	hit = { color = Color3.fromRGB(255, 255, 255), size = 22, prefix = "" },
	crit = { color = Color3.fromRGB(255, 205, 45), size = 30, prefix = "คริ! " },
	counter = { color = Color3.fromRGB(255, 90, 210), size = 30, prefix = "สวน! " },
	headshot = {
		color = Color3.fromRGB(255, 65, 65),
		stroke = Color3.fromRGB(255, 215, 50),
		size = 36,
		prefix = "💥 หัวแตก! ติด ",
	},
	emote_kill = {
		color = Color3.fromRGB(255, 45, 105),
		stroke = Color3.fromRGB(25, 0, 10),
		size = 36,
		prefix = "🔪 ติดอีโม! ",
	},
	emote_counter = {
		color = Color3.fromRGB(255, 200, 35),
		stroke = Color3.fromRGB(50, 0, 20),
		size = 36,
		prefix = "⚡ สวนติดอีโม! ",
	},
	dodge = { color = Color3.fromRGB(120, 210, 255), size = 24, prefix = "" },
}

local function burstImpact(char: Model, color: Color3, big: boolean)
	local targetPart = (
		char:FindFirstChild("Head")
		or char:FindFirstChild("UpperTorso")
		or char:FindFirstChild("HumanoidRootPart")
	) :: BasePart?
	if not targetPart then
		return
	end
	local att = Instance.new("Attachment")
	att.Parent = targetPart
	local p = Instance.new("ParticleEmitter")
	p.Color = ColorSequence.new(color)
	p.LightEmission = 0.7
	p.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if big then 0.55 else 0.28),
		NumberSequenceKeypoint.new(1, 0),
	})
	p.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	p.Lifetime = NumberRange.new(0.22, 0.42)
	p.Speed = NumberRange.new(if big then 12 else 6, if big then 24 else 12)
	p.SpreadAngle = Vector2.new(180, 180)
	p.Drag = 5
	p.Rate = 0
	p.Parent = att
	p:Emit(if big then 24 else 10)
	task.delay(0.6, function()
		att:Destroy()
	end)
end

local function popText(char: Model, text: string, style: Style, holdLonger: boolean)
	local head = char:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local dur = if holdLonger then 1.15 else 0.8
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(260, 64)
	gui.StudsOffset = Vector3.new(math.random(-10, 10) / 10, 2.2, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 75
	gui.Adornee = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextSize = style.size
	label.TextColor3 = style.color
	label.TextStrokeColor3 = style.stroke or Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0.1
	label.Text = text
	label.Parent = gui
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	TweenService:Create(gui, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffset = gui.StudsOffset + Vector3.new(0, if holdLonger then 3.4 else 2.5, 0),
	}):Play()
	TweenService:Create(label, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	task.delay(dur + 0.05, function()
		gui:Destroy()
	end)
end

function Effects.Flash(color: Color3?, strength: number?)
	if not flash then
		return
	end
	local f = flash :: Frame
	f.BackgroundColor3 = color or Color3.fromRGB(200, 0, 0)
	f.BackgroundTransparency = 1 - (strength or 0.35)
	TweenService:Create(f, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
end

function Effects.Shake(intensity: number, duration: number)
	local cam = Workspace.CurrentCamera
	local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
	if not cam or not hum then
		return
	end
	task.spawn(function()
		local start = os.clock()
		while os.clock() - start < duration do
			local k = 1 - (os.clock() - start) / duration
			local baseX = ShiftLock.GetOffsetX()
			local baseY = CombatController.GetBaseCameraY()
			hum.CameraOffset = Vector3.new(
				baseX + (math.random() - 0.5) * intensity * k,
				baseY + (math.random() - 0.5) * intensity * k,
				0
			)
			task.wait()
		end
		hum.CameraOffset = Vector3.new(ShiftLock.GetOffsetX(), CombatController.GetBaseCameraY(), 0)
	end)
end

function Effects.Init(screen: ScreenGui)
	flash = Instance.new("Frame")
	local f = flash :: Frame
	f.Name = "HitFlash"
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.ZIndex = 50
	f.Active = false
	f.Parent = screen

	Net.Event("HitFx").OnClientEvent:Connect(function(attacker: Model?, victim: Model?, damage: number, kind: string)
		if not victim then
			return
		end
		local style = KIND_STYLE[kind] or KIND_STYLE.hit
		if kind == "dodge" then
			popText(victim, "หลบ!", style, false)
			return
		end

		local isLethalSpecial = (kind == "headshot" or kind == "emote_kill" or kind == "emote_counter")
		popText(victim, style.prefix .. tostring(math.floor(damage)), style, isLethalSpecial)
		burstImpact(victim, style.color, isLethalSpecial)

		if kind == "headshot" and not Players:GetPlayerFromCharacter(victim) then
			Poses.Play(victim, "HeadshotVictim", 0.5)
		end

		if victim == LocalPlayer.Character then
			Effects.Flash(nil, if isLethalSpecial then 0.65 elseif kind == "hit" then 0.28 else 0.48)
			Effects.Shake(
				if isLethalSpecial then 1.4 elseif kind == "hit" then 0.35 else 0.85,
				if isLethalSpecial then 0.4 else 0.22
			)
		elseif attacker == LocalPlayer.Character then
			if isLethalSpecial then
				Effects.Flash(Color3.fromRGB(255, 210, 80), 0.16)
				Effects.Shake(0.75, 0.28)
			elseif kind ~= "hit" then
				Effects.Shake(0.3, 0.15)
			end
		end
	end)

	Net.Event("Pose").OnClientEvent:Connect(function(char: Model?, name: string, duration: number)
		Poses.Play(char, name, duration)
	end)
end

return Effects
