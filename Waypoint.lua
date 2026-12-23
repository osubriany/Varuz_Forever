-- Waypoints in the world, in place of the game's small tracking marker.
--
-- The game already places a frame on screen where whatever you track is (a
-- quest, a map pin, your corpse, a rare, VAchieve's step): C_Navigation's
-- frame. This draws on that frame, in three looks:
--   far      a beam of light, a diamond with the target's icon, the distance
--            and when you'll get there at your current pace
--   near     a label: the target's name, what to do there ("Ready for
--            turn-in", the objective, VAchieve's step, X/Y for a map pin),
--            and chevrons pointing down at the spot
--   off screen   an arrow around the middle of the screen that points to it
-- Inside the quest's own area and right at the spot, it gets out of the way.
--
-- Also: /way (TomTom's format, when TomTom isn't loaded), right-click the
-- marker to stop tracking, a sound when you get close, a map pin you reach
-- clears itself, and a pin you place or click in chat is tracked.
-- Options: /varuz > Travel > Waypoints. Off: the game's own marker is back.

local _, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("Waypoint") -- timed under /varuz perf deep
local isSecret, safe = ns.isSecret, ns.safe
local P = ns.P or "Varuz: "
local W = {}
ns.Waypoint = W

local function on() return ns.F and ns.F("waypoint") end
local function opt(key) return ns.F and ns.F(key) end
local function db()
	VaruzForeverDB = VaruzForeverDB or {}
	local d = VaruzForeverDB
	d.wp = d.wp or {}
	return d.wp
end
local function num(v) return type(v) == "number" and not isSecret(v) and v or nil end
local function str(v) return type(v) == "string" and not isSecret(v) and v ~= "" and v or nil end

local WHITE = "Interface\\Buttons\\WHITE8X8"
local FONT = STANDARD_TEXT_FONT

-- colors by target
local COLOR = {
	quest = { 0.88, 0.88, 0.9 },        -- quest, not done
	turnin = { 1, 0.82, 0.2 },          -- quest, ready to hand in
	important = { 0.85, 0.45, 1 },      -- important / campaign
	recurring = { 0.35, 0.75, 1 },      -- daily, weekly, world quest
	vachieve = { 0.36, 0.86, 0.95 },    -- a VAchieve route step
	pin = { 1, 0.82, 0.2 },             -- a map pin
	corpse = { 0.85, 0.85, 0.85 },
	rare = { 1, 0.5, 0.3 },
	other = { 1, 0.82, 0.2 },
}

local function atlasOK(a) return type(a) == "string" and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(a) ~= nil end
local function setIcon(tex, atlas, file)
	if atlasOK(atlas) then tex:SetAtlas(atlas) else tex:SetTexture(file or "Interface\\Icons\\INV_Misc_QuestionMark") end
end

---------------------------------------------------------------------------
-- What is being tracked: kind, title, line, icon, color
---------------------------------------------------------------------------
local info = {}

-- the VAchieve step behind the map pin, when VAchieve placed it
local function vachieveStep(map, x, y)
	local VA = ns.VA
	if not (VA and VA.pinOwned and VA.Current) then return nil end
	local ok, t, p = pcall(VA.Current, VA)
	if not ok or not (t and p) then return nil end
	if p[1] ~= map or math.abs(p[2] - x) > 0.2 or math.abs(p[3] - y) > 0.2 then return nil end
	return t, p
end

local wayNames = {} -- names given with /way, by "map:x:y"
local function wayKey(map, x, y) return map .. ":" .. math.floor(x * 10 + 0.5) .. ":" .. math.floor(y * 10 + 0.5) end

local function questInfo(id)
	info.kind, info.questID = "quest", id
	info.title = str(C_QuestLog.GetTitleForQuestID(id)) or ("Quest " .. id)
	local done = C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(id)
	if done == nil then done = C_QuestLog.IsComplete(id) end
	info.done = done and true or false
	local class = C_QuestInfoSystem and C_QuestInfoSystem.GetQuestClassification and C_QuestInfoSystem.GetQuestClassification(id)
	local QC = Enum.QuestClassification or {}
	local wq = C_QuestLog.IsWorldQuest and C_QuestLog.IsWorldQuest(id)
	local important = class == QC.Important or class == QC.Campaign or class == QC.Legendary
	local recurring = wq or class == QC.Recurring or class == QC.Calling or class == QC.Meta
		or (C_QuestLog.IsRepeatableQuest and C_QuestLog.IsRepeatableQuest(id))
	if info.done then
		info.line = "Ready for turn-in"
		info.color = important and COLOR.important or (recurring and COLOR.recurring or COLOR.turnin)
	else
		info.line = nil
		local objs = C_QuestLog.GetQuestObjectives(id)
		for _, o in ipairs(type(objs) == "table" and objs or {}) do
			if not o.finished and str(o.text) then info.line = o.text break end
		end
		info.color = important and COLOR.important or (recurring and COLOR.recurring or COLOR.quest)
	end
	-- the game's own quest marks
	local atlas
	if important then atlas = info.done and "quest-important-turnin" or "quest-important-available"
	elseif wq then atlas = "worldquest-icon"
	elseif recurring then atlas = info.done and "quest-recurring-turnin" or "quest-recurring-available"
	else atlas = info.done and "QuestTurnin" or "QuestNormal" end
	info.atlas = atlas
	info.file = nil
end

local function readTarget()
	wipe(info)
	local T = C_SuperTrack
	if not (T and T.IsSuperTrackingAnything and T.IsSuperTrackingAnything()) then return false end
	local ST = Enum.SuperTrackingType or {}
	local kind = T.GetHighestPrioritySuperTrackingType and T.GetHighestPrioritySuperTrackingType()
	local qid = T.GetSuperTrackedQuestID and num(T.GetSuperTrackedQuestID())
	if (kind == ST.Quest or kind == nil) and qid and qid > 0 then
		questInfo(qid)
	elseif kind == ST.UserWaypoint then
		local wp = C_Map.GetUserWaypoint and C_Map.GetUserWaypoint()
		local map = wp and num(wp.uiMapID)
		local x, y = wp and wp.position and wp.position.x, wp and wp.position and wp.position.y
		if not (map and num(x) and num(y)) then return false end
		x, y = x * 100, y * 100
		info.kind, info.map, info.x, info.y = "pin", map, x, y
		local t, p = vachieveStep(map, x, y)
		if t then
			info.kind = "vachieve"
			info.title = (p[4] and p[4] ~= "" and p[4]) or t.name
			info.line = t.tldr
			local k = ns.VA.KIND and ns.VA.KIND[t.kind]
			info.file = (k and k.icon) or "Interface\\Icons\\Achievement_General"
			info.color = COLOR.vachieve
		else
			local mi = C_Map.GetMapInfo(map)
			info.title = wayNames[wayKey(map, x, y)] or (mi and mi.name) or "Map pin"
			info.line = ("X: %.1f, Y: %.1f"):format(x, y)
			info.atlas = "Waypoint-MapPin-Tracked"
			info.color = COLOR.pin
		end
	elseif kind == ST.Corpse then
		info.kind, info.title, info.line = "corpse", "Your corpse", nil
		info.atlas, info.color = "poi-graveyard-neutral", COLOR.corpse
	elseif kind == ST.Vignette and T.GetSuperTrackedVignette then
		local guid = T.GetSuperTrackedVignette()
		local v = guid and C_VignetteInfo and C_VignetteInfo.GetVignetteInfo(guid)
		info.kind = "rare"
		info.title = v and str(v.name) or "Rare"
		info.atlas, info.color = v and v.atlasName or "VignetteKill", COLOR.rare
	else
		local name, desc = nil, nil
		if T.GetSuperTrackedItemName then name, desc = T.GetSuperTrackedItemName() end
		info.kind = "other"
		info.title = str(name) or "Waypoint"
		info.line = str(desc)
		info.atlas, info.color = "Waypoint-MapPin-Tracked", COLOR.other
	end
	if type(info.line) == "string" and #info.line > 90 then info.line = info.line:sub(1, 88) .. "..." end
	return true
end

---------------------------------------------------------------------------
-- The frames
---------------------------------------------------------------------------
local root, far, near, nav

local function diamond(parent, size)
	local d = CreateFrame("Frame", nil, parent)
	d:SetSize(size, size)
	d.glow = d:CreateTexture(nil, "BACKGROUND")
	d.glow:SetTexture("Interface\\GLUES\\Models\\UI_Draenei\\GenericGlow64")
	d.glow:SetBlendMode("ADD")
	d.glow:SetPoint("CENTER")
	d.glow:SetSize(size * 2.4, size * 2.4)
	d.edge = d:CreateTexture(nil, "BORDER")
	d.edge:SetTexture(WHITE)
	d.edge:SetPoint("CENTER")
	d.edge:SetSize(size * 0.74, size * 0.74)
	d.edge:SetRotation(math.pi / 4)
	d.fill = d:CreateTexture(nil, "ARTWORK")
	d.fill:SetTexture(WHITE)
	d.fill:SetVertexColor(0.06, 0.06, 0.08, 0.95)
	d.fill:SetPoint("CENTER")
	d.fill:SetSize(size * 0.64, size * 0.64)
	d.fill:SetRotation(math.pi / 4)
	d.icon = d:CreateTexture(nil, "OVERLAY")
	d.icon:SetPoint("CENTER")
	d.icon:SetSize(size * 0.56, size * 0.56)
	return d
end

local function paintDiamond(d, c)
	d.edge:SetVertexColor(c[1], c[2], c[3], 1)
	d.glow:SetVertexColor(c[1], c[2], c[3], 0.5)
	if info.file then d.icon:SetTexture(info.file) d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	else setIcon(d.icon, info.atlas) d.icon:SetTexCoord(0, 1, 0, 1) end
end

local function text(parent, size, flags)
	local f = parent:CreateFontString(nil, "OVERLAY")
	f:SetFont(FONT, size, flags or "OUTLINE")
	f:SetShadowOffset(1, -1)
	f:SetShadowColor(0, 0, 0, 0.8)
	return f
end

local function build()
	root = CreateFrame("Frame", "VaruzForeverWaypoint", UIParent)
	root:SetFrameStrata("LOW")
	root:SetSize(1, 1)
	root:Hide()

	-- far: beam, diamond, distance
	far = CreateFrame("Frame", nil, root)
	far:SetSize(40, 40)
	far:SetPoint("CENTER")
	far.d = diamond(far, 34)
	far.d:SetPoint("CENTER")
	far.beam = far:CreateTexture(nil, "BACKGROUND")
	far.beam:SetTexture(WHITE)
	far.beam:SetBlendMode("ADD")
	far.beam:SetSize(4, 420)
	far.beam:SetPoint("BOTTOM", far.d, "CENTER", 0, 6)
	far.beamGlow = far:CreateTexture(nil, "BACKGROUND")
	far.beamGlow:SetTexture(WHITE)
	far.beamGlow:SetBlendMode("ADD")
	far.beamGlow:SetSize(18, 420)
	far.beamGlow:SetPoint("BOTTOM", far.d, "CENTER", 0, 6)
	-- The distance and name on a dark plate. It isn't shrunk with the diamond
	-- (far away the text got too small to read), only by your marker scale.
	far.lbl = CreateFrame("Frame", nil, root, "BackdropTemplate")
	far.lbl:SetPoint("TOP", far.d, "BOTTOM", 0, -3)
	-- rounded corners: the tooltip border, with the fill inset inside it
	far.lbl:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
		insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	far.lbl:SetBackdropColor(0.05, 0.05, 0.07, 0.8)
	far.lbl:SetBackdropBorderColor(0.35, 0.36, 0.4, 0.9)
	far.lbl:Hide()
	far.dist = text(far.lbl, 12)
	far.dist:SetPoint("TOP", 0, -6)
	far.name = text(far.lbl, 11)
	far.name:SetPoint("TOP", far.dist, "BOTTOM", 0, -2)
	far.name:SetTextColor(0.88, 0.9, 0.94)
	-- fit the plate around the text
	far.fit = function()
		local hasName = (far.name:GetText() or "") ~= ""
		far.name:SetShown(hasName)
		local w = math.max(far.dist:GetStringWidth(), hasName and far.name:GetStringWidth() or 0)
		local h = far.dist:GetStringHeight() + (hasName and (far.name:GetStringHeight() + 2) or 0)
		far.lbl:SetSize(w + 16, h + 12)
	end

	-- near: a label above the spot, chevrons down to it
	near = CreateFrame("Frame", nil, root, "BackdropTemplate")
	near:SetPoint("BOTTOM", root, "CENTER", 0, 46)
	near:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
		insets = { left = 3, right = 3, top = 3, bottom = 3 } }) -- (rounded, like the far label)
	near:SetBackdropColor(0.05, 0.05, 0.07, 0.82)
	near.title = text(near, 14)
	near.title:SetPoint("TOP", 0, -8)
	near.line = text(near, 11)
	near.line:SetPoint("TOP", near.title, "BOTTOM", 0, -3)
	near.line:SetTextColor(0.78, 0.8, 0.84)
	near.chev = {}
	for i = 1, 3 do
		local c = near:CreateTexture(nil, "OVERLAY")
		c:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
		c:SetSize(18, 18)
		c:SetPoint("TOP", near, "BOTTOM", 0, 2 - (i - 1) * 9)
		near.chev[i] = c
	end
	near.t = 0

	-- off screen: an arrow on a ring around the middle of the screen
	nav = CreateFrame("Frame", nil, UIParent)
	nav:SetFrameStrata("LOW")
	nav:SetSize(56, 56)
	nav:Hide()
	nav.arrow = nav:CreateTexture(nil, "ARTWORK")
	nav.arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
	nav.arrow:SetSize(40, 40)
	nav.arrow:SetPoint("CENTER")
	nav.d = diamond(nav, 24)
	nav.d:SetPoint("CENTER")
	nav.dist = text(nav, 10)
	nav.dist:SetPoint("TOP", nav, "BOTTOM", 0, 6)

	-- right-click the marker: stop tracking it (not the close-by label: it
	-- floats over the NPC you came to talk to, and right-click is how you do)
	for _, f in ipairs({ far.d, nav }) do
		f:EnableMouse(true)
		if f.SetMouseClickEnabled then f:SetMouseClickEnabled(true) f:SetMouseMotionEnabled(false) end
		f:SetScript("OnMouseUp", function(_, button)
			if button ~= "RightButton" then return end
			W.Clear()
		end)
	end
