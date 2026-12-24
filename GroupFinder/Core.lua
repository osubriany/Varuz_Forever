-- Varuz Forever, group finder: reads the groups your search found and ranks them for you.
--
-- Each group gets a match number (0-100) from what you're after (gear, Mythic+ score or
-- a quick start): what its loot is worth to you (from GearAdvisor), how much rating the
-- dungeon still has for you, its leader, who's in it, how full it is and how old.
--
--   * The game's own finder does the searching: addons aren't allowed to. Its list is
--     only read, never changed.
--   * A group's title is locked by the game: it can be shown but not read, so the key
--     level in it can't be filtered on.
--   * During a boss fight or a key the game hides the groups from addons.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("GroupFinder") -- timed under /varuz perf deep
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if v == nil or isSecret(v) then return nil end return v end
local function num(v) v = plain(v) return type(v) == "number" and v or nil end
local function tbl(v)
	if v == nil or isSecret(v) or type(v) ~= "table" then return nil end
	if canaccesstable and not canaccesstable(v) then return nil end
	return v
end

local GF = {}
ns.GroupFinder = GF
function GF.On() return ns.F("groupFinder") end

local DUNGEON, RAID = 2, 3 -- the finder's categories
GF.DUNGEON, GF.RAID = DUNGEON, RAID
local LUST = { SHAMAN = true, MAGE = true, EVOKER = true, HUNTER = true }
local BREZ = { DRUID = true, DEATHKNIGHT = true, WARLOCK = true, PALADIN = true }
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER" }

---------------------------------------------------------------------------
-- Settings: VaruzForeverDB.groupFinder
---------------------------------------------------------------------------
GF.GOALS = { "gear", "score", "quick" }
GF.GOAL_NAME = { gear = "Gear", score = "Score", quick = "Quick start" }
GF.SORTS = { "match", "new", "leader", "full" }
GF.SORT_NAME = { match = "Best match", new = "Newest", leader = "Leader score", full = "Fullest" }
function GF.DB()
	local db = VaruzForeverDB.groupFinder
	if not db then
		db = { goal = "gear", sort = "match", room = true }
		VaruzForeverDB.groupFinder = db
	end
	db.picks = db.picks or {}
	return db
end
local function charKey() return (plain(UnitName("player")) or "?") .. "-" .. (GetRealmName() or "?") end
-- the dungeons picked to look for, by the finder's group ID (kept per character)
function GF.Picks()
	local db, k = GF.DB(), charKey()
	db.picks[k] = db.picks[k] or {}
	return db.picks[k]
end

-- What to weigh, by goal. A part that can't be told is left out and the rest share its weight.
local WEIGHTS = {
	gear = { up = 38, rating = 4, reach = 16, leader = 8, comp = 15, full = 10, fresh = 9 },
	score = { up = 4, rating = 34, reach = 18, leader = 12, comp = 16, full = 7, fresh = 9 },
	quick = { up = 8, rating = 4, reach = 10, leader = 5, comp = 20, full = 33, fresh = 20 },
}

---------------------------------------------------------------------------
-- You
---------------------------------------------------------------------------
local function mySpecRole()
	local s = safe(C_SpecializationInfo and C_SpecializationInfo.GetSpecialization or GetSpecialization)
	return s and plain(safe(GetSpecializationRole, s)) or "DAMAGER"
end
-- the roles you'd sign up as: those ticked in the game's finder that you can play
function GF.MyRoles()
	local canT, canH, canD = safe(C_LFGList.GetAvailableRoles)
	local _, t, h, d = safe(GetLFGRoles)
	local r = { TANK = (canT and t) and true or false, HEALER = (canH and h) and true or false, DAMAGER = (canD and d) and true or false }
	if not (r.TANK or r.HEALER or r.DAMAGER) then r[mySpecRole()] = true end
	return r
end

local function sameName(a, b)
	if type(a) ~= "string" or type(b) ~= "string" then return false end
	a, b = a:lower():gsub("[%s%p]", ""), b:lower():gsub("[%s%p]", "")
	return a ~= "" and a == b
end

local me = { party = { n = 0 }, lock = {}, ilvl = 0, reach = 2 }
GF.me = me

-- your party besides you: { n, roles, lust, brez }
local function readParty()
	local p = { n = 0, TANK = 0, HEALER = 0, DAMAGER = 0 }
	if IsInGroup() and not IsInRaid() then
		for i = 1, 4 do
			local u = "party" .. i
			if UnitExists(u) then
				p.n = p.n + 1
				local role = plain(UnitGroupRolesAssigned(u))
				if p[role or ""] then p[role] = p[role] + 1 end
				local class = plain((select(2, UnitClass(u))))
				if class then p.lust, p.brez = p.lust or LUST[class], p.brez or BREZ[class] end
			end
		end
	end
	return p
end

-- raid bosses you've already killed this week: [mapID .. ":" .. difficulty] = { [name] = true, n = }
local function readLockouts()
	local out = {}
	for i = 1, num(safe(GetNumSavedInstances)) or 0 do
		local r = { safe(GetSavedInstanceInfo, i) }
		local diff, locked, extended, bosses, map = num(r[4]), plain(r[5]), plain(r[6]), num(r[11]), num(r[14])
		if map and diff and (locked or extended) then
			local dead = { n = 0 }
			for b = 1, bosses or 0 do
				local name, _, killed = safe(GetSavedInstanceEncounterInfo, i, b)
				name = plain(name)
				if name and plain(killed) then dead[name] = true dead.n = dead.n + 1 end
			end
			out[map .. ":" .. diff] = dead
		end
	end
	return out
end

local function readMe()
	me.class = plain((select(2, UnitClass("player"))))
	me.roles = GF.MyRoles()
	me.party = readParty()
	me.lock = readLockouts()
	me.score = num(safe(C_ChallengeMode and C_ChallengeMode.GetOverallDungeonScore)) or 0
	me.ilvl = num(select(2, safe(GetAverageItemLevel))) or 0
	me.lust = LUST[me.class or ""] or me.party.lust
	me.brez = BREZ[me.class or ""] or me.party.brez
