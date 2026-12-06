-- Varuz_Forever GearAdvisor: the /varuz gear window, item tooltips,
-- "Equip set" (which also saves it as a Blizzard equipment set), and the
-- nudge to switch sets when your talents or the content call for it.
--
-- Two sets are kept: single target (one-target raid bosses) and AoE
-- (Mythic+, cleave and add bosses). An item either set wants is kept.
local ADDON, ns = ...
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
	for _, s in ipairs(list) do queue[#queue + 1] = s end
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
		elseif c.worn then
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
--   [ Plan ] [ Every slot ] [ Upgrade order ]              what to list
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
		"Every % is estimated DPS against what you wear now.",
		"It weighs what you wear and carry: stat weights from SimC (MythicSim, 12.1.7), the game's diminishing returns past 30%, tier bonuses, the 2-embellishment cap, sockets, and trinket and item effects. Tier, effects and weapon DPS are estimates.",
		GA.DB().crests ~= false and "Pieces on an upgrade track are also weighed upgraded as far as the crests you hold allow (20 a rank). /varuz gear crests off stops this." or "Crest upgrades are off: /varuz gear crests on.",
		"Equip all puts the set on and saves it as an equipment set (\"Varuz Single Target\" / \"Varuz AoE\"). Items either set uses are never marked Sell.",
		"Hover an item for its tooltip; shift-click links it in chat.",
		"/varuz gear weight <stat> <n> tunes a weight; /varuz gear reset puts them back.",
	}) do GameTooltip:AddLine(l, 1, 1, 1, true) end
	if p then GameTooltip:AddLine("Profile: " .. p.name, 0.6, 0.63, 0.68) end
	GameTooltip:Show()
end)

local recheck = flatButton(win, 72, 20, "Re-check")
recheck:SetPoint("RIGHT", help, "LEFT", -4, 0)
recheck:SetScript("OnClick", function() GA.Invalidate(true) win:Refresh() end)
recheck:SetScript("OnEnter", function(self)
	self:SetBackdropColor(0.18, 0.18, 0.2, 0.9)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
	GameTooltip:SetText("Read your gear and bags again")
	GameTooltip:AddLine("It does this by itself when they change; use this after changing weights or if something looks stale.", 1, 1, 1, true)
	GameTooltip:Show()
end)

-- two tabs pick which set the window (and the character sheet) shows
local TAB_LABEL = { st = "Single target", aoe = "AoE / M+" }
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
		GameTooltip:AddLine(m == "aoe" and "Gear for Mythic+ and multi-target raid bosses." or "Gear for single-target raid bosses.", 1, 1, 1, true)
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

-- what the list shows: the plan, every option per slot, or upgrade order
local VIEWS = {
	{ key = "sets", label = "Plan", tip = "What to change: swaps, crests to spend, gems and enchants." },
	{ key = "slots", label = "Every slot", tip = "Everything you own for each slot, ranked, with why." },
	{ key = "upgrades", label = "Upgrade order", tip = "Which piece to upgrade first: the gain from one more upgrade rank on each." },
}
local VIEW_W = (W - 24 - 8) / 3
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
equipB:SetScript("OnClick", function() equipBest() end)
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
scroller:SetPoint("BOTTOMRIGHT", -12, 18)
local inner = CreateFrame("Frame", nil, scroller)
inner:SetSize(W - 24, MAX_LIST)
scroller:SetScrollChild(inner)
scroller:EnableMouseWheel(true)
scroller:SetScript("OnMouseWheel", function(self, delta)
	local max = math.max(0, inner:GetHeight() - self:GetHeight())
	self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
	win.more:SetShown(self:GetVerticalScroll() < max - 2)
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
		if not self.tip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.tip, 1, 1, 1, true)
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
	b.icon:Hide() b.gain:Hide() b.act:Hide() b.line:Hide() b.sub:Hide()
	b.title:ClearAllPoints() b.sub:ClearAllPoints() b.gain:ClearAllPoints()
	b.title:SetFontObject("GameFontHighlight")
	b.title:SetWordWrap(false)
	b:EnableMouse(e.link ~= nil or e.tip ~= nil)
	if e.header then
		b.title:SetFontObject("GameFontNormal")
		b.title:SetPoint("BOTTOMLEFT", 2, 6)
		b.title:SetPoint("RIGHT", -110, 0)
		b.title:SetText(e.header)
		b.line:Show()
		if e.right then
			b.gain:SetPoint("BOTTOMRIGHT", -4, 6)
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
		b.act.fn, b.act.tip = e.act.fn, e.act.tip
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
	local left = 4
	if e.icon then
		b.icon:SetTexture(e.icon)
		b.icon:SetPoint("TOPLEFT", 4, -4)
		b.icon:SetDesaturated(e.dim and true or false)
		b.icon:SetAlpha(e.dim and 0.6 or 1)
		b.icon:Show()
		left = 40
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
	for i = 1, #rows do if not list[i] or list[i].gap then rows[i]:Hide() end end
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
	return ("upgrade to %s %d/%d (ilvl %d) for %d %s crests"):format(u.tier, u.rank, u.max, u.ilvl, u.cost, u.tier)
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

