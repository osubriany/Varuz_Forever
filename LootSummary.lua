-- Loot summary: after a boss (or the Mythic+ chest), one window lists every
-- item that dropped, who got it, every roll on it, and who it's an upgrade for.
--
--   Rolls      the game's loot history (C_LootHistory, the same data as its
--              roll history window): each player's choice (Need, Off-spec,
--              Transmog, Greed, Pass) and number, the winner, ties, "everyone
--              passed", and a countdown while the roll is still open.
--   Looted     personal loot, the Mythic+ chest and bonus rolls come from
--              ENCOUNTER_LOOT_RECEIVED and the chat loot lines ("X receives
--              loot"). The same drop from two sources shows once.
--   Upgrades   for you: GearAdvisor's gain (% single target / AoE). For the
--              others: the item level against what they wear in that slot
--              (their gear is read whenever they're inspected; the fight
--              report inspects the group in instances), for classes that can
--              wear it. Weapons count only for who rolled Need on them.
--              When you got something that isn't an upgrade for you but is
--              for someone else, it says who you could trade it to.
--
-- The window opens by itself when the first drop of a boss arrives and keeps
-- updating while rolls come in. < > page through the last 15 bosses and
-- chests. Hover an item for its tooltip; Shift-click links it in chat.
-- /varuz loot opens it, /varuz loot demo shows made-up drops.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("Loot summary") -- timed under /varuz perf deep
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if v == nil or isSecret(v) then return nil end return v end
local function on() return ns.F("lootSummary") end
local P = "|cff66ccffVaruz Forever|r: "

local LS = {}
ns.LootSummary = LS

local MAX_FIGHTS = 15
local GEAR_DAYS = 7

local function db()
	if LS.demo then return LS.demo end
	VaruzForeverDB.lootSummary = VaruzForeverDB.lootSummary or {}
	local d = VaruzForeverDB.lootSummary
	d.fights = d.fights or {}
	d.gear = d.gear or {}
	return d
end

local function short(name)
	if type(name) ~= "string" then return nil end
	return name:match("^([^%-]+)") or name
end
local function myName() return short(plain(UnitName("player"))) or "?" end

local function classColor(class)
	local c = class and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {})[class]
	if c then return ("%02x%02x%02x"):format(math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255)) end
	return "d8dce3"
end
local function nameText(name, class)
	if name == myName() then return ("|cff%sYou|r"):format(classColor(class)) end
	return ("|cff%s%s|r"):format(classColor(class), name or "?")
end

---------------------------------------------------------------------------
-- Rolls: how each choice shows
---------------------------------------------------------------------------
local E = Enum and Enum.EncounterLootDropRollState or {}
local NEED, OFF, XMOG, GREED, NOROLL, PASS = E.NeedMainSpec or 0, E.NeedOffSpec or 1, E.Transmog or 2, E.Greed or 3, E.NoRoll or 4, E.Pass or 5
local ROLL = {
	[NEED] = { label = "Need", color = "5ce680", atlas = "lootroll-toast-icon-need-up", file = "Interface\\Buttons\\UI-GroupLoot-Dice-Up", order = 1 },
	[OFF] = { label = "Off-spec", color = "b8e05c", atlas = "lootroll-toast-icon-need-up", file = "Interface\\Buttons\\UI-GroupLoot-Dice-Up", order = 2 },
	[XMOG] = { label = "Transmog", color = "c792ff", atlas = "lootroll-toast-icon-transmog-up", file = "Interface\\Buttons\\UI-GroupLoot-Coin-Up", order = 3 },
	[GREED] = { label = "Greed", color = "ffd24d", atlas = "lootroll-toast-icon-greed-up", file = "Interface\\Buttons\\UI-GroupLoot-Coin-Up", order = 4 },
	[PASS] = { label = "Pass", color = "7f8794", atlas = "lootroll-toast-icon-pass-up", file = "Interface\\Buttons\\UI-GroupLoot-Pass-Up", order = 5 },
	[NOROLL] = { label = "Waiting", color = "7f8794", order = 6 },
}
local atlasOK = {}
local function rollIcon(state, size)
	local r = ROLL[state]
	if not (r and (r.atlas or r.file)) then return "" end
	size = size or 14
	if r.atlas then
		if atlasOK[r.atlas] == nil then
			atlasOK[r.atlas] = (C_Texture and C_Texture.GetAtlasInfo and safe(C_Texture.GetAtlasInfo, r.atlas)) and true or false
		end
		if atlasOK[r.atlas] then return ("|A:%s:%d:%d|a"):format(r.atlas, size, size) end
	end
	return ("|T%s:%d:%d|t"):format(r.file, size, size)
end

---------------------------------------------------------------------------
-- Gear: what each player wears, by slot (item levels)
---------------------------------------------------------------------------
local SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
	INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
	INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
	INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_RANGED = { 16 },
	INVTYPE_RANGEDRIGHT = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
}
local SLOT_LABEL = {
	INVTYPE_HEAD = "Head", INVTYPE_NECK = "Neck", INVTYPE_SHOULDER = "Shoulder", INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest",
	INVTYPE_WAIST = "Waist", INVTYPE_LEGS = "Legs", INVTYPE_FEET = "Feet", INVTYPE_WRIST = "Wrist", INVTYPE_HAND = "Hands",
	INVTYPE_FINGER = "Ring", INVTYPE_TRINKET = "Trinket", INVTYPE_CLOAK = "Back", INVTYPE_WEAPON = "One-hand",
	INVTYPE_2HWEAPON = "Two-hand", INVTYPE_WEAPONMAINHAND = "Main hand", INVTYPE_RANGED = "Ranged", INVTYPE_RANGEDRIGHT = "Ranged",
	INVTYPE_WEAPONOFFHAND = "Off hand", INVTYPE_SHIELD = "Shield", INVTYPE_HOLDABLE = "Off hand",
}
local ANY_ARMOR = { INVTYPE_NECK = true, INVTYPE_FINGER = true, INVTYPE_TRINKET = true, INVTYPE_CLOAK = true, INVTYPE_HOLDABLE = true }
local ARMOR = { WARRIOR = 4, PALADIN = 4, DEATHKNIGHT = 4, HUNTER = 3, SHAMAN = 3, EVOKER = 3,
	ROGUE = 2, DRUID = 2, MONK = 2, DEMONHUNTER = 2, MAGE = 1, PRIEST = 1, WARLOCK = 1 }
local ARMOR_NAME = { "Cloth", "Leather", "Mail", "Plate" }
local SHIELD = { WARRIOR = true, PALADIN = true, SHAMAN = true }

local function ilvlOf(link)
	if not link then return nil end
	local v = C_Item and C_Item.GetDetailedItemLevelInfo and plain(safe(C_Item.GetDetailedItemLevelInfo, link))
	return type(v) == "number" and v > 0 and math.floor(v + 0.5) or nil
end

