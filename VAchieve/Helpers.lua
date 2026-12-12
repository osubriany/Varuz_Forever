-------------------------------------------------------------------------------
-- VAchieve Helpers: in-world achievement hints
--   1  Tooltip hints on NPCs, objects and players ("Needed: ...")
--   2  Ofi the Sly gossip guide (one-click next offering)
--   3  World map badges on world quests that count for achievements
--   4  Vendor helper (highlights items achievements need)
--   5  Ritual Site obelisk advisor        6  Delve entry card
--   7  Abundance run card                 8  Abyss Anglers dive card
--   9  Vaults of Atal'Utek lineup card    10 Arcantina decor checklist
-- 2 and 4-10 share one movable "context card" that shows what fits where you
-- are; it re-evaluates every second.
-------------------------------------------------------------------------------
local _, varuz = ...
local CreateFrame, C_Timer = varuz.PerfScope("VAchieve Helpers") -- timed under /varuz perf deep
varuz.VA = varuz.VA or {} -- VAchieve keeps its own table inside Varuz Forever
local ns = varuz.VA

local H = {}
ns.Helpers = H

local floor, max, min = math.floor, math.max, math.min
local norm = ns.norm

local function opt(k) return ns.db and ns.db.opts[k] ~= false end
local function secret(v) return ns.isSecret and ns.isSecret(v) end
local function achInfo(id)
    local _, name, points, done, _, _, _, desc = GetAchievementInfo(id)
    return name, done, points, desc
end
local function itemCount(name)
    if not name then return 0 end
    if C_Item and C_Item.GetItemCount then
        local ok, n = pcall(C_Item.GetItemCount, name, true)
        if ok and n then return n end
    end
    return (GetItemCount and GetItemCount(name, true)) or 0
end

-- unfinished criteria of an achievement: { {name=, q=, req=}, ... }
local function missingCriteria(id)
    local out = {}
    local _, done = achInfo(id)
    if done then return out end
    for i = 1, (GetAchievementNumCriteria(id) or 0) do
        local str, _, cdone, q, req = GetAchievementCriteriaInfo(id, i)
        if str and not cdone then out[#out + 1] = {name = str, q = q or 0, req = req or 0} end
    end
    return out
end
local function counter(id)
    local _, done = achInfo(id)
    if done then return nil end
    if (GetAchievementNumCriteria(id) or 0) ~= 1 then return nil end
    local _, _, _, q, req = GetAchievementCriteriaInfo(id, 1)
    return q or 0, req or 0
end
H.missingCriteria, H.counter = missingCriteria, counter

-------------------------------------------------------------------------------
-- 1: the "needed" index  normName -> { "Achievement name", ... }
-------------------------------------------------------------------------------
local EXTRA_ACHS = { -- not referenced by tasks elsewhere
    62383, 42701, 42702, 42703, 61386, 61387, 61388, 61389, 61391, 61392,
    62211, 62212, 62775, 62776, 62777, 62217, 61081, 61082, 61083, 63619, 63620,
    63598, 63600, 62600, 62604, 62649, 63601, 62601, 62882, 62887, 63348, 62883, 62881,
}
-- items whose name isn't a criterion but still matters
local ITEM_HINTS = {
    ["Idol of Abundance"] = "The Penitent Troll (unlocks Dundun)",
    ["Toasting Brew"] = "Share a Drink",
    ["Idol of the Depths"] = "Abyss Anglers: Idol of the Depths",
    ["Sulfurous Sludgefish"] = "Vaults helper: 5 min near-invisibility",
    ["Clouded Blood-Pearl"] = "Mysterious Mix Master ingredient",
    ["Serpent's Feather"] = "Mysterious Mix Master ingredient",
    ["Ancient Knucklebone"] = "Mysterious Mix Master ingredient",
}

local index, indexAt = {}, 0
local function addHint(name, hint, into)
    if not name or secret(name) then return end
    into = into or index
    local k = norm(name)
    if #k < 3 then return end
    local list = into[k]
    if not list then list = {}; into[k] = list end
    for _, h in ipairs(list) do if h == hint then return end end
    list[#list + 1] = hint
end

-- The index of names (criteria, rares, items) that some achievement still
-- needs. Reading every criterion of every achievement took 50+ ms, and it ran
-- inside a vendor opening or a tooltip whenever the index was a minute old.
-- Now it's built a few achievements a frame into a new table, swapped in when
-- done (the old one answers meanwhile), and only when something changed:
-- criteria or achievements (H.indexStale), or every 5 minutes.
local buildCo
local buildFrame = CreateFrame("Frame")
buildFrame:Hide()
buildFrame:SetScript("OnUpdate", function(self)
    if not buildCo then self:Hide() return end
    if InCombatLockdown() then return end -- (after the fight)
    local ok, err = coroutine.resume(buildCo)
    if not ok then buildCo = nil; self:Hide(); geterrorhandler()(err); return end
    if coroutine.status(buildCo) == "dead" then buildCo = nil; self:Hide() end
end)
if varuz.PerfWrap then buildFrame:SetScript("OnUpdate", varuz.PerfWrap("VAchieve hint index (background)", buildFrame:GetScript("OnUpdate"))) end
function H:BuildIndex()
    if buildCo then return end
    H.indexStale = false
    buildCo = coroutine.create(function() H:BuildIndexNow() end)
    buildFrame:Show()
end
function H:BuildIndexNow()
    local into = {}
    local slice = debugprofilestop()
    local function maybeYield()
        if coroutine.running() == buildCo and debugprofilestop() - slice > 3 then
            coroutine.yield()
            slice = debugprofilestop()
        end
    end
    local ids, seen = {}, {}
    local function want(ref)
        local id = ns:ResolveAch(ref)
        if id and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
    end
    for _, t in ipairs(ns.Tasks) do if t.ach then want(t.ach) end end
    for _, s in ipairs(ns.Stops) do for _, id in ipairs(s.achs or {}) do want(id) end end
    for _, id in ipairs(EXTRA_ACHS) do want(id) end
    for id in pairs(ns.AchNotes or {}) do want(id) end
    for _, id in ipairs(ids) do
        local name, done = achInfo(id)
        if name and not done then
            for _, c in ipairs(missingCriteria(id)) do addHint(c.name, name, into) end
        end
        maybeYield()
    end
    -- task names (rares, treasures, lore) that aren't finished
    for _, t in ipairs(ns.Tasks) do
        if t.name and not t.dynamic and t.kind ~= "moth" and t.ach and not ns:IsDone(t) then
            local an = select(2, GetAchievementInfo(ns:ResolveAch(t.ach) or 0))
            if an then addHint(t.name, an, into) end
        end
        maybeYield()
    end
    for item, hint in pairs(ITEM_HINTS) do addHint(item, hint, into) end
    index = into
    indexAt = GetTime()
end

function H:Hints(name)
    if not name or secret(name) then return nil end
    -- (never in here: a rebuild starts in the background, this answers now)
    local age = GetTime() - indexAt
    if (H.indexStale and age > 30) or age > 300 then self:BuildIndex() end
    return index[norm(name)]
end

local function addTooltipLines(tt, hints)
    if not hints or #hints == 0 then return end
    for i, h in ipairs(hints) do
        if i > 3 then tt:AddLine(string.format("|cff40c8f0VAchieve:|r ...and %d more", #hints - 3)); break end
        tt:AddLine("|cff40c8f0VAchieve:|r |cff5ce680Needed|r for " .. h, 1, 1, 1, true)
    end
end

function H:HookTooltips()
    if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType) then return end
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt)
        if tt ~= GameTooltip or not opt("tooltipHints") then return end
        local ok, _, unit = pcall(tt.GetUnit, tt)
        if not ok or not unit then return end
        if UnitIsPlayer(unit) then
            -- Share a Drink: is this player's race still needed?
            local race = UnitRace(unit)
            if race and not secret(race) then
                for _, c in ipairs(missingCriteria(61081)) do
                    if norm(c.name) == norm(race) then
                        tt:AddLine("|cff40c8f0VAchieve:|r |cff5ce680Toast them!|r " .. race .. " is still needed for Share a Drink", 1, 1, 1, true)
                        break
                    end
                end
            end
            return
        end
        local name = UnitName(unit)
        addTooltipLines(tt, H:Hints(name))
    end)
    if Enum.TooltipDataType.Object then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Object, function(tt, data)
            if tt ~= GameTooltip or not opt("tooltipHints") then return end
            local line = data and data.lines and data.lines[1]
            local name = line and line.leftText
            addTooltipLines(tt, H:Hints(name))
        end)
    end
    if Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
            if not opt("tooltipHints") then return end
            local line = data and data.lines and data.lines[1]
            addTooltipLines(tt, H:Hints(line and line.leftText))
        end)
    end
