-- Crest conversion: at a vendor that trades crests up (30 Hero Mistcrests for a pack of
-- 10 Myth), a small panel beside the vendor window does it in two clicks, one tier or all.
-- Nothing is a fixed list: a row is anything the vendor sells whose only price is crests
-- and whose name has a higher tier's crests in it, so a new season works by itself.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("CrestConvert") -- timed under /varuz perf deep
local isSecret, safe = ns.isSecret, ns.safe

local TIERS = { "Adventurer", "Veteran", "Champion", "Hero", "Myth" }
local SHORT = { "|cff1eff00Adv|r", "|cff0070ddVet|r", "|cffa335eeChamp|r", "|cffff8000Hero|r", "|cffffd100Myth|r" }
local P = "|cff33ff99Varuz|r: "
local GREY, GREEN, GOLD = "|cff8a8f98", "|cff66e066", "|cffffd100"
local FLAT = "Interface\\Buttons\\WHITE8X8"
local W, PAD, ROW_H = 216, 8, 22
local SURE_FOR = 5 -- seconds the second click counts

local win, rowBtns, allBtn, note
local rows = {}        -- { index, itemID, src, dst, cost, gain }
local run = 0          -- goes up when the vendor closes: stops a conversion under way
local busy, sure = false, nil

local function plain(v) if v ~= nil and not isSecret(v) then return v end end
local function held(tier) return ns.CrestCount(TIERS[tier]) end
local function idOf(index)
	local link = plain(safe(GetMerchantItemLink, index))
	return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil, link
end

---------------------------------------------------------------------------
-- What the vendor trades
---------------------------------------------------------------------------
-- "Use: Collect 10 Hero Mistcrests.", and whether the game says you can't earn more
local function readPack(index)
	local tip = C_TooltipInfo and C_TooltipInfo.GetMerchantItem and safe(C_TooltipInfo.GetMerchantItem, index)
	local gain, capped
	for _, line in ipairs(type(tip) == "table" and tip.lines or {}) do
		local t = plain(line.leftText)
		if type(t) == "string" then
			gain = gain or tonumber(t:match("Collect (%d+)"))
			if t:find("cannot earn", 1, true) then capped = true end
		end
	end
	return gain, capped
end

