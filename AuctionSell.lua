-- Auction sell list: on the Auction House's Sell tab, a panel to the right
-- lists everything in your bags the auction house will take.
--   * Click a row: it goes into the sell frame at its full quantity (all of
--     that item across your bags). Shift-click: just one.
--   * Right-click: skip it. Skipped items leave the list (and "Next after
--     posting" passes them by); the "Skipped (N)" button at the bottom shows
--     them, and clicking one there brings it back. Kept per account.
--   * Prices: the lowest price the auction house showed you for an item is
--     remembered (when you search it, or put it in the sell frame), so the
--     list can show what each row is worth and how old that price is, sort
--     the most valuable first, and say when a vendor pays more.
--   * After a post, the next item in the list goes into the sell frame by
--     itself ("Next after posting", on by default).
-- Only Blizzard's own sell frame posts: nothing here posts or buys for you.

local _, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("AuctionSell") -- timed under /varuz perf deep
local isSecret, safe = ns.isSecret, ns.safe

local W, ROW_H, PAD = 270, 24, 8

local function on() return ns.F and ns.F("auctionSell") end
local function db()
	VaruzForeverDB = VaruzForeverDB or {}
	local d = VaruzForeverDB
	d.ahPrices = d.ahPrices or {}
	-- (ahHidden: the older name for the same list)
	d.ahSkipped = d.ahSkipped or d.ahHidden or {}
	d.ahHidden = nil
	if d.ahNext == nil then d.ahNext = true end
	return d
end
local function num(v) return type(v) == "number" and not isSecret(v) and v or nil end

-- 1,234g / 56s / 78c, short
local function short(c)
	c = num(c)
	if not c then return "" end
	if c >= 10000 then
		local g = math.floor(c / 10000)
		local s = tostring(g):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
		return s .. "|cffffd700g|r"
	elseif c >= 100 then
		return math.floor(c / 100) .. "|cffc7c7cfs|r"
	end
	return c .. "|cffeda55fc|r"
end
local function age(t)
	local s = time() - (t or 0)
	if s < 3600 then return math.max(1, math.floor(s / 60)) .. "m" end
	if s < 86400 then return math.floor(s / 3600) .. "h" end
	return math.floor(s / 86400) .. "d"
end

---------------------------------------------------------------------------
-- Price keys: commodities by item ID, other items by their auction key
-- (item level and suffix matter for gear).
---------------------------------------------------------------------------
local function keyOf(k)
	if type(k) ~= "table" then return nil end
	local id = num(k.itemID)
	if not id then return nil end
	return id .. ":" .. (num(k.itemLevel) or 0) .. ":" .. (num(k.itemSuffix) or 0) .. ":" .. (num(k.battlePetSpeciesID) or 0)
end

local function remember(key, price)
	price = num(price)
	if key and price and price > 0 then db().ahPrices[key] = { p = price, t = time() } end
end

---------------------------------------------------------------------------
-- What you can sell
---------------------------------------------------------------------------
local items = {}
local function isCommodity(loc)
	local s = C_AuctionHouse.GetItemCommodityStatus and safe(C_AuctionHouse.GetItemCommodityStatus, loc)
	return Enum.ItemCommodityStatus and s == Enum.ItemCommodityStatus.Commodity
end

-- What the auction house says about the item in each slot, kept until a
-- different item is there (the auction checks are the costly part of a scan).
local slotCache = {}
local function slotFacts(bag, slot, info, id)
	local ck = bag * 1000 + slot
	local link = info.hyperlink
	local c = slotCache[ck]
	if c and c.link == link and c.id == id then return c end
	local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
	c = { link = link, id = id, valid = safe(C_AuctionHouse.IsSellItemValid, loc, false) == true }
	if c.valid then
		c.commodity = isCommodity(loc)
		c.key = c.commodity and (id .. ":0:0:0") or keyOf(safe(C_AuctionHouse.GetItemKeyFromItem, loc))
		c.vendor = num(select(11, safe(C_Item.GetItemInfo, link or id))) or 0
		c.name = type(link) == "string" and link:match("%[(.-)%]") or ("item " .. id)
	end
	slotCache[ck] = c
	return c
end

local function applyPrices()
	local prices = db().ahPrices
	for _, e in ipairs(items) do
		local pr = e.key and prices[e.key]
		e.price = pr and pr.p or nil
		e.priceAt = pr and pr.t or nil
		e.value = e.price and e.price * (e.commodity and e.count or 1) or nil
	end
	-- the most valuable first; unpriced after, best quality first
	table.sort(items, function(a, b)
		if (a.value ~= nil) ~= (b.value ~= nil) then return a.value ~= nil end
		if a.value and b.value and a.value ~= b.value then return a.value > b.value end
		if a.quality ~= b.quality then return a.quality > b.quality end
		return a.name < b.name
	end)
end

local function scan()
	wipe(items)
	local byID = {}
	local last = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1
	local skipped = db().ahSkipped
	for bag = 0, last do
		local n = num(C_Container.GetContainerNumSlots(bag)) or 0
		for slot = 1, n do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local id = type(info) == "table" and num(info.itemID)
			-- gray (poor) items are vendor trash: never listed
			if id and num(info.quality) == 0 then id = nil end
			local c = id and slotFacts(bag, slot, info, id)
			if c and c.valid then
				do
					local count = num(info.stackCount) or 1
					local commodity = c.commodity
					local e = commodity and byID[id]
					if e then
						e.count = e.count + count
					else
						e = {
							bag = bag, slot = slot, id = id, link = c.link, icon = info.iconFileID,
							quality = num(info.quality) or 1, count = count, commodity = commodity,
							key = c.key, name = c.name, vendor = c.vendor, skipped = skipped[id] and true or false,
						}
						if commodity then byID[id] = e end
						items[#items + 1] = e
					end
				end
			end
		end
	end
	applyPrices()
end

---------------------------------------------------------------------------
-- Into the sell frame
---------------------------------------------------------------------------
local selectedKey -- the row last sent to the sell frame
local function rowKey(e) return e.commodity and ("c" .. e.id) or (e.bag .. ":" .. e.slot) end

local function sellFrame(e)
	local AH = AuctionHouseFrame
	return e.commodity and AH.CommoditiesSellFrame or AH.ItemSellFrame
end

local function toMax(f)
	if not f then return end
	if f.SetToMaxQuantity then pcall(f.SetToMaxQuantity, f) return end
	local qi = f.QuantityInput
	if qi and qi.MaxButton and qi.MaxButton:IsShown() then qi.MaxButton:Click() return end
	if qi and qi.SetQuantity and f.GetMaxQuantity then pcall(qi.SetQuantity, qi, f:GetMaxQuantity()) end
end

local function post(e, one)
	local AH = AuctionHouseFrame
	if not (AH and AH:IsShown()) then return end
	local loc = ItemLocation:CreateFromBagAndSlot(e.bag, e.slot)
	if not (C_Item.DoesItemExist(loc) and safe(C_AuctionHouse.IsSellItemValid, loc, false) == true) then return end
	selectedKey = rowKey(e)
	if AH.SetPostItem then
		AH:SetPostItem(loc)
	else
		local mode = e.commodity and AuctionHouseFrameDisplayMode.CommoditiesSell or AuctionHouseFrameDisplayMode.ItemSell
		AH:SetDisplayMode(mode)
		local f = sellFrame(e)
		if f and f.SetItem then f:SetItem(loc) end
	end
	-- (the sell frame sets its own quantity as the item loads: after that)
	C_Timer.After(0.05, function()
		local f = sellFrame(e)
		if one then
			if f and f.QuantityInput and f.QuantityInput.SetQuantity then pcall(f.QuantityInput.SetQuantity, f.QuantityInput, 1) end
		else
			toMax(f)
		end
	end)
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------
local panel, rows, offset, shownList = nil, {}, 0, {}
local filterText, viewSkipped = "", false

local function visibleList()
	wipe(shownList)
	local f = filterText:lower()
	for _, e in ipairs(items) do
		if e.skipped == viewSkipped and (f == "" or e.name:lower():find(f, 1, true)) then
			shownList[#shownList + 1] = e
		end
	end
	return shownList
end

local paint -- (below)

local function newRow(i)
	local r = CreateFrame("Button", nil, panel.list)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
	r:SetPoint("RIGHT", 0, 0)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(1, 1, 1, 0.06)
	r.hl:Hide()
	r.sel = r:CreateTexture(nil, "BACKGROUND", nil, 1)
	r.sel:SetAllPoints()
	r.sel:SetColorTexture(1, 0.82, 0.2, 0.14)
	r.sel:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(ROW_H - 4, ROW_H - 4)
	r.icon:SetPoint("LEFT", 2, 0)
	r.count = r:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	r.count:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", 1, -1)
	r.price = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.price:SetPoint("RIGHT", -4, 0)
	r.price:SetJustifyH("RIGHT")
	r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
	r.name:SetPoint("RIGHT", r.price, "LEFT", -4, 0)
	r.name:SetJustifyH("LEFT")
	r.name:SetWordWrap(false)
	r:SetScript("OnEnter", function(self)
		self.hl:Show()
		local e = self.entry
		if not e then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if e.link then GameTooltip:SetHyperlink(e.link) else GameTooltip:SetItemByID(e.id) end
		GameTooltip:AddLine(" ")
		if e.price then
			GameTooltip:AddLine(("Auction house: %s each, seen %s ago"):format(GetCoinTextureString(e.price), age(e.priceAt)), 1, 1, 1)
			if e.commodity and e.count > 1 then GameTooltip:AddLine(("All %d: %s"):format(e.count, GetCoinTextureString(e.value)), 1, 1, 1) end
		else
			GameTooltip:AddLine("No auction price seen yet: click to put it in the sell frame, which looks it up.", 0.6, 0.63, 0.68, true)
		end
		if e.vendor > 0 then GameTooltip:AddLine("Vendor: " .. GetCoinTextureString(e.vendor) .. " each", 0.6, 0.63, 0.68) end
		if e.skipped then
			GameTooltip:AddLine("Skipped. Click: back into the list", 0.4, 0.8, 1, true)
		else
			GameTooltip:AddLine("Click: sell all  |  Shift-click: sell one  |  Right-click: skip", 0.4, 0.8, 1, true)
		end
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function(self) self.hl:Hide() GameTooltip:Hide() end)
	r:SetScript("OnClick", function(self, button)
		local e = self.entry
		if not e then return end
		-- right-click skips; in the Skipped view any click brings it back
		if button == "RightButton" or e.skipped then
			local h = db().ahSkipped
			h[e.id] = not h[e.id] or nil
			for _, x in ipairs(items) do
				if x.id == e.id then x.skipped = h[e.id] and true or false end
			end
			GameTooltip:Hide()
			paint()
			return
		end
		post(e, IsShiftKeyDown())
		paint()
	end)
	rows[i] = r
	return r
end

function paint()
	if not panel or not panel:IsShown() then return end
	local list = visibleList()
	local n = math.max(1, math.floor((panel.list:GetHeight() or 300) / ROW_H))
	offset = math.max(0, math.min(offset, #list - n))
	local total, priced = 0, 0
	for _, e in ipairs(list) do
		if e.value then total = total + e.value priced = priced + 1 end
	end
	if viewSkipped then
		panel.sum:SetText(("%d skipped  |cff9aa1ad- click one to bring it back|r"):format(#list))
	else
		panel.sum:SetText(("%d to sell  |cff9aa1ad%d priced: ~|r%s"):format(#list, priced, short(total) ~= "" and short(total) or "0"))
	end
	local nSkipped = 0
	for _, e in ipairs(items) do if e.skipped then nSkipped = nSkipped + 1 end end
	panel.skipBtn:SetText(viewSkipped and "Back to the list" or ("Skipped (%d)"):format(nSkipped))
	panel.skipBtn:SetEnabled(viewSkipped or nSkipped > 0)
	panel.empty:SetText(viewSkipped and "Nothing skipped." or "Nothing in your bags the auction house will take.")
	for i = 1, n do
		local r = rows[i] or newRow(i)
		local e = list[offset + i]
		r.entry = e
		if e then
			r.icon:SetTexture(e.icon)
			r.icon:SetDesaturated(e.skipped)
			r.count:SetText(e.count > 1 and e.count or "")
			local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[e.quality]
			r.name:SetText((c and c.hex or "") .. e.name .. "|r")
			r.name:SetAlpha(e.skipped and 0.6 or 1)
			local txt
			if e.price then
				local vendorBetter = e.vendor > 0 and e.vendor >= e.price
				txt = short(e.value) .. " |cff6b7280" .. age(e.priceAt) .. "|r"
				if vendorBetter then txt = "|cffff9a4dvendor|r " .. txt end
			else
				txt = "|cff6b7280?|r"
			end
			r.price:SetText(txt)
			r.sel:SetShown(rowKey(e) == selectedKey)
			r:Show()
		else
			r:Hide()
		end
	end
	for i = n + 1, #rows do rows[i]:Hide() end
	panel.empty:SetShown(#list == 0)
end

local function refresh()
	if not panel or not panel:IsShown() then return end
	scan()
	paint()
end
local pending = false
local function refreshSoon()
	if pending then return end
	pending = true
	C_Timer.After(0.3, function() pending = false refresh() end)
end
-- a price came in: no bag scan, just the new prices and order
local repricePending = false
local function repriceSoon()
	if repricePending then return end
	repricePending = true
	C_Timer.After(0.3, function()
		repricePending = false
		if panel and panel:IsShown() then applyPrices() paint() end
	end)
end

-- the next row after the one just posted (it may be gone from the list now)
local function postNext()
	if not db().ahNext or not panel or not panel:IsShown() then return end
	local prev = selectedKey
	-- only when the post came from this list (not an item dragged in by hand)
	if not prev then return end
	scan()
	local pick
	for _, e in ipairs(items) do
		if not e.skipped and rowKey(e) ~= prev then pick = e break end
	end
	if pick then post(pick) end
	paint()
end

local function build()
	local AH = AuctionHouseFrame
	panel = CreateFrame("Frame", "VaruzForeverAuctionSell", AH, "BackdropTemplate")
	panel:SetWidth(W)
	panel:SetPoint("TOPLEFT", AH, "TOPRIGHT", 4, 0)
	panel:SetPoint("BOTTOMLEFT", AH, "BOTTOMRIGHT", 4, 0)
	panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
	panel:SetBackdropColor(0.05, 0.05, 0.06, 0.94)
	panel:SetBackdropBorderColor(1, 0.82, 0.2, 0.5)
	panel:EnableMouse(true)

	local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", PAD, -PAD)
	title:SetText("Sell from your bags")

	local search = CreateFrame("EditBox", nil, panel, "SearchBoxTemplate")
	search:SetHeight(20)
	search:SetPoint("TOPLEFT", PAD + 4, -28)
	search:SetPoint("RIGHT", -PAD, 0)
	search:HookScript("OnTextChanged", function(self)
		filterText = self:GetText() or ""
		offset = 0
		paint()
	end)

	panel.sum = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panel.sum:SetPoint("TOPLEFT", PAD, -54)

	panel.list = CreateFrame("Frame", nil, panel)
	panel.list:SetPoint("TOPLEFT", PAD, -70)
	panel.list:SetPoint("BOTTOMRIGHT", -PAD, 56)
	panel.list:EnableMouseWheel(true)
	panel.list:SetScript("OnMouseWheel", function(_, delta)
		offset = offset - delta * 3
		paint()
	end)
	panel.list:SetScript("OnSizeChanged", function() paint() end)

	panel.empty = panel.list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	panel.empty:SetPoint("TOP", 0, -20)
	panel.empty:SetWidth(W - 30)
	panel.empty:SetText("Nothing in your bags the auction house will take.")

	local function check(label, y, get, set, tip)
		local c = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
		c:SetSize(22, 22)
		c:SetPoint("BOTTOMLEFT", PAD - 2, y)
		c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		c.text:SetPoint("LEFT", c, "RIGHT", 2, 0)
		c.text:SetText(label)
		c:SetChecked(get())
		c:SetScript("OnClick", function(self) set(self:GetChecked()) end)
		c:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(label)
			GameTooltip:AddLine(tip, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		c:SetScript("OnLeave", function() GameTooltip:Hide() end)
		return c
	end
	check("Next after posting", 28, function() return db().ahNext end, function(v) db().ahNext = v and true or false end,
		"Once an auction is posted, the next item in this list goes into the sell frame, at its full quantity.")
	-- the skipped items: a view of their own, to bring any back
	local sb = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	sb:SetSize(W - 2 * PAD, 22)
	sb:SetPoint("BOTTOMLEFT", PAD, 6)
	sb:SetScript("OnClick", function()
		viewSkipped = not viewSkipped
		offset = 0
		paint()
	end)
	panel.skipBtn = sb

	panel:SetScript("OnShow", refresh)
	panel:Hide()
end

-- Shown on the Sell tab only (both sell frames).
local function sellMode()
	local AH = AuctionHouseFrame
	if not (AH and AH.GetDisplayMode and AuctionHouseFrameDisplayMode) then return false end
	local m = AH:GetDisplayMode()
	return m == AuctionHouseFrameDisplayMode.ItemSell or m == AuctionHouseFrameDisplayMode.CommoditiesSell
end
local function syncShown()
	if not panel then return end
	panel:SetShown(on() and sellMode() or false)
end

---------------------------------------------------------------------------
-- Events: prices from searches, bag changes, posts
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "BAG_UPDATE_DELAYED",
	"AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_SHOW" }) do
	pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a)
	if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
		local id = num(a)
		local r = id and safe(C_AuctionHouse.GetCommoditySearchResultInfo, id, 1)
		if type(r) == "table" then remember(id .. ":0:0:0", r.unitPrice) repriceSoon() end
	elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
		local key = keyOf(a)
		local n = num(safe(C_AuctionHouse.GetNumItemSearchResults, a)) or 0
		local best
		for i = 1, math.min(n, 20) do
			local r = safe(C_AuctionHouse.GetItemSearchResultInfo, a, i)
			local p = type(r) == "table" and (num(r.buyoutAmount) or num(r.bidAmount))
			if p and (not best or p < best) then best = p end
		end
		if best then remember(key, best) repriceSoon() end
	elseif event == "BAG_UPDATE_DELAYED" then
		refreshSoon()
	elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
		-- the posted items leave the bags a moment later
		C_Timer.After(0.6, postNext)
	elseif event == "AUCTION_HOUSE_SHOW" then
		wipe(slotCache) -- (fresh auction checks each visit)
		if not panel and on() and AuctionHouseFrame then
			build()
			hooksecurefunc(AuctionHouseFrame, "SetDisplayMode", syncShown)
		end
		syncShown()
	end
end)

ns.OnFeatureChanged(function(key)
	if key == "auctionSell" then syncShown() end
end)
