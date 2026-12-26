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
--   [ Single target +1.2% ] [ AoE / M+ (wearing it) ]     set tabs
--   [ Plan ] [ Crafted ] [ Upgrade order ] [ Where to get it ]
--   +---------------------------------------------------+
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
local specText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
specText:SetPoint("LEFT", title, "RIGHT", 8, -1)
local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 2, 2)

-- small flat buttons (title bar, view switch)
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

-- what the numbers mean, kept out of the way
local help = flatButton(win, 22, 20, "?")
help:SetPoint("TOPRIGHT", -30, -8)
help:SetScript("OnEnter", function(self)
	self:SetBackdropColor(0.18, 0.18, 0.2, 0.9)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
	GameTooltip:SetText("How GearAdvisor decides")
	local p = GA.Profile()
	for _, l in ipairs({
		"Every % is estimated " .. GA.Throughput() .. " against what you wear now.",
		(p and p.weightSource or "It weighs what you wear and carry: stat weights from SimC (MythicSim, 12.1.7),") .. " the game's diminishing returns past 30%, tier bonuses, the 2-embellishment cap, sockets, and trinket and item effects. Tier, effects and weapon DPS are estimates.",
		GA.DB().crests ~= false and "Pieces on an upgrade track are also weighed upgraded as far as the crests you hold allow (at your price for a rank, discounts included). /varuz gear crests off stops this." or "Crest upgrades are off: /varuz gear crests on.",
		"Catalyst charges are planned too: it tries every mix of converted and other pieces over the five set slots. /varuz gear catalyst off stops this.",
		"Equip all puts the set on and saves it as an equipment set (\"Varuz Single Target\" / \"Varuz AoE\"). Items either set uses are never marked Sell.",
		"Where to get it reads this season's loot from the Adventure Guide for the key level and raid difficulty you pick, and ranks drops, dungeons and bosses by what they add.",
		"Hover an item for its tooltip; shift-click links it in chat.",
		"/varuz gear weight <stat> <n> tunes a weight; /varuz gear reset puts them back.",
	}) do GameTooltip:AddLine(l, 1, 1, 1, true) end
	if p then GameTooltip:AddLine("Profile: " .. p.name, 0.6, 0.63, 0.68) end
	GameTooltip:Show()
end)

local recheck = flatButton(win, 72, 20, "Re-check")
recheck:SetPoint("RIGHT", help, "LEFT", -4, 0)
recheck:SetScript("OnClick", function()
	GA.Invalidate(true)
	if GA.Loot and #GA.Loot.Problems() > 0 then GA.Loot.Request(true) end
	win:Refresh()
end)
recheck:SetScript("OnEnter", function(self)
	self:SetBackdropColor(0.18, 0.18, 0.2, 0.9)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
	GameTooltip:SetText("Read your gear and bags again")
	GameTooltip:AddLine("It does this by itself when they change; use this after changing weights or if something looks stale.", 1, 1, 1, true)
	GameTooltip:Show()
end)

