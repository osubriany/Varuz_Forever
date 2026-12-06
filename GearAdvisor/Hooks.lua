-- Varuz_Forever GearAdvisor: what it adds to the game's own windows.
--   * Character sheet: an arrow on each slot your best set would change;
--     hover it for every item you own for that slot, ranked, with why.
--     A GearAdvisor button by the weapon slot.
--   * New-upgrade alert when something you pick up joins a best set.
--   * Quest rewards: each choice's gain for both sets; the best one marked.
--   * Great Vault: each reward's gain, once the vault has rolled them.
--   * Item Upgrade: which piece to upgrade first.
--   * Adventure Guide loot: each drop's gain for both sets (at the
--     difficulty chosen there).
-- All out of combat; nothing here touches protected frames.
local ADDON, ns = ...
local GA = ns.GearAdvisor
local P = "|cff40c8f0Varuz Forever|r: "
local GREEN, GREY, GOLD = "|cff66ff66", "|cff9aa1ad", "|cffffd100"

local function on() return GA.Profile() ~= nil end

-- "+1.2% ST  +0.4% AoE" for an item link; nil while it isn't loaded.
local function gainText(link, short)
	local g, it = GA.GainFor(link)
	if not g then
		if it and not it.usable then return GREY .. "not for you|r", -math.huge end
		return nil
	end
	local parts, top = {}, -math.huge
	for _, mode in ipairs(GA.MODES) do
		local e = g[mode]
		if e then
			if e.pct > top then top = e.pct end
			local label = short and (mode == "st" and "ST" or "AoE") or (mode == "st" and "single target" or "AoE")
			parts[#parts + 1] = (e.pct > 0.05 and GREEN or GREY) .. ("%+.1f%%|r %s"):format(e.pct, label)
		end
	end
	if #parts == 0 then return nil end
	return table.concat(parts, "  "), top
end
GA.GainText = gainText

---------------------------------------------------------------------------
-- A slot's options, ranked (the window's "By slot" view and the character
-- sheet arrows use this).
---------------------------------------------------------------------------
function GA.SlotReport(group, mode, max, explain)
	local p = GA.Profile()
	if not p then return {} end
	local out = {}
	for i, o in ipairs(GA.SlotOptions(group, mode)) do
		if i > (max or 99) then break end
		local where = o.where == "worn" and "worn" or "bags"
		local tag
		if o.inBest then tag = GREEN .. "in set|r"
		else tag = ((o.gain / p.baseDps * 100) > -0.05 and GREEN or "|cffff7744") .. ("%+.1f%%|r"):format(o.gain / p.baseDps * 100) end
		local line = ("%s %s %s(%s, %s %s)|r"):format(tag, o.it.link, GREY, where, o.it.trackName or "no track", o.it.ilvl or "?")
		out[#out + 1] = line
		if explain and o.slot then
			local why = o.inBest and (o.it.known or "") or GA.Explain(o.it, o.slot, mode)
			if why ~= "" then out[#out + 1] = "      " .. GREY .. why .. "|r" end
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Character sheet
---------------------------------------------------------------------------
local SLOT_BUTTON = {
	[1] = "CharacterHeadSlot", [2] = "CharacterNeckSlot", [3] = "CharacterShoulderSlot", [15] = "CharacterBackSlot",
	[5] = "CharacterChestSlot", [9] = "CharacterWristSlot", [10] = "CharacterHandsSlot", [6] = "CharacterWaistSlot",
	[7] = "CharacterLegsSlot", [8] = "CharacterFeetSlot", [11] = "CharacterFinger0Slot", [12] = "CharacterFinger1Slot",
	[13] = "CharacterTrinket0Slot", [14] = "CharacterTrinket1Slot", [16] = "CharacterMainHandSlot",
}
local marks = {}

local function slotTooltip(self)
	local slot, mode = self.slot, GA.ViewMode()
	local group = GA.GROUP_OF[slot] or slot
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:AddLine(("GearAdvisor: %s (%s set)"):format(GA.SLOT_NAME[slot], GA.MODE_NAME[mode]))
	for _, line in ipairs(GA.SlotReport(group, mode, 6, true)) do GameTooltip:AddLine(line, 1, 1, 1, true) end
	local other = mode == "aoe" and "st" or "aoe"
	local ro = GA.Result(other)
	-- gems / enchants for what this set wears here
	local rv = GA.Result(mode)
	local here = rv and rv.best[slot]
	if here and GA.TodoFor then
		local todo = GA.TodoFor(here.it, mode)
		if #todo > 0 then
			GameTooltip:AddLine(" ")
			for _, t in ipairs(todo) do
				if t.noDps then GameTooltip:AddLine(t.text, 0.5, 0.5, 0.5, true)
				else GameTooltip:AddLine(t.text, 0.75, 0.55, 1, true) end
			end
		end
	end
	local c = ro and ro.best[slot]
	if c then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(("%s set here: %s"):format(GA.MODE_NAME[other], c.it.link), 0.7, 0.7, 0.7, true)
	end
	GameTooltip:AddLine("Click: open GearAdvisor", 0.5, 0.5, 0.5)
	GameTooltip:Show()
end

local function paintSheet()
	if not (CharacterFrame and CharacterFrame:IsShown()) or InCombatLockdown() then return end
	local mode = GA.ViewMode()
	local r = on() and GA.Result(mode)
	local other = r and GA.Result(mode == "aoe" and "st" or "aoe")
	for slot, name in pairs(SLOT_BUTTON) do
		local b = _G[name]
		if b then
			local m = marks[slot]
			if not m then
				m = CreateFrame("Button", nil, b)
				m:SetSize(16, 16)
				m:SetPoint("TOPRIGHT", 2, 2)
				m:SetFrameLevel(b:GetFrameLevel() + 5)
				m.tex = m:CreateTexture(nil, "OVERLAY")
				m.tex:SetAllPoints()
				m.slot = slot
				m:SetScript("OnEnter", slotTooltip)
				m:SetScript("OnLeave", GameTooltip_Hide)
				m:SetScript("OnClick", function() GA.Toggle() end)
				marks[slot] = m
			end
			local c = r and r.best[slot]
			local swap = c and c.worn ~= slot
			local c2 = other and other.best[slot]
			local otherSwap = c2 and c2.worn ~= slot
			if swap then
				m.tex:SetTexture("Interface\\Buttons\\UI-MicroStream-Green")
				m.tex:SetVertexColor(1, 1, 1)
				m:Show()
			elseif otherSwap then
				-- only the other set differs here: a dim arrow
				m.tex:SetTexture("Interface\\Buttons\\UI-MicroStream-Yellow")
				m.tex:SetVertexColor(0.8, 0.8, 0.8)
				m:Show()
			else
				-- no swap: a gem/enchant to-do still marks the slot (purple socket)
				local todo = c and GA.TodoFor and GA.TodoFor(c.it, mode) or {}
				local need = false
				for _, t in ipairs(todo) do if not t.noDps then need = true end end
				if need then
					m.tex:SetTexture("Interface\\ItemSocketingFrame\\UI-EmptySocket-Prismatic")
					m.tex:SetVertexColor(1, 1, 1)
					m:Show()
				else
					m:Hide()
				end
			end
		end
	end
end

local sheetBtn
local function sheetButton()
	if sheetBtn or not CharacterFrame then return end
	-- a small icon in the title bar, left of the close button (the slot
	-- columns and other addons' labels fill the rest). Made on the character
	-- window itself, above its title art; shown only on the Character tab.
	sheetBtn = CreateFrame("Button", "VaruzForeverGearAdvisorSheetButton", CharacterFrame)
	sheetBtn:SetSize(20, 20)
	local closeB = CharacterFrame.CloseButton or CharacterFrameCloseButton
	if closeB then
		sheetBtn:SetPoint("RIGHT", closeB, "LEFT", -2, 0)
		sheetBtn:SetFrameStrata(closeB:GetFrameStrata())
		sheetBtn:SetFrameLevel(closeB:GetFrameLevel() + 2)
	else
		sheetBtn:SetPoint("TOPRIGHT", CharacterFrame, "TOPRIGHT", -26, -2)
		sheetBtn:SetFrameLevel((CharacterFrame:GetFrameLevel() or 1) + 20)
	end
	sheetBtn:SetShown(PaperDollFrame and PaperDollFrame:IsVisible() and on())
	sheetBtn:SetNormalTexture("Interface\\Icons\\INV_Misc_Spyglass_03")
	sheetBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	sheetBtn:SetScript("OnClick", function() GA.Toggle() end)
	sheetBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("GearAdvisor")
		GameTooltip:AddLine("Green arrow: your " .. GA.MODE_NAME[GA.ViewMode()] .. " set changes that slot.", 1, 1, 1, true)
		GameTooltip:AddLine("Yellow arrow: only the other set changes it.", 1, 1, 1, true)
		GameTooltip:AddLine("Socket icon: a gem or enchant to add or change.", 1, 1, 1, true)
		GameTooltip:AddLine("Click: open GearAdvisor", 0.5, 0.5, 0.5)
		GameTooltip:Show()
	end)
	sheetBtn:SetScript("OnLeave", GameTooltip_Hide)
end

-- (errors go to the error handler, so BugSack shows them, instead of vanishing)
local function try(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then geterrorhandler()(err) end
end
local sheetEv = CreateFrame("Frame")
sheetEv:RegisterEvent("PLAYER_LOGIN")
sheetEv:SetScript("OnEvent", function()
	try(sheetButton)
	if not PaperDollFrame then return end
	PaperDollFrame:HookScript("OnShow", function()
		if sheetBtn then sheetBtn:SetShown(on()) end
		try(paintSheet)
	end)
	PaperDollFrame:HookScript("OnHide", function() if sheetBtn then sheetBtn:Hide() end end)
end)

---------------------------------------------------------------------------
-- New upgrades
---------------------------------------------------------------------------
GA.OnNewUpgrades = function(fresh)
	local p = GA.Profile()
	if not p then return end
	-- only real upgrades: one that rounds to +0.0% isn't news
	local kept = {}
	for _, f in ipairs(fresh) do
		local best = 0
		for _, s in pairs(f.modes) do if s.gain > best then best = s.gain end end
		if best / p.baseDps * 100 >= 0.1 then kept[#kept + 1] = f end
	end
	fresh = kept
	for _, f in ipairs(fresh) do
		local parts = {}
		for _, mode in ipairs(GA.MODES) do
			local s = f.modes[mode]
			if s then parts[#parts + 1] = ("%s %+.1f%% (%s)"):format(GA.MODE_NAME[mode], s.gain / p.baseDps * 100, GA.SLOT_NAME[s.slot]) end
		end
		print(P .. GREEN .. "GearAdvisor: new upgrade|r " .. f.link .. "  " .. table.concat(parts, ", ") .. GREY .. "  (/varuz gear)|r")
		if UIErrorsFrame then UIErrorsFrame:AddMessage("GearAdvisor: new upgrade " .. f.link, 0.3, 1, 0.4) end
	end
	if #fresh > 0 and SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST then PlaySound(SOUNDKIT.UI_EPICLOOT_TOAST) end
end

local prevSolved = GA.OnSolved
GA.OnSolved = function(...)
	if prevSolved then prevSolved(...) end
	try(paintSheet)
end

---------------------------------------------------------------------------
-- Quest rewards
---------------------------------------------------------------------------
local function rewardText(button)
	if not button.varuzGA then
		button.varuzGA = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		button.varuzGA:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 48, -2)
		button.varuzGA:SetJustifyH("LEFT")
	end
	return button.varuzGA
end

local function paintRewards(tries)
	if InCombatLockdown() or not on() or not QuestInfoFrame then return end
	local rf = QuestInfoFrame.rewardsFrame
	if not (rf and rf:IsShown() and QuestInfo_GetRewardButton) then return end
	local log = QuestInfoFrame.questLog
	local n
	if log then
		local qid = C_QuestLog.GetSelectedQuest and C_QuestLog.GetSelectedQuest()
		n = qid and GetNumQuestLogChoices and GetNumQuestLogChoices(qid, true) or 0
	else
		n = GetNumQuestChoices and GetNumQuestChoices() or 0
	end
	local best, bestTop, missing = nil, 0.05, false
	local buttons = {}
	for i = 1, n do
		local b = QuestInfo_GetRewardButton(rf, i)
		local link = b and (log and GetQuestLogItemLink("choice", i) or (not log and GetQuestItemLink("choice", i)))
		if b and b:IsShown() and link then
			local txt, top = gainText(link, true)
			local fs = rewardText(b)
			if txt then
				fs:SetText(txt)
				fs:Show()
				buttons[#buttons + 1] = b
				if top and top > bestTop then best, bestTop = b, top end
			else
				fs:Hide()
				missing = true
			end
		end
	end
	for _, b in ipairs(buttons) do
		if b == best then b.varuzGA:SetText(GOLD .. "Best: |r" .. b.varuzGA:GetText()) end
	end
	if missing and (tries or 0) < 3 then C_Timer.After(0.5, function() paintRewards((tries or 0) + 1) end) end
end
if QuestInfo_Display then hooksecurefunc("QuestInfo_Display", function() pcall(paintRewards, 0) end) end

---------------------------------------------------------------------------
-- Great Vault
---------------------------------------------------------------------------
local function paintVault()
	local f = WeeklyRewardsFrame
	if not (f and f:IsShown()) or InCombatLockdown() or not on() then return end
	for _, a in ipairs(f.Activities or {}) do
		local info = a.info
		local link
		local reward = info and info.rewards and info.rewards[1]
		if reward and reward.itemDBID and C_WeeklyRewards.GetItemHyperlink then
			link = C_WeeklyRewards.GetItemHyperlink(reward.itemDBID)
		end
		if not a.varuzGA then
			a.varuzGA = a:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			a.varuzGA:SetPoint("BOTTOM", a, "BOTTOM", 0, 6)
		end
		local txt = link and gainText(link, true)
		a.varuzGA:SetText(txt or "")
		a.varuzGA:SetShown(txt ~= nil)
	end
end
EventUtil.ContinueOnAddOnLoaded("Blizzard_WeeklyRewards", function()
	if not WeeklyRewardsFrame then return end
	WeeklyRewardsFrame:HookScript("OnShow", function() C_Timer.After(0.3, function() pcall(paintVault) end) end)
	if WeeklyRewardsFrame.Refresh then hooksecurefunc(WeeklyRewardsFrame, "Refresh", function() C_Timer.After(0.3, function() pcall(paintVault) end) end) end
end)

---------------------------------------------------------------------------
-- Item Upgrade: which piece first
---------------------------------------------------------------------------
local upPanel
local function paintUpgrades()
	local f = ItemUpgradeFrame
	if not (f and f:IsShown()) or not on() then return end
	if not upPanel then
		upPanel = CreateFrame("Frame", nil, f, "BackdropTemplate")
		upPanel:SetPoint("TOPLEFT", f, "TOPRIGHT", 4, 0)
		upPanel:SetWidth(320)
		upPanel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		upPanel:SetBackdropColor(0.05, 0.05, 0.06, 0.94)
		upPanel:SetBackdropBorderColor(1, 0.82, 0.2, 0.5)
		upPanel.text = upPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		upPanel.text:SetPoint("TOPLEFT", 10, -10)
		upPanel.text:SetWidth(300)
		upPanel.text:SetJustifyH("LEFT")
		upPanel.text:SetSpacing(2)
	end
	local lines = { GOLD .. "GearAdvisor: upgrade first|r", GREY .. "gain from one upgrade step, best set|r" }
	for _, mode in ipairs(GA.MODES) do
		lines[#lines + 1] = " "
		lines[#lines + 1] = GA.MODE_NAME[mode] .. ":"
		local list = GA.UpgradeOptions(mode)
		if #list == 0 then lines[#lines + 1] = GREY .. "  nothing left to upgrade|r" end
		for i, u in ipairs(list) do
			if i > 5 then break end
			lines[#lines + 1] = ("  %d. %s%+.2f%%|r %s %s(%s, %d left)|r"):format(i, GREEN, u.pct, u.it.link, GREY, u.track or "?", u.steps)
		end
	end
	lines[#lines + 1] = " "
	lines[#lines + 1] = GREY .. "Estimate: ~3 item levels a step. Weapons and trinkets usually lead.|r"
	upPanel.text:SetText(table.concat(lines, "\n"))
	upPanel:SetHeight(upPanel.text:GetStringHeight() + 20)
	upPanel:Show()
end
GA.UpgradeReport = function(max)
	local out = {}
	for _, mode in ipairs(GA.MODES) do
		out[#out + 1] = GOLD .. GA.MODE_NAME[mode] .. " set: one upgrade step on...|r"
		local list = GA.UpgradeOptions(mode)
		if #list == 0 then out[#out + 1] = GREY .. "  nothing left to upgrade|r" end
		for i, u in ipairs(list) do
			if i > (max or 8) then break end
			out[#out + 1] = ("  %d. %s%+.2f%%|r %s %s(%s, %d steps left)|r"):format(i, GREEN, u.pct, u.it.link, GREY, u.track or "?", u.steps)
		end
		out[#out + 1] = " "
	end
	return out
end
EventUtil.ContinueOnAddOnLoaded("Blizzard_ItemUpgradeUI", function()
	if ItemUpgradeFrame then ItemUpgradeFrame:HookScript("OnShow", function() C_Timer.After(0.2, function() pcall(paintUpgrades) end) end) end
end)

---------------------------------------------------------------------------
-- Adventure Guide loot
---------------------------------------------------------------------------
-- Dungeon loot in the Guide is listed at Mythic 0; score it as a drop from
-- the key you picked in Where to get it ("@+10").
local function keyGainText(link)
	local L = GA.Loot
	if not (L and L.GainAtKey and EJ_GetDifficulty and EJ_GetDifficulty() == 23) then return nil end
	local key = L.Settings().key
	if type(key) ~= "number" or key < 2 then return nil end
	local g, it = L.GainAtKey(link, key)
	if not g then
		if it and not it.usable then return GREY .. "not for you|r" end
		return nil
	end
	local parts = {}
	for _, mode in ipairs(GA.MODES) do
		local e = g[mode]
		if e then parts[#parts + 1] = (e.pct > 0.05 and GREEN or GREY) .. ("%+.1f%%|r %s"):format(e.pct, mode == "st" and "ST" or "AoE") end
	end
	return table.concat(parts, "  ") .. GOLD .. "  @+" .. key .. "|r"
end

local function paintLootButton(frame, elementData, tries)
	if not frame or InCombatLockdown() or not on() then return end
	local link = frame.link
	if not link and type(elementData) == "table" and elementData.index and C_EncounterJournal.GetLootInfoByIndex then
		local info = C_EncounterJournal.GetLootInfoByIndex(elementData.index)
		link = info and info.link
	end
	if not frame.varuzGA then
		-- on a dark pill with an outline: the Guide's parchment swallows plain text
		local pill = frame:CreateTexture(nil, "OVERLAY", nil, 6)
		pill:SetColorTexture(0.04, 0.04, 0.05, 0.82)
		frame.varuzPill = pill
		local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetDrawLayer("OVERLAY", 7)
		local font, size = fs:GetFont()
		if font then fs:SetFont(font, (size or 10) + 1, "OUTLINE") end
		fs:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 5)
		fs:SetJustifyH("RIGHT")
		pill:SetPoint("TOPLEFT", fs, "TOPLEFT", -4, 2)
		pill:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", 4, -2)
		frame.varuzGA = fs
	end
	local txt = type(link) == "string" and (keyGainText(link) or gainText(link, true))
	if not txt and (tries or 0) < 3 and type(link) == "string" then
		C_Timer.After(0.5, function() if frame:IsShown() then paintLootButton(frame, elementData, (tries or 0) + 1) end end)
	end
	frame.varuzGA:SetText(txt or "")
	frame.varuzGA:SetShown(txt ~= nil)
	frame.varuzPill:SetShown(txt ~= nil)
	-- the Guide's armor type ("Polearms") sat under it: move it left of the pill
	local at = frame.armorType
	if at and at.GetPoint then
		if not frame.varuzATPoint then frame.varuzATPoint = { at:GetPoint(1) } end
		at:ClearAllPoints()
		if txt then
			at:SetPoint("RIGHT", frame.varuzPill, "LEFT", -6, 0)
		else
			at:SetPoint(unpack(frame.varuzATPoint))
		end
	end
end
EventUtil.ContinueOnAddOnLoaded("Blizzard_EncounterJournal", function()
	local box = EncounterJournal and EncounterJournal.encounter and EncounterJournal.encounter.info
		and EncounterJournal.encounter.info.LootContainer and EncounterJournal.encounter.info.LootContainer.ScrollBox
	if box and ScrollUtil and ScrollUtil.AddInitializedFrameCallback then
		ScrollUtil.AddInitializedFrameCallback(box, function(_, frame, elementData) pcall(paintLootButton, frame, elementData, 0) end, GA, true)
	elseif EncounterJournalItemMixin then
		hooksecurefunc(EncounterJournalItemMixin, "Init", function(self, elementData) pcall(paintLootButton, self, elementData, 0) end)
	end
end)

---------------------------------------------------------------------------
-- Repaint when gear or bags change
---------------------------------------------------------------------------
GA.OnRefreshed = function()
	try(paintSheet)
	if ItemUpgradeFrame and ItemUpgradeFrame:IsShown() then pcall(paintUpgrades) end
end
