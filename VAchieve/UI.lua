-------------------------------------------------------------------------------
-- VAchieve UI
-------------------------------------------------------------------------------
local _, varuz = ...
varuz.VA = varuz.VA or {} -- VAchieve keeps its own table inside Varuz Forever
local ns = varuz.VA

local UI = {}
ns.UI = UI

local floor, max, min, pi = math.floor, math.max, math.min, math.pi
local W = 392
local MAXW = 520
local PAD = 10
local HEADER_H, STRIP_H, TABS_H, CARD_H = 36, 44, 28, 168

local C -- set in Create (ns.C)

-------------------------------------------------------------------------------
-- Widget helpers
-------------------------------------------------------------------------------
local function color(tex, c, a)
    tex:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
end

local function Font(parent, size, c, flags, face, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont(face or ns.FONT, size, flags or "")
    c = c or ns.C.text
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.75)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function Skin(f, bg, border)
    if not f.zbg then
        f.zbg = f:CreateTexture(nil, "BACKGROUND", nil, -8)
        f.zbg:SetAllPoints()
        f.zedges = {}
        for i = 1, 4 do f.zedges[i] = f:CreateTexture(nil, "BORDER", nil, 7) end
        local e = f.zedges
        e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(1)
        e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(1)
        e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(1)
        e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(1)
    end
    color(f.zbg, bg or ns.C.panel)
    for _, e in ipairs(f.zedges) do
        if border then color(e, border); e:Show() else e:Hide() end
    end
end

local function Tooltip(owner, title, lines)
    owner:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(type(title) == "function" and title() or title, 1, 1, 1)
        if type(lines) == "function" then lines = lines() end
        if lines then GameTooltip:AddLine(lines, 0.75, 0.78, 0.84, true) end
        GameTooltip:Show()
    end)
    owner:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Flat button. style: nil | "primary" | "ghost" | "danger"
local function Button(parent, text, w, h, onClick, style)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h or 22)
    local base, hover, txt
    if style == "primary" then
        base, hover, txt = {0.16, 0.52, 0.66, 1}, {0.22, 0.64, 0.80, 1}, {1, 1, 1, 1}
    elseif style == "ghost" then
        base, hover, txt = {0, 0, 0, 0}, {1, 1, 1, 0.08}, ns.C.dim
    elseif style == "danger" then
        base, hover, txt = {0.35, 0.12, 0.12, 1}, {0.50, 0.16, 0.16, 1}, {1, 0.85, 0.85, 1}
    else
        base, hover, txt = ns.C.panel2, {0.17, 0.19, 0.24, 1}, ns.C.text
    end
    Skin(b, base, style ~= "ghost" and ns.C.border or nil)
    b.label = Font(b, 11, txt, nil, ns.FONT)
    b.label:SetPoint("CENTER", 0, 0)
    b.label:SetJustifyH("CENTER")
    b.label:SetText(text)
    b:SetScript("OnEnter", function() color(b.zbg, hover) end)
    b:SetScript("OnLeave", function() color(b.zbg, base) end)
    b:SetScript("OnMouseDown", function() b.label:SetPoint("CENTER", 1, -1) end)
    b:SetScript("OnMouseUp", function() b.label:SetPoint("CENTER", 0, 0) end)
    b:SetScript("OnClick", onClick)
    b.SetLabel = function(self, t) self.label:SetText(t) end
    b.SetStyleColors = function(self, nb, nh) base, hover = nb, nh; color(self.zbg, base) end
    return b
end

local function ProgressBar(parent, h)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(h or 4)
    Skin(bar, {1, 1, 1, 0.07})
    bar.fill = bar:CreateTexture(nil, "ARTWORK")
    bar.fill:SetPoint("TOPLEFT"); bar.fill:SetPoint("BOTTOMLEFT")
    color(bar.fill, ns.C.accent)
    function bar:SetProgress(v, c)
        v = max(0, min(1, v or 0))
        self.value = v
        local w = self:GetWidth()
        if w <= 0 then w = 100 end
        self.fill:SetWidth(max(0.001, w * v))
        if c then color(self.fill, c) end
        self.fill:SetShown(v > 0)
    end
    -- widths aren't known until layout; re-apply once they are
    bar:SetScript("OnSizeChanged", function(self) if self.value then self:SetProgress(self.value) end end)
    return bar
end

-- Simple virtualised list with mouse-wheel scrolling and a thin scroll thumb
local function VirtualList(parent, rowH, makeRow, fillRow)
    local L = CreateFrame("Frame", nil, parent)
    L:SetClipsChildren(true)
    L.rows, L.data, L.offset, L.rowH, L.visible = {}, {}, 0, rowH, 0
    L:EnableMouseWheel(true)
    local thumb = L:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(3)
    color(thumb, ns.C.accent, 0.55)
    L.thumb = thumb

    function L:Layout()
        local h = self:GetHeight()
        if h <= 0 then return end
        local n = math.ceil(h / rowH)
        for i = #self.rows + 1, n do
            local row = makeRow(self)
            row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
            row:SetPoint("RIGHT", self, "RIGHT", -6, 0)
            row:SetHeight(rowH)
            self.rows[i] = row
        end
        self.visible = n
        self:Update()
    end
    function L:MaxOffset()
        return max(0, #self.data - floor(self:GetHeight() / rowH))
    end
    function L:Scroll(d)
        self.offset = max(0, min(self:MaxOffset(), self.offset + d))
        self:Update()
    end
    function L:SetData(d, keepOffset)
        self.data = d or {}
        if not keepOffset then self.offset = 0 end
        self.offset = min(self.offset, self:MaxOffset())
        self:Update()
    end
    function L:Update()
        for i, row in ipairs(self.rows) do
            local idx = i + self.offset
            local item = self.data[idx]
            if item and i <= self.visible then
                row:Show()
                fillRow(row, item, idx)
            else
                row:Hide()
            end
        end
        local total, h = #self.data, self:GetHeight()
        local shown = floor(h / rowH)
        if total > shown and h > 0 then
            local th = max(18, h * shown / total)
            local y = (h - th) * (self.offset / max(1, self:MaxOffset()))
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPRIGHT", 0, -y)
            thumb:SetHeight(th)
            thumb:Show()
        else
            thumb:Hide()
        end
    end
    L:SetScript("OnMouseWheel", function(self, delta) self:Scroll(-delta * 3) end)
    L:SetScript("OnSizeChanged", function(self) self:Layout() end)
    return L
end

local function Checkbox(parent, label, get, set, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(W - 2 * PAD, 22)
    local box = CreateFrame("Frame", nil, b)
    box:SetSize(14, 14)
    box:SetPoint("LEFT", 0, 0)
    Skin(box, ns.C.panel2, ns.C.border)
    local tick = box:CreateTexture(nil, "ARTWORK")
    tick:SetPoint("TOPLEFT", 3, -3); tick:SetPoint("BOTTOMRIGHT", -3, 3)
    color(tick, ns.C.accent)
    local fs = Font(b, 12, ns.C.text)
    fs:SetPoint("LEFT", box, "RIGHT", 8, 0)
    fs:SetText(label)
    function b:Sync() tick:SetShown(get() and true or false) end
    b:SetScript("OnClick", function(self) set(not get()); self:Sync() end)
    b:SetScript("OnEnter", function() fs:SetTextColor(1, 1, 1) end)
    b:SetScript("OnLeave", function() local c = ns.C.text; fs:SetTextColor(c[1], c[2], c[3]) end)
    if tip then Tooltip(b, label, tip) end
    b:Sync()
    return b
end

local function Slider(parent, label, lo, hi, step, get, set, fmt)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(W - 2 * PAD, 40)
    local fs = Font(f, 12, ns.C.text)
    fs:SetPoint("TOPLEFT", 0, 0)
    fs:SetText(label)
    local val = Font(f, 12, ns.C.gold)
    val:SetPoint("TOPRIGHT", 0, 0)
    val:SetJustifyH("RIGHT")
    local s = CreateFrame("Slider", nil, f)
    s:SetOrientation("HORIZONTAL")
    s:SetPoint("TOPLEFT", 0, -20); s:SetPoint("TOPRIGHT", 0, -20)
    s:SetHeight(12)
    s:EnableMouse(true)
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(4)
    color(track, {1, 1, 1, 0.1})
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(10, 14)
    color(thumb, ns.C.accent)
    s:SetThumbTexture(thumb)
    s:SetMinMaxValues(lo, hi)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    local function show(v) val:SetText(fmt and fmt(v) or tostring(v)) end
    s:SetScript("OnValueChanged", function(_, v, user)
        v = floor(v / step + 0.5) * step
        show(v)
        if user then set(v) end
    end)
    function f:Sync() local v = get(); s:SetValue(v); show(v) end
    f:Sync()
    return f
end

local function KindIcon(tex, kind, override)
    local k = ns.KIND[kind] or ns.KIND.treasure
    if override then
        tex:SetTexture(override)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        return
    end
    tex:SetTexture(k.icon)
    if k.icon:find("Icons") then tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) else tex:SetTexCoord(0, 1, 0, 1) end
end

local function hex(c)
    return string.format("%02x%02x%02x", floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255))
end

