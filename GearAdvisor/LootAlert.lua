-- Varuz_Forever GearAdvisor: "someone else got your upgrade".
--
-- In a dungeon or raid, when a group member loots a piece of gear that would
-- be an upgrade for you (scored like GearAdvisor's other views, against your
-- best single-target and AoE sets), a card pops up: the item, who got it, and
-- how much it would add for you. "Whisper" asks them for it, with the item
-- linked; Shift-click puts the whisper in your chat box to edit first.
-- Cards close themselves after two minutes. Drag the top card to move them.
--
-- Sources: ENCOUNTER_LOOT_RECEIVED (boss loot, with the looter's name) and
-- the loot lines in chat ("X receives loot: [item]") for the Mythic+ chest
-- and bonus rolls. The same drop from both is shown once.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("GearAdvisor LootAlert") -- timed under /varuz perf deep
local GA = ns.GearAdvisor
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if v == nil or isSecret(v) then return nil end return v end
local function on() return ns.F("lootUpgradeAlert") end

local P = "|cff33ff99GearAdvisor|r: "
local GREEN, GREY = "|cff5ce680", "|cff9aa1ad"
local LIFETIME = 120
local MAX_CARDS = 4
local W, CARD_H = 320, 74

---------------------------------------------------------------------------
-- Is it an upgrade for me?
---------------------------------------------------------------------------
-- { [mode] = { g, slot, pct } } for gains worth telling, or nil
local function gainsFor(link)
	local p = GA.Profile()
	if not p then return nil, "no profile" end
	local it = GA.ReadItem(link)
	if not it then return nil, "loading" end
	if not it.usable then return nil, it end
	local minG = GA.MinGain(p)
	local out
	-- fully upgraded against your gear fully upgraded (nil when it's maxed already)
	local mg, rank
	if GA.MaxedGains then mg, rank = GA.MaxedGains(it) end
	for _, mode in ipairs(GA.MODES) do
		-- the same item you already have, at least as high: not an upgrade
		local r = GA.Result(mode)
		local own
		for _, c in pairs(r and r.best or {}) do
			local o = c.it and (c.it.base or c.it)
			if o and o.id == it.id then own = o end
		end
		if not own or (it.ilvl or 0) > (own.ilvl or 0) then
			local g, slot, pct = GA.GainForItem(it, mode)
			local m = mg and mg[mode]
			if (g and g >= minG) or (m and m.g >= minG) then
				out = out or {}
				out[mode] = { g = g or 0, slot = slot or (m and m.slot), pct = pct or 0,
					maxPct = m and m.pct, rank = m and rank }
			end
		end
	end
	return out, it
end

---------------------------------------------------------------------------
-- The cards
---------------------------------------------------------------------------
local holder = CreateFrame("Frame", "VaruzForeverLootAlert", UIParent)
holder:SetSize(W, 10)
holder:SetFrameStrata("HIGH")
holder:SetClampedToScreen(true)
holder:SetMovable(true)
local function place()
	local pos = GA.DB().lootAlertPos
	holder:ClearAllPoints()
	if pos then holder:SetPoint(pos[1], UIParent, pos[1], pos[2], pos[3])
	else holder:SetPoint("TOP", UIParent, "TOP", 0, -140) end
end

local cards = {}
local layout

local function whisperText(link)
	return ("Hi! If you don't need %s, could I have it? It'd be an upgrade for me. Thanks!"):format(link)
end

local function sendWhisper(card)
	local name, link = card.who, card.link
	if not name then return end
	local msg = whisperText(link)
	-- Shift-click: into the chat box to edit
	if IsShiftKeyDown() then
		if ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. name .. " " .. msg) end
		return
	end
	local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
	local ok = send and pcall(send, msg, "WHISPER", nil, name)
	if ok then
		card.whisper:SetText("Sent")
		card.whisper:Disable()
	elseif ChatFrame_OpenChat then
		-- the game wouldn't let it go now (some fights restrict chat): the chat box instead
		ChatFrame_OpenChat("/w " .. name .. " " .. msg)
	end
end

local function makeCard()
	local c = CreateFrame("Frame", nil, holder, "BackdropTemplate")
	c:SetSize(W, CARD_H)
	c:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
		insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	c:SetBackdropColor(0.05, 0.05, 0.07, 0.92)
	c:SetBackdropBorderColor(0.36, 0.9, 0.5, 0.9)
	c:EnableMouse(true)
	-- drag any card to move them all
	c:RegisterForDrag("LeftButton")
	c:SetScript("OnDragStart", function() holder:StartMoving() end)
	c:SetScript("OnDragStop", function()
		holder:StopMovingOrSizing()
		local point, _, _, x, y = holder:GetPoint(1)
		GA.DB().lootAlertPos = { point, x, y }
	end)

	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetSize(36, 36)
	c.icon:SetPoint("TOPLEFT", 9, -9)
	c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	-- the icon shows the item's tooltip
	c.iconHit = CreateFrame("Frame", nil, c)
	c.iconHit:SetAllPoints(c.icon)
	c.iconHit:EnableMouse(true)
	c.iconHit:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetHyperlink(c.link)
		GameTooltip:Show()
	end)
	c.iconHit:SetScript("OnLeave", function() GameTooltip:Hide() end)

	c.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	c.title:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, 1)
	c.title:SetPoint("RIGHT", -26, 0)
	c.title:SetJustifyH("LEFT")
	c.title:SetWordWrap(false)
	c.who = nil
	c.whoText = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	c.whoText:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -3)
	c.whoText:SetPoint("RIGHT", -10, 0)
	c.whoText:SetJustifyH("LEFT")
	c.gain = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	c.gain:SetPoint("TOPLEFT", c.whoText, "BOTTOMLEFT", 0, -3)
	c.gain:SetPoint("RIGHT", c, "RIGHT", -92, 0)
	c.gain:SetJustifyH("LEFT")
	c.gain:SetWordWrap(true)

	c.whisper = CreateFrame("Button", nil, c, "UIPanelButtonTemplate")
	c.whisper:SetSize(76, 22)
	c.whisper:SetPoint("BOTTOMRIGHT", -9, 9)
	c.whisper:SetText("Whisper")
	c.whisper:SetScript("OnClick", function() sendWhisper(c) end)
	c.whisper:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:ClearLines()
		GameTooltip:AddLine("Whisper " .. (c.who or "them"), 1, 1, 1)
		GameTooltip:AddLine(whisperText(c.link), 0.8, 0.82, 0.86, true)
		GameTooltip:AddLine("Shift-click: put it in your chat box to edit first.", 0.6, 0.62, 0.66, true)
		GameTooltip:Show()
	end)
	c.whisper:SetScript("OnLeave", function() GameTooltip:Hide() end)

	c.close = CreateFrame("Button", nil, c, "UIPanelCloseButtonNoScripts")
	c.close:SetSize(22, 22)
	c.close:SetPoint("TOPRIGHT", -2, -2)
	c.close:SetScript("OnClick", function()
		c.inUse = nil
		c:Hide()
		layout()
	end)
	c:SetScript("OnUpdate", function(self)
		if self.expires and GetTime() > self.expires then
			self.inUse = nil
			self:Hide()
			layout()
		end
	end)
	return c
