-- Upgrade crests for the bag window's bottom line, next to your gold:
--   ns.CrestText() -> "Hero 120 [icon]  Myth 45 [icon]" or ""
-- Only the crests you can still spend: a tier shows while something you wear
-- is on that upgrade track and not fully upgraded yet (Hero 3/6: Hero crests).
-- The crests are found by name ("Hero Mistcrest", "Myth Dawncrest"...), so a
-- new season's crests are picked up without a list of IDs; the newest of each
-- tier wins.
local _, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("BagCrests") -- timed under /varuz perf deep
local isSecret, safe = ns.isSecret, ns.safe

local TIERS = { "Adventurer", "Veteran", "Champion", "Hero", "Myth" }
local TIER = {}
for i, t in ipairs(TIERS) do TIER[t] = i end

-- currency IDs by tier, found once
local crestID, lastFind = nil, 0
local function findCrests()
	crestID = {}
	lastFind = GetTime()
	if not (C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo) then return end
	for id = 3000, 4600 do
		local info = safe(C_CurrencyInfo.GetCurrencyInfo, id)
		local name = type(info) == "table" and info.name
		if type(name) == "string" and not isSecret(name) then
			local tier = name:match("^(%a+) %a*[Cc]rest$")
			if tier and TIER[tier] then crestID[tier] = id end -- higher IDs are newer
		end
	end
end

---------------------------------------------------------------------------
-- What an upgrade rank costs this character (Midnight Season 2)
--   * free up to the highest item level this character has reached in that slot
--   * half price on a track one of your other characters has finished (the
--     "of the Mist" achievements), 20 crests otherwise
-- The upgrade vendor's own prices win: they're noted when you put an item in.
---------------------------------------------------------------------------
local FULL_PRICE, ALT_PRICE = 20, 10
-- (a new season: replace these)
local DONE = { Adventurer = 62410, Veteran = 62411, Champion = 62412, Hero = 62414, Myth = 62416 }
-- item levels above rank 1 on a 6-rank track (Hero: 305/308/311/315/318/321)
local UP_OFF = { 0, 3, 6, 10, 13, 16 }
local function plain(v) if v ~= nil and not isSecret(v) then return v end end

local function rulePrice(tier)
	local id = DONE[tier]
	if not (id and GetAchievementInfo) then return FULL_PRICE end
	local ok, _, _, _, done, _, _, _, _, _, _, _, _, mine = pcall(GetAchievementInfo, id)
	if ok and plain(done) and not plain(mine) then return ALT_PRICE end
	return FULL_PRICE
end
local function seenPrices(create)
	local db = _G.VaruzForeverDB
	local who = plain(safe(UnitGUID, "player"))
	if type(db) ~= "table" or type(who) ~= "string" then return nil end
	if create then
		db.crestPrice = db.crestPrice or {}
		db.crestPrice[who] = db.crestPrice[who] or {}
	end
	return db.crestPrice and db.crestPrice[who]
end
-- Crests one paid rank of a track costs you, and whether that's a discount.
function ns.CrestPrice(tier)
	local price = rulePrice(tier)
	local seen = seenPrices()
	local s = seen and seen[ns.CrestID(tier) or 0]
	-- (a price from before you earned the discount no longer counts)
	if s and s.rule == price then price = s.price end
	return price, price < FULL_PRICE
