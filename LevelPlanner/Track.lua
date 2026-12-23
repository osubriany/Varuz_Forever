-- Varuz Forever level planner, part 1: measuring (/varuz level).
-- Everything the planner knows about XP comes from here:
--   * XP rate per activity (questing, dungeons, Timewalking, delves, ...) and
--     per zone, in levels per hour of active play. Idle time isn't counted.
--     Older play counts less (half as much every 4 hours), so a new XP event
--     or a hotfix shows up by itself.
--   * What a quest pays: the game's own number when it gives one, checked
--     against what turn-ins really pay; else what it paid before; else your
--     average. The planner uses whichever works, nothing is hard-coded.
--   * Your pace: travel speed, time on foot per quest, queue waits.
-- XP is kept as a share of a level, so numbers from level 20 and 75 compare.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("LevelPlanner Track")
local safe, isSecret = ns.safe, ns.isSecret
local function num(v) if type(v) == "number" and not isSecret(v) then return v end end

local LV = {}
ns.LV = LV
local T = {}
LV.Track = T

local HALF_LIFE = 4 * 3600
local TICK = 2
local GUESS_SHARE = 0.04  -- a quest's share of a level when nothing at all is known
local GUESS_WORK = 100    -- seconds on foot per quest, until measured
local GUESS_FAR = 250     -- yards from a giver to the objective, until measured
local GUESS_SPEED = { foot = 7, ground = 13, fly = 32 } -- yards a second

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
local function sub(t, k) local v = t[k] if type(v) ~= "table" then v = {} t[k] = v end return v end
local function db()
	VaruzForeverDB = VaruzForeverDB or {}
	return sub(VaruzForeverDB, "leveling")
end
LV.db = db
local charKey
function LV.char()
	charKey = charKey or ((UnitName("player") or "?") .. "-" .. (GetRealmName() or "?"))
	return sub(sub(db(), "chars"), charKey)
end

-- Leveling differs by stretch: Chromie Time, The War Within, Midnight.
function T.Bracket(level)
	level = level or num(UnitLevel("player")) or 1
	if level < 10 then return "1" elseif level < 70 then return "10" elseif level < 80 then return "70" end
	return "80"
end

function LV.Leveling()
	if not ns.F("levelPlanner") then return false end
	local level, max = num(UnitLevel("player")), num(UnitXPMax("player"))
	local cap = num(safe(GetMaxLevelForPlayerExpansion)) or 90
	if not level or level >= cap or not max or max <= 0 then return false end
	return not (IsXPUserDisabled and safe(IsXPUserDisabled))
end

-- a running mean that keeps following new values
local function mean(t, k, v, cap)
	local e = sub(t, k)
	e.n = math.min((e.n or 0) + 1, cap or 40)
	e.v = (e.v or v) + (v - (e.v or v)) / e.n
	return e
end

---------------------------------------------------------------------------
-- What you're doing
---------------------------------------------------------------------------
T.ACT_NAME = { quest = "Questing", dungeon = "Dungeons", follower = "Follower dungeons", timewalking = "Timewalking dungeons",
	delve = "Delves", scenario = "Scenarios", raid = "Raids", pvp = "PvP" }
function T.Activity()
	local inside, kind = IsInInstance()
	if not inside or kind == "none" or kind == "neighborhood" or kind == "interior" then return "quest" end
	local diff = num(select(3, GetInstanceInfo()))
	if kind == "party" then return diff == 24 and "timewalking" or diff == 205 and "follower" or "dungeon" end
	if kind == "scenario" then return diff == 208 and "delve" or "scenario" end
	if kind == "raid" then return "raid" end
	return "pvp"
end

-- the zone map (not a cave or a city district) for a map
function LV.ZoneOf(map)
	map = map or num(C_Map.GetBestMapForUnit("player"))
	for _ = 1, 8 do
		local mi = map and C_Map.GetMapInfo(map)
		if not mi then return nil end
		if mi.mapType == 3 then return map end
		if mi.mapType < 3 then return nil end
		map = mi.parentMapID
	end
end

