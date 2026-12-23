-- Varuz Forever: small helpers that came from AutoQuestHelper.
--   * no talking head pop-ups (the voice still plays)
--   * the jump key releases your spirit
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("SmallHelpers") -- timed under /varuz perf deep
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if v == nil or isSecret(v) then return nil end return v end

---------------------------------------------------------------------------
-- Talking heads
---------------------------------------------------------------------------
local headHooked = false
local function hookHead()
	if headHooked or not (TalkingHeadFrame and TalkingHeadFrame.PlayCurrent) then return end
	headHooked = true
	hooksecurefunc(TalkingHeadFrame, "PlayCurrent", function(self) if ns.F("noTalkingHead") then self:Hide() end end)
end

---------------------------------------------------------------------------
-- Jump to release
---------------------------------------------------------------------------
local diedAt
local function releaseOnJump()
	if not ns.F("jumpRelease") or plain(UnitIsDead("player")) ~= true then return end
	-- a jump you were already pressing as you died doesn't count
	if not diedAt or GetTime() - diedAt < 1.5 then return end
	-- a battle rez may be coming
	if IsInGroup() and IsEncounterInProgress and IsEncounterInProgress() then return end
	if ResurrectGetOfferer and safe(ResurrectGetOfferer) then return end
	local d = StaticPopup_FindVisible and StaticPopup_FindVisible("DEATH")
	local b = d and (d.GetButton1 and d:GetButton1() or d.button1)
	if b and b:IsEnabled() then b:Click() end
end
if hooksecurefunc and JumpOrAscendStart then hooksecurefunc("JumpOrAscendStart", releaseOnJump) end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_DEAD")
ev:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_DEAD" then diedAt = GetTime() return end
	hookHead()
	if event == "PLAYER_LOGIN" then
		if plain(UnitIsDead("player")) == true then diedAt = GetTime() end
	end
end)