end

function W.Clear()
	local ST = Enum.SuperTrackingType or {}
	local kind = C_SuperTrack.GetHighestPrioritySuperTrackingType and C_SuperTrack.GetHighestPrioritySuperTrackingType()
	if kind == ST.UserWaypoint then
		if C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
		if ns.VA then ns.VA.pinOwned = nil end
	elseif C_SuperTrack.ClearAllSuperTracked then
		C_SuperTrack.ClearAllSuperTracked()
	end
end

---------------------------------------------------------------------------
-- Every frame: which look, where, how big
---------------------------------------------------------------------------
local navFrame
local lastD, rate, lastT = nil, 0, 0
local wasNear, arrivedKey = false, nil
local infoAge, textAge = 99, 99
local hasTarget = false

local function screenPos(f)
	local x, y = f:GetCenter()
	if isSecret(x) or not num(x) or not num(y) then return nil end
	local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return x * s, y * s
end

local function clamped()
	if C_Navigation.WasClampedToScreen then
		local ok, c = pcall(C_Navigation.WasClampedToScreen)
		if ok and not isSecret(c) then return c and true or false end
	end
	local x, y = screenPos(navFrame)
	if not x then return false end
	local w, h = UIParent:GetWidth(), UIParent:GetHeight()
	return x < 30 or y < 30 or x > w - 30 or y > h - 30