end

function layout()
	local y = 0
	local shown = 0
	for _, c in ipairs(cards) do
		if c.inUse then
			c:ClearAllPoints()
			c:SetPoint("TOP", holder, "TOP", 0, -y)
			y = y + CARD_H + 4
			shown = shown + 1
		end
	end
	holder:SetHeight(math.max(10, y))
	holder:SetShown(shown > 0)
end

local function classColored(name, classFile)
	local cc = classFile and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {})[classFile]
	if cc then return ("|cff%02x%02x%02x%s|r"):format(cc.r * 255, cc.g * 255, cc.b * 255, name) end
	return name
end

local SLOT_NAME = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet",
	[9] = "Wrist", [10] = "Hands", [11] = "Ring", [12] = "Ring", [13] = "Trinket", [14] = "Trinket", [15] = "Back",
	[16] = "Main hand", [17] = "Off hand" }

local function show(link, who, classFile, gains, it)
	-- a free card, else the oldest
	local card
	for _, c in ipairs(cards) do if not c.inUse then card = c break end end
	if not card then
		if #cards < MAX_CARDS then
			card = makeCard()
			cards[#cards + 1] = card
		else
			card = cards[1]
			table.remove(cards, 1)
			cards[#cards + 1] = card
		end
	end
	card.link, card.who = link, who
	card.icon:SetTexture(C_Item.GetItemIconByID(it and it.id or link) or 134400)
	card.title:SetText(link)
	local short = who:match("^([^%-]+)") or who
	card.whoText:SetText(GREY .. "Looted by|r " .. classColored(short, classFile)
		.. (it and it.ilvl and (GREY .. "  ·  ilvl " .. it.ilvl .. "|r") or ""))
	local parts = {}
	local view = GA.ViewMode()
	-- the mode you're viewing first
	local order = view == "aoe" and { "aoe", "st" } or { "st", "aoe" }
	local slotName
	for _, mode in ipairs(order) do
		local gm = gains[mode]
		if gm then
			parts[#parts + 1] = ("%s%+.1f%%|r %s"):format(gm.pct > 0.05 and GREEN or GREY, gm.pct, GA.MODE_NAME[mode] or mode)
				.. (gm.maxPct and ("%s (%s %+.1f%%)|r"):format(GREY, gm.rank, gm.maxPct) or "")
			slotName = slotName or SLOT_NAME[gm.slot]
		end
	end
	card.gain:SetText(table.concat(parts, GREY .. "  ·  |r") .. (slotName and (GREY .. "  (" .. slotName .. ")|r") or ""))
	card.whisper:SetText("Whisper")
	card.whisper:Enable()
	card.expires = GetTime() + LIFETIME
	card.inUse = true
	card:Show()
	if not holder.placed then place() holder.placed = true end
	layout()
	if SOUNDKIT then PlaySound(SOUNDKIT.UI_EPICLOOT_TOAST or SOUNDKIT.RAID_WARNING or 8959, "SFX") end
end

---------------------------------------------------------------------------
-- Loot from others
---------------------------------------------------------------------------
local recent = {} -- name..link -> time (one card per drop, from either source)

local function consider(link, who, classFile, tries)
	if not on() or type(link) ~= "string" or type(who) ~= "string" then return end
	-- only gear
	local _, _, _, loc = C_Item.GetItemInfoInstant(link)
	if not loc or loc == "" or loc == "INVTYPE_NON_EQUIP_IGNORE" or loc == "INVTYPE_BAG" or loc == "INVTYPE_TABARD"
		or loc == "INVTYPE_BODY" then return end
	local key = who .. "|" .. (link:match("item:[%-%d:]+") or link)
	if not tries then
		if recent[key] and GetTime() - recent[key] < 30 then return end
		recent[key] = GetTime()
	end
	local gains, it = gainsFor(link)
	if it == "loading" then
		-- the item's data hasn't arrived yet: look again shortly
		if (tries or 0) < 6 then C_Timer.After(0.5, function() consider(link, who, classFile, (tries or 0) + 1) end) end
		return
	end
	if gains then show(link, who, classFile, gains, it) end
end

local function inGroupInstance()
	local inside, kind = IsInInstance()
	inside, kind = plain(inside), plain(kind)
	return inside and (kind == "party" or kind == "raid") and IsInGroup()
end

local function isMe(name)
	if type(name) ~= "string" then return true end
	local me = UnitName("player")
	local short = name:match("^([^%-]+)") or name
	return short == me
end

-- chat loot lines about others, in this client's words
local function toPattern(fmt)
	if type(fmt) ~= "string" then return nil end
	local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
	p = p:gsub("%%s", "(.+)"):gsub("%%d", "%%d+")
	return "^" .. p .. "$"
end
local OTHERS = {}
for _, fmt in ipairs({ LOOT_ITEM_MULTIPLE, LOOT_ITEM, LOOT_ITEM_PUSHED_MULTIPLE, LOOT_ITEM_PUSHED,
	LOOT_ITEM_BONUS_ROLL_MULTIPLE, LOOT_ITEM_BONUS_ROLL }) do
	local p = toPattern(fmt)
	if p then OTHERS[#OTHERS + 1] = p end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, ...)
	if event == "PLAYER_LOGIN" then
		pcall(ev.RegisterEvent, ev, "ENCOUNTER_LOOT_RECEIVED")
		pcall(ev.RegisterEvent, ev, "CHAT_MSG_LOOT")
		return
	end
	if not on() or not inGroupInstance() then return end
	if event == "ENCOUNTER_LOOT_RECEIVED" then
		local _, _, link, _, who, classFile = ...
		link, who, classFile = plain(link), plain(who), plain(classFile)
		if who and not isMe(who) then consider(link, who, classFile) end
	elseif event == "CHAT_MSG_LOOT" then
		local msg = plain((...))
		if type(msg) ~= "string" then return end
		for _, p in ipairs(OTHERS) do
			local who, link = msg:match(p)
			if who and link and link:find("|Hitem:", 1, true) then
				if not isMe(who) then
					local guid = plain(select(12, ...))
					local classFile = guid and select(2, safe(GetPlayerInfoByGUID, guid))
					consider(link, who, plain(classFile))
				end
				return
			end
		end
	end
end)

ns.OnFeatureChanged(function(key)
	if key == "lootUpgradeAlert" and not on() then
		for _, c in ipairs(cards) do c.inUse = nil c:Hide() end
		layout()
	end
end)

-- /varuz gear lootalert: a sample card (your best drop from Where to get it)
function GA.LootAlertTest()
	local L = GA.Loot
	local e = L and L.items and L.items[1]
	if not e then
		print(P .. "open Where to get it first, so there's a drop to show.")
		return
	end
	local gains = {}
	for mode, gm in pairs(e.gain) do gains[mode] = { g = gm.g, slot = gm.slot, pct = gm.pct } end
	show(e.link, "Testplayer-Realm", select(2, UnitClass("player")), gains, e.it)
end

---------------------------------------------------------------------------
-- Loot rolls: the game's roll frame says how much the item adds for you
-- (a line above its name), scored like the cards above.
---------------------------------------------------------------------------
GA.UpgradeGains = gainsFor

local function rollOn() return ns.F("lootRollGain") end

local function rollText(gains)
	local parts = {}
	local order = GA.ViewMode() == "aoe" and { "aoe", "st" } or { "st", "aoe" }
	local short = { st = "ST", aoe = "AoE" }
	for _, mode in ipairs(order) do
		local gm = gains[mode]
		if gm then
			parts[#parts + 1] = ("%s%+.1f%%|r %s"):format(gm.pct > 0.05 and GREEN or GREY, gm.pct, short[mode])
				.. (gm.maxPct and ("%s (%s %+.1f%%)|r"):format(GREY, gm.rank, gm.maxPct) or "")
		end
	end
	return "Upgrade: " .. table.concat(parts, "  ")
end

local function paintRoll(frame, tries)
	local fs = frame.varuzGain
	if not fs then
		fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
		fs:SetJustifyH("LEFT")
		frame.varuzGain = fs
	end
	fs:ClearAllPoints()
	if frame.Name then fs:SetPoint("BOTTOMLEFT", frame.Name, "TOPLEFT", 0, 2)
	else fs:SetPoint("BOTTOM", frame, "TOP", 0, 2) end
	fs:SetText("")
	local rollID = frame.rollID
	if not (rollOn() and rollID and GA.Profile()) then return end
	local link = plain(safe(GetLootRollItemLink, rollID))
	if type(link) ~= "string" then return end
	local _, _, _, loc = C_Item.GetItemInfoInstant(link)
	if not loc or loc == "" or loc == "INVTYPE_NON_EQUIP_IGNORE" then return end
	local gains, it = gainsFor(link)
	if it == "loading" then
		-- item data not here yet: look again shortly (same roll only)
		if (tries or 0) < 8 then
			C_Timer.After(0.25, function() if frame.rollID == rollID then paintRoll(frame, (tries or 0) + 1) end end)
		end
		return
	end
	if gains then fs:SetText(rollText(gains))
	elseif type(it) == "table" and it.usable then fs:SetText(GREY .. "Not an upgrade for you|r")
	elseif type(it) == "table" then fs:SetText(GREY .. "Not usable by your spec|r") end
end

if GroupLootFrame_SetupItemDisplay then
	hooksecurefunc("GroupLootFrame_SetupItemDisplay", function(frame) pcall(paintRoll, frame) end)
end
