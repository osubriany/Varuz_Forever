-- Varuz_Forever GearAdvisor: "someone just got an upgrade".
--
-- A flashy toast with the level-up fanfare when you, or someone in your party
-- or raid, loots or wins gear that is an upgrade for them.
--
-- You: scored by GearAdvisor against what you're wearing, both sides fully
-- upgraded (and as it drops). Without a GearAdvisor profile for your spec,
-- item level is used instead.
-- Others: item level against their inspected gear, for armor their class
-- wears. GearAdvisor can't score another character.
--
-- (LootAlert.lua is the other direction: their drop, your upgrade.)
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("GearAdvisor UpgradeToast")
local GA = ns.GearAdvisor
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if v == nil or isSecret(v) then return nil end return v end
local function on() return ns.F("upgradeToast") end

local P = "|cff33ff99GearAdvisor|r: "
local GREEN, GREY = "|cff5ce680", "|cff9aa1ad"
local SOUND = 569593 -- the level-up fanfare

---------------------------------------------------------------------------
-- The toast
---------------------------------------------------------------------------
local W, H, MAX_TOASTS, DURATION = 380, 80, 3, 8
local active, pool = {}, {}

local function layout()
	-- under LootAlert's cards when they're up, so the two never overlap
	local cards = _G.VaruzForeverLootAlert
	local prev = cards and cards:IsShown() and cards or nil
	for _, t in ipairs(active) do
		t:ClearAllPoints()
		if prev then t:SetPoint("TOP", prev, "BOTTOM", 0, -12)
		else t:SetPoint("TOP", UIParent, "TOP", 0, -150) end
		prev = t
	end
end

local function release(t)
	t.pop:Stop()
	t.flash:Stop()
	t.fade:Stop()
	t:Hide()
	for i, other in ipairs(active) do
		if other == t then table.remove(active, i) break end
	end
	pool[#pool + 1] = t
	layout()
end

local function makeToast()
	local t = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
	t:SetSize(W, H)
	t:SetFrameStrata("HIGH")
	t:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
	t:SetBackdropColor(0.06, 0.04, 0.01, 0.92)
	t:SetBackdropBorderColor(1, 0.82, 0, 1)

	t.glow = t:CreateTexture(nil, "BORDER")
	t.glow:SetPoint("TOPLEFT", -10, 10)
	t.glow:SetPoint("BOTTOMRIGHT", 10, -10)
	t.glow:SetColorTexture(1, 0.75, 0.1, 0.55)
	t.glow:SetBlendMode("ADD")
	t.glow:SetAlpha(0)

	t.icon = t:CreateTexture(nil, "ARTWORK")
	t.icon:SetSize(52, 52)
	t.icon:SetPoint("LEFT", 8, 0)
	t.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

	t.title = t:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	t.title:SetPoint("TOPLEFT", t.icon, "TOPRIGHT", 10, 4)
	t.title:SetPoint("RIGHT", -8, 0)
	t.title:SetJustifyH("LEFT")

	t.item = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	t.item:SetPoint("TOPLEFT", t.title, "BOTTOMLEFT", 0, -3)
	t.item:SetPoint("RIGHT", -8, 0)
	t.item:SetJustifyH("LEFT")
	t.item:SetWordWrap(false)

	t.gain = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	t.gain:SetPoint("TOPLEFT", t.item, "BOTTOMLEFT", 0, -3)
	t.gain:SetJustifyH("LEFT")

	t.sub = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	t.sub:SetPoint("TOPLEFT", t.gain, "BOTTOMLEFT", 0, -2)
	t.sub:SetJustifyH("LEFT")

	t.pop = t:CreateAnimationGroup()
	local grow = t.pop:CreateAnimation("Scale")
	grow:SetScaleFrom(0.5, 0.5)
	grow:SetScaleTo(1, 1)
	grow:SetDuration(0.25)
	grow:SetSmoothing("OUT")

	t.flash = t.glow:CreateAnimationGroup()
	local pulse = t.flash:CreateAnimation("Alpha")
	pulse:SetFromAlpha(0)
	pulse:SetToAlpha(1)
	pulse:SetDuration(0.35)
	t.flash:SetLooping("BOUNCE")

	t.fade = t:CreateAnimationGroup()
	local out = t.fade:CreateAnimation("Alpha")
	out:SetFromAlpha(1)
	out:SetToAlpha(0)
	out:SetStartDelay(DURATION)
	out:SetDuration(0.8)
	t.fade:SetScript("OnFinished", function() release(t) end)

	-- hover for the item's tooltip; clicks go through
	t:SetMouseClickEnabled(false)
	t:SetMouseMotionEnabled(true)
	t:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetHyperlink(self.link)
		GameTooltip:Show()
	end)
	t:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return t
