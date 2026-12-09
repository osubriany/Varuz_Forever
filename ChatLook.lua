-- Chat in Varuz's look, short channel names, and whisper alerts.
--
-- chatSkin: each chat window gets a flat dark panel with a thin black edge
-- (like the unit frames), flat tabs (gold for the one you are on, gray for
-- the rest), and a flat input box. The column of chat buttons (social,
-- channels, scroll arrows) is hidden: the mouse wheel scrolls, and the tab's
-- right-click menu has the rest. Needs a /reload to turn off.
--
-- chatShort: "[2. Trade - City]" -> "[T]", "[Guild]" -> "[G]", "[Party]" ->
-- "[P]" and so on; whispers read "« Name:" (from) and "» Name:" (to).
-- The channel stays clickable.
--
-- chatWhisper: a whisper that comes in while you are not typing turns the
-- tab holding it pink and pulsing until you look at it (click the tab or
-- start typing), and flashes the game's taskbar icon when the game is in the
-- background.

local _, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("ChatLook") -- timed under /varuz perf deep

local isSecret = ns.isSecret

local function skinOn() return ns.F("chatSkin") end
local function shortOn() return ns.F("chatShort") end
local function whisperOn() return ns.F("chatWhisper") end

local FLAT = "Interface\\Buttons\\WHITE8X8"
local GOLD = { 1, 0.84, 0.35 }
local GRAY = { 0.6, 0.6, 0.62 }
local PINK = { 1, 0.5, 0.95 }

local hider = CreateFrame("Frame")
hider:Hide()

-- Kept hidden even when the game shows it again.
local function bury(obj)
	if not obj or obj.varuzBuried then return end
	obj.varuzBuried = true
	if obj.Hide then obj:Hide() end
	if obj.HookScript and obj.GetScript then
		pcall(obj.HookScript, obj, "OnShow", function(self) self:Hide() end)
	elseif obj.Show then
		hooksecurefunc(obj, "Show", function(self) self:Hide() end)
	end
end

local function flatPanel(parent, inset, alpha)
	local p = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	p:SetPoint("TOPLEFT", -inset, inset)
	p:SetPoint("BOTTOMRIGHT", inset, -inset)
	p:SetFrameLevel(math.max(0, parent:GetFrameLevel() - 1))
	if p.SetBackdrop then
		p:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
		p:SetBackdropColor(0.05, 0.05, 0.06, alpha)
		p:SetBackdropBorderColor(0, 0, 0, 0.95)
	end
	return p
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
local alerted = {} -- chat frame -> true while a whisper on it is unseen

local function tabOf(cf) return cf and _G[cf:GetName() .. "Tab"] end

local function isSelected(cf)
	if SELECTED_CHAT_FRAME == cf then return true end
	if GENERAL_CHAT_DOCK and FCFDock_GetSelectedWindow then
		return FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK) == cf
	end
	return false
end

-- The tab name pulses while a whisper is unseen (with or without the skin).
local function pulseFor(tab, fs)
	if tab.varuzPulse then return tab.varuzPulse end
	local g = fs:CreateAnimationGroup()
	g:SetLooping("BOUNCE")
	local a = g:CreateAnimation("Alpha")
	a:SetFromAlpha(1)
	a:SetToAlpha(0.35)
	a:SetDuration(0.6)
	tab.varuzPulse = g
	return g
end

