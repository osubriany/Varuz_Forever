-------------------------------------------------------------------------------
-- VAchieve Arrow: a TomTom-style directional arrow pointing at the current
-- step, with the TLDR, distance and ETA underneath.
-------------------------------------------------------------------------------
local _, varuz = ...
local CreateFrame, C_Timer = varuz.PerfScope("VAchieve Arrow") -- timed under /varuz perf deep
varuz.VA = varuz.VA or {} -- VAchieve keeps its own table inside Varuz Forever
local ns = varuz.VA

local Arrow = {}
ns.Arrow = Arrow

local abs, pi, floor, max, min = math.abs, math.pi, math.floor, math.max, math.min

local function lerp(a, b, t) return a + (b - a) * t end
-- green straight ahead -> yellow sideways -> red behind
local function angleColor(rel)
    local x = abs(rel) / pi
    if x < 0.5 then
        local t = x / 0.5
        return lerp(0.30, 1.0, t), lerp(1.0, 0.85, t), lerp(0.45, 0.25, t)
    end
    local t = (x - 0.5) / 0.5
    return 1.0, lerp(0.85, 0.32, t), lerp(0.25, 0.28, t)
end

function Arrow:Create()
    if self.frame then return end
    local C = ns.C
    local f = CreateFrame("Button", "VAchieveArrowFrame", UIParent)
    self.frame = f
    f:SetSize(96, 96)
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:SetScale(ns.db.arrow.scale or 1)
    local pt = ns.db.arrow.point
    if pt then f:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])
    else f:SetPoint("CENTER", UIParent, "CENTER", 0, 220) end

    f:SetScript("OnDragStart", function(s) s:StartMoving() end)
    f:SetScript("OnDragStop", function(s)
        s:StopMovingOrSizing()
        local p, _, rp, x, y = s:GetPoint()
        ns.db.arrow.point = {p, rp, x, y}
    end)
    f:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then Arrow:Menu() else ns.UI:Toggle() end
    end)
    f:SetScript("OnEnter", function(s)
        local t, p, sidx = ns:Current()
        if not t then return end
        GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(t.name, 1, 1, 1)
        GameTooltip:AddLine(p[4] or t.tldr, C.gold[1], C.gold[2], C.gold[3], true)
        if t.note then GameTooltip:AddLine(t.note, C.dim[1], C.dim[2], C.dim[3], true) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Left-click: open VAchieve   Right-click: actions   Drag: move", 0.5, 0.5, 0.55)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)


    local arrow = f:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture(ns.MEDIA .. "arrow.tga")
    arrow:SetSize(58, 58)
    arrow:SetPoint("CENTER", 0, 6)
    self.arrow = arrow

    local here = f:CreateTexture(nil, "ARTWORK")
    here:SetTexture(ns.MEDIA .. "here.tga")
    here:SetSize(34, 34)
    here:SetPoint("CENTER", 0, 6)
    here:SetVertexColor(C.green[1], C.green[2], C.green[3])
    here:Hide()
    self.here = here
    local ag = here:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local sc = ag:CreateAnimation("Scale")
    sc:SetScaleFrom(0.8, 0.8); sc:SetScaleTo(1.15, 1.15); sc:SetDuration(0.6)
    sc:SetSmoothing("IN_OUT")
    self.hereAnim = ag

    local title = f:CreateFontString(nil, "OVERLAY")
    title:SetFont(ns.FONT, 13, "OUTLINE")
    title:SetPoint("TOP", f, "BOTTOM", 0, 14)
    title:SetWidth(280)
    title:SetWordWrap(true)
    title:SetMaxLines(2)
    title:SetJustifyH("CENTER")
    title:SetTextColor(1, 1, 1)
    self.title = title

    local dist = f:CreateFontString(nil, "OVERLAY")
    dist:SetFont(ns.FONT, 12, "OUTLINE")
    dist:SetPoint("TOP", title, "BOTTOM", 0, -3)
    dist:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    self.dist = dist

    local sub = f:CreateFontString(nil, "OVERLAY")
    sub:SetFont(ns.FONT_NARROW, 11, "OUTLINE")
    sub:SetPoint("TOP", dist, "BOTTOM", 0, -2)
    sub:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    self.sub = sub

    local acc = 0
    f:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 0.033 then return end
        acc = 0
        Arrow:Update()
    end)
    if varuz.PerfWrap then f:SetScript("OnUpdate", varuz.PerfWrap("VAchieve arrow", f:GetScript("OnUpdate"))) end
    self:Refresh()
