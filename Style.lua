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

---------------------------------------------------------------------------
-- Percents that roll: a health percent runs down (or up) through the numbers
-- in between instead of jumping. In a fight the number is hidden from addons,
-- so an invisible bar holds it: the game eases that bar, and what it shows
-- each frame is handed straight to the text, never read here.
--   ns.RollPct(text, "%.1f%%", percent, snap)  -- snap: no rolling (a new mob)
--   ns.RollStop(text)                          -- the text is something else now
---------------------------------------------------------------------------
do
	local EASE = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
	local ROLL_TIME = 1.5 -- seconds of rolling after the last change, then the exact number
	local rollers, rolling = {}, {}
	local ticker = CreateFrame("Frame")
	ticker:Hide()
	local function tick(self, elapsed)
		for fs, r in pairs(rolling) do
			r.left = r.left - elapsed
			if r.left <= 0 or not pcall(fs.SetFormattedText, fs, r.fmt, r.bar:GetInterpolatedValue()) then
				rolling[fs] = nil
				pcall(fs.SetFormattedText, fs, r.fmt, r.pct)
			end
		end
		if not next(rolling) then self:Hide() end
	end
	ticker:SetScript("OnUpdate", ns.PerfWrap and ns.PerfWrap("Rolling health percents", tick) or tick)

	local function rollerFor(fs)
		local r = rollers[fs]
		if r then return r end
		local bar = CreateFrame("StatusBar", nil, UIParent)
		bar:SetSize(10, 1)
		bar:SetPoint("CENTER")
		bar:SetAlpha(0) -- (not hidden: a hidden bar may not ease)
		bar:EnableMouse(false)
		bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
		bar:SetMinMaxValues(0, 100)
		r = { bar = bar }
		rollers[fs] = r
		return r
	end

	function ns.RollStop(fs)
		rolling[fs] = nil
		if rollers[fs] then rollers[fs].live = nil end
	end

	-- false: the text couldn't take the number
	function ns.RollPct(fs, fmt, pct, snap)
		local r = rollerFor(fs)
		r.fmt, r.pct = fmt, pct
		if r.live and not snap and EASE and r.bar.GetInterpolatedValue and pcall(r.bar.SetValue, r.bar, pct, EASE) then
			r.left = ROLL_TIME
			rolling[fs] = r
			ticker:Show()
			return true
		end
		rolling[fs] = nil
		r.live = pcall(r.bar.SetValue, r.bar, pct) or nil
		return (pcall(fs.SetFormattedText, fs, fmt, pct))
	end
end
