-- Varuz_Forever GearAdvisor (retail): scores gear for your spec in estimated
-- DPS and finds the best set from what you wear and carry. See PLAN.md.
--   * Stats: the profile's weights. Secondary ratings go through the game's
--     own diminishing returns (GetCombatRatingBonusForCombatRatingValue), on
--     the set's whole total, so stacking one stat is valued as the game does.
--   * Tier 2/4-piece, embellishment cap (2), sockets, unique-equipped.
--   * Use / Equip effects read from the tooltip, plus the profile's notes on
--     named items. An effect it can't read is flagged, never sold.
--   * Best set: hill-climb over every slot from what you wear, then tier
--     pair swaps, then climb again.
--   * Two best sets, single target and AoE (Mythic+ / cleave bosses), each
--     with its own weights, tier values and effect values.
--   * Keep / Sell: see ns.GearAdvisor.Verdict. Kept if either set wants it.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("GearAdvisor Core") -- timed under /varuz perf deep
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if v == nil or isSecret(v) then return nil end return v end

local GA = {}
ns.GearAdvisor = GA

-- The mode being scored while solving ("st" / "aoe"); nil: the one on view.
local scoring

local function db()
	VaruzForeverDB = VaruzForeverDB or {}
	VaruzForeverDB.gear = VaruzForeverDB.gear or {}
	return VaruzForeverDB.gear
end

---------------------------------------------------------------------------
-- Profile
---------------------------------------------------------------------------
function GA.Profile()
	local spec = GetSpecialization and GetSpecialization()
	local id = spec and GetSpecializationInfo and select(1, GetSpecializationInfo(spec))
	local p = id and ns.GearAdvisorProfiles and ns.GearAdvisorProfiles[id]
	if not p then return nil end
	-- the two sets' names: "single-target"/"AoE", or the profile's (a healer: raid / Mythic+)
	local mn = GA.MODE_NAME
	if mn then
		mn.st = p.modeNames and p.modeNames.st or "single-target"
		mn.aoe = p.modeNames and p.modeNames.aoe or "AoE"
	end
	return p, id
end

-- The profile's main stat. Internally every item's main stat sits in `agi`
-- and its weight in `w.agility`, whatever the stat is called.
local PRIMARY_KEY = { agility = "AGILITY", intellect = "INTELLECT", strength = "STRENGTH" }
local function primaryOf(p) return (p and p.primary) or "agility" end
function GA.PrimaryName()
	local w = primaryOf(GA.Profile())
	return w:sub(1, 1):upper() .. w:sub(2)
end
-- short set tag for tooltips: "ST"/"AoE", or a healer's "Raid"/"M+"
function GA.ShortMode(mode)
	local p = GA.Profile()
	if p and p.healer then return mode == "aoe" and "M+" or "Raid" end
	return mode == "aoe" and "AoE" or "ST"
end
-- "DPS" or "HPS": what the percentages are of
function GA.Throughput()
	local p = GA.Profile()
	return p and p.healer and "HPS" or "DPS"
end

-- /varuz gear weight overrides, per spec (DPS and HPS weights differ in
-- scale). The old account-wide table was Beast Mastery's: it moves there.
function GA.WeightOverrides(id, create)
	local d = db()
	local w = d.weights
	if type(w) == "table" and (w.agility or w.mastery or w.crit or w.haste or w.vers or w.wdps) then
		w = { [253] = w }
		d.weights = w
	end
	if not id then return nil end
	if create then
		d.weights = d.weights or {}
		d.weights[id] = d.weights[id] or {}
	end
	return d.weights and d.weights[id]
end

-- Weights in use: the profile's (single target or AoE), with any /varuz gear weight overrides.
-- (cached per mode: scoreSet asks thousands of times a solve; cleared by GA.Invalidate)
local weightCache = {}
function GA.Weights(mode)
	mode = mode or scoring or (db().mode == "aoe" and "aoe" or "st")
	if weightCache[mode] then return weightCache[mode] end
	local p, id = GA.Profile()
	if not p then return nil end
	local base = (mode == "aoe" and p.aoeWeights) or p.weights
	local over = GA.WeightOverrides(id) or {}
	local w = {}
	for k, v in pairs(base) do w[k] = over[k] or v end
	local prim = primaryOf(p)
	if prim ~= "agility" then w.agility = over[prim] or over.agility or base[prim] or base.agility or 0 end
	w.wdps = w.wdps or 0
	w.ohdps = w.ohdps or 0 -- (a weapon in the off hand)
	weightCache[mode] = w
	return w
end

---------------------------------------------------------------------------
-- Slots
---------------------------------------------------------------------------
local SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17 }
local SLOT_NAME = {
	[1] = "Head", [2] = "Neck", [3] = "Shoulders", [15] = "Back", [5] = "Chest", [9] = "Wrist",
	[10] = "Hands", [6] = "Waist", [7] = "Legs", [8] = "Feet", [11] = "Ring", [12] = "Ring",
	[13] = "Trinket", [14] = "Trinket", [16] = "Weapon", [17] = "Off hand",
}
-- a weapon in slot 16 that leaves no room for an off-hand
local TWO_HAND = { INVTYPE_2HWEAPON = true, INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true }
-- (a wand shares the guns' slot name, but sits in one hand)
-- (nor does a two-hander fill both hands with Titan's Grip: p.titanGrip)
local function twoHand(it) return TWO_HAND[it.equipLoc] and not it.wand and not it.grip or false end
GA.SLOT_NAME = SLOT_NAME
local LOC_SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CLOAK = { 15 },
	INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
	INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
	INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
	INVTYPE_RANGED = { 16 }, INVTYPE_RANGEDRIGHT = { 16 }, INVTYPE_2HWEAPON = { 16 },
	INVTYPE_WEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
	INVTYPE_HOLDABLE = { 17 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 },
}
-- a spec that holds a weapon in each hand (p.dualWield): one-handers go in either
local EITHER_HAND = { 16, 17 }
local function fits(it, slot)
	for _, s in ipairs(it.slots) do if s == slot then return true end end
	return false
end
local ARMOR_SLOT = { [1] = true, [3] = true, [5] = true, [9] = true, [10] = true, [6] = true, [7] = true, [8] = true }
local TIER_SLOT = { [1] = true, [3] = true, [5] = true, [10] = true, [7] = true }
local RANK = { Explorer = 1, Adventurer = 2, Veteran = 3, Champion = 4, Hero = 5, Myth = 6 }

---------------------------------------------------------------------------
-- Reading an item (cached by link: a link names one exact item)
---------------------------------------------------------------------------
local CR = {
	crit = CR_CRIT_MELEE or 9, haste = CR_HASTE_MELEE or 18,
	mastery = CR_MASTERY or 26, vers = CR_VERSATILITY_DAMAGE_DONE or 29,
}
local SECONDARY = { "crit", "haste", "mastery", "vers" }
-- the words read off effect and enchant text; the last is the profile's main stat
local STAT_WORDS = {}
local function statWords(p)
	local prim = primaryOf(p)
	local t = STAT_WORDS[prim]
	if not t then
		t = { { "critical strike", "crit" }, { "haste", "haste" }, { "mastery", "mastery" },
			{ "versatility", "vers" }, { prim, "agility" } }
		STAT_WORDS[prim] = t
	end
	return t
end
local TRACK = (ITEM_UPGRADE_TOOLTIP_FORMAT_STRING or "Upgrade Level: %s %d/%d")
	:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.-)"):gsub("%%d", "%%d+")
local UNIQUE = ITEM_UNIQUE_EQUIPPABLE or "Unique-Equipped"
-- Effect lines that don't change damage: never "unscored".
local HARMLESS = { "damage taken", "stamina", "leech", "avoidance", "movement speed", "your speed", "create a soulbound",
	"health", "absorb", "heal" }
-- for a healer, healing and shields are the point: only these are harmless
local HARMLESS_HEALER = { "damage taken", "stamina", "leech", "avoidance", "movement speed", "your speed", "create a soulbound" }
local function harmless(lower, p)
	for _, h in ipairs(p and p.healer and HARMLESS_HEALER or HARMLESS) do
		if lower:find(h, 1, true) then return true end
	end
	return false
end

-- Tooltips write some numbers as sums: "(1 * 1360484)", "(111803 * 25 / 100 * 1)".
local function flatten(text)
	text = text:gsub("(%d),(%d)", "%1%2")
	return (text:gsub("%(([%d%s%*/%.]+)%)", function(expr)
		local v, op = nil, "*"
		for tok in expr:gmatch("%S+") do
			if tok == "*" or tok == "/" then op = tok
			else
				local n = tonumber(tok)
				if n then
					if not v then v = n elseif op == "*" then v = v * n elseif n ~= 0 then v = v / n end
				end
			end
		end
		return v and tostring(math.floor(v + 0.5)) or expr
	end))
end

-- "(1 Min, 30 Sec Cooldown)" / "(2 Min Cooldown)" / "(90 Sec Cooldown)" -> seconds
local function cooldownOf(text)
	local m = tonumber(text:match("(%d+) Min"))
	local s = tonumber(text:match("(%d+) Sec Cooldown")) or tonumber(text:match(", (%d+) Sec"))
	if not m and not s then return nil end
	return (m or 0) * 60 + (s or 0)
end

-- One Use: / Equip: line -> an effect, or nil if it can't be read.
--   { kind = "stat", stat = "mastery"|"avg"|"highest"|"agility", amount, uptime, others = -N }
--   { kind = "dps", dps = N, aoe = bool }
-- Haste as a fraction (hasted proc rates scale with it).
local function hasteFrac()
	local h = plain(safe(GetHaste))
	return type(h) == "number" and h / 100 or 0
end

-- rate: { ppm = N, hasted = bool } from the profile (item ID or embellishment),
-- else p.defaultPpm. Uptime of a proc buff of D sec at ppm procs a minute:
-- 1 - e^(-ppm*D/60) when a new proc refreshes it; ppm*D/60 copies at once
-- when they overlap (capped at "up to N").
local function parseEffect(raw, p, rate)
	local text = flatten(raw)
	local lower = text:lower()
	local isUse = lower:find("^use:") ~= nil
	local dur = tonumber(lower:match("for (%d+) sec"))
	local cd = isUse and cooldownOf(text) or nil
	local function uptimeOf(isVenom)
		if isUse then
			if not (cd and dur) then return nil end
			return math.min(1, dur / cd) * (p.syncCooldowns[cd] and p.syncBonus or 1)
		end
		if isVenom then return p.venomUptime end
		if lower:find("chance") or lower:find("sometimes") then
			local ppm = rate and rate.ppm or p.defaultPpm
			if ppm and dur then
				if rate and rate.hasted then ppm = ppm * (1 + hasteFrac()) end
				local n = ppm * dur / 60
				if lower:find("overlap") then
					local cap = tonumber(lower:match("up to (%d+) times")) or tonumber(lower:match("up to (%d+) stacks"))
					return cap and math.min(n, cap) or n
				end
				return 1 - math.exp(-n)
			end
			-- no duration in the text: the old flat guess
			return p.procUptime * (lower:find("overlap") and 2 or 1)
		end
		return 1 -- a flat Equip stat
	end
	-- Venomcursed: "+X to one stat but reduce your other secondary stats by Y"
	local others = tonumber(lower:match("reduce your other secondary stats by (%d+)"))
	local amount, stat
	for _, sw in ipairs(statWords(p)) do
		local a = lower:match(sw[1] .. " by (%d+)") or lower:match("(%d+) " .. sw[1])
			or lower:match("(%d+) strength or " .. sw[1])
		if a then amount, stat = tonumber(a), sw[2] break end
	end
	if not stat then
		local a = lower:match("highest secondary stat by (%d+)") or lower:match("(%d+) of your highest secondary")
		if a then amount, stat = tonumber(a), "highest" end
	end
	if not stat then
		local a = lower:match("random secondary stat by (%d+)") or lower:match("(%d+) of a random secondary")
			or lower:match("grant (%d+) secondary stats")
		if a then amount, stat = tonumber(a), "avg" end
	end
	if amount and stat then
		local up = uptimeOf(others ~= nil)
		if not up then return nil end
		return { kind = "stat", stat = stat, amount = amount, uptime = up, others = others and -others or nil }
	end
	-- a healer: healing and shields count in full ("heal ... for X", "absorbs X damage")
	if p.healer then
		local heal = tonumber(lower:match("heal[%a]*[^%.]- for (%d+)") or lower:match("restor[%a]* (%d+) health")
			or lower:match("absorb[%a]* (%d+)") or lower:match("absorb[%a]* up to (%d+)") or lower:match("(%d+) healing"))
		if heal then
			local times = lower:find("three times") and 3 or lower:find("twice") and 2 or lower:find("two times") and 2
				or tonumber(lower:match("(%d+) absorb shields")) or tonumber(lower:match("(%d+) shields")) or 1
			heal = heal * times
			local aoe = lower:find("allies") or lower:find("party members") or lower:find("group members") or lower:find("split between")
			if isUse then
				if not cd then return nil end
				return { kind = "dps", dps = heal / cd * (p.syncCooldowns[cd] and p.syncBonus or 1), aoe = aoe }
			end
			local ppm = rate and rate.ppm or p.procsPerMinute
			if rate and rate.hasted then ppm = ppm * (1 + hasteFrac()) end
			return { kind = "dps", dps = heal * ppm / 60, aoe = aoe }
		end
	end
	local dmg = tonumber(lower:match("deal[s]? (%d+)") or lower:match("(%d+) %a+ damage"))
	-- a healer's damage counts for little (p.damageWorth of its value)
	if dmg and p.healer then dmg = dmg * (p.damageWorth or 0) end
	if dmg then
		-- "bombard your target three times, each time dealing X"
		local times = lower:find("three times") and 3 or lower:find("twice") and 2 or lower:find("two times") and 2 or 1
		dmg = dmg * times
		local aoe = lower:find("all nearby enemies") or lower:find("nearby enemies") or lower:find("split between")
		if isUse then
			if not cd then return nil end
			return { kind = "dps", dps = dmg / cd * (p.syncCooldowns[cd] and p.syncBonus or 1), aoe = aoe }
		end
		local ppm = rate and rate.ppm or p.procsPerMinute
		if rate and rate.hasted then ppm = ppm * (1 + hasteFrac()) end
		return { kind = "dps", dps = dmg * ppm / 60, aoe = aoe }
	end
	return nil
