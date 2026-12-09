-- Varuz_Forever: reminder icons beside your character (from Zyde Forever's column).
--
--   deadly   A boss ability the encounter timeline marks Deadly is ~3 s out:
--            Survival of the Fittest, or Aspect of the Turtle while that is on
--            cooldown, with the seconds left.
--   feign    You have a poison or disease on you and Feign Death is ready
--            (Emergency Salve clears them).
--   potion   Bloodlust (or Heroism, Time Warp, drums...) is on you, you carry
--            Light's Potential and it is off cooldown.
--
-- 12.x secrets: in an encounter the timeline's icon flags and your debuffs'
-- dispel types can be secret. Those never become Lua values here; they go
-- through a curve straight into a texture's alpha, so an icon for a
-- non-deadly event or a magic debuff stays invisible.
--
-- Shift-drag an icon to move the column (out of combat). /varuz remind test
-- shows all three; /varuz remind reset puts the column back.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("Reminders") -- timed under /varuz perf deep
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if isSecret(v) then return nil end return v end

local SIZE, GAP = 44, 6
local OFFSET_X, OFFSET_Y = 130, 0
local LEAD = 3            -- seconds before a deadly ability to show the defensive
local POOL = 4            -- overlapping deadly events / secret debuffs drawn at once
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local SOTF, TURTLE, FEIGN = 264735, 186265, 5384
local POTIONS = { 241309, 241308, 245898, 245897 } -- Light's Potential (both qualities), then Fleeting
local POTION_BUFF = 1236616
local LUST = { 2825, 32182, 80353, 264667, 390386, 466904, 230935, 256740, 309658, 381301, 444257 }
local POISON, DISEASE = 4, 3 -- dispel type ids (the x of GetAuraDispelTypeColor's curve)

local function on(key) return ns.F(key) end

---------------------------------------------------------------------------
-- Readers
---------------------------------------------------------------------------
local function known(id)
	if C_SpellBook and C_SpellBook.IsSpellKnown then
		local k = safe(C_SpellBook.IsSpellKnown, id)
		if k ~= nil and not isSecret(k) then return k end
	end
	return IsPlayerSpell and IsPlayerSpell(id) or false
end

-- Off cooldown (a charge counts). Unknown (secret) reads as ready.
local function spellReady(id)
	if not known(id) then return false end
	local c = C_Spell and C_Spell.GetSpellCharges and safe(C_Spell.GetSpellCharges, id)
	if type(c) == "table" then
		local n = plain(c.currentCharges)
		if n then return n > 0 end
	end
	local info = C_Spell and C_Spell.GetSpellCooldown and safe(C_Spell.GetSpellCooldown, id)
	if type(info) ~= "table" then return true end
	local active, gcd = info.isActive, info.isOnGCD
	if isSecret(active) or isSecret(gcd) then return true end
	if active == nil then
		local d = plain(info.duration)
		return not (d and d > 1.6)
	end
	return not (active and not gcd)
end

local function potionReady()
	for _, id in ipairs(POTIONS) do
		local n = C_Item and C_Item.GetItemCount and safe(C_Item.GetItemCount, id) or 0
		if plain(n) and n > 0 then
			local start, dur = 0, 0
			if C_Container and C_Container.GetItemCooldown then start, dur = C_Container.GetItemCooldown(id) end
			start, dur = plain(start) or 0, plain(dur) or 0
			if dur <= 1.6 or start + dur - GetTime() <= 0 then return id end
			return nil -- potions share one cooldown
		end
	end
	return nil
end

local function hasBuff(id)
	local a = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and safe(C_UnitAuras.GetPlayerAuraBySpellID, id)
	return a ~= nil
end

local LUST_SET = {}
for _, id in ipairs(LUST) do LUST_SET[id] = true end
local function lustUp()
	for _, id in ipairs(LUST) do if hasBuff(id) then return true end end
	-- (fallback: a scan, in case the by-id lookup is refused)
	local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
	if not get then return false end
	for i = 1, 40 do
		local a = safe(get, "player", i, "HELPFUL")
		if not a then break end
		local sid = plain(a.spellId)
		if sid and LUST_SET[sid] then return true end
	end
	return false
end

---------------------------------------------------------------------------
-- The column
---------------------------------------------------------------------------
local anchor = CreateFrame("Frame", "VaruzForeverReminders", UIParent)
anchor:SetSize(SIZE, SIZE)
anchor:SetFrameStrata("HIGH")
anchor:SetMovable(true)
anchor:SetClampedToScreen(true)

local function place()
	anchor:ClearAllPoints()
	local p = VaruzForeverDB and VaruzForeverDB.reminderPos
	if type(p) == "table" and p.point then
		anchor:SetPoint(p.point, UIParent, p.rel or p.point, p.x or 0, p.y or 0)
	else
		anchor:SetPoint("CENTER", UIParent, "CENTER", OFFSET_X, OFFSET_Y)
	end
end

local function setA(region, a)
	if not pcall(region.SetAlpha, region, a) then region:SetAlpha(0) end
end

-- One overlay: border + icon + text, all faded by one (maybe secret) alpha.
local function makeLayer(f)
	local l = {}
	l.border = f:CreateTexture(nil, "BACKGROUND")
	l.border:SetAllPoints()
	l.border:SetColorTexture(0, 0, 0, 1)
	l.icon = f:CreateTexture(nil, "ARTWORK")
	l.icon:SetPoint("TOPLEFT", 1, -1)
	l.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	l.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	l.text = f:CreateFontString(nil, "OVERLAY")
	l.text:SetFont(FONT, 15, "OUTLINE")
	l.text:SetPoint("LEFT", f, "RIGHT", 6, 0)
	l.text:SetTextColor(1, 0.85, 0.35)
	function l:Set(tex, text, a)
		self.icon:SetTexture(tex)
		self.text:SetText(text or "")
		setA(self.border, a) setA(self.icon, a) setA(self.text, a)
		self.border:Show() self.icon:Show() self.text:Show()
	end
	function l:Hide() self.border:Hide() self.icon:Hide() self.text:Hide() end
	l:Hide()
	return l
end

local slots, order = {}, { "deadly", "feign", "potion" }
local function makeSlot(key, edge)
	local f = CreateFrame("Frame", nil, anchor)
	f:SetSize(SIZE, SIZE)
	f:EnableMouse(false)
	f.layers = {}
	for i = 1, POOL do f.layers[i] = makeLayer(f) end
	f.edge = edge
	f:Hide()
	slots[key] = f
	return f
end
makeSlot("deadly", { 0.95, 0.15, 0.1 })
makeSlot("feign", { 0.35, 0.85, 0.3 })
makeSlot("potion", { 1, 0.8, 0.2 })

local shown = {}
local function layout()
	local y = 0
	for _, key in ipairs(order) do
		local f = slots[key]
		if shown[key] then
			f:ClearAllPoints()
			f:SetPoint("TOP", anchor, "TOP", 0, -y)
			f:Show()
			y = y + SIZE + GAP
		else
			f:Hide()
		end
	end
end

-- show(key, list): list = { {tex, text, alpha}, ... } or nil to hide.
local function show(key, list)
	local f = slots[key]
	local any = list and #list > 0
	for i, l in ipairs(f.layers) do
		local e = any and list[i]
		if e then l:Set(e[1], e[2], e[3]) else l:Hide() end
	end
	if (shown[key] or false) ~= (any or false) then
		shown[key] = any or nil
		layout()
	end
end

-- Shift-drag to move (the icons only take the mouse while Shift is held).
local dragOn = false
local function setDrag(want)
	if want == dragOn then return end
	dragOn = want
	for _, f in pairs(slots) do
		if want and not f.dragSet then
			f.dragSet = true
			f:RegisterForDrag("LeftButton")
			f:SetScript("OnDragStart", function()
				if IsShiftKeyDown() and not InCombatLockdown() then anchor:StartMoving() end
			end)
			f:SetScript("OnDragStop", function()
				anchor:StopMovingOrSizing()
				local point, _, rel, x, y = anchor:GetPoint(1)
				VaruzForeverDB = VaruzForeverDB or {}
				VaruzForeverDB.reminderPos = { point = point, rel = rel, x = x, y = y }
			end)
		end
		f:EnableMouse(want)
	end
end

---------------------------------------------------------------------------
-- Deadly: the encounter timeline
---------------------------------------------------------------------------
local TL = C_EncounterTimeline
local deadlyCurve -- icons bitmask -> 1 when the Deadly bit (1) is set
local function makeDeadlyCurve()
	if deadlyCurve ~= nil then return deadlyCurve end
	deadlyCurve = false
	if not (C_CurveUtil and C_CurveUtil.CreateCurve) then return false end
	local ok, c = pcall(C_CurveUtil.CreateCurve)
	if not ok or not c then return false end
	pcall(c.SetType, c, Enum.LuaCurveType.Step)
	for x = 0, 1023 do c:AddPoint(x, x % 2) end
	deadlyCurve = c
	return c
end

local function deadlyAlpha(info)
	local icons = info.icons
	if icons == nil then
		local sev = info.severity
		if sev == nil or isSecret(sev) then return 0 end
		return sev >= 2 and 1 or 0
	end
	if not isSecret(icons) then return (icons % 2 == 1) and 1 or 0 end
	local c = makeDeadlyCurve()
	if not c then return 0 end
	local ok, a = pcall(c.Evaluate, c, icons)
	if ok then return a end
	return 0
end

local ACTIVE = Enum.EncounterTimelineEventState and Enum.EncounterTimelineEventState.Active or 0
local tlBusy = false
local function readDeadly()
	if not (TL and TL.GetEventList) or not on("defensiveReminder") then return nil end
	local list = safe(TL.GetEventList)
	if type(list) ~= "table" or #list == 0 then tlBusy = false return nil end
	tlBusy = true
	local spell = spellReady(SOTF) and SOTF or (spellReady(TURTLE) and TURTLE) or nil
	if not spell then return nil end
	local tex = ns.spellTexture(spell, 136094)
	local out
	for _, id in ipairs(list) do
		local left = safe(TL.GetEventTimeRemaining, id)
		local state = safe(TL.GetEventState, id)
		if plain(left) and left > 0 and left <= LEAD and (state == nil or isSecret(state) or state == ACTIVE) then
			local info = safe(TL.GetEventInfo, id)
			if type(info) == "table" then
				out = out or {}
				out[#out + 1] = { tex, ("%.1f"):format(left), deadlyAlpha(info) }
				if #out >= POOL then break end
			end
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Feign Death: poison or disease on you
---------------------------------------------------------------------------
local dispelCurve
local function makeDispelCurve()
	if dispelCurve ~= nil then return dispelCurve end
	dispelCurve = false
	if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return false end
	local ok, c = pcall(C_CurveUtil.CreateColorCurve)
	if not ok or not c then return false end
	pcall(c.SetType, c, Enum.LuaCurveType.Step)
	for x = 0, 16 do
		c:AddPoint(x, CreateColor(1, 1, 1, (x == POISON or x == DISEASE) and 1 or 0))
	end
	dispelCurve = c
	return c
end

local function readFeign()
	if not on("feignReminder") or not spellReady(FEIGN) then return nil end
	local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
	if not get then return nil end
	local tex = ns.spellTexture(FEIGN, 132293)
	local out, sure
	for i = 1, 40 do
		local a = safe(get, "player", i, "HARMFUL")
		if not a then break end
		local kind = a.dispelName
		if not isSecret(kind) then
			if kind == "Poison" or kind == "Disease" then sure = kind break end
		else
			local c, iid = makeDispelCurve(), plain(a.auraInstanceID)
			local color = c and iid and C_UnitAuras.GetAuraDispelTypeColor and safe(C_UnitAuras.GetAuraDispelTypeColor, "player", iid, c)
			if color and #(out or {}) < POOL then
				out = out or {}
				out[#out + 1] = { tex, "Feign Death", color.a }
			end
		end
	end
	if sure then return { { tex, "Feign: " .. sure:lower(), 1 } } end
	return out
end

---------------------------------------------------------------------------
-- Light's Potential under Bloodlust
---------------------------------------------------------------------------
local function readPotion()
	if not on("potionReminder") then return nil end
	if not lustUp() or hasBuff(POTION_BUFF) then return nil end
	local id = potionReady()
	if not id then return nil end
	local tex = C_Item and C_Item.GetItemIconByID and safe(C_Item.GetItemIconByID, id) or 134729
	return { { tex, "Light's Potential", 1 } }
end

---------------------------------------------------------------------------
-- Driver
---------------------------------------------------------------------------
local test = 0       -- GetTime() a test ends
local dirty = true
local since, slowSince = 0, 0

local function refresh(full)
	local now = GetTime()
	if now < test then
		local left = test - now
		show("deadly", { { ns.spellTexture(SOTF, 136094), ("%.1f"):format(left % LEAD), 1 } })
		show("feign", { { ns.spellTexture(FEIGN, 132293), "Feign: poison", 1 } })
		show("potion", { { C_Item.GetItemIconByID and C_Item.GetItemIconByID(POTIONS[1]) or 134729, "Light's Potential", 1 } })
		return
	end
	show("deadly", readDeadly())
	if full then
		show("feign", readFeign())
		show("potion", readPotion())
	end
end

local ev = CreateFrame("Frame")
ev:SetScript("OnUpdate", function(_, dt)
	since, slowSince = since + dt, slowSince + dt
	if since < 0.1 then return end
	since = 0
	local full = dirty or slowSince >= 0.5
	if full then dirty, slowSince = false, 0 end
	if not (full or tlBusy or shown.deadly or GetTime() < test + 0.2) then return end
	refresh(full)
end)
ev:SetScript("OnEvent", function(_, event, unit)
	if event == "PLAYER_LOGIN" then place() return end
	if event == "MODIFIER_STATE_CHANGED" or event == "PLAYER_REGEN_DISABLED" then
		if event == "PLAYER_REGEN_DISABLED" then anchor:StopMovingOrSizing() end
		setDrag(IsShiftKeyDown() and not InCombatLockdown())
		return
	end
	if event == "ENCOUNTER_TIMELINE_EVENT_ADDED" then tlBusy = true return end
	if event == "UNIT_AURA" and unit ~= "player" then return end
	dirty = true
end)
for _, e in ipairs({ "PLAYER_LOGIN", "MODIFIER_STATE_CHANGED", "PLAYER_REGEN_DISABLED", "UNIT_AURA",
	"SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES", "BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED",
	"ENCOUNTER_TIMELINE_EVENT_ADDED", "PLAYER_ENTERING_WORLD" }) do
	pcall(ev.RegisterEvent, ev, e)
end
ns.OnFeatureChanged(function() dirty = true end)

---------------------------------------------------------------------------
-- /varuz remind test | timeline | reset
---------------------------------------------------------------------------
ns.Reminders = {}
function ns.Reminders.Command(arg)
	arg = (arg or ""):lower()
	if arg == "reset" then
		if VaruzForeverDB then VaruzForeverDB.reminderPos = nil end
		place()
		print("|cff66ccffVaruz Forever|r: reminder icons moved back beside your character")
	elseif arg == "timeline" then
		-- a real timeline event flagged Deadly, 5 s out: the defensive shows for its last 3 s
		if TL and TL.AddScriptEvent then
			local ok, err = pcall(TL.AddScriptEvent, { duration = 5, spellID = 12345, overrideName = "Varuz test: deadly",
				iconFileID = 237550, icons = 1, severity = Enum.EncounterEventSeverity and Enum.EncounterEventSeverity.High or 2 })
			if not ok then print("|cff66ccffVaruz Forever|r: timeline test failed: " .. tostring(err)) end
			tlBusy = true
		else
			print("|cff66ccffVaruz Forever|r: no encounter timeline in this client")
		end
	else
		test = GetTime() + 6
		print("|cff66ccffVaruz Forever|r: showing the reminder icons for 6 s (Shift-drag to move; /varuz remind timeline tests the deadly one for real)")
	end
end
