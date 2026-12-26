-- Varuz Forever: takes and hands in the quests of your guide for you - the level
-- planner's list while it's showing (/lp), and VAchieve's route. With "Every quest"
-- on, any quest at all, and an NPC's one quest line of talk is picked too.
--   * Hold Shift while talking to do it by hand.
--   * A choice of rewards: the biggest upgrade is taken. No upgrade among them,
--     or one that can't be judged yet: you pick.
--   * An NPC that offers to skip quests is left to you, both pick-up and hand-in.
--   * So are the NPCs in BY_HAND, whose dialogs are a choice you make.
-- (Was VAchieve\AutoQuest.lua.)
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("QuestAuto") -- timed under /varuz perf deep
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if v == nil or isSecret(v) then return nil end return v end
local function num(v) v = plain(v) return type(v) == "number" and v or nil end
local P = "|cff66ccffVaruz_Forever|r: "

local QA = {}
ns.QuestAuto = QA

---------------------------------------------------------------------------
-- Which quests
---------------------------------------------------------------------------
-- VAchieve: each step's quest, what it picks up or hands in, the storyline it
-- follows, and what it waits on
local function fromVAchieve(set)
	local VA = ns.VA
	if not VA or (VA.Off and VA.Off()) or not (VA.db and VA.db.opts and VA.db.opts.autoQuest) then return end
	local function add(v)
		if type(v) == "table" then for _, q in ipairs(v) do add(q) end
		elseif num(v) then set[v] = true end
	end
	for _, node in ipairs(VA.route or {}) do
		local t = node.task
		if t then
			add(t.q) add(t.quest) add(t.wq)
			add(t.turnin) add(t.pickup) add(t.chain) add(t.after)
		end
	end
end
local function planning()
	local LV = ns.LV
	return LV and LV.Route and ns.F("levelAuto") and LV.Route.Active() and LV or nil
end
local function fromPlanner(set)
	local LV = planning()
	for _, s in ipairs(LV and LV.Route.plan and LV.Route.plan.route or {}) do set[s.task.q] = true end
end
function QA.Wanted()
	local set = {}
	safe(fromVAchieve, set)
	safe(fromPlanner, set)
	return set
end

---------------------------------------------------------------------------
-- Offers to skip quests
---------------------------------------------------------------------------
local function isSkip(text)
	text = plain(text)
	if type(text) ~= "string" then return false end
	text = " " .. text:lower() .. " "
	return text:find("%f[%a]skip%f[%A]") or text:find("%f[%a]skipping%f[%A]") or text:find("already heard", 1, true)
		or text:find("heard this", 1, true) or text:find("shortcut", 1, true) and true or false
end
QA.IsSkip = isSkip
local skipNpc, skipAt, told
local function npc() return plain(safe(UnitGUID, "npc")) or plain(safe(UnitGUID, "questnpc")) end
-- a quest window opened from that NPC's dialog counts too
local function skipping()
	if not skipAt then return false end
	local who = npc()
	if who and skipNpc then return who == skipNpc end
	return GetTime() - skipAt < 60
end
local function readSkip()
	local found = false
	for _, o in ipairs(safe(C_GossipInfo.GetOptions) or {}) do if isSkip(o.name) then found = true end end
	for _, q in ipairs(safe(C_GossipInfo.GetAvailableQuests) or {}) do if isSkip(q.title) then found = true end end
	local who = npc()
	if found then
		if told ~= (who or true) then
			told = who or true
			print(P .. "you can skip quests here, so nothing is taken or handed in for you.")
		end
		skipNpc, skipAt = who, GetTime()
	elseif skipping() then skipNpc, skipAt = nil, nil end
	return found
end

---------------------------------------------------------------------------
-- NPCs left to you: nothing taken, handed in or said for you
---------------------------------------------------------------------------
local BY_HAND = {
	["Orin Straylight"] = true, -- Nebulous Voidcores: which option is yours to pick
}
local function byHand()
	for _, unit in ipairs({ "npc", "questnpc" }) do
		local name = plain((safe(UnitName, unit)))
		if name and BY_HAND[name] then return true end
	end
	return false
end

---------------------------------------------------------------------------
-- Rewards: which choice is the biggest upgrade
---------------------------------------------------------------------------
local SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 },
	INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
	INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_RANGED = { 16 }, INVTYPE_RANGEDRIGHT = { 16 },
	INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_WEAPONOFFHAND = { 17 },
}
local BIG = { INVTYPE_2HWEAPON = true, INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true }
local HAND = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }
local OFF = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true, INVTYPE_WEAPONOFFHAND = true }

