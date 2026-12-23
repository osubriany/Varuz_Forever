-- Varuz_Forever: fight report. After a dungeon or raid boss (and at the end of
-- a Mythic+ key) a window grades you, each group member and the team, says
-- where the team lost the most, and who struggled with which mechanic. Every
-- report is kept per boss and per key, so the Trends tab shows how you, the
-- team and each regular player are moving over time.
--
-- Data: the game's own damage meter (C_DamageMeter, 12.0+). Its numbers are
-- secret during combat and plain once the fight is over, which is when this
-- reads them. Item levels come from inspecting group members out of combat.
-- The combat log itself is closed to addons in 12.x, so things that need it
-- (kicks missed, defensives pressed, casts per minute) aren't measured.
--
-- Scoring, after carried.io and Wipefest (each axis 0-100):
--   Output     DPS: your share of the group's damage, adjusted for item level,
--              against an even share (1/number of DPS). Healers in a raid:
--              the same among healers. Tanks: shown, not graded.
--   Avoidance  avoidable damage taken, in health bars (the hit / your max
--              health); hits the game marks deadly count double. 100 * 0.8^bars,
--              with long fights scaled down to a 3-minute exposure.
--   Survival   the share of the fight you were alive for (Wipefest). On a
--              wipe, deaths after the group's wipe point don't count.
--              Whole keys: you come back after a death, so it counts deaths
--              instead: 100 * 0.7^deaths (70 with one, 49 with two).
--   Interrupts / Dispels   your share against an even share of the group's,
--              40 at none, 100 at an even share. Dungeons only: in a raid
--              they're assigned, so they're shown as a bonus, not graded.
--   Overall    the axes weighted by role; an axis with nothing to judge
--              drops out and its weight is shared by the others.
-- /varuz report opens the last report, /varuz trends the trends.

local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("Fight report") -- timed under /varuz perf deep
local safe, isSecret = ns.safe, ns.isSecret
local P = "|cff66ccffVaruz Forever|r: "
local ACCENT = { 0.4, 0.8, 1 }

local function plain(v) if isSecret(v) then return nil end return v end
local function on() return ns.F("fightReport") end
local R = {} -- module functions (keeps the local count low)
local function db()
	if R.demo then return R.demo end
	VaruzForeverDB.fightReport = VaruzForeverDB.fightReport or {}
	local d = VaruzForeverDB.fightReport
	d.reports = d.reports or {}
	d.trends = d.trends or {}
	return d
end

local DMT = Enum and Enum.DamageMeterType or {}
local T = {
	dmg = DMT.DamageDone or 0, heal = DMT.HealingDone or 2, absorb = DMT.Absorbs or 4,
	kick = DMT.Interrupts or 5, disp = DMT.Dispels or 6, taken = DMT.DamageTaken or 7,
	avoid = DMT.AvoidableDamageTaken or 8, deaths = DMT.Deaths or 9,
}
local MAX_REPORTS, MAX_TREND = 15, 100 -- (a progression night can be dozens of pulls of one boss)
local ILVL_STEP = 1.01 -- roughly 1% throughput per item level

ns.FightReport = R

---------------------------------------------------------------------------
-- Formatting
---------------------------------------------------------------------------
local function clock(s)
	s = math.max(0, math.floor((s or 0) + 0.5))
	return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end
local function short(n)
	n = n or 0
	if n >= 1e9 then return ("%.2fB"):format(n / 1e9) end
	if n >= 1e6 then return ("%.2fM"):format(n / 1e6) end
	if n >= 1e3 then return ("%.0fK"):format(n / 1e3) end
	return ("%d"):format(n)
end
local GRADES = {
	{ 90, "ff8000", "Legendary" }, { 70, "a335ee", "Epic" }, { 50, "0070dd", "Rare" },
	{ 30, "1eff00", "Uncommon" }, { 0, "9d9d9d", "Poor" },
}
local function grade(score)
	if not score then return "9aa1ad", "-" end
	for _, g in ipairs(GRADES) do
		if score >= g[1] then return g[2], g[3] end
	end
end
local function scoreText(score)
	if not score then return "|cff5f6672-|r" end
	return ("|cff%s%d|r"):format(grade(score), math.floor(score + 0.5))
end
local function classText(name, class)
	local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if c then return c:WrapTextInColorCode(name) end
	return name
end
-- Survival in keys: you come back after a death, so it counts deaths, not time dead
function R.deathScore(n) return 100 * 0.7 ^ (n or 0) end
function R.DeathNote(p) -- "alive 24%" for a fight, "2 deaths" in a key
	if p.byDeaths then
		local n = math.max(1, p.deaths or 1)
		return ("%d death%s"):format(n, n == 1 and "" or "s")
	end
	return ("alive %d%%"):format(math.floor((p.alive or 1) * 100 + 0.5))
end
function R.Counts(p) -- does this player's death cost survival points?
	if p.byDeaths then return (p.deaths or 0) > 0 end
	return (p.alive or 1) < 1
end
function R.DeathTotal(list)
	local n = 0
	for _, p in ipairs(list) do if p.firstDeath then n = n + (p.byDeaths and math.max(1, p.deaths or 1) or 1) end end
	return n
end
local function spellName(id)
	if R.demo and R.demoSpells and R.demoSpells[id] then return R.demoSpells[id] end
	local n = id and C_Spell and C_Spell.GetSpellName and safe(C_Spell.GetSpellName, id)
	return plain(n) or (id and ("spell " .. id)) or "?"
end
local ROLE_TAG = { TANK = "|cff6fa8dcT|r", HEALER = "|cff5ce680H|r", DAMAGER = "|cffff8a5cD|r" }

