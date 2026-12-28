-- Varuz_Forever GearAdvisor: the /varuz gear window, item tooltips,
-- "Equip set" (which also saves it as a Blizzard equipment set), and the
-- nudge to switch sets when your talents or the content call for it.
--
-- Two sets are kept: single target (one-target raid bosses) and AoE
-- (Mythic+, cleave and add bosses). An item either set wants is kept.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("GearAdvisor Window") -- timed under /varuz perf deep
local GA = ns.GearAdvisor
local P = "|cff40c8f0Varuz Forever|r: "
local FLAT = "Interface\\Buttons\\WHITE8X8"
local GOLD = { 1, 0.82, 0.2 }
local SET_NAME = { st = "Varuz Single Target", aoe = "Varuz AoE" }
local SHORT = { st = "Single target", aoe = "AoE / M+" }

local function pct(dps, p) return (dps / p.baseDps) * 100 end

---------------------------------------------------------------------------
-- Tooltips: what GearAdvisor thinks of an item, for each set
---------------------------------------------------------------------------
local function addLine(tooltip)
	if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
	local _, link = tooltip:GetItem()
	if type(link) ~= "string" or ns.isSecret(link) then return end
	local p = GA.Profile()
	local it = p and GA.ReadItem(link)
	if not it then return end
	local r = GA.Result()
	if not r then return end
	if not it.usable then
		tooltip:AddLine("GearAdvisor (" .. p.name .. "): not for this spec", 0.5, 0.5, 0.5)
		return
	end
	local place = GA.Placement(it)
	local any = false
	for _, mode in ipairs(GA.MODES) do
		local pl = place[mode]
		if pl then
			any = true
			if pl.worn then
				tooltip:AddLine(("GearAdvisor: part of your %s set"):format(GA.MODE_NAME[mode]), 0.6, 0.85, 1)
			else
				tooltip:AddLine(("GearAdvisor: %s upgrade, %+.1f%% in %s"):format(GA.MODE_NAME[mode],
					pl.gain and pct(pl.gain, p) or 0, GA.SLOT_NAME[pl.slot]), 0.3, 1, 0.4)
			end
		end
	end
	if not any then
		local keep, why = GA.Verdict(link)
		if keep then
			tooltip:AddLine("GearAdvisor: keep, " .. why, 1, 0.82, 0.2, true)
		elseif keep == false then
			tooltip:AddLine("GearAdvisor: not needed by either set (worse than your spares for its slot)", 0.75, 0.75, 0.75, true)
		elseif GA.PctParts then
			-- not yours (a chat link, someone else's loot, a roll): what it would add,
			-- as it drops and with it and your gear both fully upgraded
			local g = GA.GainFor(link)
			local now = g and GA.PctParts(g, true)
			if now then tooltip:AddLine("GearAdvisor: " .. now .. "  |cff9aa1adas it drops|r", 1, 1, 1) end
			local mg, rank
			if GA.MaxedGains then mg, rank = GA.MaxedGains(it) end
			local maxed = GA.PctParts(mg, true)
			if maxed then tooltip:AddLine("GearAdvisor: " .. maxed .. "  |cff9aa1adboth at " .. rank .. "|r", 1, 1, 1) end
		end
	end
	-- gems / enchants this piece should get (for the set on view)
	if place[GA.ViewMode()] and GA.TodoFor then
		for _, t in ipairs(GA.TodoFor(it)) do
			if not t.noDps then tooltip:AddLine("GearAdvisor: " .. t.text, 0.75, 0.55, 1, true) end
		end
	end
	if it.unknown then tooltip:AddLine("  effect not scored: " .. it.unknown:sub(1, 60) .. "...", 0.55, 0.55, 0.55, true) end
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip)
		if InCombatLockdown() then return end
		pcall(addLine, tooltip)
	end)
end

---------------------------------------------------------------------------
-- Blizzard equipment sets: after equipping, the set is saved as "Varuz
-- Single Target" / "Varuz AoE". The equipment manager can then swap with one
-- click, and items in a saved set are never marked Sell in the bags.
---------------------------------------------------------------------------
-- Is the saved set exactly what you wear now? (every piece of it worn, and
-- no worn piece missing from it, ignored slots aside)
local function savedSetIsWorn(mode)
	if not C_EquipmentSet then return false end
	local ok, id = pcall(C_EquipmentSet.GetEquipmentSetID, SET_NAME[mode])
	if not ok or not id then return false end
	local isEquipped = select(4, C_EquipmentSet.GetEquipmentSetInfo(id))
	if ns.isSecret(isEquipped) or not isEquipped then return false end
	local ids = C_EquipmentSet.GetItemIDs(id) or {}
	local ignored = C_EquipmentSet.GetIgnoredSlots(id) or {}
	for slot = 1, 19 do
		if not ignored[slot] then
			local worn = GetInventoryItemID("player", slot)
			if ns.isSecret(worn) then return false end
			local saved = ids[slot]
			if saved == 0 or saved == -1 then saved = nil end
			if worn ~= saved then return false end
		end
	end
	return true
end
GA.SavedSetIsWorn = savedSetIsWorn

local function saveSet(mode)
	if not C_EquipmentSet or InCombatLockdown() then return end
	local name = SET_NAME[mode]
	local id = C_EquipmentSet.GetEquipmentSetID(name)
	if id then
		pcall(C_EquipmentSet.SaveEquipmentSet, id)
	else
		local icon = GetInventoryItemTexture("player", 16) or 132329
		pcall(C_EquipmentSet.CreateEquipmentSet, name, icon)
	end
	print(P .. ("saved as the equipment set \"%s\""):format(name))
	C_Timer.After(0.3, function() if GA.OnSolved then GA.OnSolved() end end)
end

---------------------------------------------------------------------------
-- Equip pieces (out of combat), one at a time. The whole set is saved after.
---------------------------------------------------------------------------
local busy = false
local function equipPieces(list, after)
	if InCombatLockdown() then print(P .. "not in a fight") return end
	if busy then return end
	local queue = {}
	-- pieces you wear change hands (or fingers) first: a piece from the bags put on
	-- before that would push them into the bags
	for _, s in ipairs(list) do if not s.cand.bag then queue[#queue + 1] = s end end
	for _, s in ipairs(list) do if s.cand.bag then queue[#queue + 1] = s end end
	busy = true
	local function step()
		if InCombatLockdown() then busy = false print(P .. "stopped: you entered combat") return end
		local s = table.remove(queue, 1)
		if not s then
			busy = false
			if after then after() end
			return
		end
		local c = s.cand
		ClearCursor()
		if c.bag then
			-- find it again by link (bags may have shifted)
			local link = c.it.link
			local found = false
			for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4) do
				for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
					local info = C_Container.GetContainerItemInfo(bag, slot)
					if info and info.hyperlink == link and not found then
						C_Container.PickupContainerItem(bag, slot)
						found = true
					end
				end
			end
			if found then EquipCursorItem(s.slot) end
		elseif c.worn and GetInventoryItemLink("player", s.slot) ~= c.it.link
			and GetInventoryItemLink("player", c.worn) == c.it.link then -- (trading hands moves both at once)
			PickupInventoryItem(c.worn)
			EquipCursorItem(s.slot)
		end
		ClearCursor()
		C_Timer.After(0.4, step)
	end
	step()
end

local function equipBest(mode)
	mode = mode or GA.ViewMode()
	if InCombatLockdown() then print(P .. "not in a fight") return end
	local r = GA.Result(mode)
	if not r then return end
	if #r.swaps == 0 then
		print(P .. ("you're already wearing your best %s set"):format(GA.MODE_NAME[mode]))
		saveSet(mode)
		return
	end
	equipPieces(r.swaps, function()
		print(P .. ("best %s set equipped"):format(GA.MODE_NAME[mode]))
		C_Timer.After(0.6, function() saveSet(mode) end)
	end)
end
GA.EquipBest = equipBest

---------------------------------------------------------------------------
-- The window
--
--   GearAdvisor  Arms Warrior      [ Single ][ AoE +1.2% ] [gear] [x]
--   [ Plan ] [ Craft ] [ Loot ]
--   +---------------------------------------------------+
--   | +2.1%  3 pieces to swap in        [Equip all]     |  the verdict
--   +---------------------------------------------------+
--   rows: one line each (item, what to do, gain); a click opens the details
---------------------------------------------------+
--   | +2.1%  3 pieces to swap in        [Equip all]     |  the verdict
--   +---------------------------------------------------+
--   rows: one per item, hover for its tooltip, Equip on each swap
---------------------------------------------------------------------------
local W = 520
local GREEN, GREY, DIM, YELLOW = "|cff66ff66", "|cff9aa1ad", "|cff777777", "|cffffd100"

local win = CreateFrame("Frame", "VaruzForeverGearAdvisor", UIParent, "BackdropTemplate")
win:SetSize(W, 360)
win:SetPoint("CENTER", 0, 60)
win:SetFrameStrata("DIALOG")
win:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
win:SetBackdropColor(0.05, 0.05, 0.06, 0.94)
win:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.5)
win:SetMovable(true)
win:EnableMouse(true)
win:SetClampedToScreen(true)
win:RegisterForDrag("LeftButton")
-- The game's own memory of a dragged frame also keeps its size, and put an
-- old, shorter size back on the first open after a reload (the list then ran
-- past the bottom). Only the position is saved, here.
if win.SetDontSavePosition then win:SetDontSavePosition(true) end
win:SetScript("OnDragStart", win.StartMoving)
win:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing()
	local x, y = self:GetLeft(), self:GetTop()
	if x and y then GA.DB().winPos = { x, y } end
end)
win:HookScript("OnShow", function(self)
	local pos = GA.DB().winPos
	if pos then
		self:ClearAllPoints()
		self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
	end
end)
win:Hide()
tinsert(UISpecialFrames, "VaruzForeverGearAdvisor") -- Escape closes it

local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 12, -10)
title:SetText("GearAdvisor")
local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 2, 2)

-- small flat buttons (title bar, tabs, choices)
local function flatButton(parent, w, h, text)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(w, h)
	b:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
	b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.label:SetPoint("CENTER")
	b.label:SetText(text)
	function b:Paint(on)
		self.on = on
		if on then
			self:SetBackdropColor(0.22, 0.2, 0.1, 0.95)
			self:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.9)
			self.label:SetTextColor(1, 1, 1)
		else
			self:SetBackdropColor(0.1, 0.1, 0.12, 0.9)
			self:SetBackdropBorderColor(0.3, 0.3, 0.35, 0.8)
			self.label:SetTextColor(0.75, 0.77, 0.8)
		end
	end
	b:SetScript("OnLeave", function(self) GameTooltip:Hide() self:Paint(self.on) end)
	b:Paint(false)
	return b
end

-- the gear icon: settings, Re-check and how it decides, kept out of the way
local cog = flatButton(win, 22, 20, "")
cog:SetPoint("TOPRIGHT", -30, -8)
cog.tex = cog:CreateTexture(nil, "ARTWORK")
cog.tex:SetPoint("CENTER")
cog.tex:SetSize(14, 14)
cog.tex:SetTexture("Interface\\Buttons\\UI-OptionsButton")
local menu = CreateFrame("Frame", nil, win, "BackdropTemplate")
menu:SetPoint("TOPRIGHT", cog, "BOTTOMRIGHT", 0, -4)
menu:SetFrameStrata("FULLSCREEN")
menu:EnableMouse(true)
menu:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
menu:SetBackdropColor(0.07, 0.07, 0.08, 0.98)
menu:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.6)
menu:Hide()
local openRows = {} -- rows opened (or, with "Show details" on, closed) by a click, until you log out
local MENU = {
	{ text = function() return "Show all details: " .. (GA.DB().details and "on" or "off") end,
		on = function() return GA.DB().details end,
		tip = "Every row and section stays open, instead of one line each.",
		fn = function()
			local d = GA.DB()
			d.details = not d.details and true or nil
			d.folds = nil
			wipe(openRows)
		end },
	{ text = function() return "Count my crests: " .. (GA.DB().crests ~= false and "on" or "off") end,
		on = function() return GA.DB().crests ~= false end,
		tip = "Also weighs pieces upgraded as far as the crests you hold allow, at your price for a rank, discounts included.",
		fn = function()
			local d = GA.DB()
			if d.crests == false then d.crests = nil else d.crests = false end
			GA.Invalidate(true)
		end },
	{ text = function() return "Plan Catalyst charges: " .. (GA.DB().catalyst ~= false and "on" or "off") end,
		on = function() return GA.DB().catalyst ~= false end,
		tip = "Tries every mix of converted and other pieces over the five set slots.",
		fn = function()
			local d = GA.DB()
			if d.catalyst == false then d.catalyst = nil else d.catalyst = false end
			GA.Invalidate(true)
		end },
	{ text = function() return "Re-check" end,
		tip = "Reads your gear and bags again. It does this by itself when they change; use this after changing weights or if something looks stale.",
		fn = function()
			GA.Invalidate(true)
			if GA.Loot and #GA.Loot.Problems() > 0 then GA.Loot.Request(true) end
			menu:Hide()
		end },
	{ text = function() return "How it decides (point here)" end, help = true },
}
local function helpTip()
	GameTooltip:SetText("How GearAdvisor decides")
	local p = GA.Profile()
	for _, l in ipairs({
		"Every % is estimated " .. GA.Throughput() .. " against what you wear now.",
		(p and p.weightSource or "It weighs what you wear and carry: stat weights from SimC (MythicSim, 12.1.7),") .. " the game's diminishing returns past 30%, tier bonuses, the 2-embellishment cap, sockets, and trinket and item effects. Tier, effects and weapon DPS are estimates.",
		"Plan lists everything worth doing now, biggest gain first. What to save up for is under Later.",
		"Equip all puts the set on and saves it as an equipment set (\"Varuz Single Target\" / \"Varuz AoE\"). Items either set uses are never marked Sell.",
		"Loot reads this season's loot from the Adventure Guide for the key level and raid difficulty you pick, and ranks drops, dungeons and bosses by what they add.",
		"Point at a row for its tooltip, click it for details, shift-click to link the item in chat.",
		"/varuz gear weight <stat> <n> tunes a weight; /varuz gear reset puts them back.",
	}) do GameTooltip:AddLine(l, 1, 1, 1, true) end
	if p then GameTooltip:AddLine("Profile: " .. p.name, 0.6, 0.63, 0.68) end
