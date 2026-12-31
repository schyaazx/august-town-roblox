--[[
	FusionUI — ตัวช่วยสร้าง Reactive UI ด้วย Fusion 0.3 (ReplicatedStorage.Packages.Fusion)
	ใช้สำหรับสร้าง UI ใหม่ ๆ ที่อัปเดตสถานะอัตโนมัติ (Value / Computed / Spring / Scope)
	โดยยังแชร์ธีมสีเดียวกับ Shared.UI
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Fusion = require(ReplicatedStorage.Packages.Fusion)
local UI = require(ReplicatedStorage.Shared.UI)

local FusionUI = {}

FusionUI.Fusion = Fusion
FusionUI.Theme = UI.Theme

function FusionUI.Scoped()
	return Fusion.scoped(Fusion)
end

function FusionUI.PillBadge(
	scope: any,
	props: {
		Text: any,
		Color: Color3?,
		Position: UDim2?,
		AnchorPoint: Vector2?,
		Size: UDim2?,
	}
): Frame
	local accent = props.Color or UI.Theme.Accent
	return scope:New("Frame")({
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		Position = props.Position or UDim2.new(),
		Size = props.Size or UDim2.fromOffset(120, 26),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.82,
		[Fusion.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
			scope:New("UIStroke")({
				Color = accent,
				Thickness = 1,
				Transparency = 0.3,
			}),
			scope:New("TextLabel")({
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Font = UI.Font,
				Text = props.Text,
				TextSize = 12,
				TextColor3 = accent,
				TextXAlignment = Enum.TextXAlignment.Center,
			}),
		},
	})
end

return FusionUI
