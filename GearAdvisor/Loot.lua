-- Varuz_Forever GearAdvisor: where to get gear.
--
-- This season's loot (every Mythic+ dungeon at the key level you can run, the
-- raid at the difficulty you can run, for your class and spec) comes from the
-- item lists in LootData.lua. Each drop is scored against your two best sets,
-- and what to farm is ranked: the best single drops, and each dungeon and raid
-- boss by what a drop is worth to you on average.
--
--   * Item levels come from one real Guide link per instance (per raid boss)
--     at your setting, read once and kept per game build (see readTemplate).
--   * Tier tokens are scored as your class's tier piece for that slot (the
--     Curio as its best slot), with the set bonus.
--   * "Fully upgraded" scores every drop at the top of its upgrade track.
--   * Voidcore: every drop is also scored as a Nebulous Voidcore bonus roll gives
--     it (Great Vault item level), without what your rolls already won there, so
--     dungeons and bosses can be ranked by where to spend one. Kept apart
--     (L.coreItems, L.coreSources): the group finder ranks by L.sources.
--   * The Guide is only read while its window is closed, a few items a
--     frame, out of combat; its own settings are put back afterwards.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("GearAdvisor Loot") -- timed under /varuz perf deep
local GA = ns.GearAdvisor
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if v == nil or isSecret(v) then return nil end return v end

local L = {}
GA.Loot = L

---------------------------------------------------------------------------
-- The season (Midnight Season 2). IDs are the Adventure Guide's.
---------------------------------------------------------------------------
local DUNGEONS = {
	{ ej = 1322, name = "Altar of Fangs" },
	{ ej = 1311, name = "Den of Nalorakk" },
	{ ej = 1304, name = "Murder Row" },
	{ ej = 1309, name = "The Blinding Vale" },
	{ ej = 1313, name = "Voidscar Arena" },
	{ ej = 1041, name = "Kings' Rest" },
	{ ej = 1202, name = "Ruby Life Pools" },
	{ ej = 1030, name = "Temple of Sethraliss" },
}
local RAIDS = {
	{ ej = 1320, name = "The Venomous Abyss" },
	{ ej = 1324, name = "Kith'ix" },
}
-- raid bosses that drop tier tokens: encounter -> slot (0: the Curio, any slot)
local TOKEN_ENC = { [2874] = 10, [2894] = 3, [2882] = 5, [2871] = 7, [2887] = 1, [2895] = 0 }
local TIER_SLOTS = { 1, 3, 5, 10, 7 }

-- Mythic+ rewards by key level: end-of-run loot, Great Vault.
L.KEYS = { 0, 2, 4, 6, 7, 8, 10 }
L.KEY_REWARD = {
	[0] = { drop = "Champion", dropIlvl = nil, vault = "Champion", vaultIlvl = nil },
	[2] = { drop = "Champion 2/6", dropIlvl = 295, vault = "Hero 1/6", vaultIlvl = 305 },
	[4] = { drop = "Champion 3/6", dropIlvl = 298, vault = "Hero 2/6", vaultIlvl = 308 },
	[6] = { drop = "Hero 1/6", dropIlvl = 305, vault = "Hero 3/6", vaultIlvl = 311 },
	[7] = { drop = "Hero 1/6", dropIlvl = 305, vault = "Hero 4/6", vaultIlvl = 315 },
	[8] = { drop = "Hero 2/6", dropIlvl = 308, vault = "Hero 4/6", vaultIlvl = 315 },
	[10] = { drop = "Hero 3/6", dropIlvl = 311, vault = "Myth 1/6", vaultIlvl = 318 },
}
L.RAID_DIFFS = { 17, 14, 15, 16 }
L.DIFF_NAME = { [17] = "LFR", [14] = "Normal", [15] = "Heroic", [16] = "Mythic", [23] = "Mythic" }
L.DIFF_TRACK = { [17] = "Veteran", [14] = "Champion", [15] = "Hero", [16] = "Myth" }
local DIFF_DUNGEON = 23

---------------------------------------------------------------------------
-- Settings: GA.DB().loot = { key = -1|0|2..10, raid = 0|17|14|15|16,
--   upgraded = bool, core = bool, show = "picks"|"source" }
---------------------------------------------------------------------------
local function bestKeyDone()
	local runs = C_MythicPlus and C_MythicPlus.GetRunHistory and safe(C_MythicPlus.GetRunHistory, true, true)
	local best
	for _, r in ipairs(type(runs) == "table" and runs or {}) do
		local lvl = plain(r.level)
		if type(lvl) == "number" and plain(r.completed) ~= false and (not best or lvl > best) then best = lvl end
	end
	return best
end
-- the highest reward step at or under `lvl`
local function keyStep(lvl)
	local out = 0
	for _, k in ipairs(L.KEYS) do if lvl >= k then out = k end end
	return out
end
function L.Settings()
	local db = GA.DB()
	db.loot = db.loot or {}
	local s = db.loot
	if s.key == nil then
		local done = bestKeyDone()
		s.key = done and keyStep(done) or 10
	end
	if s.raid == nil then s.raid = 15 end
	if s.show == nil then s.show = "picks" end
	return s
end
function L.Set(k, v)
	if L.Settings()[k] == v then return end -- (the chip already on)
	L.Settings()[k] = v
	if k ~= "show" then
		-- the old numbers are for the old choice: drop them so the window says
		-- "Reading..." until the new ones are in, instead of showing stale gains
		L.items, L.sources = {}, {}
		L.coreItems, L.coreSources = {}, {}
		-- a new key level or difficulty is other loot; Fully upgraded only scores again
		L.Request(k == "key" or k == "raid")
	end
	if GA.OnLootReady then pcall(GA.OnLootReady) end