end

-- card: { title, link, gain, sub }
local function show(card)
	while #active >= MAX_TOASTS do release(active[1]) end
	local t = table.remove(pool) or makeToast()
	t.link = card.link
	t.icon:SetTexture(C_Item.GetItemIconByID(card.link) or 134400)
	t.title:SetText(card.title)
	t.item:SetText(card.link)
	t.gain:SetText(card.gain)
	t.sub:SetText(card.sub or "")
	t:SetAlpha(1)
	t:Show()
	active[#active + 1] = t
	layout()
	t.pop:Play()
	t.flash:Play()
	t.fade:Play()
	PlaySoundFile(SOUND, "Master")
end

---------------------------------------------------------------------------
-- Other people's gear (inspect cache)
---------------------------------------------------------------------------
local gear = {} -- [name] = { time, links = { [slot] = link } }
local pending

local function unitName(unit)
	local name = plain(safe(GetUnitName, unit, true))
	return name and Ambiguate(name, "none") or nil
end

local function groupUnits()
	local units = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do units[#units + 1] = "raid" .. i end
	elseif IsInGroup() then
		for i = 1, GetNumSubgroupMembers() do units[#units + 1] = "party" .. i end
	end
	return units
end

local function findUnit(name)
	if unitName("player") == name then return "player" end
	for _, unit in ipairs(groupUnits()) do
		if unitName(unit) == name then return unit end
	end
end

local function inspectBusy()
	return InCombatLockdown() or (InspectFrame and InspectFrame:IsShown())
end

local function requestInspect(unit, name)
	if inspectBusy() or not UnitExists(unit) or UnitIsUnit(unit, "player") or not CanInspect(unit) then return end
	pending = { unit = unit, name = name, at = GetTime() }
	NotifyInspect(unit)
end

-- one group member every few seconds, again after 5 minutes
C_Timer.NewTicker(3, function()
	if not on() or not IsInGroup() or inspectBusy() then return end
	if pending and GetTime() - pending.at < 3 then return end
	for _, unit in ipairs(groupUnits()) do
		local name = unitName(unit)
		if name and not UnitIsUnit(unit, "player") then
			local e = gear[name]
			if (not e or GetTime() - e.time > 300) and CanInspect(unit) then
				requestInspect(unit, name)
				return
			end
		end
	end
end)

local function storeInspect()
	if not pending or unitName(pending.unit) ~= pending.name then return end
	local links, count = {}, 0
	for slot = 1, 17 do
		local link = plain(GetInventoryItemLink(pending.unit, slot))
		if link then
			links[slot] = link
			count = count + 1
			C_Item.RequestLoadItemDataByID(link)
		end
	end
	-- a half-loaded inspect would make everything look like an upgrade
	if count >= 8 then gear[pending.name] = { time = GetTime(), links = links } end
	pending = nil
	if not (InspectFrame and InspectFrame:IsShown()) then ClearInspectPlayer() end
end

---------------------------------------------------------------------------
-- Item level comparison (others, and you without a profile)
---------------------------------------------------------------------------
local SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 },
	INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
	INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
	INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 },
	INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 },
	INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 16 }, INVTYPE_RANGEDRIGHT = { 16 },
}
-- armor subclass each class wears: 1 cloth, 2 leather, 3 mail, 4 plate
local ARMOR = { MAGE = 1, PRIEST = 1, WARLOCK = 1, DRUID = 2, ROGUE = 2, MONK = 2, DEMONHUNTER = 2,
	HUNTER = 3, SHAMAN = 3, EVOKER = 3, WARRIOR = 4, PALADIN = 4, DEATHKNIGHT = 4 }