end

---------------------------------------------------------------------------
-- What key level is realistic for you, and what timing it would add
--
-- All estimates, meant to be sensible rather than exact:
--   * A timed key's score: 125, 15 a level, and 15 more at +4, +7, +10 and +12. Your
--     own timed keys then shift that, so it follows the season's real numbers.
--   * Your gear: up to the key whose loot is about 6 item levels above what you wear.
--   * Your history: at most one level over your highest timed key, and in one dungeon
--     two over your best there, or just under what you usually time if that's higher. A key that ran over time is tried again.
---------------------------------------------------------------------------
local shift = 0
local function baseScore(lvl)
	return 125 + 15 * lvl + (lvl >= 4 and 15 or 0) + (lvl >= 7 and 15 or 0) + (lvl >= 10 and 15 or 0) + (lvl >= 12 and 15 or 0)
end
function GF.RunScore(lvl) return baseScore(lvl) + shift end
-- the key level a rating stands for, with all eight dungeons timed at it
function GF.LevelOf(rating)
	local each, lvl = rating / 8, 0
	for k = 2, 30 do if GF.RunScore(k) <= each + 5 then lvl = k end end
	return lvl
end
local DROPS = { { 2, 295 }, { 4, 298 }, { 6, 305 }, { 8, 308 }, { 10, 311 } } -- end-of-run loot by key level
function GF.GearLevel(ilvl)
	local aim, lvl = ilvl + 6, 2
	for _, d in ipairs(DROPS) do if aim >= d[2] then lvl = d[1] end end
	if lvl == 10 then lvl = 10 + math.floor((aim - 311) / 2) end
	return lvl
