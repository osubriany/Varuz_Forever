-- Varuz Forever: the tank route test recorder (/varuz route test).
--
-- The planned tank route panel needs to know what the game lets addons read
-- during a real Mythic+ key: enemy count, boss kills, area names, which mob is
-- which. This records exactly that and nothing is drawn on screen. It only
-- reads; it never marks, targets or sends anything.
--
-- It is armed until one key has been finished: keys are recorded by themselves
-- (leaving early is fine, what was recorded so far is kept and reported).
-- /varuz route test prints the answers. The full log stays in
-- VaruzForeverDB.routeLog (the last KEEP runs).
--
-- A value the game hides ("secret") is only ever counted as hidden: it is
-- never compared, turned into text or saved.

local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("RouteRecorder") -- timed under /varuz perf deep

local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if isSecret(v) then return nil end return v end
local P = ns.P or "|cffb48cffVaruz:|r "

local KEEP = 4           -- runs kept
local MAX_EVENTS = 900   -- lines of timeline per run
local MAX_PLATES = 12    -- enemies read per second
local RESUME = 90 * 60   -- a key you left or reloaded in carries on for this long

local R = {}
ns.RouteRecorder = R

local run                -- the recording under way (a table inside routeLog.runs)
local ticker
local inBoss = false
local plates = {}        -- nameplate unit -> creature ID, read while the game allowed it

local function db()
	VaruzForeverDB = VaruzForeverDB or {}
	local d = VaruzForeverDB.routeLog
	if type(d) ~= "table" then
		d = { armed = true, runs = {} }
		VaruzForeverDB.routeLog = d
	end
	d.runs = d.runs or {}
	return d
end

local function say(text) print(P .. text) end

---------------------------------------------------------------------------
-- Counting: probes[key][context] = { ok, hidden, none, err, missing, yes }
---------------------------------------------------------------------------
local function context()
	if inBoss then return "boss" end
	if InCombatLockdown() or plain(safe(UnitAffectingCombat, "player")) then return "fight" end
	return "calm"
end

local function count(key, what, v)
	local p = run.probes[key]
	if not p then p = {} run.probes[key] = p end
	local ctx = context()
	local c = p[ctx]
	if not c then c = {} p[ctx] = c end
	c[what] = (c[what] or 0) + 1
	if what == "ok" then
		if v == true then c.yes = (c.yes or 0) + 1 end
		if p.sample == nil then p.sample = type(v) == "table" and "table" or tostring(v):sub(1, 60) end
	end
end

-- One value, already read. Returns it if it is readable.
local function note(key, v)
	if isSecret(v) then count(key, "hidden") return nil end
	if v == nil then count(key, "none") return nil end
	count(key, "ok", v)
	return v
end

-- Call fn(...) and hand back its results, or count why it could not be read.
local function call(key, fn, ...)
	if type(fn) ~= "function" then count(key, "missing") return nil end
	local r = { pcall(fn, ...) }
	if not r[1] then count(key, "err") return nil end
	return r
end
local function probe(key, fn, ...)
	local r = call(key, fn, ...)
	if r then return note(key, r[2]) end
end

local function event(kind, a, b, c)
	if not run then return end
	local n = #run.events
	if n >= MAX_EVENTS then run.cut = true return end
	run.events[n + 1] = { t = time() - run.at, kind = kind, a = a, b = b, c = c, ctx = context() }
end

---------------------------------------------------------------------------
-- What gets read
---------------------------------------------------------------------------
-- Enemy count and boss objectives
local function readObjectives()
	local S = C_ScenarioInfo
	if not (S and S.GetCriteriaInfo) then count("forces", "missing") return end
	local step = safe(S.GetScenarioStepInfo)
	local n = not isSecret(step) and type(step) == "table" and plain(step.numCriteria) or nil
	local found
	for i = 1, math.min(type(n) == "number" and n or 10, 20) do
		local c = safe(S.GetCriteriaInfo, i)
		if isSecret(c) then
			count("criteria", "hidden")
		elseif type(c) == "table" then
			count("criteria", "ok", c)
			local weighted = c.isWeightedProgress
			if isSecret(weighted) then
				count("forcesFlag", "hidden")
			elseif weighted then
				found = true
				count("forcesFlag", "ok", true)
				local text = note("forces", c.quantityString)
				note("forcesQuantity", c.quantity)
				local total = note("forcesTotal", c.totalQuantity)
				local cur = type(text) == "string" and tonumber((text:match("%d+"))) or nil
				if cur and cur ~= run.forces then
					event("forces", cur, type(total) == "number" and total or nil, run.forces)
					run.forces = cur
				end
			else
				local name = note("bossName", c.description)
				local done = note("bossDone", c.completed)
				if name and done and not run.bosses[tostring(name)] then
					run.bosses[tostring(name)] = time() - run.at
					event("objective", tostring(name))
				end
			end
		end
	end
	if not found then count("forces", "none") end
