-------------------------------------------------------------------------------
-- VAchieve Extras
--   * Week tab: what's up right now, daily + weekly lockouts with reset timers
--   * Counter ETAs measured from your own pace
--   * Event alarms when a needed timed step goes live
--   * "Route this" from Blizzard's achievement window (Alt-click / button)
--   * Plan tab: which Midnight achievement to do next
--   * Learned waypoint corrections
-------------------------------------------------------------------------------
local _, varuz = ...
local CreateFrame, C_Timer = varuz.PerfScope("VAchieve Extras") -- timed under /varuz perf deep
varuz.VA = varuz.VA or {} -- VAchieve keeps its own table inside Varuz Forever
local ns = varuz.VA

local X = {}
ns.Extras = X

local floor, max, min = math.floor, math.max, math.min
local norm = ns.norm

local function W() return ns.UI.W end
local function C() return ns.C end

local function secsToWeekly()
    return C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset and C_DateAndTime.GetSecondsUntilWeeklyReset()
end
local function secsToDaily()
    return C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset and C_DateAndTime.GetSecondsUntilDailyReset()
end
-- identifies "this reset period": the reset moment, rounded to the hour
local function weekStamp()
    local s = secsToWeekly()
    return s and floor((time() + s) / 3600) or 0
end

local function achDone(ref)
    local id = ns:ResolveAch(ref)
    if not id then return false end
    local _, _, _, done = GetAchievementInfo(id)
    return done and true or false
end
local function achName(ref)
    local id = ns:ResolveAch(ref)
    local _, name
    if id then _, name = GetAchievementInfo(id) end
    return name or tostring(ref)
end

-------------------------------------------------------------------------------
-- 1 + 2: Week planner data
-------------------------------------------------------------------------------
-- Weekly lockouts. Each is "done this week" either from a quest flag (q) or by
-- clicking it. Hidden once every linked achievement is finished.
X.WEEKLY = {
    {key = "haranir", name = "Legends of the Haranir relic", achs = {61344, 42278, 62260},
        how = "Harandar: do this week's relic scenario and click its 3 lore objects (Chronicler). One relic per week."},
    {key = "console", name = "Research Console weekly", achs = {62385},
        how = "Voidstorm: Void Researcher Anomander's weekly gives Uncontaminated Void Samples for the console."},
    {key = "vaultweekly", name = "Purging the Vaults", achs = {63630, 63636, 63653},
        how = "Vaults of Atal'Utek weekly quest. Spend Corrosive Coins at the altar while you're there."},
    {key = "foe", name = "Ancient Foe", achs = {63601},
        how = "Finish any Vaults incursion; if this week's foe is Susarikk, kill it."},
    {key = "arcvisitors", name = "Arcantina visitors", achs = {61082, 63619},
        how = "Do the visiting pair's quest (with bonus objectives). Pairs change weekly."},
    {key = "arcrelic", name = "Arcantina relic quest", achs = {61083},
        how = "This week's relic quest: retrieve it and display it in the Arcantina."},
    {key = "parhelion", name = "Parhelion Plaza story", achs = {61725},
        how = "Run Parhelion Plaza if this week's story variant isn't green yet."},
    {key = "showdown", name = "Showdown world (Val or Naigtal)", achs = {62873, 62874, 63264, 62909, 62882, 62883, 63348, 62903, 62904, 62917, 62919},
        how = "Only one world is open per week: do its storms, world quests, rares and (Heroic group) world boss."},
    {key = "ritualstudy", name = "Advanced Ritual Site Study", achs = {63182},
        how = "Lady Darkglen: finish and turn in this week's Tier 6 study before taking the next."},
    {key = "ritualsite", name = "Active Ritual Site", achs = {62524, 62525, 62534, 62536, 62537, 62527, 62528, 62535, 62538, 62539},
        how = "Only one obelisk is active: do that site's Challenge / Extreme / Rogue / group achievements."},
    {key = "prey", name = "New Prey targets", achs = {62383, 42701, 42702, 42703},
        how = "Targets refresh weekly: open the Hunt Table, VAchieve marks the ones you still need."},
    {key = "opensea", name = "Open Sea Fishing (500 Tokka rep)", achs = {"Captain Tokka's Crew"}, wq = 95931,
        how = "Coiled Isle world quest, roughly weekly. VAchieve routes it when it's up."},
}

function X:WeeklyDone(w)
    if w.q and C_QuestLog.IsQuestFlaggedCompleted(w.q) then return true end
    if w.wq and C_QuestLog.IsQuestFlaggedCompleted(w.wq) then return true end
    return ns.cdb.weekly[w.key] == weekStamp()
end
function X:ToggleWeekly(w)
    if ns.cdb.weekly[w.key] == weekStamp() then ns.cdb.weekly[w.key] = nil
    else ns.cdb.weekly[w.key] = weekStamp() end
    self:Refresh("week")
end
local function weeklyRelevant(w)
    for _, a in ipairs(w.achs) do if not achDone(a) then return true end end
    return false
end

-- Daily: Tokka dailies in progress / done today
local TOKKA_DAILIES = {94804, 94796, 94805, 94802, 94803, 94798, 94800, 94806, 97557, 97562, 97571}

