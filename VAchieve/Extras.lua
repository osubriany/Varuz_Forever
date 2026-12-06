-------------------------------------------------------------------------------
-- VAchieve Extras
--   * Week tab: what's up right now, daily + weekly lockouts with reset timers
--   * Counter ETAs measured from your own pace
--   * Event alarms when a needed timed step goes live
--   * "Route this" from Blizzard's achievement window (Alt-click / button)
--   * Progress tab: Midnight completion dashboard
--   * Learned waypoint corrections
-------------------------------------------------------------------------------
local _, varuz = ...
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
    local _, name = id and GetAchievementInfo(id)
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
    rows[#rows + 1] = {name = "Abundance cave", task = caveUp,
        status = caveUp and ("|cff5ce680" .. caveUp.name .. "|r") or "|cff9aa1adunknown|r",
        how = "The active cave rotates every 8 hours."}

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

function X:CheckAlarms()
    if not (ns.db and ns.db.opts.alarms) then return end
    ns.cdb.alarmSeen = ns.cdb.alarmSeen or {}
    local seen, now = ns.cdb.alarmSeen, time()
    for _, t in ipairs(ns.Tasks) do
        if alarmWorthy(t) then
            local live = ns:IsActive(t) or (t.wq and ns:WorldQuestUp(t.wq))
            if live and not ns:IsDone(t) then
                local last = seen[t.id]
                if not last or now - last > QUIET then
                    alarmQueue[#alarmQueue + 1] = "|cff40c8f0VAchieve:|r " .. t.name .. " is up!"
                end
                seen[t.id] = now
            end
        end
    end
    for id, last in pairs(seen) do
        if now - last > QUIET then seen[id] = nil end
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
    local byStop, list = {}, {}
    for _, t in ipairs(ns.Tasks) do
        if ns:ResolveAch(t.ach) == id and not ns:IsDone(t) then
            list[#list + 1] = t
            if t.pts then byStop[t.stop] = (byStop[t.stop] or 0) + 1 end
        end
    end
    local best, bestN
    for k, n in pairs(byStop) do if not bestN or n > bestN then best, bestN = k, n end end
    if best then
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
        ns.UI:SelectTab("route")
    else
        ns.cdb.focus[id] = true
        self:ApplyFocus()
        ns:InvalidateState()
        ns:InvalidateZoneAch()
        ns:Dirty("focus")
        ns:Print(string.format("|cffffd24d%s|r has no map steps yet: added to your Focus list (Ongoing tab) with its missing criteria.", name))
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

local hookedAchUI = false
function X:HookAchievementUI()
    if hookedAchUI or not AchievementFrame then return end
    hookedAchUI = true
    if AchievementTemplateMixin and AchievementTemplateMixin.ProcessClick then
        local orig = AchievementTemplateMixin.ProcessClick
        AchievementTemplateMixin.ProcessClick = function(btn, ...)
            local data = btn.GetElementData and btn:GetElementData()
            local id = data and data.id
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
    local _, name, _, done = self.lastAch and GetAchievementInfo(self.lastAch)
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
            if self.item and not self.item.weekly and not self.item.header
                and ((self.name.IsTruncated and self.name:IsTruncated()) or (self.how.IsTruncated and self.how:IsTruncated())) then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(self.item.name or self.item.text or "", 1, 1, 1, true)
                if self.item.how then GameTooltip:AddLine(self.item.how, 0.8, 0.82, 0.86, true) end
                GameTooltip:Show()
                return
            end
            if self.item and self.item.weekly then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(self.item.name, 1, 1, 1)
                GameTooltip:AddLine(self.item.how, 0.8, 0.82, 0.86, true)
                GameTooltip:AddLine(" ")
                for _, a in ipairs(self.item.weekly.achs) do
                    if not achDone(a) then
                        local cur, tot = ns:AchProgress(a)
                        GameTooltip:AddLine(string.format("%s  |cff9aa1ad%d/%d|r", achName(a), cur or 0, tot or 0), 0.45, 0.78, 0.95)
                    end
                end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Click: mark done / not done this week", 0.45, 0.48, 0.55)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self, btn)
            local it = self.item
            if not it then return end
            if it.weekly then X:ToggleWeekly(it.weekly)
            elseif it.task then
                if btn == "RightButton" then W().TaskMenu(self, it.task) else ns:Pin(it.task); ns.UI:SelectTab("route") end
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

function X:CreateProgressTab()
    local page = ns.UI.pages.progress
    local Cc = C()
    local big = W().Font(page, 20, Cc.text)
    big:SetPoint("TOPLEFT", 12, -12)
    self.pBig = big
    local sub = W().Font(page, 11, Cc.dim, nil, ns.FONT_NARROW)
    sub:SetPoint("TOPLEFT", big, "BOTTOMLEFT", 0, -4)
    sub:SetPoint("RIGHT", page, "RIGHT", -12, 0)
    sub:SetWordWrap(true)
    sub:SetMaxLines(3)
    self.pSub = sub
    local bar = W().ProgressBar(page, 6)
    bar:SetPoint("TOPLEFT", 12, -62)
    bar:SetPoint("TOPRIGHT", -12, -62)
    self.pBar = bar
    self.pOpen = {}

    local list = W().VirtualList(page, 30, function(parent)
        local r = CreateFrame("Button", nil, parent)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.hl = r:CreateTexture(nil, "BACKGROUND")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(1, 1, 1, 0.05)
        r.hl:Hide()
        r.name = W().Font(r, 12, Cc.text)
        r.name:SetPoint("TOPLEFT", 6, -4)
        r.name:SetPoint("RIGHT", r, "RIGHT", -96, 0)
        r.count = W().Font(r, 11, Cc.gold, nil, ns.FONT_NARROW)
        r.count:SetPoint("TOPRIGHT", -6, -4)
        r.count:SetJustifyH("RIGHT")
        r.bar = W().ProgressBar(r, 3)
        r.bar:SetPoint("BOTTOMLEFT", 6, 5)
        r.bar:SetPoint("BOTTOMRIGHT", -6, 5)
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            local it = self.item
            if it and it.id then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                local link = GetAchievementLink(it.id)
                if link then GameTooltip:SetHyperlink(link) end
                local eta = X:EtaText(it.id)
                if eta then GameTooltip:AddLine(eta, 0.6, 0.85, 1) end
                GameTooltip:AddLine("Click: route it in VAchieve", 0.45, 0.48, 0.55)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            local it = self.item
            if not it then return end
            if it.group then
                X.pOpen[it.group.name] = not X.pOpen[it.group.name]
                X:FillProgress(true)
            elseif it.id then
                X:RouteAchievement(it.id)
            end
        end)
        return r
    end, function(r, it)
        r.item = it
        local Cc2 = C()
        if it.group then
            local g = it.group
            local open = X.pOpen[g.name]
            r.name:SetFont(ns.FONT, 12, "")
            r.name:SetText((open and "|cff40c8f0- |r" or "|cff40c8f0+ |r") .. g.name)
            r.count:SetText(string.format("%d/%d  |cff9aa1ad%d pts left|r", g.done, g.total, g.ptsLeft))
            r.bar:Show()
            r.bar:SetProgress(g.total > 0 and g.done / g.total or 0, g.done == g.total and Cc2.green or Cc2.accent)
        else
            r.name:SetFont(ns.FONT_NARROW, 12, "")
            r.name:SetText("     " .. it.name)
            local eta = X:Eta(it.id)
            r.count:SetText(eta and ("|cff9fd0ff~" .. ns.FormatTimeShort(eta) .. "|r") or ("|cff9aa1ad" .. (it.points or 0) .. "|r"))
            r.bar:Hide()
        end
    end)
    list:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", -6, -10)
    list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -6, 10)
    self.pList = list
