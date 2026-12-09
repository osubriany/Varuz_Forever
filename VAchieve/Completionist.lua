-------------------------------------------------------------------------------
-- VAchieve Completionist mode
--
-- When on (Options, the "Completionist" toggle above Up Next, or
-- /va completionist), the route also takes in:
--   * every quest in your log that has a place on the map (its objective area,
--     or where to turn it in once it's done)
--   * every world quest that's up in the route's zones (and the zone you're in)
-- They become ordinary route steps, so the optimizer weaves them in with the
-- achievement steps. Quests a guide step already covers (storylines, dailies,
-- world quests the guide knows) aren't added twice.
-------------------------------------------------------------------------------
local _, varuz = ...
local CreateFrame, C_Timer = varuz.PerfScope("VAchieve Completionist") -- timed under /varuz perf deep
local ns = varuz.VA
local X = {}
ns.Completionist = X

local floor = math.floor
local function isSecret(v) return ns.isSecret and ns.isSecret(v) or false end
local function num(v) return type(v) == "number" and not isSecret(v) and v or nil end
local function str(v) return type(v) == "string" and not isSecret(v) and v ~= "" and v or nil end

ns.KIND.logquest = {label = "QUEST", color = {1.00, 0.86, 0.25}, icon = "Interface\\Icons\\INV_Misc_Note_02", work = 120}
ns.KIND.wq = {label = "WORLD QUEST", color = {0.40, 0.75, 1.00}, icon = "Interface\\Icons\\INV_Misc_Spyglass_03", work = 150}

function X:On() return ns.db and ns.db.opts and ns.db.opts.completionist and true or false end

-- quests a guide step already routes
local function covered()
    local out = {}
    for _, t in ipairs(ns.Tasks) do
        if not t.extra then
            for _, k in ipairs({"wq", "quest", "q"}) do
                if type(t[k]) == "number" then out[t[k]] = true end
            end
            for _, k in ipairs({"chain", "turnin", "pickup"}) do
                if type(t[k]) == "table" then
                    for _, id in ipairs(t[k]) do out[id] = true end
                end
            end
        end
    end
    return out
end

local function title(id)
    local n = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
    if not str(n) and C_TaskQuest and C_TaskQuest.GetQuestInfoByQuestID then
        local ok, t = pcall(C_TaskQuest.GetQuestInfoByQuestID, id)
        if ok then n = t end
    end
    return str(n)
end

local function stepFor(id, map, x, y, kind, name)
    local stop = ns:StopForMap(map)
    local t = {
        id = "cx_" .. id, extra = true, dynamic = true, kind = kind, name = name,
        pts = {{map, x, y, name}}, q = id, stop = stop and stop.key or nil, extraMap = map,
        note = "Completionist: " .. (kind == "wq" and "a world quest that's up now." or "a quest in your log."),
    }
    if kind == "wq" then
        t.wq = id
        t.tldr = ("World quest '%s'%s"):format(name, ns.ChainObjective(id))
    elseif C_QuestLog.IsComplete and C_QuestLog.IsComplete(id) then
        t.tldr = ("'%s' is done: turn it in."):format(name)
        t.ready = true
    else
        t.tldr = ("'%s'%s"):format(name, ns.ChainObjective(id))
    end
    return t
end

-- quests in your log with a place on the map
local function logSteps(skip, out, seen)
    if not (C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then return end
    local n = num(C_QuestLog.GetNumQuestLogEntries()) or 0
    for i = 1, n do
        local info = C_QuestLog.GetInfo(i)
        local id = type(info) == "table" and num(info.questID)
        if id and not info.isHeader and not info.isHidden and not skip[id] and not seen[id] then
            local isWQ = C_QuestLog.IsWorldQuest and C_QuestLog.IsWorldQuest(id)
            local base = GetQuestUiMapID and num(GetQuestUiMapID(id))
            local map, x, y = ns.ChainQuestPoint(id, base and {{base}} or nil)
            local name = title(id) or str(info.title)
            if map and name then
                seen[id] = true
                out[#out + 1] = stepFor(id, map, x, y, isWQ and "wq" or "logquest", name)
            end
        end
    end
end

-- world quests that are up: the route's zones and the one you're in
local function wqSteps(skip, out, seen)
    if not (C_TaskQuest and C_TaskQuest.GetQuestsOnMap) then return end
    local maps, mapSeen = {}, {}
    local function addMap(m) if m and not mapSeen[m] then mapSeen[m] = true maps[#maps + 1] = m end end
    addMap(C_Map.GetBestMapForUnit and num(C_Map.GetBestMapForUnit("player")))
    for _, s in ipairs(ns.Stops) do
        for _, m in ipairs(s.maps or {}) do addMap(num(m)) end
    end
    for _, m in ipairs(maps) do
        local ok, list = pcall(C_TaskQuest.GetQuestsOnMap, m)
        if ok and type(list) == "table" then
            for _, q in ipairs(list) do
                local id = num(q.questID or q.questId)
                if id and not skip[id] and not seen[id] and C_QuestLog.IsWorldQuest and C_QuestLog.IsWorldQuest(id)
                    and not C_QuestLog.IsQuestFlaggedCompleted(id) then
                    local x, y = num(q.x), num(q.y)
                    local qm = num(q.mapID) or m
                    local name = title(id)
                    if x and y and x > 0 and name then
                        seen[id] = true
                        out[#out + 1] = stepFor(id, qm, x * 100, y * 100, "wq", name)
                    end
                end
            end
        end
    end
end

-- A key for what's in the list, so quiet quest-log updates don't re-plan.
local function signature(list)
    local parts = {}
    for _, t in ipairs(list) do
        local p = t.pts[1]
        parts[#parts + 1] = t.id .. "@" .. p[1] .. ":" .. floor(p[2]) .. ":" .. floor(p[3]) .. (t.ready and "r" or "") .. t.tldr
    end
    table.sort(parts)
    return table.concat(parts, "|")
end

local lastSig = ""
function X:Rebuild(force)
    if ns.Off() or not ns.db then return end
    -- off, and none of its steps are in: nothing to do (a full re-index costs ~30 ms)
    if not self:On() then
        local any = false
        for _, t in ipairs(ns.Tasks) do if t.extra then any = true break end end
        if not any then lastSig = "" return end
    end
    local list = {}
    if self:On() then
        local skip, seen = covered(), {}
        pcall(logSteps, skip, list, seen)
        pcall(wqSteps, skip, list, seen)
    end
    local sig = signature(list)
    if sig == lastSig and not force then return end
    lastSig = sig
    -- out with the old ones, in with the new; every task keeps a correct index
    local kept = {}
    for _, t in ipairs(ns.Tasks) do
        if t.extra then ns.TaskById[t.id] = nil else kept[#kept + 1] = t end
    end
    wipe(ns.Tasks)
    for _, t in ipairs(kept) do ns.Tasks[#ns.Tasks + 1] = t end
    local now = {}
    for _, t in ipairs(list) do
        now[t.id] = true
        ns.Tasks[#ns.Tasks + 1] = t
    end
    -- a manual Done or Skip on a quest that has left (turned in, abandoned,
    -- expired) is forgotten, so the same daily or world quest starts clean
    if ns.cdb then
        for _, store in ipairs({ns.cdb.done, ns.cdb.skip, ns.cdb.sub}) do
            for k in pairs(store) do
                if type(k) == "string" and k:sub(1, 3) == "cx_" and not now[k] then store[k] = nil end
            end
        end
    end
    for i, t in ipairs(ns.Tasks) do
        t.index = i
        ns.TaskById[t.id] = t
    end
    ns:BuildConditional()
    ns:InvalidateState()
    ns:Dirty("completionist")
end

function X:Set(on)
    ns.db.opts.completionist = on and true or nil
    self:Rebuild(true)
    ns:Print(on and "Completionist on: quests in your log and world quests that are up join the route."
        or "Completionist off: achievement steps only.")
end

function X:Toggle() self:Set(not self:On()) end

-- One rebuild per burst of quest events; world quests change on their own,
-- so a slow tick too.
-- (quest data streams in constantly near quest givers: at most one every 5 s)
local pending, lastRun = false, 0
local function schedule(delay)
    if pending then return end
    pending = true
    local wait = math.max(delay or 1, 5 - (GetTime() - lastRun))
    C_Timer.After(wait, function()
        pending = false
        lastRun = GetTime()
        -- window closed: rebuild when it opens instead
        if not ns:InUse() then X.stale = true return end
        X:Rebuild()
    end)
end
X.Schedule = schedule

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, ev)
    if ev == "PLAYER_LOGIN" then
        if ns.Off() then return end
        for _, e in ipairs({"QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "QUEST_LOG_UPDATE",
            "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "QUEST_POI_UPDATE"}) do
            pcall(f.RegisterEvent, f, e)
        end
        -- (window closed: when it opens instead)
        C_Timer.After(3, function()
            if not ns:InUse() then X.stale = true return end
            X:Rebuild(true)
        end)
        C_Timer.NewTicker(60, function()
            if not X:On() then return end
            if not ns:InUse() then X.stale = true return end
            X:Rebuild()
        end)
        return
    end
    if X:On() then schedule(1) end
end)
