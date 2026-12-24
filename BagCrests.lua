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

-- "Upgrade Level: Hero 2/6"
local TRACK = (ITEM_UPGRADE_TOOLTIP_FORMAT_STRING or "Upgrade Level: %s %d/%d")
	:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.-)"):gsub("%%d", "(%%d+)")

-- tiers you can still upgrade gear on, from what you wear
-- (tier -> upgrade steps left on what you wear)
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
						if left > 0 then usable[t] = (usable[t] or 0) + left end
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
-- (at the full price of a step; CrestConvert.lua warns with it).
function ns.CrestID(tier)
	ns.CrestCount(tier)
	return crestID and crestID[tier]
end
local PER_STEP = 20
function ns.CrestNeed(tier)
	if dirty then readGear() end
	return (usable[tier] or 0) * PER_STEP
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