local function ilvlOf(link) return num(safe(C_Item.GetDetailedItemLevelInfo, link)) end
local function locOf(link) return (select(4, C_Item.GetItemInfoInstant(link))) end
local function twoHanded(loc, link)
	if not BIG[loc] then return false end
	-- wands sit in one hand
	return not (select(6, C_Item.GetItemInfoInstant(link)) == 2 and select(7, C_Item.GetItemInfoInstant(link)) == 19)
end

-- without a gear profile: item level over what's in the slot, for gear made for your spec.
-- Returns item levels gained, false for "no", nil while it loads.
local function byLevel(link)
	local slots = SLOTS[locOf(link) or ""]
	if not slots then return false end
	if C_Item.IsItemDataCachedByID and not safe(C_Item.IsItemDataCachedByID, link) then
		safe(C_Item.RequestLoadItemDataByID, link)
		return nil
	end
	local lvl = ilvlOf(link)
	if not lvl then return nil end
	local spec = GetSpecialization and safe(GetSpecialization)
	local mine = spec and num((safe(GetSpecializationInfo, spec)))
	local specs = C_Item.GetItemSpecInfo and safe(C_Item.GetItemSpecInfo, link)
	if mine and type(specs) == "table" and #specs > 0 then
		local fits = false
		for _, s in ipairs(specs) do if s == mine then fits = true end end
		if not fits then return false end
	end
	local loc = locOf(link)
	local main = GetInventoryItemLink("player", 16)
	local mainBig = main and twoHanded(locOf(main), main)
	-- one hand against two, or the other way round, can't be told by item level
	if (HAND[loc] or OFF[loc]) and mainBig then return false end
	if twoHanded(loc, link) and main and not mainBig then return false end
	local low
	for _, s in ipairs(slots) do
		local worn = GetInventoryItemLink("player", s)
		local w = worn and ilvlOf(worn)
		if worn and not w then return nil end
		low = math.min(low or 1e9, w or 0)
	end
	return lvl > low and lvl - low or false
end

-- with one: the gear advisor's gain
local function byAdvisor(link)
	local GA = ns.GearAdvisor
	if not GA.Result(GA.ViewMode()) then return nil end -- still working out your gear
	local gains, it = GA.UpgradeGains(link)
	if it == "loading" then return nil end
	if not gains then return false end
	local g = gains[GA.ViewMode()]
	if not g then g = select(2, next(gains)) end
	return math.max(g.pct or 0, g.maxPct or 0, 0.001)
end

-- index of the best upgrade and its link; false when there's none; nil while loading
function QA.BestReward()
	local GA = ns.GearAdvisor
	local advisor = GA and GA.UpgradeGains and GA.Profile and safe(GA.Profile) and true or false
	local best, at, atLink
	for i = 1, GetNumQuestChoices() or 0 do
		local link = plain(GetQuestItemLink("choice", i))
		if not link then return nil end
		local name, _, _, _, usable = GetQuestItemInfo("choice", i)
		if not name or name == "" then return nil end
		if usable and SLOTS[locOf(link) or ""] then
			local gain
			if advisor then gain = byAdvisor(link) else gain = byLevel(link) end
			if gain == nil then return nil end
			if gain and (not best or gain > best) then best, at, atLink = gain, i, link end
		end
	end
	return at or false, atLink
end

---------------------------------------------------------------------------
-- Talking
---------------------------------------------------------------------------
local tries = {} -- a quest that won't go through (full log) isn't asked for over and over
local function again(q, what)
	local k = what .. q
	local t = tries[k]
	if not t or GetTime() - t.at > 20 then t = { n = 0, at = GetTime() } tries[k] = t end
	t.n = t.n + 1
	return t.n <= 2
end
-- tell the planner what's on offer here: it may not have known, and it decides
local function offer(q, title)
	local LV = planning()
	if LV and q and LV.Quests.Offer(q, plain(title)) then LV.Route.Soon(0.1) end
end
local open -- the dialog that is up, looked at again when the plan changes

function QA.Talking() return open ~= nil end

