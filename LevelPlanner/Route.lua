-- Varuz Forever level planner, part 2b: the route.
-- Picks quests by XP per minute they add to the trip, not by XP alone, so three
-- small quests on your way beat one big one across the zone:
--   1. add the quest that earns the most per extra minute, with its pick-up,
--      objective and turn-in each at the cheapest place in the route
--   2. repeat until the next 45 minutes are full, or the rest isn't worth it
--   3. pull each quest out and put it back where it now fits best
-- It is redone whenever something changes. Nothing about a zone is stored.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("LevelPlanner Route")
local safe, isSecret = ns.safe, ns.isSecret
local LV, T, QS, TR = ns.LV, ns.LV.Track, ns.LV.Quests, ns.LV.Travel
local function num(v) if type(v) == "number" and not isSecret(v) then return v end end

local R = {}
LV.Route = R
local HORIZON = 45 * 60
local WORTH = 0.25      -- skip quests earning under a quarter of the route's rate
local FOLLOW = 0.4      -- how much of a follow-up quest counts for the one before it
local POOL = 70         -- most quests weighed at once
local KEEP = 4          -- seconds lost before the step you're heading to is changed

-- travel seconds between two places, portals included (Travel.lua)
local memo = {}
local function setSpeed() TR.Refresh() memo = {} end
local function secs(a, b) return (TR.Secs(a, b, memo)) or TR.NONE end
R.Secs = function(a, b) TR.Refresh() return secs(a, b) end

-- Best places for a quest's stops, in order, in gaps lo..hi of the route
-- (gap g = after stop g). Exact: a stop may share a gap with the one before it.
local function fit(route, start, task, lo, hi)
	local stops, n = task.stops, #route
	hi = math.min(hi or n, n)
	if lo > hi then return nil end
	local prev, from = nil, {}
	for k, s in ipairs(stops) do
		local cur, back = {}, {}
		local bestBefore, bestGap = math.huge, nil
		for g = lo, hi do
			local a = g == 0 and start or route[g].p
			local nxt = route[g + 1]
			local gap = nxt and secs(a, nxt.p) or 0
			local toNext = nxt and secs(s.p, nxt.p) or 0
			local alone = secs(a, s.p) + toNext - gap
			if k == 1 then cur[g] = alone
			else
				local viaBefore = bestBefore + alone
				local last = stops[k - 1].p
				local together = prev[g] - (nxt and secs(last, nxt.p) or 0) + secs(last, s.p) + toNext
				if together <= viaBefore then cur[g], back[g] = together, g
				else cur[g], back[g] = viaBefore, bestGap end
				if prev[g] < bestBefore then bestBefore, bestGap = prev[g], g end
			end
		end
		prev, from[k] = cur, back
	end
	local best, at = math.huge, nil
	for g = lo, hi do if prev[g] < best then best, at = prev[g], g end end
	if not at or best == math.huge then return nil end
	local gaps = {}
	for k = #stops, 1, -1 do
		gaps[k] = at
		at = from[k][at]
	end
	local work = 0
	for _, s in ipairs(stops) do work = work + s.work end
	return best + work, gaps
end

local function place(route, task, gaps)
	for k = #gaps, 1, -1 do table.insert(route, gaps[k] + 1, task.stops[k]) end
end
local function pull(route, task)
	for i = #route, 1, -1 do if route[i].task == task then table.remove(route, i) end end
end
-- the gaps a quest may use: after what it needs, before what needs it
local function window(route, task, chosen)
	local lo, hi = 0, #route
	for _, q in ipairs(task.deps) do
		if not chosen[q] then return nil end
		for i = #route, 1, -1 do if route[i].task.q == q then lo = math.max(lo, i) break end end
	end
	for i, s in ipairs(route) do
		for _, q in ipairs(s.task.deps) do if q == task.q then return lo, math.min(hi, i - 1) end end
	end
	return lo, hi
end
local function length(route, start)
	local t, at = 0, start
	for _, s in ipairs(route) do t, at = t + secs(at, s.p) + s.work, s.p end
	return t
end
R.Length = length

