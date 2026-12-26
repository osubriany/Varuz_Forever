-- Varuz Forever: tank route: the panel, its optional small in-fight strip, and the
-- route picker (/varuz route).
--
--   +--------------------------------------------+
--   | Kings' Rest   My route         Pull 3 of 14 |
--   |  map: gold = this pull   | this pull        |
--   |       blue = next pull   | interrupts       |
--   |       arrow between them | next pull        |
--   |  count now -> after      ends at 100.4%     |
--   |  [Back] [Next]                    [Routes]  |
--   +--------------------------------------------+
-- The arrow points along the map. The game hides where you stand and face in
-- a dungeon, so nothing here can turn with you.

local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("TankRoute")
local TR = ns.TankRoute
local safe, isSecret = ns.safe, ns.isSecret

local FLAT = "Interface\\Buttons\\WHITE8X8"
local ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local GOLD, BLUE, GREEN, GREY, DARK = { 1, 0.82, 0.2 }, { 0.45, 0.75, 1 }, { 0.35, 0.65, 0.35 }, { 0.62, 0.62, 0.65 }, { 0.33, 0.33, 0.35 }
local MAPW, MAPH, FULLW, FULLH, TILE = 300, 198, 840, 555, 56
local W, H, MINIW, MINIH = 530, 288, 330, 50

local function box(f, a)
	f:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
	f:SetBackdropColor(0.05, 0.05, 0.06, a or 0.94)
	f:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.5)
end
local function words(parent, font, justify)
	local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	t:SetJustifyH(justify or "LEFT")
	t:SetWordWrap(false)
	return t
end
local function button(parent, w, label, click)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(w, 22)
	b:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
	b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.label:SetPoint("CENTER")
	b.label:SetText(label)
	function b:Paint(on)
		self.on = on
		if on then
			self:SetBackdropColor(0.35, 0.29, 0.07, 0.95) self:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.9) self.label:SetTextColor(1, 1, 1)
		else
			self:SetBackdropColor(0.1, 0.1, 0.12, 0.9) self:SetBackdropBorderColor(0.3, 0.3, 0.35, 0.8) self.label:SetTextColor(0.8, 0.8, 0.82)
		end
	end
	b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.9) end)
	b:SetScript("OnLeave", function(self) self:Paint(self.on) end)
	b:SetScript("OnClick", click)
	b:Paint(false)
	return b
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------
local win = CreateFrame("Frame", "VaruzForeverTankRoute", UIParent, "BackdropTemplate")
win:SetSize(W, H)
win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -260)
win:SetFrameStrata("MEDIUM")
box(win)
win:SetMovable(true)
win:EnableMouse(true)
win:SetClampedToScreen(true)
win:RegisterForDrag("LeftButton")
if win.SetDontSavePosition then win:SetDontSavePosition(true) end
win:SetScript("OnDragStart", win.StartMoving)
win:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing()
	local x, y = self:GetLeft(), self:GetTop()
	if x and y and not isSecret(x) then
		TR.DB().pos = { x, y }
		TR.Place()
	end
end)
win:Hide()
-- Always held by its top left corner, so shrinking for a fight doesn't move it.
function TR.Place()
	local p = TR.DB().pos
	win:ClearAllPoints()
	if p then win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1], p[2])
	else win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -260) end
end

local full = CreateFrame("Frame", nil, win)
full:SetAllPoints()
local mini = CreateFrame("Frame", nil, win)
mini:SetAllPoints()
mini:Hide()

local title = words(full, "GameFontNormal")
title:SetPoint("TOPLEFT", 10, -8)
local routeName = words(full, "GameFontDisableSmall")
routeName:SetPoint("LEFT", title, "RIGHT", 8, 0)
routeName:SetWidth(190)
local close = CreateFrame("Button", nil, full, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 2, 2)
close:SetScript("OnClick", function() TR.Hide() end)
local pullNo = words(full, "GameFontHighlightSmall", "RIGHT")
pullNo:SetPoint("TOPRIGHT", -30, -9)

