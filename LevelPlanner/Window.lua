-- Varuz Forever level planner: the step window (/lp, or /varuz level).
-- Hover a step for why it's there, click it to pin it, right-click to skip it.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("LevelPlanner Window")
local safe, isSecret = ns.safe, ns.isSecret
local LV, T, QS, R, A = ns.LV, ns.LV.Track, ns.LV.Quests, ns.LV.Route, ns.LV.Advice
local function num(v) if type(v) == "number" and not isSecret(v) then return v end end

local W = {}
LV.Window = W
local P = "|cff66ccffVaruz_Forever|r: "
local WHITE = "Interface\\Buttons\\WHITE8x8"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local WIDTH, ROW, ROWS = 290, 32, 6
local KIND = {
	pickup = { icon = "Interface\\GossipFrame\\AvailableQuestIcon", one = "Pick up %s", many = "Pick up %d quests" },
	["do"] = { icon = "Interface\\GossipFrame\\BattleMasterGossipIcon", one = "Do %s", many = "Do %d quests" },
	turnin = { icon = "Interface\\GossipFrame\\ActiveQuestIcon", one = "Turn in %s", many = "Turn in %d quests" },
}
local win, compare

local function clock(sec)
	if sec < 90 then return ("%d sec"):format(math.max(5, sec)) end
	if sec < 5400 then return ("%d min"):format(sec / 60 + 0.5) end
	return ("%dh %dm"):format(math.floor(sec / 3600), math.floor(sec % 3600 / 60))