end

-- The first number in an effect line (for scaling a known item to its item level).
local function firstNumber(raw)
	local n = flatten(raw):match("(%d%d+)")
	return tonumber(n)
end

-- "+16 Critical Strike & +7 Mastery", "+32 Primary Stat", "Mastery by 29",
-- "critical strike effectiveness by 2%" -> ratings, Agility, crit effectiveness
local function statsIn(text)
	local low = text:lower():gsub("(%d),(%d)", "%1%2")
	local r, agi, ce = {}, 0, 0
	ce = tonumber(low:match("critical strike effectiveness by ([%d%.]+)")) or 0
	local rest = low:gsub("critical strike effectiveness[^%.]*", "")
	for _, sw in ipairs(statWords(GA.Profile())) do
		local n = tonumber(rest:match("(%d+) " .. sw[1]) or rest:match(sw[1] .. " by (%d+)"))
		if n then if sw[2] == "agility" then agi = agi + n else r[sw[2]] = (r[sw[2]] or 0) + n end end
	end
	-- "+41 Agility/Strength & +115 Stamina" (leg armor kits): either of the two is yours
	for n, one, two in rest:gmatch("(%d+) (%a+)/(%a+)") do
		local mine = primaryOf(GA.Profile())
		if two == mine then agi = agi + tonumber(n) end -- (the first word is read above)
	end
	local prim = tonumber(rest:match("(%d+) primary stat") or rest:match("primary stat by (%d+)") or rest:match("agility or strength by (%d+)"))
	if prim and agi == 0 then agi = prim end
	return r, agi, ce
end

-- What an item adds only beside one of certain others (a set bonus, an embellishment
-- that boosts another): with = { items = { itemID, ... }, share, aoeShare }
local function pairWith(d, p, scale)
	local w = { flat = d.share * p.baseDps * scale, flatAoe = (d.aoeShare or d.share) * p.baseDps * scale }
	for _, id in ipairs(d.items) do w[id] = true end
	return w
end
GA.PairWith = pairWith
local function pairBonus(set, aoe)
	local v = 0
	for _, it in pairs(set) do
		if it.with then
			for _, o in pairs(set) do
				if o.id and it.with[o.id] then v = v + (aoe and it.with.flatAoe or it.with.flat) break end
			end
		end
	end
	return v
end

local items = {} -- link -> info

-- Reading an item off its tooltip lines instead of its link. The Great Vault
-- builds its Mythic+ rewards' links on the Mythic Keystone item, so the link,
-- its item ID and its stats all describe a keystone; the tooltip is the piece.
local function slotByLabel()
	local byName = {}
	for key in pairs(LOC_SLOTS) do
		local label = _G[key]
		if type(label) == "string" and not byName[label] then byName[label] = key end
	end
	return byName
end
local function tipText(line)
	local t = line and line.leftText
	if type(t) == "string" and not isSecret(t) then return t end
end
local function tipItem(tip)
	local lines = type(tip) == "table" and tip.lines or {}
	local name = tipText(lines[1])
	local lvlPat = (type(ITEM_LEVEL) == "string" and ITEM_LEVEL or "Item Level %d"):gsub("%%d", "(%%d+)")
	local byName = slotByLabel()
	local ilvl, equipLoc
	for _, line in ipairs(lines) do
		local t = tipText(line)
		if t then
			if not ilvl then ilvl = tonumber(t:match(lvlPat)) end
			if not equipLoc and byName[t] then equipLoc = byName[t] end
		end
	end
	return name, ilvl, equipLoc
end
local TIP_STATS = { "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_CRIT_RATING_SHORT",
	"ITEM_MOD_HASTE_RATING_SHORT", "ITEM_MOD_MASTERY_RATING_SHORT", "ITEM_MOD_VERSATILITY" }
local function tipStats(tip)
	local byLabel = {}
	for _, key in ipairs(TIP_STATS) do
		local label = _G[key]
		if type(label) == "string" then byLabel[label] = key end
	end
	local stats = {}
	for _, line in ipairs(type(tip) == "table" and tip.lines or {}) do
		local t = tipText(line)
		if t then
			local n, label = t:match("^%+([%d,%.]+) (.+)$")
			local key = label and byLabel[label]
			if key then stats[key] = (stats[key] or 0) + (tonumber((n:gsub("[,%.]", ""))) or 0) end
			local dps = t:match("%(([%d,%.]+) damage per second%)")
			if dps then stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT = tonumber((dps:gsub(",", ""))) end
		end
	end
	return stats
end

-- How much each thing grows per item level, measured on real items from 295 to 341
-- (24 Dec 2026). One rate for everything made a copy still to be upgraded look better
-- than the same item already there.
local RATE = { main = 1.0094, second = 1.0043, jewelry = 1.0063, damage = 1.0145, mixed = 1.012 }
GA.RATE = RATE
-- an effect grows by what it gives: a main stat, a secondary stat or damage
local function effectRate(lines, p)
	local prim, damage = primaryOf(p), false
	for _, text in ipairs(lines) do
		local lower = text:lower():gsub(",", "")
		if lower:find("%d+ " .. prim) or lower:find(prim .. " by %d+") or lower:find("agility by %d+") or lower:find("%d+ strength or agility") or lower:find("primary stat by %d+") then return RATE.main end
		for _, s in ipairs({ "critical strike", "haste", "mastery", "versatility", "secondary stat" }) do
			if lower:find(s .. "s? by %d+") or lower:find("%d+ " .. s) then return RATE.second end
		end
		if lower:find("%d[%d%s%*%.%)]* %a* ?damage") then damage = true end
	end
	return damage and RATE.damage or RATE.mixed
end

-- An item's tooltip can come back half loaded: only a red "Retrieving item
-- information" line, or everything but the enchant. Kept as it was, that made a
-- worn piece "not for this spec" and asked for the enchant it already had. So
-- it's "not loaded yet" for up to HALF_WAIT seconds, and looked at again.
local HALF_WAIT, HALF_KEEP = 10, 60
local halfSince = {} -- link -> when it was first seen half loaded
local function halfLoaded(link, data)
	local lines = type(data) == "table" and type(data.lines) == "table" and data.lines or {}
	local enchanted = (tonumber(link:match("item:%d+:(%d+)")) or 0) > 0
	local LT = Enum and Enum.TooltipDataLineType or {}
	local half = #lines == 0
	for _, line in ipairs(lines) do
		local t = line.leftText
		if type(t) == "string" and not isSecret(t) then
			if RETRIEVING_ITEM_INFO and t:find(RETRIEVING_ITEM_INFO, 1, true) then half = true end
			if t:find("^Enchanted:") or (LT.ItemEnchantmentPermanent and line.type == LT.ItemEnchantmentPermanent) then enchanted = false end
		end
	end
	return half or enchanted
end

