-- Varuz Forever: healer frames.
-- Click-to-heal party and raid frames, shown only while your spec is a healer.
--
-- How it works
--   * Secure group headers (SecureGroupHeaderTemplate) own the buttons
--     (SecureUnitButtonTemplate), so the game itself moves people in and out
--     of the frames when the roster changes, in combat too.
--   * Every button is made and set up out of combat, at login: 5 party
--     buttons, 5 per raid group (8 headers) and 40 for the by-role raid layout.
--   * Clicks cast through secure attributes ("type1" = "spell", "spell1" =
--     the spell's name), on the frame's unit. Your target never changes.
--   * Attributes, sizes and positions are only touched out of combat. A change
--     asked for in combat waits until combat ends.
--   * Health, incoming heals, range and many aura fields are secret in combat.
--     They are passed straight to widgets that take secrets (StatusBar values,
--     SetAlphaFromBoolean, cooldown duration objects) and never compared.
--
-- Saved in VaruzForeverDB.healerFrames:
--   binds[specID][slot] = spellID (your pick) or 0 (left empty)
--   party / raid = { x, y, w, h, scale, gap }   (x, y: frame top from screen centre)
--   raidByRole, locked
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("HealerFrames") -- timed under /varuz perf deep

local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if isSecret(v) then return nil end return v end
local P = "|cff66ccffVaruz_Forever|r: "

local HF = {}
ns.HealerFrames = HF

---------------------------------------------------------------------------
-- Click slots and default spells
---------------------------------------------------------------------------
-- mod + "type" + btn is the secure attribute, e.g. "shift-type2".
local SLOTS = {
	{ key = "left",       mod = "",       btn = "1", label = "Left",          what = "Heal" },
	{ key = "right",      mod = "",       btn = "2", label = "Right",         what = "Group heal" },
	{ key = "middle",     mod = "",       btn = "3", label = "Middle",        what = "Instant heal over time / shield" },
	{ key = "shiftLeft",  mod = "shift-", btn = "1", label = "Shift + Left",  what = "Emergency heal" },
	{ key = "shiftRight", mod = "shift-", btn = "2", label = "Shift + Right", what = "External defensive" },
	{ key = "ctrlLeft",   mod = "ctrl-",  btn = "1", label = "Ctrl + Left",   what = "Dispel" },
}
HF.SLOTS = SLOTS

-- Spell IDs checked on Wowhead (Dec 2026). Each slot lists choices in order;
-- the first one you know is used. A spec with nothing suitable has none.
local DEFAULTS = {
	[65] = { -- Holy Paladin
		left = { 82326, 19750 },  -- Holy Light, else Flash of Light
		right = { 85222 },        -- Light of Dawn (a cone in front of you: the unit doesn't matter)
		middle = { 20473 },       -- Holy Shock
		shiftLeft = { 85673, 19750 }, -- Word of Glory, else Flash of Light
		shiftRight = { 6940 },    -- Blessing of Sacrifice
		ctrlLeft = { 4987 },      -- Cleanse
	},
	[256] = { -- Discipline Priest
		left = { 2061 },          -- Flash Heal
		right = { 194509 },       -- Power Word: Radiance
		middle = { 17 },          -- Power Word: Shield
		shiftLeft = { 47540 },    -- Penance
		shiftRight = { 33206 },   -- Pain Suppression
		ctrlLeft = { 527 },       -- Purify
	},
	[257] = { -- Holy Priest
		left = { 2060, 2061 },    -- Heal, else Flash Heal
		right = { 596 },          -- Prayer of Healing
		middle = { 139 },         -- Renew
		shiftLeft = { 2061 },     -- Flash Heal
		shiftRight = { 47788 },   -- Guardian Spirit
		ctrlLeft = { 527 },       -- Purify
	},
	[105] = { -- Restoration Druid
		left = { 8936 },          -- Regrowth
		right = { 48438 },        -- Wild Growth
		middle = { 774 },         -- Rejuvenation
		shiftLeft = { 18562 },    -- Swiftmend
		shiftRight = { 102342 },  -- Ironbark
		ctrlLeft = { 88423 },     -- Nature's Cure
	},
	[264] = { -- Restoration Shaman
		left = { 77472, 8004 },   -- Healing Wave, else Healing Surge
		right = { 1064 },         -- Chain Heal
		middle = { 61295 },       -- Riptide
		shiftLeft = { 8004 },     -- Healing Surge
		shiftRight = {},          -- no single-target external cooldown
		ctrlLeft = { 77130 },     -- Purify Spirit
	},
	[270] = { -- Mistweaver Monk
		left = { 116670 },        -- Vivify
		right = { 399491 },       -- Sheilun's Gift (talent: empty if you don't have it)
		middle = { 115151 },      -- Renewing Mist
		shiftLeft = { 124682 },   -- Enveloping Mist
		shiftRight = { 116849 },  -- Life Cocoon
		ctrlLeft = { 115450 },    -- Detox
	},
	[1468] = { -- Preservation Evoker
		left = { 361469 },        -- Living Flame
		right = { 355913 },       -- Emerald Blossom
		middle = { 366155, 364343 }, -- Reversion, else Echo
		shiftLeft = { 360995 },   -- Verdant Embrace (you fly to them)
		shiftRight = { 357170 },  -- Time Dilation
		ctrlLeft = { 360823 },    -- Naturalize
	},
}
HF.DEFAULTS = DEFAULTS

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
local LAYOUT_DEFAULTS = {
	party = { x = 0, y = -150, w = 118, h = 52, scale = 1, gap = 4 },
	raid  = { x = 0, y = -150, w = 74,  h = 36, scale = 1, gap = 2 },
}
HF.LIMITS = {
	party = { w = { 80, 200 }, h = { 30, 90 }, scale = { 0.6, 1.6 } },
	raid  = { w = { 50, 120 }, h = { 22, 60 }, scale = { 0.6, 1.6 } },
}

local function db()
	VaruzForeverDB = VaruzForeverDB or {}
	local d = VaruzForeverDB.healerFrames
	if type(d) ~= "table" then d = {} VaruzForeverDB.healerFrames = d end
	if type(d.binds) ~= "table" then d.binds = {} end
	for kind, def in pairs(LAYOUT_DEFAULTS) do
		if type(d[kind]) ~= "table" then d[kind] = {} end
		for k, v in pairs(def) do if type(d[kind][k]) ~= "number" then d[kind][k] = v end end
	end
	if d.locked == nil then d.locked = true end
	return d
end
HF.db = db

---------------------------------------------------------------------------
-- Spec and spells
---------------------------------------------------------------------------
local function currentSpec()
	local idx = GetSpecialization and safe(GetSpecialization)
	if not plain(idx) then return nil end
	local id, name, _, icon, role = safe(GetSpecializationInfo, idx)
	return plain(id), plain(role), plain(name), plain(icon)
end
HF.currentSpec = currentSpec

local function knows(id)
	if type(id) ~= "number" then return false end
	if C_SpellBook and C_SpellBook.IsSpellKnown and plain(safe(C_SpellBook.IsSpellKnown, id)) then return true end
	if IsPlayerSpell and plain(safe(IsPlayerSpell, id)) then return true end
	if IsSpellKnown and plain(safe(IsSpellKnown, id)) then return true end
	return false
end

local function spellName(id)
	local n = C_Spell and C_Spell.GetSpellName and safe(C_Spell.GetSpellName, id)
	if not n and GetSpellInfo then n = safe(GetSpellInfo, id) end
	return plain(n)
end
HF.spellName = spellName

-- spellID or nil, and why: "yours", "default", "empty", "unknown" (picked but
-- not known now), "notlearned" (defaults not known), "none" (no default)
local function resolve(spec, key)
	local mine = spec and db().binds[spec]
	local saved = mine and mine[key]
	if saved == 0 then return nil, "empty" end
	if type(saved) == "number" then
		if knows(saved) then return saved, "yours" end
		return nil, "unknown", saved
	end
	local list = spec and DEFAULTS[spec] and DEFAULTS[spec][key]
	if list then
		for _, id in ipairs(list) do
			if knows(id) then return id, "default" end
		end
	end
	return nil, (list and #list > 0) and "notlearned" or "none", list and list[1]
end
HF.resolve = resolve

-- The secure attributes for the current spec. Empty slots and every click
-- not listed are set to "" (do nothing), so Shift-click never falls back to a
-- plain click's spell.
local ATTR_NAMES = { "*type1", "*type2", "*type3" }
for _, s in ipairs(SLOTS) do
	ATTR_NAMES[#ATTR_NAMES + 1] = s.mod .. "type" .. s.btn
	ATTR_NAMES[#ATTR_NAMES + 1] = s.mod .. "spell" .. s.btn
end

local function bindingAttributes()
	local spec = currentSpec()
	local out = { ["*type1"] = "", ["*type2"] = "", ["*type3"] = "" }
	for _, s in ipairs(SLOTS) do
		local id = resolve(spec, s.key)
		local name = id and (spellName(id) or tostring(id))
		out[s.mod .. "type" .. s.btn] = name and "spell" or ""
		out[s.mod .. "spell" .. s.btn] = name or ""
	end
	return out
end

---------------------------------------------------------------------------
-- Look
---------------------------------------------------------------------------
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local FILL = { 0.11, 0.115, 0.13 }      -- health you have: dark
local MISSING = { 0.92, 0.26, 0.22 }    -- health you're missing: bright
local INCOMING = { 0.35, 1, 0.45, 0.6 } -- incoming heals, over the missing part
local RANGE_ALPHA = 0.35
local ICONS = {
	party = { dispel = 3, dispelSize = 18, hots = 4, hotSize = 14, name = 12, role = 13 },
	raid  = { dispel = 1, dispelSize = 13, hots = 3, hotSize = 9,  name = 10, role = 10 },
}
local ROLE_ATLAS = { TANK = "roleicon-tiny-tank", HEALER = "roleicon-tiny-healer", DAMAGER = "roleicon-tiny-dps" }
local ROLE_COORDS = { TANK = { 0, 19 / 64, 22 / 64, 41 / 64 }, HEALER = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 }, DAMAGER = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 } }
local DISPEL_COLORS = { -- x of GetAuraDispelTypeColor's curve: dispel type id
	[1] = { 0.2, 0.6, 1 },     -- Magic
	[2] = { 0.64, 0.19, 0.79 },-- Curse
	[3] = { 0.6, 0.4, 0 },     -- Disease
	[4] = { 0, 0.6, 0 },       -- Poison
}
local DISPEL_NAMES = { Magic = 1, Curse = 2, Disease = 3, Poison = 4 }

local function classColor(cls)
	local t = cls and ((CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[cls]) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]))
	if t then return t.r, t.g, t.b end
	return 0.9, 0.9, 0.9
