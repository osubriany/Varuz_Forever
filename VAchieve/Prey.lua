-------------------------------------------------------------------------------
-- VAchieve Prey helper
--
-- When Astalor's Hunt Table is open (CovenantMissionFrame map), read the target
-- pins on it and show which of them still advance an unfinished achievement.
-- A target "counts" when one of these is not done yet:
--   * an achievement criterion with the target's name (Gotta Hunt Them All,
--     Prey: Normal/Hard/Nightmare Mode I-III, and any other Prey achievement)
--   * the decor-bust achievements that need one of two specific targets
--   * 'Tis But A Scratch (any Nightmare target)
-- Difficulty must match where the achievement names one.
-------------------------------------------------------------------------------
local _, varuz = ...
local CreateFrame, C_Timer = varuz.PerfScope("VAchieve Prey") -- timed under /varuz perf deep
varuz.VA = varuz.VA or {} -- VAchieve keeps its own table inside Varuz Forever
local ns = varuz.VA

local Prey = {}
ns.Prey = Prey

local PIN_POOL = "AdventureMap_QuestOfferPinTemplate"
local norm = ns.norm

-- Difficulty is read from the pin description (English client).
local DIFF_PARSE = {{"Nightmare", "Nightmare"}, {"Hard", "Hard"}}
local DIFF_COLOR = {
    Nightmare = {0.78, 0.35, 1.00},
    Hard      = {1.00, 0.55, 0.25},
    Normal    = {0.45, 0.85, 0.50},
}

-- Achievements whose criteria are target names. diff = nil means any difficulty.
local NAMED = {
    {id = 62383, diff = nil,         short = "Gotta Hunt Them All"},
    {id = 61387, diff = "Normal",    short = "Normal Mode"},
    {id = 61386, diff = "Normal",    short = "Normal Mode"},
    {id = 42701, diff = "Normal",    short = "Normal Mode"},
    {id = 61389, diff = "Hard",      short = "Hard Mode"},
    {id = 61388, diff = "Hard",      short = "Hard Mode"},
    {id = 42702, diff = "Hard",      short = "Hard Mode"},
    {id = 61392, diff = "Nightmare", short = "Nightmare Mode"},
    {id = 61391, diff = "Nightmare", short = "Nightmare Mode"},
    {id = 42703, diff = "Nightmare", short = "Nightmare Mode"},
}
-- "Kill either of these two" achievements (criteria may not be per-target).
local EITHER = {
    {id = 62156, diff = "Hard",      short = "Anger Management", targets = {"Jo'zolo the Breaker", "Zadu, Fist of Nalorakk"}},
    {id = 62162, diff = "Hard",      short = "Dominating the Void", targets = {"Executor Kaenius", "Imperator Enigmalia"}},
    {id = 62165, diff = "Hard",      short = "A Thorn in the Side", targets = {"Thornspeaker Edgath", "Thorn-Witch Liset"}},
    {id = 62177, diff = "Nightmare", short = "Bloody Green Thumbs", targets = {"Petyoll the Razorleaf", "Lamyne of the Undercroft"}},
    {id = 62183, diff = "Nightmare", short = "A Thorn in the Side (NM)", targets = {"Thornspeaker Edgath", "Thorn-Witch Liset"}},
}
-- Any target of this difficulty helps.
local ANY = {
    {id = 62403, diff = "Nightmare", short = "'Tis But A Scratch", note = "pet Lord Viscera first"},
}

local function completed(id)
    local _, _, _, done = GetAchievementInfo(id)
    return done
end

local function nameMatch(a, b)
    if a == "" or b == "" then return false end
    return a == b or a:find(b, 1, true) or b:find(a, 1, true)
end

-------------------------------------------------------------------------------
-- Achievement model: rebuilt on every scan (cheap: direct ID lookups)
-------------------------------------------------------------------------------
local model = {}
local extraIDs -- other Prey-category achievements, found once by category scan

