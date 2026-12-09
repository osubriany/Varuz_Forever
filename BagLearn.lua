-- Bag marks for collections and duplicate gear, used by BagWindow.lua.
--   ns.BagLearnMark(itemID, link, c) -> "learn" | "delete" | nil
--     learn:  click it to add it to a collection (cosmetic appearance,
--             profession knowledge you can study,
--             ensemble, mount, pet, recipe you can use)
--     delete: you already have it and no vendor buys it
--   ns.BagLowerCopy(itemID, link, c) -> true when you already own enough gear
--     for that slot on a better upgrade track (two Myth rings vs a Hero one): Sell.
-- c is BagWindow's tooltip scan for the slot (newLook, known, red, sells, inSet).
local _, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("BagLearn") -- timed under /varuz perf deep
local isSecret, safe = ns.isSecret, ns.safe
local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local getSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell

local function num(v) return type(v) == "number" and not isSecret(v) and v or nil end

-- have: true (collected), false (not yet), nil (can't tell)
local function verdict(have, c)
	if have == false then return "learn" end
	if have and not c.sells then return "delete" end
	return nil
end

local function mountHave(id)
	if not (C_MountJournal and C_MountJournal.GetMountFromItem) then return nil end
	local mountID = num(safe(C_MountJournal.GetMountFromItem, id))
	if not mountID then return nil end
	local collected = select(11, safe(C_MountJournal.GetMountInfoByID, mountID))
	if isSecret(collected) or collected == nil then return nil end
	return collected and true or false
end

local function petHave(id)
	if not (C_PetJournal and C_PetJournal.GetPetInfoByItemID and C_PetJournal.GetNumCollectedInfo) then return nil end
	local species = num(select(13, safe(C_PetJournal.GetPetInfoByItemID, id)))
	if not species then return nil end
	local owned = num(safe(C_PetJournal.GetNumCollectedInfo, species))
	if not owned then return nil end
	return owned > 0
end

-- Ensembles: one item that teaches a whole set of appearances.
local function ensembleHave(id)
	if not (C_Item and C_Item.GetItemLearnTransmogSet and C_TransmogSets and C_TransmogSets.GetSetPrimaryAppearances) then return nil end
	local setID = num(safe(C_Item.GetItemLearnTransmogSet, id))
	if not setID then return nil end
	local list = safe(C_TransmogSets.GetSetPrimaryAppearances, setID)
	if type(list) ~= "table" or #list == 0 then return nil end
	for _, a in ipairs(list) do
		if a.collected == false then return false end
	end
	return true
end

-- Appearances, from the collection itself (the tooltip line isn't always
-- there, or worded the same, on cosmetic gear). Any source of the same look
-- counts as having it.
local function appearanceHave(id, link)
	local T = C_TransmogCollection
	if not (T and T.GetItemInfo) then return nil end
	local _, sourceID = safe(T.GetItemInfo, (type(link) == "string" and not isSecret(link)) and link or id)
	sourceID = num(sourceID)
	if not sourceID then return nil end
	if T.PlayerHasTransmogItemModifiedAppearance then
		local have = safe(T.PlayerHasTransmogItemModifiedAppearance, sourceID)
		if have == true and not isSecret(have) then return true end
	end
	if T.GetAppearanceInfoBySource then
		local a = safe(T.GetAppearanceInfoBySource, sourceID)
		if type(a) == "table" and not isSecret(a.appearanceIsCollected) and a.appearanceIsCollected ~= nil then
			return a.appearanceIsCollected and true or false
		end
	end
	if T.PlayerHasTransmogItemModifiedAppearance then
		local have = safe(T.PlayerHasTransmogItemModifiedAppearance, sourceID)
		if not isSecret(have) and have ~= nil then return have and true or false end
	end
	return nil
end

function ns.BagLearnMark(id, link, c)
	id = num(id)
	if not id or type(c) ~= "table" then return nil end
	local have = mountHave(id)
	if have ~= nil then return verdict(have, c) end
	have = petHave(id)
	if have ~= nil then return verdict(have, c) end
	have = ensembleHave(id)
	if have ~= nil then return verdict(have, c) end
	local classID, subclassID = select(6, safe(getInstant, id))
	classID, subclassID = num(classID), num(subclassID)
	-- Cosmetic gear (any class can collect it): asked of the collection.
	if (classID == 4 and subclassID == 5) or c.cosmetic then
		have = appearanceHave(id, link)
		if have == nil and c.newLook then have = false end
		if have ~= nil then return verdict(have, c) end
	end
	-- "Use: Add this appearance to your Warband collection".
	if c.newLook then
		local spell = safe(getSpell, id)
		if (spell ~= nil and not isSecret(spell)) or (classID == 4 and subclassID == 5) then return "learn" end
	end
	-- Profession knowledge ("Use: Study to increase your ... Knowledge by 2"):
	-- red means not your profession or too low, so no mark.
	if c.knowledge and not c.red then return "learn" end
	-- Recipes: red means another profession or too low a skill, so no mark.
	if classID == 9 then
		if c.known then return verdict(true, c) end
		if not c.red then return "learn" end
	end
	return nil
end

-- Sell: gear whose upgrade track (Explorer < Adventurer < Veteran < Champion
-- < Hero < Myth) is below what you already own for that slot. Rings and
-- trinkets need two better ones (you wear two), one-handers too (dual wield
-- or main hand + off hand); everything else needs one.
local RANK = { Explorer = 1, Adventurer = 2, Veteran = 3, Champion = 4, Hero = 5, Myth = 6 }
local GROUP = {
	INVTYPE_FINGER = "finger", INVTYPE_TRINKET = "trinket",
	INVTYPE_ROBE = "chest", INVTYPE_CHEST = "chest",
	INVTYPE_WEAPON = "one", INVTYPE_WEAPONMAINHAND = "main", INVTYPE_2HWEAPON = "two",
	INVTYPE_RANGED = "two", INVTYPE_RANGEDRIGHT = "two",
	INVTYPE_WEAPONOFFHAND = "off", INVTYPE_SHIELD = "off", INVTYPE_HOLDABLE = "off",
}
local NEED = { finger = 2, trinket = 2, one = 2 }
local TRACK = (ITEM_UPGRADE_TOOLTIP_FORMAT_STRING or "Upgrade Level: %s %d/%d")
	:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.-)"):gsub("%%d", "%%d+")