-- the map: a window onto MDT's picture of the dungeon
local map = CreateFrame("Frame", nil, full)
map:SetSize(MAPW, MAPH)
map:SetPoint("TOPLEFT", 8, -28)
map:SetClipsChildren(true)
local mapBg = map:CreateTexture(nil, "BACKGROUND")
mapBg:SetAllPoints()
mapBg:SetColorTexture(0.09, 0.1, 0.1, 1)
local canvas = CreateFrame("Frame", nil, map)
canvas:SetSize(FULLW, FULLH)
canvas:SetPoint("TOPLEFT")
local tiles, tilesOf = {}, nil
local marks = CreateFrame("Frame", nil, map)
marks:SetAllPoints()
marks:SetFrameLevel(canvas:GetFrameLevel() + 5)
local tops = CreateFrame("Frame", nil, map)
tops:SetAllPoints()
tops:SetFrameLevel(canvas:GetFrameLevel() + 8)

local function setTiles(d)
	if tilesOf == d.idx then return end
	tilesOf = d.idx
	for i = 1, 150 do
		local t = tiles[i]
		if not t then
			t = canvas:CreateTexture(nil, "BACKGROUND")
			t:SetSize(TILE, TILE)
			t:SetPoint("TOPLEFT", ((i - 1) % 15) * TILE, -math.floor((i - 1) / 15) * TILE)
			tiles[i] = t
		end
		t:SetTexture(d.tiles and (d.tiles .. "\\1_" .. i .. ".png") or nil)
		t:SetVertexColor(0.75, 0.75, 0.75)
	end
end

local dots, lines, badges = { n = 0 }, { n = 0 }, { n = 0 }
local function dot(x, y, size, c, a)
	dots.n = dots.n + 1
	local t = dots[dots.n]
	if not t then
		t = marks:CreateTexture(nil, "ARTWORK")
		t:SetTexture(ROUND)
		dots[dots.n] = t
	end
	t:SetSize(size, size)
	t:ClearAllPoints()
	t:SetPoint("CENTER", map, "TOPLEFT", x, y)
	t:SetVertexColor(c[1], c[2], c[3], a or 1)
	t:Show()
end
local function line(x1, y1, x2, y2, thick, c, a)
	lines.n = lines.n + 1
	local l = lines[lines.n]
	if not l then
		l = marks:CreateLine(nil, "BORDER")
		lines[lines.n] = l
	end
	l:SetThickness(thick)
	l:SetColorTexture(c[1], c[2], c[3], a or 1)
	l:SetStartPoint("TOPLEFT", map, x1, y1)
	l:SetEndPoint("TOPLEFT", map, x2, y2)
	l:Show()