end

local function hasAtlas(name) return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil end
local function setRole(tex, role)
	if not ROLE_COORDS[role or ""] then tex:Hide() return false end
	if hasAtlas(ROLE_ATLAS[role]) then
		tex:SetAtlas(ROLE_ATLAS[role])
	else
		tex:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
		local c = ROLE_COORDS[role]
		tex:SetTexCoord(c[1], c[2], c[3], c[4])
	end
	tex:Show()
	return true
end

local dispelCurve
local function makeDispelCurve()
	if dispelCurve ~= nil then return dispelCurve end
	dispelCurve = false
	if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return false end
	local ok, c = pcall(C_CurveUtil.CreateColorCurve)
	if not ok or not c then return false end
	pcall(c.SetType, c, Enum.LuaCurveType.Step)
	for x = 0, 16 do
		local col = DISPEL_COLORS[x] or { 0.85, 0.85, 0.85 }
		if not pcall(c.AddPoint, c, x, CreateColor(col[1], col[2], col[3], 1)) then return false end
	end
	dispelCurve = c
	return c
end

-- Colour textures with an aura's dispel type, without reading it: the game
-- turns the (maybe hidden) type into a colour through the curve.
local function paintDispel(unit, iid, a, ...)
	local r, g, b = 0.2, 0.6, 1
	local kind = plain(a and a.dispelName)
	local known = kind and DISPEL_COLORS[DISPEL_NAMES[kind] or 0]
	if known then r, g, b = known[1], known[2], known[3] end
	local color
	-- (iid may be hidden: never compared, only handed to the game)
	if not known and C_UnitAuras and C_UnitAuras.GetAuraDispelTypeColor then
		local curve = makeDispelCurve()
		if curve then
			local ok, c = pcall(C_UnitAuras.GetAuraDispelTypeColor, unit, iid, curve)
			if ok then color = c end
		end
	end
	for i = 1, select("#", ...) do
		local t = select(i, ...)
		if not (color and color.GetRGB and pcall(t.SetVertexColor, t, color:GetRGB())) then
			t:SetVertexColor(r, g, b)
		end
	end
