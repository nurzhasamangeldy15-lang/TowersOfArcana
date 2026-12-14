--!strict

--[[
	Shared building blocks for the interface: ornate panels, gradient bars and icons drawn from simple shapes
	(no image assets needed). Everything is created once and reused; nothing here runs per frame.
	Icons are drawn into a square container with scale-based children, so they follow the container size.
]]

local TweenService = game:GetService("TweenService")

local UiTheme = require(game:GetService("ReplicatedStorage").Shared.Config.UiTheme)

local C = UiTheme.colors

local UiKit = {}

-- ---------- basics ----------

function UiKit.corner(inst: GuiObject, radius: number): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = if radius >= 1000 then UDim.new(1, 0) else UDim.new(0, radius)
	c.Parent = inst
	return c
end

function UiKit.gradient(inst: Instance, top: Color3, bottom: Color3, rotation: number?): UIGradient
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(top, bottom)
	g.Rotation = rotation or 90
	g.Parent = inst
	return g
end

function UiKit.stroke(inst: Instance, color: Color3, thickness: number, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

function UiKit.frame(parent: Instance, color: Color3, size: UDim2, position: UDim2?, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Size = size
	f.Position = position or UDim2.fromScale(0, 0)
	f.Parent = parent
	return f
end

function UiKit.label(parent: Instance, text: string, size: number, color: Color3, font: Enum.Font?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = font or Enum.Font.GothamBold
	l.TextSize = size
	l.TextColor3 = color
	l.TextStrokeColor3 = Color3.fromRGB(8, 6, 10)
	l.TextStrokeTransparency = 0.55
	l.Text = text
	l.Parent = parent
	return l
end

-- ---------- ornate panel ----------

-- Dark gradient body, gold border with a gradient, thin inner ember line. Returns the frame.
function UiKit.panel(parent: Instance, radius: number?, transparency: number?): Frame
	local r = radius or 10
	local body = Instance.new("Frame")
	body.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	body.BackgroundTransparency = transparency or 0.08
	body.BorderSizePixel = 0
	body.Parent = parent
	UiKit.corner(body, r)
	UiKit.gradient(body, C.bgTop, C.bgBottom, 90)

	local outer = UiKit.stroke(body, C.gold, 1.5, 0.15)
	local outerGradient = Instance.new("UIGradient")
	outerGradient.Color = ColorSequence.new(C.gold, C.goldDark)
	outerGradient.Rotation = 90
	outerGradient.Parent = outer

	local inner = Instance.new("Frame")
	inner.Name = "InnerLine"
	inner.BackgroundTransparency = 1
	inner.Position = UDim2.fromOffset(3, 3)
	inner.Size = UDim2.new(1, -6, 1, -6)
	inner.ZIndex = 0
	inner.Parent = body
	UiKit.corner(inner, math.max(2, r - 3))
	UiKit.stroke(inner, C.ember, 1, 0.8)
	return body
end

-- ---------- bars ----------

export type Bar = {
	track: Frame,
	fill: Frame,
	label: TextLabel,
}

-- A rounded bar with a vertical gradient fill and a soft highlight on its upper half.
function UiKit.bar(parent: Instance, height: number, top: Color3, bottom: Color3, withText: boolean): Bar
	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, 0, 0, height)
	track.BackgroundColor3 = Color3.fromRGB(8, 7, 11)
	track.BackgroundTransparency = 0.1
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = parent
	local radius = math.floor(height / 2)
	UiKit.corner(track, radius)
	UiKit.stroke(track, Color3.fromRGB(90, 76, 60), 1, 0.35)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	fill.BorderSizePixel = 0
	fill.Parent = track
	UiKit.corner(fill, radius)
	UiKit.gradient(fill, top, bottom, 90)

	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.Size = UDim2.new(1, -radius, 0.38, 0)
	shine.Position = UDim2.new(0, math.floor(radius / 2), 0, 1)
	shine.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	shine.BackgroundTransparency = 0.82
	shine.BorderSizePixel = 0
	shine.Parent = fill
	UiKit.corner(shine, radius)

	local text = UiKit.label(track, "", 11, C.text)
	text.Size = UDim2.fromScale(1, 1)
	text.ZIndex = 3
	text.Visible = withText
	return { track = track, fill = fill, label = text }
end

local BAR_TWEEN = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

function UiKit.setBar(bar: Bar, ratio: number)
	TweenService:Create(bar.fill, BAR_TWEEN, { Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1) }):Play()
end

-- ---------- glow / pulse ----------

-- Looping transparency pulse on a stroke; returns a function that stops it (and sets the resting value).
function UiKit.pulse(stroke: UIStroke, low: number, high: number, seconds: number): () -> ()
	stroke.Transparency = high
	local tween = TweenService:Create(
		stroke,
		TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Transparency = low }
	)
	tween:Play()
	return function()
		tween:Cancel()
	end