function X:WeekData()
    local rows = {}
    local function header(text) rows[#rows + 1] = {header = text} end

    -- Holidays and other limited windows: live, or starting within 3 weeks
    local evRows = self.EventRows and self:EventRows() or {}
    if #evRows > 0 then
        header("LIMITED TIME")
        for _, r in ipairs(evRows) do rows[#rows + 1] = r end
    end

    -- Up right now: timed steps that are live and still needed
    local live = {}
    for _, t in ipairs(ns.Tasks) do
        if t.pts and not ns:IsDone(t) then
            local av = ns:Available(t)
            local active = ns:IsActive(t)
            if (active or (av == true and (t.wq or t.poi))) and ns:TaskState(t) ~= "snoozed" then
                live[#live + 1] = {task = t, live = true}
            end
        end
    end
    header(#live > 0 and ("UP RIGHT NOW  |cff5ce680" .. #live .. "|r") or "UP RIGHT NOW")
    if #live == 0 then rows[#rows + 1] = {text = "Nothing timed is live for you at the moment.", dim = true} end
    for _, r in ipairs(live) do rows[#rows + 1] = r end

    -- Daily
    header("TODAY  |cff9aa1adresets in " .. ns.FormatTimeShort(secsToDaily() or 0) .. "|r")
    if not achDone("Captain Tokka's Crew") then
        local done, inlog = 0, 0
        for _, q in ipairs(TOKKA_DAILIES) do
            if C_QuestLog.IsQuestFlaggedCompleted(q) then done = done + 1
            elseif C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(q) then inlog = inlog + 1 end
        end
        local status = done > 0 and inlog == 0 and "|cff5ce680done|r" or (inlog > 0 and ("|cffffd24d" .. inlog .. " in log|r") or "|cffff8a5cnot started|r")
        rows[#rows + 1] = {name = "Captain Tokka dailies", status = status,
            how = string.format("%d done today. Sluggs and Gills on Tokka's Folly (51.6, 49.8).", done), task = ns.TaskById.tk_pickup}
    end
    if not achDone("A Stack of Snacks") then
        local t = ns.TaskById.ci_snacks
        local up = t and ns:Available(t)
        local doneToday = C_QuestLog.IsQuestFlaggedCompleted(94967)
        rows[#rows + 1] = {name = "Ki'clak Snack Attack", task = t,
            status = doneToday and "|cff5ce680done|r" or (up and "|cff5ce680UP|r" or "|cff9aa1adnot up|r"),
            how = "World quest; one feed toward A Stack of Snacks each time it's up."}
    end
    local caves = {"za_loaknit", "za_crypts", "ha_grotto", "vs_voidburrow"}
    local caveUp
    for _, id in ipairs(caves) do
        local t = ns.TaskById[id]
        if t and ns:IsActive(t) then caveUp = t end
    end
    rows[#rows + 1] = {name = "Abundance cave", task = caveUp, abundance = true,
        status = caveUp and ("|cff5ce680" .. caveUp.name .. "|r") or "|cff9aa1adunknown|r",
        how = "Caves take turns. Click: Abundance planner."}

    -- Weekly lockouts
    header("THIS WEEK  |cff9aa1adresets in " .. ns.FormatTimeShort(secsToWeekly() or 0) .. "|r")
    local any = false
    for _, w in ipairs(self.WEEKLY) do
        if weeklyRelevant(w) then
            any = true
            local d = self:WeeklyDone(w)
            rows[#rows + 1] = {weekly = w, name = w.name, how = w.how,
                status = d and "|cff5ce680done this week|r" or "|cffffd24dto do|r"}
        end
    end
    if not any then rows[#rows + 1] = {text = "No weekly lockouts left for your missing achievements.", dim = true} end
    return rows
end

-------------------------------------------------------------------------------
-- 3: Counter ETAs from your own pace
-------------------------------------------------------------------------------
local counterIDs
local function collectCounters()
    if counterIDs then return counterIDs end
    counterIDs = {}
    local seen = {}
    local function consider(ref)
        local id = ns:ResolveAch(ref)
        if not id or seen[id] then return end
        seen[id] = true
        if (GetAchievementNumCriteria(id) or 0) == 1 then
            local _, _, _, _, req = GetAchievementCriteriaInfo(id, 1)
            if req and req > 1 then counterIDs[#counterIDs + 1] = id end
        end
    end
    for _, t in ipairs(ns.Tasks) do if t.ach then consider(t.ach) end end
    for _, s in ipairs(ns.Stops) do for _, id in ipairs(s.achs or {}) do consider(id) end end
    for _, w in ipairs(X.WEEKLY) do for _, a in ipairs(w.achs) do consider(a) end end
    return counterIDs
end

function X:ResetCounters() counterIDs = nil end

local function counterState(id)
    local _, _, done, q, req = GetAchievementCriteriaInfo(id, 1)
    return q or 0, req or 0, done
end

function X:SampleCounters()
    if not ns.cdb then return end
    local played = ns.cdb.played or 0
    for _, id in ipairs(collectCounters()) do
        local q, req, done = counterState(id)
        if not done and q < req then
            local h = ns.cdb.eta[id]
            if not h then h = {}; ns.cdb.eta[id] = h end
            local last = h[#h]
            if not last or last[2] ~= q then
                h[#h + 1] = {played, q}
                if #h > 40 then table.remove(h, 1) end
            end
        else
            ns.cdb.eta[id] = nil
        end
    end
end

-- seconds of play left at your recent pace (window: last 4h of play), or nil
function X:Eta(id)
    if not id or not ns.cdb then return nil end
    local h = ns.cdb.eta[id]
    if not h or #h < 2 then return nil end
    local q, req = counterState(id)
    local now = ns.cdb.played or 0
    local first
    for _, s in ipairs(h) do
        if now - s[1] <= 4 * 3600 then first = s; break end
    end
    first = first or h[1]
    local dq, dt = q - first[2], now - first[1]
    if dq <= 0 or dt < 60 then return nil end
    return (req - q) / (dq / dt), q, req
end

function X:EtaText(id)
    if not id then return nil end
    local eta, q, req = self:Eta(id)
    if eta then
        return string.format("At your pace: ~%s of play left (%d/%d)", ns.FormatTime(eta), q, req)
    end
    for _, c in ipairs(collectCounters()) do
        if c == id then return "Pace: not enough progress recorded yet" end
    end
    return nil
end

-------------------------------------------------------------------------------
-- 7: Event alarms
-------------------------------------------------------------------------------
-- Only things worth dropping everything for: rotating events (map POIs),
-- event bosses seen by vignette, and the few world quests the guide marks
-- urgent (rare and short, like Ki'clak Snack Attack). Ordinary world quests,
-- Completionist ones included, never alarm: they're just route steps.
-- Once announced, a thing stays quiet until it has been gone for QUIET
-- seconds (walking out of a quest's area hides it from the game for a while),
-- and that memory is per character, so a /reload doesn't announce it again.
local QUIET = 20 * 60
local alarmQueue, lastAlarm = {}, 0

local function alarmWorthy(t)
    if t.extra then return false end
    if t.poi then return true end
    if t.wq then return t.urgent and true or false end
    return t.vig and (t.kind == "event" or t.route == false) and true or false
end

local function raidWarn(msg)
    if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
        RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
    end
    ns:Print(msg)
    if ns.db.opts.sound and SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING, "Master") end
end

-- One event can serve many achievements (an Abundance cave has 13 steps): it is
-- announced once, by its shortest step name. A cave's turn lasts 8 hours.
local CAVE_QUIET = 7 * 3600
local function alarmKey(t)
    if t.poi then return "poi:" .. t.poi[1] .. ":" .. t.poi[2] end
    if t.wq then return "wq:" .. t.wq end
    return t.id
end

function X:CheckAlarms()
    if not (ns.db and ns.db.opts.alarms) then return end
    ns.cdb.alarmSeen = ns.cdb.alarmSeen or {}
    local seen, now = ns.cdb.alarmSeen, time()
    local events, order = {}, {}
    for _, t in ipairs(ns.Tasks) do
        if alarmWorthy(t) and not ns:IsDone(t) and (ns:IsActive(t) or (t.wq and ns:WorldQuestUp(t.wq))) then
            local key = alarmKey(t)
            local e = events[key]
            if not e then
                e = {name = t.name, n = 0, quiet = QUIET}
                events[key] = e
                order[#order + 1] = key
            end
            e.n = e.n + 1
            if #t.name < #e.name then e.name = t.name end
            if t.id:find("^ab_") then e.quiet = CAVE_QUIET end
        end
    end
    for _, key in ipairs(order) do
        local e, last = events[key], seen[key]
        if not last or now - last > e.quiet then
            alarmQueue[#alarmQueue + 1] = "|cff40c8f0VAchieve:|r " .. e.name .. " is up!" .. (e.n > 1 and (" (" .. e.n .. " steps you need)") or "")
        end
        seen[key] = now
    end
    for id, last in pairs(seen) do
        if now - last > CAVE_QUIET then seen[id] = nil end
    end
    -- one warning every few seconds so a burst doesn't spam the screen
    if #alarmQueue > 0 and GetTime() - lastAlarm > 4 then
        lastAlarm = GetTime()
        raidWarn(table.remove(alarmQueue, 1))
    end
end

-------------------------------------------------------------------------------
-- 13: Route an achievement (from the achievement window or /va route)
-------------------------------------------------------------------------------
function X:RouteAchievement(id)
    local _, name, _, done = GetAchievementInfo(id)
    if not name then ns:Print("Unknown achievement " .. tostring(id)); return end
    if done then ns:Print(name .. " is already complete."); return end
    local list, mapped
    local function collect()
        list, mapped = {}, 0
        for _, t in ipairs(ns.Tasks) do
            if (ns:ResolveAch(t.ach) == id or t.soloAch == id or t.alsoFor == id) and not ns:IsDone(t) then
                list[#list + 1] = t
                if t.pts then mapped = mapped + 1 end
            end
        end
    end
    collect()
    -- no map steps in the guide: build them from AllTheThings (storylines, campaigns...)
    local missing
    if mapped == 0 and ns.Story then
        local n
        n, missing = ns.Story:Build(id)
        if n and n > 0 then collect() end
    end
    if mapped > 0 then
        for _, t in ipairs(list) do
            ns.cdb.include[t.id] = true
            ns.cdb.skip[t.id] = nil
        end
        -- only this achievement's steps (Re-plan brings the full route back)
        if not ns.cdb.solo then ns.cdb.soloScope = ns.db.opts.scope end
        ns.cdb.solo = id
        ns.pinned = nil
        ns:InvalidateState()
        ns:Dirty("routeach")
        ns:Print(string.format("Routing only |cffffd24d%s|r: %d step%s. Click Re-plan for your full route again.", name, #list, #list == 1 and "" or "s"))
        if missing and #missing > 0 then
            ns:Print("No place known yet for: " .. table.concat(missing, ", ", 1, math.min(#missing, 6)) .. (#missing > 6 and " ..." or ""))
        end
        ns.UI:SelectTab("route")
    else
        ns.cdb.focus[id] = true
        self:ApplyFocus()
        ns:InvalidateState()
        ns:InvalidateZoneAch()
        ns:Dirty("focus")
        ns:Print(string.format("|cffffd24d%s|r has no map steps yet: added to your Focus list (Ongoing tab) with its missing criteria.%s", name,
            (ns.Story and not ns.Story:Available()) and " (With AllTheThings on, storylines get their quest steps.)" or ""))
        ns.UI:SelectTab("ongoing")
    end
    if not ns.UI.frame:IsShown() then ns.UI.frame:Show() end
end

-- focus achievements are listed first in the always-visible features section
function X:ApplyFocus()
    local feat = ns.StopByKey.features
    if not feat then return end
    feat.achs = feat.achs or {}
    local have = {}
    for _, id in ipairs(feat.achs) do have[id] = true end
    for id in pairs(ns.cdb.focus or {}) do
        if not have[id] then table.insert(feat.achs, 1, id) end
    end
end

-- Krowi_AchievementFilter draws its own achievement rows (their own OnClick,
-- where Alt adds to its Watch List by default). Alt-click on them routes in
-- VAchieve instead; other clicks go on to Krowi as before.
local function krowiId(row)
    local a = row and row.Achievement
    return type(a) == "table" and a.Id or nil
end
local function wrapKrowiRow(row)
    if not row or row.vaWrapped or not row.GetScript then return end
    local orig = row:GetScript("OnClick")
    if not orig then return end
    row.vaWrapped = true
    row:SetScript("OnClick", function(self, button, ...)
        local id = krowiId(self)
        if id then
            X.lastAch = id
            X:UpdateAchButton()
            if button == "LeftButton" and IsAltKeyDown() and not IsShiftKeyDown() and not IsControlKeyDown() then
                X:RouteAchievement(id)
                return
            end
        end
        return orig(self, button, ...)
    end)
end
local krowiHooked = {}
function X:HookKrowi()
    for _, name in ipairs({"KrowiAF_AchievementsFrame", "KrowiAF_AchievementsFrameLight"}) do
        local fr = _G[name]
        local sb = fr and fr.ScrollBox
        if sb and not krowiHooked[sb] and ScrollUtil and ScrollUtil.AddAcquiredFrameCallback then
            krowiHooked[sb] = true
            ScrollUtil.AddAcquiredFrameCallback(sb, function(_, row) wrapKrowiRow(row) end, X, true)
        end
    end
end

local hookedAchUI = false
function X:HookAchievementUI()
    if hookedAchUI or not AchievementFrame then return end
    hookedAchUI = true
    -- Each achievement button copied ProcessClick from the mixin when it was
    -- made, so patching the mixin misses buttons that already exist: wrap it
    -- on every button the list hands out (existing ones included).
    local function wrap(btn)
        if not btn or btn.vaWrapped or type(btn.ProcessClick) ~= "function" then return end
        btn.vaWrapped = true
        local orig = btn.ProcessClick
        btn.ProcessClick = function(self, ...)
            local data = self.GetElementData and self:GetElementData()
            local id = type(data) == "table" and data.id
            if id then
                X.lastAch = id
                X:UpdateAchButton()
                if IsAltKeyDown() then X:RouteAchievement(id); return end
            end
            return orig(self, ...)
        end
    end
    self:HookKrowi()
    -- Krowi may build its list later (first time the window opens)
    if AchievementFrame and AchievementFrame.HookScript then
        AchievementFrame:HookScript("OnShow", function() X:HookKrowi() end)
    end
    local sb = AchievementFrameAchievements and AchievementFrameAchievements.ScrollBox
    if sb and ScrollUtil and ScrollUtil.AddAcquiredFrameCallback then
        ScrollUtil.AddAcquiredFrameCallback(sb, function(_, btn) wrap(btn) end, X, true)
    elseif AchievementTemplateMixin and AchievementTemplateMixin.ProcessClick then
        local orig = AchievementTemplateMixin.ProcessClick
        AchievementTemplateMixin.ProcessClick = function(btn, ...)
            local data = btn.GetElementData and btn:GetElementData()
            local id = type(data) == "table" and data.id
            if id then
                X.lastAch = id
                X:UpdateAchButton()
                if IsAltKeyDown() then X:RouteAchievement(id); return end
            end
            return orig(btn, ...)
        end
    end
    local b = W().Button(AchievementFrame, "VAchieve: Alt-click an achievement", 260, 22, function()
        if X.lastAch then X:RouteAchievement(X.lastAch)
        else ns:Print("Alt-click an achievement (or click one, then this button) to route it.") end
    end, "primary")
    -- below the bottom tab row (Achievements / Guild / Statistics ...), not on it
    b:SetPoint("TOPRIGHT", AchievementFrame, "BOTTOMRIGHT", -6, -36)
    b:SetFrameStrata("HIGH")
    self.achButton = b
end
function X:UpdateAchButton()
    if not self.achButton then return end
    local _, name, done
    if self.lastAch then _, name, _, done = GetAchievementInfo(self.lastAch) end
    if name then
        self.achButton:SetLabel((done and "|cff9aa1adDone: |r" or "Route in VAchieve: ") .. name)
    end
end

-------------------------------------------------------------------------------
-- 15: Learned waypoint corrections
-------------------------------------------------------------------------------
local lastInteract
function X:RecordInteract()
    local pos, map, x, y = ns:PlayerPos()
    if pos and map and x then lastInteract = {t = GetTime(), pos = pos, map = map, x = x, y = y} end
end

function X:ApplyLearned()
    for id, f in pairs(ns.db.fix or {}) do
        local t = ns.TaskById[id]
        if t and t.pts and t.pts[f[1]] then
            local p = t.pts[f[1]]
            t.pts[f[1]] = {f[2], f[3], f[4], p[4], p[5]}
            t.learned = true
        end
    end
end

function X:ForgetLearned()
    wipe(ns.db.fix)
    ns:Print("Learned waypoints cleared. /reload to restore the original coordinates.")
end

local function saveFix(t, idx, li)
    ns.db.fix[t.id] = {idx, li.map, floor(li.x * 100 + 0.5) / 100, floor(li.y * 100 + 0.5) / 100}
    local p = t.pts[idx]
    t.pts[idx] = {li.map, ns.db.fix[t.id][3], ns.db.fix[t.id][4], p[4], p[5]}
    t.learned = true
end

StaticPopupDialogs["VACHIEVE_LEARN"] = {
    text = "VAchieve: you finished |cffffd24d%s|r %d yards from its waypoint.\n\nSave where you were as the new waypoint?",
    button1 = YES, button2 = NO, timeout = 30, whileDead = true, hideOnEscape = true,
    OnAccept = function(_, data) saveFix(data.t, data.idx, data.li); ns:Print("Waypoint updated for " .. data.t.name .. ".") end,
}

-- a step just left the route because it's done: was it done somewhere else?
function X:OnRouteChanged(old, new)
    if not lastInteract or GetTime() - lastInteract.t > 45 then return end
    local still = {}
    for _, nd in ipairs(new) do still[nd.task.id] = true end
    for _, nd in ipairs(old) do
        local t = nd.task
        if not still[t.id] and t.pts and not t.dynamic and ns:IsDone(t) then
            local idx = #t.pts
            local p = t.pts[idx]
            local d = ns.Dist(lastInteract.pos, ns:PointPos(p))
            if d and d > 15 and d < 250 then
                local data = {t = t, idx = idx, li = lastInteract}
                if ns.db.opts.autoLearn then
                    saveFix(t, idx, lastInteract)
                    ns:Print(string.format("Learned a better waypoint for %s (%d yd off).", t.name, floor(d)))
                else
                    StaticPopup_Show("VACHIEVE_LEARN", t.name, floor(d), data)
                end
                lastInteract = nil
                return
            end
        end
    end
end

-------------------------------------------------------------------------------
-- 14: Midnight completion dashboard
-------------------------------------------------------------------------------
local FEATURE_CATS = {"Ritual Sites", "Void Assaults", "Prey", "Lorewalking"}

function X:BuildDashboard()
    local cats = GetCategoryList and GetCategoryList() or {}
    local info = {}
    for _, c in ipairs(cats) do
        local title, parent = GetCategoryInfo(c)
        info[c] = {title = title or "?", parent = parent}
    end
    local function root(c)
        local guard, cur = 0, c
        while info[cur] and info[cur].parent and info[cur].parent > 0 and info[info[cur].parent] and guard < 6 do
            cur = info[cur].parent
            guard = guard + 1
        end
        return cur
    end
    local function underMidnight(c)
        local guard, cur = 0, c
        while cur and info[cur] and guard < 6 do
            if norm(info[cur].title) == "midnight" then return true end
            cur = info[cur].parent
            if not cur or cur <= 0 then break end
            guard = guard + 1
        end
        return false
    end
    local featureWant = {}
    for _, n in ipairs(FEATURE_CATS) do featureWant[norm(n)] = true end

    local groups, order, seen = {}, {}, {}
    local function add(groupName, id)
        if seen[id] then return end
        local fac = ns.FactionOnly and ns.FactionOnly[id]
        if fac and fac ~= UnitFactionGroup("player") then return end
        local _, name, points, done, _, _, _, _, flags, _, _, isGuild = GetAchievementInfo(id)
        if not name or isGuild then return end
        seen[id] = true
        local g = groups[groupName]
        if not g then
            g = {name = groupName, done = 0, total = 0, ptsLeft = 0, missing = {}}
            groups[groupName] = g
            order[#order + 1] = g
        end
        g.total = g.total + 1
        if done then g.done = g.done + 1
        else
            g.ptsLeft = g.ptsLeft + (points or 0)
            g.missing[#g.missing + 1] = {id = id, name = name, points = points}
        end
    end
    for _, c in ipairs(cats) do
        local i = info[c]
        local isFeature = featureWant[norm(i.title)] or (i.parent and info[i.parent] and featureWant[norm(info[i.parent].title)])
        if underMidnight(c) or isFeature then
            local r = root(c)
            local gname = isFeature and (featureWant[norm(i.title)] and i.title or info[i.parent].title) or (info[r] and info[r].title or i.title)
            local num = GetCategoryNumAchievements(c, true) or 0
            for k = 1, num do
                local id = GetAchievementInfo(c, k)
                if id then add(gname, id) end
            end
        end
    end
    -- anything VAchieve knows about that the category scan missed
    for _, s in ipairs(ns.Stops) do
        for _, id in ipairs(s.achs or {}) do add("Other Midnight", id) end
    end
    -- the master list: every Midnight-era achievement (patch 12.x, from the
    -- rarity snapshot), wherever the game files it: professions, world PvP,
    -- Training Grounds, pet battles, Talebound, housing, holidays...
    if ns.Rarity then
        local ids = {}
        for id in pairs(ns.Rarity) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            if not seen[id] then
                local cat = GetAchievementCategory and GetAchievementCategory(id)
                local r = cat and info[cat] and root(cat)
                local gname = (r and info[r] and info[r].title) or "Other Midnight"
                -- sub-groups worth telling apart (Pet Battles: Battle, Professions: Mining...)
                if cat and r and cat ~= r and info[cat] then gname = gname .. ": " .. info[cat].title end
                add(gname, id)
            end
        end
    end
    table.sort(order, function(a, b) return (a.total - a.done) > (b.total - b.done) end)
    for _, g in ipairs(order) do table.sort(g.missing, function(a, b) return a.name < b.name end) end
    self.dash = order
    return order
end

-- rough hours left: routable steps (work + ~45s travel each) + counters at your pace
function X:HoursLeft()
    local steps, secs = 0, 0
    for _, t in ipairs(ns.Tasks) do
        if t.pts and not t.dynamic and not ns:IsDone(t) and t.route ~= false then
            steps = steps + 1
            local k = ns.KIND[t.kind]
            secs = secs + (t.work or (k and k.work) or 15) + 45 + (#t.pts - 1) * 30
        end
    end
    local counterSecs, counted = 0, 0
    for _, id in ipairs(collectCounters()) do
        local eta = self:Eta(id)
        if eta then counterSecs = counterSecs + eta; counted = counted + 1 end
    end
    return steps, secs, counterSecs, counted
end

-------------------------------------------------------------------------------
-- Tabs
-------------------------------------------------------------------------------
function X:CreateWeekTab()
    local page = ns.UI.pages.week
    local Cc = C()
    local timers = W().Font(page, 11, Cc.dim, nil, ns.FONT_NARROW)
    timers:SetPoint("TOPLEFT", 10, -10)
    timers:SetPoint("RIGHT", page, "RIGHT", -10, 0)
    self.weekTimers = timers

    local list = W().VirtualList(page, 50, function(parent)
        local r = CreateFrame("Button", nil, parent)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetPoint("TOPLEFT", 0, -2); r.bg:SetPoint("BOTTOMRIGHT", 0, 2)
        r.bg:SetColorTexture(1, 1, 1, 0.03)
        r.header = W().Font(r, 11, Cc.accent)
        r.header:SetPoint("BOTTOMLEFT", 4, 6)
        r.name = W().Font(r, 12, Cc.text)
        r.name:SetPoint("TOPLEFT", 8, -6)
        r.name:SetPoint("RIGHT", r, "RIGHT", -110, 0)
        r.status = W().Font(r, 11, Cc.dim, nil, ns.FONT_NARROW)
        r.status:SetPoint("TOPRIGHT", -6, -7)
        r.status:SetJustifyH("RIGHT")
        r.how = W().Font(r, 10, Cc.dim, nil, ns.FONT_NARROW)
        r.how:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
        r.how:SetPoint("RIGHT", r, "RIGHT", -6, 0)
        r.how:SetWordWrap(true)
        r.how:SetMaxLines(2)
        r:SetScript("OnEnter", function(self)
            if self.item and self.item.task then W().TaskTooltip(self, self.item.task) return end
            if self.item and not self.item.weekly and not self.item.achs and not self.item.header
                and ((self.name.IsTruncated and self.name:IsTruncated()) or (self.how.IsTruncated and self.how:IsTruncated())) then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(self.item.name or self.item.text or "", 1, 1, 1, true)
                if self.item.how then GameTooltip:AddLine(self.item.how, 0.8, 0.82, 0.86, true) end
                GameTooltip:Show()
                return
            end
            if self.item and (self.item.weekly or self.item.achs) then
                local achs = self.item.weekly and self.item.weekly.achs or self.item.achs
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(self.item.name, 1, 1, 1)
                GameTooltip:AddLine(self.item.how, 0.8, 0.82, 0.86, true)
                GameTooltip:AddLine(" ")
                for _, a in ipairs(achs) do
                    if not achDone(a) then
                        local cur, tot = ns:AchProgress(a)
                        GameTooltip:AddLine(string.format("%s  |cff9aa1ad%d/%d|r", achName(a), cur or 0, tot or 0), 0.45, 0.78, 0.95)
                    end
                end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Click: load these steps into the guide", 0.45, 0.48, 0.55)
                if self.item.weekly then
                    GameTooltip:AddLine("Right-click: mark done / not done this week", 0.45, 0.48, 0.55)
                end
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- Click loads the row's achievement into the guide (its steps only, as
        -- Alt-click in the achievement window does), with this row's step first.
        local function achOf(t)
            for _, ref in ipairs({ t.ach or false, t.soloAch or false, t.alsoFor or false }) do
                local id = ref and ns:ResolveAch(ref)
                if id and not achDone(id) then return id end
            end
        end
        r:SetScript("OnClick", function(self, btn)
            local it = self.item
            if not it then return end
            if it.weekly then
                -- right-click: mark done / not done this week
                if btn == "RightButton" then X:ToggleWeekly(it.weekly) return end
                for _, a in ipairs(it.weekly.achs) do
                    local id = ns:ResolveAch(a)
                    if id and not achDone(id) then X:RouteAchievement(id) return end
                end
                ns:Print(it.name .. ": nothing left to route.")
            elseif it.achs then
                -- a limited-time event: route its first unfinished achievement
                for _, a in ipairs(it.achs) do
                    local id = ns:ResolveAch(a)
                    if id and not achDone(id) then X:RouteAchievement(id) return end
                end
            elseif it.abundance and btn ~= "RightButton" and ns.Abundance then ns.Abundance:Open()
            elseif it.task then
                if btn == "RightButton" then W().TaskMenu(self, it.task) return end
                local id = achOf(it.task)
                if id then X:RouteAchievement(id) end
                ns:Pin(it.task)
                ns.UI:SelectTab("route")
            end
        end)
        return r
    end, function(r, it)
        r.item = it
        if it.header then
            r.bg:Hide(); r.name:Hide(); r.status:Hide(); r.how:Hide()
            r.header:Show(); r.header:SetText(it.header)
            return
        end
        r.header:Hide(); r.bg:Show(); r.name:Show(); r.how:Show(); r.status:Show()
        if it.text then
            r.name:SetText("|cff9aa1ad" .. it.text .. "|r"); r.how:SetText(""); r.status:SetText("")
            return
        end
        if it.live then
            r.name:SetText(it.task.name)
            r.status:SetText("|cff5ce680LIVE|r")
            local p = it.task.pts[ns:Sub(it.task)]
            r.how:SetText(p and p[4] or it.task.tldr)
            return
        end
        r.name:SetText(it.name)
        r.status:SetText(it.status or "")
        r.how:SetText(it.how or "")
    end)
    list:SetPoint("TOPLEFT", timers, "BOTTOMLEFT", -4, -8)
    list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -6, 10)
    self.weekList = list
end

-------------------------------------------------------------------------------
-- Plan tab: which Midnight achievement to do next. Every one you haven't
-- earned, ranked by how soon VAchieve can finish it for you:
--   Quick here        routed steps in the zone you're in, fewest minutes first
--   Quick elsewhere   routed steps in other zones
--   At your pace      counters, by the time your own recent pace says is left
--   Needs you         no map steps: activities, reputation, group content,
--                     closest to done first
-- Click routes the achievement on its own; right-click opens or tracks it.
-------------------------------------------------------------------------------
local PLAN_SECTIONS = {
    {key = "easy", label = "EASY PICKS"},
    {key = "long", label = "START NOW: LONG LEAD"},
    {key = "here", label = "QUICK HERE"},
    {key = "away", label = "QUICK ELSEWHERE"},
    {key = "pace", label = "AT YOUR PACE"},
    {key = "manual", label = "NEEDS YOU"},
}

local EASY_PICKS = 8

-- per achievement: routed steps left, their rough seconds, and whether any is in this zone
local function stepIndex()
    local idx = {}
    local stop = ns:ActiveStop()
    for _, t in ipairs(ns.Tasks) do
        if t.pts and not ns:IsDone(t) then
            local a = (t.ach and ns:ResolveAch(t.ach)) or t.soloAch
            if a then
                local e = idx[a]
                if not e then e = {steps = 0, secs = 0}; idx[a] = e end
                e.steps = e.steps + 1
                local k = ns.KIND[t.kind]
                e.secs = e.secs + (t.work or (k and k.work) or 15) + 45 + (#t.pts - 1) * 30
                if stop and t.stop == stop.key then e.here = true end
            end
        end
    end
    return idx
end

local function critProgress(id)
    local n = GetAchievementNumCriteria and GetAchievementNumCriteria(id) or 0
    if n == 0 then return nil end
    if n == 1 then
        local _, _, done, q, req = GetAchievementCriteriaInfo(id, 1)
        if done then return 1 end
        if type(req) == "number" and req > 1 and type(q) == "number" then return q / req, q, req end
        return 0
    end
    local done = 0
    for i = 1, n do
        local _, _, d = GetAchievementCriteriaInfo(id, i)
        if d then done = done + 1 end
    end
    return done / n, done, n
end

function X:PlanData()
    local groups = self.dash or self:BuildDashboard()
    local idx = stepIndex()
    local secs = {easy = {}, long = {}, here = {}, away = {}, pace = {}, manual = {}}
    local done, total, routedSecs = 0, 0, 0
    local rewardsOnly = ns.db.ui.planRewards
    local seen = {}
    for _, g in ipairs(groups) do
        done, total = done + g.done, total + g.total
        for _, m in ipairs(g.missing) do
            if not seen[m.id] then
                seen[m.id] = true
                local reward = select(11, GetAchievementInfo(m.id))
                reward = (type(reward) == "string" and reward ~= "") and reward or nil
                if not rewardsOnly or reward then
                    local pct, have, need = critProgress(m.id)
                    local it = {id = m.id, name = m.name, points = m.points, group = g.name, reward = reward,
                        pct = pct, have = have, need = need}
                    local e = idx[m.id]
                    local eta = self:Eta(m.id)
                    if e then
                        it.steps, it.secs = e.steps, e.secs
                        routedSecs = routedSecs + e.secs
                        local list = e.here and secs.here or secs.away
                        list[#list + 1] = it
                    elseif eta then
                        it.secs = eta
                        secs.pace[#secs.pace + 1] = it
                    else
                        secs.manual[#secs.manual + 1] = it
                    end
                end
            end
        end
    end
    local byTime = function(a, b)
        if a.secs ~= b.secs then return a.secs < b.secs end
        return a.name < b.name
    end
    table.sort(secs.here, byTime)
    table.sort(secs.away, byTime)
    table.sort(secs.pace, byTime)
    table.sort(secs.manual, function(a, b)
        local pa, pb = a.pct or 0, b.pct or 0
        if pa ~= pb then return pa > pb end
        return a.name < b.name
    end)
    -- Easy picks: the ones most players already have (Data for Azeroth
    -- snapshot), nudged up when you're part-way or VAchieve can route them
    local rar = ns.Rarity or {}
    local cand = {}
    for _, key in ipairs({"here", "away", "pace", "manual"}) do
        for _, it in ipairs(secs[key]) do
            local r = rar[it.id]
            if r and r >= 1 then
                it.easyScore = r + (it.pct or 0) * 25 + (it.steps and 5 or 0)
                cand[#cand + 1] = it
            end
        end
    end
    table.sort(cand, function(a, b)
        if a.easyScore ~= b.easyScore then return a.easyScore > b.easyScore end
        return a.name < b.name
    end)
    for i = 1, math.min(EASY_PICKS, #cand) do secs.easy[i] = cand[i] end
    -- Start now: gated by weekly resets, the most resets left first. These
    -- set the calendar for "every achievement", so start them early.
    if ns.LongLead and self.ResetsLeft then
        local byId = {}
        for _, key in ipairs({"here", "away", "pace", "manual"}) do
            for _, it in ipairs(secs[key]) do byId[it.id] = it end
        end
        for _, e in ipairs(ns.LongLead) do
            local it = byId[e[1]]
            local n = it and self:ResetsLeft(e)
            if n then
                it.resets, it.resetWhy = n, e.why
                secs.long[#secs.long + 1] = it
            end
        end
        table.sort(secs.long, function(a, b)
            if a.resets ~= b.resets then return a.resets > b.resets end
            return a.name < b.name
        end)
    end
    local rows = {}
    for _, s in ipairs(PLAN_SECTIONS) do
        local list = secs[s.key]
        if #list > 0 then
            local folded = ns.db.ui.planFold and ns.db.ui.planFold[s.key]
            rows[#rows + 1] = {section = s, count = #list, folded = folded}
            if not folded then for _, it in ipairs(list) do rows[#rows + 1] = it end end
        end
    end
    return rows, done, total, routedSecs
end

function X:CreatePlanTab()
    local page = ns.UI.pages.plan
    local Cc = C()
    local head = W().Font(page, 13, Cc.text)
    head:SetPoint("TOPLEFT", 10, -9)
    self.planHead = head
    local bar = W().ProgressBar(page, 3)
    bar:SetPoint("TOPLEFT", 10, -28)
    bar:SetPoint("TOPRIGHT", -10, -28)
    self.planBar = bar
    local sub = W().Font(page, 10, Cc.faint, nil, ns.FONT_NARROW)
    sub:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -4)
    self.planSub = sub
    -- only achievements that give something (mount, title, pet, toy, decor)
    local rew = W().Toggle(page, "Rewards only", 18, function() return ns.db.ui.planRewards end,
        function() ns.db.ui.planRewards = not ns.db.ui.planRewards or nil; X:FillPlan() end)
    rew:SetPoint("TOPRIGHT", -10, -5)
    rew:Sync()
    self.planRew = rew
    local ab = W().Button(page, "Abundance", 76, 18, function() if ns.Abundance then ns.Abundance:Toggle() end end, "outline")
    ab.label:SetFont(ns.FONT_NARROW, 11, "")
    ab:SetPoint("TOPRIGHT", -10, -31)
    sub:SetPoint("RIGHT", ab, "LEFT", -6, 0)
    self.planAb = ab

    local list = W().VirtualList(page, 34, function(parent)
        local r = CreateFrame("Button", nil, parent)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.hl = r:CreateTexture(nil, "BACKGROUND")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(1, 1, 1, 0.05)
        r.hl:Hide()
        r.head = W().Font(r, 10, Cc.accent)
        r.head:SetPoint("BOTTOMLEFT", 4, 5)
        r.name = W().Font(r, 12, Cc.text)
        r.name:SetPoint("TOPLEFT", 6, -4)
        r.name:SetPoint("RIGHT", r, "RIGHT", -66, 0)
        r.time = W().Font(r, 11, Cc.gold, nil, ns.FONT_NARROW)
        r.time:SetPoint("TOPRIGHT", -6, -4)
        r.time:SetJustifyH("RIGHT")
        r.meta = W().Font(r, 10, Cc.dim, nil, ns.FONT_NARROW)
        r.meta:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
        r.meta:SetPoint("RIGHT", r, "RIGHT", -66, 0)
        r.bar = W().ProgressBar(r, 2)
        r.bar:SetPoint("BOTTOMRIGHT", -6, 7)
        r.bar:SetWidth(50)
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            local it = self.item
            if it and it.id then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                local link = GetAchievementLink(it.id)
                if link then GameTooltip:SetHyperlink(link) end
                local eta = X:EtaText(it.id)
                if eta then GameTooltip:AddLine(eta, 0.6, 0.85, 1) end
                local how = ns.AchNotes and ns.AchNotes[it.id]
                if how then GameTooltip:AddLine("How: " .. how, 1, 0.82, 0.3, true) end
                if it.resets then
                    GameTooltip:AddLine(string.format("At least %d weekly reset%s left: %s", it.resets, it.resets == 1 and "" or "s", it.resetWhy or ""), 1, 0.65, 0.3, true)
                end
                local evTag = X.EventTag and X:EventTag(it.id)
                if evTag then GameTooltip:AddLine(evTag) end
                if ns.GroupText and ns.GroupText[it.id] then
                    GameTooltip:AddLine("Group content: right-click for Premade Groups listing text", 0.6, 0.8, 1)
                end
                local r = ns.Rarity and ns.Rarity[it.id]
                if r then
                    GameTooltip:AddLine(string.format("%s%% of players have this (%s, %s)", r, ns.RaritySource or "?", ns.RarityDate or "?"), 0.55, 0.82, 0.55)
                end
                GameTooltip:AddLine(it.steps and "Click: route just this achievement" or "Click: put it in Focus (no map steps)", 0.25, 0.78, 0.94)
                GameTooltip:AddLine("Right-click: open / track", 0.45, 0.48, 0.55)
                GameTooltip:Show()
            elseif it and it.section then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(it.section.label, 1, 1, 1)
                GameTooltip:AddLine("Click to fold / unfold.", 0.75, 0.78, 0.84)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self, button)
            local it = self.item
            if not it then return end
            if it.section then
                ns.db.ui.planFold = ns.db.ui.planFold or {}
                ns.db.ui.planFold[it.section.key] = not ns.db.ui.planFold[it.section.key] or nil
                X:FillPlan(true)
                return
            end
            if button == "RightButton" then
                if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
                MenuUtil.CreateContextMenu(self, function(_, root)
                    root:CreateTitle(it.name)
                    root:CreateButton("|cff40c8f0Route this achievement only|r", function() X:RouteAchievement(it.id) end)
                    local gt = ns.GroupText and ns.GroupText[it.id]
                    if gt and X.ShowCopy then
                        root:CreateButton("Premade group listing text", function() X:ShowCopy(it.name, gt) end)
                    end
                    if ns.Abundance and ns.Abundance:Covers(it.id) then
                        root:CreateButton("Abundance planner", function() ns.Abundance:Open() end)
                    end
                    if OpenAchievementFrameToAchievement then
                        root:CreateButton("Open achievement", function() OpenAchievementFrameToAchievement(it.id) end)
                    end
                    if C_ContentTracking and C_ContentTracking.StartTracking and Enum.ContentTrackingType then
                        root:CreateButton("Track in the quest list", function()
                            pcall(C_ContentTracking.StartTracking, Enum.ContentTrackingType.Achievement, it.id)
                        end)
                    end
                end)
                return
            end
            if ns.Abundance and ns.Abundance:Covers(it.id) then ns.Abundance:Open() return end
            X:RouteAchievement(it.id)
            -- routed: show the route (without steps it lands in Focus on its own)
            if it.steps and ns.UI then ns.UI:SelectTab("route") end
        end)
        return r
    end, function(r, it)
        r.item = it
        local Cc2 = C()
        if it.section then
            r.hl:SetShown(false)
            for _, k in ipairs({"name", "time", "meta", "bar"}) do r[k]:Hide() end
            r.head:Show()
            r.head:SetText((it.folded and "+ " or "- ") .. it.section.label .. "  |cff5f6672" .. it.count .. "|r")
            return
        end
        r.head:Hide()
        for _, k in ipairs({"name", "time", "meta"}) do r[k]:Show() end
        r.name:SetText(it.name)
        if it.secs then
            r.time:SetText((it.steps and "" or "|cff9fd0ff") .. "~" .. ns.FormatTimeShort(it.secs) .. "|r")
        else
            r.time:SetText(it.pct and it.need and ("|cff9aa1ad" .. it.have .. "/" .. it.need .. "|r") or "")
        end
        local bits = {}
        if it.steps then bits[#bits + 1] = it.steps .. (it.steps == 1 and " step" or " steps") end
        if it.resets then bits[#bits + 1] = "|cffffd24d" .. it.resets .. (it.resets == 1 and " reset" or " resets") .. " left|r" end
        local evTag = X.EventTag and X:EventTag(it.id)
        if evTag then bits[#bits + 1] = evTag end
        local rar = ns.Rarity and ns.Rarity[it.id]
        if rar then bits[#bits + 1] = "|cff8fd18f" .. rar .. "% have it|r" end
        if it.points and it.points > 0 then bits[#bits + 1] = it.points .. " pts" end
        if it.reward then bits[#bits + 1] = "|cffffd24d" .. it.reward:gsub("^Reward: ", "") .. "|r" end
        if not it.reward then bits[#bits + 1] = "|cff5f6672" .. it.group .. "|r" end
        r.meta:SetText(table.concat(bits, "  ·  "))
        if it.pct and it.pct > 0 then
            r.bar:Show()
            r.bar:SetProgress(it.pct, Cc2.accent)
        else
            r.bar:Hide()
        end
    end)
    list:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", -4, -6)
    list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -6, 8)
    self.planList = list
end

function X:FillPlan(keep)
    if not self.planList then return end
    local rows, done, total, routed = self:PlanData()
    if total == 0 then
        self.planHead:SetText("Midnight")
        self.planSub:SetText("No achievement data yet. Open the achievement window once and this fills in.")
        self.planBar:SetProgress(0)
        self.dash = nil
        self.planList:SetData({}, keep)
        return
    end
    self.planHead:SetText(string.format("Midnight  |cff40c8f0%d%%|r  |cff9aa1ad%d left|r", floor(done / total * 100 + 0.5), total - done))
    self.planBar:SetProgress(done / total, C().accent)
    self.planSub:SetText(string.format("~%s of routed steps left. Click one to route it.", ns.FormatTimeShort(routed)))
    self.planRew:Sync()
    self.planList:SetData(rows, keep)
end

function X:EnsureTabs()
    if self.tabsBuilt or not (ns.UI and ns.UI.pages and ns.UI.pages.week) then return end
    self.tabsBuilt = true
    self:CreateWeekTab()
    self:CreatePlanTab()
end

function X:OnTab(key)
    self:EnsureTabs()
    if key == "plan" then
        self.dash = nil -- rebuild on open
        self:FillPlan()
    elseif key == "week" then
        self:Refresh("week")
    end
end

function X:Refresh(tab)
    self:EnsureTabs()
    if tab == "week" and self.weekList then
        self.weekTimers:SetText(string.format("Daily reset in |cffffffff%s|r   |   Weekly reset in |cffffffff%s|r",
            ns.FormatTime(secsToDaily() or 0), ns.FormatTime(secsToWeekly() or 0)))
        self.weekList:SetData(self:WeekData(), true)
    elseif tab == "plan" then
        self:FillPlan(true)
    end
end

-------------------------------------------------------------------------------
-- Wiring
-------------------------------------------------------------------------------
local f = CreateFrame("Frame")
local acc, sampleAcc = 0, 0
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("LOOT_OPENED")
f:RegisterEvent("GOSSIP_SHOW")
f:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
f:RegisterEvent("CRITERIA_UPDATE")
f:RegisterEvent("ACHIEVEMENT_EARNED")
f:SetScript("OnEvent", function(_, ev, arg)
    if ev == "PLAYER_LOGIN" then
        if ns.Off() then f:UnregisterAllEvents() return end
        X:ApplyLearned()
        X:ApplyFocus()
        X:EnsureTabs()
        if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Blizzard_AchievementUI") then X:HookAchievementUI() end
        f:SetScript("OnUpdate", function(_, el)
            if ns.cdb then ns.cdb.played = (ns.cdb.played or 0) + el end
            acc = acc + el
            sampleAcc = sampleAcc + el
            if acc >= 5 then
                acc = 0
                X:CheckAlarms()
                if ns.UI and ns.UI.tab == "week" and ns.UI.frame and ns.UI.frame:IsShown() then X:Refresh("week") end
            end
            if sampleAcc >= 60 then sampleAcc = 0; X:SampleCounters() end
        end)
        C_Timer.After(5, function() X:SampleCounters() end)
    elseif ev == "ADDON_LOADED" and arg == "Blizzard_AchievementUI" then
        X:HookAchievementUI()
    elseif ev == "ADDON_LOADED" and arg == "Krowi_AchievementFilter" then
        X:HookKrowi()
    elseif ev == "ACHIEVEMENT_EARNED" then
        X:ResetCounters()
        X.dash = nil
    elseif ev == "CRITERIA_UPDATE" then
        local now = GetTime()
        if now - (X.lastCrit or 0) > 10 then
            X.lastCrit = now
            C_Timer.After(1, function() X:SampleCounters() end)
        end
    else
        X:RecordInteract()
    end
end)

-------------------------------------------------------------------------------
-- Minimap button (drag around the edge; left = window, right = arrow)
-------------------------------------------------------------------------------
function X:CreateMinimapButton()
    if self.mm or not Minimap then return end
    local db = ns.db.minimap
    local b = CreateFrame("Button", "VAchieveMinimapButton", Minimap)
    self.mm = b
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\Achievement_General")
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    local function place()
        local a = math.rad(db.angle or 210)
        local r = (Minimap:GetWidth() / 2) + 5
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
    end
    place()
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            db.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then ns.Arrow:Toggle() else ns.UI:Toggle() end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff40c8f0V|rAchieve")
        local t, p = ns:Current()
        if t then
            GameTooltip:AddLine(p and p[4] or t.tldr, 1, 0.82, 0.3, true)
            if ns.curDist then GameTooltip:AddLine(ns.FormatDist(ns.curDist) .. " away", 0.7, 0.72, 0.78) end
        else
            GameTooltip:AddLine("No step in this scope right now.", 0.7, 0.72, 0.78)
        end
        local m = ns.routeMeta
        if m and m.count and m.count > 0 then
            GameTooltip:AddLine(string.format("%d steps to go, ~%s", m.count, ns.FormatTime(m.total)), 0.7, 0.72, 0.78)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Daily reset", ns.FormatTime(secsToDaily() or 0), 0.6, 0.63, 0.7, 1, 1, 1)
        GameTooltip:AddDoubleLine("Weekly reset", ns.FormatTime(secsToWeekly() or 0), 0.6, 0.63, 0.7, 1, 1, 1)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Left-click: window   Right-click: arrow   Drag: move", 0.45, 0.48, 0.55)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetShown(not db.hide)
end

function X:ToggleMinimap(show)
    ns.db.minimap.hide = not show
    if self.mm then self.mm:SetShown(show) elseif show then self:CreateMinimapButton() end
end

local mmf = CreateFrame("Frame")
mmf:RegisterEvent("PLAYER_LOGIN")
mmf:SetScript("OnEvent", function() if not ns.Off() then X:CreateMinimapButton() end end)
