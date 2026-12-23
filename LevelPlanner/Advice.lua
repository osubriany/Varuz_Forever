-- Varuz Forever level planner, part 3: the bigger choices.
--   * What to do: questing, dungeons, Timewalking or delves, by the levels an
--     hour you really got from each. Queue time doesn't count against dungeons,
--     because you quest while you wait.
--   * Where: every zone open at your level gets the same trial route as your
--     own zone, with the trip there counted, and the best ones are listed.
-- Until something has been measured it says so. Guide tips are shown as tips,
-- never as numbers.
local ADDON, ns = ...
local safe, isSecret = ns.safe, ns.isSecret
local LV, T, QS, R, TR = ns.LV, ns.LV.Track, ns.LV.Quests, ns.LV.Route, ns.LV.Travel
local function num(v) if type(v) == "number" and not isSecret(v) then return v end end

local A = {}
LV.Advice = A
local ENOUGH = 15       -- minutes before a rate is trusted
local BETTER = 1.15     -- how much better something must be to suggest it
local TRY = 8           -- zones given a full trial route

-- Continents, oldest first. The game says which zones fit your level.
local CONTINENTS = { 12, 13, 101, 113, 424, 572, 619, 875, 876, 1550, 1978, 2274, 2537 }

---------------------------------------------------------------------------
-- What to do
---------------------------------------------------------------------------
-- { { act, name, rate, mins, who, planned } }, best first; planned = the
-- route's estimate, used for questing until it's measured
function A.Activities()
	local out = {}
	for act, name in pairs(T.ACT_NAME) do
		local rate, mins, who = T.Rate(act)
		if rate and mins >= 3 then out[#out + 1] = { act = act, name = name, rate = rate, mins = mins, who = who, sure = mins >= ENOUGH } end
	end
	local hasQuest
	for _, e in ipairs(out) do if e.act == "quest" then hasQuest = e end end
	local planned = R.PlannedRate()
	if not hasQuest and planned then out[#out + 1] = { act = "quest", name = "Questing", rate = planned, mins = 0, planned = true } end
	table.sort(out, function(a, b) return a.rate > b.rate end)
	return out
end

-- Guide tips, for what isn't measured yet
local function tip()
	local level = num(UnitLevel("player")) or 1
	if level < 10 then return "Finish the starting zone; the queue for dungeons opens at 10." end
	if level < 70 then
		local chromie = C_PlayerInfo and C_PlayerInfo.IsPlayerInChromieTime and safe(C_PlayerInfo.IsPlayerInChromieTime)
		return chromie == false and "guides level 10-70 in Chromie Time (talk to Chromie in your capital), with dungeons queued while questing."
			or "guides queue for dungeons while questing."
	end
	if level < 80 then return "guides go to The War Within for 70-80, and add delves near your route." end
	return "guides follow the Midnight campaign for 80-90, and add delves near your route."
end

---------------------------------------------------------------------------
-- Where
---------------------------------------------------------------------------
A.zones = nil -- { { map, name, land, rate, count, mins, here } }, best first
local busy

local function openZones(level)
	local out, had = {}, {}
	local here = LV.ZoneOf()
	for _, land in ipairs(CONTINENTS) do
		local li = safe(C_Map.GetMapInfo, land)
		for _, mi in ipairs(li and safe(C_Map.GetMapChildrenInfo, land, 3, true) or {}) do
			local map = num(mi.mapID)
			if map and not had[map] then
				had[map] = true
				local lo, hi = safe(C_Map.GetMapLevels, map)
				lo, hi = num(lo), num(hi)
				if map == here or (lo and hi and hi > 0 and lo <= level and level <= hi) then
					out[#out + 1] = { map = map, name = mi.name, land = li.name, here = map == here }
				end
			end
		end
	end
	return out
end

-- where a trip to this zone would begin: the busiest camp
local function busiest(tasks)
	local best, most
	for _, t in ipairs(tasks) do
		if #t.deps == 0 then
			local n, p = 0, t.stops[1].p
			for _, o in ipairs(tasks) do
				local d = #o.deps == 0 and LV.Yards(p, o.stops[1].p)
				if d and d < 300 then n = n + 1 end
			end
			LV.Breathe()
			if not most or n > most then best, most = p, n end
		end
	end
	return best
end

local function trial(z, from)
	local tasks = QS.Collect(z.map, true)
	local start = busiest(tasks)
	if not start then return nil end
	local _, total, share = R.Solve(tasks, start, 35)
	if total < 60 then return nil end
	local trip, via = 0, nil
	if not z.here then
		trip, via = nil, nil
		if from then trip, via = TR.Secs(from, start) end
		if not trip then return nil end -- no way there for you yet
	end
	z.via = via
	z.rate = share / (total + trip) * 3600
	z.mins, z.trip = total / 60, trip / 60
	z.measured = T.ZoneRate(z.map)
	return z
end

function A.Survey(done)
	if busy or not LV.Leveling() or IsInInstance() then return false end
	if not QS.HasATT() then return false end
	busy = true
	A.busy = true
	LV.Job(function()
		local level, from = num(UnitLevel("player")) or 1, LV.PlayerPoint()
		local list = openZones(level)
		for _, z in ipairs(list) do z.count = QS.CountOpen(z.map) end
		table.sort(list, function(a, b)
			if a.here ~= b.here then return a.here end -- yours is always tried
			if a.count ~= b.count then return a.count > b.count end
			return a.map < b.map
		end)
		local out = {}
		for i = 1, math.min(TRY, #list) do
			if list[i].count > 0 then
				local z = trial(list[i], from)
				if z then out[#out + 1] = z end
			end
		end
		table.sort(out, function(a, b) return a.rate > b.rate end)
		A.zones, A.level, A.at = out, level, GetTime()
		busy, A.busy = false, false
		if done then done() end
	end, function() busy, A.busy = false, false if done then done() end end)
	return true
end

-- the best other zone, when it beats this one clearly
local function nextZone()
	if not A.zones or A.level ~= UnitLevel("player") then return nil end
	local here, best
	for _, z in ipairs(A.zones) do
		if z.map == LV.ZoneOf() then here = z elseif not best then best = z end
	end
	return best, here
end

---------------------------------------------------------------------------
-- One or two lines for the window
---------------------------------------------------------------------------
function A.Lines()
	local out = {}
	local acts = A.Activities()
	local quest, best, others
	for _, e in ipairs(acts) do
		if e.act == "quest" then quest = e
		else
			others = others or e.sure
			if e.sure and not best then best = e end
		end
	end
	if best and quest and best.rate > quest.rate * BETTER then
		out[#out + 1] = ("|cff5ce680%s|r pay more: %.1f levels/h against %.1f questing%s."):format(best.name, best.rate, quest.rate,
			(best.act == "dungeon" or best.act == "timewalking") and ". Queue, and quest while you wait" or "")
	elseif best and quest then
		out[#out + 1] = ("Keep questing: %.1f levels/h against %.1f in %s."):format(quest.rate, best.rate, best.name:lower())
	elseif not others then
		out[#out + 1] = "|cff9d9d9dNot measured yet:|r " .. tip()
	end
	local p = R.plan
	if p and not p.nowhere then
		local short = p.total < 15 * 60
		local z, here = nextZone()
		if z and (short or (here and z.rate > here.rate * BETTER * 1.1)) then
			out[#out + 1] = ("%s |cff5ce680%s|r (%s), %d quests open."):format(short and "This zone is running out. Next:" or "Better zone:", z.name, z.land, z.count)
			out[#out + 1] = ("Trip: about %d min%s"):format(math.max(1, z.trip + 0.5), z.via and (". " .. z.via .. ".") or ".")
		elseif short then
			if not p.info.att then out[#out + 1] = "Few quests found. Turn on AllTheThings and the planner can see many more."
			elseif not A.busy and (not A.at or GetTime() - A.at > 600) then A.Survey(function() if LV.Window then LV.Window.Refresh() end end) end
		end
	end
	return out
end

-- the longer list (Compare)
function A.Report()
	local out = { "|cffffd200What pays, levels an hour|r" }
	for _, e in ipairs(A.Activities()) do
		out[#out + 1] = ("  %s: %.1f  |cff9d9d9d%s|r"):format(e.name, e.rate,
			e.planned and "planned, not measured" or ("%d min measured%s%s"):format(e.mins, e.who == "all" and ", all characters" or "", e.sure and "" or ", too short to trust"))
	end
	if #out == 1 then out[2] = "  |cff9d9d9dNothing measured yet. Play a little of each.|r" end
	local bonus = C_PvP and C_PvP.IsWarModeDesired and safe(C_PvP.IsWarModeDesired) == false and num(safe(C_PvP.GetWarModeRewardBonusDefault))
	if bonus and bonus > 0 then out[#out + 1] = ("  War Mode is off. It gives %d%% more XP outdoors, with PvP."):format(bonus) end
	out[#out + 1] = "|cffffd200Zones, trial route with the trip|r"
	if A.busy then out[#out + 1] = "  |cff9d9d9dWorking it out...|r"
	elseif not QS.HasATT() then out[#out + 1] = "  |cff9d9d9dNeeds AllTheThings turned on.|r"
	elseif not A.zones or #A.zones == 0 then out[#out + 1] = "  |cff9d9d9dNo zone with open quests found at your level.|r"
	else
		for i = 1, math.min(6, #A.zones) do
			local z = A.zones[i]
			out[#out + 1] = ("  %s%s|r: %.1f  |cff9d9d9d%s, %d quests%s%s|r"):format(z.here and "|cff66ccff" or "|cffffffff", z.name, z.rate, z.land, z.count, z.here and "" or (", %d min away"):format(math.max(1, z.trip + 0.5)),
				z.measured and (", you got %.1f there"):format(z.measured) or "")
		end
		if T.PreviewWorks() ~= true then out[#out + 1] = "  |cff9d9d9dQuest XP isn't known in advance, so this compares how close together quests are.|r" end
	end
	return out
end