local SHIELD_USERS = { WARRIOR = true, PALADIN = true, SHAMAN = true }

local function canWear(classFile, equipLoc, classID, subClassID)
	if classID ~= 4 then return true end
	if equipLoc == "INVTYPE_SHIELD" then return SHIELD_USERS[classFile] or false end
	if equipLoc ~= "INVTYPE_CLOAK" and subClassID >= 1 and subClassID <= 4 then return ARMOR[classFile] == subClassID end
	return true
end

-- item level of the piece this would replace, or nil when unknown
local function replacedLevel(equipLoc, getLink)
	local lowest
	for _, slot in ipairs(SLOTS[equipLoc]) do
		local link, level = getLink(slot), nil
		if link then
			level = C_Item.GetDetailedItemLevelInfo(link)
			if not level then return nil end
		elseif slot == 17 then
			-- an empty off hand usually means a two-hander
			if equipLoc ~= "INVTYPE_WEAPON" then
				local main = getLink(16)
				level = main and C_Item.GetDetailedItemLevelInfo(main)
			end
		else
			level = 0
		end
		if level and (not lowest or level < lowest) then lowest = level end
	end
	return lowest
end

---------------------------------------------------------------------------
-- Is it an upgrade?
---------------------------------------------------------------------------
local function pctText(pct)
	return ("%s%+.1f%%|r"):format(pct > 0.05 and GREEN or GREY, pct)
end

