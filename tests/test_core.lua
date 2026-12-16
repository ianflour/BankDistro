-- Runs in plain Lua with stand-ins for the WoW API, not in the game.
---@diagnostic disable: unknown-diag-code, undefined-global, create-global, redefined-local, redundant-parameter, missing-parameter
local dir = arg[1]
time = os.time
-- ---- WoW API stubs ----
local frames = {}
function CreateFrame() local f = {events={}} 
  function f:RegisterEvent(e) self.events[e]=true end
  function f:UnregisterEvent(e) self.events[e]=nil end
  function f:SetScript(k, fn) self[k]=fn end
  frames[#frames+1]=f; return f end
C_Timer = { After=function(_, fn) fn() end, NewTimer=function(_, fn) fn(); return {} end, NewTicker=function() return {} end }
StaticPopupDialogs = {}; POPUPS = {}; function StaticPopup_Show(...) POPUPS[#POPUPS+1] = {...} end
function wipe(t) for k in pairs(t) do t[k]=nil end return t end
function CopyTable(t) local r={} for k,v in pairs(t) do r[k]= type(v)=="table" and CopyTable(v) or v end return r end
function hooksecurefunc(name, fn) local orig=_G[name]; _G[name]=function(...) local r=orig(...); fn(...); return r end end
Enum = { BagIndex = { Backpack=0, Bag_1=1, Bag_2=2, Bag_3=3, Bag_4=4, ReagentBag=5, CharacterBankTab_1=6, CharacterBankTab_2=7 } }
local cont = { [0] = { {itemID=2589, stackCount=20, quality=1, hyperlink="|Hitem:2589|h[Linen Cloth]|h"},
                       {itemID=2770, stackCount=10, quality=1, hyperlink="|Hitem:2770|h[Copper Ore]|h"},
                       {itemID=6948, stackCount=1, isBound=true, hyperlink="|Hitem:6948|h[Hearthstone]|h"} },
               [6] = { {itemID=2589, stackCount=40, hyperlink="|Hitem:2589|h[Linen Cloth]|h"}, false } }
C_Container = {
  GetContainerNumSlots=function(b) return cont[b] and #cont[b] or 0 end,
  GetContainerItemInfo=function(b,s) local i = cont[b] and cont[b][s]; return i or nil end,
  GetContainerItemID=function(b,s) local i = cont[b] and cont[b][s]; return i and i.itemID or nil end,
  GetContainerNumFreeSlots=function(b) return 0, 0 end,
  PickupContainerItem=function() end, UseContainerItem=function() end }
local classes = { [2589]={7,5}, [2770]={7,7}, [6948]={15,0}, [765]={7,9} }
C_Item = { GetItemInfoInstant=function(id) local c=classes[id]; if not c then return end return id,nil,nil,nil,134400,c[1],c[2] end,
  GetItemInfo=function() return nil end, RequestLoadItemDataByID=function() end, GetItemIconByID=function() return 1 end,
  GetItemClassInfo=function(c) return ({[7]="Trade Goods",[15]="Miscellaneous"})[c] end,
  GetItemSubClassInfo=function(c,s) return ({[5]="Cloth",[7]="Metal & Stone",[9]="Herb"})[s] end }
function UnitName() return "Mainy" end
function GetNormalizedRealmName() return "Forever" end
function GetRealmName() return "Forever" end
function UnitClass() return "Warrior","WARRIOR" end
function UnitFactionGroup() return "Alliance" end
function UnitLevel() return 60 end
function GetMoney() return 12345 end
function InCombatLockdown() return false end
function ClearCursor() end
local sent = {}
function SendMail(to) end
function GetSendMailItem(i) if i==1 then return "Linen", 2589, 1, 20 end end
SlashCmdList = {}
-- ---- load addon ----
local ns = {}
for _, f in ipairs({"Core.lua","Rules.lua","Mail.lua","Viewer.lua"}) do assert(loadfile(dir.."/"..f))("BankDistro", ns) end
ns.UI = { Show=function() end, Toggle=function() end }
local ev = frames[1]
ev.OnEvent(ev, "ADDON_LOADED", "BankDistro")
ev.OnEvent(ev, "PLAYER_LOGIN")
assert(ns.me.bags[2589] == 20, "bag scan")
ev.OnEvent(ev, "BANKFRAME_OPENED")
assert(ns.me.bank[2589] == 40, "bank scan")
-- other chars
ns.db.chars["Clothbank-Forever"] = { name="Clothbank", realm="Forever", faction="Alliance", class="MAGE", bags={}, bank={[2589]=200}, mail={}, boundBags={}, boundBank={} }
ns.db.chars["Orebank-Forever"]   = { name="Orebank", realm="Forever", faction="Alliance", class="ROGUE", bags={[2589]=5}, bank={}, mail={}, boundBags={}, boundBank={} }
ns.db.chars["Hordie-Forever"]    = { name="Hordie", realm="Forever", faction="Horde", class="SHAMAN", bags={[2770]=7}, bank={}, mail={}, boundBags={}, boundBank={} }
ns.SetCategoryHome("7:5", "Clothbank-Forever")
ns.SetCategoryHome("7:7", "Orebank-Forever")
ns.SetCategoryHome("15", "Orebank-Forever") -- hearthstone class; bound -> excluded
assert(ns.GetHome(2589) == "Clothbank-Forever")
ns.SetItemHome(2589, "Orebank-Forever"); assert(ns.GetHome(2589) == "Orebank-Forever", "item override"); ns.SetItemHome(2589, nil)
local agg = ns.Aggregate()
assert(agg[2589].total == 265, "total "..agg[2589].total)
assert(ns.IsMisplaced(agg[2589]))
local plan = ns.BuildPlan()
for _, g in ipairs(plan) do
  local t = {}
  for _, e in ipairs(g.items) do t[#t+1] = e.id..":bags"..e.bags.."/bank"..e.bank end
  print(g.from.." -> "..g.to..(g.cross and " (cross)" or "").."  "..table.concat(t, ", "))
end
-- leaving items out of distribution
local planned = #plan
ns.SetCategoryExcluded("7:5", true)
assert(ns.IsExcluded(2589) and ns.GetHome(2589) == nil, "category left out")
assert(not ns.IsMisplaced(ns.Aggregate()[2589]), "left out: never misplaced")
assert(#ns.BuildPlan() < planned, "left-out items drop out of the plan")
assert(not ns.OutgoingSlots(ns.PLAYER_BAGS)["Clothbank-Forever"], "nothing mailed")
assert(ns.Aggregate()[2589].total == 265, "still counted")
ns.SetItemDistributed(2589, true)
assert(ns.db.rules.skipItem[2589] == false and ns.GetHome(2589) == "Clothbank-Forever", "distributed anyway")
ns.SetItemDistributed(2589, false)
assert(ns.db.rules.skipItem[2589] == nil and ns.IsExcluded(2589), "back to the category: no own rule")
ns.SetCategoryExcluded("7:5", false)
ns.SetCategoryExcluded("7", true)
assert(ns.IsCategoryExcluded("7:5") and ns.IsExcluded(2589), "whole class left out")
ns.SetCategoryExcluded("7", false)
ns.SetItemDistributed(2589, false)
assert(ns.db.rules.skipItem[2589] == true and ns.IsExcluded(2589), "single item left out")
ns.SetItemDistributed(2589, true)
assert(ns.db.rules.skipItem[2589] == nil and not ns.IsExcluded(2589) and #ns.BuildPlan() == planned, "all back")
-- hold amounts: keep some on a character, send only the rest (the bank is emptied first)
local function MineToCloth()
  for _, g in ipairs(ns.BuildPlan()) do
    if g.from == "Mainy-Forever" and g.to == "Clothbank-Forever" then return g.items[1] end
  end
end
ns.SetHold("Mainy-Forever", 2589, 30)
local e = MineToCloth()
assert(e and e.bank == 30 and e.bags == 0, "hold 30 of 60: 30 leave, all from the bank")
assert(not ns.OutgoingSlots(ns.PLAYER_BAGS)["Clothbank-Forever"], "the bags keep their 20")
ns.SetHold("Mainy-Forever", 2589, 70)
assert(MineToCloth() == nil, "holding more than owned: nothing moves")
ns.db.chars["Orebank-Forever"].bags[2589] = nil; ns.Changed()
assert(not ns.IsMisplaced(ns.Aggregate()[2589]), "held items aren't misplaced")
ns.db.chars["Orebank-Forever"].bags[2589] = 5; ns.Changed()
ns.SetHold("Mainy-Forever", 2589, nil)
assert(ns.db.rules.hold["Mainy-Forever"] == nil, "empty hold table removed")
e = MineToCloth(); assert(e.bags == 20 and e.bank == 40, "no hold: everything")
-- deposit keeps the held amount in the bags
ns.SetCategoryHome("7:5", "Mainy-Forever")
assert(#ns.HomeSlotsInBags() == 1, "deposit the linen stack")
ns.SetHold("Mainy-Forever", 2589, 10)
assert(#ns.HomeSlotsInBags() == 0, "a 20-stack would leave fewer than 10 in the bags")
ns.SetHold("Mainy-Forever", 2589, nil)
ns.SetCategoryHome("7:5", "Clothbank-Forever")

-- ordered rules
C_Item.GetItemInfo = function(id)
  if id == 2589 then return "Linen Cloth", nil, 1, 5, nil, nil, nil, nil, nil, nil, nil, nil, nil, 0 end
  if id == 2770 then return "Copper Ore", nil, 1, 10, nil, nil, nil, nil, nil, nil, nil, nil, nil, 0 end
end
ns.SaveRule({ to = "Orebank-Forever", cat = "7:5" })
local h, src = ns.GetHome(2589)
assert(h == "Orebank-Forever" and src == "rule", "a rule beats the category home")
ns.SetItemHome(2589, "Clothbank-Forever"); assert(ns.GetHome(2589) == "Clothbank-Forever", "item exception beats rules"); ns.SetItemHome(2589, nil)
ns.ToggleRule(1); assert(ns.GetHome(2589) == "Clothbank-Forever", "a switched-off rule is skipped"); ns.ToggleRule(1)
ns.SaveRule({ to = "Mainy-Forever", minQ = 2 })
ns.MoveRule(2, -1)
assert(ns.db.rules.list[1].minQ == 2, "moved up")
assert(ns.GetHome(2589) == "Orebank-Forever", "quality too low: next rule")
ns.db.rules.list[1] = { to = "Mainy-Forever", minIlvl = 1, maxIlvl = 4 }; ns.Changed()
assert(ns.GetHome(2589) == "Orebank-Forever", "item level 5 is outside 1-4")
ns.db.rules.list[1] = { to = "Mainy-Forever", bind = "none", cat = "7" }; ns.Changed()
assert(ns.GetHome(2589) == "Mainy-Forever" and ns.GetHome(2770) == "Mainy-Forever", "class-wide rule, doesn't bind")
assert(ns.RuleConditions(ns.db.rules.list[1]):find("doesn't bind"), "rule text")
assert(ns.RuleCounts()[1] == 2, "rule decides two item types")
ns.DeleteRule(1); ns.DeleteRule(1)
assert(#ns.db.rules.list == 0 and ns.GetHome(2589) == "Clothbank-Forever", "rules gone")
ns.db.chars["Tmp-Forever"] = { name = "Tmp", realm = "Forever", faction = "Alliance", bags = {}, bank = {}, mail = {}, boundBags = {}, boundBank = {} }
ns.SaveRule({ to = "Tmp-Forever" }); ns.SetHold("Tmp-Forever", 2589, 3); ns.db.ui.goldChar = "Tmp-Forever"
ns.DeleteChar("Tmp-Forever")
assert(#ns.db.rules.list == 0 and not ns.db.rules.hold["Tmp-Forever"] and ns.db.ui.goldChar == nil, "forgetting a character removes its rules")

-- gold routing
ns.db.ui.goldChar = "Clothbank-Forever"
assert(ns.GoldToSend() == nil, "1 gold is below the 100 gold reserve")
ns.db.ui.goldReserve = 0
local gk, amount = ns.GoldToSend()
assert(gk == "Clothbank-Forever" and amount == 10000, "whole gold above the reserve, postage left")
ns.db.ui.goldChar = "Hordie-Forever"; assert(ns.GoldToSend() == nil, "other faction")
ns.db.ui.goldChar = "Mainy-Forever"; assert(ns.GoldToSend() == nil, "not to yourself")
ns.db.ui.goldChar, ns.db.ui.goldReserve = nil, 1000000

-- inbox filters
local inbox = {
  { "Orebank", "Ore", 0, 0, 30, true },          -- from an alt, items
  { "Auction House", "Sold", 5000, 0, 30, false },-- AH gold
  { "Stranger", "Hi", 0, 500, 30, true },        -- COD
}
function GetInboxHeaderInfo(i) local m = inbox[i]; if not m then return end return nil, nil, m[1], m[2], m[3], m[4], m[5], m[6] end
function GetInboxInvoiceInfo(i) if i == 2 then return "seller" end end
assert(ns.InboxMatches(1, "mine") and not ns.InboxMatches(2, "mine"), "from my characters")
assert(ns.InboxMatches(2, "gold") and not ns.InboxMatches(1, "gold"), "gold only")
assert(ns.InboxMatches(2, "ah") and not ns.InboxMatches(1, "ah"), "auction house")
assert(ns.InboxMatches(1, "all") and not ns.InboxMatches(3, "all"), "COD never collected")

-- slot layouts and search
local bags = ns.me.layout.bags
assert(bags[1].bag == 0 and bags[1].size == 3, "backpack layout")
local lid, lcount = ns.UnpackSlot(bags[1][1])
assert(lid == 2589 and lcount == 20 and ns.UnpackSlot(bags[1][3]) == 6948, "slots keep id and count, ignored items too")
assert(ns.me.layout.bank[1].bag == 6 and ns.me.layout.bank[1][2] == nil, "bank tab layout with an empty slot")
local found = ns.FindItems("2589")
assert(#found == 1 and found[1].total == 265 and found[1].where[1].key == "Clothbank-Forever", "find by ID, biggest holder first")
assert(ns.FindCharByText("cloth") == "Clothbank-Forever" and ns.FindCharByText("") == "Mainy-Forever", "character by name")

local out = ns.OutgoingSlots(ns.PLAYER_BAGS)
assert(#out["Clothbank-Forever"] == 1 and #out["Orebank-Forever"] == 1 and not out["Mainy-Forever"], "outgoing")
assert(ns.FindCharByMailName("clothbank") == "Clothbank-Forever")
assert(ns.FindCharByMailName("Clothbank-Forever") == "Clothbank-Forever")
assert(ns.MailName(ns.db.chars["Clothbank-Forever"]) == "Clothbank")
-- outgoing mail tracking
SendMail("Clothbank", "s", "")
ev.OnEvent(ev, "MAIL_SEND_SUCCESS")
assert(ns.db.chars["Clothbank-Forever"].mail[2589] == 20, "mail tracked")
-- the send is logged with its contents, and the recipient gets a 30-day letter that can be returned to us
local log = ns.db.mailLog
assert(#log == 1 and log[1].kind == "sent" and log[1].to == "Clothbank" and log[1].toKey == "Clothbank-Forever" and log[1].items[2589] == 20, "mail log")
local letters = ns.db.chars["Clothbank-Forever"].letters
assert(#letters == 1 and letters[1].items[2589] == 20 and letters[1].from == ns.me.name, "letter recorded")
assert(math.abs(letters[1].exp - (time() + 30 * 86400)) < 5, "30 days")
assert(ns.MailDaysLeft(ns.db.chars["Clothbank-Forever"]) == 30, "days left")
assert(#ns.ExpiringLetters(2) == 0, "nothing expires soon")
letters[1].exp = time() + 36 * 3600
assert(#ns.ExpiringLetters(2) == 1, "expires within 2 days")
ns.TooltipCharName = ns.TooltipCharName or function(k) return k end; ns.CheckMailPopup()
assert(#POPUPS == 1, "pop-up shown")
ns.TooltipCharName = ns.TooltipCharName or function(k) return k end; ns.CheckMailPopup()
assert(#POPUPS == 1, "each letter warns once per session")
assert(ns.FormatTimeLeft(36 * 3600) == "|cffff40401d|r" and ns.FormatTimeLeft(5 * 3600) == "|cffff40405h|r", "time left")
assert(ns.CanReturnLetter({ from = "Mainy" }) == false, "own letters can't go back to yourself")
assert(ns.CanReturnLetter({ from = "Orebank" }) == true, "letter from an alt can be returned")
assert(ns.CanReturnLetter({ from = "Orebank", returned = true }) == false, "already returned once")
assert(ns.CanReturnLetter({ from = "Orebank", cod = 100 }) == false, "COD is left alone")
assert(ns.CanReturnLetter({ from = "Auction House" }) == false, "system mail")
ns.me.ignoreSource = true; assert(#ns.BuildPlan() == 2, "ignore source")
ns.DeleteChar("Orebank-Forever"); assert(ns.db.rules.cat["7:7"] == nil, "delete cleans rules")
assert(ns.db.version == 2, "fresh install is marked migrated, the 1.0 clean-up never runs")
-- An item neither the client files nor ForeverDB know gets its class from the server's item data.
do
  local saved, asked = C_Item.GetItemInfo, {}
  C_Item.RequestLoadItemDataByID = function(id) asked[id] = true end
  C_Item.GetItemInfo = function() return nil end
  assert(ns.ItemClass(999001) == nil and asked[999001] and ns.classPending[999001], "unknown item: asks the server")
  C_Item.GetItemInfo = function(id)
    if id == 999001 then return "New Thing", nil, 2, 1, 1, "Trade Goods", "Herb", 20, "", 134400, 5, 7, 9 end
  end
  local c, s = ns.ItemClass(999001)
  assert(c == 7 and s == 9, "class from the server's item data")
  C_Item.GetItemInfo = saved
end
print("ALL OK")
