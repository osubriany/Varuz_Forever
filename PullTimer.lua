-- Varuz Forever: pull and break timers that work with everyone's boss mods.
--   /pull 10   starts the game's own countdown. DBM and BigWigs both start their
--              pull timer from it, and players with neither see it too.
--   /break 5   a break in minutes. Sent the way DBM and the way BigWigs send theirs.
--   0 cancels either. A bar shows the time left, whoever started it.
-- While DBM or BigWigs is loaded they show these, and this stays quiet.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("PullTimer") -- timed under /varuz perf deep
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if v == nil or isSecret(v) then return nil end return v end
local P = "|cff66ccffVaruz_Forever|r: "

local PT = {}
ns.PullTimer = PT
local function on() return ns.F("pullTimer") end

local DBM_PREFIX, BW_PREFIX = "D5", "BigWigs"
local MAX = 3600
local BREAK = "Break"

---------------------------------------------------------------------------
-- The bars
---------------------------------------------------------------------------
local bars = {}
local holder
local function place()
	local p = VaruzForeverDB and VaruzForeverDB.pullPos
	holder:ClearAllPoints()
	if p then holder:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else holder:SetPoint("TOP", UIParent, "TOP", 0, -190) end
end
local function layout()
	local y = 0
	for _, k in ipairs({ "pull", "break" }) do
		local b = bars[k]
		if b and b:IsShown() then
			b:ClearAllPoints()
			b:SetPoint("TOP", holder, "TOP", 0, -y)
			y = y + 26
		end
	end
end
local function getBar(kind)
	if not holder then
		holder = CreateFrame("Frame", "VaruzForeverPullTimer", UIParent)
		holder:SetSize(240, 22)
		holder:SetMovable(true)
		holder:SetClampedToScreen(true)
		place()
	end
	if bars[kind] then return bars[kind] end
	local b = CreateFrame("StatusBar", nil, holder)
	b:SetSize(240, 22)
	b:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
	if kind == "pull" then b:SetStatusBarColor(0.8, 0.25, 0.2) else b:SetStatusBarColor(0.25, 0.5, 0.8) end
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetPoint("TOPLEFT", -1, 1)
	bg:SetPoint("BOTTOMRIGHT", 1, -1)
	bg:SetColorTexture(0.05, 0.05, 0.06, 0.9)
	b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	b.label:SetPoint("LEFT", 6, 0)
	b.time = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	b.time:SetPoint("RIGHT", -6, 0)
	b:EnableMouse(true)
	b:RegisterForDrag("LeftButton")
	b:SetScript("OnDragStart", function() if IsShiftKeyDown() then holder:StartMoving() end end)
	b:SetScript("OnDragStop", function()
		holder:StopMovingOrSizing()
		local a, _, r, x, y = holder:GetPoint()
		VaruzForeverDB.pullPos = { a, r, x, y }
	end)
	b:Hide()
	bars[kind] = b
	return b
end

local function big(text)
	if ns.RaidCallouts and ns.RaidCallouts.Announce then safe(ns.RaidCallouts.Announce, text) end
end
local function clock(s)
	if s >= 60 then
		s = math.ceil(s)
		return ("%d:%02d"):format(math.floor(s / 60), s % 60)
	end
	return ("%.1f"):format(s)
end
local function stop(kind)
	local b = bars[kind]
	if b and b:IsShown() then b:Hide() layout() end
end
PT.Stop = stop
local function start(kind, left, total, who, done)
	local b = getBar(kind)
	b.ends, b.total = GetTime() + left, math.max(total, 0.1)
	b.label:SetText((kind == "pull" and "Pull" or BREAK) .. (who and ("  |cffcccccc" .. who .. "|r") or ""))
	b:SetMinMaxValues(0, b.total)
	b:SetScript("OnUpdate", function(self)
		local t = self.ends - GetTime()
		if t <= 0 then
			stop(kind)
			done()
			return
		end
		self:SetValue(t)
		self.time:SetText(clock(t))
	end)
	b:Show()
	layout()
end

---------------------------------------------------------------------------
-- Who may
---------------------------------------------------------------------------
local function channel()
	if IsInGroup(2) and IsInInstance() then return "INSTANCE_CHAT" end -- 2: a group made by the finder
	if IsInRaid() then return "RAID" end
	if IsInGroup() then return "PARTY" end
end
local function leads(unit)
	return plain(safe(UnitIsGroupLeader, unit)) == true or plain(safe(UnitIsGroupAssistant, unit)) == true
end
local function fighting() return IsEncounterInProgress and IsEncounterInProgress() end
-- why this can't be sent now, or nil
local function blocked(fiveIsEnough)
	if fighting() or InCombatLockdown() then return "not during a fight." end
	if C_ChatInfo.InChatMessagingLockdown and plain(safe(C_ChatInfo.InChatMessagingLockdown)) == true then
		return "the game blocks addon messages here right now (a boss fight or a Mythic+ key)."
	end
	if not IsInGroup() or leads("player") then return end
	if fiveIsEnough and (not IsInRaid() or (IsInGroup(2) and UnitGroupRolesAssigned("player") == "TANK")) then return end
	return "you need to be the leader or an assistant."
end

