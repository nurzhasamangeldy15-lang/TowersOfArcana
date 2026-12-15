--!strict

--[[
	One look for the whole interface: "ashen arcana". Dark violet-charcoal panels, a gold frame that fades from bright to dim,
	ember orange for action, cool cyan for Focus, small diamond ornaments and slow shimmer. Everything is made of ordinary
	Roblox GUI objects (gradients, strokes, rotated squares): no images, no sounds, no per-frame scripts. Looping effects are
	engine tweens (repeat = -1), so they cost nothing in Lua.

	This module only DECORATES and animates. It never reads game state. Controllers keep their own logic and call it for looks.
	Layout rule: decorations that are GuiObjects (diamonds, dividers) must not be parented to a frame that has a UIListLayout,
	unless they are meant to take part in the layout (dividers do). Gradients and strokes are not layout children.
]]

local TweenService = game:GetService("TweenService")

local UiTheme = {}

UiTheme.C = {
	-- surfaces
	deep = Color3.fromRGB(12, 10, 18),
	panelTop = Color3.fromRGB(40, 32, 52),
	panelBottom = Color3.fromRGB(18, 15, 26),
	raised = Color3.fromRGB(46, 38, 60),
	track = Color3.fromRGB(10, 8, 14),
	-- gold
	goldBright = Color3.fromRGB(250, 226, 156),
	gold = Color3.fromRGB(222, 184, 100),
	goldDim = Color3.fromRGB(128, 100, 56),
	-- accents
	ember = Color3.fromRGB(236, 124, 58),
	emberGlow = Color3.fromRGB(255, 170, 96),
	focus = Color3.fromRGB(96, 206, 240),
	violet = Color3.fromRGB(158, 118, 226),
	hp = Color3.fromRGB(206, 66, 74),
	hpDark = Color3.fromRGB(128, 34, 52),
	hpLow = Color3.fromRGB(240, 84, 66),
	xp = Color3.fromRGB(232, 184, 78),
	shield = Color3.fromRGB(164, 226, 255),
	-- text
	text = Color3.fromRGB(242, 236, 226),
	muted = Color3.fromRGB(158, 150, 166),
	danger = Color3.fromRGB(244, 122, 104),
}

-- Spell element accents (hotbar rings, banners).
UiTheme.ELEMENT = {
	ember = Color3.fromRGB(240, 120, 52),
	tide = Color3.fromRGB(84, 168, 240),
	stone = Color3.fromRGB(176, 140, 96),
	gale = Color3.fromRGB(122, 220, 176),
	arcane = Color3.fromRGB(176, 124, 240),
	neutral = Color3.fromRGB(222, 184, 100),
} :: { [string]: Color3 }

function UiTheme.elementColor(element: string?): Color3
	if element ~= nil and UiTheme.ELEMENT[element] ~= nil then
		return UiTheme.ELEMENT[element]
	end
	return UiTheme.ELEMENT.neutral
end

-- Fonts are looked up by name so a missing font can never break a controller.
local function safeFont(name: string, fallback: Enum.Font): Enum.Font
	local ok, font = pcall(function()
		return (Enum.Font :: any)[name]
	end)
	if ok and font ~= nil then
		return font :: Enum.Font
	end
	return fallback
end

UiTheme.TITLE_FONT = safeFont("Fondamento", Enum.Font.GothamBold) -- calligraphic titles (large only)
UiTheme.BODY_FONT = Enum.Font.GothamMedium
UiTheme.BOLD_FONT = Enum.Font.GothamBold

function UiTheme.corner(inst: GuiObject, radius: number): UICorner
	local c = inst:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
	return c
end

local function twoColor(top: Color3, bottom: Color3): ColorSequence
	return ColorSequence.new(top, bottom)
end

-- Finds a child of the given class and name or creates it. Returns `any` so callers can set properties freely.
local function getOrMake(parent: Instance, className: string, name: string): any
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing.ClassName == className then
		return existing
	end
	local made = Instance.new(className :: any)
	made.Name = name
	made.Parent = parent
	return made
end

-- Panel look: violet-charcoal gradient fill and a gold frame that is bright at the top and dim at the bottom.
function UiTheme.skin(panel: GuiObject, radius: number?, strokeTransparency: number?): UIStroke
	panel.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	local fill = getOrMake(panel, "UIGradient", "SkinFill")
	fill.Color = twoColor(UiTheme.C.panelTop, UiTheme.C.panelBottom)
	fill.Rotation = 90
	UiTheme.corner(panel, radius or 10)

	local stroke = panel:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Transparency = strokeTransparency or 0.25
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = panel
	local frame = getOrMake(stroke, "UIGradient", "SkinFrame")
	frame.Color = twoColor(UiTheme.C.goldBright, UiTheme.C.goldDim)
	frame.Rotation = 90
	return stroke
end

-- A small rotated square, the diamond ornament of the theme.
function UiTheme.diamond(parent: Instance, size: number, color: Color3, anchor: Vector2, position: UDim2): Frame
	local d = Instance.new("Frame")
	d.Name = "Diamond"
	d.AnchorPoint = anchor
	d.Position = position
	d.Size = UDim2.fromOffset(size, size)
	d.Rotation = 45
	d.BackgroundColor3 = color
	d.BorderSizePixel = 0
	d.Parent = parent
	return d
