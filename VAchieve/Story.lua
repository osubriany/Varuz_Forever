-------------------------------------------------------------------------------
-- VAchieve: steps for achievements the guide has no map steps for
--
-- Storylines and campaigns ("The Crimson Rogue", "The Promise of Tomorrow")
-- and anything else with known places. When you route one of them (Alt-click
-- in the achievement window, or click it in Ongoing), each missing criterion
-- is looked up in StoryData.lua (made from AllTheThings' database, see
-- tools/storydata), or in AllTheThings itself when it's loaded:
--   * a quest criterion: its quest chain is walked back through its
--     prerequisites to the quests you can take right now; each becomes a step
--     at its quest giver (or, once in your log, at its objective / turn-in)
--   * an NPC / object criterion: a step at its coordinates
-- The steps follow you through the chain: turning in a quest swaps it for the
-- next one. They only exist while that achievement is being routed alone.
-------------------------------------------------------------------------------
local _, varuz = ...
local CreateFrame, C_Timer = varuz.PerfScope("VAchieve Story") -- timed under /varuz perf deep
local ns = varuz.VA
local S = {}
ns.Story = S

local function isSecret(v) return ns.isSecret and ns.isSecret(v) or false end
local function num(v) return type(v) == "number" and not isSecret(v) and v or nil end

local D = ns.StoryData or { crit = {}, quest = {} }

-------------------------------------------------------------------------------
-- AllTheThings, when it's on (covers anything newer than StoryData.lua)
-------------------------------------------------------------------------------
local function att()
    local a = rawget(_G, "AllTheThings")
    if type(a) == "table" and type(a.SearchForField) == "function" then return a end
end
function S:Available() return next(D.crit) ~= nil or att() ~= nil end

local function search(field, id)
    local a = att()
    if not a or not id then return nil end
    local ok, r = pcall(a.SearchForField, field, id)
    if ok and type(r) == "table" and #r > 0 then return r end
end
local function field(g, k)
    local ok, v = pcall(function() return g[k] end)
    if ok then return v end
end

-- ATT keeps coords as { [mapID] = { {x, y}, ... } } (older data: { {x, y, mapID} }).
local function coordsOf(g)
    local c = field(g, "coords")
    if type(c) ~= "table" then return nil end
    local here = C_Map.GetBestMapForUnit and num(C_Map.GetBestMapForUnit("player"))
    local first
    for k, list in pairs(c) do
        local map, x, y
        if type(k) == "number" and type(list) == "table" and type(list[1]) == "table" then
            map, x, y = k, list[1][1], list[1][2]
        elseif type(list) == "table" and type(list[3]) == "number" then
            map, x, y = list[3], list[1], list[2]
        end
        if map and x and y then
            if map == here then return map, x, y end
            first = first or { map, x, y }
        end
    end
    if first then return first[1], first[2], first[3] end
end

local function pointOf(g, depth)
    if not g then return nil end
    local map, x, y = coordsOf(g)
    if map then return map, x, y end
    depth = depth or 0
    if depth > 1 then return nil end
    local qgs = field(g, "qgs")
    for _, n in ipairs(type(qgs) == "table" and qgs or {}) do
        for _, r in ipairs(search("npcID", n) or {}) do
            map, x, y = pointOf(r, depth + 1)
            if map then return map, x, y end
        end
    end
    local parent = rawget(g, "parent")
    if type(parent) == "table" and not rawget(parent, "headerID") then return pointOf(parent, depth + 1) end
end

local function attQuest(q)
    for _, g in ipairs(search("questID", q) or {}) do
        if field(g, "questID") == q then return g end
    end
end

-------------------------------------------------------------------------------
-- What we know about a quest / a criterion
-------------------------------------------------------------------------------
-- { map, x, y, src = {prerequisites}, r = 1 Horde / 2 Alliance, b = breadcrumb, g = ATT group }
local function questInfo(q)
    local d = D.quest[q]
    if d then
        return { map = d[1] ~= 0 and d[1] or nil, x = d[2], y = d[3], src = d[4], r = d[5], b = d[6] }
    end
    local g = attQuest(q)
    if g then
        local map, x, y = pointOf(g)
        local src = field(g, "sourceQuests")
        return { map = map, x = x, y = y, src = type(src) == "table" and src or nil, r = rawget(g, "r"), b = rawget(g, "isBreadcrumb"), g = g }
    end
end

-- { q = questID } or { map, x, y } for one criterion of achievement ach
local function critInfo(ach, cid)
    local e = cid and D.crit[cid]
    if e and (e[1] == ach) then
        if e[2] ~= 0 then return { q = e[2] } end
        return { map = e[3], x = e[4], y = e[5] }
    end
    for _, r in ipairs(search("criteriaID", cid) or {}) do
        local rAch = rawget(r, "achID") or field(r, "achievementID")
        if rAch == nil or rAch == ach then
            local parent = rawget(r, "parent")
            local pq = parent and rawget(parent, "questID")
            if pq then return { q = pq } end
            local sq = rawget(r, "sourceQuest")
            if type(sq) == "number" then return { q = sq } end
            local map, x, y = pointOf(r)
            if map then return { map = map, x = x, y = y } end
        end
    end