end

function X:FillProgress(keep)
    if not self.pList then return end
    local groups = self.dash or self:BuildDashboard()
    local done, total, pts = 0, 0, 0
    local rows = {}
    for _, g in ipairs(groups) do
        done, total, pts = done + g.done, total + g.total, pts + g.ptsLeft
        rows[#rows + 1] = {group = g}
        if self.pOpen[g.name] then
            for _, m in ipairs(g.missing) do rows[#rows + 1] = m end
        end
    end
    if total == 0 then
        self.pBig:SetText("Midnight")
        self.pSub:SetText("No achievement data yet. Open the achievement window once (or wait a few seconds after login) and this fills in.")
        self.pBar:SetProgress(0)
        self.dash = nil
        self.pList:SetData({}, keep)
        return
    end
    local pct = total > 0 and floor(done / total * 100 + 0.5) or 0
    self.pBig:SetText(string.format("Midnight  |cff40c8f0%d%%|r", pct))
    local steps, secs, csecs, cn = self:HoursLeft()
    self.pSub:SetText(string.format("%d of %d achievements done, %d points left.\n%d routed steps (~%s) + %d counters at your pace (~%s). Click a group to expand, an achievement to route it.",
        done, total, pts, steps, ns.FormatTimeShort(secs), cn, ns.FormatTimeShort(csecs)))
    self.pBar:SetProgress(total > 0 and done / total or 0, C().accent)
    self.pList:SetData(rows, keep)
end

function X:EnsureTabs()
    if self.tabsBuilt or not (ns.UI and ns.UI.pages and ns.UI.pages.week) then return end
    self.tabsBuilt = true
    self:CreateWeekTab()
    self:CreateProgressTab()
end

function X:OnTab(key)
    self:EnsureTabs()
    if key == "progress" then
        self.dash = nil -- rebuild on open
        self:FillProgress()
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
    elseif tab == "progress" then
        self:FillProgress(true)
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
