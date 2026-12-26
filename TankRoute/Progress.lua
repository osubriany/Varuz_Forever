-- Varuz Forever: tank route: which pull you are on.
--
-- In a key the game hides which enemy is which (recorded 2026-12-25), but
-- not the enemy count, that an enemy died, or that a boss was beaten. So:
--   * a pull is done when its count has been earned and most of it is dead
--   * a pack that gives no count is done when its enemies are dead
--   * a boss pull is done when the boss is beaten, and a boss kill always
--     puts the route right again, wherever it thought you were
--   * count earned beyond a pull goes to the next one (two pulls in one)
--   * a little count left over after a fight was an extra enemy: ignored
-- Next and Back put it right by hand.

local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("TankRoute")
local TR = ns.TankRoute
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if isSecret(v) then return nil end return v end

local RESUME = 90 * 60
local built   -- the route being followed (TR.Build)
local S       -- its progress (saved, so a reload carries on)
local here    -- the dungeon you are in

function TR.Current() return built, S end

-- A short diary of the pulls (in the saved run), to see afterwards why it moved on or did not
local function diary(why)
	if not S then return end
	S.log = S.log or {}
	if #S.log < 120 then S.log[#S.log + 1] = ("%d %s: pull %d, count %s from %s, deaths %d of %d"):format(time() - S.at, why, S.k, tostring(S.cur), tostring(S.base), S.deaths, S.seen) end
end

local function changed() if TR.Refresh then TR.Refresh() end end

