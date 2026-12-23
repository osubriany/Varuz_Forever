-- Varuz Forever level planner: the arrow to the next step, like Zyde Forever's.
-- Turns smoothly, shifts from green (straight ahead) to red (behind you), shows
-- distance and time to get there, and pulses when you arrive. When the fast way
-- is a portal, it points at the portal first. Drag it to move it.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("LevelPlanner Arrow")
local safe, isSecret = ns.safe, ns.isSecret
local LV, T = ns.LV, ns.LV.Track
local function num(v) if type(v) == "number" and not isSecret(v) then return v end end

local A = {}
LV.Arrow = A
local TEXTURE = "Interface\\AddOns\\Varuz_Forever\\LevelPlanner\\Media\\Arrow"
local TURN_SPEED = 10      -- how quickly the arrow catches up with the real direction
local TEXT_EVERY = 0.2     -- seconds between distance/time updates
local ARRIVED = 15         -- yards
local PI = math.pi
local atan2 = math.atan2

local frame, tex, label, distText, pulse
local target, reachable
local drawn, since, arrived = 0, 0, false

local function wrap(a) -- to -pi..pi
	a = a % (2 * PI)
	if a > PI then a = a - 2 * PI end
	return a
end
-- green when ahead, yellow to the side, red behind
local function headingColour(rel)
	local t = math.abs(wrap(rel)) / PI
	return math.min(1, t * 2), math.min(1, (1 - t) * 2), 0.25
end
local function clock(sec)
	sec = math.floor(sec + 0.5)
	return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end

local function place()
	frame:ClearAllPoints()
	local pos = LV.db().arrowPos
	if pos then frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else frame:SetPoint("TOP", UIParent, "TOP", 0, -120) end
end

local function turn(dt)
	if not target or arrived or not reachable then return end
	local x, y = LV.Here()
	local facing = num(safe(GetPlayerFacing))
	if not x or not facing then return end
	local want = wrap(atan2(target.wx - x, target.wy - y) - facing)
	drawn = wrap(drawn + wrap(want - drawn) * math.min(1, dt * TURN_SPEED))
	tex:SetRotation(drawn)
	tex:SetVertexColor(headingColour(drawn))
end

local function refresh()
	if not target then frame:Hide() return end
	local dist = LV.Yards(LV.PlayerPoint(), target)
	reachable = dist ~= nil
	if not dist then
		arrived = false
		tex:SetRotation(0)
		tex:SetVertexColor(0.6, 0.6, 0.6)
		tex:SetAlpha(0.4)
		distText:SetText("other continent")
		return
	end
	if dist <= ARRIVED then
		if not arrived then
			arrived = true
			tex:SetRotation(0)
			tex:SetVertexColor(0.35, 1, 0.55)
			pulse:Play()
		end
		tex:SetAlpha(0.6)
		distText:SetText("|cff59ff8chere|r")
		return
	end
	arrived = false
	tex:SetAlpha(num(safe(GetPlayerFacing)) and 1 or 0.4)
	-- time at your current speed, or your usual speed when standing still
	local speed = num(safe(GetUnitSpeed, "player")) or 0
	local _, _, glide = safe(C_PlayerInfo and C_PlayerInfo.GetGlidingInfo)
	speed = math.max(speed, num(glide) or 0)
	if speed < 1 then speed = T.Speed() end
	distText:SetText(("%d yd  |cff999999-|r  %s"):format(math.floor(dist + 0.5), clock(dist / speed)))
end

local function build()
	frame = CreateFrame("Frame", "VaruzLevelArrow", UIParent)
	A.frame = frame
	frame:Hide()
	frame:SetSize(52, 52)
	frame:SetFrameStrata("MEDIUM")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local pt, _, rel, x, y = self:GetPoint()
		LV.db().arrowPos = { pt, rel, x, y }
	end)
	place()
	tex = frame:CreateTexture(nil, "ARTWORK")
	tex:SetAllPoints()
	tex:SetTexture(TEXTURE)
	distText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	distText:SetPoint("TOP", frame, "BOTTOM", 0, -2)
	label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	label:SetPoint("TOP", distText, "BOTTOM", 0, -2)
	label:SetWidth(280)
	label:SetWordWrap(false)
	A.label, A.dist, A.tex = label, distText, tex
	pulse = tex:CreateAnimationGroup()
	local function grow(from, to, order)
		local s = pulse:CreateAnimation("Scale")
		s:SetScaleFrom(from, from)
		s:SetScaleTo(to, to)
		s:SetDuration(0.25)
		s:SetOrder(order)
	end
	grow(1, 1.35, 1)
	grow(1.35, 1, 2)
	frame:SetScript("OnUpdate", function(_, dt)
		turn(dt)
		since = since + dt
		if since >= TEXT_EVERY then since = 0 refresh() end
	end)
end

-- point (LV.Point) and what it is; nil hides the arrow
function A.Set(point, title)
	if not point or LV.db().arrowHidden then
		target = nil
		if frame then frame:Hide() end
		return
	end
	if not frame then build() end
	if point ~= target then arrived = false end
	target = point
	label:SetText(title or "")
	refresh()
	frame:Show()
end
function A.ResetPosition()
	LV.db().arrowPos = nil
	if frame then place() end
end