end

-- ---------- icons (drawn from shapes inside a square container) ----------

local function shape(parent: Instance, color: Color3, size: UDim2, position: UDim2, rotation: number?, round: number?): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Size = size
	f.Position = position
	f.Rotation = rotation or 0
	f.Parent = parent
	if round ~= nil then
		UiKit.corner(f, round)
	end
	return f
end

local Icons = {}
UiKit.Icons = Icons

function Icons.orb(parent: Instance, color: Color3)
	local glow = shape(parent, color, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), 0, 1000)
	glow.BackgroundTransparency = 0.82
	local body = shape(parent, color, UDim2.fromScale(0.66, 0.66), UDim2.fromScale(0.5, 0.5), 0, 1000)
	body.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	UiKit.gradient(body, color:Lerp(Color3.fromRGB(255, 255, 255), 0.45), color:Lerp(Color3.fromRGB(0, 0, 0), 0.45), 90)
	UiKit.stroke(body, color:Lerp(Color3.fromRGB(255, 255, 255), 0.35), 1.5, 0.15)
	local highlight = shape(parent, Color3.fromRGB(255, 255, 255), UDim2.fromScale(0.26, 0.15), UDim2.fromScale(0.41, 0.36), -30, 1000)
	highlight.BackgroundTransparency = 0.35
end

function Icons.staff(parent: Instance, crystal: Color3?)
	local tint = crystal or C.cyan
	local aura = shape(parent, tint, UDim2.fromScale(0.62, 0.62), UDim2.fromScale(0.64, 0.3), 0, 1000)
	aura.BackgroundTransparency = 0.78
	local shaft = shape(parent, Color3.fromRGB(255, 255, 255), UDim2.fromScale(0.09, 0.84), UDim2.fromScale(0.46, 0.55), 32, 3)
	UiKit.gradient(shaft, Color3.fromRGB(190, 142, 86), Color3.fromRGB(104, 70, 40), 90)
	shape(parent, C.gold, UDim2.fromScale(0.2, 0.06), UDim2.fromScale(0.56, 0.37), 32, 2)
	local gem = shape(parent, Color3.fromRGB(255, 255, 255), UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.63, 0.27), 45, 2)
	UiKit.gradient(gem, tint:Lerp(Color3.fromRGB(255, 255, 255), 0.5), tint, 90)
	UiKit.stroke(gem, Color3.fromRGB(255, 255, 255), 1, 0.5)
end

function Icons.book(parent: Instance, tint: Color3?)
	local color = tint or Color3.fromRGB(150, 70, 160)
	local cover = shape(parent, Color3.fromRGB(255, 255, 255), UDim2.fromScale(0.62, 0.78), UDim2.fromScale(0.5, 0.5), 0, 3)
	UiKit.gradient(cover, color:Lerp(Color3.fromRGB(255, 255, 255), 0.25), color:Lerp(Color3.fromRGB(0, 0, 0), 0.4), 90)
	UiKit.stroke(cover, C.gold, 1.2, 0.2)
	shape(parent, Color3.fromRGB(30, 18, 34), UDim2.fromScale(0.07, 0.78), UDim2.fromScale(0.27, 0.5), 0, 1)
	shape(parent, Color3.fromRGB(248, 236, 200), UDim2.fromScale(0.04, 0.7), UDim2.fromScale(0.78, 0.5), 0, 1)
	shape(parent, C.gold, UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.55, 0.5), 45, 2)
end

function Icons.rune(parent: Instance, tint: Color3?)
	local color = tint or C.ember
	local outer = shape(parent, color, UDim2.fromScale(0.6, 0.6), UDim2.fromScale(0.5, 0.5), 45, 3)
	outer.BackgroundTransparency = 1
	UiKit.stroke(outer, color, 2, 0)
	local inner = shape(parent, color, UDim2.fromScale(0.3, 0.3), UDim2.fromScale(0.5, 0.5), 45, 2)
	UiKit.gradient(inner, color:Lerp(Color3.fromRGB(255, 255, 255), 0.5), color, 90)
	for _, p in { { 0.5, 0.1 }, { 0.5, 0.9 }, { 0.1, 0.5 }, { 0.9, 0.5 } } do
		shape(parent, C.gold, UDim2.fromScale(0.1, 0.1), UDim2.fromScale(p[1], p[2]), 45, 1)
	end
