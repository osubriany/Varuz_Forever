-- Loot feed and fast loot.
--
-- Loot feed: what you just looted shows beside your character as a short
-- stack of lines ("+3 Runecloth (47)", the bracket being how many are now in
-- your bags), each sliding and fading in, staying a few seconds and fading
-- out. The same item looted again while its line is up adds to that line.
-- Quest items are gold with a "!" and their progress (4/10, then "10/10 Done"
-- in green); an item that starts a quest gets the same "!"; gear that is an
-- upgrade for you gets a green arrow and its gain. Gray junk is small, dim
-- and quick; blue and better stay longer and chime, as do upgrades and a
-- finished quest objective. Shift-drag a line to move the stack.
-- It sits left of your character (the reminder icons are on the right), so
-- each line reads toward you: the icon is on the right, nearest you.
--
-- Fast loot: when a loot window opens, everything is taken at once, so the
-- window only flashes (or stays, when your bags are full or an item needs a
-- bind confirmation). Hold Shift (the game's auto loot key) while opening
-- to get the normal window instead. With full bags the game's "Inventory is
-- full" (one per item, each with a sound) becomes one message, and the feed
-- shows "Bags full - N left" with what stayed behind. That notice shows at
-- most once per 30 seconds; the loot window stays open so you can make room.

local _, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("LootFeed") -- timed under /varuz perf deep

local isSecret, safe = ns.isSecret, ns.safe

local function feedOn() return ns.F("lootFeed") end
local function fastOn() return ns.F("fastLoot") end

local FONT = "Fonts\\FRIZQT__.TTF"
local MAX_LINES = 6
local LINE_H = 24
local SLIDE = 14
local FADE_IN, HOLD, FADE_OUT = 0.25, 4, 1
local HOLD_JUNK, HOLD_GOOD, HOLD_NOTICE = 1.5, 7, 6
local NOTICE_QUIET = 30

local function plain(v)
	if v == nil or isSecret(v) then return nil end
	return v
end

local lastChime = 0
local function chime()
	local now = GetTime()
	if now - lastChime < 1 then return end
	lastChime = now
	local kit = SOUNDKIT and (SOUNDKIT.IG_QUEST_LIST_COMPLETE or SOUNDKIT.IG_BACKPACK_COIN_SELECT)
	if kit then pcall(PlaySound, kit, "SFX") end
end

local function bagCount(id)
	local get = (C_Item and C_Item.GetItemCount) or GetItemCount
	local n = get and safe(get, id)
	if isSecret(n) or type(n) ~= "number" then return nil end
	return n
end

---------------------------------------------------------------------------
-- The feed
---------------------------------------------------------------------------
local holder = CreateFrame("Frame", "VaruzForeverLootFeed", UIParent)
holder:SetSize(280, MAX_LINES * LINE_H)
holder:SetFrameStrata("MEDIUM")
holder:SetClampedToScreen(true)
holder:SetMovable(true)

local function place()
	holder:ClearAllPoints()
	local p = VaruzForeverDB and VaruzForeverDB.lootFeedPos
	if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" then
		holder:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", p.x, p.y)
	else
		holder:SetPoint("RIGHT", UIParent, "CENTER", -110, 40)
	end
end

local lines = {}   -- shown, oldest first
local spare = {}

local function savePos()
	holder:StopMovingOrSizing()
	local x, y = holder:GetRight(), holder:GetTop()
	if isSecret(x) or isSecret(y) or type(x) ~= "number" or type(y) ~= "number" then return end
	VaruzForeverDB = VaruzForeverDB or {}
	VaruzForeverDB.lootFeedPos = { x = x, y = y }
end

local function setFont(fs, size)
	if not fs:SetFont(FONT, size, "OUTLINE") then fs:SetFontObject("GameFontNormal") end
end

local function newLine()
	local l = table.remove(spare)
	if l then return l end
	l = CreateFrame("Frame", nil, holder)
	l:SetSize(280, LINE_H)
	l:EnableMouse(true)
	l:RegisterForDrag("LeftButton")
	l:SetScript("OnDragStart", function()
		if IsShiftKeyDown() and not InCombatLockdown() then holder:StartMoving() end
	end)
	l:SetScript("OnDragStop", savePos)
	l:SetScript("OnEnter", function(self)
		self.hover = true
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if self.link then pcall(GameTooltip.SetHyperlink, GameTooltip, self.link) end
		if self.left then GameTooltip:AddLine("Still in the loot window: your bags were full.", 1, 0.45, 0.4, true) end
		GameTooltip:AddLine("Shift-drag to move these lines.", 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	l:SetScript("OnLeave", function(self)
		GameTooltip:Hide()
		self.hover = false
	end)
	l.bg = l:CreateTexture(nil, "BACKGROUND")
	l.bg:SetPoint("TOPRIGHT", 0, -1)
	l.bg:SetPoint("BOTTOMRIGHT", 0, 1)
	l.bg:SetWidth(260)
	l.bg:SetColorTexture(1, 1, 1, 1)
	l.icon = l:CreateTexture(nil, "ARTWORK")
	l.icon:SetSize(20, 20)
	l.icon:SetPoint("RIGHT", -2, 0)
	l.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	l.badge = l:CreateTexture(nil, "OVERLAY")
	l.badge:SetSize(14, 14)
	l.badge:SetPoint("TOPRIGHT", l.icon, "TOPRIGHT", 5, 5)
	l.text = l:CreateFontString(nil, "OVERLAY")
	setFont(l.text, 14)
	l.text:SetPoint("RIGHT", l.icon, "LEFT", -6, 0)
	l.text:SetJustifyH("RIGHT")
	l.text:SetWordWrap(false)
	l.tag = l:CreateFontString(nil, "OVERLAY")
	setFont(l.tag, 11)
	l.tag:SetPoint("RIGHT", l.text, "LEFT", -6, 0)
	l.tag:SetJustifyH("RIGHT")
	return l
end

-- A line's resting spot; while it fades in it starts SLIDE nearer you.
local function anchor(l, slide)
	l:ClearAllPoints()
	l:SetPoint("TOPRIGHT", holder, "TOPRIGHT", slide or 0, l.baseY or 0)
end

local function layout()
	-- Newest at the bottom.
	for i, l in ipairs(lines) do
		l.baseY = -(i - 1) * LINE_H
		anchor(l, l.age < FADE_IN and SLIDE * (1 - l.age / FADE_IN) or 0)
	end
end

local function drop(l)
	for i, x in ipairs(lines) do
		if x == l then table.remove(lines, i) break end
	end
	l:Hide()
	l.link, l.id, l.count, l.left, l.notice = nil, nil, 0, nil, nil
	spare[#spare + 1] = l
	layout()
end

local function tick(l, dt)
	l.age = l.age + dt
	local hold = l.hold or HOLD
	local a
	if l.age < FADE_IN then
		a = l.age / FADE_IN
		anchor(l, SLIDE * (1 - a))
	elseif l.age < FADE_IN + hold or l.hover then
		a = 1
		if l.slid ~= true then
			l.slid = true
			anchor(l, 0)
		end
		if l.hover then l.age = math.min(l.age, FADE_IN + hold) end
	else
		a = 1 - (l.age - FADE_IN - hold) / FADE_OUT
	end
	if a <= 0 then drop(l) return end
	l:SetAlpha(a * (l.dim or 1))
end

-- Runs only while lines are up: off when the last one fades, on with a new one.
holder.feedTick = function(_, dt)
	for i = #lines, 1, -1 do
		local l = lines[i]
		if l then tick(l, dt) end
	end
	if #lines == 0 then holder:SetScript("OnUpdate", nil) end
end
-- (timed for /varuz perf)
if ns.PerfWrap then holder.feedTick = ns.PerfWrap("Loot feed", holder.feedTick) end

local function look(l, size, dim, bgAlpha)
	setFont(l.text, size)
	l.dim = dim
	l.icon:SetSize(size + 6, size + 6)
	if l.bg.SetGradient and CreateColor then
		l.bg:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, bgAlpha))
	else
		l.bg:SetColorTexture(0, 0, 0, bgAlpha * 0.6)
	end
end

-- A line enters: oldest goes when full, then it slides and fades in.
local function enter(l)
	if not holder:GetPoint() then place() end
	if #lines >= MAX_LINES then drop(lines[1]) end
	l.age, l.hover, l.slid = 0, false, false
	l:SetAlpha(0)
	l:Show()
	lines[#lines + 1] = l
	layout()
	if not holder:GetScript("OnUpdate") then holder:SetScript("OnUpdate", holder.feedTick) end
end

---------------------------------------------------------------------------
-- What an item is
---------------------------------------------------------------------------
local STARTS = ITEM_STARTS_QUEST or "This Item Begins a Quest"

local function startsQuest(link)
	if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return false end
	local data = safe(C_TooltipInfo.GetHyperlink, link)
	if type(data) ~= "table" or type(data.lines) ~= "table" then return false end
	for _, line in ipairs(data.lines) do
		local t = line.leftText
		if type(t) == "string" and not isSecret(t) and t == STARTS then return true end
	end
	return false
end

local function upgradeOf(link)
	local GA = GearAdvisorAPI
	if GA and GA.Compare then
		local r = safe(GA.Compare, link)
		if type(r) == "table" and r.kind == "upgrade" then
			local pct = plain(r.pct)
			return type(pct) == "number" and ("+" .. math.floor(pct + 0.5) .. "%") or "Upgrade"
		end
	end
	return nil
end

-- The quest objective that wants this item: have, need. Bags are read for
-- "have" (the quest log catches up a moment later).
local function objectives(questIndexOrID, useID)
	if useID then
		local list = C_QuestLog and C_QuestLog.GetQuestObjectives and safe(C_QuestLog.GetQuestObjectives, questIndexOrID)
		return type(list) == "table" and list or {}
	end
	local list = {}
	local n = GetNumQuestLeaderBoards and plain(safe(GetNumQuestLeaderBoards, questIndexOrID)) or 0
	for i = 1, n do
		local text, kind, done = safe(GetQuestLogLeaderBoard, i, questIndexOrID)
		list[#list + 1] = { text = text, type = kind, finished = done }
	end
	return list
end

local function questNeed(name, id)
	if type(name) ~= "string" then return nil end
	local useID = C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and C_QuestLog.GetQuestObjectives
	local count = useID and safe(C_QuestLog.GetNumQuestLogEntries) or (GetNumQuestLogEntries and safe(GetNumQuestLogEntries))
	count = plain(count)
	if type(count) ~= "number" then return nil end
	for i = 1, count do
		local key
		if useID then
			local info = safe(C_QuestLog.GetInfo, i)
			if type(info) == "table" and not plain(info.isHeader) then key = plain(info.questID) end
		else
			local _, _, _, isHeader = safe(GetQuestLogTitle, i)
			if not plain(isHeader) then key = i end
		end
		if key then
			for _, o in ipairs(objectives(key, useID)) do
				local text = plain(o.text)
				if type(text) == "string" and plain(o.type) == "item" and text:find(name, 1, true) then
					local need = plain(o.numRequired)
					local had = plain(o.numFulfilled)
					if type(need) ~= "number" then
						local a, b = text:match("(%d+)%s*/%s*(%d+)")
						had, need = tonumber(a), tonumber(b)
					end
					if type(need) == "number" and need > 0 then
						local have = bagCount(id) or had or 0
						return math.min(have, need), need
					end
				end
			end
		end
	end
	return nil
end

local function judge(l)
	local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	local name, _, quality, _, _, _, _, _, equipLoc, icon, _, classID = safe(getInfo, l.link)
	name, quality, equipLoc, icon, classID = plain(name), plain(quality), plain(equipLoc), plain(icon), plain(classID)
	l.icon:SetTexture(icon or (C_Item and C_Item.GetItemIconByID and plain(safe(C_Item.GetItemIconByID, l.id))) or 134400)
	local r, g, b = 1, 1, 1
	if type(quality) == "number" and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
		local c = ITEM_QUALITY_COLORS[quality]
		r, g, b = c.r, c.g, c.b
	end
	l.badge:Hide()
	l.tag:SetText("")
	local want = nil      -- chime once for this line
	local total = not l.left and bagCount(l.id) or nil
	local quest = classID == 12
	if l.left then
		l.tag:SetText("Not looted")
		l.tag:SetTextColor(1, 0.45, 0.4)
	elseif quest or startsQuest(l.link) then
		r, g, b = 1, 0.82, 0
		l.badge:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
		l.badge:Show()
		local have, need = nil, nil
		if quest then have, need = questNeed(name or l.linkName, l.id) end
		if have and need then
			total = nil
			if have >= need then
				l.tag:SetText(have .. "/" .. need .. " Done")
				l.tag:SetTextColor(0.2, 1, 0.3)
				if not l.wasDone then want = true end
				l.wasDone = true
			else
				l.tag:SetText(have .. "/" .. need)
				l.tag:SetTextColor(1, 0.82, 0)
			end
		else
			l.tag:SetText(quest and "Quest" or "Starts a quest")
			l.tag:SetTextColor(1, 0.82, 0)
		end
	elseif type(equipLoc) == "string" and equipLoc ~= "" then
		local up = upgradeOf(l.link)
		if up then
			l.badge:SetTexture("Interface\\Buttons\\UI-MicroStream-Green")
			l.badge:Show()
			l.tag:SetText(up == "Upgrade" and "Upgrade" or ("Upgrade " .. up))
			l.tag:SetTextColor(0.2, 1, 0.3)
			want = true
		end
	end
	-- Junk small and quick, blue and better longer (quest and upgrades too).
	if quality == 0 and not quest and not l.left then
		look(l, 12, 0.65, 0.3)
		l.hold = HOLD_JUNK
	else
		look(l, 14, 1, 0.55)
		local good = (type(quality) == "number" and quality >= 3) or want or l.wasDone
		l.hold = l.left and HOLD_NOTICE or (good and HOLD_GOOD or HOLD)
		if type(quality) == "number" and quality >= 3 and not l.left then want = true end
	end
	local label = name or l.linkName or "Item"
	local count = l.count > 1 and ("+" .. l.count .. " ") or (l.left and "" or "+")
	if l.left and l.count > 1 then count = l.count .. " " end
	local tail = total and total > l.count and (" |cff9a9a9a(" .. total .. ")|r") or ""
	l.text:SetText(count .. label .. tail)
	l.text:SetTextColor(r, g, b)
	if want and not l.chimed then
		l.chimed = true
		chime()
	end
	return name ~= nil
end

local function addItem(link, count, left)
	local id = tonumber(link:match("item:(%-?%d+)"))
	if not id then return end
	if not left then
		for _, l in ipairs(lines) do
			if l.id == id and not l.left then
				l.count = l.count + count
				l.age = math.max(math.min(l.age, FADE_IN), FADE_IN)
				judge(l)
				return
			end
		end
	end
	local l = newLine()
	l.link, l.id, l.count, l.left = link, id, count, left
	l.linkName = link:match("|h%[(.-)%]|h")
	l.chimed, l.wasDone, l.notice = false, false, nil
	local ready = judge(l)
	enter(l)
	if not ready then
		-- Item info not cached yet: try again shortly.
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		C_Timer.After(0.4, function() if l.id == id then judge(l) end end)
	end
end

local function show(link, count)
	if not feedOn() then return end
	addItem(link, count, false)
end

local function plainLine(icon, text, r, g, b, hold)
	local l = newLine()
	l.link, l.id, l.count, l.left, l.notice = nil, nil, 0, nil, true
	l.icon:SetTexture(icon)
	l.badge:Hide()
	l.tag:SetText("")
	look(l, 14, 1, 0.55)
	l.hold = hold
	l.text:SetText(text)
	l.text:SetTextColor(r, g, b)
	enter(l)
end

-- "2 [silver] 97 [copper]". Written out here: the game's own coin text
-- helper is missing on Forever (it printed "+297" for 2s 97c).
local COIN_TEX = {
	"|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t",
	"|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t",
	"|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t",
}
local function coinText(copper)
	local g = math.floor(copper / 10000)
	local s = math.floor(copper / 100) % 100
	local c = copper % 100
	local parts = {}
	if g > 0 then parts[#parts + 1] = g .. COIN_TEX[1] end
	if s > 0 then parts[#parts + 1] = s .. COIN_TEX[2] end
	if c > 0 or #parts == 0 then parts[#parts + 1] = c .. COIN_TEX[3] end
	return table.concat(parts, " ")
end

local function showMoney(copper)
	if not feedOn() or copper <= 0 then return end
	-- The icon is the biggest coin in the amount.
	local icon = copper >= 10000 and "Interface\\Icons\\INV_Misc_Coin_01"
		or copper >= 100 and "Interface\\Icons\\INV_Misc_Coin_03"
		or "Interface\\Icons\\INV_Misc_Coin_05"
	plainLine(icon, "+" .. coinText(copper), 1, 1, 1, HOLD)
end

-- Bag totals and quest counts move a moment after the loot line: refresh.
local function rejudge()
	for _, l in ipairs(lines) do
		if l.link and not l.left then judge(l) end
	end
end

---------------------------------------------------------------------------
-- Fast loot, and full bags
---------------------------------------------------------------------------
local lastFast, lastNotice = 0, -NOTICE_QUIET
local burstUntil, fullHits = 0, 0
local mutedErrors = false

local function unmute()
	if mutedErrors and UIErrorsFrame then
		pcall(UIErrorsFrame.RegisterEvent, UIErrorsFrame, "UI_ERROR_MESSAGE")
	end
	mutedErrors = false
end

-- What the loot window still holds after the burst (items only).
local function leftovers()
	local list = {}
	local n = plain(safe(GetNumLootItems)) or 0
	for slot = 1, n do
		local kind = GetLootSlotType and plain(safe(GetLootSlotType, slot))
		local isItem = kind == nil or kind == (Enum and Enum.LootSlotType and Enum.LootSlotType.Item or 1)
		local link = plain(safe(GetLootSlotLink, slot))
		if isItem and type(link) == "string" and link:find("|Hitem:", 1, true) then
			local _, _, qty = safe(GetLootSlotInfo, slot)
			qty = plain(qty)
			list[#list + 1] = { link = link, n = type(qty) == "number" and qty > 0 and qty or 1 }
		end
	end
	return list
end

-- The game's loot window opens a moment before the items are taken, which
-- showed as a flash (making it see-through did not hold: its own fade-in
-- undid that). So while Fast loot is on, the window is told not to open by
-- itself at all (it stops listening for LOOT_OPENED), and is opened here only
-- when wanted: Shift held, or something left in it after the burst (full
-- bags, a bind confirmation).
local openedArgs = {}
local function blockWindow(block)
	if not (LootFrame and LootFrame.UnregisterEvent) then return end
	if block then
		LootFrame:UnregisterEvent("LOOT_OPENED")
	else
		LootFrame:RegisterEvent("LOOT_OPENED")
	end
end
local function openLootWindow()
	if not LootFrame or LootFrame:IsShown() then return end
	if (plain(safe(GetNumLootItems)) or 0) == 0 then return end
	local handler = LootFrame:GetScript("OnEvent")
	if handler then pcall(handler, LootFrame, "LOOT_OPENED", unpack(openedArgs)) end
end
local function showLootWindow() openLootWindow() end

local function afterBurst()
	unmute()
	local stillOpen = plain(safe(GetNumLootItems)) or 0
	if stillOpen > 0 then showLootWindow() end
	if fullHits == 0 then return end
	fullHits = 0
	-- One message and one voice line instead of one per item.
	if UIErrorsFrame and ERR_INV_FULL then UIErrorsFrame:AddMessage(ERR_INV_FULL, 1, 0.1, 0.1, 1) end
	if PlayVocalErrorSoundID and LE_GAME_ERR_INV_FULL then pcall(PlayVocalErrorSoundID, LE_GAME_ERR_INV_FULL) end
	if not feedOn() then return end
	local now = GetTime()
	if now - lastNotice < NOTICE_QUIET then return end
	lastNotice = now
	local left = leftovers()
	if #left == 0 then return end
	plainLine("Interface\\Icons\\INV_Misc_Bag_08", "Bags full - " .. #left .. (#left == 1 and " item left" or " items left"),
		1, 0.35, 0.3, HOLD_NOTICE)
	for i = 1, math.min(3, #left) do addItem(left[i].link, left[i].n, true) end
end

-- true: this loot is taken by fast loot. false: the normal window is wanted.
local function fastLoot()
	if not fastOn() then return false end
	if IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE") then return false end
	local now = GetTime()
	if now - lastFast < 0.3 then return true end
	lastFast = now
	-- The game says "Inventory is full" (and plays a sound) once per item
	-- that does not fit. Hold those back for the burst; one is said after.
	burstUntil, fullHits = now + 0.9, 0
	if UIErrorsFrame and not mutedErrors then
		mutedErrors = pcall(UIErrorsFrame.UnregisterEvent, UIErrorsFrame, "UI_ERROR_MESSAGE")
	end
	local n = plain(safe(GetNumLootItems)) or 0
	for slot = n, 1, -1 do
		local locked = select(6, safe(GetLootSlotInfo, slot))
		if isSecret(locked) or not locked then pcall(LootSlot, slot) end
	end
	C_Timer.After(0.8, afterBurst) -- server replies can take a moment
	return true
end

---------------------------------------------------------------------------
-- Reading the chat lines the game sends for your own loot
---------------------------------------------------------------------------
local function toPattern(fmt)
	if type(fmt) ~= "string" then return nil end
	local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
	-- "%s" is the item link or coin text, "%d" a count.
	p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
	return "^" .. p .. "$"
end

local SELF_MULTI = {
	toPattern(LOOT_ITEM_SELF_MULTIPLE), toPattern(LOOT_ITEM_PUSHED_SELF_MULTIPLE),
}
local SELF_ONE = {
	toPattern(LOOT_ITEM_SELF), toPattern(LOOT_ITEM_PUSHED_SELF),
}

local function readLoot(msg)
	for _, p in ipairs(SELF_MULTI) do
		local link, n = msg:match(p)
		if link then return link, tonumber(n) or 1 end
	end
	for _, p in ipairs(SELF_ONE) do
		local link = msg:match(p)
		if link then return link, 1 end
	end
end

-- "You loot 1 Gold, 5 Silver, 3 Copper" in this client's words.
local function readMoney(msg)
	local total = 0
	local function add(fmt, mult)
		if type(fmt) ~= "string" then return end
		local p = fmt:gsub("%%d", "(%%d+)")
		local n = msg:match(p)
		if n then total = total + tonumber(n) * mult end
	end
	add(GOLD_AMOUNT, 10000)
	add(SILVER_AMOUNT, 100)
	add(COPPER_AMOUNT, 1)
	return total
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED", "CHAT_MSG_LOOT", "CHAT_MSG_MONEY",
	"UI_ERROR_MESSAGE", "BAG_UPDATE_DELAYED", "QUEST_LOG_UPDATE" }) do
	pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, msg, arg2)
	if event == "PLAYER_LOGIN" then
		place()
		blockWindow(fastOn())
		return
	end
	if event == "LOOT_READY" then fastLoot() return end
	if event == "LOOT_OPENED" then
		openedArgs = { msg, arg2 }
		-- The game window is blocked only while Fast loot is on. It opens
		-- here when this loot is not a fast one (Shift held).
		if fastOn() and not fastLoot() then openLootWindow() end
		return
	end
	if event == "LOOT_CLOSED" then
		unmute()
		return
	end
	if event == "BAG_UPDATE_DELAYED" or event == "QUEST_LOG_UPDATE" then
		if #lines > 0 then rejudge() end
		return
	end
	if event == "UI_ERROR_MESSAGE" then
		-- (messageType, message) on this client; older ones send the text first.
		local text = plain(arg2) or plain(msg)
		if GetTime() <= burstUntil and ((LE_GAME_ERR_INV_FULL and plain(msg) == LE_GAME_ERR_INV_FULL) or text == ERR_INV_FULL) then
			fullHits = fullHits + 1
		elseif mutedErrors and UIErrorsFrame and type(text) == "string" then
			-- Anything else that came up during the burst still shows.
			UIErrorsFrame:AddMessage(text, 1, 0.1, 0.1, 1)
		end
		return
	end
	msg = plain(msg)
	if type(msg) ~= "string" then return end
	if event == "CHAT_MSG_LOOT" then
		local link, n = readLoot(msg)
		if link and link:find("|Hitem:", 1, true) then show(link, n) end
	elseif event == "CHAT_MSG_MONEY" then
		-- Only your own share: "You loot ..." or "Your share of the loot is ...".
		local own = (YOU_LOOT_MONEY and msg:match(toPattern(YOU_LOOT_MONEY) or "^$"))
			or (LOOT_MONEY_SPLIT and msg:match(toPattern(LOOT_MONEY_SPLIT) or "^$"))
		if own then showMoney(readMoney(msg)) end
	end
end)

ns.OnFeatureChanged(function(key)
	if key == "fastLoot" then blockWindow(fastOn()) end
	if key == "lootFeed" and not feedOn() then
		for i = #lines, 1, -1 do drop(lines[i]) end
	end
end)