end

-------------------------------------------------------------------------------
-- 3: world map badges on world quests
-------------------------------------------------------------------------------
local WQ_TEMPLATES = {"WorldMap_WorldQuestPinTemplate", "WorldQuestPinTemplate"}

local function wqTitle(q)
    if C_TaskQuest and C_TaskQuest.GetQuestInfoByQuestID then
        local t = C_TaskQuest.GetQuestInfoByQuestID(q)
        if t then return t end
    end
    return C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(q)
end

function H:WorldQuestHints(q, mapID)
    local hints = {}
    local function add(h) for _, x in ipairs(hints) do if x == h then return end end hints[#hints + 1] = h end
    for _, t in ipairs(ns.Tasks) do
        if t.wq == q and not ns:IsDone(t) then add(t.name) end
    end
    local title = wqTitle(q)
    for _, h in ipairs(self:Hints(title) or {}) do add(h) end
    if title and norm(title) == norm("Precision Excision") then
        local n, d = achInfo(62105)
        if n and not d then add(n .. " (no missed shots!)") end
    end
    -- any Val / Naigtal world quest counts for the Heroic one (on Heroic)
    if mapID == 2599 or mapID == 2600 then
        local n, d = achInfo(62887)
        if n and not d then add(n .. " (on Heroic)") end
    end
    return #hints > 0 and hints or nil
end

local badges = {}
function H:UpdateMapBadges()
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then return end
    for _, b in pairs(badges) do b:Hide() end
    if not opt("mapBadges") then return end
    local mapID = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    for _, tpl in ipairs(WQ_TEMPLATES) do
        local ok, iter = pcall(WorldMapFrame.EnumeratePinsByTemplate, WorldMapFrame, tpl)
        if ok and iter then
            for pin in iter do
                local hints = pin.questID and self:WorldQuestHints(pin.questID, mapID)
                pin.zaHints = hints
                if hints then
                    local b = badges[pin]
                    if not b then
                        b = pin:CreateTexture(nil, "OVERLAY", nil, 7)
                        b:SetTexture(ns.MEDIA .. "here.tga")
                        b:SetSize(13, 13)
                        b:SetPoint("TOPRIGHT", pin, "TOPRIGHT", 3, 3)
                        b:SetVertexColor(0.25, 0.78, 0.95, 1)
                        badges[pin] = b
                        pin:HookScript("OnEnter", function(p)
                            if p.zaHints and GameTooltip:IsShown() then
                                for _, h in ipairs(p.zaHints) do
                                    GameTooltip:AddLine("|cff40c8f0VAchieve:|r counts for " .. h, 0.36, 0.9, 0.5, true)
                                end
                                GameTooltip:Show()
                            end
                        end)
                    end
                    b:Show()
                end
            end
        end
    end
end

function H:HookMap()
    if not WorldMapFrame or self.mapHooked then return end
    self.mapHooked = true
    if WorldMapFrame.OnMapChanged then
        hooksecurefunc(WorldMapFrame, "OnMapChanged", function() C_Timer.After(0.2, function() H:UpdateMapBadges() end) end)
    end
    WorldMapFrame:HookScript("OnShow", function() C_Timer.After(0.2, function() H:UpdateMapBadges() end) end)
end

-------------------------------------------------------------------------------
-- Context card (2, 4-10)
-------------------------------------------------------------------------------
local Card = {}
H.Card = Card
local MAXLINES = 16
local CW = 300

function Card:Create()
    if self.f then return end
    local C = ns.C
    local Wd = ns.UI.W
    local f = CreateFrame("Frame", "VAchieveContextCard", UIParent)
    self.f = f
    f:SetSize(CW, 80)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(s) s:StartMoving() end)
    f:SetScript("OnDragStop", function(s)
        s:StopMovingOrSizing()
        local p, _, rp, x, y = s:GetPoint()
        ns.db.cardPoint = {p, rp, x, y}
    end)
    Wd.Skin(f, C.bg, C.border)
    self.accent = f:CreateTexture(nil, "OVERLAY")
    self.accent:SetPoint("TOPLEFT", 1, -1); self.accent:SetPoint("TOPRIGHT", -1, -1); self.accent:SetHeight(2)
    self.icon = f:CreateTexture(nil, "ARTWORK")
    self.icon:SetSize(22, 22)
    self.icon:SetPoint("TOPLEFT", 10, -10)
    self.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    self.title = Wd.Font(f, 13, C.text)
    self.title:SetPoint("TOPLEFT", self.icon, "TOPRIGHT", 8, 1)
    self.title:SetPoint("RIGHT", f, "RIGHT", -28, 0)
    self.sub = Wd.Font(f, 10, C.dim, nil, ns.FONT_NARROW)
    self.sub:SetPoint("TOPLEFT", self.title, "BOTTOMLEFT", 0, -3)
    self.sub:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    local close = CreateFrame("Button", nil, f)
    close:SetSize(18, 18)
    close:SetPoint("TOPRIGHT", -5, -5)
    close.t = Wd.Font(close, 12, C.dim, nil, ns.FONT_NARROW)
    close.t:SetPoint("CENTER")
    close.t:SetText("X")
    close:SetScript("OnClick", function() Card.dismissed = Card.key; f:Hide() end)
    self.lines = {}
    for i = 1, MAXLINES do
        local b = CreateFrame("Button", nil, f)
        b:SetHeight(18)
        b.text = Wd.Font(b, 11, C.text)
        b.text:SetPoint("LEFT", 4, 0)
        b.text:SetPoint("RIGHT", b, "RIGHT", -4, 0)
        b.hl = b:CreateTexture(nil, "BACKGROUND")
        b.hl:SetAllPoints()
        b.hl:SetColorTexture(0.25, 0.78, 0.95, 0.18)
        b.hl:Hide()
        b:SetScript("OnEnter", function(s) if s.onClick then s.hl:Show() end
            if s.tip then GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:AddLine(s.tip, 1, 1, 1, true); GameTooltip:Show() end end)
        b:SetScript("OnLeave", function(s) s.hl:Hide(); GameTooltip:Hide() end)
        b:SetScript("OnClick", function(s) if s.onClick then s.onClick() end end)
        self.lines[i] = b
    end
    local pt = ns.db.cardPoint
    if pt then f:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4]) else f:SetPoint("TOP", UIParent, "TOP", 0, -150) end
    f:Hide()
