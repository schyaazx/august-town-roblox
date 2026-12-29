--[[
	Effects — เลขดาเมจ, จอแดงตอนโดนตี, กล้องสั่น, ข้อความ "สวน!" / "หลบ!"
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Poses = require(script.Parent.Poses)

local Effects = {}

local LocalPlayer = Players.LocalPlayer
local flash: Frame? = nil

local KIND_STYLE = {
	hit = { color = Color3.fromRGB(255, 255, 255), size = 22, prefix = "" },
	crit = { color = Color3.fromRGB(255, 200, 40), size = 30, prefix = "คริ! " },
	counter = { color = Color3.fromRGB(255, 70, 200), size = 30, prefix = "สวน! " },
	dodge = { color = Color3.fromRGB(120, 200, 255), size = 24, prefix = "" },
}

local function popText(char: Model, text: string, color: Color3, size: number)
	local head = char:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 50)
	gui.StudsOffset = Vector3.new(math.random(-10, 10) / 10, 2, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 60
	gui.Adornee = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextSize = size
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Text = text
	label.Parent = gui
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	TweenService:Create(gui, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffset = gui.StudsOffset + Vector3.new(0, 2.5, 0),
	}):Play()
	TweenService:Create(label, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	task.delay(0.85, function()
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
	TweenService:Create(f, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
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
			hum.CameraOffset = Vector3.new(
				(math.random() - 0.5) * intensity * k,
				(math.random() - 0.5) * intensity * k,
				0
			)
			task.wait()
		end
		hum.CameraOffset = Vector3.zero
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
			popText(victim, "หลบ!", style.color, style.size)
			return
		end
		popText(victim, style.prefix .. tostring(math.floor(damage)), style.color, style.size)
		if victim == LocalPlayer.Character then
			Effects.Flash(nil, if kind == "hit" then 0.3 else 0.55)
			Effects.Shake(if kind == "hit" then 0.4 else 1, 0.25)
		elseif attacker == LocalPlayer.Character and kind ~= "hit" then
			Effects.Shake(0.3, 0.15)
		end
	end)

	Net.Event("Pose").OnClientEvent:Connect(function(char: Model?, name: string, duration: number)
		Poses.Play(char, name, duration)
	end)
end

return Effects