-------------------------------------------------------------------------------
-- Context menu for a task
-------------------------------------------------------------------------------
local function TaskMenu(owner, t)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(t.name)
        local state = ns:TaskState(t)
        if state ~= "done" then
            if t.pts then root:CreateButton("Go here next", function() ns:Pin(t) end) end
            root:CreateButton("|cff5ce680Mark done|r", function() ns:MarkDone(t) end)
            root:CreateButton("Skip for " .. ns.db.opts.snooze .. " min", function() ns:Skip(t) end)
            if t.route == false or t.poi or state == "locked" then
                root:CreateButton(ns.cdb.include[t.id] and "Remove from route" or "Add to route",
                    function() ns:ToggleInclude(t) end)
            end
            if t.kind == "event" or t.vig then
                root:CreateButton("It's up now (route for 20 min)", function() ns:ActivateFor(t, 20) end)
            end
            if t.pts and #t.pts > 1 then
                root:CreateButton("Restart its sub-steps", function() ns:ResetSteps(t) end)
            end
        else
            root:CreateButton("Un-mark (not done)", function() ns:Unmark(t) end)
        end
        local id = ns:ResolveAch(t.ach)
        if id and OpenAchievementFrameToAchievement then
            root:CreateButton("Open achievement", function() OpenAchievementFrameToAchievement(id) end)
        end
    end)
end

local function TaskTooltip(owner, t, node)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local k = ns.KIND[t.kind]
    GameTooltip:AddLine(t.name, 1, 1, 1)
    if k then GameTooltip:AddLine(k.label, k.color[1], k.color[2], k.color[3]) end
    local s = ns:Sub(t)
    local p = t.pts and t.pts[s]
    GameTooltip:AddLine(p and p[4] or t.tldr, C.gold[1], C.gold[2], C.gold[3], true)
    if t.pts and #t.pts > 1 then
        GameTooltip:AddLine(" ")
        for i, pt in ipairs(t.pts) do
            local col = i < s and "|cff5f6672" or (i == s and "|cffffd24d" or "|cffc8ccd4")
            GameTooltip:AddLine(col .. i .. ". " .. (pt[4] or "") .. "|r", 1, 1, 1, true)
        end
    end
    if t.note then GameTooltip:AddLine(" "); GameTooltip:AddLine(t.note, 0.7, 0.74, 0.8, true) end
    -- ingredient / item requirements with live counts
    if t.need then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Needs:", 1, 0.82, 0.3)
        for id, n in pairs(t.need) do
            local have = ns.itemCount(id)
            local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("item " .. id)
            local col = have >= n and "|cff5ce680" or "|cffff8a5c"
            GameTooltip:AddLine(string.format("%s%d/%d|r  %s", col, math.min(have, n), n, name), 0.85, 0.87, 0.9)
        end
    end
    -- checklist achievements: show exactly which criteria are still missing
    if t.kind == "achv" then
        local id = ns:ResolveAch(t.ach)
        local n = id and GetAchievementNumCriteria(id) or 0
        local shown = 0
        for i = 1, n do
            local str, _, done, q, req = GetAchievementCriteriaInfo(id, i)
            if str and not done then
                if shown == 0 then GameTooltip:AddLine(" "); GameTooltip:AddLine("Still needed:", 1, 0.82, 0.3) end
                shown = shown + 1
                if shown <= 14 then
                    local prog = (req and req > 1) and string.format("  |cff9aa1ad%d/%d|r", q or 0, req) or ""
                    GameTooltip:AddLine("- " .. str .. prog, 0.85, 0.87, 0.9)
                end
            end
        end
        if shown > 14 then GameTooltip:AddLine(string.format("...and %d more", shown - 14), 0.6, 0.63, 0.7) end
    end
    if p then
        local st = ns.StopByKey[t.stop]
        local mi = C_Map.GetMapInfo(p[1])
        GameTooltip:AddLine(string.format("%s  %.1f, %.1f", mi and mi.name or (st and st.name) or "", p[2], p[3]), 0.5, 0.53, 0.6)
    end
    local cur, tot, _, aname = ns:AchProgress(t.ach)
    if aname then
        GameTooltip:AddLine(string.format("%s: %d/%d", aname, cur or 0, tot or 0), 0.45, 0.78, 0.95)
        local eta = ns.Extras and ns.Extras.EtaText and ns.Extras:EtaText(ns:ResolveAch(t.ach))
        if eta then GameTooltip:AddLine(eta, 0.6, 0.85, 1) end
    end
    if node and node.legYd then
        GameTooltip:AddLine(string.format("Leg: %s (%s)   Arrive: +%s", ns.FormatDist(node.legYd),
            ns.FormatTime(node.leg), ns.FormatTimeShort(node.cum)), 0.6, 0.63, 0.7)
    end
    GameTooltip:AddLine(ns:IsTrackable(t) and "|cff5ce680Auto-detects completion|r" or "|cffb0b7c3Mark done manually (or loot/talk at the spot)|r")
    GameTooltip:AddLine("Click: go here next   Right-click: options", 0.45, 0.48, 0.55)
    GameTooltip:Show()
end

-------------------------------------------------------------------------------
-- Main frame
-------------------------------------------------------------------------------
function UI:Create()
    if self.frame then return end
    C = ns.C
    local db = ns.db.ui
    local f = CreateFrame("Frame", "VAchieveFrame", UIParent)
    self.frame = f
    f:SetSize(math.max(W, math.min(MAXW, db.w or W)), db.h or 560)
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:SetResizable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    if f.SetResizeBounds then f:SetResizeBounds(W, 360, MAXW, 1100) end
    f:SetScale(db.scale or 1)
    if db.point then f:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4])
    else f:SetPoint("RIGHT", UIParent, "RIGHT", -60, 40) end
    Skin(f, C.bg, C.border)

    -- subtle top glow
    local glow = f:CreateTexture(nil, "BACKGROUND", nil, -7)
    glow:SetPoint("TOPLEFT", 1, -1); glow:SetPoint("TOPRIGHT", -1, -1); glow:SetHeight(90)
    glow:SetColorTexture(1, 1, 1, 1)
    glow:SetGradient("VERTICAL", CreateColor(0.25, 0.78, 0.95, 0), CreateColor(0.25, 0.78, 0.95, 0.07))

    self:CreateHeader()
    self:CreateStrip()
    self:CreateTabs()
    self:CreateRouteTab()
    self:CreateOngoingTab()
    self:CreateChecklistTab()
    self:CreateOptionsTab()

    -- resize grip
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        ns.db.ui.h = f:GetHeight()
        ns.db.ui.w = f:GetWidth()
        UI:SavePos()
    end)
    self.grip = grip

    f:SetScript("OnSizeChanged", function() UI:LayoutTabs(); if UI.card then UI:Refresh() end end)
    f:SetScript("OnShow", function() ns.db.ui.shown = true; UI:Refresh(); if ns.Arrow then ns.Arrow:Refresh() end end)
    f:SetScript("OnHide", function() ns.db.ui.shown = false; if ns.Arrow then ns.Arrow:Refresh() end end)

    self:SelectTab(db.tab or "route")
    self:ApplyCompact()
    if db.shown then f:Show() else f:Hide() end
end

function UI:SavePos()
    local p, _, rp, x, y = self.frame:GetPoint()
    ns.db.ui.point = {p, rp, x, y}
end

function UI:Toggle()
    if not self.frame then return end
    if self.frame:IsShown() then self.frame:Hide() else self.frame:Show() end
end

function UI:CreateHeader()
    local f = self.frame
    local h = CreateFrame("Frame", nil, f)
    h:SetPoint("TOPLEFT", 1, -1); h:SetPoint("TOPRIGHT", -1, -1)
    h:SetHeight(HEADER_H)
    h:EnableMouse(true)
    h:RegisterForDrag("LeftButton")
    h:SetScript("OnDragStart", function() f:StartMoving() end)
    h:SetScript("OnDragStop", function() f:StopMovingOrSizing(); UI:SavePos() end)
    self.header = h

    local icon = h:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", PAD, 0)
    icon:SetTexture("Interface\\Icons\\Achievement_General")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local title = Font(h, 15, C.text, nil, ns.FONT)
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText("|cff40c8f0V|rAchieve")

    -- scope selector
    local scope = CreateFrame("Button", nil, h)
    scope:SetHeight(22)
    scope:SetPoint("LEFT", title, "RIGHT", 10, 0)
    Skin(scope, C.panel2, C.border)
    scope.label = Font(scope, 11, C.text)
    scope.label:SetPoint("LEFT", 8, 0)
    local caret = scope:CreateTexture(nil, "OVERLAY")
    caret:SetTexture(ns.MEDIA .. "arrow.tga")
    caret:SetSize(9, 9)
    caret:SetRotation(pi)
    caret:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
    caret:SetPoint("RIGHT", -7, 0)
    scope:SetScript("OnClick", function(btn) UI:ScopeMenu(btn) end)
    scope:SetScript("OnEnter", function() color(scope.zbg, {0.17, 0.19, 0.24, 1}) end)
    scope:SetScript("OnLeave", function() color(scope.zbg, C.panel2) end)
    self.scopeBtn = scope

    local close = Button(h, "X", 22, 22, function() f:Hide() end, "ghost")
    close:SetPoint("RIGHT", -6, 0)
    close.label:SetFont(ns.FONT_NARROW, 13, "")
    Tooltip(close, "Close", "/va to reopen")

    local compact = Button(h, "-", 22, 22, function()
        ns.db.ui.compact = not ns.db.ui.compact
        UI:ApplyCompact()
    end, "ghost")
    compact:SetPoint("RIGHT", close, "LEFT", -2, 0)
    compact.label:SetFont(ns.FONT, 14, "")
    Tooltip(compact, "Compact mode", "Show only the current step")
    self.compactBtn = compact

    local arrowBtn = CreateFrame("Button", nil, h)
    arrowBtn:SetSize(22, 22)
    arrowBtn:SetPoint("RIGHT", compact, "LEFT", -2, 0)
    local at = arrowBtn:CreateTexture(nil, "ARTWORK")
    at:SetTexture(ns.MEDIA .. "arrow.tga")
    at:SetSize(13, 13)
    at:SetPoint("CENTER")
    arrowBtn.tex = at
    arrowBtn:SetScript("OnClick", function() ns.Arrow:Toggle(); UI:Refresh() end)
    Tooltip(arrowBtn, "Toggle waypoint arrow", "/va arrow")
    self.arrowBtn = arrowBtn

    local line = h:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
    color(line, C.border)

    -- thin accent along the top edge, tinted with the zone's color
    local top = h:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(2)
    color(top, C.accent)
    self.topAccent = top
