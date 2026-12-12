-------------------------------------------------------------------------------
-- VAchieve Goals: helpers for "every Midnight achievement"
--   * how-to lines for the big categories (Talebound, pet battle tamers,
--     Training Grounds, Lorewalking, Mythic raid), filled in at login
--   * long-lead data: achievements gated by weekly resets (Plan tab)
--   * more weekly lockouts for the Week tab
--   * holiday / limited-time windows (Week tab banner, Plan row tag)
--   * group content: premade group listing text (Plan right-click)
-- Sources: Wowhead criteria, Method, Icy Veins, ExpCarry, WoW Tracker,
-- warcraft.wiki.gg (December 2026).
-------------------------------------------------------------------------------
local _, varuz = ...
local ns = varuz.VA
local X = ns.Extras

local N = ns.AchNotes

-------------------------------------------------------------------------------
-- Explicit notes
-------------------------------------------------------------------------------
local notes = {
    -- Training Grounds (PvP > Training Grounds: battlegrounds vs bots)
    [61953] = "Training Grounds: queue it from Group Finder > PvP and win 10 matches (bots, no rating).",
    [61954] = "Training Grounds: win 25 matches.",
    [61955] = "Training Grounds: keep winning matches (check the count in the criteria).",
    [61956] = "Training Grounds: keep winning matches (check the count in the criteria).",
    [62107] = "Type /train once inside each Training Grounds map: Battle for Gilneas, Silvershard Mines, Arathi Basin.",
    [62108] = "Win one Training Grounds match on each map without dying. Play defense near a healer bot.",
    [62111] = "Training Grounds Arathi Basin: win 10 times while your team holds all 5 flags at the end. Bots are slow to retake.",
    [62112] = "Training Grounds Battle for Gilneas: win 10 times while holding all 3 flags.",
    [62113] = "Training Grounds Silvershard Mines: win 10 times without the enemy capping a cart. Guard the carts, not the middle.",
    [62114] = "Training Grounds Arathi Basin: cap 50 flags in total (go for undefended bases).",
    [62115] = "Training Grounds Battle for Gilneas: cap 30 flags in total.",
    [62116] = "Training Grounds Silvershard Mines: take 100 carts in total (stand on carts as they pass your points).",
    [61958] = "Training Grounds: kill each of the 15 named Horde champion bots. They show up across matches; keep queuing.",
    [61959] = "Training Grounds: kill each of the 15 named Alliance champion bots. They show up across matches; keep queuing.",
    [63695] = "Training Grounds Arena (3v3 bots, since 12.1): win 10 matches.",
    [63696] = "Training Grounds Arena: keep winning (check the count in the criteria).",
    [63697] = "Training Grounds Arena: keep winning (check the count in the criteria).",
    [63698] = "Training Grounds Arena: keep winning (check the count in the criteria).",
    [63699] = "Training Grounds Arena: win once in Nagrand Arena, Tol'Viron, Ruins of Lordaeron and Hook Point (maps rotate).",
    -- Lorewalking (12.1.7 stories; Li Li in Stormwind, Orgrimmar or Silvermoon, level 10+)
    [63604] = "Li Li Stormstout: Tyr's story, 5 chapters (~1 h). Starting another story resets this one.",
    [63691] = "Li Li Stormstout: Thrall's story, 5 chapters (~1.5 h). Starting another story resets this one.",
    [63710] = "Li Li Stormstout: the Titans story, 4 chapters (Uldaman to Antorus). Starting another story resets this one.",
    [63712] = "Li Li Stormstout: Jaina's story, 3 chapters (~1.5 h). Starting another story resets this one.",
    -- pet collecting
    [61091] = "Catch every wild pet in Eversong, Zul'Aman, Harandar and Voidstorm (Rarity or a pet addon shows what's missing).",
    [62492] = "Catch every wild pet on the Coiled Isle (8). Reward: Zesty.",
    [61094] = "Meta: Family Battler of Eastern Kingdoms and of Kalimdor.",
}
for id, text in pairs(notes) do N[id] = text end -- these replace the older placeholders

