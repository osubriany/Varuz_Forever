-- Varuz Forever, group finder: the "Best groups" panel beside the game's finder.
--
-- Shows while you're looking through groups (ranked for you) or while your own group
-- is listed (applicants, ranked). The game's list stays as it is.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("GroupFinder window") -- timed under /varuz perf deep
local GF = ns.GroupFinder
local safe, isSecret = ns.safe, ns.isSecret

local FLAT = "Interface\\Buttons\\WHITE8X8"
local GOLD = { 1, 0.82, 0.2 }
local GREY, GREEN, YELLOW, RED = "|cff8a8f98", "|cff66e066", "|cffffd100", "|cffff6650"
local W, PAD, ROW_H, HEAD = 384, 8, 46, 28

local win = CreateFrame("Frame", "VaruzForeverGroupFinder", UIParent, "BackdropTemplate")
GF.win = win
win:SetSize(W, 428)
win:SetFrameStrata("HIGH")
win:SetClampedToScreen(true)
win:SetMovable(true)
win:EnableMouse(true)
win:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
win:SetBackdropColor(0.05, 0.05, 0.06, 0.95)
win:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.5)
win:Hide()

local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", PAD, -8)
local count = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
count:SetPoint("LEFT", title, "RIGHT", 8, 0)

---------------------------------------------------------------------------
-- Small flat buttons
---------------------------------------------------------------------------
local function tip(owner, head, ...)
	GameTooltip:SetOwner(owner, "ANCHOR_TOP")
	GameTooltip:SetText(head)
	for _, l in ipairs({ ... }) do GameTooltip:AddLine(l, 1, 1, 1, true) end
	GameTooltip:Show()
end
local function flatButton(parent, w, h, text)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(w, h)
	b:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
	b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.label:SetPoint("CENTER")
	b.label:SetText(text or "")
	function b:Paint(on)
		self.on = on
		if on then
			self:SetBackdropColor(0.22, 0.2, 0.1, 0.95)
			self:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.9)
			self.label:SetTextColor(1, 1, 1)
		else
			self:SetBackdropColor(0.1, 0.1, 0.12, 0.9)
			self:SetBackdropBorderColor(0.3, 0.3, 0.35, 0.8)
			self.label:SetTextColor(0.75, 0.77, 0.8)
		end
	end
	function b:Fit(extra) self:SetWidth(math.ceil(self.label:GetStringWidth()) + (extra or 14)) end
	b:SetScript("OnEnter", function(self)
		self:SetBackdropColor(0.18, 0.18, 0.2, 0.95)
		if self.Tip then self:Tip() end
	end)
	b:SetScript("OnLeave", function(self) GameTooltip:Hide() self:Paint(self.on) end)
	b:Paint(false)
	return b
end

---------------------------------------------------------------------------
-- Where it sits: where you dragged it, else right of the finder, past whatever else
-- is docked there. Worked out once as the panel opens, then left alone: the windows
-- beside it (RaiderIO's changes with whoever you point at) mustn't move it.
---------------------------------------------------------------------------
local function visible(f) return f and f.IsVisible and f:IsVisible() and f or nil end
local function dock()
	win:ClearAllPoints()
	local at = GF.DB().pos
	if at then win:SetPoint("TOPLEFT", PVEFrame, "TOPLEFT", at[1], at[2]) return end
	local gap = 4
	local edge = PVEFrame:GetRight()
	if edge then
		local s = PVEFrame:GetEffectiveScale()
		for _, f in ipairs({ visible(_G.PremadeGroupsFilterDialog) or false, visible(_G.RaiderIO_ProfileTooltip) or false }) do
			local right = f and f:GetRight()
			if right and not isSecret(right) then gap = math.max(gap, (right * f:GetEffectiveScale() - edge * s) / win:GetEffectiveScale() + 4) end
		end
	end
	win:SetPoint("TOPLEFT", PVEFrame, "TOPRIGHT", gap, 0)
end
win:RegisterForDrag("LeftButton")
win:SetScript("OnDragStart", function(self) self:StartMoving() end)
win:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing()
	local x, y, px, py = self:GetLeft(), self:GetTop(), PVEFrame:GetLeft(), PVEFrame:GetTop()
	if x and y and px and py then
		local s = PVEFrame:GetEffectiveScale() / self:GetEffectiveScale()
		GF.DB().pos = { x - px * s, y - py * s }
	end
	dock()
end)

local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 2, 2)
local sortBtn = flatButton(win, 92, 18, "")
sortBtn:SetPoint("TOPRIGHT", -30, -6)

-- closed: a small tab on the finder brings it back
local tab = flatButton(UIParent, 86, 20, "Best groups")
tab:SetFrameStrata("HIGH")
tab:Hide()
function tab:Tip() tip(self, "Best groups", "Show Varuz's ranked list of groups.") end