end

function UI:ScopeMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("Route scope")
        local function radio(label, key)
            root:CreateRadio(label, function() return ns.db.opts.scope == key end, function()
                ns.db.opts.scope = key
                ns.pinned = nil
                ns:Dirty("scope")
            end)
        end
        radio("Auto (zone you're in)", "auto")
        for _, s in ipairs(ns.Stops) do
            radio(string.format("|cff%s%d.|r %s", hex(s.color), s.index, s.name), s.key)
        end
        radio("All zones", "all")
    end)
end

function UI:CreateStrip()
    local f = self.frame
    local s = CreateFrame("Frame", nil, f)
    s:SetPoint("TOPLEFT", 1, -(HEADER_H + 1)); s:SetPoint("TOPRIGHT", -1, -(HEADER_H + 1))
    s:SetHeight(STRIP_H)
    self.strip = s

    local stop = Font(s, 12, C.text)
    stop:SetPoint("TOPLEFT", PAD, -8)
    self.stripStop = stop

    local stat = Font(s, 11, C.dim, nil, ns.FONT_NARROW)
    stat:SetPoint("TOPRIGHT", -PAD, -9)
    stat:SetJustifyH("RIGHT")
    self.stripStat = stat

    local bar = ProgressBar(s, 4)
    bar:SetPoint("TOPLEFT", PAD, -27); bar:SetPoint("TOPRIGHT", -PAD, -27)
    self.stripBar = bar

    local sub = Font(s, 10, C.faint, nil, ns.FONT_NARROW)
    sub:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -3)
    self.stripSub = sub
    local sub2 = Font(s, 10, C.faint, nil, ns.FONT_NARROW)
    sub2:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -3)
    sub2:SetJustifyH("RIGHT")
    self.stripSub2 = sub2
end

local TABS = {
    {key = "route", label = "Route"},
    {key = "week", label = "Week"},
    {key = "ongoing", label = "Ongoing"},
    {key = "checklist", label = "Missing"},
    {key = "progress", label = "Progress"},
    {key = "options", label = "Options"},
}

function UI:CreateTabs()
    local f = self.frame
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", 1, -(HEADER_H + STRIP_H + 1))
    bar:SetPoint("TOPRIGHT", -1, -(HEADER_H + STRIP_H + 1))
    bar:SetHeight(TABS_H)
    self.tabBar = bar
    local line = bar:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
    color(line, C.border)
    self.tabs, self.pages = {}, {}
    local tw = (W - 2) / #TABS
    for i, tab in ipairs(TABS) do
        local b = CreateFrame("Button", nil, bar)
        b:SetSize(tw, TABS_H)
        b:SetPoint("LEFT", (i - 1) * tw, 0)
        b.label = Font(b, 11, C.dim)
        b.label:SetPoint("CENTER", 0, 1)
        b.label:SetText(tab.label)
        b.under = b:CreateTexture(nil, "OVERLAY")
        b.under:SetPoint("BOTTOMLEFT", 14, 0); b.under:SetPoint("BOTTOMRIGHT", -14, 0)
        b.under:SetHeight(2)
        color(b.under, C.accent)
        b.count = Font(b, 10, C.faint, nil, ns.FONT_NARROW)
        b.count:SetPoint("LEFT", b.label, "RIGHT", 4, 0)
        b:SetScript("OnClick", function() UI:SelectTab(tab.key) end)
        b:SetScript("OnEnter", function() if UI.tab ~= tab.key then b.label:SetTextColor(1, 1, 1) end end)
        b:SetScript("OnLeave", function() if UI.tab ~= tab.key then b.label:SetTextColor(C.dim[1], C.dim[2], C.dim[3]) end end)
        self.tabs[tab.key] = b
        b.index = i

        local page = CreateFrame("Frame", nil, f)
        page:SetPoint("TOPLEFT", 1, -(HEADER_H + STRIP_H + TABS_H + 1))
        page:SetPoint("BOTTOMRIGHT", -1, 1)
        page:Hide()
        self.pages[tab.key] = page
    end
end

-- tabs share the window width evenly (the window can be resized wider)
function UI:LayoutTabs()
    if not self.tabs then return end
    local tw = (self.frame:GetWidth() - 2) / #TABS
    for _, b in pairs(self.tabs) do
        b:SetWidth(tw)
        b:ClearAllPoints()
        b:SetPoint("LEFT", self.tabBar, "LEFT", (b.index - 1) * tw, 0)
    end
end

function UI:SelectTab(key)
    self.tab = key
    ns.db.ui.tab = key
    for k, b in pairs(self.tabs) do
        local on = (k == key)
        b.under:SetShown(on)
        if on then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(C.dim[1], C.dim[2], C.dim[3]) end
        self.pages[k]:SetShown(on)
    end
    if key == "checklist" then self:BuildChecklist() end
    if ns.Extras and ns.Extras.OnTab then ns.Extras:OnTab(key) end
    self:Refresh()
end

function UI:ApplyCompact()
    local f = self.frame
    local compact = ns.db.ui.compact
    self.compactBtn:SetLabel(compact and "+" or "-")
    if compact then
        self.tabBar:Hide()
        for _, p in pairs(self.pages) do p:Hide() end
        self.strip:Hide()
        self.card:SetParent(f)
        self.card:ClearAllPoints()
        self.card:SetPoint("TOPLEFT", PAD, -(HEADER_H + 8))
        self.card:SetPoint("TOPRIGHT", -PAD, -(HEADER_H + 8))
        self.card:Show()
        self:FitCompact()
        self.grip:Hide()
    else
        self.tabBar:Show()
        self.strip:Show()
        self.card:SetParent(self.pages.route)
        self.card:ClearAllPoints()
        self.card:SetPoint("TOPLEFT", PAD, -PAD)
        self.card:SetPoint("TOPRIGHT", -PAD, -PAD)
        if f.SetResizeBounds then f:SetResizeBounds(W, 360, MAXW, 1100) end
        f:SetHeight(ns.db.ui.h or 560)
        self.grip:Show()
        self:SelectTab(self.tab or "route")
    end
end

-- compact mode: window hugs the card
function UI:FitCompact()
    if not ns.db.ui.compact then return end
    local f = self.frame
    local h = HEADER_H + self.card:GetHeight() + 18
    if f.SetResizeBounds then f:SetResizeBounds(W, h, MAXW, h) end
    f:SetHeight(h)
end

