-- Varuz_Forever: Rare announcer.
-- When a rare (or rare elite) mob shows up, its name flashes in the middle of
-- the screen, a line goes to chat and a sound plays. Each name is announced
-- once, then again only when it hasn't been seen for 5 minutes. (By name: some
-- rares are up in several copies at once, each with its own minimap marker.)
-- Rares are spotted from enemy nameplates, your target, your mouseover, and
-- the game's minimap markers for rares where the client has them.
-- Rares seen in the last 3 minutes (and not seen dead) also go to the front of
-- the "Target nearest quest mob" key (QuestMobKey.lua).
-- Each rare also gets a skull on the world map for 5 minutes (rareMapPins):
-- at its minimap marker when the game has one, else where you were when you
-- spotted it. Click the skull for a waypoint.

local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("Rares") -- timed under /varuz perf deep

local P = "|cff66ccffVaruz_Forever|r: "
local ANNOUNCE_AGAIN = 300 -- seconds out of sight before the same rare is announced again
local KEEP = 180           -- seconds a seen rare stays in the target key

local function on() return ns.F("rares") end
local function plain(v) if v == nil or ns.isSecret(v) then return nil end return v end

local seen = {}      -- name -> { name, at, guid }
local lastSeen = {}  -- name -> when any copy of it was last seen

local function rareKind(unit)
	local c = plain(UnitClassification(unit))
	if c == "rare" then return "Rare" end
	if c == "rareelite" then return "Rare elite" end
	return nil
end

local function announce(name, kind, level)
	local text = ("%s spotted: %s%s"):format(kind, name, level and level > 0 and (" (level " .. level .. ")") or "")
	if RaidNotice_AddMessage and RaidWarningFrame then
		pcall(RaidNotice_AddMessage, RaidWarningFrame, text, ChatTypeInfo and ChatTypeInfo.RAID_WARNING or { r = 1, g = 0.5, b = 0 })
	end
	print(P .. "|cffff9933" .. text .. "|r")
	pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
end

local addPin -- (below)
local function note(name, kind, level, guid, vignette)
	local now = GetTime()
	if addPin then addPin(name, kind, vignette) end
	local isNew = not seen[name]
	seen[name] = { name = name, at = now, guid = guid }
	local last = lastSeen[name]
	lastSeen[name] = now
	if not last or now - last > ANNOUNCE_AGAIN then announce(name, kind, level) end
	-- A new rare: let the target key know now (it also rebuilds every half second).
	if isNew and ns.QuestMobsRefresh then ns.QuestMobsRefresh() end
end

-- A unit on screen: is it a living, attackable rare?
local function check(unit)
	if not on() or not UnitExists(unit) then return end
	local kind = rareKind(unit)
	if not kind then return end
	local name = plain(UnitName(unit))
	if type(name) ~= "string" or name == "" then return end
	if plain(UnitIsDead(unit)) then seen[name] = nil return end -- killed: out of the target key
	if plain(UnitIsFriend("player", unit)) then return end
	note(name, kind, plain(UnitLevel(unit)), plain(UnitGUID(unit)))
end

-- The minimap's rare markers ("vignettes"), where the client has them.
local function checkVignettes()
	if not on() or not (C_VignetteInfo and C_VignetteInfo.GetVignettes) then return end
	for _, id in ipairs(ns.safe(C_VignetteInfo.GetVignettes) or {}) do
		local v = ns.safe(C_VignetteInfo.GetVignetteInfo, id)
		local guid = v and plain(v.objectGUID)
		local atlas = v and plain(v.atlasName)
		local name = v and plain(v.name)
		if type(guid) == "string" and guid:find("^Creature") and type(name) == "string" and name ~= ""
			and type(atlas) == "string" and (atlas:lower():find("kill") or atlas:lower():find("rare")) then
			note(name, "Rare", nil, guid, id)
		end
	end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT",
	"VIGNETTE_MINIMAP_UPDATED", "VIGNETTES_UPDATED", "UNIT_HEALTH" }) do
	pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, unit)
	if event == "NAME_PLATE_UNIT_ADDED" then check(unit)
	elseif event == "PLAYER_TARGET_CHANGED" then check("target")
	elseif event == "UPDATE_MOUSEOVER_UNIT" then check("mouseover")
	elseif event == "UNIT_HEALTH" then
		-- A rare we know of died: off the list.
		-- (fires for every unit around: the cheap "any rares known?" check first)
		if next(seen) and type(unit) == "string" and unit:find("^nameplate") and rareKind(unit) then
			local name = plain(UnitName(unit))
			if name and seen[name] and plain(UnitIsDead(unit)) then
				seen[name] = nil
				if ns.RarePinGone then ns.RarePinGone(name) end
			end
		end
	else
		checkVignettes()
	end