-- two tabs pick which set the window (and the character sheet) shows
-- a healer's two sets are raid and Mythic+
local TAB_LABEL = setmetatable({}, { __index = function(_, m)
	local p = GA.Profile()
	if p and p.healer then return m == "aoe" and "Mythic+" or "Raid" end
	return m == "aoe" and "AoE / M+" or "Single target"
end })
local TAB_W = (W - 24 - 8) / 2
local tabs = {}
for i, m in ipairs(GA.MODES) do
	local t = CreateFrame("Button", nil, win, "BackdropTemplate")
	t:SetSize(TAB_W, 26)
	t:SetPoint("TOPLEFT", 12 + (i - 1) * (TAB_W + 8), -36)
	t:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
	t.label = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	t.label:SetPoint("CENTER")
	t.mode = m
	t:SetScript("OnClick", function()
		GA.DB().mode = m ~= "st" and m or nil
		-- refreshes this window and repaints the character sheet
		if GA.OnSolved then pcall(GA.OnSolved) else win:Refresh() end
	end)
	t:SetScript("OnEnter", function(self)
		if not self.on then self:SetBackdropColor(0.18, 0.18, 0.2, 0.9) end
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(TAB_LABEL[m])
		local hp = GA.Profile()
		GameTooltip:AddLine((hp and hp.healer) and (m == "aoe" and "Healing gear for Mythic+." or "Healing gear for raid.")
			or (m == "aoe" and "Gear for Mythic+ and multi-target raid bosses." or "Gear for single-target raid bosses."), 1, 1, 1, true)
		GameTooltip:AddLine("Click to show this set here and on your character sheet.", 0.6, 0.63, 0.68, true)
		GameTooltip:Show()
	end)
	t:SetScript("OnLeave", function(self) GameTooltip:Hide() self:Paint() end)
	function t:Paint(gainText)
		if gainText then self.gainText = gainText end
		local txt = TAB_LABEL[m] .. (self.gainText or "")
		if self.on then
			self:SetBackdropColor(GOLD[1] * 0.35, GOLD[2] * 0.35, GOLD[3] * 0.1, 0.95)
			self:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 1)
			self.label:SetText("|cffffffff" .. txt .. "|r")
		else
			self:SetBackdropColor(0.1, 0.1, 0.12, 0.9)
			self:SetBackdropBorderColor(0.35, 0.35, 0.4, 0.8)
			self.label:SetText(GREY .. txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r")
		end
	end
	tabs[m] = t
end

-- what the list shows: the plan, what to craft, upgrade order, or the season's loot
local VIEWS = {
	{ key = "sets", label = "Plan", tip = "What to change: swaps, crests to spend, gems and enchants." },
	{ key = "crafted", label = "Crafted", tip = "What to craft, in order, at the highest item level: which stats and embellishment to put on each, within the 2 embellished pieces you can wear. Then every craftable piece ranked." },
	{ key = "upgrades", label = "Upgrade order", tip = "Which piece to upgrade first: the gain from one more upgrade rank on each." },
	{ key = "loot", label = "Where to get it", tip = "This season's loot for your spec, scored against your set: the best drops, and which dungeon (at which key) or raid boss to farm. Set the highest key and raid difficulty you can do." },
}
local VIEW_W = (W - 24 - 12) / 4
local viewBtns = {}
for i, v in ipairs(VIEWS) do
	local b = flatButton(win, VIEW_W, 20, v.label)
	b:SetPoint("TOPLEFT", 12 + (i - 1) * (VIEW_W + 4), -68)
	b:SetScript("OnClick", function()
		GA.DB().view = v.key ~= "sets" and v.key or nil
		win.scroller:SetVerticalScroll(0)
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
card:SetPoint("TOPLEFT", 12, -96)
card:SetPoint("RIGHT", -12, 0)
card:SetHeight(48)
card:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
card:SetBackdropColor(0.09, 0.1, 0.12, 0.95)
card:SetBackdropBorderColor(0.25, 0.27, 0.3, 0.9)
local cardAccent = card:CreateTexture(nil, "ARTWORK")
cardAccent:SetPoint("TOPLEFT", 1, -1)
cardAccent:SetPoint("BOTTOMLEFT", 1, 1)
cardAccent:SetWidth(3)
local verdict = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
verdict:SetPoint("TOPLEFT", 12, -8)
verdict:SetPoint("RIGHT", -172, 0)
verdict:SetJustifyH("LEFT")
verdict:SetWordWrap(false)
local verdictSub = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
verdictSub:SetPoint("TOPLEFT", verdict, "BOTTOMLEFT", 0, -4)
verdictSub:SetPoint("RIGHT", -172, 0)
verdictSub:SetJustifyH("LEFT")
verdictSub:SetWordWrap(false)
local equipB = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
equipB:SetSize(156, 26)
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
local TOP = 152      -- where the list starts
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
--   { header = "text", right = "text" }
--   { link, icon, title, sub, gain = pct or text, act = { label, fn, tip }, tip, dim }
--   { text = "..." }   a wrapped note
--   { chips = { {text, value, tip} ... }, label, sel, set = fn(value) }   a row of choices
--   { gap = n }
---------------------------------------------------------------------------
local rows = {}
local function rowEnter(self)
	self.bg:Show()
	if not (self.link or self.tip) then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if self.link then GameTooltip:SetHyperlink(self.link) else GameTooltip:SetText(self.tipTitle or "") end
	if self.tip then GameTooltip:AddLine(" ") GameTooltip:AddLine(self.tip, 0.4, 0.8, 1, true) end
	GameTooltip:Show()
end
local function rowLeave(self) self.bg:Hide() GameTooltip:Hide() end
local function rowClick(self)
	if self.link and IsModifiedClick() and HandleModifiedItemClick then HandleModifiedItemClick(self.link) end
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
	b.icon:SetSize(28, 28)
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.title = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	b.title:SetJustifyH("LEFT")
	b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.sub:SetJustifyH("LEFT")
	b.sub:SetSpacing(2)
	b.gain = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	b.gain:SetJustifyH("RIGHT")
	b.line = b:CreateTexture(nil, "ARTWORK")
	b.line:SetHeight(1)
	b.line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.25)
	b.line:SetPoint("BOTTOMLEFT", 0, 2)
	b.line:SetPoint("BOTTOMRIGHT", 0, 2)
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

local function paintRow(b, e, y)
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", 0, -y)
	b:SetPoint("RIGHT", inner, "RIGHT")
	b.link, b.tip, b.tipTitle = e.link, e.tip, e.tipTitle
	b.act.arm = nil
	b.icon:Hide() b.gain:Hide() b.act:Hide() b.line:Hide() b.sub:Hide()
	b.title:ClearAllPoints() b.sub:ClearAllPoints() b.gain:ClearAllPoints()
	b.title:SetFontObject("GameFontHighlight")
	b.title:SetWordWrap(false)
	b:EnableMouse(e.link ~= nil or e.tip ~= nil)
	for _, c in ipairs(b.chipBtns or {}) do c:Hide() end
	if e.chips then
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
		b.title:SetFontObject("GameFontNormal")
		b.title:SetPoint("BOTTOMLEFT", 2, 6)
		b.title:SetPoint("RIGHT", -110, 0)
		b.title:SetText(e.header)
		b.line:Show()
		if e.act then
			b.act:SetText(e.act.label)
			b.act.fn, b.act.tip, b.act.arm = e.act.fn, e.act.tip, e.act.arm
			b.act:SetSize(110, 20)
			b.act:ClearAllPoints()
			b.act:SetPoint("BOTTOMRIGHT", -4, 5)
			b.act:SetEnabled(not e.act.disabled)
			b.act:Show()
		end
		if e.right then
			b.gain:SetPoint("BOTTOMRIGHT", e.act and -122 or -4, 6)
			b.gain:SetText(e.right)
			b.gain:Show()
		end
		b:SetHeight(28)
		return 28
	end
	if e.text then
		b.title:SetFontObject("GameFontHighlightSmall")
		b.title:SetWordWrap(true)
		b.title:SetPoint("TOPLEFT", 4, -2)
		b.title:SetWidth(inner:GetWidth() - 8)
		b.title:SetText(e.text)
		local h = math.ceil(b.title:GetStringHeight()) + 6
		b:SetHeight(h)
		return h
	end
	-- an item row
	local right = -6
	if e.act then
		b.act:SetText(e.act.label)
		b.act.fn, b.act.tip, b.act.arm = e.act.fn, e.act.tip, e.act.arm
		b.act:SetSize(64, 20)
		b.act:ClearAllPoints()
		b.act:SetPoint("RIGHT", -4, 0)
		b.act:SetEnabled(not e.act.disabled)
		b.act:Show()
		right = -74
	end
	if e.gain then
		b.gain:SetPoint("RIGHT", right, 0)
		b.gain:SetText(type(e.gain) == "number"
			and ((e.gain > 0.05 and GREEN or e.gain < -0.05 and "|cffff7744" or GREY) .. ("%+.1f%%"):format(e.gain) .. "|r")
			or e.gain)
		b.gain:Show()
		right = right - 58
	end
	local left = 4 + (e.indent or 0)
	if e.icon then
		b.icon:SetTexture(e.icon)
		b.icon:SetPoint("TOPLEFT", left, -4)
		b.icon:SetDesaturated(e.dim and true or false)
		b.icon:SetAlpha(e.dim and 0.6 or 1)
		b.icon:Show()
		left = left + 36
	end
	b.title:SetPoint("TOPLEFT", left, -5)
	b.title:SetPoint("RIGHT", right, 0)
	b.title:SetText(e.title or e.link or "")
	b.title:SetAlpha(e.dim and 0.6 or 1)
	local h = 34
	if e.sub and e.sub ~= "" then
		b.sub:SetWordWrap(true)
		b.sub:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -3)
		b.sub:SetWidth(inner:GetWidth() - left + right)
		b.sub:SetText(e.sub)
		b.sub:Show()
		h = math.max(38, 5 + b.title:GetStringHeight() + 3 + math.ceil(b.sub:GetStringHeight()) + 6)
	end
	b:SetHeight(h)
	return h