-------------------------------------------------------------------------------
-- Route tab: NOW card + up-next list
-------------------------------------------------------------------------------
function UI:CreateRouteTab()
    local page = self.pages.route

    -- NOW card
    local card = CreateFrame("Frame", nil, page)
    card:SetHeight(CARD_H)
    card:SetPoint("TOPLEFT", PAD, -PAD)
    card:SetPoint("TOPRIGHT", -PAD, -PAD)
    Skin(card, C.panel, C.border)
    self.card = card

    card.stripe = card:CreateTexture(nil, "ARTWORK")
    card.stripe:SetPoint("TOPLEFT", 1, -1); card.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    card.stripe:SetWidth(3)

    card.shade = card:CreateTexture(nil, "BACKGROUND", nil, -6)
    card.shade:SetPoint("TOPLEFT", 1, -1); card.shade:SetPoint("BOTTOMRIGHT", -1, 1)
    card.shade:SetColorTexture(1, 1, 1, 1)
    card.shade:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0))

    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(30, 30)
    card.icon:SetPoint("TOPLEFT", 12, -10)

    card.now = Font(card, 10, C.accent, nil, ns.FONT)
    card.now:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 9, 1)
    card.now:SetText("NOW")

    card.kind = Font(card, 10, C.gold, nil, ns.FONT)
    card.kind:SetPoint("LEFT", card.now, "RIGHT", 6, 0)

    card.track = Font(card, 10, C.green, nil, ns.FONT_NARROW)
    card.track:SetPoint("TOPRIGHT", -10, -10)
    card.track:SetJustifyH("RIGHT")

    card.name = Font(card, 12, C.dim)
    card.name:SetPoint("TOPLEFT", card.now, "BOTTOMLEFT", 0, -3)
    card.name:SetPoint("RIGHT", card, "RIGHT", -10, 0)

    card.tldr = Font(card, 15, C.text)
    card.tldr:SetPoint("TOPLEFT", card.icon, "BOTTOMLEFT", 0, -9)
    card.tldr:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    card.tldr:SetWordWrap(true)
    card.tldr:SetMaxLines(3)
    card.tldr:SetSpacing(2)

    card.detail = Font(card, 11, C.dim)
    card.detail:SetPoint("TOPLEFT", card.tldr, "BOTTOMLEFT", 0, -5)
    card.detail:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    card.detail:SetWordWrap(true)
    card.detail:SetMaxLines(2)

    -- why the router picked this step
    card.reason = Font(card, 10, {0.55, 0.75, 0.88, 1}, nil, ns.FONT_NARROW)
    card.reason:SetPoint("TOPLEFT", card.detail, "BOTTOMLEFT", 0, -5)
    card.reason:SetPoint("RIGHT", card, "RIGHT", -12, 0)

    -- completion flash + slide-in
    card.flash = card:CreateTexture(nil, "OVERLAY", nil, 7)
    card.flash:SetPoint("TOPLEFT", 1, -1); card.flash:SetPoint("BOTTOMRIGHT", -1, 1)
    card.flash:SetColorTexture(0.36, 0.90, 0.50, 1)
    card.flash:SetAlpha(0)
    local fg = card.flash:CreateAnimationGroup()
    local fa = fg:CreateAnimation("Alpha")
    fa:SetFromAlpha(0.45); fa:SetToAlpha(0); fa:SetDuration(0.7); fa:SetSmoothing("OUT")
    card.flashAnim = fg
    local sg = card:CreateAnimationGroup()
    local s1 = sg:CreateAnimation("Translation"); s1:SetOffset(26, 0); s1:SetDuration(0); s1:SetOrder(1)
    local s2 = sg:CreateAnimation("Translation"); s2:SetOffset(-26, 0); s2:SetDuration(0.28); s2:SetOrder(2); s2:SetSmoothing("OUT")
    card.slideAnim = sg

    -- steps dots for multi-point chains
    card.dots = {}

    -- bottom row
    local bottom = CreateFrame("Frame", nil, card)
    bottom:SetPoint("BOTTOMLEFT", 1, 1); bottom:SetPoint("BOTTOMRIGHT", -1, 1)
    bottom:SetHeight(34)
    Skin(bottom, {0, 0, 0, 0.18})
    card.bottom = bottom

    card.mini = bottom:CreateTexture(nil, "ARTWORK")
    card.mini:SetTexture(ns.MEDIA .. "arrow.tga")
    card.mini:SetSize(18, 18)
    card.mini:SetPoint("LEFT", 10, 0)

    card.dist = Font(bottom, 13, C.gold)
    card.dist:SetPoint("LEFT", card.mini, "RIGHT", 7, 0)

    card.done = Button(bottom, "Done", 52, 22, function()
        local t = ns:Current(); if t then ns:MarkDone(t) end
    end, "primary")
    card.done:SetPoint("RIGHT", -6, 0)
    Tooltip(card.done, "Mark this step done", "Most steps complete automatically when the game records them.")

    card.skip = Button(bottom, "Skip", 44, 22, function()
        local t = ns:Current(); if t then ns:Skip(t) end
    end)
    card.skip:SetPoint("RIGHT", card.done, "LEFT", -4, 0)
    Tooltip(card.skip, "Skip for now", function() return "Hidden for " .. ns.db.opts.snooze .. " minutes (rares come back early if spotted)." end)

    card.next = Button(bottom, "Next", 44, 22, function()
        local t = ns:Current(); if t then ns:Advance(t, 1, true) end
    end)
    card.next:SetPoint("RIGHT", card.skip, "LEFT", -4, 0)
    Tooltip(card.next, "Next sub-step", "Use this if a sub-step didn't advance by itself.")

    card.back = Button(bottom, "Back", 44, 22, function()
        local t = ns:Current(); if t then ns:Advance(t, -1) end
    end)
    card.back:SetPoint("RIGHT", card.next, "LEFT", -4, 0)

    card:EnableMouse(true)
    card:SetScript("OnMouseUp", function(_, btn)
        local t = ns:Current()
        if btn == "RightButton" and t then TaskMenu(card, t) end
    end)
    card:SetScript("OnEnter", function(self)
        local t = ns:Current()
        if t then TaskTooltip(self, t, ns.route[1]) end
    end)
    card:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- empty-state
    card.emptyIcon = card:CreateTexture(nil, "ARTWORK")
    card.emptyIcon:SetSize(36, 36)
    card.emptyIcon:SetPoint("TOPLEFT", 16, -18)
    card.emptyIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.empty = Font(card, 13, C.text)
    card.empty:SetPoint("TOPLEFT", card.emptyIcon, "TOPRIGHT", 12, -1)
    card.empty:SetPoint("RIGHT", card, "RIGHT", -16, 0)
    card.empty:SetWordWrap(true)
    card.empty:SetJustifyH("LEFT")
    card.emptyBtn = Button(card, "Next zone", 100, 24, function() UI:NextZone() end, "primary")
    card.emptyBtn:SetPoint("BOTTOMLEFT", 16, 14)

    -- Up next header
    local hdr = CreateFrame("Frame", nil, page)
    hdr:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -10)
    hdr:SetPoint("TOPRIGHT", card, "BOTTOMRIGHT", 0, -10)
    hdr:SetHeight(20)
    local hl = Font(hdr, 10, C.dim)
    hl:SetPoint("LEFT", 2, 0)
    hl:SetText("UP NEXT")
    self.nextLabel = hl
    local replan = Button(hdr, "Re-plan", 62, 18, function() ns:ClearSolo(); ns:InvalidateState(); ns:RequestSolve() end, "ghost")
    replan:SetPoint("RIGHT", 0, 0)
    replan.label:SetFont(ns.FONT_NARROW, 11, "")
    Tooltip(replan, "Re-optimize now", "The route re-plans itself whenever you move ~120 yd, finish/skip a step, or every 30s. While the route holds one achievement only (Alt-click in the achievement window), this brings your full route back.")
    local planned = Font(hdr, 10, C.faint, nil, ns.FONT_NARROW)
    planned:SetPoint("RIGHT", replan, "LEFT", -4, 0)
    -- Completionist: quests in your log and world quests that are up join the route
    local comp = Button(hdr, "Completionist: off", 116, 18, function() if ns.Completionist then ns.Completionist:Toggle() end end, "ghost")
    comp:SetPoint("LEFT", hl, "RIGHT", 8, 0)
    comp.label:SetFont(ns.FONT_NARROW, 11, "")
    Tooltip(comp, "Completionist", "On: every quest in your log with a map location, and every world quest that is up in these zones, joins the route. The optimizer weaves them in with the achievement steps.")
    self.compBtn = comp
    planned:SetJustifyH("RIGHT")
    self.plannedLabel = planned

    local list = VirtualList(page, 26, function(parent)
        local r = CreateFrame("Button", nil, parent)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.hl = r:CreateTexture(nil, "BACKGROUND")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(1, 1, 1, 0.05)
        r.hl:Hide()
        r.zebra = r:CreateTexture(nil, "BACKGROUND", nil, -1)
        r.zebra:SetAllPoints()
        r.zebra:SetColorTexture(1, 1, 1, 0.018)
        r.stripe = r:CreateTexture(nil, "ARTWORK")
        r.stripe:SetPoint("TOPLEFT", 0, -4); r.stripe:SetPoint("BOTTOMLEFT", 0, 4)
        r.stripe:SetWidth(2)
        r.num = Font(r, 11, C.faint, nil, ns.FONT_NARROW)
        r.num:SetPoint("LEFT", 4, 0)
        r.num:SetWidth(20)
        r.num:SetJustifyH("RIGHT")
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(16, 16)
        r.icon:SetPoint("LEFT", 30, 0)
        r.eta = Font(r, 11, C.faint, nil, ns.FONT_NARROW)
        r.eta:SetPoint("RIGHT", -2, 0)
        r.eta:SetWidth(34)
        r.eta:SetJustifyH("RIGHT")
        r.dist = Font(r, 11, C.gold, nil, ns.FONT_NARROW)
        r.dist:SetPoint("RIGHT", r.eta, "LEFT", -4, 0)
        r.dist:SetWidth(52)
        r.dist:SetJustifyH("RIGHT")
        r.text = Font(r, 12, C.text)
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 7, 0)
        r.text:SetPoint("RIGHT", r.dist, "LEFT", -6, 0)
        r:SetScript("OnEnter", function(self) self.hl:Show(); if self.node then TaskTooltip(self, self.node.task, self.node) end end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self, btn)
            if not self.node then return end
            if btn == "RightButton" then TaskMenu(self, self.node.task)
            else ns:Pin(self.node.task) end
        end)
        return r
    end, function(r, node, idx)
        local t = node.task
        r.node = node
        r.zebra:SetShown(idx % 2 == 0)
        r.num:SetText(idx + 1)
        KindIcon(r.icon, t.kind, t.icon)
        local s = ns:Sub(t)
        local label = t.name
        if t.pts and #t.pts > 1 then label = label .. " |cff6b7280(" .. s .. "/" .. #t.pts .. ")|r" end
        if node.urgent then label = "|cff5ce680UP|r  " .. label end
        r.text:SetText(label)
        local st = ns.StopByKey[t.stop]
        local kc = ns.KIND[t.kind].color
        if ns.db.opts.scope == "all" and st then r.stripe:SetColorTexture(st.color[1], st.color[2], st.color[3], 0.9)
        else r.stripe:SetColorTexture(kc[1], kc[2], kc[3], 0.75) end
        r.dist:SetText(node.legYd and ns.FormatDist(node.legYd) or "")
        r.eta:SetText(node.cum and ("+" .. ns.FormatTimeShort(node.cum)) or "")
    end)
    list:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -2)
    list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -PAD + 4, 22)
    self.routeList = list
    self.routeEmpty = Font(page, 11, C.faint, nil, ns.FONT_NARROW)
    self.routeEmpty:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -6)
    self.routeEmpty:SetPoint("RIGHT", list, "RIGHT", -6, 0)
    self.routeEmpty:SetWordWrap(true)
    self.routeEmpty:SetText("That's the last step in this scope. Finish it and VAchieve suggests the next zone.")

    local foot = Font(page, 10, C.faint, nil, ns.FONT_NARROW)
    foot:SetPoint("BOTTOMLEFT", PAD, 6)
    foot:SetText("Click a row to go there next  |  Right-click for options  |  /va help")
    self.foot = foot
