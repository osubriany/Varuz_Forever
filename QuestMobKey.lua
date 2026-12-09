-- Varuz_Forever: "Target nearest quest mob or rare" key.
-- Addons can't pick a target themselves, so the key clicks a hidden secure
-- macro button. Out of a fight, twice a second, its macro is rebuilt from the
-- enemy nameplates near you: mobs you still need for a quest objective (from
-- their tooltip, as the nameplates' orange colour does) and rares you've
-- just seen (Rares.lua). Closest names go last, so they win: each /targetexact
-- that finds one replaces the last. A dead or tapped mob is cleared again.
-- In a fight the macro keeps the last list (the game won't let it change).

local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("QuestMobKey") -- timed under /varuz perf deep

local KEY = "CLICK VaruzForeverQuestMobTarget:LeftButton"
_G["BINDING_NAME_" .. KEY] = "Target nearest quest mob or rare"

local function on() return ns.F("questMobKey") end
local function plain(v) if v == nil or ns.isSecret(v) then return nil end return v end
local safe = ns.safe

local button = CreateFrame("Button", "VaruzForeverQuestMobTarget", UIParent, "SecureActionButtonTemplate")
button:SetSize(1, 1)
button:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
button:SetAlpha(0)
button:SetAttribute("type", "macro")
button:SetAttribute("macrotext", "")
button:RegisterForClicks("AnyUp", "AnyDown")

-- Needs a quest objective from this mob: the tooltip's quest lines.
local cache = {} -- guid -> bool (cleared when the quest log changes)
local function needed(unit)
	local guid = plain(safe(UnitGUID, unit))
	if type(guid) ~= "string" then return false end
	local v = cache[guid]
	if v ~= nil then return v end
	v = false
	local data = C_TooltipInfo and C_TooltipInfo.GetUnit and safe(C_TooltipInfo.GetUnit, unit)
	local QO = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.QuestObjective
	if QO and type(data) == "table" and type(data.lines) == "table" then
		for _, line in ipairs(data.lines) do
			if ns.isSecret(line.type) then break end
			if line.type == QO and line.completed ~= true then v = true break end
		end
	end
	cache[guid] = v
	return v
end

-- Rough distance order, in bands: within 10 yards, within 28, farther. (In
-- 12.x nameplates can't be measured on screen any more, and this only runs
-- out of combat, where the interact-distance check is allowed.) The plate's
-- index breaks ties so the order holds still.
local function nearness(unit)
	local idx = tonumber(unit:match("(%d+)")) or 0
	local function within(n)
		if not CheckInteractDistance then return false end
		local ok, v = pcall(CheckInteractDistance, unit, n)
		return ok and plain(v) == true
	end
	if UnitIsUnit and plain(UnitIsUnit(unit, "softenemy")) then return idx * 0.001 end
	if within(3) then return 100 + idx * 0.001 end
	if within(4) then return 200 + idx * 0.001 end
	return 300 + idx * 0.001
end

local lastText, count = "", 0
-- (kept between runs: this runs twice a second and on every new nameplate)
local found, order, lines = {}, {}, {}
local function rebuild()
	if InCombatLockdown() then return end
	local text, n = "", 0
	if on() then
		wipe(found) wipe(order) wipe(lines)
		for _, unit in ipairs(ns.Plates.units()) do
			if plain(UnitCanAttack("player", unit)) and plain(UnitIsDead(unit)) ~= true
				and plain(UnitIsTapDenied(unit)) ~= true and plain(UnitIsPlayer(unit)) == false then
				local c = plain(UnitClassification(unit))
				local rare = c == "rare" or c == "rareelite"
				if rare or needed(unit) then
					local name = plain(UnitName(unit))
					if type(name) == "string" and name ~= "" then
						local d = nearness(unit) - (rare and 10000 or 0) -- rares first
						if not found[name] or d < found[name] then found[name] = d end
					end
				end
			end
		end
		for name in pairs(found) do order[#order + 1] = name end
		-- farthest first, nearest last (the last /targetexact that hits wins)
		table.sort(order, function(a, b) return found[a] > found[b] end)
		lines[1] = "/cleartarget [exists,noharm][exists,dead]"
		local first = math.max(1, #order - 5) -- (the macro has a length limit: the 6 nearest names)
		for i = first, #order do lines[#lines + 1] = "/targetexact " .. order[i] end
		lines[#lines + 1] = "/cleartarget [dead]"
		n = #order
		if n > 0 then text = table.concat(lines, "\n") end
	end
	count = n
	if text ~= lastText then
		lastText = text
		button:SetAttribute("macrotext", text)
	end
end
ns.QuestMobsRefresh = rebuild -- (Rares.lua calls this when a new rare shows up)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "QUEST_LOG_UPDATE", "NAME_PLATE_UNIT_ADDED", "PLAYER_REGEN_ENABLED" }) do
	pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
	if event == "QUEST_LOG_UPDATE" then wipe(cache) end
	if event == "PLAYER_LOGIN" then
		C_Timer.NewTicker(0.5, ns.PerfWrap and ns.PerfWrap("Quest mob key scan", rebuild) or rebuild)
		-- First time: put it on Shift-T if nothing else uses that key.
		VaruzForeverDB = VaruzForeverDB or {}
		if not VaruzForeverDB.questMobKeySet and not GetBindingKey(KEY) and not InCombatLockdown() then
			VaruzForeverDB.questMobKeySet = true
			local action = GetBindingAction("SHIFT-T")
			if action == nil or action == "" then
				SetBinding("SHIFT-T", KEY)
				SaveBindings(GetCurrentBindingSet())
				print("|cff40c8f0Varuz Forever|r: Shift-T targets the nearest quest mob or rare (change it in Keybindings > Varuz Forever).")
			end
		end
	end
	-- A pull shows many nameplates in one frame: one rebuild for all of them.
	if event == "NAME_PLATE_UNIT_ADDED" then
		if ev.queued then return end
		ev.queued = true
		C_Timer.After(0, function() ev.queued = false rebuild() end)
		return
	end
	rebuild()
end)

ns.QuestMobKey = { count = function() return count end }