---------------------------------------------------------------------------
-- What you're after, and at what level
---------------------------------------------------------------------------
local goals = {}
local GOAL_TIP = {
	gear = "Dungeons and groups with the best loot for you come first, at a key level you can realistically get into with your item level and past keys.",
	score = "Dungeons and groups that would raise your Mythic+ score the most come first. It goes by your best key in each dungeon and aims a step or two higher, never past what your item level and highest timed key can back up.",
	quick = "Ranks groups mostly by how close they are to starting and how recently they were listed.",
}
for i, k in ipairs(GF.GOALS) do
	local b = flatButton(win, 74, 20, GF.GOAL_NAME[k])
	b:SetPoint("TOPLEFT", PAD + (i - 1) * 77, -HEAD)
	function b:Tip() tip(self, "I'm after: " .. GF.GOAL_NAME[k]:lower(), GOAL_TIP[k]) end
	b:SetScript("OnClick", function() GF.SetGoal(k) GF.Refresh("rank") end)
	goals[k] = b
end
local level = flatButton(win, 124, 20, "")
level:SetPoint("TOPRIGHT", -PAD, -HEAD)
level:RegisterForClicks("LeftButtonUp", "RightButtonUp")

-- the eight best things to go for: dungeons (click to look for only those) or raid bosses
local tiles = {}
for i = 1, 8 do
	local t = flatButton(win, 89, 32, "")
	t:SetPoint("TOPLEFT", PAD + ((i - 1) % 4) * 93, -(HEAD + 26 + math.floor((i - 1) / 4) * 35))
	t.label:ClearAllPoints()
	t.label:SetPoint("TOPLEFT", 5, -4)
	t.label:SetPoint("TOPRIGHT", -5, -4)
	t.label:SetJustifyH("LEFT")
	t.label:SetWordWrap(false)
	t.gain = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	t.gain:SetPoint("BOTTOMLEFT", 5, 4)
	t.mine = t:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	t.mine:SetPoint("BOTTOMRIGHT", -5, 4)
	t.star = t:CreateTexture(nil, "ARTWORK")
	t.star:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
	t.star:SetPoint("TOPLEFT", 1, -1)
	t.star:SetPoint("BOTTOMLEFT", 1, 1)
	t.star:SetWidth(2)
	tiles[i] = t
end
local TILES_END = HEAD + 26 + 2 * 35

local chips = {}
for i, f in ipairs(GF.FILTERS) do
	local c = flatButton(win, 60, 18, f.label)
	c:Fit()
	function c:Tip() tip(self, f.label, f.tip) end
	c:SetScript("OnClick", function() GF.DB()[f.key] = not GF.FilterOn(f) GF.Refresh("rank") end)
	c.f = f
	chips[i] = c
end
local clear = flatButton(win, 60, 18, "All dungeons")
clear:Fit()
function clear:Tip() tip(self, "Look for every dungeon again") end
clear:SetScript("OnClick", function() GF.ClearPicks() GF.Refresh("rank") end)

-- which key levels to search for: in the panel, and right above the game's search box
local range = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
range:SetJustifyH("LEFT")
range:SetWordWrap(false)
local hint = CreateFrame("Frame", nil, win)
hint:SetSize(110, 16)
hint:EnableMouse(true)
hint.text = hint:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
hint.text:SetPoint("RIGHT")
hint:SetScript("OnEnter", function(self)
	tip(self, "Levels to search for", "Type this in the search box and press Enter. The game then only finds groups with those key levels in their title.",
		"It follows Gear or Score, your item level, your best keys and the dungeons you picked.")
end)
hint:SetScript("OnLeave", function() GameTooltip:Hide() end)
hint:Hide()
local function showRange(on, y)
	local box = LFGListFrame and LFGListFrame.SearchPanel and LFGListFrame.SearchPanel.FilterButton
	local text, why
	if on then text, why = GF.SearchRange() end
	range:SetShown(text ~= nil)
	hint:SetShown(text ~= nil and box ~= nil)
	if not text then return false end
	range:ClearAllPoints()
	range:SetPoint("TOPLEFT", PAD + 1, -y)
	range:SetPoint("RIGHT", win, "RIGHT", -PAD, 0)
	range:SetText("Type " .. YELLOW .. text .. "|r in the game's search box: " .. GREY .. why .. "|r")
	if box then
		hint.text:SetText("Search: " .. text)
		hint:ClearAllPoints()
		hint:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", 0, 3)
	end
	return true
end

local status = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
status:SetPoint("BOTTOMLEFT", PAD, 7)
status:SetPoint("BOTTOMRIGHT", -PAD, 7)
status:SetJustifyH("LEFT")
status:SetWordWrap(false)

-- the game's own refresh button glows after picking dungeons: only it can search
local glow = CreateFrame("Frame", nil, win)
glow:EnableMouse(false)
glow.edges = ns.newEdges(glow, "OVERLAY")
for _, e in ipairs(glow.edges) do e:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1) end
ns.placeEdges(glow.edges, glow, 0, 2)
glow:Hide()
local function glowOn(on)
	local b = LFGListFrame and LFGListFrame.SearchPanel and LFGListFrame.SearchPanel.RefreshButton
	if on and b then
		glow:ClearAllPoints()
		glow:SetAllPoints(b)
		glow:Show()
	else glow:Hide() end
