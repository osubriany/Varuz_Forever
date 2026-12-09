-------------------------------------------------------------------------------
-- VAchieve auto quest: when a quest-giver offers or takes a quest that is a
-- step on your route, accept it / hand it in for you. Hold Shift to do it by
-- hand. A turn-in with a choice of rewards waits for you to pick.
-------------------------------------------------------------------------------
local _, varuz = ...
local CreateFrame, C_Timer = varuz.PerfScope("VAchieve AutoQuest") -- timed under /varuz perf deep
varuz.VA = varuz.VA or {}
local ns = varuz.VA

local function num(v) return type(v) == "number" and not (varuz.isSecret and varuz.isSecret(v)) and v or nil end

-- quest IDs the route is about right now: each step's quest, the quests it
-- picks up or hands in, the storyline it follows, and what it waits on
local function wanted()
    local set = {}
    local function add(q) q = num(q); if q then set[q] = true end end
    local function addAll(list)
        if type(list) == "table" then for _, q in ipairs(list) do add(q) end else add(list) end
    end
    for _, node in ipairs(ns.route or {}) do
        local t = node.task
        if t then
            add(t.q); add(t.quest); add(t.wq)
            addAll(t.turnin); addAll(t.pickup); addAll(t.chain); addAll(t.after)
        end
    end
    return set
end

local function on()
    if ns.Off and ns.Off() then return false end
    if not (ns.db and ns.db.opts and ns.db.opts.autoQuest) then return false end
    return not IsShiftKeyDown()
end

local function say(fmt, q)
    local title = q and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(q)
    if ns.Print then ns:Print(fmt:format(title or ("quest " .. tostring(q)))) end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, ev)
    if ev == "PLAYER_LOGIN" then
        for _, e in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }) do
            pcall(f.RegisterEvent, f, e)
        end
        return
    end
    if not on() then return end
    local want = wanted()
    if not next(want) then return end

    if ev == "GOSSIP_SHOW" then
        -- hand in first, then pick up (one at a time: the next dialog brings us back)
        for _, info in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
            local q = num(info.questID)
            if q and want[q] and info.isComplete then C_GossipInfo.SelectActiveQuest(q) return end
        end
        for _, info in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
            local q = num(info.questID)
            if q and want[q] then C_GossipInfo.SelectAvailableQuest(q) return end
        end
    elseif ev == "QUEST_GREETING" then
        for i = 1, GetNumActiveQuests() do
            local q = num(GetActiveQuestID and GetActiveQuestID(i))
            local _, complete = GetActiveTitle(i)
            if q and want[q] and complete then SelectActiveQuest(i) return end
        end
        for i = 1, GetNumAvailableQuests() do
            local q = num(select(5, GetAvailableQuestInfo(i)))
            if q and want[q] then SelectAvailableQuest(i) return end
        end
    elseif ev == "QUEST_DETAIL" then
        local q = num(GetQuestID())
        if q and want[q] then
            if QuestGetAutoAccept and QuestGetAutoAccept() then
                if AcknowledgeAutoAcceptQuest then AcknowledgeAutoAcceptQuest() end
            else
                AcceptQuest()
            end
            say("picked up '%s' (route step).", q)
        end
    elseif ev == "QUEST_PROGRESS" then
        local q = num(GetQuestID())
        if q and want[q] and IsQuestCompletable() then CompleteQuest() end
    elseif ev == "QUEST_COMPLETE" then
        local q = num(GetQuestID())
        if not (q and want[q]) then return end
        local n = GetNumQuestChoices() or 0
        if n > 1 then
            say("'%s' is ready: pick your reward.", q)
            return
        end
        GetQuestReward(n == 1 and 1 or nil)
        say("turned in '%s' (route step).", q)
    end
end)