end

local function yards(d)
	if d >= 1000 then return ("%.1fk yd"):format(d / 1000) end
	return ("%d yd"):format(d)
end
local function eta(d)
	if rate < 2 then return "" end
	local s = d / rate
	if s > 3600 then return "" end
	if s >= 60 then return ("  %dm %02ds"):format(math.floor(s / 60), s % 60) end
	return ("  %ds"):format(s)
end

local function hideAll()
	if root then root:Hide() end
	if nav then nav:Hide() end
end

local function placeNav()
	local x, y = screenPos(navFrame)
	if not x then nav:Hide() return end
	local cx, cy = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
	local dx, dy = x - cx, y - cy
	local a = math.atan2(dy, dx)
	local r = math.min(cx, cy) * 0.42
	nav:ClearAllPoints()
	nav:SetPoint("CENTER", UIParent, "CENTER", math.cos(a) * r, math.sin(a) * r)
	nav.arrow:SetRotation(a - math.pi / 2)
	nav.arrow:ClearAllPoints()
	nav.arrow:SetPoint("CENTER", math.cos(a) * 22, math.sin(a) * 22)
end

local function update(_, elapsed)
	infoAge, textAge = infoAge + elapsed, textAge + elapsed
	if infoAge > 0.5 then
		infoAge = 0
		hasTarget = readTarget()
		if hasTarget then
			paintDiamond(far.d, info.color)
			paintDiamond(nav.d, info.color)
			local c = info.color
			far.beam:SetGradient("VERTICAL", CreateColor(c[1], c[2], c[3], 0.75), CreateColor(c[1], c[2], c[3], 0))
			far.beamGlow:SetGradient("VERTICAL", CreateColor(c[1], c[2], c[3], 0.22), CreateColor(c[1], c[2], c[3], 0))
			near:SetBackdropBorderColor(c[1], c[2], c[3], 0.7)
			near.title:SetText(info.title or "")
			near.title:SetTextColor(c[1], c[2], c[3])
			near.line:SetText(info.line or "")
			local w = math.max(near.title:GetStringWidth() or 0, near.line:GetStringWidth() or 0)
			if isSecret(w) or not num(w) then w = 160 end
			near:SetSize(math.max(120, w + 24), info.line and 46 or 30)
			for _, ch in ipairs(near.chev) do ch:SetVertexColor(c[1], c[2], c[3]) end
			far.name:SetText(info.title or "")
			far.fit()
		end
	end
	navFrame = C_Navigation.GetFrame and C_Navigation.GetFrame()
	local d = C_Navigation.GetDistance and num(C_Navigation.GetDistance())
	if not (hasTarget and navFrame and d) then hideAll() return end

	-- how fast you're closing in, for the arrival time
	local now = GetTime()
	if lastD and now > lastT then
		local r = (lastD - d) / (now - lastT)
		if r > -200 and r < 200 then rate = rate * 0.9 + r * 0.1 end
	end
	lastD, lastT = d, now

	local nearAt = db().near or 60
	local inArea = info.kind == "quest" and not info.done and C_Minimap.IsInsideQuestBlob and C_Minimap.IsInsideQuestBlob(info.questID)
	-- right there, or in the quest's area: out of the way
	if d <= 5 or inArea then hideAll() wasNear = false return end

	-- close: a sound once, and a map pin you reach clears itself
	local isNear = d < nearAt
	if isNear and not wasNear and opt("waypointSound") and SOUNDKIT then
		PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_SUPER_TRACK_ON or SOUNDKIT.MAP_PING or 3175, "SFX")
	end
	wasNear = isNear
	if info.kind == "pin" and d < 12 and opt("waypointClear") then
		local key = wayKey(info.map, info.x, info.y)
		if arrivedKey ~= key then
			arrivedKey = key
			if C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
			if SOUNDKIT and opt("waypointSound") then PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE or 618, "SFX") end
			hideAll()
			return
		end
	end

	local scale = db().scale or 1
	local alpha = (opt("waypointCombatFade") and InCombatLockdown()) and 0.4 or 1
	if opt("waypointNavigator") and clamped() then
		root:Hide()
		nav:SetScale(scale)
		nav:SetAlpha(alpha)
		placeNav()
		if textAge > 0.2 then nav.dist:SetText(yards(d)) end
		nav:Show()
	else
		nav:Hide()
		if root:GetNumPoints() == 0 or select(2, root:GetPoint(1)) ~= navFrame then
			root:ClearAllPoints()
			root:SetPoint("CENTER", navFrame, "CENTER")
		end
		root:SetAlpha(alpha)
		root:Show()
		if isNear then
			far:Hide()
			far.lbl:Hide()
			near:SetScale(scale)
			near:Show()
			-- the chevrons step down, one after another
			near.t = (near.t + elapsed) % 1.2
			for i, ch in ipairs(near.chev) do
				local ph = (near.t / 1.2 * 3 - (i - 1)) % 3
				ch:SetAlpha(ph < 1 and (0.35 + 0.65 * ph) or 0.35)
			end
		else
			near:Hide()
			-- smaller the further it is
			far:SetScale(scale * math.max(0.6, math.min(1, 1.25 - d / 1600)))
			far:Show()
			far.lbl:SetScale(scale)
			far.lbl:Show()
			if textAge > 0.2 then far.dist:SetText(yards(d) .. eta(d)) far.fit() end
		end
	end
	if textAge > 0.2 then textAge = 0 end
