-- Runs in plain Lua with stand-ins for the WoW API, not in the game.
---@diagnostic disable: unknown-diag-code, undefined-global, create-global, redefined-local, redundant-parameter, missing-parameter
local dir = arg[1]
time = os.time
C_SpellBook = { IsSpellKnown = function() return false end }
GetMoneyString = function(m) return tostring(m) end
local frames = {}
function CreateFrame() local f = {} function f:RegisterEvent() end function f:UnregisterEvent() end function f:SetScript(k, fn) self[k]=fn end frames[#frames+1]=f return f end
C_Timer = { After=function(_, fn) fn() end, NewTimer=function(_, fn) fn(); return {} end, NewTicker=function() return {} end }
StaticPopupDialogs = {}; POPUPS = {}; function StaticPopup_Show(...) POPUPS[#POPUPS+1] = {...} end
function wipe(t) for k in pairs(t) do t[k]=nil end return t end
function CopyTable(t) local r={} for k,v in pairs(t) do r[k]= type(v)=="table" and CopyTable(v) or v end return r end
function hooksecurefunc() end
function InCombatLockdown() return false end
function BreakUpLargeNumbers(n) return tostring(n) end
Enum = { BagIndex = { Backpack=0, CharacterBankTab_1=6 } }
local cont = { [0] = {
  {itemID=2589, stackCount=20, hyperlink="|Hitem:2589|h[Linen Cloth]|h"},
  {itemID=2589, stackCount=20, hyperlink="|Hitem:2589|h[Linen Cloth]|h"},
  {itemID=2770, stackCount=20, hyperlink="|Hitem:2770|h[Copper Ore]|h"},
  {itemID=2770, stackCount=5, hyperlink="|Hitem:2770|h[Copper Ore]|h"},
  {itemID=4306, stackCount=20, hyperlink="|Hitem:4306|h[Silk Cloth]|h"} } }
C_Container = {
  GetContainerNumSlots=function(b) return cont[b] and #cont[b] or 0 end,
  GetContainerItemInfo=function(b,s) return cont[b] and cont[b][s] or nil end,
  GetContainerNumFreeSlots=function(b) return 3, 0 end }
local classes = { [2589]={7,5}, [4306]={7,5}, [2770]={7,7} }
C_Item = { GetItemInfoInstant=function(id) local c=classes[id]; if c then return id,nil,nil,nil,1,c[1],c[2] end end,
  GetItemClassInfo=function() end, GetItemSubClassInfo=function() end,
  GetItemInfo=function(id) if id==2589 then return "Linen Cloth",nil,1,nil,nil,nil,nil,nil,nil,nil,1 end end,
  GetItemMaxStackSizeByID=function() return 20 end, RequestLoadItemDataByID=function() end }
-- Auctionator: Linen 2c (not worth mailing: 20*2=40 <= 20*1+30), Silk 50c, Ore 30c
Auctionator = { API = { v1 = { GetAuctionPriceByItemID=function(_, id) return ({[2589]=2,[4306]=50,[2770]=30})[id] end,
  GetVendorPriceByItemID=function() return nil end, GetDisenchantPriceByItemID=function() return nil end } } }
function UnitName() return "Anna", "Smith" end
function RegionalUniqueNamesEnabled() return true end
Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
function UnitClass() return "Hunter","HUNTER" end
function UnitFactionGroup() return "Horde" end
function UnitLevel() return 60 end
function GetMoney() return 1 end
function GetProfessions() return 1, 2 end
function GetProfessionInfo(i) if i==1 then return "Mining",nil,150,nil,nil,nil,186 end return "Skinning",nil,100,nil,nil,nil,393 end
local printed = {}
function print(...) printed[#printed+1] = table.concat({...}, " ") end
SlashCmdList = {}
local ns = {}
for _, f in ipairs({"Core.lua","Rules.lua","Data/ItemClasses.lua","Data/Reagents.lua","Data/Recipes.lua","Value.lua","Professions.lua","Space.lua","Guild.lua","Mail.lua","Tooltip.lua","Alerts.lua","Demo.lua","Export.lua","Viewer.lua"}) do assert(loadfile(dir.."/"..f))("BankDistro", ns) end
ns.UI = {}
local ev = frames[1]
ev.OnEvent(ev, "ADDON_LOADED", "BankDistro")
local now = time()
ns.db.chars["Anna Banker-PvE"] = { name="Anna Banker", realm="PvE", faction="Horde", class="MAGE", bags={}, bank={[2589]=100}, mail={[4306]=1},
  boundBags={}, boundBank={}, bankScanned=now-10*86400, bankSpace={free=2,total=48}, bagSpace={free=0,total=64}, mailExpiry=now+2*86400,
  profs={[197]=200} }
ns.db.chars["Anna Seller-PvE"] = { name="Anna Seller", realm="PvE", faction="Horde", class="ROGUE", bags={[2770]=10}, bank={}, mail={},
  boundBags={}, boundBank={}, bankScanned=now }
ev.OnEvent(ev, "PLAYER_LOGIN")
assert(ns.meKey == "Anna Smith-PvE")
assert(ns.me.bagSpace.free == 15, "bag space recorded: "..ns.me.bagSpace.free)
assert(ns.me.profs[186] == 150, "professions scanned")

-- homes: cloth -> banker; suggestions for ore -> me (Mining), leather -> me (Skinning)
ns.SetCategoryHome("7:5", "Anna Banker-PvE")
local sug = ns.SuggestHomes({"7:5","7:7","7:6"})
assert(sug["7:5"] == nil, "existing home untouched")
assert(sug["7:7"].char == "Anna Smith-PvE" and sug["7:7"].prof == "Mining", "ore suggestion")
assert(sug["7:6"].char == "Anna Smith-PvE", "leather suggestion")

-- vendor skip: linen (2c) is not worth mailing, silk is
assert(ns.SkipMail(2589, 20) == true and ns.SkipMail(4306, 20) == false)
local out = ns.OutgoingSlots(ns.PLAYER_BAGS)
assert(#out["Anna Banker-PvE"] == 1 and out["Anna Banker-PvE"][1].id == 4306, "only silk goes out")
local plan, skipped = ns.BuildPlan()
assert(skipped == 1, "linen skipped in plan")

-- capacity: banker has 2 free, 1 stack incoming -> fine; make it 0 free
ns.db.chars["Anna Banker-PvE"].bankSpace.free = 0
plan = ns.BuildPlan()
local g = plan[1]; assert(g.to == "Anna Banker-PvE" and g.spaceNeeded == 1 and g.spaceFree == 0, "space warning data")

-- surplus: ore home = me, keep 20 ore; seller holds 10 -> total 35, surplus 15-10... total=45 (me 25 + seller 10)
ns.SetCategoryHome("7:7", ns.meKey)
ns.db.ui.sellChar = "Anna Seller-PvE"
ns.SetCap(2770, 20)
local moves = ns.SurplusMoves()
assert(moves[ns.meKey][2770].amount == 5, "surplus = 35-20-10 = 5, got "..tostring(moves[ns.meKey] and moves[ns.meKey][2770].amount))
out = ns.OutgoingSlots(ns.PLAYER_BAGS)
assert(#out["Anna Seller-PvE"] == 1 and out["Anna Seller-PvE"][1].count == 5, "only the 5-stack fits the surplus")
plan = ns.BuildPlan()
local sellGroup; for _, gg in ipairs(plan) do if gg.sell then sellGroup = gg end end
assert(sellGroup and sellGroup.items[1].bags == 5, "sell group in plan")
-- seller keeps its ore (not sent home)
for _, gg in ipairs(plan) do assert(not (gg.from == "Anna Seller-PvE" and gg.to == ns.meKey), "seller not asked to send ore home") end

-- warnings
local w = table.concat(ns.CollectWarnings(), "\n")
assert(w:find("expires in 2 day"), "mail expiry warning")
assert(w:find("almost full"), "full bank warning")
assert(w:find("7%+ days"), "stale warning")
print("value of banker: "..ns.ShortMoney(ns.CharValue("Anna Banker-PvE")))
-- hidden characters
ns.SetHidden("Anna Seller-PvE", true)
for _, k in ipairs(ns.SortedChars(false)) do assert(k ~= "Anna Seller-PvE", "hidden not listed") end
local found; for _, k in ipairs(ns.SortedChars(false, true)) do if k == "Anna Seller-PvE" then found = true end end
assert(found, "hidden listed with includeHidden")
assert(not ns.Aggregate()[2770].counts["Anna Seller-PvE"], "hidden left out of totals")
for _, gg in ipairs(ns.BuildPlan()) do assert(gg.from ~= "Anna Seller-PvE", "hidden not a source") end
ns.SetHidden("Anna Seller-PvE", false)
assert(ns.Aggregate()[2770].counts["Anna Seller-PvE"], "shown again")
-- professions that use an item
local uses = ns.ItemUses(2318) -- Light Leather
assert(uses and uses[1].name == "Leatherworking" and uses[1].n > 10, "light leather -> leatherworking")
assert(ns.ItemUses(999999) == nil, "unknown item has no uses")
ns.db.chars["Anna Banker-PvE"].profs = { [171] = 150 }; ns.Changed()
ns.SetItemHome(2318, "Anna Banker-PvE")
io.write("home=", tostring(ns.GetHome(2318)), " uses=", tostring(ns.ItemUses(2318)), " prof=", tostring(ns.db.chars[ns.GetHome(2318) or ""] and ns.db.chars[ns.GetHome(2318)].profs), "\n"); assert(ns.HomeLacksProfession(2318), "alchemist home lacks leatherworking")
ns.db.chars["Anna Banker-PvE"].profs[165] = 75; ns.Changed()
assert(not ns.HomeLacksProfession(2318), "now has leatherworking")
assert(ns.CharsWithSkill(165)[1].key == "Anna Banker-PvE", "crafter list")
assert(#ns.ReagentProfessions() >= 8, "profession list")
local tt = { lines = {} }
function tt:AddLine(a) self.lines[#self.lines+1] = a end
function tt:AddDoubleLine(a, b) self.lines[#self.lines+1] = a .. " | " .. b end
ns.Fire("DATA")
ns.AddTooltipLines(tt, 2318)
io.write(table.concat(tt.lines, "\n"), "\n")
-- recipe tracking
assert(ns.RecipeForItem(2406) == 2158, "Pattern: Fine Leather Boots teaches 2158")
assert(ns.RecipesForProduct(2307)[1] == 2158, "boots made by 2158")
assert(#ns.RecipesForSkill(165) > 100, "leatherworking recipe list")
ns.me.profs = { [165] = 70 }; ns.Changed()
C_TradeSkillUI = {
  GetAllRecipeIDs = function() return { 2149, 2152, 2158 } end,
  GetRecipeInfo = function(id) return { recipeID = id, learned = id ~= 2158 } end,
}
ns.ScanRecipesFromWindow()
assert(ns.me.recipes[2149] and ns.me.recipes[2152] and not ns.me.recipes[2158], "window scan")
local st = ns.RecipeStatus(2158) -- needs 65
local function has(t, k) for _, v in ipairs(t) do if v == k or (type(v) == "table" and v.key == k) then return true end end end
assert(has(st.canLearn, ns.meKey) and has(st.known, nil) == nil, "me can learn 2158")
assert(has(ns.RecipeStatus(2149).known, ns.meKey), "me knows 2149")
ns.db.chars["Anna Banker-PvE"].profs[165] = 40; ns.Changed()
assert(has(ns.RecipeStatus(2158).tooLow, "Anna Banker-PvE"), "banker too low")
assert(ns.KnownRecipeCounts(ns.me)[165] == 2, "known count")
local tt2 = { lines = {} }
function tt2:AddLine(a) self.lines[#self.lines+1] = a end
function tt2:AddDoubleLine(a, b) self.lines[#self.lines+1] = a .. " | " .. b end
ns.AddTooltipLines(tt2, 2406)
io.write(table.concat(tt2.lines, "\n"), "\n")
-- ignored items
classes[2512] = {6, 2}   -- Rough Arrow
classes[6256] = {2, 20}  -- Fishing Pole
classes[7000] = {4, 2}   -- gloves
local realInstant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
  local a, b, c2, d, e, f, g = realInstant(id)
  if id == 7000 then return id, nil, nil, "INVTYPE_HAND", 1, 4, 2 end
  return a, b, c2, d, e, f, g
end
C_TooltipInfo = { GetHyperlink = function(link)
  if link:find("item:7000:845") then return { lines = { { leftText = "Leather Gloves" }, { leftText = "Herbalism +2" } } } end
  return { lines = { { leftText = "Leather Gloves" }, { leftText = "Requires Level 10" } } }
end }
assert(ns.IsIgnoredID(2512) and ns.IsIgnoredID(6256) and ns.IsIgnoredID(2901), "arrows, pole, mining pick ignored")
assert(not ns.IsIgnoredID(2589), "linen not ignored")
assert(ns.IsIgnoredItem(7000, "|Hitem:7000:845:|h[Gloves]|h"), "herbalism gloves ignored")
assert(not ns.IsIgnoredItem(7000, "|Hitem:7000::|h[Gloves]|h"), "plain gloves kept")
ns.db.chars["Anna Banker-PvE"].bags[2512] = 200; ns.Changed()
assert(not ns.Aggregate()[2512], "arrows left out of totals")
ns.db.ui.ignoreGear = false; ns.Changed()
assert(ns.Aggregate()[2512], "option off counts arrows")
ns.db.ui.ignoreGear = true; ns.Changed()
-- bag advice
classes[4245] = {1, 0}  -- Small Silk Pack (bag)
classes[14046] = {1, 0} -- Runecloth Bag
classes[4500] = {1, 0}  -- Traveler's Backpack
ns.db.items[4245] = { n = "Small Silk Pack", slots = 8 }
ns.db.items[14046] = { n = "Runecloth Bag", slots = 14 }
ns.db.items[4500] = { n = "Traveler's Backpack", slots = 16 }
ns.db.items[828] = { slots = 6 }
ns.SetCategoryHome("7:5", "Anna Banker-PvE")
ns.db.chars["Anna Banker-PvE"].bagSlots = { [1] = { id = 828, size = 6 }, [2] = { size = 0 }, [3] = { id = 4245, size = 8 }, [4] = { id = 4245, size = 8 } }
ns.me.bagSlots = { [1] = { id = 4245, size = 8 }, [2] = { id = 4245, size = 8 }, [3] = { id = 4245, size = 8 }, [4] = { id = 4245, size = 8 } }
ns.me.bags[14046] = 1
ns.db.chars["Anna Seller-PvE"].bank[4500] = 1
local moves, empty = ns.BagAdvice()
for _, m in ipairs(moves) do io.write(("move %d(%d) %s/%s -> %s slot %d replaces %s(%d)%s\n"):format(m.bag, m.size, m.from, m.bucket, m.to, m.slot, tostring(m.replaces), m.oldSize, m.freed and " freed" or "")) end
assert(moves[1].bag == 4500 and moves[1].to == "Anna Banker-PvE" and moves[1].slot == 2, "biggest bag fills banker's empty slot")
assert(moves[2].bag == 14046 and moves[2].to == "Anna Banker-PvE" and moves[2].slot == 1, "next replaces the 6-slot")
assert(#empty == 0, "no empty slots left")
-- demo mode
local realDB, realKey = ns.db, ns.meKey
local realBags = ns.me.bags[14046]
ns.StartDemo()
assert(ns.demo and ns.db ~= realDB and ns.meKey ~= realKey, "demo swaps data")
local n = 0; for _ in pairs(ns.db.chars) do n = n + 1 end
assert(n == 6, "five demo characters and a guild bank")
local rows = ns.AllLetters()
assert(#rows == 4 and rows[1].letter.exp <= rows[2].letter.exp and #ns.ExpiringLetters(2) == 1 and #ns.db.mailLog == 4, "demo mail")
assert(ns.LetterAdvice(rows[1].letter, rows[1].key):find("Return it to"), "demo letter from main can be returned")
local plan = ns.BuildPlan()
assert(#plan > 0, "demo has shipments")
local dmoves = ns.BagAdvice()
assert(#dmoves > 0, "demo has bag upgrades")
assert(#ns.CollectWarnings() >= 2, "demo has warnings")
ns.ScanBags() -- must not touch demo data
ns.StopDemo()
assert(not ns.demo and ns.db == realDB and ns.meKey == realKey and ns.me.bags[14046] == realBags, "real data back")
io.write(("demo: %d shipments, %d bag upgrades\n"):format(#plan, #dmoves))
-- CSV export
local csv, rows = ns.BuildCSV()
assert(rows > 0 and csv:find("^ItemID,Name,Category,Home,Total"), "csv header")
assert(csv:find("\n2589,Linen Cloth,"), "csv row for linen")
-- memo: data changes are picked up after ns.Changed, item-name loads keep the cache
local a1 = ns.Aggregate(); ns.Redraw(); assert(ns.Aggregate() == a1, "redraw keeps cache")
ns.Changed(); assert(ns.Aggregate() ~= a1, "changed rebuilds")
-- guild bank
local gk = ns.GuildKey("Anna Traders", "PvE")
ns.db.chars[gk] = { name = "Anna Traders", realm = "PvE", faction = ns.me.faction, isGuild = true, ignoreSource = true,
  bags = {}, bank = { [2589] = 500 }, mail = {}, boundBags = {}, boundBank = {}, bankScanned = time() }
ns.SetCategoryHome("7:5", "Anna Banker-PvE"); ns.Changed()
local all = ns.SortedChars(false)
assert(all[#all] == gk, "guild listed last")
for _, k in ipairs(ns.SortedChars(false, false, true)) do assert(k ~= gk, "guild not offered as a home") end
assert(ns.Aggregate()[2589].counts[gk].bank == 500, "guild counted in totals")
for _, gg in ipairs(ns.BuildPlan()) do assert(gg.from ~= gk, "guild never asked to send") end
assert(ns.FindCharByMailName("Anna Traders") == nil, "guild is not a mail recipient")
ns.DeleteChar(gk)
-- item classes from ForeverDB: known items, and the fallback when the client can't describe an item
local c, sc = ns.ForeverDBItemClass(14047); assert(c == 7 and sc == 5, "Runecloth is Trade Goods / Cloth")
c, sc = ns.ForeverDBItemClass(2447); assert(c == 7 and sc == 9, "Peacebloom is Trade Goods / Herb")
assert(ns.ForeverDBItemClass(999999999) == nil, "unknown item")
assert(classes[2447] == nil and ns.ItemCategory(2447) == "7:9", "client doesn't know it: ForeverDB's category is used")
ForeverDB = { item = { [999999] = { "Brand New Thing", 2, 1, 1, 7, 12 } } }
assert(select(2, ns.ItemCategory(999999)) == "7" and ns.ItemCategory(999999) == "7:12", "a loaded ForeverDB fills in newer items")
ForeverDB = nil
-- merged into Syndicator's tooltip block
do
  local function fs(text) return { text = text, GetText = function(self) return self.text end,
    SetText = function(self, t) self.text = t end, IsShown = function() return true end } end
  ns.SetItemHome(2770, "Anna Banker-PvE"); ns.Changed()
  local agg = ns.Aggregate()[2770]
  local home = ns.GetHome(2770)
  local holders = {}
  for key in pairs(agg.counts) do holders[#holders + 1] = key end
  table.sort(holders)
  local rows = { { "Light Leather", "" }, { "Inventory", "Total: 9" } }
  for _, key in ipairs(holders) do
    rows[#rows + 1] = { "  |T123:0|t |cffc69b6d" .. ns.db.chars[key].name .. "|r", "Bags: 3" }
  end
  for i, r in ipairs(rows) do _G["SynTipTextLeft" .. i], _G["SynTipTextRight" .. i] = fs(r[1]), fs(r[2]) end
  local tip = { lines = {}, shown = 0, GetName = function() return "SynTip" end,
    NumLines = function() return #rows end, Show = function(self) self.shown = self.shown + 1 end }
  function tip:AddLine(a) self.lines[#self.lines+1] = a end
  function tip:AddDoubleLine(a, b) self.lines[#self.lines+1] = a .. " | " .. b end
  Syndicator = { Locales = { INVENTORY = "Inventory" } }
  SYNDICATOR_CONFIG = { show_inventory_tooltips = true }
  ns.AddTooltipLines(tip, 2770)
  local header = SynTipTextRight2:GetText()
  assert(header == "Total: 9", "Inventory line left as Syndicator wrote it: " .. header)
  for _, l in ipairs(tip.lines) do
    assert(not l:find("BankDistro", 1, true), "no separate BankDistro header: " .. l)
    assert(not l:find("Should go to", 1, true), "no separate should-go line: " .. l)
  end
  local marked = 0
  for i = 3, #rows do if _G["SynTipTextRight" .. i]:GetText():find("home", 1, true) then marked = marked + 1 end end
  local expected = 0
  for _, key in ipairs(holders) do
    if key ~= home and not ns.db.chars[key].ignoreSource then expected = expected + 1 end
  end
  io.write("syndicator merge: ", header, " / marked ", marked, " of ", #holders, "\n")
  assert(marked == expected and marked > 0, "each holder outside home marked")
  assert(tip.shown == 1, "tooltip re-fitted")
  -- shift-only Syndicator without Shift: the home waits too
  SYNDICATOR_CONFIG.show_tooltips_on_shift = true
  IsShiftKeyDown = function() return false end
  local plain = { lines = {} }
  function plain:AddLine(a) self.lines[#self.lines+1] = a end
  function plain:AddDoubleLine(a, b) self.lines[#self.lines+1] = a .. " | " .. b end
  ns.AddTooltipLines(plain, 2770)
  for _, l in ipairs(plain.lines) do
    assert(not l:find("Home:", 1, true) and not l:find("Should go to", 1, true), "no home lines: " .. l)
  end
  Syndicator, SYNDICATOR_CONFIG, IsShiftKeyDown = nil, nil, nil
end
-- Values: Auctionator's price; without one, or for a bound copy, vendor or disenchant value.
do
  local api = Auctionator.API.v1
  local ah, vendor, de = api.GetAuctionPriceByItemID, api.GetVendorPriceByItemID, api.GetDisenchantPriceByItemID
  local info = C_Item.GetItemInfo
  C_Item.GetItemInfo = function() return nil end
  api.GetAuctionPriceByItemID = function(_, id) return ({ [100] = 500 })[id] end
  api.GetVendorPriceByItemID = function(_, id) return ({ [100] = 40, [200] = 40, [300] = 90 })[id] end
  api.GetDisenchantPriceByItemID = function(_, id) return ({ [100] = 120, [200] = 120 })[id] end
  assert(ns.UnitValue(100) == 500, "auction price first")
  assert(ns.UnitValue(100, true) == 120, "bound: disenchant beats vendor")
  assert(ns.UnitValue(200) == 120, "no auction price: disenchant value")
  assert(ns.UnitValue(300) == 90, "no auction or disenchant price: vendor")
  assert(ns.Value(100, 3, 1) == 500 * 2 + 120, "bound copies valued apart: " .. ns.Value(100, 3, 1))
  ns.db.chars["Val-PvE"] = { name = "Val", realm = "PvE", faction = "Horde", bags = { [100] = 2 }, bank = { [200] = 1 }, mail = {},
    boundBags = { [100] = true }, boundBank = {} }
  assert(ns.CharValue("Val-PvE") == 2 * 120 + 120, "bound items count at their non-auction value: " .. ns.CharValue("Val-PvE"))
  ns.db.chars["Val-PvE"] = nil
  api.GetAuctionPriceByItemID, api.GetVendorPriceByItemID, api.GetDisenchantPriceByItemID = ah, vendor, de
  C_Item.GetItemInfo = info
end
io.write(table.concat(printed, "\n"), "\nFEATURES OK\n")