local function planRows(r, all, mode, p, out)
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
	-- 3. gems and enchants
	if r.todo and #r.todo > 0 then
		local dps = 0
		for _, t in ipairs(r.todo) do if not t.noDps then dps = dps + 1 end end
		out[#out + 1] = { gap = 6 }
		out[#out + 1] = { header = "Gems and enchants", right = dps > 0 and (GREEN .. ("%+.1f%%|r " .. GREY .. "once done|r"):format(r.finishPct or 0)) or nil }
		for i, t in ipairs(r.todo) do
			if i > 16 then out[#out + 1] = { text = GREY .. ("...and %d more"):format(#r.todo - 16) .. "|r" } break end
			local base = t.it and (t.it.base or t.it)
			local text = t.text:gsub("^%l", string.upper)
			out[#out + 1] = {
				link = base and base.link, icon = iconOf(base), dim = t.noDps,
				title = (t.noDps and DIM or "|cffffffff") .. text .. "|r",
				sub = GA.SLOT_NAME[t.slot] .. (base and ("  " .. GREY .. "on|r " .. (base.link or plainName(base))) or "")
					.. (t.noDps and ("  " .. DIM .. "(no damage: optional)|r") or ""),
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
		for _, slot in ipairs({ 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16 }) do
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

local SLOT_GROUPS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 13, 16 }
local function slotRows(r, mode, p, out)
	out[#out + 1] = { text = GREY .. ("Everything you own for each slot, ranked for your %s set. The %% is the change if it went in.|r"):format(GA.MODE_NAME[mode]) }
	for _, g in ipairs(SLOT_GROUPS) do
		local opts = GA.SlotOptions(g, mode)
		if #opts > 0 then
			out[#out + 1] = { header = g == 11 and "Rings" or g == 13 and "Trinkets" or GA.SLOT_NAME[g] }
			for i, o in ipairs(opts) do
				if i > ((g == 11 or g == 13) and 5 or 3) then break end
				local it = o.it
				local why = o.inBest and (it.known or "") or (o.slot and GA.Explain(it, o.slot, mode) or "")
				local e = {
					link = it.link, icon = iconOf(it), title = it.link,
					gain = o.inBest and (GREEN .. "in set|r") or pct(o.gain, p),
					sub = (o.where == "worn" and "worn" or "in bags") .. "  " .. GREY .. trackText(it) .. "|r"
						.. (why ~= "" and ("\n" .. GREY .. why .. "|r") or ""),
				}
				if not o.inBest and o.where ~= "worn" and o.gain > 0 and o.slot then
					e.act = { label = "Equip", tip = "Equip it in " .. GA.SLOT_NAME[o.slot] .. ".",
						fn = function() equipPieces({ { slot = o.slot, cand = { it = it, bag = true } } }) end }
				end
				out[#out + 1] = e
			end
		end
	end
end

local function upgradeRows(r, mode, p, out)
	local list = GA.UpgradeOptions(mode)
	out[#out + 1] = { text = GREY .. ("Crests you hold: %s.|r"):format(crestsHeld() ~= "" and crestsHeld() or "none") }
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
			sub = ("%s  %s  %s, %d rank%s left"):format(GA.SLOT_NAME[u.slot], GREY .. "·|r", trackText(u.it), u.steps, u.steps == 1 and "" or "s"),
			dim = i > 6,
		}
	end
end

function win:Refresh()
	local p = GA.Profile()
	for m, t in pairs(tabs) do t.on = m == GA.ViewMode() t:Paint() end
	if not p then
		specText:SetText("")
		verdict:SetText("No profile for your spec yet")
		verdictSub:SetText("Only Beast Mastery Hunter has one so far.")
		equipB:Hide()
		showRows({})
		return
	end
	specText:SetText(GREY .. p.name .. "|r")
	local mode = GA.ViewMode()
	local r, all = GA.Result(mode)
	local view = GA.DB().view or "sets"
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
	if view == "slots" then slotRows(r, mode, p, out)
	elseif view == "upgrades" then upgradeRows(r, mode, p, out)
	else planRows(r, all, mode, p, out) end
	showRows(out)
end

-- (kept for anything that still calls it)
function win:Show_() win:Refresh() end


GA.OnSolved = function() if win:IsShown() then win:Refresh() end end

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
	elseif arg:match("^equip") then
		local m = arg:match("^equip%s+(%a+)")
		equipBest((m == "aoe" or m == "st") and m or nil)
	elseif arg:match("^auto") then
		d.autoSwap = arg:match("on") and true or nil
		print(P .. "GearAdvisor " .. (d.autoSwap and "equips the matching set by itself when your talent loadout or a Mythic+ key calls for it (out of combat)"
			or "only suggests the matching set"))
	elseif arg:match("^crests") then
		d.crests = (not arg:match("off")) and nil or false
		GA.Invalidate(true)
		print(P .. "GearAdvisor " .. (d.crests == false and "weighs pieces as they are now"
			or "also weighs pieces upgraded with the crests you hold"))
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
		d.weights = nil
		GA.Invalidate(true)
		print(P .. "GearAdvisor weights back to the profile's")
	else
		local stat, n = arg:match("^weight%s+(%a+)%s+([%d%.]+)")
		if stat and tonumber(n) then
			d.weights = d.weights or {}
			d.weights[stat] = tonumber(n)
			GA.Invalidate(true)
			print(P .. ("GearAdvisor: %s weight is now %s (both sets)"):format(stat, n))
		else
			print(P .. "/varuz gear [aoe | st | equip [st|aoe] | auto on|off | crests on|off | loadout st|aoe|clear | status | reset | weight <agility|mastery|crit|haste|vers|wdps> <number>]")
		end
	end
	if win:IsShown() then win:Refresh() end
end
