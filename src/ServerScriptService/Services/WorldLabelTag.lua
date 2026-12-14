--!strict

--[[
	Marks a server-built BillboardGui as a world label so the client WorldLabelController manages it
	(distance fade, line of sight, priority, no overlaps). Without the controller the label still works:
	MaxDistance is a plain hard cut at the largest distance its kind allows.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiVisibility = require(ReplicatedStorage.Shared.Config.UiVisibility)

local WorldLabelTag = {}

WorldLabelTag.TagName = "WorldLabel"

-- kind: "npc" | "building" | "marker". opts.npcId: lets the client emphasise quest-relevant NPCs.
-- opts.hasPrompt: the object has a ProximityPrompt (which already shows its name), so the label steps aside
-- once the prompt is in range.
function WorldLabelTag.Tag(gui: BillboardGui, kind: string, opts: { npcId: string?, hasPrompt: boolean? }?)
	gui:SetAttribute("UiLabelKind", kind)
	if opts ~= nil then
		if opts.npcId ~= nil then
			gui:SetAttribute("UiNpcId", opts.npcId)
		end
		if opts.hasPrompt == true then
			gui:SetAttribute("UiHasPrompt", true)
		end
	end
	gui.AlwaysOnTop = false
	gui.MaxDistance = UiVisibility.MaxDistance(kind, true)
	CollectionService:AddTag(gui, WorldLabelTag.TagName)
end

return WorldLabelTag