end

---------------------------------------------------------------------------
-- The game's own marker: hidden while this one is on
---------------------------------------------------------------------------
local function hideGameMarker()
	local f = _G.SuperTrackedFrame
	if f and on() and f:IsShown() then f:Hide() end
end
local hooked = false
local function hookGameMarker()
	local f = _G.SuperTrackedFrame
	if hooked or not f then return end
	hooked = true
	hooksecurefunc(f, "Show", hideGameMarker)
	hooksecurefunc(f, "SetShown", hideGameMarker)
end
local function restoreGameMarker()
	local f = _G.SuperTrackedFrame
	if not f then return end
	if f.CheckInitializeNavigationFrame then pcall(f.CheckInitializeNavigationFrame, f) end
	f:SetShown(f.navFrame ~= nil)
end

local function apply()
	if not root then return end
	if on() then
		hookGameMarker()
		hideGameMarker()
		root:SetScript("OnUpdate", nil)
		-- (a driver of its own: root hides itself when there's nothing to show)
		W.driver:SetScript("OnUpdate", ns.PerfWrap and ns.PerfWrap("Waypoint marker", update) or update)
		infoAge = 99
	else
		W.driver:SetScript("OnUpdate", nil)
		hideAll()
		restoreGameMarker()
	end
	-- VAchieve's own arrow, when you'd rather have only this one
	if ns.VA and ns.VA.Arrow and ns.VA.Arrow.Refresh then pcall(ns.VA.Arrow.Refresh, ns.VA.Arrow) end
end
W.Apply = apply

---------------------------------------------------------------------------
-- /way: TomTom's format. /way 35.0 79.0 [name], /way #2395 35 79 [name],
-- /way Eversong Woods 35 79 [name]. /way clear.
---------------------------------------------------------------------------
local mapByName
local function findMap(name)
	name = name:lower()
	if not mapByName then
		mapByName = {}
		for id = 1, 3000 do
			local mi = C_Map.GetMapInfo(id)
			local n = mi and str(mi.name)
			if n and (mi.mapType == Enum.UIMapType.Zone or mi.mapType == Enum.UIMapType.Continent or mi.mapType == Enum.UIMapType.Micro or mi.mapType == Enum.UIMapType.City) then
				local k = n:lower()
				-- (the zone over a same-named micro map)
				if not mapByName[k] or mi.mapType == Enum.UIMapType.Zone then mapByName[k] = id end
			end
		end
	end
	return mapByName[name]
end

-- Set a named pin without a chat line (level planner). False if the map allows none.
function W.Pin(map, x, y, name)
	if not (C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(map)) then return false end
	if name then wayNames[wayKey(map, x, y)] = name end
	C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x / 100, y / 100))
	C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	if ns.VA then ns.VA.pinOwned = nil end
	arrivedKey = nil
	return true