-- Rates: { lv, qlv, sec } fade with age; total never does.
local function decay(e, dt)
	local f = 0.5 ^ (dt / HALF_LIFE)
	e.lv, e.qlv, e.sec = (e.lv or 0) * f, (e.qlv or 0) * f, (e.sec or 0) * f
end
local function buckets()
	local b, act = T.Bracket(), T.Activity()
	local out = { sub(sub(sub(LV.char(), "acts"), b), act), sub(sub(sub(db(), "acts"), b), act) }
	if act == "quest" then
		local z = LV.ZoneOf()
		if z then out[3] = sub(sub(sub(db(), "zones"), b), z) end
	end
	return out
end
local function addTime(dt)
	for _, e in ipairs(buckets()) do
		decay(e, dt)
		e.sec, e.total = e.sec + dt, (e.total or 0) + dt
	end
end
local function addXP(share, fromQuest)
	for _, e in ipairs(buckets()) do
		local k = fromQuest and "qlv" or "lv"
		e[k] = (e[k] or 0) + share
	end
end

-- Levels per hour for an activity: this character's once there's 15 minutes of
-- it, else every character's. Returns rate, minutes measured, "you"/"all", kill rate.
function T.Rate(act, bracket)
	bracket = bracket or T.Bracket()
	local mine = sub(sub(LV.char(), "acts"), bracket)[act]
	local all = sub(sub(db(), "acts"), bracket)[act]
	local e, who = mine, "you"
	if not (e and (e.total or 0) >= 900) and all and (all.total or 0) > (e and e.total or 0) + 60 then e, who = all, "all" end
	if not e or (e.sec or 0) < 60 then return nil, e and (e.total or 0) / 60 or 0, who end
	return (e.lv or 0) / e.sec * 3600, e.total / 60, who, math.max(0, (e.lv or 0) - (e.qlv or 0)) / e.sec * 3600
end
function T.ZoneRate(map)
	local e = sub(sub(db(), "zones"), T.Bracket())[map]
	if not e or (e.sec or 0) < 60 then return nil, 0 end
	return (e.lv or 0) / e.sec * 3600, e.total / 60
end

---------------------------------------------------------------------------
-- What a quest pays. Reading is done in three steps so the planner can use
-- quests you haven't taken: ask the game to load it, read it, check it later.
---------------------------------------------------------------------------
local queue, asked, counted = {}, {}, {}
local live = {} -- [questID] = the last share the game gave, to check at turn-in
local function probe() return sub(db(), "probe") end
local function onQuest(q) return safe(C_QuestLog.IsOnQuest, q) == true end
local function haveData(q) return HaveQuestRewardData and safe(HaveQuestRewardData, q) == true end

