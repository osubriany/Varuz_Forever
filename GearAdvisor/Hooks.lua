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
local CreateFrame, C_Timer = ns.PerfScope("GearAdvisor Hooks") -- timed under /varuz perf deep
local GA = ns.GearAdvisor
local P = "|cff40c8f0Varuz Forever|r: "
local GREEN, GREY, GOLD = "|cff66ff66", "|cff9aa1ad", "|cffffd100"

local function on() return GA.Profile() ~= nil end

-- "+1.2% ST  +0.4% AoE" for an item link; nil while it isn't loaded.
-- A hidden tooltip loaded with a vault reward, read back as tooltip data
-- ({ lines = { {leftText=...}, ... } }), the way the vault shows it.
local scanTip
function GA.ScanWeeklyTip(dbid)
	if not dbid then return nil end
	if not scanTip then
		scanTip = CreateFrame("GameTooltip", "VaruzGAVaultScanTip", nil, "GameTooltipTemplate")
	end
	scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
	scanTip:ClearLines()
	if not (scanTip.SetWeeklyReward and pcall(scanTip.SetWeeklyReward, scanTip, dbid)) then return nil end
	local lines = {}
	for i = 1, scanTip:NumLines() do
		local fs = _G["VaruzGAVaultScanTipTextLeft" .. i]
		local t = fs and fs:GetText()
		if type(t) == "string" and not (ns.isSecret and ns.isSecret(t)) then lines[#lines + 1] = { leftText = t } end
	end
	scanTip:Hide()
	if #lines < 3 then return nil end
	return { lines = lines }
end

-- "+1.2% ST  +0.4% AoE" for a { st = {pct}, aoe = {pct} } table, and the top pct
local function pctParts(g, short)
	local parts, top = {}, -math.huge
	for _, mode in ipairs(GA.MODES) do
		local e = g and g[mode]
		if e and e.pct then
			if e.pct > top then top = e.pct end
			local label = short and GA.ShortMode(mode) or GA.MODE_NAME[mode]
			parts[#parts + 1] = (e.pct > 0.05 and GREEN or GREY) .. ("%+.1f%%|r %s"):format(e.pct, label)
		end
	end
	if #parts == 0 then return nil end
	return table.concat(parts, "  "), top
end
GA.PctParts = pctParts

-- An item's gain line. A piece that can still be upgraded is shown fully
-- upgraded against your gear fully upgraded ("6/6 +1.4% ST  +1.2% AoE"):
-- that's what decides whether it's worth taking. Also returns the as-it-drops
-- text and the fully upgraded text on their own (for hover tooltips).
local function gainText(link, short, tip)
	local g, it = GA.GainFor(link, tip)
	if not g then
		if it and not it.usable then return GREY .. "not for you|r", -math.huge end
		return nil
	end
	local now, top = pctParts(g, short)
	if not now then return nil end
	local mg, rank
	if GA.MaxedGains then mg, rank = GA.MaxedGains(it) end
	local maxed, mtop = pctParts(mg, short)
	if maxed then return rank .. " " .. maxed, mtop, now, rank .. " " .. maxed end
	return now, top, now, nil
end
GA.GainText = gainText

-- why an item got no gain line (shown in grey where the gain would go)
function GA.WhyNoGain(link, tip)
	if InCombatLockdown() then return "GearAdvisor: after combat" end
	if not GA.Profile() then return "GearAdvisor: no profile for this spec" end
	local g, it = GA.GainFor(link, tip)
	if not it then return "GA: " .. ((GA.readFail and GA.readFail[link]) or "item data not loaded") end
	if g and next(g) == nil then
		local why = GA.Explain(it, it.slots and it.slots[1], "st")
		if why and why ~= "" then return why end
		return "GearAdvisor: can't be fitted into your set"
	end
	return "GearAdvisor: no score"
end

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
	[13] = "CharacterTrinket0Slot", [14] = "CharacterTrinket1Slot", [16] = "CharacterMainHandSlot", [17] = "CharacterSecondaryHandSlot",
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
-- on the Character tab always; grey when your spec has no profile yet
local function showButton()
	if not sheetBtn then return end
	local tex = sheetBtn:GetNormalTexture()
	if tex then tex:SetDesaturated(not on()) end
	sheetBtn:SetAlpha(on() and 1 or 0.6)
	sheetBtn:SetShown(PaperDollFrame ~= nil and PaperDollFrame:IsVisible())
end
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
	sheetBtn:SetNormalTexture("Interface\\Icons\\INV_Misc_Spyglass_03")
	sheetBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	sheetBtn:SetScript("OnClick", function() GA.Toggle() end)
	sheetBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("GearAdvisor")
		if not on() then
			GameTooltip:AddLine("No gear profile for this spec yet.", 1, 1, 1, true)
			GameTooltip:Show()
			return
		end
		GameTooltip:AddLine("Green arrow: your " .. GA.MODE_NAME[GA.ViewMode()] .. " set changes that slot.", 1, 1, 1, true)
		GameTooltip:AddLine("Yellow arrow: only the other set changes it.", 1, 1, 1, true)
		GameTooltip:AddLine("Socket icon: a gem or enchant to add or change.", 1, 1, 1, true)
		GameTooltip:AddLine("Click: open GearAdvisor", 0.5, 0.5, 0.5)
		GameTooltip:Show()
	end)
	sheetBtn:SetScript("OnLeave", GameTooltip_Hide)
	showButton()
end

-- (errors go to the error handler, so BugSack shows them, instead of vanishing)
local function try(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then geterrorhandler()(err) end
end
local sheetEv = CreateFrame("Frame")
sheetEv:RegisterEvent("PLAYER_LOGIN")
pcall(sheetEv.RegisterEvent, sheetEv, "PLAYER_SPECIALIZATION_CHANGED")
sheetEv:SetScript("OnEvent", function(_, event)
	if event ~= "PLAYER_LOGIN" then showButton() return end
	try(sheetButton)
	if not PaperDollFrame then return end
	PaperDollFrame:HookScript("OnShow", function()
		showButton()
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
			if s then parts[#parts + 1] = ("%s %+.1f%% (%s%s)"):format(GA.MODE_NAME[mode], s.gain / p.baseDps * 100, GA.SLOT_NAME[s.slot], s.cand.it.cat and ", once converted at the Catalyst" or "") end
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
-- A vault item's data often isn't loaded the moment the vault opens: ask for
-- it, and paint again shortly for any piece that couldn't be scored yet.
local paintVault
local function vaultRetry(tries)
	if tries >= 6 then return end
	C_Timer.After(0.5, function() pcall(paintVault, tries + 1) end)
end
paintVault = function(tries)
	tries = tries or 0
	local f = WeeklyRewardsFrame
	if not (f and f:IsShown()) or InCombatLockdown() or not on() then return end
	local missing = false
	for _, a in ipairs(f.Activities or {}) do
		local info = a.info
		local link
		-- the item: not always the first reward listed (a currency can come first)
		-- Mythic+ rows also list the Mythic Keystone as a reward: skip it, as the
		-- vault itself does. Best of all, the item the vault's frame shows.
		local reward
		local shown = a.ItemFrame and a.ItemFrame.displayedItemDBID
		local function isKey(r)
			if r.id == 180653 then return true end
			local ok, k = pcall(C_Item.IsItemKeystoneByID or function() end, r.id)
			return ok and k == true
		end
		for _, r in ipairs(info and info.rewards or {}) do
			if r.itemDBID and shown and r.itemDBID == shown then reward = r break end
		end
		if not reward then
			for _, r in ipairs(info and info.rewards or {}) do
				if r.itemDBID and not isKey(r) then reward = r break end
			end
		end
		-- The item link the vault's tooltip is built from is the real piece. The
		-- one from GetItemHyperlink can be a stand-in that isn't even gear
		-- (INVTYPE_NON_EQUIP_IGNORE), with nothing GearAdvisor can score.
		local tip
		if reward and C_TooltipInfo and C_TooltipInfo.GetWeeklyReward then
			local ok, data = pcall(C_TooltipInfo.GetWeeklyReward, reward.itemDBID)
			if ok and type(data) == "table" then
				local h = data.hyperlink
				if type(h) == "string" and not (ns.isSecret and ns.isSecret(h)) and h:find("item:") then link = h end
				-- Mythic+ rewards: the link is the Mythic Keystone's (180653), so read
				-- the piece off the tooltip the vault shows instead
				local id = link and tonumber(link:match("item:(%d+)"))
				if id == 180653 or (id and C_Item.GetItemInfoInstant and select(4, C_Item.GetItemInfoInstant(id)) == "INVTYPE_NON_EQUIP_IGNORE") then
					-- the tooltip as the vault draws it (a hidden copy loaded with the
					-- same reward); the data API's copy can lack the slot line
					tip = GA.ScanWeeklyTip and GA.ScanWeeklyTip(reward.itemDBID) or data
				end
			end
		end
		if not link and reward and C_WeeklyRewards.GetItemHyperlink then
			link = C_WeeklyRewards.GetItemHyperlink(reward.itemDBID)
		end
		-- (some rows only give the example item they'll drop)
		if not link and info and info.id and C_WeeklyRewards.GetExampleRewardItemHyperlinks then
			local ok, l = pcall(C_WeeklyRewards.GetExampleRewardItemHyperlinks, info.id)
			if ok and type(l) == "string" and l ~= "" then link = l end
		end
		if not a.varuzGA then
			a.varuzGA = a:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			a.varuzGA:SetPoint("BOTTOM", a, "BOTTOM", 0, 6)
			a.varuzGA:SetWidth(math.max(120, (a:GetWidth() or 160) - 12))
			a.varuzGA:SetMaxLines(1)
			a.varuzGA:SetWordWrap(false)
			-- hover: today's numbers and the fully upgraded ones, spelled out
			local hit = CreateFrame("Frame", nil, a)
			hit:SetAllPoints(a.varuzGA)
			hit:EnableMouse(true)
			hit:SetScript("OnEnter", function(self)
				if not a.varuzNow then return end
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:AddLine("GearAdvisor")
				GameTooltip:AddLine("As it drops: " .. a.varuzNow, 1, 1, 1)
				if a.varuzMaxed then
					GameTooltip:AddLine("Fully upgraded: " .. a.varuzMaxed, 1, 1, 1)
					GameTooltip:AddLine("Both it and your gear at the top of their upgrade tracks.", 0.7, 0.7, 0.7, true)
				end
				GameTooltip:Show()
			end)
			hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
		end
		-- (an upgradable piece shows as both would be fully upgraded; the hover
		-- spells out both)
		local txt, _, now, maxed
		if link then txt, _, now, maxed = gainText(link, true, tip) end
		a.varuzNow, a.varuzMaxed = now, maxed
		-- still nothing after the retries: say why rather than leave it blank
		if link and not txt and tries >= 6 then txt = GREY .. GA.WhyNoGain(link, tip) .. "|r" end
		a.varuzGA:SetText(txt or "")
		a.varuzGA:SetShown(txt ~= nil)
		if link and not txt then
			missing = true
			-- repaint the moment the game has this exact item (bonuses and all)
			if Item and Item.CreateFromItemLink and not a.varuzWait and (a.varuzWaits or 0) < 3 then
				a.varuzWaits = (a.varuzWaits or 0) + 1
				local item = Item:CreateFromItemLink(link)
				if item and not item:IsItemEmpty() then
					a.varuzWait = true
					item:ContinueOnItemLoad(function() a.varuzWait = nil; C_Timer.After(0.1, function() pcall(paintVault, 0) end) end)
				end
			end
			local id = (link and tonumber(link:match("item:(%d+)"))) or reward.id
			if id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		end
	end
	if missing then vaultRetry(tries) end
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
	-- fully upgraded against your gear fully upgraded, when it can be upgraded
	local mg, rank
	if GA.MaxedGains then mg, rank = GA.MaxedGains(L.AtKey and L.AtKey(it, key) or it) end
	local maxed = pctParts(mg, true)
	if maxed then return rank .. " " .. maxed .. GOLD .. "  @+" .. key .. "|r" end
	return (pctParts(g, true) or "") .. GOLD .. "  @+" .. key .. "|r"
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