end
local MENU_W = 190
menu:SetSize(MENU_W + 12, #MENU * 24 + 10)
for i, m in ipairs(MENU) do
	local b = flatButton(menu, MENU_W, 21, "")
	b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 24)
	b:SetScript("OnClick", function() if m.fn then m.fn() win:Refresh() end end)
	b:SetScript("OnEnter", function(self)
		self:SetBackdropColor(0.18, 0.18, 0.2, 0.9)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		if m.help then helpTip() else
			GameTooltip:SetText(m.text())
			GameTooltip:AddLine(m.tip, 1, 1, 1, true)
		end
		GameTooltip:Show()
	end)
	m.btn = b
end
local function paintMenu()
	for _, m in ipairs(MENU) do
		m.btn.label:SetText(m.text())
		m.btn:Paint(m.on and m.on() and true or false)
	end
end
win.menu = menu
cog:SetScript("OnClick", function() menu:SetShown(not menu:IsShown()) paintMenu() end)
cog:SetScript("OnEnter", function(self)
	self:SetBackdropColor(0.18, 0.18, 0.2, 0.9)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
	GameTooltip:SetText("Options")
	GameTooltip:AddLine("Settings, Re-check, and how it decides.", 1, 1, 1, true)
	GameTooltip:Show()
end)
win:HookScript("OnHide", function() menu:Hide() end)

-- the switch: which set the window (and the character sheet) shows
-- a healer's two sets are raid and Mythic+
local function healer() local p = GA.Profile() return p and p.healer end
local TAB_LABEL = setmetatable({}, { __index = function(_, m)
	if healer() then return m == "aoe" and "Mythic+" or "Raid" end
	return m == "aoe" and "AoE / M+" or "Single target"
end })
-- the same, short: "ST only"
local function tagOf(m)
	if healer() then return m == "aoe" and "M+" or "Raid" end
	return m == "aoe" and "AoE" or "ST"
end
local TAB_W = 88
local tabs = {}
for i, m in ipairs(GA.MODES) do
	local t = flatButton(win, TAB_W, 20, "")
	t:SetPoint("TOPRIGHT", -58 - (#GA.MODES - i) * (TAB_W + 3), -8)
	t.mode, t.gainText = m, ""
	t:SetScript("OnClick", function()
		GA.DB().mode = m ~= "st" and m or nil
		-- refreshes this window and repaints the character sheet
		if GA.OnSolved then pcall(GA.OnSolved) else win:Refresh() end
	end)
	t:SetScript("OnEnter", function(self)
		if not self.on then self:SetBackdropColor(0.18, 0.18, 0.2, 0.9) end
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(TAB_LABEL[m])
		GameTooltip:AddLine(healer() and (m == "aoe" and "Healing gear for Mythic+." or "Healing gear for raid.")
			or (m == "aoe" and "Gear for Mythic+ and multi-target raid bosses." or "Gear for single-target raid bosses."), 1, 1, 1, true)
		if self.gainTip then GameTooltip:AddLine(self.gainTip, 0.4, 1, 0.4, true) end
		GameTooltip:AddLine("Click to show this set here and on your character sheet.", 0.6, 0.63, 0.68, true)
		GameTooltip:Show()
	end)
	function t:Label() self.label:SetText((healer() and TAB_LABEL[m] or m == "aoe" and "AoE" or "Single") .. self.gainText) end
	tabs[m] = t
end
local specText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
specText:SetPoint("LEFT", title, "RIGHT", 8, -1)
specText:SetPoint("RIGHT", win, "TOPRIGHT", -58 - 2 * (TAB_W + 3) - 6, 0)
specText:SetJustifyH("LEFT")
specText:SetWordWrap(false)

-- what the list shows: the plan, what to craft, or the season's loot
local VIEWS = {
	{ key = "sets", label = "Plan", tip = "What to do now, biggest gain first: swaps, Catalyst, crests, gems and enchants. Then what to save up for." },
	{ key = "crafted", label = "Craft", tip = "What to craft, in order, at the highest item level: which stats and embellishment to put on each, within the 2 embellished pieces you can wear." },
	{ key = "loot", label = "Loot", tip = "This season's loot for your spec, scored against your set: the best drops, and which dungeon or raid boss to farm." },
}
local VIEW_W = (W - 24 - 8) / 3
local viewBtns = {}
for i, v in ipairs(VIEWS) do
	local b = flatButton(win, VIEW_W, 24, v.label)
	b:SetPoint("TOPLEFT", 12 + (i - 1) * (VIEW_W + 4), -36)
	b:SetScript("OnClick", function()
		GA.DB().view = v.key ~= "sets" and v.key or nil
		win.scroller:SetVerticalScroll(0)
		menu:Hide()
		win:Refresh()
	end)
	b:SetScript("OnEnter", function(self)
		if not self.on then self:SetBackdropColor(0.18, 0.18, 0.2, 0.9) end
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(v.label)
		GameTooltip:AddLine(v.tip, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	viewBtns[v.key] = b
end

-- the verdict, with the main button
local card = CreateFrame("Frame", nil, win, "BackdropTemplate")
card:SetPoint("TOPLEFT", 12, -66)
card:SetPoint("RIGHT", -12, 0)
card:SetHeight(46)
card:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
card:SetBackdropColor(0.09, 0.1, 0.12, 0.95)
card:SetBackdropBorderColor(0.25, 0.27, 0.3, 0.9)
-- (pointing only: the window can still be dragged by it)
if card.SetMouseMotionEnabled then card:SetMouseMotionEnabled(true) end
card:SetScript("OnEnter", function(self)
	if not self.tip then return end
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
	GameTooltip:SetText(self.tipTitle or "")
	for _, l in ipairs(self.tip) do GameTooltip:AddLine(l, 1, 1, 1, true) end
	GameTooltip:Show()
end)
card:SetScript("OnLeave", function() GameTooltip:Hide() end)
local cardAccent = card:CreateTexture(nil, "ARTWORK")
cardAccent:SetPoint("TOPLEFT", 1, -1)
cardAccent:SetPoint("BOTTOMLEFT", 1, 1)
cardAccent:SetWidth(3)
local verdict = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
verdict:SetPoint("TOPLEFT", 12, -8)
verdict:SetPoint("RIGHT", -142, 0)
verdict:SetJustifyH("LEFT")
verdict:SetWordWrap(false)
local verdictSub = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
verdictSub:SetPoint("TOPLEFT", verdict, "BOTTOMLEFT", 0, -4)
verdictSub:SetPoint("RIGHT", -142, 0)
verdictSub:SetJustifyH("LEFT")
verdictSub:SetWordWrap(false)
local equipB = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
equipB:SetSize(124, 26)
equipB:SetPoint("RIGHT", -10, 0)
equipB:SetScript("OnClick", function(self) if self.fn then self.fn() else equipBest() end end)
equipB:SetMotionScriptsWhileDisabled(true)
equipB:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	GameTooltip:SetText(self:GetText() or "")
	GameTooltip:AddLine(self.tip or "", 1, 1, 1, true)
	GameTooltip:Show()
end)
equipB:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- the list
local TOP = 120      -- where the list starts
local MAX_LIST = 440 -- taller than this scrolls
local scroller = CreateFrame("ScrollFrame", nil, win)
win.scroller = scroller
scroller:SetPoint("TOPLEFT", 12, -TOP)
scroller:SetPoint("BOTTOMRIGHT", -30, 18)
local inner = CreateFrame("Frame", nil, scroller)
inner:SetSize(W - 42, MAX_LIST)
scroller:SetScrollChild(inner)
scroller:EnableMouseWheel(true)

-- the scroll bar: arrows at each end, a bar you can drag between them
local function scrollMax() return math.max(0, inner:GetHeight() - scroller:GetHeight()) end
local bar = CreateFrame("Slider", nil, win, "BackdropTemplate")
local function arrow(dir)
	local b = CreateFrame("Button", nil, win, "BackdropTemplate")
	b:SetSize(14, 14)
	b:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
	b:SetBackdropColor(0.1, 0.1, 0.12, 0.9)
	b:SetBackdropBorderColor(0.3, 0.3, 0.35, 0.8)
	b.tex = b:CreateTexture(nil, "ARTWORK")
	b.tex:SetPoint("CENTER")
	b.tex:SetSize(14, 14)
	b.tex:SetTexture(dir < 0 and "Interface\\Buttons\\Arrow-Up-Up" or "Interface\\Buttons\\Arrow-Down-Up")
	if dir > 0 then b.tex:SetPoint("CENTER", 0, 3) else b.tex:SetPoint("CENTER", 0, -3) end
	b:SetScript("OnClick", function() bar:SetValue(bar:GetValue() + dir * 40) end)
	b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.9) end)
	b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(0.3, 0.3, 0.35, 0.8) end)
	return b
end
local upB, downB = arrow(-1), arrow(1)
upB:SetPoint("TOPLEFT", scroller, "TOPRIGHT", 6, 0)
downB:SetPoint("BOTTOMLEFT", scroller, "BOTTOMRIGHT", 6, 0)
bar:SetPoint("TOP", upB, "BOTTOM", 0, -2)
bar:SetPoint("BOTTOM", downB, "TOP", 0, 2)
bar:SetWidth(14)
bar:SetOrientation("VERTICAL")
bar:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
bar:SetBackdropColor(0.06, 0.06, 0.07, 0.9)
bar:SetBackdropBorderColor(0.25, 0.25, 0.3, 0.8)
bar:SetThumbTexture(FLAT)
local thumb = bar:GetThumbTexture()
thumb:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.55)
thumb:SetSize(10, 30)
bar:SetValueStep(1)
bar:SetMinMaxValues(0, 0)
bar:SetValue(0)
bar:SetScript("OnValueChanged", function(_, v)
	local max = scrollMax()
	v = math.min(max, math.max(0, v))
	if math.abs(scroller:GetVerticalScroll() - v) > 0.5 then scroller:SetVerticalScroll(v) end
	win.more:SetShown(v < max - 2)
end)
-- the list changed size or scrolled: size the thumb and range to it
function win.UpdateBar()
	local max = scrollMax()
	local show = max > 2
	bar:SetShown(show) upB:SetShown(show) downB:SetShown(show)
	if not show then return end
	local h = bar:GetHeight() or 100
	thumb:SetHeight(math.max(20, h * scroller:GetHeight() / math.max(1, inner:GetHeight())))
	bar:SetMinMaxValues(0, max)
	bar:SetValue(scroller:GetVerticalScroll())
end
scroller:SetScript("OnMouseWheel", function(self, delta)
	local max = scrollMax()
	self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
	win.more:SetShown(self:GetVerticalScroll() < max - 2)
	win.UpdateBar()
	GA.Apply.Uncover()
end)
-- "more below" hint
win.more = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
win.more:SetPoint("BOTTOMRIGHT", -14, 4)
win.more:SetText("scroll for more")
win:SetScript("OnUpdate", function(self)
	if not self.sizeChecks or self.sizeChecks <= 0 then return end
	self.sizeChecks = self.sizeChecks - 1
	if self.wantH and math.abs((self:GetHeight() or 0) - self.wantH) > 0.5 then self:SetHeight(self.wantH) end
end)

