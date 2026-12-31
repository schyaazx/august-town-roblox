--[[
	UI — ตัวช่วยสร้าง GUI ด้วยโค้ด + ธีมสี
]]

local UI = {}

UI.Theme = {
	Bg = Color3.fromRGB(14, 14, 20),
	Panel = Color3.fromRGB(22, 22, 30),
	PanelLight = Color3.fromRGB(34, 34, 46),
	Stroke = Color3.fromRGB(60, 60, 80),
	Text = Color3.fromRGB(240, 240, 245),
	SubText = Color3.fromRGB(160, 160, 180),
	Accent = Color3.fromRGB(255, 70, 110),
	Accent2 = Color3.fromRGB(140, 90, 255),
	Green = Color3.fromRGB(70, 220, 120),
	Yellow = Color3.fromRGB(255, 200, 60),
	Red = Color3.fromRGB(235, 60, 60),
	Blue = Color3.fromRGB(70, 150, 255),
	Health = Color3.fromRGB(80, 220, 110),
	Armor = Color3.fromRGB(70, 150, 255),
}

UI.Font = Enum.Font.GothamBold
UI.FontRegular = Enum.Font.Gotham

function UI.new(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	local parent = nil
	if props then
		for key, value in props do
			if key == "Parent" then
				parent = value
			else
				(inst :: any)[key] = value
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function UI.corner(radius: number?): UICorner
	return UI.new("UICorner", { CornerRadius = UDim.new(0, radius or 8) })
end

function UI.stroke(color: Color3?, thickness: number?, transparency: number?): UIStroke
	return UI.new("UIStroke", {
		Color = color or UI.Theme.Stroke,
		Thickness = thickness or 1,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function UI.padding(px: number): UIPadding
	local u = UDim.new(0, px)
	return UI.new("UIPadding", { PaddingTop = u, PaddingBottom = u, PaddingLeft = u, PaddingRight = u })
end

function UI.gradient(c1: Color3, c2: Color3, rotation: number?): UIGradient
	return UI.new("UIGradient", {
		Color = ColorSequence.new(c1, c2),
		Rotation = rotation or 0,
	})
end

function UI.label(props: { [string]: any }): TextLabel
	local base = {
		BackgroundTransparency = 1,
		Font = UI.Font,
		TextColor3 = UI.Theme.Text,
		TextScaled = false,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for k, v in props do
		base[k] = v
	end
	return UI.new("TextLabel", base)
end

function UI.button(props: { [string]: any }): TextButton
	local base = {
		BackgroundColor3 = UI.Theme.Accent,
		Font = UI.Font,
		TextColor3 = UI.Theme.Text,
		TextSize = 16,
		AutoButtonColor = true,
	}
	for k, v in props do
		base[k] = v
	end
	local btn = UI.new("TextButton", base)
	UI.corner(8).Parent = btn
	return btn
end

function UI.formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return formatted
end

function UI.circularGauge(
	sizePx: number,
	thicknessPx: number,
	bgColor: Color3,
	trackColor: Color3,
	fillColor: Color3
)
	local root = UI.new("Frame", {
		Size = UDim2.fromOffset(sizePx, sizePx),
		BackgroundColor3 = trackColor,
		BorderSizePixel = 0,
	}, {
		UI.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})

	-- ครึ่งขวา (0% -> 50%)
	local rightHalf = UI.new("Frame", {
		Name = "RightHalf",
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromScale(0.5, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = root,
	})
	local rightArc = UI.new("Frame", {
		Position = UDim2.fromScale(-1, 0),
		Size = UDim2.fromScale(2, 1),
		BackgroundColor3 = fillColor,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = rightHalf,
	}, {
		UI.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})
	local rightGrad = UI.new("UIGradient", {
		Rotation = 0,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.499, 1),
			NumberSequenceKeypoint.new(0.501, 0),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Parent = rightArc,
	})

	-- ครึ่งซ้าย (50% -> 100%)
	local leftHalf = UI.new("Frame", {
		Name = "LeftHalf",
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.fromScale(0.5, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = root,
	})
	local leftArc = UI.new("Frame", {
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.fromScale(2, 1),
		BackgroundColor3 = fillColor,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = leftHalf,
	}, {
		UI.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})
	local leftGrad = UI.new("UIGradient", {
		Rotation = 0,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.499, 0),
			NumberSequenceKeypoint.new(0.501, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = leftArc,
	})

	-- วงในเจาะรู
	local inner = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -thicknessPx * 2, 1, -thicknessPx * 2),
		BackgroundColor3 = bgColor,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = root,
	}, {
		UI.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})

	local centerLabel = UI.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.new(1, -8, 0, math.floor(sizePx * 0.30)),
		Text = "0",
		TextSize = math.max(16, math.floor(sizePx * 0.25)),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = UI.Theme.Text,
		ZIndex = 4,
		Parent = inner,
	})

	local subLabel = UI.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.68),
		Size = UDim2.new(1, -8, 0, 14),
		Text = "จาก 50 คน",
		TextSize = math.max(9, math.floor(sizePx * 0.115)),
		Font = UI.FontRegular,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = UI.Theme.SubText,
		ZIndex = 4,
		Parent = inner,
	})

	local function setProgress(ratio: number, color: Color3?)
		local r = math.clamp(ratio, 0, 1)
		if color then
			rightArc.BackgroundColor3 = color
			leftArc.BackgroundColor3 = color
		end
		rightArc.Visible = r > 0.002
		rightGrad.Rotation = -180 + math.clamp(r, 0, 0.5) * 360
		leftArc.Visible = r > 0.502
		leftGrad.Rotation = -180 + math.clamp(r - 0.5, 0, 0.5) * 360
	end

	setProgress(0, fillColor)

	return {
		root = root,
		inner = inner,
		centerLabel = centerLabel,
		subLabel = subLabel,
		setProgress = setProgress,
	}
end

return UI