end

local function showRows(list)
	GA.Apply.Uncover() -- (the buttons under it are about to move)
	local y = 0
	local made = false
	for i, e in ipairs(list) do
		if e.gap then
			y = y + e.gap
		else
			if not rows[i] then made = true end
			local b = rows[i] or newRow()
			rows[i] = b
			b:Show()
			y = y + paintRow(b, e, y)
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
	local act = applyAct(t, ("Apply next (%d)"):format(n))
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

-- the Catalyst: what to convert now, and what the next charge is for
local function catalystRows(r, mode, p, out)
	local cat, nxt = r.cat, r.catNext
	if not (cat or nxt) then
		if (r.charges or 0) > 0 then
			out[#out + 1] = { header = "Catalyst", right = GREY .. ("%d charge%s|r"):format(r.charges, r.charges == 1 and "" or "s") }
			out[#out + 1] = { text = GREY .. (r.charges >= GA.CATALYST.max and "Nothing you carry is worth converting now, but you're at the charge cap.|r"
				or "Nothing you carry is worth a charge now: save it.|r") }
			out[#out + 1] = { gap = 6 }
		end
		return
	end
	local function row(e, later)
		local it = e.cand.it
		local base = it.base or it
		local where = e.cand.worn and "worn" or "in bags"
		local sub = ("%s  %s  %s, %s"):format(GA.SLOT_NAME[e.slot], GREY .. "·|r", trackText(base), where)
		if e.already then sub = sub .. "\n" .. GREY .. "Already in the list above.|r"
		elseif later then sub = sub .. "\n" .. GREY .. "Keep it for this.|r"
		else
			if it.up then sub = sub .. "\n" .. YELLOW .. "Also " .. upText(it.up) .. "|r" end
			if not e.cand.catBoth then
				sub = sub .. "\n|cffffaa33Only the " .. GA.MODE_NAME[mode] .. " set wants this converted: charges can't be taken back.|r"
			end
		end
		out[#out + 1] = { link = base.link, icon = iconOf(base), title = base.link, sub = sub, dim = later,
			tip = "Converting keeps its item level, stats, sockets and effect, and makes it count toward your set. The set bonus comes from all the pieces together, so the gain is shown once, at the top." }
	end
	if cat then
		local n = #cat.list
		out[#out + 1] = { header = ("Convert at the Catalyst  " .. GREY .. "(%d of your %d charge%s)|r"):format(n, r.charges, r.charges == 1 and "" or "s"),
			right = GREEN .. ("%+.1f%%|r " .. GREY .. "together|r"):format(pct(cat.gain, p)) }
		out[#out + 1] = { text = GREY .. ("Your planned set then has %d set pieces (you wear %d now).|r"):format(r.tierBest or 0, r.tierWorn or 0) }
		for _, e in ipairs(cat.list) do row(e) end
	end
	if nxt then
		if cat then out[#out + 1] = { gap = 6 } end
		out[#out + 1] = { header = nxt.extra == 1 and "With your next Catalyst charge" or ("With %d more Catalyst charges"):format(nxt.extra),
			right = GREEN .. ("%+.1f%%|r"):format(pct(nxt.gain, p)) }
		for _, e in ipairs(nxt.list) do if not e.already then row(e, true) end end
	end
	out[#out + 1] = { gap = 6 }
end

local function planRows(r, all, mode, p, out)
	catalystRows(r, mode, p, out)
	local otherMode = mode == "aoe" and "st" or "aoe"
	-- 1. swaps
	if #r.swaps > 0 then
		table.sort(r.swaps, function(a, b) return a.gain > b.gain end)
		out[#out + 1] = { header = ("Swap in  " .. GREY .. "(%d)|r"):format(#r.swaps), right = GREY .. "gain|r" }
		for _, s in ipairs(r.swaps) do
			local it = s.cand.it
			local base = it.base or it
			local sub = ("%s  %s  replaces %s"):format(GA.SLOT_NAME[s.slot], GREY .. "·|r", s.from and (s.from.link or plainName(s.from)) or "nothing")
			if it.up then sub = sub .. "\n" .. YELLOW .. "Then " .. upText(it.up) .. "|r " .. GREY .. "(counted in the gain)|r" end
			if it.cat then sub = sub .. "\n" .. YELLOW .. "Then convert it at the Catalyst|r " .. GREY .. "(counted in the gain)|r" end
			if not s.cand.both then sub = sub .. "\n" .. "|cffffaa33Only the " .. GA.MODE_NAME[mode] .. " set wants this.|r" end
			local why = GA.Explain(it, s.slot, mode)
			out[#out + 1] = {
				link = base.link, icon = iconOf(base), title = base.link, gain = pct(s.gain, p), sub = sub,
				tip = (it.known and (it.known .. "\n") or "") .. "Why: " .. why,
				act = { label = "Equip", tip = "Equip just this piece (" .. GA.SLOT_NAME[s.slot] .. ").",
					fn = function() equipPieces({ s }) end },
			}
		end
	end
	-- 2. crests on what you already wear
	local spendWorn = {}
	for _, s in ipairs(r.spend or {}) do if s.worn then spendWorn[#spendWorn + 1] = s end end
	if #spendWorn > 0 then
		table.sort(spendWorn, function(a, b) return a.gain > b.gain end)
		out[#out + 1] = { gap = 6 }
		local cost = {}
		for _, s in ipairs(spendWorn) do cost[s.up.tier] = (cost[s.up.tier] or 0) + (s.up.cost or 0) end
		local costText = {}
		for tier, n in pairs(cost) do costText[#costText + 1] = n .. " " .. tier end
		table.sort(costText)
		out[#out + 1] = { header = "Spend crests on what you wear", right = GREY .. table.concat(costText, ", ") .. "|r" }
		for _, s in ipairs(spendWorn) do
			local base = s.cand.it.base
			out[#out + 1] = {
				link = base.link, icon = iconOf(base), title = base.link, gain = pct(s.gain, p),
				sub = ("%s  %s  now %s\n%s"):format(GA.SLOT_NAME[s.slot], GREY .. "·|r", trackText(base), YELLOW .. upText(s.up):gsub("^u", "U") .. "|r"),
				tip = "Upgrade it at the item upgrade vendor.",
			}
		end
	end
	-- 3. gems and enchants: the ones in your bags first, with a button that puts them on
	local list = r.todo and GA.Apply.List(r.mode) or {}
	if #list > 0 then
		local dps = 0
		for _, t in ipairs(list) do if not t.noDps then dps = dps + 1 end end
		out[#out + 1] = { gap = 6 }
		out[#out + 1] = { header = "Gems and enchants", right = dps > 0 and (GREEN .. ("%+.1f%%|r " .. GREY .. "once done|r"):format(r.finishPct or 0)) or nil,
			act = applyNext(r.mode) }
		for i, t in ipairs(list) do
			if i > 16 then out[#out + 1] = { text = GREY .. ("...and %d more"):format(#list - 16) .. "|r" } break end
			local base = t.it and (t.it.base or t.it)
			local text = t.text:gsub("^%l", string.upper)
			out[#out + 1] = {
				link = base and base.link, icon = iconOf(base), dim = t.noDps,
				title = (t.noDps and DIM or "|cffffffff") .. text .. "|r",
				sub = GA.SLOT_NAME[t.slot] .. (base and ("  " .. GREY .. "on|r " .. (base.link or plainName(base))) or "")
					.. (t.noDps and ("  " .. DIM .. "(no " .. (GA.Throughput() == "HPS" and "healing" or "damage") .. ": optional)|r") or "")
					.. (t.have and ("\n" .. GREEN .. (t.weak and "A lower quality one is in your bags" or "In your bags") .. "|r"
						.. (t.at and "" or GREY .. ": put the piece on first|r")) or ""),
				act = t.have and t.at and applyAct(t) or nil,
			}
		end
	elseif r.todo then
		out[#out + 1] = { gap = 6 }
		out[#out + 1] = { header = "Gems and enchants", right = GREEN .. "all set|r" }
	end
	-- 4. stats
	out[#out + 1] = { gap = 6 }
	out[#out + 1] = { header = "Secondary stats", right = GREY .. "after diminishing returns|r" }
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
	out[#out + 1] = { text = statLine(GREY .. "Now|r", r.rWorn, r.tierWorn),
		tip = "Rating from gear only. Past 30% each further 10% is worth 10% less; the red number is what that costs." }
	if #r.swaps > 0 then out[#out + 1] = { text = statLine(GREEN .. "Plan|r", r.rBest, r.tierBest) } end
	-- 5. how the two sets differ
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
	-- 6. effects it can't score
	local unknown = {}
	for _, c in pairs(r.best) do if c.it.unknown then unknown[#unknown + 1] = c.it.link end end
	if #unknown > 0 then
		out[#out + 1] = { text = "|cffffaa33Effects not scored (sim these):|r " .. table.concat(unknown, ", ") }
	end
end

---------------------------------------------------------------------------
-- Crafted: what to craft, in order, and every craftable piece ranked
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
	if stats then line[#line + 1] = YELLOW .. stats .. "|r" end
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
	if fit then sub[#sub + 1] = "|cffff9944" .. fit:gsub("^r", "R") .. "|r" end
	if c.same then
		local t = {}
		for _, id in ipairs(c.same) do t[#t + 1] = C.Name(id) end
		sub[#sub + 1] = GREY .. "Just as good: " .. table.concat(t, ", ") .. "|r"
	end
	if c.pair then sub[#sub + 1] = "|cffff9944" .. (c.pair == "Main hand and off hand" and "Craft both weapons: %+.1f%% together|r" or "Craft both " .. c.pair .. " pieces: %+.1f%% together|r"):format(pct(c.pairGain, p)) end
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
	out[#out + 1] = { header = "Craft in this order", right = GREY .. "gain|r" }
	if #show.plan == 0 then
		out[#out + 1] = { text = GREEN .. "Nothing you can craft beats this gear.|r" }
	else
		out[#out + 1] = { text = GREY .. "Embellished and plain crafts together, never more than 2 embellished. Each gain counts the crafts above it.|r" }
		for i, c in ipairs(show.plan) do out[#out + 1] = craftRow(c, i, show, p, { full = true }) end
	end
	local worn = #show.embs > 0 and ("Your set already has %d embellished: %s."):format(#show.embs, embsWorn(show.embs)) or "Your set has no embellished pieces yet."
	for _, sec in ipairs({ { "Every crafted armor piece, best first", show.armor }, { "Weapons, jewelry and trinkets", show.other } }) do
		if #sec[2] > 0 then
			out[#out + 1] = { gap = 6 }
			out[#out + 1] = { header = sec[1], right = GREY .. "on its own|r" }
			if sec[2] == show.armor then out[#out + 1] = { text = GREY .. worn .. " Each piece here is the only one you craft, with its best stats and an embellishment if it can have one.|r" } end
			for i, c in ipairs(sec[2]) do out[#out + 1] = craftRow(c, i, show, p, { dim = c.gain <= GA.MinGain(p) }) end
		end
	end
	if #show.cant > 0 then
		local t = {}
		for _, id in ipairs(show.cant) do t[#t + 1] = GA.Craft.Name(id) end
		out[#out + 1] = { text = "|cffff9944You can't wear these now|r" .. GREY .. ", both embellishments are taken: " .. table.concat(t, ", ") .. ".|r" }
	end
	out[#out + 1] = { text = GREY .. "At item level 331 (weapons, necks and trinkets 337). Embellishment values are estimates from spell data unless your profile has them simmed.|r" }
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

local function upgradeRows(r, mode, p, out)
	local list = GA.UpgradeOptions(mode)
	out[#out + 1] = { text = GREY .. ("Crests you hold: %s.|r"):format(crestsHeld() ~= "" and crestsHeld() or "none") }
	local less = discountText()
	if less then out[#out + 1] = { text = GREEN .. less .. "|r", tip = "Another of your characters finished these tracks this season." } end
	catalystRows(r, mode, p, out)
	-- 1. what the plan already spends your crests on (the same as the Plan view)
	local planned = {}
	for _, s in ipairs(r.spend or {}) do planned[#planned + 1] = s end
	table.sort(planned, function(a, b) return a.gain > b.gain end)
	if #planned > 0 then
		out[#out + 1] = { header = "Upgrade first: crests you can spend now", right = GREY .. "gain|r" }
		for _, s in ipairs(planned) do
			local base = s.cand.it.base
			out[#out + 1] = {
				link = base.link, icon = iconOf(base), title = base.link, gain = pct(s.gain, p),
				sub = ("%s  %s  now %s%s\n%s"):format(GA.SLOT_NAME[s.slot], GREY .. "·|r", trackText(base),
					s.worn and "" or (GREY .. ", in bags (swap it in)|r"), YELLOW .. upText(s.up):gsub("^u", "U") .. "|r"),
				tip = "Upgrade it at the item upgrade vendor.",
			}
		end
		out[#out + 1] = { gap = 6 }
	end
	-- 2. beyond that: one more rank on each piece of the planned set
	if #list == 0 then
		out[#out + 1] = { text = GREEN .. "Nothing else in this set can be upgraded further.|r" }
		return
	end
	out[#out + 1] = { header = #planned > 0 and "After that, as you earn crests" or "Upgrade first", right = GREY .. "per rank|r" }
	out[#out + 1] = { text = GREY .. ("The gain from one more rank on each piece of your %s set%s, best first.|r")
		:format(GA.MODE_NAME[mode], #planned > 0 and " (after the upgrades above)" or "") }
	for i, u in ipairs(list) do
		local it = u.it.base or u.it
		out[#out + 1] = {
			link = it.link, icon = iconOf(it), title = it.link, gain = u.pct,
			sub = ("%s  %s  %s, %d rank%s left, next: %s"):format(GA.SLOT_NAME[u.slot], GREY .. "·|r", trackText(u.it), u.steps, u.steps == 1 and "" or "s",
				u.cost == 0 and "free" or ("%d %s crests"):format(u.cost, u.track or "")),
			dim = i > 6,
		}
	end
end

---------------------------------------------------------------------------
-- Where to get it: the season's loot, scored (GearAdvisor/Loot.lua)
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
	-- 1. what you can run
	local keyOpts = { { text = "None", value = -1, tip = "Leave Mythic+ out." } }
	for _, k in ipairs(L.KEYS) do
		local rw = L.KEY_REWARD[k]
		keyOpts[#keyOpts + 1] = { text = k == 0 and "M0" or ("+" .. k), value = k,
			tip = k == 0 and "Mythic 0 dungeons (no key)."
				or ("The highest key you can finish.\nEnd of run: %s (ilvl %d)\nGreat Vault: %s (ilvl %d)"):format(rw.drop, rw.dropIlvl, rw.vault, rw.vaultIlvl) }
	end
	out[#out + 1] = { chips = keyOpts, label = "Mythic+", sel = s.key, set = function(v) L.Set("key", v) end }
	local raidOpts = { { text = "None", value = 0, tip = "Leave the raid out." } }
	for _, d in ipairs(L.RAID_DIFFS) do
		raidOpts[#raidOpts + 1] = { text = L.DIFF_NAME[d], value = d,
			tip = ("The hardest raid difficulty you can clear.\nDrops on the %s track."):format(L.DIFF_TRACK[d]) }
	end
	out[#out + 1] = { chips = raidOpts, label = "Raid", sel = s.raid, set = function(v) L.Set("raid", v) end }
	out[#out + 1] = { chips = {
		{ text = "As they drop", value = false, tip = "Score each drop at the item level it drops at." },
		{ text = "Fully upgraded", value = true, tip = "Score each drop upgraded to the top of its track, against your gear upgraded to the top of its tracks too: a fair long-term comparison, whatever crests you hold today." },
	}, label = "Score", sel = s.upgraded and true or false, set = function(v) L.Set("upgraded", v) end }
	out[#out + 1] = { chips = {
		{ text = "Best drops", value = "picks", tip = "The single drops that would help most, best first." },
		{ text = "By source", value = "source", tip = "Each dungeon and raid boss, ranked by what one of its drops is worth to you on average." },
		{ text = "Every boss", value = "boss", tip = "Every dungeon and raid, boss by boss, with the upgrades each boss drops." },
	}, label = "Show", sel = s.show, set = function(v) L.Set("show", v) end }
	local held = L.CoresHeld()
	out[#out + 1] = { chips = {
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
			.. ((s.key == 0) and " Mythic 0 is left out: pick +2 or higher." or "")
		local lootSpec = GetLootSpecialization and GetLootSpecialization()
		if ns.isSecret(lootSpec) then lootSpec = nil end
		local mine = GetSpecialization and GetSpecialization()
		mine = mine and GetSpecializationInfo(mine)
		if lootSpec and lootSpec ~= 0 and lootSpec ~= mine then
			out[#out + 1] = { text = YELLOW .. "Your loot specialization is set to another spec: a roll would use that one's items. Change it before you roll.|r" }
		end
	end
	if adv then out[#out + 1] = { text = GREY .. adv .. "|r" } end
	if s.key < 0 and s.raid == 0 then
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
			or ": the Adventure Guide hasn't sent its loot yet. Trying again in a minute; Re-check tries now.|r") }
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
			out[#out + 1] = { gap = 4 }
			out[#out + 1] = { header = job.name .. "  " .. GREY .. "(" .. L.Level(job) .. ")|r",
				right = ups > 0 and (GREEN .. ups .. " upgrade" .. (ups == 1 and "" or "s") .. "|r") or (GREY .. "no upgrades|r") }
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
			for _, b in ipairs(order) do
				local list = j[b.enc] or {}
				table.sort(list, function(x, y) return gainOf(x) > gainOf(y) end)
				local good = {}
				for _, e in ipairs(list) do if gainOf(e) > minPct then good[#good + 1] = e end end
				local src = { job = job, enc = b.enc ~= 0 and b.enc or nil }
				out[#out + 1] = {
					icon = sourceIcon(src), title = (#good > 0 and "|cffffffff" or DIM) .. b.name .. "|r",
					sub = #good > 0 and (GREEN .. #good .. " upgrade" .. (#good == 1 and "" or "s") .. "|r" .. GREY .. (" of %d drops|r"):format(#list))
						or (GREY .. (#list > 0 and ("%d drops, none an upgrade"):format(#list) or "nothing for your spec") .. "|r"),
					gain = #good > 0 and gainOf(good[1]) or nil, dim = #good == 0,
					tip = core and ("A roll here gives one of these at " .. rollText(job, src.enc) .. ". The gain on the right is the best of them.")
						or job.kind == "dungeon" and "Each key you finish gives loot from the dungeon's whole table, whichever bosses you kill. The gain on the right is its best drop."
						or "The gain on the right is this boss's best drop.", tipTitle = b.name,
					act = { label = "Guide", tip = "Open " .. (job.kind == "dungeon" and job.name or b.name) .. " in the Adventure Guide." .. guideNote(job), fn = function() L.OpenGuide(job, src.enc) end },
				}
				for _, e in ipairs(good) do
					local gm = e.gain[mode]
					local slotName = GA.SLOT_NAME[gm.slot] or "?"
					out[#out + 1] = {
						link = e.link, icon = lootIcon(e.link), title = e.link, gain = gm.pct, indent = 22,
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
				icon = sourceIcon(src), title = (i <= 3 and (YELLOW .. i .. ".|r ") or (GREY .. i .. ".|r ")) .. srcName(src), sub = sub, gain = src.avg[mode], dim = up == 0,
				tip = "The average is over every item a roll here can still give your spec (one that's no better counts as 0). Few items left and big upgrades make a good roll.",
				tipTitle = src.boss or src.job.name,
				act = { label = "Guide", tip = "Open it in the Adventure Guide." .. guideNote(src.job), fn = function() L.OpenGuide(src.job, src.enc) end },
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
						icon = sourceIcon(src), title = srcName(src), sub = sub, gain = src.avg[mode] or 0, dim = up == 0,
						tip = "The average is over every drop for your spec here (a drop that's no better counts as 0).",
						tipTitle = src.boss or src.job.name,
						act = { label = "Guide", tip = "Open it in the Adventure Guide." .. guideNote(src.job), fn = function() L.OpenGuide(src.job, src.enc) end },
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
				link = e.link, icon = lootIcon(e.link), title = e.link, gain = gm.pct, sub = sub, dim = gm.pct <= minPct,
				tip = ok and why and why ~= "" and ("Why: " .. why) or nil,
				act = { label = "Guide", tip = "Open " .. L.Where(e) .. " in the Adventure Guide." .. guideNote(e.job), fn = function() L.OpenGuide(e.job, e.enc) end },
			}
		end
	end
	out[#out + 1] = { gap = 4 }
	if core then
		out[#out + 1] = { text = GREY .. "Gains are for one roll against your " .. GA.MODE_NAME[mode] .. " set. Every item left is taken as equally likely. Tier tokens are left out: it isn't known if a roll can give them. Items won with GearAdvisor or the SimulationCraft addon running are taken off the list.|r" }
		return
	end
	out[#out + 1] = { text = GREY .. "Gains are for one drop against your " .. GA.MODE_NAME[mode] .. " set. A dungeon's end-of-run loot comes from its whole table; raid loot is per boss. Tier tokens are scored as your tier piece, set bonus included.|r" }
end

-- the verdict for Where to get it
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
	for m, t in pairs(tabs) do t.on = m == GA.ViewMode() t:Paint() end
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
	-- each tab carries its set's gain over what you wear now
	for _, m in ipairs(GA.MODES) do
		local rm = all[m]
		if rm then
			local gain = pct(rm.score - rm.wornScore, p)
			tabs[m]:Paint(gain > 0.05 and ("  " .. GREEN .. "%+.1f%%|r"):format(gain) or ("  " .. GREY .. "(wearing it)|r"))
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
	local swapGain = 0
	for _, s in ipairs(r.swaps) do swapGain = swapGain + s.gain end
	local crestGain = 0
	for _, s in ipairs(r.spend or {}) do if s.worn then crestGain = crestGain + s.gain end end
	local todoLeft = 0
	for _, t in ipairs(r.todo or {}) do if not t.noDps then todoLeft = todoLeft + 1 end end
	local sub = {}
	if #r.swaps > 0 then
		verdict:SetText(("%s%+.1f%%|r  %d piece%s to swap in"):format(GREEN, pct(r.score - r.wornScore, p), #r.swaps, #r.swaps == 1 and "" or "s"))
		sub[#sub + 1] = "over what you wear, for " .. TAB_LABEL[mode]
		cardAccent:SetColorTexture(0.4, 1, 0.4, 0.9)
	else
		verdict:SetText(GREEN .. "You're wearing your best gear|r")
		sub[#sub + 1] = "for " .. TAB_LABEL[mode] .. ", from what you carry"
		cardAccent:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)
	end
	if r.cat then sub[#sub + 1] = ("Catalyst: %s%+.1f%%|r"):format(GREEN, pct(r.cat.gain, p)) end
	if crestGain > 0 then sub[#sub + 1] = ("crests: %s%+.1f%%|r"):format(GREEN, pct(crestGain, p)) end
	if todoLeft > 0 then sub[#sub + 1] = ("gems/enchants: %s%+.1f%%|r"):format(GREEN, r.finishPct or 0) end
	if GA.Solving and GA.Solving() then sub[#sub + 1] = YELLOW .. "re-checking...|r" end
	verdictSub:SetText(GREY .. table.concat(sub, "  |  ") .. "|r")
	-- the main button
	local tag = mode == "aoe" and "AoE" or "ST"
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
	if view == "upgrades" then upgradeRows(r, mode, p, out)
	else planRows(r, all, mode, p, out) end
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