-- Your own loot, scored by GearAdvisor: card fields, false (not an upgrade),
-- "loading", or nil when there's no profile to score with
local function scored(link)
	local p = GA.Profile and GA.Profile()
	if not p then return nil end
	local it = GA.ReadItem(link)
	if not it then return "loading" end
	if not it.usable then return false end
	GA.Result() -- starts a solve when there isn't one yet
	local minG = GA.MinGain(p)
	local maxed, now, upgrade = {}, {}, false
	local short = { st = "ST", aoe = "AoE" }
	for _, mode in ipairs(GA.MODES) do
		if not GA.Result(mode) then return "loading" end
		local g, _, pct = GA.GainVsWorn(it, mode)
		local mg, _, mpct = GA.GainVsWorn(it, mode, true)
		if (g and g >= minG) or (mg and mg >= minG) then upgrade = true end
		if mpct then maxed[#maxed + 1] = pctText(mpct) .. " " .. short[mode] end
		if pct then now[#now + 1] = pctText(pct) .. " " .. short[mode] end
	end
	if not upgrade then return false end
	return {
		gain = table.concat(maxed, "   ") .. GREY .. "  fully upgraded|r",
		sub = GREY .. "As it drops:|r " .. table.concat(now, "   "),
	}
end

local function evaluate(name, link, tries)
	tries = tries or 0
	local unit = findUnit(name)
	if not unit then return end
	local isMe = UnitIsUnit(unit, "player")
	local _, _, _, equipLoc, _, classID, subClassID = C_Item.GetItemInfoInstant(link)
	if not equipLoc or not SLOTS[equipLoc] then return end
	local classFile = plain(select(2, UnitClass(unit)))
	if not classFile then return end

	local function later(delay)
		if tries < 6 then C_Timer.After(delay, function() evaluate(name, link, tries + 1) end) end
	end

	local title = "UPGRADE FOR YOU!"
	if not isMe then
		local cc = (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {})[classFile]
		local shortName = Ambiguate(name, "short")
		if cc then shortName = ("|cff%02x%02x%02x%s|r"):format(cc.r * 255, cc.g * 255, cc.b * 255, shortName) end
		title = "UPGRADE for " .. shortName .. "!"
	end

	if isMe then
		local card = scored(link)
		if card == "loading" and tries < 5 then later(1) return end
		if card == false then return end
		-- still not scored after a few tries: fall through to item level
		if type(card) == "table" then
			card.title, card.link = title, link
			show(card)
			return
		end
	end

	-- item level
	if not canWear(classFile, equipLoc, classID, subClassID) then return end
	local newLevel = C_Item.GetDetailedItemLevelInfo(link)
	if not newLevel then later(0.5) return end
	local oldLevel
	if isMe then
		oldLevel = replacedLevel(equipLoc, function(slot) return GetInventoryItemLink("player", slot) end)
	elseif gear[name] then
		oldLevel = replacedLevel(equipLoc, function(slot) return gear[name].links[slot] end)
	end
	if not oldLevel then
		if not isMe and not gear[name] then requestInspect(unit, name) end
		later(2)
		return
	end
	if newLevel > oldLevel then
		show({ title = title, link = link, gain = ("Item level %d  %s(+%d)|r"):format(newLevel, GREEN, newLevel - oldLevel) })
	end
end

---------------------------------------------------------------------------
-- Loot
---------------------------------------------------------------------------
local recent = {} -- name..item -> time (one toast per drop, from either source)

local function onLoot(name, link)
	if not on() or type(name) ~= "string" or type(link) ~= "string" then return end
	name = Ambiguate(name, "none")
	local key = name .. "|" .. (link:match("item:[%-%d:]+") or link)
	if recent[key] and GetTime() - recent[key] < 30 then return end
	recent[key] = GetTime()
	Item:CreateFromItemLink(link):ContinueOnItemLoad(function() evaluate(name, link) end)
end

-- chat loot lines, in this client's words
local function toPattern(fmt)
	if type(fmt) ~= "string" then return nil end
	local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
	p = p:gsub("%%s", "(.+)"):gsub("%%d", "%%d+")
	return "^" .. p .. "$"
end
local function patterns(...)
	local list = {}
	for i = 1, select("#", ...) do
		local p = toPattern((select(i, ...)))
		if p then list[#list + 1] = p end
	end
	return list
end
local MINE = patterns(LOOT_ITEM_SELF, LOOT_ITEM_PUSHED_SELF, LOOT_ITEM_BONUS_ROLL_SELF)
local OTHERS = patterns(LOOT_ITEM, LOOT_ITEM_PUSHED, LOOT_ITEM_BONUS_ROLL)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, ...)
	if event == "PLAYER_LOGIN" then
		pcall(ev.RegisterEvent, ev, "ENCOUNTER_LOOT_RECEIVED")
		pcall(ev.RegisterEvent, ev, "CHAT_MSG_LOOT")
		pcall(ev.RegisterEvent, ev, "INSPECT_READY")
		return
	end
	if event == "INSPECT_READY" then storeInspect() return end
	if not on() then return end
	if event == "ENCOUNTER_LOOT_RECEIVED" then
		local _, _, link, _, who = ...
		onLoot(plain(who), plain(link))
		return
	end
	local msg = plain((...))
	if type(msg) ~= "string" then return end
	if MerchantFrame and MerchantFrame:IsShown() then return end -- bought, not looted
	local link = msg:match("(|c[^|]*|Hitem:.-|h%[.-%]|h|r)")
	if not link then return end
	for _, pattern in ipairs(MINE) do
		if msg:match(pattern) then onLoot(unitName("player"), link) return end
	end
	for _, pattern in ipairs(OTHERS) do
		local who = msg:match(pattern)
		if who then onLoot(who, link) return end
	end
end)

ns.OnFeatureChanged(function(key)
	if key == "upgradeToast" and not on() then
		while active[1] do release(active[1]) end
	end
end)

-- /varuz gear toast: a sample, using your chest piece
function GA.ToastTest()
	local link = GetInventoryItemLink("player", 5) or GetInventoryItemLink("player", 16)
	if not link then print(P .. "nothing equipped to show a sample with") return end
	show({ title = "UPGRADE FOR YOU!", link = link,
		gain = GREEN .. "+2.4%|r ST   " .. GREEN .. "+1.9%|r AoE" .. GREY .. "  fully upgraded|r",
		sub = GREY .. "As it drops:|r " .. GREEN .. "+1.1%|r ST   " .. GREEN .. "+0.8%|r AoE   " .. GREY .. "(sample numbers)|r" })
end