end

-- data = {title, sub, icon, color, lines = { {text, color, onClick, button, tip, header} } }
function Card:Show(key, data)
    self:Create()
    if self.dismissed and self.dismissed == key then return end
    if self.dismissed and self.dismissed ~= key then self.dismissed = nil end
    -- identical content already on screen: nothing to redraw
    local sig = {key, data.title or "", data.sub or ""}
    for _, l in ipairs(data.lines or {}) do sig[#sig + 1] = (l.button or "") .. (l.text or "") end
    sig = table.concat(sig, "\031")
    if sig == self.sig and self.f:IsShown() then return end
    self.sig = sig
    self.key = key
    local C = ns.C
    local c = data.color or C.accent
    self.accent:SetColorTexture(c[1], c[2], c[3], 0.95)
    self.icon:SetTexture(data.icon or "Interface\\Icons\\Achievement_General")
    self.title:SetText(data.title or "")
    self.sub:SetText(data.sub or "")
    local y = -46
    local n = 0
    for _, l in ipairs(data.lines or {}) do
        n = n + 1
        if n > MAXLINES then break end
        local b = self.lines[n]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 8, y)
        b:SetPoint("RIGHT", self.f, "RIGHT", -8, 0)
        local col = l.color or C.text
        b.text:SetFont(l.header and ns.FONT or ns.FONT_NARROW, l.header and 11 or 12, "")
        b.text:SetTextColor(col[1], col[2], col[3])
        local txt = l.text or ""
        if l.button then txt = "|cff40c8f0[" .. l.button .. "]|r  " .. txt end
        b.text:SetText(txt)
        b.onClick, b.tip = l.onClick, l.tip
        b:Show()
        y = y - (l.header and 20 or 18)
    end
    for i = n + 1, MAXLINES do self.lines[i]:Hide() end
    self.f:SetHeight(-y + 10)
    self.f:Show()
end
function Card:Hide()
    if self.f then self.f:Hide() end
    self.key = nil
    self.sig = nil
end

