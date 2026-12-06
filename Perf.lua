-- Varuz Forever's own hitch finder: /varuz perf
--
-- A stutter report can only say "Varuz Forever". This times the addon's
-- main jobs by name (ns.PerfWrap): bag sorting and repainting, GearAdvisor's
-- background solve, VAchieve's planning and window, the quest list.
-- Any single call of SLOW ms or more is kept (the last 40), with the worst
-- and total time per name since login or /varuz perf reset.

local ADDON, ns = ...
local debugprofilestop = debugprofilestop
local SLOW = 25

local Perf = { stats = {}, slow = {} }
ns.Perf = Perf

local function record(label, ms, ev)
	local s = Perf.stats[label]
	if not s then
		s = { n = 0, total = 0, max = 0, slow = 0 }
		Perf.stats[label] = s
	end
	s.n = s.n + 1
	s.total = s.total + ms
	if ms > s.max then s.max = ms end
	if ms >= SLOW then
		s.slow = s.slow + 1
		local list = Perf.slow
		list[#list + 1] = { at = date("%H:%M:%S"), label = label, ms = ms, ev = ev }
		if #list > 40 then table.remove(list, 1) end
	end
end

local function finish(label, ev, t0, ...)
	record(label, debugprofilestop() - t0, ev)
	return ...
end

-- fn timed under label (same arguments and results)
function ns.PerfWrap(label, fn)
	if type(fn) ~= "function" then return fn end
	return function(...)
		return finish(label, nil, debugprofilestop(), fn(...))
	end
end

-- a table's method, timed in place
function ns.PerfWrapMethod(tbl, key, label)
	if type(tbl) == "table" and type(tbl[key]) == "function" then
		tbl[key] = ns.PerfWrap(label, tbl[key])
	end
end

---------------------------------------------------------------------------
-- Named entry points, wrapped once the game has logged in. (No global is
-- ever replaced: an addon writing CreateFrame, even to put it back, taints
-- every Blizzard frame made after, which breaks the combat log and status bars.)
---------------------------------------------------------------------------
local function wrapNamed()
	ns.PerfWrapMethod(ns, "BagWindowRescan", "Bags: re-read gear marks")
	-- VAchieve's entry points (it runs them from timers and its own ticks)
	local VA = ns.VA
	if VA then
		for _, k in ipairs({ "RequestSolve", "RecheckRouteState", "OnTick", "UpdateWaypoint", "OnRouteReady",
			"ScanVignettes", "ScanPOIs", "InvalidateState", "ZoneAchievements", "ActiveStop", "TasksInScope" }) do
			ns.PerfWrapMethod(VA, k, "VAchieve " .. k)
		end
		if VA.UI then ns.PerfWrapMethod(VA.UI, "DoRefresh", "VAchieve window refresh") end
		if VA.UI then ns.PerfWrapMethod(VA.UI, "OngoingData", "VAchieve Ongoing tab list") end
		if VA.UI then ns.PerfWrapMethod(VA.UI, "Tick", "VAchieve window tick") end
		if VA.Helpers then ns.PerfWrapMethod(VA.Helpers, "Evaluate", "VAchieve helper card check") end
		if VA.Completionist then ns.PerfWrapMethod(VA.Completionist, "Rebuild", "VAchieve completionist rebuild") end
		if VA.Extras then ns.PerfWrapMethod(VA.Extras, "CheckAlarms", "VAchieve alarms") end
	end
end
local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
	-- a moment later, once every part has set itself up
	C_Timer.After(1, wrapNamed)
end)

---------------------------------------------------------------------------
-- /varuz perf [reset]
---------------------------------------------------------------------------
function Perf.Command(arg)
	local P = ns.P or "Varuz: "
	if arg == "reset" then
		wipe(Perf.stats) wipe(Perf.slow)
		print(P .. "timings cleared")
		return
	end
	local rows = {}
	for label, s in pairs(Perf.stats) do rows[#rows + 1] = { label = label, s = s } end
	table.sort(rows, function(a, b) return a.s.max > b.s.max end)
	print(P .. ("slowest parts (worst single call; calls of %d ms or more):"):format(SLOW))
	for i = 1, math.min(20, #rows) do
		local r = rows[i]
		print(("  |cffffd200%.0f ms|r  %s  |cff9aa1ad(%d slow of %d calls, %.0f ms in all)|r"):format(r.s.max, r.label, r.s.slow, r.s.n, r.s.total))
	end
	if #Perf.slow > 0 then
		print(P .. "last slow calls:")
		for i = math.max(1, #Perf.slow - 9), #Perf.slow do
			local e = Perf.slow[i]
			print(("  %s  |cffffd200%.0f ms|r  %s%s"):format(e.at, e.ms, e.label, e.ev and (" (" .. e.ev .. ")") or ""))
		end
	end
end