end

local function makeIcon(parent, size, withBorder)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size, size)
	if withBorder then
		f.border = f:CreateTexture(nil, "BACKGROUND")
		f.border:SetTexture(WHITE)
		f.border:SetPoint("TOPLEFT", -1, 1)
		f.border:SetPoint("BOTTOMRIGHT", 1, -1)
	end
	f.tex = f:CreateTexture(nil, "ARTWORK")
	f.tex:SetAllPoints()
	f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
	f.cd:SetAllPoints()
	f.cd:SetReverse(true)
	f.cd:SetDrawEdge(false)
	if f.cd.SetHideCountdownNumbers then f.cd:SetHideCountdownNumbers(true) end
	f:EnableMouse(false)
	f:Hide()
	return f
end

-- Build the visuals on a button (secure or a test-mode stand-in). Nothing
-- here is protected, so it may run in combat too.
local function decorate(b, kind)
	if b.vf then return end
	b.vf = true
	b.kind = kind
	local cfg = ICONS[kind]
	-- everything that fades with range sits on .body (never the secure button)
	local body = CreateFrame("Frame", nil, b)
	body:SetAllPoints()
	b.body = body
	local edge = body:CreateTexture(nil, "BACKGROUND", nil, -2)
	edge:SetTexture(WHITE)
	edge:SetVertexColor(0, 0, 0, 0.9)
	edge:SetAllPoints()
	local miss = body:CreateTexture(nil, "BACKGROUND", nil, -1)
	miss:SetTexture(WHITE)
	miss:SetVertexColor(MISSING[1], MISSING[2], MISSING[3])
	miss:SetPoint("TOPLEFT", 1, -1)
	miss:SetPoint("BOTTOMRIGHT", -1, 1)
	b.miss = miss

	local hp = CreateFrame("StatusBar", nil, body)
	hp:SetPoint("TOPLEFT", 1, -1)
	hp:SetPoint("BOTTOMRIGHT", -1, 1)
	hp:SetStatusBarTexture(WHITE)
	hp:SetStatusBarColor(FILL[1], FILL[2], FILL[3], 1)
	hp:SetMinMaxValues(0, 1)
	hp:SetValue(1)
	if hp.SetClipsChildren then hp:SetClipsChildren(true) end
	b.hp = hp

	-- incoming heals start where your health ends and are cut off at the edge
	local inc = CreateFrame("StatusBar", nil, hp)
	inc:SetPoint("TOPLEFT", hp:GetStatusBarTexture(), "TOPRIGHT")
	inc:SetPoint("BOTTOMLEFT", hp:GetStatusBarTexture(), "BOTTOMRIGHT")
	inc:SetWidth(b:GetWidth() > 2 and (b:GetWidth() - 2) or 100)
	inc:SetStatusBarTexture(WHITE)
	inc:SetStatusBarColor(INCOMING[1], INCOMING[2], INCOMING[3], INCOMING[4])
	inc:SetMinMaxValues(0, 1)
	inc:SetValue(0)
	b.inc = inc

	local over = CreateFrame("Frame", nil, body)
	over:SetAllPoints()
	over:SetFrameLevel(hp:GetFrameLevel() + 3)
	b.over = over

	b.role = over:CreateTexture(nil, "OVERLAY")
	b.role:SetSize(cfg.role, cfg.role)
	b.role:SetPoint("TOPLEFT", 3, -3)
	b.role:Hide()

	b.name = over:CreateFontString(nil, "OVERLAY")
	b.name:SetFont(FONT, cfg.name, "OUTLINE")
	b.name:SetPoint("TOPLEFT", 3, -3)
	b.name:SetPoint("RIGHT", -3, 0)
	b.name:SetJustifyH("LEFT")
	b.name:SetWordWrap(false)

	b.status = over:CreateFontString(nil, "OVERLAY")
	b.status:SetFont(FONT, cfg.name - 1, "OUTLINE")
	b.status:SetPoint("CENTER", 0, kind == "party" and -2 or -4)
	b.status:SetTextColor(0.75, 0.75, 0.78)

	-- party: the zone they're in, when it isn't yours; stays bright while dimmed
	if kind == "party" then
		b.zone = over:CreateFontString(nil, "OVERLAY")
		b.zone:SetFont(FONT, cfg.name - 1, "OUTLINE")
		b.zone:SetPoint("LEFT", 3, -2)
		b.zone:SetPoint("RIGHT", -3, -2)
		b.zone:SetWordWrap(false)
		b.zone:SetTextColor(1, 0.82, 0.2)
		if b.zone.SetIgnoreParentAlpha then b.zone:SetIgnoreParentAlpha(true) end
	end

	-- a coloured frame around someone with a debuff you can dispel
	b.dispelGlow = {}
	for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local t = over:CreateTexture(nil, "OVERLAY", nil, 2)
		t:SetTexture(WHITE)
		t:SetPoint(pts[1])
		t:SetPoint(pts[2])
		if i <= 2 then t:SetHeight(2) else t:SetWidth(2) end
		t:Hide()
		b.dispelGlow[i] = t
	end

	b.hover = over:CreateTexture(nil, "OVERLAY", nil, 1)
	b.hover:SetTexture(WHITE)
	b.hover:SetVertexColor(1, 1, 1, 0.12)
	b.hover:SetAllPoints()
	b.hover:Hide()

	b.dispels, b.hots = {}, {}
	for i = 1, cfg.dispel do
		local ic = makeIcon(over, cfg.dispelSize, true)
		if i == 1 then ic:SetPoint("BOTTOMLEFT", 3, 3) else ic:SetPoint("LEFT", b.dispels[i - 1], "RIGHT", 2, 0) end
		b.dispels[i] = ic
	end
	for i = 1, cfg.hots do
		local ic = makeIcon(over, cfg.hotSize, false)
		if i == 1 then ic:SetPoint("BOTTOMRIGHT", -2, 2) else ic:SetPoint("RIGHT", b.hots[i - 1], "LEFT", -1, 0) end
		b.hots[i] = ic
	end
