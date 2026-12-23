-- Varuz Forever level planner: travel time, portals included.
-- The game's own waypoints know the way through portals but only tell the next
-- stop, never a time. This uses the same network they do (Portals.lua) and
-- times it: your speed between portals, plus each portal, boat or zeppelin.
-- Portals you can't use (faction, level, quest) are left out where that can be
-- checked; where it can't, the link costs extra so a sure way wins.
local ADDON, ns = ...
local safe, isSecret = ns.safe, ns.isSecret
local LV, T = ns.LV, ns.LV.Track
local function num(v) if type(v) == "number" and not isSecret(v) then return v end end

local TR = {}
LV.Travel = TR
local data = LV.Portals or { nodes = {}, edges = {}, needs = {} }
local UNSURE = 90       -- extra seconds for a link whose requirement can't be read
local DOORWAY = 60      -- extra seconds into or out of a building or cave
local LONG = 240        -- same continent: only trips longer than this try portals
local MOUNT_SEC = 3
TR.NONE = 900           -- no way known

---------------------------------------------------------------------------
-- Requirements: true, false, or nil when it can't be known
---------------------------------------------------------------------------
local function check(c)
	if type(c) ~= "table" then return nil end
	local k, a = c[1], c[2]
	if k == "all" or k == "any" then
		local unsure = false
		for i = 2, #c do
			local v = check(c[i])
			if v == nil then unsure = true
			elseif k == "all" and not v then return false
			elseif k == "any" and v then return true end
		end
		if unsure then return nil end
		return k == "all"
	elseif k == "not" then
		local v = check(a)
		if v == nil then return nil end
		return not v
	elseif k == "f" then return UnitFactionGroup("player") == (a == 1 and "Horde" or "Alliance")
	elseif k == "lvl" then return (num(UnitLevel("player")) or 1) >= a
	elseif k == "q" then return safe(C_QuestLog.IsQuestFlaggedCompleted, a) == true
	elseif k == "on" then return safe(C_QuestLog.IsOnQuest, a) == true
	elseif k == "cl" then return select(3, UnitClass("player")) == a
	elseif k == "sp" then
		for i = 2, #c do if IsPlayerSpell and safe(IsPlayerSpell, c[i]) == true then return true end end
		return false
	end
	return nil
end
TR.Check = check

---------------------------------------------------------------------------
-- The network as it is for you now
---------------------------------------------------------------------------
local net, sig
local speed, detour, far, farDetour
local function walk(d)
	if d < 40 then return d / 7 end
	if d > 800 then return d * farDetour / far + MOUNT_SEC end -- long legs: the way you'd really go
	return d * detour / speed + MOUNT_SEC
end
local function gap(ax, ay, av, bx, by, bv)
	local t = walk(math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2))
	if av ~= bv then t = t + DOORWAY end
	return t
end