end
L.KeyStep = keyStep

---------------------------------------------------------------------------
-- Reading the Adventure Guide
---------------------------------------------------------------------------
L.state = "idle" -- idle / wait (Guide open or combat) / reading / scoring / ready / noprofile
L.items, L.sources = {}, {}
L.coreItems, L.coreSources = {}, {} -- the same, as Voidcore rolls
local jobs = {}       -- what to read, built from the settings
local raw = {}        -- job -> { {link, itemID, enc, token} ... }
local readSig, scoreSig
local scorer, scoreFrame -- (scoring, below)

local function ejOpen() return EncounterJournal and EncounterJournal:IsShown() end

local function playerFilter()
	local classID = select(3, UnitClass("player"))
	local spec = GetSpecialization and GetSpecialization()
	local specID = spec and GetSpecializationInfo and GetSpecializationInfo(spec)
	return classID, specID
end

-- keep the Guide's own state and put it back afterwards
local function saveEJ()
	local s = {}
	s.diff = EJ_GetDifficulty and EJ_GetDifficulty()
	if EJ_GetLootFilter then s.class, s.spec = EJ_GetLootFilter() end
	local CE = C_EncounterJournal
	s.slot = CE and CE.GetSlotFilter and CE.GetSlotFilter()
	s.preview = CE and CE.GetPreviewMythicPlusLevel and CE.GetPreviewMythicPlusLevel()
	s.inst = EncounterJournal and EncounterJournal.instanceID
	return s
end
local function restoreEJ(s)
	local CE = C_EncounterJournal
	if s.inst and EJ_SelectInstance then pcall(EJ_SelectInstance, s.inst) end
	if s.diff and EJ_SetDifficulty then pcall(EJ_SetDifficulty, s.diff) end
	if s.class and EJ_SetLootFilter then pcall(EJ_SetLootFilter, s.class, s.spec or 0) end
	if CE and CE.SetSlotFilter and s.slot then pcall(CE.SetSlotFilter, s.slot) end
	if CE and CE.SetPreviewMythicPlusLevel and s.preview then pcall(CE.SetPreviewMythicPlusLevel, s.preview) end
end

---------------------------------------------------------------------------
-- Which items drop where comes from GA.LootData (LootData.lua). What the
-- Guide still gives is a "template": one real link per instance (per raid
-- boss) at your key level / difficulty, whose item level, track and bonuses
-- every other drop there shares. Each item's link is that template with its
-- own item ID. Templates are kept in your saved variables per game build and
-- per spec, so the Guide is read once per key level / difficulty, not each time.
---------------------------------------------------------------------------
local function tplStore()
	local db = GA.DB()
	local build = select(2, GetBuildInfo())
	if not db.lootTpl or db.lootTpl.build ~= build then db.lootTpl = { build = build, t = {} } end
	return db.lootTpl.t
end
local function tplKey(job)
	local _, specID = playerFilter()
	return ("%s:%d:%s:%s:%s"):format(job.kind, job.ej, tostring(job.diff), tostring(job.key), tostring(specID))
end
-- "item:123:...": the item string of a link
local function itemString(link)
	return type(link) == "string" and link:match("item:[%-%d:]+") or nil
end
local function normName(s) return type(s) == "string" and s:lower():gsub("[^%a]", "") or "" end