local function scan()
	wipe(rows)
	local n = plain(GetMerchantNumItems and GetMerchantNumItems()) or 0
	for i = 1, n do
		local itemID, link = idOf(i)
		local name = link and link:match("%[(.-)%]")
		if itemID and name and name:find("[Cc]rest") then
			local dst
			for t, word in ipairs(TIERS) do if name:find("%f[%a]" .. word .. "%f[%A]") then dst = t end end
			-- one price, in crests of a lower tier (GetMerchantItemCostInfo doesn't count gold)
			if dst and plain(GetMerchantItemCostInfo(i)) == 1 then
				local _, cost, costLink = GetMerchantItemCostItem(i, 1)
				cost, costLink = plain(cost), plain(costLink)
				local cur = type(costLink) == "string" and tonumber(costLink:match("currency:(%d+)"))
				local src
				for t, word in ipairs(TIERS) do if cur and ns.CrestID(word) == cur then src = t end end
				local gain, capped = readPack(i)
				if src and src < dst and type(cost) == "number" and cost > 0 then
					rows[#rows + 1] = { index = i, itemID = itemID, src = src, dst = dst, cost = cost, gain = gain or 10, capped = capped }
				end
			end
		end
	end
	table.sort(rows, function(a, b) return a.src < b.src end)
end

local function times(r) return r.capped and 0 or math.floor(held(r.src) / r.cost) end

-- everything, lowest tier first: what one step makes counts for the next
local function planAll()
	local have, plan = {}, {}
	for t = 1, #TIERS do have[t] = held(t) end
	for _, r in ipairs(rows) do
		local n = r.capped and 0 or math.floor(have[r.src] / r.cost)
		if n > 0 then
			have[r.src] = have[r.src] - n * r.cost
			have[r.dst] = have[r.dst] + n * r.gain
			plan[#plan + 1] = { r = r, n = n }
		end
	end
	return plan
end

---------------------------------------------------------------------------
-- Converting: one step at a time, never more than you agreed to
---------------------------------------------------------------------------
local refresh
local function convert(plan)
	if busy or #plan == 0 then return end
	busy = true
	local mine, step = run, 0
	local done, inBags = {}, false
	local function finish(why)
		busy = false
		if #done > 0 then print(P .. "converted " .. table.concat(done, ", ") .. (inBags and ". The packs are in your bags: open them to get the crests" or "")) end
		if why then print(P .. why) end
		refresh()
	end
	local function nextStep()
		if mine ~= run then return finish(step <= #plan and "stopped: the vendor closed" or nil) end
		step = step + 1
		local s = plan[step]
		if not s then return finish() end
		local r = s.r
		if idOf(r.index) ~= r.itemID then return finish("stopped: the vendor's list changed. Open it again") end
		local n = math.min(s.n, math.floor(held(r.src) / r.cost))
		if n <= 0 then return nextStep() end -- (the step before gave packs, not crests)
		local before, target = held(r.src), held(r.dst)
		local left, per = n, math.max(1, plain(GetMerchantItemMaxStack and GetMerchantItemMaxStack(r.index)) or 1)
		local waited = 0
		local function check()
			-- the crests are spent, then the new ones arrive (or a pack does, and stays in your bags)
			local spent, got = before - held(r.src), held(r.dst) - target
			waited = waited + 0.2
			if mine == run and waited < 2.4 and (spent < n * r.cost or got < n * r.gain) then return C_Timer.After(0.2, check) end
			if spent <= 0 then
				return finish(("%s to %s didn't go through (bags full, or at the cap?)"):format(TIERS[r.src], TIERS[r.dst]))
			end
			if got <= 0 then inBags = true end
			done[#done + 1] = ("%d %s to %d %s"):format(spent, SHORT[r.src], math.floor(spent / r.cost) * r.gain, SHORT[r.dst])
			nextStep()
		end
		local function buy()
			if mine ~= run or idOf(r.index) ~= r.itemID then return check() end
			local k = math.min(left, per)
			left = left - k
			safe(BuyMerchantItem, r.index, k)
			C_Timer.After(0.2, left > 0 and buy or check)
		end
		buy()
	end
	refresh()
	nextStep()
end

-- first click asks, the second does it
local function twoClicks(key, plan)
	if busy or #plan == 0 then return end
	if sure and sure.key == key and GetTime() < sure.untilTime then
		local agreed = sure.plan
		sure = nil
		return convert(agreed)
	end
	local mine = { key = key, plan = plan, untilTime = GetTime() + SURE_FOR }
	sure = mine
	C_Timer.After(SURE_FOR + 0.05, function() if sure == mine then sure = nil refresh() end end)
	refresh()
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------
local function button(parent)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(W - PAD * 2, ROW_H)
	b:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
	b.left = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.left:SetPoint("LEFT", 8, 0)
	b.mid = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.mid:SetPoint("CENTER", 24, 0)
	b.right = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.right:SetPoint("RIGHT", -8, 0)
	b.whole = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.whole:SetPoint("CENTER")
	function b:Paint(on, asking)
		self:SetEnabled(on)
		self:SetAlpha(on and 1 or 0.55)
		if asking then
			self:SetBackdropColor(0.3, 0.2, 0.04, 0.95)
			self:SetBackdropBorderColor(1, 0.65, 0.1, 1)
		else
			self:SetBackdropColor(0.1, 0.1, 0.12, 0.9)
			self:SetBackdropBorderColor(0.3, 0.3, 0.35, 0.8)
		end
	end
	b:SetMotionScriptsWhileDisabled(true)
	b:SetScript("OnEnter", function(self) if self.Tip then self:Tip() end end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

-- "Your worn Hero gear could still use up to 60 of these."
local function needLine(tier)
	local need = ns.CrestNeed(TIERS[tier])
	return need > 0 and ("Your worn %s gear could still use up to %d of these."):format(TIERS[tier], need) or nil
end

local function place()
	win:ClearAllPoints()
	local pos = VaruzForeverDB and VaruzForeverDB.crestConvertPos
	if type(pos) == "table" and pos[1] and pos[2] then
		win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
	else
		win:SetPoint("LEFT", MerchantFrame or UIParent, MerchantFrame and "RIGHT" or "CENTER", 6, 0)
	end
end

local function build()
	win = CreateFrame("Frame", "VaruzForeverCrestConvert", UIParent, "BackdropTemplate")
	win:SetSize(W, 100)
	win:SetFrameStrata("HIGH")
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	win:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
	win:SetBackdropColor(0.05, 0.05, 0.06, 0.95)
	win:SetBackdropBorderColor(1, 0.82, 0.2, 0.5)
	win:Hide()
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		if VaruzForeverDB then VaruzForeverDB.crestConvertPos = { self:GetLeft(), self:GetTop() } end
	end)
	local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOP", 0, -8)
	title:SetText("Crest conversion")
	note = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	note:SetWidth(W - PAD * 2)
	note:SetJustifyH("CENTER")
	rowBtns = {}
	allBtn = button(win)
	allBtn:SetScript("OnClick", function() twoClicks("all", planAll()) end)
	function allBtn:Tip()
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Convert everything")
		GameTooltip:AddLine("Lowest tier first, so crests made on the way are converted again when there are enough.", 1, 1, 1, true)
		for _, s in ipairs(planAll()) do
			GameTooltip:AddDoubleLine(("%d %s"):format(s.n * s.r.cost, SHORT[s.r.src]), ("%d %s"):format(s.n * s.r.gain, SHORT[s.r.dst]))
			local need = needLine(s.r.src)
			if need then GameTooltip:AddLine(need, 1, 0.65, 0.1, true) end
		end
		GameTooltip:Show()
	end
end

local function rowButton(i)
	if rowBtns[i] then return rowBtns[i] end
	local b = button(win)
	rowBtns[i] = b
	b:SetScript("OnClick", function(self)
		local r = self.row
		if r and times(r) > 0 then twoClicks(r.itemID, { { r = r, n = times(r) } }) end
	end)
	function b:Tip()
		local r = self.row
		if not r then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(("%s to %s"):format(SHORT[r.src], SHORT[r.dst]))
		GameTooltip:AddLine(("You have %d. Each %d become %d."):format(held(r.src), r.cost, r.gain), 1, 1, 1, true)
		if r.capped then GameTooltip:AddLine(("The game says you can't earn more %s crests right now."):format(TIERS[r.dst]), 1, 0.4, 0.3, true) end
		local need = needLine(r.src)
		if need then GameTooltip:AddLine(need, 1, 0.65, 0.1, true) end
		GameTooltip:Show()
	end
	return b
end

function refresh()
	if not win then return end
	if #rows == 0 or not ns.F("crestConvert") or not (MerchantFrame and MerchantFrame:IsShown()) then win:Hide() return end
	local y, warn = 28, nil
	for i, r in ipairs(rows) do
		local b, n = rowButton(i), times(r)
		local asking = sure and sure.key == r.itemID
		b.row = r
		b:ClearAllPoints()
		b:SetPoint("TOP", 0, -y)
		b.left:SetShown(not asking) b.mid:SetShown(not asking) b.right:SetShown(not asking)
		b.whole:SetShown(asking and true or false)
		if asking then
			local s = sure.plan[1]
			b.whole:SetText(("Again: %d %s > %d %s"):format(s.n * r.cost, SHORT[r.src], s.n * r.gain, SHORT[r.dst]))
			warn = needLine(r.src)
		end
		b.left:SetText(SHORT[r.src] .. " > " .. SHORT[r.dst])
		b.mid:SetText(GREY .. r.cost .. " > " .. r.gain .. "|r")
		b.right:SetText(r.capped and (GREY .. "cap|r") or (n > 0 and GREEN or GREY) .. n .. "x|r")
		b:Paint(n > 0 and not busy, asking)
		b:Show()
		y = y + ROW_H + 4
	end
	for i = #rows + 1, #rowBtns do rowBtns[i]:Hide() end
	y = y + 4
	local plan = planAll()
	local asking = sure and sure.key == "all"
	allBtn:ClearAllPoints()
	allBtn:SetPoint("TOP", 0, -y)
	allBtn.whole:SetText(busy and "Converting..." or asking and "Click again to convert all" or "Convert all")
	allBtn:Paint(#plan > 0 and not busy, asking)
	y = y + ROW_H + 4
	if asking then
		local lines = {}
		for _, s in ipairs(sure.plan) do
			lines[#lines + 1] = ("%d %s > %d %s"):format(s.n * s.r.cost, SHORT[s.r.src], s.n * s.r.gain, SHORT[s.r.dst])
			if needLine(s.r.src) then warn = "Some of these could still upgrade gear you wear (hover to see)." end
		end
		if warn then lines[#lines + 1] = "|cffffa61a" .. warn .. "|r" end
		warn = table.concat(lines, "\n")
	elseif warn then
		warn = "|cffffa61a" .. warn .. "|r"
	end
	note:SetShown(warn ~= nil)
	if warn then
		note:ClearAllPoints()
		note:SetPoint("TOP", 0, -y - 2)
		note:SetText(warn)
		y = y + math.ceil(note:GetStringHeight() or 12) + 6
	end
	win:SetHeight(y + PAD - 4)
	if not win:IsShown() then place() win:Show() end
end

---------------------------------------------------------------------------
-- When
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local pending
local function look()
	if pending then return end
	pending = true
	-- (the vendor's items arrive a moment after the window opens)
	C_Timer.After(0.15, function()
		pending = nil
		if busy or not (MerchantFrame and MerchantFrame:IsShown()) or not ns.F("crestConvert") then
			if win and not busy then win:Hide() end
			return
		end
		scan()
		if #rows > 0 and not win then build() end
		refresh()
	end)
end
ev:RegisterEvent("MERCHANT_SHOW")
ev:RegisterEvent("MERCHANT_UPDATE")
ev:RegisterEvent("MERCHANT_CLOSED")
ev:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
ev:SetScript("OnEvent", function(_, event)
	if event == "MERCHANT_CLOSED" then
		run, sure = run + 1, nil
		wipe(rows)
		if win then win:Hide() end
	elseif event ~= "CURRENCY_DISPLAY_UPDATE" or (win and win:IsShown()) then
		look()
	end
end)
ns.OnFeatureChanged(function(key) if key == "crestConvert" then look() end end)
