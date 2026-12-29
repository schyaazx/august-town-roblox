--[[
	ClientState — ข้อมูลฝั่ง Client ที่ UI หลายส่วนใช้ร่วมกัน
	ClientState.Changed:Connect(function(what) ... end)
	what = "inv" | "lock" | "downed" | "panel"
]]

local ClientState = {
	inv = {} :: { [string]: { Id: string, Count: number } },
	equipped = nil :: string?,
	money = 0,
	locked = nil :: Model?,
	downed = false,
	bleedEnd = 0,
	openPanel = nil :: string?, -- "inventory" | "shop" | "menu" | "emote"
}

local changed = Instance.new("BindableEvent")
ClientState.Changed = changed.Event

function ClientState.Fire(what: string)
	changed:Fire(what)
end

-- เปิด/ปิดหน้าต่าง (เปิดได้ทีละอัน)
function ClientState.SetPanel(name: string?)
	if ClientState.openPanel == name then
		return
	end
	ClientState.openPanel = name
	changed:Fire("panel")
end

function ClientState.TogglePanel(name: string)
	ClientState.SetPanel(if ClientState.openPanel == name then nil else name)
end

return ClientState