end

---------------------------------------------------------------------------
-- The rows
---------------------------------------------------------------------------
local list = CreateFrame("Frame", nil, win)
list:SetPoint("BOTTOMRIGHT", -PAD, 24)
list:EnableMouseWheel(true)
local empty = list:CreateFontString(nil, "OVERLAY", "GameFontDisable")
empty:SetPoint("TOP", 0, -40)
empty:SetWidth(W - 60)
local thumb = list:CreateTexture(nil, "OVERLAY")
thumb:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.5)
thumb:SetWidth(2)

local rows, data, offset, applicants = {}, {}, 0, false
local said, saidUntil -- a message in the status line for a few seconds
local function say(text)
	said, saidUntil = text, GetTime() + 6
	status:SetText(text)
end

local ROLE_LETTER = { TANK = "T", HEALER = "H", DAMAGER = "D" }
local function classColor(class)
	local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if c then return c.r, c.g, c.b end
	return 0.55, 0.57, 0.6
end
local function matchColor(v)
	if v >= 75 then return 0.4, 0.88, 0.4 elseif v >= 50 then return 1, 0.82, 0.2 end
	return 0.6, 0.62, 0.66
end
local function ago(sec)
	if sec < 60 then return "new" elseif sec < 3600 then return ("%dm"):format(sec / 60) end
	return ("%dh"):format(sec / 3600)
end
local function clock(sec) sec = math.max(0, math.floor(sec)) return ("%d:%02d"):format(math.floor(sec / 60), sec % 60) end

local function rowTip(self)
	local g = self.g
	if not g then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if g.applicant then
		for _, w in ipairs(g.who) do
			local r, gr, b = classColor(w.class)
			GameTooltip:AddLine((w.name or "?") .. "  " .. GREY .. (GF.ROLE_NAME[w.role or ""] or "") .. "|r", r, gr, b)
		end
		if g.comment ~= nil then pcall(GameTooltip.AddLine, GameTooltip, g.comment, 0.8, 0.8, 0.8, true) end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Match " .. g.match, 1, 0.82, 0.2)
		for _, l in ipairs(g.why) do GameTooltip:AddLine(l, 1, 1, 1, true) end
		GameTooltip:Show()
		return
	end
	-- the game's own lines first (members, bosses killed, voice...)
	if not (LFGListUtil_SetSearchEntryTooltip and pcall(LFGListUtil_SetSearchEntryTooltip, GameTooltip, g.id)) then
		GameTooltip:ClearLines()
		GameTooltip:AddLine(g.act.full, 1, 0.82, 0.2)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddDoubleLine("Match for you", g.match .. " / 100", 1, 0.82, 0.2, matchColor(g.match))
	for _, p in ipairs(g.parts) do
		GameTooltip:AddDoubleLine(p.label .. ": " .. GREY .. p.text .. "|r", ("%d / %d"):format(p.points, p.weight), 1, 1, 1, matchColor(p.share * 100))
	end
	for _, n in ipairs(g.notes) do GameTooltip:AddDoubleLine(n.text, ("%+d"):format(n.points), n.points > 0 and 0.4 or 1, n.points > 0 and 0.88 or 0.4, n.points > 0 and 0.4 or 0.31, 1, 1, 1) end
	local best = g.loot and g.loot.best
	if best then GameTooltip:AddLine("Best drop for you: " .. (best.link or "?"), 1, 1, 1, true) end
	for i, b in ipairs(g.bosses or {}) do
		if i > 3 or b.avg <= 0 then break end
		GameTooltip:AddLine(("%s%s|r%s"):format(YELLOW, b.boss or "?", b.best and (": " .. (b.best.link or "")) or ""), 1, 1, 1, true)
	end
	if g.declined then GameTooltip:AddLine("They turned you down, or your sign-up ran out.", 1, 0.4, 0.31, true) end
	GameTooltip:AddLine(GREY .. "Double-click: sign up. Shift-double-click: sign up with a note. Right-click: more.|r", 1, 1, 1, true)
	GameTooltip:Show()
end

local function signUp(g, note)
	local got, why = GF.SignUp(g, note)
	if got == "applied" then
		C_Timer.After(2.5, function()
			if win:IsShown() and not GF.Took(g.id) then say(YELLOW .. "The game didn't take that sign-up. Try the group in its own list.|r") end
		end)
	elseif got == "swapped" then say(YELLOW .. "Dropped your oldest sign-up. Click again to sign up here.|r")
	elseif why then say(RED .. why .. "|r") end
end
GF.ClickSignUp = signUp

