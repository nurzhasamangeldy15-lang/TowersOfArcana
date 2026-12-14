--!strict

--[[
	Colours of the interface (data only, pure, unit tested). The look: dark charcoal with a hint of violet,
	warm gold ornaments, ember orange accents, cyan for Focus. Elements have their own colour (spell icons).
]]

local UiTheme = {}

UiTheme.colors = {
	bgTop = Color3.fromRGB(34, 28, 40),
	bgBottom = Color3.fromRGB(14, 12, 18),
	gold = Color3.fromRGB(240, 208, 140),
	goldDark = Color3.fromRGB(150, 108, 52),
	ember = Color3.fromRGB(240, 128, 52),
	cyan = Color3.fromRGB(96, 214, 244),
	text = Color3.fromRGB(244, 238, 228),
	textDim = Color3.fromRGB(150, 142, 142),
	danger = Color3.fromRGB(236, 80, 64),
	good = Color3.fromRGB(150, 226, 150),
	hpTop = Color3.fromRGB(232, 96, 74),
	hpBottom = Color3.fromRGB(150, 36, 44),
	focusTop = Color3.fromRGB(120, 226, 250),
	focusBottom = Color3.fromRGB(36, 124, 196),
	xpTop = Color3.fromRGB(250, 220, 130),
	xpBottom = Color3.fromRGB(200, 140, 40),
}

UiTheme.elementColors = {
	ember = Color3.fromRGB(255, 132, 56),
	tide = Color3.fromRGB(70, 170, 255),
	stone = Color3.fromRGB(176, 150, 112),
	gale = Color3.fromRGB(150, 235, 190),
	arcane = Color3.fromRGB(190, 120, 255),
} :: { [string]: Color3 }

UiTheme.neutralElement = Color3.fromRGB(214, 206, 236)

function UiTheme.ElementColor(elementId: string?): Color3
	if elementId ~= nil then
		local color = UiTheme.elementColors[elementId]
		if color ~= nil then
			return color
		end
	end
	return UiTheme.neutralElement
end

return UiTheme
