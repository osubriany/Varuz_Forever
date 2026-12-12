-------------------------------------------------------------------------------
-- VAchieve Core: saved state, completion detection, positions, events,
-- refresh loop, waypoint integration and slash commands.
-------------------------------------------------------------------------------
local ADDON, varuz = ...
local CreateFrame, C_Timer = varuz.PerfScope("VAchieve Core") -- timed under /varuz perf deep
varuz.VA = varuz.VA or {} -- VAchieve keeps its own table inside Varuz Forever
local ns = varuz.VA
ns.varuz = varuz
_G.VAchieve = ns

local floor, sqrt, max, min, abs = math.floor, math.sqrt, math.max, math.min, math.abs
local time, GetTime = time, GetTime

ns.ADDON = ADDON
ns.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\VAchieve\\media\\"
-- Off in /varuz (Achievements): the files still load, but nothing starts at login.
function ns.Off() return not (varuz.F and varuz.F("vachieve")) end

-------------------------------------------------------------------------------
-- Look and feel shared by UI and Arrow
-------------------------------------------------------------------------------
ns.C = {
    bg      = {0.045, 0.05, 0.065, 0.95},
    panel   = {0.085, 0.095, 0.12, 1},
    panel2  = {0.11, 0.125, 0.155, 1},
    border  = {0.19, 0.21, 0.26, 1},
    accent  = {0.25, 0.78, 0.95, 1},
    gold    = {1.0, 0.82, 0.30, 1},
    green   = {0.36, 0.90, 0.50, 1},
    red     = {0.95, 0.36, 0.36, 1},
    text    = {0.93, 0.95, 0.98, 1},
    dim     = {0.60, 0.64, 0.71, 1},
    faint   = {0.38, 0.41, 0.47, 1},
}
ns.FONT = "Fonts\\FRIZQT__.TTF"
ns.FONT_NARROW = "Fonts\\ARIALN.TTF"

