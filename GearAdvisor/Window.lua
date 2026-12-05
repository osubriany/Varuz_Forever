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
end

---------------------------------------------------------------------------
-- Equip a set (out of combat), one piece at a time, then save it
---------------------------------------------------------------------------
local busy = false
local function equipBest(mode)
	mode = mode or GA.ViewMode()
	if InCombatLockdown() then print(P .. "not in a fight") return end
	if busy then return end
	local r = GA.Result(mode)
	if not r then return end
	if #r.swaps == 0 then
		print(P .. ("you're already wearing your best %s set"):format(GA.MODE_NAME[mode]))
		saveSet(mode)
		return
	end
	local queue = {}
	for _, s in ipairs(r.swaps) do queue[#queue + 1] = s end
	busy = true
	local function step()
		if InCombatLockdown() then busy = false print(P .. "stopped: you entered combat") return end
		local s = table.remove(queue, 1)
		if not s then
			busy = false
			print(P .. ("best %s set equipped"):format(GA.MODE_NAME[mode]))
			C_Timer.After(0.6, function() saveSet(mode) end)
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
GA.EquipBest = equipBest

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local win = CreateFrame("Frame", "VaruzForeverGearAdvisor", UIParent, "BackdropTemplate")
win:SetSize(500, 360)
win:SetPoint("CENTER", 0, 60)
win:SetFrameStrata("DIALOG")
win:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
win:SetBackdropColor(0.05, 0.05, 0.06, 0.94)
win:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.5)
win:SetMovable(true)
win:EnableMouse(true)
win:RegisterForDrag("LeftButton")
win:SetScript("OnDragStart", win.StartMoving)
win:SetScript("OnDragStop", win.StopMovingOrSizing)
win:SetClampedToScreen(true)
win:Hide()
tinsert(UISpecialFrames, "VaruzForeverGearAdvisor")

local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 12, -10)
title:SetText("GearAdvisor")
local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 2, 2)

-- two tabs pick which set the window (and the character sheet) shows
local TAB_LABEL = { st = "Single target", aoe = "AoE / M+" }
local tabs = {}
for i, m in ipairs(GA.MODES) do
	local t = CreateFrame("Button", nil, win, "BackdropTemplate")
	t:SetSize(234, 26)
	t:SetPoint("TOPLEFT", 12 + (i - 1) * 242, -36)
	t:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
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
			self.label:SetText("|cff9aa1ad" .. txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r")
		end
	end
	tabs[m] = t
end

local head = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
head:SetPoint("TOPLEFT", 12, -70)
head:SetPoint("RIGHT", -12, 0)
head:SetJustifyH("LEFT")

-- the body scrolls once it's taller than MAX_BODY
local MAX_BODY = 480
local scroller = CreateFrame("ScrollFrame", nil, win)
scroller:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -10)
scroller:SetPoint("RIGHT", -12, 0)
scroller:SetHeight(100)
local inner = CreateFrame("Frame", nil, scroller)
inner:SetSize(476, 100)
scroller:SetScrollChild(inner)
scroller:EnableMouseWheel(true)
scroller:SetScript("OnMouseWheel", function(self, delta)
	local max = math.max(0, inner:GetHeight() - self:GetHeight())
	self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
end)
local body = inner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
body:SetPoint("TOPLEFT", 0, 0)
body:SetWidth(470)
body:SetJustifyH("LEFT")
body:SetJustifyV("TOP")
body:SetSpacing(3)

local function button(text, x, w, fn)
	local b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
	b:SetSize(w, 22)
	b:SetPoint("BOTTOMLEFT", x, 10)
	b:SetText(text)
	b:SetScript("OnClick", fn)
	return b
