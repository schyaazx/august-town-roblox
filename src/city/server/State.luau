--[[
	State — สถานะชั่วคราวของแต่ละคน/หุ่น (ไม่เซฟ)
	key = Player (ผู้เล่น) หรือ Model (หุ่นซ้อม)
]]

local Players = game:GetService("Players")

local State = {}

export type CombatState = {
	lastAttack: number,
	cooldown: number,
	winding: { weapon: string, token: number, endsAt: number }?,
	windToken: number,
	dodgeUntil: number,
	lastDodge: number,
	staggerUntil: number,
	busyUntil: number,
	busyToken: number,
	ram: boolean,
	ramEnd: number,
	equipped: string?,
}

local states: { [Instance]: CombatState } = {}

function State.get(key: Instance): CombatState
	local s = states[key]
	if not s then
		s = {
			lastAttack = 0,
			cooldown = 0,
			winding = nil,
			windToken = 0,
			dodgeUntil = 0,
			lastDodge = 0,
			staggerUntil = 0,
			busyUntil = 0,
			busyToken = 0,
			ram = false,
			ramEnd = 0,
			equipped = nil,
		}
		states[key] = s
	end
	return s
end

-- คืน key ของ state จาก character (Player ถ้าเป็นผู้เล่น ไม่งั้นคือ Model เอง)
function State.keyFromCharacter(char: Model): Instance
	return Players:GetPlayerFromCharacter(char) or char
end

function State.clear(key: Instance)
	states[key] = nil
end

-- รีเซ็ตเฉพาะสถานะต่อสู้ (ใช้ตอนเกิดใหม่)
function State.resetCombat(key: Instance)
	local s = State.get(key)
	s.winding = nil
	s.windToken += 1
	s.dodgeUntil = 0
	s.staggerUntil = 0
	s.busyUntil = 0
	s.busyToken += 1
	s.ram = false
	s.equipped = nil
end

-- คำนวณความเร็วเดินจากสถานะตอนนี้
function State.refreshSpeed(player: Player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum then
		return
	end
	local s = State.get(player)
	local now = os.clock()
	local speed, canJump = 16, true
	if char:GetAttribute("Downed") then
		speed, canJump = 0, false
	elseif s.staggerUntil > now then
		speed, canJump = 0, false
	elseif s.busyUntil > now then
		speed, canJump = 7, false
	elseif s.ram then
		speed = 9
	elseif s.winding then
		speed = 10
	end
	hum.UseJumpPower = true
	hum.WalkSpeed = speed
	hum.JumpPower = if canJump then 45 else 0
end

Players.PlayerRemoving:Connect(function(player)
	State.clear(player)
end)

return State
