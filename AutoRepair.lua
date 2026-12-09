-- Auto repair. Opening a vendor that repairs fixes your gear when Auto repair
-- is on. Guild funds first: the guild bank pays when your rank may repair
-- from it and today's allowance (and the bank) covers the whole bill. If not,
-- your own gold pays, and chat says why.

local _, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("AutoRepair") -- timed under /varuz perf deep

local P = "|cff66ccffVaruz_Forever|r: "
local tried

local function secret(v)
	return ns.isSecret and ns.isSecret(v) or false
end

local function plain(v)
	if secret(v) or type(v) ~= "number" then return nil end
	return v
end

local function money(copper)
	if GetCoinTextureString then
		local ok, text = pcall(GetCoinTextureString, copper)
		if ok and type(text) == "string" and not secret(text) then return text end
	end
	local g = math.floor(copper / 10000)
	local s = math.floor(copper / 100) % 100
	local c = copper % 100
	local parts = {}
	if g > 0 then parts[#parts + 1] = g .. "g" end
	if g > 0 or s > 0 then parts[#parts + 1] = s .. "s" end
	parts[#parts + 1] = c .. "c"
	return table.concat(parts, " ")
end

local function say(text)
	print(P .. text)
end

-- Guild repair is available only when CanGuildBankRepair returns a real
-- true. A missing function, an error, a secret value, or false means the
-- guild bank cannot pay, so the repair uses the player's gold instead.
local function guildRepairAvailable()
	if not (IsInGuild and IsInGuild()) then return false end
	if type(CanGuildBankRepair) ~= "function" then return false end
	local ok, can = pcall(CanGuildBankRepair)
	if not ok or secret(can) or not can then return false end
	return true
end

-- Can the guild pay the bill today? true, or false + why. The allowance is
-- what your rank may still withdraw today (-1: no limit); the bank's own
-- gold is only known once its window has been opened (0 until then).
local function guildCovers(cost)
	local left = GetGuildBankWithdrawMoney and plain(GetGuildBankWithdrawMoney())
	if left and left >= 0 and left < cost then
		return false, "today's guild repair allowance (" .. money(left) .. ") is short"
	end
	local bank = GetGuildBankMoney and plain(GetGuildBankMoney())
	if bank and bank > 0 and bank < cost then
		return false, "the guild bank is short"
	end
	return true
end

local function payWithGold(cost)
	local mine = GetMoney and plain(GetMoney())
	if mine and mine < cost then
		say("repair costs " .. money(cost) .. " and you don't have it")
		return
	end
	if not pcall(RepairAllItems) then return end
	-- RepairAllItems already ran. GetRepairAllCost can still show that bill,
	-- or a new one from something just looted. That is not a failed repair.
	say("repaired for " .. money(cost))
end

local function repair()
	if tried then return end
	if not (ns.F and ns.F("autoRepair")) then return end
	if MerchantFrame and MerchantFrame.IsShown and not MerchantFrame:IsShown() then return end
	if not (CanMerchantRepair and CanMerchantRepair()) then return end
	if not (GetRepairAllCost and RepairAllItems) then return end
	local cost = plain(GetRepairAllCost())
	if not cost or cost <= 0 then return end
	tried = true
	if ns.F("guildRepair") and guildRepairAvailable() then
		local covers, why = guildCovers(cost)
		if covers and pcall(RepairAllItems, true) then
			-- the bill updates a moment later: check it then
			C_Timer.After(0.5, function()
				local left = plain(GetRepairAllCost())
				if left and left > 0 then
					say("guild funds didn't cover it; paying with your gold")
					payWithGold(left)
				else
					say("repaired for " .. money(cost) .. " from guild funds")
				end
			end)
			return
		end
		if why then say(why .. "; paying with your gold") end
	end
	payWithGold(cost)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("MERCHANT_SHOW")
ev:RegisterEvent("MERCHANT_UPDATE")
ev:RegisterEvent("MERCHANT_CLOSED")
ev:SetScript("OnEvent", function(_, event)
	if event == "MERCHANT_CLOSED" then
		tried = false
		return
	end
	-- The repair cost arrives with the vendor, a moment after the window opens.
	C_Timer.After(0.2, repair)
end)