function T.Ask(q)
	if asked[q] or haveData(q) then return end
	asked[q] = GetTime()
	queue[#queue + 1] = q
end
local function pump() -- ten a second at most
	for _ = 1, 10 * TICK do
		local q = table.remove(queue, 1)
		if not q then return end
		if C_TaskQuest and C_TaskQuest.RequestPreloadRewardData then pcall(C_TaskQuest.RequestPreloadRewardData, q) end
		if C_QuestLog.RequestLoadQuestByID then pcall(C_QuestLog.RequestLoadQuestByID, q) end
	end
end
function T.Waiting() return #queue end

-- does the game give XP before a quest is accepted? true / false / nil (too early to say)
function T.PreviewWorks()
	local p = probe()
	if (p.got or 0) >= 3 then return true end
	if (p.none or 0) >= 15 then return false end
	return nil
end
local function countProbe(q, got)
	if counted[q] or onQuest(q) then return end
	if not got and not (asked[q] and GetTime() - asked[q] > 8) then return end -- give it time to load
	counted[q] = true
	local p = probe()
	if got then p.got = (p.got or 0) + 1 else p.none = (p.none or 0) + 1 end
	p.level = num(UnitLevel("player"))
	p.build = select(4, GetBuildInfo())
end

-- how live numbers compare with what was really paid (1 = exact)
local function correction()
	local c = probe().ratio
	if not c or (c.n or 0) < 3 then return 1 end
	return math.max(0.3, math.min(3, c.v))
end

-- your average quest, as a share of a level
function T.AverageShare()
	local e = sub(db(), "pay")[T.Bracket()]
	if e and e.n >= 3 then return e.v, "avg" end
	local sum, n = 0, 0
	for _, s in pairs(live) do if s > 0 then sum, n = sum + s, n + 1 end end
	if n >= 3 then return sum / n * correction(), "avg" end
	if e then return e.v, "avg" end
	return GUESS_SHARE, "guess"
end

-- share of a level, and how it's known: "live", "seen", "avg", "guess", "none"
-- quiet: don't ask the game to load it (surveys of many zones)
function T.QuestShare(q, quiet)
	local max = num(UnitXPMax("player"))
	local on = onQuest(q)
	local xp = max and max > 0 and num(safe(GetQuestLogRewardXP, q)) or nil
	if xp and xp > 0 then
		live[q] = xp / max
		countProbe(q, true)
		return live[q] * correction(), "live"
	end
	-- a zero only means "pays nothing" where the game is known to answer
	if xp == 0 and haveData(q) and (on or T.PreviewWorks()) then return 0, "none" end
	if not quiet then
		T.Ask(q)
		countProbe(q, false)
	end
	local seen = sub(db(), "paid")[q]
	if seen then return seen / 1e5, "seen" end
	return T.AverageShare()
end
T.SOURCE_TEXT = { live = "the game's own number", seen = "what it paid you before", avg = "your average quest",
	guess = "a guess until you've turned in a few", none = "pays no XP" }

---------------------------------------------------------------------------
-- Pace
---------------------------------------------------------------------------
local function pace() return sub(sub(db(), "pace"), T.Bracket()) end
function T.WorkSeconds()
	local e = pace().work
	if not e or (e.n or 0) < 3 then return GUESS_WORK, false end
	return math.max(20, math.min(600, e.sec / e.q)), true
end
-- (sums, not a mean per turn-in: several quests are often handed in at once)
local function noteWork(sec, kills)
	local e = sub(pace(), "work")
	e.n = (e.n or 0) + 1
	e.sec, e.q = (e.sec or 0) * 0.95 + math.min(sec, 900), (e.q or 0) * 0.95 + 1
	e.kills = (e.kills or 0) * 0.95 + math.min(kills, 60)
end
function T.FarYards()
	local e = pace().far
	return e and e.n >= 3 and math.min(1500, e.v) or GUESS_FAR
end
function T.NoteFar(yards) if yards < 3000 then mean(pace(), "far", yards) end end
-- Objectives: seconds on foot per kill, item or object, from your own
-- progress. That is where kill speed and drop rates come in: a poor drop rate
-- means more seconds per item.
local footClock, progAt = 0, 0
local killsSince = 0    -- paid kills since the last objective progress
local spots = {}    -- [questID] = where and when it last moved forward
function T.ProgressSpot(q)
	local s = spots[q]
	return s and GetTime() - s.at < 300 and s.p or nil
end
local seenProg = {} -- [questID] = { [i] = { got, first, clock0, units } }
local GUESS_UNIT = { monster = 11, item = 16, object = 12, progressbar = 2 }
function T.UnitSeconds(kind)
	local e = pace().unit and pace().unit[kind]
	if e and (e.q or 0) >= 5 then return e.sec / e.q, true end
	return GUESS_UNIT[kind] or 45, false
end
-- a new quest: what you did before it isn't part of its first progress
function T.StartFresh() progAt, killsSince = footClock, 0 end
function T.ReadProgress()
	if not LV.Leveling() then return end
	local moved = {}
	for i = 1, num(safe(C_QuestLog.GetNumQuestLogEntries)) or 0 do
		local info = safe(C_QuestLog.GetInfo, i)
		local q = info and not info.isHeader and num(info.questID)
		local list = q and safe(C_QuestLog.GetQuestObjectives, q)
		if type(list) == "table" then
			local known = seenProg[q]
			local mine = known or {}
			seenProg[q] = mine
			for k, o in ipairs(list) do
				local got = num(o.numFulfilled)
				if got then
					local m = mine[k]
					if not m then mine[k] = { got = got, units = 0, sec = 0, kills = 0 }
					elseif got ~= m.got then
						if got > m.got then
							moved[#moved + 1] = { m, got - m.got, o.type }
							spots[q] = { p = LV.PlayerPoint and LV.PlayerPoint(), at = GetTime() }
						end
						m.got = got
					end
				end
			end
		end
	end
	if #moved == 0 then return end
	local sec = math.min(footClock - progAt, 180) / #moved
	local kills = math.min(killsSince, 30) / #moved
	progAt, killsSince = footClock, 0
	for _, e in ipairs(moved) do
		local m, units, kind = e[1], e[2], e[3]
		m.units, m.sec, m.kills = m.units + units, m.sec + sec, m.kills + kills
		if type(kind) == "string" and not isSecret(kind) then
			local u = sub(sub(pace(), "unit"), kind)
			u.sec, u.q = (u.sec or 0) * 0.98 + sec, (u.q or 0) * 0.98 + units
			u.kills = (u.kills or 0) * 0.98 + kills
		end
	end
end
---------------------------------------------------------------------------
-- Kill XP. The game's own table (GameTables/xp.txt, PerKill) gives the XP of an
-- even-level normal mob: 15 + 5 x level, and 50 + 5 x level from 80. What the
-- server really pays depends on buffs, group and scaling, so your own kills are
-- compared with it and that ratio is used. Outdoors only; elites kept apart.
---------------------------------------------------------------------------
local GUESS_KILLS = { monster = 1, item = 1 } -- kills per unit; other kinds none
local GUESS_QUEST_KILLS = 5                   -- for a quest whose objectives aren't known
function T.TableKillXP(level) return level < 80 and 15 + 5 * level or 50 + 5 * level end
local function killKey(elite) return (elite and "elite" or "normal") .. (IsInGroup() and ":group" or "") end
function T.KillRatio(elite)
	local e = (pace().killxp or {})[killKey(elite)]
	if e and e.n >= 5 then return e.v, e.n end
	return elite and 2 or 1, 0
end
-- XP for one normal kill as a share of a level, rested included while it lasts
-- (rested pays double and is used up; spread over about 60 kills ahead)
function T.KillShare()
	local level, max = num(UnitLevel("player")) or 1, num(UnitXPMax("player"))
	if not max or max <= 0 then return 0 end
	local xp = T.TableKillXP(level) * (T.KillRatio())
	local rested = num(safe(GetXPExhaustion)) or 0
	return xp * (1 + math.min(1, rested / (60 * xp))) / max
end
-- Paid kills left on a quest
function T.KillsFor(q)
	local list = safe(C_QuestLog.GetQuestObjectives, q)
	local sum, any = 0, false
	for k, o in ipairs(type(list) == "table" and list or {}) do
		local need, got = num(o.numRequired), num(o.numFulfilled) or 0
		if need and need > 0 then
			any = true
			if o.finished ~= true and got < need then
				local m = seenProg[q] and seenProg[q][k]
				local kind = type(o.type) == "string" and not isSecret(o.type) and o.type or ""
				local u = pace().unit and pace().unit[kind]
				local each = m and m.units >= 3 and m.kills / m.units
					or u and (u.q or 0) >= 5 and (u.kills or 0) / u.q or GUESS_KILLS[kind] or 0
				sum = sum + math.min((need - got) * each, 60)
			end
		end
	end
	if any then return sum end
	local w = pace().work
	return w and (w.n or 0) >= 3 and (w.kills or 0) / w.q or GUESS_QUEST_KILLS
end

-- "%s dies, you gain %d experience. (...)" in any language -> name, XP, bonus in brackets
local killPattern
local function readKill(msg)
	if not killPattern then
		local s = COMBATLOG_XPGAIN_FIRSTPERSON
		if type(s) ~= "string" then return nil end
		s = s:gsub("%d%$", ""):gsub("[%(%)%.%+%-%*%?%[%]%^]", "%%%1"):gsub("%%%.$", "")
		killPattern = "^" .. s:gsub("%%s", "(.-)"):gsub("%%d", "([%%d%%.,]+)")
	end
	local name, xp = msg:match(killPattern)
	if not xp then name, xp = nil, nil return nil end
	xp = tonumber((xp:gsub("[%.,]", "")))
	local bonus = msg:match("%(%+?([%d%.,]+)")
	return name, xp, bonus and tonumber((bonus:gsub("[%.,]", "")))
end
T.ReadKill = readKill
local turnKills = 0
local function noteKill(msg)
	if type(msg) ~= "string" or isSecret(msg) or not LV.Leveling() or T.Activity() ~= "quest" then return end
	local name, xp, bonus = readKill(msg)
	if not xp or xp <= 0 then return end
	killsSince, turnKills = killsSince + 1, turnKills + 1
	-- the total includes the rested part: take that off
	if bonus and (num(safe(GetXPExhaustion)) or 0) > 0 and bonus < xp then xp = xp - bonus end
	local target = safe(UnitName, "target")
	if type(target) ~= "string" or isSecret(target) or target ~= name then return end -- rank not known
	local rank = safe(UnitClassification, "target")
	if type(rank) ~= "string" or isSecret(rank) then return end
	local elite = rank == "elite"
	if elite or rank == "normal" then
		mean(sub(pace(), "killxp"), killKey(elite), xp / T.TableKillXP(num(UnitLevel("player")) or 1), 60)
	end
end

-- Seconds of work left on a quest: its own pace once you've made some progress,
-- else your pace for that kind of objective, else your average quest.
function T.WorkFor(q)
	local list = safe(C_QuestLog.GetQuestObjectives, q)
	local avg = T.WorkSeconds()
	if type(list) ~= "table" or #list == 0 then return avg end
	local sum, any = 0, false
	for k, o in ipairs(list) do
		local need, got = num(o.numRequired), num(o.numFulfilled) or 0
		if need and need > 0 then
			any = true
			if o.finished ~= true and got < need then
				local m = seenProg[q] and seenProg[q][k]
				local each = m and m.units >= 3 and m.sec / m.units or T.UnitSeconds(o.type)
				sum = sum + math.min((need - got) * each, 900)
			end
		end
	end
	return any and math.max(5, sum) or avg
end
function T.QueueWait() local e = pace().wait return e and e.v end

local function mode()
	if safe(IsFlying) == true then return "fly" end
	if C_PlayerInfo and C_PlayerInfo.GetGlidingInfo and safe(C_PlayerInfo.GetGlidingInfo) == true then return "fly" end
	return IsMounted() and "ground" or "foot"
end
function T.SpeedOf(m)
	local e = sub(LV.char(), "speed")[m]
	return e and e.n >= 10 and e.v or GUESS_SPEED[m]
end
-- the way you'd travel from here, and how fast
function T.Speed()
	local level = num(UnitLevel("player")) or 1
	local m = "foot"
	if level >= 10 then
		m = (safe(IsAdvancedFlyableArea) == true or safe(IsFlyableArea) == true) and "fly" or "ground"
	end
	return T.SpeedOf(m), m
end

---------------------------------------------------------------------------
-- The clock
---------------------------------------------------------------------------
local lastXP, lastMax, lastTick, lastGain
local px, py, pinst
local footSec = 0 -- on foot since the last turn-in

-- the player's spot in world yards (nil in instances)
function LV.Here()
	local y, x, _, inst = safe(UnitPosition, "player")
	if not (num(x) and num(y) and num(inst)) then return nil end
	return x, y, inst
end

local function tick()
	local now = GetTime()
	local dt = math.min(now - (lastTick or now), TICK * 3)
	lastTick = now
	if not LV.Leveling() then return end
	pump()
	local x, y, inst = LV.Here()
	local taxi = safe(UnitOnTaxi, "player") == true
	local moved = 0
	if x and px and inst == pinst and dt > 0 then
		moved = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
		local v = moved / dt
		if not taxi and v > 4 and v < 110 then mean(sub(LV.char(), "speed"), mode(), v, 200) end
	end
	px, py, pinst = x, y, inst
	local speed = num(safe(GetUnitSpeed, "player"))
	local busy = moved > 2 or taxi or (speed and speed > 0) or InCombatLockdown() or (lastGain and now - lastGain < 60)
	if not busy or dt <= 0 then return end
	addTime(dt)
	if not taxi and not IsMounted() and T.Activity() == "quest" then footSec, footClock = footSec + dt, footClock + dt end
end

local function readXP()
	local cur, max = num(UnitXP("player")), num(UnitXPMax("player"))
	if not cur or not max or max <= 0 then return end
	if lastXP and LV.Leveling() then
		local share
		if cur < lastXP or max ~= lastMax then share = math.max(0, lastMax - lastXP) / lastMax + cur / max
		else share = (cur - lastXP) / max end
		if share > 0 then addXP(share) lastGain = GetTime() end
	end
	lastXP, lastMax = cur, max
end

local queuedAt
local function readQueue()
	local m = GetLFGMode and safe(GetLFGMode, LE_LFG_CATEGORY_LFD or 1)
	if isSecret(m) then return end
	if m == "queued" then queuedAt = queuedAt or GetTime()
	elseif queuedAt then
		if m == "proposal" or m == "lfgparty" then mean(pace(), "wait", GetTime() - queuedAt, 10) end
		queuedAt = nil
	end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_XP_UPDATE", "QUEST_TURNED_IN", "LFG_UPDATE", "LFG_PROPOSAL_SHOW", "QUEST_LOG_UPDATE", "CHAT_MSG_COMBAT_XP_GAIN", "QUEST_ACCEPTED" }) do
	pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, q, xp)
	if event == "PLAYER_ENTERING_WORLD" then
		px = nil
		if not lastXP then lastXP, lastMax = num(UnitXP("player")), num(UnitXPMax("player")) end
	elseif event == "PLAYER_XP_UPDATE" then readXP()
	elseif event == "QUEST_ACCEPTED" then T.StartFresh()
	elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then noteKill(q)
	elseif event == "QUEST_TURNED_IN" then
		q, xp = num(q), num(xp)
		if not (q and xp and LV.Leveling() and lastMax and lastMax > 0) then return end
		lastGain = GetTime()
		noteWork(footSec, turnKills)
		footSec, turnKills = 0, 0
		if xp <= 0 then return end
		local share = xp / lastMax
		addXP(share, true)
		mean(sub(db(), "pay"), T.Bracket(), share)
		sub(db(), "paid")[q] = math.floor(share * 1e5 + 0.5)
		if live[q] and live[q] > 0 then mean(probe(), "ratio", share / live[q], 20) end
	elseif event == "QUEST_LOG_UPDATE" then
		if not T.progQueued then -- comes in bursts
			T.progQueued = true
			C_Timer.After(0.5, function() T.progQueued = nil T.ReadProgress() end)
		end
	else readQueue() end
end)
C_Timer.NewTicker(TICK, tick)
T.Tick = tick -- (tests)