local function menu(row)
	local g = row.g
	if not (g and MenuUtil and MenuUtil.CreateContextMenu) or g.applicant then return end
	MenuUtil.CreateContextMenu(row, function(_, root)
		root:CreateTitle(g.act.full)
		if g.applied then root:CreateButton("Cancel sign-up", function() GF.Cancel(g) end)
		else
			root:CreateButton("Sign up", function() signUp(g) end)
			root:CreateButton("Sign up with a note", function() signUp(g, true) end)
		end
		local whisper = root:CreateButton("Whisper the leader", function()
			if ChatFrameUtil and ChatFrameUtil.SendTell then ChatFrameUtil.SendTell(g.leader) end
		end)
		if not g.leader then whisper:SetEnabled(false) end
		if g.guid then root:CreateButton("Hide this group", function() GF.hidden[g.guid] = true GF.Refresh("rank") end) end
	end)
end

local function newRow(i)
	local r = CreateFrame("Button", nil, list)
	r:SetHeight(ROW_H - 2)
	r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
	r:SetPoint("TOPRIGHT", -5, -(i - 1) * ROW_H)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAllPoints()
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.06)
	r.bar = r:CreateTexture(nil, "ARTWORK")
	r.bar:SetPoint("TOPLEFT")
	r.bar:SetPoint("BOTTOMLEFT")
	r.bar:SetWidth(2)
	r.match = r:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	r.match:SetPoint("LEFT", 4, 0)
	r.match:SetWidth(32)
	r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	r.name:SetPoint("TOPLEFT", 40, -5)
	r.name:SetJustifyH("LEFT")
	r.name:SetWordWrap(false)
	r.sub = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	r.sub:SetPoint("BOTTOMLEFT", 40, 6)
	r.sub:SetJustifyH("LEFT")
	r.sub:SetWordWrap(false)
	r.sub:SetWidth(W - 2 * PAD - 5 - 40 - 72 - 6)
	r.up = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	r.up:SetPoint("BOTTOM", r, "BOTTOMRIGHT", -36, 5)
	r.party = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.party:SetPoint("TOPRIGHT", -76, -6)
	r.slots = {}
	for s = 1, 5 do
		local q = {}
		q.tex = r:CreateTexture(nil, "ARTWORK")
		q.tex:SetSize(13, 13)
		q.tex:SetPoint("TOPRIGHT", -76 - (5 - s) * 15, -5)
		q.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		q.text:SetPoint("CENTER", q.tex, "CENTER", 0, 0)
		r.slots[s] = q
	end
	r.act = flatButton(r, 66, 20, "Sign up")
	r.act:SetPoint("TOPRIGHT", -3, -3)
	r.no = flatButton(r, 66, 17, "Decline")
	r.no:SetPoint("BOTTOMRIGHT", -3, 3)
	r.act:SetScript("OnClick", function()
		local g = r.g
		if not g then return end
		if g.applicant then
			local why = GF.Invite(g)
			if why then say(YELLOW .. why .. "|r") end
		elseif g.applied then GF.Cancel(g)
		else signUp(g, IsShiftKeyDown()) end
	end)
	function r.act:Tip() rowTip(r) end
	r.no:SetScript("OnClick", function()
		if r.g and r.g.applicant then
			local why = GF.Decline(r.g)
			if why then say(YELLOW .. why .. "|r") end
		end
	end)
	r:SetScript("OnEnter", rowTip)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	r:SetScript("OnClick", function(self, button) if button == "RightButton" then menu(self) end end)
	r:SetScript("OnDoubleClick", function(self, button)
		if button == "LeftButton" and self.g and not self.g.applicant and not self.g.applied then signUp(self.g, IsShiftKeyDown()) end
	end)
	rows[i] = r
	return r
end

