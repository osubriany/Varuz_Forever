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
local function db()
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
local MAX_REPORTS, MAX_TREND = 15, 40
local ILVL_STEP = 1.01 -- roughly 1% throughput per item level

local R = {} -- module functions (keeps the local count low)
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
local function spellName(id)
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
local function sessionsAfter(id)
	local out = {}
	for _, s in ipairs(sessionList()) do
		local sid = plain(s.sessionID)
		if sid and sid > id then out[#out + 1] = sid end
	end
	table.sort(out)
	return out
end
local function getSession(id, typ)
	local s = safe(C_DamageMeter.GetCombatSessionFromID, id, typ)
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
	return plain(best.spellName) or (id and spellName(id)) or nil
end

-- One record per player across the given sessions (a boss, or a whole key).
local function collect(ids)
	local roster = rosterMap()
	local players, dur = {}, 0
	local offsets = {}
	for _, id in ipairs(ids) do
		offsets[id] = dur
		local s = getSession(id, T.dmg)
		dur = dur + (s and plain(s.durationSeconds) or 0)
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
				local s = safe(C_DamageMeter.GetCombatSessionSourceFromID, id, T.avoid, guid)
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
		if p.recap then p.cause = deathCause(p.recap) end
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
local function score(players, dur, isRaid, kill)
	local list = {}
	local myIlvl, myRole = myInfo()
	for _, p in pairs(players) do
		local g = gear[p.guid]
		if p.me then p.ilvl, p.role = myIlvl, myRole end
		p.ilvl = p.ilvl or (g and g.ilvl)
		local role = p.unit and UnitGroupRolesAssigned(p.unit)
		if role and role ~= "NONE" then p.role = role end
		p.role = p.role or (g and g.role) or "DAMAGER"
		local hp = p.unit and plain(UnitHealthMax(p.unit))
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
		if p.firstDeath and p.firstDeath <= cutoff then alive = p.firstDeath / dur end
		p.alive = alive
		p.survScore = 100 * alive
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
		add(("|cffff6655%d death%s|r: %s%s"):format(#dead, #dead == 1 and "" or "s", table.concat(parts, ", "), #dead > 5 and ", ..." or ""))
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
		if p.alive < 0.9 then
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

function R.Build(ids, meta)
	local ok, why = meterReady()
	if not ok then print(P .. "fight report skipped: " .. why) return nil end
	if #ids == 0 then
		print(P .. "fight report: no damage meter data for that fight. Is the game's Damage Meter turned on (Options > Gameplay)?")
		return nil
	end
	local players, dur = collect(ids)
	if not next(players) then return nil end
	local list, team = score(players, dur, meta.raid, meta.kill)
	local trend = trendOf(meta.key, meta.name)
	local rep = {
		key = meta.key, name = meta.name, diff = meta.diff, kind = meta.kind, kill = meta.kill,
		raid = meta.raid, dur = dur, at = time(), level = meta.level, onTime = meta.onTime, players = {},
	}
	local teamScores, me = {}, nil
	for _, p in ipairs(list) do
		if p.overall then teamScores[#teamScores + 1] = p.overall end
		local spells = {}
		for _, e in pairs(p.spells or {}) do spells[#spells + 1] = { id = e.id, bars = e.bars, deadly = e.deadly } end
		table.sort(spells, function(a, b) return a.bars > b.bars end)
		for i = #spells, 6, -1 do spells[i] = nil end
		local row = {
			name = p.name, class = p.class, role = p.role, ilvl = p.ilvl, me = p.me,
			dps = p.dmg / dur, hps = (p.heal + p.absorb) / dur, taken = p.taken, kick = p.kick, disp = p.disp,
			deaths = p.deaths, firstDeath = p.firstDeath, cause = p.cause, alive = p.alive, bars = p.bars,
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
	local entry = { t = rep.at, kill = rep.kill, dur = dur, team = rep.team, level = rep.level, players = {} }
	if me then entry.you, entry.ax, entry.dps = me.overall, me.ax, me.dps end
	for _, p in ipairs(rep.players) do entry.players[p.name] = p.overall and math.floor(p.overall + 0.5) or nil end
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
-- Window
---------------------------------------------------------------------------
local W, H = 800, 560
local win, rows, view = nil, {}, { mode = "report", index = 1 }
local COLS = { -- x, width, justify
	score = { 6, 34, "CENTER" }, name = { 44, 140, "LEFT" }, role = { 186, 16, "CENTER" }, ilvl = { 204, 38, "RIGHT" },
	out = { 246, 66, "RIGHT" }, perf = { 318, 52, "RIGHT" }, avoid = { 374, 64, "RIGHT" }, surv = { 442, 64, "RIGHT" },
	kick = { 510, 44, "RIGHT" }, disp = { 558, 44, "RIGHT" }, notes = { 610, 170, "LEFT" },
}

local function rowFrame(i)
	local r = rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, win.content)
	r:SetHeight(18)
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAllPoints()
	r.bg:SetColorTexture(1, 1, 1, 0.04)
	r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.text:SetPoint("TOPLEFT", 6, -2)
	r.text:SetPoint("RIGHT", -6, 0)
	r.text:SetJustifyH("LEFT")
	r.text:SetWordWrap(true)
	r.cols = {}
	for k, c in pairs(COLS) do
		local fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetPoint("LEFT", c[1], 0)
		fs:SetWidth(c[2])
		fs:SetJustifyH(c[3])
		fs:SetWordWrap(false)
		r.cols[k] = fs
	end
	r.bars = {}
	r:SetScript("OnEnter", function(self) if self.tip then self.tip(self) end end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	r:SetScript("OnClick", function(self) if self.click then self.click(self) end end)
	rows[i] = r
	return r
end
local function resetRow(r)
	r.text:SetText("")
	r.text:Hide()
	for _, fs in pairs(r.cols) do fs:SetText("") fs:Hide() end
	for _, b in ipairs(r.bars) do b:Hide() end
	r.bg:Hide()
	r.tip, r.click = nil, nil
end

local function playerTip(p)
	return function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(classText(p.name, p.class) .. "  " .. scoreText(p.overall))
		if p.ilvl then GameTooltip:AddLine(("Item level %d"):format(p.ilvl), 0.8, 0.8, 0.8) end
		GameTooltip:AddLine(" ")
		for _, a in ipairs(AXES) do
			local v = p.ax and p.ax[a[1]]
			GameTooltip:AddDoubleLine(a[2], v and scoreText(v) or "|cff5f6672not graded|r", 0.8, 0.8, 0.8)
		end
		GameTooltip:AddLine(" ")
		if p.share and p.expected then
			GameTooltip:AddLine(("Damage share %d%% (even share %d%%), gear adjusted"):format(math.floor(p.share * 100 + 0.5), math.floor(p.expected * 100 + 0.5)), 0.75, 0.75, 0.75)
		end
		GameTooltip:AddLine(("Damage taken %s, avoidable %.1f health bars"):format(short(p.taken), p.bars or 0), 0.75, 0.75, 0.75)
		for _, e in ipairs(p.spells or {}) do
			GameTooltip:AddDoubleLine("   " .. spellName(e.id) .. (e.deadly and " |cffff6655(deadly)|r" or ""), ("%.2f bars"):format(e.bars or 0), 0.95, 0.8, 0.5, 0.95, 0.8, 0.5)
		end
		if p.firstDeath then
			GameTooltip:AddLine(("Died at %s%s (alive %d%% of the fight)"):format(clock(p.firstDeath), p.cause and (" to " .. p.cause) or "", math.floor((p.alive or 1) * 100 + 0.5)), 1, 0.4, 0.35, true)
		end
		GameTooltip:Show()
	end
end

-- a row of tiny bars: values 0..100, oldest first
local function sparkline(r, x, values)
	local n = #values
	for i, v in ipairs(values) do
		local b = r.bars[i]
		if not b then
			b = r:CreateTexture(nil, "ARTWORK")
			b:SetWidth(5)
			r.bars[i] = b
		end
		b:ClearAllPoints()
		b:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", x + (i - 1) * 6, 3)
		b:SetHeight(math.max(1, (v or 0) / 100 * 12))
		local hex = grade(v)
		b:SetColorTexture(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, 0.9)
		b:Show()
	end
	for i = n + 1, #r.bars do r.bars[i]:Hide() end
end

local function render(items)
	local y = 0
	for i, it in ipairs(items) do
		local r = rowFrame(i)
		resetRow(r)
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", win.content, "TOPLEFT", 0, -y)
		r:SetPoint("RIGHT", win.content, "RIGHT", 0, 0)
		local h = 18
		if it.head then
			r.text:Show()
			r.text:SetText("|cff66ccff" .. it.head .. "|r")
			h = 24
			r.text:SetPoint("TOPLEFT", 6, -8)
		elseif it.text then
			r.text:SetPoint("TOPLEFT", 6, -2)
			r.text:Show()
			r.text:SetText(it.text)
			h = math.max(16, math.ceil(r.text:GetStringHeight()) + 4)
		elseif it.cols then
			for k, v in pairs(it.cols) do r.cols[k]:SetText(v) r.cols[k]:Show() end
			if it.zebra then r.bg:Show() end
			if it.spark then sparkline(r, it.sparkX, it.spark) end
		end
		r.tip, r.click = it.tip, it.click
		r:SetHeight(h)
		r:Show()
		y = y + h
	end
	for i = #items + 1, #rows do rows[i]:Hide() end
	win.content:SetHeight(math.max(1, y))
	win.scroll:SetVerticalScroll(0)
end

local function reportItems(rep)
	local items = {}
	local function add(t) items[#items + 1] = t end
	local function txt(t) add({ text = t }) end
	local diff = rep.diff and GetDifficultyInfo and safe(GetDifficultyInfo, rep.diff)
	local result = rep.kind == "mplus"
		and (rep.onTime and "|cff5ce680timed|r" or "|cffff8a5cover time|r")
		or (rep.kill and "|cff5ce680kill|r" or "|cffff6655wipe|r")
	win.title:SetText(("%s%s  %s  %s"):format(rep.name, rep.level and (" +" .. rep.level) or "", plain(diff) and ("(" .. diff .. ")") or "", result))
	win.sub:SetText(("%s, %s.  Team score %s.  %s"):format(clock(rep.dur), date("%b %d %H:%M", rep.at), scoreText(rep.team),
		"Hover a player for the breakdown."))
	add({ cols = { score = "Score", name = "Player", role = "", ilvl = "ilvl", out = "DPS/HPS", perf = "Output",
		avoid = "Avoid", surv = "Alive", kick = "Kicks", disp = "Disp", notes = "Notes" } })
	for i, p in ipairs(rep.players) do
		local ax = p.ax or {}
		local out = p.role == "HEALER" and short(p.hps) or short(p.dps)
		local note = p.firstDeath and ("|cffff6655died " .. clock(p.firstDeath) .. "|r" .. (p.cause and (" " .. p.cause) or "")) or ""
		add({
			zebra = i % 2 == 0, tip = playerTip(p),
			cols = {
				score = scoreText(p.overall), name = classText(p.name, p.class) .. (p.me and " |cffffd24d(you)|r" or ""),
				role = ROLE_TAG[p.role] or "", ilvl = p.ilvl and tostring(p.ilvl) or "|cff5f6672?|r", out = out,
				perf = ax.perf and scoreText(ax.perf) or "|cff5f6672-|r",
				avoid = ("%s |cff9aa1ad%.1f|r"):format(scoreText(ax.avoid), p.bars or 0),
				surv = scoreText(ax.surv), kick = tostring(p.kick or 0), disp = tostring(p.disp or 0), notes = note,
			},
		})
	end
	if rep.you then add({ head = "YOU" }) txt(rep.you) end
	add({ head = "WHERE THE TEAM CAN DO BETTER" })
	for _, n in ipairs(rep.notes or {}) do txt(n) end
	add({ head = "WHO STRUGGLED WITH WHAT" })
	if #(rep.people or {}) == 0 then txt("|cff5ce680Nobody stood out for the wrong reasons.|r") end
	for _, n in ipairs(rep.people or {}) do txt(n) end
	txt("|cff5f6672From the game's damage meter. Kicks missed, defensives and rotation aren't visible to addons in 12.x. Scores read as Legendary 90+, Epic 70+, Rare 50+, Uncommon 30+.|r")
	return items
end

local function trendItems(selected)
	local items = {}
	local function add(t) items[#items + 1] = t end
	local trends = db().trends
	if selected and trends[selected] then
		local tr = trends[selected]
		win.title:SetText(tr.name .. "  |cff9aa1adtrend|r")
		win.sub:SetText(("%d attempts tracked. Click Trends to go back."):format(#tr.entries))
		local n = #tr.entries
		local recent, before = avgOf(tr.entries, "you", n - 4, n), avgOf(tr.entries, "you", n - 9, n - 5)
		local tRecent, tBefore = avgOf(tr.entries, "team", n - 4, n), avgOf(tr.entries, "team", n - 9, n - 5)
		add({ head = "YOU AND THE TEAM" })
		add({ text = ("You: last 5 %s, the 5 before %s.  Team: last 5 %s, the 5 before %s."):format(scoreText(recent), scoreText(before), scoreText(tRecent), scoreText(tBefore)) })
		-- per axis, yours
		local axT = {}
		for _, a in ipairs(AXES) do
			local s1, n1, s0, n0 = 0, 0, 0, 0
			for i = 1, n do
				local v = tr.entries[i].ax and tr.entries[i].ax[a[1]]
				if v then
					if i > n - 5 then s1, n1 = s1 + v, n1 + 1 elseif i > n - 10 then s0, n0 = s0 + v, n0 + 1 end
				end
			end
			if n1 > 0 then
				local now, was = s1 / n1, n0 > 0 and s0 / n0 or nil
				local arrow = ""
				if was then arrow = now >= was + 3 and " |cff5ce680up|r" or (now <= was - 3 and " |cffff6655down|r" or " |cff9aa1adflat|r") end
				axT[#axT + 1] = ("%s %s%s"):format(a[2], scoreText(now), arrow)
			end
		end
		if #axT > 0 then add({ text = "Your axes (last 5): " .. table.concat(axT, ",  ") }) end
		add({ head = "PEOPLE YOU PLAY WITH HERE (3+ attempts)" })
		local people = {}
		for _, e in ipairs(tr.entries) do
			for name, v in pairs(e.players or {}) do
				local p = people[name] or { name = name, vals = {} }
				p.vals[#p.vals + 1] = v
				people[name] = p
			end
		end
		local plist = {}
		for _, p in pairs(people) do if #p.vals >= 3 then plist[#plist + 1] = p end end
		table.sort(plist, function(a, b) return #a.vals > #b.vals end)
		if #plist == 0 then add({ text = "|cff5f6672Nobody yet.|r" }) end
		for i, p in ipairs(plist) do
			local m = #p.vals
			local s, c = 0, 0
			for j = math.max(1, m - 4), m do s, c = s + p.vals[j], c + 1 end
			local last = {}
			for j = math.max(1, m - 11), m do last[#last + 1] = p.vals[j] end
			add({ zebra = i % 2 == 0, spark = last, sparkX = 330,
				cols = { name = p.name, out = ("%d runs"):format(m), perf = scoreText(s / c), notes = "" } })
		end
		add({ head = "ATTEMPTS" })
		for i = n, math.max(1, n - 24), -1 do
			local e = tr.entries[i]
			add({ zebra = i % 2 == 0, cols = {
				name = date("%b %d %H:%M", e.t), role = "", ilvl = e.level and ("+" .. e.level) or "",
				out = e.dps and short(e.dps) or "", perf = scoreText(e.you), avoid = scoreText(e.team),
				surv = e.kill == false and "|cffff6655wipe|r" or "|cff5ce680kill|r", kick = clock(e.dur), notes = "",
			} })
		end
		add({ text = "|cff5f6672Columns: your DPS, your score, team score, result, duration.|r" })
		return items
	end
	win.title:SetText("Trends")
	win.sub:SetText("Every boss and key you've had a report for. Click one for its history.")
	local keys = {}
	for k, tr in pairs(trends) do if #tr.entries > 0 then keys[#keys + 1] = k end end
	table.sort(keys, function(a, b) return trends[a].entries[#trends[a].entries].t > trends[b].entries[#trends[b].entries].t end)
	add({ cols = { name = "Boss / key", out = "Attempts", perf = "You", avoid = "Team", surv = "Trend", notes = "" } })
	if #keys == 0 then add({ text = "No reports yet: they're made at the end of each dungeon or raid boss." }) end
	for i, k in ipairs(keys) do
		local tr = trends[k]
		local n = #tr.entries
		local now, was = avgOf(tr.entries, "you", n - 2, n), avgOf(tr.entries, "you", n - 5, n - 3)
		local arrow = "|cff9aa1ad-|r"
		if now and was then arrow = now >= was + 3 and "|cff5ce680up|r" or (now <= was - 3 and "|cffff6655down|r" or "|cff9aa1adflat|r") end
		local spark = {}
		for j = math.max(1, n - 11), n do spark[#spark + 1] = tr.entries[j].you or 0 end
		local kills = 0
		for _, e in ipairs(tr.entries) do if e.kill ~= false then kills = kills + 1 end end
		add({
			zebra = i % 2 == 0, spark = spark, sparkX = 610,
			cols = { name = tr.name, out = ("%d (%d won)"):format(n, kills), perf = scoreText(now), avoid = scoreText(avgOf(tr.entries, "team", n - 2, n)), surv = arrow, notes = "" },
			click = function() view.mode, view.trend = "trend", k R.Refresh() end,
			tip = function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:AddLine(tr.name)
				GameTooltip:AddLine("You and Team: average of the last 3. Trend: last 3 against the 3 before.", 0.8, 0.8, 0.8, true)
				GameTooltip:AddLine("Click for the full history.", 0.6, 0.8, 1)
				GameTooltip:Show()
			end,
		})
	end
	return items
end

local function button(text, w, fn)
	local b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
	b:SetSize(w, 20)
	b:SetText(text)
	b:SetScript("OnClick", fn)
	return b
end

local function createWindow()
	if win then return end
	win = CreateFrame("Frame", "VaruzForeverFightReport", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	win:SetSize(W, H)
	win:SetPoint("CENTER", 0, 40)
	win:SetFrameStrata("HIGH")
	win:SetClampedToScreen(true)
	win:EnableMouse(true)
	win:SetMovable(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	if win.SetBackdrop then
		win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		win:SetBackdropColor(0.05, 0.05, 0.07, 0.96)
		win:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.6)
	end
	tinsert(UISpecialFrames, "VaruzForeverFightReport")
	win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	win.title:SetPoint("TOPLEFT", 12, -10)
	win.title:SetPoint("RIGHT", -230, 0)
	win.title:SetJustifyH("LEFT")
	win.sub = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.sub:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -4)
	win.sub:SetPoint("RIGHT", -12, 0)
	win.sub:SetJustifyH("LEFT")
	local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)
	win.trendsBtn = button("Trends", 70, function()
		view.mode = view.mode == "report" and "trends" or "report"
		view.trend = nil
		R.Refresh()
	end)
	win.trendsBtn:SetPoint("TOPRIGHT", -30, -8)
	win.next = button(">", 24, function() view.mode = "report" view.index = math.max(1, view.index - 1) R.Refresh() end)
	win.next:SetPoint("RIGHT", win.trendsBtn, "LEFT", -6, 0)
	win.prev = button("<", 24, function() view.mode = "report" view.index = math.min(#db().reports, view.index + 1) R.Refresh() end)
	win.prev:SetPoint("RIGHT", win.next, "LEFT", -2, 0)
	win.scroll = CreateFrame("ScrollFrame", nil, win, "ScrollFrameTemplate")
	win.scroll:SetPoint("TOPLEFT", 8, -52)
	win.scroll:SetPoint("BOTTOMRIGHT", -28, 10)
	win.content = CreateFrame("Frame", nil, win.scroll)
	win.content:SetSize(W - 40, 1)
	win.scroll:SetScrollChild(win.content)
	win:Hide()
end

function R.Refresh()
	if not win or not win:IsShown() then return end
	local reports = db().reports
	win.prev:SetEnabled(view.mode == "report" and view.index < #reports)
	win.next:SetEnabled(view.mode == "report" and view.index > 1)
	win.trendsBtn:SetText(view.mode == "report" and "Trends" or "Report")
	if view.mode == "trends" or view.mode == "trend" then
		render(trendItems(view.mode == "trend" and view.trend or nil))
		return
	end
	local rep = reports[view.index]
	if not rep then
		win.title:SetText("Fight report")
		win.sub:SetText("")
		render({ { text = "No reports yet. One is made at the end of each dungeon or raid boss, and at the end of a Mythic+ key." } })
		return
	end
	render(reportItems(rep))
end

function R.Show(mode)
	createWindow()
	view.mode = mode or "report"
	view.index, view.trend = 1, nil
	win:Show()
	R.Refresh()
end

function R.Command(arg)
	if arg == "trends" then R.Show("trends") else R.Show("report") end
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

local function buildWaiting()
	if InCombatLockdown() then return end
	while #waiting > 0 do
		local job = table.remove(waiting, 1)
		local ids = sessionsAfter(job.from)
		local rep = R.Build(ids, job.meta)
		if rep then
			if job.open and on() then R.Show("report")
			else print(P .. ("fight report for %s saved (/varuz report)."):format(rep.name)) end
		end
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
		db()
		for _, e in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED",
			"PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "INSPECT_READY" }) do
			pcall(ev.RegisterEvent, ev, e)
		end
		C_Timer.NewTicker(1.5, function() if on() then inspectTick() end end)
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
			boss = { id = a1, name = a2, diff = a3, size = a4, from = R.MaxSessionID() }
		end
		return
	end
	if event == "ENCOUNTER_END" then
		local id, name, diff, size, success = a1, a2, a3, a4, a5
		if not (boss and boss.id == id) then return end
		local kind = instanceKind()
		local key = ("boss:%d:%d"):format(id, diff or 0)
		local diffName = GetDifficultyInfo and plain(safe(GetDifficultyInfo, diff))
		queueBuild({
			from = boss.from, open = not inKey(),
			meta = { key = key, name = name .. (diffName and (" (" .. diffName .. ")") or ""), diff = diff, kind = "boss",
				kill = success == 1, raid = kind == "raid" },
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
		queueBuild({
			from = run.from, open = true,
			meta = { key = ("key:%d"):format(mapID or 0), name = (plain(mapName) or "Mythic+") .. " (key)", kind = "mplus",
				kill = true, raid = false, level = level, onTime = type(info) == "table" and plain(info.onTime) == true },
		})
		run = nil
	end
end)