---------------------------------------------------------------------------
-- Group, roles, item levels (inspect queue, out of combat)
---------------------------------------------------------------------------
local function groupUnits()
	local list = { "player" }
	if IsInRaid() then
		list = {}
		for i = 1, GetNumGroupMembers() do list[#list + 1] = "raid" .. i end
	elseif IsInGroup() then
		for i = 1, GetNumSubgroupMembers() do list[#list + 1] = "party" .. i end
	end
	return list
end
local function rosterMap()
	local m = {}
	for _, u in ipairs(groupUnits()) do
		local g = plain(UnitGUID(u))
		if g then m[g] = u end
	end
	return m
end

local gear = {} -- guid -> { ilvl, role, at }
local queue, queued = {}, {}
local pending -- { unit, guid, at }

local function specRole(specID)
	if not (specID and specID > 0 and GetSpecializationRoleByID) then return nil end
	return safe(GetSpecializationRoleByID, specID)
end
local function myInfo()
	local _, eq = GetAverageItemLevel()
	local role
	local spec = GetSpecialization and GetSpecialization()
	if spec and GetSpecializationRole then role = GetSpecializationRole(spec) end
	return eq and math.floor(eq + 0.5), role
end
function R.QueueInspects()
	for _, u in ipairs(groupUnits()) do
		if not UnitIsUnit(u, "player") and UnitIsPlayer(u) then
			local g = plain(UnitGUID(u))
			local c = g and gear[g]
			if g and not queued[g] and not (c and c.ilvl and time() - c.at < 1800) then
				queued[g] = true
				queue[#queue + 1] = { unit = u, guid = g, tries = 0 }
			end
		end
	end
end
local function inspectTick()
	if InCombatLockdown() or #queue == 0 then return end
	if pending and GetTime() - pending.at < 4 then return end
	pending = nil
	if InspectFrame and InspectFrame:IsShown() then return end
	local job = table.remove(queue, 1)
	local u = job.unit
	if plain(UnitGUID(u)) ~= job.guid then queued[job.guid] = nil return end
	if CanInspect and CanInspect(u) and UnitIsConnected(u) and safe(CheckInteractDistance, u, 1) ~= false then
		if pcall(NotifyInspect, u) then pending = { unit = u, guid = job.guid, at = GetTime() } return end
	end
	job.tries = job.tries + 1
	if job.tries < 6 then queue[#queue + 1] = job else queued[job.guid] = nil end
end
local function onInspectReady(guid)
	if not (pending and guid == pending.guid) then return end
	local u = pending.unit
	pending = nil
	queued[guid] = nil
	local ilvl = C_PaperDollInfo and C_PaperDollInfo.GetInspectItemLevel and plain(safe(C_PaperDollInfo.GetInspectItemLevel, u))
	local spec = GetInspectSpecialization and plain(safe(GetInspectSpecialization, u))
	gear[guid] = { ilvl = ilvl and ilvl > 0 and math.floor(ilvl + 0.5) or nil, role = specRole(spec), at = time() }
	-- the loot summary keeps their worn item levels, to say who a drop is an upgrade for
	if ns.LootSummary and ns.LootSummary.ReadGear then pcall(ns.LootSummary.ReadGear, u) end
	if not (InspectFrame and InspectFrame:IsShown()) and ClearInspectPlayer then pcall(ClearInspectPlayer) end
end

---------------------------------------------------------------------------
-- Reading the damage meter
---------------------------------------------------------------------------
local function meterReady()
	if not (C_DamageMeter and C_DamageMeter.GetCombatSessionFromID) then return false, "this client has no damage meter API" end
	if C_DamageMeter.IsDamageMeterAvailable then
		local ok, why = safe(C_DamageMeter.IsDamageMeterAvailable)
		if ok == false then return false, plain(why) or "the damage meter isn't available" end
	end
	return true
end
local function sessionList()
	local list = C_DamageMeter and C_DamageMeter.GetAvailableCombatSessions and safe(C_DamageMeter.GetAvailableCombatSessions)
	if type(list) ~= "table" or isSecret(list) then return {} end
	return list
end
function R.MaxSessionID()
	local m = 0
	for _, s in ipairs(sessionList()) do
		local id = plain(s.sessionID)
		if id and id > m then m = id end
	end
	return m
end
-- how long a session has run, as far as the game says
local function sessionDur(id)
	for _, s in ipairs(sessionList()) do
		if plain(s.sessionID) == id then return plain(s.durationSeconds) end
	end
end
-- The meter's sessions for a job: those started after it did. A boss pulled
-- while already fighting (trash dragged in) stays in the session that was
-- running, so that one counts too when the new ones don't cover the fight and
-- it grew by about the fight's length meanwhile. nil: nothing fits (yet).
-- job: { from, fromDur, len, touched = { [id] = updated during the fight } }
function R.PickSessions(job)
	if job.from > R.MaxSessionID() then job.from, job.fromDur = 0, nil end -- the meter was reset
	local out, covered, known = {}, 0, true
	for _, s in ipairs(sessionList()) do
		local sid = plain(s.sessionID)
		if sid and sid > job.from then
			out[#out + 1] = sid
			local d = plain(s.durationSeconds)
			if d then covered = covered + d else known = false end
		end
	end
	table.sort(out)
	local need = job.len and job.len * 0.5
	if #out > 0 and (not need or not known or covered >= need) then return out end
	if need and job.from > 0 then
		local d = sessionDur(job.from)
		local grew = d and job.fromDur and d - job.fromDur >= need
		if grew or (d and not job.fromDur and job.touched and job.touched[job.from] and d >= need) then
			table.insert(out, 1, job.from)
			return out, true
		end
	end
	return nil, false, out
end
-- the one the meter's own window shows as Current, if it's long enough to be the fight
local CURRENT = "current"
function R.CurrentFits(job)
	if not (job.len and C_DamageMeter and C_DamageMeter.GetCombatSessionFromType) then return false end
	local s = safe(C_DamageMeter.GetCombatSessionFromType, 1, T.dmg)
	if type(s) ~= "table" or isSecret(s) then return false end
	local d = plain(s.durationSeconds) or plain(safe(C_DamageMeter.GetSessionDurationSeconds, 1))
	return type(d) == "number" and d >= job.len * 0.7 and d <= job.len * 1.5 + 15
end
local function getSession(id, typ)
	local s
	if id == CURRENT then s = safe(C_DamageMeter.GetCombatSessionFromType, 1, typ)
	else s = safe(C_DamageMeter.GetCombatSessionFromID, id, typ) end
	if type(s) ~= "table" or isSecret(s) or type(s.combatSources) ~= "table" then return nil end
	return s
end

-- the killing blow from a death recap, if the game shares it
local function deathCause(recapID)
	if not (recapID and recapID > 0 and C_DeathRecap and C_DeathRecap.GetRecapEvents) then return nil end
	local ev = safe(C_DeathRecap.GetRecapEvents, recapID)
	if type(ev) ~= "table" or isSecret(ev) then return nil end
	local best, bt
	for _, e in ipairs(ev) do
		if type(e) == "table" then
			local ts = plain(e.timestamp) or 0
			if not bt or ts >= bt then best, bt = e, ts end
		end
	end
	if not best then return nil end
	local id = plain(best.spellId) or plain(best.spellID)
	return plain(best.spellName) or (id and spellName(id)) or nil, id
end

-- One record per player across the given sessions (a boss, or a whole key).
local function collect(ids)
	local roster = rosterMap()
	local players, dur = {}, 0
	local offsets = {}
	for _, id in ipairs(ids) do
		offsets[id] = dur
		local s = getSession(id, T.dmg)
		dur = dur + (s and plain(s.durationSeconds) or id == CURRENT and plain(safe(C_DamageMeter.GetSessionDurationSeconds, 1)) or 0)
	end
	local function rec(src)
		local guid = plain(src.sourceGUID)
		if not guid or not (roster[guid] or guid:find("^Player%-")) then return nil end
		local p = players[guid]
		if not p then
			local unit = roster[guid]
			p = {
				guid = guid, unit = unit, class = plain(src.classFilename),
				name = plain(src.name) or (unit and plain(UnitName(unit))) or "?",
				me = plain(src.isLocalPlayer) == true,
				dmg = 0, heal = 0, absorb = 0, kick = 0, disp = 0, taken = 0, avoid = 0, deaths = 0,
			}
			players[guid] = p
		end
		return p
	end
	for _, id in ipairs(ids) do
		for key, typ in pairs(T) do
			local s = getSession(id, typ)
			if s then
				for _, src in ipairs(s.combatSources) do
					local p = rec(src)
					if p then
						local amt = plain(src.totalAmount) or 0
						if key == "deaths" then
							p.deaths = p.deaths + math.max(1, amt)
							local at = plain(src.deathTimeSeconds)
							if at then
								at = at + offsets[id]
								if not p.firstDeath or at < p.firstDeath then
									p.firstDeath = at
									p.recap = plain(src.deathRecapID)
								end
							end
						else
							p[key] = p[key] + amt
						end
					end
				end
			end
		end
	end
	-- avoidable damage, spell by spell
	for guid, p in pairs(players) do
		if p.avoid > 0 and C_DamageMeter.GetCombatSessionSourceFromID then
			p.spells = {}
			for _, id in ipairs(ids) do
				local s
				if id == CURRENT then s = safe(C_DamageMeter.GetCombatSessionSourceFromType, 1, T.avoid, guid)
				else s = safe(C_DamageMeter.GetCombatSessionSourceFromID, id, T.avoid, guid) end
				if type(s) == "table" and not isSecret(s) and type(s.combatSpells) == "table" then
					for _, sp in ipairs(s.combatSpells) do
						local sid, amt = plain(sp.spellID), plain(sp.totalAmount)
						if sid and amt and amt > 0 then
							local e = p.spells[sid] or { id = sid, amount = 0 }
							e.amount = e.amount + amt
							if plain(sp.isDeadly) == true then e.deadly = true end
							p.spells[sid] = e
						end
					end
				end
			end
		end
		if p.recap then p.cause, p.causeID = deathCause(p.recap) end
	end
	return players, dur
end

---------------------------------------------------------------------------
-- Scoring
---------------------------------------------------------------------------
local WEIGHTS = {
	DAMAGER = { perf = 35, avoid = 30, kick = 20, surv = 15, disp = 10 },
	TANK = { avoid = 35, surv = 30, kick = 25, disp = 10 },
	HEALER = { avoid = 30, surv = 25, disp = 25, perf = 20, kick = 10 },
}
local AXES = {
	{ "perf", "Output" }, { "avoid", "Avoidance" }, { "surv", "Survival" },
	{ "kick", "Interrupts" }, { "disp", "Dispels" },
}
local function clamp(v) return math.max(0, math.min(100, v)) end
-- share of an even share -> 0..100
local function shareCurve(r)
	if r >= 1 then return 100 end
	if r >= 0.6 then return 60 + (r - 0.6) / 0.4 * 40 end
	if r >= 0.33 then return (r - 0.33) / 0.27 * 60 end
	return 0
end
local function median(t)
	if #t == 0 then return nil end
	table.sort(t)
	local m = math.floor((#t + 1) / 2)
	return #t % 2 == 1 and t[m] or (t[m] + t[m + 1]) / 2
end

-- fills in role, ilvl, health bars and every axis; returns team figures
local function score(players, dur, isRaid, kill, byDeaths)
	local list = {}
	local myIlvl, myRole = myInfo()
	for _, p in pairs(players) do
		local g = gear[p.guid]
		if p.me and not p.demo then p.ilvl, p.role = myIlvl, myRole end
		p.ilvl = p.ilvl or (g and g.ilvl)
		local role = p.unit and UnitGroupRolesAssigned(p.unit)
		if role and role ~= "NONE" then p.role = role end
		p.role = p.role or (g and g.role) or "DAMAGER"
		local hp = p.unit and plain(UnitHealthMax(p.unit)) or p.hp
		p.maxHP = hp and hp > 0 and hp or nil
		list[#list + 1] = p
	end
	-- missing max health: the group median stands in
	local hps = {}
	for _, p in ipairs(list) do if p.maxHP then hps[#hps + 1] = p.maxHP end end
	local medHP = median(hps) or 1
	dur = math.max(dur or 1, 1)
	local exposure = 180 / math.max(180, dur) -- long fights: per 3 minutes

	-- Output, gear adjusted
	local function output(role, field)
		local grp, ilvls = {}, {}
		for _, p in ipairs(list) do
			if p.role == role then
				grp[#grp + 1] = p
				if p.ilvl then ilvls[#ilvls + 1] = p.ilvl end
			end
		end
		local avgIlvl = median(ilvls)
		local total = 0
		for _, p in ipairs(grp) do
			local v = field(p)
			p.adj = (avgIlvl and p.ilvl) and v * ILVL_STEP ^ (avgIlvl - p.ilvl) or v
			total = total + p.adj
		end
		if #grp < 2 or total <= 0 then return end
		for _, p in ipairs(grp) do
			p.share = p.adj / total
			p.expected = 1 / #grp
			p.perf = shareCurve(p.share / p.expected)
		end
	end
	output("DAMAGER", function(p) return p.dmg end)
	if isRaid then output("HEALER", function(p) return p.heal + p.absorb end) end

	-- Survival: wipe point = the group's Nth death
	local deathTimes = {}
	for _, p in ipairs(list) do if p.firstDeath then deathTimes[#deathTimes + 1] = p.firstDeath end end
	table.sort(deathTimes)
	local cutoff = dur + 1
	if not kill then
		local n = math.max(2, math.ceil(#list * 0.2))
		if deathTimes[n] then cutoff = deathTimes[n] end
	end
	-- interrupts / dispels: even share among those who can
	local kicks, kickers, disps, dispers = 0, 0, 0, 0
	for _, p in ipairs(list) do
		p.kickOK = p.role ~= "HEALER" or p.kick > 0
		p.dispOK = p.role == "HEALER" or p.disp > 0
		if p.kickOK then kicks, kickers = kicks + p.kick, kickers + 1 end
		if p.dispOK then disps, dispers = disps + p.disp, dispers + 1 end
	end
	for _, p in ipairs(list) do
		local hp = p.maxHP or medHP
		p.bars = p.avoid / hp
		local deadlyBars = 0
		for _, e in pairs(p.spells or {}) do
			e.bars = e.amount / hp
			if e.deadly then deadlyBars = deadlyBars + e.bars end
		end
		p.avoidScore = 100 * 0.8 ^ ((p.bars + deadlyBars) * exposure)
		local alive = 1
		if byDeaths then
			p.byDeaths = true
			p.survScore = R.deathScore(p.deaths)
		else
			if p.firstDeath and p.firstDeath <= cutoff then alive = p.firstDeath / dur end
			p.survScore = 100 * alive
		end
		p.alive = alive
		if not isRaid and kicks > 0 and p.kickOK then
			p.kickScore = clamp(40 + 60 * math.min(1, p.kick / (kicks / kickers)))
		end
		if not isRaid and disps > 0 and p.dispOK then
			p.dispScore = clamp(40 + 60 * math.min(1, p.disp / (disps / dispers)))
		end
		local ax = { perf = p.perf, avoid = p.avoidScore, surv = p.survScore, kick = p.kickScore, disp = p.dispScore }
		local w, sum = 0, 0
		for k, wt in pairs(WEIGHTS[p.role] or WEIGHTS.DAMAGER) do
			if ax[k] then w, sum = w + wt, sum + wt * ax[k] end
		end
		p.ax = ax
		p.overall = w > 0 and sum / w or nil
	end
	return list, { kicks = kicks, disps = disps, dur = dur }
end

---------------------------------------------------------------------------
-- Notes: where the team lost the most, who struggled with what
---------------------------------------------------------------------------
local function teamNotes(list, team, rep, trend)
	local notes = {}
	local function add(t) notes[#notes + 1] = t end
	-- result against history
	-- (this fight isn't in the history yet: every entry is a past one)
	if trend and #trend.entries > 0 then
		local prevDur, n = 0, 0
		for i = #trend.entries, math.max(1, #trend.entries - 4), -1 do
			local e = trend.entries[i]
			if e.kill and e.dur then prevDur, n = prevDur + e.dur, n + 1 end
		end
		if rep.kill and n > 0 then
			local d = rep.dur - prevDur / n
			add(("%s in %s: %s %s than your last %d on average."):format(rep.kind == "mplus" and "Key done" or "Kill",
				clock(rep.dur), clock(math.abs(d)), d <= 0 and "|cff5ce680faster|r" or "|cffff8a5cslower|r", n))
		end
	end
	-- deaths
	local dead = {}
	for _, p in ipairs(list) do if p.firstDeath then dead[#dead + 1] = p end end
	table.sort(dead, function(a, b) return a.firstDeath < b.firstDeath end)
	if #dead > 0 then
		local parts = {}
		for i = 1, math.min(5, #dead) do
			local p = dead[i]
			parts[#parts + 1] = ("%s %s%s"):format(classText(p.name, p.class), clock(p.firstDeath), p.cause and (" (" .. p.cause .. ")") or "")
		end
		local total = R.DeathTotal(dead)
		add(("|cffff6655%d death%s|r: %s%s"):format(total, total == 1 and "" or "s", table.concat(parts, ", "), #dead > 5 and ", ..." or ""))
	else
		add("|cff5ce680No deaths.|r")
	end
	-- avoidable, by mechanic
	local bySpell, totalBars = {}, 0
	for _, p in ipairs(list) do
		totalBars = totalBars + (p.bars or 0)
		for id, e in pairs(p.spells or {}) do
			local s = bySpell[id] or { id = id, bars = 0, deadly = e.deadly, who = {} }
			s.bars = s.bars + (e.bars or 0)
			s.who[#s.who + 1] = { p = p, bars = e.bars or 0 }
			bySpell[id] = s
		end
	end
	local spells = {}
	for _, s in pairs(bySpell) do spells[#spells + 1] = s end
	table.sort(spells, function(a, b) return a.bars > b.bars end)
	if totalBars >= 0.05 then
		add(("Avoidable damage: |cffffd24d%.1f health bars|r across the group. Worst mechanics:"):format(totalBars))
		for i = 1, math.min(3, #spells) do
			local s = spells[i]
			table.sort(s.who, function(a, b) return a.bars > b.bars end)
			local who = {}
			for j = 1, math.min(3, #s.who) do
				who[#who + 1] = ("%s %.1f"):format(classText(s.who[j].p.name, s.who[j].p.class), s.who[j].bars)
			end
			add(("    %s%s: %.1f bars (%s)"):format(spellName(s.id), s.deadly and " |cffff6655deadly|r" or "", s.bars, table.concat(who, ", ")))
		end
	else
		add("|cff5ce680Almost no avoidable damage taken.|r")
	end
	-- interrupts
	if team.kicks > 0 then
		local top, none = nil, {}
		for _, p in ipairs(list) do
			if not top or p.kick > top.kick then top = p end
			if p.kickOK and p.kick == 0 and p.role ~= "HEALER" then none[#none + 1] = classText(p.name, p.class) end
		end
		local share = top.kick / team.kicks
		local line = ("Interrupts: %d. Most: %s with %d (%d%%)."):format(team.kicks, classText(top.name, top.class), top.kick, math.floor(share * 100 + 0.5))
		if not rep.raid and #none > 0 then line = line .. " |cffff8a5cNone from|r " .. table.concat(none, ", ") .. "." end
		if not rep.raid and share > 0.6 and #list >= 4 then line = line .. " Kicks leaned on one player: set a rotation." end
		add(line)
	elseif not rep.raid then
		add("No interrupts this fight.")
	end
	if team.disps > 0 then
		local who = {}
		for _, p in ipairs(list) do if p.disp > 0 then who[#who + 1] = ("%s %d"):format(classText(p.name, p.class), p.disp) end end
		add(("Dispels: %d (%s)."):format(team.disps, table.concat(who, ", ")))
	end
	-- output for gear
	local low
	for _, p in ipairs(list) do
		if p.role == "DAMAGER" and p.share and p.expected and (not low or p.share / p.expected < low.share / low.expected) then low = p end
	end
	if low and low.share / low.expected < 0.8 then
		add(("Lowest damage for gear: %s at %d%% of an even share%s."):format(classText(low.name, low.class),
			math.floor(low.share / low.expected * 100 + 0.5), low.alive < 0.95 and (" (dead for " .. math.floor((1 - low.alive) * 100) .. "% of the fight)") or ""))
	end
	return notes
end

local function playerNotes(list)
	local out = {}
	local sorted = {}
	for _, p in ipairs(list) do sorted[#sorted + 1] = p end
	table.sort(sorted, function(a, b) return (a.overall or 100) < (b.overall or 100) end)
	for _, p in ipairs(sorted) do
		local bits = {}
		if p.avoidScore and p.avoidScore < 70 then
			local worst
			for _, e in pairs(p.spells or {}) do if not worst or e.bars > worst.bars then worst = e end end
			bits[#bits + 1] = ("%.1f health bars of avoidable damage%s"):format(p.bars,
				worst and (", most from " .. spellName(worst.id) .. (" (%.1f)"):format(worst.bars)) or "")
		end
		if p.byDeaths and p.deaths > 0 and p.firstDeath then
			bits[#bits + 1] = ("%s, the first at %s%s"):format(R.DeathNote(p), clock(p.firstDeath), p.cause and (" to " .. p.cause) or "")
		elseif p.alive < 0.9 then
			bits[#bits + 1] = ("died at %s%s"):format(clock(p.firstDeath), p.cause and (" to " .. p.cause) or "")
		end
		if p.perf and p.perf < 60 then
			bits[#bits + 1] = ("damage %d%% of an even share for their gear"):format(math.floor(p.share / p.expected * 100 + 0.5))
		end
		if p.kickScore and p.kick == 0 then bits[#bits + 1] = "no interrupts" end
		if p.dispScore and p.disp == 0 and p.role == "HEALER" then bits[#bits + 1] = "no dispels" end
		if #bits > 0 then
			out[#out + 1] = ("%s %s: %s"):format(scoreText(p.overall), classText(p.name, p.class), table.concat(bits, "; "))
		end
		if #out >= 10 then break end
	end
	return out
end

---------------------------------------------------------------------------
-- Building, saving, trends
---------------------------------------------------------------------------
local function trendOf(key, name)
	local t = db().trends
	t[key] = t[key] or { name = name, entries = {} }
	t[key].name = name
	return t[key]
end
local function avgOf(entries, field, from, to)
	local s, n = 0, 0
	for i = math.max(1, from), math.min(#entries, to) do
		local v = entries[i][field]
		if v then s, n = s + v, n + 1 end
	end
	return n > 0 and s / n or nil
end

-- Key reports saved before keys counted deaths: rescore them once.
function R.Rescore(rep)
	if rep.kind ~= "mplus" or rep.byDeaths then return end
	rep.byDeaths = true
	local scores = {}
	for _, p in ipairs(rep.players) do
		p.byDeaths, p.alive = true, 1
		if p.ax then
			p.ax.surv = R.deathScore(p.deaths)
			local w, sum = 0, 0
			for k, wt in pairs(WEIGHTS[p.role] or WEIGHTS.DAMAGER) do
				if p.ax[k] then w, sum = w + wt, sum + wt * p.ax[k] end
			end
			if w > 0 then p.overall = sum / w end
		end
		if p.overall then scores[#scores + 1] = p.overall end
	end
	rep.team = median(scores) or rep.team
	local tr = db().trends[rep.key]
	for _, e in ipairs(tr and tr.entries or {}) do
		if e.t == rep.at then
			e.team = rep.team
			for _, p in ipairs(rep.players) do
				if e.players and p.overall then e.players[p.name] = math.floor(p.overall + 0.5) end
				if p.me then e.you, e.ax = p.overall, p.ax end
			end
		end
	end
end

function R.Build(ids, meta, fake)
	local ok, why = meterReady()
	if fake then ok = true end
	if not ok then print(P .. "fight report skipped: " .. why) return nil end
	if #ids == 0 and not fake then
		print(P .. ("fight report: the game's damage meter has no session for %s (%s)."):format(meta.name or "that fight", meta.why or "none found"))
		return nil
	end
	local players, dur
	if fake then players, dur = fake.players, fake.dur else players, dur = collect(ids) end
	if not next(players) then return nil end
	-- keys: the meter's sessions can add up to more than the run took, so the
	-- key's own timer is the duration, and combat time can't be longer than it
	local runTime = meta.time and meta.time > 0 and meta.time or nil
	if runTime then dur = math.min(dur, runTime) end
	local list, team = score(players, dur, meta.raid, meta.kill, meta.kind == "mplus")
	local trend = trendOf(meta.key, meta.name)
	local rep = {
		key = meta.key, name = meta.name, diff = meta.diff, kind = meta.kind, kill = meta.kill,
		raid = meta.raid, bossPct = meta.bossPct, byDeaths = meta.kind == "mplus" or nil, dur = runTime or dur, combat = dur, at = meta.at or time(), level = meta.level, onTime = meta.onTime, players = {},
	}
	local teamScores, me = {}, nil
	for _, p in ipairs(list) do
		if p.overall then teamScores[#teamScores + 1] = p.overall end
		local spells = {}
		for _, e in pairs(p.spells or {}) do spells[#spells + 1] = { id = e.id, bars = e.bars, deadly = e.deadly } end
		table.sort(spells, function(a, b) return a.bars > b.bars end)
		for i = #spells, 9, -1 do spells[i] = nil end
		local row = {
			name = p.name, class = p.class, role = p.role, ilvl = p.ilvl, me = p.me,
			dps = p.dmg / dur, hps = (p.heal + p.absorb) / dur, taken = p.taken, kick = p.kick, disp = p.disp,
			deaths = p.deaths, firstDeath = p.firstDeath, cause = p.cause, causeID = p.causeID, alive = p.alive, byDeaths = p.byDeaths, bars = p.bars,
			share = p.share, expected = p.expected, overall = p.overall, ax = p.ax, spells = spells,
		}
		rep.players[#rep.players + 1] = row
		if p.me then me = row end
	end
	table.sort(rep.players, function(a, b)
		local order = { TANK = 1, HEALER = 2, DAMAGER = 3 }
		if a.role ~= b.role then return (order[a.role] or 3) < (order[b.role] or 3) end
		return (a.role == "HEALER" and a.hps or a.dps) > (b.role == "HEALER" and b.hps or b.dps)
	end)
	rep.team = median(teamScores)
	-- history entry (before the notes, so they compare against the past)
	local entry = { t = rep.at, kill = rep.kill, dur = rep.dur, team = rep.team, level = rep.level, pct = meta.bossPct, players = {} }
	if me then entry.you, entry.ax, entry.dps = me.overall, me.ax, me.dps end
	for _, p in ipairs(rep.players) do entry.players[p.name] = p.overall and math.floor(p.overall + 0.5) or nil end
	-- per mechanic, for the "last N fights" view: team health bars, who took them
	entry.size, entry.kicks, entry.mech, entry.deaths, entry.cls = #rep.players, 0, {}, {}, {}
	for _, p in ipairs(rep.players) do
		entry.kicks = entry.kicks + (p.kick or 0)
		entry.cls[p.name] = p.class
		for _, e in ipairs(p.spells) do
			local m = entry.mech[e.id] or { b = 0, w = {} }
			m.b = m.b + (e.bars or 0)
			if e.deadly then m.d = true end
			m.w[p.name] = math.floor((e.bars or 0) * 100 + 0.5) / 100
			entry.mech[e.id] = m
		end
		if p.firstDeath then entry.deaths[#entry.deaths + 1] = { n = p.name, t = math.floor(p.firstDeath), c = p.cause, ci = p.causeID } end
	end
	for _, m in pairs(entry.mech) do m.b = math.floor(m.b * 100 + 0.5) / 100 end
	rep.notes = teamNotes(list, team, rep, trend)
	rep.people = playerNotes(list)
	-- you, against your own history here
	if me and me.overall then
		local n = #trend.entries
		local past = avgOf(trend.entries, "you", n - 4, n)
		local best
		for _, e in ipairs(trend.entries) do if e.dps and (not best or e.dps > best) then best = e.dps end end
		local line = ("You: %s overall"):format(scoreText(me.overall))
		if past then line = line .. (" (your last %d here averaged %s)"):format(math.min(5, n), scoreText(past)) end
		line = line .. (". DPS %s%s."):format(short(me.dps), best and (best > me.dps and (", your best here is " .. short(best)) or ", |cff5ce680your best here|r") or "")
		rep.you = line
	end
	trend.entries[#trend.entries + 1] = entry
	while #trend.entries > MAX_TREND do table.remove(trend.entries, 1) end
	local reports = db().reports
	table.insert(reports, 1, rep)
	while #reports > MAX_REPORTS do table.remove(reports) end
	return rep
end

---------------------------------------------------------------------------
-- Window: a small drawing kit (pooled text, boxes, lines, hover areas)
---------------------------------------------------------------------------
local W, H = 920, 680
local CW = W - 46 -- scroll content width
local win
local view = { mode = "overview", index = 1, range = 5 }
local U = { used = {}, pools = {}, loss = setmetatable({}, { __mode = "k" }) }
local C = {
	bg = { 0.045, 0.05, 0.064 }, head = { 0.065, 0.072, 0.092 }, card = { 0.083, 0.09, 0.114 },
	edge = { 0.17, 0.19, 0.24 }, text = { 0.92, 0.93, 0.95 }, mute = { 0.6, 0.64, 0.7 }, faint = { 0.4, 0.43, 0.49 },
	good = { 0.36, 0.86, 0.5 }, warn = { 1, 0.74, 0.3 }, bad = { 1, 0.4, 0.36 }, you = { 1, 0.82, 0.3 },
	team = { 0.4, 0.78, 1 }, accent = { 0.4, 0.8, 1 }, ink = { 0.04, 0.04, 0.05 },
}
local AXC = { perf = { 1, 0.56, 0.26 }, avoid = { 0.68, 0.46, 1 }, surv = { 1, 0.4, 0.42 }, kick = { 0.36, 0.7, 1 }, disp = { 0.3, 0.84, 0.74 } }
local AXSHORT = { perf = "OUTPUT", avoid = "AVOID", surv = "ALIVE", kick = "KICKS", disp = "DISPEL" }
local FONTS = { s = "GameFontHighlightSmall", m = "GameFontHighlight", big = "GameFontHighlightLarge",
	huge = "GameFontNormalHuge", t = "GameFontDisableSmall", label = "GameFontNormalSmall" }
local LAYERS = { BG = { "BACKGROUND", -8 }, BG2 = { "BACKGROUND", 0 }, BORDER = { "BORDER", 0 }, ARTWORK = { "ARTWORK", 0 }, OVERLAY = { "OVERLAY", 0 } }
local function hexOf(c) return ("%02x%02x%02x"):format(math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255)) end
local function rgb(h) return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 } end
local function paint(c, s) return "|cff" .. hexOf(c) .. s .. "|r" end
local function classColor(class)
	local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if c and c.r then return { c.r, c.g, c.b } end
	return { 0.72, 0.74, 0.78 }
end
-- 0..100 -> red, amber, green
local function heat(v)
	if not v then return C.faint end
	v = math.max(0, math.min(100, v)) / 100
	if v < 0.5 then local t = v / 0.5 return { 0.9, 0.32 + 0.42 * t, 0.3 } end
	local t = (v - 0.5) / 0.5
	return { 0.9 - 0.56 * t, 0.74 + 0.12 * t, 0.3 + 0.2 * t }
end

local function acquire(kind, make)
	local pool = U.pools[kind]
	if not pool then pool = {} U.pools[kind] = pool end
	local n = (U.used[kind] or 0) + 1
	U.used[kind] = n
	local o = pool[n]
	if not o then o = make() pool[n] = o end
	if o.ClearAllPoints then o:ClearAllPoints() end
	o:Show()
	return o
end
function U.Reset()
	for kind, pool in pairs(U.pools) do
		for i = 1, #pool do pool[i]:Hide() end
		U.used[kind] = 0
	end
end
-- y grows downward from the top of the content
function U.Text(x, y, s, font, w, justify, color, nowrap)
	font = font or "s"
	local fs = acquire("fs:" .. font, function() return win.content:CreateFontString(nil, "OVERLAY", FONTS[font]) end)
	fs:SetPoint("TOPLEFT", win.content, "TOPLEFT", x, -y)
	fs:SetWidth(w or 0)
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(w ~= nil and not nowrap)
	fs:SetText(s or "")
	local c = color or C.text
	fs:SetTextColor(c[1], c[2], c[3])
	return fs
end
function U.Rect(x, y, w, h, c, a, layer)
	layer = layer or "ARTWORK"
	local t = acquire("tex:" .. layer, function() local l = LAYERS[layer] return win.content:CreateTexture(nil, l[1], nil, l[2]) end)
	t:SetColorTexture(c[1], c[2], c[3], a or 1)
	t:SetPoint("TOPLEFT", win.content, "TOPLEFT", x, -y)
	t:SetSize(math.max(0.5, w), math.max(0.5, h))
	return t
end
function U.Icon(x, y, size, tex)
	local t = acquire("icon", function() return win.content:CreateTexture(nil, "ARTWORK", nil, 3) end)
	t:SetTexture(tex or 134400)
	t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	t:SetPoint("TOPLEFT", win.content, "TOPLEFT", x, -y)
	t:SetSize(size, size)
	return t
end
function U.Line(x1, y1, x2, y2, c, a, thick)
	if not win.content.CreateLine then return end
	local l = acquire("line", function() return win.content:CreateLine(nil, "ARTWORK", nil, 4) end)
	l:SetColorTexture(c[1], c[2], c[3], a or 1)
	l:SetThickness(thick or 2)
	l:SetStartPoint("TOPLEFT", win.content, x1, -y1)
	l:SetEndPoint("TOPLEFT", win.content, x2, -y2)
	return l
end
function U.Hit(x, y, w, h, tip, click, hl)
	local b = acquire("hit", function()
		local f = CreateFrame("Button", nil, win.content)
		f.hl = f:CreateTexture(nil, "HIGHLIGHT")
		f.hl:SetAllPoints()
		f.hl:SetColorTexture(1, 1, 1, 0.05)
		f:SetScript("OnEnter", function(self)
			if not self.tip then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			self.tip(GameTooltip)
			GameTooltip:Show()
		end)
		f:SetScript("OnLeave", function() GameTooltip:Hide() end)
		f:SetScript("OnClick", function(self) if self.click then self.click() end end)
		return f
	end)
	b:SetPoint("TOPLEFT", win.content, "TOPLEFT", x, -y)
	b:SetSize(math.max(1, w), math.max(1, h))
	b.tip, b.click = tip, click
	b.hl:SetShown(hl ~= false)
	return b
end
function U.Card(x, y, w, h, title, right)
	U.Rect(x, y, w, h, C.card, 1, "BG")
	U.Rect(x, y, w, 1, C.edge, 1, "BORDER")
	if title then U.Text(x + 14, y + 11, title:upper(), "label", nil, nil, C.mute) end
	if right then U.Text(x + w - 314, y + 11, right, "t", 300, "RIGHT", C.faint, true) end
end
function U.Bar(x, y, w, h, frac, c, a)
	U.Rect(x, y, w, h, C.edge, 0.5, "BORDER")
	if frac and frac > 0 then U.Rect(x, y, math.max(1, w * math.min(1, frac)), h, c, a or 1, "ARTWORK") end
end
function U.Cell(x, y, w, h, v)
	local c = heat(v)
	U.Rect(x, y, w, h, c, v and 0.24 or 0.08, "BORDER")
	U.Rect(x, y + h - 2, w, 2, c, v and 0.95 or 0.3, "ARTWORK")
	U.Text(x, y + (h - 11) / 2, v and tostring(math.floor(v + 0.5)) or "-", "s", w, "CENTER", v and C.text or C.faint, true)
end
function U.Pill(x, y, w, h, score, font)
	local c = score and rgb((grade(score))) or C.faint
	U.Rect(x, y, w, h, c, score and 0.2 or 0.08, "BORDER")
	U.Rect(x, y, 2, h, c, 1, "ARTWORK")
	local big = font == "big"
	U.Text(x, y + (h - (big and 16 or 11)) / 2, score and tostring(math.floor(score + 0.5)) or "-", font or "s", w, "CENTER", c, true)
end
function U.Tag(x, y, text, c)
	local fs = U.Text(x + 6, y + 3, text, "t", nil, nil, c, true)
	local w = fs:GetStringWidth() + 12
	U.Rect(x, y, w, 16, c, 0.16, "BORDER")
	return w
end
-- tiny bar chart: values 0..100, oldest first (invert: lower is better)
function U.Spark(x, y, w, h, vals, colorOf)
	local n = #vals
	if n == 0 then return end
	local bw = math.max(2, w / n - 1)
	for i, v in ipairs(vals) do
		local hh = math.max(1, (v or 0) / 100 * h)
		local c = colorOf and colorOf(v) or rgb((grade(v)))
		U.Rect(x + (i - 1) * (bw + 1), y + h - hh, bw, hh, c, i == n and 1 or 0.65, "ARTWORK")
	end
end
function U.Legend(x, y, items)
	for _, it in ipairs(items) do
		U.Rect(x, y + 1, 10, 10, it[1], 0.95, "ARTWORK")
		local fs = U.Text(x + 14, y, it[2], "s", nil, nil, C.mute, true)
		x = x + 14 + fs:GetStringWidth() + 16
	end
	return x
end
-- tiles: { label, value, sub, color, tip }
function U.Tiles(y, tiles)
	local n, gap = #tiles, 10
	local tw = (CW - (n - 1) * gap) / n
	for i, t in ipairs(tiles) do
		local x = (i - 1) * (tw + gap)
		U.Card(x, y, tw, 66)
		U.Rect(x, y, 2, 66, t[4] or C.accent, 0.9, "BORDER")
		U.Text(x + 14, y + 10, t[1]:upper(), "label", tw - 20, "LEFT", C.mute, true)
		U.Text(x + 14, y + 26, t[2], "big", tw - 20, "LEFT", t[4] or C.text, true)
		U.Text(x + 14, y + 48, t[3] or "", "t", tw - 20, "LEFT", C.faint, true)
		if t[5] then U.Hit(x, y, tw, 66, t[5], nil, false) end
	end
	return 66
end
-- line chart: series = { { values = {}, color, dots = {} } }, values 0..100
function U.LineChart(x, y, w, h, n, series, tipAt)
	for _, g in ipairs({ 0, 25, 50, 75, 100 }) do
		local gy = y + h - g / 100 * h
		U.Rect(x, gy, w, 1, C.edge, g == 0 and 1 or 0.4, "BORDER")
		U.Text(x - 30, gy - 5, tostring(g), "t", 24, "RIGHT", C.faint, true)
	end
	local step = n > 1 and w / (n - 1) or 0
	local function px(i) return n > 1 and x + (i - 1) * step or x + w / 2 end
	for _, s in ipairs(series) do
		local lx, ly
		for i = 1, n do
			local v = s.values[i]
			if v then
				local cx, cy = px(i), y + h - v / 100 * h
				if lx then U.Line(lx, ly, cx, cy, s.color, 0.9, 2) end
				local dc = s.dots and s.dots[i] or s.color
				U.Rect(cx - 3, cy - 3, 6, 6, dc, 1, "OVERLAY")
				lx, ly = cx, cy
			end
		end
	end
	if tipAt then
		local colW = n > 1 and step or w
		for i = 1, n do U.Hit(px(i) - colW / 2, y, colW, h, tipAt(i), nil, true) end
	end
end
function U.SpellTex(id)
	local t = id and C_Spell and C_Spell.GetSpellTexture and safe(C_Spell.GetSpellTexture, id)
	return plain(t)
end
function U.SpellIcon(id)
	local t = U.SpellTex(id)
	return t and ("|T%s:14:14:0:0:64:64:5:59:5:59|t "):format(tostring(t)) or ""
end
local function delta(d, lowerBetter, fmt)
	if not d then return "" end
	local good = lowerBetter and d <= 0 or (not lowerBetter and d >= 0)
	local txt = (fmt and fmt(math.abs(d))) or tostring(math.floor(math.abs(d) + 0.5))
	return paint(good and C.good or C.bad, (d >= 0 and "+" or "-") .. txt)
end

---------------------------------------------------------------------------
-- Reading a report: losses per area, mechanics, focus areas
---------------------------------------------------------------------------
-- average points each area cost a player (they add up to 100 - average score)
function R.Losses(rep)
	local loss, n, sum = { perf = 0, avoid = 0, surv = 0, kick = 0, disp = 0 }, 0, 0
	for _, p in ipairs(rep.players) do
		if p.overall and p.ax then
			local wts = WEIGHTS[p.role] or WEIGHTS.DAMAGER
			local tw = 0
			for k, wt in pairs(wts) do if p.ax[k] then tw = tw + wt end end
			if tw > 0 then
				n, sum = n + 1, sum + p.overall
				local pl = {}
				for k, wt in pairs(wts) do
					if p.ax[k] then
						pl[k] = wt / tw * (100 - p.ax[k])
						loss[k] = loss[k] + pl[k]
					end
				end
				U.loss[p] = pl
			end
		end
	end
	if n == 0 then return nil end
	for k in pairs(loss) do loss[k] = loss[k] / n end
	return loss, sum / n
end

function R.Mechanics(rep)
	local by = {}
	for _, p in ipairs(rep.players) do
		for _, e in ipairs(p.spells or {}) do
			local s = by[e.id] or { id = e.id, bars = 0, who = {} }
			s.bars = s.bars + (e.bars or 0)
			if e.deadly then s.deadly = true end
			s.who[#s.who + 1] = { p = p, bars = e.bars or 0 }
			by[e.id] = s
		end
	end
	local list = {}
	for _, s in pairs(by) do
		table.sort(s.who, function(a, b) return a.bars > b.bars end)
		list[#list + 1] = s
	end
	table.sort(list, function(a, b) return a.bars > b.bars end)
	return list
end

function R.Stats(rep)
	local s = { bars = 0, kicks = 0, disps = 0, dead = {}, n = #rep.players }
	s.deaths = R.DeathTotal(rep.players)
	local il, nl = 0, 0
	for _, p in ipairs(rep.players) do
		s.bars = s.bars + (p.bars or 0)
		s.kicks, s.disps = s.kicks + (p.kick or 0), s.disps + (p.disp or 0)
		if p.firstDeath then s.dead[#s.dead + 1] = p end
		if not s.topKick or (p.kick or 0) > (s.topKick.kick or 0) then s.topKick = p end
		if p.ilvl then
			il, nl = il + p.ilvl, nl + 1
			s.ilo, s.ihi = math.min(s.ilo or p.ilvl, p.ilvl), math.max(s.ihi or p.ilvl, p.ilvl)
		end
		if p.me then s.me = p end
	end
	table.sort(s.dead, function(a, b) return a.firstDeath < b.firstDeath end)
	if nl > 0 then s.ilvl = il / nl end
	local tr = db().trends[rep.key]
	if tr then
		local sum, n = 0, 0
		for i = #tr.entries, 1, -1 do
			local e = tr.entries[i]
			if e.t < rep.at and e.kill and e.dur then
				sum, n = sum + e.dur, n + 1
				if n >= 5 then break end
			end
		end
		if n > 0 then s.prevDur, s.prevN = sum / n, n end
	end
	if s.me and s.me.overall then
		s.rank = 1
		for _, p in ipairs(rep.players) do if p.overall and p.overall > s.me.overall then s.rank = s.rank + 1 end end
	end
	return s
end

local function bossName(name) return name and (name:gsub("%s*%b()", "")) or "" end
-- the researched tip for a spell, else one for its kind
function R.Tip(boss, id, deadly)
	local tips = ns.FightTips
	local t = tips and tips.Spell(boss, spellName(id))
	if t then
		local label = tips.Kind(t.kind)
		return t.tip, label, t.kind
	end
	if deadly then return "The game marks this deadly: one or two hits can kill. Dodge it before anything else, and use a defensive if you can't.", "Deadly" end
	return "Watch for its telegraph and move early; stand where you won't have to move far.", nil
end

local function nm(p) return classText(p.name, p.class) end
function R.Focus(rep)
	local loss, avg = R.Losses(rep)
	if not loss then return {} end
	local mech, st = R.Mechanics(rep), R.Stats(rep)
	local boss = bossName(rep.name)
	local out = {}
	for _, a in ipairs(AXES) do
		local k = a[1]
		local f = { axis = k, label = a[2], pts = loss[k] or 0, lines = {} }
		if k == "avoid" then
			f.head = ("%.1f health bars of avoidable damage across the group"):format(st.bars)
			for i = 1, math.min(2, #mech) do
				local s = mech[i]
				local who = {}
				for j = 1, math.min(3, #s.who) do who[#who + 1] = ("%s %.1f"):format(nm(s.who[j].p), s.who[j].bars) end
				f.lines[#f.lines + 1] = ("%s%s%s: %.1f (%s)"):format(U.SpellIcon(s.id), spellName(s.id), s.deadly and " |cffff6655deadly|r" or "", s.bars, table.concat(who, ", "))
			end
			if mech[1] then f.act = spellName(mech[1].id) .. ": " .. R.Tip(boss, mech[1].id, mech[1].deadly) end
		elseif k == "surv" then
			local dead, causes = {}, {}
			for _, p in ipairs(st.dead) do if R.Counts(p) then dead[#dead + 1] = p end end
			local total = R.DeathTotal(dead)
			f.head = ("%d death%s, the first at %s"):format(total, total == 1 and "" or "s", dead[1] and clock(dead[1].firstDeath) or "?")
			for i, p in ipairs(dead) do
				if i <= 3 then
					f.lines[#f.lines + 1] = ("%s  %s%s, %s"):format(clock(p.firstDeath), nm(p), p.cause and (" to " .. p.cause) or "", R.DeathNote(p))
				end
				if p.cause then causes[p.cause] = (causes[p.cause] or 0) + 1 end
			end
			local bc, bn
			for c, n in pairs(causes) do if not bn or n > bn then bc, bn = c, n end end
			if bn and bn >= 2 then
				f.act = ("%s killed %d players: plan a defensive or healing cooldown for it."):format(bc, bn)
			elseif dead[1] then
				f.act = ("The earliest death costs the most: keep %s alive past %s with a defensive, healthstone or potion."):format(dead[1].name, clock(dead[1].firstDeath))
			end
		elseif k == "perf" then
			local low = {}
			for _, p in ipairs(rep.players) do if p.ax and p.ax.perf and p.ax.perf < 80 then low[#low + 1] = p end end
			table.sort(low, function(x, z) return x.ax.perf < z.ax.perf end)
			f.head = ("%d player%s below an even share for their gear"):format(#low, #low == 1 and "" or "s")
			for i = 1, math.min(3, #low) do
				local p = low[i]
				f.lines[#f.lines + 1] = ("%s  %d%% of an even share%s"):format(nm(p), math.floor((p.share or 0) / (p.expected or 1) * 100 + 0.5),
					(p.alive or 1) < 0.95 and (", dead " .. math.floor((1 - p.alive) * 100 + 0.5) .. "% of the fight") or "")
			end
			local p = low[1]
			if p and (p.alive or 1) < 0.9 then
				f.act = ("Most of %s's gap is time spent dead: fix that first."):format(p.name)
			elseif p then
				f.act = ("%s: check uptime on the boss, cooldowns lined up with damage windows, and target swaps."):format(p.name)
			end
		elseif k == "kick" then
			local top = st.topKick
			f.head = st.kicks > 0 and ("%d interrupts, %d%% from %s"):format(st.kicks, math.floor(top.kick / st.kicks * 100 + 0.5), nm(top)) or "No interrupts"
			local none = {}
			for _, p in ipairs(rep.players) do if p.ax and p.ax.kick and (p.kick or 0) == 0 then none[#none + 1] = nm(p) end end
			if #none > 0 then f.lines[1] = "None from " .. table.concat(none, ", ") end
			f.act = (st.kicks > 0 and top.kick / st.kicks > 0.5) and "Kicks lean on one player: set a rotation so casts don't get through while theirs is on cooldown."
				or "Give everyone with a kick a target before the pull."
		else
			f.head = ("%d dispels"):format(st.disps)
			local who = {}
			for _, p in ipairs(rep.players) do if p.ax and p.ax.disp then who[#who + 1] = ("%s %d"):format(nm(p), p.disp or 0) end end
			f.lines[1] = table.concat(who, ", ")
			f.act = "Healers plus anyone with a dispel should share them, so debuffs don't sit."
		end
		if f.pts >= 1 then out[#out + 1] = f end
	end
	table.sort(out, function(x, z) return x.pts > z.pts end)
	return out, loss, avg
end

function R.PlayerFocus(p, loss)
	local worst, wl
	for k, l in pairs(loss or {}) do if not wl or l > wl then worst, wl = k, l end end
	if not worst or wl < 4 then return paint(C.good, "Solid all round") end
	local c = AXC[worst]
	if worst == "avoid" then
		local e = p.spells and p.spells[1]
		return paint(c, "Avoid: ") .. (e and ("%s %.1f"):format(spellName(e.id), e.bars or 0) or ("%.1f bars"):format(p.bars or 0))
	elseif worst == "surv" then
		return paint(c, "Alive: ") .. ("died %s%s"):format(clock(p.firstDeath), p.cause and (" to " .. p.cause) or "")
	elseif worst == "perf" then
		return paint(c, "Output: ") .. (p.share and p.expected and ("%d%% of an even share"):format(math.floor(p.share / p.expected * 100 + 0.5)) or "low for gear")
	elseif worst == "kick" then
		return paint(c, "Kicks: ") .. ((p.kick or 0) == 0 and "none this fight" or (p.kick .. ", under an even share"))
	end
	return paint(c, "Dispels: ") .. ((p.disp or 0) == 0 and "none this fight" or (p.disp .. ", under an even share"))
end

function R.ClassMap()
	local m = {}
	for _, rep in ipairs(db().reports) do for _, p in ipairs(rep.players) do m[p.name] = m[p.name] or p.class end end
	for _, tr in pairs(db().trends) do for _, e in ipairs(tr.entries) do for n, c in pairs(e.cls or {}) do m[n] = m[n] or c end end end
	return m
end

---------------------------------------------------------------------------
-- Several fights at once: which mechanics the team has and hasn't learned
---------------------------------------------------------------------------
local AVOIDABLE_KINDS = { avoid = true, frontal = true, wave = true, spread = true, position = true, knock = true }
function R.MechHistory(tr, range)
	local E, sel = tr.entries, {}
	for i = #E, 1, -1 do
		if E[i].mech then
			table.insert(sel, 1, E[i])
			if #sel >= range then break end
		end
	end
	local n = #sel
	if n == 0 then return nil end
	local h = { n = n, sel = sel, list = {}, people = {}, killers = {}, deaths = 0, slots = 0 }
	local by, ppl = {}, {}
	local boss = bossName(tr.name)
	for i, e in ipairs(sel) do
		h.slots = h.slots + (e.size or 5)
		for name, class in pairs(e.cls or {}) do
			local p = ppl[name] or { name = name, class = class, pulls = 0, bars = 0, deaths = 0, mech = {}, causes = {} }
			p.pulls = p.pulls + 1
			ppl[name] = p
		end
		for id, m in pairs(e.mech) do
			local s = by[id]
			if not s then
				s = { id = id, total = 0, per = {}, hits = 0, pullsHit = 0, who = {}, kills = 0 }
				by[id] = s
			end
			s.total = s.total + m.b
			s.per[i] = m.b
			if m.d then s.deadly = true end
			s.pullsHit = s.pullsHit + 1
			for name, b in pairs(m.w) do
				s.hits = s.hits + 1
				local w = s.who[name] or { name = name, bars = 0, pulls = 0 }
				w.bars, w.pulls = w.bars + b, w.pulls + 1
				s.who[name] = w
				local p = ppl[name]
				if p then
					p.bars = p.bars + b
					p.mech[id] = (p.mech[id] or 0) + b
				end
			end
		end
		for _, d in ipairs(e.deaths or {}) do
			h.deaths = h.deaths + 1
			local p = ppl[d.n]
			if p then p.deaths = p.deaths + 1 end
			if d.c then
				h.killers[d.c] = (h.killers[d.c] or 0) + 1
				if p then p.causes[d.c] = (p.causes[d.c] or 0) + 1 end
			end
		end
	end
	local grand = 0
	for _, s in pairs(by) do grand = grand + s.total end
	local seen = {}
	for id, s in pairs(by) do
		local name = spellName(id)
		seen[name:lower()] = true
		s.name, s.avg = name, s.total / n
		s.kills = h.killers[name] or 0
		s.rate = s.hits / math.max(1, h.slots) -- share of player-pulls that got hit
		s.share = grand > 0 and s.total / grand or 0
		local who = {}
		for _, w in pairs(s.who) do who[#who + 1] = w end
		table.sort(who, function(a, b) return a.bars > b.bars end)
		s.whoList = who
		s.top = who[1] and s.total > 0 and who[1].bars / s.total or 0
		-- first half against second half
		if n >= 4 then
			local half, a, b = math.floor(n / 2), 0, 0
			for i = 1, n do
				if i <= half then a = a + (s.per[i] or 0) else b = b + (s.per[i] or 0) end
			end
			s.early, s.late = a / half, b / (n - half)
		end
		s.tip, s.kindLabel, s.kind = R.Tip(boss, id, s.deadly)
		-- verdict
		local last = s.per[n] or 0
		if s.avg < 0.12 and last < 0.15 and s.kills == 0 then
			s.verdict, s.vc = "Under control", C.good
		elseif s.early and s.early >= 0.2 and s.late < s.early * 0.6 and s.kills <= 1 then
			s.verdict, s.vc = "Improving", C.good
		elseif s.early and s.late >= 0.2 and s.late > s.early * 1.4 then
			s.verdict, s.vc = "Getting worse", C.bad
		elseif s.kills > 0 or s.share >= 0.25 then
			s.verdict, s.vc = "Main problem", C.bad
		elseif s.avg >= 0.3 then
			s.verdict, s.vc = "Needs work", C.warn
		else
			s.verdict, s.vc = "Minor", C.mute
		end
		-- is it one or two people, or everyone? (soaks are meant to be taken:
		-- what the meter calls avoidable there is a missed or doubled-up soak)
		local soak = s.kind == "soak" or s.kind == "stack"
		if soak and s.rate >= 0.3 then
			s.pattern = "A soak mechanic hitting much of the group: soaks are being missed or doubled up. Check who's assigned to each."
		elseif soak then
			s.pattern = "A soak mechanic: the avoidable part is usually a late or missed soak, or one taken twice."
		elseif #who >= 1 and s.top >= 0.55 and (s.total >= 0.3) then
			s.pattern = ("Mostly %s (%d%%): a personal habit, not a group problem."):format(who[1].name, math.floor(s.top * 100 + 0.5))
		elseif s.rate >= 0.45 then
			s.pattern = "Most of the group gets hit each pull: a positioning or callout problem."
		elseif #who >= 3 then
			s.pattern = "Spread across several players."
		end
		h.list[#h.list + 1] = s
	end
	table.sort(h.list, function(a, b) return a.total > b.total end)
	-- mechanics the guides list for this boss that never hit anyone here
	h.clean = {}
	local tb = ns.FightTips and ns.FightTips.Boss(tr.name)
	if tb then
		h.focus = tb.focus
		for _, e in pairs(tb.spells) do
			if AVOIDABLE_KINDS[e.kind] and not seen[e.name:lower()] then h.clean[#h.clean + 1] = e.name end
		end
		table.sort(h.clean)
	end
	for _, p in pairs(ppl) do
		p.perPull = p.bars / math.max(1, p.pulls)
		local wid, wb
		for id, b in pairs(p.mech) do if not wb or b > wb then wid, wb = id, b end end
		p.worst, p.worstBars = wid, wb
		local bc, bn
		for c, k in pairs(p.causes) do if not bn or k > bn then bc, bn = c, k end end
		p.cause, p.causeN = bc, bn
		h.people[#h.people + 1] = p
	end
	table.sort(h.people, function(a, b) return a.perPull + a.deaths / a.pulls * 0.8 > b.perPull + b.deaths / b.pulls * 0.8 end)
	return h
end

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------
function U.PlayerTip(p, loss)
	return function(tt)
		tt:AddDoubleLine(classText(p.name, p.class), scoreText(p.overall))
		local role = (p.role == "HEALER" and "Healer") or (p.role == "TANK" and "Tank") or "Damage"
		tt:AddLine(role .. (p.ilvl and (" · item level " .. p.ilvl) or ""), C.mute[1], C.mute[2], C.mute[3])
		tt:AddLine(" ")
		for _, a in ipairs(AXES) do
			local v = p.ax and p.ax[a[1]]
			local right = v and scoreText(v) or "|cff5f6672not graded|r"
			if loss and loss[a[1]] and loss[a[1]] >= 0.5 then right = ("|cff8a909a-%.0f pts|r   %s"):format(loss[a[1]], right) end
			tt:AddDoubleLine(paint(AXC[a[1]], a[2]), right)
		end
		tt:AddLine(" ")
		tt:AddDoubleLine("DPS / HPS", short(p.dps) .. " / " .. short(p.hps), 0.75, 0.75, 0.75, 1, 1, 1)
		if p.share and p.expected then
			tt:AddDoubleLine("Share, gear adjusted", ("%d%% (even %d%%)"):format(math.floor(p.share * 100 + 0.5), math.floor(p.expected * 100 + 0.5)), 0.75, 0.75, 0.75, 1, 1, 1)
		end
		tt:AddDoubleLine("Interrupts / dispels", ("%d / %d"):format(p.kick or 0, p.disp or 0), 0.75, 0.75, 0.75, 1, 1, 1)
		tt:AddDoubleLine("Damage taken", short(p.taken), 0.75, 0.75, 0.75, 1, 1, 1)
		tt:AddDoubleLine("Avoidable", ("%.1f health bars"):format(p.bars or 0), 0.75, 0.75, 0.75, 1, 1, 1)
		for _, e in ipairs(p.spells or {}) do
			tt:AddDoubleLine("   " .. U.SpellIcon(e.id) .. spellName(e.id) .. (e.deadly and " |cffff6655deadly|r" or ""), ("%.2f"):format(e.bars or 0), 0.95, 0.8, 0.5, 0.95, 0.8, 0.5)
		end
		if p.firstDeath then
			tt:AddLine(" ")
			if p.byDeaths then
				tt:AddLine(("%s in the key, the first at %s%s"):format(R.DeathNote(p), clock(p.firstDeath), p.cause and (" to " .. p.cause) or ""), 1, 0.45, 0.4, true)
			else
				tt:AddLine(("Died at %s%s, alive %d%% of the fight"):format(clock(p.firstDeath), p.cause and (" to " .. p.cause) or "", math.floor((p.alive or 1) * 100 + 0.5)), 1, 0.45, 0.4, true)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Charts used by the tabs (each draws its contents and returns a height;
-- the caller draws the card behind it)
---------------------------------------------------------------------------
function U.DamageChart(x, y, w, rep)
	local list, total = {}, 0
	for _, p in ipairs(rep.players) do list[#list + 1] = p total = total + (p.dps or 0) end
	table.sort(list, function(a, b) return (a.dps or 0) > (b.dps or 0) end)
	local top = list[1] and list[1].dps or 0
	local ty, nameW, valW = y + 36, 110, 90
	local barW = w - 28 - nameW - valW
	for i = 1, math.min(#list, 20) do
		local p = list[i]
		U.Text(x + 14, ty + 2, nm(p) .. (p.me and " |cffffd24d*|r" or ""), "s", nameW - 6, "LEFT", nil, true)
		U.Bar(x + 14 + nameW, ty, barW, 14, top > 0 and p.dps / top or 0, classColor(p.class), 0.85)
		U.Text(x + 14 + nameW + barW, ty + 2, ("%s |cff7f8794%d%%|r"):format(short(p.dps), total > 0 and math.floor(p.dps / total * 100 + 0.5) or 0), "s", valW, "RIGHT", nil, true)
		U.Hit(x + 8, ty - 3, w - 16, 20, function(tt)
			tt:AddLine(classText(p.name, p.class))
			tt:AddDoubleLine("DPS", short(p.dps), 0.75, 0.75, 0.75, 1, 1, 1)
			tt:AddDoubleLine("Damage", short(p.dps * (rep.combat or rep.dur)), 0.75, 0.75, 0.75, 1, 1, 1)
			if p.share and p.expected then
				tt:AddDoubleLine("Gear-adjusted share", ("%d%% of an even share"):format(math.floor(p.share / p.expected * 100 + 0.5)), 0.75, 0.75, 0.75, 1, 1, 1)
			end
			if (p.alive or 1) < 1 then tt:AddLine(("Dead for %d%% of the fight"):format(math.floor((1 - p.alive) * 100 + 0.5)), 1, 0.45, 0.4) end
		end)
		ty = ty + 20
	end
	return ty - y + 8
end

function U.MechChart(x, y, w, rep, mech)
	local ty = y + 36
	if #mech == 0 then
		U.Text(x + 14, ty, paint(C.good, "No avoidable damage taken."), "m")
		return 70
	end
	local top = mech[1].bars
	local nameW, valW = 160, 40
	local barW = w - 28 - nameW - valW
	for i = 1, math.min(#mech, 8) do
		local s = mech[i]
		U.Icon(x + 14, ty - 1, 16, U.SpellTex(s.id))
		U.Text(x + 34, ty + 2, spellName(s.id) .. (s.deadly and " |cffff6655!|r" or ""), "s", nameW - 24, "LEFT", nil, true)
		U.Rect(x + 14 + nameW, ty, barW, 14, C.edge, 0.5, "BORDER")
		local cx = x + 14 + nameW
		for _, wh in ipairs(s.who) do
			local sw = top > 0 and barW * wh.bars / top or 0
			if sw >= 1 then
				U.Rect(cx, ty, math.max(1, sw - 1), 14, classColor(wh.p.class), 0.85, "ARTWORK")
				local who, bars = wh.p, wh.bars
				U.Hit(cx, ty - 3, sw, 20, function(tt)
					tt:AddLine(U.SpellIcon(s.id) .. spellName(s.id))
					tt:AddDoubleLine(classText(who.name, who.class), ("%.2f health bars"):format(bars), 1, 1, 1, 1, 1, 1)
				end)
				cx = cx + sw
			end
		end
		U.Text(x + 14 + nameW + barW, ty + 2, ("%.1f"):format(s.bars), "s", valW, "RIGHT", nil, true)
		local sid, deadly = s.id, s.deadly
		U.Hit(x + 8, ty - 3, nameW, 20, function(tt)
			local tip, label = R.Tip(bossName(rep.name), sid, deadly)
			tt:AddLine(U.SpellIcon(sid) .. spellName(sid))
			if label then tt:AddLine(label, C.accent[1], C.accent[2], C.accent[3]) end
			tt:AddLine(tip, 1, 1, 1, true)
		end)
		ty = ty + 20
	end
	local fs = U.Text(x + 14, ty + 4, "Health bars taken (the hit / that player's max health), split by who took them. |cffff6655!|r deadly.", "t", w - 28, "LEFT", C.faint)
	return ty - y + 12 + fs:GetStringHeight()
end

function U.Timeline(y, rep, dead)
	local hh = 100
	U.Card(0, y, CW, hh, "Deaths over the fight", "hover a marker for the cause")
	local ax, aw, ay = 24, CW - 48, y + 70
	local dur = math.max(1, rep.dur)
	for _, p in ipairs(dead) do if (p.firstDeath or 0) > dur then dur = p.firstDeath end end
	U.Rect(ax, ay, aw, 2, C.edge, 1, "BORDER")
	local step = dur > 1200 and 300 or (dur > 480 and 120 or (dur > 150 and 60 or 30))
	for t = 0, dur, step do
		local tx = ax + aw * t / dur
		U.Rect(tx, ay - 3, 1, 8, C.faint, 1, "BORDER")
		U.Text(tx - 20, ay + 9, clock(t), "t", 40, "CENTER", C.faint, true)
	end
	for i, p in ipairs(dead) do
		local tx = ax + aw * math.min(p.firstDeath, dur) / dur
		local ly = ay - 18 - ((i - 1) % 3) * 13
		U.Rect(tx, ly + 11, 1, ay - ly - 11, C.bad, 0.55, "ARTWORK")
		U.Rect(tx - 3, ay - 3, 7, 7, C.bad, 1, "OVERLAY")
		U.Text(tx + 4, ly, nm(p), "t", nil, nil, nil, true)
		U.Hit(tx - 6, ly - 2, 80, ay - ly + 10, function(tt)
			tt:AddLine(classText(p.name, p.class))
			tt:AddLine(("Died at %s%s"):format(clock(p.firstDeath), p.cause and (" to " .. p.cause) or ""), 1, 0.45, 0.4)
			if p.byDeaths then
				if (p.deaths or 1) > 1 then tt:AddLine(R.DeathNote(p) .. " in the key, this was the first", 0.8, 0.8, 0.8) end
			elseif (p.alive or 1) >= 1 then tt:AddLine("After the wipe call: doesn't count against survival.", 0.6, 0.64, 0.7, true) end
		end)
	end
	return hh
end

-- bars of a count (interrupts, dispels) with an even-share marker
function U.CountChart(x, y, w, rep, field)
	local list, total, elig = {}, 0, 0
	for _, p in ipairs(rep.players) do
		local v = p[field] or 0
		total = total + v
		local graded = p.ax and p.ax[field] ~= nil
		if graded then elig = elig + 1 end
		if v > 0 or graded then list[#list + 1] = p end
	end
	local ty = y + 36
	if total == 0 then U.Text(x + 14, ty, "None this fight.", "s", w - 28, "LEFT", C.mute) return 66 end
	table.sort(list, function(a, b) return (a[field] or 0) > (b[field] or 0) end)
	local top = list[1][field] or 0
	local nameW, valW = 110, 34
	local bw = w - 28 - nameW - valW
	local y0 = ty
	for i = 1, math.min(#list, 20) do
		local p = list[i]
		U.Text(x + 14, ty + 2, nm(p), "s", nameW - 6, "LEFT", nil, true)
		U.Bar(x + 14 + nameW, ty, bw, 14, top > 0 and (p[field] or 0) / top or 0, classColor(p.class), 0.8)
		U.Text(x + 14 + nameW + bw, ty + 2, tostring(p[field] or 0), "s", valW, "RIGHT", nil, true)
		ty = ty + 20
	end
	local even = elig > 0 and total / elig or nil
	if even and top > 0 and even <= top then
		local mx = x + 14 + nameW + bw * even / top
		U.Rect(mx, y0 - 4, 1, ty - y0 + 2, C.text, 0.55, "OVERLAY")
		U.Text(mx - 50, ty + 1, "even share", "t", 100, "CENTER", C.faint, true)
		ty = ty + 14
	end
	return ty - y + 8
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
function U.Header(title, sub, score, label)
	win.title:SetText(title or "")
	win.sub:SetText(sub or "")
	if score then
		local h, gname = grade(score)
		win.big:SetText(("|cff%s%d|r"):format(h, math.floor(score + 0.5)))
		win.bigLabel:SetText(label or "TEAM SCORE")
		win.bigGrade:SetText(("|cff%s%s|r"):format(h, gname))
	else
		win.big:SetText("") win.bigLabel:SetText("") win.bigGrade:SetText("")
	end
end
function U.ReportHeader(rep, st)
	local result = rep.kind == "mplus" and (rep.onTime and paint(C.good, "Timed") or paint(C.warn, "Over time"))
		or (rep.kill and paint(C.good, "Kill") or paint(C.bad, "Wipe"))
	local parts = { result, clock(rep.dur), date("%a %b %d, %H:%M", rep.at) }
	if st.ilvl then parts[#parts + 1] = ("group item level %d"):format(math.floor(st.ilvl + 0.5)) end
	U.Header(rep.name .. (rep.level and (" +" .. rep.level) or ""), table.concat(parts, "   ·   "), rep.team, "TEAM SCORE")
end

function U.Overview(rep, st)
	local focus, loss, avg = R.Focus(rep)
	local mech = R.Mechanics(rep)
	local y = 0
	-- headline numbers
	local durSub
	if rep.kind == "mplus" then durSub = rep.onTime and "in time" or "over time"
	elseif not rep.kill then durSub = "wipe"
	elseif st.prevDur then durSub = delta(rep.dur - st.prevDur, true, clock) .. " vs your last " .. st.prevN
	else durSub = "first kill tracked" end
	local perP = st.bars / math.max(1, st.n)
	y = y + U.Tiles(y, {
		{ "Team score", scoreText(rep.team), select(2, grade(rep.team)) .. ", median player", rgb((grade(rep.team))) },
		{ "Duration", clock(rep.dur), durSub, C.accent },
		{ "Deaths", tostring(st.deaths), st.dead[1] and ("first at " .. clock(st.dead[1].firstDeath)) or "deathless", #st.dead == 0 and C.good or C.bad },
		{ "Avoidable", ("%.1f bars"):format(st.bars), ("%.1f per player"):format(perP), perP < 0.3 and C.good or (perP < 1 and C.warn or C.bad) },
		{ "Interrupts", tostring(st.kicks), st.topKick and st.kicks > 0 and ("most: %s %d"):format(st.topKick.name, st.topKick.kick) or (rep.raid and "assigned in raids" or "none"), AXC.kick },
		{ "Group ilvl", st.ilvl and tostring(math.floor(st.ilvl + 0.5)) or "?", st.ilo and ("%d to %d"):format(st.ilo, st.ihi) or "not inspected yet", C.mute },
	}) + 14
	-- where the score went
	if loss then
		U.Card(0, y, CW, 112, "Where the score went", ("average player %s of 100"):format(scoreText(avg)))
		local bx, by, bw, bh = 14, y + 36, CW - 28, 24
		local segs = { { key = "score", v = avg, c = C.good, label = "Score" } }
		local order = {}
		for _, a in ipairs(AXES) do if (loss[a[1]] or 0) > 0.05 then order[#order + 1] = { key = a[1], v = loss[a[1]], c = AXC[a[1]], label = a[2] } end end
		table.sort(order, function(a, b) return a.v > b.v end)
		for _, s in ipairs(order) do segs[#segs + 1] = s end
		local cx = bx
		for _, s in ipairs(segs) do
			local sw = bw * s.v / 100
			U.Rect(cx, by, math.max(1, sw - 1), bh, s.c, s.key == "score" and 0.5 or 0.85, "ARTWORK")
			if sw > 36 then
				U.Text(cx, by + 7, s.key == "score" and tostring(math.floor(s.v + 0.5)) or ("-%.0f"):format(s.v), "s", sw, "CENTER", s.key == "score" and C.text or C.ink, true)
			end
			local seg = s
			U.Hit(cx, by, math.max(1, sw), bh, function(tt)
				if seg.key == "score" then
					tt:AddLine(("Average player score: %d"):format(math.floor(seg.v + 0.5)))
				else
					tt:AddLine(paint(AXC[seg.key], seg.label))
					tt:AddLine(("Cost the average player %.1f of 100 points, weighted by role."):format(seg.v), 1, 1, 1, true)
				end
			end)
			cx = cx + sw
		end
		local items = {}
		for _, s in ipairs(segs) do
			items[#items + 1] = { s.c, s.key == "score" and ("Score %d"):format(math.floor(s.v + 0.5)) or ("%s -%.1f"):format(s.label, s.v) }
		end
		U.Legend(bx, by + bh + 12, items)
		U.Text(bx, by + bh + 32, "Each segment is what an area cost the average player. Fix the biggest coloured segment first.", "t", bw, "LEFT", C.faint)
		y = y + 112 + 18
	end
	-- focus next pull
	U.Text(0, y, "FOCUS NEXT PULL", "label", nil, nil, C.mute)
	U.Text(CW - 400, y, "ranked by points they cost the team", "t", 400, "RIGHT", C.faint, true)
	y = y + 18
	local n = math.min(3, #focus)
	local cards = {}
	if n == 0 then cards[1] = { clean = true } n = 1 else for i = 1, n do cards[i] = focus[i] end end
	local fw = (CW - (n - 1) * 10) / n
	local maxH = 0
	for i, f in ipairs(cards) do
		local fx = (i - 1) * (fw + 10)
		local ty = y + 14
		if f.clean then
			U.Text(fx + 16, ty, paint(C.good, "Clean fight"), "m")
			local t = U.Text(fx + 16, ty + 22, "Nothing cost the team more than a point. Push for a faster kill: Damage done shows who has the most room.", "s", fw - 32, "LEFT", C.mute)
			ty = ty + 22 + t:GetStringHeight()
		else
			local c = AXC[f.axis]
			U.Rect(fx + 16, ty, 20, 20, c, 0.95, "ARTWORK")
			U.Text(fx + 16, ty + 5, tostring(i), "s", 20, "CENTER", C.ink, true)
			U.Text(fx + 44, ty + 4, f.label:upper(), "m", nil, nil, c, true)
			U.Text(fx + fw - 96, ty + 5, ("-%.1f pts"):format(f.pts), "s", 80, "RIGHT", C.mute, true)
			ty = ty + 30
			local t = U.Text(fx + 16, ty, f.head, "m", fw - 32, "LEFT", C.text)
			ty = ty + t:GetStringHeight() + 6
			for _, l in ipairs(f.lines) do
				t = U.Text(fx + 16, ty, l, "s", fw - 32, "LEFT", C.mute)
				ty = ty + t:GetStringHeight() + 3
			end
			if f.act then
				ty = ty + 5
				t = U.Text(fx + 16, ty, paint(C.accent, "Do: ") .. f.act, "s", fw - 32, "LEFT", C.text)
				ty = ty + t:GetStringHeight()
			end
		end
		maxH = math.max(maxH, ty - y + 16)
	end
	for i, f in ipairs(cards) do
		local fx = (i - 1) * (fw + 10)
		U.Card(fx, y, fw, maxH)
		U.Rect(fx, y, 3, maxH, f.clean and C.good or AXC[f.axis], 1, "BORDER")
	end
	y = y + maxH + 18
	-- charts
	local half = (CW - 12) / 2
	local h1 = U.DamageChart(0, y, half, rep)
	local h2 = U.MechChart(half + 12, y, half, rep, mech)
	local hm = math.max(h1, h2)
	U.Card(0, y, half, hm, "Damage done", "DPS and share of the group")
	U.Card(half + 12, y, half, hm, "Avoidable damage by mechanic", "hover for tips")
	y = y + hm + 18
	if #st.dead > 0 then y = y + U.Timeline(y, rep, st.dead) + 18 end
	-- you
	local me = st.me
	if me then
		local hh = 96
		U.Card(0, y, CW, hh, "You", st.rank and ("#%d of %d in the group"):format(st.rank, st.n))
		U.Pill(14, y + 34, 56, 46, me.overall, "big")
		local cx = 86
		for _, a in ipairs(AXES) do
			U.Text(cx, y + 34, AXSHORT[a[1]], "t", 60, "CENTER", AXC[a[1]], true)
			U.Cell(cx + 4, y + 50, 52, 28, me.ax and me.ax[a[1]])
			cx = cx + 66
		end
		U.Text(cx + 12, y + 34, "YOUR FOCUS", "t", nil, nil, C.mute, true)
		U.Text(cx + 12, y + 52, R.PlayerFocus(me, U.loss[me]), "s", CW - cx - 200, "LEFT")
		local tr = db().trends[rep.key]
		if tr then
			local vals = {}
			for _, e in ipairs(tr.entries) do if e.t <= rep.at and e.you then vals[#vals + 1] = e.you end end
			local slice = {}
			for i = math.max(1, #vals - 14), #vals do slice[#slice + 1] = vals[i] end
			if #slice > 1 then
				U.Spark(CW - 170, y + 36, 150, 36, slice)
				U.Text(CW - 170, y + 76, "your score, last attempts here", "t", 150, "RIGHT", C.faint, true)
			end
		end
		U.Hit(0, y, CW, hh, U.PlayerTip(me, U.loss[me]), nil, false)
		y = y + hh + 18
	end
	local fs = U.Text(0, y, "From the game's damage meter, read after the fight. Missed kick chances, defensives and rotation aren't visible to addons in 12.x.", "t", CW, "LEFT", C.faint)
	return y + fs:GetStringHeight() + 6
end

function U.Players(rep)
	R.Losses(rep)
	local X = { score = 6, name = 60, ilvl = 216, out = 262, ax = 424, focus = 690 }
	local OUTW, AXW = 150, 52
	local y = 0
	U.Text(X.score, y, "SCORE", "label", 48, "CENTER", C.mute, true)
	U.Text(X.name, y, "PLAYER", "label", nil, nil, C.mute, true)
	U.Text(X.ilvl, y, "ILVL", "label", 38, "RIGHT", C.mute, true)
	U.Text(X.out, y, "DPS / HPS", "label", nil, nil, C.mute, true)
	for i, a in ipairs(AXES) do U.Text(X.ax + (i - 1) * AXW, y, AXSHORT[a[1]], "label", AXW - 6, "CENTER", AXC[a[1]], true) end
	U.Text(X.focus, y, "FOCUS", "label", nil, nil, C.mute, true)
	y = y + 18
	U.Rect(0, y, CW, 1, C.edge, 1, "BORDER")
	y = y + 6
	local maxD, maxH = 0, 0
	for _, p in ipairs(rep.players) do maxD, maxH = math.max(maxD, p.dps or 0), math.max(maxH, p.hps or 0) end
	local ROLE_NAME = { TANK = "TANKS", HEALER = "HEALERS", DAMAGER = "DAMAGE" }
	local lastRole
	local row = 0
	for _, p in ipairs(rep.players) do
		if p.role ~= lastRole then
			lastRole = p.role
			y = y + 6
			U.Text(6, y, ROLE_NAME[p.role] or "", "t", nil, nil, C.faint, true)
			y = y + 16
		end
		row = row + 1
		if row % 2 == 0 then U.Rect(0, y, CW, 28, { 1, 1, 1 }, 0.025, "BG2") end
		U.Pill(X.score, y + 4, 48, 20, p.overall)
		U.Text(X.name, y + 8, nm(p) .. (p.me and " |cffffd24d(you)|r" or ""), "s", 150, "LEFT", nil, true)
		U.Text(X.ilvl, y + 8, p.ilvl and tostring(p.ilvl) or "|cff5f6672?|r", "s", 38, "RIGHT", nil, true)
		local isH = p.role == "HEALER"
		local v, mx = isH and p.hps or p.dps, isH and maxH or maxD
		U.Bar(X.out, y + 6, OUTW, 16, mx > 0 and (v or 0) / mx or 0, classColor(p.class), 0.55)
		U.Text(X.out + 6, y + 8, short(v) .. (isH and " hps" or ""), "s", OUTW - 12, "LEFT", nil, true)
		for i, a in ipairs(AXES) do U.Cell(X.ax + (i - 1) * AXW, y + 4, AXW - 6, 20, p.ax and p.ax[a[1]]) end
		U.Text(X.focus, y + 8, R.PlayerFocus(p, U.loss[p]), "s", CW - X.focus, "LEFT", nil, true)
		U.Hit(0, y, CW, 28, U.PlayerTip(p, U.loss[p]), nil, true)
		y = y + 28
	end
	y = y + 18
	-- legend
	local defs = {
		{ "perf", "Damage share for your item level against an even share of the DPS. Healers in raids: healing share among healers. Tanks aren't graded." },
		{ "avoid", "Avoidable damage in health bars (the hit / your max health). Hits marked deadly count double." },
		{ "surv", rep.byDeaths and "Deaths in the key: 100 with none, 70 with one, 49 with two. You come back after dying in a key, so it counts deaths, not time dead."
			or "Share of the fight you were alive. On a wipe, deaths after the group had already lost don't count." },
		{ "kick", "Your share of the group's interrupts against an even share. Dungeons only." },
		{ "disp", "Your share of the group's dispels against an even share. Dungeons only." },
	}
	local ty = y + 36
	for _, d in ipairs(defs) do
		U.Text(14, ty, AXSHORT[d[1]], "s", 70, "LEFT", AXC[d[1]], true)
		local fs = U.Text(90, ty, d[2], "s", CW - 104, "LEFT", C.mute)
		ty = ty + math.max(16, fs:GetStringHeight() + 4)
	end
	ty = ty + 6
	U.Text(14, ty + 2, "Area scores", "s", 80, "LEFT", C.mute, true)
	for i = 0, 10 do U.Cell(100 + i * 30, ty, 28, 18, i * 10) end
	U.Text(440, ty + 2, "Overall:", "s", nil, nil, C.mute, true)
	local gx = 500
	for _, g in ipairs({ { 90, "Legendary" }, { 70, "Epic" }, { 50, "Rare" }, { 30, "Uncommon" }, { 0, "Poor" } }) do
		local fs = U.Text(gx, ty + 2, ("|cff%s%s %d+|r"):format(grade(g[1]), g[2], g[1]), "s", nil, nil, nil, true)
		gx = gx + fs:GetStringWidth() + 14
	end
	ty = ty + 30
	U.Card(0, y, CW, ty - y, "How to read this", "overall = the areas weighted by role")
	return ty + 6
end

function U.Mechanics(rep, st)
	local mech = R.Mechanics(rep)
	local boss = bossName(rep.name)
	local y = 0
	local ty = y + 36
	local top = mech[1] and mech[1].bars or 0
	if #mech == 0 then U.Text(14, ty, paint(C.good, "No avoidable damage taken."), "m") ty = ty + 24 end
	for i, s in ipairs(mech) do
		if i > 15 then break end
		local tip, label = R.Tip(boss, s.id, s.deadly)
		if i % 2 == 0 then U.Rect(6, ty - 4, CW - 12, 44, { 1, 1, 1 }, 0.025, "BG2") end
		U.Icon(14, ty, 20, U.SpellTex(s.id))
		U.Text(42, ty + 1, spellName(s.id), "m", 200, "LEFT", nil, true)
		local tx = 42
		if s.deadly then tx = tx + U.Tag(tx, ty + 19, "DEADLY", C.bad) + 4 end
		if label then U.Tag(tx, ty + 19, label:upper(), C.accent) end
		U.Bar(250, ty + 4, 180, 12, top > 0 and s.bars / top or 0, AXC.avoid, 0.85)
		U.Text(436, ty + 3, ("%.1f bars"):format(s.bars), "s", 64, "LEFT", nil, true)
		local who = {}
		for j = 1, math.min(4, #s.who) do who[#who + 1] = ("%s %.1f"):format(nm(s.who[j].p), s.who[j].bars) end
		U.Text(506, ty + 3, table.concat(who, ", "), "s", CW - 520, "LEFT", C.mute, true)
		U.Text(250, ty + 21, tip, "t", CW - 264, "LEFT", C.mute, true)
		U.Hit(6, ty - 4, CW - 12, 44, function(tt)
			tt:AddLine(U.SpellIcon(s.id) .. spellName(s.id))
			if label then tt:AddLine(label, C.accent[1], C.accent[2], C.accent[3]) end
			tt:AddLine(tip, 1, 1, 1, true)
			tt:AddLine(" ")
			for _, wh in ipairs(s.who) do tt:AddDoubleLine(classText(wh.p.name, wh.p.class), ("%.2f health bars"):format(wh.bars), 1, 1, 1, 1, 1, 1) end
		end)
		ty = ty + 44
	end
	local hh = ty - y + 6
	U.Card(0, y, CW, hh, "Avoidable damage by mechanic", "health bars taken this fight, who took them, and how to avoid it")
	y = y + hh + 18
	if #st.dead > 0 then
		ty = y + 36
		for _, p in ipairs(st.dead) do
			U.Text(14, ty + 2, clock(p.firstDeath), "s", 44, "LEFT", C.bad, true)
			U.Text(64, ty + 2, nm(p), "s", 140, "LEFT", nil, true)
			U.Text(210, ty + 2, p.cause or "|cff5f6672cause not shared|r", "s", 220, "LEFT", nil, true)
			U.Bar(440, ty + 2, 200, 12, p.byDeaths and R.deathScore(p.deaths) / 100 or (p.alive or 1), C.good, 0.6)
			U.Text(648, ty + 2, p.byDeaths and R.DeathNote(p) or (R.DeathNote(p) .. ((p.alive or 1) >= 1 and " |cff7f8794(after the wipe call)|r" or "")), "s", CW - 660, "LEFT", C.mute, true)
			ty = ty + 20
		end
		hh = ty - y + 8
		U.Card(0, y, CW, hh, "Deaths", "in order, with what killed them")
		y = y + hh + 18
	end
	local half = (CW - 12) / 2
	local h1 = U.CountChart(0, y, half, rep, "kick")
	local h2 = U.CountChart(half + 12, y, half, rep, "disp")
	local hm = math.max(h1, h2)
	U.Card(0, y, half, hm, "Interrupts", rep.raid and "assigned in raids: not graded" or "graded on share")
	U.Card(half + 12, y, half, hm, "Dispels", rep.raid and "not graded in raids" or "graded on share")
	return y + hm + 6
end

-- the "last N fights" block on a boss or key's trend page
function U.RangeView(y, tr)
	U.Text(0, y + 4, "LOOK AT THE LAST", "label", nil, nil, C.mute, true)
	local x = 128
	for _, r in ipairs({ 1, 3, 5, 10, 20, 40 }) do
		local label = r == 40 and "All" or tostring(r)
		local sel = view.range == r
		U.Text(x, y + 5, label, "s", 40, "CENTER", sel and C.ink or C.text, true)
		U.Rect(x, y, 40, 22, sel and C.accent or C.edge, sel and 0.95 or 0.6, "BORDER")
		U.Hit(x, y, 40, 22, nil, function() view.range = r R.Refresh() end, true)
		x = x + 44
	end
	U.Text(x + 6, y + 5, "fights", "s", nil, nil, C.mute, true)
	y = y + 34
	local h = R.MechHistory(tr, view.range)
	if not h then
		local fs = U.Text(0, y, "No mechanic history yet: it's recorded for each fight from this version on.", "s", CW, "LEFT", C.mute)
		return y + fs:GetStringHeight() + 18
	end
	local pullsWord = h.n == 1 and "fight" or "fights"
	-- insight cards: biggest problem, biggest killer, the trend
	local cards = {}
	local worst = h.list[1]
	if worst and worst.total >= 0.1 then
		cards[#cards + 1] = { c = worst.vc == C.good and C.warn or C.bad, title = "BIGGEST MECHANIC",
			head = ("%s%s: %.1f bars a fight"):format(U.SpellIcon(worst.id), worst.name, worst.avg),
			lines = { ("%d%% of all avoidable damage over %d %s. %s"):format(math.floor(worst.share * 100 + 0.5), h.n, pullsWord, worst.pattern or "") },
			act = worst.tip }
	end
	local kc, kn
	for c, k in pairs(h.killers) do if not kn or k > kn then kc, kn = c, k end end
	if kc then
		local tip = ns.FightTips and ns.FightTips.Spell(tr.name, kc)
		cards[#cards + 1] = { c = AXC.surv, title = "WHAT KILLS YOU",
			head = ("%s: %d death%s in %d %s"):format(kc, kn, kn == 1 and "" or "s", h.n, pullsWord),
			lines = { ("%d deaths in all, %.1f a fight."):format(h.deaths, h.deaths / h.n) },
			act = tip and tip.tip or "Plan a defensive or an external for it, and pre-heal the players it targets." }
	end
	local better, worse
	for _, s in ipairs(h.list) do
		if s.verdict == "Improving" and (not better or s.early - s.late > better.early - better.late) then better = s end
		if s.verdict == "Getting worse" and (not worse or s.late - s.early > worse.late - worse.early) then worse = s end
	end
	if worse then
		cards[#cards + 1] = { c = C.bad, title = "SLIPPING",
			head = ("%s: %.1f to %.1f bars a fight"):format(worse.name, worse.early, worse.late),
			lines = { "Worse in the second half of these fights: tiredness, or a strategy change that broke it." }, act = worse.tip }
	elseif better then
		cards[#cards + 1] = { c = C.good, title = "IMPROVING",
			head = ("%s: %.1f down to %.1f bars a fight"):format(better.name, better.early, better.late),
			lines = { "The team is learning this one. Keep the same callouts." } }
	elseif #h.clean > 0 then
		cards[#cards + 1] = { c = C.good, title = "HANDLED WELL",
			head = ("No avoidable hits recorded from %d mechanic%s"):format(#h.clean, #h.clean == 1 and "" or "s"),
			lines = { table.concat(h.clean, ", ", 1, math.min(6, #h.clean)) .. (#h.clean > 6 and ", ..." or "") } }
	end
	if h.focus and #cards < 3 then
		cards[#cards + 1] = { c = C.accent, title = "WHAT THIS FIGHT IS ABOUT", head = h.focus, lines = {} }
	end
	if #cards > 0 then
		local n = #cards
		local fw = (CW - (n - 1) * 10) / n
		local maxH = 0
		for i, cd in ipairs(cards) do
			local fx, ty = (i - 1) * (fw + 10), y + 12
			U.Text(fx + 16, ty, cd.title, "label", fw - 32, "LEFT", cd.c, true)
			ty = ty + 18
			local t = U.Text(fx + 16, ty, cd.head, "m", fw - 32, "LEFT", C.text)
			ty = ty + t:GetStringHeight() + 6
			for _, l in ipairs(cd.lines) do
				t = U.Text(fx + 16, ty, l, "s", fw - 32, "LEFT", C.mute)
				ty = ty + t:GetStringHeight() + 3
			end
			if cd.act then
				t = U.Text(fx + 16, ty + 4, paint(C.accent, "Tip: ") .. cd.act, "s", fw - 32, "LEFT", C.text)
				ty = ty + 4 + t:GetStringHeight()
			end
			maxH = math.max(maxH, ty - y + 14)
		end
		for i, cd in ipairs(cards) do
			local fx = (i - 1) * (fw + 10)
			U.Card(fx, y, fw, maxH)
			U.Rect(fx, y, 3, maxH, cd.c, 1, "BORDER")
		end
		y = y + maxH + 18
	end
	-- mechanic table
	local X = { icon = 14, name = 40, verdict = 236, avg = 340, spark = 420, rate = 560, kills = 626, who = 680 }
	local ty = y + 36
	U.Text(X.name, ty, "MECHANIC", "t", nil, nil, C.faint, true)
	U.Text(X.verdict, ty, "VERDICT", "t", nil, nil, C.faint, true)
	U.Text(X.avg, ty, "BARS / FIGHT", "t", 76, "RIGHT", C.faint, true)
	U.Text(X.spark, ty, "EACH FIGHT", "t", nil, nil, C.faint, true)
	U.Text(X.rate, ty, "HIT RATE", "t", 60, "RIGHT", C.faint, true)
	U.Text(X.kills, ty, "KILLS", "t", 44, "RIGHT", C.faint, true)
	U.Text(X.who, ty, "WHO TAKES IT", "t", nil, nil, C.faint, true)
	ty = ty + 18
	local topAvg = 0
	for _, s in ipairs(h.list) do topAvg = math.max(topAvg, s.avg) end
	if #h.list == 0 then U.Text(X.name, ty, paint(C.good, "No avoidable damage at all in these fights."), "s") ty = ty + 22 end
	for i, s in ipairs(h.list) do
		if i > 20 then break end
		if i % 2 == 0 then U.Rect(6, ty - 3, CW - 12, 26, { 1, 1, 1 }, 0.025, "BG2") end
		U.Icon(X.icon, ty, 18, U.SpellTex(s.id))
		U.Text(X.name, ty + 3, s.name .. (s.deadly and " |cffff6655!|r" or ""), "s", 190, "LEFT", nil, true)
		U.Tag(X.verdict, ty + 1, s.verdict:upper(), s.vc)
		U.Text(X.avg, ty + 3, ("%.2f"):format(s.avg), "s", 76, "RIGHT", nil, true)
		local per = {}
		for k = 1, h.n do per[k] = topAvg > 0 and math.min(100, (s.per[k] or 0) / math.max(topAvg, 0.01) * 50) or 0 end
		U.Spark(X.spark, ty + 1, 120, 18, per, function(v) return heat(100 - v) end)
		U.Text(X.rate, ty + 3, ("%d%%"):format(math.floor(s.rate * 100 + 0.5)), "s", 60, "RIGHT", s.rate >= 0.45 and C.bad or C.text, true)
		U.Text(X.kills, ty + 3, s.kills > 0 and paint(C.bad, tostring(s.kills)) or "|cff5f6672-|r", "s", 44, "RIGHT", nil, true)
		local who = {}
		for k = 1, math.min(3, #s.whoList) do
			local w = s.whoList[k]
			who[#who + 1] = ("%s %.1f"):format(classText(w.name, h.people and R.ClassOf(h, w.name)), w.bars / h.n)
		end
		U.Text(X.who, ty + 3, table.concat(who, ", "), "s", CW - X.who - 8, "LEFT", C.mute, true)
		U.Hit(6, ty - 3, CW - 12, 26, function(tt)
			tt:AddLine(U.SpellIcon(s.id) .. s.name)
			tt:AddLine(s.verdict .. (s.kindLabel and ("  ·  " .. s.kindLabel) or ""), s.vc[1], s.vc[2], s.vc[3])
			tt:AddLine(s.tip, 1, 1, 1, true)
			if s.pattern then tt:AddLine(s.pattern, 0.8, 0.8, 0.8, true) end
			tt:AddLine(" ")
			tt:AddDoubleLine("Health bars a fight", ("%.2f"):format(s.avg), 0.75, 0.75, 0.75, 1, 1, 1)
			if s.early then tt:AddDoubleLine("First half / second half", ("%.2f / %.2f"):format(s.early, s.late), 0.75, 0.75, 0.75, 1, 1, 1) end
			tt:AddDoubleLine("Hit in", ("%d of %d fights"):format(s.pullsHit, h.n), 0.75, 0.75, 0.75, 1, 1, 1)
			tt:AddDoubleLine("Players hit", ("%d%% of player-fights"):format(math.floor(s.rate * 100 + 0.5)), 0.75, 0.75, 0.75, 1, 1, 1)
			if s.kills > 0 then tt:AddDoubleLine("Deaths to it", tostring(s.kills), 0.75, 0.75, 0.75, 1, 0.45, 0.4) end
			tt:AddLine(" ")
			for k = 1, math.min(8, #s.whoList) do
				local w = s.whoList[k]
				tt:AddDoubleLine(classText(w.name, R.ClassOf(h, w.name)), ("%.2f a fight, hit in %d"):format(w.bars / h.n, w.pulls), 1, 1, 1, 0.8, 0.8, 0.8)
			end
		end)
		ty = ty + 26
	end
	local fs = U.Text(14, ty + 4, "Hit rate: the share of player-fights that took a hit (high = group-wide, low = a few people). Each fight: taller is worse. Verdicts compare the first and second half of the fights you picked.", "t", CW - 28, "LEFT", C.faint)
	ty = ty + 10 + fs:GetStringHeight()
	U.Card(0, y, CW, ty - y, ("Mechanics over the last %d %s"):format(h.n, pullsWord), "hover a row for the tip and everyone's numbers")
	y = ty + 18
	-- who needs to focus on what
	ty = y + 36
	local shown = 0
	for _, p in ipairs(h.people) do
		if shown >= 12 then break end
		if p.perPull >= 0.15 or p.deaths > 0 then
			shown = shown + 1
			if shown % 2 == 0 then U.Rect(6, ty - 3, CW - 12, 24, { 1, 1, 1 }, 0.025, "BG2") end
			U.Text(14, ty + 3, classText(p.name, p.class), "s", 140, "LEFT", nil, true)
			U.Text(160, ty + 3, ("%.2f bars a fight"):format(p.perPull), "s", 110, "LEFT", p.perPull >= 1 and C.bad or (p.perPull >= 0.4 and C.warn or C.text), true)
			U.Text(276, ty + 3, p.deaths > 0 and ("%d death%s in %d"):format(p.deaths, p.deaths == 1 and "" or "s", p.pulls) or "|cff5f6672no deaths|r", "s", 110, "LEFT", p.deaths > 0 and C.bad or C.text, true)
			local focus
			if p.worst and (p.worstBars or 0) / p.pulls >= 0.15 then
				local tip = R.Tip(bossName(tr.name), p.worst)
				focus = ("%s%s (%.1f a fight): %s"):format(U.SpellIcon(p.worst), spellName(p.worst), p.worstBars / p.pulls, tip)
			elseif p.cause then
				focus = ("Keeps dying to %s (%d of %d)."):format(p.cause, p.causeN, p.pulls)
			end
			U.Text(392, ty + 3, focus or "", "s", CW - 404, "LEFT", C.mute, true)
			local pp = p
			U.Hit(6, ty - 3, CW - 12, 24, function(tt)
				tt:AddLine(classText(pp.name, pp.class))
				tt:AddLine(("%d fights, %.2f health bars a fight, %d deaths"):format(pp.pulls, pp.perPull, pp.deaths), 0.8, 0.8, 0.8)
				local list = {}
				for id, b in pairs(pp.mech) do list[#list + 1] = { id = id, b = b } end
				table.sort(list, function(a, b) return a.b > b.b end)
				for k = 1, math.min(6, #list) do
					tt:AddDoubleLine(U.SpellIcon(list[k].id) .. spellName(list[k].id), ("%.2f a fight"):format(list[k].b / pp.pulls), 1, 1, 1, 0.95, 0.8, 0.5)
				end
				if pp.cause then tt:AddLine(("Died most to %s (%d)"):format(pp.cause, pp.causeN), 1, 0.45, 0.4) end
			end)
			ty = ty + 24
		end
	end
	if shown == 0 then U.Text(14, ty, paint(C.good, "Nobody stands out: everyone is keeping avoidable damage low."), "s") ty = ty + 22 end
	U.Card(0, y, CW, ty - y + 6, "Who needs to focus on what", ("over the same %d %s"):format(h.n, pullsWord))
	return ty + 6 + 18
end
function R.ClassOf(h, name)
	for _, p in ipairs(h.people) do if p.name == name then return p.class end end
end

function U.TrendDetail(key)
	local tr = db().trends[key]
	local E, n = tr.entries, #tr.entries
	local isKey = key:find("^key:") ~= nil
	local you5, youP = avgOf(E, "you", n - 4, n), avgOf(E, "you", n - 9, n - 5)
	local team5, teamP = avgOf(E, "team", n - 4, n), avgOf(E, "team", n - 9, n - 5)
	U.Header(tr.name, ("%d attempt%s tracked since %s"):format(n, n == 1 and "" or "s", date("%b %d", E[1].t)), you5, "YOU, LAST 5")
	local y = 0
	U.Text(0, y, paint(C.accent, "< All bosses and keys"), "s", nil, nil, nil, true)
	U.Hit(0, y - 3, 150, 18, nil, function() view.trend = nil R.Refresh() end, true)
	if not isKey then
		U.Text(CW - 260, y, paint(C.accent, "Wipe review: every pull >"), "s", 260, "RIGHT", nil, true)
		U.Hit(CW - 180, y - 3, 180, 18, nil, function() view.mode, view.boss, view.nightIdx = "night", key, nil R.Refresh() end, true)
	end
	y = y + 26
	local kills, best, bestT, bestDps, bestDpsT = 0, nil, nil, nil, nil
	for _, e in ipairs(E) do
		if e.kill ~= false then
			kills = kills + 1
			if e.dur and (not best or e.dur < best) then best, bestT = e.dur, e.t end
		end
		if e.dps and (not bestDps or e.dps > bestDps) then bestDps, bestDpsT = e.dps, e.t end
	end
	local function vs(now, was) if not (now and was) then return "no earlier 5 yet" end return delta(now - was) .. " vs the 5 before" end
	y = y + U.Tiles(y, {
		{ "Attempts", tostring(n), ("%d %s"):format(kills, isKey and "done" or "kills"), C.accent },
		{ isKey and "Best time" or "Fastest kill", best and clock(best) or "-", bestT and date("%b %d", bestT) or "no kill yet", C.good },
		{ "You, last 5", scoreText(you5), vs(you5, youP), C.you },
		{ "Team, last 5", scoreText(team5), vs(team5, teamP), C.team },
		{ "Your best DPS", bestDps and short(bestDps) or "-", bestDpsT and date("%b %d", bestDpsT) or "", AXC.perf },
	}) + 18
	y = U.RangeView(y, tr)
	-- score line chart
	local first = math.max(1, n - 29)
	local you, team, dots, cnt = {}, {}, {}, 0
	for i = first, n do
		cnt = cnt + 1
		you[cnt], team[cnt] = E[i].you, E[i].team
		dots[cnt] = E[i].kill == false and C.bad or nil
	end
	local ch = 220
	U.Card(0, y, CW, ch, "Score by attempt")
	U.Legend(CW - 220, y + 10, { { C.you, "You" }, { C.team, "Team" }, { C.bad, "Wipe" } })
	local gx, gy, gw, gh = 46, y + 40, CW - 76, 146
	U.LineChart(gx, gy, gw, gh, cnt, { { values = team, color = C.team, dots = dots }, { values = you, color = C.you } }, function(i)
		local e = E[first + i - 1]
		return function(tt)
			tt:AddLine(date("%a %b %d, %H:%M", e.t))
			tt:AddLine((e.kill == false and "|cffff6655Wipe|r" or "|cff5ce680Kill|r") .. "  " .. clock(e.dur) .. (e.level and ("  +" .. e.level) or ""))
			tt:AddDoubleLine("You", scoreText(e.you))
			tt:AddDoubleLine("Team", scoreText(e.team))
			if e.dps then tt:AddDoubleLine("Your DPS", short(e.dps), 1, 1, 1, 1, 1, 1) end
			if e.deaths then tt:AddDoubleLine("Deaths", tostring(#e.deaths), 1, 1, 1, 1, 1, 1) end
		end
	end)
	U.Text(gx, gy + gh + 8, date("%b %d", E[first].t), "t", 80, "LEFT", C.faint, true)
	U.Text(gx + gw - 80, gy + gh + 8, date("%b %d", E[n].t), "t", 80, "RIGHT", C.faint, true)
	y = y + ch + 18
	-- kill times and your areas
	local half, kh = (CW - 12) / 2, 200
	local ks = {}
	for i = n, 1, -1 do
		local e = E[i]
		if e.kill ~= false and e.dur then table.insert(ks, 1, e) if #ks >= 15 then break end end
	end
	if #ks == 0 then
		U.Text(14, y + 40, "No kills yet.", "s", nil, nil, C.mute)
	else
		local mx = 0
		for _, e in ipairs(ks) do mx = math.max(mx, e.dur) end
		local bx, by0, bw, bh = 20, y + 42, half - 40, 112
		local slot = bw / #ks
		for i, e in ipairs(ks) do
			local hgt = math.max(2, bh * e.dur / mx)
			local isBest = e.dur == best
			U.Rect(bx + (i - 1) * slot + 2, by0 + bh - hgt, math.max(2, slot - 4), hgt, isBest and C.good or C.team, isBest and 0.95 or 0.6, "ARTWORK")
			U.Hit(bx + (i - 1) * slot, by0, slot, bh, function(tt)
				tt:AddLine(date("%a %b %d", e.t))
				tt:AddLine(clock(e.dur) .. (e.level and ("  +" .. e.level) or "") .. (isBest and "  |cff5ce680best|r" or ""), 1, 1, 1)
			end, nil, true)
		end
		U.Rect(bx, by0 + bh, bw, 1, C.edge, 1, "BORDER")
		U.Text(bx, by0 + bh + 8, ("best %s   ·   longest %s"):format(clock(best or 0), clock(mx)), "t", bw, "LEFT", C.faint, true)
	end
	U.Card(0, y, half, kh, isKey and "Run time" or "Kill time", "last " .. #ks .. ", shorter is better")
	local ax0, ty = half + 12, y + 38
	for _, a in ipairs(AXES) do
		local k = a[1]
		local s1, n1, s0, n0 = 0, 0, 0, 0
		for i = 1, n do
			local v = E[i].ax and E[i].ax[k]
			if v then
				if i > n - 5 then s1, n1 = s1 + v, n1 + 1 elseif i > n - 10 then s0, n0 = s0 + v, n0 + 1 end
			end
		end
		U.Text(ax0 + 14, ty + 3, a[2], "s", 84, "LEFT", AXC[k], true)
		local bw = half - 14 - 96 - 90
		if n1 > 0 then
			local now = s1 / n1
			U.Bar(ax0 + 100, ty, bw, 9, now / 100, AXC[k], 0.9)
			local d = ""
			if n0 > 0 then
				local was = s0 / n0
				U.Bar(ax0 + 100, ty + 12, bw, 4, was / 100, C.mute, 0.6)
				d = "  " .. delta(now - was)
			end
			U.Text(ax0 + 106 + bw, ty + 2, scoreText(now) .. d, "s", 86, "LEFT", nil, true)
		else
			U.Text(ax0 + 100, ty + 2, "|cff5f6672not graded here|r", "s", bw, "LEFT", nil, true)
		end
		ty = ty + 28
	end
	U.Text(ax0 + 14, ty + 4, "Thick bar: your last 5 attempts. Thin bar: the 5 before.", "t", half - 28, "LEFT", C.faint, true)
	U.Card(ax0, y, half, kh, "Your areas, recent against before")
	y = y + kh + 18
	-- people
	local cls = R.ClassMap()
	local people = {}
	local me = UnitName and UnitName("player")
	for _, e in ipairs(E) do
		for name, v in pairs(e.players or {}) do
			if name ~= me then
				local p = people[name] or { name = name, vals = {} }
				p.vals[#p.vals + 1] = v
				people[name] = p
			end
		end
	end
	local plist = {}
	for _, p in pairs(people) do if #p.vals >= 3 then plist[#plist + 1] = p end end
	table.sort(plist, function(a, b) return #a.vals > #b.vals end)
	ty = y + 36
	if #plist == 0 then U.Text(14, ty, "Nobody yet: shows players with 3+ attempts here with you.", "s", nil, nil, C.mute) ty = ty + 20 end
	for i, p in ipairs(plist) do
		if i > 15 then break end
		local m = #p.vals
		local last5 = 0
		for j = math.max(1, m - 4), m do last5 = last5 + p.vals[j] end
		last5 = last5 / (m - math.max(1, m - 4) + 1)
		local prev, pn = 0, 0
		for j = math.max(1, m - 9), m - 5 do prev, pn = prev + p.vals[j], pn + 1 end
		if i % 2 == 0 then U.Rect(6, ty - 3, CW - 12, 26, { 1, 1, 1 }, 0.025, "BG2") end
		U.Text(14, ty + 4, classText(p.name, cls[p.name]), "s", 180, "LEFT", nil, true)
		U.Text(200, ty + 4, ("%d attempts"):format(m), "s", 90, "LEFT", C.mute, true)
		U.Pill(300, ty, 44, 20, last5)
		U.Text(352, ty + 4, pn > 0 and (delta(last5 - prev / pn) .. " vs before") or "", "s", 120, "LEFT", nil, true)
		local spark = {}
		for j = math.max(1, m - 19), m do spark[#spark + 1] = p.vals[j] end
		U.Spark(480, ty, 200, 20, spark)
		ty = ty + 26
	end
	U.Card(0, y, CW, ty - y + 6, "People you play with here", "last-5 average and every attempt")
	return ty + 12
end

function U.TrendList()
	U.Header("Trends", "Every boss and key you have a report for. Click one for its history and the mechanics view.")
	local trends = db().trends
	local keys = {}
	for k, tr in pairs(trends) do if #tr.entries > 0 then keys[#keys + 1] = k end end
	table.sort(keys, function(a, b) return trends[a].entries[#trends[a].entries].t > trends[b].entries[#trends[b].entries].t end)
	if #keys == 0 then
		U.Text(0, 0, "No reports yet: they're made at the end of each dungeon or raid boss.", "m", CW, "LEFT", C.mute)
		return 40
	end
	local y = 36
	local X = { name = 14, att = 300, you = 400, team = 456, trend = 512, spark = 600, last = CW - 110 }
	U.Text(X.name, y, "BOSS / KEY", "t", nil, nil, C.faint, true)
	U.Text(X.att, y, "ATTEMPTS", "t", nil, nil, C.faint, true)
	U.Text(X.you, y, "YOU", "t", 44, "CENTER", C.faint, true)
	U.Text(X.team, y, "TEAM", "t", 44, "CENTER", C.faint, true)
	U.Text(X.trend, y, "TREND", "t", 80, "CENTER", C.faint, true)
	U.Text(X.spark, y, "YOUR RECENT SCORES", "t", nil, nil, C.faint, true)
	U.Text(X.last, y, "LAST", "t", 96, "RIGHT", C.faint, true)
	y = y + 20
	for i, k in ipairs(keys) do
		local tr = trends[k]
		local E, n = tr.entries, #tr.entries
		local now, was = avgOf(E, "you", n - 2, n), avgOf(E, "you", n - 5, n - 3)
		local kills = 0
		for _, e in ipairs(E) do if e.kill ~= false then kills = kills + 1 end end
		if i % 2 == 0 then U.Rect(6, y - 4, CW - 12, 30, { 1, 1, 1 }, 0.025, "BG2") end
		U.Text(X.name, y + 4, tr.name, "s", 280, "LEFT", nil, true)
		U.Text(X.att, y + 4, ("%d  |cff7f8794(%d won)|r"):format(n, kills), "s", 96, "LEFT", nil, true)
		U.Pill(X.you, y, 44, 20, now)
		U.Pill(X.team, y, 44, 20, avgOf(E, "team", n - 2, n))
		U.Text(X.trend, y + 4, (now and was) and delta(now - was) or "|cff5f6672-|r", "s", 80, "CENTER", nil, true)
		local spark = {}
		for j = math.max(1, n - 19), n do spark[#spark + 1] = E[j].you or 0 end
		U.Spark(X.spark, y, 180, 20, spark)
		U.Text(X.last, y + 4, date("%b %d", E[n].t), "s", 96, "RIGHT", C.mute, true)
		local key = k
		U.Hit(6, y - 4, CW - 12, 30, function(tt)
			tt:AddLine(tr.name)
			tt:AddLine("You and Team: average of the last 3. Trend: last 3 against the 3 before.", 0.8, 0.8, 0.8, true)
			tt:AddLine("Click for its history and which mechanics the team has learned.", C.accent[1], C.accent[2], C.accent[3], true)
		end, function() view.trend = key R.Refresh() end, true)
		y = y + 30
	end
	U.Card(0, 0, CW, y + 6, "All bosses and keys")
	return y + 12
end

---------------------------------------------------------------------------
-- The frame
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Nights and wipe reviews
--   A "night" is every boss / key from one sitting: fights with less than
--   4 hours between them. The Night tab shows that sitting as a whole; a boss
--   in it opens its wipe review: what killed people first, who died first,
--   which mechanics hurt most, how far each pull got, and what to fix first.
--   The same review is open from Trends for every pull ever tracked.
---------------------------------------------------------------------------
R.NIGHT_GAP = 4 * 3600

function R.Nights()
	local all = {}
	for key, tr in pairs(db().trends) do
		for _, e in ipairs(tr.entries or {}) do
			if e.t then all[#all + 1] = { key = key, name = tr.name, e = e } end
		end
	end
	table.sort(all, function(a, b) return a.e.t < b.e.t end)
	local nights, cur, last = {}, nil, nil
	for _, x in ipairs(all) do
		if not cur or x.e.t - last > R.NIGHT_GAP then
			cur = { list = {} }
			nights[#nights + 1] = cur
		end
		cur.list[#cur.list + 1] = x
		last = x.e.t
	end
	for _, n in ipairs(nights) do
		local f = n.list[1].e
		n.from, n.to = f.t - (f.dur or 0), n.list[#n.list].e.t
	end
	-- newest first
	local out = {}
	for i = #nights, 1, -1 do out[#out + 1] = nights[i] end
	return out
end

function R.NightOf(t)
	for i, n in ipairs(R.Nights()) do
		if t and t >= n.from - 1 and t <= n.to + 1 then return i end
	end
	return 1
end

function R.NightBosses(night)
	local by, order = {}, {}
	for _, x in ipairs(night.list) do
		local b = by[x.key]
		if not b then
			b = { key = x.key, name = x.name, pulls = {}, kills = 0, wipes = 0 }
			by[x.key] = b
			order[#order + 1] = b
		end
		b.pulls[#b.pulls + 1] = x.e
		if x.e.kill == false then b.wipes = b.wipes + 1 else b.kills = b.kills + 1 end
	end
	return order
end

local function sortedDeaths(e)
	local ds = {}
	for _, d in ipairs(e.deaths or {}) do ds[#ds + 1] = d end
	table.sort(ds, function(a, b) return (a.t or 0) < (b.t or 0) end)
	return ds
end
R.sortedDeaths = sortedDeaths

-- Everything the wipe review needs from a list of pulls (oldest first).
-- A death "led" the wipe when it was one of the first three of a lost pull
-- and came before the last 10 seconds (the pile-up at the end is the wipe
-- itself, not its cause).
function R.WipeStats(pulls)
	local s = { n = #pulls, kills = 0, wipes = 0, deaths = 0, early = 0, longest = 0, causes = {}, people = {}, mech = {}, firstT = {}, durs = {} }
	for i, e in ipairs(pulls) do
		local lost = e.kill == false
		if lost then s.wipes = s.wipes + 1 else
			s.kills = s.kills + 1
			if e.dur and (not s.bestKill or e.dur < s.bestKill) then s.bestKill = e.dur end
			s.firstKill = s.firstKill or i
		end
		if e.dur then
			if e.dur > s.longest then s.longest = e.dur end
			if lost then s.durs[#s.durs + 1] = e.dur end
		end
		if e.pct and lost and (not s.bestPct or e.pct < s.bestPct) then s.bestPct = e.pct end
		local ds = sortedDeaths(e)
		if ds[1] then s.firstT[#s.firstT + 1] = ds[1].t end
		for j, d in ipairs(ds) do
			s.deaths = s.deaths + 1
			local ck = d.c or "Unknown"
			local c = s.causes[ck]
			if not c then c = { name = ck, id = d.ci, n = 0, lead = 0, first = 0, pulls = 0, seen = {}, led = {}, who = {}, tsum = 0 } s.causes[ck] = c end
			c.id = c.id or d.ci
			c.n = c.n + 1
			c.tsum = c.tsum + (d.t or 0)
			c.who[d.n] = (c.who[d.n] or 0) + 1
			if not c.seen[i] then c.seen[i] = true c.pulls = c.pulls + 1 end
			if j == 1 then c.first = c.first + 1 end
			-- lead: wipes this started (one per pull, however many it killed)
			if lost and j <= 3 and (not e.dur or (d.t or 0) < e.dur - 10) and not c.led[i] then c.led[i] = true c.lead = c.lead + 1 end
			local p = s.people[d.n]
			if not p then p = { name = d.n, class = e.cls and e.cls[d.n], deaths = 0, first = 0, tsum = 0, causes = {} } s.people[d.n] = p end
			p.class = p.class or (e.cls and e.cls[d.n])
			p.deaths = p.deaths + 1
			p.causes[ck] = (p.causes[ck] or 0) + 1
			if j == 1 then p.first = p.first + 1 p.tsum = p.tsum + (d.t or 0) end
			if (d.t or 0) < 60 then s.early = s.early + 1 end
		end
		for id, m in pairs(e.mech or {}) do
			local x = s.mech[id]
			if not x then x = { id = id, b = 0, d = m.d, per = {}, who = {} } s.mech[id] = x end
			x.b = x.b + (m.b or 0)
			x.per[i] = m.b or 0
			if m.d then x.d = true end
			for name, v in pairs(m.w or {}) do x.who[name] = (x.who[name] or 0) + v end
		end
	end
	local function list(t, by)
		local out = {}
		for _, v in pairs(t) do out[#out + 1] = v end
		table.sort(out, by)
		return out
	end
	s.causeList = list(s.causes, function(a, b)
		if a.lead ~= b.lead then return a.lead > b.lead end
		if a.n ~= b.n then return a.n > b.n end
		return a.name < b.name
	end)
	s.peopleList = list(s.people, function(a, b)
		if a.first ~= b.first then return a.first > b.first end
		if a.deaths ~= b.deaths then return a.deaths > b.deaths end
		return a.name < b.name
	end)
	s.mechList = list(s.mech, function(a, b) return a.b > b.b end)
	s.firstMed = median(s.firstT)
	return s
end

local function topKey(t)
	local best, bn
	for k, v in pairs(t) do if not bn or v > bn or (v == bn and k < best) then best, bn = k, v end end
	return best, bn
end
R.topKey = topKey

-- first half against second half of a list of numbers (nil if too short)
local function halves(vals)
	local n = #vals
	if n < 4 then return nil end
	local a, b, h = 0, 0, math.floor(n / 2)
	for i = 1, h do a = a + vals[i] end
	for i = n - h + 1, n do b = b + vals[i] end
	return a / h, b / h
end
R.halves = halves

-- Plain-language advice, most important first: { text, color }
function R.WipeAdvice(s, boss)
	local out = {}
	local function add(t, c) out[#out + 1] = { t, c or C.text } end
	if s.n == 0 then return out end
	if s.wipes == 0 then
		add(("No wipes here: %d kill%s. Push for a faster kill: the Damage done column in each report shows who has the most room."):format(s.kills, s.kills == 1 and "" or "s"), C.good)
	end
	-- 1. the thing that starts the wipes
	local top = s.causeList[1]
	if top and s.wipes > 0 and top.lead >= 2 then
		local tip = R.Tip(boss, top.id, false)
		add(("%s%s started %d of your %d wipes (%d deaths in all). Fix this first. %s"):format(
			U.SpellIcon(top.id), paint(C.bad, top.name), top.lead, s.wipes, top.n, tip or ""), C.text)
	elseif top and top.n >= 2 then
		add(("%s%s killed the most people: %d deaths over %d pull%s."):format(U.SpellIcon(top.id), paint(C.bad, top.name), top.n, top.pulls, top.pulls == 1 and "" or "s"))
	end
	-- 2. the same person dying first
	local p = s.peopleList[1]
	if p and p.first >= 2 and p.first >= s.n * 0.3 then
		local cause = topKey(p.causes)
		add(("%s died first on %d of %d pulls, about %s in, mostly to %s. A defensive or a healer's eye on them early would buy the group time."):format(
			classText(p.name, p.class), p.first, s.n, clock(p.tsum / p.first), cause or "?"))
	end
	-- 3. deaths in the opening minute
	if s.early >= 2 then
		add(("%d deaths in the first minute of a pull. Early deaths cost the most: go over the opener (positions, the first mechanic, defensives)."):format(s.early), C.warn)
	end
	-- 4. are the pulls getting further?
	local a, b = halves(s.durs)
	if a and b then
		if b > a * 1.12 then
			add(("Wipes are lasting longer: %s on average early on, %s lately. The group is learning the fight."):format(clock(a), clock(b)), C.good)
		elseif b < a * 0.9 then
			add(("Wipes are getting shorter: %s early on, %s lately. Fatigue or a new early problem: check the last few pulls' first deaths."):format(clock(a), clock(b)), C.bad)
		else
			local wall = median(s.durs)
			add(("Wipes keep ending around %s. That point is the wall: look at what kills people just before it in the pull list below."):format(clock(wall)), C.warn)
		end
	end
	-- 5. the mechanic that hurts most, and whether it's improving
	local m = s.mechList[1]
	if m and m.b > 0 then
		local vals = {}
		for i = 1, s.n do vals[#vals + 1] = m.per[i] or 0 end
		local ma, mb = halves(vals)
		local trend = ""
		if ma and mb then
			if mb < ma * 0.8 then trend = paint(C.good, " It's getting better.")
			elseif mb > ma * 1.2 then trend = paint(C.bad, " It's getting worse.") end
		end
		local who = topKey(m.who)
		add(("%s%s hits the group hardest: %.1f health bars a pull%s.%s"):format(U.SpellIcon(m.id), spellName(m.id) or ("spell " .. m.id),
			m.b / s.n, who and (", most of all " .. who) or "", trend))
	end
	if s.bestPct then add(("Best wipe: the boss at %d%% health."):format(math.floor(s.bestPct + 0.5)), C.mute) end
	return out
end

local function bullets(x, y, w, items)
	local ty = y
	for _, it in ipairs(items) do
		U.Rect(x, ty + 5, 4, 4, it[2] or C.accent, 1, "ARTWORK")
		local fs = U.Text(x + 12, ty, it[1], "s", w - 12, "LEFT", it[2] == C.mute and C.mute or C.text)
		ty = ty + math.max(14, fs:GetStringHeight()) + 8
	end
	return ty - y
end

local function navLinks(y, idx, count)
	if idx < count then
		U.Text(0, y, paint(C.accent, "< Earlier night"), "s", nil, nil, nil, true)
		U.Hit(0, y - 3, 110, 18, nil, function() view.nightIdx, view.boss = idx + 1, nil R.Refresh() end, true)
	end
	if idx > 1 then
		U.Text(CW - 120, y, paint(C.accent, "Later night >"), "s", 120, "RIGHT", nil, true)
		U.Hit(CW - 110, y - 3, 110, 18, nil, function() view.nightIdx, view.boss = idx - 1, nil R.Refresh() end, true)
	end
end

-- a row of pull blocks: width = pull length, red wipes, green kills
local function pullStrip(x, y, w, h, pulls, longest)
	local n = #pulls
	if n == 0 then return end
	local bw = math.max(3, math.min(16, w / n - 2))
	for i, e in ipairs(pulls) do
		local frac = longest > 0 and (e.dur or 0) / longest or 1
		local hh = math.max(3, frac * h)
		U.Rect(x + (i - 1) * (bw + 2), y + h - hh, bw, hh, e.kill == false and C.bad or C.good, 0.85, "ARTWORK")
	end
end

function U.Night(idx)
	local nights = R.Nights()
	if #nights == 0 then
		U.Header("Night", "")
		U.Text(0, 0, "Nothing yet: each boss pull (kill or wipe) and each key is added at the end of the fight.", "m", CW, "LEFT", C.mute)
		return 40
	end
	idx = math.max(1, math.min(idx or 1, #nights))
	view.nightIdx = idx
	local night = nights[idx]
	local bosses = R.NightBosses(night)
	local kills, fighting, deaths, mine = 0, 0, 0, {}
	for _, x in ipairs(night.list) do
		local e = x.e
		if e.kill ~= false then kills = kills + 1 end
		fighting = fighting + (e.dur or 0)
		deaths = deaths + #(e.deaths or {})
		if e.you then mine[#mine + 1] = e.you end
	end
	local pulls = #night.list
	local youAvg
	if #mine > 0 then local t = 0 for _, v in ipairs(mine) do t = t + v end youAvg = t / #mine end
	U.Header(date("Night of %A, %b %d", night.from), ("%s to %s   %d boss%s and keys, %d pull%s"):format(date("%H:%M", night.from), date("%H:%M", night.to),
		#bosses, #bosses == 1 and "" or "es", pulls, pulls == 1 and "" or "s"), youAvg, "YOU, THIS NIGHT")
	local y = 0
	navLinks(y, idx, #nights)
	y = y + 26
	local ea, la = halves(mine)
	y = y + U.Tiles(y, {
		{ "Pulls", tostring(pulls), ("%d won, %d wiped"):format(kills, pulls - kills), C.accent },
		{ "Time fighting", clock(fighting), "over " .. clock(night.to - night.from) .. " at it", C.team },
		{ "Deaths", tostring(deaths), ("%.1f a pull"):format(deaths / math.max(1, pulls)), C.bad },
		{ "You, start to end", la and scoreText(la) or scoreText(youAvg), (ea and la) and (delta(la - ea) .. " from the first half") or "too few pulls to compare", C.you },
	}) + 18

	-- each boss this night
	local X = { name = 14, pulls = 290, res = 360, best = 470, cause = 560, strip = CW - 190 }
	local top = y
	y = y + 36
	U.Text(X.name, y, "BOSS / KEY", "t", nil, nil, C.faint, true)
	U.Text(X.pulls, y, "PULLS", "t", nil, nil, C.faint, true)
	U.Text(X.res, y, "RESULT", "t", nil, nil, C.faint, true)
	U.Text(X.best, y, "BEST", "t", nil, nil, C.faint, true)
	U.Text(X.cause, y, "MOST DEATHS TO", "t", nil, nil, C.faint, true)
	U.Text(X.strip, y, "EACH PULL (HEIGHT = LENGTH)", "t", 180, "LEFT", C.faint, true)
	y = y + 20
	for i, b in ipairs(bosses) do
		local s = R.WipeStats(b.pulls)
		if i % 2 == 0 then U.Rect(6, y - 4, CW - 12, 30, { 1, 1, 1 }, 0.025, "BG2") end
		U.Text(X.name, y + 4, b.name, "s", 270, "LEFT", nil, true)
		U.Text(X.pulls, y + 4, tostring(#b.pulls), "s", 60, "LEFT", nil, true)
		U.Text(X.res, y + 4, s.kills > 0 and paint(C.good, ("Won on pull %d"):format(s.firstKill)) or paint(C.bad, "Not yet"), "s", 104, "LEFT", nil, true)
		U.Text(X.best, y + 4, s.bestKill and clock(s.bestKill) or ("|cff7f8794longest|r " .. clock(s.longest)), "s", 86, "LEFT", nil, true)
		local c = s.causeList[1]
		U.Text(X.cause, y + 4, c and (U.SpellIcon(c.id) .. c.name .. (" |cff7f8794(%d)|r"):format(c.n)) or "|cff5f6672-|r", "s", X.strip - X.cause - 10, "LEFT", nil, true)
		pullStrip(X.strip, y - 2, 176, 24, b.pulls, s.longest)
		local key = b.key
		U.Hit(6, y - 4, CW - 12, 30, function(tt)
			tt:AddLine(b.name)
			tt:AddLine(("%d pulls this night: %d won, %d wiped"):format(#b.pulls, b.kills, b.wipes), 0.8, 0.8, 0.8)
			if s.firstMed then tt:AddLine(("First death usually about %s in"):format(clock(s.firstMed)), 0.8, 0.8, 0.8) end
			tt:AddLine("Click for the wipe review: what killed you, who died first, what to fix.", C.accent[1], C.accent[2], C.accent[3], true)
		end, function() view.boss = key R.Refresh() end, true)
		y = y + 30
	end
	U.Card(0, top, CW, y - top + 6, "Bosses and keys this night", "click one for its wipe review")
	y = y + 18

	-- you, pull by pull
	if #mine >= 2 then
		local vals, dots, es = {}, {}, {}
		for _, x in ipairs(night.list) do
			if x.e.you then vals[#vals + 1] = x.e.you dots[#vals] = x.e.kill == false and C.bad or nil es[#vals] = x end
		end
		local ch = 200
		U.Card(0, y, CW, ch, "You, pull by pull")
		U.Legend(CW - 160, y + 10, { { C.you, "You" }, { C.bad, "Wipe" } })
		local gx, gy, gw, gh = 46, y + 40, CW - 76, 130
		U.LineChart(gx, gy, gw, gh, #vals, { { values = vals, color = C.you, dots = dots } }, function(i)
			local x = es[i]
			return function(tt)
				tt:AddLine(x.name)
				tt:AddLine(date("%H:%M", x.e.t) .. "  " .. (x.e.kill == false and "|cffff6655Wipe|r" or "|cff5ce680Kill|r") .. "  " .. clock(x.e.dur or 0))
				tt:AddDoubleLine("You", scoreText(x.e.you))
				tt:AddDoubleLine("Team", scoreText(x.e.team))
			end
		end)
		y = y + ch + 18
	end

	-- the team this night
	local people = {}
	for _, x in ipairs(night.list) do
		local e = x.e
		for name, sc in pairs(e.players or {}) do
			local p = people[name]
			if not p then p = { name = name, class = e.cls and e.cls[name], pulls = 0, sum = 0, cnt = 0, deaths = 0, first = 0, causes = {} } people[name] = p end
			p.pulls = p.pulls + 1
			if type(sc) == "number" then p.sum, p.cnt = p.sum + sc, p.cnt + 1 end
		end
		for j, d in ipairs(sortedDeaths(e)) do
			local p = people[d.n]
			if p then
				p.deaths = p.deaths + 1
				if j == 1 then p.first = p.first + 1 end
				if d.c then p.causes[d.c] = (p.causes[d.c] or 0) + 1 end
			end
		end
	end
	local list = {}
	for _, p in pairs(people) do list[#list + 1] = p end
	table.sort(list, function(a, b)
		if a.deaths ~= b.deaths then return a.deaths > b.deaths end
		return a.name < b.name
	end)
	if #list > 0 then
		local top2 = y
		y = y + 36
		local Y = { name = 14, pulls = 220, score = 300, deaths = 380, first = 460, cause = 560 }
		U.Text(Y.name, y, "PLAYER", "t", nil, nil, C.faint, true)
		U.Text(Y.pulls, y, "PULLS", "t", nil, nil, C.faint, true)
		U.Text(Y.score, y, "AVG", "t", 44, "CENTER", C.faint, true)
		U.Text(Y.deaths, y, "DEATHS", "t", nil, nil, C.faint, true)
		U.Text(Y.first, y, "DIED FIRST", "t", nil, nil, C.faint, true)
		U.Text(Y.cause, y, "MOSTLY TO", "t", nil, nil, C.faint, true)
		y = y + 20
		for i, p in ipairs(list) do
			if i % 2 == 0 then U.Rect(6, y - 3, CW - 12, 26, { 1, 1, 1 }, 0.025, "BG2") end
			U.Text(Y.name, y + 4, classText(p.name, p.class), "s", 200, "LEFT", nil, true)
			U.Text(Y.pulls, y + 4, tostring(p.pulls), "s", 60, "LEFT", nil, true)
			U.Pill(Y.score, y, 44, 20, p.cnt > 0 and p.sum / p.cnt or nil)
			U.Text(Y.deaths, y + 4, p.deaths > 0 and paint(p.deaths >= pulls * 0.5 and C.bad or C.text, tostring(p.deaths)) or "|cff5f66720|r", "s", 70, "LEFT", nil, true)
			U.Text(Y.first, y + 4, p.first > 0 and paint(C.warn, tostring(p.first)) or "|cff5f6672-|r", "s", 80, "LEFT", nil, true)
			U.Text(Y.cause, y + 4, topKey(p.causes) or "|cff5f6672-|r", "s", CW - Y.cause - 20, "LEFT", C.mute, true)
			y = y + 26
		end
		U.Card(0, top2, CW, y - top2 + 6, "The team this night", "most deaths first")
		y = y + 12
	end
	return y
end

function U.WipeReview(key, idx)
	local tr = db().trends[key]
	if not tr then view.boss = nil return U.Night(idx) end
	local pulls, label, night = {}, nil, nil
	if idx then
		night = R.Nights()[idx]
		for _, x in ipairs(night and night.list or {}) do if x.key == key then pulls[#pulls + 1] = x.e end end
		label = night and date("Night of %a %b %d", night.from) or "This night"
	else
		for _, e in ipairs(tr.entries) do pulls[#pulls + 1] = e end
		label = ("Every pull since %s"):format(pulls[1] and date("%b %d", pulls[1].t) or "-")
	end
	local s = R.WipeStats(pulls)
	local tsum, tn = 0, 0
	for _, e in ipairs(pulls) do if e.team then tsum, tn = tsum + e.team, tn + 1 end end
	U.Header(tr.name .. ": wipe review", ("%s   %d pull%s, %d won, %d wiped"):format(label, s.n, s.n == 1 and "" or "s", s.kills, s.wipes),
		tn > 0 and tsum / tn or nil, "TEAM, AVERAGE")
	local y = 0
	if idx then
		U.Text(0, y, paint(C.accent, "< The whole night"), "s", nil, nil, nil, true)
		U.Hit(0, y - 3, 130, 18, nil, function() view.boss = nil R.Refresh() end, true)
		U.Text(CW - 220, y, paint(C.accent, "Every pull, all nights >"), "s", 220, "RIGHT", nil, true)
		U.Hit(CW - 170, y - 3, 170, 18, nil, function() view.nightIdx = nil R.Refresh() end, true)
	else
		U.Text(0, y, paint(C.accent, "< Trends for this boss"), "s", nil, nil, nil, true)
		U.Hit(0, y - 3, 150, 18, nil, function() view.mode, view.trend, view.boss = "trends", key, nil R.Refresh() end, true)
	end
	y = y + 26
	y = y + U.Tiles(y, {
		{ "Pulls", tostring(s.n), ("%d won, %d wiped"):format(s.kills, s.wipes), C.accent },
		{ s.bestKill and "Fastest kill" or "Longest pull", clock(s.bestKill or s.longest), s.bestKill and ("first won on pull " .. s.firstKill) or "no kill yet", s.bestKill and C.good or C.warn },
		{ "First death", s.firstMed and clock(s.firstMed) or "-", s.firstMed and "into the pull, typically" or "nobody died", C.bad },
		{ "Deaths a pull", ("%.1f"):format(s.deaths / math.max(1, s.n)), ("%d in all"):format(s.deaths), C.team },
	}) + 18

	-- what to fix first
	local adv = R.WipeAdvice(s, tr.name)
	if #adv > 0 then
		local top = y
		y = y + 34
		y = y + bullets(16, y, CW - 32, adv)
		U.Card(0, top, CW, y - top + 6, "What to fix first")
		y = y + 18
	end

	-- every pull: length, deaths along it, who went first
	local top = y
	y = y + 36
	local barX, barW = 150, CW - 150 - 300
	local first = math.max(1, #pulls - 29)
	for i = first, #pulls do
		local e = pulls[i]
		local ds = sortedDeaths(e)
		local lost = e.kill == false
		if (i - first) % 2 == 1 then U.Rect(6, y - 3, CW - 12, 24, { 1, 1, 1 }, 0.025, "BG2") end
		U.Text(14, y + 3, ("#%d  |cff7f8794%s|r"):format(i, date(idx and "%H:%M" or "%b %d %H:%M", e.t)), "s", 130, "LEFT", nil, true)
		local w = s.longest > 0 and barW * (e.dur or 0) / s.longest or barW
		U.Rect(barX, y + 4, barW, 10, C.edge, 0.35, "BORDER")
		U.Rect(barX, y + 4, math.max(2, w), 10, lost and C.bad or C.good, 0.5, "ARTWORK")
		for _, d in ipairs(ds) do
			local dx = barX + (e.dur and e.dur > 0 and w * math.min(1, (d.t or 0) / e.dur) or 0)
			U.Rect(dx - 1, y + 1, 2, 16, C.text, 0.9, "OVERLAY")
		end
		local fd = ds[1]
		U.Text(barX + barW + 12, y + 3, (lost and "" or paint(C.good, "Kill  ")) .. clock(e.dur or 0) ..
			(fd and ("  |cff7f8794first:|r " .. classText(fd.n, e.cls and e.cls[fd.n]) .. " |cff7f8794" .. (fd.c or "?") .. "|r") or ""),
			"s", CW - barX - barW - 24, "LEFT", nil, true)
		U.Hit(6, y - 3, CW - 12, 24, function(tt)
			tt:AddLine(("Pull %d  %s"):format(i, date("%a %b %d, %H:%M", e.t)))
			tt:AddLine((lost and "|cffff6655Wipe|r" or "|cff5ce680Kill|r") .. "  " .. clock(e.dur or 0) .. (e.pct and ("  boss at %d%%"):format(math.floor(e.pct + 0.5)) or ""))
			if #ds == 0 then tt:AddLine("Nobody died.", 0.7, 0.7, 0.7) end
			for _, d in ipairs(ds) do
				tt:AddDoubleLine(clock(d.t or 0) .. "  " .. (d.n or "?"), d.c or "?", 1, 1, 1, 1, 0.55, 0.5)
			end
			if e.team then tt:AddDoubleLine("Team score", scoreText(e.team)) end
		end, nil, true)
		y = y + 24
	end
	U.Card(0, top, CW, y - top + 6, "Each pull", "white ticks are deaths; the bar is the pull's length")
	y = y + 18

	-- what killed people, and who went first (side by side)
	local half = (CW - 12) / 2
	local yl, yr = y + 36, y + 36
	for i, c in ipairs(s.causeList) do
		if i > 8 then break end
		U.Text(14, yl, U.SpellIcon(c.id) .. c.name, "s", half - 150, "LEFT", nil, true)
		U.Text(half - 140, yl, ("%d |cff7f8794deaths|r"):format(c.n), "s", 70, "RIGHT", nil, true)
		U.Text(half - 64, yl, c.lead > 0 and paint(C.bad, ("led %d"):format(c.lead)) or "", "s", 54, "RIGHT", nil, true)
		local cc = c
		U.Hit(6, yl - 4, half - 12, 22, function(tt)
			tt:AddLine(cc.name)
			tt:AddLine(("%d deaths over %d pulls; among the first deaths of %d wipe%s"):format(cc.n, cc.pulls, cc.lead, cc.lead == 1 and "" or "s"), 0.8, 0.8, 0.8, true)
			local names = {}
			for n, k in pairs(cc.who) do names[#names + 1] = { n, k } end
			table.sort(names, function(a, b) return a[2] > b[2] end)
			for j = 1, math.min(6, #names) do tt:AddDoubleLine(names[j][1], tostring(names[j][2]), 1, 1, 1, 1, 1, 1) end
			local tip = R.Tip(tr.name, cc.id, false)
			if tip then tt:AddLine(" ") tt:AddLine(tip, C.accent[1], C.accent[2], C.accent[3], true) end
		end, nil, true)
		yl = yl + 22
	end
	if #s.causeList == 0 then U.Text(14, yl, "Nobody died.", "s", half - 28, "LEFT", C.mute) yl = yl + 22 end
	for i, p in ipairs(s.peopleList) do
		if i > 8 then break end
		local x = half + 12
		U.Text(x + 14, yr, classText(p.name, p.class), "s", 150, "LEFT", nil, true)
		U.Text(x + 170, yr, p.first > 0 and paint(C.warn, ("first %dx"):format(p.first)) or "", "s", 70, "LEFT", nil, true)
		U.Text(x + 244, yr, ("%d |cff7f8794deaths|r"):format(p.deaths), "s", 70, "LEFT", nil, true)
		U.Text(x + 318, yr, topKey(p.causes) or "", "s", half - 330, "LEFT", C.mute, true)
		yr = yr + 22
	end
	if #s.peopleList == 0 then U.Text(half + 26, yr, "Nobody died.", "s", half - 28, "LEFT", C.mute) yr = yr + 22 end
	local hgt = math.max(yl, yr) - y + 6
	U.Card(0, y, half, hgt, "What killed people", "led = wipes it started")
	U.Card(half + 12, y, half, hgt, "Who died first")
	y = y + hgt + 18

	-- mechanics that hurt most
	if #s.mechList > 0 then
		local mt = y
		y = y + 36
		local maxb = s.mechList[1].b / math.max(1, s.n)
		for i, m in ipairs(s.mechList) do
			if i > 6 then break end
			local per = m.b / math.max(1, s.n)
			local vals = {}
			for j = 1, s.n do vals[#vals + 1] = m.per[j] or 0 end
			local a, b = halves(vals)
			U.Text(14, y + 2, U.SpellIcon(m.id) .. (spellName(m.id) or ("spell " .. m.id)) .. (m.d and paint(C.bad, "  deadly") or ""), "s", 300, "LEFT", nil, true)
			U.Bar(330, y + 4, 200, 10, maxb > 0 and per / maxb or 0, AXC.avoid)
			U.Text(540, y + 2, ("%.1f bars a pull"):format(per), "s", 110, "LEFT", C.mute, true)
			U.Text(650, y + 2, (a and b) and (b < a * 0.8 and paint(C.good, "improving") or (b > a * 1.2 and paint(C.bad, "worse lately") or "|cff7f8794steady|r")) or "", "s", 100, "LEFT", nil, true)
			local who = topKey(m.who)
			U.Text(752, y + 2, who and ("|cff7f8794most:|r " .. who) or "", "s", CW - 764, "LEFT", nil, true)
			y = y + 22
		end
		U.Card(0, mt, CW, y - mt + 6, "Mechanics that hurt most", "team health bars a pull; first half of the pulls against the second")
		y = y + 12
	end
	return y
end

local TABS = { { "overview", "Overview" }, { "players", "Players" }, { "mechanics", "Mechanics" }, { "trends", "Trends" }, { "night", "Night" } }
local function flat(text, w, fn)
	local b = CreateFrame("Button", nil, win)
	b:SetSize(w, 22)
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(1, 1, 1, 0.06)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.08)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("CENTER")
	b.text:SetText(text)
	b:SetScript("OnClick", fn)
	return b
end
function U.Tab(mode)
	view.mode = mode
	if mode == "night" then
		local rep = db().reports[view.index]
		view.nightIdx, view.boss = rep and R.NightOf(rep.at) or 1, nil
	end
	if mode == "trends" then
		local rep = db().reports[view.index]
		view.trend = rep and db().trends[rep.key] and rep.key or nil
	end
	R.Refresh()
end

local function createWindow()
	if win then return end
	win = CreateFrame("Frame", "VaruzForeverFightReport", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	win:SetSize(W, H)
	win:SetPoint("CENTER", 0, 30)
	win:SetFrameStrata("HIGH")
	win:SetClampedToScreen(true)
	win:EnableMouse(true)
	win:SetMovable(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	if win.SetBackdrop then
		win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		win:SetBackdropColor(C.bg[1], C.bg[2], C.bg[3], 0.97)
		win:SetBackdropBorderColor(C.edge[1], C.edge[2], C.edge[3], 1)
	end
	tinsert(UISpecialFrames, "VaruzForeverFightReport")
	local head = win:CreateTexture(nil, "BACKGROUND", nil, 1)
	head:SetPoint("TOPLEFT", 1, -1)
	head:SetPoint("TOPRIGHT", -1, -1)
	head:SetHeight(94)
	head:SetColorTexture(C.head[1], C.head[2], C.head[3], 1)
	local accent = win:CreateTexture(nil, "BORDER")
	accent:SetPoint("TOPLEFT", 1, -1)
	accent:SetPoint("TOPRIGHT", -1, -1)
	accent:SetHeight(2)
	accent:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.9)
	local sep = win:CreateTexture(nil, "BORDER")
	sep:SetPoint("TOPLEFT", 1, -94)
	sep:SetPoint("TOPRIGHT", -1, -94)
	sep:SetHeight(1)
	sep:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 1)
	win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	win.title:SetPoint("TOPLEFT", 18, -16)
	win.title:SetPoint("RIGHT", -230, 0)
	win.title:SetJustifyH("LEFT")
	win.title:SetTextColor(1, 1, 1)
	win.sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	win.sub:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -6)
	win.sub:SetPoint("RIGHT", -230, 0)
	win.sub:SetJustifyH("LEFT")
	win.sub:SetTextColor(C.mute[1], C.mute[2], C.mute[3])
	win.bigLabel = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	win.bigLabel:SetPoint("TOPRIGHT", -44, -12)
	win.bigLabel:SetTextColor(C.mute[1], C.mute[2], C.mute[3])
	win.big = win:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	win.big:SetPoint("TOPRIGHT", win.bigLabel, "BOTTOMRIGHT", 0, -4)
	win.bigGrade = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	win.bigGrade:SetPoint("RIGHT", win.big, "LEFT", -8, -2)
	local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)
	win.tabs = {}
	for i, t in ipairs(TABS) do
		local b = CreateFrame("Button", nil, win)
		b:SetSize(100, 28)
		b:SetPoint("TOPLEFT", 10 + (i - 1) * 104, -66)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		b.text:SetPoint("CENTER", 0, 1)
		b.text:SetText(t[2])
		b.line = b:CreateTexture(nil, "ARTWORK")
		b.line:SetPoint("BOTTOMLEFT", 8, 0)
		b.line:SetPoint("BOTTOMRIGHT", -8, 0)
		b.line:SetHeight(2)
		b.line:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.04)
		b.mode = t[1]
		b:SetScript("OnClick", function() U.Tab(t[1]) end)
		win.tabs[i] = b
	end
	win.next = flat(">", 26, function() if view.mode == "trends" or view.mode == "night" then view.mode = "overview" end view.index = math.max(1, view.index - 1) R.Refresh() end)
	win.next:SetPoint("TOPRIGHT", -14, -68)
	win.prev = flat("<", 26, function() if view.mode == "trends" or view.mode == "night" then view.mode = "overview" end view.index = math.min(#db().reports, view.index + 1) R.Refresh() end)
	win.prev:SetPoint("RIGHT", win.next, "LEFT", -4, 0)
	win.pos = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.pos:SetPoint("RIGHT", win.prev, "LEFT", -8, 0)
	win.scroll = CreateFrame("ScrollFrame", nil, win, "ScrollFrameTemplate")
	win.scroll:SetPoint("TOPLEFT", 14, -106)
	win.scroll:SetPoint("BOTTOMRIGHT", -32, 12)
	win.content = CreateFrame("Frame", nil, win.scroll)
	win.content:SetSize(CW, 1)
	win.scroll:SetScrollChild(win.content)
	win:Hide()
end

function R.Refresh()
	if not win or not win:IsShown() then return end
	local reports = db().reports
	view.index = math.max(1, math.min(view.index, math.max(1, #reports)))
	for _, b in ipairs(win.tabs) do
		local sel = b.mode == view.mode
		b.line:SetShown(sel)
		local c = sel and C.text or C.mute
		b.text:SetTextColor(c[1], c[2], c[3])
	end
	win.prev:SetEnabled(view.index < #reports)
	win.next:SetEnabled(view.index > 1)
	win.prev.text:SetTextColor(view.index < #reports and 1 or 0.4, view.index < #reports and 1 or 0.4, view.index < #reports and 1 or 0.4)
	win.next.text:SetTextColor(view.index > 1 and 1 or 0.4, view.index > 1 and 1 or 0.4, view.index > 1 and 1 or 0.4)
	win.pos:SetText(#reports > 0 and ((R.demo and "|cffffcc33DEMO DATA|r   " or "") .. ("report %d of %d"):format(view.index, #reports)) or "")
	U.Reset()
	local h
	local rep = reports[view.index]
	if view.mode == "trends" then
		if view.trend and db().trends[view.trend] then h = U.TrendDetail(view.trend) else h = U.TrendList() end
	elseif view.mode == "night" then
		if view.boss then h = U.WipeReview(view.boss, view.nightIdx) else h = U.Night(view.nightIdx) end
	elseif not rep then
		U.Header("Fight report", "")
		U.Text(0, 0, "No reports yet. One is made at the end of each dungeon or raid boss, and at the end of a Mythic+ key.", "m", CW, "LEFT", C.mute)
		h = 40
	else
		local st = R.Stats(rep)
		U.ReportHeader(rep, st)
		if view.mode == "players" then h = U.Players(rep)
		elseif view.mode == "mechanics" then h = U.Mechanics(rep, st)
		else h = U.Overview(rep, st) end
	end
	win.content:SetHeight(math.max(1, h or 1))
	win.scroll:SetVerticalScroll(0)
end

function R.Show(mode, keepDemo)
	if not keepDemo then R.demo = nil end
	createWindow()
	view.index, view.trend = 1, nil
	win:Show()
	if mode == "night" then view.mode, view.nightIdx, view.boss = "night", 1, nil R.Refresh()
	elseif mode == "trends" then view.mode = "trends" R.Refresh() else view.mode = "overview" R.Refresh() end
end

---------------------------------------------------------------------------
-- Demo: /varuz report demo fills a throwaway data set with made-up fights
-- (10 pulls of a raid boss, 3 of a dungeon boss). Nothing is saved.
---------------------------------------------------------------------------
local DEMO_SPELLS = {
	[1284434] = "Toxic Droplets", [1288232] = "Unstable Miasma", [1284251] = "Venom Coagulation",
	[9900001] = "Clinging Murk", [1242860] = "Echoing Maul", [1243011] = "Fury of the War God",
	[9900002] = "Thundering Swipe",
}
R.demoSpells = DEMO_SPELLS
function R.DemoData()
	local seed = 7
	local function rnd() seed = (seed * 1103515245 + 12345) % 2147483648 return seed / 2147483648 end
	local function jit(v, f) return v * (1 + (rnd() * 2 - 1) * (f or 0.15)) end
	local myName = plain(UnitName("player")) or "You"
	local myClass = select(2, UnitClass("player")) or "HUNTER"
	local HP = 9e6
	local function roster(list)
		local t = {}
		for i, r in ipairs(list) do
			t[i] = { name = r[1], class = r[2], role = r[3], ilvl = r[4], base = r[5], me = r[1] == myName }
		end
		return t
	end
	-- one fight: mech = { { id, team bars, { [name] = weight }, deadly }, ... }
	local function fight(group, dur, kill, mech, deaths, meta, scale, at, kicks)
		local players = {}
		for i, g in ipairs(group) do
			local p = {
				guid = "Demo-" .. i, name = g.name, class = g.class, role = g.role, ilvl = g.ilvl, me = g.me, demo = true, hp = HP,
				dmg = 0, heal = 0, absorb = 0, kick = 0, disp = 0, taken = 0, avoid = 0, deaths = 0, spells = {},
			}
			local alive = dur
			for _, d in ipairs(deaths) do if d[1] == g.name then alive = d[2] end end
			local up = alive / dur
			if g.role == "HEALER" then
				p.heal, p.dmg, p.disp = jit(g.base) * scale * dur * up, jit(1.5e5) * dur * up, math.floor(jit(6, 0.5) + 0.5)
			else
				p.dmg = jit(g.base) * scale * dur * up
				p.kick = kicks and math.floor(jit(kicks[g.name] or 0, 0.3) + 0.5) or 0
			end
			p.taken = jit(g.role == "TANK" and 4e7 or 8e6) * dur / 240
			for _, d in ipairs(deaths) do
				if d[1] == g.name then
					p.deaths, p.firstDeath, p.cause = 1, d[2], d[3]
					for sid, sn in pairs(DEMO_SPELLS) do if sn == d[3] then p.causeID = sid end end
				end
			end
			players[p.guid] = p
		end
		for _, m in ipairs(mech) do
			local wsum = 0
			for _, w in pairs(m[3]) do wsum = wsum + w end
			for _, p in pairs(players) do
				local w = m[3][p.name]
				if w and wsum > 0 then
					local amt = jit(m[2] * w / wsum * HP, 0.25)
					p.spells[m[1]] = { id = m[1], amount = amt, deadly = m[4] }
					p.avoid = p.avoid + amt
					p.taken = p.taken + amt
				end
			end
		end
		for _, p in pairs(players) do if p.avoid == 0 then p.spells = nil end end
		meta.at = at
		meta.kill = kill
		return R.Build({}, meta, { players = players, dur = dur })
	end

	-- Raid: Entombed Sentinels, 10 pulls, kill on the last two
	local raid = roster({
		{ "Ironhide", "WARRIOR", "TANK", 284, 6.0e5 }, { "Bramblepaw", "DRUID", "TANK", 281, 5.5e5 },
		{ "Lumina", "PRIEST", "HEALER", 283, 1.0e6 }, { "Tidewell", "SHAMAN", "HEALER", 279, 0.9e6 },
		{ myName, myClass, "DAMAGER", 282, 1.15e6 }, { "Frostbyte", "MAGE", "DAMAGER", 285, 1.25e6 },
		{ "Shadowmend", "WARLOCK", "DAMAGER", 280, 1.05e6 }, { "Quickshot", "HUNTER", "DAMAGER", 283, 1.15e6 },
		{ "Shivv", "ROGUE", "DAMAGER", 284, 0.78e6 }, { "Ashfall", "DEMONHUNTER", "DAMAGER", 278, 1.0e6 },
	})
	local now = time()
	local wipeAt = { 155, 190, 172, 228, 214, 262, 248, 296 }
	for i = 1, 10 do
		local t = (i - 1) / 9
		local kill = i >= 9
		local dur = kill and (i == 9 and 352 or 331) or wipeAt[i]
		local deaths = {}
		if i % 2 == 0 or i == 5 then deaths[#deaths + 1] = { "Frostbyte", math.floor(dur * 0.35), "Venom Coagulation" } end
		if i <= 3 then deaths[#deaths + 1] = { myName, math.floor(dur * 0.55), "Toxic Droplets" } end
		if i >= 5 and i <= 9 then deaths[#deaths + 1] = { "Ashfall", math.floor(dur * 0.62), "Unstable Miasma" } end
		if i >= 6 and i <= 8 then deaths[#deaths + 1] = { "Tidewell", math.floor(dur * 0.8), "Unstable Miasma" } end
		if not kill then
			deaths[#deaths + 1] = { "Shivv", math.floor(dur * 0.9), i <= 3 and "Toxic Droplets" or "Unstable Miasma" }
			deaths[#deaths + 1] = { "Quickshot", math.floor(dur * 0.95), "Venom Coagulation" }
		end
		fight(raid, dur, kill, {
			-- improving: the soaks get sorted out
			{ 1284434, 3.6 * (1 - t) ^ 2 + 0.15, { [myName] = 3 - 2 * t, Shivv = 2, Quickshot = 1.5, Shadowmend = 1, Lumina = 1, Ironhide = 0.5 } },
			-- getting worse: more players clipped as pulls go longer
			{ 1288232, 0.5 + 2.2 * t, { Ashfall = 2, Tidewell = 1.5, Shadowmend = 1, Quickshot = 1, Lumina = 1, Frostbyte = 1, [myName] = 0.7, Bramblepaw = 0.6 }, true },
			-- one player's habit
			{ 1284251, 1.6 - 0.3 * t, { Frostbyte = 6, Quickshot = 2, [myName] = 1, Shivv = 1 }, true },
			-- handled
			{ 9900001, 0.06, { Ironhide = 1, Lumina = 1 } },
		}, deaths, { key = "demo:raid", name = "Entombed Sentinels (Heroic)", diff = 15, kind = "boss", raid = true },
		0.92 + 0.1 * t, now - (10 - i) * 900 - 86400)
	end

	-- Dungeon: Nalorakk, 3 pulls (wipe, wipe, kill)
	local party = roster({
		{ "Ironhide", "WARRIOR", "TANK", 284, 7.0e5 }, { "Lumina", "PRIEST", "HEALER", 283, 6.0e5 },
		{ myName, myClass, "DAMAGER", 282, 1.1e6 }, { "Frostbyte", "MAGE", "DAMAGER", 285, 1.2e6 },
		{ "Shivv", "ROGUE", "DAMAGER", 284, 0.8e6 },
	})
	local kicks = { Ironhide = 6, [myName] = 4, Frostbyte = 1, Shivv = 7 }
	for i = 1, 3 do
		local kill = i == 3
		local dur = kill and 168 or (i == 1 and 96 or 131)
		local deaths = {}
		if not kill then
			deaths[#deaths + 1] = { "Frostbyte", math.floor(dur * 0.5), "Fury of the War God" }
			deaths[#deaths + 1] = { "Lumina", math.floor(dur * 0.85), "Echoing Maul" }
		end
		fight(party, dur, kill, {
			{ 1243011, kill and 0.8 or 2.6, { Frostbyte = 3, [myName] = 1, Shivv = 1, Lumina = 1 }, true },
			{ 1242860, kill and 0.3 or 1.1, { Lumina = 2, [myName] = 1, Ironhide = 1 } },
			{ 9900002, 0.4, { Ironhide = 1 } },
		}, deaths, { key = "demo:dungeon", name = "Nalorakk (Mythic)", diff = 23, kind = "boss", raid = false, level = 12 },
		1, now - (3 - i) * 600, kicks)
	end
end

function R.Command(arg)
	if arg == "demo" then
		R.demo = { reports = {}, trends = {} }
		local ok, err = pcall(R.DemoData)
		if not ok then R.demo = nil print(P .. "demo failed: " .. tostring(err)) return end
		R.Show("report", true)
		print(P .. "showing made-up demo fights (nothing is saved). Try the Trends tab, then a boss, and the Last 3/5/10 chips. Close the window or type /varuz report to go back to your own reports.")
	elseif arg == "trends" then R.Show("trends")
	elseif arg == "night" then R.Show("night") else R.Show("report") end
end

---------------------------------------------------------------------------
-- When to build
---------------------------------------------------------------------------
local boss, run -- the fight / key in progress
local waiting = {} -- reports to build once out of combat

local function instanceKind()
	local inInstance, kind = IsInInstance()
	return inInstance and kind or nil
end
local function inKey()
	return C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive and C_ChallengeMode.IsChallengeModeActive() and true or false
end

local buildWaiting
function buildWaiting()
	if InCombatLockdown() then return end
	local later = {}
	while #waiting > 0 do
		local job = table.remove(waiting, 1)
		local ids, shared, some = R.PickSessions(job)
		if not ids and meterReady() and (job.tries or 0) < 4 then
			-- not there yet: look again in a second
			job.tries = (job.tries or 0) + 1
			later[#later + 1] = job
		else
			if not ids and R.CurrentFits(job) then ids = { CURRENT } end
			ids = ids or some or {}
			job.meta.why = ("newest %d, was %d at the start, fight %d sec"):format(R.MaxSessionID(), job.from, job.len or 0)
			R.Finish(job, ids, shared)
		end
	end
	if #later > 0 then
		for _, job in ipairs(later) do waiting[#waiting + 1] = job end
		C_Timer.After(1, buildWaiting)
	end
end
function R.Finish(job, ids, shared)
	local rep = R.Build(ids, job.meta)
	if rep then
		if shared then print(P .. "fight report: you were already fighting when the boss started, so its numbers include that trash.") end
		if job.open and on() then R.Show("report")
		else print(P .. ("fight report for %s saved (/varuz report)."):format(rep.name)) end
	end
end
local function queueBuild(job)
	waiting[#waiting + 1] = job
	-- the meter closes its session as combat ends: give it a moment
	C_Timer.After(1.5, buildWaiting)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
	if event == "PLAYER_LOGIN" then
		for _, rep in ipairs(db().reports) do pcall(R.Rescore, rep) end
		for _, e in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED",
			"PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "INSPECT_READY",
			"DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_RESET" }) do
			pcall(ev.RegisterEvent, ev, e)
		end
		C_Timer.NewTicker(1.5, function() if on() then inspectTick() end end)
		return
	end
	if event == "DAMAGE_METER_COMBAT_SESSION_UPDATED" then
		-- (often in combat: just note which sessions the boss fight is in)
		local sid = boss and plain(a2)
		if sid then boss.touched[sid] = true end
		return
	end
	if event == "DAMAGE_METER_RESET" then
		-- its numbering may start over: everything from here on is new
		if boss then boss.from, boss.fromDur = 0, nil end
		if run then run.from = 0 end
		return
	end
	if not on() then return end
	if event == "INSPECT_READY" then onInspectReady(a1) return end
	if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
		if instanceKind() then R.QueueInspects() end
		return
	end
	if event == "PLAYER_REGEN_ENABLED" then
		if #waiting > 0 then C_Timer.After(1.5, buildWaiting) end
		if instanceKind() then R.QueueInspects() end
		return
	end
	if event == "CHALLENGE_MODE_START" then
		run = { from = R.MaxSessionID(), map = C_ChallengeMode.GetActiveChallengeMapID and C_ChallengeMode.GetActiveChallengeMapID() }
		return
	end
	if event == "ENCOUNTER_START" then
		local kind = instanceKind()
		if kind == "party" or kind == "raid" then
			local from = R.MaxSessionID()
			boss = { id = a1, name = a2, diff = a3, size = a4, from = from, fromDur = sessionDur(from), at = GetTime(), touched = {} }
		end
		return
	end
	if event == "ENCOUNTER_END" then
		local id, name, diff, size, success = a1, a2, a3, a4, a5
		if not (boss and boss.id == id) then return end
		local kind = instanceKind()
		local key = ("boss:%d:%d"):format(id, diff or 0)
		local diffName = GetDifficultyInfo and plain(safe(GetDifficultyInfo, diff))
		-- how far the boss got on a wipe: usually hidden right after combat in
		-- 12.x, then simply left out
		local bossPct
		if success ~= 1 and UnitExists("boss1") then
			local hp, mx = plain(safe(UnitHealth, "boss1")), plain(safe(UnitHealthMax, "boss1"))
			if type(hp) == "number" and type(mx) == "number" and mx > 0 and hp > 0 then bossPct = hp / mx * 100 end
		end
		queueBuild({
			from = boss.from, fromDur = boss.fromDur, touched = boss.touched, len = GetTime() - boss.at, open = not inKey(),
			meta = { key = key, name = name .. (diffName and (" (" .. diffName .. ")") or ""), diff = diff, kind = "boss",
				kill = success == 1, raid = kind == "raid", bossPct = bossPct },
		})
		boss = nil
		return
	end
	if event == "CHALLENGE_MODE_COMPLETED" then
		if not run then return end
		local info = C_ChallengeMode.GetChallengeCompletionInfo and safe(C_ChallengeMode.GetChallengeCompletionInfo)
		local mapID = (type(info) == "table" and plain(info.mapChallengeModeID)) or run.map
		local mapName = mapID and C_ChallengeMode.GetMapUIInfo and safe(C_ChallengeMode.GetMapUIInfo, mapID)
		local level = type(info) == "table" and plain(info.level) or nil
		local ms = type(info) == "table" and plain(info.time) or nil -- the key's timer, death penalties included
		queueBuild({
			from = run.from, open = true,
			meta = { key = ("key:%d"):format(mapID or 0), name = (plain(mapName) or "Mythic+") .. " (key)", kind = "mplus",
				kill = true, raid = false, level = level, time = type(ms) == "number" and ms / 1000 or nil,
				onTime = type(info) == "table" and plain(info.onTime) == true },
		})
		run = nil
	end
end)