-- The upgrade track from the item's tooltip ("Hero 2/6")
local TRACK_COLOR = { Explorer = "9d9d9d", Adventurer = "ffffff", Veteran = "1eff00", Champion = "0070dd", Hero = "c77dff", Myth = "ff8000" }
local trackPat
local function trackOf(link)
	if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return nil end
	local data = safe(C_TooltipInfo.GetHyperlink, link)
	if type(data) ~= "table" or isSecret(data) or type(data.lines) ~= "table" then return nil end
	if not trackPat then
		local fmt = rawget(_G, "ITEM_UPGRADE_TOOLTIP_FORMAT_STRING")
		if type(fmt) ~= "string" then fmt = "Upgrade Level: %s %d/%d" end
		trackPat = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.-)"):gsub("%%d", "(%%d+)")
	end
	for _, l in ipairs(data.lines) do
		local t = plain(l.leftText)
		if type(t) == "string" then
			local name, cur, max = t:match(trackPat)
			if name and cur then
				return ("|cff%s%s %s/%s|r"):format(TRACK_COLOR[name] or "d8dce3", name, cur, max)
			end
		end
	end
	return nil
end

-- An appearance you haven't collected yet
local function newLook(link)
	local T = C_TransmogCollection
	if not (T and T.GetItemInfo and T.PlayerHasTransmogByItemInfo) then return false end
	if not plain(safe(T.GetItemInfo, link)) then return false end -- no appearance (rings, trinkets...)
	return safe(T.PlayerHasTransmogByItemInfo, link) == false
end

-- What an item is: { ilvl, loc, classID, sub, quality, name, icon, track, newLook }, nil while loading
local itemCache = {}
local function itemInfo(link)
	if not link then return nil end
	local c = itemCache[link]
	if c then return c end
	local id, _, _, loc, icon, classID, sub = C_Item.GetItemInfoInstant(link)
	if not id then return nil end
	local name, _, quality = C_Item.GetItemInfo(link)
	if not name then
		if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		return { id = id, loc = loc, classID = classID, sub = sub, icon = icon, loading = true }
	end
	-- main stats on it (none on most rings, necks and some trinkets)
	local prims = {}
	local stats = C_Item.GetItemStats and safe(C_Item.GetItemStats, link)
	if type(stats) == "table" then
		for k in pairs(stats) do
			if type(k) == "string" then
				if k:find("STRENGTH") then prims.str = true end
				if k:find("AGILITY") then prims.agi = true end
				if k:find("INTELLECT") then prims.int = true end
			end
		end
	end
	c = { id = id, loc = loc, classID = classID, sub = sub, icon = icon, name = name, quality = quality or 1, ilvl = ilvlOf(link),
		track = trackOf(link), newLook = newLook(link), prims = prims }
	itemCache[link] = c
	return c
end

-- Read a player's worn item levels (you any time; others right after an inspect)
function LS.ReadGear(unit)
	local name = short(plain(UnitName(unit)))
	if not name then return end
	local slots, n = {}, 0
	for s = 1, 17 do
		local link = plain(safe(GetInventoryItemLink, unit, s))
		local il = link and ilvlOf(link)
		if il then slots[s], n = il, n + 1 end
	end
	if n >= 6 then
		db().gear[name] = { class = select(2, UnitClass(unit)), slots = slots, at = time() }
	end
end

local function gearOf(name, ilvl)
	if LS.demo and LS.demo.rel[name] and ilvl then
		local g = LS.demo.rel[name]
		local slots = {}
		for s = 1, 17 do slots[s] = ilvl + g.d end
		return { class = g.class, slots = slots }
	end
	if name == myName() then LS.ReadGear("player") end
	local g = db().gear[name]
	if g and time() - (g.at or 0) < GEAR_DAYS * 86400 then return g end
	return nil
end

-- which main stats a class has any spec for (Devourer Demon Hunters use Intellect)
local CLASS_STATS = {
	WARRIOR = { str = true }, DEATHKNIGHT = { str = true }, PALADIN = { str = true, int = true },
	HUNTER = { agi = true }, ROGUE = { agi = true }, DEMONHUNTER = { agi = true, int = true },
	DRUID = { agi = true, int = true }, MONK = { agi = true, int = true }, SHAMAN = { agi = true, int = true },
	EVOKER = { int = true }, PRIEST = { int = true }, MAGE = { int = true }, WARLOCK = { int = true },
}
local SPEC_STAT = { [1] = "str", [2] = "agi", [4] = "int" } -- LE_UNIT_STAT_*
local function myStat()
	local spec = GetSpecialization and safe(GetSpecialization)
	if not spec then return nil end
	return SPEC_STAT[plain(select(6, safe(GetSpecializationInfo, spec))) or 0]
end

-- an item with main stats is only for someone who uses one of them
-- (you: your current spec's stat; others: any of their class's specs)
local function statOK(class, it, me)
	local p = it.prims
	if not p or not next(p) then return true end
	local mine = me and myStat()
	if mine then return p[mine] or false end
	local cs = CLASS_STATS[class]
	if not cs then return true end
	for s in pairs(cs) do if p[s] then return true end end
	return false
end

local function canUse(class, it, needed, me)
	if not class then return false end
	if not statOK(class, it, me) then return false end
	if it.classID == 4 then -- armor
		if it.loc == "INVTYPE_SHIELD" then return SHIELD[class] or false end
		if ANY_ARMOR[it.loc] or not ARMOR_NAME[it.sub or 0] then return true end
		return ARMOR[class] == it.sub
	end
	if it.classID == 2 then return needed end -- weapons: only who needed it
	return true
end

-- the group now: name -> class
local function groupClasses()
	local t = { [myName()] = select(2, UnitClass("player")) }
	local raid = IsInRaid()
	local n = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
	for i = 1, n do
		local u = raid and ("raid" .. i) or ("party" .. i)
		local nm = short(plain(UnitName(u)))
		if nm then t[nm] = select(2, UnitClass(u)) end
	end
	return t
end

-- who an item is an upgrade for: { { name, class, delta, pct, mode, me } ... }, unknown count,
-- and what each player who could use it wears in that slot: { { name, class, cur } ... }
local function wornIn(g, loc)
	local cur
	for _, s in ipairs(SLOTS[loc]) do local v = g.slots[s] or 0 if not cur or v < cur then cur = v end end
	return cur