end
HF.decorate = decorate

-- Size-dependent bits (the incoming-heal bar is as wide as the frame).
local function resizeVisuals(b, w)
	if b.inc then b.inc:SetWidth(math.max(1, w - 2)) end
end

---------------------------------------------------------------------------
-- Updates (from unit events)
---------------------------------------------------------------------------
local function setName(b, unit)
	local n = UnitName(unit)
	local short = plain(n)
	if short and b.kind == "raid" and strlenutf8 and strlenutf8(short) > 8 then
		-- first 8 letters (UTF-8 safe)
		local cut = short:match("^(" .. ("[%z\1-\127\194-\244][\128-\191]*"):rep(8) .. ")")
		short = cut or short
	end
	if short then b.name:SetText(short)
	elseif not pcall(b.name.SetText, b.name, n) then b.name:SetText("") end
	local _, cls = UnitClass(unit)
	b.name:SetTextColor(classColor(plain(cls)))
end

local function updateInfo(b)
	local unit = b.unit
	if not unit or not UnitExists(unit) then return end
	setName(b, unit)
	local role = plain(UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit))
	if (role == nil or role == "NONE") and plain(UnitIsUnit(unit, "player")) then
		local _, r = currentSpec()
		role = r
	end
	local shown = setRole(b.role, role)
	b.name:SetPoint("TOPLEFT", shown and (ICONS[b.kind].role + 5) or 3, -3)