---------------------------------------------------------------------------
-- Pull
---------------------------------------------------------------------------
function PT.Pull(msg)
	msg = strtrim(msg or "")
	local s = msg == "" and 10 or tonumber(msg)
	if s then s = math.floor(s) end
	if not s or s < 0 or s > MAX or (s > 0 and s < 3) then
		print(P .. "/pull 10 starts a 10 second pull timer (3 seconds to an hour). /pull 0 cancels it.")
		return
	end
	local why = blocked(true)
	if why then print(P .. "pull timer: " .. why) return end
	if safe(C_PartyInfo.DoCountdown, s) == false then print(P .. "the game didn't accept that pull timer.") end
end

---------------------------------------------------------------------------
-- Break
---------------------------------------------------------------------------
local lastBreak, lastAt = nil, -10
local function breakOver()
	VaruzForeverDB.breakTimer = nil
	print(P .. "break's over.")
	big("BREAK'S OVER")
end
local function gotBreak(s, who)
	-- the same break comes twice: as DBM's message and as BigWigs'
	if s == lastBreak and GetTime() - lastAt < 2 then return end
	lastBreak, lastAt = s, GetTime()
	if s == 0 then
		if bars["break"] and bars["break"]:IsShown() then print(P .. (who or "?") .. " cancelled the break.") end
		VaruzForeverDB.breakTimer = nil
		stop("break")
		return
	end
	VaruzForeverDB.breakTimer = { ends = time() + s, total = s, who = who }
	start("break", s, s, who, breakOver)
	print(P .. ("break: %s, called by %s. Back at %s."):format(s % 60 == 0 and (s / 60 .. " min"):gsub("%.0", "") or clock(s), who or "?", date("%H:%M", time() + s)))
end

function PT.Break(msg)
	local m = tonumber(strtrim(msg or ""))
	if not m or m < 0 or m > 60 or (m > 0 and m < 1) then
		print(P .. "/break 5 starts a 5 minute break (1 to 60). /break 0 cancels it.")
		return
	end
	local why = blocked(false)
	if why then print(P .. "break timer: " .. why) return end
	local s = math.floor(m * 60)
	local ch = channel()
	if ch then
		local failed
		for _, x in ipairs({ { DBM_PREFIX, ("\t1\tBT\t%d"):format(s) }, { BW_PREFIX, ("P^Break^%d"):format(s) } }) do
			local r = safe(C_ChatInfo.SendAddonMessage, x[1], x[2], ch)
			if r == nil or r == false or (type(r) == "number" and r ~= 0) then failed = true end
		end
		if failed then print(P .. "the break may not have reached everyone's boss mods: try again in a moment.") end
	end
	gotBreak(s, UnitName("player"))
end

local function onMessage(prefix, msg, ch, sender)
	prefix, msg, ch, sender = plain(prefix), plain(msg), plain(ch), plain(sender)
	if not (msg and sender) or (ch ~= "PARTY" and ch ~= "RAID" and ch ~= "INSTANCE_CHAT") then return end
	local s
	if prefix == DBM_PREFIX then s = msg:match("^[^\t]*\t%d+\tBT\t(%d+)")
	elseif prefix == BW_PREFIX then s = msg:match("^P%^Break%^(%d+)") end
	s = tonumber(s)
	if not s or s > MAX or (s > 0 and s < 60) or fighting() then return end
	local name = Ambiguate(sender, "none")
	if not leads(name) then return end
	gotBreak(s, name)
end

---------------------------------------------------------------------------
local function clear() stop("pull") stop("break") end
local function resume()
	local b = VaruzForeverDB.breakTimer
	if not b or not on() then return end
	local left = (b.ends or 0) - time()
	if left > 0 and left <= MAX then start("break", left, b.total or left, b.who, breakOver) else VaruzForeverDB.breakTimer = nil end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
	if event == "PLAYER_LOGIN" then
		for _, e in ipairs({ "START_PLAYER_COUNTDOWN", "CANCEL_PLAYER_COUNTDOWN", "CHAT_MSG_ADDON", "ENCOUNTER_START" }) do pcall(ev.RegisterEvent, ev, e) end
		if not on() then return end
		-- (prefixes are only claimed when no boss mod is there to do it)
		safe(C_ChatInfo.RegisterAddonMessagePrefix, DBM_PREFIX)
		safe(C_ChatInfo.RegisterAddonMessagePrefix, BW_PREFIX)
		SLASH_VARUZPULL1 = "/pull"
		SlashCmdList.VARUZPULL = PT.Pull
		SLASH_VARUZBREAK1 = "/break"
		SlashCmdList.VARUZBREAK = PT.Break
		resume()
	elseif not on() then return
	elseif event == "CHAT_MSG_ADDON" then onMessage(a1, a2, a3, a4)
	elseif event == "START_PLAYER_COUNTDOWN" then
		-- who (guid), seconds left, seconds in all, tell chat, their name
		local left, total = plain(a2), plain(a3)
		if type(left) ~= "number" or left <= 0 or fighting() then return end
		stop("break")
		VaruzForeverDB.breakTimer = nil
		local who = plain(a5)
		start("pull", left, type(total) == "number" and total >= left and total or left, type(who) == "string" and Ambiguate(who, "short") or nil, function() big("PULL!") end)
	elseif event == "CANCEL_PLAYER_COUNTDOWN" then stop("pull")
	elseif event == "ENCOUNTER_START" then
		VaruzForeverDB.breakTimer = nil
		clear()
	end
end)
ns.OnFeatureChanged(function(k, v)
	if k ~= "pullTimer" then return end
	if v then print(P .. "/pull and /break work after a /reload.") else clear() end
end)