local function readItem(link, tip)
	if type(link) ~= "string" or isSecret(link) then return nil end
	local tipName, tipIlvl, tipLoc
	if tip then tipName, tipIlvl, tipLoc = tipItem(tip) end
	local key = tip and ("tip|" .. tostring(tipName) .. "|" .. tostring(tipIlvl) .. "|" .. link) or link
	local it = items[key]
	if it and it.rereadAt and GetTime() > it.rereadAt then it, items[key], halfSince[link] = nil, nil, nil end
	if it ~= nil then return it or nil end
	local p = GA.Profile()
	if not p then return nil end
	local name, ilvl, reqLevel, equipLoc, classID, subclassID, setID, rarity, _
	if tip then
		name, ilvl, equipLoc = tipName, tipIlvl, tipLoc
	else
		name, _, rarity, ilvl, reqLevel, _, _, _, equipLoc, _, _, classID, subclassID, _, _, setID = safe(C_Item.GetItemInfo or GetItemInfo, link)
	end
	GA.readFail = GA.readFail or {}
	if type(name) ~= "string" or isSecret(name) then GA.readFail[link] = "no item info yet" return nil end -- not loaded yet: try later
	-- Some links (the Great Vault's) come back without the slot, or as
	-- INVTYPE_NON_EQUIP_IGNORE. Ask by the link, then by the plain item ID, then
	-- read the slot line off the tooltip ("Back").
	if not LOC_SLOTS[equipLoc or ""] and not tip then
		local instant = C_Item.GetItemInfoInstant or GetItemInfoInstant
		local id = tonumber(link:match("item:(%d+)"))
		for _, what in ipairs({ link, id }) do
			local _, _, _, eq = safe(instant, what)
			if type(eq) == "string" and not isSecret(eq) and LOC_SLOTS[eq] then equipLoc = eq break end
		end
	end
	if not LOC_SLOTS[equipLoc or ""] and not tip and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
		local byName = slotByLabel()
		local data = safe(C_TooltipInfo.GetHyperlink, link)
		for _, line in ipairs(type(data) == "table" and data.lines or {}) do
			local t = line.leftText
			if type(t) == "string" and not isSecret(t) and byName[t] then equipLoc = byName[t] break end
		end
	end
	local slots = LOC_SLOTS[equipLoc or ""]
	if not slots then
		if tip then
			local n = type(tip.lines) == "table" and #tip.lines or 0
			GA.readFail[link] = ("tooltip '%s', %d lines, no slot"):format(tostring(name), n)
		else
			GA.readFail[link] = ("not gear: item %s, %s"):format(tostring(link:match("item:(%d+)")), tostring(equipLoc):gsub("^INVTYPE_", ""))
		end
		-- only remember it for real: an item with no slot at all, not a half-loaded one
		if equipLoc and equipLoc ~= "" then items[key] = false end
		return nil
	end
	local grip = p.titanGrip and equipLoc == "INVTYPE_2HWEAPON" or nil
	if grip or (p.dualWield and equipLoc == "INVTYPE_WEAPON") then slots = EITHER_HAND end
	if not tip then ilvl = plain(safe(C_Item.GetDetailedItemLevelInfo or GetDetailedItemLevelInfo, link)) or ilvl end
	local itemID = (not tip) and tonumber(link:match("item:(%d+)")) or nil
	local data = tip or (C_TooltipInfo and C_TooltipInfo.GetHyperlink and safe(C_TooltipInfo.GetHyperlink, link))
	local rereadAt
	if not tip and C_TooltipInfo and halfLoaded(link, data) then
		halfSince[link] = halfSince[link] or GetTime()
		if GetTime() - halfSince[link] < HALF_WAIT then
			GA.readFail[link] = "tooltip still loading"
			if itemID and C_Item.RequestLoadItemDataByID then safe(C_Item.RequestLoadItemDataByID, itemID) end
			if GA.LookAgain then GA.LookAgain() end
			return nil
		end
		rereadAt = GetTime() + HALF_KEEP -- (take what there is for now)
	elseif not tip then halfSince[link] = nil end
	it = { link = link, id = itemID, name = name, ilvl = ilvl or 0, slots = slots, equipLoc = equipLoc, setID = plain(setID),
		agi = 0, wdps = 0, sockets = 0, r = { crit = 0, haste = 0, mastery = 0, vers = 0 },
		procs = {}, flat = 0, flatAoe = 0, notes = {}, setProcs = {} }
	-- (a tooltip doesn't give the kind; for a class with wands it can only be one)
	it.grip = grip
	it.rereadAt = rereadAt
	it.wand = equipLoc == "INVTYPE_RANGEDRIGHT" and (subclassID == 19 or (not subclassID and p.weaponSub and p.weaponSub[19])) or nil
	-- usable by this spec?
	local usable = true
	if (slots[1] == 16 or slots[1] == 17) and not p.weapons[equipLoc] then usable = false end
	-- weapon kinds the class can hold (a priest: staves, maces, daggers)
	if p.weaponSub and classID == 2 and not p.weaponSub[subclassID] then usable = false end
	if ARMOR_SLOT[slots[1]] and classID == 4 and subclassID ~= p.armor and subclassID ~= 0 and equipLoc ~= "INVTYPE_CLOAK" then
		usable = false
	end
	if type(reqLevel) == "number" and reqLevel > (UnitLevel("player") or 0) then usable = false end
	-- stats
	local stats = tip and tipStats(tip) or safe(C_Item.GetItemStats or GetItemStats, link)
	local hasPrimary, otherPrimary = false, false
	local PKEY = PRIMARY_KEY[primaryOf(p)] or "AGILITY"
	for k, v in pairs(type(stats) == "table" and stats or {}) do
		if type(v) == "number" then
			if k:find(PKEY) then it.agi = it.agi + v hasPrimary = true
			elseif k:find("STRENGTH") or k:find("INTELLECT") or k:find("AGILITY") then otherPrimary = true
			elseif k == "ITEM_MOD_CRIT_RATING_SHORT" then it.r.crit = it.r.crit + v
			elseif k == "ITEM_MOD_HASTE_RATING_SHORT" then it.r.haste = it.r.haste + v
			elseif k == "ITEM_MOD_MASTERY_RATING_SHORT" then it.r.mastery = it.r.mastery + v
			elseif k == "ITEM_MOD_VERSATILITY" then it.r.vers = it.r.vers + v
			elseif k == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" then it.wdps = it.wdps + v
			elseif k:find("^EMPTY_SOCKET") then it.sockets = it.sockets + v end
		end
	end
	if otherPrimary and not hasPrimary then usable = false end
	-- an artifact weapon's slots are for relics, not gems
	if classID == 2 and plain(rarity) == 6 then it.sockets = 0 end
	-- tooltip: track, unique, embellished, red text, effects
	local known = itemID and p.known[itemID]
	local effectLines, setLines = {}, {}
	local gemLines, enchText = {}, nil
	local LT = Enum and Enum.TooltipDataLineType or {}
	for _, line in ipairs(type(data) == "table" and data.lines or {}) do
		local text, col = line.leftText, line.leftColor
		if type(text) == "string" and not isSecret(text) then
			local tr = text:match(TRACK)
			if tr then
				it.track = RANK[tr] it.trackName = tr
				local a, b = text:match("(%d+)/(%d+)")
				it.upCur, it.upMax = tonumber(a), tonumber(b)
			end
			if text:find(UNIQUE, 1, true) then it.unique = true end
			if text:find("Embellished") then it.emb = true end
			if col and not (RETRIEVING_ITEM_INFO and text:find(RETRIEVING_ITEM_INFO, 1, true)) and type(col.r) == "number" and not isSecret(col.r) and col.r > 0.95 and col.g < 0.2 and col.b < 0.2 then
				usable = false
			end
			if text:find("^Use:") or text:find("^Equip:") then effectLines[#effectLines + 1] = text end
			-- gems in sockets, and the enchant (line types where the game gives them)
			if LT.GemSocket and line.type == LT.GemSocket then gemLines[#gemLines + 1] = text
			elseif (LT.ItemEnchantmentPermanent and line.type == LT.ItemEnchantmentPermanent) or text:find("^Enchanted:") then
				enchText = text:gsub("^Enchanted:%s*", "")
			end
			-- a crafted/world set's bonus ("(2) Set: ..."); tier lines name a spec and are valued by the profile
			local need, rest = text:match("^%((%d)%) Set ?: ?(.+)")
			if need then setLines[#setLines + 1] = { tonumber(need), rest } end
		end
	end
	-- (Frost Death Knight: a two-hander works, but trails a weapon in each hand)
	local function twoHanded()
		if not (p.twoHandShare and equipLoc == "INVTYPE_2HWEAPON") then return end
		it.flat, it.flatAoe = it.flat + p.twoHandShare * p.baseDps, it.flatAoe + p.twoHandShare * p.baseDps
	end
	it.fxRate = effectRate(effectLines, p)
	if known then
		-- calibrated value, scaled by this copy's own effect number (or item level)
		local scale
		-- (the first effect line that changes damage: not "damage taken" and the like)
		local n
		for _, text in ipairs(effectLines) do
			if not harmless(text:lower(), p) and not n then n = firstNumber(text) end
		end
		if known.ref and n then scale = n / known.ref
		else scale = it.fxRate ^ ((it.ilvl or known.refIlvl) - known.refIlvl) end
		it.flat = known.share * p.baseDps * scale
		it.flatAoe = known.aoeShare and known.aoeShare * p.baseDps * scale or it.flat * (known.aoe or 1)
		if known.with then it.with = pairWith(known.with, p, scale) end
		it.known = known.note
		it.knownRank = known.rank
		twoHanded()
	else
		twoHanded()
		for _, text in ipairs(effectLines) do
			local lower = text:lower()
			local emb
			for _, em in ipairs(p.embellish) do
				if text:find(em.match, 1, true) then emb = em end
			end
			local rate = (emb and emb.ppm and { ppm = emb.ppm, hasted = emb.hasted }) or (itemID and p.rppm and p.rppm[itemID])
			local e = parseEffect(text, p, rate)
			if emb then
				it.emb = true
				it.notes[#it.notes + 1] = emb.note
				if emb.with then it.with = pairWith(emb.with, p, 1) end
				if emb.share then
					it.flat = it.flat + emb.share * p.baseDps
					it.flatAoe = it.flatAoe + emb.share * p.baseDps
					it.embFlat = (it.embFlat or 0) + emb.share * p.baseDps -- (what recrafting it away would lose)
				elseif e then
					e.emb = true
					it.procs[#it.procs + 1] = e
				end
			elseif e then
				if e.kind == "dps" then
					it.flat = it.flat + e.dps
					it.flatAoe = it.flatAoe + e.dps * (e.aoe and p.aoeTargets or 1)
				else
					it.procs[#it.procs + 1] = e
				end
			else
				if not harmless(lower, p) then it.unknown = text end
			end
		end
	end
	-- gems: IDs from the link (item:id:enchant:gem1:gem2:gem3:gem4), stats from the lines
	local fields = {}
	for f in ((link:match("item:([%-%d:]*)") or "") .. ":"):gmatch("([^:]*):") do fields[#fields + 1] = f end
	it.gems = {}
	local gi = 0
	for _, gtext in ipairs(gemLines) do
		if gtext:find("%d") then
			gi = gi + 1
			local id = tonumber(fields[2 + gi])
			local gr, gagi = statsIn(gtext)
			local known
			for _, o in ipairs(p.gems or {}) do if o.id == id then known = o end end
			it.gems[#it.gems + 1] = { id = id, r = gr, agi = gagi, color = known and known.color, powerful = known and known.critEffPerColor ~= nil,
				name = (known and known.name) or (id and C_Item.GetItemNameByID and plain(safe(C_Item.GetItemNameByID, id))) or gtext }
		end
	end
	it.emptySockets = math.max(0, (it.sockets or 0) - #it.gems)
	local enchID = tonumber(fields[2])
	if enchText or (enchID and enchID > 0) then
		local er, eagi, ece = statsIn(enchText or "")
		it.ench = { id = enchID, text = enchText, r = er, agi = eagi, critEff = ece }
	end
	for _, sl in ipairs(setLines) do
		local e = parseEffect("Equip: " .. sl[2], p, itemID and p.rppm and p.rppm[itemID])
		if e then it.setProcs[#it.setProcs + 1] = { need = sl[1], e = e } end
	end
	it.usable = usable
	items[key] = it
	return it
end
GA.ReadItem = readItem
GA.HasteFrac = hasteFrac
GA.TwoHand = twoHand
-- the slots a kind of item goes in for this profile, and whether it's held with Titan's Grip
function GA.SlotsFor(p, equipLoc)
	local grip = p.titanGrip and equipLoc == "INVTYPE_2HWEAPON" or nil
	if grip or (p.dualWield and equipLoc == "INVTYPE_WEAPON") then return EITHER_HAND, grip end
	return LOC_SLOTS[equipLoc]
end

---------------------------------------------------------------------------
-- Diminishing returns (level 90, from Wowhead / MythicDrake / Maxroll):
-- percent from rating, before the penalty -> after it. Past 30% each further
-- 10% is worth 10% less, down to half; 126% is the most rating can give.
---------------------------------------------------------------------------
local DR = { { 30, 1.0 }, { 40, 0.9 }, { 50, 0.8 }, { 60, 0.7 }, { 80, 0.6 }, { 200, 0.5 } }
local function afterDR(pct)
	local out, prev = 0, 0
	for _, band in ipairs(DR) do
		local top, mult = band[1], band[2]
		if pct <= top then return out + (pct - prev) * mult end
		out = out + (top - prev) * mult
		prev = top
	end
	return out -- (capped)
end
GA.AfterDR = afterDR
-- Rating for 1% before the penalty at level 90, if the game can't tell us.
local RATING_PER_PCT = { crit = 46, mastery = 46, haste = 44, vers = 54 }

local other = {}    -- rating that isn't from gear (enchants, gems, buffs), per stat
local perPoint = {} -- percent per rating point before diminishing returns
local ratingBonus = GetCombatRatingBonusForCombatRatingValue

-- Rating -> "full-value points": what that much rating is worth after the
-- penalty, in rating that would have had no penalty.
local function effectivePoints(stat, rating)
	if rating <= 0 then return 0 end
	local ppp = perPoint[stat] or (1 / RATING_PER_PCT[stat])
	return afterDR(rating * ppp) / ppp
end
GA.EffectivePoints = effectivePoints
-- For the window: rating -> percent before and after the penalty.
function GA.Percent(stat, rating)
	local ppp = perPoint[stat] or (1 / RATING_PER_PCT[stat])
	return rating * ppp, afterDR(rating * ppp)
end

local function goalAdjust(stat, pts, w, p)
	local g = p.goals[stat]
	if not g then return pts * w end
	local ppp = perPoint[stat] or (1 / RATING_PER_PCT[stat])
	local pct = pts * ppp
	if pct <= g.pct then return pts * w * (g.below or 1) end
	local at = g.pct / ppp
	return at * w * (g.below or 1) + (pts - at) * w * (g.above or 1)
end

-- What a stat effect adds while it's up, against the set's own totals, so a
-- burst of Mastery on top of a lot of Mastery is worth less (as in game).
local function procValue(e, r, w)
	local function gain(stat, amount)
		if stat == "agility" then return amount * w.agility end
		local before = effectivePoints(stat, r[stat])
		local after = effectivePoints(stat, math.max(0, r[stat] + amount))
		return (after - before) * w[stat]
	end
	local v = 0
	if e.stat == "avg" then
		for _, s in ipairs(SECONDARY) do v = v + gain(s, e.amount) / 4 end
	elseif e.stat == "highest" then
		local top, best = "mastery", -1
		for _, s in ipairs(SECONDARY) do if r[s] > best then top, best = s, r[s] end end
		v = gain(top, e.amount)
	else
		v = gain(e.stat, e.amount)
		if e.others then
			for _, s in ipairs(SECONDARY) do
				if s ~= e.stat then v = v + gain(s, e.others) end
			end
		end
	end
	return v * e.uptime
end

-- Scratch tables, reused by every scoreSet call (a solve makes thousands of
-- calls; fresh tables each time were 10-20 MB of garbage and a long hitch).
-- The returned rating table is scratch too: copy it to keep it.
local S_R, S_SETS, S_UNI, S_ALL, S_CNT, S_SPEND, S_NO_OH = {}, {}, {}, {}, {}, {}, {}

---------------------------------------------------------------------------
-- Upgrades you can pay for. A piece on an upgrade track is also tried as if
-- upgraded with the crests you hold (each rank costs crests of its track's
-- tier: a Hero 2/6 piece takes Hero crests), so a bag piece that would pass
-- what you wear once upgraded is suggested, with its cost. One set can't
-- spend more crests of a tier than you have.
---------------------------------------------------------------------------
local function copyR(r) return { crit = r.crit, haste = r.haste, mastery = r.mastery, vers = r.vers } end
local crestBudget = {} -- tier -> crests held, read when a solve starts
-- item levels above rank 1 on a 6-rank track (Midnight Season 2, Hero:
-- 305/308/311/315/318/321; Myth 318 to 334)
local UP_OFF = { 0, 3, 6, 10, 13, 16 }
local function upgradeIlvls(it, steps, p)
	local a, b = UP_OFF[it.upCur or 0], UP_OFF[(it.upCur or 0) + steps]
	if it.upMax == #UP_OFF and a and b then return b - a end
	return steps * (p.upgradeStep or 3)
end
-- a copy of a read item as it would be `d` item levels higher
local function grownCopy(it, d)
	local main, fx = RATE.main ^ d, (it.fxRate or RATE.mixed) ^ d
	local jewel = it.slots and (it.slots[1] == 2 or it.slots[1] == 11)
	local second = (jewel and RATE.jewelry or RATE.second) ^ d
	local up = {}
	for k, v in pairs(it) do up[k] = v end
	up.agi, up.wdps = it.agi * main, it.wdps * main
	up.r = {}
	for s, v in pairs(it.r) do up.r[s] = v * second end
	up.flat, up.flatAoe = it.flat * fx, it.flatAoe * fx
	up.procs = {}
	for i, e in ipairs(it.procs) do
		local e2 = {}
		for k, v in pairs(e) do e2[k] = v end
		local grow = e.stat == "agility" and main or RATE.second ^ d
		if e2.amount then e2.amount = e2.amount * grow end
		if e2.others then e2.others = e2.others * grow end
		up.procs[i] = e2
	end
	return up
end
GA.GrownCopy = grownCopy
-- what `steps` more ranks cost you in crests, and how many of them are free (BagCrests.lua)
local function crestCost(it, steps, p)
	if ns.CrestCost and it.trackName then return ns.CrestCost(it.link, it.trackName, it.ilvl or 0, it.upCur, it.upMax, steps) end
	return steps * (p.crestsPerStep or 20), 0
end
-- `it` upgraded `steps` ranks
local function upgradedCopy(it, steps, p)
	local d = upgradeIlvls(it, steps, p)
	local up = grownCopy(it, d)
	up.base = it
	up.ilvl = (it.ilvl or 0) + d
	up.upCur = it.upCur + steps
	local cost, free = crestCost(it, steps, p)
	up.up = { steps = steps, cost = cost, free = free, tier = it.trackName, ilvl = up.ilvl,
		rank = up.upCur, max = it.upMax }
	return up
end
-- the upgraded versions of one candidate you can afford, rank by rank
local function upgradeVariants(out, c, p)
	local it = c.it
	if not (it.upCur and it.upMax and it.upCur < it.upMax and it.trackName) then return end
	if db().crests == false then return end
	for s = 1, it.upMax - it.upCur do
		if crestCost(it, s, p) > (crestBudget[it.trackName] or 0) then break end
		out[#out + 1] = { it = upgradedCopy(it, s, p), bag = c.bag, slot = c.slot, worn = c.worn, key = c.key }
	end
end
-- You hold the very same item at the level a copy would be upgraded to: its real stats
-- say what the copy becomes, so the two are level (never "swap it for itself, then pay").
-- (crafted copies of one item can differ in their stats: only near-equal ones count)
local function useRealStats(upgraded, pool, wornSet)
	local real = {}
	local function add(it) if it.id and it.ilvl then real[it.id .. ":" .. it.ilvl] = it end end
	for _, c in ipairs(pool) do add(c.it) end
	for _, it in pairs(wornSet) do add(it) end
	for _, c in ipairs(upgraded) do
		local up = c.it
		local it = up.id and real[up.id .. ":" .. (up.ilvl or 0)]
		local same = it and math.abs(it.agi - up.agi) <= 4
		for _, s in ipairs(SECONDARY) do same = same and math.abs(it.r[s] - up.r[s]) <= 4 end
		if same then
			up.agi, up.wdps, up.r, up.flat, up.flatAoe, up.procs = it.agi, it.wdps, copyR(it.r), it.flat, it.flatAoe, it.procs
		end
	end
end
local function readCrestBudget()
	wipe(crestBudget)
	if db().crests == false or not ns.CrestCount then return end
	for _, tier in ipairs({ "Adventurer", "Veteran", "Champion", "Hero", "Myth" }) do
		crestBudget[tier] = ns.CrestCount(tier)
	end
end
---------------------------------------------------------------------------
-- The Catalyst: turns a piece of this season's gear for a set slot into your
-- class set. Since patch 12.1 the piece keeps its own stats, sockets and effect,
-- so the converted copy is the same piece counting toward the set.
---------------------------------------------------------------------------
-- (a new season: its charge currency, and each track's item level at rank 1)
local CATALYST = { currency = 3465, max = 8, untracked = 290,
	floor = { Adventurer = 266, Veteran = 279, Champion = 292, Hero = 305, Myth = 318 } }
local CHARGE_PRICE = 0.002 -- a charge has to add this much (of your DPS) to be spent
local charges = 0 -- read when a solve starts
local function chargesHeld()
	local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and safe(C_CurrencyInfo.GetCurrencyInfo, CATALYST.currency)
	local n = type(info) == "table" and plain(info.quantity)
	return type(n) == "number" and n or 0
end
GA.CatalystCharges, GA.CATALYST = chargesHeld, CATALYST
local function thisSeason(it)
	if it.trackName then return (it.ilvl or 0) >= (CATALYST.floor[it.trackName] or math.huge) end
	return (it.ilvl or 0) >= CATALYST.untracked
end
-- the set your own pieces of this season belong to; a stand-in when you have none
local function tierSet(pool, wornSet)
	local id, top = "catalyst", 0
	local function look(it)
		if it.setID and it.trackName and TIER_SLOT[it.slots[1]] and #it.setProcs == 0 and thisSeason(it) and it.ilvl > top then
			id, top = it.setID, it.ilvl
		end
	end
	for _, c in ipairs(pool) do look(c.it) end
	for _, it in pairs(wornSet) do look(it) end
	return id
end
local function convertible(c, set)
	local it = c.it
	if not (TIER_SLOT[it.slots[1]] and it.usable) or it.setID == set or not thisSeason(it) then return false end
	local can, IL = C_Item.IsItemConvertibleAndValidForPlayer, ItemLocation
	if not (can and IL) then return false end
	local loc
	if c.bag then loc = safe(IL.CreateFromBagAndSlot, IL, c.bag, c.slot) else loc = safe(IL.CreateFromEquipmentSlot, IL, c.worn) end
	return loc and plain(safe(can, loc)) == true
end
-- `it` (as it is, or an upgraded copy) once converted
local function converted(it, set)
	local up = {}
	for k, v in pairs(it) do up[k] = v end
	up.setID, up.setProcs, up.cat = set, {}, true
	up.base = it.base or it
	up.held = it.up and converted(it.base, set) or nil -- (converted, without the planned crests)
	return up
end
-- a planned piece without the crests it's planned to get; a conversion stays
local function held(it) return it.cat and (it.held or it) or it.base or it end
GA.Held = held

-- a short fingerprint of what you hold, to notice when it changes
local function crestSig()
	if not ns.CrestCount then return tostring(chargesHeld()) end
	local t = { chargesHeld() }
	for _, tier in ipairs({ "Adventurer", "Veteran", "Champion", "Hero", "Myth" }) do t[#t + 1] = ns.CrestCount(tier) end
	return table.concat(t, ":")
end
-- The background solve yields when its slice of a frame is used up.
local solver, sliceStart, calls = nil, 0, 0
local SLICE_MS = 6
local function maybeYield()
	calls = calls + 1
	if calls % 32 == 0 and solver and coroutine.running() == solver and debugprofilestop() - sliceStart > SLICE_MS then
		coroutine.yield()
	end
end

local scoreSet
function scoreSet(set)
	maybeYield()
	local p = GA.Profile()
	local w = GA.Weights()
	if not p then return 0 end
	local aoe = (scoring or GA.ViewMode()) == "aoe"
	local agi, wdps, sockets, flat, emb, cats = 0, 0, 0, 0, 0, 0
	local r = S_R
	r.crit, r.haste, r.mastery, r.vers = other.crit or 0, other.haste or 0, other.mastery or 0, other.vers or 0
	local sets, uniques = wipe(S_SETS), wipe(S_UNI)
	local spend = wipe(S_SPEND)
	-- a staff (or a bow) leaves the off-hand empty: score the set without it
	if set[17] and set[16] and twoHand(set[16]) then
		local s = wipe(S_NO_OH)
		for slot, it in pairs(set) do if slot ~= 17 then s[slot] = it end end
		return scoreSet(s)
	end
	for slot, it in pairs(set) do
		if it.up then
			local tier = it.up.tier
			spend[tier] = (spend[tier] or 0) + it.up.cost
			if spend[tier] > (crestBudget[tier] or 0) then return -math.huge end
		end
		agi = agi + it.agi
		if slot == 16 then wdps = wdps + it.wdps * w.wdps
		elseif slot == 17 then wdps = wdps + it.wdps * w.ohdps end
		sockets = sockets + it.sockets
		flat = flat + (aoe and it.flatAoe or it.flat)
		for _, s in ipairs(SECONDARY) do r[s] = r[s] + it.r[s] end
		if it.emb then emb = emb + 1 end
		if it.cat then cats = cats + 1 end
		if it.setID and TIER_SLOT[slot] then sets[it.setID] = (sets[it.setID] or 0) + 1 end
		if it.unique then
			if uniques[it.name] then return -math.huge end
			uniques[it.name] = true
		end
	end
	if emb > p.maxEmbellish or cats > charges then return -math.huge end
	local score = agi * w.agility + wdps + flat + pairBonus(set, aoe) + sockets * p.socket * p.baseDps
	for _, s in ipairs(SECONDARY) do score = score + goalAdjust(s, effectivePoints(s, r[s]), w[s], p) end
	for _, it in pairs(set) do
		for _, e in ipairs(it.procs) do score = score + procValue(e, r, w) end
	end
	-- crafted/world set bonuses, once each, when enough pieces are worn
	local allSets, counted = wipe(S_ALL), wipe(S_CNT)
	for _, it in pairs(set) do
		if it.setID and #it.setProcs > 0 then allSets[it.setID] = (allSets[it.setID] or 0) + 1 end
	end
	for _, it in pairs(set) do
		for _, sp in ipairs(it.setProcs) do
			local key = it.setID and (it.setID .. ":" .. sp.need)
			if key and not counted[key] and allSets[it.setID] >= sp.need then
				counted[key] = true
				if sp.e.kind == "dps" then score = score + sp.e.dps * ((aoe and sp.e.aoe) and p.aoeTargets or 1)
				else score = score + procValue(sp.e, r, w) end
			end
		end
	end
	local tierCount = 0
	for _, n in pairs(sets) do if n > tierCount then tierCount = n end end
	for need, share in pairs(aoe and p.aoeTier or p.tier) do
		if tierCount >= need then score = score + share * p.baseDps end
	end
	return score, tierCount, r
end
GA.ScoreSet = scoreSet

---------------------------------------------------------------------------
-- What you have: worn, and in your bags
---------------------------------------------------------------------------
-- Second result: slots holding something the game hasn't sent the details of yet.
-- Those aren't empty: anything at all would look like an upgrade there.
local function worn()
	local set, unread = {}, nil
	for _, slot in ipairs(SLOTS) do
		local link = GetInventoryItemLink("player", slot)
		local it = link and readItem(link)
		if it then set[slot] = it
		else
			local id = plain(safe(GetInventoryItemID, "player", slot)) or (type(link) == "string" and not isSecret(link) and tonumber(link:match("item:(%d+)")))
			if id then
				unread = unread or {}
				unread[slot] = true
				if link and not isSecret(link) then items[link] = nil end -- (worn, so it is gear: read it afresh)
				safe(C_Item.RequestLoadItemDataByID, id)
			end
		end
	end
	return set, unread
end

local function measureOther(set)
	for stat, cr in pairs(CR) do
		local total = plain(safe(GetCombatRating, cr)) or 0
		local gear = 0
		for _, it in pairs(set) do gear = gear + it.r[stat] end
		other[stat] = math.max(0, total - gear)
		-- percent per point from the game (100 rating is far below any penalty);
		-- if it looks wrong, the published level 90 numbers
		local pct = ratingBonus and plain(safe(ratingBonus, cr, 100))
		local fromGame = type(pct) == "number" and pct / 100 or nil
		local published = 1 / RATING_PER_PCT[stat]
		if fromGame and UnitLevel("player") == 90 and (fromGame < published * 0.5 or fromGame > published * 2) then fromGame = nil end
		perPoint[stat] = fromGame
	end
end

local function candidates()
	local list = {}
	local last = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4)
	for bag = 0, last do
		local n = plain(C_Container.GetContainerNumSlots(bag)) or 0
		for slot = 1, n do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local link = type(info) == "table" and plain(info.hyperlink)
			local it = link and readItem(link)
			if it and it.usable then
				list[#list + 1] = { it = it, bag = bag, slot = slot, key = bag .. ":" .. slot }
			end
		end
	end
	return list
end

---------------------------------------------------------------------------
-- Best set: hill-climb. Solved twice, once per mode: a single-target set
-- (raid bosses with one target) and an AoE set (Mythic+, cleave bosses).
-- An item either set wants is kept.
---------------------------------------------------------------------------
local MODES = { "st", "aoe" }
local MODE_NAME = { st = "single-target", aoe = "AoE" }
GA.MODES, GA.MODE_NAME = MODES, MODE_NAME
local results = {} -- mode -> { best = {slot = cand}, score, wornScore, swaps, keep = {link = reason}, ... }
local keepAll = {}  -- link -> reason (either set) or false (neither)
local dirty = true
local newUpgrades -- (below)
local finish -- (below: gems and enchants)

-- A swap has to be worth at least this much (0.05% of your DPS): smaller
-- "gains" are rounding, and they made near-ties flip between solves.
local function minGain(p) return math.max(0.5, (p and p.baseDps or 0) * 0.0005) end
GA.MinGain = minGain

-- `locked`: slots whose worn piece couldn't be read; nothing is suggested there.
-- `cats`: the pieces the Catalyst takes, converted.
local function solve(mode, wornSet, pool, upgraded, locked, cats, set)
	local p = GA.Profile()
	local MIN = minGain(p)
	scoring = mode
	-- the working set: slot -> candidate ({it, bag, slot, key} or worn {it, worn = slot})
	local cur = {}
	for slot, it in pairs(wornSet) do cur[slot] = { it = it, worn = slot, key = "w" .. slot } end
	local scratchSet = {}
	local function setOf(of)
		local s = wipe(scratchSet)
		for slot, c in pairs(of) do s[slot] = c.it end
		return s
	end
	local function used(of, key, except)
		for slot, c in pairs(of) do if slot ~= except and c.key == key then return true end end
		return false
	end
	local wornScore = scoreSet(setOf(cur))
	local best = wornScore
	-- every worn piece can also move to the other ring / trinket slot
	local all = {}
	for _, c in ipairs(pool) do all[#all + 1] = c end
	for _, c in pairs(cur) do all[#all + 1] = c end
	for _, c in ipairs(upgraded or {}) do all[#all + 1] = c end
	-- (a set's worth while choosing: each charge has its price)
	local function worth(of)
		local s, n = scoreSet(setOf(of)), 0
		for _, c in pairs(of) do if c.it.cat then n = n + 1 end end
		return s - n * CHARGE_PRICE * p.baseDps
	end
	local function climb()
		for _ = 1, 40 do
			local gain, move = 0, nil
			for _, c in ipairs(all) do
				for _, slot in ipairs(c.it.slots) do
					if cur[slot] ~= c and not (locked and locked[slot]) and not used(cur, c.key, slot) then
						local old = cur[slot]
						cur[slot] = c
						local s = worth(cur)
						cur[slot] = old
						if s - best > gain + MIN then gain, move = s - best, { slot, c } end
					end
				end
			end
			if not move then return end
			cur[move[1]] = move[2]
			best = best + gain
		end
	end
	climb()
	-- tier pair swaps: two tier slots at once (a climb alone can stop at 3 pieces)
	local tierSlots = {}
	for slot in pairs(TIER_SLOT) do tierSlots[#tierSlots + 1] = slot end
	for i = 1, #tierSlots do
		for j = i + 1, #tierSlots do
			local a, b = tierSlots[i], tierSlots[j]
			for _, ca in ipairs(locked and (locked[a] or locked[b]) and {} or all) do
				if ca.it.slots[1] == a and ca.it.setID then
					for _, cb in ipairs(all) do
						if cb.it.slots[1] == b and cb.it.setID == ca.it.setID and not used(cur, ca.key, a) and not used(cur, cb.key, b) then
							local oa, ob = cur[a], cur[b]
							cur[a], cur[b] = ca, cb
							local s = scoreSet(setOf(cur))
							if s > best + MIN then best = s else cur[a], cur[b] = oa, ob end
						end
					end
				end
			end
		end
	end
	-- a one-hander and an off-hand together (from a staff, either alone is a loss;
	-- with two weapons, trading hands is two moves at once too)
	for _, ca in ipairs(locked and (locked[16] or locked[17]) and {} or all) do
		if ca.it.slots[1] == 16 and not twoHand(ca.it) then
			for _, cb in ipairs(all) do
				if ca.key ~= cb.key and fits(cb.it, 17) then
					local oa, ob = cur[16], cur[17]
					cur[16], cur[17] = ca, cb
					local s = scoreSet(setOf(cur))
					if s > best + MIN then best = s else cur[16], cur[17] = oa, ob end
				end
			end
		end
	end
	climb()
	-- The Catalyst: which pieces to convert is one choice over all five set slots
	-- (two conversions can be worth nothing one at a time), so every mix of the best
	-- set, converted and other piece per slot is tried.
	local setSlots = {}
	for slot in pairs(TIER_SLOT) do if not (locked and locked[slot]) then setSlots[#setSlots + 1] = slot end end
	table.sort(setSlots)
	local function catalyst(limit)
		local was = charges
		charges = 99
		local opts, total = {}, 1
		for i, slot in ipairs(setSlots) do
			local old = cur[slot]
			local top = {} -- kind -> best, and best that needs no crests
			local function look(c)
				if c.it.slots[1] ~= slot then return end
				local kind = c.it.cat and "cat" or c.it.setID == set and "set" or "other"
				cur[slot] = c
				local s = worth(cur)
				cur[slot] = old
				if s == -math.huge then return end
				for _, k in ipairs({ kind, not (c.it.up and c.it.up.cost > 0) and kind .. "0" or nil }) do
					if not top[k] or s > top[k].s then top[k] = { s = s, c = c } end
				end
			end
			for _, c in ipairs(all) do look(c) end
			for _, c in ipairs(cats) do look(c) end
			local list, seen = {}, {}
			local function add(c) if c and not seen[c] then seen[c] = true list[#list + 1] = c end end
			add(old)
			for _, k in ipairs({ "cat", "set", "other", "cat0", "set0", "other0" }) do
				-- (the no-crest ones only while the mixes stay few)
				if not k:find("0") or total * (#list + 1) <= 60 then add(top[k] and top[k].c) end
			end
			opts[i] = list
			total = total * math.max(1, #list)
		end
		charges = limit
		local start, bestMix, bestWorth = {}, nil, worth(cur)
		for _, slot in ipairs(setSlots) do start[slot] = cur[slot] end
		local function try(i, n)
			local slot = setSlots[i]
			if not slot then
				local s = worth(cur)
				if s > bestWorth + MIN then
					bestMix, bestWorth = {}, s
					for _, sl in ipairs(setSlots) do bestMix[sl] = cur[sl] end
				end
				return
			end
			if #opts[i] == 0 then return try(i + 1, n) end
			for _, c in ipairs(opts[i]) do
				local k = n + (c.it.cat and 1 or 0)
				if k <= limit then cur[slot] = c try(i + 1, k) end
			end
			cur[slot] = start[slot]
		end
		try(1, 0)
		charges = was
		return bestMix, bestWorth
	end
	local cat, catNext
	if cats and #cats > 0 then
		local before = best
		if charges > 0 then
			local mix, w = catalyst(charges)
			if mix then
				for slot, c in pairs(mix) do cur[slot] = c end
				best = w
				for _, c in ipairs(cats) do all[#all + 1] = c end
				climb() -- (the other slots may settle differently beside the set bonus)
				best = scoreSet(setOf(cur))
				cat = { gain = best - before, list = {} }
				for _, slot in ipairs(setSlots) do
					local c = cur[slot]
					if c and c.it.cat then cat.list[#cat.list + 1] = { slot = slot, cand = c } end
				end
				if #cat.list == 0 then cat = nil end
			end
		end
		-- what the next charge (or two) would be for
		local _, n = scoreSet(setOf(cur))
		if n < 4 then
			local now, nowWorth = scoreSet(setOf(cur)), worth(cur)
			for extra = 1, 2 do
				local mix, w = catalyst(charges + extra)
				if mix and w > nowWorth + MIN then
					catNext = { extra = extra, list = {} }
					local used = 0
					for _, slot in ipairs(setSlots) do
						local c = mix[slot]
						if c and c.it.cat then
							used = used + 1
							catNext.list[#catNext.list + 1] = { slot = slot, cand = c, already = cur[slot] and cur[slot].it.cat and cur[slot].key == c.key or nil }
						end
					end
					catNext.gain = w + used * CHARGE_PRICE * p.baseDps - now
					break
				end
			end
		end
	end
	-- holding a staff: nothing in the off-hand
	if cur[16] and twoHand(cur[16].it) then cur[17] = nil end
	-- swaps against what you wear
	local swaps = {}
	for _, slot in ipairs(SLOTS) do
		local c = cur[slot]
		if c and c.worn ~= slot then
			local single = {}
			for s, cc in pairs(cur) do single[s] = cc end
			single[slot] = wornSet[slot] and { it = wornSet[slot], key = "w" .. slot } or nil
			-- what it replaces only changes hands (or fingers): undo that move too
			for s, cc in pairs(cur) do
				if s ~= slot and cc.worn == slot then
					single[s] = wornSet[s] and wornSet[s] ~= c.it and { it = wornSet[s], key = "w" .. s } or nil
					if c.worn == s then single[s] = { it = c.it, key = c.key } end
				end
			end
			local without = scoreSet(setOf(single))
			swaps[#swaps + 1] = { slot = slot, cand = c, from = wornSet[slot], gain = best - without }
		end
	end
	-- crests to spend: every piece of the best set it picked upgraded, and
	-- what the upgrade alone adds
	local spend = {}
	for _, slot in ipairs(SLOTS) do
		local c = cur[slot]
		if c and c.it.up then
			local single = {}
			for s, cc in pairs(cur) do single[s] = cc end
			single[slot] = { it = held(c.it), key = c.key }
			local without = scoreSet(setOf(single))
			spend[#spend + 1] = { slot = slot, cand = c, up = c.it.up, worn = c.worn == slot,
				gain = without == -math.huge and 0 or best - without }
		end
	end
	-- keep / sell: each bag item's value swapped into this mode's best set
	local keep = {}
	local NEED = { [11] = 2, [13] = 2, [16] = p.dualWield and 2 or nil }
	local bySlotGroup = {}
	for _, c in ipairs(pool) do
		local bestHere = -math.huge
		for _, slot in ipairs(c.it.slots) do
			local old = cur[slot]
			if old ~= c then
				cur[slot] = c
				local s = scoreSet(setOf(cur))
				cur[slot] = old
				if s > bestHere then bestHere = s end
			else
				bestHere = best
			end
		end
		local g = c.it.slots[1]
		bySlotGroup[g] = bySlotGroup[g] or {}
		table.insert(bySlotGroup[g], { c = c, value = bestHere })
	end
	-- lowest track you wear in each slot group
	local wornTrack = {}
	for _, it in pairs(wornSet) do
		local g = it.slots[1]
		if it.track and (not wornTrack[g] or it.track < wornTrack[g]) then wornTrack[g] = it.track end
	end
	local inBest = {}
	for _, c in pairs(cur) do inBest[c.key] = true end
	local nextCat = {}
	for _, e in ipairs(catNext and catNext.list or {}) do nextCat[e.cand.key] = true end
	local label = MODE_NAME[mode]
	local spareFloor = {} -- slot group -> the value a piece must beat to be a kept spare
	for g, list in pairs(bySlotGroup) do
		table.sort(list, function(x, y) return x.value > y.value end)
		local need = NEED[g] or 1
		spareFloor[g] = #list >= need and list[need].value or -math.huge
		for i, e in ipairs(list) do
			local c = e.c
			local it, why = c.it, nil
			if inBest[c.key] then why = "in your " .. label .. " set"
			elseif nextCat[c.key] then why = "worth your next Catalyst charge"
			elseif i <= (NEED[g] or 1) then why = ("best %s spare for %s (%+.1f%% if worn)"):format(label, SLOT_NAME[g], (e.value - best) / p.baseDps * 100)
			elseif it.track and wornTrack[g] and it.track >= wornTrack[g] then why = "same upgrade track as what you wear: other combinations may need it"
			elseif it.setID and TIER_SLOT[g] then why = "tier piece"
			elseif it.emb then why = "embellished"
			elseif it.known and (it.knownRank == "S" or it.knownRank == "A") then why = it.known -- (lower tiers: their score already counts the effect)
			elseif it.unknown then why = "has an effect GearAdvisor can't score: sim it" end
			keep[it.link] = why or false
		end
	end
	local _, tierBest, rBest = scoreSet(setOf(cur))
	rBest = copyR(rBest)
	local _, tierWorn, rWorn = scoreSet(wornSet)
	rWorn = copyR(rWorn)
	scoring = nil
	return { mode = mode, best = cur, score = best, wornScore = wornScore, tierBest = tierBest, tierWorn = tierWorn,
		rBest = rBest, rWorn = rWorn, swaps = swaps, spend = spend, keep = keep, at = GetTime(), profile = p,
		spareFloor = spareFloor, wornTrack = wornTrack, cat = cat, catNext = catNext, charges = charges }
end

local unreadTries, holdUntil, holding = 0, 0, false
local MAX_UNREAD = 20 -- half a second apart
local startSolve
local function solveAll()
	local res, kAll = {}, {}
	if not GA.Profile() then results, keepAll = res, kAll return end
	local wornSet, locked = worn()
	if locked and unreadTries < MAX_UNREAD then
		-- look again shortly; what's on show stays until then
		unreadTries = unreadTries + 1
		holding, dirty, holdUntil = true, true, GetTime() + 0.5
		C_Timer.After(0.5, function() if dirty and not solver and not InCombatLockdown() then startSolve() end end)
		return
	end
	unreadTries = 0
	-- (a weapon that can't be read may fill both hands)
	if locked and (locked[16] or locked[17]) then locked[16], locked[17] = true, true end
	measureOther(wornSet)
	local pool = candidates()
	-- the same pieces upgraded with the crests you hold (worn ones too, so a
	-- bag piece only wins when it beats what you wear upgraded the same way)
	readCrestBudget()
	local upgraded = {}
	local p = GA.Profile()
	for _, c in ipairs(pool) do upgradeVariants(upgraded, c, p) end
	for slot, it in pairs(wornSet) do upgradeVariants(upgraded, { it = it, worn = slot, key = "w" .. slot }, p) end
	useRealStats(upgraded, pool, wornSet)
	-- the pieces the Catalyst takes, converted: as they are, and with your crests
	local cats, set = {}, tierSet(pool, wornSet)
	GA.tierSet = set
	charges = 0
	if db().catalyst ~= false then
		charges = chargesHeld()
		local ok = {}
		local function add(c)
			if ok[c.key] == nil then ok[c.key] = convertible(c, set) end
			if ok[c.key] then cats[#cats + 1] = { it = converted(c.it, set), bag = c.bag, slot = c.slot, worn = c.worn, key = c.key } end
		end
		for _, c in ipairs(pool) do add(c) end
		for slot, it in pairs(wornSet) do add({ it = it, worn = slot, key = "w" .. slot }) end
		for _, c in ipairs(upgraded) do add(c) end
	end
	for _, mode in ipairs(MODES) do
		res[mode] = solve(mode, wornSet, pool, upgraded, locked, cats, set)
		res[mode].locked = locked
		res[mode].pool, res[mode].worn = pool, wornSet
		local ok, err = pcall(finish, mode, res[mode], wornSet)
		if not ok then geterrorhandler()(err) end
	end
	-- one verdict per item: kept if either set wants it (the set that wants it
	-- most says why); fine to sell only when neither does
	for _, mode in ipairs(MODES) do
		for link, why in pairs(res[mode].keep) do
			local had = kAll[link]
			if why and not had then kAll[link] = why
			elseif had == nil then kAll[link] = false end
		end
	end
	-- items both sets use
	local st, aoe = res.st, res.aoe
	for slot, c in pairs(st.best) do
		for _, c2 in pairs(aoe.best) do
			if c2.key == c.key then
				c.both = true c2.both = true
				if c.it.cat and c2.it.cat then c.catBoth = true c2.catBoth = true end
			end
		end
	end
	results, keepAll = res, kAll
end

-- The mode the window shows (and "/varuz gear equip" equips by default).
function GA.ViewMode() return db().mode == "aoe" and "aoe" or "st" end

-- One mode's result (default: the one on view), and the table of both.
-- Never solves on the spot: it starts a background solve (a few ms each
-- frame, out of combat) and returns the last result meanwhile. Tooltips and
-- bag repaints ask often; a solve there was the 100-600 ms hitch.
function GA.Result(mode)
	if (dirty or not next(results)) and not solver and GetTime() >= holdUntil and not InCombatLockdown() then startSolve() end
	return results[mode or GA.ViewMode()], results
end
function GA.Solving() return solver ~= nil end

-- Keep this item? true + reason, or false when selling is fine, or nil (no opinion).
function GA.Verdict(link)
	GA.Result()
	if type(link) ~= "string" then return nil end
	local v = keepAll[link]
	if v == nil then return nil end
	return v and true or false, v or nil
end

-- The same keep / sell verdict for an item outside your bags (the bank, the
-- Warband bank): kept when either set would take it, when it beats a slot's
-- kept spares, or for the same reasons a bag spare is kept. Never part of the
-- solve itself (a bank piece can't be equipped from there).
local extraCache, extraFor = {}, nil
function GA.ExtraVerdict(link)
	if type(link) ~= "string" or isSecret(link) then return nil end
	local v = keepAll[link]
	if v ~= nil then return v and true or false, v or nil end
	if InCombatLockdown() or not next(results) then return nil end
	if extraFor ~= results then extraFor = results wipe(extraCache) end
	local c = extraCache[link]
	if c ~= nil then return c and true or false, c or nil end
	local it = readItem(link)
	if not (it and it.usable) then return nil end
	local why = false
	for _, mode in ipairs(MODES) do
		local r = results[mode]
		if r and r.best and r.spareFloor and not why then
			local set = {}
			for slot, cc in pairs(r.best) do set[slot] = cc.it end
			local was = scoring
			scoring = mode
			local bestHere = -math.huge
			for _, slot in ipairs(it.slots) do
				local old = set[slot]
				set[slot] = it
				local s = scoreSet(set)
				set[slot] = old
				if s > bestHere then bestHere = s end
			end
			scoring = was
			local g = it.slots[1]
			local label = MODE_NAME[mode]
			if bestHere > r.score + minGain(r.profile) then why = ("would improve your %s set"):format(label)
			elseif bestHere > (r.spareFloor[g] or -math.huge) then why = ("better than your %s spares for %s"):format(label, SLOT_NAME[g])
			elseif it.track and r.wornTrack and r.wornTrack[g] and it.track >= r.wornTrack[g] then why = "same upgrade track as what you wear: other combinations may need it"
			elseif it.setID and TIER_SLOT[g] then why = "tier piece"
			elseif it.emb then why = "embellished"
			elseif it.known and (it.knownRank == "S" or it.knownRank == "A") then why = it.known -- (lower tiers: their score already counts the effect)
			elseif it.unknown then why = "has an effect GearAdvisor can't score: sim it" end
		end
	end
	extraCache[link] = why
	return why and true or false, why or nil
end

-- Where an item sits in each set: { st = {slot, worn, gain}, aoe = ... }.
function GA.Placement(it)
	local _, all = GA.Result()
	local out = {}
	for mode, r in pairs(all) do
		for slot, c in pairs(r.best) do
			if c.it == it or c.it.base == it then
				local gain
				for _, sw in ipairs(r.swaps) do if sw.cand == c then gain = sw.gain end end
				out[mode] = { slot = slot, worn = c.worn == slot, gain = gain }
			end
		end
	end
	return out
end

-- For the bag window: is this bag slot an upgrade (in either best set, not worn)?
-- Returns the slot and which set(s): "st", "aoe" or "both".
function ns.BagItemUpgrade(bag, slot, link)
	local _, all = GA.Result()
	local where, which
	for _, mode in ipairs(MODES) do
		local r = all[mode]
		if r then
			for s, c in pairs(r.best) do
				if c.bag == bag and c.slot == slot then
					where = where or s
					which = which and "both" or mode
				end
			end
		end
	end
	return where, which
end

---------------------------------------------------------------------------
-- Any item against your sets: quest rewards, the Great Vault, the
-- Adventure Guide, upgrades. All in DPS against that mode's best set.
---------------------------------------------------------------------------
-- The best score with `it` in one of its slots of `set` (put back after), and that
-- slot. A new main-hand weapon may send the old one to the off hand.
local function bestPlace(set, it, locked)
	local best, at = -math.huge, nil
	local function try(slot)
		local s = scoreSet(set)
		if s > best then best, at = s, slot end
	end
	for _, slot in ipairs(it.slots) do
		if not (locked and locked[slot]) then
			local old = set[slot]
			set[slot] = it
			try(slot)
			if slot == 16 and it.slots == EITHER_HAND and old and old.slots == EITHER_HAND and not (locked and locked[17]) then
				local off = set[17]
				set[17] = old
				try(slot)
				set[17] = off
			end
			set[slot] = old
		end
	end
	return best, at
end

-- Best gain from putting `it` (a readItem table) into `mode`'s best set, over
-- the slots it fits. Returns gain (DPS), slot. nil when it can't go in.
local function gainOf(it, mode)
	local r = results[mode]
	if not (r and it and it.usable) then return nil end
	local set = {}
	for slot, c in pairs(r.best) do set[slot] = c.it end
	local was = scoring
	scoring = mode
	local s, bestSlot = bestPlace(set, it, r.locked)
	scoring = was
	if not bestSlot then return nil end
	return s - r.score, bestSlot
end

-- An item link against both sets: { st = {gain, slot, pct}, aoe = {...} }, it.
-- nil while the item isn't loaded, or when your spec can't use it.
-- (tip: the item's tooltip data, read instead of the link; see tipItem)
function GA.GainFor(link, tip)
	local p = GA.Profile()
	if not p or InCombatLockdown() then return nil end
	GA.Result()
	local it = readItem(link, tip)
	if not (it and it.usable) then return nil, it end
	local out = {}
	for _, mode in ipairs(MODES) do
		local g, slot = gainOf(it, mode)
		if g then out[mode] = { gain = g, slot = slot, pct = g / p.baseDps * 100 } end
	end
	return out, it
end

-- A read item (or a copy of one) against one mode: gain (DPS), slot, percent.
-- (Where to get it: loot from the Adventure Guide, tier tokens, upgraded copies.)
function GA.GainForItem(it, mode)
	local p = GA.Profile()
	if not (p and it) then return nil end
	local g, slot = gainOf(it, mode)
	if not g then return nil end
	return g, slot, g / p.baseDps * 100
end

-- `it` upgraded to the top of its track (its own copy; `it` unchanged).
function GA.MaxedCopy(it)
	local p = GA.Profile()
	if not (p and it and it.upCur and it.upMax and it.upCur < it.upMax) then return it end
	local d = upgradeIlvls(it, it.upMax - it.upCur, p)
	local up = grownCopy(it, d)
	up.base = it.base or it
	up.ilvl = (it.ilvl or 0) + d
	up.upCur = it.upMax
	return up
end
GA.TIER_SLOT = TIER_SLOT

-- Like GA.GainForItem, for an item scored fully upgraded: against your set
-- with every piece fully upgraded too, so both sides are compared at the top
-- of their tracks (not a maxed drop against what your crests reach today).
local maxedBase = {} -- mode -> { r = the result it was built from, set, score }
function GA.GainForItemMaxed(it, mode)
	local p = GA.Profile()
	local r = results[mode]
	if not (p and r and it and it.usable) then return nil end
	local mb = maxedBase[mode]
	if not mb or mb.r ~= r then
		local set = {}
		for slot, c in pairs(r.best) do set[slot] = GA.MaxedCopy(held(c.it)) end
		local was = scoring
		scoring = mode
		local sc = scoreSet(set)
		scoring = was
		mb = { r = r, set = set, score = sc }
		maxedBase[mode] = mb
	end
	if mb.score == -math.huge then return nil end
	local was = scoring
	scoring = mode
	local s, bestSlot = bestPlace(mb.set, it, r.locked)
	scoring = was
	if not bestSlot then return nil end
	local bestGain = s - mb.score
	return bestGain, bestSlot, bestGain / p.baseDps * 100
end

-- For the crafts (GearAdvisor/Craft.lua): a mode's best set as a table to try things
-- in, its score and the slots that can't be judged. maxed: every piece at the top of
-- its upgrade track.
function GA.CraftBase(mode, maxed)
	local r = results[mode]
	if not r then return nil end
	local set = {}
	for slot, c in pairs(r.best) do set[slot] = maxed and GA.MaxedCopy(held(c.it)) or c.it end
	return set, (GA.ScoreIn(mode, set)), r.locked or {}
end
function GA.ScoreIn(mode, set)
	local was = scoring
	scoring = mode
	local s = scoreSet(set)
	scoring = was
	return s
end

-- A read item fully upgraded against your set fully upgraded, per set:
-- { st = {g, slot, pct}, aoe = ... }, plus the rank it was taken to ("6/6").
-- nil when it's already at the top of its track (as it drops is the answer).
function GA.MaxedGains(it)
	if not (it and it.usable and it.upCur and it.upMax and it.upCur < it.upMax) then return nil end
	local up = GA.MaxedCopy(it)
	local out
	for _, mode in ipairs(MODES) do
		local g, slot, pct = GA.GainForItemMaxed(up, mode)
		if g then out = out or {} out[mode] = { g = g, slot = slot, pct = pct } end
	end
	return out, ("%d/%d"):format(it.upMax, it.upMax)
end

-- Like GA.GainForItem, but against what you're wearing rather than your best
-- set (for your own new loot, which is already in your bags by the time it's
-- scored). maxed: the item and every worn piece taken to the top of their tracks.
function GA.GainVsWorn(it, mode, maxed)
	local p, r = GA.Profile(), results[mode]
	if not (p and r and r.worn and it and it.usable) then return nil end
	local set = {}
	for slot, w in pairs(r.worn) do set[slot] = maxed and GA.MaxedCopy(w) or w end
	local item = maxed and GA.MaxedCopy(it) or it
	local was = scoring
	scoring = mode
	local base = scoreSet(set)
	local bestGain, bestSlot
	if base > -math.huge then
		for _, slot in ipairs(item.slots) do
			local old = set[slot]
			set[slot] = item
			local s = scoreSet(set)
			set[slot] = old
			if s > -math.huge and (not bestGain or s - base > bestGain) then bestGain, bestSlot = s - base, slot end
		end
	end
	scoring = was
	if not bestGain then return nil end
	return bestGain, bestSlot, bestGain / p.baseDps * 100
end

-- Why an item scores what it does in a slot of `mode`'s best set, against
-- what that set has there now. A short list of "+0.8% Agility" style parts.
function GA.Explain(it, slot, mode)
	local p, r = GA.Profile(), results[mode]
	if not (p and r and it) then return "" end
	local set = {}
	for s, c in pairs(r.best) do set[s] = c.it end
	-- already in the best set (a suggested swap): compare with what you wear there
	if set[slot] == it and r.worn then set[slot] = r.worn[slot] end
	local old = set[slot]
	local was = scoring
	scoring = mode
	local w = GA.Weights(mode)
	local before, tierB, rB = scoreSet(set)
	rB = copyR(rB)
	local together = pairBonus(set, mode == "aoe")
	set[slot] = it
	local after, tierA, rA = scoreSet(set)
	together = pairBonus(set, mode == "aoe") - together
	set[slot] = old
	scoring = was
	if after == -math.huge then return "can't be worn with your set (unique-equipped)" end
	local aoe = mode == "aoe"
	local function pc(v) return v / p.baseDps * 100 end
	local parts = {}
	local agi = (it.agi - (old and old.agi or 0)) * w.agility
	local perDps = slot == 16 and w.wdps or slot == 17 and w.ohdps or 0
	agi = agi + (it.wdps - (old and old.wdps or 0)) * perDps
	local eff = (aoe and it.flatAoe or it.flat) - (old and (aoe and old.flatAoe or old.flat) or 0)
	for _, e in ipairs(it.procs) do eff = eff + procValue(e, rA, w) end
	for _, e in ipairs(old and old.procs or {}) do eff = eff - procValue(e, rB, w) end
	local sock = ((it.sockets or 0) - (old and old.sockets or 0)) * p.socket * p.baseDps
	local tierShare = 0
	for need, share in pairs(aoe and p.aoeTier or p.tier) do
		if tierA >= need then tierShare = tierShare + share end
		if tierB >= need then tierShare = tierShare - share end
	end
	local tier = tierShare * p.baseDps
	local stats = (after - before) - agi - eff - sock - tier - together
	local function add(v, label)
		if math.abs(pc(v)) >= 0.05 then parts[#parts + 1] = ("%+.1f%% %s"):format(pc(v), label) end
	end
	add(agi, perDps > 0 and (GA.PrimaryName() .. " and weapon damage") or GA.PrimaryName())
	add(stats, "secondary stats (after DR)")
	add(eff, it.known and "effect (calibrated)" or "effect")
	add(together, "works with another piece")
	add(tier, ("tier (%d to %d pieces)"):format(tierB, tierA))
	add(sock, "socket")
	if #parts == 0 then return "about the same" end
	return table.concat(parts, ", ")
end

-- Every item you own for one slot group (11 = rings, 13 = trinkets), ranked
-- by what it adds to `mode`'s best set: { {it, gain, slot, inBest, worn, where}, ... }
local GROUP_OF = { [12] = 11, [14] = 13 }
GA.GROUP_OF = GROUP_OF
function GA.SlotOptions(group, mode)
	local r = GA.Result(mode)
	if not r then return {} end
	local seen, list = {}, {}
	local function add(it, where)
		if not it or seen[it.link] or not it.usable then return end
		if (GROUP_OF[it.slots[1]] or it.slots[1]) ~= group then return end
		seen[it.link] = true
		local inBest
		for s, c in pairs(r.best) do if c.it == it or c.it.base == it then inBest = s end end
		local gain, slot = 0, inBest
		if not inBest then gain, slot = gainOf(it, mode) end
		if slot then list[#list + 1] = { it = it, gain = gain or 0, slot = slot, inBest = inBest, where = where } end
	end
	for s, it in pairs(r.worn or {}) do add(it, "worn") end
	for _, c in ipairs(r.pool or {}) do add(c.it, "bags") end
	table.sort(list, function(a, b)
		if (a.inBest ~= nil) ~= (b.inBest ~= nil) then return a.inBest ~= nil end
		return a.gain > b.gain
	end)
	return list
end

-- Upgrades: what one more upgrade step on each piece of `mode`'s best set is
-- worth. Each step is ~profile.upgradeStep item levels.
function GA.UpgradeOptions(mode)
	local p, r = GA.Profile(), GA.Result(mode)
	if not (p and r) then return {} end
	local step = p.upgradeStep or 3
	local out = {}
	for slot, c in pairs(r.best) do
		local it = c.it
		if it.upCur and it.upMax and it.upCur < it.upMax then
			local up = grownCopy(it, step)
			up.up = nil -- one step on top of what's planned: not charged against crests
			local set = {}
			for s, cc in pairs(r.best) do set[s] = cc.it end
			set[slot] = up
			local was = scoring
			scoring = mode
			local s = scoreSet(set)
			scoring = was
			out[#out + 1] = { it = it, slot = slot, gain = s - r.score, pct = (s - r.score) / p.baseDps * 100,
				steps = it.upMax - it.upCur, track = it.trackName, cost = (crestCost(it, 1, p)) }
		end
	end
	table.sort(out, function(a, b) return a.gain > b.gain end)
	return out
end

-- New upgrades since the last look: links in either best set that weren't
-- there before (not on the first solve after login).
local seenUpgrades
newUpgrades = function()
	local now, fresh = {}, {}
	for _, mode in ipairs(MODES) do
		local r = results[mode]
		for _, s in ipairs(r and r.swaps or {}) do
			if s.cand.bag then
				local link = s.cand.it.link
				now[link] = now[link] or {}
				now[link][mode] = s
			end
		end
	end
	if seenUpgrades then
		for link, modes in pairs(now) do
			if not seenUpgrades[link] then fresh[#fresh + 1] = { link = link, modes = modes } end
		end
	end
	seenUpgrades = now
	return fresh
end
GA.NewUpgrades = newUpgrades

---------------------------------------------------------------------------
-- Gems and enchants. Sets are compared as if gems and enchants come along
-- with the slot (what you'd do: re-gem, re-enchant). Once a set is chosen,
-- this picks the best gem for every socket and the best enchant for every
-- slot against that set's own totals (so diminishing returns choose the
-- stats), and lists what to change. Like Mr. Robot's "+x% with gems".
---------------------------------------------------------------------------
local ENCHANT_GROUP = { [5] = 5, [7] = 7, [11] = 11, [12] = 11, [16] = 16, [1] = 1, [3] = 3, [8] = 8 }

-- (a weapon in the off hand takes a weapon enchant; a held item takes none)
local function enchantGroup(slot, it)
	if slot == 17 then
		return (it.equipLoc == "INVTYPE_WEAPON" or it.equipLoc == "INVTYPE_WEAPONOFFHAND" or it.grip) and 16 or nil
	end
	return ENCHANT_GROUP[slot]
end

-- Value of totals: Agility, secondary ratings (after DR and goals), crit
-- effectiveness (crits deal X% more), and flat DPS.
local function critChance()
	local c = plain(safe(GetCritChance))
	return type(c) == "number" and c / 100 or 0.3
end
local function valueOf(p, w, rr, agi, critEff, flat)
	local v = agi * w.agility + (flat or 0)
	for _, s in ipairs(SECONDARY) do v = v + goalAdjust(s, effectivePoints(s, math.max(0, rr[s])), w[s], p) end
	if critEff and critEff > 0 then
		if p.critEffShare then return v + p.baseDps * p.critEffShare * critEff end -- simmed
		local cc = critChance()
		v = v + p.baseDps * cc * (critEff / 100) / (1 + cc)
	end
	return v
end

-- What a gem/enchant option adds as raw numbers.
local function optionStats(o)
	return o.r or {}, o.agi or 0, o.critEff or 0
end

-- An enchant already gives what the option gives (same stats or effect)?
local function sameStats(e, o)
	if (o.agi or 0) > 0 then return math.abs((e.agi or 0) - o.agi) <= 1 end
	if (o.critEff or 0) > 0 then return (e.critEff or 0) >= o.critEff end
	for s, v in pairs(o.r or {}) do if math.abs((e.r[s] or 0) - v) > 1 then return false end end
	return o.r ~= nil and next(o.r) ~= nil
end

-- The profile's option an existing enchant is (by its name, or same stats).
local function optionFor(p, slot, it, e)
	local g = enchantGroup(slot, it)
	-- (there is one, but its name couldn't be read: taken as the right one)
	if not e.text then return g and p.enchants[g] and p.enchants[g][1] or nil end
	for _, o in ipairs(g and p.enchants[g] or {}) do
		if (o.match and e.text and e.text:find(o.match, 1, true)) or sameStats(e, o) then return o end
	end
	return nil
end

-- Death Knights engrave a runeforge instead of a weapon enchant (p.runes). Which
-- rune each weapon of this set should have: { [16] = option, [17] = option }.
local function hasSpell(id)
	if C_SpellBook and C_SpellBook.IsSpellKnown and plain(safe(C_SpellBook.IsSpellKnown, id)) then return true end
	return IsPlayerSpell and plain(safe(IsPlayerSpell, id)) or false
end
local function runesFor(p, best)
	if not p.runes then return nil end
	local mh, oh = best[16] and best[16].it, best[17] and best[17].it
	if oh and enchantGroup(17, oh) ~= 16 then oh = nil end
	local hands = (mh and 1 or 0) + (oh and 1 or 0)
	local function wears(it, name) return it and it.ench and it.ench.text and it.ench.text:find(name, 1, true) and true or false end
	for _, l in ipairs(p.runes) do
		if (not l.hands or l.hands == hands) and (not l.talent or hasSpell(l.talent)) then
			local main, off = l.main, l.off
			if l.also and wears(mh, l.also) then main = l.also end
			-- (the two work the same the other way round: no need to swap them)
			if l.either and wears(mh, off) and wears(oh, main) then main, off = off, main end
			local out = {}
			for _, o in ipairs(p.enchants[16]) do
				if o.match == main then out[16] = o end
				if o.match == (off or main) then out[17] = o end
			end
			return out
		end
	end
	return nil
end

function finish(mode, r, wornSet)
	local p = GA.Profile()
	if not (p and p.gems and p.enchants) then return end
	local w = GA.Weights(mode)
	local runes = runesFor(p, r.best)
	-- buffs only: the measured "other" rating minus what worn gems and enchants give
	local base = {}
	for _, s in ipairs(SECONDARY) do base[s] = other[s] or 0 end
	for _, it in pairs(wornSet) do
		for _, g in ipairs(it.gems or {}) do for s, v in pairs(g.r) do base[s] = base[s] - v end end
		if it.ench then for s, v in pairs(it.ench.r) do base[s] = base[s] - v end end
	end
	local agi0 = 0
	for _, c in pairs(r.best) do
		agi0 = agi0 + c.it.agi
		for _, s in ipairs(SECONDARY) do base[s] = base[s] + c.it.r[s] end
	end
	-- current state of this set: its own gems and enchants
	local function current()
		local rr, agi, ce, flat = {}, agi0, 0, 0
		for _, s in ipairs(SECONDARY) do rr[s] = base[s] end
		local colors, powerful = {}, false
		local engraved = {} -- (the same rune on both weapons counts once)
		for slot, c in pairs(r.best) do
			for _, g in ipairs(c.it.gems or {}) do
				for s, v in pairs(g.r) do rr[s] = rr[s] + v end
				agi = agi + (g.agi or 0)
				if g.color then colors[g.color] = true end
				if g.powerful then powerful = true end
			end
			local e = c.it.ench
			if e then
				-- a known enchant counts as the profile says (its tooltip may only name it)
				local o = optionFor(p, slot, c.it, e)
				local er, ea, ece = e.r, e.agi or 0, e.critEff or 0
				if o and next(er) == nil and ea == 0 and ece == 0 then er, ea, ece = o.r or {}, o.agi or 0, o.critEff or 0 end
				for s, v in pairs(er) do rr[s] = rr[s] + v end
				agi, ce = agi + ea, ce + ece
				if o and o.flatShare and not (o.rune and engraved[o.name]) then flat = flat + o.flatShare * p.baseDps end
				if o and o.rune then engraved[o.name] = true end
			end
		end
		if powerful then
			local n = 0
			for _ in pairs(colors) do n = n + 1 end
			ce = ce + n * (p.diamondCritEffPerColor or 0.15)
		end
		return rr, agi, ce, flat
	end
	local cr, ca, cce, cflat = current()
	local nowValue = valueOf(p, w, cr, ca, cce, cflat)
	-- the plan: start from no gems/enchants, then fill greedily (best gain first)
	local rr, agi, ce = {}, agi0, 0
	for _, s in ipairs(SECONDARY) do rr[s] = base[s] end
	local slots = {} -- { kind = "socket"|"ench", slot, it, index }
	for slot, c in pairs(r.best) do
		for i = 1, (c.it.sockets or 0) do slots[#slots + 1] = { kind = "socket", slot = slot, it = c.it, index = i } end
		local g = enchantGroup(slot, c.it)
		if g and p.enchants[g] then slots[#slots + 1] = { kind = "ench", slot = slot, it = c.it, group = g, only = g == 16 and runes and runes[slot] and { runes[slot] } or nil } end
	end
	local colors, haveDiamond, powerful = {}, false, false
	local nSockets = 0
	for _, s in ipairs(slots) do if s.kind == "socket" then nSockets = nSockets + 1 end end
	local expectColors = math.min(4, math.max(0, nSockets - 1))
	local function colorCount() local n = 0 for _ in pairs(colors) do n = n + 1 end return n end
	local function gainFor(o)
		local orr, oa, oce = optionStats(o)
		local trial = {}
		for _, s in ipairs(SECONDARY) do trial[s] = rr[s] + (orr[s] or 0) end
		local tce = ce + oce
		local nc = colorCount()
		if o.color and powerful and not colors[o.color] then tce = tce + (p.diamondCritEffPerColor or 0.15) end
		if o.diamond and o.critEffPerColor then tce = tce + o.critEffPerColor * expectColors end -- colors it expects to collect
		local before = valueOf(p, w, rr, agi, ce)
		return valueOf(p, w, trial, agi + oa, tce) - before + (o.flatShare or 0) * p.baseDps
	end
	local plan = {}
	local planFlat = 0
	local open = {}
	for i, s in ipairs(slots) do open[i] = s end
	while #open > 0 do
		local bestI, bestO, bestG = nil, nil, -math.huge
		for i, s in ipairs(open) do
			local opts = s.kind == "socket" and p.gems or s.only or p.enchants[s.group]
			for _, o in ipairs(opts) do
				if not (o.diamond and haveDiamond) then
					local g = gainFor(o)
					if g > bestG then bestI, bestO, bestG = i, o, g end
				end
			end
		end
		if not bestI then break end
		local s = table.remove(open, bestI)
		s.pick, s.gain = bestO, bestG
		plan[#plan + 1] = s
		local orr, oa, oce = optionStats(bestO)
		planFlat = planFlat + (bestO.flatShare or 0) * p.baseDps
		for st, v in pairs(orr) do rr[st] = rr[st] + v end
		agi, ce = agi + oa, ce + oce
		if bestO.diamond then
			haveDiamond = true
			if bestO.critEffPerColor then powerful = true ce = ce + bestO.critEffPerColor * colorCount() end
		end
		if bestO.color and not colors[bestO.color] then
			colors[bestO.color] = true
			if powerful then ce = ce + (p.diamondCritEffPerColor or 0.15) end
		end
	end
	local planValue = valueOf(p, w, rr, agi, ce, planFlat)
	-- to-do: compare the plan with what's there, per item
	local todo = {}
	local byItem = {}
	for _, s in ipairs(plan) do
		byItem[s.it] = byItem[s.it] or { sockets = {}, ench = nil, slot = s.slot }
		if s.kind == "socket" then table.insert(byItem[s.it].sockets, s.pick)
		else byItem[s.it].ench = s.pick end
	end
	local function pct(v) return v / p.baseDps * 100 end
	-- Gems: a gem gives the same wherever it sits, so only which gems the set
	-- has matters. Every gem already in the set that the plan wants stays put,
	-- in whatever piece it's in; only the sockets left over change. (Moving a
	-- gem to another piece costs a new gem and changes nothing.)
	local stillWant = {} -- gem id -> how many more the plan wants
	local wantList = {}
	local sockets = {} -- every socket of the set: { it, slot, gem }
	local seenIt = {}
	for _, s in ipairs(plan) do
		if s.kind == "socket" then
			stillWant[s.pick.id] = (stillWant[s.pick.id] or 0) + 1
			wantList[#wantList + 1] = s.pick
			if not seenIt[s.it] then
				seenIt[s.it] = true
				local gems = s.it.gems or {}
				for i = 1, math.max(s.it.sockets or 0, #gems) do
					sockets[#sockets + 1] = { it = s.it, slot = s.slot, gem = gems[i] }
				end
			end
		end
	end
	for _, sk in ipairs(sockets) do
		local id = sk.gem and sk.gem.id
		if id and (stillWant[id] or 0) > 0 then
			stillWant[id] = stillWant[id] - 1
			sk.keep = true
		end
	end
	local toPlace = {}
	for _, o in ipairs(wantList) do
		if (stillWant[o.id] or 0) > 0 then
			stillWant[o.id] = stillWant[o.id] - 1
			toPlace[#toPlace + 1] = o
		end
	end
	-- empty sockets first (filling one is cheaper than replacing a gem)
	local free = {}
	for _, sk in ipairs(sockets) do if not sk.keep and not sk.gem then free[#free + 1] = sk end end
	for _, sk in ipairs(sockets) do if not sk.keep and sk.gem then free[#free + 1] = sk end end
	-- (only one diamond can be worn: a new one goes where the old one is)
	local isDiamond = {}
	for _, o in ipairs(p.gems) do if o.diamond then isDiamond[o.id] = true end end
	table.sort(toPlace, function(a, b) return (a.diamond and 0 or 1) < (b.diamond and 0 or 1) end)
	for _, o in ipairs(toPlace) do
		local at = 1
		for i, sk in ipairs(free) do if o.diamond and sk.gem and isDiamond[sk.gem.id] then at = i end end
		local sk = table.remove(free, at)
		if not sk then break end
		local old = sk.gem
		todo[#todo + 1] = { slot = sk.slot, it = sk.it, kind = "gem", from = old and (old.name or "a gem"), to = o.name, opt = o, fromID = old and old.id,
			text = old and old.name == o.name and ("re-gem %s to the higher quality one"):format(o.name)
				or old and ("re-gem %s to %s"):format(old.name or "a gem", o.name) or ("add %s (empty socket)"):format(o.name) }
	end
	for it, want in pairs(byItem) do
		-- enchant
		local o = want.ench
		if o then
			local e = it.ench
			local same = e and (not e.text or (o.match and e.text:find(o.match, 1, true)) or sameStats(e, o))
			if not same then
				if not o.noDps then
					todo[#todo + 1] = { slot = want.slot, it = it, kind = "ench", to = o.name, opt = o, from = e and e.text,
						text = o.rune and ("engrave %s at a runeforge%s"):format(o.name, e and e.text and (" (now: %s)"):format(e.text) or "")
							or e and ("re-enchant to %s (now: %s)"):format(o.name, e.text or "?") or ("enchant: %s"):format(o.name) }
				elseif not e then
					todo[#todo + 1] = { slot = want.slot, it = it, kind = "ench", to = o.name, opt = o, noDps = true,
						text = ("not enchanted: %s (no %s)"):format(o.name, p.healer and "healing" or "damage") }
				end
			end
		end
	end
	table.sort(todo, function(a, b) return (a.noDps and 1 or 0) < (b.noDps and 1 or 0) end)
	r.todo = todo
	r.finishGain = planValue - nowValue
	r.finishPct = pct(planValue - nowValue)
end
GA.Finish = finish

-- The profile's best gem ("gem") or enchant ("ench") for a piece that isn't yours yet,
-- beside the rest of `set`: its option, nil when the slot takes none.
function GA.BestExtra(kind, slot, it, set, mode)
	local p = GA.Profile()
	local g = kind == "ench" and enchantGroup(slot, it)
	local opts = kind == "gem" and p.gems or g and p.enchants and p.enchants[g]
	if g == 16 and p.runes then return { name = "a rune at a runeforge", rune = true } end
	local best, top
	for _, o in ipairs(opts or {}) do
		if not o.diamond then
			local ce = o.critEff or 0
			ce = p.critEffShare and p.baseDps * p.critEffShare * ce or p.baseDps * critChance() * (ce / 100) / (1 + critChance())
			local flat = (o.flatShare or 0) * p.baseDps + ce
			local r = o.r or {}
			set.extra = { agi = o.agi or 0, wdps = 0, sockets = 0, flat = flat, flatAoe = flat, procs = {}, setProcs = {},
				r = { crit = r.crit or 0, haste = r.haste or 0, mastery = r.mastery or 0, vers = r.vers or 0 } }
			local s = GA.ScoreIn(mode, set)
			set.extra = nil
			if not top or s > top then best, top = o, s end
		end
	end
	return best
end

-- To-dos for one item in a mode's best set (tooltips, character sheet).
function GA.TodoFor(it, mode)
	local r = results[mode or GA.ViewMode()]
	local out = {}
	for _, t in ipairs(r and r.todo or {}) do if t.it == it or t.it.base == it then out[#out + 1] = t end end
	return out
end

---------------------------------------------------------------------------
-- When to look again: bags or gear changed, spec changed. Lazy: the next
-- question after that solves again (out of combat), debounced.
---------------------------------------------------------------------------
-- The background solve: a coroutine resumed each frame for SLICE_MS.
local driver = CreateFrame("Frame")
driver:Hide()
local function solved()
	if GA.OnSolved then pcall(GA.OnSolved, results) end
	if ns.BagWindowRescan then pcall(ns.BagWindowRescan) end
	if GA.OnRefreshed then pcall(GA.OnRefreshed) end
	if GA.OnNewUpgrades and next(results) then
		local fresh = newUpgrades()
		if #fresh > 0 then pcall(GA.OnNewUpgrades, fresh) end
	end
end
driver:SetScript("OnUpdate", function(self)
	if not solver then self:Hide() return end
	if InCombatLockdown() then return end -- wait it out
	sliceStart = debugprofilestop()
	local ok, err = coroutine.resume(solver)
	if not ok then
		solver = nil
		scoring = nil
		self:Hide()
		geterrorhandler()(err)
		return
	end
	if coroutine.status(solver) == "dead" then
		solver = nil
		scoring = nil
		self:Hide()
		if holding then holding = false return end -- (waiting for item details)
		solved()
		-- something changed while it ran: go again
		if dirty then startSolve() end
	end
end)
function startSolve()
	if solver then return end
	dirty = false
	solver = coroutine.create(solveAll)
	driver:Show()
end

-- When to look again: once bags and gear have been quiet for 1.5 sec
-- (equipping a set fires a burst of events; one solve after the last).
local ev = CreateFrame("Frame")
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_SPECIALIZATION_CHANGED",
	"PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD", "CURRENCY_DISPLAY_UPDATE" }) do
	pcall(ev.RegisterEvent, ev, e)
end
local lastEvent, waiting = 0, false
local function settle()
	if GetTime() - lastEvent < 1.4 then C_Timer.After(1.5 - (GetTime() - lastEvent), settle) return end
	waiting = false
	if InCombatLockdown() then return end -- the next question after the fight starts it
	startSolve()
end
local lastCrests
ev:SetScript("OnEvent", function(_, event)
	if event == "CURRENCY_DISPLAY_UPDATE" then
		-- only crests matter here, and only a change in how many you hold
		local sig = crestSig()
		if sig == lastCrests then return end
		local first = lastCrests == nil
		lastCrests = sig
		if first then return end
	end
	if event == "PLAYER_SPECIALIZATION_CHANGED" or event == "PLAYER_LEVEL_UP" then wipe(items) wipe(halfSince) wipe(weightCache) end
	dirty = true
	unreadTries = 0
	lastEvent = GetTime()
	if waiting then return end
	waiting = true
	C_Timer.After(1.5, settle)
end)

-- Something was only half loaded: solve again in a moment.
local lookAgain = false
function GA.LookAgain()
	if lookAgain then return end
	lookAgain = true
	C_Timer.After(2, function()
		lookAgain = false
		dirty = true
		if not InCombatLockdown() then startSolve() end
	end)
end

function GA.Invalidate(full)
	if full then wipe(items) wipe(halfSince) end
	wipe(weightCache)
	dirty = true
end
function GA.DB() return db() end

-- timed for /varuz perf
if ns.PerfWrap then driver:SetScript("OnUpdate", ns.PerfWrap("GearAdvisor background solve", driver:GetScript("OnUpdate"))) end