end
local function upgradesFor(item)
	local it = itemInfo(item.link)
	if not it or it.loading or not SLOTS[it.loc or ""] then return nil end
	local ilvl = item.demoIlvl or it.ilvl or 0
	local worn = {}
	local people = LS.demo and {} or groupClasses()
	for _, r in ipairs(item.rolls or {}) do people[r.name] = people[r.name] or r.class end
	if item.winner then people[item.winner] = people[item.winner] or item.wclass end
	if LS.demo then for nm, g in pairs(LS.demo.rel) do people[nm] = g.class end people[myName()] = select(2, UnitClass("player")) end
	local needed = {}
	for _, r in ipairs(item.rolls or {}) do if r.state == NEED or r.state == OFF then needed[r.name] = true end end
	local out, unknown = {}, 0
	for nm, class in pairs(people) do
		if nm == myName() and LS.demo and item.demoMine then
			out[#out + 1] = { name = nm, class = class, pct = item.demoMine, mode = "st", me = true }
		elseif nm == myName() then
			-- you: GearAdvisor's scoring
			local GA = ns.GearAdvisor
			local gains, info = nil, nil
			if GA and GA.UpgradeGains and GA.Profile and GA.Profile() then gains, info = GA.UpgradeGains(item.link) end
			if type(gains) == "table" then
				local best
				for mode, g in pairs(gains) do if not best or (g.pct or 0) > (best.pct or 0) then best = g best.mode = mode end end
				if best and (best.pct or 0) > 0.05 then out[#out + 1] = { name = nm, class = class, pct = best.pct, mode = best.mode, me = true } end
			elseif info == nil or info == "no profile" then
				-- no GearAdvisor profile: item level, like everyone else
				local g = gearOf(nm, ilvl)
				if g and canUse(class, it, true, true) then
					local cur = wornIn(g, it.loc)
					if cur and ilvl - cur >= 3 then out[#out + 1] = { name = nm, class = class, delta = ilvl - cur, me = true } end
				end
			end
			local g = gearOf(nm, ilvl)
			if g and canUse(class, it, true, true) then worn[#worn + 1] = { name = nm, class = class, cur = wornIn(g, it.loc) } end
		elseif canUse(class, it, needed[nm]) then
			local g = gearOf(nm, ilvl)
			if g then
				local cur = wornIn(g, it.loc)
				if cur and cur > 0 then worn[#worn + 1] = { name = nm, class = class, cur = cur } end
				if cur and cur > 0 and ilvl - cur >= 3 then out[#out + 1] = { name = nm, class = class, delta = ilvl - cur } end
			else
				unknown = unknown + 1
			end
		end
	end
	table.sort(worn, function(a, b) return (a.cur or 0) < (b.cur or 0) end)
	table.sort(out, function(a, b)
		if a.me ~= b.me then return a.me and true or false end
		return (a.delta or 0) > (b.delta or 0)
	end)
	return out, unknown, worn, ilvl
end

---------------------------------------------------------------------------
-- Collecting drops
---------------------------------------------------------------------------
local last -- { id, name, at } of the boss or chest that just ended

local function encounterName(id)
	if last and last.id == id then return last.name end
	local infos = C_LootHistory and C_LootHistory.GetAllEncounterInfos and safe(C_LootHistory.GetAllEncounterInfos)
	if type(infos) == "table" and not isSecret(infos) then
		for _, e in ipairs(infos) do
			if plain(e.encounterID) == id then return plain(e.encounterName) end
		end
	end
	return nil
end

local function fightFor(id, name)
	local fights = db().fights
	for _, f in ipairs(fights) do
		if f.id == id and time() - (f.at or 0) < 1800 then
			if name and f.name == "Loot" then f.name = name end
			return f
		end
	end
	local zone = plain(GetInstanceInfo and (GetInstanceInfo())) or plain(GetRealZoneText and GetRealZoneText())
	local f = { id = id, name = name or "Loot", zone = zone, at = time(), items = {} }
	table.insert(fights, 1, f)
	while #fights > MAX_FIGHTS do table.remove(fights) end
	return f
end

local function itemKey(link) return link and (link:match("item:([%-%d:]+)") or link) or "?" end
local function findItem(f, key)
	for i, it in ipairs(f.items) do if it.key == key then return it, i end end
end

local changed
local function touched(f)
	changed = true
	if not LS.demo and on() and not f.opened then
		f.opened = true
		LS.Show(f)
	elseif LS.IsShown() then
		LS.Refresh()
	end
end

-- one drop from the game's roll history
local function fromDrop(encounterID, d)
	if type(d) ~= "table" or isSecret(d) then return end
	local link = plain(d.itemHyperlink)
	if type(link) ~= "string" then return end
	local f = fightFor(encounterID, encounterName(encounterID))
	local id = plain(d.lootListKey) or plain(d.lootListID)
	local key = "roll:" .. tostring(id or itemKey(link))
	local it = findItem(f, key)
	if not it then
		it = { key = key, link = link, source = "roll", t = time() }
		f.items[#f.items + 1] = it
	end
	it.link = link
	it.rolls = {}
	for _, r in ipairs(type(d.rollInfos) == "table" and d.rollInfos or {}) do
		local nm = short(plain(r.playerName))
		if nm then
			it.rolls[#it.rolls + 1] = { name = nm, class = plain(r.playerClass), state = plain(r.state) or NOROLL, roll = plain(r.roll),
				win = plain(r.isWinner) == true }
		end
	end
	local w = type(d.winner) == "table" and d.winner or nil
	if w then
		it.winner, it.wclass, it.wstate, it.wroll = short(plain(w.playerName)), plain(w.playerClass), plain(w.state), plain(w.roll)
	end
	it.passed = plain(d.allPassed) == true or nil
	it.tied = plain(d.isTied) == true or nil
	local lead = type(d.currentLeader) == "table" and d.currentLeader or nil
	it.lead = lead and short(plain(lead.playerName)) or nil
	-- time left on the roll (the game's clock; milliseconds on some builds)
	local st, du = plain(d.startTime), plain(d.duration)
	if not it.winner and not it.passed and type(st) == "number" and type(du) == "number" then
		if du > 1000 then st, du = st / 1000, du / 1000 end
		local left = st + du - GetTime()
		if left > 0 and left < 600 then it.ends, it.total = GetTime() + left, du end
	end
	if it.winner or it.passed then it.ends = nil end
	-- the same drop seen as "looted" first: keep only this one
	if it.winner then
		for i = #f.items, 1, -1 do
			local o = f.items[i]
			if o ~= it and o.source == "got" and o.winner == it.winner and itemKey(o.link) == itemKey(link) then table.remove(f.items, i) end
		end
	end
	touched(f)
end

local function readEncounter(encounterID)
	local drops = C_LootHistory and C_LootHistory.GetSortedDropsForEncounter and safe(C_LootHistory.GetSortedDropsForEncounter, encounterID)
	if type(drops) ~= "table" or isSecret(drops) then return end
	for _, d in ipairs(drops) do fromDrop(encounterID, d) end
end

local function worthShowing(link)
	local _, _, _, loc = C_Item.GetItemInfoInstant(link)
	if loc and SLOTS[loc] then return true end
	local _, _, quality = C_Item.GetItemInfo(link)
	return (quality or 0) >= 4
end

-- personal loot, the key chest, bonus rolls: "X received [item]"
local function fromLooted(who, link, class, encounterID)
	who = short(who)
	if not (who and type(link) == "string" and link:find("|Hitem:", 1, true)) then return end
	if not worthShowing(link) then return end
	local f
	if encounterID then f = fightFor(encounterID, encounterName(encounterID))
	elseif last and GetTime() - last.at < 300 then f = fightFor(last.id, last.name)
	else f = fightFor("zone", nil) end
	local k = itemKey(link)
	for _, o in ipairs(f.items) do
		if itemKey(o.link) == k and (o.winner == who) then return end -- already there (won on a roll)
	end
	f.items[#f.items + 1] = { key = "got:" .. who .. ":" .. k .. ":" .. #f.items, link = link, source = "got", winner = who, wclass = class, t = time() }
	touched(f)
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local W, H = 640, 560
local ROW_H, ROW_C = 74, 30 -- full and collapsed rows
local CW = W - 46
local win
local view = { index = 1 }
local function settings()
	VaruzForeverDB.lootSummaryView = VaruzForeverDB.lootSummaryView or {}
	return VaruzForeverDB.lootSummaryView
end
local QUALITY = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff", "00ccff" }

local function flatButton(parent, text, w, onClick)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(w, 22)
	if b.SetBackdrop then
		b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
		b:SetBackdropColor(0.12, 0.13, 0.16, 1)
		b:SetBackdropBorderColor(0.24, 0.26, 0.31, 1)
	end
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("CENTER")
	b.text:SetText(text)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.06)
	b:SetScript("OnClick", onClick)
	return b
end

local function makeRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(ROW_H - 4)
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAllPoints()
	r.bg:SetColorTexture(0.11, 0.12, 0.15, 1)
	r.stripe = r:CreateTexture(nil, "BORDER")
	r.stripe:SetPoint("TOPLEFT")
	r.stripe:SetPoint("BOTTOMLEFT")
	r.stripe:SetWidth(3)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(40, 40)
	r.icon:SetPoint("TOPLEFT", 12, -8)
	r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	r.iconBorder = r:CreateTexture(nil, "BORDER")
	r.iconBorder:SetPoint("TOPLEFT", r.icon, -1, 1)
	r.iconBorder:SetPoint("BOTTOMRIGHT", r.icon, 1, -1)
	r.ilvl = r:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	r.ilvl:SetPoint("BOTTOMRIGHT", r.icon, -1, 2)
	r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, 0)
	r.name:SetWidth(270)
	r.name:SetJustifyH("LEFT")
	r.name:SetWordWrap(false)
	r.info = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	r.info:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
	r.info:SetJustifyH("LEFT")
	r.status = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	r.status:SetPoint("TOPRIGHT", -12, -9)
	r.status:SetJustifyH("RIGHT")
	r.status2 = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	r.status2:SetPoint("TOPRIGHT", r.status, "BOTTOMRIGHT", 0, -3)
	r.status2:SetJustifyH("RIGHT")
	r.rolls = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.rolls:SetPoint("TOPLEFT", r.icon, "BOTTOMLEFT", 0, -6)
	r.rolls:SetPoint("RIGHT", -12, 0)
	r.rolls:SetJustifyH("LEFT")
	r.rolls:SetWordWrap(false)
	r.upg = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.upg:SetPoint("TOPLEFT", r.info, "BOTTOMLEFT", 0, -3)
	r.upg:SetPoint("RIGHT", r.status2, "LEFT", -8, 0)
	r.upg:SetJustifyH("LEFT")
	r.upg:SetWordWrap(false)
	-- time left on an open roll: a bar along the bottom that drains
	r.timerBg = r:CreateTexture(nil, "BORDER")
	r.timerBg:SetPoint("BOTTOMLEFT", 3, 0)
	r.timerBg:SetPoint("BOTTOMRIGHT", 0, 0)
	r.timerBg:SetHeight(3)
	r.timerBg:SetColorTexture(0, 0, 0, 0.5)
	r.timer = r:CreateTexture(nil, "ARTWORK")
	r.timer:SetPoint("BOTTOMLEFT", 3, 0)
	r.timer:SetHeight(3)
	function r:Layout(compact)
		if self.compact == compact then return end
		self.compact = compact
		self:SetHeight((compact and ROW_C or ROW_H) - 4)
		self.icon:ClearAllPoints()
		self.name:ClearAllPoints()
		self.status:ClearAllPoints()
		if compact then
			self.icon:SetSize(20, 20)
			self.icon:SetPoint("LEFT", 10, 0)
			self.name:SetPoint("LEFT", self.icon, "RIGHT", 8, 0)
			self.name:SetWidth(250)
			self.status:SetPoint("RIGHT", -12, 0)
		else
			self.icon:SetSize(40, 40)
			self.icon:SetPoint("TOPLEFT", 12, -8)
			self.name:SetPoint("TOPLEFT", self.icon, "TOPRIGHT", 10, 0)
			self.name:SetWidth(270)
			self.status:SetPoint("TOPRIGHT", -12, -9)
		end
		for _, x in ipairs({ self.info, self.status2, self.rolls, self.upg, self.ilvl }) do x:SetShown(not compact) end
	end
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.035)
	-- an upgrade for you: gold frame, a soft inner glow that pulses, and a tag
	local glow = CreateFrame("Frame", nil, r)
	glow:SetAllPoints()
	glow:SetFrameLevel(r:GetFrameLevel() + 2)
	local GOLD = { 1, 0.82, 0.25 }
	local function edge(p1, p2, w, h, layer)
		local t = glow:CreateTexture(nil, layer or "OVERLAY")
		t:SetPoint(p1) t:SetPoint(p2)
		if w then t:SetWidth(w) end
		if h then t:SetHeight(h) end
		return t
	end
	local frame = {
		edge("TOPLEFT", "TOPRIGHT", nil, 2), edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2),
		edge("TOPLEFT", "BOTTOMLEFT", 2, nil), edge("TOPRIGHT", "BOTTOMRIGHT", 2, nil),
	}
	for _, t in ipairs(frame) do t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) end
	-- inner glow: gold fading inward from each edge
	local function fade(t, dir, inFirst)
		t:SetColorTexture(1, 1, 1, 1)
		local a, b = CreateColor and CreateColor(GOLD[1], GOLD[2], GOLD[3], 0.45), CreateColor and CreateColor(GOLD[1], GOLD[2], GOLD[3], 0)
		if a and t.SetGradient and pcall(t.SetGradient, t, dir, inFirst and b or a, inFirst and a or b) then return end
		t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.12)
	end
	glow.pulse = CreateFrame("Frame", nil, glow)
	glow.pulse:SetAllPoints()
	local function soft(p1, p2, w, h, dir, inFirst)
		local t = glow.pulse:CreateTexture(nil, "ARTWORK")
		t:SetPoint(p1) t:SetPoint(p2)
		if w then t:SetWidth(w) end
		if h then t:SetHeight(h) end
		fade(t, dir, inFirst)
	end
	soft("TOPLEFT", "TOPRIGHT", nil, 14, "VERTICAL", true)     -- top edge: bright at the top
	soft("BOTTOMLEFT", "BOTTOMRIGHT", nil, 14, "VERTICAL", false)
	soft("TOPLEFT", "BOTTOMLEFT", 22, nil, "HORIZONTAL", false) -- left edge: bright at the left
	soft("TOPRIGHT", "BOTTOMRIGHT", 22, nil, "HORIZONTAL", true)
	local tint = glow:CreateTexture(nil, "BACKGROUND")
	tint:SetAllPoints()
	tint:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.06)
	if glow.pulse.CreateAnimationGroup then
		local ag = glow.pulse:CreateAnimationGroup()
		ag:SetLooping("BOUNCE")
		local an = ag:CreateAnimation("Alpha")
		an:SetFromAlpha(1)
		an:SetToAlpha(0.35)
		an:SetDuration(0.9)
		if an.SetSmoothing then an:SetSmoothing("IN_OUT") end
		glow.anim = ag
	end
	glow.tag = glow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	glow.tag:SetTextColor(1, 0.82, 0.25)
	glow:Hide()
	r.glow = glow
	function r:SetMine(on, gain)
		if on then
			self.glow:Show()
			if self.glow.anim and not self.glow.anim:IsPlaying() then self.glow.anim:Play() end
			self.iconBorder:SetColorTexture(1, 0.82, 0.25, 1)
			self.glow.tag:ClearAllPoints()
			if self.compact then
				local w = math.min(self.name:GetStringWidth() or 0, 250)
				self.glow.tag:SetPoint("LEFT", self.name, "LEFT", w + 10, 0)
			else
				local w = self.info:GetStringWidth() or 0
				self.glow.tag:SetPoint("LEFT", self.info, "LEFT", w + 12, 0)
			end
			self.glow.tag:SetText("|TInterface\\COMMON\\ReputationStar:12:12:0:0:32:32:0:16:0:16|t YOUR UPGRADE" .. (gain and ("  " .. gain) or ""))
		else
			if self.glow.anim then self.glow.anim:Stop() end
			self.glow:Hide()
		end
	end
	r:SetScript("OnEnter", function(self)
		if not self.item then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		pcall(GameTooltip.SetHyperlink, GameTooltip, self.item.link)
		if self.tipLines and #self.tipLines > 0 then
			GameTooltip:AddLine(" ")
			for _, l in ipairs(self.tipLines) do GameTooltip:AddLine(l, 0.85, 0.87, 0.9, true) end
		end
		if self.worn and #self.worn > 0 then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine("Worn in this slot now", 1, 0.82, 0.25)
			for _, w in ipairs(self.worn) do
				local d = (self.itemIlvl or 0) - (w.cur or 0)
				GameTooltip:AddDoubleLine(nameText(w.name, w.class), ("%d  %s"):format(w.cur or 0,
					d >= 3 and ("|cff5ce680+%d|r"):format(d) or (d <= -3 and ("|cffff6655%d|r"):format(d) or "|cff9aa1ad=|r")), 1, 1, 1, 1, 1, 1)
			end
		end
		GameTooltip:AddLine("Shift-click to link it in chat.", 0.5, 0.53, 0.58)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	r:SetScript("OnClick", function(self)
		if self.item and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(self.item.link) end
	end)
	return r
end

local function createWindow()
	if win then return end
	win = CreateFrame("Frame", "VaruzForeverLootSummary", UIParent, "BackdropTemplate")
	win:SetSize(W, H)
	win:SetPoint("RIGHT", -120, 40)
	win:SetFrameStrata("HIGH")
	win:SetClampedToScreen(true)
	win:EnableMouse(true)
	win:SetMovable(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	if win.SetBackdrop then
		win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
		win:SetBackdropColor(0.06, 0.07, 0.09, 0.97)
		win:SetBackdropBorderColor(0.2, 0.22, 0.27, 1)
	end
	tinsert(UISpecialFrames, "VaruzForeverLootSummary")
	local band = win:CreateTexture(nil, "BACKGROUND", nil, 1)
	band:SetPoint("TOPLEFT", 1, -1)
	band:SetPoint("TOPRIGHT", -1, -1)
	band:SetHeight(58)
	band:SetColorTexture(0.09, 0.1, 0.13, 1)
	local accent = win:CreateTexture(nil, "ARTWORK")
	accent:SetPoint("TOPLEFT", band, "BOTTOMLEFT")
	accent:SetPoint("TOPRIGHT", band, "BOTTOMRIGHT")
	accent:SetHeight(2)
	accent:SetColorTexture(1, 0.82, 0.2, 0.9)
	win.title = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	win.title:SetPoint("TOPLEFT", 16, -12)
	win.where = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.where:SetPoint("BOTTOMLEFT", win.title, "BOTTOMRIGHT", 10, 1)
	win.where:SetJustifyH("LEFT")
	win.where:SetWordWrap(false)
	win.sub = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.sub:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -5)
	win.sub:SetWidth(W - 230) -- clear of the pager on the right
	win.sub:SetJustifyH("LEFT")
	win.sub:SetWordWrap(false)
	local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)
	win.next = flatButton(win, ">", 26, function() view.index = math.max(1, view.index - 1) LS.Refresh() end)
	win.next:SetPoint("TOPRIGHT", -34, -18)
	win.prev = flatButton(win, "<", 26, function() view.index = math.min(#db().fights, view.index + 1) LS.Refresh() end)
	win.prev:SetPoint("RIGHT", win.next, "LEFT", -4, 0)
	win.pos = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.pos:SetPoint("RIGHT", win.prev, "LEFT", -8, 0)
	-- view buttons: whole run, collapsed
	win.compactBtn = flatButton(win, "Collapse", 66, function()
		settings().compact = not settings().compact
		LS.Refresh()
	end)
	win.compactBtn:SetPoint("TOPRIGHT", -16, -66)
	win.runBtn = flatButton(win, "Whole run", 70, function()
		settings().run = not settings().run
		LS.Refresh()
	end)
	win.runBtn:SetPoint("RIGHT", win.compactBtn, "LEFT", -4, 0)
	-- who got what, one line
	win.who = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	win.who:SetPoint("TOPLEFT", 16, -71)
	win.who:SetWidth(W - 190)
	win.who:SetJustifyH("LEFT")
	win.who:SetWordWrap(false)
	win.scroll = CreateFrame("ScrollFrame", nil, win, "ScrollFrameTemplate")
	win.scroll:SetPoint("TOPLEFT", 12, -96)
	win.scroll:SetPoint("BOTTOMRIGHT", -30, 30)
	win.content = CreateFrame("Frame", nil, win.scroll)
	win.content:SetSize(W - 46, 1)
	win.scroll:SetScrollChild(win.content)
	win.foot = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.foot:SetPoint("BOTTOMLEFT", 16, 10)
	win.foot:SetWidth(W - 32)
	win.foot:SetJustifyH("LEFT")
	win.foot:SetWordWrap(false)
	win.rows = {}
	win.empty = win.content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	win.empty:SetPoint("TOPLEFT", 6, -10)
	win.empty:SetWidth(W - 60)
	win.empty:SetJustifyH("LEFT")
	-- countdowns while rolls are open
	local acc = 0
	win:SetScript("OnUpdate", function(_, el)
		acc = acc + el
		if acc < 0.5 then return end
		acc = 0
		if changed or win.rolling then changed = nil LS.Refresh(true) end
	end)
	win:Hide()
	-- closing the window ends the demo (set after the first Hide, which would fire it)
	win:SetScript("OnHide", function() if LS.demo then LS.demo = nil end end)
end

local function clock(s)
	s = math.max(0, math.floor(s + 0.5))
	return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end

local function rollsLine(item)
	local list = {}
	for _, r in ipairs(item.rolls or {}) do list[#list + 1] = r end
	table.sort(list, function(a, b)
		local oa, ob = (ROLL[a.state] or ROLL[NOROLL]).order, (ROLL[b.state] or ROLL[NOROLL]).order
		if oa ~= ob then return oa < ob end
		return (a.roll or 0) > (b.roll or 0)
	end)
	-- grouped by kind, in the order the game decides them (Need beats Greed...)
	local groups, gorder, pass, wait = {}, {}, {}, {}
	for _, r in ipairs(list) do
		if r.state == PASS then pass[#pass + 1] = nameText(r.name, r.class)
		elseif r.state == NOROLL then wait[#wait + 1] = nameText(r.name, r.class)
		else
			local R = ROLL[r.state] or ROLL[NOROLL]
			if not groups[r.state] then groups[r.state] = {} gorder[#gorder + 1] = r.state end
			local won = r.win or (item.winner == r.name)
			local num = r.roll and tostring(r.roll) or "..."
			groups[r.state][#groups[r.state] + 1] = won and ("%s |cffffd100%s won|r"):format(nameText(r.name, r.class), num)
				or ("%s |cff%s%s|r"):format(nameText(r.name, r.class), R.color, num)
		end
	end
	local parts = {}
	for _, stt in ipairs(gorder) do
		local R = ROLL[stt]
		parts[#parts + 1] = ("%s |cff%s%s:|r %s"):format(rollIcon(stt), R.color, R.label, table.concat(groups[stt], ", "))
	end
	if #wait > 0 then parts[#parts + 1] = "|cff7f8794Waiting:|r " .. table.concat(wait, ", ") end
	if #pass > 0 then parts[#parts + 1] = rollIcon(PASS) .. " |cff7f8794Pass:|r " .. table.concat(pass, ", ") end
	return table.concat(parts, "     "), list
end

local chimeAt = 0
local function paintRow(r, item, y, odd, compact, from)
	r.item = item
	r:Layout(compact)
	r:ClearAllPoints()
	r:SetPoint("TOPLEFT", 0, -y)
	r:SetPoint("RIGHT", win.content, "RIGHT", 0, 0)
	r.bg:SetColorTexture(odd and 0.105 or 0.12, odd and 0.115 or 0.13, odd and 0.14 or 0.16, 1)
	local it = itemInfo(item.link) or {}
	local q = QUALITY[it.quality or 1] or "ffffff"
	local qr, qg, qb = tonumber(q:sub(1, 2), 16) / 255, tonumber(q:sub(3, 4), 16) / 255, tonumber(q:sub(5, 6), 16) / 255
	r.stripe:SetColorTexture(qr, qg, qb, 0.9)
	r.iconBorder:SetColorTexture(qr, qg, qb, 0.8)
	r.icon:SetTexture(it.icon or 134400)
	local ilvl = item.demoIlvl or it.ilvl
	r.ilvl:SetText(ilvl and tostring(ilvl) or "")
	r.name:SetText(it.name and ("|cff%s%s|r"):format(q, it.name) or item.link)
	local info = {}
	if ilvl then info[#info + 1] = "Item level " .. ilvl end
	local track = item.demoTrack or it.track
	if track then info[#info + 1] = track end
	if it.classID == 4 and ARMOR_NAME[it.sub or 0] and not ANY_ARMOR[it.loc or ""] and it.loc ~= "INVTYPE_SHIELD" then info[#info + 1] = ARMOR_NAME[it.sub] end
	if SLOT_LABEL[it.loc or ""] then info[#info + 1] = SLOT_LABEL[it.loc] end
	if item.source == "got" then info[#info + 1] = "personal loot" end
	if item.demoNew or it.newLook then info[#info + 1] = "|cffd38bffNew look|r" end
	if from then info[#info + 1] = "|cff8a8f99" .. from .. "|r" end
	r.info:SetText(table.concat(info, "  ·  "))
	-- status (top right)
	local st, st2 = "", ""
	if item.winner then
		local R = ROLL[item.wstate]
		st = "Won by " .. nameText(item.winner, item.wclass)
		if item.source == "got" then st = "Looted by " .. nameText(item.winner, item.wclass)
		elseif R and item.wstate ~= NOROLL then st2 = ("%s |cff%s%s %s|r"):format(rollIcon(item.wstate), R.color, R.label, item.wroll and tostring(item.wroll) or "") end
	elseif item.passed then
		st = "|cff7f8794Everyone passed|r"
	else
		local left = item.ends and item.ends - GetTime()
		st = "|cffffd24dRolling|r" .. ((left and left > 0) and ("  " .. clock(left)) or "...")
		if left and left > 0 and item.total and item.total > 0 then
			local frac = math.min(1, left / item.total)
			r.timer:SetWidth(math.max(1, (CW - 3) * frac))
			if frac > 0.33 then r.timer:SetColorTexture(1, 0.82, 0.25, 0.95) else r.timer:SetColorTexture(1, 0.38, 0.3, 0.95) end
			r.timer:Show() r.timerBg:Show()
		end
		if item.lead then
			local lr
			for _, x in ipairs(item.rolls or {}) do if x.name == item.lead then lr = x end end
			st2 = "Leading: " .. nameText(item.lead, lr and lr.class) .. (lr and lr.roll and (" " .. lr.roll) or "")
		end
		if item.tied then st2 = st2 .. " |cffff8a5c(tied)|r" end
		win.rolling = true
	end
	if item.winner or item.passed or not (item.ends and item.total) or item.ends <= GetTime() then r.timer:Hide() r.timerBg:Hide() end
	if compact and st2 ~= "" and not item.winner then st = st .. "  " .. st2 end
	r.status:SetText(st)
	r.status2:SetText(st2)
	local line = rollsLine(item)
	r.rolls:SetText(line ~= "" and line or (item.source == "got" and "|cff5f6672No roll: it went straight to them.|r" or ""))
	-- upgrades
	local ups, unknown, worn, itemIlvl = upgradesFor(item)
	r.worn, r.itemIlvl = worn, itemIlvl
	local tip = {}
	local mineUp
	for _, u in ipairs(ups or {}) do if u.me then mineUp = u end end
	-- a fresh upgrade for you: one short chime
	if mineUp and not item.chimed then
		item.chimed = true
		if time() - (item.t or 0) < 120 and GetTime() - chimeAt > 2 and PlaySound and SOUNDKIT then
			chimeAt = GetTime()
			PlaySound(SOUNDKIT.UI_EPICLOOT_TOAST or SOUNDKIT.RAID_WARNING or 8959, "SFX")
		end
	end
	r:SetMine(mineUp and true or false, mineUp and (mineUp.pct and ("+%.1f%% %s"):format(mineUp.pct, ns.GearAdvisor.ShortMode(mineUp.mode)) or ("+%d ilvl"):format(mineUp.delta or 0)))
	if ups == nil then
		r.upg:SetText(it.loading and "|cff7f8794Loading...|r" or "")
	elseif #ups == 0 then
		r.upg:SetText("|cff7f8794Not an upgrade for anyone" .. ((unknown or 0) > 0 and (" checked (" .. unknown .. " not inspected yet)") or "") .. "|r")
	else
		local parts, others = {}, 0
		for _, u in ipairs(ups) do
			local gain = u.pct and ("+%.1f%% %s"):format(u.pct, ns.GearAdvisor.ShortMode(u.mode)) or ("+%d ilvl"):format(u.delta)
			-- yours is on the gold tag already: this line is for the others
			if not u.me then
				others = others + 1
				if others <= 4 then parts[#parts + 1] = ("%s |cff5ce680%s|r"):format(nameText(u.name, u.class), gain) end
			end
			tip[#tip + 1] = ("Upgrade for %s: %s"):format(u.me and "you" or u.name, gain)
		end
		local txt = others > 0 and ("|cff5ce680" .. (mineUp and "Also an upgrade for" or "Upgrade for") .. "|r " .. table.concat(parts, ",  ") .. (others > 4 and (" +" .. (others - 4)) or ""))
			or "|cff7f8794Not an upgrade for anyone else|r"
		-- you got it, it's not for you, but it is for someone: trade it
		if item.winner == myName() then
			local forMe
			for _, u in ipairs(ups) do if u.me then forMe = true end end
			if not forMe then
				txt = ("|cffffd24dYou could trade it to|r %s |cff5ce680+%d ilvl|r"):format(nameText(ups[1].name, ups[1].class), ups[1].delta or 0)
			end
		end
		r.upg:SetText(txt)
	end
	if unknown and unknown > 0 then tip[#tip + 1] = unknown .. " player(s) who could use it haven't been inspected yet." end
	r.tipLines = tip
	r:Show()
	return mineUp ~= nil
end

function LS.IsShown() return win and win:IsShown() end

function LS.Refresh(quiet)
	if not LS.IsShown() then return end
	local fights = db().fights
	view.index = math.max(1, math.min(view.index, math.max(1, #fights)))
	local f = fights[view.index]
	win.prev:SetEnabled(view.index < #fights)
	win.next:SetEnabled(view.index > 1)
	win.pos:SetText((LS.demo and "|cffffcc33DEMO|r   " or "") .. (#fights > 0 and ("%d of %d"):format(view.index, #fights) or ""))
	for _, r in ipairs(win.rows) do r:Hide() end
	win.rolling = nil
	if not f then
		win.title:SetText("Loot")
		win.sub:SetText("")
		win.who:SetText("")
		win.empty:SetText("Nothing yet. When a boss dies (or you open the Mythic+ chest), everything that drops shows here: who got it, every roll, and who it's an upgrade for.")
		win.empty:Show()
		win.foot:SetText("")
		return
	end
	win.empty:Hide()
	local set = settings()
	local compact = set.compact and true or false
	win.compactBtn.text:SetText(compact and "Expand" or "Collapse")
	-- the whole run: this boss and the others in the same place, each within 90 minutes of the next
	local fightsShown, from = { f }, nil
	if set.run and f.zone then
		fightsShown = {}
		local lo, hi = view.index, view.index
		while hi + 1 <= #fights and fights[hi + 1].zone == f.zone and fights[hi].at - fights[hi + 1].at < 5400 do hi = hi + 1 end
		while lo - 1 >= 1 and fights[lo - 1].zone == f.zone and fights[lo - 1].at - fights[lo].at < 5400 do lo = lo - 1 end
		for i = hi, lo, -1 do fightsShown[#fightsShown + 1] = fights[i] end -- oldest first
		from = {}
	end
	win.runBtn.text:SetText(set.run and "|cffffd24dWhole run|r" or "Whole run")
	local items = {}
	for _, x in ipairs(fightsShown) do
		for _, item in ipairs(x.items) do
			items[#items + 1] = item
			if from then from[item] = x.name end
		end
	end
	if from then
		win.title:SetText(f.zone or f.name or "Loot")
		win.where:SetText(("whole run, %d boss%s"):format(#fightsShown, #fightsShown == 1 and "" or "es") .. "  ·  " .. date("%a %H:%M", f.at))
	else
		win.title:SetText(f.name or "Loot")
		win.where:SetText(((f.zone and f.zone ~= f.name) and (f.zone .. "  ·  ") or "") .. date("%a %H:%M", f.at))
	end
	win.where:SetWidth(math.max(40, W - 260 - (win.title:GetStringWidth() or 0)))
	local won, rolling, passed, mine = 0, 0, 0, 0
	local byWho, whoClass, order = {}, {}, {}
	for _, item in ipairs(items) do
		if item.winner then
			won = won + 1
			if not byWho[item.winner] then byWho[item.winner] = 0 order[#order + 1] = item.winner end
			byWho[item.winner] = byWho[item.winner] + 1
			whoClass[item.winner] = item.wclass
			if item.winner == myName() then mine = mine + 1 end
		elseif item.passed then passed = passed + 1
		else rolling = rolling + 1 end
	end
	local sub = { ("%d item%s"):format(#items, #items == 1 and "" or "s") }
	if rolling > 0 then sub[#sub + 1] = ("|cffffd24d%d still rolling|r"):format(rolling) end
	if passed > 0 then sub[#sub + 1] = ("%d everyone passed"):format(passed) end
	sub[#sub + 1] = mine > 0 and ("|cff5ce680you won %d|r"):format(mine) or "you won nothing"
	local who = {}
	for _, nm in ipairs(order) do who[#who + 1] = nameText(nm, whoClass[nm]) .. (byWho[nm] > 1 and (" x" .. byWho[nm]) or "") end
	win.who:SetText(#who > 0 and ("|cff8a8f99Who got loot:|r  " .. table.concat(who, "    ")) or "|cff8a8f99Nobody has won anything yet.|r")
	-- rows: rolling first, then won, then passed
	local list = {}
	for i, item in ipairs(items) do list[#list + 1] = item end
	local pos = {}
	for i, item in ipairs(list) do pos[item] = i end
	local function rank(x) return x.winner and 2 or (x.passed and 3 or 1) end
	table.sort(list, function(a, b) if rank(a) ~= rank(b) then return rank(a) < rank(b) end return pos[a] < pos[b] end)
	local y, ups = 0, 0
	local rowH = compact and ROW_C or ROW_H
	for i, item in ipairs(list) do
		local r = win.rows[i]
		if not r then r = makeRow(win.content) win.rows[i] = r end
		if paintRow(r, item, y, i % 2 == 1, compact, from and from[item]) then ups = ups + 1 end
		y = y + rowH
	end
	-- collapsed: the window shrinks to its rows
	win:SetHeight(compact and math.min(H, 96 + math.max(y, ROW_C) + 34) or H)
	if ups > 0 then table.insert(sub, 2, ("|cffffd140%d upgrade%s for you|r"):format(ups, ups == 1 and "" or "s")) end
	win.sub:SetText(table.concat(sub, "   ·   "))
	win.content:SetHeight(math.max(1, y))
	if not quiet then win.scroll:SetVerticalScroll(0) end
	win.foot:SetText("Hover an item: its tooltip and what everyone wears in that slot.  Shift-click links it in chat.")
end

function LS.Show(f)
	createWindow()
	view.index = 1
	if f then for i, x in ipairs(db().fights) do if x == f then view.index = i end end end
	win:Show()
	LS.Refresh()
end

function LS.Toggle()
	if LS.IsShown() and not LS.demo then win:Hide() else LS.demo = nil LS.Show() end
end

---------------------------------------------------------------------------
-- Demo: /varuz loot demo (nothing saved)
---------------------------------------------------------------------------
function LS.Demo()
	local GA = ns.GearAdvisor
	local ids = {}
	local src = GA and GA.LootData and GA.LootData[1311] and GA.LootData[1311].items or {}
	for i = 1, math.min(6, #src) do ids[i] = src[i] end
	if #ids < 6 then ids = { 19019, 17182, 18832, 19137, 18814, 17076 } end
	local me, myClass = myName(), select(2, UnitClass("player"))
	LS.demo = { fights = {}, gear = {}, rel = {
		Ironhide = { class = "WARRIOR", d = 2 }, Lumina = { class = "PRIEST", d = -9 },
		Frostbyte = { class = "MAGE", d = -13 }, Shivv = { class = "ROGUE", d = -6 },
	} }
	local function link(id)
		local l = select(2, C_Item.GetItemInfo(id))
		if not l and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		return l or ("item:" .. id)
	end
	local f = { id = "demo", name = "Nalorakk", zone = "Den of Nalorakk", at = time(), items = {}, opened = true }
	LS.demo.fights[1] = f
	local function R(nm, class, state, roll, win) return { name = nm, class = class, state = state, roll = roll, win = win } end
	f.items = {
		{ key = "d1", link = link(ids[1]), source = "roll", demoMine = 1.1, demoIlvl = 285, demoTrack = "|cffc77dffHero 2/6|r", t = time(), winner = "Frostbyte", wclass = "MAGE", wstate = NEED, wroll = 87,
			rolls = { R("Frostbyte", "MAGE", NEED, 87, true), R("Shivv", "ROGUE", NEED, 41), R(me, myClass, GREED, 66), R("Ironhide", "WARRIOR", XMOG, 12), R("Lumina", "PRIEST", PASS) } },
		{ key = "d2", link = link(ids[2]), source = "roll", demoIlvl = 282, demoTrack = "|cff0070ddChampion 4/6|r", winner = me, wclass = myClass, wstate = GREED, wroll = 93,
			rolls = { R(me, myClass, GREED, 93, true), R("Ironhide", "WARRIOR", GREED, 70), R("Shivv", "ROGUE", XMOG, 51), R("Frostbyte", "MAGE", PASS), R("Lumina", "PRIEST", PASS) } },
		{ key = "d3", link = link(ids[3]), source = "roll", demoMine = 2.4, demoIlvl = 289, demoTrack = "|cffc77dffHero 3/6|r", demoNew = true, t = time(), lead = "Shivv", ends = GetTime() + 45, total = 60,
			rolls = { R("Shivv", "ROGUE", NEED, 55), R(me, myClass, OFF, 72), R("Lumina", "PRIEST", GREED, 98), R("Ironhide", "WARRIOR", NOROLL), R("Frostbyte", "MAGE", NOROLL) } },
		{ key = "d4", link = link(ids[4]), source = "roll", passed = true, demoIlvl = 279, demoTrack = "|cff1eff00Veteran 6/8|r",
			rolls = { R(me, myClass, PASS), R("Ironhide", "WARRIOR", PASS), R("Lumina", "PRIEST", PASS), R("Frostbyte", "MAGE", PASS), R("Shivv", "ROGUE", PASS) } },
		{ key = "d5", link = link(ids[5]), source = "roll", demoIlvl = 285, demoTrack = "|cffc77dffHero 2/6|r", demoNew = true, winner = "Ironhide", wclass = "WARRIOR", wstate = OFF, wroll = 18,
			rolls = { R("Ironhide", "WARRIOR", OFF, 18, true), R("Lumina", "PRIEST", GREED, 99), R(me, myClass, PASS), R("Frostbyte", "MAGE", PASS), R("Shivv", "ROGUE", PASS) } },
		{ key = "d6", link = link(ids[6]), source = "got", winner = "Lumina", wclass = "PRIEST", demoIlvl = 282, demoTrack = "|cff0070ddChampion 4/6|r" },
	}
	createWindow()
	view.index = 1
	win:Show()
	LS.Refresh()
	-- the rolling item finishes after its countdown
	C_Timer.After(45, function()
		if not LS.demo then return end
		local it = f.items[3]
		it.winner, it.wclass, it.wstate, it.wroll, it.ends, it.lead = "Shivv", "ROGUE", NEED, 55, nil, nil
		it.rolls[1].win = true
		it.rolls[4] = R("Ironhide", "WARRIOR", PASS)
		it.rolls[5] = R("Frostbyte", "MAGE", GREED, 23)
		changed = true
	end)
	print(P .. "loot summary with made-up drops (nothing saved). The rolling item finishes in 45 seconds. Close the window to end the demo.")
end

function LS.Command(arg)
	if arg == "demo" then LS.Demo() else LS.Toggle() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function toPattern(fmt)
	if type(fmt) ~= "string" then return nil end
	local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
	p = p:gsub("%%s", "(.+)"):gsub("%%d", "%%d+")
	return "^" .. p .. "$"
end
local OTHERS, MINE = {}, {}
for _, k in ipairs({ "LOOT_ITEM_MULTIPLE", "LOOT_ITEM", "LOOT_ITEM_PUSHED_MULTIPLE", "LOOT_ITEM_PUSHED",
	"LOOT_ITEM_BONUS_ROLL_MULTIPLE", "LOOT_ITEM_BONUS_ROLL" }) do
	local p = toPattern(rawget(_G, k))
	if p then OTHERS[#OTHERS + 1] = p end
end
for _, k in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF",
	"LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE", "LOOT_ITEM_BONUS_ROLL_SELF" }) do
	local p = toPattern(rawget(_G, k))
	if p then MINE[#MINE + 1] = p end
end

local function inGroupInstance()
	local inside, kind = IsInInstance()
	inside, kind = plain(inside), plain(kind)
	return inside and (kind == "party" or kind == "raid") and IsInGroup()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5, a6, ...)
	if event == "PLAYER_LOGIN" then
		local d = db()
		for nm, g in pairs(d.gear) do if time() - (g.at or 0) > GEAR_DAYS * 86400 then d.gear[nm] = nil end end
		for _, e in ipairs({ "LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER", "ENCOUNTER_LOOT_RECEIVED",
			"CHAT_MSG_LOOT", "ENCOUNTER_END", "CHALLENGE_MODE_COMPLETED", "GET_ITEM_INFO_RECEIVED" }) do
			pcall(ev.RegisterEvent, ev, e)
		end
		return
	end
	if event == "GET_ITEM_INFO_RECEIVED" then
		if LS.IsShown() then changed = true end
		return
	end
	if not on() then return end
	if event == "ENCOUNTER_END" then
		if plain(a5) == 1 then last = { id = plain(a1), name = plain(a2), at = GetTime() } end
		LS.ReadGear("player")
	elseif event == "CHALLENGE_MODE_COMPLETED" then
		local info = C_ChallengeMode.GetChallengeCompletionInfo and safe(C_ChallengeMode.GetChallengeCompletionInfo)
		local mapID = type(info) == "table" and plain(info.mapChallengeModeID)
		local mapName = mapID and C_ChallengeMode.GetMapUIInfo and plain(safe(C_ChallengeMode.GetMapUIInfo, mapID))
		local level = type(info) == "table" and plain(info.level)
		last = { id = "key:" .. tostring(mapID or 0), name = (mapName or "Mythic+") .. (level and (" +" .. level) or "") .. " chest", at = GetTime() }
	elseif event == "LOOT_HISTORY_UPDATE_DROP" then
		local enc, listID = plain(a1), plain(a2)
		if not (enc and listID and C_LootHistory and C_LootHistory.GetSortedInfoForDrop) then return end
		LS.demo = nil
		fromDrop(enc, safe(C_LootHistory.GetSortedInfoForDrop, enc, listID))
		if ns.FightReport and ns.FightReport.QueueInspects then pcall(ns.FightReport.QueueInspects) end
	elseif event == "LOOT_HISTORY_UPDATE_ENCOUNTER" then
		local enc = plain(a1)
		if enc then LS.demo = nil readEncounter(enc) end
	elseif event == "ENCOUNTER_LOOT_RECEIVED" then
		if not inGroupInstance() then return end
		LS.demo = nil
		fromLooted(plain(a5), plain(a3), plain(a6), plain(a1))
	elseif event == "CHAT_MSG_LOOT" then
		if not inGroupInstance() then return end
		local msg = plain(a1)
		if type(msg) ~= "string" then return end
		for _, p in ipairs(MINE) do
			local link = msg:match(p)
			if link and link:find("|Hitem:", 1, true) then LS.demo = nil fromLooted(myName(), link, select(2, UnitClass("player"))) return end
		end
		for _, p in ipairs(OTHERS) do
			local who, link = msg:match(p)
			if who and link and link:find("|Hitem:", 1, true) then
				local guid = plain(select(6, ...)) -- 12th argument
				local class = guid and plain(select(2, safe(GetPlayerInfoByGUID, guid)))
				LS.demo = nil
				fromLooted(who, link, class)
				return
			end
		end
	end
end)