-------------------------------------------------------------------------------
-- Providers
-------------------------------------------------------------------------------
local providers = {}
local function provider(p) providers[#providers + 1] = p end

local GREEN, GOLD, DIM, RED, BLUE = {0.36, 0.9, 0.5}, {1, 0.82, 0.3}, {0.62, 0.65, 0.72}, {1, 0.55, 0.36}, {0.45, 0.78, 0.95}
local function hdr(t) return {text = t, header = true, color = BLUE} end
local function playerMap()
    local _, map, x, y = ns:PlayerPos()
    if not map then map = C_Map.GetBestMapForUnit("player") end
    return map, x, y
end
local function near(map, x, y, tmap, tx, ty, yards)
    local a = ns:WorldPos(map, x, y)
    local b = ns:WorldPos(tmap, tx, ty)
    local d = ns.Dist(a, b)
    return d and d <= yards, d
end

-- 2: Ofi the Sly -----------------------------------------------------------
local ING = {Pearl = "Clouded Blood-Pearl", Feather = "Serpent's Feather", Bone = "Ancient Knucklebone"}
local offered = {}
local optionNames = {}

local function nextRecipe()
    for _, t in ipairs(ns.Tasks) do
        if t.id:find("^ci_mix_") and t.need and not ns:IsDone(t) and ns:HasItems(t) then
            local seq = {}
            local ids = {[276117] = "Pearl", [276126] = "Feather", [276124] = "Bone"}
            for _, k in ipairs({"Pearl", "Feather", "Bone"}) do
                for id, n in pairs(t.need) do
                    if ids[id] == k then for _ = 1, n do seq[#seq + 1] = ING[k] end end
                end
            end
            return t, seq
        end
    end
end

provider{key = "ofi", prio = 100,
    active = function()
        if not (GossipFrame and GossipFrame:IsShown()) then return false end
        local n = UnitName("npc")
        return n and not secret(n) and n == "Ofi the Sly"
    end,
    build = function()
        local lines = {}
        local t, seq = nextRecipe()
        local mixName = achInfo(63432)
        if not t then
            lines[#lines + 1] = {text = "No offering you still need can be made with what's in your bags.", color = DIM}
            for k, name in pairs(ING) do
                lines[#lines + 1] = {text = string.format("%s: %d", name, itemCount(name)), color = DIM}
            end
            return {title = "Ofi the Sly", sub = mixName or "Mysterious Mix Master", icon = "Interface\\Icons\\INV_Misc_Bag_10", lines = lines}
        end
        lines[#lines + 1] = hdr("Making: " .. t.name)
        lines[#lines + 1] = {text = table.concat(seq, " + "), color = GOLD}
        -- accept the quest if offered
        if C_GossipInfo.GetAvailableQuests then
            for _, q in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
                if q.title and q.title:find("Mixing Mysteries") then
                    lines[#lines + 1] = {button = "Click", text = "Accept Mixing Mysteries", color = GREEN,
                        onClick = function() C_GossipInfo.SelectAvailableQuest(q.questID) end}
                end
            end
        end
        local opts = C_GossipInfo.GetOptions and C_GossipInfo.GetOptions() or {}
        local start, offerOpts = nil, {}
        for _, o in ipairs(opts) do
            if o.name and o.name:find("potent ingredients") then start = o end
            if o.name and o.name:find("Offer a") then offerOpts[#offerOpts + 1] = o end
        end
        if start then
            wipe(offered)
            lines[#lines + 1] = {button = "Click", text = start.name, color = GREEN, onClick = function() C_GossipInfo.SelectOption(start.gossipOptionID) end}
        elseif #offerOpts > 0 then
            local step = #offered + 1
            local want = seq[step]
            lines[#lines + 1] = {text = string.format("Ingredient %d of %d", min(step, #seq), #seq), color = DIM}
            for _, o in ipairs(offerOpts) do
                local isNext = want and o.name:find(want, 1, true)
                lines[#lines + 1] = {button = isNext and "NEXT" or nil, text = o.name,
                    color = isNext and GREEN or DIM,
                    onClick = function() C_GossipInfo.SelectOption(o.gossipOptionID) end}
            end
        else
            lines[#lines + 1] = {text = "Pick 'I have potent ingredients to offer you' to start.", color = DIM}
        end
        lines[#lines + 1] = {text = "Then click the Mysterious Offering at the cauldron and turn in.", color = DIM}
        return {title = "Ofi the Sly: " .. t.name, sub = mixName, icon = "Interface\\Icons\\INV_Misc_Bag_10", color = GOLD, lines = lines}
    end}

-- 4: Vendor -----------------------------------------------------------------
local function merchantName(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(i)
        return info and info.name
    end
    return GetMerchantItemInfo and (GetMerchantItemInfo(i))
end

local mglow = {}
function H:UpdateMerchantGlow()
    for _, g in pairs(mglow) do g:Hide() end
    if not (MerchantFrame and MerchantFrame:IsShown()) or not opt("contextCards") then return end
    local per = MERCHANT_ITEMS_PER_PAGE or 10
    local page = MerchantFrame.page or 1
    for i = 1, per do
        local idx = (page - 1) * per + i
        local btn = _G["MerchantItem" .. i .. "ItemButton"]
        local hints = btn and self:Hints(merchantName(idx))
        if btn and hints then
            local g = mglow[i]
            if not g then
                g = btn:CreateTexture(nil, "OVERLAY", nil, 7)
                g:SetPoint("TOPLEFT", -3, 3); g:SetPoint("BOTTOMRIGHT", 3, -3)
                g:SetColorTexture(0.36, 0.9, 0.5, 0.35)
                mglow[i] = g
            end
            g:Show()
        end
    end
end

provider{key = "vendor", prio = 90,
    active = function() return MerchantFrame and MerchantFrame:IsShown() end,
    build = function()
        local lines = {}
        local n = GetMerchantNumItems and GetMerchantNumItems() or 0
        for i = 1, n do
            local name = merchantName(i)
            local hints = H:Hints(name)
            if hints then
                lines[#lines + 1] = {text = name, color = GREEN, tip = "Needed for: " .. table.concat(hints, ", ")}
                lines[#lines + 1] = {text = "    " .. hints[1], color = DIM}
            end
        end
        if #lines == 0 then return nil end
        H:UpdateMerchantGlow()
        local vendor = UnitName("npc")
        return {title = "Buy for achievements", sub = (vendor and not secret(vendor) and vendor or "This vendor") .. ": highlighted items count", icon = "Interface\\Icons\\INV_Misc_Coin_01", color = GREEN, lines = lines}
    end}

-- 5: Ritual Site obelisk -----------------------------------------------------
local SITES = {
    {name = "Daggerspine Point", map = 2395, x = 34.9, y = 65.4, inside = 2594,
        achs = {{62527, 3, 8}, {62528, 5, 8}, {62535, 5, 8, "solo"}, {62538, 4, 2, "group"}, {62539, 4, 8, "group"}}},
    {name = "Broken Throne", map = 2437, x = 29.7, y = 78.2, inside = 2585,
        achs = {{62524, 3, 8}, {62525, 5, 8}, {62534, 5, 8, "solo"}, {62536, 4, 2, "group"}, {62537, 4, 8, "group"}}},
}
local GENERAL_RITUAL = {{62533, "any site, Tier 3+, all 8 challenges"}, {62543, "Tier 3+ with Patrols on"},
    {62551, "Tier 5, 4+ challenges incl. Patrols"}, {62558, "Tier 5 with Patrols: kill 3+ roaming patrols"},
    {62561, "Tier 5, 4+ challenges incl. Reinforced: kill 51+ enemies"}, {62941, "Tier 6 with all 8 challenges (both sites)"}}

provider{key = "obelisk", prio = 70,
    active = function()
        local map, x, y = playerMap()
        if not map then return false end
        for _, s in ipairs(SITES) do
            if map == s.inside then H.site = s; return true end
            if x and near(map, x, y, s.map, s.x, s.y, 70) then H.site = s; return true end
        end
        return false
    end,
    build = function()
        local s = H.site
        local party = IsInGroup() and GetNumGroupMembers() or 1
        local lines = {}
        local any = false
        lines[#lines + 1] = hdr(string.format("%s  |cff9aa1ad(you: %s)|r", s.name, party > 1 and (party .. " in party") or "solo"))
        for _, a in ipairs(s.achs) do
            local name, done = achInfo(a[1])
            if name and not done then
                any = true
                local ok, why = true, nil
                if a[4] == "solo" and party > 1 then ok, why = false, "leave your party" end
                if a[4] == "group" and party < 3 then ok, why = false, "needs a party of 3+" end
                lines[#lines + 1] = {text = string.format("%s: Tier %d, %d+ challenges%s", name, a[2], a[3],
                    ok and "  |cff5ce680doable now|r" or ("  |cffff8a5c" .. why .. "|r")), color = ok and GREEN or RED}
            end
        end
        local gen = {}
        for _, g in ipairs(GENERAL_RITUAL) do
            local name, done = achInfo(g[1])
            if name and not done then gen[#gen + 1] = {text = name .. ": " .. g[2], color = GOLD} end
        end
        if #gen > 0 then
            any = true
            lines[#lines + 1] = hdr("Any site")
            for _, l in ipairs(gen) do lines[#lines + 1] = l end
        end
        local q, req = counter(62622)
        if q then lines[#lines + 1] = {text = string.format("Ritual Renown: %d/%d", q, req), color = DIM} end
        if not any then return nil end
        lines[#lines + 1] = {text = "Only the active Curious Obelisk works; the other site waits for its rotation.", color = DIM}
        return {title = "Ritual Site advisor", sub = "Set the Tier and challenges before you start", icon = "Interface\\Icons\\Spell_Shadow_RitualOfSacrifice", color = {0.78, 0.45, 1}, lines = lines}
    end}

-- 6: Delves -------------------------------------------------------------------
local DELVES = {
    [2535] = {"Atal'Aman", 61863, 61729}, [2545] = {"Parhelion Plaza", 61893, 61725},
    [2506] = {"Shadowguard Point", 61900, 61733}, [2502] = {"The Shadow Enclave", 61892, 61727},
    [2547] = {"Collegiate Calamity", 61894, 61726}, [2525] = {"The Darkway", 61895, 61728},
    [2504] = {"Twilight Crypts", 61896, 61730}, [2528] = {"Sunkiller Sanctum", 61899, 61732},
    [2571] = {"Sunkiller Sanctum", 61899, 61732},
}
local ROLE_SERIES = {
    DAMAGER = {61711, 61712, 61713}, HEALER = {61714, 61715, 61716}, TANK = {61717, 61718, 61719},
}

provider{key = "delve", prio = 60,
    active = function()
        local map = playerMap()
        H.delve = map and DELVES[map]
        H.delveMap = map
        return H.delve ~= nil
    end,
    build = function()
        local d = H.delve
        local lines = {}
        -- chests VAchieve routes here
        local missing = 0
        for _, t in ipairs(ns.Tasks) do
            if t.stop == "delves" and t.pts and t.pts[1][1] == H.delveMap and not ns:IsDone(t) then missing = missing + 1 end
        end
        local dn, ddone = achInfo(d[2])
        if dn and not ddone then
            local q, req = counter(d[2])
            lines[#lines + 1] = {text = string.format("Sturdy Chests: %s%s", q and (q .. "/" .. req) or "missing",
                missing > 0 and ("  |cff5ce680" .. missing .. " routed - follow the arrow|r") or ""), color = GOLD}
        end
        local sn, sdone = achInfo(d[3])
        if sn and not sdone then
            local miss = missingCriteria(d[3])
            local names = {}
            for _, c in ipairs(miss) do names[#names + 1] = c.name end
            lines[#lines + 1] = {text = "Stories still needed: " .. table.concat(names, ", "), color = GOLD,
                tip = "Each story variant rotates weekly. Hover the delve on the map to see this week's story."}
        end
        local spec = GetSpecialization and GetSpecialization()
        local role = spec and GetSpecializationRole and GetSpecializationRole(spec)
        if role and ROLE_SERIES[role] then
            for _, id in ipairs(ROLE_SERIES[role]) do
                local n, dn2 = achInfo(id)
                if n and not dn2 then
                    local q, req = counter(id)
                    lines[#lines + 1] = {text = string.format("%s%s  |cff5ce680counts on your current spec|r", n, q and (" " .. q .. "/" .. req) or ""), color = GREEN}
                    break
                end
            end
        end
        for _, id in ipairs({61720, 61721, 62206}) do
            local n, dn3 = achInfo(id)
            if n and not dn3 then
                local q, req = counter(id)
                lines[#lines + 1] = {text = n .. (q and (" " .. q .. "/" .. req) or ""), color = DIM}
                break
            end
        end
        if H.delveMap == 2504 then
            for _, c in ipairs(missingCriteria(62120)) do
                if norm(c.name):find("motamra", 1, true) then
                    lines[#lines + 1] = {text = "Loot the end chest: Idol of Pestilence (Penitent Troll: Mot'amra)", color = GREEN}
                end
            end
        end
        local vn, vdone = achInfo(63435)
        if vn and not vdone then lines[#lines + 1] = {text = vn .. ": grab every Mislaid Curiosity", color = DIM} end
        if #lines == 0 then return nil end
        return {title = d[1], sub = "Delve: what still counts here", icon = "Interface\\Icons\\INV_Misc_Lantern_01", color = {0.8, 0.7, 0.5}, lines = lines}
    end}

-- 7: Abundance ------------------------------------------------------------------
local CAVES = {
    {name = "Loaknit Den", map = 2437, x = 31.6, y = 26.1, key = "loaknit", artisan = 61938},
    {name = "Watha'nan Crypts", map = 2395, x = 56.7, y = 65.8, key = "watha", artisan = 61937},
    {name = "Floaret Grotto", map = 2413, x = 66.2, y = 61.7, key = "floaret", artisan = 61939},
    {name = "Abundant Voidburrow", map = 2405, x = 38.9, y = 53.4, key = "voidburrow", artisan = 61940},
}
local BONUS = {{62325, "Treasure Dundun"}, {62326, "Golden Glow"}, {62329, "Runaways"}, {62330, "Gigantic Harvest"}, {62331, "Rain of Abundance"}}
local SCORE = {{62333, "Materials Harvested"}, {62336, "Materials Contributed"}, {62337, "Basic Nodes"}, {62338, "Artisan Nodes"}, {62339, "Bonus Events"}, {62340, "Large Orbs"}}

local function inAbundanceScenario()
    if C_ScenarioInfo and C_ScenarioInfo.GetScenarioInfo then
        local ok, info = pcall(C_ScenarioInfo.GetScenarioInfo)
        if ok and info and info.name and not secret(info.name) and info.name:find("Abundan") then return true end
    end
    return false
end

provider{key = "abundance", prio = 60,
    active = function()
        local map, x, y = playerMap()
        H.cave = nil
        if map and x then
            for _, c in ipairs(CAVES) do
                if near(map, x, y, c.map, c.x, c.y, 160) then H.cave = c end
            end
        end
        return H.cave ~= nil or inAbundanceScenario()
    end,
    build = function()
        local c = H.cave
        local lines = {}
        if c then
            local q, req = counter(c.artisan)
            local an = achInfo(c.artisan)
            if q then lines[#lines + 1] = {text = string.format("%s: %s/%s", an, BreakUpLargeNumbers and BreakUpLargeNumbers(q) or q, BreakUpLargeNumbers and BreakUpLargeNumbers(req) or req), color = GOLD} end
            local bonusNeeded = {}
            for _, b in ipairs(BONUS) do
                for _, crit in ipairs(missingCriteria(b[1])) do
                    if norm(crit.name):find(c.key, 1, true) then bonusNeeded[#bonusNeeded + 1] = b[2] end
                end
            end
            if #bonusNeeded > 0 then
                lines[#lines + 1] = hdr("Bonuses still needed at " .. c.name)
                lines[#lines + 1] = {text = table.concat(bonusNeeded, ", "), color = GREEN, tip = "Fill the bar to 10k in a busy run to trigger a bonus."}
            end
        end
        local scores = {}
        for _, s in ipairs(SCORE) do
            local n, d = achInfo(s[1])
            if n and not d then scores[#scores + 1] = s[2] end
        end
        if #scores > 0 then
            lines[#lines + 1] = hdr("Score 10,000 in ONE run")
            lines[#lines + 1] = {text = table.concat(scores, ", "), color = GOLD}
        end
        for _, id in ipairs({62268, 62324}) do
            local n, d = achInfo(id)
            if n and not d then lines[#lines + 1] = {text = n .. ": " .. ((ns.AchNotes or {})[id] or ""), color = DIM} end
        end
        if #lines == 0 then return nil end
        return {title = c and c.name or "Abundant Harvest", sub = "Abundance: what this run can still earn", icon = "Interface\\Icons\\INV_Misc_Herb_01", color = {0.55, 0.9, 0.45}, lines = lines}
    end}

-- 8: Abyss Anglers ------------------------------------------------------------
provider{key = "anglers", prio = 50,
    active = function()
        local map, x, y = playerMap()
        return map == 2437 and x and x >= 58 and x <= 76 and y >= 10 and y <= 34
    end,
    build = function()
        local lines = {}
        local function species(id, label)
            local miss = missingCriteria(id)
            if #miss > 0 then
                local names = {}
                for _, c in ipairs(miss) do names[#names + 1] = c.name end
                lines[#lines + 1] = {text = label .. ": " .. table.concat(names, ", "), color = GREEN}
            end
        end
        species(62211, "Species")
        species(62212, "Deep species")
        species(62775, "Net catches")
        species(62776, "Rarities")
        for _, id in ipairs({62221, 62342, 62343, 62778, 62832}) do
            local n, d = achInfo(id)
            if n and not d then
                local q, req = counter(id)
                lines[#lines + 1] = {text = n .. (q and (" " .. q .. "/" .. req) or "") .. ((ns.AchNotes or {})[id] and (": " .. ns.AchNotes[id]) or ""), color = GOLD}
            end
        end
        local up = missingCriteria(62777)
        if #up > 0 then
            local names = {}
            for _, c in ipairs(up) do names[#names + 1] = c.name end
            lines[#lines + 1] = {text = "Still to buy from Jeju: " .. table.concat(names, ", "), color = DIM}
        end
        if #lines == 0 then return nil end
        lines[#lines + 1] = {text = "Oxygen vents: 67,26 (seabed) and 65,18 (ravine). Champion of Pahk ~65,25.", color = DIM}
        return {title = "Abyss Anglers", sub = "Dive goals still open", icon = "Interface\\Icons\\INV_Misc_Fish_02", color = {0.35, 0.7, 1}, lines = lines}
    end}

-- 9: Vaults of Atal'Utek ---------------------------------------------------------
local VAULT_ACHS = {63598, 63600, 62600, 62604, 62649, 63601, 62601}
local EVENT_FOR = { -- event name fragment -> achievement it serves
    {"Purifying Earth", 62649}, {"Summoning Ritual", 62600}, {"Cache of the Three", 62604}, {"Underbelly", 62601},
}

local function activeVaultEvents()
    local names = {}
    for _, m in ipairs({2509, 2613}) do
        if C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOIForMap then
            local ok, ids = pcall(C_AreaPoiInfo.GetAreaPOIForMap, m)
            if ok and ids then
                for _, id in ipairs(ids) do
                    local info = C_AreaPoiInfo.GetAreaPOIInfo and C_AreaPoiInfo.GetAreaPOIInfo(m, id)
                    if info and info.name and not secret(info.name) then names[#names + 1] = info.name end
                end
            end
        end
        if C_TaskQuest and C_TaskQuest.GetQuestsOnMap then
            local ok, qs = pcall(C_TaskQuest.GetQuestsOnMap, m)
            if ok and qs then
                for _, q in ipairs(qs) do
                    local t = wqTitle(q.questID or q.questId)
                    if t then names[#names + 1] = t end
                end
            end
        end
    end
    return names
end

provider{key = "vaults", prio = 50,
    active = function()
        local map = playerMap()
        return map == 2509 or map == 2613
    end,
    build = function()
        local lines = {}
        local live = activeVaultEvents()
        local liveNorm = {}
        for _, n in ipairs(live) do liveNorm[#liveNorm + 1] = norm(n) end
        local function isLive(name)
            local k = norm(name)
            for _, l in ipairs(liveNorm) do
                if #k > 4 and (l:find(k, 1, true) or k:find(l, 1, true)) then return true end
            end
            return false
        end
        for _, id in ipairs(VAULT_ACHS) do
            local n, d = achInfo(id)
            if n and not d then
                local miss = missingCriteria(id)
                local eventLive = false
                for _, e in ipairs(EVENT_FOR) do
                    if e[2] == id then for _, l in ipairs(live) do if l:find(e[1], 1, true) then eventLive = true end end end
                end
                local parts, liveAny = {}, eventLive
                for _, c in ipairs(miss) do
                    local L = isLive(c.name)
                    liveAny = liveAny or L
                    parts[#parts + 1] = L and ("|cff5ce680" .. c.name .. " (UP)|r") or c.name
                end
                lines[#lines + 1] = {text = (liveAny and "|cff5ce680LIVE|r  " or "") .. n .. ": " .. table.concat(parts, ", "),
                    color = liveAny and GREEN or DIM}
            end
        end
        for _, id in ipairs({63596, 63653, 63636}) do
            local q, req = counter(id)
            if q then lines[#lines + 1] = {text = string.format("%s %d/%d", achInfo(id), q, req), color = GOLD} end
        end
        if #lines == 0 then return nil end
        return {title = "Vaults of Atal'Utek", sub = "Green = happening right now", icon = "Interface\\Icons\\Spell_Nature_NullifyPoison", color = {0.45, 0.9, 0.45}, lines = lines}
    end}

-- 10: Arcantina --------------------------------------------------------------------
provider{key = "arcantina", prio = 50,
    active = function() return playerMap() == 2541 end,
    build = function()
        local lines = {}
        for _, id in ipairs({61083, 63620}) do
            local miss = missingCriteria(id)
            if #miss > 0 then
                lines[#lines + 1] = hdr(achInfo(id))
                for _, c in ipairs(miss) do
                    local have = itemCount(c.name) > 0
                    local task
                    for _, t in ipairs(ns.Tasks) do
                        if t.crit and type(t.crit) == "string" and norm(c.name):find(norm(t.crit), 1, true) then task = t end
                    end
                    lines[#lines + 1] = {text = c.name .. (have and "  |cff5ce680in your bags: place it|r" or "  |cff9aa1adnot found yet|r"),
                        color = have and GREEN or DIM, button = task and "Go" or nil,
                        onClick = task and function() ns:Pin(task); ns.UI:SelectTab("route") end or nil,
                        tip = task and (task.tldr) or nil}
                end
            end
        end
        local races = missingCriteria(61081)
        if #races > 0 then
            local names = {}
            for _, c in ipairs(races) do names[#names + 1] = c.name end
            lines[#lines + 1] = hdr("Share a Drink: still to toast")
            lines[#lines + 1] = {text = table.concat(names, ", "), color = GOLD, tip = "Hover players: VAchieve tells you when their race is still needed."}
        end
        for _, id in ipairs({61082, 63619}) do
            local miss = missingCriteria(id)
            if #miss > 0 then
                local names = {}
                for _, c in ipairs(miss) do names[#names + 1] = c.name end
                lines[#lines + 1] = {text = achInfo(id) .. ": " .. table.concat(names, ", "), color = DIM}
            end
        end
        if #lines == 0 then return nil end
        return {title = "Arcantina", sub = "Decor, toasts and visitors still needed", icon = "Interface\\Icons\\INV_Drink_05", color = {0.9, 0.55, 0.95}, lines = lines}
    end}

-------------------------------------------------------------------------------
-- Evaluation loop
-------------------------------------------------------------------------------
table.sort(providers, function(a, b) return a.prio > b.prio end)

local built = {}   -- provider key -> {at = time, data = card content}
H.cardDirty = true
function H:MarkCardDirty() self.cardDirty = true end

function H:Evaluate()
    if not opt("contextCards") then Card:Hide(); return end
    -- VAchieve hidden (window closed, no stand-alone arrow): no cards either
    if not ns:InUse() then Card:Hide(); return end
    local now = GetTime()
    for _, p in ipairs(providers) do
        local ok, act = pcall(p.active)
        if ok and act then
            local cache = built[p.key]
            local ok2, data = true, cache and cache.data
            if self.cardDirty or not cache or now - cache.at > 5 or Card.key ~= p.key then
                ok2, data = pcall(p.build)
                built[p.key] = {at = now, data = ok2 and data or nil}
            end
            self.cardDirty = false
            if ok2 and data then
                Card:Show(p.key, data)
                return
            elseif not ok2 then
                geterrorhandler()(data)
            end
        end
    end
    Card:Hide()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("GOSSIP_SHOW")
ev:RegisterEvent("GOSSIP_CLOSED")
ev:RegisterEvent("MERCHANT_SHOW")
ev:RegisterEvent("MERCHANT_CLOSED")
ev:RegisterEvent("MERCHANT_UPDATE")
ev:RegisterEvent("ACHIEVEMENT_EARNED")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("CRITERIA_UPDATE")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("ZONE_CHANGED")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:SetScript("OnEvent", function(_, e, arg)
    if e == "PLAYER_LOGIN" then
        if ns.Off() then ev:UnregisterAllEvents() return end
        H:HookTooltips()
        H:HookMap()
        if C_GossipInfo and C_GossipInfo.SelectOption then
            hooksecurefunc(C_GossipInfo, "SelectOption", function(id)
                local name = optionNames[id]
                if name and name:find("Offer a") then
                    offered[#offered + 1] = name
                    H.cardDirty = true
                    C_Timer.After(0.2, function() H:Evaluate() end)
                end
            end)
        end
        if MerchantFrame_UpdateMerchantInfo then
            hooksecurefunc("MerchantFrame_UpdateMerchantInfo", function() H:UpdateMerchantGlow() end)
        end
        C_Timer.After(6, function() H:BuildIndex() end)
        C_Timer.NewTicker(1, (varuz.PerfWrap or function(_, fn) return fn end)("VAchieve helper cards (every 1 s)", function()
            H:Evaluate()
            if WorldMapFrame and WorldMapFrame:IsShown() then
                H.mapAcc = (H.mapAcc or 0) + 1
                if H.mapAcc % 2 == 0 then H:UpdateMapBadges() end
            end
        end))
    elseif e == "ADDON_LOADED" then
        if WorldMapFrame then H:HookMap() end
    elseif e == "CRITERIA_UPDATE" or e == "BAG_UPDATE_DELAYED" or e == "GROUP_ROSTER_UPDATE"
        or e == "ZONE_CHANGED" or e == "ZONE_CHANGED_NEW_AREA" then
        if e == "CRITERIA_UPDATE" then H.indexStale = true end
        H.cardDirty = true
    elseif e == "GOSSIP_SHOW" then
        H.cardDirty = true
        wipe(optionNames)
        for _, o in ipairs(C_GossipInfo.GetOptions and C_GossipInfo.GetOptions() or {}) do
            if o.gossipOptionID then optionNames[o.gossipOptionID] = o.name end
        end
        H:Evaluate()
    elseif e == "GOSSIP_CLOSED" then
        H.cardDirty = true
        wipe(offered)
        C_Timer.After(0.1, function() H:Evaluate() end)
    elseif e == "MERCHANT_SHOW" or e == "MERCHANT_UPDATE" then
        H.cardDirty = true
        H:Evaluate()
        H:UpdateMerchantGlow()
    elseif e == "MERCHANT_CLOSED" then
        H.cardDirty = true
        for _, g in pairs(mglow) do g:Hide() end
        C_Timer.After(0.1, function() H:Evaluate() end)
    elseif e == "ACHIEVEMENT_EARNED" then
        H.indexStale = true
        H.cardDirty = true
    end
end)

-------------------------------------------------------------------------------
-- Battle pet alerts: a wild pet you still need is nearby
--   * needed for an achievement (safari criteria, "Needed for" index), or
--   * a species you haven't collected yet (option)
-- Seen via nameplates, mouseover and target. One alert per pet per 5 minutes,
-- and per species per minute.
-------------------------------------------------------------------------------
local petSeenGUID, petSeenSpecies = {}, {}

local function petAlert(unit)
    if not ns.db or ns.db.opts.petAlerts == false then return end
    if not (unit and UnitExists(unit) and UnitIsWildBattlePet and UnitIsWildBattlePet(unit)) then return end
    local guid = UnitGUID(unit)
    local name = UnitName(unit)
    if not guid or not name or secret(guid) or secret(name) then return end
    local now = GetTime()
    if petSeenGUID[guid] and now - petSeenGUID[guid] < 300 then return end

    local reasons = {}
    for _, h in ipairs(H:Hints(name) or {}) do reasons[#reasons + 1] = h end
    local species = UnitBattlePetSpeciesID and UnitBattlePetSpeciesID(unit)
    if species and ns.db.opts.petUncollected ~= false and C_PetJournal and C_PetJournal.GetNumCollectedInfo then
        local owned = C_PetJournal.GetNumCollectedInfo(species)
        if owned == 0 then reasons[#reasons + 1] = "not in your collection" end
    end
    if #reasons == 0 then return end
    petSeenGUID[guid] = now
    local skey = species or name
    if petSeenSpecies[skey] and now - petSeenSpecies[skey] < 60 then return end
    petSeenSpecies[skey] = now

    local msg = string.format("|cff40c8f0VAchieve:|r wild |cff5ce680%s|r nearby! (%s)", name, table.concat(reasons, ", "))
    if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
        RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
    end
    ns:Print(msg)
    if ns.db.opts.sound ~= false and SOUNDKIT then
        PlaySound(SOUNDKIT.UI_PET_BATTLE_START or SOUNDKIT.RAID_WARNING, "Master")
    end
    -- star marker so it's easy to spot (solo or as leader; harmless otherwise)
    if ns.db.opts.petMark ~= false and SetRaidTarget and GetRaidTargetIndex and not GetRaidTargetIndex(unit) then
        pcall(SetRaidTarget, unit, 1)
    end
end
H.PetAlert = petAlert

-- piggyback on the helpers' event frame
ev:RegisterEvent("NAME_PLATE_UNIT_ADDED")
ev:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
local baseHandler = ev:GetScript("OnEvent")
ev:SetScript("OnEvent", function(self, e, arg, ...)
    if e == "NAME_PLATE_UNIT_ADDED" then petAlert(arg)
    elseif e == "UPDATE_MOUSEOVER_UNIT" then petAlert("mouseover")
    elseif e == "PLAYER_TARGET_CHANGED" then petAlert("target")
    else return baseHandler(self, e, arg, ...) end
end)
