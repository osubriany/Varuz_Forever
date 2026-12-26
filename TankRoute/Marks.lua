-- Varuz Forever: tank route: seeing on the enemies which pull is which.
--
-- In a key the game never says which enemy a nameplate is, so the route can't
-- be matched to enemies by itself: you point at them. Two keys (Keybindings >
-- Varuz Forever), before a fight, between fights or during one:
--   Mark this pull: skull, cross, triangle, diamond
--   Mark next pull: square, moon, circle, star
-- Each press marks the enemy under the mouse (or your target) with the next
-- icon, so a press per enemy marks a pack. The group sees the icons.
-- Beside the nameplate it says NOW or NEXT. The tag remembers which pull the
-- enemy was marked for, so NEXT turns into NOW as the route moves on.

local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("TankRoute")
local TR = ns.TankRoute
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if isSecret(v) then return nil end return v end

_G["BINDING_NAME_CLICK VaruzForeverMarkNow:LeftButton"] = "Tank route: mark this pull"
_G["BINDING_NAME_CLICK VaruzForeverMarkNext:LeftButton"] = "Tank route: mark next pull"
BINDING_NAME_VARUZ_ROUTE_NEXT = "Tank route: next pull"
BINDING_NAME_VARUZ_ROUTE_BACK = "Tank route: back one pull"

local plates = {} -- nameplate -> the pull its enemy was marked for
local icons = {}  -- marker number -> the pull it was last used for

local function plateOf(unit)
	local get = C_NamePlate and C_NamePlate.GetNamePlateForUnit
	local p = get and safe(get, unit)
	if isSecret(p) or type(p) ~= "table" or (p.IsForbidden and p:IsForbidden()) then return nil end
	return p
end

-- A key was pressed, just before the game places the icon.
local handler = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
function handler:Pressed(ahead, icon)
	local _, s = TR.Current()
	if not s then return end
	-- the same enemy the macro picks: under the mouse, else the target
	local unit
	for _, u in ipairs({ "mouseover", "target" }) do
		if not unit and plain(safe(UnitExists, u)) and plain(safe(UnitCanAttack, "player", u)) and not plain(safe(UnitIsDead, u)) then unit = u end
	end
	if not unit then return end
	icons[icon] = s.k + ahead
	local p = plateOf(unit)
	if p then plates[p] = s.k + ahead end
	C_Timer.After(0, TR.PaintTags)
end

local function markKey(name, ahead, list, startOver)
	local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate, SecureHandlerStateTemplate")
	b:SetSize(1, 1)
	b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
	b:SetAlpha(0)
	b:RegisterForClicks("AnyDown", "AnyUp")
	local macro = "/tm [@mouseover,harm,nodead][harm,nodead] "
	b:SetAttribute("type", "macro")
	b:SetAttribute("macrotext", macro .. list[1])
	for i, icon in ipairs(list) do
		b:SetAttribute("m" .. i, macro .. icon)
		b:SetAttribute("icon" .. i, icon)
	end
	b:SetAttribute("icons", #list)
	b:SetAttribute("ahead", ahead)
	b:SetAttribute("step", 0)
	-- Pick the icon on the press; the release runs the same one.
	SecureHandlerWrapScript(b, "PreClick", handler, [[
		if not down then return end
		local n = (self:GetAttribute("step") or 0) + 1
		if n > self:GetAttribute("icons") then n = 1 end
		self:SetAttribute("step", n)
		self:SetAttribute("macrotext", self:GetAttribute("m" .. n))
		owner:CallMethod("Pressed", self:GetAttribute("ahead"), self:GetAttribute("icon" .. n))
	]])
	if startOver then -- this pull's icons begin at the skull again after each fight
		b:SetAttribute("_onstate-fight", [[ if newstate == "calm" then self:SetAttribute("step", 0) end ]])
		RegisterStateDriver(b, "fight", "[combat] fight; calm")
	end
	return b
end
TR.markNow = markKey("VaruzForeverMarkNow", 0, { 8, 7, 4, 3 }, true)
TR.markNext = markKey("VaruzForeverMarkNext", 1, { 6, 5, 2, 1 })

function TR.ClearTags()
	wipe(plates)
	wipe(icons)
end

---------------------------------------------------------------------------
-- The tags
---------------------------------------------------------------------------
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local tags = {} -- nameplate -> tag

-- NOW, NEXT or nothing for an enemy; only ones you marked say anything
function TR.TagFor(unit, plate)
	if plain(safe(UnitExists, unit)) ~= true or plain(safe(UnitCanAttack, "player", unit)) ~= true or plain(safe(UnitIsDead, unit)) then return nil end
	local _, s = TR.Current()
	if not s then return nil end
	local pull = plate and plates[plate]
	if not pull then -- its nameplate went away and came back: ask for its icon, where the game tells
		local mark = plain(safe(GetRaidTargetIndex, unit))
		pull = type(mark) == "number" and icons[mark] or nil
	end
	if not pull then return nil end
	if pull <= s.k or plain(safe(UnitAffectingCombat, unit)) then return "NOW" end
	return "NEXT"
end

local function paint()
	local on = TR.Active() and TR.Opt("tags")
	local seen = {}
	if on and (next(plates) or next(icons)) then
		for i = 1, 40 do
			local unit = "nameplate" .. i
			local plate = plain(safe(UnitExists, unit)) and plateOf(unit)
			local what = plate and TR.TagFor(unit, plate)
			if what then
				local t = tags[plate]
				if not t then
					t = CreateFrame("Frame", nil, plate)
					t:SetSize(40, 12)
					t:SetPoint("LEFT", plate, "CENTER", 72, 0)
					t.text = t:CreateFontString(nil, "OVERLAY")
					t.text:SetFont(FONT, 12, "OUTLINE")
					t.text:SetPoint("LEFT")
					tags[plate] = t
				end
				if t.what ~= what then
					t.what = what
					t.text:SetText(what)
					if what == "NOW" then t.text:SetTextColor(1, 0.82, 0.2) else t.text:SetTextColor(0.45, 0.75, 1) end
				end
				t:Show()
				seen[plate] = true
			end
		end
	end
	for plate, t in pairs(tags) do if not seen[plate] then t:Hide() end end
end
TR.PaintTags = paint

local ev = CreateFrame("Frame")
ev:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
ev:RegisterEvent("CHALLENGE_MODE_START")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function(_, e, unit)
	if e == "NAME_PLATE_UNIT_REMOVED" then
		local p = not isSecret(unit) and plateOf(unit) -- (the frame is reused for the next enemy)
		if p then
			plates[p] = nil
			if tags[p] then tags[p]:Hide() end
		end
	else
		TR.ClearTags()
	end
end)

local was
C_Timer.NewTicker(0.25, function()
	local on = TR.Active() and TR.Opt("tags")
	if on or was then paint() end
	was = on
end)
