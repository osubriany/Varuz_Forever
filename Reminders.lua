-- Varuz_Forever: reminder icons beside your character (from Zyde Forever's column).
--
--   deadly   A boss ability the encounter timeline marks Deadly is ~3 s out:
--            Survival of the Fittest, or Aspect of the Turtle while that is on
--            cooldown, with the seconds left.
--   feign    You have a poison or disease on you and Feign Death is ready
--            (Emergency Salve clears them).
--   brez     You or a group member is dead (not released) and a living Druid,
--            Death Knight, Warlock or Paladin is in the group: the shared
--            battle rez charges (raids, M+, encounters) or the recharge time;
--            elsewhere your own battle rez cooldown, or who can rez.
--   potion   Bloodlust (or Heroism, Time Warp, drums...) is on you, you carry
--            Light's Potential and it is off cooldown. Auras are secret in
--            combat, so a Bloodlust cast in the group (and your own potion
--            drink) is remembered and used while they are.
--   aura     You're a paladin and none of your auras is on. Read from the aura
--            (stance) bar: only your own count, and it works in combat, when
--            buffs are secret.
--
--   pet      Hunter: no pet out, or it is dead.
--   stance   Warrior: Defensive Stance as Arms or Fury, not in it as
--            Protection, or no stance at all.
--   shout    Warrior: you or someone near you lacks Battle Shout (only while
--            buffs can be read: not in combat or during a key).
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
local POOL = 4            -- overlapping deadly events drawn at once
local FEIGN_POOL = 20     -- debuffs checked in combat (each its own invisible-unless-poison layer)
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local SOTF, TURTLE, FEIGN = 264735, 186265, 5384
local POTIONS = { 241309, 241308, 245898, 245897 } -- Light's Potential (both qualities), then Fleeting
local POTION_BUFF = 1236616
local LUST = { 2825, 32182, 80353, 264667, 390386, 466904, 230935, 256740, 309658, 381301, 444257 }
local PALADIN_AURAS = { 465, 317920, 32223 } -- Devotion, Concentration, Crusader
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

-- Auras are secret in combat (12.x): the Bloodlust and potion buffs can't be
-- read then. Casts can: yours always, a group member's when the game allows.
-- So the casts are remembered and stand in while auras are hidden.
local lustUntil, potionAt = 0, nil -- GetTime() Bloodlust (cast) ends; when you last drank
local POTION_SPELL = { [POTION_BUFF] = true }
local function learnPotionSpells()
	if not (C_Item and C_Item.GetItemSpell) then return end
	for _, id in ipairs(POTIONS) do
		local _, sid = safe(C_Item.GetItemSpell, id)
		if type(sid) == "number" and not isSecret(sid) then POTION_SPELL[sid] = true end
	end
end

local function aurasHidden()
	if C_Secrets and C_Secrets.ShouldAurasBeSecret then
		local h = safe(C_Secrets.ShouldAurasBeSecret)
		if isSecret(h) then return true end
		if h ~= nil then return h and true or false end
	end
	return InCombatLockdown() and true or false
end

-- true / false, or nil when the game won't say (a secret aura)
local function buffState(id)
	if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
	local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
	if not ok or isSecret(a) then return nil end
	return a ~= nil
end

local function potionReady()
	-- drank one recently: potions are once per fight, and the cooldown can be secret
	if potionAt and GetTime() - potionAt < 300 then return nil end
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

local function hasBuff(id) return buffState(id) == true end

local LUST_SET = {}
for _, id in ipairs(LUST) do LUST_SET[id] = true end
local function lustUp()
	for _, id in ipairs(LUST) do if hasBuff(id) then return true end end
	-- (fallback: a scan, in case the by-id lookup is refused)
	local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
	if get then
		for i = 1, 40 do
			local a = safe(get, "player", i, "HELPFUL")
			if a == nil or isSecret(a) then break end
			local sid = plain(a.spellId)
			if sid and LUST_SET[sid] then return true end
		end
	end
	-- auras readable and no Bloodlust: it's gone (or was never cast near you)
	if not aurasHidden() then return false end
	return GetTime() < lustUntil
end

-- the potion buff is on you (or you drank in the last 30 s while auras are hidden)
local function potionBuffUp()
	if hasBuff(POTION_BUFF) then return true end
	if aurasHidden() and potionAt and GetTime() - potionAt < 30 then return true end
	return false
end

local GROUP_UNIT = { "^player$", "^pet$", "^party%d+$", "^partypet%d+$", "^raid%d+$", "^raidpet%d+$" }
local function groupUnit(u)
	if type(u) ~= "string" or isSecret(u) then return false end
	for _, pat in ipairs(GROUP_UNIT) do if u:find(pat) then return true end end
	return false
end
local function onCast(unit, spellID)
	if spellID == nil or isSecret(spellID) or not groupUnit(unit) then return false end
	if LUST_SET[spellID] then
		lustUntil = GetTime() + 40
		return true
	end
	if unit == "player" and POTION_SPELL[spellID] then
		potionAt = GetTime()
		return true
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

local slots, order = {}, { "deadly", "brez", "aura", "pet", "stance", "shout", "feign", "potion" }
local function makeSlot(key, edge, pool)
	local f = CreateFrame("Frame", nil, anchor)
	f:SetSize(SIZE, SIZE)
	f:EnableMouse(false)
	f.layers = {}
	for i = 1, pool or POOL do f.layers[i] = makeLayer(f) end
	f.edge = edge
	f:Hide()
	slots[key] = f
	return f
end
makeSlot("deadly", { 0.95, 0.15, 0.1 })
makeSlot("feign", { 0.35, 0.85, 0.3 }, FEIGN_POOL)
makeSlot("potion", { 1, 0.8, 0.2 })
for _, key in ipairs({ "aura", "pet", "stance", "shout" }) do makeSlot(key, { 0.95, 0.15, 0.1 }, 1) end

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
		if not pcall(c.AddPoint, c, x, CreateColor(1, 1, 1, (x == POISON or x == DISEASE) and 1 or 0)) then return false end
	end
	dispelCurve = c
	return c
end

-- /varuz remind debug: what the game gives for your debuffs (in combat too)
local feignDebugUntil, feignDebugAt, feignDebugPass = 0, 0, false
local function feignDebug(i, a, iid, color, err)
	local now = GetTime()
	if now > feignDebugUntil then return end
	if i == 1 then
		feignDebugPass = now - feignDebugAt >= 1
		if feignDebugPass then feignDebugAt = now end
	end
	if not feignDebugPass then return end
	local function s(v) if v == nil then return "nil" end return isSecret(v) and "secret" or tostring(v) end
	print(("|cff66ccffVaruz Forever|r feign debug %s debuff %d: type %s, instance id %s, color %s, alpha %s%s"):format(
		InCombatLockdown() and "(combat)" or "(no combat)", i, s(a.dispelName), isSecret(iid) and "secret" or (iid and "ok" or "nil"),
		color and "yes" or "no", color and s(color.a) or "-", err and (", error: " .. tostring(err)) or ""))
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
			if GetTime() < feignDebugUntil then feignDebug(i, a, a.auraInstanceID) end
		else
			-- the type is hidden in combat: the game turns it into the layer's
			-- alpha (1 for poison/disease, 0 otherwise). The aura's instance id
			-- may be hidden too: it goes to the game as it is.
			local c, iid = makeDispelCurve(), a.auraInstanceID
			local color, err
			if c and iid ~= nil and C_UnitAuras.GetAuraDispelTypeColor then
				local ok, r = pcall(C_UnitAuras.GetAuraDispelTypeColor, "player", iid, c)
				if ok then color = r else err = r end
			elseif not c then err = "no curve"
			end
			if GetTime() < feignDebugUntil then feignDebug(i, a, iid, color, err) end
			if color and #(out or {}) < FEIGN_POOL then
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
	if not lustUp() or potionBuffUp() then return nil end
	local id = potionReady()
	if not id then return nil end
	local tex = C_Item and C_Item.GetItemIconByID and safe(C_Item.GetItemIconByID, id) or 134729
	return { { tex, "Light's Potential", 1 } }
end

---------------------------------------------------------------------------
-- Paladin with no aura on
---------------------------------------------------------------------------
local noAuraSince
-- true: none is on; false: one is, or the game won't say
local function auraMissing()
	local n = GetNumShapeshiftForms and plain(safe(GetNumShapeshiftForms)) or 0
	for i = 1, n do
		local ok, _, active = pcall(GetShapeshiftFormInfo, i)
		if not ok or isSecret(active) or active then return false end
	end
	local learned = false
	for _, id in ipairs(PALADIN_AURAS) do if known(id) then learned = true break end end
	if not learned then return false end
	if aurasHidden() then return n > 0 end
	-- buffs can be read: your own aura among them settles it
	for _, id in ipairs(PALADIN_AURAS) do
		local a = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and safe(C_UnitAuras.GetPlayerAuraBySpellID, id)
		if isSecret(a) then return false end
		if a then
			local mine = a.isFromPlayerOrPlayerPet
			if isSecret(mine) or mine ~= false then return false end
		end
	end
	return true
end
local function readAura()
	local _, class = UnitClass("player")
	if class ~= "PALADIN" or not on("auraReminder") or UnitIsDeadOrGhost("player")
		or (UnitOnTaxi and UnitOnTaxi("player")) or not auraMissing() then
		noAuraSince = nil
		return nil
	end
	-- (a moment's grace: changing auras, loading in)
	noAuraSince = noAuraSince or GetTime()
	if GetTime() - noAuraSince < 1 then return nil end
	return { { ns.spellTexture(PALADIN_AURAS[1], 135893), "No aura", 1 } }
end

---------------------------------------------------------------------------
-- Battle rez: someone in the group is dead and a battle rezzer is alive
---------------------------------------------------------------------------
local REBIRTH = 20484 -- its charges are the shared pool in raids, M+ and encounters
local BREZ = { DRUID = 20484, DEATHKNIGHT = 61999, WARLOCK = 20707, PALADIN = 391054 }

-- the tile: icon, label beside it, charge count on it, recharge swipe
do
	local f = CreateFrame("Frame", nil, anchor)
	f:SetSize(SIZE, SIZE)
	f:EnableMouse(false)
	f.border = f:CreateTexture(nil, "BACKGROUND")
	f.border:SetAllPoints()
	f.border:SetColorTexture(0, 0, 0, 1)
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetPoint("TOPLEFT", 1, -1)
	f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
	f.cd:SetAllPoints(f.icon)
	f.cd:SetDrawEdge(false)
	f.count = f:CreateFontString(nil, "OVERLAY")
	f.count:SetFont(FONT, 16, "OUTLINE")
	f.count:SetPoint("BOTTOMRIGHT", -2, 2)
	f.text = f:CreateFontString(nil, "OVERLAY")
	f.text:SetFont(FONT, 15, "OUTLINE")
	f.text:SetPoint("LEFT", f, "RIGHT", 6, 0)
	f:Hide()
	slots.brez = f
end

local function unitDead(u)
	if not UnitExists(u) then return false end
	local dead = plain(UnitIsDeadOrGhost(u))
	if not dead then return false end
	return not plain(UnitIsGhost(u)) -- released: a battle rez can't reach them
end

local function groupUnits()
	local list = { "player" }
	if IsInRaid() then
		list = {}
		for i = 1, GetNumGroupMembers() do list[#list + 1] = "raid" .. i end
	elseif IsInGroup() then
		for i = 1, GetNumSubgroupMembers() do list[#list + 1] = "party" .. i end
	end
	return list
end

local function clock(s)
	s = math.max(0, math.ceil(s))
	if s >= 60 then return ("%d:%02d"):format(math.floor(s / 60), s % 60) end
	return s .. "s"
end

-- Class and name can turn secret in combat (identity restrictions): remember
-- them per unit while they're readable. The roster barely changes mid-fight.
local classOf, nameOf = {}, {}
local function unitClass(u)
	local _, c = UnitClass(u)
	c = plain(c)
	if c then classOf[u] = c end
	return classOf[u]
end
local function unitName(u)
	local n = plain(UnitName(u))
	if n then nameOf[u] = n end
	return nameOf[u]
end
local function forgetRoster() wipe(classOf) wipe(nameOf) end
local rosterStale = false

-- what the tile shows, or nil
-- 12.x secrets (warcraft.wiki.gg API pages): UnitIsDeadOrGhost, UnitIsGhost
-- and UnitIsConnected are never secret. UnitClass / UnitName can be
-- (identity restricted), so they're cached above. GetSpellCharges /
-- GetSpellCooldown numbers are SecretWhenCooldownsRestricted; their isActive
-- is NeverSecret. Secret numbers are never compared here: they go straight
-- to SetText, and the swipe comes from a duration object.
local function readBrez()
	if not on("brezReminder") then return nil end
	local dead, rezzers = {}, {}
	for _, u in ipairs(groupUnits()) do
		if UnitExists(u) and plain(UnitIsConnected(u)) ~= false then
			if unitDead(u) then
				dead[#dead + 1] = unitName(u) or false
			else
				local class = unitClass(u)
				if class and BREZ[class] then rezzers[#rezzers + 1] = { unit = u, class = class } end
			end
		end
	end
	if #dead == 0 or #rezzers == 0 then return nil end
	local who = dead[1] and (dead[1] .. (#dead > 1 and (" +" .. (#dead - 1)) or ""))
		or (#dead .. " dead")
	who = "|cffff6655" .. who .. "|r"

	local mine = BREZ[unitClass("player") or ""]
	local tex = ns.spellTexture(mine or REBIRTH, 136080)

	-- raids, M+ and encounters: one shared pool, readable by anyone
	local c = C_Spell and C_Spell.GetSpellCharges and safe(C_Spell.GetSpellCharges, REBIRTH)
	if type(c) == "table" then
		local n, start, dur = c.currentCharges, c.cooldownStartTime, c.cooldownDuration
		if isSecret(n) or isSecret(start) or isSecret(dur) then
			-- combat-secret: show the count as is, the game draws the timer
			return { tex = tex, count = n, hasCount = true, secretCharges = true, label = "Battle rez  " .. who }
		end
		if n ~= nil then
			local left = (start and dur and dur > 0) and (start + dur - GetTime()) or 0
			if n > 0 then
				return { tex = tex, count = n, hasCount = true, start = start, dur = dur,
					label = ("Battle rez: |cff66ff66%d|r  %s"):format(n, who) }
			end
			return { tex = tex, count = 0, hasCount = true, start = start, dur = dur, faded = true,
				label = ("Battle rez in |cffffd24d%s|r  %s"):format(clock(left), who) }
		end
	end

	-- no shared pool: your own battle rez if you have one
	if mine and known(mine) then
		local info = C_Spell.GetSpellCooldown and safe(C_Spell.GetSpellCooldown, mine)
		if type(info) == "table" then
			local start, dur, active, gcd = info.startTime, info.duration, info.isActive, info.isOnGCD
			if isSecret(start) or isSecret(dur) then
				-- isActive / isOnGCD are never secret in 12.x
				if active == true and not gcd then
					return { tex = tex, faded = true, secretSpell = mine, label = "Battle rez on cooldown  " .. who }
				end
				return { tex = tex, label = "Battle rez |cff66ff66ready|r  " .. who }
			end
			local left = (start and dur and dur > 1.6) and (start + dur - GetTime()) or 0
			if left > 0 then
				return { tex = tex, start = start, dur = dur, faded = true,
					label = ("Battle rez in |cffffd24d%s|r  %s"):format(clock(left), who) }
			end
		end
		return { tex = tex, label = "Battle rez |cff66ff66ready|r  " .. who }
	end

	-- someone else can: name them (their cooldown can't be read)
	local r = rezzers[1]
	local rn = unitName(r.unit) or (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[r.class]) or r.class
	local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[r.class]
	if color then rn = color:WrapTextInColorCode(rn) end
	return { tex = ns.spellTexture(BREZ[r.class], 136080),
		label = ("Battle rez: %s%s  %s"):format(rn, #rezzers > 1 and (" +" .. (#rezzers - 1)) or "", who) }
end

local function showBrez(s)
	local f = slots.brez
	if s then
		f.icon:SetTexture(s.tex)
		f.icon:SetDesaturated(s.faded and true or false)
		pcall(f.text.SetText, f.text, s.label or "")
		f.text:SetTextColor(1, 0.85, 0.35)
		-- (hasCount, never "count ~= nil": the count can be secret)
		if not (s.hasCount and pcall(f.count.SetText, f.count, s.count)) then f.count:SetText("") end
		-- secret numbers: the swipe and its countdown come from a duration object
		local drew = false
		local d
		if s.secretCharges and C_Spell.GetSpellChargeDuration then
			d = safe(C_Spell.GetSpellChargeDuration, REBIRTH)
		elseif s.secretSpell and C_Spell.GetSpellCooldownDuration then
			d = safe(C_Spell.GetSpellCooldownDuration, s.secretSpell, true)
		end
		if d and f.cd.SetCooldownFromDurationObject then
			f.cd:SetHideCountdownNumbers(false)
			drew = pcall(f.cd.SetCooldownFromDurationObject, f.cd, d, true)
		end
		if not drew then
			f.cd:SetHideCountdownNumbers(true)
			if s.start and s.dur and s.dur > 0 then f.cd:SetCooldown(s.start, s.dur) else f.cd:Clear() end
		end
	end
	if (shown.brez or false) ~= (s and true or false) then
		shown.brez = s and true or nil
		layout()
	end
end

---------------------------------------------------------------------------
-- Hunter pet, warrior stance, Battle Shout
---------------------------------------------------------------------------
local CALL_PET, REVIVE_PET, UNBREAKABLE_BOND = 883, 982, 1223323
local BATTLE_STANCE, BERSERKER_STANCE, DEFENSIVE_STANCE = 386164, 386196, 386208
local BATTLE_SHOUT = 6673

local function isClass(want)
	local _, class = UnitClass("player")
	return class == want
end
local function specID()
	local s = GetSpecialization and plain(safe(GetSpecialization))
	return s and GetSpecializationInfo and plain((safe(GetSpecializationInfo, s))) or nil
end
local function away() -- can't act on a reminder now
	return UnitIsDeadOrGhost("player") or (UnitOnTaxi and UnitOnTaxi("player"))
		or (UnitInVehicle and plain(UnitInVehicle("player"))) or false
end
-- The same thing wrong for `secs` in a row: then it's worth an icon.
local wrongKind, wrongSince = {}, {}
local function lasting(key, kind, secs)
	if wrongKind[key] ~= kind then wrongKind[key], wrongSince[key] = kind, GetTime() end
	return kind and GetTime() - wrongSince[key] >= secs or false
end

local function petProblem()
	if not isClass("HUNTER") or not on("petReminder") or away() or IsMounted() or not known(CALL_PET) then return nil end
	if specID() == 254 and not known(UNBREAKABLE_BOND) then return nil end -- Marksmanship fights alone
	local there = UnitExists("pet")
	if isSecret(there) then return nil end
	if not there then return "none" end
	return plain(UnitIsDead("pet")) and "dead" or nil
end
local function readPet()
	local kind = petProblem()
	-- (a pet takes a moment to come back after a mount or a loading screen)
	if not lasting("pet", kind, kind == "dead" and 0.5 or 3) then return nil end
	if kind == "dead" then return { { ns.spellTexture(REVIVE_PET, 132163), "Pet is dead", 1 } } end
	return { { ns.spellTexture(CALL_PET, 132161), "No pet", 1 } }
end

-- the stance to switch to and what to say, or nil
local function stanceProblem()
	if not isClass("WARRIOR") or not on("stanceReminder") or away() then return nil end
	local spec = specID()
	local want = spec == 73 and DEFENSIVE_STANCE or spec == 72 and BERSERKER_STANCE or spec == 71 and BATTLE_STANCE
	if not want or not known(want) then return nil end
	local current
	for i = 1, GetNumShapeshiftForms and plain(safe(GetNumShapeshiftForms)) or 0 do
		local ok, _, active, _, id = pcall(GetShapeshiftFormInfo, i)
		if not ok or isSecret(active) or isSecret(id) then return nil end
		if active then
			if not id then return nil end
			current = id
		end
	end
	if not current then return want, "No stance" end
	if spec == 73 then
		if current ~= DEFENSIVE_STANCE then return want, "Not in Defensive Stance" end
	elseif current == DEFENSIVE_STANCE then return want, "In Defensive Stance" end
end
local function readStance()
	local want, text = stanceProblem()
	local wait = text == "In Defensive Stance" and InCombatLockdown() and 10 or 1
	if not lasting("stance", text, wait) then return nil end
	return { { ns.spellTexture(want, 132349), text, 1 } }
end

-- true / false, or nil when the game won't say
local function unitHasShout(u)
	local get = C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID
	if u == "player" or not get then
		if u ~= "player" then return nil end
		return buffState(BATTLE_SHOUT)
	end
	local ok, a = pcall(get, u, BATTLE_SHOUT)
	if not ok or isSecret(a) then return nil end
	return a ~= nil
end
local function shoutProblem()
	if not isClass("WARRIOR") or not on("shoutReminder") or away() or IsMounted() or aurasHidden() or not known(BATTLE_SHOUT) then return nil end
	if not IsInGroup() and IsResting() then return nil end
	local me, first, n = false, nil, 0
	for _, u in ipairs(groupUnits()) do
		if u == "player" or plain(UnitIsUnit(u, "player")) then
			me = unitHasShout("player") == false
		elseif UnitExists(u) and plain(UnitIsConnected(u)) and not unitDead(u)
			and plain(UnitIsPlayer(u)) and plain(UnitIsVisible(u)) and unitHasShout(u) == false then
			n = n + 1
			first = first or unitName(u)
		end
	end
	if me then return "Battle Shout" end
	if n == 0 then return nil end
	if n == 1 and first then return "Battle Shout: " .. first end
	return ("Battle Shout: %d missing"):format(n)
end
local shoutText, shoutAt = nil, 0
local function readShout()
	-- (a raid is 40 lookups: once a second is plenty)
	if GetTime() - shoutAt >= 1 or aurasHidden() then shoutAt, shoutText = GetTime(), shoutProblem() end
	if not lasting("shout", shoutText and true or nil, 2) or not shoutText then return nil end
	return { { ns.spellTexture(BATTLE_SHOUT, 132333), shoutText, 1 } }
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
		show("aura", { { ns.spellTexture(PALADIN_AURAS[1], 135893), "No aura", 1 } })
		show("pet", { { ns.spellTexture(CALL_PET, 132161), "No pet", 1 } })
		show("stance", { { ns.spellTexture(DEFENSIVE_STANCE, 132349), "In Defensive Stance", 1 } })
		show("shout", { { ns.spellTexture(BATTLE_SHOUT, 132333), "Battle Shout: 2 missing", 1 } })
		showBrez({ tex = ns.spellTexture(REBIRTH, 136080), count = 1, hasCount = true,
			label = "Battle rez: |cff66ff661|r  |cffff6655Test +1|r" })
		return
	end
	show("deadly", readDeadly())
	if full then
		showBrez(readBrez())
		show("feign", readFeign())
		show("potion", readPotion())
		show("aura", readAura())
		show("pet", readPet())
		show("stance", readStance())
		show("shout", readShout())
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
ev:SetScript("OnEvent", function(_, event, unit, _, spellID)
	if event == "PLAYER_LOGIN" then place() learnPotionSpells() return end
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		if onCast(unit, spellID) then
			dirty = true
			-- Bloodlust from a cast ends on its own: drop the tile then
			C_Timer.After(40.2, function() dirty = true end)
		end
		return
	end
	if event == "MODIFIER_STATE_CHANGED" or event == "PLAYER_REGEN_DISABLED" then
		if event == "PLAYER_REGEN_DISABLED" then anchor:StopMovingOrSizing() end
		setDrag(IsShiftKeyDown() and not InCombatLockdown())
		return
	end
	if event == "ENCOUNTER_TIMELINE_EVENT_ADDED" then tlBusy = true return end
	-- unit tokens shift when the roster changes: re-learn classes and names
	-- (out of combat; in combat the cache keeps what it last could read)
	if event == "GROUP_ROSTER_UPDATE" then rosterStale = true end
	if rosterStale and not InCombatLockdown() then rosterStale = false forgetRoster() end
	if event == "UNIT_AURA" and unit ~= "player" then return end
	dirty = true
end)
for _, e in ipairs({ "PLAYER_LOGIN", "MODIFIER_STATE_CHANGED", "PLAYER_REGEN_DISABLED", "UNIT_AURA",
	"SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES", "BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED",
	"ENCOUNTER_TIMELINE_EVENT_ADDED", "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED",
	"UNIT_SPELLCAST_SUCCEEDED", "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS" }) do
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
	elseif arg == "debug" then
		feignDebugUntil = GetTime() + 20
		dirty = true
		print("|cff66ccffVaruz Forever|r: for 20 s, each of your debuffs is described in chat once a second (get a poison on you, in combat and out)")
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
