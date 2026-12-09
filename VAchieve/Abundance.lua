-------------------------------------------------------------------------------
-- VAchieve Abundance planner (/va abundance)
--
-- Dundun's Abundant Harvest runs in one of four caves at a time (they rotate).
-- Filling a run's bar to 10k triggers ONE of five bonuses at random, and each
-- bonus achievement wants that bonus seen in all four caves. So the plan is:
--   1. go to whichever cave is up, if it still has bonuses you're missing
--   2. fill the bar as often as you can there (a raid group helps a lot)
--   3. while you're in a run, aim at the one-run score goals still open
-- This window puts all of it on one page: the cave that's up and for how long,
-- a cave-by-bonus grid, the one-run goals, lifetime counters, and what to set
-- up first (profession at 25 for that cave's Artisan nodes, Shard of Dundun).
-------------------------------------------------------------------------------
local _, varuz = ...
local CreateFrame, C_Timer = varuz.PerfScope("VAchieve Abundance") -- timed under /varuz perf deep
varuz.VA = varuz.VA or {}
local ns = varuz.VA

local A = {}
ns.Abundance = A

local floor, max, min = math.floor, math.max, math.min
local function W() return ns.UI.W end
local function C() return ns.C end
local function secret(v) return ns.isSecret and ns.isSecret(v) end

-- caves in the order the criteria lists below use
local CAVES = {
    {short = "Loaknit", name = "Loaknit Den", zone = "Zul'Aman", map = 2437, x = 31.6, y = 26.1, poi = 8525, task = "za_loaknit",
        profs = {"Cooking", "Leatherworking", "Skinning"}, artisan = 61938},
    {short = "Crypts", name = "Watha'nan Crypts", zone = "Eversong Woods", map = 2395, x = 56.7, y = 65.8, poi = 8528, task = "za_crypts",
        profs = {"Enchanting", "Jewelcrafting", "Tailoring"}, artisan = 61937},
    {short = "Burrow", name = "Abundant Voidburrow", zone = "Voidstorm", map = 2405, x = 38.9, y = 53.4, poi = 8526, task = "vs_voidburrow",
        profs = {"Blacksmithing", "Engineering", "Mining"}, artisan = 61940},
    {short = "Grotto", name = "Floaret Grotto", zone = "Harandar", map = 2413, x = 66.2, y = 61.7, poi = 8527, task = "ha_grotto",
        profs = {"Alchemy", "Herbalism", "Inscription"}, artisan = 61939},
}
-- the five random bonuses: achievement and its criterion at each cave (same order as CAVES)
local BONUS = {
    {ach = 62325, name = "Treasure Dundun", crit = {112531, 112530, 112533, 112532}},
    {ach = 62326, name = "Golden Glow", crit = {112535, 112534, 112537, 112536}},
    {ach = 62329, name = "Runaways", crit = {112539, 112538, 112541, 112540}},
    {ach = 62330, name = "Gigantic Harvest", crit = {112543, 112542, 112545, 112544}},
    {ach = 62331, name = "Rain of Abundance", crit = {112547, 112546, 112549, 112548}},
}
-- goals that must all happen inside ONE run
local RUN = {
    {ach = 62268, label = "Harvest an Artisan node", tip = "Needs a profession at 25+ that this cave has Artisan nodes for (tooltip says Artisan)."},
    {ach = 62337, label = "10k from Basic Nodes", tip = "About 25 nodes. Floaret Grotto's buds need no profession."},
    {ach = 62338, label = "10k from Artisan Nodes", tip = "About 4 Artisan nodes of your profession."},
    {ach = 62333, label = "10k Materials Harvested", tip = "Harvest everything; easiest with a group in the run."},
    {ach = 62336, label = "10k Materials Contributed", tip = "Pick up dropped orbs and deposit them."},
    {ach = 62340, label = "10k from Large Orbs", tip = "Large orbs show up with a big group (raid)."},
    {ach = 62339, label = "10k from Bonus Events", tip = "Do the bonus objectives when one triggers."},
    {ach = 62324, label = "Score in all 5 categories", tip = "Contributed, Basic, Artisan, Large Orbs and Bonus Events in the same run. Needs a Shard of Dundun."},
}
-- lifetime / bigger goals
local LIFE = {61941, 61943, 61681, 62266}
local METAS = {42283, 62332, 62341}

-- the whole set, for the "x of y" line
local ALL = {42283, 61681, 61937, 61938, 61939, 61940, 61941, 61943, 62266, 62268, 62324, 62325, 62326, 62329, 62330,
    62331, 62332, 62333, 62336, 62337, 62338, 62339, 62340, 62341}

local function achDone(id)
    local _, name, _, done = GetAchievementInfo(id)
    return done and true or false, name
end
local function critDone(ach, crit)
    if not GetAchievementCriteriaInfoByID then return false end
    local ok, _, _, done = pcall(GetAchievementCriteriaInfoByID, ach, crit)
    return ok and done and true or false
end
-- first counting criterion of an achievement: have, need
local function counter(id)
    local n = GetAchievementNumCriteria and GetAchievementNumCriteria(id) or 0
    for i = 1, n do
        local _, _, done, q, req = GetAchievementCriteriaInfo(id, i)
        if type(req) == "number" and req > 1 and not secret(q) then return q or 0, req, done end
    end
end
local CHECK = "|A:common-icon-checkmark:12:12|a"
local function big(n)
    if not n then return "?" end
    if n >= 1000000 then return (("%.1fM"):format(n / 1000000):gsub("%.0M", "M")) end
    if n >= 10000 then return floor(n / 1000) .. "k" end
    return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

-- your professions: [name] = skill (the highest skill line the game reports for it)
local function myProfessions()
    local out = {}
    if not GetProfessions then return out end
    local p = {GetProfessions()}
    for i = 1, 5 do
        local idx = p[i]
        if idx then
            local name, _, skill = GetProfessionInfo(idx)
            if name and not secret(name) then out[name] = skill or 0 end
        end
    end
    return out
end

local function activeCave()
    if ns.ScanPOIs then ns:ScanPOIs() end
    for i, c in ipairs(CAVES) do
        if ns.poiActive and ns.poiActive[c.poi] then
            local left = C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOISecondsLeft and C_AreaPoiInfo.GetAreaPOISecondsLeft(c.poi)
            return i, c, (type(left) == "number" and left > 0 and not secret(left)) and left or nil
        end
    end
end

-- how many bonuses each cave still owes you
local function missingByCave()
    local miss = {}
    for ci = 1, #CAVES do
        local n = 0
        for _, b in ipairs(BONUS) do
            if not achDone(b.ach) and not critDone(b.ach, b.crit[ci]) then n = n + 1 end
        end
        miss[ci] = n
    end
    return miss
end

-------------------------------------------------------------------------------
-- Window
-------------------------------------------------------------------------------
local WIDTH, PAD, CELL, LABEL = 340, 10, 44, 128

function A:Create()
    if self.frame then return end
    local Cc = C()
    local f = CreateFrame("Frame", "VAchieveAbundanceFrame", UIParent)
    self.frame = f
    f:SetSize(WIDTH, 560)
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(s)
        s:StopMovingOrSizing()
        local p, _, rp, x, y = s:GetPoint()
        ns.db.ui.abPoint = {p, rp, x, y}
    end)
    local pt = ns.db.ui.abPoint
    if pt then f:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4]) else f:SetPoint("CENTER", UIParent, "CENTER", -200, 40) end
    W().Skin(f, Cc.bg, Cc.border)
    tinsert(UISpecialFrames, "VAchieveAbundanceFrame") -- Escape closes it

    local top = f:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT", 1, -1); top:SetPoint("TOPRIGHT", -1, -1); top:SetHeight(2)
    top:SetColorTexture(0.55, 0.9, 0.45, 1)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", PAD, -9)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Herb_01")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local title = W().Font(f, 14, Cc.text)
    title:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    title:SetText("Abundance planner")
    self.count = W().Font(f, 11, Cc.dim, nil, ns.FONT_NARROW)
    self.count:SetPoint("LEFT", title, "RIGHT", 8, -1)
    local close = W().Button(f, "X", 22, 22, function() f:Hide() end, "ghost")
    close:SetPoint("TOPRIGHT", -5, -6)

    -- the content scrolls if the screen is short
    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", 1, -34)
    scroll:SetPoint("BOTTOMRIGHT", -1, 1)
    local page = CreateFrame("Frame", nil, scroll)
    page:SetSize(WIDTH - 2, 600)
    scroll:SetScrollChild(page)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(s, d)
        local maxV = max(0, page:GetHeight() - s:GetHeight())
        s:SetVerticalScroll(max(0, min(maxV, s:GetVerticalScroll() - d * 40)))
    end)
    self.page = page

    -- NOW card
    local now = CreateFrame("Frame", nil, page)
    now:SetPoint("TOPLEFT", PAD, -4)
    now:SetPoint("TOPRIGHT", -PAD, -4)
    now:SetHeight(84)
    W().Skin(now, Cc.panel, Cc.border)
    now.stripe = now:CreateTexture(nil, "ARTWORK")
    now.stripe:SetPoint("TOPLEFT", 1, -1); now.stripe:SetPoint("BOTTOMLEFT", 1, 1); now.stripe:SetWidth(3)
    now.label = W().Font(now, 10, Cc.accent)
    now.label:SetPoint("TOPLEFT", 12, -8)
    now.cave = W().Font(now, 14, Cc.text)
    now.cave:SetPoint("TOPLEFT", now.label, "BOTTOMLEFT", 0, -3)
    now.cave:SetPoint("RIGHT", now, "RIGHT", -70, 0)
    now.left = W().Font(now, 11, Cc.gold, nil, ns.FONT_NARROW)
    now.left:SetPoint("TOPRIGHT", -10, -9)
    now.left:SetJustifyH("RIGHT")
    now.plan = W().Font(now, 11, Cc.dim)
    now.plan:SetPoint("TOPLEFT", now.cave, "BOTTOMLEFT", 0, -5)
    now.plan:SetPoint("RIGHT", now, "RIGHT", -70, 0)
    now.plan:SetWordWrap(true)
    now.plan:SetMaxLines(3)
    now.go = W().Button(now, "Go", 52, 22, function() A:GoTo(A.target) end, "primary")
    now.go:SetPoint("BOTTOMRIGHT", -8, 8)
    self.now = now

    -- grid: rows are bonuses (+ the Artisan lifetime row), columns caves
    local grid = CreateFrame("Frame", nil, page)
    grid:SetPoint("TOPLEFT", now, "BOTTOMLEFT", 0, -14)
    grid:SetPoint("TOPRIGHT", now, "BOTTOMRIGHT", 0, -14)
    grid:SetHeight(20 + 7 * 20)
    self.grid = grid
    local gh = W().Font(grid, 10, Cc.accent)
    gh:SetPoint("TOPLEFT", 0, 0)
    gh:SetText("BONUSES BY CAVE")
    local gsub = W().Font(grid, 10, Cc.faint, nil, ns.FONT_NARROW)
    gsub:SetPoint("LEFT", gh, "RIGHT", 6, 0)
    gsub:SetText("a full 10k bar gives one at random")
    grid.cols, grid.cells, grid.rowLabels = {}, {}, {}
    for ci, c in ipairs(CAVES) do
        local col = W().Font(grid, 10, Cc.dim, nil, ns.FONT_NARROW)
        col:SetPoint("TOPLEFT", LABEL + (ci - 1) * CELL, -16)
        col:SetWidth(CELL)
        col:SetJustifyH("CENTER")
        col:SetText(c.short)
        grid.cols[ci] = col
    end
    local rows = {}
    for _, b in ipairs(BONUS) do rows[#rows + 1] = {bonus = b} end
    rows[#rows + 1] = {artisan = true}
    for ri, row in ipairs(rows) do
        local y = -32 - (ri - 1) * 20
        local bg = grid:CreateTexture(nil, "BACKGROUND")
        bg:SetPoint("TOPLEFT", 0, y + 2); bg:SetPoint("TOPRIGHT", 0, y + 2); bg:SetHeight(19)
        bg:SetColorTexture(1, 1, 1, ri % 2 == 0 and 0.025 or 0)
        local lab = W().Font(grid, 11, Cc.text)
        lab:SetPoint("TOPLEFT", 2, y)
        lab:SetWidth(LABEL - 4)
        lab:SetText(row.bonus and row.bonus.name or "Artisan 250k")
        grid.rowLabels[ri] = lab
        grid.cells[ri] = {}
        for ci = 1, #CAVES do
            local cell = CreateFrame("Frame", nil, grid)
            cell:SetSize(CELL, 18)
            cell:SetPoint("TOPLEFT", LABEL + (ci - 1) * CELL, y + 2)
            cell.text = W().Font(cell, 11, Cc.text, nil, ns.FONT_NARROW)
            cell.text:SetPoint("CENTER")
            cell.text:SetJustifyH("CENTER")
            cell:EnableMouse(true)
            local cave, r = CAVES[ci], row
            cell:SetScript("OnEnter", function(s)
                GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
                if r.bonus then
                    local _, an = achDone(r.bonus.ach)
                    GameTooltip:AddLine(r.bonus.name .. " at " .. cave.name, 1, 1, 1)
                    GameTooltip:AddLine(an or "", 0.45, 0.78, 0.95)
                    GameTooltip:AddLine(s.done and "|cff5ce680Seen here|r" or "Not yet: fill the bar to 10k here until it comes up.", 0.75, 0.78, 0.84, true)
                else
                    local _, an = achDone(cave.artisan)
                    GameTooltip:AddLine(an or "Artisan", 1, 1, 1)
                    GameTooltip:AddLine("250,000 Abundance earned at " .. cave.name .. " (all runs there add up).", 0.75, 0.78, 0.84, true)
                    if s.have then GameTooltip:AddLine(big(s.have) .. " / " .. big(s.need), 1, 0.82, 0.3) end
                end
                GameTooltip:Show()
            end)
            cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
            grid.cells[ri][ci] = cell
        end
    end
    grid.rows = rows
    -- a column wash on the cave that's up
    grid.wash = grid:CreateTexture(nil, "BACKGROUND", nil, 1)
    grid.wash:SetColorTexture(0.36, 0.9, 0.5, 0.10)
    grid.wash:SetWidth(CELL)
    grid.miss = W().Font(grid, 10, Cc.dim, nil, ns.FONT_NARROW)
    grid.miss:SetPoint("TOPLEFT", 2, -32 - #rows * 20 - 2)
    grid.missCells = {}
    for ci = 1, #CAVES do
        local m = W().Font(grid, 10, Cc.gold, nil, ns.FONT_NARROW)
        m:SetPoint("TOPLEFT", LABEL + (ci - 1) * CELL, -32 - #rows * 20 - 2)
        m:SetWidth(CELL)
        m:SetJustifyH("CENTER")
        grid.missCells[ci] = m
    end
    grid:SetHeight(32 + #rows * 20 + 16)

    -- free-form sections below (run goals, setup, lifetime): plain rows
    self.lines = {}
    self.linesTop = grid
end

-- a text row in the lower sections (reused between refreshes)
function A:Line(i)
    local l = self.lines[i]
    if l then return l end
    local Cc = C()
    l = CreateFrame("Frame", nil, self.page)
    l:SetHeight(18)
    l:EnableMouse(true)
    l.mark = W().Font(l, 12, Cc.text)
    l.mark:SetPoint("TOPLEFT", 2, -2)
    l.mark:SetWidth(14)
    l.text = W().Font(l, 11, Cc.text)
    l.text:SetPoint("TOPLEFT", 18, -2)
    l.text:SetPoint("RIGHT", l, "RIGHT", -70, 0)
    l.right = W().Font(l, 10, Cc.gold, nil, ns.FONT_NARROW)
    l.right:SetPoint("TOPRIGHT", -2, -3)
    l.right:SetJustifyH("RIGHT")
    l.sub = W().Font(l, 10, Cc.faint, nil, ns.FONT_NARROW)
    l.sub:SetPoint("TOPLEFT", l.text, "BOTTOMLEFT", 0, -2)
    l.sub:SetPoint("RIGHT", l, "RIGHT", -2, 0)
    l.sub:SetWordWrap(true)
    l.sub:SetMaxLines(2)
    l:SetScript("OnEnter", function(s)
        if not s.ach then return end
        local link = GetAchievementLink(s.ach)
        if not link then return end
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(link)
        GameTooltip:Show()
    end)
    l:SetScript("OnLeave", function() GameTooltip:Hide() end)
    l:SetScript("OnMouseUp", function(s)
        if s.ach and OpenAchievementFrameToAchievement then OpenAchievementFrameToAchievement(s.ach) end
    end)
    self.lines[i] = l
    return l
end

function A:GoTo(c)
    if not c then return end
    local t = c.task and ns.TaskById and ns.TaskById[c.task]
    if t and ns.Pin then ns:Pin(t) return end
    if C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(c.map) then
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(c.map, c.x / 100, c.y / 100))
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
end

function A:Refresh()
    local f = self.frame
    if not f or not f:IsShown() then return end
    local Cc = C()
    local doneN = 0
    for _, id in ipairs(ALL) do if achDone(id) then doneN = doneN + 1 end end
    self.count:SetText(("%d / %d done"):format(doneN, #ALL))

    local profs = myProfessions()
    local miss = missingByCave()
    local ai, ac, left = activeCave()

    -- NOW: the cave that's up, or the one that owes you the most
    local now = self.now
    local best, bestN = nil, -1
    for ci, n in ipairs(miss) do if n > bestN then best, bestN = ci, n end end
    local function profLine(c)
        local have = {}
        for _, p in ipairs(c.profs) do
            local s = profs[p]
            if s then have[#have + 1] = s >= 25 and ("|cff5ce680" .. p .. "|r") or ("|cffff8a5c" .. p .. " " .. s .. "/25|r") end
        end
        return #have > 0 and ("Artisan nodes: " .. table.concat(have, ", ")) or ("Artisan nodes: " .. table.concat(c.profs, ", ") .. " (you have none)")
    end
    if ac then
        self.target = ac
        now.label:SetText("UP NOW")
        now.cave:SetText(ac.name .. "  |cff9aa1ad" .. ac.zone .. "|r")
        now.left:SetText(left and (ns.FormatTimeShort(left) .. " left") or "")
        local n = miss[ai]
        if n > 0 then
            now.stripe:SetColorTexture(0.36, 0.9, 0.5, 1)
            now.plan:SetText(("|cff5ce680%d bonus%s still to see here.|r Fill the bar to 10k as many times as you can.\n%s"):format(
                n, n == 1 and "" or "es", profLine(ac)))
        else
            now.stripe:SetColorTexture(0.6, 0.63, 0.7, 1)
            now.plan:SetText(("Every bonus seen here. Still worth a run for the one-run goals and Artisan 250k.\n%s"):format(profLine(ac)))
        end
        now.go:Show()
    else
        self.target = best and CAVES[best]
        now.stripe:SetColorTexture(1, 0.82, 0.3, 1)
        now.label:SetText("NO CAVE SEEN YET")
        now.cave:SetText(best and bestN > 0 and ("Most to gain: " .. CAVES[best].name) or "Abundant Harvest")
        now.left:SetText("")
        now.plan:SetText("Caves take turns. Open the world map on a Midnight zone (or fly past one) and VAchieve sees which is up. The Week tab shows it too.")
        now.go:SetShown(self.target ~= nil)
    end

    -- grid
    local grid = self.grid
    for ri, row in ipairs(grid.rows) do
        for ci, c in ipairs(CAVES) do
            local cell = grid.cells[ri][ci]
            if row.bonus then
                local d = achDone(row.bonus.ach) or critDone(row.bonus.ach, row.bonus.crit[ci])
                cell.done = d
                cell.text:SetText(d and CHECK or "|cff5f6672•|r")
                cell.text:SetFont(ns.FONT, d and 13 or 16, "")
            else
                local q, req, d = counter(c.artisan)
                if achDone(c.artisan) then d = true end
                cell.have, cell.need = q, req
                cell.text:SetFont(ns.FONT_NARROW, 10, "")
                if d then cell.text:SetText(CHECK)
                elseif q and req then cell.text:SetText(("|cffffd24d%d%%|r"):format(floor(q / req * 100)))
                else cell.text:SetText("|cff5f6672?|r") end
            end
        end
    end
    grid.wash:ClearAllPoints()
    if ai then
        grid.wash:SetPoint("TOPLEFT", LABEL + (ai - 1) * CELL, -14)
        grid.wash:SetHeight(18 + #grid.rows * 20 + 16)
        grid.wash:Show()
        grid.cols[ai]:SetTextColor(Cc.green[1], Cc.green[2], Cc.green[3])
    else
        grid.wash:Hide()
    end
    for ci = 1, #CAVES do
        if ci ~= ai then grid.cols[ci]:SetTextColor(Cc.dim[1], Cc.dim[2], Cc.dim[3]) end
        grid.missCells[ci]:SetText(miss[ci] > 0 and (miss[ci] .. " left") or "|cff5ce680all|r")
    end
    grid.miss:SetText("bonuses left")

    -- lower sections
    local n, y = 0, -(4 + 84 + 14 + grid:GetHeight() + 10)
    local page = self.page
    local function header(text)
        n = n + 1
        local l = self:Line(n)
        l.ach = nil
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, y)
        l:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
        l.mark:SetText("")
        l.text:SetText("|cff40c8f0" .. text .. "|r")
        l.text:SetFont(ns.FONT, 10, "")
        l.right:SetText("")
        l.sub:SetText("")
        l:SetHeight(18)
        l:Show()
        y = y - 20
    end
    local function row(ach, label, sub, right)
        local d = achDone(ach)
        n = n + 1
        local l = self:Line(n)
        l.ach = ach
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, y)
        l:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
        l.mark:SetText(d and "|cff5ce680+|r" or "|cff5f6672-|r")
        l.text:SetFont(ns.FONT, 11, "")
        l.text:SetText(d and ("|cff5f6672" .. label .. "|r") or label)
        l.right:SetText(right or "")
        l.sub:SetText((not d and sub) or "")
        local h = (not d and sub) and 32 or 18
        l:SetHeight(h)
        l:Show()
        y = y - h - 2
    end

    header("IN ONE RUN")
    for _, g in ipairs(RUN) do
        local _, name = achDone(g.ach)
        local q, req = counter(g.ach)
        row(g.ach, g.label, g.tip, (q and req and q > 0 and not achDone(g.ach)) and ("best " .. big(q)) or nil)
    end

    header("SET UP FIRST")
    do
        -- your professions against the caves
        local lines = {}
        for p, s in pairs(profs) do
            for _, c in ipairs(CAVES) do
                for _, cp in ipairs(c.profs) do
                    if cp == p then lines[#lines + 1] = ("%s %s at %s"):format(p, s >= 25 and ("|cff5ce680" .. s .. "|r") or ("|cffff8a5c" .. s .. "/25|r"), c.short) end
                end
            end
        end
        n = n + 1
        local l = self:Line(n)
        l.ach = nil
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, y)
        l:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
        l.mark:SetText("")
        l.text:SetFont(ns.FONT, 11, "")
        l.text:SetText(#lines > 0 and table.concat(lines, ",  ") or "|cffff8a5cNo profession with Artisan nodes|r")
        l.right:SetText("")
        l.sub:SetText("Artisan nodes need 25+ in a profession that cave has. Cooking (Loaknit Den) is the easiest to level.")
        l:SetHeight(32); l:Show()
        y = y - 34

        local shard = (ns.itemCount and ns.itemCount("Shard of Dundun")) or 0
        n = n + 1
        l = self:Line(n)
        l.ach = 62324
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, y)
        l:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
        l.mark:SetText(shard > 0 and "|cff5ce680+|r" or "|cffff8a5c!|r")
        l.text:SetText(shard > 0 and "Shard of Dundun in your bags" or "Shard of Dundun: not in your bags")
        l.right:SetText("")
        l.sub:SetText(shard > 0 and "" or "Needed for Loa of all Trades (score in all 5 categories).")
        l:SetHeight(shard > 0 and 18 or 32); l:Show()
        y = y - (shard > 0 and 20 or 34)
    end

    header("LIFETIME")
    for _, id in ipairs(LIFE) do
        local _, name, _, _, _, _, _, desc = GetAchievementInfo(id)
        if name then
            local q, req = counter(id)
            local note = (ns.AchNotes and ns.AchNotes[id]) or desc
            row(id, name, note, (q and req) and (big(q) .. " / " .. big(req)) or nil)
        end
    end
    header("BIG ONES")
    for _, id in ipairs(METAS) do
        local _, name = GetAchievementInfo(id)
        if name then row(id, name, ns.AchNotes and ns.AchNotes[id]) end
    end

    for i = n + 1, #self.lines do self.lines[i]:Hide() end
    page:SetHeight(-y + 10)
    f:SetHeight(min(max(320, -y + 44), (UIParent:GetHeight() or 800) - 80))
end

function A:Covers(id)
    for _, x in ipairs(ALL) do if x == id then return true end end
    return false
end

function A:Toggle()
    self:Create()
    if self.frame:IsShown() then self.frame:Hide() else self.frame:Show(); self:Refresh() end
end
function A:Open()
    self:Create()
    self.frame:Show()
    self:Refresh()
end

-- keep it current while it's open
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_LOGIN" then
        for _, x in ipairs({"CRITERIA_UPDATE", "ACHIEVEMENT_EARNED", "AREA_POIS_UPDATED", "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED"}) do
            pcall(ev.RegisterEvent, ev, x)
        end
        return
    end
    if not (A.frame and A.frame:IsShown()) then return end
    if A.pending then return end
    A.pending = true
    C_Timer.After(1, function() A.pending = nil; A:Refresh() end)
end)