end

local function updateHealth(b)
	local unit = b.unit
	if not unit then return end
	local maxv, cur = UnitHealthMax(unit), UnitHealth(unit)
	pcall(b.hp.SetMinMaxValues, b.hp, 0, maxv)
	pcall(b.hp.SetValue, b.hp, cur)
	pcall(b.inc.SetMinMaxValues, b.inc, 0, maxv)
	-- (hidden in combat: handed to the bar as it is, never compared)
	local incoming = UnitGetIncomingHeals and UnitGetIncomingHeals(unit)
	if not pcall(b.inc.SetValue, b.inc, incoming) then b.inc:SetValue(0) end
	-- dead / offline: these are plain yes/no for group members; if the game
	-- ever hides them, the label is simply left off
	local off = plain(UnitIsConnected(unit)) == false
	local dead = not off and plain(UnitIsDeadOrGhost(unit))
	if off then
		b.status:SetText("Offline")
		b.miss:SetVertexColor(0.3, 0.3, 0.32)
	elseif dead then
		b.status:SetText("Dead")
		b.miss:SetVertexColor(0.3, 0.3, 0.32)
	else
		b.status:SetText("")
		b.miss:SetVertexColor(MISSING[1], MISSING[2], MISSING[3])
	end
end

local function updateRange(b)
	local unit = b.unit
	if not unit then return end
	local me = plain(UnitIsUnit(unit, "player"))
	local zone = b.zone and not me and ns.OtherZone(unit) or nil
	-- ("Dead" goes in the same place, and matters more)
	if b.zone then b.zone:SetText(zone and not plain(UnitIsDeadOrGhost(unit)) and zone or "") end
	if me then b.body:SetAlpha(1) return end
	if zone then b.body:SetAlpha(RANGE_ALPHA) return end
	local inRange = UnitInRange(unit)
	if b.body.SetAlphaFromBoolean then
		if not pcall(b.body.SetAlphaFromBoolean, b.body, inRange, 1, RANGE_ALPHA) then b.body:SetAlpha(1) end
	else
		local v = plain(inRange)
		b.body:SetAlpha(v == false and RANGE_ALPHA or 1)
	end
end

