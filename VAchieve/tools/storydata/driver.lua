local handlers = {}
local KEYS = {ach="achievementID", crit="criteriaID", q="questID", hqt="questID", hqtbr="questID", n="npcID", o="objectID", h="headerID", m="mapID", i="itemID"}
local dummy; dummy = setmetatable({}, {__call=function() return {} end, __index=function() return dummy end})
local _ = setmetatable({}, {__index=function(t,k) return dummy end})
_.L = setmetatable({}, {__index=function(t,k) return k end})
_.AddEventHandler = function(name, fn) handlers[#handlers+1] = fn end
_.RaceIndex = setmetatable({}, {__index=function() return 0 end})
_.WOWAPI = setmetatable({}, {__index=function() return function() end end})
local function mk(field, hidden)
  return function(id, t, t2)
    if type(t) ~= "table" then t = (type(t2)=="table" and t2) or {} end
    if field then t[field] = id end
    if hidden then t.hidden = true end
    return t
  end
end
local names = {CreateAchievement="achievementID", CreateAchievementCriteria="criteriaID", CreateQuest="questID", CreateHQT="questID", CreateHQTBonusRep="questID", CreateNPC="npcID", CreateObject="objectID", CreateHeader="headerID", CreateCustomHeader="headerID", CreateMap="mapID", CreateItem="itemID", CreateCharacterUnlockQuest="questID"}
for fn, field in pairs(names) do _[fn] = mk(field, fn=="CreateHQT" or fn=="CreateHQTBonusRep") end
for _i, fn in ipairs({"CreateArtifact","CreateWarbandScene","CreateCategory","CreateConduit","CreateCharacterClass","CreateCharacterUnlockSpell","CreateCurrencyClass","CreateDecor","CreateEnsemble","CreateEnsembleSpell","CreateExploration","CreateFaction","CreateFilter","CreateFollower","CreateFlightPath","CreateGarrisonBuilding","CreateGarrisonMission","CreateHeirloom","CreateIllusion","CreateMountMod","CreateMount","CreateSpecies","CreateProfession","CreateRecipe","CreateRuneforgeLegendary","CreateItemSource","CreateSpell","CreateTitle","CreateToy"}) do _[fn] = mk(nil) end
return _, handlers
