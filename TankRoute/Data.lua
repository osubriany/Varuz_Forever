-- Varuz Forever: tank route: dungeons, and the routes to follow in them.
--
-- Dungeons come from Mythic Dungeon Tools' files (see Before.lua). Routes are
-- the ones saved in Mythic Dungeon Tools (remembered here, so characters with
-- it turned off have them too) and the ones pasted into Varuz's own window.

local ADDON, ns = ...
local safe = ns.safe

local TR = { dungeons = {}, order = {} }
ns.TankRoute = TR

---------------------------------------------------------------------------
-- Keep what the panel needs of the dungeon files, drop the rest
---------------------------------------------------------------------------
for idx, enemies in pairs(ns.dungeonEnemies or {}) do
	local info, maps, total = ns.mapInfo[idx], ns.dungeonMaps[idx], ns.dungeonTotalCount[idx]
	local d = {
		idx = idx, name = info and info.englishName or tostring(ns.dungeonList[idx]), mapID = info and info.mapID,
		total = total and total.normal or 0, tiles = maps and type(maps[1]) == "table" and maps[1].customTextures or nil,
		zones = {}, enemies = {},
	}
	for _, z in ipairs(ns.dungeonZones[idx] or {}) do d.zones[z] = true end
	for i, e in pairs(enemies) do
		local m = { name = e.name or "?", id = e.id, count = e.count or 0, boss = e.isBoss or nil, clones = {}, kicks = {} }
		for spell, s in pairs(e.spells or {}) do
			if type(s) == "table" and s.interruptible then m.kicks[#m.kicks + 1] = spell end
		end
		table.sort(m.kicks)
		for c, at in pairs(e.clones or {}) do
			m.clones[c] = { x = at.x, y = at.y, count = at.count }
		end
		d.enemies[i] = m
	end
	TR.dungeons[idx] = d
	TR.order[#TR.order + 1] = idx
end
table.sort(TR.order, function(a, b) return TR.dungeons[a].name < TR.dungeons[b].name end)
for _, k in ipairs({ "AddonName", "L", "dungeonList", "mapInfo", "dungeonMaps", "dungeonSubLevels", "dungeonTotalCount", "mapPOIs", "dungeonEnemies", "dungeonZones", "RegisterDungeonLocation" }) do ns[k] = nil end

---------------------------------------------------------------------------
-- Saved settings
---------------------------------------------------------------------------
local OPT = { tankOnly = true, auto = true, mini = false, tags = true }
function TR.DB()
	VaruzForeverDB = VaruzForeverDB or {}
	local d = VaruzForeverDB.tankRoute
	if type(d) ~= "table" then d = {} VaruzForeverDB.tankRoute = d end
	d.own = d.own or {}   -- [dungeon] = { route, ... } pasted here
	d.mdt = d.mdt or {}   -- [dungeon] = { route, ... } last seen in MDT
	d.pick = d.pick or {} -- [dungeon] = route key
	d.opt = d.opt or {}
	return d
end
function TR.Opt(k)
	local v = TR.DB().opt[k]
	if v == nil then return OPT[k] end
	return v
end

---------------------------------------------------------------------------
-- Routes
---------------------------------------------------------------------------
-- MDT's list of pulls -> { { { enemy, clone, clone... }, ... }, ... }, only what this dungeon has
local function cleanPulls(idx, pulls)
	local d, out = TR.dungeons[idx], {}
	if not d or type(pulls) ~= "table" then return out end
	for i = 1, 200 do
		local pull = pulls[i] or pulls[tostring(i)]
		if type(pull) ~= "table" then break end
		local p = {}
		for enemy, clones in pairs(pull) do
			local n = tonumber(enemy)
			local e = n and d.enemies[n]
			if e and type(clones) == "table" then
				local row = { n }
				for _, c in pairs(clones) do
					c = tonumber(c)
					if c and e.clones[c] then row[#row + 1] = c end
				end
				if #row > 1 then p[#p + 1] = row end
			end
		end
		table.sort(p, function(a, b) return a[1] < b[1] end)
		if #p > 0 then out[#out + 1] = p end
	end
	return out
end

local function toRoute(idx, preset, prefix, i)
	local pulls = cleanPulls(idx, preset.value.pulls)
	if #pulls == 0 then return nil end
	local uid = type(preset.uid) == "string" and preset.uid or (tostring(preset.text) .. "/" .. tostring(i))
	return { key = prefix .. uid, name = type(preset.text) == "string" and preset.text or "Route", pulls = pulls }
end

-- Remember MDT's saved routes for this season's dungeons
function TR.SyncMDT()
	local g = type(MythicDungeonToolsDB) == "table" and MythicDungeonToolsDB.global
	if type(g) ~= "table" or type(g.presets) ~= "table" then return end
	local db = TR.DB()
	for idx in pairs(TR.dungeons) do
		local list = {}
		for i, p in ipairs(type(g.presets[idx]) == "table" and g.presets[idx] or {}) do
			if type(p) == "table" and type(p.value) == "table" then
				local r = toRoute(idx, p, "mdt:", i)
				if r then
					r.current = type(g.currentPreset) == "table" and g.currentPreset[idx] == i or nil
					list[#list + 1] = r
				end
			end
		end
		db.mdt[idx] = #list > 0 and list or nil
	end
end

-- The ready-made ones (Starter.lua), read once
local starter
local function starters(idx)
	if not starter then
		starter = {}
		for _, text in ipairs(TR.starter or {}) do
			local p = TR.Decode(text)
			local v = p and type(p.value) == "table" and p.value
			local at = v and tonumber(v.currentDungeonIdx)
			local r = at and TR.dungeons[at] and toRoute(at, p, "ready:", 1)
			if r then starter[at] = starter[at] or {} table.insert(starter[at], r) end
		end
	end
	return starter[idx] or {}
end

function TR.Routes(idx)
	local db, out = TR.DB(), {}
	for _, r in ipairs(db.own[idx] or {}) do out[#out + 1] = r end
	for _, r in ipairs(db.mdt[idx] or {}) do out[#out + 1] = r end
	for _, r in ipairs(starters(idx)) do out[#out + 1] = r end
	return out
end

-- The route to follow: the one you picked, else the one open in MDT, else the first
function TR.Picked(idx)
	local routes, want = TR.Routes(idx), TR.DB().pick[idx]
	local current
	for _, r in ipairs(routes) do
		if r.key == want then return r end
		if r.current then current = current or r end
	end
	return current or routes[1]
end

local PREFIX = "!~MDT2~"
local function decode(text)
	local U = C_EncodingUtil
	if text:sub(1, #PREFIX) ~= PREFIX then return nil, "That isn't a current Mythic Dungeon Tools route. It should start with " .. PREFIX end
	if not (U and U.DecodeBase64 and U.DecompressString and U.DeserializeCBOR) then return nil, "This game version can't read routes." end
	local raw = safe(U.DecodeBase64, text:sub(#PREFIX + 1))
	local plain = raw and safe(U.DecompressString, raw, Enum.CompressionMethod and Enum.CompressionMethod.Deflate or 0)
	local data = plain and safe(U.DeserializeCBOR, plain)
	if type(data) ~= "table" then return nil, "The route text is damaged or cut off. Copy all of it and try again." end
	return data
end

TR.Decode = decode

-- Paste one route (or a pack of them). Returns how many came in, the first one's dungeon, or nil and why not.
function TR.Import(text)
	text = tostring(text or ""):gsub("%s+", "")
	local data, why = decode(text)
	if not data then return nil, why end
	local list = type(data.routes) == "table" and data.routes or { data }
	local db, n, first = TR.DB(), 0, nil
	why = "There is no route in that text."
	for _, p in ipairs(list) do
		local v = type(p) == "table" and p.value
		local idx = type(v) == "table" and tonumber(v.currentDungeonIdx)
		if idx and not TR.dungeons[idx] then
			why = "That route is for a dungeon that isn't in this season."
		elseif idx then
			local own = db.own[idx] or {}
			local r = toRoute(idx, p, "own:", #own + 1)
			if r then
				local at = #own + 1
				for i, o in ipairs(own) do if o.key == r.key then at = i end end
				own[at] = r
				db.own[idx] = own
				db.pick[idx] = r.key
				n, first = n + 1, first or idx
			else
				why = "That route has no pulls in it."
			end
		end
	end
	if n == 0 then return nil, why end
	return n, first
end

function TR.Forget(idx, key)
	local own = TR.DB().own[idx] or {}
	for i = #own, 1, -1 do if own[i].key == key then table.remove(own, i) end end
end

---------------------------------------------------------------------------
-- A route worked out for the panel: per pull its enemies, count and place
---------------------------------------------------------------------------
function TR.Build(idx, route)
	local d = TR.dungeons[idx]
	if not (d and route) then return nil end
	local b = { idx = idx, key = route.key, name = route.name, dungeon = d, pulls = {}, total = 0, used = {} }
	for i, p in ipairs(route.pulls) do
		local pull = { mobs = {}, units = {}, count = 0, n = 0, kicks = {}, bosses = {} }
		local x, y, seen = 0, 0, {}
		for _, row in ipairs(p) do
			local e = d.enemies[row[1]]
			if e then
				local m = { name = e.name, n = 0, count = 0, boss = e.boss and e.count == 0 or nil }
				for j = 2, #row do
					local c = e.clones[row[j]]
					if c then
						m.n = m.n + 1
						m.count = m.count + (c.count or e.count)
						pull.units[#pull.units + 1] = { x = c.x, y = c.y, boss = e.boss }
						x, y = x + c.x, y + c.y
						b.used[row[1] .. ":" .. row[j]] = i
					end
				end
				if m.n > 0 then
					pull.mobs[#pull.mobs + 1] = m
					pull.n, pull.count = pull.n + m.n, pull.count + m.count
					-- (a mini-boss with a count of its own is trash here: no boss kill is announced for it)
					if e.boss and e.count == 0 then pull.boss = true pull.bosses[#pull.bosses + 1] = e.name end
					for _, s in ipairs(e.kicks) do
						if not seen[s] then seen[s] = true pull.kicks[#pull.kicks + 1] = s end
					end
				end
			end
		end
		if pull.n > 0 then
			table.sort(pull.mobs, function(a, c)
				if (a.boss or false) ~= (c.boss or false) then return a.boss or false end
				if a.count ~= c.count then return a.count > c.count end
				return a.name < c.name
			end)
			pull.x, pull.y = x / pull.n, y / pull.n
			b.total = b.total + pull.count
			b.pulls[#b.pulls + 1] = pull
		end
	end
	return b
end