end
local function title(step)
	local k = KIND[step.kind]
	if #step.stops == 1 then return k.one:format(step.stops[1].task.name) end
	return k.many:format(#step.stops)
end
local function stepKey(step) return step and step.kind .. ":" .. step.stops[1].task.q end

---------------------------------------------------------------------------
-- Pointing the way
---------------------------------------------------------------------------
local pinned -- { map, x, y } of the pin set here
local function foreignPin() -- one you or VAchieve set: leave it
	local u = C_Map.GetUserWaypoint and safe(C_Map.GetUserWaypoint)
	if not u or not u.position then return false end
	local x, y = u.position.x, u.position.y
	if not (num(x) and num(y)) then return false end
	return not (pinned and u.uiMapID == pinned[1] and math.abs(x * 100 - pinned[2]) < 0.1 and math.abs(y * 100 - pinned[3]) < 0.1)
end
local function point(step, forced)
	if not step or (not forced and (not ns.F("levelPin") or foreignPin())) then return end
	local s = step.stops[1]
	if s.task.on and step.kind ~= "pickup" then
		if pinned and not foreignPin() then safe(C_Map.ClearUserWaypoint) end
		pinned = nil
		safe(C_SuperTrack.SetSuperTrackedQuestID, s.task.q)
	elseif s.p.map and ns.Waypoint and ns.Waypoint.Pin then
		pinned = { s.p.map, s.p.x, s.p.y }
		if not ns.Waypoint.Pin(s.p.map, s.p.x, s.p.y, title(step)) then pinned = nil end
	end
end
local pointedAt
local function guide()
	local step = R.plan and R.plan.steps[1]
	local key = stepKey(step)
	if key == pointedAt then return end
	pointedAt = key
	point(step)
end
-- The arrow: the step you clicked while it's still in the plan, else the first.
-- By portal, it leads to the portal.
local chosen -- { kind, quest }
local function aim()
	local p, step = R.plan, nil
	if win and win:IsShown() and p and not IsInInstance() then
		if chosen then
			for _, s in ipairs(p.steps) do
				for _, st in ipairs(s.stops) do
					if not step and s.kind == chosen[1] and st.task.q == chosen[2] then step = s end
				end
			end
			if not step then chosen = nil end
		end
		step = step or p.steps[1]
	end
	if not step then LV.Arrow.Set(nil) return end
	if step.door then LV.Arrow.Set(step.door, step.via) else LV.Arrow.Set(step.p, title(step)) end
end
W.Aim = aim
local function dropPin()
	if pinned and not foreignPin() then safe(C_Map.ClearUserWaypoint) end
	pinned, pointedAt = nil, nil
end

---------------------------------------------------------------------------
-- Why this step
---------------------------------------------------------------------------
local function tooltip(row)
	local step, p = row.step, R.plan
	if not step or not p then return end
	GameTooltip:SetOwner(row, "ANCHOR_LEFT")
	GameTooltip:AddLine(title(step), 1, 0.82, 0)
	for _, s in ipairs(step.stops) do
		local t = s.task
		local xp = ("%.1f%% of a level"):format(t.share * 100)
		if #step.stops > 1 then GameTooltip:AddLine(t.name, 1, 1, 1) end
		GameTooltip:AddLine(xp .. " |cff9d9d9d(" .. (T.SOURCE_TEXT[t.how] or "?") .. ")|r", 0.8, 0.8, 0.8)
		if t.kills >= 1 then
			local _, n = T.KillRatio()
			GameTooltip:AddLine(("+%.1f%% from about %d kills |cff9d9d9d(%s)|r"):format(t.killShare * 100, t.kills + 0.5, n > 0 and "measured from yours" or "the game's table"), 0.8, 0.8, 0.8)
		end
		if t.added then
			local rate = (t.share + t.killShare) / math.max(t.added, 5) * 3600
			local avg = p.share / math.max(p.total, 1) * 3600
			GameTooltip:AddLine(("Adds %s to the route: %.1f levels/h, the route's average is %.1f"):format(clock(t.added), rate, avg), 0.8, 0.8, 0.8, true)
		end
		if t.story then GameTooltip:AddLine("Storyline: " .. t.story, 0.8, 0.8, 0.8) end
		if t.deps[1] and step.kind == "pickup" then GameTooltip:AddLine("Opens after " .. QS.Name(t.deps[1]), 0.8, 0.8, 0.8) end
		if s.guess then GameTooltip:AddLine("The place is an estimate until you " .. (t.on and "finish it" or "take the quest"), 0.62, 0.62, 0.62, true) end
	end
	if step.via then GameTooltip:AddLine(step.via, 0.4, 1, 0.6, true) end
	GameTooltip:AddLine("Click: point me there.  Right-click: skip", 0.4, 0.8, 1)
	GameTooltip:Show()
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function fs(parent, size, r, g, b)
	local f = parent:CreateFontString(nil, "OVERLAY")
	f:SetFont(FONT, size, "")
	f:SetTextColor(r or 1, g or 1, b or 1)
	f:SetJustifyH("LEFT")
	return f
end
local function button(parent, text, w, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, 18)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.bg:SetTexture(WHITE)
	b.bg:SetVertexColor(1, 1, 1, 0.08)
	b.text = fs(b, 11, 0.9, 0.9, 0.9)
	b.text:SetPoint("CENTER")
	b.text:SetText(text)
	b:SetScript("OnEnter", function(s) s.bg:SetVertexColor(0.69, 0.35, 1, 0.4) end)
	b:SetScript("OnLeave", function(s) s.bg:SetVertexColor(1, 1, 1, 0.08) end)
	b:SetScript("OnClick", onClick)
	return b
end

local function build()
	win = CreateFrame("Frame", "LevelPlannerStepList", UIParent)
	W.frame = win
	win:Hide()
	win:SetSize(WIDTH, 100)
	win:SetFrameStrata("LOW")
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", function(s)
		s:StopMovingOrSizing()
		local pt, _, rel, x, y = s:GetPoint()
		LV.db().pos = { pt, rel, x, y }
	end)
	local pos = LV.db().pos
	win:ClearAllPoints()
	if pos then win:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else win:SetPoint("LEFT", UIParent, "LEFT", 30, 60) end
	win.bg = win:CreateTexture(nil, "BACKGROUND")
	win.bg:SetAllPoints()
	win.bg:SetTexture(WHITE)
	win.bg:SetVertexColor(0.05, 0.05, 0.07, 0.85)
	win.head = fs(win, 13, 0.69, 0.35, 1)
	win.head:SetPoint("TOPLEFT", 8, -7)
	win.head:SetText("Level planner")
	win.sub = fs(win, 11, 0.8, 0.8, 0.8)
	win.sub:SetPoint("TOPLEFT", 8, -24)
	local x = button(win, "x", 18, function() W.Show(false) end)
	x:SetPoint("TOPRIGHT", -6, -5)
	local c = button(win, "Compare", 62, function()
		compare = not compare
		if compare then A.Survey(W.Refresh) end
		W.Refresh()
	end)
	c:SetPoint("RIGHT", x, "LEFT", -4, 0)

	win.rows = {}
	for i = 1, ROWS do
		local r = CreateFrame("Button", nil, win)
		r:SetSize(WIDTH - 12, ROW)
		r:SetPoint("TOPLEFT", 6, -42 - (i - 1) * ROW)
		r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		r.hl = r:CreateTexture(nil, "BACKGROUND")
		r.hl:SetAllPoints()
		r.hl:SetTexture(WHITE)
		r.hl:SetVertexColor(0.69, 0.35, 1, i == 1 and 0.18 or 0)
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(16, 16)
		r.icon:SetPoint("LEFT", 4, 0)
		r.name = fs(r, 12)
		r.name:SetPoint("TOPLEFT", 26, -4)
		r.name:SetWidth(WIDTH - 46)
		r.name:SetWordWrap(false)
		r.info = fs(r, 10, 0.62, 0.62, 0.62)
		r.info:SetPoint("TOPLEFT", 26, -18)
		r:SetScript("OnEnter", tooltip)
		r:SetScript("OnLeave", function() GameTooltip:Hide() end)
		r:SetScript("OnClick", function(s, mouse)
			if not s.step then return end
			if mouse == "RightButton" then
				for _, st in ipairs(s.step.stops) do QS.Skip(st.task.q) end
				GameTooltip:Hide()
				R.notice = "Skipped. /lp unskip brings skipped quests back."
				R.Replan()
			else
				chosen = { s.step.kind, s.step.stops[1].task.q }
				point(s.step, true)
				aim()
			end
		end)
		win.rows[i] = r
	end
	win.note = fs(win, 11, 0.9, 0.9, 0.9)
	win.note:SetWidth(WIDTH - 16)
	win.note:SetWordWrap(true)
	win.more = fs(win, 11, 0.9, 0.9, 0.9)
	win.more:SetWidth(WIDTH - 16)
	win.more:SetWordWrap(true)

	local since = 0
	win:SetScript("OnUpdate", function(_, dt)
		since = since + dt
		if since < 0.5 then return end
		since = 0
		W.Distances()
	end)