local function findExtraPreyAchievements()
    if extraIDs then return extraIDs end
    extraIDs = {}
    local known = {}
    for _, a in ipairs(NAMED) do known[a.id] = true end
    for _, a in ipairs(EITHER) do known[a.id] = true end
    for _, a in ipairs(ANY) do known[a.id] = true end
    local cats = GetCategoryList and GetCategoryList() or {}
    for _, cat in ipairs(cats) do
        local title, parent = GetCategoryInfo(cat)
        local ptitle = parent and parent > 0 and GetCategoryInfo(parent) or ""
        if (title and norm(title):find("prey", 1, true)) or (ptitle and norm(ptitle):find("prey", 1, true)) then
            local num = GetCategoryNumAchievements(cat, true) or 0
            for i = 1, num do
                local id, name = GetAchievementInfo(cat, i)
                if id and not known[id] then
                    local n = norm(name or "")
                    local diff = (n:find("nightmare", 1, true) and "Nightmare")
                        or (n:find("hard", 1, true) and "Hard")
                        or (n:find("normal", 1, true) and "Normal") or nil
                    extraIDs[#extraIDs + 1] = {id = id, diff = diff, short = name}
                    known[id] = true
                end
            end
        end
    end
    return extraIDs
end

local function rebuildModel()
    wipe(model)
    local function addNamed(a)
        if completed(a.id) then return end
        local _, name = GetAchievementInfo(a.id)
        local entry = {id = a.id, diff = a.diff, short = a.short or name, name = name, crit = {}}
        local n = GetAchievementNumCriteria(a.id) or 0
        local left, total = 0, 0
        for i = 1, n do
            local str, _, done = GetAchievementCriteriaInfo(a.id, i)
            if str then
                total = total + 1
                if not done then
                    left = left + 1
                    entry.crit[#entry.crit + 1] = norm(str)
                end
            end
        end
        entry.left, entry.total = left, total
        if #entry.crit > 0 then model[#model + 1] = entry end
    end
    for _, a in ipairs(NAMED) do addNamed(a) end
    for _, a in ipairs(findExtraPreyAchievements()) do addNamed(a) end
    for _, a in ipairs(EITHER) do
        if not completed(a.id) then
            local t = {}
            for _, n in ipairs(a.targets) do t[#t + 1] = norm(n) end
            model[#model + 1] = {id = a.id, diff = a.diff, short = a.short, either = t}
        end
    end
    for _, a in ipairs(ANY) do
        if not completed(a.id) then
            model[#model + 1] = {id = a.id, diff = a.diff, short = a.short, any = true, note = a.note}
        end
    end
end

-- Which unfinished achievements would killing this target (at this difficulty) advance?
local function needsFor(title, diff)
    local hits = {}
    local tn = norm(title)
    for _, a in ipairs(model) do
        if not a.diff or a.diff == diff then
            local hit = false
            if a.any then
                hit = true
            elseif a.either then
                for _, n in ipairs(a.either) do if nameMatch(tn, n) then hit = true end end
            else
                for _, c in ipairs(a.crit) do if nameMatch(tn, c) then hit = true; break end end
            end
            if hit then hits[#hits + 1] = a end
        end
    end
    return hits
end

-------------------------------------------------------------------------------
-- Pin scanning
-------------------------------------------------------------------------------
local function pinPool()
    local mt = CovenantMissionFrame and CovenantMissionFrame.MapTab
    return mt and mt.pinPools and mt.pinPools[PIN_POOL]
end

local function parseDiff(desc)
    if type(desc) ~= "string" then return "Normal" end
    for _, d in ipairs(DIFF_PARSE) do
        if desc:find(d[2], 1, true) then return d[1] end
    end
    return "Normal"
end

-- A hunt from the table still in your quest log (finished or not). The table
-- offers nothing new until it is turned in.
function Prey:OpenHunt()
    local known = ns.db and ns.db.preyQuests
    if not known then return nil end
    local now = time()
    for id, q in pairs(known) do
        if C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id) then
            local ready = C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(id)
            return q.title, ready and true or false
        elseif now - (q.at or 0) > 14 * 86400 then
            known[id] = nil -- stale offer
        end
    end
end

Prey.hunts = {}
function Prey:Scan()
    local pool = pinPool()
    if not pool then return false end
    rebuildModel()
    local list = {}
    for pin in pool:EnumerateActive() do
        if pin.questID and pin.title then
            local diff = parseDiff(pin.description)
            local hits = needsFor(pin.title, diff)
            list[#list + 1] = {pin = pin, title = pin.title, diff = diff, questID = pin.questID, hits = hits}
            -- remembered, so an empty table later can name the hunt that blocks it
            if ns.db then
                ns.db.preyQuests = ns.db.preyQuests or {}
                ns.db.preyQuests[pin.questID] = {title = pin.title, at = time()}
            end
        end
    end
    local order = {Nightmare = 1, Hard = 2, Normal = 3}
    table.sort(list, function(a, b)
        if #a.hits ~= #b.hits then return #a.hits > #b.hits end
        if a.diff ~= b.diff then return order[a.diff] < order[b.diff] end
        return a.title < b.title
    end)
    self.hunts = list
    return #list > 0
end

-------------------------------------------------------------------------------
-- Panel
-------------------------------------------------------------------------------
local W, ROW_H = 300, 50

local function Font(parent, size, c, face)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(face or ns.FONT, size, "")
    c = c or ns.C.text
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.8)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function Border(f, bg, edge)
    local t = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    t:SetAllPoints()
    t:SetColorTexture(bg[1], bg[2], bg[3], bg[4] or 1)
    for i = 1, 4 do
        local e = f:CreateTexture(nil, "BORDER")
        e:SetColorTexture(edge[1], edge[2], edge[3], 1)
        if i == 1 then e:SetPoint("TOPLEFT"); e:SetPoint("TOPRIGHT"); e:SetHeight(1)
        elseif i == 2 then e:SetPoint("BOTTOMLEFT"); e:SetPoint("BOTTOMRIGHT"); e:SetHeight(1)
        elseif i == 3 then e:SetPoint("TOPLEFT"); e:SetPoint("BOTTOMLEFT"); e:SetWidth(1)
        else e:SetPoint("TOPRIGHT"); e:SetPoint("BOTTOMRIGHT"); e:SetWidth(1) end
    end
end

-- Pulsing ring placed on a map pin while its row is hovered
local function ensureRing()
    if Prey.ring then return Prey.ring end
    local r = CreateFrame("Frame", nil, UIParent)
    r:SetSize(46, 46)
    r:SetFrameStrata("TOOLTIP")
    local t = r:CreateTexture(nil, "OVERLAY")
    t:SetAllPoints()
    t:SetTexture(ns.MEDIA .. "here.tga")
    t:SetVertexColor(ns.C.gold[1], ns.C.gold[2], ns.C.gold[3], 0.9)
    local ag = r:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local s = ag:CreateAnimation("Scale")
    s:SetScaleFrom(0.8, 0.8); s:SetScaleTo(1.2, 1.2); s:SetDuration(0.45)
    r.anim = ag
    r:Hide()
    Prey.ring = r
    return r
end

function Prey:Create()
    if self.frame then return end
    local C = ns.C
    local f = CreateFrame("Frame", "VAchievePreyPanel", UIParent)
    self.frame = f
    f:SetSize(W, 120)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    Border(f, C.bg, C.border)

    local accent = f:CreateTexture(nil, "OVERLAY")
    accent:SetPoint("TOPLEFT", 1, -1); accent:SetPoint("TOPRIGHT", -1, -1); accent:SetHeight(2)
    accent:SetColorTexture(DIFF_COLOR.Nightmare[1], DIFF_COLOR.Nightmare[2], DIFF_COLOR.Nightmare[3], 0.9)

    local title = Font(f, 14, C.text)
    title:SetPoint("TOPLEFT", 10, -10)
    title:SetText("|cff40c8f0V|rAchieve  |cff9aa1adHunt Table|r")

    local close = CreateFrame("Button", nil, f)
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -6, -6)
    close.t = Font(close, 13, C.dim, ns.FONT_NARROW)
    close.t:SetPoint("CENTER")
    close.t:SetText("X")
    close:SetScript("OnClick", function() f:Hide(); Prey.userClosed = true end)

    local sub = Font(f, 11, C.dim, ns.FONT_NARROW)
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    self.sub = sub

    self.rows = {}
    self.frame:Hide()
end

local function rowFor(i)
    local self = Prey
    local r = self.rows[i]
    if r then return r end
    local C = ns.C
    r = CreateFrame("Button", nil, self.frame)
    r:SetSize(W - 12, ROW_H)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(1, 1, 1, 0.03)
    r.stripe = r:CreateTexture(nil, "ARTWORK")
    r.stripe:SetPoint("TOPLEFT"); r.stripe:SetPoint("BOTTOMLEFT"); r.stripe:SetWidth(3)
    r.name = Font(r, 12, C.text)
    r.name:SetPoint("TOPLEFT", 10, -5)
    r.name:SetPoint("RIGHT", r, "RIGHT", -74, 0)
    r.diff = Font(r, 10, C.dim, ns.FONT_NARROW)
    r.diff:SetPoint("TOPRIGHT", -6, -6)
    r.diff:SetJustifyH("RIGHT")
    r.tags = Font(r, 10, C.dim, ns.FONT_NARROW)
    r.tags:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    r.tags:SetPoint("RIGHT", r, "RIGHT", -6, 0)
    r.tags:SetWordWrap(true)
    r.tags:SetMaxLines(2)
    r:SetScript("OnEnter", function(row)
        row.bg:SetColorTexture(1, 1, 1, 0.08)
        local h = row.hunt
        if not h then return end
        -- highlight the pin on the map
        if h.pin and h.pin:IsShown() then
            local ring = ensureRing()
            ring:ClearAllPoints()
            ring:SetPoint("CENTER", h.pin, "CENTER")
            ring:Show(); ring.anim:Play()
        end
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine(h.title, 1, 1, 1)
        local dc = DIFF_COLOR[h.diff]
        GameTooltip:AddLine(h.diff, dc[1], dc[2], dc[3])
        if #h.hits == 0 then
            GameTooltip:AddLine("Not needed for any unfinished Prey achievement.", 0.6, 0.63, 0.7, true)
        else
            GameTooltip:AddLine(" ")
            for _, a in ipairs(h.hits) do
                local line = a.name or a.short
                if a.left and a.total and a.total > 0 then
                    line = string.format("%s  |cff9aa1ad%d/%d|r", line, a.total - a.left, a.total)
                end
                if a.note then line = line .. "  |cffffd24d(" .. a.note .. ")|r" end
                GameTooltip:AddLine(line, 0.45, 0.9, 0.55)
            end
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function(row)
        row.bg:SetColorTexture(1, 1, 1, 0.03)
        GameTooltip:Hide()
        if Prey.ring then Prey.ring.anim:Stop(); Prey.ring:Hide() end
    end)
    self.rows[i] = r
    return r
end

-- Small green marker on needed pins
Prey.badges = {}
local function badgeFor(pin)
    local b = Prey.badges[pin]
    if not b then
        b = pin:CreateTexture(nil, "OVERLAY", nil, 7)
        b:SetTexture(ns.MEDIA .. "here.tga")
        b:SetSize(14, 14)
        b:SetPoint("TOPRIGHT", pin, "TOPRIGHT", 2, 2)
        Prey.badges[pin] = b
    end
    return b
end

function Prey:Render()
    if not self.frame then self:Create() end
    local C = ns.C
    for _, b in pairs(self.badges) do b:Hide() end

    local needed, other = {}, 0
    for _, h in ipairs(self.hunts) do
        if #h.hits > 0 then needed[#needed + 1] = h else other = other + 1 end
    end
    if #self.hunts == 0 then
        -- one target per unlocked difficulty per zone each week; Astalor sells
        -- random hunts (Journey rank 2, 50 Anguish)
        local open, ready = self:OpenHunt()
        if open and ready then
            self.sub:SetText("|cffffd24dTurn in " .. open .. " first.|r The table offers new targets once your finished hunt is handed in.")
        elseif open then
            self.sub:SetText("|cffffd24dHunt in progress: " .. open .. ".|r Finish and turn it in to get new targets.")
        else
            self.sub:SetText("Table empty. Turn in a finished Prey hunt if you have one; otherwise this week's targets are used (Astalor sells random hunts).")
        end
        self.sub:SetWordWrap(true)
        self.sub:SetMaxLines(3)
    elseif #needed == 0 then
        self.sub:SetText(string.format("|cff5ce680None of the %d targets are needed.|r Pick for rewards.", #self.hunts))
    else
        self.sub:SetText(string.format("|cff5ce680%d|r of %d targets still count for achievements", #needed, #self.hunts))
    end

    local y = (#self.hunts == 0) and -76 or -48 -- room for the 3-line empty note
    for i, h in ipairs(needed) do
        local r = rowFor(i)
        r.hunt = h
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 6, y)
        local dc = DIFF_COLOR[h.diff]
        r.stripe:SetColorTexture(dc[1], dc[2], dc[3], 1)
        r.name:SetText(h.title)
        r.diff:SetText(h.diff)
        r.diff:SetTextColor(dc[1], dc[2], dc[3])
        local tags, seenTag = {}, {}
        for _, a in ipairs(h.hits) do
            if not seenTag[a.short] then seenTag[a.short] = true; tags[#tags + 1] = a.short end
        end
        r.tags:SetText("|cff5ce680" .. table.concat(tags, "  |  ") .. "|r")
        r:Show()
        y = y - ROW_H - 3
        -- marker on the map pin
        if h.pin then
            local b = badgeFor(h.pin)
            b:SetVertexColor(C.green[1], C.green[2], C.green[3], 1)
            b:Show()
        end
    end
    for i = #needed + 1, #self.rows do self.rows[i]:Hide(); self.rows[i].hunt = nil end

    if not self.footer then
        self.footer = Font(self.frame, 10, C.faint, ns.FONT_NARROW)
        self.footer:SetPoint("BOTTOMLEFT", 10, 8)
        self.footer:SetPoint("RIGHT", self.frame, "RIGHT", -10, 0)
    end
    self.footer:SetText(other > 0 and (other .. " other target" .. (other == 1 and "" or "s") .. " not needed  |  hover a row to find its pin") or "hover a row to find its pin")
    self.frame:SetHeight(-y + 28)

    -- dock beside the Hunt Table (right side, or left if there's no room)
    local host = CovenantMissionFrame
    self.frame:ClearAllPoints()
    local hr, ur = host and host:GetRight(), UIParent:GetRight()
    if type(hr) == "number" and type(ur) == "number" and (hr + W + 10) < ur then
        self.frame:SetPoint("TOPLEFT", host, "TOPRIGHT", 6, 0)
    elseif host then
        self.frame:SetPoint("TOPRIGHT", host, "TOPLEFT", -6, 0)
    else
        self.frame:SetPoint("CENTER")
    end
    if not self.userClosed then self.frame:Show() end
end

-------------------------------------------------------------------------------
-- Lifecycle: hook the Hunt Table opening, poll pins while it's open
-------------------------------------------------------------------------------
local ticker
local function stop()
    if ticker then ticker:Cancel(); ticker = nil end
    if Prey.frame then Prey.frame:Hide() end
    for _, b in pairs(Prey.badges) do b:Hide() end
    if Prey.ring then Prey.ring:Hide() end
    Prey.userClosed = nil
end

local function isPreyTable()
    -- the Hunt Table uses quest-offer pins; other mission tables don't
    return pinPool() ~= nil
end

local function start()
    if ns.db and ns.db.opts.preyHelper == false then return end
    if ticker then ticker:Cancel() end
    local last, stable, elapsed = -1, 0, 0
    ticker = C_Timer.NewTicker(0.25, function()
        if not (CovenantMissionFrame and CovenantMissionFrame:IsShown()) then stop(); return end
        elapsed = elapsed + 0.25
        if not isPreyTable() then return end
        local ok = Prey:Scan()
        local n = #Prey.hunts
        if n ~= last then
            last, stable = n, 0
            Prey:Render()
        else
            stable = stable + 1
            -- once the pins settle, slow the refresh down (still catches criteria updates)
            if stable == 8 or (stable > 8 and stable % 8 == 0) then Prey:Render() end
        end
        if not ok and elapsed > 6 then Prey:Render() end
    end)
end

local hooked = false
function Prey:Hook()
    if hooked then return end
    hooked = true
    hooksecurefunc("ShowUIPanel", function(frame)
        if frame and frame == CovenantMissionFrame then start() end
    end)
    hooksecurefunc("HideUIPanel", function(frame)
        if frame and frame == CovenantMissionFrame then stop() end
    end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() if not ns.Off() then Prey:Hook() end end)