end

function Arrow:Toggle()
    ns.db.arrow.shown = not ns.db.arrow.shown
    self:Refresh()
end

function Arrow:Refresh()
    if not self.frame then return end
    local t = ns:Current()
    -- by default the arrow follows the main window: hidden with it, back with it
    local windowOK = (ns.db.arrow.withWindow == false)
        or (ns.UI and ns.UI.frame and ns.UI.frame:IsShown())
    -- Varuz's waypoint marker can stand in for it (Waypoints > Hide VAchieve's arrow)
    local F = varuz.F
    local replaced = F and F("waypoint") and F("waypointHideVAArrow")
    if ns.db.arrow.shown and t and windowOK and not replaced then self.frame:Show() else self.frame:Hide() end
    self.frame:SetScale(ns.db.arrow.scale or 1)
end

local speedSmooth = 0
function Arrow:Update()
    local t, p, s = ns:Current()
    if not t then self.frame:Hide(); return end
    local C = ns.C
    local step = p
    p = ns:NavPoint(p) -- (the portal first, when the step is in another world)
    local ppos = ns:PlayerPos()
    local tpos = ns:PointPos(p)
    local d = ppos and tpos and ns.Dist(ppos, tpos)

    local text = p[4] or t.tldr
    if p.hop then text = "|cff40c8f0On the way:|r " .. text end
    self.title:SetText(text)

    local kind = ns.KIND[t.kind]
    local subTxt = (kind and kind.label or "") .. "  " .. t.name
    if #t.pts > 1 then subTxt = subTxt .. "  (" .. s .. "/" .. #t.pts .. ")" end
    local left = #ns.route - 1
    if left > 0 then subTxt = subTxt .. "  |cff6b7280+" .. left .. " more|r" end
    self.sub:SetText(subTxt)

    if not d then
        self.arrow:Hide(); self.here:Hide(); self.hereAnim:Stop()
        if ppos and tpos then
            local where = ns.WhereText(step[1])
            self.dist:SetText(where and ("Go to " .. where .. " (no arrow from here)") or "Different zone or continent")
        else
            self.dist:SetText("Position unavailable here")
        end
        return
    end

    local cur = ns.PlayerSpeed()
    speedSmooth = speedSmooth * 0.85 + cur * 0.15
    local spd = speedSmooth > 2 and speedSmooth or ns.db.opts.speed
    local eta = d / spd

    if d <= ns.db.opts.arrive then
        self.arrow:Hide()
        self.here:Show()
        if not self.hereAnim:IsPlaying() then self.hereAnim:Play() end
        local hint
        if #t.pts > 1 and s < #t.pts then hint = "You're here. Do it, then move on - next step loads automatically."
        elseif ns:IsTrackable(t) then hint = "You're here. Completes automatically."
        else hint = "You're here. Right-click the arrow > Done when finished." end
        self.dist:SetText("|cff5ce680Arrived|r")
        self.sub:SetText(hint)
        return
    end
    self.here:Hide(); self.hereAnim:Stop()

    local facing = ns.PlayerFacing()
    if facing then
        local rel = ns.Bearing(ppos, tpos) - facing
        rel = (rel + pi) % (2 * pi) - pi
        self.arrow:SetRotation(rel)
        self.arrow:SetVertexColor(angleColor(rel))
        self.arrow:Show()
    else
        self.arrow:Hide()
    end
    self.dist:SetText(ns.FormatDist(d) .. "   |cffb0b7c3" .. ns.FormatTime(eta) .. "|r")
end

function Arrow:Menu()
    local t = ns:Current()
    if not MenuUtil or not MenuUtil.CreateContextMenu then
        if t then ns:MarkDone(t) end
        return
    end
    MenuUtil.CreateContextMenu(self.frame, function(_, root)
        root:CreateTitle(t and t.name or "VAchieve")
        if t then
            root:CreateButton("|cff5ce680Done|r", function() ns:MarkDone(t) end)
            if #t.pts > 1 then
                root:CreateButton("Next sub-step", function() ns:Advance(t, 1, true) end)
                root:CreateButton("Previous sub-step", function() ns:Advance(t, -1) end)
            end
            root:CreateButton("Skip for " .. ns.db.opts.snooze .. " min", function() ns:Skip(t) end)
        end
        root:CreateButton("Re-optimize now", function() ns:InvalidateState(); ns:RequestSolve() end)
        root:CreateButton("Hide arrow", function() Arrow:Toggle() end)
    end)
end
