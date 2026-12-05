-- Runs in plain Lua with stand-ins for the WoW API, not in the game.
---@diagnostic disable: unknown-diag-code, undefined-global, create-global, redefined-local, redundant-parameter, missing-parameter
local dir = arg[1]
time = os.time
local frames = {}
function CreateFrame() local f = {} function f:RegisterEvent() end function f:UnregisterEvent() end function f:SetScript(k, fn) self[k]=fn end frames[#frames+1]=f return f end
C_Timer = { After=function(_, fn) fn() end, NewTimer=function(_, fn) fn(); return {} end }
function wipe(t) for k in pairs(t) do t[k]=nil end return t end
function CopyTable(t) local r={} for k,v in pairs(t) do r[k]= type(v)=="table" and CopyTable(v) or v end return r end
function hooksecurefunc() end
Enum = { BagIndex = { Backpack=0, CharacterBankTab_1=6 }, GameRule = { PvPRuleset=1, RPRuleset=2, HardcoreRuleset=3 } }
C_GameRules = { IsGameRuleActive=function(r) return r == 1 end }
Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
function RegionalUniqueNamesEnabled() return true end
C_Container = { GetContainerNumSlots=function() return 0 end, GetContainerNumFreeSlots=function() return 0, 0 end }
C_Item = { GetItemInfoInstant=function() end, GetItemClassInfo=function() end, GetItemSubClassInfo=function() end }
function UnitName() return "Anna", "Smith" end
function GetNormalizedRealmName() return "Someserver" end
function GetRealmName() return "Someserver" end
function UnitClass() return "Hunter","HUNTER" end
function UnitFactionGroup() return "Horde" end
function UnitLevel() return 12 end
function GetMoney() return 1 end
function print(...) io.write("[print] ", table.concat({...}, " "), "\n") end
SlashCmdList = {}
-- saved data from v1.0.0: legacy first-name-only entry + a Syndicator-imported pair
BankDistroDB = { chars = {
  ["Anna-Someserver"]   = { name="Anna", realm="Someserver", bags={}, bank={}, mail={} },
  ["Anna Banker-PvP"]   = { name="Anna Banker", realm="PvP", faction="Horde", bags={}, bank={}, mail={} },
  ["Anna Smith-PvP"]   = { name="Anna Smith", realm="PvP", faction="Horde", bags={}, bank={}, mail={} },
}, rules = { cat = { ["7:5"]="Anna-Someserver", ["7:7"]="Anna Banker-PvP" }, item = {} } }
local ns = {}
assert(loadfile(dir.."/Core.lua"))("BankDistro", ns)
ns.UI = {}
local ev = frames[1]
ev.OnEvent(ev, "ADDON_LOADED", "BankDistro")
ev.OnEvent(ev, "PLAYER_LOGIN")
local keys = {} for k in pairs(ns.db.chars) do keys[#keys+1]=k end table.sort(keys)
print("chars: "..table.concat(keys, ", "))
assert(ns.meKey == "Anna Smith-PvP", ns.meKey)
assert(#keys == 2, "legacy entry removed, no duplicate")
assert(ns.db.rules.cat["7:5"] == nil and ns.db.rules.cat["7:7"] == "Anna Banker-PvP")
assert(ns.MailName(ns.db.chars["Anna Banker-PvP"]) == "Anna Banker")
for _, s in ipairs({"Anna Banker", "anna banker", "Anna-Banker", "Anna Banker-PvP"}) do
  assert(ns.FindCharByMailName(s) == "Anna Banker-PvP", s) end
assert(ns.FindCharByMailName("Anna") == nil)
assert(ns.db.version == 2, "old data migrated once")
print("SURNAME OK")