---------------------------------------------------------------------------
-- The rules, on a plain table: k (pull), cur / base (count now / at the
-- pull's start), deaths, seen (deaths ever), forgot
---------------------------------------------------------------------------
function TR.Evaluate(pulls, s, fightEnd)
	local from = s.k
	while s.k <= #pulls do
		local p = pulls[s.k]
		local gain = s.cur and s.base and (s.cur - s.base) or nil
		local done = false
		if p.boss then
			done = false -- (waits for the kill, see TR.BossDown)
		elseif p.count > 0 and gain then
			local dead = fightEnd or (s.seen or 0) == 0 or s.deaths >= math.ceil(p.n * 0.75)
			done = (gain >= p.count and dead)
				or (fightEnd and gain >= p.count * 0.9)
				or (fightEnd and gain >= p.count * 0.5 and gain + (s.forgot or 0) >= p.count)
		else
			done = s.deaths >= p.n or (fightEnd and s.deaths >= math.max(1, p.n * 0.6))
			-- a pack without count, left alone: the next one was pulled instead
			local nx = pulls[s.k + 1]
			if not done and fightEnd and gain and nx and not nx.boss and nx.count > 0 and gain >= nx.count * 0.9 then done = true end
		end
		if not done then break end
		if gain then s.base = s.base + math.min(gain, p.count) end
		s.deaths = math.max(0, s.deaths - p.n)
		s.forgot = 0
		s.k = s.k + 1
	end
	if fightEnd then
		local p = pulls[s.k]
		local gain = s.cur and s.base and (s.cur - s.base) or 0
		if p and not p.boss then
			if p.count == 0 or not s.cur then
				s.deaths = 0
			elseif gain <= p.count * 0.35 then
				s.forgot = (s.forgot or 0) + gain
				s.base, s.deaths = s.cur, 0
			end
		end
	end
	return s.k ~= from
end

function TR.BossDown(pulls, s, name)
	local first
	for j = s.k, #pulls do
		if pulls[j].boss then
			first = first or j
			for _, b in ipairs(pulls[j].bosses) do
				if name and (b == name or name:find(b, 1, true) or b:find(name, 1, true)) then first = j name = nil break end
			end
			if not name then break end
		end
	end
	if not first then return false end
	s.k, s.base, s.deaths, s.forgot = first + 1, s.cur, 0, 0
	return true
end

---------------------------------------------------------------------------
-- Reading the game
---------------------------------------------------------------------------
-- A boss counts as beaten when the fight's end says so or its objective turns
-- done, whichever comes first; the other one shortly after is the same kill.
local lastDown = -100
local function bossDown(name)
	if GetTime() - lastDown < 10 then return end
	lastDown = GetTime()
	if TR.BossDown(built.pulls, S, name) then S.snap = GetTime() + 3 diary("boss down") end -- (count the boss fight still pays out)
end
local function doneObjectives()
	local C, out = C_ScenarioInfo, {}
	local step = C and safe(C.GetScenarioStepInfo)
	local n = type(step) == "table" and plain(step.numCriteria) or 0
	for i = 1, math.min(type(n) == "number" and n or 0, 20) do
		local c = safe(C.GetCriteriaInfo, i)
		if type(c) == "table" and plain(c.isWeightedProgress) == false and plain(c.completed) == true then
			local name = plain(c.description)
			if type(name) == "string" and name ~= "" then out[name] = true end
		end
	end
	return out
end
local function readForces()
	local C = C_ScenarioInfo
	local step = C and safe(C.GetScenarioStepInfo)
	local n = type(step) == "table" and plain(step.numCriteria) or 0
	for i = 1, math.min(type(n) == "number" and n or 0, 20) do
		local c = safe(C.GetCriteriaInfo, i)
		if type(c) == "table" and plain(c.isWeightedProgress) then
			local text, total = plain(c.quantityString), plain(c.totalQuantity)
			local cur = type(text) == "string" and tonumber((text:match("%d+"))) or nil
			return cur, type(total) == "number" and total > 0 and total or nil
		end
	end
end

local function key()
	local C = C_ChallengeMode
	if not (C and C.IsChallengeModeActive and plain(safe(C.IsChallengeModeActive))) then return nil end
	return plain(safe(C.GetActiveChallengeMapID)), plain((safe(C.GetActiveKeystoneInfo)))
end

local function findHere()
	local inside, kind = IsInInstance()
	if not plain(inside) or plain(kind) ~= "party" then return nil end
	local map = key()
	local zone = C_Map and plain(safe(C_Map.GetBestMapForUnit, "player"))
	for idx, d in pairs(TR.dungeons) do
		if map then
			if d.mapID == map then return idx end
		elseif zone and d.zones[zone] then
			return idx
		end
	end
end
function TR.Here() return here end

local function fresh(b)
	local map, level = key()
	local cur = readForces()
	S = { idx = b.idx, route = b.key, k = 1, base = cur or 0, cur = cur, deaths = 0, seen = 0, forgot = 0, bosses = doneObjectives(), map = map, level = level, at = time() }
	TR.DB().run = S
end

-- Follow the picked route of the dungeon you are in. restart: from the first pull.
function TR.Follow(restart)
	here = findHere()
	local route = here and TR.Picked(here)
	if not route then built, S = nil, nil changed() return end
	built = TR.Build(here, route)
	if #built.pulls == 0 then built, S = nil, nil changed() return end
	local map, level = key()
	local old = TR.DB().run
	if not restart and type(old) == "table" and old.idx == here and old.map == map and old.level == level and time() - (old.at or 0) < RESUME then
		S = old
		if S.route ~= built.key then -- another route picked on the way: start it where its count fits
			S.route, S.k, S.deaths, S.forgot = built.key, 1, 0, 0
			local left = S.cur or 0
			for i, p in ipairs(built.pulls) do
				if p.boss or left < p.count or left <= 0 then S.k = i break end
				left = left - p.count
			end
			S.base = S.cur or S.base
		end
	else
		fresh(built)
	end
	changed()
end

local function update(fightEnd)
	if not S then return end
	local cur, total = readForces()
	if cur then
		if S.cur and cur < S.cur then S.base = math.min(S.base, cur) end
		S.cur = cur
		S.total = total or S.total
		if S.snap and GetTime() < S.snap then S.base = cur end
	end
	if TR.Opt("auto") then
		if TR.Evaluate(built.pulls, S, fightEnd) then diary("moved on") end
		S.bosses = S.bosses or {}
		for name in pairs(doneObjectives()) do
			if not S.bosses[name] then S.bosses[name] = true bossDown(name) end
		end
	end
	changed()
end

function TR.Step(by)
	if TR.previewing then TR.PreviewStep(by) return end
	if not S then return end
	S.k = math.max(1, math.min(#built.pulls + 1, S.k + by))
	S.base, S.deaths, S.forgot = S.cur or 0, 0, 0
	diary("by hand")
	changed()
end
function VaruzForever_RouteStep(by) TR.Step(by) end -- (key bindings)

function TR.IsTank()
	if plain(safe(UnitGroupRolesAssigned, "player")) == "TANK" then return true end
	local spec = GetSpecialization and safe(GetSpecialization)
	return spec and GetSpecializationRole and plain(safe(GetSpecializationRole, spec)) == "TANK" or false
end

---------------------------------------------------------------------------
-- Numbers for the panel
---------------------------------------------------------------------------
-- count now, count after this pull, the dungeon's total, and where the route ends
function TR.Numbers(b, s)
	local total = s.total or b.dungeon.total
	if not total or total <= 0 then total = 1 end
	local before = 0
	for i = 1, math.min(s.k - 1, #b.pulls) do before = before + b.pulls[i].count end
	local cur = s.cur or before
	local gain = s.cur and s.base and math.max(0, s.cur - s.base) or 0
	local left = b.pulls[s.k] and math.max(0, b.pulls[s.k].count - gain) or 0
	local ends = cur + left
	for i = s.k + 1, #b.pulls do ends = ends + b.pulls[i].count end
	return cur, cur + left, total, ends
end

---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_LOGOUT", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED",
	"SCENARIO_CRITERIA_UPDATE", "ENCOUNTER_END", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_SPECIALIZATION_CHANGED", "PLAYER_ROLES_ASSIGNED", "UNIT_DIED" }) do
	pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e, a1, a2, _, _, a5)
	if e == "PLAYER_LOGIN" or e == "PLAYER_LOGOUT" then TR.SyncMDT() return end
	if not ns.F("tankRoute") then return end
	if e == "PLAYER_ENTERING_WORLD" or e == "ZONE_CHANGED_NEW_AREA" then
		C_Timer.After(1.5, function()
			if findHere() ~= here or not S then TR.Follow() end
		end)
	elseif e == "CHALLENGE_MODE_START" then
		TR.hidden = nil
		C_Timer.After(1, function() TR.Follow((readForces() or 0) == 0) end) -- (count already there: a key under way, carry on)
	elseif e == "PLAYER_SPECIALIZATION_CHANGED" or e == "PLAYER_ROLES_ASSIGNED" then
		changed()
	elseif not S then
		return
	elseif e == "UNIT_DIED" then
		-- An enemy's ID is hidden in a key; a player's or pet's is not.
		if not isSecret(a1) and not (type(a1) == "string" and (a1:find("^Creature") or a1:find("^Vehicle"))) then return end
		S.deaths, S.seen = S.deaths + 1, S.seen + 1
		update()
	elseif e == "SCENARIO_CRITERIA_UPDATE" then
		update()
	elseif e == "ENCOUNTER_END" then
		if plain(a5) == 1 and TR.Opt("auto") then
			update()
			bossDown(plain(a2))
			changed()
		end
	elseif e == "PLAYER_REGEN_DISABLED" then
		changed()
	elseif e == "PLAYER_REGEN_ENABLED" then
		C_Timer.After(1, function()
			-- dead while the others fight on: not the end of the pull
			if S and not InCombatLockdown() and not plain(safe(UnitIsDeadOrGhost, "player")) then update(true) diary("fight over") end
		end)
		changed()
	elseif e == "CHALLENGE_MODE_COMPLETED" then
		S.over = true
		changed()
	end
end)
ns.OnFeatureChanged(function(k)
	if k ~= "tankRoute" then return end
	if ns.F(k) then TR.Follow() else built, S, here = nil, nil, nil changed() end
end)