end)

ns.Rares = {
	-- Names of rares seen lately and not seen dead, newest first (for the target key).
	names = function()
		local list, now = {}, GetTime()
		for name, s in pairs(seen) do
			if now - s.at > KEEP then seen[name] = nil else list[#list + 1] = s end
		end
		table.sort(list, function(a, b) return a.at > b.at end)
		for i, s in ipairs(list) do list[i] = s.name end
		return list
	end,
	-- Nameplate units that are living rares nobody else has tagged.
	units = function()
		local out = {}
		if not on() then return out end
		for _, unit in ipairs(ns.Plates.units()) do
			if rareKind(unit) and plain(UnitIsDead(unit)) ~= true and plain(UnitIsTapDenied(unit)) ~= true
				and plain(UnitCanAttack("player", unit)) ~= false then
				out[#out + 1] = unit
			end
		end
		return out
	end,
}

---------------------------------------------------------------------------
-- Skulls on the world map, 5 minutes each
---------------------------------------------------------------------------
local PIN_LIFE = 300
local PIN_SIZE = 20
local spots = {} -- name -> { name, kind, at, cont, wx, wy, exact }
local function pinsOn() return on() and ns.F("rareMapPins") end

-- Where it is, as a world position (shows on the zone and continent maps alike)
local function worldPos(map, x, y)
	if not (map and x and y and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
	local ok, cont, w = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
	if not ok or not cont or not w then return nil end
	local wx, wy = w:GetXY()
	if ns.isSecret(cont) or ns.isSecret(wx) or ns.isSecret(wy) then return nil end
	return cont, wx, wy
end

local refreshPins -- (below)
addPin = function(name, kind, vignette)
	if not pinsOn() then return end
	local map = plain(C_Map.GetBestMapForUnit("player"))
	if not map then return end
	local x, y, exact
	if vignette and C_VignetteInfo.GetVignettePosition then
		local pos = ns.safe(C_VignetteInfo.GetVignettePosition, vignette, map)
		if pos then x, y = pos:GetXY() x, y, exact = plain(x), plain(y), true end
	end
	local old = spots[name]
	-- a marker position beats "where you stood"; a fresh sighting keeps the clock going
	if not x then
		if old and old.exact then old.at = GetTime() return end
		local pos = C_Map.GetPlayerMapPosition and ns.safe(C_Map.GetPlayerMapPosition, map, "player")
		if not pos then return end
		x, y = pos:GetXY()
		x, y, exact = plain(x), plain(y), false
	end
	if not (x and y) or (x == 0 and y == 0) then return end
	local cont, wx, wy = worldPos(map, x, y)
	if not cont then return end
	spots[name] = { name = name, kind = kind, at = GetTime(), cont = cont, wx = wx, wy = wy, exact = exact }
	if refreshPins then refreshPins() end
end
ns.RarePinGone = function(name)
	if spots[name] then spots[name] = nil if refreshPins then refreshPins() end end
end

local pins = {}
local function canvas() return WorldMapFrame and WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child end
local function pinFrame(i)
	local p = pins[i]
	if p then return p end
	p = CreateFrame("Button", nil, canvas())
	p:SetSize(PIN_SIZE, PIN_SIZE)
	p.icon = p:CreateTexture(nil, "OVERLAY")
	p.icon:SetAllPoints()
	if not (p.icon.SetAtlas and p.icon:SetAtlas("VignetteKill")) then
		p.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
	end
	p.label = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	p.label:SetPoint("TOP", p, "BOTTOM", 0, -1)
	p.label:SetTextColor(1, 0.6, 0.2)
	p.label:SetShadowColor(0, 0, 0, 1)
	p.label:SetShadowOffset(1, -1)
	p:SetScript("OnClick", function(self)
		if not (self.mapID and self.px) then return end
		if C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(self.mapID) then
			C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(self.mapID, self.px, self.py))
			if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
		end
	end)
	p:SetScript("OnEnter", function(self)
		local sp = self.spot
		if not sp then return end
		local ago = GetTime() - sp.at
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(sp.name, 1, 0.6, 0.2)
		local when = ago < 60 and "just now" or (math.floor(ago / 60) .. " min ago")
		GameTooltip:AddLine(("%s spotted %s%s"):format(sp.kind or "Rare", when, sp.exact and "" or " (where you were)"), 0.85, 0.85, 0.85)
		GameTooltip:AddLine(("Gone from the map in %d min. Click: waypoint."):format(math.ceil((PIN_LIFE - ago) / 60)), 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	p:SetScript("OnLeave", function() GameTooltip:Hide() end)
	pins[i] = p
	return p
end

local shownMap, shownScale, shownW, shownH
refreshPins = function()
	local c = canvas()
	if not (c and WorldMapFrame:IsShown()) then return end
	local mapID = WorldMapFrame:GetMapID()
	local sc = WorldMapFrame.ScrollContainer
	local scale = sc.GetCanvasScale and sc:GetCanvasScale() or 1
	local w, h = c:GetWidth(), c:GetHeight()
	shownMap, shownScale, shownW, shownH = mapID, scale, w, h
	local now, n = GetTime(), 0
	for name, sp in pairs(spots) do
		if now - sp.at > PIN_LIFE then
			spots[name] = nil
		elseif pinsOn() and mapID and C_Map.GetMapPosFromWorldPos then
			local ok, m, pos = pcall(C_Map.GetMapPosFromWorldPos, sp.cont, CreateVector2D(sp.wx, sp.wy), mapID)
			local px, py
			if ok and pos then px, py = pos:GetXY() end
			if ok and m == mapID and px and py and px >= 0 and px <= 1 and py >= 0 and py <= 1 then
				n = n + 1
				local p = pinFrame(n)
				p.spot, p.mapID, p.px, p.py = sp, mapID, px, py
				p:SetScale(1 / scale)
				p:SetFrameLevel(c:GetFrameLevel() + 2100)
				p:ClearAllPoints()
				p:SetPoint("CENTER", c, "TOPLEFT", px * w * scale, -py * h * scale)
				p.label:SetText(sp.name)
				p:Show()
			end
		end
	end
	for i = n + 1, #pins do pins[i].spot = nil pins[i]:Hide() end
end

-- Redraw while the map is open: when it changes, zooms or resizes, and every
-- few seconds for the 5-minute clock. Asleep while the map is closed.
local watcher = CreateFrame("Frame", nil, UIParent)
local since = 0
watcher:Hide()
watcher:SetScript("OnUpdate", function(self, dt)
	if not (WorldMapFrame and WorldMapFrame:IsShown()) then self:Hide() return end
	since = since + dt
	local c = canvas()
	if not c then return end
	local sc = WorldMapFrame.ScrollContainer
	local scale = sc.GetCanvasScale and sc:GetCanvasScale() or 1
	if since >= 5 or WorldMapFrame:GetMapID() ~= shownMap or scale ~= shownScale or c:GetWidth() ~= shownW or c:GetHeight() ~= shownH then
		since = 0
		refreshPins()
	end
end)
local hooked
local function hookMap()
	if hooked or not WorldMapFrame then return end
	hooked = true
	local function wake() if next(spots) then watcher:Show() end end
	hooksecurefunc(WorldMapFrame, "Show", wake)
	hooksecurefunc(WorldMapFrame, "SetShown", function(_, shown) if shown then wake() end end)
end
local mapEv = CreateFrame("Frame")
mapEv:RegisterEvent("PLAYER_LOGIN")
mapEv:RegisterEvent("ADDON_LOADED")
mapEv:SetScript("OnEvent", function(_, event, name)
	if event == "PLAYER_LOGIN" or name == "Blizzard_WorldMap" then hookMap() end
end)
-- a rare spotted while the map is open shows right away
local oldAdd = addPin
addPin = function(...)
	oldAdd(...)
	if WorldMapFrame and WorldMapFrame:IsShown() then watcher:Show() end
end
ns.OnFeatureChanged(function(key) if key == "rares" or key == "rareMapPins" then refreshPins() end end)