end

function UI:NextZone()
    local cur = ns:ActiveStop()
    local start = cur and cur.index or 0
    for k = 1, #ns.Stops do
        local s = ns.Stops[(start + k - 1) % #ns.Stops + 1]
        for _, t in ipairs(ns.Tasks) do
            if t.stop == s.key and ns:TaskState(t) == "route" then
                ns.db.opts.scope = s.key
                ns:Dirty("scope")
                ns:Print("Routing " .. s.name .. ".")
                return
            end
        end
    end
    ns:Print("Nothing routable left in any zone. Check the Ongoing tab.")
end

function UI:UpdateCard()
    local card = self.card
    local t, p, s = ns:Current()
    local show = t ~= nil
    for _, k in ipairs({"icon", "now", "kind", "track", "name", "tldr", "detail", "bottom", "stripe", "reason"}) do
        card[k]:SetShown(show)
    end
    card.empty:SetShown(not show)
    card.emptyIcon:SetShown(not show)
    card.emptyBtn:SetShown(false)
    for _, d in ipairs(card.dots) do d:Hide() end
    for _, e in ipairs(card.zedges) do color(e, C.border) end
    card.wasArrived = nil

    -- soft fade whenever the step changes
    local key = t and (t.id .. ":" .. s) or "none"
    if key ~= card.lastKey then
        card.lastKey = key
        if not card.fade then
            card.fade = card:CreateAnimationGroup()
            local a = card.fade:CreateAnimation("Alpha")
            a:SetFromAlpha(0.25); a:SetToAlpha(1); a:SetDuration(0.25); a:SetSmoothing("OUT")
        end
        card.fade:Stop(); card.fade:Play()
        -- just finished the previous step: green flash + slide the next one in
        if ns.justCompleted and GetTime() - ns.justCompleted < 3 then
            ns.justCompleted = nil
            card.flashAnim:Stop(); card.flashAnim:Play()
            card.slideAnim:Stop(); card.slideAnim:Play()
        end
    end

    if not show then
        card:SetHeight(132)
        self:FitCompact()
        card.shade:SetGradient("HORIZONTAL", CreateColor(0.25, 0.78, 0.95, 0.06), CreateColor(0.25, 0.78, 0.95, 0))
        if ns.Router:Busy() and #ns.route == 0 then
            card.emptyIcon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
            card.empty:SetText("|cff40c8f0Planning the fastest route|r\n\n|cff9aa1adChecking what you still need and where you are.|r")
        elseif not ns:PlayerPos() and not ns.routeMeta.count then
            card.emptyIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            card.empty:SetText("Waiting for your position\n\n|cff9aa1adPositions aren't available inside instances. Step outside and the route appears.|r")
        else
            local stop = ns:ActiveStop()
            local waiting = 0
            for _, tk in ipairs(ns.Tasks) do
                if (not stop or tk.stop == stop.key) then
                    local st = ns:TaskState(tk)
                    if st == "waiting" or st == "locked" or st == "snoozed" then waiting = waiting + 1 end
                end
            end
            card.emptyIcon:SetTexture("Interface\\Icons\\Achievement_General")
            card.empty:SetText(string.format("|cff5ce680%s is clear|r\n\n|cff9aa1ad%d event / gated / snoozed step%s wait in the Ongoing tab. The Week tab shows what's live.|r",
                stop and stop.name or "this scope", waiting, waiting == 1 and "" or "s"))
            card.emptyBtn:SetShown(true)
        end
        return
    end

    local k = ns.KIND[t.kind] or ns.KIND.treasure
    local kc = k.color
    card.stripe:SetColorTexture(kc[1], kc[2], kc[3], 1)
    card.shade:SetGradient("HORIZONTAL", CreateColor(kc[1], kc[2], kc[3], 0.10), CreateColor(kc[1], kc[2], kc[3], 0))
    KindIcon(card.icon, t.kind)
    card.kind:SetText(k.label)
    card.kind:SetTextColor(kc[1], kc[2], kc[3])
    if ns.route[1] and ns.route[1].urgent then
        card.now:SetText("|cff5ce680UP NOW|r")
    else
        card.now:SetText("NOW")
    end
    if ns:IsTrackable(t) then
        card.track:SetText("auto-detect")
        card.track:SetTextColor(C.green[1], C.green[2], C.green[3])
    else
        card.track:SetText("manual")
        card.track:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    end

    local multi = #t.pts > 1
    local st = ns.StopByKey[t.stop]
    local nameLine = t.name
    if multi then nameLine = nameLine .. "  |cff6b7280step " .. s .. " of " .. #t.pts .. "|r" end
    if ns.db.opts.scope == "all" and st then nameLine = nameLine .. "  |cff" .. hex(st.color) .. st.short .. "|r" end
    card.name:SetText(nameLine)

    card.tldr:SetText(p[4] or t.tldr)
    local detail
    if multi then
        local nextP = t.pts[s + 1]
        detail = nextP and ("Then: " .. (nextP[4] or "")) or ("Goal: " .. t.tldr)
    else
        detail = t.note
    end
    if not detail then
        local cur, tot, _, aname = ns:AchProgress(t.ach)
        if aname then detail = string.format("%s  %d/%d", aname, cur or 0, tot or 0) end
    end
    card.detail:SetText(detail or "")
    local reason = ns.routeMeta and ns.routeMeta.reason
    card.reason:SetText(reason and ("Why this step: " .. reason) or "")

    -- progress dots for chains
    if multi then
        for i = 1, #t.pts do
            local d = card.dots[i]
            if not d then
                d = card:CreateTexture(nil, "OVERLAY")
                d:SetSize(14, 3)
                card.dots[i] = d
            end
            d:ClearAllPoints()
            d:SetPoint("BOTTOMLEFT", card.bottom, "TOPLEFT", 12 + (i - 1) * 17, 6)
            if i < s then d:SetColorTexture(C.green[1], C.green[2], C.green[3], 0.9)
            elseif i == s then d:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
            else d:SetColorTexture(1, 1, 1, 0.15) end
            d:Show()
        end
    end
    card.back:SetShown(multi and s > 1)
    card.next:SetShown(multi)

    -- size the card to its text so long instructions never collide with the buttons
    local h = 10 + 30 + 9 + card.tldr:GetStringHeight()
    if detail and detail ~= "" then h = h + 5 + card.detail:GetStringHeight() end
    if reason then h = h + 5 + card.reason:GetStringHeight() end
    h = h + (multi and 16 or 8) + 34
    card:SetHeight(max(132, floor(h + 0.5)))
    self:FitCompact()
    self:TickCard()
end

-- live distance + mini arrow (called ~4x per second)
function UI:TickCard()
    local card = self.card
    local t, p = ns:Current()
    if not t then return end
    local ppos = ns:PlayerPos()
    local tpos = ns:PointPos(p)
    local d = ppos and tpos and ns.Dist(ppos, tpos)
    if not d then
        card.mini:Hide()
        card.dist:SetText(ppos and tpos and "|cff9aa1adOther zone / continent|r" or "|cff9aa1adNo position|r")
        return
    end
    local arrived = d <= ns.db.opts.arrive
    if arrived ~= card.wasArrived then
        card.wasArrived = arrived
        -- green frame + highlighted Done while you're standing on the spot
        for _, e in ipairs(card.zedges) do color(e, arrived and C.green or C.border) end
        if arrived then card.done:SetStyleColors({0.20, 0.55, 0.30, 1}, {0.26, 0.66, 0.36, 1})
        else card.done:SetStyleColors({0.16, 0.52, 0.66, 1}, {0.22, 0.64, 0.80, 1}) end
    end
    if arrived then
        card.mini:Hide()
        card.dist:SetText("|cff5ce680You're here|r")
        return
    end
    local facing = ns.PlayerFacing()
    if facing then
        local rel = ns.Bearing(ppos, tpos) - facing
        card.mini:SetRotation(rel)
        card.mini:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
        card.mini:Show()
    else
        card.mini:Hide()
    end
    local spd = ns.PlayerSpeed()
    if spd < 2 then spd = (ns.route[1] and ns.route[1].speed) or ns.db.opts.speed end
    -- gold far away, warming to green as you close in
    local near = max(0, min(1, (d - 30) / 170))
    card.dist:SetTextColor(C.green[1] + (C.gold[1] - C.green[1]) * near,
        C.green[2] + (C.gold[2] - C.green[2]) * near, C.green[3] + (C.gold[3] - C.green[3]) * near)
    card.dist:SetText(ns.FormatDist(d) .. "  |cff9aa1ad" .. ns.FormatTime(d / spd) .. "|r")
end

-------------------------------------------------------------------------------
-- Ongoing tab: events, grinds, gated and snoozed steps
-------------------------------------------------------------------------------
local STATE_TXT = {
    route = "|cff5ce680In route|r",
    waiting = "|cffb0b7c3Waiting|r",
    locked = "|cffff8a5cLocked|r",
    snoozed = "|cffffd24dSnoozed|r",
    nopos = "|cffb0b7c3Checklist|r",
}

function UI:CreateOngoingTab()
    local page = self.pages.ongoing
    local intro = Font(page, 11, C.dim)
    intro:SetPoint("TOPLEFT", PAD, -PAD)
    intro:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
    intro:SetWordWrap(true)
    intro:SetText("Events, grinds and gated steps. Hit |cff5ce680Up!|r when an event is live, or |cff40c8f0Route|r to add a step to the optimized route.")
    self.ongoingIntro = intro

    local list = VirtualList(page, 48, function(parent)
        local r = CreateFrame("Button", nil, parent)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetPoint("TOPLEFT", 0, -2); r.bg:SetPoint("BOTTOMRIGHT", 0, 2)
        r.bg:SetColorTexture(1, 1, 1, 0.03)
        r.header = Font(r, 11, C.accent)
        r.header:SetPoint("BOTTOMLEFT", 4, 6)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(22, 22)
        r.icon:SetPoint("TOPLEFT", 6, -7)
        r.name = Font(r, 12, C.text)
        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1)
        r.name:SetPoint("RIGHT", r, "RIGHT", -110, 0)
        r.tldr = Font(r, 10, C.dim)
        r.tldr:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
        r.tldr:SetPoint("RIGHT", r, "RIGHT", -110, 0)
        r.bar = ProgressBar(r, 3)
        r.bar:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, -9)
        r.bar:SetPoint("RIGHT", r, "RIGHT", -110, 0)
        r.prog = Font(r, 10, C.faint, nil, ns.FONT_NARROW)
        r.prog:SetPoint("LEFT", r.bar, "RIGHT", 4, 0)
        r.state = Font(r, 10, C.dim, nil, ns.FONT_NARROW)
        r.state:SetPoint("TOPRIGHT", -6, -6)
        r.state:SetJustifyH("RIGHT")
        r.b1 = Button(r, "Route", 48, 18, function() if r.task then ns:ToggleInclude(r.task) end end)
        r.b1:SetPoint("BOTTOMRIGHT", -6, 7)
        r.b1.label:SetFont(ns.FONT_NARROW, 11, "")
        r.b2 = Button(r, "Up!", 40, 18, function() if r.task then ns:ActivateFor(r.task, 20) end end)
        r.b2:SetPoint("RIGHT", r.b1, "LEFT", -4, 0)
        r.b2.label:SetFont(ns.FONT_NARROW, 11, "")
        r:SetScript("OnEnter", function(self) if self.task then TaskTooltip(self, self.task) end end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self) if self.task then TaskMenu(self, self.task) end end)
        return r
    end, function(r, item)
        if item.header then
            r.task = nil
            for _, k in ipairs({"bg", "icon", "name", "tldr", "bar", "prog", "state", "b1", "b2"}) do r[k]:Hide() end
            r.header:Show()
            r.header:SetText("|cff" .. hex(item.stop.color) .. item.stop.name:upper() .. "|r")
            return
        end
        local t = item.task
        r.task = t
        r.header:Hide()
        for _, k in ipairs({"bg", "icon", "name", "tldr", "state", "b1"}) do r[k]:Show() end
        KindIcon(r.icon, t.kind, t.icon)
        r.name:SetText(t.name)
        r.tldr:SetText(t.tldr)
        local state = ns:TaskState(t)
        if state == "locked" and t.need then
            r.state:SetText("|cffff8a5cNeed ingredients|r")
        elseif state == "locked" and t.renown then
            r.state:SetText("|cffff8a5cNeed renown|r")
        elseif state == "locked" and not ns:AfterOK(t) then
            r.state:SetText("|cffff8a5c" .. (t.afterName and ("After " .. t.afterName) or "Quest first") .. "|r")
        elseif state == "locked" and not ns:FriendOK(t) then
            r.state:SetText("|cffff8a5cNeed " .. (t.friend[3] or ("rank " .. t.friend[2])) .. "|r")
        else
            r.state:SetText(STATE_TXT[state] or state)
        end
        local cur, tot = ns:AchProgress(t.ach)
        if tot and tot > 0 then
            r.bar:Show(); r.prog:Show()
            r.bar:SetProgress(cur / tot, ns.KIND[t.kind].color)
            r.prog:SetText(cur .. "/" .. tot)
        else
            r.bar:Hide(); r.prog:Hide()
        end
        local included = ns.cdb.include[t.id]
        if state == "snoozed" then
            r.b1:SetLabel("Unsnooze")
            r.b1:SetScript("OnClick", function() ns.cdb.skip[t.id] = nil; ns:InvalidateState(); ns:Dirty("unsnooze") end)
            r.b1:SetWidth(62)
        else
            r.b1:SetWidth(48)
            r.b1:SetLabel(included and "Unroute" or "Route")
            r.b1:SetScript("OnClick", function() ns:ToggleInclude(t) end)
            r.b1:SetShown(t.pts ~= nil)
        end
        r.b2:SetShown((t.kind == "event" or t.vig ~= nil) and t.pts ~= nil and state ~= "snoozed")
    end)
    list:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -8)
    list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -PAD + 4, PAD)
    self.ongoingList = list
    self.ongoingEmpty = Font(page, 12, C.dim)
    self.ongoingEmpty:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -10)
    self.ongoingEmpty:SetPoint("RIGHT", list, "RIGHT", -6, 0)
    self.ongoingEmpty:SetWordWrap(true)
    self.ongoingEmpty:SetText("|cff5ce680Nothing waiting here.|r\n\n|cff9aa1adEvents, grinds and gated steps for this zone show up here when they apply.|r")