end

function Icons.star(parent: Instance, tint: Color3?)
	local color = tint or C.gold
	local function ray(w: number, h: number, rotation: number)
		local r = shape(parent, color, UDim2.fromScale(w, h), UDim2.fromScale(0.5, 0.5), rotation, 1000)
		UiKit.gradient(r, color:Lerp(Color3.fromRGB(255, 255, 255), 0.5), color, 90)
	end
	ray(0.2, 0.9, 0)
	ray(0.9, 0.2, 0)
	ray(0.12, 0.6, 45)
	ray(0.12, 0.6, -45)
	shape(parent, Color3.fromRGB(255, 255, 255), UDim2.fromScale(0.16, 0.16), UDim2.fromScale(0.5, 0.5), 0, 1000)
end

function Icons.person(parent: Instance, tint: Color3?)
	local color = tint or Color3.fromRGB(120, 180, 240)
	local head = shape(parent, color:Lerp(Color3.fromRGB(255, 255, 255), 0.3), UDim2.fromScale(0.3, 0.3), UDim2.fromScale(0.5, 0.3), 0, 1000)
	UiKit.stroke(head, C.gold, 1, 0.4)
	local body = shape(parent, color, UDim2.fromScale(0.58, 0.36), UDim2.fromScale(0.5, 0.72), 0, 8)
	UiKit.gradient(body, color:Lerp(Color3.fromRGB(255, 255, 255), 0.25), color:Lerp(Color3.fromRGB(0, 0, 0), 0.35), 90)
	UiKit.stroke(body, C.gold, 1, 0.4)
end

function Icons.bag(parent: Instance, tint: Color3?)
	local color = tint or Color3.fromRGB(176, 120, 70)
	local handle = shape(parent, color, UDim2.fromScale(0.3, 0.26), UDim2.fromScale(0.5, 0.26), 0, 1000)
	handle.BackgroundTransparency = 1
	UiKit.stroke(handle, C.gold, 2, 0.1)
	local body = shape(parent, color, UDim2.fromScale(0.66, 0.5), UDim2.fromScale(0.5, 0.64), 0, 7)
	UiKit.gradient(body, color:Lerp(Color3.fromRGB(255, 255, 255), 0.25), color:Lerp(Color3.fromRGB(0, 0, 0), 0.4), 90)
	UiKit.stroke(body, C.gold, 1.2, 0.3)
	shape(parent, C.gold, UDim2.fromScale(0.12, 0.12), UDim2.fromScale(0.5, 0.56), 45, 2)
end

function Icons.gear(parent: Instance, tint: Color3?)
	local color = tint or Color3.fromRGB(190, 190, 200)
	for i = 0, 3 do
		shape(parent, color, UDim2.fromScale(0.2, 0.86), UDim2.fromScale(0.5, 0.5), i * 45, 2)
	end
	local ring = shape(parent, color, UDim2.fromScale(0.62, 0.62), UDim2.fromScale(0.5, 0.5), 0, 1000)
	UiKit.gradient(ring, color:Lerp(Color3.fromRGB(255, 255, 255), 0.35), color:Lerp(Color3.fromRGB(0, 0, 0), 0.3), 90)
	shape(parent, Color3.fromRGB(20, 18, 24), UDim2.fromScale(0.26, 0.26), UDim2.fromScale(0.5, 0.5), 0, 1000)
end

function Icons.lock(parent: Instance, tint: Color3?)
	local color = tint or C.textDim
	local shackle = shape(parent, color, UDim2.fromScale(0.34, 0.34), UDim2.fromScale(0.5, 0.34), 0, 1000)
	shackle.BackgroundTransparency = 1
	UiKit.stroke(shackle, color, 2, 0)
	local body = shape(parent, color, UDim2.fromScale(0.5, 0.36), UDim2.fromScale(0.5, 0.64), 0, 4)
	UiKit.gradient(body, color:Lerp(Color3.fromRGB(255, 255, 255), 0.2), color:Lerp(Color3.fromRGB(0, 0, 0), 0.35), 90)
end

-- Creates an empty square container for an icon.
function UiKit.iconBox(parent: Instance, size: number, position: UDim2?, anchor: Vector2?): Frame
	local box = Instance.new("Frame")
	box.BackgroundTransparency = 1
	box.Size = UDim2.fromOffset(size, size)
	box.Position = position or UDim2.fromScale(0, 0)
	box.AnchorPoint = anchor or Vector2.new(0, 0)
	box.Parent = parent
	return box
end

return UiKit