local function squares(r, who, max, want)
	-- a square per place: class-coloured when taken, dark when free
	local at = {}
	for _, w in ipairs(who) do at[#at + 1] = { w.class, ROLE_LETTER[w.role] or "D" } end
	if want then
		for _, k in ipairs({ { "TANK", want[1] }, { "HEALER", want[2] }, { "DAMAGER", want[3] } }) do
			for _ = 1, k[2] or 0 do if #at < max then at[#at + 1] = { nil, ROLE_LETTER[k[1]] } end end
		end
	end
	for s = 1, 5 do
		local q, w = r.slots[s], at[s - (5 - math.min(5, #at))]
		q.tex:SetShown(w ~= nil)
		q.text:SetShown(w ~= nil)
		if w then
			q.text:SetText(w[2])
			if w[1] then
				q.tex:SetColorTexture(classColor(w[1]))
				q.text:SetTextColor(0, 0, 0)
			else
				q.tex:SetColorTexture(0.16, 0.17, 0.19, 1)
				q.text:SetTextColor(0.45, 0.47, 0.5)
			end
		end
	end
	return math.min(5, #at)
end

local function subText(g)
	local bits = {}
	bits[#bits + 1] = g.act.cat == GF.RAID and g.act.full or g.act.name
	if g.act.cat == GF.RAID and #(g.killed or {}) > 0 then bits[#bits + 1] = #g.killed .. " dead" end
	bits[#bits + 1] = ago(GF.Age(g))
	if g.act.mplus and g.leaderScore > 0 then
		bits[#bits + 1] = "leader " .. g.leaderScore .. (g.leaderKey and (" (+" .. g.leaderKey .. ")") or "")
	elseif g.progress then bits[#bits + 1] = g.progress end
	return table.concat(bits, "  ·  ")
end
local function paintRow(r, g, i)
	r.g = g
	local mr, mg, mb = matchColor(g.match)
	r.match:SetText(tostring(g.match))
	r.match:SetTextColor(mr, mg, mb)
	r.bar:SetColorTexture(mr, mg, mb, 0.9)
	r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.035 or 0.015)
	r:SetAlpha(1)
	r.no:SetShown(g.applicant and true or false)
	r.party:Hide()
	local n
	if g.applicant then
		n = squares(r, g.who, 5)
		local w = g.who[1] or {}
		r.name:SetText((w.name and w.name:match("^[^%-]+") or "?") .. (g.n > 1 and (GREY .. "  +" .. (g.n - 1) .. "|r") or ""))
		r.name:SetTextColor(classColor(w.class))
		r.sub:SetText(("item level %d%s"):format(g.ilvl, g.act.mplus and ("  ·  score " .. g.score .. (g.key and ("  ·  +" .. g.key .. " here") or "")) or ""))
		r.up:SetText("")
		r.act.label:SetText(g.status == "invited" and "Invited" or "Invite")
		r.act:Paint(g.fits and g.status ~= "invited")
		r.act:SetEnabled(g.status ~= "invited")
		if g.status == "invited" then r.bg:SetColorTexture(0.2, 0.7, 0.3, 0.12) end
	else
		if g.who then n = squares(r, g.who, g.act.max, { g.leftT, g.leftH, g.leftD })
		else
			n = squares(r, {}, 0)
			r.party:SetText(("%d/%d/%d  %s%d of %d|r"):format(g.tanks, g.healers, g.dps, GREY, g.n, g.act.max))
			r.party:Show()
		end
		-- (the title is locked by the game: shown, never read)
		if g.censored or g.title == nil then r.name:SetText(GREY .. "(title hidden by the game)|r")
		elseif not pcall(r.name.SetText, r.name, g.title) then r.name:SetText(g.act.name) end
		if g.declined then r.name:SetTextColor(0.6, 0.4, 0.4) elseif g.new then r.name:SetTextColor(0.55, 0.85, 1) else r.name:SetTextColor(1, 1, 1) end
		r.sub:SetText(subText(g))
		if g.upsLeft and g.upsLeft > 0 then
			r.up:SetText(("+%.2f%%"):format(g.up))
			r.up:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
		else r.up:SetText("") end
		r.act:SetEnabled(true)
		if g.status == "invited" then r.act.label:SetText("Invited!") r.act:Paint(true)
		elseif g.applied then r.act.label:SetText(g.expires and clock(g.expires - GetTime()) .. " x" or "Cancel") r.act:Paint(false)
		else r.act.label:SetText(g.declined and "Try again" or GF.full and "Swap" or "Sign up") r.act:Paint(not g.declined and i == 1 and g.match >= 50) end
		if g.applied then r.bg:SetColorTexture(0.2, 0.7, 0.3, 0.12) elseif g.declined then r:SetAlpha(0.55) end
	end
	local right = g.who and (76 + n * 15 + 6) or 76 + 92
	r.name:SetWidth(W - 2 * PAD - 5 - 40 - right)
	r:Show()
end

local function fitCount() return math.max(1, math.floor((list:GetHeight() + 2) / ROW_H)) end
local function drawRows()
	local fit = fitCount()
	offset = math.max(0, math.min(offset, #data - fit))
	for i = 1, math.max(fit, #rows) do
		local g = i <= fit and data[i + offset] or nil
		local r = rows[i] or (g and newRow(i))
		if g then paintRow(r, g, i + offset) elseif r then r.g = nil r:Hide() end
	end
	local more = #data > fit
	thumb:SetShown(more)
	if more then
		local h = list:GetHeight()
		local size = math.max(16, h * fit / #data)
		thumb:SetHeight(size)
		thumb:ClearAllPoints()
		thumb:SetPoint("TOPRIGHT", 0, -(h - size) * offset / (#data - fit))
	end
end
list:SetScript("OnMouseWheel", function(_, d) offset = offset - d drawRows() end)

---------------------------------------------------------------------------
-- Putting it together
---------------------------------------------------------------------------
local function short(name)
	name = name:gsub("^The ", ""):gsub("^Temple of ", "")
	return name
end
local function drawTiles(cat)
	local L = ns.GearAdvisor and ns.GearAdvisor.Loot
	local picks, goal = GF.Picks(), GF.DB().goal
	local raid = cat == GF.RAID
	local src = raid and GF.RaidBosses() or cat == GF.DUNGEON and GF.Targets() or {}
	for i, t in ipairs(tiles) do
		local d = src[i]
		t.d = d
		t:SetShown(d ~= nil)
		if d then
			local w = d.worth
			local byScore = goal == "score" and not raid
			t.label:SetText(GREY .. i .. "|r " .. short(d.name))
			t.gain:SetText(d.dead and (GREY .. "killed|r") or w and w.ups > 0 and ("+%.2f%%"):format(w.avg) or GREY .. (w and "no upgrades" or "") .. "|r")
			t.gain:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
			if byScore then t.gain:SetText((d.gain or 0) > 0 and "+" .. d.gain .. " pts" or GREY .. "no gain|r") end
			t.mine:SetText(raid and (w and w.ups > 0 and not d.dead and (w.ups .. " up") or "") or (d.level or 0) > 0 and ((d.timed and "|cffffffff" or GREY) .. "+" .. d.level .. "|r") or "-")
			if byScore and d.aim then t.mine:SetText("try +" .. d.aim) end
			t.star:SetShown(i <= 2 and not d.dead and (byScore and (d.gain or 0) > 0 or not byScore and w and w.ups > 0 or false))
			t:Paint(not raid and picks[d.id] or false)
			function t:Tip()
				local lines = {}
				if w and w.ups > 0 then
					lines[#lines + 1] = ("%d upgrades for you; an average drop is worth +%.2f%%."):format(w.ups, w.avg)
					if w.best then lines[#lines + 1] = "Best drop: " .. (w.best.link or "?") end
				elseif w then lines[#lines + 1] = "Nothing here is an upgrade for you." end
				if raid then
					if d.dead then lines[#lines + 1] = "You've killed it this week." end
					lines[#lines + 1] = GREY .. "Click: open it in the Adventure Guide.|r"
				else
					lines[#lines + 1] = (d.level or 0) > 0 and ("Your best key here: +%d%s."):format(d.level, d.timed and "" or ", over time") or "You haven't done a key here this season."
					if d.aim then lines[#lines + 1] = (d.gain or 0) > 0 and ("Realistic next key: +%d. Timing it adds about %d points."):format(d.aim, d.gain) or ("A realistic key here (+%d) wouldn't raise your score."):format(d.aim) end
					local levels = GF.DungeonRange(d)
					if levels then lines[#lines + 1] = "Search for " .. YELLOW .. levels .. "|r here." end
					lines[#lines + 1] = GREY .. "Click: look for this dungeon (pick as many as you like). Right-click: Adventure Guide.|r"
				end
				tip(self, d.name, unpack(lines))
			end
			t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			t:SetScript("OnClick", function(_, button)
				if raid or button == "RightButton" then
					if w and L then L.OpenGuide(w.job, w.enc) end
				else
					GF.TogglePick(d.id)
					GF.Refresh("rank")
				end
			end)
		end
	end
	return math.ceil(math.min(#src, 8) / 4)
end

-- "Loot at +10" / "Loot: Heroic": GearAdvisor's own setting
local function levelText(cat)
	local L = ns.GearAdvisor and ns.GearAdvisor.Loot
	if not L or not ns.GearAdvisor.Profile() then return nil end
	local s = L.Settings()
	if cat == GF.RAID then return "Loot: " .. (L.DIFF_NAME[s.raid] or "raid off") end
	return (GF.DB().autoKey ~= false and "Auto: " or "Loot: ") .. ((s.key or -1) < 0 and "keys off" or s.key == 0 and "Mythic 0" or "+" .. s.key .. " key")
end
level:SetScript("OnClick", function(_, button)
	local L = ns.GearAdvisor and ns.GearAdvisor.Loot
	if not L then return end
	local raid = GF.Category() == GF.RAID
	local steps, now = raid and L.RAID_DIFFS or L.KEYS, L.Settings()[raid and "raid" or "key"]
	if not raid and IsShiftKeyDown() then
		GF.DB().autoKey, GF.DB().autoSet = nil, nil
		if (now or -1) < 0 then L.Set("key", 2) end
		GF.Refresh("all")
		return
	end
	if not raid then GF.DB().autoKey = false end
	local at = 0
	for i, v in ipairs(steps) do if v == now then at = i end end
	at = (at + (button == "RightButton" and -2 or 0)) % #steps + 1
	L.Set(raid and "raid" or "key", steps[at])
	GF.Refresh("all")
end)
function level:Tip()
	tip(self, "Which loot to compare", "The key level (or raid difficulty) the upgrades are worked out for. It's the same setting as in GearAdvisor.",
		"The game doesn't let addons read the key level in a group's title, so check the title.", ("Auto follows what's realistic for you: about +%d, from item level %d and your highest timed key (%s)."):format(GF.me.reach, GF.me.ilvl, (GF.me.high or 0) > 0 and "+" .. GF.me.high or "none yet"),
		GREY .. "Click: next. Right-click: back. Shift-click: auto.|r")
end
sortBtn:SetScript("OnClick", function()
	local db = GF.DB()
	local at = 1
	for i, k in ipairs(GF.SORTS) do if k == db.sort then at = i end end
	db.sort = GF.SORTS[at % #GF.SORTS + 1]
	GF.Refresh("rank")
end)
function sortBtn:Tip() tip(self, "Order", "Click to change: best match, newest, leader score, fullest. Your sign-ups stay on top.") end

local function layout(cat)
	local y
	for _, b in pairs(goals) do b:SetShown(not applicants) end
	sortBtn:SetShown(not applicants)
	local lt = not applicants and (cat == GF.DUNGEON or cat == GF.RAID) and levelText(cat)
	level:SetShown(lt and true or false)
	if lt then level.label:SetText(lt) end
	if applicants then
		for _, t in ipairs(tiles) do t:Hide() end
		for _, c in ipairs(chips) do c:Hide() end
		clear:Hide()
		showRange(false)
		y = HEAD
	else
		local db = GF.DB()
		for k, b in pairs(goals) do b:Paint(db.goal == k) end
		sortBtn.label:SetText(GF.SORT_NAME[db.sort] or "Best match")
		local tileRows = drawTiles(cat)
		y = TILES_END - (2 - tileRows) * 35 + 1
		if showRange(cat == GF.DUNGEON, y + 1) then y = y + 18 end
		local x = PAD
		local function put(c)
			local w = c:GetWidth()
			if x + w > W - PAD then x, y = PAD, y + 21 end
			c:ClearAllPoints()
			c:SetPoint("TOPLEFT", x, -y)
			c:Show()
			x = x + w + 4
		end
		for _, c in ipairs(chips) do
			local f = c.f
			if (f.raid and cat ~= GF.RAID) or (f.dungeon and cat ~= GF.DUNGEON) then c:Hide()
			else c:Paint(GF.FilterOn(f)) put(c) end
		end
		if cat == GF.DUNGEON and next(GF.Picks()) then put(clear) else clear:Hide() end
		y = y + 24
	end
	list:SetPoint("TOPLEFT", PAD, -y)
	-- (set outright: the size of a frame between two points can lag a frame behind)
	list:SetHeight(math.max(ROW_H, win:GetHeight() - y - 24))
end

local function statusLine()
	if said and GetTime() < saidUntil then return end
	said = nil
	local text
	if GF.blocked then text = ""
	elseif applicants then text = "Best applicants first. Point at one to see why."
	elseif GF.stale then text = YELLOW .. "Press the game's refresh button to search with your dungeon picks.|r"
	else text = GF.LootNote() or "Double-click a group to sign up. Point at one to see why it's ranked there." end
	status:SetText(text)
end

local function draw(keep)
	local cat = GF.Category()
	GF.full = GF.AppsFull()
	if applicants then
		data = GF.Applicants()
		title:SetText("Applicants")
		count:SetText(#data > 0 and tostring(#data) or "")
	else
		data = GF.Rank(keep)
		title:SetText("Best groups")
		count:SetText(GF.Found() > 0 and ("%d of %d"):format(#data, GF.Found()) or "")
	end
	layout(cat)
	local why
	if GF.blocked then why = "The game hides groups from addons during a boss fight or a key. They'll be back after it."
	elseif #data == 0 then
		why = applicants and "Nobody has signed up yet." or GF.Found() > 0 and "None of these groups pass your filters.\nTurn one off, or refresh the search." or "No groups found yet."
	end
	empty:SetText(why or "")
	empty:SetShown(why ~= nil)
	drawRows()
	statusLine()
	glowOn(not applicants and GF.stale)
end

-- "all": read the groups again; "rank": only score and filter again;
-- "soft": something changed by itself, so nothing moves while you point at the list
local queued
local function run()
	local how = queued
	queued = nil
	if not win:IsShown() then return end
	local pointing = how == "soft" and list:IsMouseOver()
	if how == "all" or how == "search" then GF.Reload(how == "search") end
	draw(pointing)
	win.settle = pointing or nil -- sorted properly once the mouse leaves
end
local RANKS = { soft = 1, rank = 2, all = 3, search = 4 }
function GF.Refresh(how)
	if queued then
		if RANKS[how] > RANKS[queued] then queued = how end
		return
	end
	queued = how
	C_Timer.After(how == "soft" and 0.3 or 0, run)
end

local since, applicantsAt = 0, nil
win:SetScript("OnUpdate", function(self, elapsed)
	since = since + elapsed
	if since < 1 then return end
	since = 0
	statusLine()
	if self.settle and not list:IsMouseOver() then GF.Refresh("soft") return end
	for _, r in ipairs(rows) do
		local g = r:IsShown() and r.g
		if g and not g.applicant then
			r.sub:SetText(subText(g))
			if g.applied and g.expires and g.status ~= "invited" then r.act.label:SetText(clock(g.expires - GetTime()) .. " x") end
		end
	end
end)

---------------------------------------------------------------------------
-- When to show
---------------------------------------------------------------------------
local function wanted()
	if not (GF.On() and LFGListFrame and PVEFrame) then return nil end
	if visible(LFGListFrame.ApplicationViewer) then return "applicants" end
	if visible(LFGListFrame.SearchPanel) then return "groups" end
	return nil
end
local function update()
	local what = wanted()
	local closed = GF.On() and GF.DB().closed
	tab:SetShown(what ~= nil and closed and true or false)
	if what and closed then
		tab:ClearAllPoints()
		tab:SetPoint("BOTTOMRIGHT", PVEFrame, "TOPRIGHT", -30, 2)
	end
	if not what or closed then win:Hide() return end
	local isApps = what == "applicants"
	if win:IsShown() and applicants == isApps then return end
	applicants, offset = isApps, 0
	win:SetHeight(math.max(580, PVEFrame:GetHeight())) -- taller than the finder, to fit about eight groups
	win:SetScale(PVEFrame:GetScale() or 1)
	if not win:IsShown() then dock() end
	win:Show()
	local L = ns.GearAdvisor and ns.GearAdvisor.Loot
	if L and not isApps then safe(L.Request) end
	GF.Refresh("all")
end
GF.UpdateWindow = update
close:SetScript("OnClick", function() GF.DB().closed = true update() end)
tab:SetScript("OnClick", function() GF.DB().closed = nil GameTooltip:Hide() update() end)

local function soon() C_Timer.After(0, update) end
local hooked
local function hook()
	if hooked or not (LFGListFrame and PVEFrame and LFGListFrame.SearchPanel and LFGListFrame.ApplicationViewer) then return end
	hooked = true
	for _, f in ipairs({ PVEFrame, LFGListFrame, LFGListFrame.SearchPanel, LFGListFrame.ApplicationViewer }) do
		f:HookScript("OnShow", soon)
		f:HookScript("OnHide", soon)
	end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_FAILED", "LFG_LIST_SEARCH_RESULT_UPDATED",
	"LFG_LIST_APPLICATION_STATUS_UPDATED", "LFG_LIST_APPLICANT_LIST_UPDATED", "LFG_LIST_APPLICANT_UPDATED", "GROUP_ROSTER_UPDATE", "LFG_ROLE_UPDATE",
	"PLAYER_SPECIALIZATION_CHANGED", "CHALLENGE_MODE_MAPS_UPDATE", "UPDATE_INSTANCE_INFO" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, id)
	if event == "PLAYER_LOGIN" or event == "ADDON_LOADED" then
		if not hooked then hook() end
		return
	end
	if not win:IsShown() then
		if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then GF.stale = false end
		return
	end
	if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
		GF.stale = false
		offset = 0
		GF.Refresh("search")
	elseif event == "LFG_LIST_SEARCH_RESULT_UPDATED" or event == "LFG_LIST_APPLICATION_STATUS_UPDATED" then
		if applicants or isSecret(id) then return end
		C_Timer.After(0, function() GF.Update(id) GF.Refresh("soft") end)
	elseif event == "LFG_LIST_APPLICANT_LIST_UPDATED" or event == "LFG_LIST_APPLICANT_UPDATED" then
		if applicants then GF.Refresh("soft") end
	elseif event ~= "PLAYER_SPECIALIZATION_CHANGED" or id == "player" then
		GF.Refresh("all")
	end
end)
-- ask for your season bests and raid saves; they arrive with the events above
win:SetScript("OnShow", function()
	if C_MythicPlus and C_MythicPlus.RequestMapInfo then safe(C_MythicPlus.RequestMapInfo) end
	if RequestRaidInfo then safe(RequestRaidInfo) end
end)
win:SetScript("OnHide", function() glow:Hide() GF.stale = false end)

-- GearAdvisor finished working out the loot: rank again
if ns.GearAdvisor then
	local before = ns.GearAdvisor.OnLootReady
	ns.GearAdvisor.OnLootReady = function(...)
		if before then before(...) end
		if win:IsShown() and not applicants then GF.Refresh("all") end
	end
end
ns.OnFeatureChanged(function(key) if key == "groupFinder" then update() end end)

-- /varuz groups: open the finder with the panel; reset: back beside the finder
function GF.Command(reset)
	local db = GF.DB()
	db.closed = nil
	if reset then db.pos = nil end
	if InCombatLockdown() then print((ns.P or "") .. "the group finder can't be opened in combat.") return end
	if not GF.On() then print((ns.P or "") .. "Best groups is turned off in /varuz (Groups).") return end
	if PVEFrame_ShowFrame then safe(PVEFrame_ShowFrame, "GroupFinderFrame", LFGListPVEStub) end
	update()
	if reset and win:IsShown() then dock() end
end