-- tasks, start point -> route (stops in order), seconds, share of a level
function R.Solve(tasks, start, room, heading)
	setSpeed()
	local pool, byQ, kids = {}, {}, {}
	for _, t in ipairs(tasks) do byQ[t.q], t.killShare = t, t.killShare or 0 end
	for _, t in ipairs(tasks) do
		for _, q in ipairs(t.deps) do kids[q] = (kids[q] or 0) + t.share * t.sure * FOLLOW / #t.deps end
	end
	for _, t in ipairs(tasks) do
		LV.Breathe()
		local good = t.share > 0 or t.killShare > 0 or (kids[t.q] or 0) > 0
		for _, s in ipairs(t.stops) do
			s.task = t
			-- another continent: only quests you already have, and only if there's a way
			if s.p.inst ~= start.inst and not (t.on and TR.Secs(start, s.p, memo)) then good = false end
		end
		if good then
			t.value = (t.share + t.killShare) * t.sure + (kids[t.q] or 0)
			local work = 0
			for _, s in ipairs(t.stops) do work = work + s.work end
			t.rough = t.value / (work + secs(start, t.stops[1].p) * 0.5 + 20)
			pool[#pool + 1] = t
		end
	end
	table.sort(pool, function(a, b) if a.rough ~= b.rough then return a.rough > b.rough end return a.q < b.q end)
	for i = #pool, POOL + 1, -1 do pool[i] = nil end

	local route, chosen, total, share, picked = {}, {}, 0, 0, 0
	while #pool > 0 and total < HORIZON do
		local best, bestScore, bestGaps, bestAdd, bestI
		for i, t in ipairs(pool) do
			LV.Breathe()
			if t.on or t.area or picked < room then
				local lo, hi = window(route, t, chosen)
				if lo then
					local add, gaps = fit(route, start, t, lo, hi)
					if add then
						local score = t.value / math.max(add, 5)
						if not bestScore or score > bestScore then best, bestScore, bestGaps, bestAdd, bestI = t, score, gaps, add, i end
					end
				end
			end
		end
		if not best then break end
		if total > 600 and bestScore < WORTH * share / total then break end
		if #route > 0 and total + bestAdd > HORIZON * 1.15 then table.remove(pool, bestI)
		else
			place(route, best, bestGaps)
			chosen[best.q] = best
			total, share = total + bestAdd, share + (best.share + best.killShare) * best.sure
			best.added = bestAdd
			if not best.on and not best.area then picked = picked + 1 end
			table.remove(pool, bestI)
		end
	end

	-- put each quest where it fits best now that the rest is known
	total = length(route, start)
	for _ = 1, 3 do
		local better = false
		for _, t in pairs(chosen) do
			LV.Breathe()
			local try = {}
			for i, s in ipairs(route) do try[i] = s end
			pull(try, t)
			local lo, hi = window(try, t, chosen)
			local _, gaps = nil, nil
			if lo then _, gaps = fit(try, start, t, lo, hi) end
			if gaps then
				place(try, t, gaps)
				local len = length(try, start)
				if len < total - 1 then route, total, better = try, len, true end
			end
		end
		if not better then break end
	end

	-- move stop i to the front, if it may go there and costs no more than extra
	local function toFront(i, extra)
		local s = route[i]
		for _, q in ipairs(s.task.deps) do if chosen[q] then return end end
		for j = 1, i - 1 do if route[j].task == s.task then return end end
		local try = { s }
		for j, o in ipairs(route) do if j ~= i then try[#try + 1] = o end end
		local len = length(try, start)
		if len <= total + extra then route, total = try, len end
	end
	-- don't turn around for a few seconds' gain
	if heading and route[1] and not (route[1].task.q == heading.q and route[1].kind == heading.kind) then
		for i, s in ipairs(route) do
			if s.task.q == heading.q and s.kind == heading.kind then toFront(i, KEEP) break end
		end
	end
	-- standing at the NPC: talk now, not on the way back
	for i = #route, 2, -1 do
		local s = route[i]
		if s.kind ~= "do" and (LV.Yards(start, s.p) or 1e9) < 30 then toFront(i, KEEP) end
	end
	return route, total, share, chosen
end

-- Stops next to each other become one step: "Pick up 3 quests"
function R.Steps(route, start)
	local steps, at = {}, start
	for _, s in ipairs(route) do
		local go, via, door = TR.Secs(at, s.p, memo)
		go = go or TR.NONE
		local last = steps[#steps]
		if last and last.kind == s.kind and (LV.Yards(last.p, s.p) or 1e9) < 60 then
			last.stops[#last.stops + 1] = s
			last.secs = last.secs + go + s.work
		else
			steps[#steps + 1] = { kind = s.kind, p = s.p, stops = { s }, secs = go + s.work, via = via, door = door }
		end
		at = s.p
	end
	return steps
end

---------------------------------------------------------------------------
-- Keeping the plan current
---------------------------------------------------------------------------
R.plan = nil -- { steps, route, total, share, zone, info, at }
local running, again
local listeners = {}
function R.OnPlan(fn) listeners[#listeners + 1] = fn end
local function tell() for _, fn in ipairs(listeners) do fn(R.plan) end end

function R.Active() return LV.Leveling() and LV.char().show == true end

function R.Replan()
	if not R.Active() then return end
	if running then again = true return end
	if IsInInstance() then return end
	local start = LV.PlayerPoint()
	local zone = LV.ZoneOf()
	if not start or not zone then
		R.plan = { steps = {}, route = {}, total = 0, share = 0, info = {}, at = GetTime(), nowhere = true }
		tell()
		return
	end
	running = true
	if C_QuestLine and C_QuestLine.RequestQuestLinesForMap then pcall(C_QuestLine.RequestQuestLinesForMap, zone) end
	LV.Job(function()
		local tasks, info = QS.Collect(zone)
		local cap = num(safe(C_QuestLog.GetMaxNumQuestsCanAccept)) or 35
		local first = R.plan and R.plan.steps[1]
		local heading = first and { q = first.stops[1].task.q, kind = first.kind }
		local route, total, share = R.Solve(tasks, start, math.max(0, cap - info.log), heading)
		for _, s in ipairs(route) do s.task.name = s.task.name or QS.Name(s.task.q) end
		R.plan = { steps = R.Steps(route, start), route = route, total = total, share = share, zone = zone, info = info, at = GetTime() }
		running = false
		tell()
		if again then again = nil R.Soon(1) end
	end, function() running = false end)
end

local due
function R.Soon(wait)
	if due then return end
	due = true
	C_Timer.After(wait or 1, function()
		due = nil
		if InCombatLockdown() then R.afterCombat = true return end
		R.Replan()
	end)
end

-- levels an hour the route should bring, kills included
function R.PlannedRate()
	local p = R.plan
	if not p or p.total < 60 then return nil end
	return p.share / p.total * 3600
end

-- Seconds until you level at this plan, and whether it's reached inside the route
function R.LevelUpSeconds()
	local p = R.plan
	if not R.Active() or not p or p.total < 60 or p.share <= 0 then return nil end
	local xp, max = num(UnitXP("player")), num(UnitXPMax("player"))
	if not xp or not max or max <= 0 then return nil end
	local left = 1 - xp / max
	local t, got = 0, 0
	for _, step in ipairs(p.steps) do
		t = t + step.secs
		for _, s in ipairs(step.stops) do
			if s.kind == "do" then got = got + s.task.killShare * s.task.sure end
			if s.kind == "turnin" or s.task.area then got = got + s.task.share * s.task.sure end
		end
		if got >= left then return t, true end
	end
	return t + (left - got) / math.max(1e-7, got / t), false
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "PLAYER_LEVEL_UP",
	"QUESTLINE_UPDATE", "PLAYER_REGEN_ENABLED", "QUEST_LOG_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
local readyCount = 0
ev:SetScript("OnEvent", function(_, event)
	if not R.Active() then return end
	if event == "PLAYER_REGEN_ENABLED" then
		if R.afterCombat then R.afterCombat = nil R.Soon(0.5) end
	elseif event == "QUEST_LOG_UPDATE" then
		-- only when a quest became ready: this event is constant
		if R.checking then return end
		R.checking = true
		C_Timer.After(1, function()
			R.checking = nil
			local n = 0
			for _, s in ipairs(R.plan and R.plan.route or {}) do
				if s.kind == "do" and s.task.on and safe(C_QuestLog.ReadyForTurnIn, s.task.q) == true then n = n + 1 end
			end
			if n > readyCount then R.Soon(0.5) end
			readyCount = n
		end)
	elseif event == "QUESTLINE_UPDATE" then
		if not R.plan or GetTime() - R.plan.at > 20 then R.Soon(2) end
	else R.Soon(event == "PLAYER_ENTERING_WORLD" and 4 or 1.5) end
end)

-- once a minute, sooner while quest XP is still arriving; and a pick-up that
-- isn't there gets dropped for a day
local stood = 0
C_Timer.NewTicker(5, function()
	if not R.Active() or InCombatLockdown() then return end
	local p = R.plan
	local age = p and GetTime() - p.at or 1e9
	if age > 60 or (p and p.waiting and T.Waiting() == 0 and age > 8) then R.Soon(0.1) end
	if p then p.waiting = T.Waiting() > 0 end
	local step = p and p.steps[1]
	local here = step and step.kind == "pickup" and LV.PlayerPoint()
	local d = here and LV.Yards(here, step.p)
	if d and d < 12 and not (ns.QuestAuto and ns.QuestAuto.Talking()) then stood = stood + 5 else stood = 0 end
	if stood >= 30 then
		stood = 0
		for _, s in ipairs(step.stops) do QS.Skip(s.task.q, 86400) end
		R.notice = "Nobody there offered " .. (#step.stops > 1 and "those quests" or step.stops[1].task.name) .. ". Skipped for a day."
		R.Soon(0.1)
	end
end)