end
-- fills in, per dungeon ({ level, timed, timedLevel, score }): aim (key level) and gain (points)
local function planKeys(list)
	local offs, high, levels = {}, 0, {}
	for _, b in ipairs(list) do
		if (b.timedLevel or 0) > 0 then
			high = math.max(high, b.timedLevel)
			levels[#levels + 1] = b.timedLevel
			if b.timedScore > 0 then offs[#offs + 1] = b.timedScore - baseScore(b.timedLevel) end
		end
	end
	table.sort(offs) table.sort(levels)
	shift = offs[math.ceil(#offs / 2)] or 0
	local usual = levels[math.ceil(#levels / 2)]
	local gear = GF.GearLevel(me.ilvl)
	me.high = high
	-- no keys timed yet: start two levels under what the gear could do
	me.reach = high > 0 and (gear >= high - 1 and high + 1 or high) or math.max(2, math.min(gear - 2, 10))
	for _, b in ipairs(list) do
		local t, best = b.timedLevel or 0, b.level or 0
		if best > t and best > 0 then b.aim = math.min(best, me.reach) -- ran over time: the same again
		elseif t > 0 then b.aim = math.min(math.max(t + 2, (usual or 0) - 1), me.reach)
		else b.aim = math.min(me.reach, usual or me.reach) end
		b.aim = math.max(2, b.aim)
		b.gain = math.max(0, math.floor(GF.RunScore(b.aim) - (b.score or 0) + 0.5))
	end
end

---------------------------------------------------------------------------
-- What loot is worth to you, from GearAdvisor
---------------------------------------------------------------------------
local function loot() return ns.GearAdvisor and ns.GearAdvisor.Loot end
local function mode() return ns.GearAdvisor.ViewMode() end

-- the map an Adventure Guide instance is on
local mapOf = {}
local function guideMap(ej)
	if mapOf[ej] == nil then
		local r = { safe(EJ_GetInstanceInfo, ej) }
		mapOf[ej] = num(r[10]) or false
	end
	return mapOf[ej] or nil
end

-- one line about where the loot values stand (nil: they're ready)
function GF.LootNote()
	local L = loot()
	if not L then return "GearAdvisor is off: ranked without gear upgrades." end
	if not ns.GearAdvisor.Profile() then return "GearAdvisor doesn't know this spec yet: ranked without gear upgrades." end
	if L.state ~= "ready" then return "Working out which loot is an upgrade..." end
	return nil
end

-- loot sources: byMap[map] = source (dungeon), raids[map] = { diff, bosses = { source... } }
local worth = { list = {}, raids = {} }
GF.worth = worth
local function readWorth()
	worth.list, worth.raids, worth.topDungeon = {}, {}, 0
	local L = loot()
	if not L or not ns.GearAdvisor.Profile() then return end
	worth.key = L.Settings().key
	local m = mode()
	for _, src in ipairs(L.sources or {}) do
		local job = src.job
		local v = { name = job.name, map = guideMap(job.ej), avg = src.avg and src.avg[m] or 0, ups = src.up and src.up[m] or 0,
			best = src.best and src.best[m], job = job, enc = src.enc, boss = src.boss }
		if job.kind == "dungeon" then
			worth.list[#worth.list + 1] = v
			worth.topDungeon = math.max(worth.topDungeon, v.avg)
		elseif src.enc then
			local r = worth.raids[job.name]
			if not r then
				r = { name = job.name, map = v.map, diff = job.gotDiff or job.diff, bosses = {}, sum = 0, n = 0 }
				worth.raids[job.name] = r
			end
			r.bosses[#r.bosses + 1] = v
			r.sum = r.sum + v.avg
		end
	end
	for _, r in pairs(worth.raids) do table.sort(r.bosses, function(a, b) return a.avg > b.avg end) end
end
local function dungeonWorth(map, name)
	for _, v in ipairs(worth.list) do if sameName(v.name, name) then return v end end
	for _, v in ipairs(worth.list) do if map and v.map == map then return v end end
end
local function raidWorth(map, name)
	for _, r in pairs(worth.raids) do if (map and r.map == map) or sameName(r.name, name) then return r end end
end

---------------------------------------------------------------------------
-- This season's dungeons: what each is worth, and your best key there
---------------------------------------------------------------------------
local targets, bests = {}, {}
local function readBests()
	bests = {}
	for _, cm in ipairs(tbl(safe(C_ChallengeMode and C_ChallengeMode.GetMapTable)) or {}) do
		local name = plain((safe(C_ChallengeMode.GetMapUIInfo, cm)))
		local timed, over = safe(C_MythicPlus and C_MythicPlus.GetSeasonBestForMap, cm)
		timed, over = tbl(timed), tbl(over)
		local tl, ol = timed and num(timed.level) or 0, over and num(over.level) or 0
		local ts = timed and num(timed.dungeonScore) or 0
		if name then
			bests[#bests + 1] = { name = name, level = math.max(tl, ol), timedLevel = tl, timedScore = ts, timed = tl >= ol and tl > 0,
				score = math.max(ts, over and num(over.dungeonScore) or 0) }
		end
	end
	planKeys(bests)
end
-- "Auto": GearAdvisor's key level follows what's realistic for you. Changing it by hand
-- (here or in GearAdvisor) turns that off.
local function autoKey()
	local L, db = loot(), GF.DB()
	if not L or not ns.GearAdvisor.Profile() or db.autoKey == false then return end
	local s, k = L.Settings(), charKey()
	if (s.key or -1) < 0 then return end -- (keys turned off in GearAdvisor)
	db.autoSet = db.autoSet or {}
	if db.autoSet[k] and db.autoSet[k] ~= s.key then db.autoKey = false return end
	local want = math.max(2, L.KeyStep(me.reach))
	db.autoSet[k] = want
	if s.key ~= want then L.Set("key", want) end
end
local function readTargets()
	targets = {}
	local topGear = 0
	local E = Enum and Enum.LFGListFilter
	local ids = E and tbl(safe(C_LFGList.GetAvailableActivityGroups, DUNGEON, bit.bor(E.CurrentSeason or 0, E.PvE or 0))) or {}
	local topGain, key = 0, worth.key or 0
	for _, b in ipairs(bests) do topGain = math.max(topGain, b.gain) end
	for _, id in ipairs(ids) do
		local name = plain((safe(C_LFGList.GetActivityGroupInfo, id)))
		if type(name) == "string" then
			local t = { id = id, name = name, worth = dungeonWorth(nil, name) }
			for _, b in ipairs(bests) do
				if sameName(b.name, name) then
					t.level, t.timed, t.score, t.aim, t.gain = b.level, b.timed, b.score, b.aim, b.gain
					t.rating = topGain > 0 and b.gain / topGain or 0
				end
			end
			-- loot from a key above what's realistic for you here counts for less
			t.gearRank = (t.worth and t.worth.avg or 0) * (t.aim and key > t.aim and math.max(0.4, 1 - 0.08 * (key - t.aim)) or 1)
			topGear = math.max(topGear, t.gearRank)
			targets[#targets + 1] = t
		end
	end
	local goal = GF.DB().goal
	local function rank(t)
		if goal == "score" then return (t.rating or 0) * 1000 + (t.worth and t.worth.avg or 0) end
		return t.gearRank * 1000 + (t.rating or 0)
	end
	for _, t in ipairs(targets) do t.gearShare = topGear > 0 and t.gearRank / topGear or 0 end
	table.sort(targets, function(a, b)
		local x, y = rank(a), rank(b)
		if x ~= y then return x > y end
		return a.name < b.name
	end)
end
function GF.Targets() return targets end
local function targetFor(groupID)
	for _, t in ipairs(targets) do if t.id == groupID then return t end end
end
---------------------------------------------------------------------------
-- What to type in the game's search box. Addons can't read the key level in a title,
-- but the game's own search can: "8-10" finds groups for +8 to +10.
---------------------------------------------------------------------------
local WIDEST = 3
local function rangeText(lo, hi)
	lo = math.max(2, math.min(lo, hi))
	return lo .. "-" .. hi, lo, hi
end
-- one dungeon: from the lowest key that would add score, up to a realistic one
function GF.DungeonRange(t)
	if not t.aim then return nil end
	local lo = t.aim
	while lo > 2 and t.aim - lo < WIDEST and GF.RunScore(lo - 1) > (t.score or 0) do lo = lo - 1 end
	return rangeText(lo, t.aim)
end
-- for what you're after: "8-10", and why. Goes by the dungeons you picked, if any.
function GF.SearchRange()
	local goal, picks = GF.DB().goal, GF.Picks()
	local use = {}
	for _, t in ipairs(targets) do if picks[t.id] and t.aim then use[#use + 1] = t end end
	local picked = #use > 0
	if goal == "score" then
		-- none picked: the three with the most to gain
		if not picked then
			for _, t in ipairs(targets) do if t.aim and (t.gain or 0) > 0 and #use < 3 then use[#use + 1] = t end end
		end
		local lo, hi
		for _, t in ipairs(use) do lo, hi = math.min(lo or t.aim, t.aim), math.max(hi or t.aim, t.aim) end
		if hi then
			if #use == 1 then return GF.DungeonRange(use[1]), "keys that raise your score" end
			return rangeText(math.max(lo, hi - WIDEST), hi), "keys that raise your score"
		end
		return rangeText(me.reach - 1, me.reach), "your level"
	end
	local hi = me.reach
	if picked then
		hi = 2
		for _, t in ipairs(use) do hi = math.max(hi, t.aim) end
	end
	local L = loot()
	if goal == "gear" and L and ns.GearAdvisor.Profile() and (L.Settings().key or -1) >= 2 then
		local key = L.Settings().key
		-- a loot level you chose yourself: from there up to what's realistic
		if GF.DB().autoKey == false then return rangeText(key, math.min(math.max(key, hi), key + WIDEST)), "loot at the level you chose" end
		return rangeText(math.max(L.KeyStep(math.max(2, hi - 1)), hi - WIDEST), hi), "the best loot within your reach"
	end
	return rangeText(hi - WIDEST, hi), "your level"
end
-- raid bosses worth going for, best first: the raid bosses GearAdvisor scored, less those you've killed
function GF.RaidBosses()
	local out, diff = {}, nil
	for _, r in pairs(worth.raids) do
		local dead = r.map and me.lock[r.map .. ":" .. (r.diff or 0)]
		diff = r.diff
		for _, b in ipairs(r.bosses) do
			out[#out + 1] = { name = b.boss or "?", raid = r.name, worth = b, dead = dead and b.boss and dead[b.boss] or false }
		end
	end
	table.sort(out, function(a, b)
		if a.dead ~= b.dead then return not a.dead end
		if a.worth.avg ~= b.worth.avg then return a.worth.avg > b.worth.avg end
		return a.name < b.name
	end)
	return out, diff
end

---------------------------------------------------------------------------
-- Reading one group
---------------------------------------------------------------------------
local activities = {}
local function activity(id)
	local a = activities[id]
	if a then return a end
	local t = tbl(safe(C_LFGList.GetActivityInfoTable, id))
	if not t then return nil end
	a = { id = id, cat = num(t.categoryID), group = num(t.groupFinderActivityGroupID), map = num(t.mapID), full = plain(t.fullName) or "?",
		max = num(t.maxNumPlayers) or 0, mplus = plain(t.isMythicPlusActivity) and true or false,
		diff = num(t.redirectedDifficultyID) or 0 }
	if a.diff == 0 then a.diff = num(t.difficultyID) or 0 end
	if a.max == 0 then a.max = a.cat == RAID and 30 or 5 end
	a.name = a.group and plain((safe(C_LFGList.GetActivityGroupInfo, a.group))) or a.full
	activities[id] = a
	return a
end

-- groups that turned you down, by their party (this session)
local declined, hidden, seen = {}, {}, {}
GF.declined, GF.hidden = declined, hidden
local LOST = { declined = true, declined_full = true, declined_delisted = true, timedout = true, failed = true, invitedeclined = true }

local function raiderIO(name, map, diff)
	if not (name and RaiderIO and RaiderIO.GetProfile) then return nil end
	local n, realm = name:match("^([^%-]+)%-(.+)$")
	local p = tbl(safe(RaiderIO.GetProfile, n or name, realm or (GetNormalizedRealmName and GetNormalizedRealmName())))
	local rp = p and tbl(p.raidProfile)
	local want = ({ [14] = 1, [15] = 2, [16] = 3 })[diff or 0]
	local bestText, bestDiff
	for _, pr in pairs(rp and tbl(rp.progress) or {}) do
		local raid = tbl(pr.raid)
		local maps = raid and tbl(raid.dungeon) and tbl(raid.dungeon.instance_map_ids) or {}
		local here = raid and map and raid.mapId == map
		for _, m in pairs(maps) do if m == map then here = true end end
		if here and pr.difficulty and pr.difficulty >= (want or 1) and (not bestDiff or pr.difficulty > bestDiff) then
			bestDiff = pr.difficulty
			bestText = ("%d/%d %s"):format(pr.progressCount or 0, raid.bossCount or 0, ({ "Normal", "Heroic", "Mythic" })[pr.difficulty] or "")
		end
	end
	return bestText
end

-- does everyone fit: you in one of your roles, and your party in theirs?
local function roomFor(g)
	local left = { TANK = g.leftT, HEALER = g.leftH, DAMAGER = g.leftD }
	if g.n + 1 + me.party.n > g.act.max then return false end
	for role, n in pairs(left) do
		local mine = me.party[role] or 0
		if mine > 0 then
			if n < mine then return false end
			left[role] = n - mine
		end
	end
	if left.TANK == nil and left.HEALER == nil and left.DAMAGER == nil then return true end
	for role, mine in pairs(me.roles) do if mine and (left[role] == nil or left[role] > 0) then return true end end
	return false
end

-- About which key level a group is running. The title says it, but the game locks the
-- title, so this goes by the leader's score, their best timed key in this dungeon and
-- the score they ask for. A leader's own level says little about a low key, so it's
-- used to spot groups far above you, not to be exact.
local FAR = 3 -- this many levels over your aim is too far
local function guessLevel(g)
	if not g.act.mplus then return end
	local lvl = math.max(GF.LevelOf(g.leaderScore), g.needScore > 0 and GF.LevelOf(g.needScore) or 0, g.leaderTimed and g.leaderKey or 0)
	if lvl < 2 then return end
	g.level = lvl
	g.aim = g.target and g.target.aim or me.reach
	g.tooHigh = lvl > g.aim + FAR
end

-- a group as plain facts; nil when it's gone or the game hides it
function GF.Read(id)
	local info = tbl(safe(C_LFGList.GetSearchResultInfo, id))
	local acts = info and tbl(info.activityIDs)
	local act = acts and num(acts[1])
	act = act and activity(act)
	if not act then return nil end
	local g = { id = id, act = act, title = info.name, censored = plain(info.censored) and true or false, guid = plain(info.partyGUID),
		n = num(info.numMembers) or 1, readAt = GetTime(), age = num(info.age) or 0, delisted = plain(info.isDelisted) and true or false,
		leader = plain(info.leaderName), leaderScore = num(info.leaderOverallDungeonScore) or 0, needScore = num(info.requiredDungeonScore) or 0,
		needIlvl = num(info.requiredItemLevel) or 0, auto = plain(info.autoAccept) and true or false,
		friends = (num(info.numBNetFriends) or 0) + (num(info.numCharFriends) or 0) + (num(info.numGuildMates) or 0) }
	if g.leader == "" then g.leader = nil end
	local runs = tbl(info.leaderDungeonScoreInfo)
	local run = runs and tbl(runs[1])
	if run then g.leaderKey, g.leaderTimed = num(run.bestRunLevel), plain(run.finishedSuccess) and true or false end
	if g.leaderKey == 0 then g.leaderKey = nil end

	local c = tbl(safe(C_LFGList.GetSearchResultMemberCounts, id)) or {}
	g.tanks, g.healers = num(c.TANK) or 0, num(c.HEALER) or 0
	g.dps = (num(c.DAMAGER) or 0) + (num(c.NOROLE) or 0)
	g.leftT, g.leftH, g.leftD = num(c.TANK_REMAINING), num(c.HEALER_REMAINING), num(c.DAMAGER_REMAINING)
	for _, class in ipairs(CLASSES) do
		if (num(c[class]) or 0) > 0 then g.lust, g.brez = g.lust or LUST[class], g.brez or BREZ[class] end
	end
	if act.max <= 5 then
		g.who = {}
		for i = 1, g.n do
			local p = tbl(safe(C_LFGList.GetSearchResultPlayerInfo, id, i))
			if p then
				local class = plain(p.classFilename)
				g.who[#g.who + 1] = { class = class, role = plain(p.assignedRole) or "DAMAGER", spec = plain(p.specName), leader = plain(p.isLeader) }
				if class then g.lust, g.brez = g.lust or LUST[class], g.brez or BREZ[class] end
				if plain(p.isLeaver) then g.leavers = (g.leavers or 0) + 1 end
			end
		end
		local order = { TANK = 1, HEALER = 2, DAMAGER = 3 }
		for i, w in ipairs(g.who) do w.i = i end
		table.sort(g.who, function(a, b)
			local x, y = order[a.role] or 4, order[b.role] or 4
			if x ~= y then return x < y end
			return a.i < b.i
		end)
	else
		g.progress = raiderIO(g.leader, act.map, act.diff)
	end
	g.room = roomFor(g)

	-- your sign-up
	local _, status, pending, left = safe(C_LFGList.GetApplicationInfo, id)
	status, pending = plain(status) or "none", plain(pending)
	g.status = pending and "pending" or status
	g.applied = g.status == "applied" or g.status == "pending" or g.status == "invited"
	if g.applied and num(left) then g.expires = GetTime() + left end
	g.declined = LOST[status] or (g.guid and declined[g.guid]) or false

	-- the loot
	if act.cat == RAID then
		local r = raidWorth(act.map, act.name)
		g.killed = {}
		for _, name in ipairs(tbl(safe(C_LFGList.GetSearchResultEncounterInfo, id)) or {}) do
			if plain(name) then g.killed[#g.killed + 1] = name g.killed[name] = true end
		end
		local dead = act.map and me.lock[act.map .. ":" .. act.diff]
		g.saved = dead and dead.n or 0
		if r and r.diff == act.diff then
			g.raid = r
			g.upsLeft, g.up, g.bosses = 0, 0, {}
			for _, b in ipairs(r.bosses) do
				if not (b.boss and (g.killed[b.boss] or (dead and dead[b.boss]))) then
					g.up, g.upsLeft = g.up + b.avg, g.upsLeft + b.ups
					g.bosses[#g.bosses + 1] = b
				end
			end
			g.upShare = r.sum > 0 and g.up / r.sum or 0
		end
	else
		local t = act.group and targetFor(act.group)
		g.target = t
		-- GearAdvisor scores the loot at a key level: only keys (or Mythic 0) are comparable
		local w = t and t.worth or dungeonWorth(act.map, act.name)
		if w and ((act.mplus and (worth.key or 0) > 0) or (act.diff == 23 and worth.key == 0)) then
			g.loot, g.up, g.upsLeft = w, w.avg, w.ups
			g.upShare = t and t.gearShare or worth.topDungeon > 0 and w.avg / worth.topDungeon or 0
		end
	end
	guessLevel(g)
	return g
end
function GF.Age(g) return g.age + (GetTime() - g.readAt) end

---------------------------------------------------------------------------
-- The match number. parts: { {label, share 0-1, points, text} ... } for the tooltip
---------------------------------------------------------------------------
local function clamp(v) return v < 0 and 0 or v > 1 and 1 or v end
function GF.Score(g, goal)
	local W = WEIGHTS[goal or GF.DB().goal] or WEIGHTS.gear
	local parts, sum, weight = {}, 0, 0
	local function add(key, label, share, text)
		if share == nil then return end
		share = clamp(share)
		parts[#parts + 1] = { label = label, share = share, points = share * W[key], weight = W[key], text = text }
		sum, weight = sum + share * W[key], weight + W[key]
	end
	local raid = g.act.cat == RAID
	add("up", "Gear upgrades", g.upShare, g.upShare and (raid and ("%d upgrades on %d bosses left"):format(g.upsLeft, #g.bosses) or ("%d upgrades, +%.2f%% an average drop"):format(g.upsLeft, g.up)))
	if g.act.mplus then
		local t = g.target
		add("rating", "Score to gain", t and t.rating, t and t.gain and (t.gain > 0 and ("about +%d for timing a +%d"):format(t.gain, t.aim) or "nothing at a level that's realistic for you"))
		if g.level then
			local over = g.level - g.aim
			add("reach", "Within your reach", over > 1 and 1 - (over - 1) * 0.25 or over < -3 and 0.6 or 1, ("the leader runs about +%d, a good level for you here is +%d"):format(g.level, g.aim))
		end
		local text = ("leader's score %d"):format(g.leaderScore)
		if g.leaderKey then text = text .. (", best here +%d%s"):format(g.leaderKey, g.leaderTimed and "" or " over time") end
		-- as good as you is full marks: far above you isn't better, they'll want more than you have
		add("leader", "Leader", g.leaderScore > 0 and (me.score > 0 and (g.leaderScore / me.score - 0.5) / 0.5 or 0.7) or 0.15, text)
	elseif raid and g.progress then
		local d, n = g.progress:match("^(%d+)/(%d+)")
		add("leader", "Leader", tonumber(n) and tonumber(n) > 0 and tonumber(d) / tonumber(n) or 0, "leader has " .. g.progress)
	end
	-- who's in it, counting you and your party
	local r = me.roles or {}
	local tank = g.tanks > 0 or (me.party.TANK or 0) > 0 or (r.TANK and (g.leftT or 0) > 0)
	local healer = g.healers > 0 or (me.party.HEALER or 0) > 0 or (r.HEALER and (g.leftH or 0) > 0)
	local lust, brez = g.lust or me.lust, g.brez or me.brez
	local missing = {}
	if not tank then missing[#missing + 1] = "a tank" end
	if not healer then missing[#missing + 1] = "a healer" end
	if not lust then missing[#missing + 1] = "Bloodlust" end
	if not brez then missing[#missing + 1] = "a battle rez" end
	add("comp", "Who's in it", (tank and 0.35 or 0) + (healer and 0.35 or 0) + (lust and 0.18 or 0) + (brez and 0.12 or 0),
		#missing == 0 and "nothing missing, with you" or ("still needs " .. table.concat(missing, ", ")))
	local size = math.min(g.act.max, raid and 20 or 5)
	add("full", "Close to starting", g.n / math.max(1, size - 1), ("%d of %d players"):format(g.n, g.act.max))
	local mins = GF.Age(g) / 60
	add("fresh", "Listed", 1 - (mins - 3) / 37, mins < 1 and "just now" or ("%d min ago"):format(mins))
	local total = weight > 0 and sum / weight * 100 or 0
	local notes = {}
	local function note(points, text) total = total + points notes[#notes + 1] = { points = points, text = text } end
	if g.friends > 0 then note(8, "A friend or guildmate is in it") end
	if (g.leavers or 0) > 0 then note(-10, "Someone in it is marked for leaving keys early") end
	if raid and g.act.diff == 16 and (g.saved or 0) > 0 then note(-25, "You're saved to a Mythic raid this week: check it's the same one") end
	if g.tooHigh then note(-30, "Probably far above your level") end
	if g.needScore > (me.score or 0) and g.act.mplus then note(-25, ("Asks for a score of %d"):format(g.needScore)) end
	if g.needIlvl > 0 and me.ilvl > 0 and g.needIlvl > me.ilvl then note(-25, ("Asks for item level %d, you're %d"):format(g.needIlvl, me.ilvl)) end
	if not g.room then note(-30, "No room for your role") end
	return math.floor(math.max(0, math.min(100, total)) + 0.5), parts, notes
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------
-- filters: { key, label, tip, raid = only for raids, dungeon = only for dungeons }
GF.FILTERS = {
	{ key = "room", label = "Room for me", tip = "Only groups with a free spot for a role you signed up with (and for your party)." },
	{ key = "mine", label = "My level", dungeon = true, default = true, tip = "Leaves out groups that look more than 3 key levels above what's realistic for you. The game doesn't let addons read the \"+21\" in a title, so this goes by the leader's score and best key, and the score they ask for. It can miss one, or hide a strong leader's easy key." },
	{ key = "ups", label = "Upgrades", tip = "Only groups whose loot has an upgrade for you, by GearAdvisor." },
	{ key = "tank", label = "Has tank", tip = "Only groups that already have a tank (or will, with you)." },
	{ key = "healer", label = "Has healer", tip = "Only groups that already have a healer (or will, with you)." },
	{ key = "lust", label = "Bloodlust", tip = "Only groups with Bloodlust, counting you." },
	{ key = "brez", label = "Battle rez", tip = "Only groups with a battle rez, counting you." },
	{ key = "leader", label = "Leader >= me", dungeon = true, tip = "Only groups whose leader's Mythic+ score is at least yours." },
	{ key = "fresh", label = "Fresh run", raid = true, tip = "Only raids that haven't killed a boss yet." },
}
function GF.FilterOn(f)
	local v = GF.DB()[f.key]
	if v == nil then return f.default or false end
	return v
end
local function passes(g, db, picks, cat)
	if g.guid and hidden[g.guid] then return false end
	if g.delisted then return false end
	if cat == DUNGEON and next(picks) and not picks[g.act.group or 0] then return false end
	if db.room and not g.room then return false end
	if db.mine ~= false and g.tooHigh then return false end
	if db.ups and g.upsLeft ~= nil and g.upsLeft == 0 then return false end
	local r = me.roles or {}
	if db.tank and not (g.tanks > 0 or r.TANK or (me.party.TANK or 0) > 0) then return false end
	if db.healer and not (g.healers > 0 or r.HEALER or (me.party.HEALER or 0) > 0) then return false end
	if db.lust and not (g.lust or me.lust) then return false end
	if db.brez and not (g.brez or me.brez) then return false end
	if db.leader and cat == DUNGEON and g.act.mplus and g.leaderScore < (me.score or 0) then return false end
	if db.fresh and cat == RAID and #(g.killed or {}) > 0 then return false end
	return true
end

local all, found = {}, 0 -- everything read from the last search, by result ID
GF.list = {}
local function category()
	local p = LFGListFrame and LFGListFrame.SearchPanel
	return p and num(p.categoryID)
end
GF.Category = category

local function sortList(list)
	local how = GF.DB().sort
	local function key(g)
		if how == "new" then return -GF.Age(g) end
		if how == "leader" then return g.leaderScore end
		if how == "full" then return g.n / math.max(1, g.act.max) end
		return g.match
	end
	for _, g in ipairs(list) do
		g.sortKey = key(g)
		g.tier = g.applied and 3 or g.declined and 1 or 2 -- your sign-ups on top, refusals last
	end
	table.sort(list, function(a, b)
		if a.tier ~= b.tier then return a.tier > b.tier end
		if a.sortKey ~= b.sortKey then return a.sortKey > b.sortKey end
		if a.match ~= b.match then return a.match > b.match end
		return a.id < b.id
	end)
end
-- "gear" or "score" changed: the dungeons are ranked by it too
function GF.SetGoal(goal)
	GF.DB().goal = goal
	readTargets()
end
-- score and filter again; keepOrder: groups stay where they are (you're pointing at one)
function GF.Rank(keepOrder)
	local db, picks, cat = GF.DB(), GF.Picks(), category()
	local list = {}
	if keepOrder then
		for _, old in ipairs(GF.list) do
			local g = all[old.id]
			if g then g.match, g.parts, g.notes = GF.Score(g) list[#list + 1] = g end
		end
	else
		for _, g in pairs(all) do
			if g.applied or passes(g, db, picks, cat) then
				g.match, g.parts, g.notes = GF.Score(g)
				list[#list + 1] = g
			end
		end
		sortList(list)
	end
	GF.list = list
	return list
end
function GF.Found() return found end

-- everything again: after a search, or when you or your loot changed.
-- fresh: a new search (groups that weren't in the last one are marked new)
function GF.Reload(fresh)
	readMe()
	readBests()
	autoKey()
	readWorth()
	readTargets()
	local _, ids = safe(C_LFGList.GetFilteredSearchResults)
	local apps = tbl(safe(C_LFGList.GetApplications)) or {}
	local was = seen
	local had = next(was) ~= nil
	if fresh then seen = {} end
	all, found = {}, 0
	GF.blocked = false
	local n = 0
	for _, list in ipairs({ tbl(ids) or {}, apps }) do
		for _, id in ipairs(list) do
			id = num(id)
			if id and not all[id] then
				n = n + 1
				local g = GF.Read(id)
				if g then
					all[id] = g
					if not g.delisted then found = found + 1 end
					if g.guid then
						if fresh then g.new = had and not was[g.guid] or false seen[g.guid] = g.new and "new" or true
						else g.new = seen[g.guid] == "new" end
					end
				end
			end
		end
	end
	-- groups there, but none readable: the game is hiding them (a boss fight or a key)
	if n > 0 and found == 0 and next(all) == nil then GF.blocked = true end
end
-- one group changed
function GF.Update(id)
	local old = all[id]
	local g = GF.Read(id)
	if g and old then g.new = old.new end
	if not old and g and not g.applied then return end -- (not from this search)
	all[id] = g
end

---------------------------------------------------------------------------
-- Picking dungeons: also set in the game's own filter, so its next search
-- brings back only those (a search returns a limited number of groups)
---------------------------------------------------------------------------
GF.stale = false -- picks changed since the last search
local function pushPicks()
	local db, k, picks = GF.DB(), charKey(), GF.Picks()
	local f = tbl(safe(C_LFGList.GetAdvancedFilter))
	if not f then return end
	db.before = db.before or {}
	local list = {}
	for id in pairs(picks) do list[#list + 1] = id end
	table.sort(list)
	if #list > 0 then
		if not db.before[k] then
			db.before[k] = {}
			for i, id in ipairs(tbl(f.activities) or {}) do db.before[k][i] = id end
		end
		f.activities = list
	else
		-- nothing picked: what you had ticked there before
		f.activities = db.before[k] or {}
		db.before[k] = nil
	end
	safe(C_LFGList.SaveAdvancedFilter, f)
	GF.stale = true
end
function GF.TogglePick(id)
	local p = GF.Picks()
	p[id] = not p[id] or nil
	pushPicks()
end
function GF.ClearPicks()
	if not next(GF.Picks()) then return end
	wipe(GF.Picks())
	pushPicks()
end

---------------------------------------------------------------------------
-- Signing up (each from your own click: the game requires one)
---------------------------------------------------------------------------
local MAX_APPS = MAX_LFG_LIST_APPLICATIONS or 5
local function openApps()
	local out = {}
	for _, id in ipairs(tbl(safe(C_LFGList.GetApplications)) or {}) do
		local _, status, pending, left = safe(C_LFGList.GetApplicationInfo, id)
		if plain(status) == "applied" and not plain(pending) then out[#out + 1] = { id = id, left = num(left) or 0 } end
	end
	table.sort(out, function(a, b) return a.left < b.left end)
	return out
end
function GF.AppsFull()
	local _, active = safe(C_LFGList.GetNumApplications)
	return (num(active) or 0) >= MAX_APPS
end
-- why you can't sign up at all right now, or nil
function GF.CantApply()
	if IsInRaid() then return "You're in a raid group." end
	if IsInGroup() and not UnitIsGroupLeader("player") then return "Only your group's leader can sign up." end
	local msg = LFGListUtil_GetActiveQueueMessage and plain(safe(LFGListUtil_GetActiveQueueMessage, true))
	return type(msg) == "string" and msg or nil
end
-- returns "applied", "swapped", "dialog" or nil + why not
function GF.SignUp(g, withNote)
	if InCombatLockdown() then return nil, "Not in combat." end
	local why = GF.CantApply()
	if why then return nil, why end
	if g.applied then return nil, "You're already signed up." end
	if g.delisted then return nil, "That group is no longer listed." end
	if GF.AppsFull() then
		-- the game allows one action a click: this one makes room, the next signs up
		local old = openApps()[1]
		if not old then return nil, ("You have %d sign-ups open already."):format(MAX_APPS) end
		safe(C_LFGList.CancelApplication, old.id)
		return "swapped"
	end
	if withNote and LFGListApplicationDialog_Show and LFGListApplicationDialog then
		safe(LFGListApplicationDialog_Show, LFGListApplicationDialog, g.id)
		return "dialog"
	end
	local r = GF.MyRoles()
	safe(C_LFGList.ApplyToGroup, g.id, r.TANK, r.HEALER, r.DAMAGER)
	return "applied"
end
function GF.Cancel(g) safe(C_LFGList.CancelApplication, g.id) end
-- did the game take a sign-up?
function GF.Took(id)
	local _, status, pending = safe(C_LFGList.GetApplicationInfo, id)
	return (plain(status) or "none") ~= "none" or plain(pending) ~= nil
end

---------------------------------------------------------------------------
-- Your own group's applicants, best first
---------------------------------------------------------------------------
local ROLE_NAME = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }
GF.ROLE_NAME = ROLE_NAME
local function myGroup()
	local have = { TANK = 0, HEALER = 0, DAMAGER = 0, n = 0 }
	local function count(u)
		if not UnitExists(u) then return end
		have.n = have.n + 1
		local role = plain(UnitGroupRolesAssigned(u))
		if role == "NONE" or not role then role = UnitIsUnit(u, "player") and mySpecRole() or nil end
		if role and have[role] then have[role] = have[role] + 1 end
		local class = plain((select(2, UnitClass(u))))
		if class then have.lust, have.brez = have.lust or LUST[class], have.brez or BREZ[class] end
	end
	if IsInRaid() then for i = 1, 40 do count("raid" .. i) end
	else count("player") for i = 1, 4 do count("party" .. i) end end
	return have
end
function GF.Applicants()
	readMe()
	local out = {}
	local entry = tbl(safe(C_LFGList.GetActiveEntryInfo))
	local acts = entry and tbl(entry.activityIDs)
	local act = acts and num(acts[1]) and activity(acts[1])
	if not act then return out end
	local have = myGroup()
	local ids = tbl(safe(C_LFGList.GetApplicants)) or {}
	local bestIlvl, bestScore = 1, 1
	for _, id in ipairs(ids) do
		local info = tbl(safe(C_LFGList.GetApplicantInfo, id))
		local status = info and plain(info.applicationStatus)
		if info and (status == "applied" or status == "invited") then
			local a = { applicant = true, id = id, status = status, pending = plain(info.pendingApplicationStatus), comment = info.comment, n = num(info.numMembers) or 1, who = {}, act = act }
			for i = 1, a.n do
				local name, class, _, level, ilvl, _, tank, healer, damage, role, friend, score, _, _, _, spec, leaver = safe(C_LFGList.GetApplicantMemberInfo, id, i)
				class, role = plain(class), plain(role)
				local run = tbl(safe(C_LFGList.GetApplicantDungeonScoreForListing, id, i, act.id))
				local w = { name = plain(name), class = class, role = role, ilvl = num(ilvl) or 0, score = num(score) or 0, spec = num(spec), level = num(level),
					friend = plain(friend) and true or false, leaver = plain(leaver) and true or false,
					key = run and num(run.bestRunLevel), timed = run and plain(run.finishedSuccess) and true or false }
				a.who[i] = w
				a.ilvl = math.min(a.ilvl or w.ilvl, w.ilvl)
				a.score = math.min(a.score or w.score, w.score)
				if w.key and w.key > 0 then a.key, a.timed = math.max(a.key or 0, w.key), w.timed end
				a.friend, a.leaver = a.friend or w.friend, a.leaver or w.leaver
				if class then a.lust, a.brez = a.lust or LUST[class], a.brez or BREZ[class] end
			end
			a.ilvl, a.score = a.ilvl or 0, a.score or 0
			bestIlvl, bestScore = math.max(bestIlvl, a.ilvl), math.max(bestScore, a.score)
			out[#out + 1] = a
		end
	end
	local small = act.max <= 5
	local want = { TANK = small and 1 or 2, HEALER = small and 1 or 4, DAMAGER = small and 3 or 99 }
	for _, a in ipairs(out) do
		local why = {}
		-- 25 item levels under the best applicant leaves nothing of this part
		local v = 45 * clamp(1 - (bestIlvl - a.ilvl) / 25)
		why[#why + 1] = ("Item level %d"):format(a.ilvl)
		if act.mplus then
			v = v + 35 * clamp(a.score / bestScore)
			why[#why + 1] = ("Mythic+ score %d%s"):format(a.score, a.key and (", best here +%d%s"):format(a.key, a.timed and "" or " over time") or "")
		else v = v + 25 end
		local fits = a.n + have.n <= act.max
		for _, w in ipairs(a.who) do
			local role = w.role or "DAMAGER"
			if (have[role] or 0) >= (want[role] or 0) then fits = false a.full = ROLE_NAME[role] end
		end
		if fits then v = v + 10 else v = v - 35 why[#why + 1] = a.full and ("|cffff6650You already have enough: %s|r"):format(a.full) or "|cffff6650No room for all of them|r" end
		if a.lust and not have.lust then v = v + 6 why[#why + 1] = "|cff66e066Brings Bloodlust, which you don't have|r" end
		if a.brez and not have.brez then v = v + 4 why[#why + 1] = "|cff66e066Brings a battle rez, which you don't have|r" end
		if a.friend then v = v + 8 why[#why + 1] = "|cff66e066A friend or guildmate|r" end
		if a.leaver then v = v - 15 why[#why + 1] = "|cffff6650Marked for leaving keys early|r" end
		a.match, a.why, a.fits = math.floor(math.max(0, math.min(100, v)) + 0.5), why, fits
	end
	table.sort(out, function(x, y)
		if (x.status == "invited") ~= (y.status == "invited") then return x.status == "invited" end
		if x.match ~= y.match then return x.match > y.match end
		return x.id < y.id
	end)
	return out, act
end
function GF.CanInvite() return not IsInGroup() or UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") end
-- nil: done; else why not
function GF.Invite(a)
	if not GF.CanInvite() then return "Only the leader or an assistant can invite." end
	local n = math.max(1, num(GetNumGroupMembers()) or 0)
	if not IsInRaid() and n + a.n > 5 then return "That needs a raid group: invite them from the game's list, which offers to convert." end
	safe(C_LFGList.InviteApplicant, a.id)
end
function GF.Decline(a)
	if not GF.CanInvite() then return "Only the leader or an assistant can decline." end
	safe(C_LFGList.DeclineApplicant, a.id)
end

---------------------------------------------------------------------------
-- Sign-ups answered: remember refusals, flash the taskbar for an invite, and
-- say in chat what you joined (the listing is gone by then)
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "LFG_LIST_APPLICATION_STATUS_UPDATED", "LFG_LIST_JOINED_GROUP" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, id, status)
	if not GF.On() then return end
	id, status = num(id), plain(status)
	local g = id and all[id]
	if event == "LFG_LIST_JOINED_GROUP" then
		local info = id and tbl(safe(C_LFGList.GetSearchResultInfo, id))
		local acts = info and tbl(info.activityIDs)
		local act = g and g.act or (acts and num(acts[1]) and activity(acts[1]))
		if act then
			local role = plain(select(5, safe(C_LFGList.GetApplicationInfo, id)))
			print((ns.P or "") .. "you joined a group for |cffffd100" .. act.full .. "|r" .. (ROLE_NAME[role or ""] and (" as " .. ROLE_NAME[role]) or "") .. ".")
		end
		return
	end
	if status == "invited" then
		if FlashClientIcon then safe(FlashClientIcon) end
	elseif status and (status == "declined" or status == "declined_full" or status == "timedout") then
		if g and g.guid then declined[g.guid] = status end
	end
end)

ns.OnFeatureChanged(function()
	-- turned off: the game's filter goes back to what you had
	if not GF.On() and VaruzForeverDB and VaruzForeverDB.groupFinder then GF.ClearPicks() end
end)