end

function W.Way(msg)
	msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if msg == "" then
		print(P .. "/way x y [name]  |  /way #mapID x y [name]  |  /way Zone Name x y [name]  |  /way clear")
		return
	end
	if msg:lower() == "clear" or msg:lower() == "reset" then
		if C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
		return
	end
	local map
	local rest = msg
	local id, r = rest:match("^#(%d+)%s+(.*)$")
	if id then map, rest = tonumber(id), r end
	if not map then
		-- a zone name before the numbers
		local zone, r2 = rest:match("^(%D-)%s+([%d%.,]+[%s,]+[%d%.,]+.*)$")
		if zone and zone ~= "" then
			map = findMap(zone)
			if not map then print(P .. "no zone called \"" .. zone .. "\"") return end
			rest = r2
		end
	end
	map = map or C_Map.GetBestMapForUnit("player")
	local xs, ys, name = rest:match("^([%d%.]+)[%s,]+([%d%.]+)%s*(.*)$")
	local x, y = tonumber(xs), tonumber(ys)
	if not (map and x and y) then print(P .. "couldn't read that: /way x y [name]") return end
	if not (C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(map)) then
		print(P .. "the game doesn't allow a map pin on that map")
		return
	end
	C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x / 100, y / 100))
	C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	if ns.VA then ns.VA.pinOwned = nil end
	arrivedKey = nil
	if name and name ~= "" then wayNames[wayKey(map, x, y)] = name end
	local mi = C_Map.GetMapInfo(map)
	print(P .. ("waypoint: %s%s %.1f, %.1f"):format(name ~= "" and (name .. ", ") or "", mi and mi.name or ("map " .. map), x, y))