local function paintTab(cf)
	local tab = tabOf(cf)
	if not tab then return end
	local fs = tab.GetFontString and tab:GetFontString() or _G[tab:GetName() .. "Text"]
	if not fs then return end
	if not tab.varuzSkinned and not alerted[cf] and not tab.varuzPulse then return end -- (the game's own look)
	if alerted[cf] then pulseFor(tab, fs) end
	local c = alerted[cf] and PINK or (isSelected(cf) and GOLD or GRAY)
	if tab.varuzSkinned or alerted[cf] then fs:SetTextColor(c[1], c[2], c[3]) end
	if tab.varuzLine then
		tab.varuzLine:SetShown(isSelected(cf) or alerted[cf] and true or false)
		tab.varuzLine:SetColorTexture(c[1], c[2], c[3], 0.9)
	end
	if tab.varuzPulse then
		if alerted[cf] then
			if not tab.varuzPulse:IsPlaying() then tab.varuzPulse:Play() end
		elseif tab.varuzPulse:IsPlaying() then
			tab.varuzPulse:Stop()
			fs:SetAlpha(1)
			-- Unskinned: back to the game's tab colour.
			if not tab.varuzSkinned and NORMAL_FONT_COLOR then fs:SetTextColor(NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b) end
		end
	end
end

local function paintAllTabs()
	for i = 1, (NUM_CHAT_WINDOWS or 10) do
		local cf = _G["ChatFrame" .. i]
		if cf then paintTab(cf) end
	end
	if CHAT_FRAMES then
		for _, name in ipairs(CHAT_FRAMES) do
			local cf = _G[name]
			if cf then paintTab(cf) end
		end
	end
end

local function skinTab(cf)
	local tab = tabOf(cf)
	if not tab or tab.varuzSkinned then return end
	tab.varuzSkinned = true
	local fs = tab.GetFontString and tab:GetFontString() or _G[tab:GetName() .. "Text"]
	-- Every texture on the tab goes, except the game's own new-message glow.
	for _, r in ipairs({ tab:GetRegions() }) do
		if r.GetObjectType and r:GetObjectType() == "Texture" and r ~= tab.glow then
			r:SetTexture(nil)
			r:SetAlpha(0)
		end
	end
	for _, key in ipairs({ "Left", "Middle", "Right", "SelectedLeft", "SelectedMiddle", "SelectedRight",
		"HighlightLeft", "HighlightMiddle", "HighlightRight", "ActiveLeft", "ActiveMiddle", "ActiveRight" }) do
		local t = tab[key] or _G[tab:GetName() .. key]
		if t and t.SetTexture then t:SetTexture(nil) t:SetAlpha(0) end
	end
	-- A thin line under the tab you are on (pink while a whisper is unseen).
	tab.varuzLine = tab:CreateTexture(nil, "OVERLAY")
	tab.varuzLine:SetHeight(2)
	tab.varuzLine:SetPoint("BOTTOMLEFT", 6, 2)
	tab.varuzLine:SetPoint("BOTTOMRIGHT", -6, 2)
	tab.varuzLine:Hide()
	if fs then
		fs:SetShadowColor(0, 0, 0, 1)
		fs:SetShadowOffset(1, -1)
	end
	paintTab(cf)
end

---------------------------------------------------------------------------
-- Chat windows
---------------------------------------------------------------------------
local BUTTONS = { "ChatFrameMenuButton", "ChatFrameChannelButton", "FriendsMicroButton", "QuickJoinToastButton",
	"ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton", "TextToSpeechButton" }

-- The game keeps a chat window about 35 px from the left edge (room for the
-- button column) and a strip below it (room for the input box). Both are
-- gone with the skin, so the window may go right to the edge: only the
-- flat panel (4 px) and the tab row on top are kept on screen.
local CLAMP = { -4, 4, 28, -4 }
local function clamp(cf)
	if not cf.SetClampRectInsets then return end
	cf.varuzClamping = true
	cf:SetClampRectInsets(CLAMP[1], CLAMP[2], CLAMP[3], CLAMP[4])
	cf.varuzClamping = false
end

-- The input box sits over the tab row while you type (the tabs aren't
-- needed then), instead of under the window, so nothing hangs below it.
local function placeEditBox(cf, eb)
	eb.varuzPlacing = true
	eb:ClearAllPoints()
	eb:SetPoint("BOTTOMLEFT", cf, "TOPLEFT", -4, 3)
	eb:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", 4, 3)
	eb:SetHeight(26)
	eb.varuzPlacing = false
end

-- Not typing: the input box is invisible and lets clicks through to the
-- tabs under it. The game's "IM" chat style keeps it on screen, faded to a
-- gray bar, which sat over the tab row.
local function quietEditBox(eb)
	local typing = eb:HasFocus()
	eb.varuzFading = true
	eb:SetAlpha(typing and 1 or 0)
	eb.varuzFading = false
	eb:EnableMouse(typing)
end

local function skinFrame(cf)
	if not cf or cf.varuzSkinned then return end
	cf.varuzSkinned = true
	local name = cf:GetName()
	-- The game's background and its corner pieces.
	for _, tex in ipairs(CHAT_FRAME_TEXTURES or { "Background", "TopLeftTexture", "BottomLeftTexture",
		"TopRightTexture", "BottomRightTexture", "LeftTexture", "RightTexture", "BottomTexture", "TopTexture" }) do
		local t = _G[name .. tex]
		if t and t.SetTexture then t:SetTexture(nil) end
	end
	cf.varuzPanel = flatPanel(cf, 4, 0.6)
	bury(_G[name .. "ButtonFrame"] or cf.buttonFrame)
	-- The input box: flat, one shade darker.
	local eb = _G[name .. "EditBox"] or cf.editBox
	if eb and not eb.varuzSkinned then
		eb.varuzSkinned = true
		for _, part in ipairs({ "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight" }) do
			local t = _G[eb:GetName() .. part] or eb[part]
			if t and t.SetTexture then t:SetTexture(nil) t:SetAlpha(0) end
		end
		local p = flatPanel(eb, -2, 0.85)
		p:SetPoint("TOPLEFT", 2, -2)
		p:SetPoint("BOTTOMRIGHT", -2, 2)
		eb.varuzPanel = p
		eb:SetFrameStrata("DIALOG")
		placeEditBox(cf, eb)
		-- The game re-anchors it now and then (chat style changes, docking).
		hooksecurefunc(eb, "SetPoint", function(self)
			if not self.varuzPlacing then placeEditBox(cf, self) end
		end)
		eb:HookScript("OnEditFocusGained", quietEditBox)
		eb:HookScript("OnEditFocusLost", quietEditBox)
		eb:HookScript("OnShow", quietEditBox)
		-- The game fades it back in on its own: keep it at 0 unless typing.
		hooksecurefunc(eb, "SetAlpha", function(self)
			if not self.varuzFading and not self:HasFocus() then quietEditBox(self) end
		end)
		quietEditBox(eb)
	end
	clamp(cf)
	hooksecurefunc(cf, "SetClampRectInsets", function(self)
		if not self.varuzClamping then clamp(self) end
	end)
	skinTab(cf)
end

local function skinAll()
	if not skinOn() then return end
	for i = 1, (NUM_CHAT_WINDOWS or 10) do skinFrame(_G["ChatFrame" .. i]) end
	if CHAT_FRAMES then
		for _, n in ipairs(CHAT_FRAMES) do skinFrame(_G[n]) end
	end
	for _, n in ipairs(BUTTONS) do bury(_G[n]) end
end

---------------------------------------------------------------------------
-- Short channel names
---------------------------------------------------------------------------
local SHORT = {
	general = "Gen", trade = "T", localdefense = "LD", worlddefense = "WD",
	lookingforgroup = "LFG", guildrecruitment = "GR", world = "W",
	guild = "G", officer = "O", party = "P", ["party leader"] = "PL",
	raid = "R", ["raid leader"] = "RL", ["raid warning"] = "RW",
	instance = "I", ["instance leader"] = "IL", battleground = "BG", ["battleground leader"] = "BL",
}

local function shortName(label)
	-- "2. Trade - City" -> "Trade"; "Guild" stays "Guild".
	local base = label:gsub("^%d+%.%s*", ""):gsub("%s+%-%s+.*$", "")
	local s = SHORT[base:lower()]
	if s then return s end
	return base -- a custom channel: its name, without the number
end

local function shorten(text)
	return (text:gsub("|Hchannel:([^|]+)|h%[([^%]]+)%]|h", function(link, label)
		return "|Hchannel:" .. link .. "|h[" .. shortName(label) .. "]|h"
	end))
end

local ORIG = {}
local WHISPER_STRINGS = {
	CHAT_WHISPER_GET = "« %s: ",
	CHAT_WHISPER_INFORM_GET = "» %s: ",
	CHAT_BN_WHISPER_GET = "« %s: ",
	CHAT_BN_WHISPER_INFORM_GET = "» %s: ",
}

local function applyWhisperStrings(on)
	for key, short in pairs(WHISPER_STRINGS) do
		if type(_G[key]) == "string" then
			if ORIG[key] == nil then ORIG[key] = _G[key] end
			_G[key] = on and short or ORIG[key]
		end
	end
end

local function hookAddMessage(cf)
	if not cf or cf.varuzShortHooked or not cf.AddMessage then return end
	-- The combat log window is left alone.
	if cf == ChatFrame2 or (COMBATLOG and cf == COMBATLOG) then return end
	cf.varuzShortHooked = true
	local orig = cf.AddMessage
	cf.AddMessage = function(self, text, ...)
		if shortOn() and type(text) == "string" and not isSecret(text) then
			local ok, out = pcall(shorten, text)
			if ok then text = out end
		end
		return orig(self, text, ...)
	end
end

local function hookAll()
	for i = 1, (NUM_CHAT_WINDOWS or 10) do hookAddMessage(_G["ChatFrame" .. i]) end
	if CHAT_FRAMES then
		for _, n in ipairs(CHAT_FRAMES) do hookAddMessage(_G[n]) end
	end
end

---------------------------------------------------------------------------
-- Whisper alerts
---------------------------------------------------------------------------
local WHISPER_EVENTS = { CHAT_MSG_WHISPER = "WHISPER", CHAT_MSG_BN_WHISPER = "BN_WHISPER" }

-- The chat windows that show whispers (usually just the main one).
local function whisperFrames()
	local list = {}
	for i = 1, (NUM_CHAT_WINDOWS or 10) do
		local cf = _G["ChatFrame" .. i]
		if cf and cf.messageTypeList then
			for _, t in ipairs(cf.messageTypeList) do
				if t == "WHISPER" then list[#list + 1] = cf break end
			end
		end
	end
	if #list == 0 and ChatFrame1 then list[1] = ChatFrame1 end
	return list
end

local function typing()
	local eb = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
	return eb and eb:IsShown() and eb:HasFocus() or false
end

local function clearOnClick(cf)
	local tab = tabOf(cf)
	if not tab or tab.varuzClickHooked then return end
	tab.varuzClickHooked = true
	tab:HookScript("OnClick", function()
		alerted[cf] = nil
		paintAllTabs()
	end)
end

local function onWhisper()
	if not whisperOn() then return end
	if FlashClientIcon then pcall(FlashClientIcon) end -- (only does anything while the game is in the background)
	if typing() then return end
	for _, cf in ipairs(whisperFrames()) do
		alerted[cf] = true
		clearOnClick(cf)
	end
	paintAllTabs()
end

local function seen()
	if not next(alerted) then return end
	wipe(alerted)
	paintAllTabs()
end

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------
if hooksecurefunc then
	if FCF_OpenTemporaryWindow then
		hooksecurefunc("FCF_OpenTemporaryWindow", function()
			C_Timer.After(0, function() skinAll() hookAll() end)
		end)
	end
	if FCFTab_UpdateColors then hooksecurefunc("FCFTab_UpdateColors", function() paintAllTabs() end) end
	if FCF_Tab_OnClick then hooksecurefunc("FCF_Tab_OnClick", function() C_Timer.After(0, paintAllTabs) end) end
	if FCFDock_SelectWindow then hooksecurefunc("FCFDock_SelectWindow", function() C_Timer.After(0, paintAllTabs) end) end
	if ChatEdit_ActivateChat then hooksecurefunc("ChatEdit_ActivateChat", seen) end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "UPDATE_CHAT_WINDOWS", "CHAT_MSG_WHISPER", "CHAT_MSG_BN_WHISPER" }) do
	pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
	if WHISPER_EVENTS[event] then onWhisper() return end
	skinAll()
	hookAll()
	applyWhisperStrings(shortOn())
	paintAllTabs()
end)

ns.OnFeatureChanged(function(key)
	if key == "chatShort" then applyWhisperStrings(shortOn()) end
	if key == "chatSkin" and skinOn() then skinAll() end
	if key == "chatWhisper" and not whisperOn() then seen() end
end)