ns.KIND = {
    rare     = {label = "RARE",     color = {1.00, 0.45, 0.30}, icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", work = 40},
    treasure = {label = "TREASURE", color = {1.00, 0.82, 0.30}, icon = "Interface\\Icons\\INV_Box_01", work = 12},
    lore     = {label = "LORE",     color = {0.55, 0.78, 1.00}, icon = "Interface\\Icons\\INV_Misc_Book_09", work = 10},
    moth     = {label = "MOTH",     color = {0.40, 0.95, 0.85}, icon = "Interface\\Icons\\Spell_Nature_StarFall", work = 4},
    pet      = {label = "BATTLE PET", color = {0.55, 0.90, 0.55}, icon = "Interface\\Icons\\INV_Pet_BattlePetTraining", work = 60},
    glyph    = {label = "GLYPH",    color = {0.45, 0.85, 1.00}, icon = "Interface\\Icons\\Ability_Hunter_Pet_DragonHawk", work = 3},
    collect  = {label = "COLLECT",  color = {0.95, 0.75, 0.55}, icon = "Interface\\Icons\\INV_Misc_Bag_10", work = 20},
    achv     = {label = "ACHIEVEMENT", color = {1.00, 0.82, 0.30}, icon = "Interface\\Icons\\Achievement_General", work = 0},
    quest    = {label = "STORYLINE", color = {0.95, 0.85, 0.45}, icon = "Interface\\Icons\\INV_Misc_Note_01", work = 300},
    chain    = {label = "MULTI-STEP", color = {0.78, 0.60, 1.00}, icon = "Interface\\Icons\\INV_Misc_Map_01", work = 15},
    event    = {label = "EVENT",    color = {0.40, 0.92, 0.45}, icon = "Interface\\Icons\\Spell_Holy_BorrowedTime", work = 180},
    grind    = {label = "GRIND",    color = {0.70, 0.72, 0.78}, icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", work = 300},
    gated    = {label = "GATED",    color = {0.70, 0.72, 0.78}, icon = "Interface\\Icons\\INV_Misc_Key_03", work = 60},
    special  = {label = "SPECIAL",  color = {1.00, 0.50, 0.80}, icon = "Interface\\Icons\\Ability_Rogue_Sprint", work = 90},
}

-------------------------------------------------------------------------------
-- Saved variables
-------------------------------------------------------------------------------
local DEFAULTS = {
    ui = {shown = true, compact = false, combatMini = true, scale = 1, h = 480, tab = "route"},
    arrow = {shown = true, scale = 1, withWindow = true},
    minimap = {angle = 210, hide = false},
    fix = {},   -- learned waypoint corrections: [taskId] = {pointIndex, map, x, y}
    opts = {
        scope = "auto",       -- "auto" | stop key | "all"
        speed = 30,           -- average travel speed (yd/s) for planning
        arrive = 10,          -- yards that count as "arrived"
        snooze = 15,          -- minutes a skipped step stays hidden
        pin = true,           -- set Blizzard's map pin + supertrack
        tomtom = false,       -- also push to TomTom
        autoInteract = true,  -- loot/gossip at a point advances the step
        sound = true,
        lock = false,         -- keep current order, only drop finished steps
        hysteresis = true,    -- don't flip targets for tiny gains
        preyHelper = true,    -- Hunt Table panel: which targets you still need
        alarms = true,        -- raid-warning style alert when a needed timed step goes live
        autoLearn = false,    -- save corrected waypoints without asking
        autoQuest = true,     -- accept / hand in quests that are route steps
    },
}
local CHAR_DEFAULTS = {done = {}, skip = {}, sub = {}, include = {}, active = {}, weekly = {}, focus = {}, eta = {}, played = 0}

local function merge(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            merge(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

-------------------------------------------------------------------------------
-- Utilities
-------------------------------------------------------------------------------
local function norm(s)
    if not s then return "" end
    return (s:lower():gsub("[^%w]", ""))
end
ns.norm = norm

local function isSecret(v)
    return issecretvalue and issecretvalue(v) or false
end
ns.isSecret = isSecret

-- Midnight can hand addons "secret" numbers (e.g. in combat). Never do math on them.
function ns.PlayerSpeed()
    local v = GetUnitSpeed("player")
    if v == nil or isSecret(v) then return 0 end
    return v
end
function ns.PlayerFacing()
    local v = GetPlayerFacing()
    if v == nil or isSecret(v) then return nil end
    return v
end

function ns:Print(...)
    print("|cff40c8f0VAchieve|r:", ...)
end

function ns:Sound(kit)
    if self.db and self.db.opts.sound and SOUNDKIT and SOUNDKIT[kit] then
        PlaySound(SOUNDKIT[kit], "SFX")
    end
end

function ns.FormatTime(sec)
    if not sec or sec ~= sec then return "--" end
    sec = max(0, floor(sec + 0.5))
    if sec < 60 then return sec .. "s" end
    if sec < 3600 then return floor(sec / 60) .. "m " .. string.format("%02d", sec % 60) .. "s" end
    return floor(sec / 3600) .. "h " .. string.format("%02d", floor(sec / 60) % 60) .. "m"
end
function ns.FormatTimeShort(sec)
    if not sec or sec ~= sec then return "--" end
    sec = max(0, floor(sec + 0.5))
    if sec < 60 then return sec .. "s" end
    if sec < 3600 then return floor(sec / 60 + 0.5) .. "m" end
    return string.format("%.1fh", sec / 3600)
end
function ns.FormatDist(yd)
    if not yd then return "?" end
    if yd >= 10000 then return string.format("%.1fk yd", yd / 1000) end
    return floor(yd + 0.5) .. " yd"
end

-------------------------------------------------------------------------------
-- Stops and tasks index
-------------------------------------------------------------------------------
ns.StopByKey, ns.TaskById, ns.MapToStop = {}, {}, {}
for i, s in ipairs(ns.Stops) do
    s.index = i
    ns.StopByKey[s.key] = s
    for _, m in ipairs(s.maps) do ns.MapToStop[m] = s end
end

-- Merge HandyNotes-derived nodes (DataExtra.lua) for any achievement criteria
-- the hand-written guide steps don't already cover.
do
    local covered = {}
    for _, t in ipairs(ns.Tasks) do
        if type(t.ach) == "number" then
            local cs = type(t.crit) == "table" and t.crit or {t.crit}
            for _, c in ipairs(cs) do
                if type(c) == "number" then covered[t.ach .. ":" .. c] = true end
            end
        end
    end
    local KINDMAP = {
        Rare = "rare", RareElite = "rare", Treasure = "treasure",
        LoreObject = "lore", StudentOfHissstory = "lore", MoreThanJustThierRoots = "lore", HonoredDead = "lore",
        SkyridingGlyph = "glyph", CurseSurge = "event", BattlePet = "pet",
    }
    local SKIP = {Class = true, NPC = true}
    for _, n in ipairs(ns.ExtraNodes or {}) do
        local map, x, y, ach, crit, q, cls, name = n[1], n[2], n[3], n[4], n[5], n[6], n[7], n[8]
        name = name:gsub("%s*<.->", ""):gsub("^%[%[.*", "")
        if cls == "MoreThanJustThierRoots" then
            local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
            local zone = info and info.name
            name = zone and ("Haranir root in " .. zone) or "Haranir root"
        end
        local stop = ns.MapToStop[map]
        local key = ach .. ":" .. crit
        if stop and not covered[key] and not SKIP[cls] then
            covered[key] = true
            local kind = KINDMAP[cls] or "collect"
            local tldr
            if kind == "rare" then tldr = "Kill the rare " .. name .. "."
            elseif kind == "treasure" then tldr = "Loot " .. name .. "."
            elseif kind == "lore" then tldr = "Read " .. name .. "."
            elseif kind == "glyph" then tldr = "Fly through the skyriding glyph at " .. name .. "."
            elseif kind == "event" then tldr = "Kill " .. name .. " (event boss)."
            elseif kind == "pet" then tldr = "Find a wild " .. name .. " here and capture it in a pet battle."
            else tldr = "Find " .. name .. "." end
            local t = {
                id = "hn_" .. key, stop = stop.key, kind = kind, name = name, tldr = tldr,
                pts = {{map, x, y}}, ach = ach, crit = crit, auto = true,
            }
            if q and q > 0 then t.q = q end
            if kind == "rare" or kind == "event" then t.vig = name end
            if kind == "event" then t.route = false end -- only routed while it's up
            ns.Tasks[#ns.Tasks + 1] = t
        end
    end
end

for i, t in ipairs(ns.Tasks) do
    t.index = i
    ns.TaskById[t.id] = t
end

-- A map's zone name ("Mount Hyjal"), for steps the arrow can't reach.
local mapNames = {}
function ns.MapName(mapID)
    if not mapID then return nil end
    local n = mapNames[mapID]
    if n == nil then
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
        n = info and info.name or false
        mapNames[mapID] = n
    end
    return n or nil
end

-- "Mount Hyjal (Kalimdor)": the zone and, when it's elsewhere, its continent
function ns.WhereText(mapID)
    local zone = ns.MapName(mapID)
    if not zone then return nil end
    local guard, m = 0, mapID
    while m and guard < 8 do
        local info = C_Map.GetMapInfo(m)
        if not info then break end
        if info.mapType == (Enum.UIMapType and Enum.UIMapType.Continent or 2) then
            if info.name ~= zone then return zone .. " (" .. info.name .. ")" end
            break
        end
        m, guard = info.parentMapID, guard + 1
    end
    return zone
end

function ns:StopForMap(mapID)
    local guard = 0
    while mapID and mapID > 0 and guard < 8 do
        if self.MapToStop[mapID] then return self.MapToStop[mapID] end
        local info = C_Map.GetMapInfo(mapID)
        mapID = info and info.parentMapID
        guard = guard + 1
    end
end

-------------------------------------------------------------------------------
-- Achievement resolution (IDs or names -> IDs, criteria lookups)
-------------------------------------------------------------------------------
local achIndex, achCache = nil, {}

local function buildAchIndex()
    achIndex = {}
    local cats = GetCategoryList and GetCategoryList() or {}
    for _, cat in ipairs(cats) do
        local num = GetCategoryNumAchievements(cat, true) or 0
        for i = 1, num do
            local id, name = GetAchievementInfo(cat, i)
            if id and name then
                local k = norm(name)
                if not achIndex[k] then achIndex[k] = id end
            end
        end
    end
end

function ns:ResolveAch(ref)
    if type(ref) == "number" then return ref end
    if type(ref) ~= "string" then return nil end
    local c = achCache[ref]
    if c ~= nil then return c or nil end
    if not achIndex then buildAchIndex() end
    local id = achIndex[norm(ref)]
    achCache[ref] = id or false
    return id
end

-- returns true / false, or nil when the criteria can't be found
local critIndex = {}
local function critDone(achID, c)
    if type(c) == "number" then
        local ok, str, _, completed = pcall(GetAchievementCriteriaInfoByID, achID, c)
        if ok and str then return completed and true or false end
        return nil
    end
    -- a criteria named in text: find its index once, then read only that one
    local key = achID .. ":" .. c
    local idx = critIndex[key]
    if idx then
        local _, _, completed = GetAchievementCriteriaInfo(achID, idx)
        return completed and true or false
    end
    if idx == false then return nil end
    local target = norm(c)
    local n = GetAchievementNumCriteria(achID) or 0
    for i = 1, n do
        local str, _, completed = GetAchievementCriteriaInfo(achID, i)
        if str and norm(str):find(target, 1, true) then
            critIndex[key] = i
            return completed and true or false
        end
    end
    if n > 0 then critIndex[key] = false end
    return nil
end

-- Achievement progress: cur, total, completed, name
function ns:AchProgress(ref)
    local id = self:ResolveAch(ref)
    if not id then return end
    local _, name, _, completed = GetAchievementInfo(id)
    local n = GetAchievementNumCriteria(id) or 0
    if n == 1 then
        local _, _, done, q, req = GetAchievementCriteriaInfo(id, 1)
        if req and req > 1 then return q or 0, req, completed, name end
        return done and 1 or 0, 1, completed, name
    end
    local d = 0
    for i = 1, n do
        local _, _, done = GetAchievementCriteriaInfo(id, i)
        if done then d = d + 1 end
    end
    return d, n, completed, name
end

-------------------------------------------------------------------------------
-- Task state
-------------------------------------------------------------------------------
local stateCache = {}
local zoneCache = {}
-- TaskState answers, kept for one frame: a window refresh asks about every
-- step several times over (scope, strip, Ongoing tab)
local tsMemo, tsFrame = {}, -1
function ns:InvalidateState() wipe(stateCache) wipe(tsMemo) end
-- the per-zone checklist rows only change when achievements/criteria are earned
function ns:InvalidateZoneAch() wipe(zoneCache) end

-- Every unfinished achievement in a zone's achievement category that no step
-- covers yet. Shown as checklist rows so nothing in the zone is invisible.
function ns:ZoneAchievements(stop)
    if not stop or not stop.cats then return {} end
    local cached = zoneCache[stop.key]
    -- earning anything clears this (InvalidateZoneAch), so it can live long:
    -- rebuilding it walks every achievement category (~90 ms)
    if cached and GetTime() - (cached.at or 0) < 900 then return cached end
    local want = {}
    for _, n in ipairs(stop.cats) do want[norm(n)] = true end
    local covered = {}
    for _, t in ipairs(self.Tasks) do
        local id = self:ResolveAch(t.ach)
        -- "partial" steps only cover some criteria: keep the achievement listed too
        if id and not t.partial then covered[id] = true end
    end
    local out = {}
    local notes = self.AchNotes or {}
    local function addAch(id, name, desc, icon)
        covered[id] = true
        out[#out + 1] = {
            id = "ach_" .. id, stop = stop.key, kind = "achv", name = name,
            tldr = notes[id] or ((desc and desc ~= "") and desc or name),
            note = notes[id] and desc or nil, ach = id, icon = icon, dynamic = true,
        }
    end
    -- explicit achievement IDs first (from the Simple Armory missing list)
    for _, id in ipairs(stop.achs or {}) do
        if not covered[id] then
            local _, name, _, completed, _, _, _, desc, _, icon = GetAchievementInfo(id)
            if name and not completed then addAch(id, name, desc, icon) end
        end
    end
    for _, cat in ipairs(GetCategoryList and GetCategoryList() or {}) do
        local title = GetCategoryInfo(cat)
        if title and want[norm(title)] then
            local num = GetCategoryNumAchievements(cat, true) or 0
            for i = 1, num do
                local id, name, _, completed, _, _, _, desc, _, icon = GetAchievementInfo(cat, i)
                if id and not completed and not covered[id] then
                    addAch(id, name, desc, icon)
                end
            end
        end
    end
    out.at = GetTime()
    zoneCache[stop.key] = out
    return out
end

-- Can the game tell us this task is finished?
function ns:IsTrackable(t)
    if t.q then return true end
    local id = self:ResolveAch(t.ach)
    if not id then return false end
    if not t.crit then return true end
    local c = type(t.crit) == "table" and t.crit[1] or t.crit
    return critDone(id, c) ~= nil
end

-- How long a manual "Done" is trusted when the achievement says otherwise
local MANUAL_GRACE = 30 * 60

-- What the achievement itself says: true / false, or nil if it can't tell
local function gameSaysDone(self, t)
    local id = self:ResolveAch(t.ach)
    if not id then return nil end
    local _, _, _, completed = GetAchievementInfo(id)
    if completed then return true end
    if not t.crit then return nil end
    if type(t.crit) == "table" then
        local all, known = true, false
        for _, c in ipairs(t.crit) do
            local d = critDone(id, c)
            if d ~= nil then known = true end
            if not d then all = false end
        end
        if not known then return nil end
        return all
    end
    return critDone(id, t.crit)
end

local function computeDone(self, t)
    local manual = self.cdb.done[t.id]
    -- The achievement criteria is the source of truth whenever it's readable.
    local game = gameSaysDone(self, t)
    if game == true then return true end
    if game == false then
        -- game says not done: only honour a recent manual mark (e.g. the
        -- criteria hasn't updated yet). Old marks expire, so mistakes heal.
        return type(manual) == "number" and (time() - manual) < MANUAL_GRACE or false
    end
    -- No readable criteria: fall back to manual marks, then hidden quests.
    if manual then return true end
    if t.q and C_QuestLog.IsQuestFlaggedCompleted(t.q) then return true end
    -- warband collectibles (Glowing Moths): one picked up on any of your
    -- characters counts for the achievement, so it's done here too
    if t.q and t.acct and C_QuestLog.IsQuestFlaggedCompletedOnAccount
        and C_QuestLog.IsQuestFlaggedCompletedOnAccount(t.q) then return true end
    return false
end

function ns:IsDone(t)
    local v = stateCache[t.id]
    if v == nil then
        v = computeDone(self, t)
        stateCache[t.id] = v
    end
    return v
end

function ns:Sub(t)
    local s = self.cdb.sub[t.id] or 1
    if not t.pts then return 1 end
    if s > #t.pts then s = #t.pts end
    return s
end

function ns:RenownOK(t)
    if not t.renown then return true end
    if not (C_MajorFactions and C_MajorFactions.GetCurrentRenownLevel) then return true end
    local ok, lvl = pcall(C_MajorFactions.GetCurrentRenownLevel, t.renown[1])
    if not ok or not lvl then return true end
    return lvl >= t.renown[2]
end

-- t.after: quest ID (or list) that must be turned in first, e.g. the
-- campaign chapter that makes an NPC show up. Not done yet = locked.
function ns:AfterOK(t)
    if not t.after then return true end
    -- a storyline you've already started is past its gate
    if t.chain and t.chainStarted then return true end
    local list = type(t.after) == "table" and t.after or {t.after}
    for _, id in ipairs(list) do
        if not C_QuestLog.IsQuestFlaggedCompleted(id) then return false, id end
    end
    return true
end

-- The first unfinished objective of a quest in your log, as ": 0/1 Ruma found."
function ns.ChainObjective(id)
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, id)
    if ok and type(list) == "table" then
        for _, o in ipairs(list) do
            if type(o) == "table" and not o.finished and type(o.text) == "string" and not isSecret(o.text) and o.text ~= "" then
                return ": " .. o.text .. "."
            end
        end
    end
    return ". Follow its objectives."
end

-- Where a quest in your log is (its objective area, or its turn-in once done),
-- in map percent: the game's waypoint first, then its map marker on the map
-- you're on or the storyline's map.
local pointCache = {}
function ns.ChainQuestPoint(id, basePts)
    -- asked for often (every route check): reuse an answer for 5 seconds
    local c = pointCache[id]
    if c and GetTime() - c.at < 5 then return c.map, c.x, c.y end
    local map, x, y = ns.ChainQuestPointNow(id, basePts)
    pointCache[id] = {at = GetTime(), map = map, x = x, y = y}
    return map, x, y
end
-- The game's quest markers on a map, read once per map every 2 seconds and
-- shared by every quest asked about: [questID] = {x, y} in map percent.
local mapQuests = {}
local function questsOnMap(map)
    local c = mapQuests[map]
    if c and GetTime() - c.at < 2 then return c.q end
    local q = {}
    if C_QuestLog.GetQuestsOnMap then
        local ok, list = pcall(C_QuestLog.GetQuestsOnMap, map)
        if ok and type(list) == "table" then
            for _, e in ipairs(list) do
                local qid = e.questID
                if type(qid) == "number" and not isSecret(qid) and type(e.x) == "number" and not isSecret(e.x) and e.x > 0 then
                    q[qid] = {e.x * 100, e.y * 100}
                end
            end
        end
    end
    mapQuests[map] = {at = GetTime(), q = q}
    return q
end

function ns.ChainQuestPointNow(id, basePts)
    -- the quest's own target first: its marker (objective area, or the turn-in
    -- once done) on the quest's zone map. The game's "next waypoint" is only the
    -- next hop on its travel path (a city exit, a portal), not where the quest is.
    local qmap = GetQuestUiMapID and GetQuestUiMapID(id)
    if type(qmap) == "number" and not isSecret(qmap) and qmap > 0 then
        local q = questsOnMap(qmap)[id]
        if q then return qmap, q[1], q[2] end
    end
    local maps = {}
    local here = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if here and not isSecret(here) then maps[#maps + 1] = here end
    local base = type(basePts) == "table" and type(basePts[1]) == "table" and basePts[1][1]
    if base then maps[#maps + 1] = base end
    for _, map in ipairs(maps) do
        local q = questsOnMap(map)[id]
        if q then return map, q[1], q[2] end
        if C_TaskQuest and C_TaskQuest.GetQuestLocation then
            local ok, x, y = pcall(C_TaskQuest.GetQuestLocation, id, map)
            if ok and type(x) == "number" and not isSecret(x) and x > 0 then return map, x * 100, y * 100 end
        end
    end
    -- no marker anywhere we looked: the game's next hop is better than nothing
    if C_QuestLog.GetNextWaypoint then
        local ok, m, wx, wy = pcall(C_QuestLog.GetNextWaypoint, id)
        if ok and m and wx and wy and not isSecret(m) and not isSecret(wx) then return m, wx * 100, wy * 100 end
    end
    return nil
end

-- the game's hint for the way there ("Take the portal to ..."), or nil
function ns.ChainQuestVia(id)
    if not C_QuestLog.GetNextWaypointText then return nil end
    local ok, txt = pcall(C_QuestLog.GetNextWaypointText, id)
    if ok and type(txt) == "string" and not isSecret(txt) and txt ~= "" then return txt end
end

-- t.chain = {questIDs in order}: a storyline. The step follows the part you're
-- on: once any part is turned in (or in your log) the gate is behind you,
-- and the text and arrow point at the current part instead of the first.
function ns:ChainStep(t)
    if not t.chain then return end
    t.baseTldr = t.baseTldr or t.tldr
    t.basePts = t.basePts or t.pts
    local n, cur, inLog, started = #t.chain, nil, false, false
    for i, id in ipairs(t.chain) do
        local done = C_QuestLog.IsQuestFlaggedCompleted(id)
        local on = C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id)
        if done or on then started = true end
        if on then cur, inLog = i, true break end
        if not done and not cur then cur = i end
    end
    t.chainStarted = started
    if not cur or (cur == 1 and not inLog) then
        t.tldr, t.pts = t.baseTldr, t.basePts
        return
    end
    local id = t.chain[cur]
    local name = (C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)) or ("quest " .. id)
    if inLog then
        local complete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(id)
        if complete then
            t.tldr = ("'%s' (part %d of %d) is done: turn it in."):format(name, cur, n)
        else
            t.tldr = ("In your quest log: '%s' (part %d of %d)%s"):format(name, cur, n, ns.ChainObjective(id))
        end
        local map, x, y = ns.ChainQuestPoint(id, t.basePts)
        if map then
            t.pts = {{map, x, y, ("'%s'"):format(name)}}
        else
            -- no marker from the game yet: the camp stays as the point, but the
            -- text says the quest log has the way (the camp itself has nothing to do)
            t.pts = t.basePts
            t.tldr = t.tldr .. " Your quest log (L) shows where to go; the arrow is only the storyline's camp."
        end
    else
        local prev = t.chain[cur - 1]
        local prevName = prev and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(prev)
        t.tldr = ("Next: pick up '%s' (part %d of %d)%s."):format(name, cur, n,
            prevName and (", offered after '" .. prevName .. "'") or "")
        t.pts = t.basePts
    end
end

-- t.friend = {factionID, rank, "Rank name"}: a friendship reputation (like
-- Captain Tokka) must reach this rank first.
function ns:FriendRank(factionID)
    local f = C_GossipInfo and C_GossipInfo.GetFriendshipReputationRanks
    if not f then return nil end
    local ok, r = pcall(f, factionID)
    if not ok or type(r) ~= "table" or isSecret(r.currentLevel) then return nil end
    return r.currentLevel, r.maxLevel
end
function ns:FriendOK(t)
    if not t.friend then return true end
    local lvl = self:FriendRank(t.friend[1])
    if not lvl then return true end
    return lvl >= t.friend[2], lvl
end

function ns:IsSnoozed(t)
    local until_ = self.cdb.skip[t.id]
    if until_ and until_ > time() then
        if self:IsSpotted(t) then return false end
        return true
    end
    return false
end

-- Vignettes ("it's up right now")
ns.spotted = {}
function ns:ScanVignettes()
    wipe(self.spotted)
    if not (C_VignetteInfo and C_VignetteInfo.GetVignettes) then return end
    local ok, list = pcall(C_VignetteInfo.GetVignettes)
    if not ok or not list then return end
    for _, guid in ipairs(list) do
        local ok2, info = pcall(C_VignetteInfo.GetVignetteInfo, guid)
        if ok2 and info and info.name and not isSecret(info.name) then
            self.spotted[norm(info.name)] = true
        end
    end
end
function ns:IsSpotted(t)
    return t.vig and self.spotted[norm(t.vig)] or false
end

-- Area POIs (rotating Abundance caves etc.)
ns.poiActive = {}
function ns:ScanPOIs()
    wipe(self.poiActive)
    local seen = {}
    for _, t in ipairs(self.Tasks) do
        if t.poi and not seen[t.poi[1]] then
            seen[t.poi[1]] = true
            local m = t.poi[1]
            for _, fn in ipairs({"GetAreaPOIForMap", "GetEventsForMap"}) do
                local f = C_AreaPoiInfo and C_AreaPoiInfo[fn]
                if f then
                    local ok, ids = pcall(f, m)
                    if ok and type(ids) == "table" then
                        for _, id in ipairs(ids) do self.poiActive[id] = true end
                    end
                end
            end
        end
    end
end

function ns:IsActive(t)
    if t.poi and self.poiActive[t.poi[2]] then return true end
    if self:IsSpotted(t) then return true end
    local a = self.cdb.active[t.id]
    return a and a > time() or false
end

-------------------------------------------------------------------------------
-- Quest / world-quest / item conditions
--   t.wq      world quest: available while it's up and not done today
--   t.quest   available while this quest is in your log and not finished
--   t.turnin  {ids}: available while any of these quests is ready to hand in
--   t.pickup  {ids}: available while none of these is in your log or done today
--   t.need    {[itemID] = count}: locked until you carry these
-------------------------------------------------------------------------------
local function onQuest(id)
    return C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id) or false
end
local function questReady(id)
    return onQuest(id) and C_QuestLog.IsComplete and C_QuestLog.IsComplete(id) or false
end
local function flagged(id) return C_QuestLog.IsQuestFlaggedCompleted(id) end

function ns:WorldQuestUp(id)
    if flagged(id) then return false end
    if onQuest(id) then return true end
    if C_TaskQuest and C_TaskQuest.IsActive then
        local ok, up = pcall(C_TaskQuest.IsActive, id)
        if ok and up then return true end
    end
    -- IsActive is mostly true only near the quest; time left is known map-wide
    if C_TaskQuest and C_TaskQuest.GetQuestTimeLeftSeconds then
        local ok, secs = pcall(C_TaskQuest.GetQuestTimeLeftSeconds, id)
        if ok and type(secs) == "number" and not isSecret(secs) and secs > 0 then return true end
    end
    return false
end

-- true / false when the task has a condition, nil when it has none
function ns:Available(t)
    if t.wq then return self:WorldQuestUp(t.wq) end
    if t.quest then return onQuest(t.quest) and not questReady(t.quest) end
    if t.turnin then
        for _, id in ipairs(t.turnin) do if questReady(id) then return true end end
        return false
    end
    if t.pickup then
        for _, id in ipairs(t.pickup) do
            if onQuest(id) or flagged(id) then return false end
        end
        return true
    end
    return nil
end

local function itemCount(id)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, true) or 0 end
    if GetItemCount then return GetItemCount(id, true) or 0 end
    return 0
end
ns.itemCount = itemCount

function ns:HasItems(t)
    if t.mix and self.MixReady then return self:MixReady(t) end
    if not t.need then return true end
    for id, n in pairs(t.need) do
        if itemCount(id) < n then return false end
    end
    return true
end

-- Why a task is (not) in the route. Returns state string.
--  "done" "snoozed" "locked" "waiting" "nopos" "route"
local taskStateNow
function ns:TaskState(t)
    local now = GetTime()
    if now ~= tsFrame then wipe(tsMemo) tsFrame = now end
    local v = tsMemo[t.id]
    if v == nil then
        v = taskStateNow(self, t)
        tsMemo[t.id] = v
    end
    return v
end
function ns:ForgetTaskState(id) tsMemo[id] = nil end

taskStateNow = function(self, t)
    if self:IsDone(t) then return "done" end
    if self:IsSnoozed(t) then return "snoozed" end
    if t.chain then self:ChainStep(t) end
    if not t.pts then return "nopos" end
    if not self:AfterOK(t) or not self:FriendOK(t) then return "locked" end
    if t.gate and not t.gate(self, t) then return "waiting" end
    local av = self:Available(t)
    if av == false then return "waiting" end
    if t.need and not self:HasItems(t) then return "locked" end
    if av == true then return "route" end
    local included = self.cdb.include[t.id]
    if self:IsActive(t) then return "route" end
    if included then return "route" end
    if not self:RenownOK(t) then return "locked" end
    if t.route == false then return "waiting" end
    if t.poi then return "waiting" end
    return "route"
end

function ns:IsUrgent(t)
    if t.urgent and self:Available(t) then return true end
    return self:IsActive(t)
end

-- Sub-steps tied to a quest objective (5th field of a point) advance by
-- themselves the moment that objective completes.
function ns:QuestObjectiveDone(t, idx)
    local q = t.wq or t.quest
    if not q or not C_QuestLog.GetQuestObjectives then return nil end
    local objs = C_QuestLog.GetQuestObjectives(q)
    local o = objs and objs[idx]
    if not o then return nil end
    return o.finished and true or false
end

function ns:SyncObjectives(t)
    if not t or not t.pts or not (t.wq or t.quest) then return end
    -- the quest log is the truth: first point whose objective isn't finished
    -- (this also resets yesterday's progress when a daily/WQ comes back)
    local s = 1
    while s < #t.pts do
        local idx = t.pts[s][5]
        if not idx or self:QuestObjectiveDone(t, idx) ~= true then break end
        s = s + 1
    end
    if not t.pts[1][5] then s = self:Sub(t) end -- no objective data: leave as is
    local moved = s ~= self:Sub(t)
    if moved then
        self.cdb.sub[t.id] = s
        self.arrived = nil
        self:Sound("MAP_PING")
        self:Dirty("objective")
    end
end

-------------------------------------------------------------------------------
-- Positions (world yards via C_Map)
-------------------------------------------------------------------------------
local posCache = {}
function ns:WorldPos(map, x, y)
    if type(map) ~= "number" then return nil end -- named map not resolved yet
    if type(x) ~= "number" or type(y) ~= "number" then return nil end -- a map with no spot on it
    local key = map * 100000000 + floor(x * 100) * 10000 + floor(y * 100)
    local c = posCache[key]
    if c ~= nil then return c or nil end
    local ok, cont, v = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x / 100, y / 100))
    if ok and cont and v then
        local wx, wy = v:GetXY()
        c = {cont, wx, wy}
    else
        c = false
    end
    posCache[key] = c
    return c or nil
end

function ns:PointPos(p) return p and self:WorldPos(p[1], p[2], p[3]) end

-- Travel hops: a step in another world (Voidstorm from Quel'Thalas) has no
-- straight line to it. The game's own navigation routes what it super-tracks
-- (VAchieve's map pin on the step, or the step's quest) through portals and
-- boats; the arrow and the card follow its next stop. This list is only the
-- fallback when the game has no route (map pin option off, something else
-- super-tracked):
--   to    the zone (and everything inside it) the door leads to
--   map, x, y, text   the door
ns.TRAVEL = {
    { to = 2405, map = 2393, x = 35.28, y = 65.65,
        text = "Take the Voidstorm portal in Silvermoon (west side, above the Gardens of Remembrance)." },
    -- (after the Harandar campaign; guides disagree on the spot, check in game)
    { to = 2413, map = 2393, x = 36.87, y = 68.22,
        text = "Take the Harandar portal in Silvermoon's Gardens of Remembrance." },
}
-- the door to take for step point p, as a point {map, x, y, text}; nil when
-- the step is reachable from here (or nothing is known)
local gameHop = { hop = true, game = true }
function ns:TravelHop(p)
    local ppos, pmap = self:PlayerPos()
    local tpos = self:PointPos(p)
    if not (ppos and tpos) or ppos[1] == tpos[1] then return nil end
    -- the game's next stop, while it's routing to our step (our pin, or the
    -- step's quest)
    local t = self:Current()
    local ST = C_SuperTrack
    local ours = ST and ((self.pinOwned and ST.IsSuperTrackingUserWaypoint and ST.IsSuperTrackingUserWaypoint())
        or (t and t.q and ST.GetSuperTrackedQuestID and ST.GetSuperTrackedQuestID() == t.q))
    local nextStop = (ST and ST.GetNextWaypointForMap) or (C_Navigation and C_Navigation.GetNextWaypointForMap)
    if ours and nextStop and pmap then
        local ok, x, y, text = pcall(nextStop, pmap)
        if ok and type(x) == "number" and type(y) == "number" and not isSecret(x) and not isSecret(y) then
            gameHop[1], gameHop[2], gameHop[3] = pmap, x * 100, y * 100
            gameHop[4] = (type(text) == "string" and not isSecret(text) and text ~= "") and text or "Next stop on the game's route."
            local hpos = self:PointPos(gameHop)
            if hpos and hpos[1] == ppos[1] then return gameHop end
        end
    end
    for _, h in ipairs(self.TRAVEL) do
        local door = self:WorldPos(h.map, h.x, h.y)
        local dest = self:WorldPos(h.to, 50, 50)
        if door and dest and door[1] == ppos[1] and dest[1] == tpos[1] then
            h.pt = h.pt or { h.map, h.x, h.y, h.text, hop = true }
            return h.pt
        end
    end
end
-- where to point you for step point p: the door on the way, else p itself
function ns:NavPoint(p)
    return (p and self:TravelHop(p)) or p
end

local ppFrame, ppPos, ppMap, ppX, ppY = -1
function ns:PlayerPos()
    local now = GetTime()
    if now == ppFrame then return ppPos, ppMap, ppX, ppY end
    ppFrame = now
    ppPos, ppMap, ppX, ppY = self:PlayerPosRaw()
    return ppPos, ppMap, ppX, ppY
end

function ns:PlayerPosRaw()
    local map = C_Map.GetBestMapForUnit("player")
    if not map then return nil end
    local p = C_Map.GetPlayerMapPosition(map, "player")
    if not p then return nil, map end
    local x, y = p:GetXY()
    if not x or isSecret(x) then return nil, map end
    local ok, cont, v = pcall(C_Map.GetWorldPosFromMapPos, map, p)
    if not ok or not cont or not v then return nil, map end
    local wx, wy = v:GetXY()
    return {cont, wx, wy}, map, x * 100, y * 100
end

function ns.Dist(a, b)
    if not a or not b or a[1] ~= b[1] then return nil end
    local dx, dy = a[2] - b[2], a[3] - b[3]
    return sqrt(dx * dx + dy * dy)
end

-- Bearing from a to b, radians counter-clockwise from north (matches GetPlayerFacing)
function ns.Bearing(a, b)
    return math.atan2(b[3] - a[3], b[2] - a[2])
end

-- Points a..b of a "free" block get permuted into the shortest order once.
local function permute(arr, n, fn)
    local c = {}
    for i = 1, n do c[i] = 1 end
    fn(arr)
    local i = 1
    while i <= n do
        if c[i] < i then
            if i % 2 == 1 then arr[1], arr[i] = arr[i], arr[1]
            else arr[c[i]], arr[i] = arr[i], arr[c[i]] end
            fn(arr)
            c[i] = c[i] + 1
            i = 1
        else
            c[i] = 1
            i = i + 1
        end
    end
end

-- Points may name a sub-zone instead of a map ID (e.g. a crypt); resolve
-- those against the stop's maps once the map API is ready.
function ns:ResolveNamedMaps()
    -- faction-specific starting points (e.g. Lorewalking in Stormwind vs Orgrimmar)
    if UnitFactionGroup and UnitFactionGroup("player") == "Horde" then
        for _, t in ipairs(self.Tasks) do
            if t.ptsHorde then t.pts = t.ptsHorde; t.ptsHorde = nil end
        end
    end
    local cache = {}
    local function find(name, stop)
        if cache[name] ~= nil then return cache[name] or nil end
        local want = norm(name)
        -- search the stop's maps, then one level up (sibling zones like Silvermoon)
        local roots, seen = {}, {}
        for _, m in ipairs(stop and stop.maps or {}) do
            if not seen[m] then seen[m] = true; roots[#roots + 1] = m end
        end
        for _, m in ipairs(stop and stop.maps or {}) do
            local info = C_Map.GetMapInfo(m)
            local p = info and info.parentMapID
            if p and p > 0 and not seen[p] then seen[p] = true; roots[#roots + 1] = p end
        end
        for _, root in ipairs(roots) do
            local rinfo = C_Map.GetMapInfo(root)
            if rinfo and rinfo.name and norm(rinfo.name) == want then cache[name] = root; return root end
            local ok, kids = pcall(C_Map.GetMapChildrenInfo, root, nil, true)
            if ok and kids then
                for _, info in ipairs(kids) do
                    if info.name and norm(info.name) == want then cache[name] = info.mapID; return info.mapID end
                end
            end
        end
        cache[name] = false
    end
    for _, t in ipairs(self.Tasks) do
        if t.pts then
            local kept = {}
            for _, p in ipairs(t.pts) do
                if type(p[1]) == "string" then
                    local id = find(p[1], self.StopByKey[t.stop])
                    if id then p[1] = id; kept[#kept + 1] = p end
                else
                    kept[#kept + 1] = p
                end
            end
            t.pts = #kept > 0 and kept or nil
        end
    end
end

function ns:SolveFreeBlocks()
    for _, t in ipairs(self.Tasks) do
        if t.free and t.pts and not t._freeSolved and self:Sub(t) <= t.free[1] then
            local a, b = t.free[1], t.free[2]
            local block = {}
            for i = a, b do block[#block + 1] = t.pts[i] end
            local before, after = t.pts[a - 1], t.pts[b + 1]
            local bestLen, best = math.huge, nil
            permute(block, #block, function(arr)
                local len, prev = 0, before and self:PointPos(before)
                for _, p in ipairs(arr) do
                    local pp = self:PointPos(p)
                    if prev and pp then len = len + (self.Dist(prev, pp) or 0) end
                    prev = pp
                end
                local ap = after and self:PointPos(after)
                if prev and ap then len = len + (self.Dist(prev, ap) or 0) end
                if len < bestLen then
                    bestLen = len
                    best = {}
                    for i, p in ipairs(arr) do best[i] = p end
                end
            end)
            if best then
                for i, p in ipairs(best) do t.pts[a + i - 1] = p end
            end
            t._freeSolved = true
        end
    end
end

-------------------------------------------------------------------------------
-- Scope: which stop are we routing?
-------------------------------------------------------------------------------
function ns:ActiveStop()
    local scope = self.db.opts.scope
    if scope ~= "auto" and scope ~= "all" then return self.StopByKey[scope] end
    if scope == "all" then return nil end
    local _, map = self:PlayerPos()
    local s = map and self:StopForMap(map)
    if s then return s end
    -- Not in a route zone: pick the stop whose hub is closest and still has work.
    -- (Asked several times per refresh: the answer is kept 5 seconds per map.)
    local now = GetTime()
    local ac = self._activeStopCache
    if ac and ac.map == map and now - ac.at < 5 then return ac.stop end
    local ppos = self:PlayerPos()
    local best, bestD
    local left = {}
    for _, t in ipairs(self.Tasks) do
        if t.stop and self:TaskState(t) == "route" then left[t.stop] = (left[t.stop] or 0) + 1 end
    end
    for _, st in ipairs(self.Stops) do
        if (left[st.key] or 0) > 0 and st.hub then
            local d = ppos and self.Dist(ppos, self:WorldPos(st.hub[1], st.hub[2], st.hub[3])) or (st.index * 1e6)
            d = d or (1e7 + st.index)
            if not bestD or d < bestD then best, bestD = st, d end
        end
    end
    best = best or self.Stops[1]
    self._activeStopCache = { map = map, at = now, stop = best }
    return best
end

function ns:ScopeLabel()
    local scope = self.db.opts.scope
    if scope == "all" then return "All zones" end
    local s = self:ActiveStop()
    if scope == "auto" then return "Auto: " .. (s and s.short or "?") end
    return s and s.name or "?"
end

-- the map you're on and the maps it sits in (zone, continent)
local function t_extraHere()
    local out = {}
    local m = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local guard = 0
    while type(m) == "number" and not isSecret(m) and m > 0 and guard < 8 do
        out[m] = true
        local info = C_Map.GetMapInfo(m)
        m = info and info.parentMapID
        guard = guard + 1
    end
    return out
end

-------------------------------------------------------------------------------
-- One achievement only (Alt-click in the achievement window): the route holds
-- just its steps, the steps of achievements it needs (a meta's criteria), and
-- the steps that turn in a quest one of them waits on. Re-plan goes back.
-------------------------------------------------------------------------------
local soloCache = { id = nil, set = nil, n = 0 }
local function soloAchs(id, out, depth)
    if out[id] or depth > 4 then return end
    out[id] = true
    local n = GetAchievementNumCriteria and GetAchievementNumCriteria(id) or 0
    for i = 1, n do
        local ok, _, ctype, done, _, _, _, _, asset = pcall(GetAchievementCriteriaInfo, id, i)
        if ok and ctype == 8 and not done and type(asset) == "number" and not isSecret(asset) then
            local _, _, _, achDone = GetAchievementInfo(asset)
            if not achDone then soloAchs(asset, out, depth + 1) end
        end
    end
end
function ns:SoloSet()
    local id = self.cdb.solo
    if not id then return nil end
    if soloCache.id == id and soloCache.set and soloCache.n == #self.Tasks then return soloCache.set end
    local achs = {}
    soloAchs(id, achs, 0)
    local set = {}
    for _, t in ipairs(self.Tasks) do
        local a = (t.ach and self:ResolveAch(t.ach)) or t.soloAch
        if (a and achs[a]) or (t.alsoFor and achs[t.alsoFor]) then set[t] = true end
    end
    -- what those steps wait on: a quest another step turns in or walks through
    local want = {}
    for t in pairs(set) do
        if t.after then
            for _, q in ipairs(type(t.after) == "table" and t.after or { t.after }) do want[q] = true end
        end
    end
    if next(want) then
        for _, t in ipairs(self.Tasks) do
            if not set[t] then
                local hit = (t.quest and want[t.quest])
                for _, q in ipairs(t.turnin or {}) do if want[q] then hit = true end end
                for _, q in ipairs(t.chain or {}) do if want[q] then hit = true end end
                if hit then set[t] = true end
            end
        end
    end
    soloCache.id, soloCache.set, soloCache.n = id, set, #self.Tasks
    return set
end
-- back to the full route (Re-plan, /va replan, or the achievement is done)
function ns:ClearSolo(quiet)
    local id = self.cdb.solo
    if not id then return false end
    self.cdb.solo = nil
    if self.cdb.soloScope then self.db.opts.scope = self.cdb.soloScope end
    self.cdb.soloScope = nil
    soloCache.id, soloCache.set = nil, nil
    if self.Story then self.Story:Clear() end
    self:InvalidateState()
    self:Dirty("solo")
    if not quiet then
        local _, name = GetAchievementInfo(id)
        self:Print("Back to your full route" .. (name and (" (was only |cffffd24d" .. name .. "|r)") or "") .. ".")
    end
    return true
end

function ns:TasksInScope()
    local solo = self:SoloSet()
    if solo then
        -- finished: the full route comes back by itself
        local _, _, _, done = GetAchievementInfo(self.cdb.solo)
        if done then
            self:ClearSolo(true)
            self:Print("Achievement done: back to your full route.")
        else
            local out = {}
            for _, t in ipairs(self.Tasks) do if solo[t] then out[#out + 1] = t end end
            return out, nil
        end
    end
    local scope = self.db.opts.scope
    local stop = scope ~= "all" and self:ActiveStop() or nil
    local out = {}
    -- Completionist quests outside the guide's zones join when you're in their zone
    local here = stop and t_extraHere()
    for _, t in ipairs(self.Tasks) do
        if not stop or t.stop == stop.key or (t.extra and not t.stop and here and here[t.extraMap]) then out[#out + 1] = t end
    end
    return out, stop
end

-------------------------------------------------------------------------------
-- Current target + step actions
-------------------------------------------------------------------------------
ns.route = {}          -- ordered nodes from Router
ns.routeMeta = {}
ns.pinned = nil        -- task id the user forced to be next

function ns:Current()
    local n = self.route[1]
    if not n then return nil end
    local t = n.task
    if self:IsDone(t) then return nil end
    local s = self:Sub(t)
    return t, t.pts[s], s
end

function ns:MarkDone(t, silent)
    if not t then return end
    if t.repeatable then
        -- dailies / world quests come back: hide until the next reset instead
        self.cdb.skip[t.id] = time() + (C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset
            and C_DateAndTime.GetSecondsUntilDailyReset() or 6 * 3600)
        self.cdb.sub[t.id] = nil
        if self.pinned == t.id then self.pinned = nil end
        self:InvalidateState()
        if not silent then self:Sound("IG_QUEST_LIST_COMPLETE") end
        self:Dirty("done")
        return
    end
    self.cdb.done[t.id] = time()
    self.justCompleted = GetTime()
    self.cdb.sub[t.id] = nil
    self.cdb.include[t.id] = nil
    self.cdb.active[t.id] = nil
    if self.pinned == t.id then self.pinned = nil end
    self:InvalidateState()
    if not silent then self:Sound("IG_QUEST_LIST_COMPLETE") end
    self:Dirty("done")
end

-- Something you just picked up (a Glowing Moth's Luminous Dust): the step of
-- that kind you're standing at is done, whatever its quest flag says. Some
-- spots' quest IDs in the data don't match the moth there, which used to send
-- you back to moths you'd already taken.
function ns:CreditNearest(kind, range)
    local ppos = self:PlayerPos()
    if not ppos then return end
    local best, bestD
    for _, t in ipairs(self.Tasks) do
        if t.kind == kind and t.pts and not self:IsDone(t) then
            local d = self.Dist(ppos, self:PointPos(t.pts[1]))
            if d and d <= range and (not bestD or d < bestD) then best, bestD = t, d end
        end
    end
    if best then
        self:MarkDone(best, true)
        self:Print("|cff5ce680" .. best.name .. " collected.|r")
    end
end

function ns:Unmark(t)
    self.cdb.done[t.id] = nil
    self.cdb.skip[t.id] = nil
    self:InvalidateState()
    self:Dirty("unmark")
end

function ns:Skip(t)
    if not t then return end
    self.cdb.skip[t.id] = time() + self.db.opts.snooze * 60
    if self.pinned == t.id then self.pinned = nil end
    self:InvalidateState()
    self:Dirty("skip")
end

-- explicit = the player pressed Next; only that may step past the last point
function ns:Advance(t, delta, explicit)
    if not t or not t.pts then return end
    local s = self:Sub(t) + (delta or 1)
    if s < 1 then s = 1 end
    if s > #t.pts then
        if explicit then self:MarkDone(t) end
        return
    end
    self.cdb.sub[t.id] = s
    self.arrived = nil
    self:Sound("MAP_PING")
    self:Dirty("advance")
end

function ns:ResetSteps(t)
    self.cdb.sub[t.id] = nil
    t._freeSolved = nil
    self:Dirty("reset")
end

function ns:Pin(t)
    self.pinned = t and t.id or nil
    if t then self.cdb.skip[t.id] = nil end
    self:InvalidateState()
    self:Dirty("pin")
end

function ns:ToggleInclude(t)
    if self.cdb.include[t.id] then self.cdb.include[t.id] = nil
    else self.cdb.include[t.id] = true; self.cdb.skip[t.id] = nil end
    self:Dirty("include")
end

function ns:ActivateFor(t, minutes)
    self.cdb.active[t.id] = time() + (minutes or 20) * 60
    self.cdb.skip[t.id] = nil
    self:Dirty("activate")
end

-------------------------------------------------------------------------------
-- Map pin / TomTom
-------------------------------------------------------------------------------
local lastPinKey, tomtomUID
function ns:UpdateWaypoint(force)
    local t, p = self:Current()
    -- (the pin goes on the step itself, even in another world: the game's
    -- navigation routes to it through portals, and the arrow follows that)
    local key = t and (t.id .. ":" .. self:Sub(t)) or nil
    if key == lastPinKey and not force then return end
    lastPinKey = key
    if tomtomUID and TomTom and TomTom.RemoveWaypoint then
        pcall(TomTom.RemoveWaypoint, TomTom, tomtomUID)
        tomtomUID = nil
    end
    if not p then
        if self.pinOwned and C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
        self.pinOwned = nil
        return
    end
    local o = self.db.opts
    -- A quest step on another continent: track the quest itself. The game
    -- routes a tracked quest across continents (portals, boats); a plain map
    -- pin it only marks on the map.
    if o.pin and t.q and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(t.q) and C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
        local ppos, tpos = self:PlayerPos(), self:PointPos(p)
        if not (ppos and tpos and self.Dist(ppos, tpos)) then
            if self.pinOwned and C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
            self.pinOwned = nil
            pcall(C_SuperTrack.SetSuperTrackedQuestID, t.q)
            return
        end
    end
    if o.pin and C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(p[1]) then
        local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(p[1], p[2] / 100, p[3] / 100))
        if ok then
            self.pinOwned = true
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                C_SuperTrack.SetSuperTrackedUserWaypoint(true)
            end
        end
    end
    if o.tomtom and TomTom and TomTom.AddWaypoint then
        local ok, uid = pcall(TomTom.AddWaypoint, TomTom, p[1], p[2] / 100, p[3] / 100, {
            title = "VAchieve: " .. (p[4] or t.tldr), from = "VAchieve",
            persistent = false, minimap = true, world = true, crazy = true,
        })
        if ok then tomtomUID = uid end
    end
end

-------------------------------------------------------------------------------
-- Refresh loop
-------------------------------------------------------------------------------
ns.dirty = true
ns.lastSolve = 0
ns.lastSolvePos = nil

function ns:Dirty(reason)
    self.dirty = true
    self.dirtyReason = reason
    if self.UI and self.UI.Refresh then self.UI:Refresh() end
end

-- Is anyone looking at the route? The window, or the arrow set to show
-- without it. Nobody: the route isn't planned again (the window or arrow
-- opening plans it at once). Arrivals, rares and alarms still run.
function ns:InUse()
    if self.UI and self.UI.frame and self.UI.frame:IsShown() then return true end
    local a = self.db and self.db.arrow
    return a and a.shown and a.withWindow == false and true or false
end

-- The window or arrow just opened: plan with fresh data.
function ns:OnShown()
    if self.Completionist and self.Completionist.stale then
        self.Completionist.stale = false
        self.Completionist:Rebuild(true)
    end
    self:InvalidateState()
    self.dirty = true
    if self.recheckOnShow then
        self.recheckOnShow = nil
        self:ScheduleRecheck(0, true)
    end
end

function ns:RequestSolve()
    if not self.Router then return end
    local tasks, stop = self:TasksInScope()
    local ppos = self:PlayerPos()
    self.Router:Start(tasks, ppos, stop)
    self.dirty = false
    self.lastSolve = GetTime()
    self.lastSolvePos = ppos
end

function ns:OnRouteReady(route, meta)
    if self.Extras and self.Extras.OnRouteChanged then self.Extras:OnRouteChanged(self.route, route) end
    local prevFirst = self.route[1] and self.route[1].task.id
    -- the old target is finished: let the card celebrate
    if prevFirst and self.TaskById[prevFirst] and self:IsDone(self.TaskById[prevFirst]) then
        self.justCompleted = GetTime()
    end
    self.route = route
    self.routeMeta = meta
    local newFirst = route[1] and route[1].task.id
    if newFirst ~= prevFirst then self.arrived = nil end
    self:UpdateWaypoint()
    if self.UI then self.UI:Refresh() end
    if self.Arrow then self.Arrow:Refresh() end
end

-- Arrival / departure logic for multi-point steps
function ns:CheckArrival(ppos)
    local t, p, s = self:Current()
    if not t or not p then self.arrived = nil; return end
    local d = self.Dist(ppos, self:PointPos(p))
    self.curDist = d
    if not d then return end
    local r = self.db.opts.arrive
    if d <= r then
        if not self.arrived or self.arrived.id ~= t.id or self.arrived.s ~= s then
            self.arrived = {id = t.id, s = s, at = GetTime()}
            self:Sound("MAP_PING")
            if self.Arrow then self.Arrow:Refresh() end
        end
    elseif self.arrived and self.arrived.id == t.id and self.arrived.s == s then
        -- Walked away from an intermediate point: assume that sub-step is done
        -- (unless a quest objective decides when it's done).
        if p[5] then return end
        if d > max(r * 4, 40) then
            if s < #t.pts then
                self:Advance(t, 1)
            else
                self.arrived = nil
            end
        end
    end
end

-- Loot / gossip / interaction while standing on the current point
function ns:OnInteraction()
    local t, p, s = self:Current()
    if not t or not self.arrived or self.arrived.id ~= t.id then return end
    if not self.db.opts.autoInteract then return end
    if p[5] then return end -- quest objective drives this sub-step
    if s < #t.pts then
        -- one interaction fires several close events; advance only once,
        -- and only if we're still on the same sub-step when the timer fires
        if self.pendingAdvance == t.id .. ":" .. s then return end
        self.pendingAdvance = t.id .. ":" .. s
        C_Timer.After(0.3, function()
            self.pendingAdvance = nil
            if self:Sub(t) == s then self:Advance(t, 1) end
        end)
    else
        C_Timer.After(1.5, function()
            self:InvalidateState()
            if not self:IsDone(t) and not self:IsTrackable(t) then
                self:MarkDone(t)
            else
                self:Dirty("interact")
            end
        end)
    end
end

-- Steps whose availability can change without the player finishing them:
-- quest/world-quest/item/POI/renown gated. Built once at login.
ns.condTasks, ns.condState = {}, {}
function ns:BuildConditional()
    wipe(self.condTasks)
    for _, t in ipairs(self.Tasks) do
        if t.wq or t.quest or t.turnin or t.pickup or t.need or t.poi or t.renown then
            self.condTasks[#self.condTasks + 1] = t
        end
    end
end

-- Cheap check after noisy events (criteria/quest/loot/bag updates): only
-- re-plan if a step in the route finished or a gated step changed state.
function ns:RecheckRouteState()
    local changed = false
    for _, nd in ipairs(self.route) do
        local t = nd.task
        stateCache[t.id] = nil
        tsMemo[t.id] = nil
        if self:IsDone(t) then changed = true end
    end
    for _, t in ipairs(self.condTasks) do
        stateCache[t.id] = nil
        tsMemo[t.id] = nil
        local st = self:TaskState(t)
        if self.condState[t.id] ~= st then
            if self.condState[t.id] ~= nil then changed = true end
            self.condState[t.id] = st
        end
    end
    if changed then self:Dirty("recheck") end
    return changed
end

-- Snoozes and "It's up" activations that ran out since the last check
local lastExpiryCheck = 0

-- One pending recheck at a time; events during the wait join it (never dropped).
local recheckPending, recheckSync = false, false
function ns:ScheduleRecheck(delay, syncObjectives)
    if syncObjectives then recheckSync = true end
    if recheckPending then return end
    recheckPending = true
    C_Timer.After(delay or 0.5, function()
        recheckPending = false
        -- nobody looking: catch up when the window or arrow opens
        if not ns:InUse() then ns.recheckOnShow = true return end
        if recheckSync then
            recheckSync = false
            for _, nd in ipairs(ns.route) do ns:SyncObjectives(nd.task) end
        end
        ns:RecheckRouteState()
    end)
end
function ns:TimersExpired()
    local now, hit = time(), false
    for k, v in pairs(self.cdb.skip) do
        if v <= now then self.cdb.skip[k] = nil; hit = true end
    end
    for k, v in pairs(self.cdb.active) do
        if v <= now then self.cdb.active[k] = nil; hit = true end
    end
    lastExpiryCheck = now
    return hit
end

local tickAcc, slowAcc, vigAcc = 0, 0, 0
function ns:OnTick(elapsed)
    tickAcc = tickAcc + elapsed
    slowAcc = slowAcc + elapsed
    vigAcc = vigAcc + elapsed
    if tickAcc < 0.25 then return end
    tickAcc = 0

    local ppos = self:PlayerPos()
    if ppos then self:CheckArrival(ppos) end
    -- the window's distance and arrow keep moving even while a plan is being worked out
    if self.UI and self.UI.Tick then self.UI:Tick() end

    -- Detect a finished current step quickly (quest flags have no event)
    if slowAcc >= 2 then
        slowAcc = 0
        local n = self.route[1]
        if n then
            self:SyncObjectives(n.task)
            stateCache[n.task.id] = nil
            tsMemo[n.task.id] = nil
            if self:IsDone(n.task) then
                self:Sound("IG_QUEST_LIST_COMPLETE")
                if self.pinned == n.task.id then self.pinned = nil end
                self.dirty = true
            end
        end
    end
    if vigAcc >= 5 then
        vigAcc = 0
        self:ScanVignettes()
    end

    if self.Router and self.Router:Busy() then return end
    -- nobody's looking: plan again when the window opens (dirty stays set)
    if not self:InUse() then return end
    -- the arrow opened on its own (no OnShow): catch up skipped rechecks
    if self.recheckOnShow then self.recheckOnShow = nil self:ScheduleRecheck(0, true) end
    local now = GetTime()
    local since = now - self.lastSolve
    local moved = ppos and self.lastSolvePos and self.Dist(ppos, self.lastSolvePos)
    if since > 30 then
        -- idle check: expired timers or gated steps can change the plan
        if self:TimersExpired() then self.dirty = true end
        self:RecheckRouteState()
    end
    -- Flying straight at the current target changes nothing: every other
    -- order got at most "moved" closer, the planned one got that much closer.
    local heading = false
    local first = self.route[1]
    if moved and moved > 30 and first and first.entry then
        local d0 = self.Dist(self.lastSolvePos, first.entry)
        local d1 = self.Dist(ppos, first.entry)
        heading = d0 and d1 and (d0 - d1) >= moved * 0.85 or false
    end
    if self.dirty
        or (not heading and since > 6 and moved and moved > 120)
        or (not heading and since > 30 and moved and moved > 30)
        or (ppos and not self.lastSolvePos and since > 2) then
        if since > 20 then self:InvalidateState() end
        self:RequestSolve()
    elseif since > 30 then
        -- nothing to re-plan: just restart the idle timer
        self.lastSolve = now
    end
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------
local f = CreateFrame("Frame")
ns.eventFrame = f

f:SetScript("OnEvent", function(_, ev, ...)
    if ev == "ADDON_LOADED" then
        if ... ~= ADDON then return end
        -- First run as VAchieve: bring over the old ZAchieve saves. The ZAchieve
        -- folder is now an empty load-on-demand stub that only holds them.
        if (VAchieveDB == nil or VAchieveCharDB == nil) and C_AddOns and C_AddOns.LoadAddOn then
            local ok, exists = pcall(C_AddOns.DoesAddOnExist or function() return false end, "ZAchieve")
            if ok and exists then
                pcall(C_AddOns.EnableAddOn, "ZAchieve", UnitName("player"))
                pcall(C_AddOns.LoadAddOn, "ZAchieve")
                if VAchieveDB == nil and type(ZAchieveDB) == "table" then VAchieveDB = ZAchieveDB end
                if VAchieveCharDB == nil and type(ZAchieveCharDB) == "table" then VAchieveCharDB = ZAchieveCharDB end
            end
        end
        VAchieveDB = merge(VAchieveDB or {}, DEFAULTS)
        VAchieveCharDB = merge(VAchieveCharDB or {}, CHAR_DEFAULTS)
        ns.db, ns.cdb = VAchieveDB, VAchieveCharDB
        -- prune expired snoozes/activations
        local now = time()
        for k, v in pairs(ns.cdb.skip) do if v <= now then ns.cdb.skip[k] = nil end end
        for k, v in pairs(ns.cdb.active) do if v <= now then ns.cdb.active[k] = nil end end
    elseif ev == "PLAYER_LOGIN" then
        if ns.Off() then f:UnregisterAllEvents() return end
        if ns.UI then ns.UI:Create() end
        if ns.UI and ns.UI.frame then ns.UI.frame:HookScript("OnShow", function() ns:OnShown() end) end
        if ns.Arrow then ns.Arrow:Create() end
        C_Timer.After(2, function()
            ns:ResolveNamedMaps()
            ns:SolveFreeBlocks()
            ns:BuildConditional()
            ns:RecheckRouteState()
            ns:ScanVignettes()
            ns:ScanPOIs()
            ns:Dirty("login")
        end)
        f:SetScript("OnUpdate", function(_, el) ns:OnTick(el) end)
        C_Timer.NewTicker(30, function() ns:ScanPOIs() end)
    elseif ev == "PLAYER_ENTERING_WORLD" or ev == "ZONE_CHANGED_NEW_AREA" then
        ns:InvalidateState()
        ns:ScanPOIs()
        ns:Dirty("zone")
    elseif ev == "CRITERIA_UPDATE" then
        ns:ScheduleRecheck(0.5)
    elseif ev == "ACHIEVEMENT_EARNED" or ev == "CRITERIA_EARNED" or ev == "QUEST_TURNED_IN" then
        C_Timer.After(0.3, function() ns:InvalidateState(); ns:InvalidateZoneAch(); ns:Dirty(ev) end)
    elseif ev == "LOOT_CLOSED" or ev == "GOSSIP_CLOSED" or ev == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        ns:OnInteraction()
        ns:ScheduleRecheck(1.2)
    elseif ev == "VIGNETTES_UPDATED" or ev == "VIGNETTE_MINIMAP_UPDATED" then
        ns:ScanVignettes()
        -- something we care about just appeared: re-plan now
        for _, t in ipairs(ns.Tasks) do
            -- a vignette drops out of range as you fly about: announce it once,
            -- then again only after it's been gone 20 minutes
            if t.vig and ns.spotted[norm(t.vig)] and not ns:IsDone(t) then
                if not ns.seenUp then ns.seenUp = {} end
                local last = ns.seenUp[t.id]
                if not last or GetTime() - last > 20 * 60 then
                    ns:Print("|cff5ce680" .. t.name .. " is up nearby!|r Routing to it.")
                    ns:Sound("RAID_WARNING")
                    ns.dirty = true
                end
                ns.seenUp[t.id] = GetTime()
            end
        end
    elseif ev == "AREA_POIS_UPDATED" then
        ns:ScanPOIs()
        if ns:InUse() then ns:RecheckRouteState() else ns.recheckOnShow = true end
    elseif ev == "CURRENCY_DISPLAY_UPDATE" then
        -- Luminous Dust (3385) comes from each Glowing Moth
        local cur, _, change = ...
        if type(cur) == "number" and not isSecret(cur) and cur == 3385
            and type(change) == "number" and not isSecret(change) and change > 0 then
            C_Timer.After(0.5, function() ns:InvalidateState() ns:CreditNearest("moth", 60) end)
        end
    elseif ev == "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" then
        ns:Dirty("renown")
    elseif ev == "BAG_UPDATE_DELAYED" or ev == "QUEST_ACCEPTED" or ev == "QUEST_REMOVED" or ev == "QUEST_LOG_UPDATE" then
        -- items / quests gate some steps: one coalesced re-check per burst
        ns:ScheduleRecheck(0.5, true)
    end
end)
for _, e in ipairs({
    "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
    "CRITERIA_UPDATE", "ACHIEVEMENT_EARNED", "CRITERIA_EARNED", "QUEST_TURNED_IN",
    "LOOT_CLOSED", "GOSSIP_CLOSED", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
    "VIGNETTES_UPDATED", "VIGNETTE_MINIMAP_UPDATED", "AREA_POIS_UPDATED",
    "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "BAG_UPDATE_DELAYED", "CURRENCY_DISPLAY_UPDATE",
    "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_LOG_UPDATE",
}) do
    pcall(f.RegisterEvent, f, e)
end

-------------------------------------------------------------------------------
-- Slash commands
-------------------------------------------------------------------------------
SLASH_VACHIEVE1 = "/va"
SLASH_VACHIEVE2 = "/vachieve"
SLASH_VACHIEVE3 = "/za" -- the old name still works
SlashCmdList.VACHIEVE = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    if ns.Off() then
        ns:Print("VAchieve is off. Turn it on in /varuz (Achievements), then /reload.")
        return
    end
    local t = ns:Current()
    if cmd == "" then
        ns.UI:Toggle()
    elseif cmd == "arrow" then
        ns.Arrow:Toggle()
    elseif cmd == "done" then
        if t then ns:MarkDone(t) end
    elseif cmd == "skip" then
        if t then ns:Skip(t) end
    elseif cmd == "next" then
        if t then ns:Advance(t, 1, true) end
    elseif cmd == "back" or cmd == "prev" then
        if t then ns:Advance(t, -1) end
    elseif cmd == "replan" or cmd == "optimize" then
        ns:ClearSolo()
        ns:InvalidateState(); ns:RequestSolve()
    elseif cmd == "scope" then
        if rest == "" or rest == "auto" or rest == "all" or ns.StopByKey[rest] then
            ns.db.opts.scope = rest == "" and "auto" or rest
            ns:Dirty("scope")
            ns:Print("Scope:", ns:ScopeLabel())
        else
            ns:Print("Scopes: auto, all, coiled, vaults, voidstorm, harandar, zulaman")
        end
    elseif cmd == "reset" then
        if rest == "all" then
            wipe(ns.cdb.done); wipe(ns.cdb.skip); wipe(ns.cdb.sub); wipe(ns.cdb.include); wipe(ns.cdb.active)
            ns:InvalidateState(); ns:Dirty("reset")
            ns:Print("All manual progress cleared (auto-detected progress is unaffected).")
        else
            ns:Print("Type |cffffd100/va reset all|r to clear manual marks, skips and step progress.")
        end
    elseif cmd == "route" then
        local id = tonumber(rest:match("achievement:(%d+)") or rest:match("^(%d+)$") or "")
        if id and ns.Extras then ns.Extras:RouteAchievement(id)
        else ns:Print("Usage: /va route <shift-click an achievement link, or its ID>") end
    elseif cmd == "completionist" or cmd == "quests" then
        if ns.Completionist then
            if rest == "on" then ns.Completionist:Set(true) elseif rest == "off" then ns.Completionist:Set(false) else ns.Completionist:Toggle() end
        end
    elseif cmd == "abundance" or cmd == "ab" then
        if ns.Abundance then ns.Abundance:Toggle() end
    elseif cmd == "unskip" then
        wipe(ns.cdb.skip); ns:InvalidateState(); ns:Dirty("unskip")
    else
        ns:Print("/va - toggle window | /va arrow | /va done | /va skip | /va next | /va back | /va replan | /va scope <auto|all|coiled|vaults|voidstorm|harandar|zulaman> | /va completionist [on|off] | /va abundance | /va unskip | /va reset all")
    end
end

-- Keybinding labels
BINDING_HEADER_VACHIEVE = "VAchieve"
BINDING_NAME_VACHIEVE_TOGGLE = "Toggle window"
BINDING_NAME_VACHIEVE_DONE = "Mark current step done"
BINDING_NAME_VACHIEVE_SKIP = "Skip current step"
BINDING_NAME_VACHIEVE_NEXT = "Next sub-step"