-- Aura filters. RAID_PLAYER_DISPELLABLE / RAID_IN_COMBAT are the 12.x
-- filters; the older RAID ones are the fallback if the game rejects them.
local DISPEL_FILTERS = { "HARMFUL|RAID_PLAYER_DISPELLABLE", "HARMFUL|RAID" }
local HOT_FILTERS = { "HELPFUL|PLAYER|RAID_IN_COMBAT", "HELPFUL|PLAYER|RAID" }
local function auraList(unit, filters)
	local get = C_UnitAuras and C_UnitAuras.GetUnitAuras
	if get then
		for i = filters.ok or 1, #filters do
			local ok, list = pcall(get, unit, filters[i])
			if ok and type(list) == "table" then filters.ok = i return list end
		end
		return nil
	end
	-- older clients: walk the index
	local out, byIndex = {}, C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
	if not byIndex then return nil end
	for i = 1, 40 do
		local a = safe(byIndex, unit, i, filters[#filters])
		if not a then break end
		out[#out + 1] = a
	end
	return out
end

local function showIcon(ic, unit, a)
	if not pcall(ic.tex.SetTexture, ic.tex, a.icon) then ic.tex:SetTexture(134400) end
	local dur = C_UnitAuras and C_UnitAuras.GetAuraDuration and safe(C_UnitAuras.GetAuraDuration, unit, a.auraInstanceID)
	if not (dur and ic.cd.SetCooldownFromDurationObject and pcall(ic.cd.SetCooldownFromDurationObject, ic.cd, dur)) then
		ic.cd:Clear()
	end
	ic:Show()
end

local function updateAuras(b)
	local unit = b.unit
	if not unit then return end
	local list = auraList(unit, DISPEL_FILTERS) or {}
	for i, ic in ipairs(b.dispels) do
		local a = list[i]
		if a then
			showIcon(ic, unit, a)
			paintDispel(unit, a.auraInstanceID, a, ic.border)
		else
			ic:Hide()
		end
	end
	local first = list[1]
	for _, t in ipairs(b.dispelGlow) do t:SetShown(first ~= nil) end
	if first then paintDispel(unit, first.auraInstanceID, first, unpack(b.dispelGlow)) end

	local hots = auraList(unit, HOT_FILTERS) or {}
	for i, ic in ipairs(b.hots) do
		local a = hots[i]
		if a then showIcon(ic, unit, a) else ic:Hide() end
	end
end

local function updateAll(b)
	if not b.unit or not UnitExists(b.unit) then return end
	updateInfo(b)
	updateHealth(b)
	updateAuras(b)
	updateRange(b)
end

---------------------------------------------------------------------------
-- Secure headers
---------------------------------------------------------------------------
local partyHolder = CreateFrame("Frame", "VaruzForeverHealPartyHolder", UIParent)
local raidHolder = CreateFrame("Frame", "VaruzForeverHealRaidHolder", UIParent)
local raidGroups = CreateFrame("Frame", nil, raidHolder)
local raidRoles = CreateFrame("Frame", nil, raidHolder)
for _, f in ipairs({ partyHolder, raidHolder }) do
	f:SetClampedToScreen(true)
	f:SetSize(10, 10)
	f:Hide()
end
raidGroups:SetPoint("TOPLEFT")
raidGroups:SetSize(1, 1)
raidRoles:SetPoint("TOPLEFT")
raidRoles:SetSize(1, 1)

local headers = {}  -- every header, with .kind and .count
local buttons = {}  -- every styled button
local byUnit = {}   -- unit -> { button, ... } (shown buttons only)
HF.buttons = buttons

local mapDirty = false
local function rebuildMap()
	mapDirty = false
	wipe(byUnit)
	for _, b in ipairs(buttons) do
		if b.unit and b:IsVisible() then
			local t = byUnit[b.unit]
			if not t then t = {} byUnit[b.unit] = t end
			t[#t + 1] = b
		end
	end
end

-- Batch work for the next frame: aura rescans and the unit map. The OnUpdate
-- only runs on a frame where something is waiting, then switches itself off.
local flusher = CreateFrame("Frame")
local auraDirty = {}
flusher:Hide()
flusher:SetScript("OnUpdate", function(self)
	self:Hide()
	if mapDirty then rebuildMap() end
	for b in pairs(auraDirty) do
		auraDirty[b] = nil
		if b.unit and b:IsVisible() then updateAuras(b) end
	end
end)
local function soon() flusher:Show() end

local function tooltip(b)
	if not b.unit then return end
	GameTooltip:SetOwner(b, "ANCHOR_TOP")
	if not pcall(GameTooltip.SetUnit, GameTooltip, b.unit) then GameTooltip:ClearLines() end
	GameTooltip:AddLine(" ")
	local spec = currentSpec()
	for _, s in ipairs(SLOTS) do
		local id, why = resolve(spec, s.key)
		local right = id and (spellName(id) or ("spell " .. id)) or (why == "empty" and "|cff777777cleared|r" or "|cff777777-|r")
		GameTooltip:AddDoubleLine(s.label, right, 0.6, 0.8, 1, 1, 1, 1)
	end
	GameTooltip:Show()
end

local function styleButton(b, kind)
	if b.vf then return end
	decorate(b, kind)
	b:HookScript("OnAttributeChanged", function(self, key, value)
		if key ~= "unit" then return end
		self.unit = value
		mapDirty = true
		soon()
		if value and self:IsVisible() then updateAll(self) end
	end)
	b:HookScript("OnShow", function(self)
		self.unit = self:GetAttribute("unit")
		mapDirty = true
		soon()
		updateAll(self)
	end)
	b:HookScript("OnHide", function() mapDirty = true soon() end)
	b:HookScript("OnEnter", function(self) self.hover:Show() tooltip(self) end)
	b:HookScript("OnLeave", function(self) self.hover:Hide() GameTooltip:Hide() end)
	if not InCombatLockdown() then
		b:RegisterForClicks("AnyUp")
		for k, v in pairs(bindingAttributes()) do b:SetAttribute(k, v) end
	end
	b.unit = b:GetAttribute("unit")
	buttons[#buttons + 1] = b
end

-- Header callback from initialConfigFunction (runs for each new button).
local function headerInit(header, name)
	local b = name and _G[name]
	if b then styleButton(b, header.kind) end
end

local function configCode(w, h)
	return ("self:SetWidth(%d)\nself:SetHeight(%d)\nself:GetParent():CallMethod(\"vfInit\", self:GetName())"):format(w, h)
end

local function makeHeader(name, parent, kind, count, attrs)
	local h = CreateFrame("Frame", name, parent, "SecureGroupHeaderTemplate")
	h.kind, h.count = kind, count
	h.vfInit = headerInit
	h:SetAttribute("template", "SecureUnitButtonTemplate")
	h:SetAttribute("templateType", "Button")
	for k, v in pairs(attrs) do h:SetAttribute(k, v) end
	h:SetAttribute("_initialAttributeNames", table.concat(ATTR_NAMES, ","))
	headers[#headers + 1] = h
	return h
end

local partyHeader = makeHeader("VaruzForeverHealParty", partyHolder, "party", 5, {
	showParty = true, showPlayer = true, showSolo = true, showRaid = false,
	point = "LEFT", groupBy = "ASSIGNEDROLE", groupingOrder = "TANK,HEALER,DAMAGER,NONE",
	unitsPerColumn = 5, maxColumns = 1,
})
partyHeader:SetPoint("TOPLEFT", partyHolder, "TOPLEFT")

local groupHeaders = {}
for g = 1, 8 do
	groupHeaders[g] = makeHeader("VaruzForeverHealRaidG" .. g, raidGroups, "raid", 5, {
		showRaid = true, groupFilter = tostring(g), point = "TOP",
		unitsPerColumn = 5, maxColumns = 1,
	})
end
local roleHeader = makeHeader("VaruzForeverHealRaidRole", raidRoles, "raid", 40, {
	showRaid = true, groupFilter = "1,2,3,4,5,6,7,8", groupBy = "ASSIGNEDROLE",
	groupingOrder = "TANK,HEALER,DAMAGER,NONE", point = "TOP",
	unitsPerColumn = 5, maxColumns = 8, columnAnchorPoint = "LEFT",
})
roleHeader:SetPoint("TOPLEFT", raidRoles, "TOPLEFT")

---------------------------------------------------------------------------
-- Layout (out of combat only)
---------------------------------------------------------------------------
local function fullSize(kind)
	local c = db()[kind]
	if kind == "party" then return 5 * c.w + 4 * c.gap, c.h end
	return 8 * c.w + 7 * c.gap, 5 * c.h + 4 * c.gap
end
HF.fullSize = fullSize

-- x, y are in screen (UIParent) units, the frame's top centre from the
-- centre of the screen, so a scale change doesn't move it.
local function placeAt(f, kind)
	local c = db()[kind]
	f:SetScale(c.scale)
	f:ClearAllPoints()
	f:SetPoint("TOP", UIParent, "CENTER", c.x / c.scale, c.y / c.scale)
end
HF.placeAt = placeAt

local pending = {}
local function applyLayout()
	if InCombatLockdown() then pending.layout = true return end
	pending.layout = nil
	local d = db()
	for kind, holder in pairs({ party = partyHolder, raid = raidHolder }) do
		local c = d[kind]
		local w, h = fullSize(kind)
		holder:SetSize(w, h)
		placeAt(holder, kind)
	end
	local p, r = d.party, d.raid
	raidGroups:SetSize(fullSize("raid"))
	raidRoles:SetSize(fullSize("raid"))
	for g, h in ipairs(groupHeaders) do
		h:ClearAllPoints()
		h:SetPoint("TOPLEFT", raidGroups, "TOPLEFT", (g - 1) * (r.w + r.gap), 0)
	end
	-- party is centred under its holder
	partyHeader:ClearAllPoints()
	partyHeader:SetPoint("TOP", partyHolder, "TOP")
	for _, h in ipairs(headers) do
		local c = d[h.kind]
		h:SetAttribute("initialConfigFunction", configCode(c.w, c.h))
		local i = 1
		local b = h:GetAttribute("child1")
		while b do
			b:SetSize(c.w, c.h)
			resizeVisuals(b, c.w)
			i = i + 1
			b = h:GetAttribute("child" .. i)
		end
		if h.kind == "party" then
			h:SetAttribute("xOffset", p.gap)
		else
			h:SetAttribute("yOffset", -r.gap)
			h:SetAttribute("columnSpacing", r.gap)
		end
	end
	raidGroups:SetShown(not d.raidByRole)
	raidRoles:SetShown(d.raidByRole and true or false)
end
HF.applyLayout = applyLayout

local function applyBindings()
	if InCombatLockdown() then pending.binds = true return end
	pending.binds = nil
	local attrs = bindingAttributes()
	for _, h in ipairs(headers) do
		for k, v in pairs(attrs) do h:SetAttribute("_initialAttribute-" .. k, v) end
	end
	for _, b in ipairs(buttons) do
		for k, v in pairs(attrs) do b:SetAttribute(k, v) end
	end
end
HF.applyBindings = applyBindings

-- Make every button now (out of combat), the way the unit frames do: a
-- negative starting index makes a header create that many buttons at once.
local built = false
local function build()
	if built then return true end
	if InCombatLockdown() then pending.build = true return false end
	built = true
	local d = db()
	partyHolder:Show() raidHolder:Show() raidGroups:Show() raidRoles:Show()
	for _, h in ipairs(headers) do
		local c = d[h.kind]
		h:SetAttribute("initialConfigFunction", configCode(c.w, c.h))
		h:Show()
		h:SetAttribute("startingIndex", -(h.count - 1))
		h:SetAttribute("startingIndex", 1)
	end
	-- buttons made before the callback could reach them (shouldn't happen)
	for _, h in ipairs(headers) do
		local i = 1
		local b = h:GetAttribute("child1")
		while b do
			styleButton(b, h.kind)
			i = i + 1
			b = h:GetAttribute("child" .. i)
		end
	end
	partyHolder:Hide() raidHolder:Hide()
	return true
end

---------------------------------------------------------------------------
-- Turning on and off
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local UNIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_HEAL_PREDICTION", "UNIT_AURA",
	"UNIT_CONNECTION", "UNIT_NAME_UPDATE", "UNIT_IN_RANGE_UPDATE", "UNIT_FLAGS" }
local active = false
local rangeTicker

local function updateEverything()
	rebuildMap()
	for _, b in ipairs(buttons) do
		if b.unit and b:IsVisible() then updateAll(b) end
	end
end
HF.updateEverything = updateEverything

local function rangeTick()
	for _, list in pairs(byUnit) do
		for _, b in ipairs(list) do updateRange(b) end
	end
end

local function listen(on)
	for _, e in ipairs(UNIT_EVENTS) do
		if on then pcall(ev.RegisterEvent, ev, e) else pcall(ev.UnregisterEvent, ev, e) end
	end
	if on and not rangeTicker then
		-- range has no event on every client: a light check twice a second
		-- over the shown frames only
		rangeTicker = C_Timer.NewTicker(0.5, rangeTick)
	elseif not on and rangeTicker then
		rangeTicker:Cancel()
		rangeTicker = nil
	end
end

function HF.ShouldShow()
	if not ns.F("healerFrames") then return false end
	local _, role = currentSpec()
	return role == "HEALER"
end

-- Show or hide everything to match the feature switch and your spec.
function HF.Apply()
	if InCombatLockdown() then pending.apply = true return end
	pending.apply = nil
	if not build() then return end
	local on = HF.ShouldShow()
	applyLayout()
	if on then
		applyBindings()
		RegisterStateDriver(partyHolder, "visibility", "[group:raid] hide; show")
		RegisterStateDriver(raidHolder, "visibility", "[group:raid] show; hide")
	else
		UnregisterStateDriver(partyHolder, "visibility")
		UnregisterStateDriver(raidHolder, "visibility")
		partyHolder:Hide()
		raidHolder:Hide()
	end
	if on ~= active then
		active = on
		listen(on)
		-- the Varuz party / raid frames step aside while these are up
		if ns.UnitFrames and ns.UnitFrames.SetGroupHidden then ns.UnitFrames.SetGroupHidden(on) end
	end
	if on then updateEverything() end
	if HF.RefreshWindow then HF.RefreshWindow() end
end

function HF.IsActive() return active end

-- Rebind after a spell / talent change (out of combat only).
local rebindQueued = false
local function queueRebind()
	if rebindQueued then return end
	rebindQueued = true
	C_Timer.After(0.3, function()
		rebindQueued = false
		HF.Apply()
	end)
end
HF.queueRebind = queueRebind

ev:SetScript("OnEvent", function(_, event, unit)
	if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" or event == "UNIT_HEAL_PREDICTION" then
		local list = byUnit[unit]
		if list then for _, b in ipairs(list) do updateHealth(b) end end
	elseif event == "UNIT_AURA" then
		local list = byUnit[unit]
		if list then
			for _, b in ipairs(list) do auraDirty[b] = true end
			soon()
		end
	elseif event == "UNIT_IN_RANGE_UPDATE" then
		local list = byUnit[unit]
		if list then for _, b in ipairs(list) do updateRange(b) end end
	elseif event == "UNIT_CONNECTION" or event == "UNIT_FLAGS" then
		local list = byUnit[unit]
		if list then for _, b in ipairs(list) do updateHealth(b) end end
	elseif event == "UNIT_NAME_UPDATE" then
		local list = byUnit[unit]
		if list then for _, b in ipairs(list) do updateInfo(b) end end
	elseif event == "PLAYER_LOGIN" then
		db()
		HF.Apply()
	elseif event == "PLAYER_ENTERING_WORLD" then
		HF.Apply()
	elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" then
		if active then
			mapDirty = true
			soon()
			C_Timer.After(0, function() for _, b in ipairs(buttons) do if b.unit and b:IsVisible() then updateInfo(b) end end end)
		end
	elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
		if unit == nil or unit == "player" then queueRebind() end
	elseif event == "SPELLS_CHANGED" or event == "TRAIT_CONFIG_UPDATED" or event == "ACTIVE_PLAYER_SPECIALIZATION_CHANGED" then
		queueRebind()
	elseif event == "PLAYER_REGEN_DISABLED" then
		if HF.StopTest then HF.StopTest(true) end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if pending.build or pending.apply then HF.Apply()
		else
			if pending.layout then applyLayout() end
			if pending.binds then applyBindings() end
		end
	end
end)
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED",
	"PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED",
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
	pcall(ev.RegisterEvent, ev, e)
end

ns.OnFeatureChanged(function(key)
	if key == "healerFrames" then HF.Apply() end
end)

HF.partyHolder, HF.raidHolder = partyHolder, raidHolder
HF.ICONS, HF.MISSING, HF.RANGE_ALPHA, HF.classColor, HF.setRole = ICONS, MISSING, RANGE_ALPHA, classColor, setRole
HF.resizeVisuals = resizeVisuals