local function build()
	net = { out = {}, starts = {}, ends = {}, cast = {}, from = {} }
	local ok = {}
	local function usable(i)
		if i == 0 then return true end
		if ok[i] == nil then
			local v = check(data.needs[i])
			ok[i] = v == nil and "unsure" or v
		end
		return ok[i]
	end
	local isStart, isEnd = {}, {}
	local function link(a, b, sec, text)
		local na, nb = data.nodes[a], data.nodes[b]
		if not nb[1] then return end
		local e = { a = a, b = b, sec = sec, text = text ~= "" and text or nil }
		if not na[1] then net.cast[#net.cast + 1] = e return end
		net.out[a] = net.out[a] or {}
		table.insert(net.out[a], e)
		if not isStart[a] then
			isStart[a] = true
			net.starts[na[1]] = net.starts[na[1]] or {}
			table.insert(net.starts[na[1]], a)
		end
		if not isEnd[b] then
			isEnd[b] = true
			net.ends[nb[1]] = net.ends[nb[1]] or {}
			table.insert(net.ends[nb[1]], b)
		end
	end
	for _, e in ipairs(data.edges) do
		local v = usable(e[4])
		if v then
			local sec = e[3] + (v == "unsure" and UNSURE or 0)
			link(e[1], e[2], sec, e[6])
			if e[5] == 1 then link(e[2], e[1], sec, e[6]) end
		end
	end
end

-- Call before a batch of questions: refreshes speed, level, faction.
function TR.Refresh()
	local v, mode = T.Speed()
	speed, detour = v, mode == "fly" and 1.1 or 1.3
	if (num(UnitLevel("player")) or 1) >= 10 then far, farDetour = math.max(speed, T.SpeedOf("fly")), 1.1 else far, farDetour = speed, detour end
	local s = ("%s:%d:%d:%d"):format(UnitFactionGroup("player") or "", num(UnitLevel("player")) or 0, math.floor(speed / 3), math.floor(far / 3))
	if s ~= sig or not net or GetTime() - net.at > 900 then
		sig = s
		build()
		net.at = GetTime()
	end
end

-- Shortest seconds from one entrance to every arrival: { [node] = secs }, first
-- text on the way. Done once per entrance, then kept.
local function spread(start)
	if net.from[start] then return net.from[start] end
	local dist, done, first = { [start] = 0 }, {}, {}
	while true do
		LV.Breathe()
		local u, best
		for n, d in pairs(dist) do if not done[n] and (not best or d < best) then u, best = n, d end end
		if not u then break end
		done[u] = true
		local function reach(v, d, text)
			if not dist[v] or d < dist[v] then dist[v], first[v] = d, first[u] or text end
		end
		for _, e in ipairs(net.out[u] or {}) do reach(e.b, best + e.sec, e.text) end
		if u ~= start then -- walk on to the next entrance
			local p = data.nodes[u]
			for _, v in ipairs(net.starts[p[1]] or {}) do
				if not done[v] then
					local o = data.nodes[v]
					reach(v, best + gap(p[2], p[3], p[4], o[2], o[3], o[4]))
				end
			end
		end
	end
	net.from[start] = { dist = dist, first = first }
	return net.from[start]
end

-- Points as in LV.Point: wx = west, wy = north, inst = continent.
local function viaPortals(a, b)
	local ends = net.ends[b.inst]
	if not ends then return nil end
	local tail = {}
	for _, x in ipairs(ends) do
		local n = data.nodes[x]
		tail[x] = gap(n[2], n[3], n[4], b.wy, b.wx, 0)
	end
	local best, text, door
	local function place(i) local n = data.nodes[i] return { inst = n[1], wy = n[2], wx = n[3] } end
	local function try(start, cost, said)
		local s = spread(start)
		for _, x in ipairs(ends) do
			local d = s.dist[x]
			if d and x ~= start then
				local t = cost + d + tail[x]
				if not best or t < best then best, text, door = t, said or s.first[x], not said and place(start) or nil end
			end
		end
	end
	for _, s in ipairs(net.starts[a.inst] or {}) do
		local n = data.nodes[s]
		local head = gap(a.wy, a.wx, 0, n[2], n[3], n[4])
		if not best or head < best then try(s, head) end
	end
	for _, e in ipairs(net.cast) do
		if tail[e.b] and (not best or e.sec + 10 + tail[e.b] < best) then best, text, door = e.sec + 10 + tail[e.b], e.text, nil end
		for _, s in ipairs(net.starts[data.nodes[e.b][1]] or {}) do
			local n, m = data.nodes[s], data.nodes[e.b]
			local head = e.sec + 10 + gap(m[2], m[3], m[4], n[2], n[3], n[4])
			if not best or head < best then try(s, head, e.text) end
		end
	end
	return best, text, door
end

-- Seconds from a to b, and when a portal is the fast way: its text and its place
-- (no place for one you cast).
-- memo: a table kept for one batch. nil when there's no way.
function TR.Secs(a, b, memo)
	if a == b then return 0 end
	local direct
	if a.inst == b.inst then
		direct = walk(math.sqrt((a.wx - b.wx) ^ 2 + (a.wy - b.wy) ^ 2))
		if direct <= LONG then return direct end
	end
	local row = memo and memo[a]
	if row and row[b] then return row[b][1], row[b][2], row[b][3] end
	local t, text, door = viaPortals(a, b)
	if direct and (not t or direct <= t) then t, text, door = direct, nil, nil end
	if memo then
		row = row or {}
		memo[a] = row
		row[b] = { t, text, door }
	end
	return t, text, door
end