end
local equipB = button("Equip and save", 12, 150, function() equipBest() end)
-- what the body lists: the set, every option per slot, or upgrade order
local VIEW_NEXT = { sets = "slots", slots = "upgrades", upgrades = "sets" }
local VIEW_LABEL = { sets = "View: set", slots = "View: by slot", upgrades = "View: upgrades" }
local viewB
viewB = button(VIEW_LABEL.sets, 168, 150, function()
	local d = GA.DB()
	d.view = VIEW_NEXT[d.view or "sets"]
	scroller:SetVerticalScroll(0)
	win:Refresh()
end)
button("Re-check", 324, 100, function() GA.Invalidate(true) win:Refresh() end)

function win:Refresh()
	local p = GA.Profile()
	if not p then
		head:SetText("No profile for your spec yet (Beast Mastery Hunter only for now).")
		body:SetText("")
		return
	end
	local mode = GA.ViewMode()
	local r, all = GA.Result(mode)
	for m, t in pairs(tabs) do t.on = m == mode t:Paint() end
	if not r then head:SetText("Reading your gear...") body:SetText("") return end
	-- each tab carries its set's gain over what you wear now
	for _, m in ipairs(GA.MODES) do
		local rm = all[m]
		if rm then
			local gain = pct(rm.score - rm.wornScore, p)
			tabs[m]:Paint(gain > 0.05 and ("  |cff66ff66%+.1f%%|r"):format(gain) or "  (wearing it)")
		end
	end
	head:SetFormattedText("%s  |cff9aa1ad- showing your %s set|r", p.name, SHORT[mode])
	local lines = {}
	local view = GA.DB().view or "sets"
	viewB:SetText(VIEW_LABEL[view])
	if view == "slots" then
		lines[#lines + 1] = ("|cff9aa1adEverything you own for each slot, ranked for your %s set. %% is the change if swapped in.|r"):format(GA.MODE_NAME[mode])
		for _, g in ipairs({ 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 13, 16 }) do
			local report = GA.SlotReport and GA.SlotReport(g, mode, (g == 11 or g == 13) and 5 or 3, true) or {}
			if #report > 0 then
				lines[#lines + 1] = " "
				lines[#lines + 1] = "|cffffd100" .. (g == 11 and "Rings" or g == 13 and "Trinkets" or GA.SLOT_NAME[g]) .. "|r"
				for _, l in ipairs(report) do lines[#lines + 1] = l end
			end
		end
		return win:Show_(lines, r)
	elseif view == "upgrades" then
		for _, l in ipairs(GA.UpgradeReport and GA.UpgradeReport(8) or {}) do lines[#lines + 1] = l end
		lines[#lines + 1] = "|cff777777Gain from one upgrade step (about 3 item levels), against each best set. Same list shows beside the Item Upgrade window.|r"
		return win:Show_(lines, r)
	end
	if #r.swaps == 0 then
		lines[#lines + 1] = ("|cff66ff66You're wearing your best %s set from what you carry.|r"):format(GA.MODE_NAME[mode])
	else
		table.sort(r.swaps, function(a, b) return a.gain > b.gain end)
		for _, s in ipairs(r.swaps) do
			local from = s.from and s.from.link or "|cff777777(empty)|r"
			lines[#lines + 1] = ("|cff66ff66%+.1f%%|r  %s: %s  |cff9aa1ad<|r  %s%s"):format(
				pct(s.gain, p), GA.SLOT_NAME[s.slot], s.cand.it.link, from,
				s.cand.both and "" or "  |cffffaa33(this set only)|r")
			if s.cand.it.known then lines[#lines + 1] = "      |cff9aa1ad" .. s.cand.it.known .. "|r" end
		end
	end
	-- gems and enchants for this set
	if r.todo then
		lines[#lines + 1] = " "
		local dps = 0
		for _, t in ipairs(r.todo) do if not t.noDps then dps = dps + 1 end end
		if dps == 0 then
			lines[#lines + 1] = "|cff66ff66Gems and enchants: all set for this set.|r"
		else
			lines[#lines + 1] = ("|cffffd100Gems and enchants:|r |cff66ff66%+.1f%%|r once done"):format(r.finishPct or 0)
		end
		for i, t in ipairs(r.todo) do
			if i > 14 then lines[#lines + 1] = "  |cff9aa1ad...|r" break end
			lines[#lines + 1] = ("  %s%s: %s|r"):format(t.noDps and "|cff777777" or "|cffffffff", GA.SLOT_NAME[t.slot], t.text)
		end
	end
	-- pieces the two sets disagree on: what a swap between them changes
	local other = all[mode == "aoe" and "st" or "aoe"]
	if other then
		local diff = {}
		for _, slot in ipairs({ 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16 }) do
			local a, b = r.best[slot], other.best[slot]
			if a and b and a.it ~= b.it then diff[#diff + 1] = GA.SLOT_NAME[slot] end
		end
		lines[#lines + 1] = " "
		lines[#lines + 1] = #diff == 0 and "|cff9aa1adBoth sets are the same gear: no swapping between content.|r"
			or ("|cff9aa1adThe %s set differs in: %s|r"):format(GA.MODE_NAME[mode == "aoe" and "st" or "aoe"], table.concat(diff, ", "))
	end
	-- secondary stats: rating, percent from rating, and after the penalty past 30%
	local function statLine(label, rr, tier)
		if not rr then return nil end
		local sp = {}
		for _, s in ipairs({ { "mastery", "Mastery" }, { "crit", "Crit" }, { "haste", "Haste" }, { "vers", "Vers" } }) do
			local raw, after = GA.Percent(s[1], rr[s[1]] or 0)
			local lost = raw - after
			sp[#sp + 1] = lost > 0.05 and ("%s %.1f%% |cffff7744(%.1f%% lost to DR)|r"):format(s[2], after, lost)
				or ("%s %.1f%%"):format(s[2], after)
		end
		return ("%s: %s  |cff9aa1adtier %d|r"):format(label, table.concat(sp, ", "), tier or 0)
	end
	lines[#lines + 1] = " "
	lines[#lines + 1] = statLine("|cff9aa1adWorn|r", r.rWorn, r.tierWorn)
	if #r.swaps > 0 then lines[#lines + 1] = statLine("|cff66ff66Best|r", r.rBest, r.tierBest) end
	lines[#lines + 1] = "|cff777777(from rating only; past 30% each 10% more is worth 10% less)|r"
	-- items it couldn't score
	local unknown = {}
	for _, c in pairs(r.best) do if c.it.unknown then unknown[#unknown + 1] = c.it.link end end
	if #unknown > 0 then
		lines[#lines + 1] = " "
		lines[#lines + 1] = "|cffffaa33Effects not scored (sim these):|r " .. table.concat(unknown, ", ")
	end
	lines[#lines + 1] = " "
	lines[#lines + 1] = ("|cff777777Equip saves the set as \"%s\" for the equipment manager. Items either set uses are never marked Sell.|r"):format(SET_NAME[mode])
	lines[#lines + 1] = "|cff777777Weights: SimC via MythicSim, 12.1.7. Tier, effects and weapon DPS are estimates; /varuz gear weight <stat> <n> to tune.|r"
	win:Show_(lines, r)
end

function win:Show_(lines, r)
	body:SetText(table.concat(lines, "\n"))
	local h = body:GetStringHeight() + 4
	inner:SetHeight(h)
	scroller:SetHeight(math.min(h, MAX_BODY))
	win:SetHeight(math.max(234, 124 + math.min(h, MAX_BODY) + 40))
	equipB:SetText((#r.swaps > 0 and "Equip " or "Save ") .. (GA.ViewMode() == "aoe" and "AoE" or "ST") .. " set")
end

GA.OnSolved = function() if win:IsShown() then win:Refresh() end end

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

-- /varuz gear [aoe | st | equip [st|aoe] | auto on|off | loadout st|aoe|clear | reset | weight <stat> <n>]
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
			print(P .. "/varuz gear [aoe | st | equip [st|aoe] | auto on|off | loadout st|aoe|clear | status | reset | weight <agility|mastery|crit|haste|vers|wdps> <number>]")
		end
	end
	if win:IsShown() then win:Refresh() end
end