end
local function badge(x, y, text, c)
	badges.n = badges.n + 1
	local b = badges[badges.n]
	if not b then
		b = { rim = tops:CreateTexture(nil, "ARTWORK"), bg = tops:CreateTexture(nil, "OVERLAY"), text = tops:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") }
		b.rim:SetTexture(ROUND) b.rim:SetSize(18, 18)
		b.bg:SetTexture(ROUND) b.bg:SetSize(15, 15) b.bg:SetVertexColor(0.05, 0.05, 0.06, 1)
		b.bg:SetPoint("CENTER", b.rim)
		b.text:SetPoint("CENTER", b.rim)
		badges[badges.n] = b
	end
	b.rim:ClearAllPoints()
	b.rim:SetPoint("CENTER", map, "TOPLEFT", x, y)
	b.rim:SetVertexColor(c[1], c[2], c[3], 1)
	b.text:SetText(text)
	b.text:SetTextColor(c[1], c[2], c[3])
	b.rim:Show() b.bg:Show() b.text:Show()
end

local drawnB, drawnK -- (the map only changes with the pull; the count changes far more often)
local function drawMap(b, s)
	if drawnB == b and drawnK == s.k then return end
	drawnB, drawnK = b, s.k
	setTiles(b.dungeon)
	local cur, nxt = b.pulls[s.k], b.pulls[s.k + 1]
	-- fit this pull and the next, with some of the way around them
	local x1, x2, y1, y2
	for _, p in ipairs({ cur or b.pulls[#b.pulls], nxt }) do
		for _, u in ipairs(p.units) do
			x1, x2 = math.min(x1 or u.x, u.x), math.max(x2 or u.x, u.x)
			y1, y2 = math.min(y1 or u.y, u.y), math.max(y2 or u.y, u.y)
		end
	end
	local pad = 34
	local z = math.min(MAPW / (x2 - x1 + pad * 2), MAPH / (y2 - y1 + pad * 2))
	z = math.max(MAPW / FULLW, math.min(2.2, z))
	local left = math.max(0, math.min(FULLW - MAPW / z, (x1 + x2) / 2 - MAPW / z / 2))
	local top = math.min(0, math.max(-FULLH + MAPH / z, (y1 + y2) / 2 + MAPH / z / 2))
	canvas:SetScale(z)
	canvas:ClearAllPoints()
	canvas:SetPoint("TOPLEFT", -left, -top) -- (in the canvas's own, scaled units)
	local function X(x) return (x - left) * z end
	local function Y(y) return (y - top) * z end
	map.zoom, map.left, map.top = z, left, top

	dots.n, lines.n, badges.n = 0, 0, 0
	for ei, e in pairs(b.dungeon.enemies) do
		for ci, c in pairs(e.clones) do
			if not b.used[ei .. ":" .. ci] then dot(X(c.x), Y(c.y), 5, DARK, 0.7) end
		end
	end
	for i = 2, #b.pulls do
		local p, q = b.pulls[i - 1], b.pulls[i]
		if i ~= s.k + 1 then line(X(p.x), Y(p.y), X(q.x), Y(q.y), 1, i <= s.k and GREEN or GREY, 0.45) end
	end
	for i, p in ipairs(b.pulls) do
		local c = i < s.k and GREEN or i == s.k and GOLD or i == s.k + 1 and BLUE or GREY
		local near = i == s.k or i == s.k + 1
		for _, u in ipairs(p.units) do dot(X(u.x), Y(u.y), (u.boss and 12 or near and 8 or 6), c, near and 1 or 0.7) end
	end
	for i, p in ipairs(b.pulls) do
		if i ~= s.k and i ~= s.k + 1 then badge(X(p.x), Y(p.y), i, i < s.k and GREEN or GREY) end
	end
	if nxt then badge(X(nxt.x), Y(nxt.y), s.k + 1, BLUE) end
	if cur then badge(X(cur.x), Y(cur.y), s.k, GOLD) end
	if cur and nxt then
		local ax, ay, bx, by = X(cur.x), Y(cur.y), X(nxt.x), Y(nxt.y)
		local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
		if len > 26 then
			local ux, uy = (bx - ax) / len, (by - ay) / len
			local tx, ty = bx - ux * 12, by - uy * 12
			line(ax + ux * 11, ay + uy * 11, tx, ty, 3, GOLD)
			line(tx, ty, tx - ux * 9 - uy * 6, ty - uy * 9 + ux * 6, 3, GOLD)
			line(tx, ty, tx - ux * 9 + uy * 6, ty - uy * 9 - ux * 6, 3, GOLD)
		end
	end
	for i = dots.n + 1, #dots do dots[i]:Hide() end
	for i = lines.n + 1, #lines do lines[i]:Hide() end
	for i = badges.n + 1, #badges do badges[i].rim:Hide() badges[i].bg:Hide() badges[i].text:Hide() end
end

-- the card
local card = CreateFrame("Frame", nil, full)
card:SetPoint("TOPLEFT", map, "TOPRIGHT", 10, 0)
card:SetSize(W - MAPW - 28, MAPH)
local rows = {}
for i = 1, 14 do
	local l, r = words(card), words(card, nil, "RIGHT")
	l:SetPoint("TOPLEFT", 0, -(i - 1) * 14)
	r:SetPoint("TOPRIGHT", 0, -(i - 1) * 14)
	l:SetWidth(W - MAPW - 28 - 38)
	rows[i] = { l = l, r = r }
end
local function spellName(id)
	local n = C_Spell and C_Spell.GetSpellName and safe(C_Spell.GetSpellName, id)
	return not isSecret(n) and type(n) == "string" and n ~= "" and n or nil
end
local function card_(b, s)
	local at = 0
	local function put(l, r, c)
		at = at + 1
		local row = rows[at]
		if not row then return end
		row.l:SetText(l) row.r:SetText(r or "")
		c = c or { 0.92, 0.92, 0.92 }
		row.l:SetTextColor(c[1], c[2], c[3])
		row.r:SetTextColor(0.7, 0.7, 0.72)
	end
	local function mobs(p, most)
		for i, m in ipairs(p.mobs) do
			if i == most and #p.mobs > most then put("and " .. (#p.mobs - most + 1) .. " more kinds", nil, { 0.7, 0.7, 0.72 }) break end
			put((m.n > 1 and (m.n .. " x ") or "") .. m.name, m.boss and "Boss" or m.count > 0 and ("+" .. m.count) or "0")
		end
	end
	local cur, nxt = b.pulls[s.k], b.pulls[s.k + 1]
	if cur then
		put("This pull", nil, GOLD)
		mobs(cur, 5)
		local names, seen = {}, {}
		for _, id in ipairs(cur.kicks) do
			local n = spellName(id)
			if n and not seen[n] then seen[n] = true names[#names + 1] = n end
		end
		if #names > 0 then
			put("Interrupt", nil, { 1, 0.5, 0.35 })
			for i = 1, math.min(#names, 2) do put(names[i] .. (i == 2 and #names > 2 and (" +" .. (#names - 2)) or "")) end
		end
	else
		put("Route finished", nil, GOLD)
	end
	if nxt then
		put("Next pull", nil, BLUE)
		mobs(nxt, 4)
	end
	for i = at + 1, #rows do rows[i].l:SetText("") rows[i].r:SetText("") end
end

-- the count
local countText = words(full)
countText:SetPoint("BOTTOMLEFT", 10, 42)
local endText = words(full, nil, "RIGHT")
endText:SetPoint("BOTTOMRIGHT", -10, 42)
local function countBar(parent, h)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(h)
	f.bg = f:CreateTexture(nil, "BACKGROUND") f.bg:SetAllPoints() f.bg:SetColorTexture(0.15, 0.15, 0.17, 1)
	f.after = f:CreateTexture(nil, "BORDER") f.after:SetColorTexture(0.5, 0.41, 0.1, 1) f.after:SetPoint("TOPLEFT") f.after:SetPoint("BOTTOMLEFT")
	f.now = f:CreateTexture(nil, "ARTWORK") f.now:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) f.now:SetPoint("TOPLEFT") f.now:SetPoint("BOTTOMLEFT")
	function f:Set(width, a, b)
		self.now:SetWidth(math.max(0.01, width * math.min(1, a)))
		self.after:SetWidth(math.max(0.01, width * math.min(1, b)))
	end
	return f
end
local bar = countBar(full, 6)
bar:SetPoint("BOTTOMLEFT", 10, 33)
bar:SetPoint("BOTTOMRIGHT", -10, 33)
local back = button(full, 60, "Back", function() TR.Step(-1) end)
back:SetPoint("BOTTOMLEFT", 10, 6)
local nextB = button(full, 60, "Next", function() TR.Step(1) end)
nextB:SetPoint("LEFT", back, "RIGHT", 6, 0)
local routesB = button(full, 70, "Routes", function() TR.TogglePicker() end)
routesB:SetPoint("BOTTOMRIGHT", -10, 6)
local note = words(full, "GameFontDisableSmall")
note:SetPoint("LEFT", nextB, "RIGHT", 8, 0)

-- the strip
local miniNow, miniPct, miniNext = words(mini, "GameFontNormalSmall"), words(mini, nil, "RIGHT"), words(mini)
miniNow:SetPoint("TOPLEFT", 8, -7)
miniNow:SetWidth(MINIW - 130)
miniPct:SetPoint("TOPRIGHT", -8, -7)
local miniBar = countBar(mini, 4)
miniBar:SetPoint("TOPLEFT", 8, -23)
miniBar:SetPoint("TOPRIGHT", -8, -23)
miniNext:SetPoint("TOPLEFT", 8, -31)
miniNext:SetWidth(MINIW - 16)
miniNext:SetTextColor(BLUE[1], BLUE[2], BLUE[3])

local function brief(p)
	local t = {}
	for i, m in ipairs(p.mobs) do
		if i > 2 then t[#t + 1] = "..." break end
		t[#t + 1] = (m.n > 1 and (m.n .. " x ") or "") .. m.name
	end
	return table.concat(t, ", ")
end

---------------------------------------------------------------------------
-- Showing it
---------------------------------------------------------------------------
local preview -- { built, state } while looking at a route from the picker

function TR.Active() -- following a route right now (the nameplate tags ask too)
	local b, s = TR.Current()
	if not (b and s) or s.over or not ns.F("tankRoute") then return false end
	return TR.forced or not TR.Opt("tankOnly") or TR.IsTank()
end

local function draw()
	local b, s = TR.Current()
	if preview then b, s = preview.b, preview.s end
	if not ns.F("tankRoute") or not b or not (preview or (TR.Active() and not TR.hidden)) then win:Hide() return end
	local small = not preview and TR.Opt("mini") and InCombatLockdown()
	local cur, after, total, ends = TR.Numbers(b, s)
	local function pct(n) return ("%.1f%%"):format(n / total * 100) end
	local p, nx = b.pulls[s.k], b.pulls[s.k + 1]
	win:SetSize(small and MINIW or W, small and MINIH or H)
	full:SetShown(not small)
	mini:SetShown(small)
	local change = p and after > cur and (pct(cur) .. "  >  " .. pct(after)) or pct(cur)
	if small then
		miniNow:SetText(p and (s.k .. ": " .. brief(p)) or "Route finished")
		miniPct:SetText(change)
		miniBar:Set(MINIW - 16, cur / total, after / total)
		miniNext:SetText(nx and ("Next: " .. brief(nx)) or "")
	else
		title:SetText(b.dungeon.name)
		routeName:SetText(b.name)
		pullNo:SetText(p and ("Pull " .. s.k .. " of " .. #b.pulls) or (#b.pulls .. " pulls done"))
		drawMap(b, s)
		card_(b, s)
		countText:SetText("Enemy forces " .. change)
		endText:SetText("Route ends at " .. pct(ends))
		if ends >= total then endText:SetTextColor(0.5, 0.9, 0.5) else endText:SetTextColor(1, 0.45, 0.35) end
		bar:Set(W - 20, cur / total, after / total)
		note:SetText(preview and "Preview" or "")
	end
	win:Show()
end

local queued
function TR.Refresh() -- (several events a second in a fight: draw once)
	if queued then return end
	queued = true
	C_Timer.After(0.05, function() queued = false draw() end)
end
function TR.Hide()
	if preview then TR.Preview(nil) else TR.hidden = true end
	draw()
end
function TR.Preview(idx, route)
	local b = idx and route and TR.Build(idx, route)
	preview = b and #b.pulls > 0 and { b = b, s = { k = 1, base = 0 } } or nil
	TR.previewing = preview ~= nil
	draw()
end
function TR.PreviewStep(by)
	preview.s.k = math.max(1, math.min(#preview.b.pulls + 1, preview.s.k + by))
	draw()
end

---------------------------------------------------------------------------
-- The picker
---------------------------------------------------------------------------
local PW, PH = 560, 400
local picker, shownIdx
local function buildPicker()
	local f = CreateFrame("Frame", "VaruzForeverTankRoutes", UIParent, "BackdropTemplate")
	f:SetSize(PW, PH)
	f:SetPoint("CENTER", 0, 40)
	f:SetFrameStrata("DIALOG")
	box(f, 0.96)
	f:SetMovable(true) f:EnableMouse(true) f:SetClampedToScreen(true) f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f:Hide()
	tinsert(UISpecialFrames, "VaruzForeverTankRoutes")
	local t = words(f, "GameFontNormalLarge")
	t:SetPoint("TOPLEFT", 12, -10)
	t:SetText("Tank routes")
	local x = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	x:SetPoint("TOPRIGHT", 2, 2)
	f.dungeons, f.routes = {}, {}
	for i, idx in ipairs(TR.order) do
		local b = button(f, 170, TR.dungeons[idx].name, function() shownIdx = idx TR.PaintPicker() end)
		b:SetPoint("TOPLEFT", 12, -36 - (i - 1) * 25)
		b.idx = idx
		f.dungeons[i] = b
	end
	for i = 1, 7 do
		local b = button(f, 262, "", function(self)
			TR.DB().pick[shownIdx] = self.route.key
			if shownIdx == TR.Here() then TR.Follow() end
			TR.PaintPicker()
		end)
		b:SetPoint("TOPLEFT", 194, -36 - (i - 1) * 25)
		b.label:ClearAllPoints() b.label:SetPoint("LEFT", 8, 0) b.label:SetPoint("RIGHT", -8, 0) b.label:SetJustifyH("LEFT") b.label:SetWordWrap(false)
		b.look = button(f, 52, "Look", function()
			TR.Preview(shownIdx, b.route)
		end)
		b.look:SetPoint("LEFT", b, "RIGHT", 4, 0)
		b.gone = button(f, 22, "x", function()
			TR.Forget(shownIdx, b.route.key)
			if shownIdx == TR.Here() then TR.Follow() end
			TR.PaintPicker()
		end)
		b.gone:SetPoint("LEFT", b.look, "RIGHT", 4, 0)
		f.routes[i] = b
	end
	f.empty = words(f, "GameFontDisableSmall")
	f.empty:SetWordWrap(true)
	f.empty:SetPoint("TOPLEFT", 194, -42)
	f.empty:SetWidth(340)

	local pl = words(f)
	pl:SetPoint("TOPLEFT", 194, -222)
	pl:SetText("Paste a Mythic Dungeon Tools route here:")
	local holder = CreateFrame("Frame", nil, f, "BackdropTemplate")
	holder:SetPoint("TOPLEFT", 194, -238)
	holder:SetSize(350, 24)
	box(holder, 0.9)
	holder:SetClipsChildren(true)
	local e = CreateFrame("EditBox", nil, holder)
	e:SetPoint("TOPLEFT", 6, 0) e:SetPoint("BOTTOMRIGHT", -6, 0)
	e:SetFontObject("GameFontHighlightSmall")
	e:SetAutoFocus(false)
	e:SetMaxLetters(0)
	if e.SetMaxBytes then e:SetMaxBytes(0) end
	f.said = words(f)
	f.said:SetPoint("TOPLEFT", 194, -266)
	f.said:SetWidth(350)
	f.said:SetWordWrap(true)
	local function import()
		local text = e:GetText() or ""
		if #text < 4 then return end
		e:SetText("")
		e:ClearFocus()
		local n, what = TR.Import(text)
		if n then
			shownIdx = what
			f.said:SetText(n == 1 and ("Added to " .. TR.dungeons[what].name .. ".") or (n .. " routes added."))
			f.said:SetTextColor(0.5, 0.9, 0.5)
			if TR.Here() == what then TR.Follow() end
		else
			f.said:SetText(what)
			f.said:SetTextColor(1, 0.45, 0.35)
		end
		TR.PaintPicker()
	end
	e:SetScript("OnEnterPressed", import)
	e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	local waiting
	e:SetScript("OnTextChanged", function(self, typed)
		if not typed or waiting or #(self:GetText() or "") < 40 then return end
		waiting = true -- (a paste arrives in pieces)
		C_Timer.After(0.3, function() waiting = false import() end)
	end)
	f.paste, f.import = e, import

	f.checks = {}
	for i, o in ipairs({
		{ "tankOnly", "Show only when I am the tank" }, { "auto", "Move to the next pull by itself" },
		{ "mini", "Shrink to a small strip in fights" }, { "tags", "NOW and NEXT on enemies I mark" },
	}) do
		local c = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
		c:SetSize(22, 22)
		c:SetPoint("TOPLEFT", 12 + ((i - 1) % 2) * 260, -300 - math.floor((i - 1) / 2) * 24)
		local l = words(f)
		l:SetPoint("LEFT", c, "RIGHT", 4, 0)
		l:SetText(o[2])
		c:SetScript("OnClick", function(self) TR.DB().opt[o[1]] = self:GetChecked() and true or false TR.Refresh() end)
		c.opt = o[1]
		f.checks[i] = c
	end
	local restart = button(f, 130, "Start route again", function() TR.hidden = nil TR.Follow(true) end)
	restart:SetPoint("BOTTOMLEFT", 12, 12)
	local keys = words(f, "GameFontDisableSmall")
	keys:SetPoint("LEFT", restart, "RIGHT", 10, 0)
	keys:SetText("Keys: Options > Keybindings > Varuz Forever")
	f:SetScript("OnHide", function() if preview then TR.Preview(nil) end end)
	return f
end

function TR.PaintPicker()
	local f = picker
	if not f then return end
	shownIdx = shownIdx or TR.Here() or TR.order[1]
	for _, b in ipairs(f.dungeons) do b:Paint(b.idx == shownIdx) end
	local routes = shownIdx and TR.Routes(shownIdx) or {}
	local picked = shownIdx and TR.Picked(shownIdx)
	for i, b in ipairs(f.routes) do
		local r = routes[i]
		b.route = r
		b:SetShown(r ~= nil) b.look:SetShown(r ~= nil) b.gone:SetShown(r ~= nil and r.key:find("^own:") ~= nil)
		if r then
			local built = TR.Build(shownIdx, r)
			b.label:SetText(("%s  |cff999999%d pulls, %.1f%%|r"):format(r.name, #built.pulls, built.total / math.max(1, built.dungeon.total) * 100))
			b:Paint(picked and picked.key == r.key)
		end
	end
	f.empty:SetText(#TR.order == 0 and "Mythic Dungeon Tools isn't installed. Its folder holds the dungeon maps and enemies this needs."
		or #routes == 0 and "No route for this dungeon yet. Copy a route's text from a site such as keystone.guru or from Mythic Dungeon Tools (Share), and paste it below." or "")
	for _, c in ipairs(f.checks) do c:SetChecked(TR.Opt(c.opt)) end
end
function TR.TogglePicker()
	TR.SyncMDT()
	picker = picker or buildPicker()
	if picker:IsShown() then picker:Hide() return end
	shownIdx = TR.Here() or shownIdx
	TR.PaintPicker()
	picker:Show()
end

function TR.Command(arg)
	arg = arg or ""
	if arg == "" then
		TR.TogglePicker()
	elseif arg == "show" then
		TR.forced, TR.hidden = true, nil
		TR.Follow()
		if not TR.Current() then print((ns.P or "") .. "no route to follow here. /varuz route opens the route list.") end
	elseif arg == "hide" then
		TR.forced = nil
		TR.Hide()
	elseif arg == "look" or arg:match("^look ") then
		-- /varuz route look kings: that dungeon's route on the panel, anywhere
		local want = (arg:match("^look%s+(.+)$") or ""):gsub("[^%w]", "")
		local idx = want == "" and TR.Here() or nil
		for _, i in ipairs(TR.order) do
			if not idx and want ~= "" and TR.dungeons[i].name:lower():gsub("[^%w]", ""):find(want, 1, true) then idx = i end
		end
		local route = idx and TR.Picked(idx)
		if route then TR.Preview(idx, route)
		elseif idx then print((ns.P or "") .. "no route for " .. TR.dungeons[idx].name .. " yet. /varuz route to add one.")
		else
			print((ns.P or "") .. "which dungeon? For example /varuz route look kings")
			for _, i in ipairs(TR.order) do print("  " .. TR.dungeons[i].name) end
		end
	elseif arg == "next" then TR.Step(1)
	elseif arg == "back" then TR.Step(-1)
	elseif arg == "reset" then
		TR.DB().pos = nil
		TR.Place()
	elseif ns.RouteRecorder then
		ns.RouteRecorder.Command(arg == "test" and "" or (arg:gsub("^test%s+", "")))
	end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() TR.Place() end)