-------------------------------------------------------------------------------
-- Rules for whole families of achievements, by name and category. Applied at
-- login to every Midnight achievement (ns.Rarity is the full list) that has
-- no note yet. Achievement names come from the client, so this needs no data.
-------------------------------------------------------------------------------
local TB = "Talebound: talk to the Traveling Raven by the Silvermoon Trading Post, make your Talebound hero, pick a tale. "
local TB_GEAR = "Spend Bound Silver at the Outfitter, Arcanist and Antiquarian first. "
local function rule(name, talebound, desc)
    desc = (desc and desc ~= "") and desc or name
    local fam, region = name:match("^(%a+) Battler of (.+)$")
    if fam and fam ~= "Family" then
        return ("Pet battle: beat every %s tamer with a team of three level-25 %s pets. Each tamer once per day."):format(region, fam)
    end
    if name:match("^Family Battler of") then
        return "Meta: every pet family's Battler achievement for that region (10 families)."
    end
    if talebound or name:match("Puzzlemaster") or name:match("^Traveler's") then
        if name:match("Puzzlemaster") then
            return TB .. "Find every puzzle in that tale (mirrors, crates and so on). A puzzle map helps."
        end
        if name:match("^Heroic:") then return TB .. TB_GEAR .. desc end
        if name:match("^Veteran:") then return TB .. TB_GEAR .. desc end
        if name:match("Slayer") then return TB .. "Play a Slayer hero. " .. desc end
        if name:match("Witch") then return TB .. "Play a Witch hero. " .. desc end
        if name:match("Inquisitor") then return TB .. "Play an Inquisitor hero. " .. desc end
        if name:match("Scribe") or name:match("Outfitter") or name:match("Arcanist") or name:match("Antiquarian") then
            return TB .. "Buy every upgrade at that vendor with Bound Silver (tales, bosses and Ducats pay it). " .. desc
        end
        return TB .. desc
    end
    if name:match("^Mythic: ") then
        return "Mythic raid boss: needs an organized 20-player Mythic group (guild, or Premade Groups). " .. desc
    end
end