end

local myFaction = UnitFactionGroup and UnitFactionGroup("player")
local function wrongFaction(info)
    local r = info and info.r
    if r == 1 then return myFaction == "Alliance" end
    if r == 2 then return myFaction == "Horde" end
    return false
end

local function qdone(q) return C_QuestLog.IsQuestFlaggedCompleted(q) and true or false end
local function onQuest(q) return C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(q) and true or false end

-- The quests you can do now on the way to quest q (q itself once it's open).
local function frontier(q, out, seen, depth)
    if seen[q] or depth > 60 then return end
    seen[q] = true
    if qdone(q) then return end
    if onQuest(q) then out[#out + 1] = { q = q, inLog = true } return end
    local info = questInfo(q)
    if info and wrongFaction(info) then return end
    local blocked = false
    for _, s in ipairs(info and info.src or {}) do
        if type(s) == "number" and not qdone(s) then
            local si = questInfo(s)
            -- breadcrumbs and the other faction's version don't hold the chain up
            if not (si and (wrongFaction(si) or si.b)) then
                blocked = true
                frontier(s, out, seen, depth + 1)
            end
        end
    end
    if not blocked then out[#out + 1] = { q = q, info = info } end
end

local asked = {}
local function questName(q, info)
    local n = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(q)
    if type(n) == "string" and n ~= "" and not isSecret(n) then return n end
    -- not cached yet: ask, and rebuild when it arrives (QUEST_DATA_LOAD_RESULT)
    if not asked[q] and C_QuestLog.RequestLoadQuestByID then
        asked[q] = true
        pcall(C_QuestLog.RequestLoadQuestByID, q)
    end
    local t = info and info.g and field(info.g, "name")
    if type(t) == "string" and t ~= "" then return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    return "quest " .. q
end

-- achievements a meta needs (its achievement criteria), and itself
local function achSet(id, out, depth)
    if out[id] or depth > 4 then return end
    out[id] = true
    local n = GetAchievementNumCriteria and GetAchievementNumCriteria(id) or 0
    for i = 1, n do
        local ok, _, ctype, done, _, _, _, _, asset = pcall(GetAchievementCriteriaInfo, id, i)
        if ok and ctype == 8 and not done and num(asset) then
            local _, _, _, achDone = GetAchievementInfo(asset)
            if not achDone then achSet(asset, out, depth + 1) end
        end
    end
end

-- what to do for a quest that's in your log: its next unfinished objective,
-- or the turn-in once it's complete
local function logText(q, name)
    local complete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(q)
    local s = complete and ("'%s' is done: turn it in."):format(name)
        or ("In your quest log: '%s'%s"):format(name, ns.ChainObjective(q))
    -- the game's travel hint when the way there isn't straight (a portal, a city exit)
    local via = ns.ChainQuestVia and ns.ChainQuestVia(q)
    if via then s = s .. " On the way: " .. via end
    return s
end

local function newStep(ach, id, name, map, x, y, tldr, q)
    local stop = ns:StopForMap(map)
    return {
        id = id, story = true, dynamic = true, kind = "quest", name = name, tldr = tldr,
        pts = { { map, x, y, tldr } }, q = q, soloAch = ach, stop = stop and stop.key or nil, extraMap = map,
        note = "From the storyline's quest data.",
    }
end

-- Steps for one achievement's missing criteria.
local function stepsFor(ach, out, seenQ, seenId, missing)
    local _, achName = GetAchievementInfo(ach)
    local targets = {}
    local n = GetAchievementNumCriteria and GetAchievementNumCriteria(ach) or 0
    for i = 1, n do
        local ok, str, ctype, done, _, _, _, _, asset, _, cid = pcall(GetAchievementCriteriaInfo, ach, i)
        if ok and not done and ctype ~= 8 then
            local label = (type(str) == "string" and str ~= "" and not isSecret(str)) and str or ("criterion " .. i)
            local c = (ctype == 27 and num(asset)) and { q = num(asset) } or critInfo(ach, num(cid))
            if c and c.q then
                targets[#targets + 1] = c.q
            elseif c and c.map then
                local id = "sx_c" .. tostring(cid)
                if not seenId[id] then
                    seenId[id] = true
                    out[#out + 1] = newStep(ach, id, label, c.map, c.x, c.y, ("%s: %s"):format(achName or "", label))
                end
            else
                missing[#missing + 1] = label
            end
        end
    end
    for _, q in ipairs(targets) do
        local open = {}
        frontier(q, open, seenQ, 0)
        for _, f in ipairs(open) do
            local id = "sx_q" .. f.q
            if not seenId[id] then
                local info = f.info or questInfo(f.q)
                local name = questName(f.q, info)
                local map, x, y, tldr
                if f.inLog then
                    map, x, y = ns.ChainQuestPoint(f.q)
                    tldr = logText(f.q, name)
                else
                    tldr = ("Pick up '%s' (%s)."):format(name, achName or "storyline")
                end
                if not (map and x and y) and info then map, x, y = info.map, info.x, info.y end
                if not (x and y) then map = nil end
                if map then
                    seenId[id] = true
                    out[#out + 1] = newStep(ach, id, name, map, x, y, tldr, f.q)
                else
                    missing[#missing + 1] = name
                end
            end
        end
    end
end

-- Put the steps in (replacing any from before).
local built -- the achievement the current story steps are for
function S:Install(list)
    local kept = {}
    for _, t in ipairs(ns.Tasks) do
        if t.story then ns.TaskById[t.id] = nil else kept[#kept + 1] = t end
    end
    wipe(ns.Tasks)
    for _, t in ipairs(kept) do ns.Tasks[#ns.Tasks + 1] = t end
    for _, t in ipairs(list or {}) do ns.Tasks[#ns.Tasks + 1] = t end
    for i, t in ipairs(ns.Tasks) do
        t.index = i
        ns.TaskById[t.id] = t
    end
    ns:BuildConditional()
    ns:InvalidateState()
end

-- Returns how many steps, and the names of criteria it found no place for.
function S:Build(id)
    local achs = {}
    achSet(id, achs, 0)
    local out, seenQ, seenId, missing = {}, {}, {}, {}
    for a in pairs(achs) do
        local ok, err = pcall(stepsFor, a, out, seenQ, seenId, missing)
        if not ok and ns.Print then ns:Print("Story steps failed: " .. tostring(err)) end
    end
    -- steps for quests the guide already routes stay with the guide's step
    local guide = {}
    for _, t in ipairs(ns.Tasks) do
        if not t.story and not t.extra then
            if type(t.q) == "number" then guide[t.q] = true end
            for _, q in ipairs(type(t.chain) == "table" and t.chain or {}) do guide[q] = true end
        end
    end
    local list = {}
    for _, t in ipairs(out) do
        if not (t.q and guide[t.q]) then
            if ns.cdb then ns.cdb.include[t.id] = true end
            list[#list + 1] = t
        end
    end
    built = #list > 0 and id or nil
    self:Install(list)
    return #list, missing
end

function S:Clear()
    if not built then return end
    built = nil
    self:Install(nil)
end

-- Follow the chain while it's being routed (one rebuild per burst of events).
local pending = false
local function rebuild()
    pending = false
    local solo = ns.cdb and ns.cdb.solo
    if not solo then S:Clear() return end
    local has = false
    for _, t in ipairs(ns.Tasks) do
        if not t.story and t.pts and ns:ResolveAch(t.ach) == solo then has = true break end
    end
    if has and not built then return end -- the guide has its own steps for it
    S:Build(solo)
    ns:Dirty("story")
end
function S:Schedule(delay)
    if pending then return end
    pending = true
    C_Timer.After(delay or 1, rebuild)
end

-- A quest's objectives move on without it being accepted or turned in
-- ("Meet Halduron" becomes "Meet Liadrin outside Silvermoon"). Steps for
-- quests in your log follow along: new text and the game's new marker.
local refreshAt = 0
local function refreshInLog()
    if not built then return end
    local changed = false
    for _, t in ipairs(ns.Tasks) do
        if t.story and t.q and onQuest(t.q) then
            local tldr = logText(t.q, t.name)
            local p = t.pts and t.pts[1]
            -- (an and/or expression would keep only the map, not x and y)
            local map, x, y
            if ns.ChainQuestPointNow then map, x, y = ns.ChainQuestPointNow(t.q) end
            if not map then map, x, y = ns.ChainQuestPoint(t.q) end
            -- (a marker without x/y, e.g. on a continent map, is no place to send you)
            if p and map and x and y and (map ~= p[1] or math.abs(x - (p[2] or 0)) > 0.3 or math.abs(y - (p[3] or 0)) > 0.3) then
                p[1], p[2], p[3] = map, x, y
                local stop = ns:StopForMap(map)
                t.stop, t.extraMap = stop and stop.key or t.stop, map
                changed = true
            end
            if tldr ~= t.tldr then
                t.tldr = tldr
                if p then p[4] = tldr end
                changed = true
            end
        end
    end
    if changed then
        ns:InvalidateState()
        ns:Dirty("story")
    end
end
local function queueRefresh()
    local now = GetTime()
    if now < refreshAt then return end
    refreshAt = now + 0.5
    C_Timer.After(0.5, refreshInLog)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, ev, arg)
    if ev == "PLAYER_LOGIN" then
        if ns.Off and ns.Off() then return end
        for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "ACHIEVEMENT_EARNED", "QUEST_DATA_LOAD_RESULT", "QUEST_LOG_UPDATE", "QUEST_POI_UPDATE" }) do
            pcall(f.RegisterEvent, f, e)
        end
        -- routed alone before a /reload: build its steps again
        C_Timer.After(4, function() if ns.cdb and ns.cdb.solo then rebuild() end end)
        return
    end
    if ev == "QUEST_LOG_UPDATE" or ev == "QUEST_POI_UPDATE" then
        if built then queueRefresh() end
        return
    end
    if ev == "QUEST_DATA_LOAD_RESULT" and not asked[arg] then return end
    if built then S:Schedule(ev == "QUEST_DATA_LOAD_RESULT" and 0.5 or 1) end
end)