end

-- Where you are
local function readPlace()
	local sub = probe("subzone", GetSubZoneText)
	local mini = probe("minimapText", GetMinimapZoneText)
	local map = probe("map", C_Map and C_Map.GetBestMapForUnit, "player")
	local place = tostring(sub or "?") .. " / " .. tostring(mini or "?") .. " / " .. tostring(map or "?")
	if place ~= run.place then
		run.place = place
		event("place", sub, mini, map)
	end
	if map then probe("mapPosition", C_Map.GetPlayerMapPosition, map, "player") end
	probe("worldPosition", UnitPosition, "player")
	probe("facing", GetPlayerFacing)
end

local function creatureID(guid)
	return type(guid) == "string" and tonumber((guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)"))) or nil
end

-- One enemy, by nameplate, target or mouseover
local function readEnemy(unit, prefix)
	local id = creatureID(probe(prefix .. "ID", UnitGUID, unit))
	local name = probe(prefix .. "Name", UnitName, unit)
	local r = call(prefix .. "Forces", C_ScenarioInfo and C_ScenarioInfo.GetUnitCriteriaProgressValues, unit)
	local value
	if r then
		value = note(prefix .. "Forces", r[2])
		note(prefix .. "ForcesText", r[4])
	end
	if id then
		local key = tostring(id)
		local m = run.mobs[key]
		if not m then m = { seen = 0 } run.mobs[key] = m end
		m.seen = m.seen + 1
		m.name = m.name or name
		m.value = m.value or value
	end
	return id
end

local function readPlates()
	local seen, fighting = 0, 0
	for i = 1, 40 do
		local unit = "nameplate" .. i
		if seen >= MAX_PLATES then break end
		if plain(safe(UnitExists, unit)) and plain(safe(UnitCanAttack, "player", unit)) ~= false and plain(safe(UnitIsDead, unit)) ~= true then
			seen = seen + 1
			local id = readEnemy(unit, "plate")
			if id then plates[unit] = id end
			-- known from before the game hid it, and still the same nameplate
			if plates[unit] then count("plateKnown", "ok", plates[unit]) else count("plateKnown", "none") end
			if probe("plateFighting", UnitAffectingCombat, unit) then fighting = fighting + 1 end
			probe("plateThreat", UnitThreatSituation, "player", unit)
			probe("plateKind", UnitClassification, unit)
			if GetRaidTargetIndex then
				local mark = safe(GetRaidTargetIndex, unit) -- (counted only while there is one)
				if isSecret(mark) or mark ~= nil then note("plateMark", mark) end
			end
			probe("plateIdentityHidden", C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret, unit)
			-- casts: only counted while there is one
			local cast = { pcall(UnitCastingInfo, unit) }
			if cast[1] and (isSecret(cast[2]) or cast[2] ~= nil) then
				note("castName", cast[2])
				note("castBlocked", cast[9])
				note("castSpell", cast[10])
			end
		end
	end
	if fighting > (run.most or 0) then run.most = fighting end
end

local function readLimits()
	local A = C_RestrictedActions
	local kinds = Enum and Enum.AddOnRestrictionType
	if not (A and A.IsAddOnRestrictionActive and type(kinds) == "table") then count("limits", "missing") return end
	for name, v in pairs(kinds) do
		if type(v) == "number" then probe("limit " .. tostring(name), A.IsAddOnRestrictionActive, v) end
	end
end

local function sample()
	if not run then return end
	run.ticks = (run.ticks or 0) + 1
	run.last = time() - run.at
	readObjectives()
	readPlace()
	readPlates()
	for _, u in ipairs({ "target", "mouseover" }) do
		if plain(safe(UnitExists, u)) and plain(safe(UnitCanAttack, "player", u)) then readEnemy(u, u) end
	end
	if run.ticks % 5 == 1 then readLimits() end
end
local function tick()
	local ok, err = pcall(sample)
	if not ok and run and not run.error then run.error = tostring(err) end
end

---------------------------------------------------------------------------
-- Start and stop
---------------------------------------------------------------------------
local function keyActive()
	local C = C_ChallengeMode
	return C and C.IsChallengeModeActive and plain(safe(C.IsChallengeModeActive)) and true or false
end
local function keyInfo()
	local C = C_ChallengeMode
	if not C then return end
	local map = plain(safe(C.GetActiveChallengeMapID))
	local level = plain((safe(C.GetActiveKeystoneInfo)))
	local name = map and plain((safe(C.GetMapUIInfo, map)))
	return map, level, name
end

local function begin(r)
	run = r
	wipe(plates)
	inBoss = plain(safe(IsEncounterInProgress)) and true or false
	if ticker then ticker:Cancel() end
	ticker = C_Timer.NewTicker(1, tick)
	tick()
end

local function halt()
	if ticker then ticker:Cancel() ticker = nil end
	run, inBoss = nil, false
end

local function newRun(manual)
	local runs = db().runs
	local map, level, name = keyInfo()
	local inst, _, diff = GetInstanceInfo()
	local spec = GetSpecialization and safe(GetSpecialization)
	local r = {
		at = time(), date = date and date("%Y-%m-%d %H:%M") or nil, manual = manual or nil,
		map = map, level = level, name = name or plain(inst) or "?", diff = plain(diff),
		role = spec and GetSpecializationRole and plain(safe(GetSpecializationRole, spec)) or nil,
		build = GetBuildInfo and select(4, GetBuildInfo()) or nil,
		probes = {}, events = {}, mobs = {}, bosses = {},
	}
	runs[#runs + 1] = r
	while #runs > KEEP do table.remove(runs, 1) end
	return r
end

-- A key is running and we are in it: carry on with its log, or start one.
local function startKey()
	if run and not run.manual then return end
	local d = db()
	if not d.armed then return end
	if run then run.done = "stopped" halt() end
	local map, level = keyInfo()
	local last = d.runs[#d.runs]
	if last and not last.done and not last.manual and last.map == map and last.level == level and time() - last.at < RESUME then
		begin(last)
		event("resumed")
		return
	end
	begin(newRun())
	say("recording this key for the tank route test. Nothing to do: play as normal.")
end

local function finish(why)
	if not run then return end
	tick()
	local r = run
	r.done = why
	halt()
	if why == "completed" then db().armed = false end
	return r
end

---------------------------------------------------------------------------
-- The answers
---------------------------------------------------------------------------
local function tally(r, key, contexts)
	local t = { all = 0 }
	local p = r.probes[key]
	if p then
		for _, ctx in ipairs(contexts) do
			for what, n in pairs(p[ctx] or {}) do
				t[what] = (t[what] or 0) + n
				if what ~= "yes" then t.all = t.all + n end
			end
		end
	end
	return t
end

local GREEN, YELLOW, RED, GREY = "|cff66ff66", "|cffffd133", "|cffff6650", "|cff999999"
local function verdict(r, key, contexts)
	local t = tally(r, key, contexts)
	if t.all == 0 then return GREY .. "not seen|r", nil end
	local share = (t.ok or 0) / t.all
	if share >= 0.95 then return GREEN .. "readable|r", true end
	if share > 0 then return ("%sreadable %d%% of the time|r"):format(YELLOW, math.max(1, math.floor(share * 100))), true end
	if (t.hidden or 0) > 0 then return RED .. "hidden by the game|r", false end
	if (t.missing or 0) > 0 then return RED .. "this game version doesn't have it|r", false end
	if (t.err or 0) > 0 then return RED .. "blocked with an error|r", false end
	return RED .. "the game returns nothing|r", false
end
R.Verdict = verdict

local FIGHT, CALM = { "fight", "boss" }, { "calm" }
local LINES = {
	{ "Enemy count so far", "forces" },
	{ "Boss kills", "bossDone" },
	{ "Area name", "minimapText" },
	{ "Map floor", "map" },
	{ "Which enemy a nameplate is", "plateID" },
	{ "Nameplate known from before the fight", "plateKnown" },
	{ "Which enemy your target is", "targetID" },
	{ "Which enemy is under the mouse", "mouseoverID" },
	{ "Count one enemy gives", "plateForces" },
	{ "Whether an enemy is in the fight", "plateFighting" },
	{ "What an enemy is casting", "castName" },
	{ "Which marker an enemy carries", "plateMark" },
	{ "Your position", "mapPosition" },
}

function R.Report(r)
	if not r then say("no key recorded yet. The next Mythic+ key you play is recorded by itself.") return end
	local mins = math.floor((r.last or 0) / 60 + 0.5)
	say(("%s%s, %d min%s"):format(r.name or "?", type(r.level) == "number" and r.level > 0 and (" +" .. r.level) or "", mins,
		r == run and ", still recording" or ""))
	for _, l in ipairs(LINES) do
		print(("  |cffffffff%s:|r in fights %s, between fights %s"):format(l[1], (verdict(r, l[2], FIGHT)), (verdict(r, l[2], CALM))))
	end
	local moves, during = 0, 0
	for _, e in ipairs(r.events) do
		if e.kind == "forces" and e.c then
			moves = moves + 1
			if e.ctx ~= "calm" then during = during + 1 end
		end
	end
	print(("  |cffffffffEnemy count moved|r %d times, %d of them during a fight"):format(moves, during))
	if r.error then print("  " .. RED .. "The recorder hit an error:|r " .. r.error) end
	if r ~= run then print("  Type /reload once, so the log is saved to disk, then tell Claude it is ready.") end
end

function R.Command(arg)
	arg = arg or ""
	local d = db()
	if arg == "start" then
		if run then say("already recording.") return end
		if keyActive() then
			d.armed = true
			startKey()
		elseif plain((IsInInstance())) then
			begin(newRun(true))
			say("recording this dungeon. /varuz route stop ends it. (Only a Mythic+ key shows what a key hides.)")
		else
			d.armed = true
			say("the next Mythic+ key you play will be recorded.")
		end
	elseif arg == "stop" then
		local r = finish("stopped")
		local was = d.armed
		d.armed = false
		if r then R.Report(r) else say(was and "the next key won't be recorded. /varuz route start turns it back on." or "nothing is being recorded.") end
	elseif arg == "" then
		R.Report(run or d.runs[#d.runs])
		if d.armed and not run and #d.runs > 0 then say("your next Mythic+ key will be recorded.") end
	else
		say("/varuz route test (the answers), /varuz route start, /varuz route stop")
	end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function checkPlace()
	if keyActive() and plain((IsInInstance())) then
		startKey()
	elseif run and not (run.manual and plain((IsInInstance()))) then
		-- left the dungeon. A key stays open, so coming back carries on.
		local r = run
		if run.manual then finish("left") else halt() end
		say("dungeon recording kept. What the game let addons read:")
		R.Report(r)
	end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED", "ENCOUNTER_START", "ENCOUNTER_END",
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "SCENARIO_CRITERIA_UPDATE", "UNIT_DIED" }) do
	pcall(ev.RegisterEvent, ev, e) -- (UNIT_DIED isn't in every version)
end
ev:SetScript("OnEvent", function(_, e, a1, a2, a3, a4, a5)
	if e == "PLAYER_ENTERING_WORLD" then
		C_Timer.After(2, checkPlace)
		return
	elseif e == "CHALLENGE_MODE_START" then
		-- a fresh key, even in the dungeon the last one was abandoned in
		if run then run.done = "stopped" halt() end
		local last = db().runs[#db().runs]
		if last and not last.done then last.done = "abandoned" end
		C_Timer.After(1, checkPlace)
		return
	elseif e == "NAME_PLATE_UNIT_ADDED" or e == "NAME_PLATE_UNIT_REMOVED" then
		local unit = plain(a1)
		if not (run and unit) then return end
		plates[unit] = nil -- the unit name gets reused by the next enemy
		if e == "NAME_PLATE_UNIT_ADDED" then
			plates[unit] = creatureID(probe("plateIDOnShow", UnitGUID, unit))
		end
		return
	end
	if not run then return end
	if e == "CHALLENGE_MODE_COMPLETED" then
		event("completed")
		local mine = run
		C_Timer.After(2, function()
			if run ~= mine then return end
			local r = finish("completed")
			say("key recorded. What the game let addons read:")
			R.Report(r)
		end)
	elseif e == "ENCOUNTER_START" then
		inBoss = true
		event("bossStart", note("bossEventID", a1), note("bossEventName", a2))
	elseif e == "ENCOUNTER_END" then
		event("bossEnd", note("bossEventID", a1), note("bossEventName", a2), note("bossEventKill", a5))
		inBoss = false
	elseif e == "PLAYER_REGEN_DISABLED" then
		event("fightStart", run.forces)
	elseif e == "PLAYER_REGEN_ENABLED" then
		pcall(readObjectives)
		event("fightEnd", run.forces, run.most)
		run.most = 0
	elseif e == "SCENARIO_CRITERIA_UPDATE" then
		pcall(readObjectives)
	elseif e == "UNIT_DIED" then
		note("diedID", a1)
	end
end)