local function applyRules()
    if not (ns.Rarity and GetAchievementInfo) then return end
    for id in pairs(ns.Rarity) do
        if not N[id] then
            local _, name, _, _, _, _, _, desc = GetAchievementInfo(id)
            if type(name) == "string" then
                local cat = GetAchievementCategory and GetAchievementCategory(id)
                local title, parent
                if cat then title, parent = GetCategoryInfo(cat) end
                local ptitle = type(parent) == "number" and parent > 0 and GetCategoryInfo(parent) or nil
                local text = rule(name, title == "Talebound" or ptitle == "Talebound", desc)
                if text then N[id] = text end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Faction-only achievements (the other faction's copy is left out of Plan)
-------------------------------------------------------------------------------
ns.FactionOnly = {
    [62103] = "Alliance", [62096] = "Horde",   -- Insurmountable Collection
    [61958] = "Alliance", [61959] = "Horde",   -- Focused Target
}

-------------------------------------------------------------------------------
-- Long lead: gated by weekly resets. perWeek = criteria (or count) you can
-- earn per reset; weeks = a fixed minimum when progress can't be read.
-- Plan's "Start now" section ranks these by resets left, most first.
-------------------------------------------------------------------------------
ns.LongLead = {
    {62233, perWeek = 1, why = "one Enchanting weekly per reset"},
    {62247, perWeek = 1, why = "one Herbalism weekly per reset"},
    {62248, perWeek = 1, why = "one Mining weekly per reset"},
    {62249, perWeek = 1, why = "one Skinning weekly per reset"},
    {61464, perWeek = 1, why = "Sparks of War is weekly"},
    {63838, perWeek = 2, why = "renown 20: roughly 2 ranks a week"},
    {42278, weeks = 7, why = "weekly-gated questline (7+ resets)"},
    {61344, perWeek = 1, why = "one Haranir relic per week"},
    {62260, perWeek = 1, why = "needs Chronicler and the Haranir relics"},
    {61082, perWeek = 1, why = "visiting pairs change weekly"},
    {61083, perWeek = 1, why = "one relic quest per week"},
    {63619, perWeek = 1, why = "visitor quests rotate weekly"},
    {62385, perWeek = 1, why = "Research Console unlocks weekly"},
    {63182, perWeek = 1, why = "one Advanced study per week"},
    {63601, perWeek = 1, why = "one Ancient Foe per week"},
    {63600, perWeek = 2, why = "strikes rotate"},
    {61741, perWeek = 3, why = "delve stories rotate"},
    {62190, weeks = 4, why = "four Silvermoon Court reputations to max"},
    {62383, perWeek = 3, why = "Prey targets refresh weekly"},
    {62873, perWeek = 1, why = "one Showdown world per week"},
    {62874, perWeek = 1, why = "one Showdown world per week"},
}

-- resets still needed, or nil when it's done / can't be told
function X:ResetsLeft(e)
    local id = e[1]
    local _, _, _, done = GetAchievementInfo(id)
    if done then return nil end
    if e.weeks then return e.weeks end
    local n = GetAchievementNumCriteria and GetAchievementNumCriteria(id) or 0
    local left
    if n == 1 then
        local _, _, cdone, q, req = GetAchievementCriteriaInfo(id, 1)
        if cdone then return nil end
        if type(req) == "number" and req > 1 and type(q) == "number" then left = req - q else left = 1 end
    elseif n > 1 then
        left = 0
        for i = 1, n do
            local _, _, d = GetAchievementCriteriaInfo(id, i)
            if not d then left = left + 1 end
        end
    else
        left = 1
    end
    if left <= 0 then return nil end
    return math.ceil(left / (e.perWeek or 1))
end

-------------------------------------------------------------------------------
-- More weekly lockouts for the Week tab (right-click marks them done)
-------------------------------------------------------------------------------
local moreWeekly = {
    {key = "profweekly", name = "Profession weekly quests", achs = {62233, 62247, 62248, 62249},
        how = "Silvermoon trainers: the Enchanting, Herbalism, Mining and Skinning weeklies (4 weeks each)."},
    {key = "craftorders", name = "Crafting orders", achs = {62223, 62234, 62235, 62236, 62237, 62238},
        how = "Silvermoon order table: fill patron and public orders (50 per profession)."},
    {key = "slayer", name = "Slayer's Rise (War Mode)", achs = {61464, 61230, 61227, 61228, 61265, 61231, 61232, 61225, 61226},
        how = "Sparks of War weekly, Collecting Remains, the 30-minute chest and PvP world quests."},
    {key = "zuljarra", name = "Zul'jarra's Forces rep", achs = {63838},
        how = "This week's Bountiful Delve (big rep, once a week) and Lair: Nymrissa (200 rep)."},
    {key = "labyrinth", name = "Labyrinth of Kindo'jan run", achs = {63719, 63728, 63723, 63717, 63720},
        how = "A full 9-room run: open the locked door (Keeper of the Key), grab Hexmasks and Sturdy Chests."},
    {key = "vaultsrun", name = "Vaults of Atal'Utek patrols", achs = {63653, 63596, 63598},
        how = "Run patrols (250 total) and stomp snakes on the way. Ties in with Purging the Vaults."},
}
for _, w in ipairs(moreWeekly) do X.WEEKLY[#X.WEEKLY + 1] = w end

-------------------------------------------------------------------------------
-- Limited-time windows. Holidays repeat yearly (month, day); a window that
-- crosses New Year ends in the next year.
-------------------------------------------------------------------------------
X.EVENTS = {
    {name = "Feast of Winter Veil", from = {12, 16}, to = {1, 2},
        achs = {64372, 64369, 64370, 64368, 62502, 64367, 64371, 64175},
        how = "Neighborhood tree defense, carolers and Candy Cane gifts (housing neighborhoods)."},
    {name = "Hallow's End", from = {10, 18}, to = {11, 1},
        achs = {62501, 63400, 62500, 64160, 64161, 64162},
        how = "Candy Buckets in the Midnight inns, neighborhood ghosts and candy crafting."},
}

local function stamp(y, m, d) return time({year = y, month = m, day = d, hour = 10}) end
-- seconds until it starts (<= 0 while live), seconds until it ends
local function window(ev, now)
    local y = tonumber(date("%Y", now))
    for _, yy in ipairs({y - 1, y}) do
        local s = stamp(yy, ev.from[1], ev.from[2])
        local ey = (ev.to[1] < ev.from[1]) and yy + 1 or yy
        local e = stamp(ey, ev.to[1], ev.to[2])
        if now < e then return s - now, e - now end
    end
    local s = stamp(y + 1, ev.from[1], ev.from[2])
    return s - now, nil
end

ns.EventAch = {}
for _, ev in ipairs(X.EVENTS) do for _, id in ipairs(ev.achs) do ns.EventAch[id] = ev end end

-- Week tab rows: live events, and ones starting within 3 weeks
function X:EventRows()
    local rows, now = {}, time()
    for _, ev in ipairs(self.EVENTS) do
        local left = 0
        for _, id in ipairs(ev.achs) do
            local _, _, _, done = GetAchievementInfo(id)
            if not done then left = left + 1 end
        end
        if left > 0 then
            local toStart, toEnd = window(ev, now)
            local status
            if toStart <= 0 and toEnd then
                status = "|cff5ce680LIVE|r |cff9aa1ad" .. ns.FormatTimeShort(toEnd) .. " left|r"
            elseif toStart <= 21 * 86400 then
                status = "|cffffd24dstarts in " .. ns.FormatTimeShort(toStart) .. "|r"
            end
            if status then
                rows[#rows + 1] = {name = ev.name .. "  |cff9aa1ad" .. left .. " left|r", status = status, how = ev.how, achs = ev.achs}
            end
        end
    end
    return rows
end

-- short tag for Plan rows: "Winter Veil only" / "live"
function X:EventTag(id)
    local ev = ns.EventAch[id]
    if not ev then return nil end
    local toStart, toEnd = window(ev, time())
    if toStart <= 0 and toEnd then return "|cff5ce680" .. ev.name .. ": live|r" end
    return "|cffff8a5c" .. ev.name .. " only|r"
end

-------------------------------------------------------------------------------
-- Group content: listing text for Group Finder > Premade Groups
-------------------------------------------------------------------------------
ns.GroupText = {
    [63254] = "Glory of the Venomous Raider run (Normal) - all 8 achievements, slime and egg carriers needed",
    [63418] = "VA Normal: Well, Well, Little Sky (Kupamanduka) achievement run",
    [63250] = "VA Normal: Is Venom Stasis A Joke To You? achievement run",
    [63397] = "VA Normal: Kept You Waiting Huh? (Solidified Venom) achievement run",
    [63391] = "VA Normal: Jumping Through Hoops (Sszorak rings) achievement run",
    [63656] = "VA Normal: Taking a Bite out of Slime - need 4 slime carriers",
    [63669] = "VA Normal: Watch Out Behind You (Coiled Altar) achievement run",
    [63609] = "VA Normal: No Egg Scramble (Ula'tek egg relay) achievement run",
    [61368] = "Heroic Voidspire full clear for achievement",
    [62194] = "Midnight M0 dungeon, healer needs the dungeon for Midnight Dungeon Healer",
    [62195] = "Midnight M0 dungeon, tank needs the dungeon for Midnight Dungeon Tank",
    [62493] = "Slayer's Rise epic battleground, achievement hunting",
    [63253] = "Brewfest Midnight achievements group",
}
-- the eight Glory achievements together, for the group checklist
ns.GroupSets = {
    {name = "Glory of the Venomous Raider (Normal)", meta = 63254,
        achs = {63418, 63250, 63397, 63391, 63656, 63669, 63609}},
}

local copyBox
function X:ShowCopy(title, text)
    if not copyBox then
        local f = CreateFrame("Frame", "VAchieveCopyBox", UIParent, "BackdropTemplate")
        f:SetSize(460, 92)
        f:SetPoint("CENTER", 0, 160)
        f:SetFrameStrata("DIALOG")
        f:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1})
        f:SetBackdropColor(0.06, 0.07, 0.09, 0.96)
        f:SetBackdropBorderColor(0.25, 0.78, 0.95, 0.8)
        f:EnableMouse(true)
        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.title:SetPoint("TOPLEFT", 12, -10)
        f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        f.hint:SetPoint("BOTTOMLEFT", 12, 10)
        f.hint:SetText("Ctrl+C to copy, then paste into Premade Groups. Esc closes.")
        local eb = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        eb:SetPoint("TOPLEFT", 18, -32)
        eb:SetPoint("TOPRIGHT", -14, -32)
        eb:SetHeight(24)
        eb:SetAutoFocus(true)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        eb:SetScript("OnEnterPressed", function() f:Hide() end)
        eb:SetScript("OnTextChanged", function(self, user) if user then self:SetText(f.text or "") self:HighlightText() end end)
        f.eb = eb
        copyBox = f
    end
    copyBox.text = text
    copyBox.title:SetText(title)
    copyBox:Show()
    copyBox.eb:SetText(text)
    copyBox.eb:SetFocus()
    copyBox.eb:HighlightText()
end

-------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    -- achievement names are ready a moment after login
    C_Timer.After(3, applyRules)
end)
