-- Varuz Forever: who's dead, as a list you click to resurrect (was AutoQuestHelper's
-- battle rez window). In a fight a click casts your battle rez, otherwise your normal
-- resurrection. Shows for classes that have one.
--
-- The game doesn't let an addon show or move cast buttons in a fight, so the list is
-- run by the game's own secure code: it watches each group member for dying.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("RezList") -- timed under /varuz perf deep
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if v == nil or isSecret(v) then return nil end return v end

local RL = {}
ns.RezList = RL
local function on() return ns.F("rezList") end

-- class -> battle rez, normal resurrection
local SPELLS = {
	DRUID = { 20484, 50769 }, DEATHKNIGHT = { 61999 }, WARLOCK = { 20707 }, PALADIN = { 391054, 7328 },
	PRIEST = { nil, 2006 }, SHAMAN = { nil, 2008 }, MONK = { nil, 115178 }, EVOKER = { nil, 361227 },
}
local POOL = 20484 -- Rebirth: its charges are the group's shared ones
local W, ROW, TOP, MOST = 170, 20, 20, 8

local units = {}
for i = 1, 40 do units[#units + 1] = "raid" .. i end
for i = 1, 4 do units[#units + 1] = "party" .. i end

local list = CreateFrame("Frame", "VaruzForeverRezList", UIParent, "SecureHandlerStateTemplate, BackdropTemplate")
list:SetSize(W, TOP + ROW)
list:SetPoint("CENTER", UIParent, "CENTER", 300, 0)
list:SetMovable(true)
list:SetClampedToScreen(true)
list:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
list:SetBackdropColor(0.07, 0.07, 0.08, 0.85)
list:SetBackdropBorderColor(0.69, 0.35, 1, 0.8)
list:Hide()
local title = list:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
title:SetPoint("TOPLEFT", 6, -5)
title:SetText("Resurrect")
local count = list:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
count:SetPoint("TOPRIGHT", -6, -5)

list:EnableMouse(true)
list:RegisterForDrag("LeftButton")
list:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
list:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing()
	local a, _, r, x, y = self:GetPoint()
	VaruzForeverDB.rezPos = { a, r, x, y }
end)

local buttons, built = {}, false
local function build()
	built = true
	for i, u in ipairs(units) do
		local b = CreateFrame("Button", nil, list, "SecureActionButtonTemplate")
		b:SetSize(W - 8, ROW - 2)
		b:RegisterForClicks("AnyUp", "AnyDown") -- it acts on one of them, by your "cast on key down" setting
		b:SetAttribute("type", "macro")
		b.unit = u
		local bg = b:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0.35, 0.1, 0.1, 0.6)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.18)
		b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		b.name:SetPoint("LEFT", 5, 0)
		b.note = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		b.note:SetPoint("RIGHT", -5, 0)
		b:Hide()
		buttons[i] = b
		SecureHandlerSetFrameRef(list, "b" .. i, b)
		list:SetAttribute("_onstate-u" .. i, ([[
			self:SetAttribute("dead%d", newstate)
			self:RunAttribute("arrange")
		]]):format(i))
	end
	list:SetAttribute("arrange", ([[
		local n = 0
		for i = 1, %d do
			local b = self:GetFrameRef("b" .. i)
			if tostring(self:GetAttribute("dead" .. i)) == "1" and n < %d then
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", self, "TOPLEFT", 4, -(%d + n * %d))
				b:Show()
				n = n + 1
			else
				b:Hide()
			end
		end
		self:SetHeight(%d + n * %d + 4)
		if n > 0 then self:Show() else self:Hide() end
	]]):format(#units, MOST, TOP, ROW, TOP, ROW))
end

local function spell(id)
	if not id or not plain(safe(IsPlayerSpell, id)) then return nil end
	return plain(safe(C_Spell.GetSpellName, id))
end
-- the click, and when to list someone; nil when you can't resurrect
function RL.Rules(class)
	local s = SPELLS[class or ""]
	local battle, normal = spell(s and s[1]), spell(s and s[2])
	if not battle and not normal then return nil end
	local function cast(u)
		if battle and normal then return ("/cast [@%s,combat] %s; [@%s] %s"):format(u, battle, u, normal) end
		return ("/cast [@%s] %s"):format(u, battle or normal)
	end
	local function when(u)
		-- nobody while you're dead, or when nothing you have works right now
		return "[@player,dead] 0; " .. (not battle and "[combat] 0; " or not normal and "[nocombat] 0; " or "") .. "[@" .. u .. ",exists,dead] 1; 0"
	end
	return cast, when
end

local waiting, driven = false, {}
local function setup()
	if InCombatLockdown() then waiting = true return end
	waiting = false
	local cast, when = RL.Rules(plain((select(2, UnitClass("player")))))
	local use = on() and cast and IsInGroup()
	if not use and not built then return end
	if not built then build() end
	local raid = IsInRaid()
	for i, b in ipairs(buttons) do
		local mine = use and (b.unit:find("^raid") ~= nil) == raid
		local rule = mine and when(b.unit) or nil
		if mine then b:SetAttribute("macrotext", cast(b.unit)) end
		if driven[i] ~= rule then
			driven[i] = rule
			if rule then RegisterStateDriver(list, "u" .. i, rule)
			else
				UnregisterStateDriver(list, "u" .. i)
				list:SetAttribute("state-u" .. i, "0")
			end
		end
	end
end
RL.Setup = setup

-- names and notes can change in a fight; only the buttons themselves can't
local function paint()
	for _, b in ipairs(buttons) do
		if b:IsShown() then
			pcall(b.name.SetText, b.name, (UnitName(b.unit)))
			local class = plain((select(2, UnitClass(b.unit))))
			local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
			if c then b.name:SetTextColor(c.r, c.g, c.b) else b.name:SetTextColor(1, 1, 1) end
			b.note:SetText(plain(safe(UnitHasIncomingResurrection, b.unit)) == true and "being rezzed"
				or plain(safe(UnitIsConnected, b.unit)) == false and "offline"
				or plain(safe(UnitIsGhost, b.unit)) == true and "released" or "")
		end
	end
	-- (the charges can be secret: straight to the text)
	local ch = safe(C_Spell.GetSpellCharges, POOL)
	if not (type(ch) == "table" and pcall(count.SetText, count, ch.currentCharges)) then count:SetText("") end
end
RL.Paint = paint
local since = 1
list:SetScript("OnShow", function() since = 1 end)
list:SetScript("OnUpdate", function(_, dt)
	since = since + dt
	if since < 0.3 then return end
	since = 0
	paint()
end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
		local p = VaruzForeverDB.rezPos
		if p then
			list:ClearAllPoints()
			list:SetPoint(p[1], UIParent, p[2], p[3], p[4])
		end
	end
	if event ~= "PLAYER_REGEN_ENABLED" or waiting then setup() end
end)
ns.OnFeatureChanged(function(k) if k == "rezList" then setup() end end)