local function finish(q, tryNo)
	local n = GetNumQuestChoices() or 0
	if n <= 1 then
		if again(q, "in") then GetQuestReward(1) end
		return
	end
	local i, link = QA.BestReward()
	if i == nil and (tryNo or 0) < 15 then
		C_Timer.After(0.4, function()
			if (open == "QUEST_COMPLETE" or QuestFrame and QuestFrame:IsShown()) and num(GetQuestID()) == q and not IsShiftKeyDown() then finish(q, (tryNo or 0) + 1) end
		end)
	elseif i then
		if again(q, "in") then
			print(P .. "took the upgrade: " .. link)
			GetQuestReward(i)
		end
	else print(P .. (i == nil and "couldn't compare these rewards" or "no upgrade among these rewards") .. ": pick one yourself.") end
end

local function look(event)
	if IsShiftKeyDown() or byHand() then return end
	if event == "GOSSIP_SHOW" then
		if readSkip() then return end
	elseif skipping() then return end
	local all = ns.F("questAll")
	local want = all and setmetatable({}, { __index = function() return true end }) or QA.Wanted()

	if event == "GOSSIP_SHOW" then
		-- hand in first, then pick up (one at a time: the next dialog brings us back)
		for _, info in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
			local q = num(info.questID)
			if q and want[q] and info.isComplete and again(q, "ask") then C_GossipInfo.SelectActiveQuest(q) return end
		end
		for _, info in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
			local q = num(info.questID)
			-- (repeatable hand-ins only when a guide asks for them)
			if q and want[q] and not (all and info.repeatable and not QA.Wanted()[q]) and again(q, "pick") then C_GossipInfo.SelectAvailableQuest(q) return end
		end
		if all then
			-- the line of talk the game marks as a quest's, if there's just one
			local line
			for _, o in ipairs(C_GossipInfo.GetOptions() or {}) do
				local flags = num(o.flags) or 0
				if flags % 2 == 1 then
					if line then line = nil break end
					line = num(o.gossipOptionID)
				end
			end
			if line and again(line, "say") then C_GossipInfo.SelectOption(line) return end
		end
		for _, info in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
			if not info.repeatable then offer(num(info.questID), info.title) end
		end
	elseif event == "QUEST_GREETING" then
		for i = 1, GetNumActiveQuests() do
			local q = num(GetActiveQuestID and GetActiveQuestID(i))
			local _, complete = GetActiveTitle(i)
			if q and want[q] and complete and again(q, "ask") then SelectActiveQuest(i) return end
		end
		for i = 1, GetNumAvailableQuests() do
			local q = num(select(5, GetAvailableQuestInfo(i)))
			if q and want[q] and again(q, "pick") then SelectAvailableQuest(i) return end
			offer(q, GetAvailableTitle and GetAvailableTitle(i))
		end
	elseif event == "QUEST_DETAIL" then
		local q = num(GetQuestID())
		if not q or q == 0 or isSkip(GetTitleText and GetTitleText()) then return end
		if not want[q] then offer(q, GetTitleText and GetTitleText()) return end
		if QuestFlagsPVP and safe(QuestFlagsPVP) then return end -- would flag you for PvP
		if QuestGetAutoAccept and QuestGetAutoAccept() then
			if AcknowledgeAutoAcceptQuest then AcknowledgeAutoAcceptQuest() end
		elseif again(q, "take") then AcceptQuest() end
	elseif event == "QUEST_PROGRESS" then
		local q = num(GetQuestID())
		if not (q and want[q] and IsQuestCompletable()) then return end
		if (num(GetQuestMoneyToGet and GetQuestMoneyToGet()) or 0) > 0 then
			print(P .. "this hand-in costs gold: do it yourself if you want it.")
			return
		end
		if again(q, "give") then CompleteQuest() end
	elseif event == "QUEST_COMPLETE" then
		local q = num(GetQuestID())
		if q and want[q] then finish(q) end
	end
end

local TALK = { "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		for _, e in ipairs(TALK) do pcall(f.RegisterEvent, f, e) end
		pcall(f.RegisterEvent, f, "GOSSIP_CLOSED")
		pcall(f.RegisterEvent, f, "QUEST_FINISHED")
		if ns.LV and ns.LV.Route then
			-- a follow-up offered on the spot joins the plan a moment later
			ns.LV.Route.OnPlan(function()
				if open == "GOSSIP_SHOW" or open == "QUEST_GREETING" or open == "QUEST_DETAIL" then look(open) end
			end)
		end
	elseif event == "GOSSIP_CLOSED" then if open == "GOSSIP_SHOW" then open = nil end
	elseif event == "QUEST_FINISHED" then if open ~= "GOSSIP_SHOW" then open = nil end
	else
		open = event
		look(event)
	end
end)
