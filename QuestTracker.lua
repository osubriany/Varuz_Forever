-- Varuz_Forever: a tidier quest list (from Zyde Forever's quest tracker).
--   This zone         - quests with an objective here, nearest first
--                       (finished ones stay in their zone's list, marked
--                       "Ready to turn in")
--   Other zones       - everything else, folded away (click the heading),
--                       grouped under each quest's zone (click one to fold it)
-- The mark on a heading switches that list: nearest first, or highest level.
-- Finished objective lines are hidden; only what's left to do shows.
-- Each quest has a level badge in its difficulty color.
-- Dims in combat.
-- "Nearest" and "this zone" come from the game (distance to the quest's
-- area, and whether it's on this map).
-- Click a quest to follow it (map highlight and the game's waypoint);
-- right-click opens it in the quest log. Shift-click pastes the quest into
-- chat. Shift-drag the title to move.
-- World quests and bonus objectives you're standing in (and world quests you
-- watch) get their own group on top, with progress bars and time left.
-- Quest items get a click button beside the quest, timed quests show the
-- time left, and a finished auto-complete quest completes with a click.
-- The game's own tracker keeps the rest (scenarios and delves, achievements,
-- professions) and sits just below this list. Off while Kaliel's Tracker is loaded.

local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("QuestTracker") -- timed under /varuz perf deep

local WIDTH = 250
local P = "|cff66ccffVaruz_Forever|r: "

local function on() return ns.F("questTracker") end
local function db() VaruzForeverDB = VaruzForeverDB or {} return VaruzForeverDB end
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if isSecret(v) then return nil end return v end


---------------------------------------------------------------------------
-- The quest log, sorted into groups
---------------------------------------------------------------------------
local function objectivesOf(questID)
	local out = {}
	local list = C_QuestLog.GetQuestObjectives and safe(C_QuestLog.GetQuestObjectives, questID)
	if type(list) == "table" then
		for _, o in ipairs(list) do
			local text = type(o.text) == "string" and not isSecret(o.text) and o.text or ""
			if o.type == "progressbar" and GetQuestProgressBarPercent then
				local pct = plain(safe(GetQuestProgressBarPercent, questID))
				if type(pct) == "number" then
					text = (text ~= "" and (text .. ": ") or "Progress: ") .. math.floor(pct + 0.5) .. "%"
				end
			end
			if text ~= "" then
				out[#out + 1] = { text = text, done = o.finished and true or false }
			end
		end
	end
	return out
end

-- Quests the game lets you hand in from anywhere: flagged auto-complete, or
-- ones it raised a "Click to complete" popup for (QUEST_AUTOCOMPLETE).
local remoteDone = {}
local function remoteTurnIn(questID, info)
	if info and plain(info.isAutoComplete) == true then return true end
	if remoteDone[questID] then return true end
	if GetNumAutoQuestPopUps and GetAutoQuestPopUp then
		for i = 1, (safe(GetNumAutoQuestPopUps) or 0) do
			local id, kind = safe(GetAutoQuestPopUp, i)
			if id == questID and kind == "COMPLETE" then return true end
		end
	end
	return false
end
local function turnIn(questID)
	if ShowQuestComplete then pcall(ShowQuestComplete, questID) end
end

local function isComplete(questID)
	if C_QuestLog.ReadyForTurnIn and safe(C_QuestLog.ReadyForTurnIn, questID) == true then return true end
	if C_QuestLog.IsComplete and safe(C_QuestLog.IsComplete, questID) == true then return true end
	return false
end

-- Yards to the quest's area (its objectives, or the turn-in when it's ready),
-- from the game. nil when it's on another continent or the game doesn't say.
local function questDistance(questID)
	if not (C_QuestLog.GetDistanceSqToQuest) then return nil end
	local d, sameContinent = safe(C_QuestLog.GetDistanceSqToQuest, questID)
	d = plain(d)
	if type(d) ~= "number" or d < 0 or plain(sameContinent) == false then return nil end
	return math.sqrt(d)
end

-- An elite (group) quest: the game's quest tag, or its "suggested group" size.
local function isElite(questID, info)
	if info and (plain(info.suggestedGroup) or 0) > 1 then return true end
	if C_QuestLog.GetQuestTagInfo then
		local t = safe(C_QuestLog.GetQuestTagInfo, questID)
		if type(t) == "table" and (plain(t.isElite) or plain(t.tagID) == 1) then return true end
	end
	return false
end

-- "2h 5m" / "14m" / "45s"
local function timeText(sec)
	if type(sec) ~= "number" or sec <= 0 then return nil end
	if sec >= 86400 then return math.floor(sec / 86400) .. "d " .. math.floor(sec % 86400 / 3600) .. "h" end
	if sec >= 3600 then return math.floor(sec / 3600) .. "h " .. math.floor(sec % 3600 / 60) .. "m" end
	if sec >= 60 then return math.floor(sec / 60) .. "m" end
	return math.floor(sec) .. "s"
end

-- A timed quest (escort, "within 10 minutes"): seconds left.
local function questTimeLeft(questID)
	if not (C_QuestLog.GetTimeAllowed) then return nil end
	local total, elapsed = safe(C_QuestLog.GetTimeAllowed, questID)
	total, elapsed = plain(total), plain(elapsed)
	if type(total) ~= "number" or type(elapsed) ~= "number" or total <= 0 then return nil end
	return total - elapsed
end

-- World quests and bonus objectives: the ones whose area you're in (what
-- the game's tracker shows), plus world quests you watch from the map.
local function readTasks(out)
	local seen = {}
	local function add(questID, watched)
		questID = plain(questID)
		if type(questID) ~= "number" or seen[questID] then return end
		seen[questID] = true
		local wq = C_QuestLog.IsWorldQuest and safe(C_QuestLog.IsWorldQuest, questID) == true
		local title = C_TaskQuest and C_TaskQuest.GetQuestInfoByQuestID and plain(safe(C_TaskQuest.GetQuestInfoByQuestID, questID))
		if type(title) ~= "string" then title = C_QuestLog.GetTitleForQuestID and plain(safe(C_QuestLog.GetTitleForQuestID, questID)) end
		if type(title) ~= "string" or title == "" then return end
		local mins = wq and C_TaskQuest and C_TaskQuest.GetQuestTimeLeftMinutes and plain(safe(C_TaskQuest.GetQuestTimeLeftMinutes, questID))
		local index = C_QuestLog.GetLogIndexForQuestID and plain(safe(C_QuestLog.GetLogIndexForQuestID, questID))
		out[#out + 1] = {
			index = index, questID = questID, title = title, task = wq and "WQ" or "Bonus", watched = watched,
			ready = isComplete(questID), objectives = objectivesOf(questID), dist = questDistance(questID),
			timeLeft = type(mins) == "number" and mins > 0 and mins * 60 or nil,
		}
	end
	local tasks = GetTasksTable and safe(GetTasksTable)
	for _, id in ipairs(type(tasks) == "table" and tasks or {}) do
		local inArea = GetTaskInfo and plain(safe(GetTaskInfo, id))
		if inArea then add(id) end
	end
	-- An outdoor scenario step (an area event like 'Cull the Brood'): the game's
	-- tracker is hidden outside instances, so it shows here instead.
	local inInstance = IsInInstance()
	if not inInstance and C_Scenario and C_Scenario.IsInScenario and safe(C_Scenario.IsInScenario) == true
		and C_ScenarioInfo and C_ScenarioInfo.GetScenarioStepInfo then
		local step = safe(C_ScenarioInfo.GetScenarioStepInfo)
		local info = C_ScenarioInfo.GetScenarioInfo and safe(C_ScenarioInfo.GetScenarioInfo)
		if type(step) == "table" then
			local title = plain(step.title)
			if type(title) ~= "string" or title == "" then title = type(info) == "table" and plain(info.name) or nil end
			if type(title) == "string" and title ~= "" then
				local objs = {}
				for i = 1, (plain(step.numCriteria) or 0) do
					local c = C_ScenarioInfo.GetCriteriaInfo and safe(C_ScenarioInfo.GetCriteriaInfo, i)
					if type(c) == "table" then
						local text = plain(c.description) or ""
						local q, tot = plain(c.quantity), plain(c.totalQuantity)
						if plain(c.isWeightedProgress) and type(q) == "number" then
							text = (text ~= "" and (text .. ": ") or "Progress: ") .. q .. "%"
						elseif type(q) == "number" and type(tot) == "number" and tot > 1 then
							text = q .. "/" .. tot .. " " .. text
						end
						if text ~= "" then objs[#objs + 1] = { text = text, done = plain(c.completed) == true } end
					end
				end
				out[#out + 1] = { questID = -1, title = title, task = "Bonus", objectives = objs, ready = false, dist = 0 }
			end
		end
	end
	local n = C_QuestLog.GetNumWorldQuestWatches and plain(safe(C_QuestLog.GetNumWorldQuestWatches)) or 0
	for i = 1, n do
		add(C_QuestLog.GetQuestIDForWorldQuestWatchIndex and safe(C_QuestLog.GetQuestIDForWorldQuestWatchIndex, i), true)
	end
end

-- The zone a quest is in: its map, else the quest log heading it's under.
local zoneNames = {}
local function questZone(questID, header)
	local map = GetQuestUiMapID and plain(safe(GetQuestUiMapID, questID))
	if type(map) == "number" and map > 0 then
		local name = zoneNames[map]
		if name == nil then
			local info = C_Map and C_Map.GetMapInfo and safe(C_Map.GetMapInfo, map)
			name = type(info) == "table" and plain(info.name) or false
			zoneNames[map] = name
		end
		if name then return name end
	end
	return header or "Other"
end

local function readLog()
	local quests = {}
	local zoneName = GetRealZoneText and GetRealZoneText()
	local header
	local n = safe(C_QuestLog.GetNumQuestLogEntries) or 0
	for i = 1, n do
		local info = safe(C_QuestLog.GetInfo, i)
		if type(info) == "table" then
			local title, level, questID = plain(info.title), plain(info.level), plain(info.questID)
			if info.isHeader then
				header = title
			elseif title and questID and not plain(info.isHidden) and not plain(info.isTask) and not plain(info.isBounty) then
				-- (world quests and bonus objectives stay in the game's own tracker)
				local ready = isComplete(questID)
				quests[#quests + 1] = {
					index = i, questID = questID, title = title, level = level, ready = ready,
					elite = isElite(questID, info), auto = ready and remoteTurnIn(questID, info),
					timeLeft = questTimeLeft(questID),
					objectives = objectivesOf(questID), dist = questDistance(questID),
					here = plain(info.isOnMap) == true or plain(info.hasLocalPOI) == true or (header ~= nil and header == zoneName),
				}
				local q = quests[#quests]
				if not q.here then q.zone = questZone(questID, header) end
			end
		end
	end
	local groups = { area = {}, here = {}, other = {} }
	for _, q in ipairs(quests) do
		-- finished quests stay with the rest of their zone's quests
		local g = q.here and groups.here or groups.other
		g[#g + 1] = q
	end
	readTasks(groups.area)
	return groups, #quests, #groups.area
end

-- Level first. Same level: the closer quest stays above. A secret level
-- cannot be compared, so it sorts after a plain one.
local function questLevel(q)
	local n = q.level
	if isSecret(n) or type(n) ~= "number" then return nil end
	return n
end

local function byLevel(highFirst)
	return function(a, b)
		local al, bl = questLevel(a), questLevel(b)
		if al ~= nil and bl ~= nil and al ~= bl then
			if highFirst then return al > bl end
			return al < bl
		end
		-- Only when one quest has a level and the other does not. Saying
		-- "this one wins" for two equal levels makes the sort abort.
		if (al ~= nil) ~= (bl ~= nil) then return al ~= nil end
		if a.dist and b.dist then return a.dist < b.dist end
		if a.dist or b.dist then return a.dist ~= nil end
		if type(a.title) == "string" and type(b.title) == "string" then return a.title < b.title end
		return false
	end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
-- The game's own tracker fonts, by size.
local FONTS = {
	[14] = "GameFontNormalLarge", [13] = "GameFontHighlight", [12] = "GameFontNormal",
	[11] = "GameFontHighlightSmall", [10] = "GameFontHighlightSmall",
}
-- Text size (the slider in /varuz): the tracker's own copies of those fonts, scaled
-- from 13 (the quest titles' size); spacing and width scale with them.
local BASE_FONT = 13
local fontObjs = {}
local function fontSize() return tonumber(db().questTrackerFont) or BASE_FONT end
local scale = 1 -- (set by applyFonts)
local function Q(n) return math.floor(n * scale + 0.5) end
local function font(fs, size)
	local fo = fontObjs[size]
	if not fo then
		fo = CreateFont("VaruzForeverQuestFont" .. size)
		fo:CopyFontObject(FONTS[size] or "GameFontHighlight")
		fontObjs[size] = fo
	end
	fs:SetFontObject(fo)
	return fs
end
local GOLD = { 1, 0.82, 0 }

local frame = CreateFrame("Frame", "VaruzForeverQuestTracker", UIParent)
frame:SetSize(WIDTH, 40)
frame:SetFrameStrata("LOW")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:Hide()

local title = CreateFrame("Button", nil, frame)
title:SetPoint("TOPLEFT")
title:SetPoint("TOPRIGHT")
title:SetHeight(20)
title.text = font(title:CreateFontString(nil, "OVERLAY"), 14)
title.text:SetPoint("LEFT", 6, 0)
title.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
title.count = font(title:CreateFontString(nil, "OVERLAY"), 11)
title.count:SetPoint("LEFT", title.text, "RIGHT", 6, 0)
title.count:SetTextColor(0.6, 0.6, 0.65)
title.line = title:CreateTexture(nil, "ARTWORK")
title.line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.35)
title.line:SetHeight(1)
title.line:SetPoint("BOTTOMLEFT", 6, 0)
title.line:SetPoint("BOTTOMRIGHT", -40, 0)
title.text:SetText("Quests")
title:RegisterForDrag("LeftButton")
title:SetScript("OnDragStart", function() if IsShiftKeyDown() then frame:StartMoving() end end)
-- Always held by its top-right corner. (After a drag the game may anchor it by its bottom or centre;
-- then each refresh grew it upward, which made room for more, and it kept growing on every click.)
local function anchorTop(save)
	local right, top = frame:GetRight(), frame:GetTop()
	if not (right and top) then return end
	frame:ClearAllPoints()
	frame:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right, top)
	if save then db().questTrackerPos = { point = "TOPRIGHT", rel = "BOTTOMLEFT", x = right, y = top } end
end
title:SetScript("OnDragStop", function()
	frame:StopMovingOrSizing()
	anchorTop(true)
end)
title:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:AddLine("Quests")
	GameTooltip:AddLine("Click a quest to follow it, right-click to open it. Click a group heading to fold it.", 1, 1, 1, true)
	GameTooltip:AddLine("Shift-drag here to move the tracker.", 0.7, 0.7, 0.7, true)
	GameTooltip:AddLine("Mouse wheel over the list scrolls it when it's too long for the screen.", 0.7, 0.7, 0.7, true)
	GameTooltip:Show()
end)
title:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- Black wash behind the list. + and - on the header step it by 20%.
local trackerBg = frame:CreateTexture(nil, "BACKGROUND")
trackerBg:SetAllPoints()
trackerBg:SetColorTexture(0, 0, 0, 1)
local function trackerBgAlpha()
	local n = tonumber(db().questTrackerBg) or 0
	n = math.floor(n * 5 + 0.5) / 5
	if n < 0 then n = 0 end
	if n > 1 then n = 1 end
	return n
end
local function applyTrackerBg()
	local n = trackerBgAlpha()
	trackerBg:SetAlpha(n)
	trackerBg:SetShown(n > 0)
end
local function opacityButton(text, x, delta)
	local b = CreateFrame("Button", nil, title)
	b:SetSize(16, 16)
	b:SetPoint("RIGHT", x, 0)
	b.label = font(b:CreateFontString(nil, "OVERLAY"), 14)
	b.label:SetPoint("CENTER")
	b.label:SetText(text)
	b.label:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
	b:SetScript("OnClick", function()
		local n = trackerBgAlpha() + delta
		if n < 0 then n = 0 end
		if n > 1 then n = 1 end
		db().questTrackerBg = n
		applyTrackerBg()
	end)
	b:SetScript("OnEnter", function(self)
		local n = math.floor(trackerBgAlpha() * 100 + 0.5)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine(delta > 0 and "Darker" or "Lighter")
		GameTooltip:AddLine("Black background, " .. n .. "%. Each click changes it by 20%.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end
opacityButton("+", -4, 0.2)
opacityButton("-", -22, -0.2)

---------------------------------------------------------------------------
-- The list scrolls: the tracker grows with its quests until it would run off
-- the bottom of the screen, then the mouse wheel scrolls it (a thin bar on
-- the right shows where you are). It stops at two-thirds of the screen by default;
-- /varuz questheight <pixels> sets another cap (0 = down to the bottom of the screen).
---------------------------------------------------------------------------
local TOP_GAP, BOTTOM_MARGIN, MIN_VIEW = 24, 40, 120
local scroll = CreateFrame("ScrollFrame", nil, frame)
scroll:SetPoint("TOPLEFT", 0, -TOP_GAP)
scroll:SetPoint("TOPRIGHT", 0, -TOP_GAP)
scroll:SetHeight(1)
local content = CreateFrame("Frame", nil, scroll)
content:SetSize(WIDTH, 1)
scroll:SetScrollChild(content)

local bar = scroll:CreateTexture(nil, "OVERLAY")
bar:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.45)
bar:SetWidth(2)
bar:Hide()

local function maxScroll() return math.max(0, content:GetHeight() - scroll:GetHeight()) end
local function updateBar()
	local view, total = scroll:GetHeight(), content:GetHeight()
	if total <= view + 1 then bar:Hide() return end
	local h = math.max(16, view * view / total)
	local pos = (view - h) * (scroll:GetVerticalScroll() / maxScroll())
	bar:ClearAllPoints()
	bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", -1, -pos)
	bar:SetHeight(h)
	bar:Show()
end
local function scrollTo(v)
	scroll:SetVerticalScroll(math.max(0, math.min(maxScroll(), v)))
	updateBar()
end
scroll:EnableMouseWheel(true)
scroll:SetScript("OnMouseWheel", function(_, delta) scrollTo(scroll:GetVerticalScroll() - delta * 40) end)

-- How tall the list may be: down to near the bottom of the screen, or less.
local function viewLimit()
	local top = frame:GetTop()
	local room = top and (top - TOP_GAP - BOTTOM_MARGIN) or 500
	-- questTrackerMaxHeight: pixels; -1 = down to the bottom of the screen; unset = two-thirds of it
	local cap = tonumber(db().questTrackerMaxHeight)
	if not cap or cap == 0 then cap = math.floor((UIParent:GetHeight() or 900) * 2 / 3) end
	if cap > 0 then room = math.min(room, cap) end
	return math.max(MIN_VIEW, room)
end

local function place()
	local p = db().questTrackerPos
	frame:ClearAllPoints()
	if p then
		frame:SetPoint(p.point, UIParent, p.rel or p.point, p.x, p.y)
		-- a position saved by an older version (bottom/centre anchor): hold it by its top from now on
		if not (p.point == "TOPRIGHT" and p.rel == "BOTTOMLEFT") then anchorTop(true) end
	else
		frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -40, -300)
	end
end

-- Row pools: group headings and quest rows (title + objective lines).
local heads, rows = {}, {}

local function folded(key) return (db().questFold or {})[key] end
local function setFold(key, v)
	db().questFold = db().questFold or {}
	db().questFold[key] = v and true or false
end

-- Each heading switches between nearest first and highest level first.
local SORT_NEXT = { dist = "high", high = "dist" }
-- (small game icons, not "•" "↓" "↑": the game's font has none of those and draws an empty box)
local SORT_MARK = {
	dist = "|TInterface\\COMMON\\Indicator-Gray:12:12|t",
	high = "|TInterface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up:14:14|t",
}
local SORT_TIP = { dist = "Nearest first", high = "Highest level first" }
local SORT_NEXT_TIP = { dist = "Click for highest level", high = "Click for nearest" }
local function sortMode(key)
	local v = (db().questLevelSort or {})[key]
	if v == "high" then return v end
	return "dist" -- (also the old "lowest level first")
end
local function setSortMode(key, mode)
	db().questLevelSort = db().questLevelSort or {}
	db().questLevelSort[key] = mode
end

local refresh -- forward

local function headRow(i)
	local h = heads[i]
	if h then return h end
	h = CreateFrame("Button", nil, content)
	h.sort = CreateFrame("Button", nil, h)
	h.sort:SetSize(16, 16)
	h.sort:SetPoint("RIGHT", -2, 0)
	h.sort:RegisterForClicks("LeftButtonUp")
	h.sort.label = font(h.sort:CreateFontString(nil, "OVERLAY"), 12)
	h.sort.label:SetPoint("CENTER")
	h.sort.label:SetTextColor(1, 0.9, 0.55)
	h.sort:SetScript("OnClick", function(self)
		local key = self:GetParent().key
		setSortMode(key, SORT_NEXT[sortMode(key)])
		refresh()
	end)
	h.sort:SetScript("OnEnter", function(self)
		local mode = sortMode(self:GetParent().key)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(SORT_TIP[mode], 1, 0.9, 0.55)
		GameTooltip:AddLine(SORT_NEXT_TIP[mode], 0.8, 0.8, 0.8)
		GameTooltip:Show()
	end)
	h.sort:SetScript("OnLeave", function() GameTooltip:Hide() end)
	h.text = font(h:CreateFontString(nil, "OVERLAY"), 12)
	h.text:SetPoint("LEFT", 6, 0)
	h.text:SetPoint("RIGHT", h.sort, "LEFT", -2, 0)
	h.text:SetJustifyH("LEFT")
	h.text:SetWordWrap(false)
	h:SetScript("OnClick", function(self) setFold(self.key, not folded(self.key)) refresh() end)
	heads[i] = h
	return h
end

---------------------------------------------------------------------------
-- Clicking a quest does what the game's own "..." quest button does: it
-- makes that quest the one the game follows (highlighted on the map, and
-- shown by the game's navigation). Clicking it again lets go.
-- Right-click opens it in the quest log.
---------------------------------------------------------------------------
local function trackedQuest()
	local id = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and safe(C_SuperTrack.GetSuperTrackedQuestID)
	return plain(id)
end

local function toggleTrack(q)
	if not (C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID) then return end
	if trackedQuest() == q.questID then
		pcall(C_SuperTrack.SetSuperTrackedQuestID, 0)
	else
		if C_QuestLog.SetSelectedQuest then pcall(C_QuestLog.SetSelectedQuest, q.questID) end
		pcall(C_SuperTrack.SetSuperTrackedQuestID, q.questID)
	end
	if PlaySound and SOUNDKIT and SOUNDKIT.UI_MAP_WAYPOINT_SUPER_TRACK_ON then
		PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_SUPER_TRACK_ON)
	end
	refresh()
end

-- The same link the quest log copies. Prefer the game's own link, and build
-- one only if that call doesn't know this client.
local function questLink(q)
	local id = plain(q.questID)
	if type(id) ~= "number" then return end
	local index = plain(q.index)
	if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
		local got = plain(safe(C_QuestLog.GetLogIndexForQuestID, id))
		if type(got) == "number" then index = got end
	end
	local function matches(link)
		return type(link) == "string" and link:find("|Hquest:" .. id .. ":", 1, true) ~= nil
	end
	if GetQuestLink then
		local byID = plain(safe(GetQuestLink, id))
		if matches(byID) then return byID end
		if type(index) == "number" then
			local byIndex = plain(safe(GetQuestLink, index))
			if matches(byIndex) then return byIndex end
		end
	end
	local title = plain(q.title)
	if type(title) ~= "string" or title == "" then return end
	local level = plain(q.level)
	if type(level) ~= "number" then level = 0 end
	local hex = "ffffff00"
	if level > 0 and GetQuestDifficultyColor then
		local c = safe(GetQuestDifficultyColor, level)
		local r = type(c) == "table" and plain(c.r)
		local g = type(c) == "table" and plain(c.g)
		local b = type(c) == "table" and plain(c.b)
		if type(r) == "number" and type(g) == "number" and type(b) == "number" then
			hex = format("ff%02x%02x%02x", r * 255, g * 255, b * 255)
		end
	end
	return format("|c%s|Hquest:%d:%d|h[%s]|h|r", hex, id, level, title)
end

local function linkQuest(q)
	local link = questLink(q)
	if not link then return end
	if ChatEdit_InsertLink and plain(safe(ChatEdit_InsertLink, link)) then return end
	if ChatFrame_OpenChat then ChatFrame_OpenChat(link) end
end

local function openInLog(q)
	-- Several ways, as clients differ; stop at the first that opens the log.
	local function logOpen()
		local f = _G.QuestLogFrame or _G.QuestLogExFrame
		if f and f:IsShown() then return true end
		local w = _G.WorldMapFrame
		return w and w:IsShown() and _G.QuestMapFrame and _G.QuestMapFrame:IsShown() or false
	end
	-- The quest's place in the log now (it moves as quests come and go).
	local index = q.index
	if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
		index = ns.safe(C_QuestLog.GetLogIndexForQuestID, q.questID) or index
	end
	-- Classic-style quest log: select the quest, then show the log.
	local f = _G.QuestLogFrame
	if f and SelectQuestLogEntry then
		pcall(SelectQuestLogEntry, index)
		if not f:IsShown() then
			if ShowUIPanel then pcall(ShowUIPanel, f) end
			if not f:IsShown() and ToggleQuestLog then pcall(ToggleQuestLog) end
		end
		if _G.QuestLog_SetSelection then pcall(_G.QuestLog_SetSelection, index) end
		if _G.QuestLog_Update then pcall(_G.QuestLog_Update) end
		if logOpen() then return end
	end
	if _G.QuestLog_OpenToQuest then
		pcall(_G.QuestLog_OpenToQuest, index)
		if logOpen() then return end
		pcall(_G.QuestLog_OpenToQuest, q.questID)
		if logOpen() then return end
	end
	-- Newer quest log on the map.
	if _G.QuestMapFrame_OpenToQuestDetails then
		pcall(_G.QuestMapFrame_OpenToQuestDetails, q.questID)
		if logOpen() then return end
	end
	if _G.OpenQuestLog then pcall(_G.OpenQuestLog, q.questID) end
end

-- Quests you can look for a group for (world bosses, group quests): the game's own
-- eye button and its own click, so the search runs as if from the game's tracker.
-- (Adding a click handler here would make the group finder distrust it.)
local function groupQuest(q)
	if q.ready or (q.questID or 0) <= 0 or not (C_LFGList and C_LFGList.CanCreateQuestGroup) then return false end
	return plain(safe(C_LFGList.CanCreateQuestGroup, q.questID)) == true
end
local function groupButton(r)
	if r.group == nil then
		local ok, b = pcall(CreateFrame, "Button", nil, r, "QuestObjectiveFindGroupButtonTemplate")
		r.group = ok and b or false
	end
	return r.group or nil
end

local function questRow(i)
	local r = rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, content)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	-- Soft gold band behind the quest the game is following.
	r.sel = r:CreateTexture(nil, "BACKGROUND")
	r.sel:SetPoint("TOPLEFT", 2, 1)
	r.sel:SetPoint("BOTTOMRIGHT", -2, 1)
	r.sel:SetColorTexture(1, 0.82, 0, 0.14)
	r.sel:Hide()
	r.selBar = r:CreateTexture(nil, "ARTWORK")
	r.selBar:SetPoint("TOPLEFT", 2, 1)
	r.selBar:SetPoint("BOTTOMLEFT", 2, 1)
	r.selBar:SetWidth(2)
	r.selBar:SetColorTexture(1, 0.82, 0, 0.9)
	r.selBar:Hide()
	-- Level badge: a small box in the difficulty color with the level in it.
	r.badge = r:CreateTexture(nil, "ARTWORK")
	r.badge:SetSize(20, 13)
	r.badge:SetPoint("TOPLEFT", 10, 0)
	r.badgeText = font(r:CreateFontString(nil, "OVERLAY"), 10)
	r.badgeText:SetPoint("CENTER", r.badge, "CENTER", 0, 0)
	r.badgeText:SetTextColor(1, 1, 1)
	r.title = font(r:CreateFontString(nil, "OVERLAY"), 13)
	r.title:SetPoint("TOPLEFT", r.badge, "TOPRIGHT", 5, 0)
	r.title:SetPoint("RIGHT", -6, 0)
	r.title:SetJustifyH("LEFT")
	r.title:SetWordWrap(false)
	r.title:SetTextColor(1, 1, 1)
	r.lines = {}
	-- "Turn in" for quests the game lets you complete from here
	r.turnIn = CreateFrame("Button", nil, r)
	r.turnIn:SetSize(58, 16)
	r.turnIn.bg = r.turnIn:CreateTexture(nil, "BACKGROUND")
	r.turnIn.bg:SetAllPoints()
	r.turnIn.bg:SetColorTexture(0.15, 0.45, 0.15, 0.85)
	r.turnIn.text = font(r.turnIn:CreateFontString(nil, "OVERLAY"), 11)
	r.turnIn.text:SetPoint("CENTER")
	r.turnIn.text:SetText("Turn in")
	r.turnIn:SetScript("OnClick", function(self)
		local q = self:GetParent().quest
		if q and q.questID then turnIn(q.questID) end
	end)
	r.turnIn:SetScript("OnEnter", function(self)
		self.bg:SetColorTexture(0.2, 0.6, 0.2, 1)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine("Complete this quest now (no need to go back)", 0.4, 1, 0.4)
		GameTooltip:Show()
	end)
	r.turnIn:SetScript("OnLeave", function(self) self.bg:SetColorTexture(0.15, 0.45, 0.15, 0.85) GameTooltip:Hide() end)
	r.turnIn:Hide()
	r:SetScript("OnClick", function(self, button)
		local q = self.quest
		if not q or (q.questID or 0) < 0 then return end -- (an outdoor scenario step: not a quest)
		if button == "RightButton" then openInLog(q)
		elseif IsShiftKeyDown() then linkQuest(q)
		elseif q.ready and q.auto then turnIn(q.questID)
		else toggleTrack(q) end
	end)
	r:SetScript("OnEnter", function(self)
		self.title:SetAlpha(0.75)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine(self.quest and self.quest.title or "Quest")
		if self.quest and self.quest.elite then GameTooltip:AddLine("Elite quest: a group is suggested", 1, 0.82, 0) end
		if self.quest and self.quest.task then
			GameTooltip:AddLine(self.quest.task == "WQ" and (self.quest.watched and "World quest (watched)" or "World quest: you're in its area") or "Bonus objective: you're in its area", 0.4, 0.75, 1)
		end
		if self.quest and self.quest.ready and self.quest.auto then GameTooltip:AddLine("Click: complete it here (no need to go back).", 0.4, 1, 0.4, true) end
		GameTooltip:AddLine("Click: follow this quest (map highlight). Click again to stop.", 1, 1, 1, true)
		GameTooltip:AddLine("Shift-click: paste it into chat.", 1, 1, 1, true)
		GameTooltip:AddLine("Right-click: open it in the quest log.", 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function(self) self.title:SetAlpha(1) GameTooltip:Hide() end)
	rows[i] = r
	return r
end

local function lineOf(r, j)
	local fs = r.lines[j]
	if fs then return fs end
	fs = font(r:CreateFontString(nil, "OVERLAY"), 11)
	fs:SetJustifyH("LEFT")
	fs:SetTextColor(0.8, 0.8, 0.8)
	r.lines[j] = fs
	return fs
end

local function levelColor(level)
	local c = level and GetQuestDifficultyColor and GetQuestDifficultyColor(level)
	if c then return c.r, c.g, c.b end
	return 1, 0.82, 0
end

local GROUPS = {
	{ key = "area", label = "World quests & bonus", color = { 0.4, 0.75, 1 } },
	{ key = "here", label = "This zone", color = { 1, 0.82, 0 } },
	{ key = "other", label = "Other zones", color = { 0.7, 0.7, 0.7 }, foldByDefault = true },
}

refresh = function()
	if not on() then frame:Hide() return end
	local groups, total, tasks = readLog()
	for _, g in ipairs(GROUPS) do
		local mode = sortMode(g.key)
		if mode == "dist" then
			table.sort(groups[g.key], function(a, b)
				if a.dist and b.dist then return a.dist < b.dist end
				if a.dist or b.dist then return a.dist ~= nil end
				local al, bl = questLevel(a), questLevel(b)
				if al and bl and al ~= bl then return al < bl end
				if type(a.title) == "string" and type(b.title) == "string" then return a.title < b.title end
				return false
			end)
		else
			table.sort(groups[g.key], byLevel(mode == "high"))
		end
	end
	local tracked = trackedQuest() -- the quest the game is following
	title.count:SetFormattedText("%d/%d", total, (C_QuestLog.GetMaxNumQuestsCanAccept and plain(safe(C_QuestLog.GetMaxNumQuestsCanAccept))) or 35)
	local y = 0 -- (from the top of the scrolling list)
	local hi, ri = 0, 0
	for _, g in ipairs(GROUPS) do
		local list = groups[g.key]
		if #list > 0 then
			hi = hi + 1
			local h = headRow(hi)
			h.key = g.key
			local isFolded = folded(g.key)
			if isFolded == nil then isFolded = g.foldByDefault or false end
			h.text:SetFormattedText("%s %s (%d)", isFolded and "+" or "-", g.label, #list)
			h.text:SetTextColor(g.color[1], g.color[2], g.color[3])
			local mode = sortMode(g.key)
			h.sort:SetSize(Q(16), Q(16))
			h.sort.label:SetText(SORT_MARK[mode])
			h.sort:Show()
			h.text:SetPoint("LEFT", 6, 0)
			h.sort:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:AddLine(SORT_TIP[mode], 1, 0.9, 0.55)
				GameTooltip:AddLine(SORT_NEXT_TIP[mode], 0.8, 0.8, 0.8)
				GameTooltip:Show()
			end)
			h:SetHeight(Q(18))
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
			h:SetPoint("RIGHT", content, "RIGHT")
			h:SetScript("OnClick", function()
				local cur = folded(g.key)
				if cur == nil then cur = g.foldByDefault or false end
				setFold(g.key, not cur)
				refresh()
			end)
			h:Show()
			y = y - Q(18)
			local function drawQuest(q)
					ri = ri + 1
					local r = questRow(ri)
					r.quest = q
					local isTracked = tracked == q.questID
					r.sel:SetShown(isTracked)
					r.selBar:SetShown(isTracked)
					if q.task then
						-- world quest / bonus objective: a blue tag instead of a level
						r.badge:SetColorTexture(0.15, 0.4, 0.75, 0.9)
						r.badgeText:SetText(q.task == "WQ" and "WQ" or "B")
						r.badge:SetSize(Q(20), Q(13))
					else
						local lr, lg, lb = levelColor(q.level)
						r.badge:SetColorTexture(lr * 0.75, lg * 0.75, lb * 0.75, 0.9)
						-- elite (group) quests: "30+", as the game writes it
						r.badgeText:SetText((q.level and tostring(q.level) or "?") .. (q.elite and "+" or ""))
						r.badge:SetSize(Q(q.elite and 25 or 20), Q(13))
					end
					local left = timeText(q.timeLeft)
					local extra = left and ("  |cff9aa1ad" .. left .. "|r") or ""
					r.title:SetText(q.title .. extra)
					local ly, shown, lineH = -Q(15), 0, Q(12)
					-- A fixed width, so a long objective wraps and its real height is known.
					local lineW = Q(WIDTH) - 4 - (Q(20) + 16) - 4
					local eye = groupQuest(q) and groupButton(r)
					local eyeW = eye and Q(22) or 0
					if eye then
						eye:SetAttribute("questID", q.questID)
						eye:SetSize(eyeW, eyeW)
						if eye.Icon then eye.Icon:SetSize(Q(11), Q(11)) end
						eye:ClearAllPoints()
						eye:SetPoint("TOPRIGHT", r, "TOPRIGHT", -6, 1)
						eye:Show()
						lineW = lineW - eyeW - 6
					elseif r.group then r.group:Hide() end
					r.title:SetPoint("RIGHT", eye and -(eyeW + 10) or -6, 0)
					for _, o in ipairs(q.objectives) do
						if not o.done and not q.ready then
							shown = shown + 1
							local fs = lineOf(r, shown)
							fs:ClearAllPoints()
							fs:SetPoint("TOPLEFT", r, "TOPLEFT", Q(20) + 16, ly)
							fs:SetWidth(lineW)
							fs:SetText("- " .. o.text)
							fs:Show()
							ly = ly - math.max(lineH, math.ceil(fs:GetStringHeight()) + 1)
						end
					end
					if q.ready and q.questID and q.questID > 0 then
						-- finished: one green line instead of the objectives
						shown = shown + 1
						local fs = lineOf(r, shown)
						fs:ClearAllPoints()
						fs:SetPoint("TOPLEFT", r, "TOPLEFT", Q(20) + 16, ly)
						fs:SetWidth(lineW)
						fs:SetText("|cff66ff66- Ready to turn in|r")
						fs:Show()
						if q.auto then
							r.turnIn:ClearAllPoints()
							r.turnIn:SetPoint("TOPRIGHT", r, "TOPRIGHT", -8, ly + 2)
							r.turnIn:Show()
						end
						ly = ly - math.max(lineH, q.auto and 18 or 0)
					end
					if not (q.ready and q.auto) then r.turnIn:Hide() end
					for j = shown + 1, #r.lines do r.lines[j]:Hide() end
					local height = math.max(-ly + 4, eye and eyeW + 3 or 0)
					r:SetHeight(height)
					r:ClearAllPoints()
					r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
					r:SetPoint("RIGHT", content, "RIGHT", -4, 0) -- (room for the scroll bar)
					r:Show()
					y = y - height
			end
			if not isFolded and g.key == "other" then
				-- one heading per zone, zones in the order of their first quest
				local zones, byZone = {}, {}
				for _, q in ipairs(list) do
					local z = q.zone or "Other"
					if not byZone[z] then byZone[z] = {} zones[#zones + 1] = z end
					local zl = byZone[z]
					zl[#zl + 1] = q
				end
				for _, z in ipairs(zones) do
					local key = "zone:" .. z
					hi = hi + 1
					local zh = headRow(hi)
					zh.key = key
					local zFolded = folded(key) and true or false
					zh.text:SetFormattedText("%s %s (%d)", zFolded and "+" or "-", z, #byZone[z])
					zh.text:SetTextColor(0.85, 0.78, 0.55)
					zh.text:SetPoint("LEFT", 14, 0)
					zh.sort:Hide()
					zh:SetHeight(Q(16))
					zh:ClearAllPoints()
					zh:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
					zh:SetPoint("RIGHT", content, "RIGHT")
					zh:SetScript("OnClick", function() setFold(key, not folded(key)) refresh() end)
					zh:Show()
					y = y - Q(16)
					if not zFolded then
						for _, q in ipairs(byZone[z]) do drawQuest(q) end
					end
				end
			elseif not isFolded then
				for _, q in ipairs(list) do drawQuest(q) end
			end
			y = y - 4
		end
	end
	for i = hi + 1, #heads do heads[i]:Hide() end
	for i = ri + 1, #rows do rows[i]:Hide() end
	local listH = math.max(1, -y)
	content:SetHeight(listH)
	local view = math.min(listH, viewLimit())
	scroll:SetHeight(view)
	frame:SetHeight(TOP_GAP + view + 4)
	scrollTo(scroll:GetVerticalScroll()) -- (keep the place, within the new length)
	frame:SetShown(total + tasks > 0)
	ns.QuestTrackerAfterRefresh(rows, ri)
end
-- timed for /varuz perf
if ns.PerfWrap then refresh = ns.PerfWrap("Quest list refresh", refresh) end

---------------------------------------------------------------------------
-- Text size: the fonts, then everything sized from them.
local function applyFonts()
	scale = fontSize() / BASE_FONT
	for size, fo in pairs(fontObjs) do
		local src = _G[FONTS[size] or "GameFontHighlight"]
		local path, _, flags = src and src:GetFont()
		if path then fo:SetFont(path, Q(size), flags or "") end
	end
	title:SetHeight(Q(20))
	TOP_GAP = Q(20) + 4
	scroll:SetPoint("TOPLEFT", 0, -TOP_GAP)
	scroll:SetPoint("TOPRIGHT", 0, -TOP_GAP)
	frame:SetWidth(Q(WIDTH))
	content:SetWidth(Q(WIDTH))
end

---------------------------------------------------------------------------
-- In combat the tracker dims to 30% (mouse over it to read it), and comes
-- back 3 seconds after the fight.
---------------------------------------------------------------------------
-- Moved: the room below it changed, so fit the list again.
title:HookScript("OnDragStop", function() refresh() end)

local FIGHT_ALPHA, AFTER = 0.3, 3
local lastFight, alpha = 0, 1
local settled, idle = false, 0
frame:SetScript("OnUpdate", function(self, elapsed)
	-- Nothing fading: look again 10 times a second, not every frame.
	if settled then
		idle = idle + elapsed
		if idle < 0.1 then return end
		idle = 0
	end
	if UnitAffectingCombat("player") then lastFight = GetTime() end
	local goal = (GetTime() - lastFight < AFTER and not self:IsMouseOver()) and FIGHT_ALPHA or 1
	settled = alpha == goal
	if settled then return end
	-- Dim gently, come back quickly.
	local step = elapsed * (goal > alpha and 5 or 2)
	alpha = goal > alpha and math.min(goal, alpha + step) or math.max(goal, alpha - step)
	self:SetAlpha(alpha)
end)

---------------------------------------------------------------------------
-- The game's own tracker keeps only its scenario sections; the rest step aside while this one is on (they come back after a /reload
-- once it's off).
---------------------------------------------------------------------------
local removed = {}
local function hideBlizzard()
	if InCombatLockdown() or not on() then return end
	local otf = _G.ObjectiveTrackerFrame
	if not (otf and otf.RemoveModule) then return end
	-- Only this list shows quest things: every section of the game's tracker
	-- goes except dungeon/delve/scenario objectives (this list doesn't show
	-- those), so outside a scenario the game's tracker is empty and draws nothing.
	for _, name in ipairs({ "QuestObjectiveTracker", "CampaignQuestObjectiveTracker",
		"WorldQuestObjectiveTracker", "BonusObjectiveTracker", "AchievementObjectiveTracker",
		"ProfessionsRecipeTracker", "MonthlyActivitiesObjectiveTracker", "AdventureObjectiveTracker",
		"InitiativeTasksObjectiveTracker" }) do
		local m = _G[name]
		if m and not removed[name] and (not otf.HasModule or otf:HasModule(m)) then
			if pcall(otf.RemoveModule, otf, m) then
				removed[name] = true
				if m.Hide then pcall(m.Hide, m) end
			end
		end
	end
end

local pending = false
local function refreshSoon()
	if pending then return end
	pending = true
	C_Timer.After(0.2, function() pending = false refresh() end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, arg1)
	if event == "QUEST_AUTOCOMPLETE" and type(arg1) == "number" then remoteDone[arg1] = true end
	if event == "QUEST_TURNED_IN" and type(arg1) == "number" then remoteDone[arg1] = nil end
	if event == "PLAYER_LOGIN" then
		applyFonts()
		applyTrackerBg()
		if not on() then return end
		place()
		for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE", "UNIT_QUEST_LOG_CHANGED", "ZONE_CHANGED_NEW_AREA",
			"ZONE_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_LEVEL_UP", "SUPER_TRACKING_CHANGED",
			"QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "WORLD_QUEST_COMPLETED_BY_SPELL", "TASK_PROGRESS_UPDATE",
			"QUEST_AUTOCOMPLETE", "EDIT_MODE_LAYOUTS_UPDATED", "SCENARIO_CRITERIA_UPDATE", "SCENARIO_UPDATE" }) do
			pcall(ev.RegisterEvent, ev, e)
		end
		-- Re-sort as you move, so two quests of the same level stay nearest-first.
		C_Timer.NewTicker(3, function() if on() and not UnitAffectingCombat("player") then refresh() end end)
		hideBlizzard()
		refreshSoon()
		return
	end
	if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then hideBlizzard() end
	refreshSoon()
end)

ns.OnFeatureChanged(function(key)
	if key ~= "questTracker" then return end
	if on() then place() applyTrackerBg() hideBlizzard() refresh()
	else
		frame:Hide()
		-- the game's tracker back as it was (its sections return after a /reload)
		local otf = _G.ObjectiveTrackerFrame
		if otf then otf:SetAlpha(1) if not InCombatLockdown() then otf:Show() end end
	end
end)

---------------------------------------------------------------------------
-- Quest items: a click button to the left of the quest (as the game's own
-- tracker has). They're secure buttons, so they are set up only out of a
-- fight; in a fight they keep following their quest rows.
---------------------------------------------------------------------------
local itemButtons = {}
local function itemButton(i)
	local b = itemButtons[i]
	if b then return b end
	b = CreateFrame("Button", "VaruzForeverQuestItem" .. i, UIParent, "SecureActionButtonTemplate")
	b:SetSize(22, 22)
	b:SetFrameStrata("MEDIUM")
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("type", "item")
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.edge = b:CreateTexture(nil, "BACKGROUND")
	b.edge:SetPoint("TOPLEFT", -1, 1)
	b.edge:SetPoint("BOTTOMRIGHT", 1, -1)
	b.edge:SetColorTexture(0, 0, 0, 0.9)
	b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	b.count:SetPoint("BOTTOMRIGHT", -1, 1)
	b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	b.cd:SetAllPoints()
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:SetScript("OnEnter", function(self)
		if not self.link then return end
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	itemButtons[i] = b
	return b
end

local function paintCooldown(b)
	if not (b.logIndex and GetQuestLogSpecialItemCooldown) then return end
	local start, dur, enable = safe(GetQuestLogSpecialItemCooldown, b.logIndex)
	start, dur, enable = plain(start), plain(dur), plain(enable)
	if type(start) == "number" and type(dur) == "number" and dur > 0 and enable ~= 0 then
		b.cd:SetCooldown(start, dur)
	else
		b.cd:Clear()
	end
end

local function layoutItems(list, n)
	if InCombatLockdown() then
		for _, b in ipairs(itemButtons) do if b:IsShown() then paintCooldown(b) end end
		return
	end
	local k = 0
	if on() and frame:IsShown() and GetQuestLogSpecialItemInfo then
		local top, bottom = scroll:GetTop(), scroll:GetBottom()
		for i = 1, n do
			local r = list[i]
			local q = r and r.quest
			local index = q and C_QuestLog.GetLogIndexForQuestID and plain(safe(C_QuestLog.GetLogIndexForQuestID, q.questID))
			if type(index) == "number" and r:IsShown() then
				local link, tex, charges, showDone = safe(GetQuestLogSpecialItemInfo, index)
				link, tex, charges, showDone = plain(link), plain(tex), plain(charges), plain(showDone)
				local rt = r:GetTop()
				-- only rows scrolled into view (the button isn't clipped by the list)
				local visible = rt and top and bottom and rt <= top + 1 and rt - 22 >= bottom - 1
				if type(link) == "string" and (not q.ready or showDone) and visible then
					k = k + 1
					local b = itemButton(k)
					b.link, b.logIndex = link, index
					b:SetAttribute("item", link)
					b.icon:SetTexture(tex)
					b.count:SetText((type(charges) == "number" and charges > 1) and charges or "")
					b:ClearAllPoints()
					b:SetPoint("TOPRIGHT", r, "TOPLEFT", -3, 2)
					paintCooldown(b)
					b:Show()
				end
			end
		end
	end
	for i = k + 1, #itemButtons do
		itemButtons[i]:Hide()
		itemButtons[i].link = nil
	end
end

---------------------------------------------------------------------------
-- The game's own tracker. In the open world this list is the only quest
-- display: the game's tracker is hidden (and kept invisible if the game
-- shows it again). Inside a dungeon, delve, raid or scenario instance it
-- comes back for the instance's objectives where the game keeps it, and
-- this list moves below it (anchored to the bottom of its contents, so it
-- follows as the objectives grow). Moving the game's tracker instead fought
-- Edit Mode: it sizes and places itself from its own anchor.
---------------------------------------------------------------------------
local function blizzardWanted()
	local inInstance, kind = IsInInstance()
	return inInstance and (kind == "party" or kind == "raid" or kind == "scenario") or false
end

-- The game's tracker back under the game's control (an older version
-- anchored it to this list; anchoring this list to it then would be a loop).
local function releaseBlizzard(otf)
	local _, rel = otf:GetPoint(1)
	if rel ~= frame then return end
	otf:ClearAllPoints()
	if otf.ApplySystemAnchor then pcall(otf.ApplySystemAnchor, otf) end
	if ManageFramePositions then pcall(ManageFramePositions) end
end

local listBelow = false -- this list is sitting under the game's tracker
local function dockBlizzard()
	local otf = _G.ObjectiveTrackerFrame
	if not otf or not on() then return end
	if not blizzardWanted() then
		-- alpha is never blocked in a fight; Hide is, so only out of one
		otf:SetAlpha(0)
		if not InCombatLockdown() then
			if otf:IsShown() then otf:Hide() end
			if listBelow then listBelow = false place() refreshSoon() end
		end
		return
	end
	otf:SetAlpha(1)
	if InCombatLockdown() then return end
	if not otf:IsShown() then otf:Show() end
	releaseBlizzard(otf)
	-- its background ends where its last section ends
	local under = otf.NineSlice or otf
	local _, rel = frame:GetPoint(1)
	if listBelow and rel == under then return end
	listBelow = true
	frame:ClearAllPoints()
	frame:SetPoint("TOPRIGHT", under, "BOTTOMRIGHT", 0, -4)
	refreshSoon() -- (its height limit depends on where it now starts)
end
-- entering or leaving an instance, and after a fight (Hide waits for that)
local dockEv = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "SCENARIO_UPDATE" }) do
	pcall(dockEv.RegisterEvent, dockEv, e)
end
dockEv:SetScript("OnEvent", function(_, event)
	C_Timer.After(0.2, dockBlizzard)
	if event == "PLAYER_ENTERING_WORLD" then refreshSoon() end
end)
-- if the game shows it again in the open world, it stays invisible (and is
-- hidden on the next frame, out of a fight)
local hookedShow = false
local function hookShow()
	local otf = _G.ObjectiveTrackerFrame
	if hookedShow or not otf then return end
	hookedShow = true
	otf:HookScript("OnShow", function(self)
		if on() and not blizzardWanted() then
			self:SetAlpha(0)
			C_Timer.After(0, function() if not InCombatLockdown() and not blizzardWanted() and on() then self:Hide() end end)
		end
	end)
end

function ns.QuestTrackerAfterRefresh(list, n)
	layoutItems(list, n)
	hookShow()
	dockBlizzard()
end
-- item cooldowns, without re-laying out the whole list
local cdWatch = CreateFrame("Frame")
cdWatch:RegisterEvent("BAG_UPDATE_COOLDOWN")
cdWatch:SetScript("OnEvent", function() for _, b in ipairs(itemButtons) do if b:IsShown() then paintCooldown(b) end end end)
scroll:HookScript("OnVerticalScroll", function() if not InCombatLockdown() then layoutItems(rows, #rows) end end)

ns.QuestTracker = {
	-- The /varuz window's text size slider.
	GetFontSize = fontSize,
	SetFontSize = function(size)
		db().questTrackerFont = (size ~= BASE_FONT) and size or nil
		applyFonts()
		if on() then refresh() end
	end,
	-- /varuz questheight <pixels>: the tallest the list gets before it scrolls (0 = down to the screen's bottom).
	SetMaxHeight = function(px)
		if not px then
			local cap = tonumber(db().questTrackerMaxHeight)
			print(P .. "quest list height: " .. ((cap and cap > 0) and (cap .. " pixels")
				or (cap and cap < 0) and "down to the bottom of the screen" or "two-thirds of the screen (default)")
				.. ". /varuz questheight <pixels> to change it (0 = to the bottom of the screen)")
			return
		end
		db().questTrackerMaxHeight = px > 0 and px or -1
		refresh()
		print(P .. "quest list " .. (px > 0 and ("now scrolls past " .. px .. " pixels") or "now runs to the bottom of the screen"))
	end,
	ResetPosition = function()
		db().questTrackerPos = nil
		place()
		refresh()
		print(P .. "quest tracker moved back to its default spot")
	end,
}