local function groupOf(id)
	local loc = select(4, safe(getInstant, id))
	if type(loc) ~= "string" or isSecret(loc) or loc == "" then return nil end
	return GROUP[loc] or loc
end

local function trackIn(data)
	for _, line in ipairs(type(data) == "table" and data.lines or {}) do
		local text = line.leftText
		if type(text) == "string" and not isSecret(text) then
			local t = text:match(TRACK)
			if t then return RANK[t] end
		end
	end
	return nil
end

-- Track of each link, read from its tooltip once (links don't change).
local trackByLink = {}
local function rankOf(link, read)
	if type(link) ~= "string" or isSecret(link) then return nil end
	local r = trackByLink[link]
	if r == nil then
		r = trackIn(read()) or false
		trackByLink[link] = r
	end
	return r or nil
end

-- What you own per slot group: a list of track ranks. Rebuilt at most once
-- per bag or gear change, not once per slot.
local owned, dirty = {}, true
local watch = CreateFrame("Frame")
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_ENTERING_WORLD" }) do
	pcall(watch.RegisterEvent, watch, e)
end
watch:SetScript("OnEvent", function() dirty = true end)

local function note(id, rank)
	id = num(id)
	if not id or not rank then return end
	local g = groupOf(id)
	if not g then return end
	owned[g] = owned[g] or {}
	table.insert(owned[g], rank)
end

local function rebuild()
	wipe(owned)
	local tip = C_TooltipInfo
	for slot = 1, 19 do
		local link = GetInventoryItemLink("player", slot)
		note(GetInventoryItemID("player", slot), rankOf(link, function()
			return tip and tip.GetInventoryItem and safe(tip.GetInventoryItem, "player", slot)
		end))
	end
	local last = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1 -- the reagent bag too
	for bag = 0, last do
		local n = num(C_Container.GetContainerNumSlots(bag)) or 0
		for slot = 1, n do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if type(info) == "table" and groupOf(info.itemID) then
				note(info.itemID, rankOf(info.hyperlink, function()
					return tip and tip.GetBagItem and safe(tip.GetBagItem, bag, slot)
				end))
			end
		end
	end
	dirty = false
end

function ns.BagLowerCopy(id, link, c)
	id = num(id)
	if not id or type(c) ~= "table" or c.inSet or c.upgrade or not c.track then return false end
	-- GearAdvisor (your spec has a profile): keeps the best spares, same-track
	-- alternates, tier, embellished and effects it can't score.
	if ns.GearAdvisor then
		local keep = ns.GearAdvisor.Verdict(link)
		if keep then return false end
	end
	local rank = RANK[c.track]
	local g = groupOf(id)
	if not rank or not g then return false end
	if dirty then rebuild() end
	local better = 0
	for _, r in ipairs(owned[g] or {}) do
		if r > rank then better = better + 1 end
	end
	return better >= (NEED[g] or 1)
end