---------------------------------------------------------------------------
-- Rows. Entries are tables:
--   { title or link, icon, short, gain = pct or text, sub, warn, act, openAct, tip, dim, indent }
--       one line: icon, title, short, gain, act = { label, fn, tip }. A click opens
--       it: sub (the details) and openAct (a button only shown then). warn is always shown.
--   { title, fold = "key", open = bool, short, gain, act }   opens and closes the rows after it
--   { header = "text", right = "text", tip }
--   { text = "..." }   a wrapped note
--   { chips = { {text, value, tip} ... }, label, sel, set = fn(value) }   a row of choices
--   { gap = n }
---------------------------------------------------------------------------
-- is a section open? (what you last did with it, else its default)
local function foldOpen(key, default)
	local d = GA.DB()
	local v = d.folds and d.folds[key]
	if v ~= nil then return v end
	return (default or d.details) and true or false
end
-- adds a section's row; true when its rows should follow
local function fold(out, key, default, e)
	e.fold, e.open = key, foldOpen(key, default)
	out[#out + 1] = e
	return e.open
end

local rows = {}
local function rowEnter(self)
	self.bg:Show()
	if not (self.link or self.tip or self.extra) then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if self.link then GameTooltip:SetHyperlink(self.link) else GameTooltip:SetText(self.tipTitle or "") end
	if self.link and (self.extra or self.tip) then GameTooltip:AddLine(" ") end
	if self.extra then GameTooltip:AddLine(self.extra, 1, 1, 1, true) end
	if self.tip then GameTooltip:AddLine(self.tip, 0.4, 0.8, 1, true) end
	if self.hint then GameTooltip:AddLine(self.hint, 0.6, 0.63, 0.68) end
	GameTooltip:Show()
end
local function rowLeave(self) self.bg:Hide() GameTooltip:Hide() end
local function rowClick(self)
	if self.link and IsModifiedClick() then
		if HandleModifiedItemClick then HandleModifiedItemClick(self.link) end
	elseif self.toggle then
		GameTooltip:Hide()
		self.toggle()
		win:Refresh()
	end
end
local function newRow()
	local b = CreateFrame("Button", nil, inner)
	b:SetPoint("LEFT")
	b:SetPoint("RIGHT")
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.bg:SetColorTexture(1, 1, 1, 0.05)
	b.bg:Hide()
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.title = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	b.title:SetJustifyH("LEFT")
	b.short = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.short:SetJustifyH("RIGHT")
	b.short:SetWordWrap(false)
	b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.sub:SetJustifyH("LEFT")
	b.sub:SetSpacing(2)
	b.gain = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	b.gain:SetJustifyH("RIGHT")
	b.line = b:CreateTexture(nil, "ARTWORK")
	b.line:SetHeight(1)
	b.line:SetPoint("BOTTOMLEFT", 0, 0)
	b.line:SetPoint("BOTTOMRIGHT", 0, 0)
	b.act = CreateFrame("Button", nil, b, "UIPanelButtonTemplate")
	b.act:SetSize(64, 20)
	b.act:SetPoint("RIGHT", -4, 0)
	b.act:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
	b.act:SetScript("OnEnter", function(self)
		if self.arm then GA.Apply.Cover(self, self.arm) end -- (an enchant: the secure button takes the click)
		if not self.tip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		-- (AddLine: SetText's color arguments changed and threw here)
		GameTooltip:ClearLines()
		GameTooltip:AddLine(self.tip, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	b.act:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:SetScript("OnEnter", rowEnter)
	b:SetScript("OnLeave", rowLeave)
	b:SetScript("OnClick", rowClick)
	return b
end
local function paintAct(b, act)
	b.act:SetText(act.label)
	b.act.fn, b.act.tip, b.act.arm = act.fn, act.tip, act.arm
	b.act:SetEnabled(not act.disabled)
	b.act:ClearAllPoints()
	b.act:Show()
end

-- actCol: some row in the list has a button, so gains line up beside that column
local function paintRow(b, e, y, key, actCol)
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", 0, -y)
	b:SetPoint("RIGHT", inner, "RIGHT")
	b.link, b.tip, b.tipTitle, b.extra, b.hint, b.toggle = e.link, e.tip, e.tipTitle or e.title or e.header, nil, nil, nil
	b.act.arm = nil
	b.icon:Hide() b.gain:Hide() b.act:Hide() b.line:Hide() b.sub:Hide() b.short:Hide()
	b.title:ClearAllPoints() b.sub:ClearAllPoints() b.gain:ClearAllPoints() b.short:ClearAllPoints() b.icon:ClearAllPoints()
	b.title:SetFontObject("GameFontHighlight")
	b.title:SetWordWrap(false)
	b.title:SetAlpha(1)
	for _, c in ipairs(b.chipBtns or {}) do c:Hide() end
	if e.chips then
		b:EnableMouse(false)
		b.title:SetFontObject("GameFontNormalSmall")
		b.title:SetPoint("LEFT", 4, 0)
		b.title:SetText(e.label or "")
		b.chipBtns = b.chipBtns or {}
		local x = 74
		for i, o in ipairs(e.chips) do
			local c = b.chipBtns[i]
			if not c then
				c = flatButton(b, 40, 20, "")
				c:SetScript("OnClick", function(self) if self.set then self.set(self.value) end end)
				c:SetScript("OnEnter", function(self)
					if not self.on then self:SetBackdropColor(0.18, 0.18, 0.2, 0.9) end
					if not self.tip then return end
					GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
					GameTooltip:SetText(self.label:GetText() or "")
					GameTooltip:AddLine(self.tip, 1, 1, 1, true)
					GameTooltip:Show()
				end)
				b.chipBtns[i] = c
			end
			c.label:SetText(o.text)
			c:SetWidth(math.max(34, math.ceil(c.label:GetStringWidth()) + 14))
			c:ClearAllPoints()
			c:SetPoint("LEFT", b, "LEFT", x, 0)
			x = x + c:GetWidth() + 3
			c.value, c.tip, c.set = o.value, o.tip, e.set
			c:Paint(o.value == e.sel)
			c:Show()
		end
		b:SetHeight(24)
		return 24
	end
	if e.header then
		b:EnableMouse(e.tip ~= nil)
		b.title:SetFontObject("GameFontNormal")
		b.title:SetPoint("BOTTOMLEFT", 4, 5)
		b.title:SetPoint("RIGHT", -110, 0)
		b.title:SetText(e.header .. (e.tip and ("  " .. DIM .. "(?)|r") or ""))
		b.line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.25)
		b.line:Show()
		if e.right then
			b.gain:SetPoint("BOTTOMRIGHT", -4, 5)
			b.gain:SetText(e.right)
			b.gain:Show()
		end
		b:SetHeight(25)
		return 25
	end
	if e.text then
		b:EnableMouse(e.tip ~= nil)
		b.title:SetFontObject("GameFontHighlightSmall")
		b.title:SetWordWrap(true)
		b.title:SetPoint("TOPLEFT", 4, -4)
		b.title:SetWidth(inner:GetWidth() - 8)
		b.title:SetText(e.text)
		local h = math.ceil(b.title:GetStringHeight()) + 8
		b:SetHeight(h)
		return h
	end
	-- a one-line row
	local wide = inner:GetWidth()
	local open = e.fold and e.open
	if e.fold then
		b.toggle = function()
			local d = GA.DB()
			d.folds = d.folds or {}
			d.folds[e.fold] = not e.open
		end
		b.extra = e.extra
	elseif e.toggle then
		b.toggle = e.toggle
	elseif (e.sub and e.sub ~= "") or e.openAct then
		open = (openRows[key] or false) ~= (GA.DB().details or false)
		b.toggle = function() openRows[key] = not openRows[key] or nil end
		b.hint = open and "Click: fold it up" or "Click: details"
		-- (folded up, the tooltip carries the details; a craft's says it all already)
		if not open and not e.tipFull then b.extra = e.sub end
	end
	b:EnableMouse(b.toggle ~= nil or e.link ~= nil or e.tip ~= nil)
	local right = -4
	if e.act then
		paintAct(b, e.act)
		b.act:SetPoint("TOPRIGHT", -4, -3)
	end
	if e.act or actCol then right = right - 70 end
	if e.gain then
		b.gain:SetPoint("TOPRIGHT", right, -6)
		b.gain:SetText(type(e.gain) == "number"
			and ((e.gain > 0.05 and GREEN or e.gain < -0.05 and "|cffff7744" or GREY) .. ("%+.1f%%"):format(e.gain) .. "|r")
			or e.gain)
		b.gain:Show()
	end
	if e.gain or not e.fold then right = right - 54 end
	local left = 4 + (e.indent or 0)
	if e.fold then
		b.icon:SetTexture(e.open and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
		b.icon:SetTexCoord(0, 1, 0, 1)
		b.icon:SetSize(16, 16)
		b.icon:SetPoint("TOPLEFT", left + 2, -5)
	elseif e.icon then
		b.icon:SetTexture(e.icon)
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b.icon:SetSize(20, 20)
		b.icon:SetPoint("TOPLEFT", left, -3)
	end
	if e.fold or e.icon then
		b.icon:SetDesaturated(e.dim and true or false)
		b.icon:SetAlpha(e.dim and 0.6 or 1)
		b.icon:Show()
		left = left + 27
	end
	-- the title and the short note share what's left; the note gives way first
	b.title:SetWidth(0)
	-- (an item's name without its link brackets)
	b.title:SetText(((e.title or e.link or ""):gsub("|h%[(.-)%]|h", "|h%1|h")))
	b.title:SetAlpha(e.dim and 0.6 or 1)
	local room = wide - left + right
	if e.short and e.short ~= "" then
		b.short:SetWidth(0)
		b.short:SetText(e.short)
		local want = math.ceil(b.short:GetStringWidth()) + 2
		want = math.min(want, math.max(room * 0.42, room - math.ceil(b.title:GetStringWidth()) - 10))
		b.short:SetWidth(want)
		b.short:SetPoint("TOPRIGHT", right, -7)
		b.short:Show()
		room = room - want - 8
	end
	b.title:SetPoint("TOPLEFT", left, -6)
	b.title:SetWidth(math.max(40, room))
	-- what's under it: the warning always, the details when open
	local under = {}
	if open and not e.fold and e.sub and e.sub ~= "" then under[#under + 1] = e.sub end
	if e.warn then under[#under + 1] = "|cffffaa33" .. e.warn .. "|r" end
	local h = 26
	local button = open and not e.fold and e.openAct
	if button then
		paintAct(b, e.openAct)
		b.act:SetPoint("TOPRIGHT", -4, -26)
		h = 50
	end
	if #under > 0 then
		b.sub:SetWordWrap(true)
		b.sub:SetPoint("TOPLEFT", left, -24)
		b.sub:SetWidth(wide - left - (button and 78 or 6))
		b.sub:SetText(table.concat(under, "\n"))
		b.sub:Show()
		h = math.max(h, 24 + math.ceil(b.sub:GetStringHeight()) + 7)
	end
	b.line:SetColorTexture(1, 1, 1, 0.06)
	b.line:Show()
	b:SetHeight(h)
	return h
end

local function showRows(list)
	GA.Apply.Uncover() -- (the buttons under it are about to move)
	local y = 0
	local made = false
	local actCol = false
	for _, e in ipairs(list) do if e.act and not e.solo then actCol = true end end
	local view, seen = GA.DB().view or "sets", {}
	for i, e in ipairs(list) do
		if e.gap then
			y = y + e.gap
		else
			if not rows[i] then made = true end
			local b = rows[i] or newRow()
			rows[i] = b
			b:Show()
			-- (what a click opened stays open when the list is drawn again)
			local key = view .. "|" .. tostring(e.key or e.link or e.title)
			seen[key] = (seen[key] or 0) + 1
			if seen[key] > 1 then key = key .. "|" .. seen[key] end
			y = y + paintRow(b, e, y, key, actCol and not e.solo)
		end
	end
	-- (pairs: spacers leave holes in rows, and #rows can stop at one)
	for i, b in pairs(rows) do if not list[i] or list[i].gap then b:Hide() end end
	inner:SetHeight(math.max(1, y))
	local h = math.min(y, MAX_LIST)
	win.wantH = TOP + math.max(h, 40) + 18
	win:SetHeight(win.wantH)
	win.sizeChecks = 10 -- (and again for a few frames, in case something else sizes it)
	local max = math.max(0, y - h)
	if scroller:GetVerticalScroll() > max then scroller:SetVerticalScroll(max) end
	win.more:SetShown(scroller:GetVerticalScroll() < max - 2)
	-- hand the list to the scroll frame again so it clips to the new size
	if inner.lastH ~= y then inner.lastH = y scroller:SetScrollChild(inner) end
	if scroller.UpdateScrollChildRect then scroller:UpdateScrollChildRect() end
	win.UpdateBar()
	-- Rows made this frame measure their text before it's drawn, and the first
	-- open after a reload came out half drawn. Lay it out once more next frame.
	if made then C_Timer.After(0, function() if win:IsShown() then win:Refresh() end end) end
end

---------------------------------------------------------------------------
-- What goes in the rows
---------------------------------------------------------------------------
local function iconOf(it)
	if not it then return nil end
	return (it.id and C_Item.GetItemIconByID and C_Item.GetItemIconByID(it.id)) or 134400
end
-- The Apply button of a gem or enchant that's in your bags
local function applyAct(t, label)
	local busy = GA.Apply.Busy(t)
	if GA.Apply.Sure(t) then label = "Sure?" elseif busy then label = "..." end
	local tip = t.kind == "gem"
		and (t.fromID and ("Puts %s in, in place of %s, which is destroyed. It asks once more."):format(t.to, t.from) or ("Puts %s in the empty socket."):format(t.to))
		or ("Puts %s on your %s."):format(t.to, GA.SLOT_NAME[t.at]:lower()) .. (t.from and " The game asks before it replaces the one you have." or "")
	return { label = label or "Apply", tip = tip, disabled = busy or GA.Apply.Busy(), arm = t.kind == "ench" and t or nil,
		-- (a click that gets here on an enchant means the secure button couldn't be shown)
		fn = function()
			if t.kind == "gem" then return GA.Apply.Gem(t) end
			local why = GA.Apply.Blocked(t)
			if why then print(P .. why) end
		end }
end
-- "Apply next (3)": press it again and again
local function applyNext(mode)
	local t, n = GA.Apply.Next(mode)
	if not t then return nil end
	local act = applyAct(t, ("Apply (%d)"):format(n))
	act.tip = act.tip .. "\nKeep pressing: each press does the next one you have in your bags."
	return act
end
local function plainName(it)
	return it and (it.name or (it.link and it.link:match("%[(.-)%]"))) or "empty"
end
-- "Hero 3/6, ilvl 259"
local function trackText(it)
	if not it then return "" end
	local t = it.trackName and it.upCur and ("%s %d/%d"):format(it.trackName, it.upCur, it.upMax or 0) or nil
	return (t and (t .. ", ") or "") .. "ilvl " .. (it.ilvl or "?")
end
-- "upgrade to Hero 5/6 (ilvl 272) for 60 Hero crests"
local function upText(u)
	local price = u.cost == 0 and "free: you've reached this item level in this slot before"
		or ("for %d %s crests%s"):format(u.cost, u.tier, (u.free or 0) > 0 and (", the first %s free"):format(u.free == 1 and "rank" or u.free .. " ranks") or "")
	return ("upgrade to %s %d/%d (ilvl %d)%s%s"):format(u.tier, u.rank, u.max, u.ilvl, u.cost == 0 and ", " or " ", price)
end
-- the tracks your Warband discount covers, for a note over the crest lists
local function discountText()
	if not ns.CrestPrice then return nil end
	local parts, low = {}, nil
	for _, tier in ipairs({ "Adventurer", "Veteran", "Champion", "Hero", "Myth" }) do
		local price, less = ns.CrestPrice(tier)
		if less then parts[#parts + 1] = tier low = price end
	end
	return low and ("Warband discount: %s ranks cost you %d crests, not 20."):format(table.concat(parts, ", "), low) or nil
end
local function crestsHeld()
	if not ns.CrestCount then return "" end
	local parts = {}
	for _, tier in ipairs({ "Adventurer", "Veteran", "Champion", "Hero", "Myth" }) do
		local n = ns.CrestCount(tier)
		if n > 0 then parts[#parts + 1] = tier .. " " .. n end
	end
	return table.concat(parts, ", ")
end

-- the Catalyst: what to convert now ("now"), and what the next charge is for
local function catalystRow(e, r, mode, later, indent)
	local it = e.cand.it
	local base = it.base or it
	local sub = ("%s  %s  %s, %s"):format(GA.SLOT_NAME[e.slot], GREY .. "·|r", trackText(base), e.cand.worn and "worn" or "in bags")
	if not later and it.up then sub = sub .. "\n" .. YELLOW .. "Also " .. upText(it.up) .. "|r" end
	return { key = "cat" .. (later and "2" or "") .. e.slot .. base.link, link = base.link, icon = iconOf(base), title = base.link, sub = sub, dim = later, indent = indent,
		short = GREY .. (later and "keep for this" or indent and GA.SLOT_NAME[e.slot] or "Convert at the Catalyst") .. "|r",
		warn = not later and not e.cand.catBoth and ("Only your " .. tagOf(mode) .. " set wants this converted: charges can't be taken back.") or nil,
		tip = "Converting keeps its item level, stats, sockets and effect, and makes it count toward your set. The set bonus comes from all the pieces together." }
end
local function charges(n) return ("%d charge%s"):format(n, n == 1 and "" or "s") end

-- Everything worth doing now, as blocks of rows with one gain each
local function todoBlocks(r, mode, p)
	local blocks = {}
	local function add(gain, list) blocks[#blocks + 1] = { gain = gain, rows = list, n = #blocks } end
	local count = 0
	-- 1. swaps
	for _, s in ipairs(r.swaps) do
		local it = s.cand.it
		local base = it.base or it
		local g = pct(s.gain, p)
		local sub = ("%s  %s  replaces %s"):format(GA.SLOT_NAME[s.slot], GREY .. "·|r", s.from and (s.from.link or plainName(s.from)) or "nothing")
		local short = GREY .. GA.SLOT_NAME[s.slot]
		if it.up then
			sub = sub .. "\n" .. YELLOW .. "Then " .. upText(it.up) .. "|r " .. GREY .. "(counted in the gain)|r"
			short = short .. (", then %d/%d"):format(it.up.rank, it.up.max)
		end
		if it.cat then
			sub = sub .. "\n" .. YELLOW .. "Then convert it at the Catalyst|r " .. GREY .. "(counted in the gain)|r"
			short = short .. ", then convert"
		end
		if not s.cand.both then
			sub = sub .. "\n" .. "|cffffaa33Only the " .. GA.MODE_NAME[mode] .. " set wants this.|r"
			short = short .. "  |cffffaa33" .. tagOf(mode) .. " only"
		end
		count = count + 1
		add(g, { {
			key = "swap" .. s.slot .. base.link, link = base.link, icon = iconOf(base), title = base.link, gain = g, sub = sub, short = short .. "|r",
			tip = (it.known and (it.known .. "\n") or "") .. "Why: " .. GA.Explain(it, s.slot, mode),
			act = { label = "Equip", tip = "Equip just this piece (" .. GA.SLOT_NAME[s.slot] .. ").",
				fn = function() equipPieces({ s }) end },
		} })
	end
	-- 2. Catalyst conversions: their gain is for all of them together
	local cat = r.cat
	if cat then
		local n, g = #cat.list, pct(cat.gain, p)
		local pieces = ("Your planned set then has %d set pieces (you wear %d now)."):format(r.tierBest or 0, r.tierWorn or 0)
		local held = ("Uses %d of your %s."):format(n, charges(r.charges))
		count = count + n
		if n == 1 then
			local e = catalystRow(cat.list[1], r, mode)
			e.gain, e.sub = g, e.sub .. "\n" .. GREY .. held .. " " .. pieces .. "|r"
			add(g, { e })
		else
			local list = {}
			if fold(list, "cat", true, { title = ("Convert %d pieces at the Catalyst"):format(n), short = GREY .. "together|r", gain = g,
				extra = held .. " " .. pieces }) then
				for _, c in ipairs(cat.list) do list[#list + 1] = catalystRow(c, r, mode, false, 18) end
			end
			add(g, list)
		end
	end
	-- 3. crests on what you already wear
	for _, s in ipairs(r.spend or {}) do
		if s.worn then
			local base, g = s.cand.it.base, pct(s.gain, p)
			count = count + 1
			add(g, { {
				key = "crest" .. s.slot .. base.link, link = base.link, icon = iconOf(base), title = base.link, gain = g,
				short = ("%sUpgrade to %d/%d, %s|r"):format(GREY, s.up.rank, s.up.max, s.up.cost == 0 and "free" or s.up.cost .. " crests"),
				sub = ("%s  %s  now %s\n%s"):format(GA.SLOT_NAME[s.slot], GREY .. "·|r", trackText(base), YELLOW .. upText(s.up):gsub("^u", "U") .. "|r"),
				tip = "Upgrade it at the item upgrade vendor.",
			} })
		end
	end
	-- 4. gems and enchants: the ones in your bags first, with a button that puts them on
	local todo = r.todo and GA.Apply.List(r.mode) or {}
	if #todo > 0 then
		local list, dps = {}, 0
		local group = #todo > 1
		local indent = group and 18 or nil
		for i, t in ipairs(todo) do
			if not t.noDps then dps = dps + 1 end
			local base = t.it and (t.it.base or t.it)
			list[i] = {
				key = t.kind .. t.slot .. t.to, link = base and base.link, icon = iconOf(base), dim = t.noDps, indent = indent,
				title = (t.noDps and DIM or "|cffffffff") .. (t.kind == "gem" and "Gem: " or t.opt and t.opt.rune and "Engrave: " or "Enchant: ") .. t.to .. "|r",
				short = GREY .. GA.SLOT_NAME[t.slot] .. (t.noDps and ", optional" or "") .. "|r",
				sub = t.text:gsub("^%l", string.upper) .. "\n" .. GREY .. "On|r " .. (base and (base.link or plainName(base)) or GA.SLOT_NAME[t.slot])
					.. (t.noDps and ("\n" .. DIM .. "Adds no " .. (GA.Throughput() == "HPS" and "healing" or "damage") .. ".|r") or "")
					.. (t.have and ("\n" .. GREEN .. (t.weak and "A lower quality one is in your bags" or "In your bags") .. "|r"
						.. (t.at and "" or GREY .. ": put the piece on first|r")) or ""),
				act = t.have and t.at and applyAct(t) or nil,
			}
		end
		count = count + dps
		local g = dps > 0 and (r.finishPct or 0) or nil
		if not group then
			list[1].gain = g
			add(g or -1, list)
		else
			local out = {}
			if fold(out, "gems", #todo <= 3, { title = dps > 0 and ("Gems and enchants  " .. GREY .. "(%d)|r"):format(#todo) or DIM .. "Optional enchants|r",
				gain = g, act = applyNext(r.mode), extra = "The gain is for all of them together." }) then
				for _, e in ipairs(list) do out[#out + 1] = e end
			end
			add(g or -1, out)
		end
	end
	table.sort(blocks, function(a, b)
		if a.gain ~= b.gain then return a.gain > b.gain end
		return a.n < b.n
	end)
	return blocks, count
end

-- What to save up for: the next Catalyst charge, and one more rank on each piece
local function laterRows(r, mode, p, out)
	local ranks = 0
	for _, c in pairs(r.best) do
		local it = c.it
		if it.upCur and it.upMax and it.upCur < it.upMax then ranks = ranks + 1 end
	end
	local nxt, held = r.catNext, r.charges or 0
	if ranks == 0 and not nxt and held == 0 then return end
	local label = ranks > 0 and ("Later: %d piece%s to upgrade"):format(ranks, ranks == 1 and "" or "s") or "Later: Catalyst charges"
	if not fold(out, "later", false, { title = GREY .. label .. "|r", extra = "What to save up for: which piece to upgrade next as you earn crests, and what your next Catalyst charge is for." }) then return end
	if nxt then
		out[#out + 1] = { header = nxt.extra == 1 and "With your next Catalyst charge" or ("With %d more Catalyst charges"):format(nxt.extra),
			right = GREEN .. ("%+.1f%%|r"):format(pct(nxt.gain, p)) }
		for _, e in ipairs(nxt.list) do if not e.already then out[#out + 1] = catalystRow(e, r, mode, true) end end
	elseif not r.cat and held > 0 and held < GA.CATALYST.max then
		out[#out + 1] = { text = GREY .. ("Catalyst: nothing you carry is worth a charge now, so save your %s.|r"):format(charges(held)) }
	end
	local list = GA.UpgradeOptions(mode)
	if #list == 0 then return end
	out[#out + 1] = { header = "Upgrade next, as you earn crests", right = GREY .. "per rank|r",
		tip = ("The gain from one more rank on each piece of your %s set, after the upgrades above, best first."):format(GA.MODE_NAME[mode]) }
	out[#out + 1] = { text = GREY .. ("Crests you hold: %s.|r"):format(crestsHeld() ~= "" and crestsHeld() or "none") }
	local less = discountText()
	if less then out[#out + 1] = { text = GREEN .. less .. "|r", tip = "Another of your characters finished these tracks this season." } end
	for i, u in ipairs(list) do
		local it = u.it.base or u.it
		local cost = u.cost == 0 and "free" or ("%d %s crests"):format(u.cost, u.track or "")
		out[#out + 1] = {
			key = "rank" .. u.slot .. it.link, link = it.link, icon = iconOf(it), title = it.link, gain = u.pct, short = GREY .. cost .. "|r",
			sub = ("%s  %s  %s, %d rank%s left, next: %s"):format(GA.SLOT_NAME[u.slot], GREY .. "·|r", trackText(u.it), u.steps, u.steps == 1 and "" or "s", cost),
			dim = i > 6,
		}
	end
end

-- Secondary stats, how the two sets differ, and effects it can't score
local function statRows(r, all, mode, out)
	local otherMode = mode == "aoe" and "st" or "aoe"
	local unknown = {}
	for _, c in pairs(r.best) do if c.it.unknown then unknown[#unknown + 1] = c.it.link end end
	if not fold(out, "stats", false, { title = GREY .. "Stats and set details|r",
		short = #unknown > 0 and ("|cffffaa33%d effect%s not scored|r"):format(#unknown, #unknown == 1 and "" or "s") or nil,
		extra = "Secondary stats now and after the plan, tier pieces, and how your two sets differ." }) then return end
	local function statLine(label, rr, tier)
		if not rr then return nil end
		local sp = {}
		for _, s in ipairs({ { "mastery", "Mastery" }, { "crit", "Crit" }, { "haste", "Haste" }, { "vers", "Vers" } }) do
			local raw, after = GA.Percent(s[1], rr[s[1]] or 0)
			local lost = raw - after
			sp[#sp + 1] = lost > 0.05 and ("%s %.1f%% |cffff7744(-%.1f)|r"):format(s[2], after, lost)
				or ("%s %.1f%%"):format(s[2], after)
		end
		return ("%s  %s  " .. GREY .. "tier %d|r"):format(label, table.concat(sp, "  "), tier or 0)
	end
	out[#out + 1] = { text = statLine(GREY .. "Now|r", r.rWorn, r.tierWorn), tipTitle = "Secondary stats",
		tip = "After diminishing returns, from gear only. Past 30% each further 10% is worth 10% less; the red number is what that costs." }
	if #r.swaps > 0 then out[#out + 1] = { text = statLine(GREEN .. "Plan|r", r.rBest, r.tierBest) } end
	local other = all[otherMode]
	if other then
		local diff = {}
		for _, slot in ipairs({ 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17 }) do
			local a, b = r.best[slot], other.best[slot]
			if a and b and a.it ~= b.it then diff[#diff + 1] = GA.SLOT_NAME[slot] end
		end
		out[#out + 1] = { text = #diff == 0 and (GREY .. "Both sets are the same gear: no swapping between content.|r")
			or (GREY .. ("The %s set differs in: %s|r"):format(GA.MODE_NAME[otherMode], table.concat(diff, ", "))) }
	end
	if r.todo and #GA.Apply.List(r.mode) == 0 then out[#out + 1] = { text = GREY .. "Gems and enchants:|r " .. GREEN .. "all set|r" } end
	if #unknown > 0 then
		out[#out + 1] = { text = "|cffffaa33Effects not scored (sim these):|r " .. table.concat(unknown, ", ") }
	end
end

local function planRows(r, all, mode, p, out, blocks)
	if not r.cat and (r.charges or 0) >= GA.CATALYST.max then
		out[#out + 1] = { text = "|cffffaa33You're at the Catalyst charge cap (" .. r.charges .. "), but nothing you carry is worth converting now.|r" }
	end
	for _, b in ipairs(blocks) do
		for _, e in ipairs(b.rows) do out[#out + 1] = e end
	end
	if #blocks == 0 then out[#out + 1] = { text = GREEN .. "Nothing left to do now.|r" } end
	out[#out + 1] = { gap = 8 }
	laterRows(r, mode, p, out)
	statRows(r, all, mode, out)
end

---------------------------------------------------------------------------
-- Craft: what to craft, in order, and every craftable piece ranked
---------------------------------------------------------------------------
local AGAINST = {
	{ text = "Your gear fully upgraded", value = "maxed", tip = "Your pieces are counted at the top of their upgrade tracks, so a craft only ranks high if it stays good. The fairest use of your Sparks." },
	{ text = "Your gear today", value = "now", tip = "Your pieces as they are now, plus the crests you hold: what a craft would add tonight." },
}
local EPIC = "|cffa335ee"
-- "Bracers and Boots" for the pieces that use your embellishments
local function embsWorn(list)
	local t = {}
	for _, e in ipairs(list or {}) do t[#t + 1] = plainName(e.it) end
	return table.concat(t, " and ")
end
local function craftRow(c, n, j, p, opts)
	local C = GA.Craft
	local it, d = c.it, c.it.craft
	local name = C.Name(c.id)
	local stats, reagent = C.StatText(it)
	local dot = GREY .. "  ·  |r"
	local line = { GA.SLOT_NAME[c.slot] }
	if it.addEmb then line[#line + 1] = it.addEmb.name
	elseif d.emb then line[#line + 1] = "its own embellishment" end
	if d.prof then line[#line + 1] = "Engineers only" end
	local sub = { table.concat(line, dot) }
	local old = c.old
	local same = old and old.id == c.id
	-- only the plan spells out the rest; the ranked list keeps to one line and its tooltip
	local fit
	if c.strip then fit = ("recraft your %s without its embellishment (2 at most)"):format(plainName(c.strip.it)) end
	if opts.full then
		local x = c.extras or {}
		local add = {}
		if x.ench then add[#add + 1] = x.ench.name end
		if x.gem then add[#add + 1] = x.gem.name end
		if x.socket then add[#add + 1] = "a socket (your old piece has one)" end
		sub[#sub + 1] = GREY .. (same and "recraft the one you have" or old and ("replaces " .. plainName(old) .. ", ilvl " .. (old.ilvl or "?")) or "an empty slot")
			.. (#add > 0 and ("; then add " .. table.concat(add, ", ")) or "") .. "|r"
	elseif same then sub[1] = sub[1] .. dot .. GREY .. "recraft yours|r" end
	local warn = {}
	if fit then warn[1] = (fit:gsub("^r", "R")) end
	if c.same then
		local t = {}
		for _, id in ipairs(c.same) do t[#t + 1] = C.Name(id) end
		sub[#sub + 1] = GREY .. "Just as good: " .. table.concat(t, ", ") .. "|r"
	end
	if c.pair then warn[#warn + 1] = (c.pair == "Main hand and off hand" and "Craft both weapons: %+.1f%% together" or "Craft both " .. c.pair .. " pieces: %+.1f%% together"):format(pct(c.pairGain, p)) end
	-- the tooltip: the crafting order, then why
	local t = {}
	t[#t + 1] = ("|cffffffffCrafting order|r\nItem level %d%s"):format(it.ilvl, it.ilvl > C.TOP and (", from %d with 10 Ascendant Venomstones (do that last)"):format(C.TOP) or ", with Myth Mistcrests at top quality")
	if reagent then t[#t + 1] = "Stats: " .. reagent .. " (" .. stats .. ")"
	elseif stats then t[#t + 1] = "Stats: " .. stats .. " (fixed)" end
	if it.addEmb then t[#t + 1] = "Embellishment: " .. it.addEmb.name .. ", " .. C.EmbTip(it.addEmb)
	elseif d.emb then t[#t + 1] = "Comes with its own embellishment, one of your 2."
	elseif d.pick == 1 then t[#t + 1] = "Takes Engineering gadgets, not embellishments that add damage."
	elseif c.blocked then t[#t + 1] = "No embellishment: both of your 2 are taken" .. (opts.full and " by crafts and gear that use them better" or " by " .. embsWorn(j.embs)) .. "."
	else t[#t + 1] = "No embellishment helps here." end
	t[#t + 1] = (C.IsTwoHander(it) and "4" or "2") .. " Sparks of Tides"
	if #(c.alts or {}) > 1 then
		t[#t + 1] = "\n|cffffffffEmbellishments on it, best first|r"
		for i, a in ipairs(c.alts) do
			if i > 4 then break end
			t[#t + 1] = ("%+.2f%%  %s"):format(pct(a.gain, p), a.e.name)
		end
	end
	if it.known then t[#t + 1] = "\n" .. it.known end
	return {
		icon = iconOf(it), title = ("%s%d.|r  %s%s|r"):format(GREY, n, EPIC, name), sub = table.concat(sub, "\n"),
		key = (opts.full and "craft" or "all") .. c.id .. c.slot, tipFull = true, warn = #warn > 0 and table.concat(warn, "\n") or nil,
		short = stats and (GREY .. stats .. "|r") or nil,
		gain = pct(c.gain, p), dim = opts.dim, tipTitle = EPIC .. name .. "|r", tip = table.concat(t, "\n"),
	}
end
local function craftRows(j, p, out)
	out[#out + 1] = { chips = AGAINST, label = "Against", sel = GA.Craft.Against(), set = function(v)
		GA.Craft.SetAgainst(v)
		win:Refresh()
	end }
	local show = j and (j.state ~= "work" and j or j.was)
	if not show then
		out[#out + 1] = { text = GREY .. "Trying every craft with every stat and embellishment...|r" }
		return
	end
	if show.state == "failed" then
		out[#out + 1] = { text = GREY .. "The ranking stopped on an error. Press the other choice above to try again.|r" }
		return
	end
	out[#out + 1] = { header = "Craft in this order", right = GREY .. "gain|r",
		tip = "Embellished and plain crafts together, never more than 2 embellished. Each gain counts the crafts above it.\n\nAt item level 331 (weapons, necks and trinkets 337). Embellishment values are estimates from spell data unless your profile has them simmed." }
	if #show.plan == 0 then
		out[#out + 1] = { text = GREEN .. "Nothing you can craft beats this gear.|r" }
	else
		for i, c in ipairs(show.plan) do out[#out + 1] = craftRow(c, i, show, p, { full = true }) end
	end
	local worn = #show.embs > 0 and ("Your set already has %d embellished: %s."):format(#show.embs, embsWorn(show.embs)) or "Your set has no embellished pieces yet."
	out[#out + 1] = { gap = 8 }
	if #show.armor + #show.other == 0 then return end
	if not fold(out, "crafts", false, { title = GREY .. ("All %d craftable pieces, ranked|r"):format(#show.armor + #show.other),
		extra = worn .. " Each piece here is the only one you craft, with its best stats and an embellishment if it can have one." }) then return end
	for _, sec in ipairs({ { "Armor", show.armor }, { "Weapons, jewelry and trinkets", show.other } }) do
		if #sec[2] > 0 then
			out[#out + 1] = { header = sec[1], right = GREY .. "on its own|r" }
			for i, c in ipairs(sec[2]) do out[#out + 1] = craftRow(c, i, show, p, { dim = c.gain <= GA.MinGain(p) }) end
		end
	end
	if #show.cant > 0 then
		local t = {}
		for _, id in ipairs(show.cant) do t[#t + 1] = GA.Craft.Name(id) end
		out[#out + 1] = { text = "|cffff9944You can't wear these now|r" .. GREY .. ", both embellishments are taken: " .. table.concat(t, ", ") .. ".|r" }
	end
end
local function craftVerdict(j, p)
	equipB.fn = nil
	equipB:Hide()
	local show = j and (j.state ~= "work" and j or j.was)
	cardAccent:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)
	local first = show and show.plan[1]
	if not show then
		verdict:SetText("Working out your crafts...")
		verdictSub:SetText("")
	elseif not first then
		verdict:SetText(GREEN .. "No craft beats your gear|r")
		verdictSub:SetText(GREY .. (GA.Craft.Against() == "maxed" and "once it's fully upgraded" or "as it is today") .. "|r")
	else
		verdict:SetText(("%s%+.1f%%|r  Craft %s"):format(GREEN, pct(first.gain, p), GA.Craft.Name(first.id)))
		local n = #show.plan
		verdictSub:SetText(GREY .. (n > 1 and ("all %d crafts: %s%+.1f%%|r"):format(n, GREEN, pct(show.total, p)) or "the only craft worth making")
			.. GREY .. (j.state == "work" and "  |  " .. YELLOW .. "updating...|r" or "") .. "|r")
		cardAccent:SetColorTexture(0.4, 1, 0.4, 0.9)
	end
end

---------------------------------------------------------------------------
-- Loot: the season's loot, scored (GearAdvisor/Loot.lua)
---------------------------------------------------------------------------
local function lootIcon(link)
	return link and select(5, C_Item.GetItemInfoInstant(link)) or 134400
end
local function sourceIcon(src)
	if src.enc and EJ_GetCreatureInfo then
		local icon = select(5, EJ_GetCreatureInfo(1, src.enc))
		if icon then return icon end
	end
	local img = EJ_GetInstanceInfo and select(6, EJ_GetInstanceInfo(src.job.ej))
	return img or 134400
end
local function srcName(src)
	return src.boss and (src.boss .. GREY .. "  " .. src.job.name .. "|r") or src.job.name
end
-- the drops and places on view: as they drop, or as Voidcore rolls
local function lootView()
	local L = GA.Loot
	if L.Settings().core then return L.coreItems, L.coreSources, true end
	return L.items, L.sources, false
end
-- "Myth 1/6 (ilvl 318)" for a Voidcore roll there
local function rollText(job, enc)
	local text, ilvl = GA.Loot.CoreReward(job, enc)
	return text and ("%s (ilvl %d)"):format(text, ilvl) or "?"
end
-- places by what one roll is worth on average, best first
local function rollRanking(mode)
	local list = {}
	for _, src in ipairs(GA.Loot.coreSources) do if (src.avg[mode] or 0) > 0 then list[#list + 1] = src end end
	table.sort(list, function(a, b) return a.avg[mode] > b.avg[mode] end)
	return list
end
-- the best dungeon and raid boss to farm, for the verdict
local function lootBest(mode)
	local L = GA.Loot
	local bestD, bestR
	for _, src in ipairs(select(2, lootView())) do
		local a = src.avg[mode] or 0
		if src.job.kind == "dungeon" then
			if a > 0 and (not bestD or a > bestD.avg[mode]) then bestD = src end
		elseif a > 0 and (not bestR or a > bestR.avg[mode]) then bestR = src end
	end
	return bestD, bestR
end
local function keyAdvice(key)
	local L = GA.Loot
	if key < 0 then return nil end
	if key == 0 then
		return "Mythic 0: no key, no Great Vault slot from these runs. Keys of +2 and up give better loot and fill the vault."
	end
	local rw = L.KEY_REWARD[key]
	local t = ("Each %s key you finish ends with %s loot (ilvl %d); a week of them fills Great Vault slots with %s (ilvl %d).")
		:format("+" .. key, rw.drop, rw.dropIlvl, rw.vault, rw.vaultIlvl)
	-- the next step up, if there is one
	for _, k in ipairs(L.KEYS) do
		if k > key then
			local nx = L.KEY_REWARD[k]
			return t .. GREY .. (" Next step: +%d gives %d / vault %d.|r"):format(k, nx.dropIlvl, nx.vaultIlvl)
		end
	end
	return t .. GREY .. " That's the most a key gives; higher keys only add score.|r"
end

-- the Guide lists dungeon loot at Mythic 0 whatever your key: say so
local function guideNote(job)
	if job.kind ~= "dungeon" or (job.key or 0) < 2 then return "" end
	return ("\nIts dungeon loot shows Mythic 0 item levels; the gains GearAdvisor writes on each item there are for a %s drop."):format(GA.Loot.Level(job))
end

-- Dungeons: the higher share of drops that are upgrades first, then the
-- bigger average gain a drop.
local function dungeonFirst(a, b, mode)
	local ca = (a.up[mode] or 0) / math.max(1, a.n)
	local cb = (b.up[mode] or 0) / math.max(1, b.n)
	if math.abs(ca - cb) > 1e-6 then return ca > cb end
	return (a.avg[mode] or 0) > (b.avg[mode] or 0)
end

local function lootRows(r, mode, p, out)
	local L = GA.Loot
	local s = L.Settings()
	L.Request()
	-- 1. what you can run: one line, opened by Change
	local nothing = s.key < 0 and s.raid == 0
	local filter = {}
	out[#out + 1] = filter
	local choices = {}
	local keyOpts = { { text = "None", value = -1, tip = "Leave Mythic+ out." } }
	for _, k in ipairs(L.KEYS) do
		local rw = L.KEY_REWARD[k]
		keyOpts[#keyOpts + 1] = { text = k == 0 and "M0" or ("+" .. k), value = k,
			tip = k == 0 and "Mythic 0 dungeons (no key)."
				or ("The highest key you can finish.\nEnd of run: %s (ilvl %d)\nGreat Vault: %s (ilvl %d)"):format(rw.drop, rw.dropIlvl, rw.vault, rw.vaultIlvl) }
	end
	choices[#choices + 1] = { chips = keyOpts, label = "Mythic+", sel = s.key, set = function(v) L.Set("key", v) end }
	local raidOpts = { { text = "None", value = 0, tip = "Leave the raid out." } }
	for _, d in ipairs(L.RAID_DIFFS) do
		raidOpts[#raidOpts + 1] = { text = L.DIFF_NAME[d], value = d,
			tip = ("The hardest raid difficulty you can clear.\nDrops on the %s track."):format(L.DIFF_TRACK[d]) }
	end
	choices[#choices + 1] = { chips = raidOpts, label = "Raid", sel = s.raid, set = function(v) L.Set("raid", v) end }
	choices[#choices + 1] = { chips = {
		{ text = "As they drop", value = false, tip = "Score each drop at the item level it drops at." },
		{ text = "Fully upgraded", value = true, tip = "Score each drop upgraded to the top of its track, against your gear upgraded to the top of its tracks too: a fair long-term comparison, whatever crests you hold today." },
	}, label = "Score", sel = s.upgraded and true or false, set = function(v) L.Set("upgraded", v) end }
	choices[#choices + 1] = { chips = {
		{ text = "Best drops", value = "picks", tip = "The single drops that would help most, best first." },
		{ text = "By source", value = "source", tip = "Each dungeon and raid boss, ranked by what one of its drops is worth to you on average." },
		{ text = "Every boss", value = "boss", tip = "Every dungeon and raid, boss by boss, with the upgrades each boss drops." },
	}, label = "Show", sel = s.show, set = function(v) L.Set("show", v) end }
	local held = L.CoresHeld()
	choices[#choices + 1] = { chips = {
		{ text = "Off", value = false, tip = "Score normal drops." },
		{ text = "On", value = true, tip = "Score every drop as a Nebulous Voidcore bonus roll gives it: at the Great Vault's item level for that key or difficulty, without the items your rolls already won there. Ranks where to spend one."
			.. (held and ("\nYou have %d."):format(held) or "") },
	}, label = "Voidcore", sel = s.core and true or false, set = function(v)
		if v and not s.core then L.Set("show", "source") end
		L.Set("core", v)
	end }
	local items, sources, core = lootView()
	local adv = not core and keyAdvice(s.key or -1)
	if core then
		local bits = {}
		if s.key >= 2 then bits[#bits + 1] = ("+%d key %s"):format(s.key, rollText({ kind = "dungeon", key = s.key })) end
		if s.raid > 0 then bits[#bits + 1] = ("%s boss %s"):format(L.DIFF_NAME[s.raid], rollText({ kind = "raid", diff = s.raid })) end
		adv = (held and ("You have %d Voidcore%s. "):format(held, held == 1 and "" or "s") or "")
			.. (#bits > 0 and ("One roll gives: " .. table.concat(bits, ", ") .. ".") or "")
		local lootSpec = GetLootSpecialization and GetLootSpecialization()
		if ns.isSecret(lootSpec) then lootSpec = nil end
		local mine = GetSpecialization and GetSpecialization()
		mine = mine and GetSpecializationInfo(mine)
		if lootSpec and lootSpec ~= 0 and lootSpec ~= mine then
			out[#out + 1] = { text = YELLOW .. "Your loot specialization is set to another spec: a roll would use that one's items. Change it before you roll.|r" }
		end
	end
	-- the line itself, with what the gains mean in its tooltip
	local open = nothing or win.filtersOpen
	local bits = {}
	if s.key >= 0 then bits[#bits + 1] = s.key == 0 and "M0" or "+" .. s.key end
	if s.raid > 0 then bits[#bits + 1] = L.DIFF_NAME[s.raid] end
	bits[#bits + 1] = s.show == "source" and "By source" or s.show == "boss" and "Every boss" or "Best drops"
	if s.upgraded then bits[#bits + 1] = "Fully upgraded" end
	if core then bits[#bits + 1] = "Voidcore" .. (held and (" (%d)"):format(held) or "") end
	local function toggle() win.filtersOpen = not win.filtersOpen or nil end
	filter.title, filter.tipTitle, filter.solo = nothing and "What can you run?" or table.concat(bits, GREY .. "  ·  |r"), "What the loot is scored for", true
	filter.tip = (adv and (adv .. "\n\n") or "") .. (core
		and "Gains are for one roll against your " .. GA.MODE_NAME[mode] .. " set. Every item left is taken as equally likely. Tier tokens are left out: it isn't known if a roll can give them. Items won with GearAdvisor or the SimulationCraft addon running are taken off the list."
		or "Gains are for one drop against your " .. GA.MODE_NAME[mode] .. " set. A dungeon's end-of-run loot comes from its whole table; raid loot is per boss. Tier tokens are scored as your tier piece, set bonus included.")
	if not nothing then
		filter.toggle = toggle
		filter.act = { label = open and "Done" or "Change", tip = "Key level, raid difficulty, and what to show.", fn = function() toggle() win:Refresh() end }
	end
	if open then for _, c in ipairs(choices) do out[#out + 1] = c end end
	if core and s.key == 0 then out[#out + 1] = { text = YELLOW .. "Mythic 0 is left out: a Voidcore needs a +2 key or higher.|r" } end
	if nothing then
		out[#out + 1] = { text = YELLOW .. "Pick a key level or a raid difficulty above.|r" }
		return
	end
	-- 2. not ready yet
	if L.state == "wait" then
		-- the loot lists are stored; only the item level of a new key level /
		-- difficulty is read from the Guide, once
		local n = L.waitGuide or 0
		local what = n == 1 and "1 place still needs" or (n .. " places still need")
		out[#out + 1] = { text = YELLOW .. what .. " its item level from the Adventure Guide (read once, then kept). "
			.. (InCombatLockdown() and "Waiting for combat to end." or "Close the Adventure Guide to continue.") .. "|r" }
	elseif L.state == "reading" or L.state == "scoring" then
		out[#out + 1] = { text = YELLOW .. (L.state == "reading" and "Reading this season's loot list..." or "Scoring the loot against your sets...") .. "|r" }
	end
	for _, job in ipairs(L.Problems()) do
		out[#out + 1] = { text = YELLOW .. job.name .. (job.problem == "none" and (" isn't in the Adventure Guide at " .. L.Level(job) .. ".|r")
			or ": the Adventure Guide hasn't sent its loot yet. Trying again in a minute; Re-check (under the gear icon) tries now.|r") }
	end
	if #items == 0 then
		if L.state == "ready" then out[#out + 1] = { text = GREY .. "No loot for your spec found at these levels.|r" } end
		return
	end
	local minPct = GA.MinGain(p) / p.baseDps * 100
	local function gainOf(e) return e.gain[mode] and e.gain[mode].pct end
	if s.show == "boss" then
		-- 3c. every instance, boss by boss, with that boss's upgrades
		local byJob = {}
		for _, e in ipairs(items) do
			if gainOf(e) then
				local j = byJob[e.job] or {}
				byJob[e.job] = j
				local k = e.enc or 0
				j[k] = j[k] or {}
				table.insert(j[k], e)
			end
		end
		local jobsSeen, jobList = {}, {}
		for _, e in ipairs(items) do
			if not jobsSeen[e.job] then jobsSeen[e.job] = true jobList[#jobList + 1] = e.job end
		end
		-- dungeons by their chance of an upgrade (then average gain), raids after in order
		local dsrc = {}
		for _, src in ipairs(sources) do if src.job.kind == "dungeon" then dsrc[src.job] = src end end
		local pos = {}
		for i, job in ipairs(jobList) do pos[job] = i end
		table.sort(jobList, function(a, b)
			if a.kind ~= b.kind then return a.kind == "dungeon" end
			if a.kind == "dungeon" and (dsrc[a] ~= nil) ~= (dsrc[b] ~= nil) then return dsrc[a] ~= nil end
			if a.kind == "dungeon" and dsrc[a] and dsrc[b] and dsrc[a] ~= dsrc[b] then
				local x, y = dsrc[a], dsrc[b]
				if dungeonFirst(x, y, mode) then return true end
				if dungeonFirst(y, x, mode) then return false end
			end
			return pos[a] < pos[b]
		end)
		for _, job in ipairs(jobList) do
			local j = byJob[job] or {}
			local ups = 0
			for _, list in pairs(j) do for _, e in ipairs(list) do if gainOf(e) > minPct then ups = ups + 1 end end end
			local shown = fold(out, "loot:" .. job.name, ups > 0, { title = YELLOW .. job.name .. "|r  " .. GREY .. "(" .. L.Level(job) .. ")|r",
				short = ups > 0 and (GREEN .. ups .. " upgrade" .. (ups == 1 and "" or "s") .. "|r") or (GREY .. "no upgrades|r") })
			-- bosses in the Guide's order, then anything not tied to one. A Mythic+
			-- dungeon's loot all comes from the chest at the end: one row for it.
			local order = {}
			if job.kind == "dungeon" then
				local all = {}
				for _, list in pairs(j) do for _, e in ipairs(list) do all[#all + 1] = e end end
				j = { [0] = all }
				order[1] = { enc = 0, name = core and "Voidcore roll" or "End-of-run chest" }
			end
			for _, b in ipairs(job.kind == "dungeon" and {} or job.bosses or {}) do order[#order + 1] = { enc = b.enc, name = b.name or L.BossName(b.enc) or "Boss" } end
			local known = {}
			for _, b in ipairs(order) do known[b.enc] = true end
			for k in pairs(j) do
				if not known[k] then
					local name = k ~= 0 and (L.BossName(k) or (j[k][1] and j[k][1].boss)) or nil
					order[#order + 1] = { enc = k, name = name or (k == 0 and "Anywhere in the raid" or "Boss") }
				end
			end
			for _, b in ipairs(shown and order or {}) do
				local list = j[b.enc] or {}
				table.sort(list, function(x, y) return gainOf(x) > gainOf(y) end)
				local good = {}
				for _, e in ipairs(list) do if gainOf(e) > minPct then good[#good + 1] = e end end
				local src = { job = job, enc = b.enc ~= 0 and b.enc or nil }
				out[#out + 1] = {
					key = job.name .. b.enc, indent = 12, short = GREY .. ("%d of %d|r"):format(#good, #list),
					icon = sourceIcon(src), title = (#good > 0 and "|cffffffff" or DIM) .. b.name .. "|r",
					sub = #good > 0 and (GREEN .. #good .. " upgrade" .. (#good == 1 and "" or "s") .. "|r" .. GREY .. (" of %d drops|r"):format(#list))
						or (GREY .. (#list > 0 and ("%d drops, none an upgrade"):format(#list) or "nothing for your spec") .. "|r"),
					gain = #good > 0 and gainOf(good[1]) or nil, dim = #good == 0,
					tip = core and ("A roll here gives one of these at " .. rollText(job, src.enc) .. ". The gain on the right is the best of them.")
						or job.kind == "dungeon" and "Each key you finish gives loot from the dungeon's whole table, whichever bosses you kill. The gain on the right is its best drop."
						or "The gain on the right is this boss's best drop.", tipTitle = b.name,
					openAct = { label = "Guide", tip = "Open " .. (job.kind == "dungeon" and job.name or b.name) .. " in the Adventure Guide." .. guideNote(job), fn = function() L.OpenGuide(job, src.enc) end },
				}
				for _, e in ipairs(good) do
					local gm = e.gain[mode]
					local slotName = GA.SLOT_NAME[gm.slot] or "?"
					out[#out + 1] = {
						link = e.link, icon = lootIcon(e.link), title = e.link, gain = gm.pct, indent = 38, key = job.name .. e.link, short = GREY .. slotName .. "|r",
						sub = slotName .. "  " .. GREY .. "·|r  " .. GREY .. trackText(e.it) .. "|r"
							.. (e.token and ("  " .. YELLOW .. "tier token|r") or "")
							.. (gm.same and ("  " .. YELLOW .. "replaces yours (ilvl " .. (gm.same.ilvl or "?") .. ")|r") or ""),
					}
				end
			end
		end
	elseif s.show == "source" and core then
		-- 3b, Voidcore: dungeons and bosses in one list, by what a roll is worth
		local list = rollRanking(mode)
		out[#out + 1] = { gap = 4 }
		out[#out + 1] = { header = "Best places to use a Voidcore", right = GREY .. "avg a roll|r" }
		if #list == 0 then out[#out + 1] = { text = GREEN .. "Nothing a roll can give beats your " .. GA.MODE_NAME[mode] .. " set at these levels. Save them.|r" } end
		for i, src in ipairs(list) do
			local up, best = src.up[mode] or 0, src.best[mode]
			local bg = best and best.gain[mode].pct or 0
			local sub = GREY .. L.Level(src.job) .. "  ·  " .. rollText(src.job, src.enc) .. "|r"
				.. (src.won > 0 and (GREY .. ("  ·  %d already won|r"):format(src.won)) or "")
				.. "\n" .. (up > 0 and GREEN or GREY) .. ("%d of %d an upgrade (%d%%)|r"):format(up, src.n, up / math.max(1, src.n) * 100 + 0.5)
			if best and bg > minPct then sub = sub .. GREY .. "  ·  best:|r " .. best.link .. " " .. GREEN .. ("%+.1f%%|r"):format(bg) end
			out[#out + 1] = {
				icon = sourceIcon(src), title = (i <= 3 and (YELLOW .. i .. ".|r ") or (GREY .. i .. ".|r ")) .. srcName(src), sub = sub,
				key = "roll" .. srcName(src), short = GREY .. ("%d of %d|r"):format(up, src.n), gain = src.avg[mode], dim = up == 0,
				tip = "The average is over every item a roll here can still give your spec (one that's no better counts as 0). Few items left and big upgrades make a good roll.",
				tipTitle = src.boss or src.job.name,
				openAct = { label = "Guide", tip = "Open it in the Adventure Guide." .. guideNote(src.job), fn = function() L.OpenGuide(src.job, src.enc) end },
			}
		end
	elseif s.show == "source" then
		-- 3b. each dungeon and boss
		local groups = { { kind = "dungeon", title = "Mythic+ dungeons" }, { kind = "raid", title = "Raid bosses" } }
		for _, g in ipairs(groups) do
			local list = {}
			for _, src in ipairs(sources) do if src.job.kind == g.kind then list[#list + 1] = src end end
			if g.kind == "dungeon" then
				table.sort(list, function(a, b) return dungeonFirst(a, b, mode) end)
			else
				table.sort(list, function(a, b) return (a.avg[mode] or 0) > (b.avg[mode] or 0) end)
			end
			if #list > 0 then
				out[#out + 1] = { gap = 4 }
				out[#out + 1] = { header = g.title .. "  " .. GREY .. "(" .. L.Level(list[1].job) .. ")|r", right = GREY .. "avg a drop|r" }
				for i, src in ipairs(list) do
					local up = src.up[mode] or 0
					local best = src.best[mode]
					local bg = best and best.gain[mode].pct or 0
					local sub = (up > 0 and (GREEN .. ("%d of %d drops are upgrades|r"):format(up, src.n)) or (GREY .. ("none of %d drops are upgrades|r"):format(src.n)))
					if best and bg > minPct then sub = sub .. GREY .. "  ·  best:|r " .. best.link .. " " .. GREEN .. ("%+.1f%%|r"):format(bg) end
					out[#out + 1] = {
						icon = sourceIcon(src), title = srcName(src), sub = sub, gain = src.avg[mode] or 0, short = GREY .. ("%d of %d|r"):format(up, src.n), dim = up == 0,
						tip = "The average is over every drop for your spec here (a drop that's no better counts as 0).",
						tipTitle = src.boss or src.job.name,
						openAct = { label = "Guide", tip = "Open it in the Adventure Guide." .. guideNote(src.job), fn = function() L.OpenGuide(src.job, src.enc) end },
					}
				end
			end
		end
	else
		-- 3a. the best single drops
		local list = {}
		for _, e in ipairs(items) do if gainOf(e) then list[#list + 1] = e end end
		table.sort(list, function(a, b) return gainOf(a) > gainOf(b) end)
		local ups = 0
		for _, e in ipairs(list) do if gainOf(e) > minPct then ups = ups + 1 end end
		out[#out + 1] = { gap = 4 }
		out[#out + 1] = { header = ("Best drops  " .. GREY .. "(%d upgrade%s)|r"):format(ups, ups == 1 and "" or "s"), right = GREY .. "gain|r" }
		if ups == 0 then
			out[#out + 1] = { text = GREEN .. "Nothing here beats your " .. GA.MODE_NAME[mode] .. " set at these levels.|r " .. GREY .. "Closest:|r" }
		end
		for i, e in ipairs(list) do
			if i > (ups == 0 and 5 or math.min(25, math.max(ups, 8))) then break end
			local gm = e.gain[mode]
			local it = e.it
			local slotName = GA.SLOT_NAME[gm.slot] or "?"
			local where = L.Where(e) .. "  " .. GREY .. "·|r  " .. L.Level(e.job)
			local sub = slotName .. "  " .. GREY .. "·|r  " .. where .. "\n" .. GREY .. trackText(it) .. "|r"
			if e.token then sub = sub .. "  " .. YELLOW .. "tier token: your " .. slotName:lower() .. " tier piece|r" end
			if gm.same then sub = sub .. "  " .. YELLOW .. "replaces yours (ilvl " .. (gm.same.ilvl or "?") .. ")|r" end
			if s.upgraded and it.upCur and it.upMax and it.upCur < it.upMax then sub = sub .. "  " .. GREY .. "(scored at " .. it.upMax .. "/" .. it.upMax .. ")|r" end
			local ok, why = pcall(GA.Explain, s.upgraded and GA.MaxedCopy(it) or it, gm.slot, mode)
			out[#out + 1] = {
				link = e.link, icon = lootIcon(e.link), title = e.link, gain = gm.pct, sub = sub, dim = gm.pct <= minPct, short = GREY .. L.Where(e) .. "|r",
				tip = ok and why and why ~= "" and ("Why: " .. why) or nil,
				openAct = { label = "Guide", tip = "Open " .. L.Where(e) .. " in the Adventure Guide." .. guideNote(e.job), fn = function() L.OpenGuide(e.job, e.enc) end },
			}
		end
	end
end

-- the verdict for Loot
local function lootVerdict(mode, p)
	local L = GA.Loot
	local s = L.Settings()
	local bestD, bestR = lootBest(mode)
	local items, _, core = lootView()
	equipB.fn = nil
	equipB:Show()
	if #items == 0 or not (bestD or bestR) then
		if L.state ~= "ready" then
			verdict:SetText(L.state == "wait" and "Waiting to finish..." or "Reading the loot list...")
			verdictSub:SetText(GREY .. "this season's loot for your spec|r")
		else
			verdict:SetText(GREEN .. "Nothing here beats your gear|r")
			verdictSub:SetText(GREY .. "at these levels; try a higher key or difficulty|r")
		end
		cardAccent:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)
		-- (no button while there's nothing to open)
		equipB:Hide()
		return
	end
	local main, other = bestD, bestR
	if bestR and (not bestD or bestR.avg[mode] > bestD.avg[mode]) then main, other = bestR, bestD end
	local function name(src) return src.boss and (src.boss .. " (" .. L.Level(src.job) .. ")") or (src.job.name .. " " .. L.Level(src.job)) end
	if core then -- the two best places, whichever kind
		local list = rollRanking(mode)
		main, other = list[1], list[2]
	end
	verdict:SetText(("%s%s|r %s"):format(GREEN, core and "Voidcore:" or "Farm", name(main)))
	local sub = { ("%s%+.1f%%|r a " .. (core and "roll" or "drop") .. ", %d upgrade%s"):format(GREEN, main.avg[mode], main.up[mode] or 0, (main.up[mode] or 0) == 1 and "" or "s") }
	if other then sub[#sub + 1] = ("then %s %s%+.1f%%|r"):format(name(other), GREEN, other.avg[mode]) end
	if L.state ~= "ready" then sub[#sub + 1] = YELLOW .. "updating...|r" end
	verdictSub:SetText(GREY .. table.concat(sub, "  |  ") .. "|r")
	cardAccent:SetColorTexture(0.4, 1, 0.4, 0.9)
	equipB:SetText("Open in Guide")
	equipB.tip = "Open " .. (main.boss or main.job.name) .. " in the Adventure Guide." .. guideNote(main.job)
	equipB.fn = function() L.OpenGuide(main.job, main.enc) end
	equipB:Enable()
end

GA.OnApplied = function() if win:IsShown() then win:Refresh() end end
win:HookScript("OnHide", function() GA.Apply.Uncover() end)
function win:Refresh()
	local p = GA.Profile()
	card.tip = nil
	paintMenu()
	for m, t in pairs(tabs) do t:Paint(m == GA.ViewMode()) t:Label() end
	if not p then
		specText:SetText("")
		verdict:SetText("No profile for your spec yet")
		verdictSub:SetText("Beast Mastery Hunter, Frost Mage, Havoc Demon Hunter, Holy Priest, all three Warrior specs, Retribution and Protection Paladin, and all three Death Knight specs have one.")
		equipB:Hide()
		showRows({})
		return
	end
	specText:SetText(GREY .. p.name .. "|r")
	local mode = GA.ViewMode()
	local r, all = GA.Result(mode)
	local view = GA.DB().view or "sets"
	if not viewBtns[view] or (view == "crafted" and not GA.Craft) then view = "sets" end -- (a view that's gone)
	for k, b in pairs(viewBtns) do b:Paint(k == view) end
	if not r then
		verdict:SetText("Reading your gear...")
		verdictSub:SetText("")
		equipB:Hide()
		showRows({})
		return
	end
	-- each side of the switch carries its set's gain over what you wear now
	for _, m in ipairs(GA.MODES) do
		local rm = all[m]
		if rm then
			local gain = pct(rm.score - rm.wornScore, p)
			tabs[m].gainText = gain > 0.05 and ("  " .. GREEN .. "%+.1f%%|r"):format(gain) or ""
			tabs[m].gainTip = gain > 0.05 and ("%+.1f%% over what you wear."):format(gain) or "You're wearing it."
			tabs[m]:Label()
		end
	end
	if view == "loot" then
		lootVerdict(mode, p)
		local out = {}
		lootRows(r, mode, p, out)
		showRows(out)
		return
	end
	if view == "crafted" then
		local j = GA.Craft.Get(mode)
		craftVerdict(j, p)
		local out = {}
		craftRows(j, p, out)
		showRows(out)
		return
	end
	equipB.fn = nil
	-- the verdict
	local blocks, count = todoBlocks(r, mode, p)
	local crestGain, cost = 0, {}
	for _, s in ipairs(r.spend or {}) do
		if s.worn then crestGain = crestGain + s.gain end
		cost[s.up.tier] = (cost[s.up.tier] or 0) + (s.up.cost or 0)
	end
	local gems = false
	for _, t in ipairs(r.todo or {}) do if not t.noDps then gems = true end end
	-- (pointing at it breaks the gain down)
	local tip = {}
	if #r.swaps > 0 then
		verdict:SetText(("%s%+.1f%%|r  %d piece%s to swap in"):format(GREEN, pct(r.score - r.wornScore, p), #r.swaps, #r.swaps == 1 and "" or "s"))
		tip[1] = ("Your best set is %s%+.1f%%|r over what you wear, for %s."):format(GREEN, pct(r.score - r.wornScore, p), TAB_LABEL[mode])
		cardAccent:SetColorTexture(0.4, 1, 0.4, 0.9)
	else
		verdict:SetText(GREEN .. "You're wearing your best gear|r")
		tip[1] = "For " .. TAB_LABEL[mode] .. ", from what you carry."
		cardAccent:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)
	end
	if r.cat then tip[#tip + 1] = ("Catalyst: %s%+.1f%%|r"):format(GREEN, pct(r.cat.gain, p)) end
	if crestGain > 0 then tip[#tip + 1] = ("Crests on what you wear: %s%+.1f%%|r"):format(GREEN, pct(crestGain, p)) end
	if gems then tip[#tip + 1] = ("Gems and enchants: %s%+.1f%%|r"):format(GREEN, r.finishPct or 0) end
	local costText = {}
	for tier, n in pairs(cost) do if n > 0 then costText[#costText + 1] = n .. " " .. tier end end
	table.sort(costText)
	if #costText > 0 then tip[#tip + 1] = GREY .. "Crests the plan spends: " .. table.concat(costText, ", ") .. "|r" end
	card.tip, card.tipTitle = tip, "What this adds up to"
	verdictSub:SetText(GREY .. (count == 0 and "nothing to do now" or ("%d thing%s to do now"):format(count, count == 1 and "" or "s")) .. "|r"
		.. (GA.Solving and GA.Solving() and "  " .. YELLOW .. "re-checking...|r" or ""))
	-- the main button
	local tag = tagOf(mode)
	equipB:Show()
	if #r.swaps > 0 then
		equipB:SetText("Equip all " .. tag)
		equipB.tip = ("Puts on all %d pieces, then saves them as the equipment set \"%s\"."):format(#r.swaps, SET_NAME[mode])
		equipB:Enable()
	elseif savedSetIsWorn(mode) then
		equipB:SetText(tag .. " set saved")
		equipB.tip = ("What you wear is already saved as \"%s\"."):format(SET_NAME[mode])
		equipB:Disable()
	else
		equipB:SetText("Save " .. tag .. " set")
		equipB.tip = ("Saves what you wear as the equipment set \"%s\", so the equipment manager can swap to it."):format(SET_NAME[mode])
		equipB:Enable()
	end
	-- the list
	local out = {}
	planRows(r, all, mode, p, out, blocks)
	showRows(out)
end

-- (kept for anything that still calls it)
function win:Show_() win:Refresh() end


GA.OnSolved = function() if win:IsShown() then win:Refresh() end end
if GA.Craft then GA.Craft.OnReady = function() if win:IsShown() and GA.DB().view == "crafted" then win:Refresh() end end end
GA.OnLootReady = function() if win:IsShown() and GA.DB().view == "loot" then win:Refresh() end end

-- a set saved or changed in the equipment manager: the button may change
local setWatch = CreateFrame("Frame")
pcall(setWatch.RegisterEvent, setWatch, "EQUIPMENT_SETS_CHANGED")
setWatch:SetScript("OnEvent", function() if win:IsShown() then win:Refresh() end end)

function GA.Toggle()
	if win:IsShown() then win:Hide() else win:Show() win:Refresh() end
end

---------------------------------------------------------------------------
-- Which set the moment calls for. Your talent loadout's name decides first
-- ("AoE", "M+", "Mythic", "Dungeon", "Cleave" -> AoE; "ST", "Single",
-- "Boss", "Raid" -> single target); otherwise a Mythic+ key means AoE.
-- Raid bosses differ, so in a raid only the loadout name decides.
---------------------------------------------------------------------------
local function loadoutName()
	if not (C_ClassTalents and C_Traits and PlayerUtil and PlayerUtil.GetCurrentSpecID) then return nil end
	local ok, name = pcall(function()
		local id = C_ClassTalents.GetLastSelectedSavedConfigID(PlayerUtil.GetCurrentSpecID())
		local info = id and C_Traits.GetConfigInfo(id)
		return info and info.name
	end)
	return ok and type(name) == "string" and not ns.isSecret(name) and name or nil
end

local function wantedMode()
	local name = loadoutName()
	local n = name and name:lower() or ""
	-- a loadout you tagged yourself: /varuz gear loadout st|aoe
	local tagged = name and (GA.DB().loadoutModes or {})[name]
	if tagged then return tagged, ("talents \"%s\""):format(name) end
	if n:find("aoe") or n:find("m%+") or n:find("mythic") or n:find("dungeon") or n:find("cleave") then
		return "aoe", ("talents \"%s\""):format(name)
	end
	if n:find("%f[%a]st%f[%A]") or n:find("single") or n:find("boss") or n:find("raid") then
		return "st", ("talents \"%s\""):format(name)
	end
	local active = C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive and C_ChallengeMode.IsChallengeModeActive()
	local _, kind, diff = GetInstanceInfo()
	if active or (kind == "party" and (diff == 8 or diff == 23)) then return "aoe", "Mythic dungeon" end
	return nil
end

local lastNudge = {}
local function nudge()
	if InCombatLockdown() then return end
	local p = GA.Profile()
	local mode, why = wantedMode()
	if not (p and mode) then return end
	local d = GA.DB()
	if d.mode ~= (mode == "aoe" and "aoe" or nil) then
		d.mode = mode == "aoe" and "aoe" or nil
		if win:IsShown() then win:Refresh() end
	end
	local r = GA.Result(mode)
	if not r or #r.swaps == 0 then return end
	local gain = pct(r.score - r.wornScore, p)
	if gain < 0.3 then return end
	if d.autoSwap then
		print(P .. ("%s: equipping your %s set (%+.1f%%)"):format(why, GA.MODE_NAME[mode], gain))
		equipBest(mode)
		return
	end
	if lastNudge[mode] and GetTime() - lastNudge[mode] < 300 then return end
	lastNudge[mode] = GetTime()
	print(P .. ("%s: your %s set is %+.1f%% over what you wear. |cffffd100/varuz gear equip %s|r (or /varuz gear auto on)"):format(
		why, GA.MODE_NAME[mode], gain, mode))
end

local nev = CreateFrame("Frame")
for _, e in ipairs({ "TRAIT_CONFIG_UPDATED", "CHALLENGE_MODE_START", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
	pcall(nev.RegisterEvent, nev, e)
end
local nudgeWaiting = false
nev:SetScript("OnEvent", function(_, event)
	-- after a fight, only finish a nudge that combat held back
	if event == "PLAYER_REGEN_ENABLED" and not nudgeWaiting then return end
	nudgeWaiting = InCombatLockdown()
	C_Timer.After(2, function()
		if InCombatLockdown() then nudgeWaiting = true return end
		nudgeWaiting = false
		pcall(nudge)
	end)
end)

-- /varuz gear [aoe | st | equip [st|aoe] | auto on|off | crests on|off | loadout st|aoe|clear | reset | weight <stat> <n>]
function ns.GearCommand(arg)
	arg = (arg or ""):lower()
	local d = GA.DB()
	if arg == "" then GA.Toggle() return end
	if arg == "aoe" or arg == "st" then
		d.mode = arg == "aoe" and "aoe" or nil
		print(P .. "GearAdvisor shows your " .. GA.MODE_NAME[arg] .. " set")
	elseif arg == "loot" then
		GA.Loot.Status()
	elseif arg == "lootalert" then
		GA.LootAlertTest()
	elseif arg == "toast" then
		GA.ToastTest()
	elseif arg:match("^equip") then
		local m = arg:match("^equip%s+(%a+)")
		equipBest((m == "aoe" or m == "st") and m or nil)
	elseif arg:match("^auto") then
		d.autoSwap = arg:match("on") and true or nil
		print(P .. "GearAdvisor " .. (d.autoSwap and "equips the matching set by itself when your talent loadout or a Mythic+ key calls for it (out of combat)"
			or "only suggests the matching set"))
	elseif arg:match("^crests") then
		d.crests = nil
		if arg:match("off") then d.crests = false end
		GA.Invalidate(true)
		print(P .. "GearAdvisor " .. (d.crests == false and "weighs pieces as they are now"
			or "also weighs pieces upgraded with the crests you hold"))
	elseif arg:match("^catalyst") then
		d.catalyst = nil
		if arg:match("off") then d.catalyst = false end
		GA.Invalidate(true)
		print(P .. "GearAdvisor " .. (d.catalyst == false and "leaves the Catalyst out of the plan" or "plans your Catalyst charges too"))
	elseif arg == "status" then
		-- what GearAdvisor sees (for troubleshooting)
		local p, id = GA.Profile()
		local _, all = GA.Result()
		local n = 0
		for _ in pairs(all or {}) do n = n + 1 end
		local b = _G.VaruzForeverGearAdvisorSheetButton
		print(P .. ("GearAdvisor: spec %s, profile %s, sets solved %d, solving %s, sheet icon %s"):format(
			tostring(id or (GetSpecialization and GetSpecialization())), p and p.name or "none", n,
			tostring(GA.Solving and GA.Solving()), b and (b:IsVisible() and "shown" or "made, hidden") or "not made"))
	elseif arg:match("^loadout") then
		local m = arg:match("^loadout%s+(%a+)")
		local name = loadoutName()
		if not name then print(P .. "no saved talent loadout is active") return end
		d.loadoutModes = d.loadoutModes or {}
		if m == "st" or m == "aoe" then
			d.loadoutModes[name] = m
			print(P .. ("talent loadout \"%s\" now goes with your %s set"):format(name, GA.MODE_NAME[m]))
		else
			d.loadoutModes[name] = nil
			print(P .. ("talent loadout \"%s\": back to guessing from its name"):format(name))
		end
		pcall(nudge)
	elseif arg == "reset" then
		local _, id = GA.Profile()
		GA.WeightOverrides(id)
		if id and d.weights then d.weights[id] = nil end
		GA.Invalidate(true)
		print(P .. "GearAdvisor weights back to the profile's (this spec)")
	else
		local stat, n = arg:match("^weight%s+(%a+)%s+([%d%.]+)")
		local _, id = GA.Profile()
		if stat and tonumber(n) and id then
			GA.WeightOverrides(id, true)[stat:lower()] = tonumber(n)
			GA.Invalidate(true)
			print(P .. ("GearAdvisor: %s weight is now %s (both sets, this spec)"):format(stat:lower(), n))
		else
			print(P .. "/varuz gear [aoe | st | equip [st|aoe] | auto on|off | crests on|off | catalyst on|off | loadout st|aoe|clear | status | reset | weight <" .. GA.PrimaryName():lower() .. "|mastery|crit|haste|vers|wdps> <number>]")
		end
	end
	if win:IsShown() then win:Refresh() end
end