end

function W.Distances()
	local here = LV.PlayerPoint()
	for _, r in ipairs(win.rows) do
		if r.step and r:IsShown() then
			local d = here and r == win.rows[1] and LV.Yards(here, r.step.p)
			r.info:SetText((d and ("%d yd, "):format(d) or "") .. "about " .. clock(r.step.secs) .. (r.step.via and ", by portal" or ""))
		end
	end
end

function W.Refresh()
	if not win or not win:IsShown() then return end
	local p = R.plan
	local inside = IsInInstance()
	local steps = p and not inside and p.steps or {}
	for i, r in ipairs(win.rows) do
		local s = steps[i]
		r.step = s
		r:SetShown(s ~= nil)
		if s then
			r.icon:SetTexture(KIND[s.kind].icon)
			r.name:SetText(title(s))
		end
	end
	local shown = math.min(#steps, ROWS)
	local secs, rate = R.LevelUpSeconds(), R.PlannedRate()
	if inside then win.sub:SetText("Paused in here. Your XP is being measured.")
	elseif secs and rate then win.sub:SetText(("Level %d in about %s, %.1f levels/h planned"):format((num(UnitLevel("player")) or 0) + 1, clock(secs), rate))
	elseif not p then win.sub:SetText("Planning...")
	elseif p.nowhere then win.sub:SetText("Go to a questing zone to get a route.")
	else win.sub:SetText("No quests found here.") end
	local lines = A.Lines()
	if R.notice then
		table.insert(lines, 1, "|cffffd200" .. R.notice .. "|r")
		if R.noticeFor ~= R.notice then
			R.noticeFor = R.notice
			C_Timer.After(12, function() R.notice, R.noticeFor = nil, nil W.Refresh() end)
		end
	end
	local y = -46 - shown * ROW
	win.note:ClearAllPoints()
	win.note:SetPoint("TOPLEFT", 8, y)
	win.note:SetText(table.concat(lines, "\n"))
	if #lines > 0 then y = y - (num(win.note:GetStringHeight()) or 12) - 6 end
	win.more:SetShown(compare and true or false)
	if compare then
		win.more:ClearAllPoints()
		win.more:SetPoint("TOPLEFT", 8, y - 4)
		win.more:SetText(table.concat(A.Report(), "\n"))
		y = y - (num(win.more:GetStringHeight()) or 12) - 10
	end
	win:SetHeight(-y + 2)
	W.Distances()
end

R.OnPlan(function() W.Refresh() guide() aim() end)

-- on: true / false, or nil to apply the saved choice
function W.Show(on)
	if on ~= nil then LV.char().show = on or nil end
	local want = R.Active()
	if want and not win then build() end
	if not win then return end
	win:SetShown(want)
	if want then W.Refresh() R.Replan() else chosen = nil dropPin() end
	aim()
end

---------------------------------------------------------------------------
-- XP.lua shows this time to level while the window is up
---------------------------------------------------------------------------
ns.LP = ns.LP or {}
ns.LP.StepList = { LevelUpSeconds = function()
	if win and win:IsShown() then return (R.LevelUpSeconds()) end
end }

---------------------------------------------------------------------------
-- Commands, setup
---------------------------------------------------------------------------
function LV.Command(arg)
	if arg == "data" then
		print(P .. "level planner, what it has measured:")
		for _, l in ipairs(T.Report()) do print("  " .. l) end
	elseif arg == "unskip" then
		QS.ClearSkips()
		print(P .. "skipped quests are back in the plan")
		R.Replan()
	elseif not ns.F("levelPlanner") then print(P .. "the level planner is off. Turn it on in /varuz > Travel.")
	elseif not LV.Leveling() then print(P .. "nothing to plan: this character isn't gaining XP")
	elseif arg == "arrow" then
		local d = LV.db()
		d.arrowHidden = not d.arrowHidden or nil
		print(P .. "level planner arrow " .. (d.arrowHidden and "off" or "on"))
		aim()
	elseif arg == "reset" then
		LV.db().pos = nil
		LV.Arrow.ResetPosition()
		if win then win:ClearAllPoints() win:SetPoint("LEFT", UIParent, "LEFT", 30, 60) end
		print(P .. "level planner list and arrow moved back")
	elseif arg == "help" then
		print(P .. "/lp shows or hides the list and arrow. /lp arrow: arrow on or off. /lp compare: zones and activities. /lp unskip: bring skipped quests back. /lp data: what it has measured. /lp reset: list and arrow back in place.")
	elseif arg == "compare" then
		compare = true
		A.Survey(W.Refresh)
		W.Show(true)
	else W.Show(not (win and win:IsShown())) end
end

SLASH_VARUZLEVEL1 = "/lp"
SlashCmdList.VARUZLEVEL = function(msg) LV.Command((msg or ""):lower():match("%S+") or "") end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_LEVEL_UP")
ev:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" and LV.Leveling() and not win then build() end -- (hidden; XP.lua hooks it)
	C_Timer.After(1, function() W.Show() end)
end)
ns.OnFeatureChanged(function(key)
	if key == "levelPlanner" then W.Show()
	elseif key == "levelPin" and not ns.F("levelPin") then dropPin() end
end)