end

-- Gold diamonds on the two top corners. Only for panels WITHOUT a UIListLayout (fixed layout panels, slots, windows).
function UiTheme.cornerDiamonds(panel: GuiObject, size: number?, color: Color3?)
	local s = size or 7
	local c = color or UiTheme.C.gold
	local left = UiTheme.diamond(panel, s, c, Vector2.new(0.5, 0.5), UDim2.fromOffset(2, 2))
	left.Name = "DiamondTL"
	left.ZIndex = panel.ZIndex + 6
	local right = UiTheme.diamond(panel, s, c, Vector2.new(0.5, 0.5), UDim2.new(1, -2, 0, 2))
	right.Name = "DiamondTR"
	right.ZIndex = panel.ZIndex + 6
end

-- A horizontal rule with a diamond in the middle. It is a normal layout child (use it in lists).
function UiTheme.divider(parent: Instance, order: number, width: number?): Frame
	local row = Instance.new("Frame")
	row.Name = "Divider"
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 8)
	row.BackgroundTransparency = 1
	row.Parent = parent
	local lineWidth = width or 0.5
	for _, side in { -1, 1 } do
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(if side < 0 then 1 else 0, 0.5)
		line.Position = UDim2.new(0.5, side * 6, 0.5, 0)
		line.Size = UDim2.new(lineWidth, -6, 0, 1)
		line.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		line.BorderSizePixel = 0
		line.Parent = row
		local g = Instance.new("UIGradient")
		g.Color = twoColor(UiTheme.C.goldDim, UiTheme.C.gold)
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, if side < 0 then 1 else 0.1),
			NumberSequenceKeypoint.new(1, if side < 0 then 0.1 else 1),
		})
		g.Parent = line
	end
	UiTheme.diamond(row, 5, UiTheme.C.gold, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5))
	return row
end

-- Gold gradient on text (titles).
function UiTheme.goldText(label: TextLabel)
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	local g = label:FindFirstChildOfClass("UIGradient") or Instance.new("UIGradient")
	g.Color = twoColor(UiTheme.C.goldBright, UiTheme.C.gold)
	g.Rotation = 90
	g.Parent = label
end

-- Shading that turns a flat bar fill into a rounded, glossy one (multiplies the fill color).
function UiTheme.gloss(fill: GuiObject)
	local g = getOrMake(fill, "UIGradient", "Gloss")
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(214, 214, 214)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 150, 150)),
	})
	g.Rotation = 90
end

-- A slow bright band that sweeps over a bar forever. Add it to the TRACK (the clipped frame) so it never leaves the bar.
function UiTheme.shimmer(track: GuiObject, seconds: number, tint: Color3?)
	local band = Instance.new("Frame")
	band.Name = "Shimmer"
	band.Size = UDim2.fromScale(1, 1)
	band.BackgroundColor3 = tint or Color3.fromRGB(255, 255, 255)
	band.BackgroundTransparency = 0
	band.BorderSizePixel = 0
	band.ZIndex = track.ZIndex + 1
	band.Parent = track
	local g = Instance.new("UIGradient")
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.4, 1),
		NumberSequenceKeypoint.new(0.5, 0.82),
		NumberSequenceKeypoint.new(0.6, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Offset = Vector2.new(-1, 0)
	g.Parent = band
	TweenService:Create(
		g,
		TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, seconds * 0.4),
		{ Offset = Vector2.new(1, 0) }
	):Play()
end

-- A stroke (or any transparency property) that breathes between two values forever.
function UiTheme.breathe(target: Instance, property: string, from: number, to: number, seconds: number): Tween
	local anyTarget: any = target
	anyTarget[property] = from
	local tween = TweenService:Create(
		target,
		TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ [property] = to }
	)
	tween:Play()
	return tween
end

-- Opening animation: the object grows from 92% with a soft overshoot. Uses one UIScale child named "PopScale".
-- If the object already has a UIScale of its own (phones), pass that one as `existing` so the base scale is kept.
function UiTheme.pop(object: GuiObject, existing: UIScale?)
	local scale: UIScale = existing or getOrMake(object, "UIScale", "PopScale")
	local stored = scale:GetAttribute("BaseScale")
	local base: number = if typeof(stored) == "number" then stored else scale.Scale
	scale:SetAttribute("BaseScale", base)
	scale.Scale = base * 0.92
	TweenService:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = base }):Play()
end

-- Hover and press feedback for a button (mouse only; on touch it simply never fires).
function UiTheme.hover(button: GuiButton, normal: Color3, hover: Color3)
	button.AutoButtonColor = false
	button.MouseEnter:Connect(function()
		TweenService:Create(button, TweenInfo.new(0.12), { BackgroundColor3 = hover }):Play()
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(button, TweenInfo.new(0.16), { BackgroundColor3 = normal }):Play()
	end)
end

return UiTheme
