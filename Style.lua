-- Varuz_Forever: shared drawing helpers (from Zyde's Gear.lua).
-- Loads right after Varuz_Forever.lua: other files use ns.newEdges / ns.placeEdges as they load.

local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("Style") -- timed under /varuz perf deep

-- Four white strips (top, bottom, left, right), recolored by the caller.
local function newEdges(f, layer, sub)
	local t = {}
	for i = 1, 4 do
		t[i] = f:CreateTexture(nil, layer, nil, sub)
		t[i]:SetColorTexture(1, 1, 1, 1)
	end
	return t
end

-- Four strips forming a box: inset > 0 is inside the frame, < 0 outside.
local function placeEdges(t, f, inset, thick)
	local top, bottom, left, right = t[1], t[2], t[3], t[4]
	top:ClearAllPoints()
	top:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
	top:SetPoint("TOPRIGHT", f, "TOPRIGHT", -inset, -inset)
	top:SetHeight(thick)
	bottom:ClearAllPoints()
	bottom:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", inset, inset)
	bottom:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset)
	bottom:SetHeight(thick)
	left:ClearAllPoints()
	left:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset - thick)
	left:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", inset, inset + thick)
	left:SetWidth(thick)
	right:ClearAllPoints()
	right:SetPoint("TOPRIGHT", f, "TOPRIGHT", -inset, -inset - thick)
	right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset + thick)
	right:SetWidth(thick)
end

ns.newEdges, ns.placeEdges = newEdges, placeEdges