end
-- The crests `steps` more ranks cost an item now at `ilvl`, rank `cur` of `max`,
-- and how many of those ranks are free.
function ns.CrestCost(link, tier, ilvl, cur, max, steps)
	local price = ns.CrestPrice(tier)
	local get = C_ItemUpgrade and C_ItemUpgrade.GetHighWatermarkForItem
	local top = get and plain(safe(get, link))
	local cost, free = 0, 0
	for k = 1, steps do
		local a, b = UP_OFF[cur], UP_OFF[cur + k]
		local at = ilvl + ((max == #UP_OFF and a and b) and b - a or k * 3)
		if type(top) == "number" and at <= top then free = free + 1 else cost = cost + price end
	end
	return cost, free
end

-- the vendor's own price for the item you put in
local function notePrices()
	local info = C_ItemUpgrade and C_ItemUpgrade.GetItemUpgradeItemInfo and safe(C_ItemUpgrade.GetItemUpgradeItemInfo)
	if type(info) ~= "table" then return end
	local changed = false
	for _, lvl in ipairs(plain(info.upgradeLevelInfos) or {}) do
		for _, c in ipairs(plain(lvl.currencyCostsToUpgrade) or {}) do
			local cost, id, d = plain(c.cost), plain(c.currencyID), plain(c.discountInfo)
			if type(cost) == "number" and cost > 0 and not (type(d) == "table" and plain(d.isPartialTwoHandDiscount)) then
				for tier in pairs(TIER) do
					if id and ns.CrestID(tier) == id then
						local was, rule = ns.CrestPrice(tier), rulePrice(tier)
						if was ~= cost then changed = true end
						local seen = seenPrices(true)
						if seen then seen[id] = { price = cost, rule = rule } end
					end
				end
			end
		end
	end
	if changed and ns.GearAdvisor and ns.GearAdvisor.Invalidate then ns.GearAdvisor.Invalidate() end
end
local vendor = CreateFrame("Frame")
pcall(vendor.RegisterEvent, vendor, "ITEM_UPGRADE_MASTER_SET_ITEM")
vendor:SetScript("OnEvent", function() C_Timer.After(0.1, notePrices) end)

-- "Upgrade Level: Hero 2/6"
local TRACK = (ITEM_UPGRADE_TOOLTIP_FORMAT_STRING or "Upgrade Level: %s %d/%d")
	:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.-)"):gsub("%%d", "(%%d+)")

-- tiers you can still upgrade gear on, from what you wear
-- (tier -> crests that finishing what you wear would cost)
local usable, dirty = {}, true
local function readGear()
	wipe(usable)
	dirty = false
	local tip = C_TooltipInfo and C_TooltipInfo.GetInventoryItem
	if not tip then return end
	for slot = 1, 19 do
		if GetInventoryItemLink("player", slot) then
			local data = safe(tip, "player", slot)
			for _, line in ipairs(type(data) == "table" and data.lines or {}) do
				local text = line.leftText
				if type(text) == "string" and not isSecret(text) then
					local t, cur, max = text:match(TRACK)
					if t and TIER[t] then
						local left = tonumber(max) - tonumber(cur)
						if left > 0 then
							local link = GetInventoryItemLink("player", slot)
							local ilvl = plain(safe(C_Item.GetDetailedItemLevelInfo, link)) or 0
							usable[t] = (usable[t] or 0) + ns.CrestCost(link, t, ilvl, tonumber(cur), tonumber(max), left)
						end
						break
					end
				end
			end
		end
	end
end

local w = CreateFrame("Frame")
w:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
w:RegisterEvent("PLAYER_ENTERING_WORLD")
w:SetScript("OnEvent", function() dirty = true end)

-- How many crests of a tier ("Hero") you hold (GearAdvisor plans upgrades with it).
function ns.CrestCount(tier)
	if not crestID or (not next(crestID) and GetTime() - lastFind > 60) then findCrests() end
	local id = crestID[tier]
	if not id then return 0 end
	local info = safe(C_CurrencyInfo.GetCurrencyInfo, id)
	local n = type(info) == "table" and info.quantity
	if type(n) ~= "number" or isSecret(n) then return 0 end
	return n
end

-- The currency ID of a tier's crests, and how many what you wear could still take
-- (at your price for a rank; CrestConvert.lua warns with it).
function ns.CrestID(tier)
	ns.CrestCount(tier)
	return crestID and crestID[tier]
end
function ns.CrestNeed(tier)
	if dirty then readGear() end
	return usable[tier] or 0
end

function ns.CrestText()
	-- (none found yet: currency data may still be loading; look again a minute later)
	if not crestID or (not next(crestID) and GetTime() - lastFind > 60) then findCrests() end
	if dirty then readGear() end
	local parts = {}
	for _, tier in ipairs(TIERS) do
		local id = crestID[tier]
		if id and usable[tier] then
			local info = safe(C_CurrencyInfo.GetCurrencyInfo, id)
			local n = type(info) == "table" and info.quantity
			if type(n) == "number" and not isSecret(n) then
				local icon = info.iconFileID and ("|T" .. info.iconFileID .. ":12:12:2:0|t") or ""
				local q = info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
				local name = q and q.hex and (q.hex .. tier .. "|r") or tier
				parts[#parts + 1] = name .. " " .. n .. icon
			end
		end
	end
	return table.concat(parts, "  ")
end

-- the bag window's bottom line: crests, then gold
function ns.BagFootText(money)
	local c = ns.CrestText()
	return c ~= "" and (c .. "     " .. money) or money
end
