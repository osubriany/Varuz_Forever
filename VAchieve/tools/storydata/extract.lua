local cats = setmetatable({}, {__index=function(t,k) local v = {} rawset(t,k,v) return v end})
for _, fn in ipairs(HANDLERS) do fn(cats) end
local npcs, quests, crits = {}, {}, {}
local function firstCoord(c)
  if type(c) ~= "table" then return nil end
  local bestMap
  for map, list in pairs(c) do
    if type(map) == "number" and type(list) == "table" and type(list[1]) == "table" and type(list[1][1]) == "number" then
      if not bestMap or map < bestMap then bestMap = map end
    end
  end
  if bestMap then return {bestMap, c[bestMap][1][1], c[bestMap][1][2]} end
end
local seenT = {}
local function walk(node, parent, awp, ach)
  if type(node) ~= "table" or seenT[node] then return end
  seenT[node] = true
  awp = node.awp or awp
  if node.achievementID and not node.criteriaID then ach = node.achievementID end
  if node.npcID and not npcs[node.npcID] then npcs[node.npcID] = firstCoord(node.coords) end
  if node.questID then
    local q = quests[node.questID]
    local c = firstCoord(node.coords)
    if not q or (not q.c and c) then
      quests[node.questID] = {c = c or (q and q.c), qgs = node.qgs or (q and q.qgs), src = node.sourceQuests or (q and q.src),
        r = node.r, b = node.isBreadcrumb, hid = node.hidden, awp = awp, providers = node.providers}
    end
  end
  if node.criteriaID and (awp or 0) >= 120000 then
    local a = node.achID or ach
    if a then
      local e = {ach = a}
      if parent and parent.questID then e.q = parent.questID
      elseif node.sourceQuest then e.q = node.sourceQuest
      elseif type(node.sourceQuests) == "table" then e.q = node.sourceQuests[1]
      else e.c = firstCoord(node.coords) or (parent and firstCoord(parent.coords)) end
      if e.q or e.c then crits[#crits + 1] = {node.criteriaID, e} end
    end
  end
  if type(node.g) == "table" then for _, ch in ipairs(node.g) do walk(ch, node, awp, ach) end end
  for _, ch in ipairs(node) do walk(ch, parent, awp, ach) end
  for k, v in pairs(node) do if k ~= "g" and type(v) == "table" and type(k) == "string" and (k == "groups") then for _, ch in ipairs(v) do walk(ch, node, awp, ach) end end end
end
for _, v in pairs(cats) do if type(v) == "table" then for _, n in ipairs(v) do walk(n, nil, nil, nil) end walk(v, nil, nil, nil) end end
-- quest closure
local need, queue = {}, {}
for _, c in ipairs(crits) do if c[2].q then queue[#queue+1] = c[2].q end end
-- storylines whose achievement criteria is the final quest itself (criteria type 27,
-- so ATT lists no criteria data for them): seed the chain from that quest
local SEED_QUESTS = {95307} -- Coreway Advance (63713): Worldcore Revealed
for _, q in ipairs(SEED_QUESTS) do queue[#queue+1] = q end
while #queue > 0 do
  local q = table.remove(queue)
  if not need[q] then
    need[q] = true
    local d = quests[q]
    if d and type(d.src) == "table" then for _, s in ipairs(d.src) do if type(s) == "number" then queue[#queue+1] = s end end end
  end
end
local function pointFor(d)
  if d.c then return d.c end
  for _, n in ipairs(type(d.qgs) == "table" and d.qgs or {}) do if npcs[n] then return npcs[n] end end
  for _, p in ipairs(type(d.providers) == "table" and d.providers or {}) do if type(p) == "table" and p[1] == "n" and npcs[p[2]] then return npcs[p[2]] end end
end
local function f(x) return (string.format("%.1f", x):gsub("%.0$", "")) end
local out = {}
out[#out+1] = "-- Generated from AllTheThings' database (db/Standard/Categories): Midnight achievement criteria"
out[#out+1] = "-- and the quest chains behind them, so storyline steps work without AllTheThings loaded."
out[#out+1] = "-- crit[criteriaID] = {achievementID, questID} or {achievementID, 0, mapID, x, y}"
out[#out+1] = "-- quest[questID] = {mapID, x, y, {sourceQuests}, faction (1 Horde / 2 Alliance), breadcrumb}"
out[#out+1] = "local _, varuz = ..."
out[#out+1] = "varuz.VA.StoryData = {"
out[#out+1] = "crit = {"
table.sort(crits, function(a, b) return a[1] < b[1] end)
local nc = 0
for _, c in ipairs(crits) do
  local e = c[2]
  if e.q then out[#out+1] = ("[%d]={%d,%d},"):format(c[1], e.ach, e.q)
  else out[#out+1] = ("[%d]={%d,0,%d,%s,%s},"):format(c[1], e.ach, e.c[1], f(e.c[2]), f(e.c[3])) end
  nc = nc + 1
end
out[#out+1] = "},"
out[#out+1] = "quest = {"
local ids = {}
for q in pairs(need) do ids[#ids+1] = q end
table.sort(ids)
local nq = 0
for _, q in ipairs(ids) do
  local d = quests[q]
  if d then
    local p = pointFor(d)
    local src = {}
    for _, s in ipairs(type(d.src) == "table" and d.src or {}) do if type(s) == "number" then src[#src+1] = s end end
    out[#out+1] = ("[%d]={%s,%s,%s,%s,%s,%s},"):format(q, p and p[1] or 0, p and f(p[2]) or 0, p and f(p[3]) or 0,
      #src > 0 and ("{" .. table.concat(src, ",") .. "}") or "nil", tostring(d.r == 1 and 1 or d.r == 2 and 2 or "nil"), d.b and "true" or "nil")
    nq = nq + 1
  end
end
out[#out+1] = "},"
out[#out+1] = "}"
return table.concat(out, "\n") .. "\n-- " .. nc .. " criteria, " .. nq .. " quests\n"