---------------------------------------------------------------------------
-- /varuz level data
---------------------------------------------------------------------------
function T.Report()
	local p, out = probe(), {}
	local works = T.PreviewWorks()
	out[#out + 1] = ("Quest XP before accepting: %s (%d gave XP, %d didn't)"):format(
		works == true and "|cff5ce680works|r" or works == false and "|cffff7744not given|r, so averages are used" or "not enough quests checked yet",
		p.got or 0, p.none or 0)
	if p.ratio then out[#out + 1] = ("Checked at turn-in: %d quests paid %.0f%% of what the game said"):format(p.ratio.n, p.ratio.v * 100) end
	local avg, how = T.AverageShare()
	out[#out + 1] = ("Average quest: %.1f%% of a level (%s)"):format(avg * 100, T.SOURCE_TEXT[how])
	local v, m = T.Speed()
	local w, known = T.WorkSeconds()
	out[#out + 1] = ("Pace: %.0f yards a second (%s), %d sec on foot per quest%s"):format(v, m, w, known and "" or " (guess)")
	local ratio, n = T.KillRatio()
	out[#out + 1] = ("One normal kill: %.2f%% of a level%s, %s"):format(T.KillShare() * 100, (num(safe(GetXPExhaustion)) or 0) > 0 and " with rested" or "",
		n > 0 and ("%.2f x the game's table, from %d kills"):format(ratio, n) or "from the game's table (not measured yet)")
	for act, name in pairs(T.ACT_NAME) do
		local r, mins, who = T.Rate(act)
		if r then out[#out + 1] = ("%s: %.2f levels an hour over %d min%s"):format(name, r, mins, who == "all" and " (all your characters)" or "") end
	end
	return out
end