end

function UI:OngoingData()
    local data = {}
    local scope = ns.db.opts.scope
    local onlyStop = scope ~= "all" and ns:ActiveStop() or nil
    for _, s in ipairs(ns.Stops) do
        if not onlyStop or onlyStop == s or s.always then
            local items = {}
            for _, t in ipairs(ns.Tasks) do
                if t.stop == s.key then
                    local state = ns:TaskState(t)
                    if state ~= "done" and (t.route == false or t.poi or state == "locked" or state == "snoozed"
                        or ns.cdb.include[t.id] or not t.pts) then
                        if t.kind ~= "moth" or state == "snoozed" then
                            items[#items + 1] = {task = t}
                        end
                    end
                end
            end
            -- collapse locked moths into a single line
            local lockedMoths = 0
            for _, t in ipairs(ns.Tasks) do
                if t.stop == s.key and t.kind == "moth" and ns:TaskState(t) == "locked" then lockedMoths = lockedMoths + 1 end
            end
            -- every other unfinished achievement in this zone's category
            local extra = ns:ZoneAchievements(s)
            if #items > 0 or lockedMoths > 0 or #extra > 0 then
                data[#data + 1] = {header = true, stop = s}
                for _, it in ipairs(items) do data[#data + 1] = it end
                if lockedMoths > 0 then
                    data[#data + 1] = {task = {id = "_moths", stop = s.key, kind = "moth", name = lockedMoths .. " moths need more Hara'ti renown",
                        tldr = "Sets unlock at renown 1 / 4 / 9. They join the route automatically.", ach = "Dust 'Em Off"}}
                end
                for _, t in ipairs(extra) do data[#data + 1] = {task = t} end
            end
        end
    end
    return data
end

-------------------------------------------------------------------------------
-- Checklist tab: every missing achievement by category (live scan)
-------------------------------------------------------------------------------
local SKIP_CATS = {[81] = true, [15234] = true} -- Feats of Strength, Legacy

function UI:CreateChecklistTab()
    local page = self.pages.checklist
    local search = CreateFrame("EditBox", nil, page)
    search:SetHeight(24)
    search:SetPoint("TOPLEFT", PAD, -PAD)
    search:SetPoint("TOPRIGHT", -PAD, -PAD)
    search:SetAutoFocus(false)
    search:SetFont(ns.FONT, 12, "")
    search:SetTextColor(1, 1, 1)
    search:SetTextInsets(8, 8, 0, 0)
    Skin(search, C.panel2, C.border)
    local ph = Font(search, 12, C.faint)
    ph:SetPoint("LEFT", 8, 0)
    ph:SetText("Search missing achievements...")
    search:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    search:SetScript("OnTextChanged", function(s)
        ph:SetShown(s:GetText() == "")
        UI.checkFilter = s:GetText():lower()
        UI:FillChecklist()
    end)
    self.search = search

    local status = Font(page, 10, C.faint, nil, ns.FONT_NARROW)
    status:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 2, -5)
    self.checkStatus = status

    local list = VirtualList(page, 22, function(parent)
        local r = CreateFrame("Button", nil, parent)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.hl = r:CreateTexture(nil, "BACKGROUND")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(1, 1, 1, 0.05)
        r.hl:Hide()
        r.text = Font(r, 12, C.text)
        r.text:SetPoint("LEFT", 6, 0)
        r.text:SetPoint("RIGHT", -60, 0)
        r.count = Font(r, 11, C.gold, nil, ns.FONT_NARROW)
        r.count:SetPoint("RIGHT", -6, 0)
        r.count:SetJustifyH("RIGHT")
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.item and self.item.id then
                local link = GetAchievementLink(self.item.id)
                if link then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetHyperlink(link)
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine("Click: open   Shift-click: track", 0.45, 0.48, 0.55)
                    GameTooltip:Show()
                end
            end
        end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            local it = self.item
            if not it then return end
            if it.cat then
                UI.checkOpen[it.cat] = not UI.checkOpen[it.cat]
                UI:FillChecklist(true)
            elseif it.id then
                if IsShiftKeyDown() then
                    if C_ContentTracking and C_ContentTracking.StartTracking and Enum.ContentTrackingType then
                        pcall(C_ContentTracking.StartTracking, Enum.ContentTrackingType.Achievement, it.id)
                    elseif AddTrackedAchievement then
                        AddTrackedAchievement(it.id)
                    end
                elseif OpenAchievementFrameToAchievement then
                    OpenAchievementFrameToAchievement(it.id)
                end
            end
        end)
        return r
    end, function(r, it)
        r.item = it
        if it.cat then
            local open = UI.checkOpen[it.cat] or (UI.checkFilter and UI.checkFilter ~= "")
            r.text:SetFont(ns.FONT, 12, "")
            r.text:SetText((open and "|cff40c8f0- |r" or "|cff40c8f0+ |r") .. it.name)
            r.text:SetTextColor(1, 1, 1)
            r.count:SetText(it.missing)
        else
            r.text:SetFont(ns.FONT_NARROW, 12, "")
            r.text:SetText("     " .. it.name .. (it.sub and ("  |cff5f6672" .. it.sub .. "|r") or ""))
            r.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
            r.count:SetText(it.points and it.points > 0 and ("|cff9aa1ad" .. it.points .. "|r") or "")
        end
    end)
    list:SetPoint("TOPLEFT", status, "BOTTOMLEFT", -2, -6)
    list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -PAD + 4, PAD)
    self.checkList = list
    self.checkOpen = {}