end

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------
W.driver = CreateFrame("Frame")
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("SUPER_TRACKING_CHANGED")
ev:RegisterEvent("USER_WAYPOINT_UPDATED")
ev:RegisterEvent("QUEST_LOG_UPDATE")
ev:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		build()
		apply()
		-- /way, unless TomTom has it
		local tomtom = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("TomTom")
		if not tomtom and not SlashCmdList.TOMTOM_WAY then
			SLASH_VARUZFOREVERWAY1 = "/way"
			SlashCmdList.VARUZFOREVERWAY = W.Way
		end
		return
	end
	infoAge = 99 -- read the target again next frame
	if event == "SUPER_TRACKING_CHANGED" then arrivedKey = nil wasNear = false rate = 0 lastD = nil end
	-- a new map pin (placed on the map, or a chat link clicked): track it
	if event == "USER_WAYPOINT_UPDATED" and on() and opt("waypointAutoTrack") and C_Map.HasUserWaypoint and C_Map.HasUserWaypoint()
		and C_SuperTrack.IsSuperTrackingUserWaypoint and not C_SuperTrack.IsSuperTrackingUserWaypoint() then
		C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	end
end)

ns.OnFeatureChanged(function(key)
	if key and key:find("^waypoint") then apply() end
end)

-- /varuz waypoint scale 1.2 | near 60
function W.Command(arg)
	local what, n = (arg or ""):match("^(%a+)%s*([%d%.]*)")
	n = tonumber(n)
	if what == "scale" and n and n >= 0.5 and n <= 2 then db().scale = n print(P .. "waypoint size " .. n)
	elseif what == "near" and n and n >= 10 and n <= 300 then db().near = n print(P .. "label shows within " .. n .. " yd")
	else print(P .. "/varuz waypoint scale <0.5-2>  |  /varuz waypoint near <10-300 yd>  |  /way x y [name]") end
end