-- Read one instance's templates from the Guide (the caller keeps and puts back
-- the Guide's own settings). Second result: "partial" while items are still
-- loading (or the Guide gave nothing), "none" when it has no such difficulty.
-- Neither is kept: only a whole template goes in the saved variables.
local function readTemplate(job)
	local CE = C_EncounterJournal
	-- (a key level left set from a dungeon has no raid difficulties)
	if job.kind == "raid" and CE.SetPreviewMythicPlusLevel then CE.SetPreviewMythicPlusLevel(0) end
	-- the key level first: the Guide builds a dungeon's links from it
	if job.kind == "dungeon" and CE.SetPreviewMythicPlusLevel then CE.SetPreviewMythicPlusLevel(job.key or 0) end
	EJ_SelectInstance(job.ej)
	local diff = job.diff
	if job.kind == "raid" then
		-- the chosen difficulty, else the hardest under it the instance has (a lair may lack some)
		local ok = EJ_IsValidInstanceDifficulty == nil or EJ_IsValidInstanceDifficulty(diff)
		if not ok then
			local order = { 16, 15, 14, 17 }
			local seen = false
			for _, d in ipairs(order) do
				if d == job.diff then seen = true end
				if seen and EJ_IsValidInstanceDifficulty(d) then diff = d ok = true break end
			end
		end
		if not ok then return { none = true, bosses = {} }, "none" end
	end
	EJ_SetDifficulty(diff)
	if job.kind == "dungeon" and CE.SetPreviewMythicPlusLevel then CE.SetPreviewMythicPlusLevel(job.key or 0) end
	local classID, specID = playerFilter()
	EJ_SetLootFilter(classID or 0, specID or 0)
	if CE.ResetSlotFilter then CE.ResetSlotFilter() end
	-- the first loaded piece of armor in the loot shown (else anything equippable)
	local function firstLink()
		local pick, missing
		for i = 1, EJ_GetNumLoot() or 0 do
			local info = CE.GetLootInfoByIndex(i)
			if type(info) == "table" and info.itemID then
				local s = itemString(plain(info.link))
				local _, _, _, loc, _, cls, sub = C_Item.GetItemInfoInstant(info.itemID)
				if not s then
					missing = true
					if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(info.itemID) end
				elseif loc and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP_IGNORE" then
					if cls == 4 and (sub or 0) > 0 then return s end
					pick = pick or s
				end
			end
		end
		return pick, missing
	end
	local tpl = { diff = diff, bosses = {} }
	-- its bosses, in the Guide's order
	for i = 1, 20 do
		local name, _, encID = EJ_GetEncounterInfoByIndex(i)
		if not encID then break end
		tpl.bosses[#tpl.bosses + 1] = { enc = encID, name = plain(name) }
	end
	if job.kind == "dungeon" then
		if EJ_SelectEncounter then pcall(EJ_SelectEncounter, 0) end
		tpl.s = firstLink()
		if not tpl.s then return tpl, "partial" end
	else
		-- every boss each time, so all their items are asked for at once
		local any, waiting = false, false
		for _, b in ipairs(tpl.bosses) do
			if EJ_SelectEncounter then pcall(EJ_SelectEncounter, b.enc) end
			local s, missing = firstLink()
			b.s = s
			if s then any = true elseif missing then waiting = true end
		end
		if EJ_SelectEncounter then pcall(EJ_SelectEncounter, 0) end
		if waiting or not any then return tpl, "partial" end
	end
	return tpl
end

-- one instance at one setting: its loot for your spec from GA.LootData, or
-- nil + "retry" when the game hasn't sent some items yet (or the template
-- still has to be read: `needGuide`)
local function readJob(job, allowGuide)
	local store = tplStore()
	local key = tplKey(job)
	local tpl = store[key]
	if tpl and tpl.none then tpl, store[key] = nil, nil end -- (once kept by mistake)
	local partial = false
	job.problem = nil
	if not tpl then
		if not allowGuide then return nil, true, nil, true end
		local why
		tpl, why = readTemplate(job)
		if not why then store[key] = tpl
		else
			partial = true
			local any = tpl.s
			for _, b in ipairs(tpl.bosses) do any = any or b.s end
			-- (some bosses are in: show those meanwhile, the rest at their level)
			if not any then
				job.problem = why
				return {}, true, nil
			end
		end
	end
	local data = GA.LootData and GA.LootData[job.ej]
	if not data then return {}, nil, tpl.diff end
	local classID, specID = playerFilter()
	local p = GA.Profile()
	local armor = p and p.armor
	local out, missing = {}, false
	local function add(id, s, enc, token)
		local istr = s:gsub("^item:%d+", "item:" .. id)
		-- not for your spec (the Guide's loot filter did this before)
		if not token and C_Item.DoesItemContainSpec and specID then
			local ok, yes = pcall(C_Item.DoesItemContainSpec, id, classID, specID)
			if ok and yes == false then return end
		end
		local _, link = C_Item.GetItemInfo(istr)
		if type(link) ~= "string" then
			missing = true
			if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
			return
		end
		out[#out + 1] = { link = link, itemID = id, enc = enc, token = token }
	end
	job.bosses = {}
	if data.items then
		for _, b in ipairs(tpl.bosses or {}) do job.bosses[#job.bosses + 1] = { enc = b.enc, name = b.name } end
		for _, id in ipairs(data.items) do add(id, tpl.s, nil) end
	else
		-- the Guide's boss for each of ours: by name, else by order
		local byName = {}
		for _, b in ipairs(tpl.bosses or {}) do byName[normName(b.name)] = b end
		-- (a boss with nothing for your spec, or not loaded yet: its neighbour's level)
		local lastS
		for _, b in ipairs(tpl.bosses or {}) do lastS = lastS or b.s end
		for i, db in ipairs(data.bosses) do
			local gb = byName[normName(db.name)] or (tpl.bosses or {})[i] or {}
			local enc = gb.enc or -i
			job.bosses[#job.bosses + 1] = { enc = enc, name = db.name }
			local s = gb.s or lastS
			lastS = s
			if s then
				for _, id in ipairs(db.items) do add(id, s, enc) end
				for kind, id in pairs(db.tokens or {}) do
					if kind == 0 or kind == armor then add(id, s, enc, db.slot or 0) end
				end
			end
		end
	end
	return out, missing or partial, tpl.diff
end

local function buildJobs()
	wipe(jobs)
	local s = L.Settings()
	if s.key and s.key >= 0 then
		for _, d in ipairs(DUNGEONS) do
			jobs[#jobs + 1] = { kind = "dungeon", ej = d.ej, name = d.name, diff = DIFF_DUNGEON, key = s.key }
		end
	end
	if s.raid and s.raid > 0 then
		for _, r in ipairs(RAIDS) do
			jobs[#jobs + 1] = { kind = "raid", ej = r.ej, name = r.name, diff = s.raid }
		end
	end
end

local function settingsSig()
	local s = L.Settings()
	local _, specID = playerFilter()
	return ("%s:%s:%s"):format(tostring(s.key), tostring(s.raid), tostring(specID))
end

local reader = CreateFrame("Frame")
reader:Hide()
local readIdx, tries, retryAt = 1, 0, 0
local MAX_TRIES = 6 -- 2, 4, 6, 8, 10, 12 s apart
local lastRead = 0
local startScore

local function startRead()
	-- (drop a scoring pass of the old loot)
	scorer = nil
	if scoreFrame then scoreFrame:Hide() end
	buildJobs()
	wipe(raw)
	readIdx, tries, retryAt = 1, 0, 0
	readSig = settingsSig()
	scoreSig = nil
	lastRead = GetTime()
	if #jobs == 0 then
		wipe(L.items) wipe(L.sources) wipe(L.coreItems) wipe(L.coreSources)
		L.state = "ready"
		if GA.OnLootReady then pcall(GA.OnLootReady) end
		return
	end
	L.state = "reading"
	reader:Show()
end

-- One job a frame: from its stored template that's cheap; a job without one
-- reads the Guide once (~30-40 ms). A job whose items the game hadn't sent yet
-- is read again later on its own, after the rest.
reader:SetScript("OnUpdate", function(self)
	if GetTime() < retryAt then return end
	-- next job still to read (first pass: all; later passes: the incomplete
	-- ones, and those that were waiting for the Guide)
	while readIdx <= #jobs and raw[jobs[readIdx]] and not jobs[readIdx].missing and not jobs[readIdx].waitGuide do
		readIdx = readIdx + 1
	end
	if readIdx <= #jobs then
		local job = jobs[readIdx]
		-- from the stored template if there is one (fine in a fight); the Guide
		-- only when not, and only out of combat with its window closed
		local ok, list, missing, diff, needGuide = pcall(readJob, job, false)
		if ok and needGuide then
			if InCombatLockdown() or ejOpen() then
				job.waitGuide = true
				raw[job] = raw[job] or {}
				readIdx = readIdx + 1
				return
			end
			local saved = saveEJ()
			ok, list, missing, diff = pcall(readJob, job, true)
			pcall(restoreEJ, saved)
		end
		job.waitGuide = nil
		if ok then
			raw[job] = list or {}
			job.gotDiff = diff
			job.missing = (missing and tries < (job.problem == "none" and 2 or MAX_TRIES)) or nil
			job.err = nil
		else
			-- kept for /varuz gear loot
			raw[job] = {}
			job.missing = nil
			job.err = tostring(list)
		end
		readIdx = readIdx + 1
		return
	end
	-- a pass is done: any items still on their way? read just those jobs again
	-- a little later, then score whatever arrived
	local waiting = 0
	for _, job in ipairs(jobs) do if job.waitGuide then waiting = waiting + 1 end end
	L.waitGuide = waiting
	for _, job in ipairs(jobs) do
		if job.missing then
			tries = tries + 1
			readIdx = 1
			retryAt = GetTime() + 2 * tries
			return
		end
	end
	if waiting > 0 then
		-- score what's here now; the rest once the fight ends / the Guide closes
		readIdx = 1
		retryAt = GetTime() + 1
		if L.state ~= "wait" then
			L.state = "wait"
			if GA.OnLootReady then pcall(GA.OnLootReady) end
		end
		return
	end
	L.state = "reading"
	self:Hide()
	for _, job in ipairs(jobs) do
		if job.problem == "partial" then
			-- (the window asks again as it refreshes)
			C_Timer.After(61, function() if GA.OnLootReady then pcall(GA.OnLootReady) end end)
			break
		end
	end
	startScore()
end)

---------------------------------------------------------------------------
-- Tier: the piece a token would turn into, for your class
---------------------------------------------------------------------------
local function tierSetID()
	local r = GA.Result("st")
	local count = {}
	for _, slot in ipairs(TIER_SLOTS) do
		local c = r and r.best[slot]
		local id = c and c.it and (c.it.base or c.it).setID
		if id and id > 0 then count[id] = (count[id] or 0) + 1 end
	end
	local best, n = nil, 0
	for id, k in pairs(count) do if k > n then best, n = id, k end end
	if best then return best end
	-- none worn: the newest set the Guide has for your class
	if C_LootJournal and C_LootJournal.GetItemSets then
		local classID, specID = playerFilter()
		local sets = safe(C_LootJournal.GetItemSets, classID, specID)
		local top, topLvl
		for _, s in ipairs(type(sets) == "table" and sets or {}) do
			local lvl = plain(s.itemLevel) or 0
			if not top or lvl > topLvl or (lvl == topLvl and (plain(s.setID) or 0) > top) then top, topLvl = plain(s.setID), lvl end
		end
		return top
	end
end

local SLOT_OF_LOC = {
	INVTYPE_HEAD = 1, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5, INVTYPE_HAND = 10, INVTYPE_LEGS = 7,
}
-- your tier piece for `slot` as a readItem table (a worn one if you have it)
local function tierBase(setID, slot)
	local r = GA.Result("st")
	local c = r and r.best[slot]
	local it = c and c.it and (c.it.base or c.it)
	if it and it.setID == setID then return it end
	if not (C_LootJournal and C_LootJournal.GetItemSetItems) then return nil end
	for _, e in ipairs(safe(C_LootJournal.GetItemSetItems, setID) or {}) do
		local id = plain(e.itemID)
		local loc = id and select(4, C_Item.GetItemInfoInstant(id))
		if loc and SLOT_OF_LOC[loc] == slot then
			local link = select(2, C_Item.GetItemInfo(id))
			if not link then C_Item.RequestLoadItemDataByID(id) return nil end
			return GA.ReadItem(link)
		end
	end
end

-- the most common track / ilvl among a job's other drops
local function jobTrack(list)
	local ilvls, trackOf = {}, {}
	for _, e in ipairs(list) do
		if e.it and e.it.ilvl then
			ilvls[#ilvls + 1] = e.it.ilvl
			trackOf[e.it.ilvl] = e.it
		end
	end
	if #ilvls == 0 then return nil end
	table.sort(ilvls)
	local mid = ilvls[math.ceil(#ilvls / 2)]
	return mid, trackOf[mid]
end

-- A tier token: not equippable, with a "Classes:" line (or the Curio).
-- (A token boss also drops other things that can't be worn: housing decor,
-- mounts, recipes. Those aren't tokens.)
local CLASSES = (ITEM_CLASSES_ALLOWED or "Classes: %s"):gsub("%%s", ""):gsub("%s+$", "")
local function isTierToken(e)
	local _, _, _, loc = C_Item.GetItemInfoInstant(e.itemID)
	if loc and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP_IGNORE" then return false end
	local name = C_Item.GetItemInfo(e.link)
	if TOKEN_ENC[e.enc] == 0 and type(name) == "string" and name:find("Curio") then return true end
	local data = C_TooltipInfo and C_TooltipInfo.GetHyperlink and safe(C_TooltipInfo.GetHyperlink, e.link)
	for _, line in ipairs(type(data) == "table" and data.lines or {}) do
		local t = plain(line.leftText)
		if type(t) == "string" and t:find(CLASSES, 1, true) == 1 then return true end
	end
	return false
end

local function tokenCopy(base, ilvl, like, link)
	local d = ilvl - (base.ilvl or ilvl)
	local up = GA.GrownCopy(base, d)
	up.ilvl = ilvl
	up.base = nil
	up.gems, up.ench = {}, nil
	up.emptySockets = base.sockets or 0
	up.trackName, up.track = like and like.trackName, like and like.track
	up.upCur, up.upMax = like and like.upCur, like and like.upMax
	up.tokenLink = link
	-- (counts with pieces planned for the Catalyst, also when you own none of the set yet)
	up.setID = GA.tierSet or up.setID
	return up
end

-- A dungeon drop at the key's end-of-run level and track. The Guide's link
-- doesn't always follow the key level it was asked for, so the reward table
-- decides: a copy of the item grown (or shrunk) to that item level.
local RANK = { Explorer = 1, Adventurer = 2, Veteran = 3, Champion = 4, Hero = 5, Myth = 6 }
local function atKeyLevel(it, key)
	local rw = key and L.KEY_REWARD[key]
	if not (it and rw and rw.dropIlvl) then return it end
	local tr, a, b = rw.drop:match("^(%a+) (%d+)/(%d+)")
	if it.ilvl == rw.dropIlvl and (not tr or it.trackName == tr) then return it end
	local up = GA.GrownCopy(it, rw.dropIlvl - (it.ilvl or rw.dropIlvl))
	up.ilvl = rw.dropIlvl
	if tr then
		up.trackName, up.track = tr, RANK[tr]
		up.upCur, up.upMax = tonumber(a), tonumber(b)
	end
	up.keyAdjusted = true
	return up
end
L.AtKey = atKeyLevel

---------------------------------------------------------------------------
-- Nebulous Voidcores (bonus rolls). A roll gives one item for your loot spec from
-- that boss, or from the dungeon's whole table, at the Great Vault's item level
-- for it, and never one your rolls already won at that difficulty (once all are
-- won it starts over). Checked against the rolls the SimulationCraft addon had
-- recorded, December 2026: a +9 gave Hero 4/6, Heroic bosses Myth 1/6.
-- Not known: whether tier tokens can come from a roll. They're left out.
---------------------------------------------------------------------------
L.CORE_CURRENCY = 3418
L.RAID_ROLL = { -- difficulty -> track, item level
	[17] = { "Champion 1/6", 292 }, [14] = { "Hero 1/6", 305 }, [15] = { "Myth 1/6", 318 }, [16] = { "Myth 6/6", 334 },
}
local LATE_ROLL = { "Myth 9/6", 344 } -- Mythic Coiled Altar and Ula'tek
local LATE_BOSSES = { [1320] = 2 } -- instance -> how many of its last bosses

-- what a roll gives there: "Myth 1/6", 318 (nil: no roll, or not known)
function L.CoreReward(job, enc)
	if job.kind == "dungeon" then
		local rw = L.KEY_REWARD[job.key or 0]
		return rw and rw.vaultIlvl and rw.vault or nil, rw and rw.vaultIlvl
	end
	local diff = job.gotDiff or job.diff
	local rw = L.RAID_ROLL[diff]
	local late = diff == 16 and LATE_BOSSES[job.ej]
	if late and enc then
		local n = #(job.bosses or {})
		for i, b in ipairs(job.bosses or {}) do if b.enc == enc and i > n - late then rw = LATE_ROLL end end
	end
	if rw then return rw[1], rw[2] end
end
function L.CoresHeld()
	local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and safe(C_CurrencyInfo.GetCurrencyInfo, L.CORE_CURRENCY)
	return type(info) == "table" and plain(info.quantity) or nil
end

-- What your rolls have won this season: from our own log, and the SimulationCraft
-- addon's (it logs them too). Kept as "pool:itemID"; a pool is a raid difficulty
-- or a dungeon's reward track.
local function season()
	local s = C_SeasonInfo and C_SeasonInfo.GetCurrentDisplaySeasonID and plain(safe(C_SeasonInfo.GetCurrentDisplaySeasonID))
	if type(s) == "number" and s > 0 then return s end
	return C_MythicPlus and C_MythicPlus.GetCurrentSeason and plain(safe(C_MythicPlus.GetCurrentSeason)) or 0
end
local function charKey()
	return tostring(plain(UnitName("player"))) .. " - " .. tostring(GetRealmName and plain(GetRealmName()))
end
local CONTEXT_DIFF = { [4] = 17, [3] = 14, [5] = 15, [6] = 16, [95] = 15 } -- (95: a Heroic roll's item)
local raidItem
local function isRaidItem(id)
	if not raidItem then
		raidItem = {}
		for _, d in pairs(GA.LootData or {}) do
			for _, b in ipairs(d.bosses or {}) do for _, i in ipairs(b.items) do raidItem[i] = true end end
		end
	end
	return raidItem[id]
end
local function keyPool(key)
	local rw = L.KEY_REWARD[keyStep(key or 0)]
	return rw and rw.vaultIlvl and rw.vault:match("^%a+") or nil
end
local function poolOf(job)
	if job.kind == "dungeon" then return keyPool(job.key) end
	return "raid" .. tostring(job.gotDiff or job.diff)
end
local function wonItems()
	local won, now = {}, season()
	local function add(list)
		for _, r in ipairs(type(list) == "table" and list or {}) do
			if type(r) == "table" and r.season == now and r.itemId then
				local pool
				if isRaidItem(r.itemId) then
					local diff = r.diff or CONTEXT_DIFF[r.context or 0]
					pool = diff and ("raid" .. diff)
				else pool = keyPool(tonumber(r.keyLevel)) end
				if pool then won[pool .. ":" .. r.itemId] = true end
			end
		end
	end
	local log = GA.DB().coreRolls
	add(log and log[charKey()])
	local simc = type(SimulationCraftDB) == "table" and SimulationCraftDB.char
	add(type(simc) == "table" and type(simc[charKey()]) == "table" and simc[charKey()].bonusRolls)
	return won
end

-- log your own rolls: where the offer came up, then what it gave
local pendingRoll
local rollf = CreateFrame("Frame")
for _, e in ipairs({ "SPELL_CONFIRMATION_PROMPT", "BONUS_ROLL_RESULT" }) do pcall(rollf.RegisterEvent, rollf, e) end
rollf:SetScript("OnEvent", function(_, event, a, b)
	if event == "SPELL_CONFIRMATION_PROMPT" then
		for _, e in ipairs(GetSpellConfirmationPromptsInfo and safe(GetSpellConfirmationPromptsInfo) or {}) do
			if plain(e.spellID) == plain(a) and plain(e.currencyID) == L.CORE_CURRENCY then
				local _, kind, diff = GetInstanceInfo()
				pendingRoll = { keyLevel = plain(e.treasureContextLevel), context = plain(e.itemContext), diff = kind == "raid" and plain(diff) or nil }
			end
		end
		return
	end
	local id = plain(a) == "item" and type(plain(b)) == "string" and tonumber(b:match("item:(%d+)"))
	if not (id and pendingRoll) then return end
	local d = GA.DB()
	d.coreRolls = d.coreRolls or {}
	local list = d.coreRolls[charKey()] or {}
	d.coreRolls[charKey()] = list
	pendingRoll.season, pendingRoll.itemId = season(), id
	list[#list + 1] = pendingRoll
	pendingRoll = nil
	scoreSig = nil -- (that item is out of the pool: score again)
	if GA.OnLootReady then pcall(GA.OnLootReady) end
end)

-- a drop as a roll there would give it
local function atRoll(it, job, enc)
	local text, ilvl = L.CoreReward(job, enc)
	if not text then return nil end
	local tr, a, b = text:match("^(%a+) (%d+)/(%d+)")
	local up = GA.GrownCopy(it, ilvl - (it.ilvl or ilvl))
	up.ilvl = ilvl
	up.trackName, up.track = tr, RANK[tr]
	up.upCur, up.upMax = tonumber(a), tonumber(b)
	return up
end

---------------------------------------------------------------------------
-- Scoring: a few ms a frame
---------------------------------------------------------------------------
scoreFrame = CreateFrame("Frame")
scoreFrame:Hide()
local SLICE_MS = 4
local sliceStart = 0
local function yieldIfLong()
	if debugprofilestop() - sliceStart > SLICE_MS then coroutine.yield() end
end

local function scorePass(core)
	local p = GA.Profile()
	local s = L.Settings()
	local items, sources = {}, {}
	local setID = tierSetID()
	local minGain = GA.MinGain(p)
	local won = core and wonItems()
	-- what each set already has, by item: a drop of the same item only counts
	-- when it ends up higher than yours (both upgraded, when scoring upgraded)
	local mine = {}
	for _, mode in ipairs(GA.MODES) do
		mine[mode] = {}
		local r = GA.Result(mode)
		for _, c in pairs(r and r.best or {}) do
			local o = c.it and (c.it.base or c.it)
			if o and o.id then mine[mode][o.id] = o end
		end
	end
	for _, job in ipairs(jobs) do
		local list = raw[job] or {}
		local pool = core and poolOf(job)
		if core and not (pool and L.CoreReward(job)) then list = {} end -- (no rolls there)
		-- read every equippable drop first, so tokens can borrow a track
		for _, e in ipairs(list) do
			e.it = GA.ReadItem(e.link)
			if not e.it and e.enc and TOKEN_ENC[e.enc] and isTierToken(e) then e.token = TOKEN_ENC[e.enc] end
		end
		local midIlvl, like = jobTrack(list)
		local bySource = {}
		-- how many of each place's items your rolls have won: all of them, and it starts over
		local all, gone = {}, {}
		if core then
			for _, e in ipairs(list) do
				if e.it and e.it.usable and not e.token then
					local k = job.kind == "raid" and e.enc or 0
					all[k] = (all[k] or 0) + 1
					if won[pool .. ":" .. e.itemID] then gone[k] = (gone[k] or 0) + 1 end
				end
			end
		end
		for _, e in ipairs(list) do
			local place = job.kind == "raid" and e.enc or 0
			local out = core and (gone[place] or 0) < (all[place] or 0) and won[pool .. ":" .. e.itemID]
			local cands = {}
			if out then -- (won before: can't come again)
			elseif core then
				if e.it and e.it.usable and not e.token then cands[1] = atRoll(e.it, job, e.enc) end
			elseif e.it and e.it.usable then
				cands[1] = job.kind == "dungeon" and atKeyLevel(e.it, job.key) or e.it
			elseif e.token and setID then
				local tokIlvl = plain(C_Item.GetDetailedItemLevelInfo(e.link))
				if not tokIlvl or tokIlvl < 100 then tokIlvl = midIlvl end
				for _, slot in ipairs(e.token == 0 and TIER_SLOTS or { e.token }) do
					local base = tierBase(setID, slot)
					if base and tokIlvl then cands[#cands + 1] = tokenCopy(base, tokIlvl, like, e.link) end
				end
			end
			if #cands > 0 then
				local entry = { link = e.link, it = cands[1], job = job, enc = e.enc, token = e.token ~= nil, gain = {} }
				for _, mode in ipairs(GA.MODES) do
					local bestG, bestSlot, bestPct, bestIt, bestSame
					for _, c in ipairs(cands) do
						local it = s.upgraded and GA.MaxedCopy(c) or c
						local own = c.id and mine[mode][c.id]
						local ownTop = own and ((s.upgraded and GA.MaxedCopy(own) or own).ilvl or 0)
						if not own or (it.ilvl or 0) > ownTop then
							-- fully upgraded: against your set fully upgraded too
							local g, slot, pct
							if s.upgraded then g, slot, pct = GA.GainForItemMaxed(it, mode)
							else g, slot, pct = GA.GainForItem(it, mode) end
							if g and (not bestG or g > bestG) then bestG, bestSlot, bestPct, bestIt, bestSame = g, slot, pct, c, own end
						end
						yieldIfLong()
					end
					if bestG then
						entry.gain[mode] = { g = bestG, slot = bestSlot, pct = bestPct, same = bestSame }
						if mode == GA.ViewMode() then entry.it = bestIt end
					end
				end
				-- (a roll can also give what you already have as good: that counts as nothing)
				if core or next(entry.gain) then
					if next(entry.gain) then items[#items + 1] = entry end
					-- dungeons drop from one shared table at the end; raids per boss
					local key = job.kind == "raid" and e.enc or 0
					local src = bySource[key]
					if not src then
						src = { job = job, enc = job.kind == "raid" and e.enc or nil, n = 0, up = {}, sum = {}, best = {}, won = gone[place] or 0 }
						if src.won >= (all[place] or 0) then src.won = 0 end
						bySource[key] = src
						sources[#sources + 1] = src
					end
					src.n = src.n + 1
					for mode, gm in pairs(entry.gain) do
						src.sum[mode] = (src.sum[mode] or 0) + math.max(0, gm.pct)
						if gm.g >= minGain then src.up[mode] = (src.up[mode] or 0) + 1 end
						if not src.best[mode] or gm.pct > src.best[mode].gain[mode].pct then src.best[mode] = entry end
					end
				end
			end
		end
	end
	-- names for raid bosses
	for _, src in ipairs(sources) do
		src.boss = src.enc and L.BossName(src.enc)
		if src.enc and not src.boss then
			for _, b in ipairs(src.job.bosses or {}) do if b.enc == src.enc then src.boss = b.name end end
		end
		src.avg = {}
		for _, mode in ipairs(GA.MODES) do src.avg[mode] = (src.sum[mode] or 0) / math.max(1, src.n) end
	end
	for _, e in ipairs(items) do
		e.boss = L.BossName(e.enc)
		if not e.boss then
			for _, b in ipairs(e.job.bosses or {}) do if b.enc == e.enc then e.boss = b.name end end
		end
	end
	-- boss names the list didn't have: ask by encounter
	for _, job in ipairs(jobs) do
		for _, b in ipairs(job.bosses or {}) do
			if not b.name then b.name = L.BossName(b.enc) end
		end
	end
	return items, sources
end
local function scoreAll()
	local items, sources = scorePass(false)
	local coreItems, coreSources = {}, {}
	if L.Settings().core then coreItems, coreSources = scorePass(true) end
	L.items, L.sources, L.coreItems, L.coreSources = items, sources, coreItems, coreSources
end

scoreFrame:SetScript("OnUpdate", function(self)
	if not scorer then self:Hide() return end
	-- in a fight too, but in half the time a frame (2 ms)
	sliceStart = debugprofilestop() - (InCombatLockdown() and SLICE_MS / 2 or 0)
	local ok, err = coroutine.resume(scorer)
	if not ok then
		scorer = nil
		self:Hide()
		L.state = "ready"
		L.scoreErr = tostring(err)
		if GA.OnLootReady then pcall(GA.OnLootReady) end -- (else the window keeps its last message)
		geterrorhandler()(err)
		return
	end
	if coroutine.status(scorer) == "dead" then
		scorer = nil
		self:Hide()
		L.state = "ready"
		if GA.OnLootReady then pcall(GA.OnLootReady) end
	end
end)

function startScore()
	local _, all = GA.Result()
	if not (all and next(all)) then
		-- the sets aren't solved yet: try again shortly
		L.state = "scoring"
		C_Timer.After(1, function() if L.state == "scoring" and not scorer then startScore() end end)
		return
	end
	scoreSig = { all = all, upgraded = L.Settings().upgraded and true or false, core = L.Settings().core and true or false, view = GA.ViewMode() }
	L.state = "scoring"
	L.scoreErr = nil
	scorer = coroutine.create(scoreAll)
	scoreFrame:Show()
	if GA.OnLootReady then pcall(GA.OnLootReady) end -- (the window drops "waiting")
end

-- instances whose loot couldn't be read: { job, ... }
function L.Problems()
	local out = {}
	if L.state ~= "ready" then return out end
	for _, job in ipairs(jobs) do if job.problem or job.err then out[#out + 1] = job end end
	return out
end

-- /varuz gear loot: where the loot list stands, job by job
function L.Status()
	local P = "|cff33ff99GearAdvisor|r: "
	local store = tplStore()
	print(P .. ("loot: %s, pass %d, %d jobs%s"):format(L.state, tries, #jobs, L.scoreErr and (", scoring error: " .. L.scoreErr) or ""))
	for _, job in ipairs(jobs) do
		local tpl = store[tplKey(job)]
		local bits = {}
		bits[#bits + 1] = tpl and "item level stored" or "|cffffd100item level not read yet|r"
		bits[#bits + 1] = raw[job] and (#raw[job] .. " items") or "not read"
		if job.missing then bits[#bits + 1] = "|cffffd100items still loading|r" end
		if job.problem then bits[#bits + 1] = "|cffffd100" .. (job.problem == "none" and "the Guide has no such difficulty" or "the Guide gave no items") .. "|r" end
		if job.waitGuide then bits[#bits + 1] = "|cffffd100waiting for combat / the Guide to close|r" end
		if job.err then bits[#bits + 1] = "|cffff4040error: " .. job.err .. "|r" end
		print(("  %s %s: %s"):format(job.name, L.Level(job), table.concat(bits, ", ")))
	end
end

-- The window asks for this when it shows the view: reads the Guide again if
-- the settings or your spec changed, scores again if your sets changed.
function L.Request(force)
	if not GA.Profile() then L.state = "noprofile" return end
	if force or readSig ~= settingsSig() then startRead() return end
	if reader:IsShown() then return end
	if scorer then return end
	-- an instance that couldn't be read gets another go now and then
	if GetTime() - lastRead > 60 then
		for _, job in ipairs(L.Problems()) do if job.problem == "partial" then startRead() return end end
	end
	local _, all = GA.Result()
	local s = L.Settings()
	if not scoreSig or scoreSig.all ~= all or scoreSig.upgraded ~= (s.upgraded and true or false) or scoreSig.core ~= (s.core and true or false) or scoreSig.view ~= GA.ViewMode() then
		if all and next(all) then startScore() end
	end
end

-- a boss's name from its encounter ID (nil if the Guide doesn't know it)
function L.BossName(enc)
	if not (enc and enc ~= 0 and EJ_GetEncounterInfo) then return nil end
	local ok, name = pcall(EJ_GetEncounterInfo, enc)
	return ok and plain(name) or nil
end

-- a drop's place: "Murder Row" / "The Venomous Abyss: Vashnik"
-- (Mythic+ loot comes from the end-of-run chest, so a dungeon is just its name)
function L.Where(e)
	if e.job.kind == "dungeon" then return e.job.name end
	return e.job.name .. ((e.boss and (": " .. e.boss)) or "")
end
-- "+10" / "Heroic"
function L.Level(job)
	if job.kind == "dungeon" then return job.key == 0 and "Mythic 0" or ("+" .. job.key) end
	return L.DIFF_NAME[job.gotDiff or job.diff] or "?"
end

-- A dungeon drop's gain as if it dropped from your key (the Adventure Guide
-- only lists dungeon loot at Mythic 0). { st = {g, slot, pct}, aoe = ... }, it
function L.GainAtKey(link, key)
	if not GA.Profile() or InCombatLockdown() then return nil end
	GA.Result()
	local it = GA.ReadItem(link)
	if not (it and it.usable) then return nil, it end
	local c = atKeyLevel(it, key)
	local out = {}
	for _, mode in ipairs(GA.MODES) do
		local g, slot, pct = GA.GainForItem(c, mode)
		if g then out[mode] = { g = g, slot = slot, pct = pct } end
	end
	if not next(out) then return nil, it end
	return out, it
end

-- Open the Adventure Guide at an instance (and boss). (Its dungeon loot
-- shows Mythic 0 item levels; GearAdvisor's gains there use your key.)
function L.OpenGuide(job, enc)
	-- (the Guide can't be loaded or opened by an addon in a fight)
	if InCombatLockdown() then
		print("|cff33ff99GearAdvisor|r: the Adventure Guide can't be opened in combat.")
		return
	end
	if not EncounterJournal and C_AddOns and C_AddOns.LoadAddOn then pcall(C_AddOns.LoadAddOn, "Blizzard_EncounterJournal") end
	if job.kind == "dungeon" and C_EncounterJournal.SetPreviewMythicPlusLevel then
		pcall(C_EncounterJournal.SetPreviewMythicPlusLevel, job.key or 0)
	end
	if EncounterJournal_OpenJournal then
		pcall(EncounterJournal_OpenJournal, job.gotDiff or job.diff, job.ej, enc)
	end
end

-- a new spec has other loot: read the Guide again next time
local evf = CreateFrame("Frame")
pcall(evf.RegisterEvent, evf, "PLAYER_SPECIALIZATION_CHANGED")
evf:SetScript("OnEvent", function() readSig = nil end)

if ns.PerfWrap then
	reader:SetScript("OnUpdate", ns.PerfWrap("GearAdvisor loot read", reader:GetScript("OnUpdate")))
	scoreFrame:SetScript("OnUpdate", ns.PerfWrap("GearAdvisor loot score", scoreFrame:GetScript("OnUpdate")))
end