end

function UI:BuildChecklist()
    if self.checkData or self.checkBuilding then return end
    self.checkBuilding = true
    self.checkStatus:SetText("Scanning your achievements...")
    local cats = GetCategoryList() or {}
    local tops, topOrder = {}, {}
    local function topOf(cat)
        local guard, c = 0, cat
        while guard < 6 do
            local _, parent = GetCategoryInfo(c)
            if not parent or parent == -1 then return c end
            c = parent
            guard = guard + 1
        end
        return c
    end
    local co = coroutine.create(function()
        local n = 0
        for _, cat in ipairs(cats) do
            local top = topOf(cat)
            if not SKIP_CATS[top] and not SKIP_CATS[cat] then
                local tname = GetCategoryInfo(top)
                local cname = GetCategoryInfo(cat)
                local bucket = tops[top]
                if not bucket then
                    bucket = {cat = top, name = tname or "?", missing = 0, items = {}}
                    tops[top] = bucket
                    topOrder[#topOrder + 1] = bucket
                end
                local num = GetCategoryNumAchievements(cat, true) or 0
                for i = 1, num do
                    local id, name, points, completed, _, _, _, _, flags, _, _, isGuild = GetAchievementInfo(cat, i)
                    if id and not completed and not isGuild then
                        bucket.missing = bucket.missing + 1
                        bucket.items[#bucket.items + 1] = {id = id, name = name, points = points,
                            sub = (cat ~= top) and cname or nil, lname = name:lower()}
                    end
                end
                n = n + 1
                if n % 12 == 0 then coroutine.yield() end
            end
        end
        table.sort(topOrder, function(a, b) return a.missing > b.missing end)
        for _, b in ipairs(topOrder) do
            table.sort(b.items, function(x, y) return x.name < y.name end)
        end
    end)
    local ticker
    ticker = C_Timer.NewTicker(0.02, function()
        local ok, err = coroutine.resume(co)
        if not ok then ticker:Cancel(); UI.checkBuilding = nil; geterrorhandler()(err); return end
        if coroutine.status(co) == "dead" then
            ticker:Cancel()
            UI.checkData = topOrder
            UI.checkBuilding = nil
            UI:FillChecklist()
        end
    end)
end

function UI:FillChecklist(keep)
    if not self.checkData then return end
    local filter = self.checkFilter
    local rows, total = {}, 0
    for _, b in ipairs(self.checkData) do
        total = total + b.missing
        if filter and filter ~= "" then
            local hits = {}
            for _, it in ipairs(b.items) do
                if it.lname:find(filter, 1, true) then hits[#hits + 1] = it end
            end
            if #hits > 0 then
                rows[#rows + 1] = {cat = b.cat, name = b.name, missing = #hits}
                for _, it in ipairs(hits) do rows[#rows + 1] = it end
            end
        else
            rows[#rows + 1] = b
            if self.checkOpen[b.cat] then
                for _, it in ipairs(b.items) do rows[#rows + 1] = it end
            end
        end
    end
    self.checkStatus:SetText(string.format("%d missing (Feats of Strength and Legacy excluded). Click a category to expand.", total))
    self.checkList:SetData(rows, keep)
end

-------------------------------------------------------------------------------
-- Options tab
-------------------------------------------------------------------------------
function UI:CreateOptionsTab()
    local outer = self.pages.options
    -- scrollable: the options are taller than the default window
    local scroll = CreateFrame("ScrollFrame", nil, outer)
    scroll:SetPoint("TOPLEFT"); scroll:SetPoint("BOTTOMRIGHT", -4, 0)
    local page = CreateFrame("Frame", nil, scroll)
    page:SetSize(W - 6, 600)
    scroll:SetScrollChild(page)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(s, delta)
        local maxV = max(0, page:GetHeight() - s:GetHeight())
        s:SetVerticalScroll(max(0, min(maxV, s:GetVerticalScroll() - delta * 40)))
    end)
    local o = ns.db.opts
    local y = -PAD
    local controls = {}
    local function place(w, h)
        w:SetPoint("TOPLEFT", PAD, y)
        y = y - (h or w:GetHeight()) - 6
        controls[#controls + 1] = w
    end
    local function section(text)
        local fs = Font(page, 10, C.accent)
        fs:SetPoint("TOPLEFT", PAD, y - 4)
        fs:SetText(text)
        y = y - 22
    end
    local function replan() ns:Dirty("opts") end

    section("NAVIGATION")
    place(Checkbox(page, "Show waypoint arrow", function() return ns.db.arrow.shown end,
        function(v) ns.db.arrow.shown = v; ns.Arrow:Refresh() end))
    place(Checkbox(page, "Hide the arrow with the window", function() return ns.db.arrow.withWindow ~= false end,
        function(v) ns.db.arrow.withWindow = v; ns.Arrow:Refresh() end, "Off: the arrow stays up while the VAchieve window is closed."))
    place(Checkbox(page, "Set Blizzard map pin on the current step", function() return o.pin end,
        function(v) o.pin = v; ns:UpdateWaypoint(true) end, "Adds the in-game waypoint and supertracks it (distance on screen)."))
    place(Checkbox(page, "Also send waypoints to TomTom", function() return o.tomtom end,
        function(v) o.tomtom = v; ns:UpdateWaypoint(true) end, TomTom and "TomTom detected." or "TomTom is not loaded."))
    place(Checkbox(page, "Loot / talk at a point completes that sub-step", function() return o.autoInteract end,
        function(v) o.autoInteract = v end, "For multi-step chains and steps the game can't detect."))
    place(Checkbox(page, "Sounds", function() return o.sound end, function(v) o.sound = v end))
    place(Checkbox(page, "Battle pet alerts", function() return o.petAlerts ~= false end,
        function(v) o.petAlerts = v end, "On-screen message + sound when a wild battle pet you still need is nearby (seen by nameplate, mouseover or target)."))
    place(Checkbox(page, "...also for pets you haven't collected", function() return o.petUncollected ~= false end,
        function(v) o.petUncollected = v end, "Off: only alert for pets an unfinished achievement needs."))
    place(Checkbox(page, "...and mark them with a star", function() return o.petMark ~= false end,
        function(v) o.petMark = v end))
    place(Checkbox(page, "Tooltip hints", function() return o.tooltipHints ~= false end,
        function(v) o.tooltipHints = v end, "Adds \"Needed for ...\" to NPC, object, item and player tooltips (Share a Drink races too)."))
    place(Checkbox(page, "World map badges", function() return o.mapBadges ~= false end,
        function(v) o.mapBadges = v; if ns.Helpers then ns.Helpers:UpdateMapBadges() end end, "Marks world quests that count for an achievement."))
    place(Checkbox(page, "Context cards", function() return o.contextCards ~= false end,
        function(v) o.contextCards = v; if ns.Helpers then ns.Helpers:Evaluate() end end, "Ofi guide, vendor highlights, Ritual obelisk, delves, Abundance, Abyss Anglers, Vaults and Arcantina cards."))
    place(Checkbox(page, "Minimap button", function() return not ns.db.minimap.hide end,
        function(v) if ns.Extras then ns.Extras:ToggleMinimap(v) end end))
    place(Checkbox(page, "Event alarms (on-screen warning + sound)", function() return o.alarms end,
        function(v) o.alarms = v end, "Warn when a world quest, rare, Curse Surge, Abundance cave or other timed step you need goes live."))
    place(Checkbox(page, "Learn better waypoints automatically", function() return o.autoLearn end,
        function(v) o.autoLearn = v end, "When you finish a step away from its waypoint, save where you actually were. Off = ask each time."))
    place(Checkbox(page, "Hunt Table helper (Prey targets you still need)", function() return o.preyHelper end,
        function(v) o.preyHelper = v end, "When Astalor's Hunt Table is open, list the targets that still advance a Prey achievement and mark their pins."))

    section("ROUTE OPTIMIZER")
    place(Checkbox(page, "Stable target (don't switch for tiny gains)", function() return o.hysteresis end,
        function(v) o.hysteresis = v; replan() end, "Keeps the current target unless a re-plan saves at least 15s or 4%."))
    place(Checkbox(page, "Completionist: route my quests and world quests too", function() return o.completionist end,
        function(v) if ns.Completionist then ns.Completionist:Set(v) end end, "Quests in your log (objectives, then the turn-in) and world quests that are up join the route alongside the achievement steps."))
    place(Checkbox(page, "Lock order (only drop finished steps)", function() return o.lock end,
        function(v) o.lock = v; replan() end, "Turns off re-ordering. New steps are still slotted in cheaply."))
    place(Slider(page, "Planning travel speed", 10, 60, 1, function() return o.speed end,
        function(v) o.speed = v; replan() end, function(v) return v .. " yd/s" end))
    place(Slider(page, "Arrival radius", 4, 30, 1, function() return o.arrive end,
        function(v) o.arrive = v end, function(v) return v .. " yd" end))
    place(Slider(page, "Skip hides a step for", 5, 120, 5, function() return o.snooze end,
        function(v) o.snooze = v end, function(v) return v .. " min" end))

    section("LOOK")
    place(Slider(page, "Window scale", 0.7, 1.4, 0.05, function() return ns.db.ui.scale end,
        function(v) ns.db.ui.scale = v; UI.frame:SetScale(v) end, function(v) return string.format("%.2f", v) end))
    place(Slider(page, "Arrow scale", 0.6, 2, 0.05, function() return ns.db.arrow.scale end,
        function(v) ns.db.arrow.scale = v; ns.Arrow:Refresh() end, function(v) return string.format("%.2f", v) end))

    local b1 = Button(page, "Unsnooze all", 110, 22, function()
        wipe(ns.cdb.skip); ns:InvalidateState(); ns:Dirty("unskip")
    end)
    b1:SetPoint("TOPLEFT", PAD, y - 6)
    local b3 = Button(page, "Forget learned waypoints", 160, 22, function()
        if ns.Extras then ns.Extras:ForgetLearned() end
    end)
    b3:SetPoint("TOPLEFT", PAD, y - 34)
    local b2 = Button(page, "Reset manual marks", 140, 22, function()
        StaticPopup_Show("VACHIEVE_RESET")
    end, "danger")
    b2:SetPoint("LEFT", b1, "RIGHT", 8, 0)
    page:SetHeight(-y + 6 + 22 + 28 + PAD * 2)

    StaticPopupDialogs["VACHIEVE_RESET"] = {
        text = "Clear VAchieve's manual marks, skips and sub-step progress for this character?\n\n(Progress the game tracks is unaffected.)",
        button1 = YES, button2 = NO, timeout = 0, whileDead = true, hideOnEscape = true,
        OnAccept = function()
            wipe(ns.cdb.done); wipe(ns.cdb.skip); wipe(ns.cdb.sub); wipe(ns.cdb.include); wipe(ns.cdb.active)
            ns:InvalidateState(); ns:Dirty("reset")
        end,
    }

    outer:SetScript("OnShow", function() for _, c in ipairs(controls) do if c.Sync then c:Sync() end end end)
end

-------------------------------------------------------------------------------
-- Refresh
-------------------------------------------------------------------------------
function UI:Refresh()
    if not self.frame or not ns.db then return end
    -- coalesce bursts of refreshes into one per frame
    if self.pending then return end
    self.pending = true
    C_Timer.After(0, function()
        self.pending = nil
        self:DoRefresh()
    end)
end

function UI:DoRefresh()
    local f = self.frame
    if not f:IsShown() then return end

    -- header
    self.scopeBtn.label:SetText(ns:ScopeLabel())
    self.scopeBtn:SetWidth(self.scopeBtn.label:GetStringWidth() + 30)
    if self.compBtn then
        local on = ns.Completionist and ns.Completionist:On()
        self.compBtn:SetLabel(on and "|cff5ce680Completionist: on|r" or "Completionist: off")
    end
    local ac = ns.db.arrow.shown and C.accent or C.faint
    self.arrowBtn.tex:SetVertexColor(ac[1], ac[2], ac[3])

    -- strip: zone progress + plan stats
    local tasks, stop = ns:TasksInScope()
    local total, done = 0, 0
    for _, t in ipairs(tasks) do
        if (t.route ~= false or ns.cdb.include[t.id]) and not t.extra then
            total = total + 1
            if ns:IsDone(t) then done = done + 1 end
        end
    end
    local sc = stop and stop.color or C.accent
    local soloName = ns.cdb.solo and select(2, GetAchievementInfo(ns.cdb.solo))
    if soloName then
        self.stripStop:SetText("|cffffd24dOnly: " .. soloName .. "|r")
    else
        self.stripStop:SetText(stop and ("|cff" .. hex(sc) .. stop.name .. "|r") or "|cff40c8f0All zones|r")
    end
    self.stripBar:SetProgress(total > 0 and done / total or 0, {sc[1], sc[2], sc[3], 1})
    color(self.topAccent, {sc[1], sc[2], sc[3], 0.9})
    local subText = string.format("%d/%d steps", done, total)
    -- the scope's most advanced unfinished counter (e.g. Cursebreaker 112/150)
    local best, bestFrac
    local seenAch = {}
    for _, t in ipairs(tasks) do
        if t.ach and not seenAch[t.ach] and (t.kind == "grind" or t.kind == "event") then
            seenAch[t.ach] = true
            local cur, tot, comp, aname = ns:AchProgress(t.ach)
            if aname and not comp and tot and tot > 1 and cur and cur > 0 then
                local frac = cur / tot
                if not bestFrac or frac > bestFrac then best, bestFrac = string.format("%s %d/%d", aname, cur, tot), frac end
            end
        end
    end
    if best then subText = subText .. "  |cff6b7280|||r  " .. best end
    self.stripSub:SetText(subText)
    local m = ns.routeMeta
    if m and m.count and m.count > 0 then
        self.stripStat:SetText(string.format("|cffffffff%d|r to go  |  ~|cffffffff%s|r", m.count, ns.FormatTime(m.total)))
        if m.guideTotal and m.guideTotal > m.total * 1.02 then
            self.stripSub2:SetText(string.format("|cff5ce680%d%% faster|r than guide order", floor((1 - m.total / m.guideTotal) * 100 + 0.5)))
        else
            self.stripSub2:SetText(m.hasPos and "optimal from here" or "no position: guide order")
        end
    else
        self.stripStat:SetText("")
        self.stripSub2:SetText("")
    end

    -- tab badges
    local ongoingData = self:OngoingData()
    local oc = 0
    for _, it in ipairs(ongoingData) do if it.task then oc = oc + 1 end end
    self.tabs.ongoing.count:SetText(oc > 0 and oc or "")
    self.tabs.route.count:SetText(m and m.count and m.count > 0 and m.count or "")

    -- route tab
    self:UpdateCard()
    local rest = {}
    for i = 2, #ns.route do rest[#rest + 1] = ns.route[i] end
    self.routeList:SetData(rest, true)
    self.routeEmpty:SetShown(#rest == 0 and ns:Current() ~= nil)
    self.nextLabel:SetText(#rest > 0 and ("UP NEXT  |cff5f6672" .. #rest .. "|r") or "UP NEXT")

    if self.tab == "ongoing" then
        self.ongoingList:SetData(ongoingData, true)
        self.ongoingEmpty:SetShown(#ongoingData == 0)
    end
    if ns.Extras and ns.Extras.Refresh then ns.Extras:Refresh(self.tab) end
end

function UI:Tick()
    if not self.frame or not self.frame:IsShown() then return end
    if ns:Current() then self:TickCard() end
    local m = ns.routeMeta
    if m and m.at then
        local ago = floor(GetTime() - m.at)
        self.plannedLabel:SetText(string.format("re-planned %s ago", ago < 60 and (ago .. "s") or (floor(ago / 60) .. "m")))
    end
end

-- shared widgets for the extra tabs (Extras.lua)
UI.W = {Font = Font, Skin = Skin, Button = Button, ProgressBar = ProgressBar, VirtualList = VirtualList,
    Checkbox = Checkbox, KindIcon = KindIcon, hex = hex, TaskTooltip = TaskTooltip, TaskMenu = TaskMenu}
