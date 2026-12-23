-- Varuz Forever level planner, part 2a: the quests you could do, as stops.
-- Sources, best first:
--   * your quest log (the game's own markers)
--   * quest starts the game shows on the map (questlines)
--   * AllTheThings' database, when it's on: givers, prerequisites, factions.
--     Its updates bring new quests; nothing is listed here.
-- Where an objective or a turn-in is gets remembered as you play, so a second
-- character starts with better numbers.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("LevelPlanner Quests")
local safe, isSecret = ns.safe, ns.isSecret
local LV, T = ns.LV, ns.LV.Track
local function num(v) if type(v) == "number" and not isSecret(v) then return v end end
local function str(v) if type(v) == "string" and not isSecret(v) and v ~= "" then return v end end

local QS = {}
LV.Quests = QS
local NPC_SEC = 7       -- talking to someone
local ZONE_MAP = 3      -- Enum.UIMapType.Zone

---------------------------------------------------------------------------
-- Work spread over frames: call LV.Breathe() inside a long loop
---------------------------------------------------------------------------
local BUDGET = 4 -- ms a frame
local jobs, sliceEnd = {}, 0
local runner = CreateFrame("Frame")
runner:Hide()
runner:SetScript("OnUpdate", function(self)
	local j = jobs[1]
	if not j then self:Hide() return end
	sliceEnd = debugprofilestop() + BUDGET
	local fine, err = coroutine.resume(j.co)
	if coroutine.status(j.co) == "dead" then
		table.remove(jobs, 1)
		if not fine then
			if j.failed then j.failed() end
			geterrorhandler()(err)
		end
	end
end)
function LV.Breathe()
	if coroutine.running() and debugprofilestop() > sliceEnd then coroutine.yield() end
end
function LV.Job(fn, failed)
	jobs[#jobs + 1] = { co = coroutine.create(fn), failed = failed }
	runner:Show()
end

---------------------------------------------------------------------------
-- Places: { map, x, y (percent), wx, wy (yards), inst }
---------------------------------------------------------------------------
function LV.Point(map, x, y)
	if not (map and x and y) then return nil end
	local inst, pos = safe(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x / 100, y / 100))
	if not num(inst) or not pos then return nil end
	local wy, wx = pos:GetXY()
	if not (num(wx) and num(wy)) then return nil end
	return { map = map, x = x, y = y, wx = wx, wy = wy, inst = inst }
end
function LV.PlayerPoint()
	local map = num(safe(C_Map.GetBestMapForUnit, "player"))
	local pos = map and safe(C_Map.GetPlayerMapPosition, map, "player")
	if pos then
		local x, y = pos:GetXY()
		if num(x) and num(y) then
			local p = LV.Point(map, x * 100, y * 100)
			if p then return p end
		end
	end
	local wx, wy, inst = LV.Here()
	return wx and { map = map, wx = wx, wy = wy, inst = inst } or nil
end
function LV.Yards(a, b)
	if not (a and b) or a.inst ~= b.inst then return nil end
	return math.sqrt((a.wx - b.wx) ^ 2 + (a.wy - b.wy) ^ 2)
end

local function store(k) local d = LV.db() d[k] = d[k] or {} return d[k] end
local function remember(k, q, p)
	if p and p.x then store(k)[q] = { p.map, math.floor(p.x * 10 + 0.5) / 10, math.floor(p.y * 10 + 0.5) / 10 } end
end
local function recall(k, q)
	local e = store(k)[q]
	return e and LV.Point(e[1], e[2], e[3])
end

function QS.Name(q)
	local n = str(safe(C_QuestLog.GetTitleForQuestID, q))
	if not n then T.Ask(q) end
	return n or ("Quest " .. q)
end

---------------------------------------------------------------------------
-- AllTheThings
---------------------------------------------------------------------------
local function att()
	local a = rawget(_G, "AllTheThings")
	if type(a) == "table" and type(a.SearchForField) == "function" then return a end
end
function QS.HasATT() return att() ~= nil end
local function field(g, k)
	local fine, v = pcall(function() return g[k] end)
	if fine then return v end
end
local function search(a, k, id)
	local fine, r = pcall(a.SearchForField, k, id)
	return fine and type(r) == "table" and r or {}
end

-- a group's spot inside this zone
local function spotIn(g, zone)
	local c = field(g, "coords")
	if type(c) ~= "table" then return nil end
	local own = c[zone]
	if type(own) == "table" and type(own[1]) == "table" then return zone, own[1][1], own[1][2] end
	for map, list in pairs(c) do
		if type(map) == "number" and type(list) == "table" then
			local p = list[1]
			if type(p) == "table" and LV.ZoneOf(map) == zone then return map, p[1], p[2] end
			if type(p) == "number" and num(list[3]) and LV.ZoneOf(list[3]) == zone then return list[3], p, list[2] end
		end
	end
end
local function giverSpot(a, g, zone)
	local map, x, y = spotIn(g, zone)
	if map then return map, x, y end
	local qgs = field(g, "qgs")
	if type(qgs) == "table" then
		for _, npc in ipairs(qgs) do
			if type(npc) == "table" then map, x, y = spotIn(npc, zone)
			else
				for _, r in ipairs(search(a, "npcID", npc)) do
					map, x, y = spotIn(r, zone)
					if map then break end
				end
			end
			if map then return map, x, y end
		end
	end
end

-- A branch that isn't for this character, or isn't open-world questing
local function branchClosed(a, g, memo)
	if memo[g] ~= nil then return memo[g] end
	local shut = rawget(g, "instanceID") or rawget(g, "professionID") or rawget(g, "_hqt") or rawget(g, "u") or rawget(g, "e")
		or rawget(g, "pb") or rawget(g, "pvp") or rawget(g, "isRaid")
	shut = shut and true or false
	local gone = num(rawget(g, "rwp")) -- removed with this patch
	if gone and gone <= (num((select(4, GetBuildInfo()))) or 0) then shut = true end
	if not shut and type(a.CurrentCharacterFilters) == "function" then
		local fine, good = pcall(a.CurrentCharacterFilters, g)
		if fine and not good then shut = true end
	end
	if not shut then
		local r = rawget(g, "r")
		local mine = UnitFactionGroup("player")
		if (r == 1 and mine == "Alliance") or (r == 2 and mine == "Horde") then shut = true end
	end
	if not shut then
		local up = rawget(g, "parent")
		if type(up) == "table" then
			memo[g] = false -- (a loop can't recurse for ever)
			shut = branchClosed(a, up, memo)
		end
	end
	memo[g] = shut
	return shut
end

local zoneCache = {} -- [zone] = list, fixed facts only
local function attQuests(zone)
	local a = att()
	if not a then return {} end
	if zoneCache[zone] then return zoneCache[zone] end
	local build = num((select(4, GetBuildInfo()))) or 0
	local out, had, memo, visited = {}, {}, {}, {}
	local function visit(g, depth)
		if type(g) ~= "table" or visited[g] or depth > 12 then return end
		visited[g] = true
		LV.Breathe()
		local q = num(rawget(g, "questID"))
		local key = field(g, "key")
		if q and key == "questID" and not had[q] and not branchClosed(a, g, memo) then
			local kind = field(g, "type")
			local rwp, awp = num(rawget(g, "rwp")), num(rawget(g, "awp"))
			local often = rawget(g, "repeatable") and not (rawget(g, "isDaily") or rawget(g, "isWeekly"))
			if kind ~= "hqt" and not often and not rawget(g, "isWorldQuest") and not rawget(g, "cost")
				and not (rwp and rwp <= build) and not (awp and awp > build) then
				local map, x, y = giverSpot(a, g, zone)
				if map then
					had[q] = true
					local src = field(g, "sourceQuests")
					local lvl = rawget(g, "lvl")
					out[#out + 1] = { q = q, map = map, x = x, y = y, g = g, src = type(src) == "table" and src or nil,
						need = num(rawget(g, "sqreq")), crumb = rawget(g, "isBreadcrumb") and true or nil,
						alt = type(rawget(g, "altQuests")) == "table" and rawget(g, "altQuests") or nil,
						lvl = type(lvl) == "table" and num(lvl[1]) or num(lvl) or 0,
						maxlvl = type(lvl) == "table" and num(lvl[2]) or nil }
				end
			end
		end
		local kids = rawget(g, "g")
		if type(kids) == "table" and not rawget(g, "instanceID") then for _, c in ipairs(kids) do visit(c, depth + 1) end end
	end
	for _, g in ipairs(search(a, "mapID", zone)) do visit(g, 0) end
	if #out > 0 then zoneCache[zone] = out end -- (empty may mean it's still loading)
	return out
end

local function done(q) return safe(C_QuestLog.IsQuestFlaggedCompleted, q) == true end
local function onQuest(q) return safe(C_QuestLog.IsOnQuest, q) == true end
-- A prerequisite that doesn't hold this character back (AllTheThings' own rule):
-- a breadcrumb, one for another faction or class, or one that's locked for good.
local function ignorable(q)
	local a = att()
	if not a then return false end
	for _, g in ipairs(search(a, "questID", q)) do
		if rawget(g, "questID") == q then
			if rawget(g, "isBreadcrumb") or field(g, "locked") then return true end
			if type(a.CurrentCharacterFilters) == "function" then
				local fine, good = pcall(a.CurrentCharacterFilters, g)
				if fine and not good then return true end
			end
			local r, mine = rawget(g, "r"), UnitFactionGroup("player")
			return (r == 1 and mine == "Alliance") or (r == 2 and mine == "Horde") or false
		end
	end
	return false
end

-- prerequisites still missing
local function missing(e)
	if not e.src then return {} end
	local out = {}
	for _, s in ipairs(e.src) do
		if not done(s) and not ignorable(s) then out[#out + 1] = s end
	end
	if #e.src - #out >= (e.need or #e.src) then return {} end
	return out
end

---------------------------------------------------------------------------
-- Skipped quests
---------------------------------------------------------------------------
local function skips() local c = LV.char() c.skip = c.skip or {} return c.skip end
function QS.Skip(q, secs) skips()[q] = time() + (secs or 30 * 86400) end
function QS.Skipped(q)
	local u = skips()[q]
	if u and u > time() then return true end
	if u then skips()[q] = nil end
	return false
end
function QS.ClearSkips() LV.char().skip = nil end

---------------------------------------------------------------------------
-- The list. zone: a zone map. away: judging a zone you aren't in, so no log
-- quests and nothing is requested from the game.
---------------------------------------------------------------------------
local GROUPISH = { [1] = true, [41] = true, [62] = true, [81] = true, [85] = true, [88] = true, [89] = true }

-- Where a quest's giver is, for quests taken before the planner was watching
local function attGiver(q, zone)
	local a = att()
	if not a or not zone then return nil end
	for _, g in ipairs(search(a, "questID", q)) do
		if rawget(g, "questID") == q then
			local map, x, y = giverSpot(a, g, zone)
			if map then return LV.Point(map, x, y) end
		end
	end
end
-- The marker is the middle of a wide area. If you're in that area, or were just
-- getting them close by, that is where the objective is: no walk to the middle.
local function insideArea(q)
	if C_Minimap and C_Minimap.IsInsideQuestBlob then return safe(C_Minimap.IsInsideQuestBlob, q) == true end
	return false
end
local function workSpot(q, marker, here)
	if not here then return marker end
	if insideArea(q) then return here end
	local spot = T.ProgressSpot(q)
	local d = spot and LV.Yards(here, spot)
	if d and d < 150 and d < (LV.Yards(here, marker) or 1e9) then return spot end
	return marker
end

local function stop(kind, p, work, guess)
	return { kind = kind, p = p, work = work, guess = guess }
end

-- Where an objective probably is before it's known: your usual distance from
-- the giver, toward the middle of the zone. Everyone in the same camp gets the
-- same spot, so the plan takes a camp's quests together and does them in one trip.
local CAMP = 200
local function likelySpot(giver, zone)
	local cx, cy = math.floor(giver.wx / CAMP + 0.5) * CAMP, math.floor(giver.wy / CAMP + 0.5) * CAMP
	local mid = LV.Point(zone, 50, 50)
	local dx, dy = 1, 0
	if mid and mid.inst == giver.inst then
		local ox, oy = mid.wx - cx, mid.wy - cy
		local len = math.sqrt(ox * ox + oy * oy)
		if len > 1 then dx, dy = ox / len, oy / len end
	end
	local far = T.FarYards()
	return { wx = cx + dx * far, wy = cy + dy * far, inst = giver.inst }
end

-- the stops of a quest you haven't taken
local function freshStops(q, giver, zone)
	local work = T.WorkFor(q)
	local obj = recall("obj", q)
	local turn = recall("turn", q)
	local list = { stop("pickup", giver, NPC_SEC) }
	if obj and obj.inst == giver.inst then list[2] = stop("do", obj, work)
	else list[2] = stop("do", likelySpot(giver, zone), work, true) end
	list[3] = stop("turnin", turn and turn.inst == giver.inst and turn or giver, NPC_SEC, not turn)
	return list
end

-- a quest someone offers you right now; true when that's news
local offered = {}
function QS.Offer(q, title)
	local new = not offered[q] or GetTime() - offered[q].at > 600
	if new then offered[q] = { name = title, p = LV.PlayerPoint(), at = GetTime() } end
	return new
end
function QS.Collect(zone, away)
	local level = num(UnitLevel("player")) or 1
	local tasks, byQ = {}, {}
	local info = { log = 0, noPlace = 0, att = QS.HasATT() }
	local killShare = T.KillShare()
	local _, top = safe(C_Map.GetMapLevels, zone)
	local lowZone = num(top) and top > 0 and level - top >= 10
	local function add(t)
		if byQ[t.q] then return end
		t.share, t.how = T.QuestShare(t.q, away)
		if t.how ~= "live" and t.how ~= "none" and safe(C_QuestLog.IsQuestTrivial, t.q) == true then t.share, t.grey = t.share * 0.1, true end
		-- XP from the kills the quest needs: none where the mobs are far below you
		t.kills = (t.ready or t.grey or lowZone) and 0 or T.KillsFor(t.q)
		t.killShare = t.kills * killShare
		t.deps = t.deps or {}
		byQ[t.q] = t
		tasks[#tasks + 1] = t
	end

	if not away then
		local VA = ns.VA
		local here = LV.PlayerPoint()
		for i = 1, num(safe(C_QuestLog.GetNumQuestLogEntries)) or 0 do
			LV.Breathe()
			local li = safe(C_QuestLog.GetInfo, i)
			local q = li and not li.isHeader and not li.isHidden and num(li.questID)
			if q and not li.isTask then
				info.log = info.log + 1
				if not QS.Skipped(q) then
					local ready = safe(C_QuestLog.ReadyForTurnIn, q) == true or safe(C_QuestLog.IsComplete, q) == true
					local tag = safe(C_QuestLog.GetQuestTagInfo, q)
					local group = (num(li.suggestedGroup) or 0) > 1 or (type(tag) == "table" and GROUPISH[num(tag.tagID) or 0])
					local p
					if VA and VA.ChainQuestPoint then
						local fine, m, x, y = pcall(VA.ChainQuestPoint, q)
						if fine and num(m) and num(x) and num(y) then p = LV.Point(m, x, y) end
					end
					if p and not ready then remember("obj", q, p) end
					if not p then p = recall(ready and "turn" or "obj", q) end
					if not p then info.noPlace = info.noPlace + 1
					elseif ready then
						add({ q = q, name = str(li.title) or QS.Name(q), on = true, ready = true, sure = 1, stops = { stop("turnin", p, NPC_SEC) } })
					elseif not group then
						local turn = not li.isAutoComplete and (recall("turn", q) or recall("give", q) or attGiver(q, LV.ZoneOf(p.map))) or p
						add({ q = q, name = str(li.title) or QS.Name(q), on = true, sure = 1,
							stops = { stop("do", workSpot(q, p, here), T.WorkFor(q)), stop("turnin", turn.inst == p.inst and turn or p, NPC_SEC, turn ~= p and not recall("turn", q)) } })
					end
				end
			end
		end
		-- bonus objectives and world quests: just go there
		for _, e in ipairs(safe(C_TaskQuest and C_TaskQuest.GetQuestsOnMap, zone) or {}) do
			local q = num(e.questID)
			if q and num(e.x) and not done(q) and not QS.Skipped(q) then
				local p = LV.Point(num(e.mapID) or zone, e.x * 100, e.y * 100)
				if p then add({ q = q, name = QS.Name(q), area = true, sure = 0.9, stops = { stop("do", workSpot(q, p, here), T.WorkFor(q)) } }) end
			end
		end
		for q, o in pairs(offered) do
			if GetTime() - o.at < 600 and o.p and not onQuest(q) and not done(q) and not QS.Skipped(q) then
				add({ q = q, name = o.name or QS.Name(q), sure = 1, stops = freshStops(q, o.p, zone) })
			end
		end
		-- quest starts the game itself shows
		if C_QuestLine and C_QuestLine.GetAvailableQuestLines then
			for _, e in ipairs(safe(C_QuestLine.GetAvailableQuestLines, zone) or {}) do
				local q = num(e.questID)
				if q and num(e.x) and e.isQuestStart ~= false and not e.isHidden and not e.inProgress and not onQuest(q) and not done(q) and not QS.Skipped(q) then
					local p = LV.Point(num(e.startMapID) and e.startMapID > 0 and e.startMapID == zone and e.startMapID or zone, e.x * 100, e.y * 100)
					if p then add({ q = q, name = str(e.questName) or QS.Name(q), story = str(e.questLineName), campaign = e.isCampaign and true or nil, sure = 1, stops = freshStops(q, p, zone) }) end
				end
			end
		end
	end

	-- AllTheThings: everything that's open now, or opens from something in the list
	local pool = {}
	for _, e in ipairs(attQuests(zone)) do
		LV.Breathe()
		local q = e.q
		if not byQ[q] and not done(q) and not onQuest(q) and e.lvl <= level and not (e.maxlvl and e.maxlvl < level) and not QS.Skipped(q)
			and field(e.g, "locked") ~= true then
			local shut = false
			for _, alt in ipairs(e.alt or {}) do if done(alt) or onQuest(alt) then shut = true break end end
			if not shut then pool[#pool + 1] = { e = e, miss = missing(e) } end
		end
	end
	local again = true
	while again do -- follow chains outward from what's open
		again = false
		for i = #pool, 1, -1 do
			LV.Breathe()
			local w = pool[i]
			local open, depth = true, 0
			for _, s in ipairs(w.miss) do
				if not byQ[s] then open = false break end
				depth = math.max(depth, (byQ[s].depth or 0) + 1)
			end
			if open and depth <= 4 then
				local p = LV.Point(w.e.map, w.e.x, w.e.y)
				if p then
					local deps = {}
					for _, s in ipairs(w.miss) do deps[#deps + 1] = s end
					add({ q = w.e.q, name = nil, sure = w.e.crumb and 0.6 or 0.85, crumb = w.e.crumb, deps = deps, depth = depth, stops = freshStops(w.e.q, p, zone) })
					again = true
				end
				table.remove(pool, i)
			end
		end
	end
	info.count = #tasks
	return tasks, info
end

-- zones with quests for you: { map, name, count }
function QS.CountOpen(zone)
	local level, n = num(UnitLevel("player")) or 1, 0
	for _, e in ipairs(attQuests(zone)) do
		LV.Breathe()
		if e.lvl <= level and not (e.maxlvl and e.maxlvl < level) and not done(e.q) then n = n + 1 end
	end
	return n
end

---------------------------------------------------------------------------
-- Remembering places
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("QUEST_ACCEPTED")
ev:RegisterEvent("QUEST_TURNED_IN")
ev:SetScript("OnEvent", function(_, event, q)
	q = num(q)
	if not q or not LV.Leveling() then return end
	local here = LV.PlayerPoint()
	if event == "QUEST_TURNED_IN" then remember("turn", q, here) return end
	remember("give", q, here)
	C_Timer.After(3, function()
		local VA = ns.VA
		if not (VA and VA.ChainQuestPoint and onQuest(q)) or safe(C_QuestLog.ReadyForTurnIn, q) == true then return end
		local fine, m, x, y = pcall(VA.ChainQuestPoint, q)
		local p = fine and num(m) and LV.Point(m, x, y)
		if not p then return end
		remember("obj", q, p)
		local d = LV.Yards(here, p)
		if d then T.NoteFar(d) end
	end)
end)
