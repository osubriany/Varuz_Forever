-- Varuz Forever: tank route, step 1 of 2 for the dungeon data.
--
-- The .toc loads this season's dungeon files straight from the installed
-- Mythic Dungeon Tools folder (it works even with that addon turned off), so
-- nothing of theirs is copied here and enemy numbers always match its routes.
-- Those files fill in the table every addon file is given; this makes the
-- fields they expect. Data.lua right after keeps the few parts needed and
-- throws the rest away. Without MDT installed the files are simply missing.

local ADDON, ns = ...

ns.AddonName = "MythicDungeonTools" -- (their map pictures' folder)
ns.L = setmetatable({}, { __index = function(_, k) return k end })
for _, k in ipairs({ "dungeonList", "mapInfo", "dungeonMaps", "dungeonSubLevels", "dungeonTotalCount", "mapPOIs", "dungeonEnemies" }) do ns[k] = {} end
ns.dungeonZones = {}
function ns:RegisterDungeonLocation(idx, where) ns.dungeonZones[idx] = type(where) == "table" and where.zoneIds or nil end
