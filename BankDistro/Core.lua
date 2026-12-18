-- BankDistro: Core (data, scanning, home rules, plan)
local ADDON, ns = ...

local C_Container, C_Item = C_Container, C_Item
local pairs, ipairs, wipe, time, tonumber, tostring = pairs, ipairs, wipe, time, tonumber, tostring

ns.BUCKETS = { "bags", "bank", "mail" }
ns.BUCKET_LABEL = { bags = "Bags", bank = "Bank", mail = "Mail" }

---------------------------------------------------------------------------
-- Tiny callback bus
---------------------------------------------------------------------------
local listeners = {}
function ns.On(evt, fn)
  listeners[evt] = listeners[evt] or {}
  table.insert(listeners[evt], fn)
end
-- In game, securecallfunction reports a listener's error (BugSack etc.) without stopping the others
local SafeCall = securecallfunction or function(fn, ...) return fn(...) end
function ns.Fire(evt, ...)
  local list = listeners[evt]
  if not list then return end
  for i = 1, #list do SafeCall(list[i], ...) end
end

-- Put a frame back where the player left it. Saved positions are checked, so a damaged
-- SavedVariables file can't throw an error on login.
---@param frame Frame
---@param pt table|nil { point, relativePoint, x, y }
---@return boolean restored
function ns.RestorePoint(frame, pt)
  if type(pt) ~= "table" then return false end
  local point, rel = pt[1], pt[2]
  if type(point) ~= "string" or type(rel) ~= "string" then return false end
  ---@cast point FramePoint
  ---@cast rel FramePoint
  frame:SetPoint(point, UIParent, rel, tonumber(pt[3]) or 0, tonumber(pt[4]) or 0)
  return true
end

-- Results that only change when the data changes are cached until the next ns.Changed()
local memo = {}
function ns.Memo(key, build)
  local v = memo[key]
  if v == nil then v = build(); memo[key] = v end
  return v
end

local changePending = false
-- Redraw only (e.g. an item name finished loading): cached results stay valid
function ns.Redraw()
  if changePending then return end
  changePending = true
  C_Timer.After(0.2, function()
    changePending = false
    ns.Fire("DATA")
  end)
end

-- The data changed: drop cached results and redraw
function ns.Changed()
  wipe(memo)
  ns.Redraw()
end

function ns.Print(msg)
  print("|cff4fb3ffBankDistro|r: " .. tostring(msg))
end

---------------------------------------------------------------------------
-- Container IDs (Forever = modern client with a tabbed character bank)
---------------------------------------------------------------------------
local function BuildContainerLists()
  local B = Enum and Enum.BagIndex or {}
  local bags = {}
  local function addBag(id) if type(id) == "number" then bags[#bags + 1] = id end end
  addBag(B.Backpack or 0)
  addBag(B.Bag_1 or 1); addBag(B.Bag_2 or 2); addBag(B.Bag_3 or 3); addBag(B.Bag_4 or 4)
  addBag(B.ReagentBag)

  local bank = {}
  if B.CharacterBankTab_1 then
    for i = 1, 9 do
      local id = B["CharacterBankTab_" .. i]
      if id then bank[#bank + 1] = id end
    end
  else
    -- Classic-style fallback: bank container + bank bags
    bank[1] = B.Bank or BANK_CONTAINER or -1
    local first = (NUM_BAG_SLOTS or 4)
    for i = 1, (NUM_BANKBAGSLOTS or 7) do bank[#bank + 1] = first + i end
  end
  ns.PLAYER_BAGS, ns.BANK_BAGS = bags, bank
  ns.GENERAL_BAGS = {}
  for _, id in ipairs(bags) do
    if id ~= B.ReagentBag then table.insert(ns.GENERAL_BAGS, id) end
  end
end
BuildContainerLists()

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
local DB_VERSION = 2

local DEFAULTS = {
  version = 1,
  chars = {},
  items = {},            -- [itemID] = { n = name, q = quality }
  mailLog = {},          -- sent / returned mail, oldest first (Mail.lua)
  rules = { cat = {}, item = {}, cap = {},  -- cap: [itemID] = max to keep across all characters
    skipCat = {},   -- [categoryKey] = true: left out of distribution
    skipItem = {},  -- [itemID] = true: left out / false: distributed even though its category is left out
    list = {},      -- ordered rules, first match wins (Rules.lua)
    hold = {},      -- [charKey] = { [itemID] = amount kept on that character }
  },
  ui = {
    tooltip = true,
    mailPanel = true,
    bankPanel = true,
    allFactions = false,
    hiddenChars = {},     -- [charKey] = true: left out of every list, total and plan
    scale = 1,            -- main window scale (Options)
    welcomed = false,     -- first-run welcome seen
    ignoreGear = true,    -- skip projectiles, fishing poles, profession tools and gear with profession bonuses
    tab = 1,
    vendorCheck = true,   -- leave items out of mail when vendoring them is worth as much (needs Auctionator)
    warnings = true,      -- login warnings (mail expiry, stale banks, full banks)
    mailPopup = true,     -- pop-up when a letter expires within 2 days
    autoSend = false,     -- send everything (items, then gold) on opening a mailbox, without asking
    goldChar = nil,       -- gold above the reserve is mailed to this character
    goldReserve = 1000000, -- copper each character keeps (100 gold)
    collectFilter = "mine", -- inbox Collect filter (Helpers.lua)
    minimap = { angle = 200, hide = false },
  },
}

local function ApplyDefaults(t, d)
  for k, v in pairs(d) do
    if t[k] == nil then
      t[k] = type(v) == "table" and CopyTable(v) or v
    elseif type(v) == "table" and type(t[k]) == "table" then
      ApplyDefaults(t[k], v)
    end
  end
end

local function NewChar()
  return { bags = {}, bank = {}, mail = {}, boundBags = {}, boundBank = {} }
end

---------------------------------------------------------------------------
-- Item info cache
---------------------------------------------------------------------------
function ns.RememberItem(id, link, quality)
  local info = ns.db.items[id]
  if not info then info = {}; ns.db.items[id] = info end
  if link and not info.n then -- names never change: parse once
    local n = link:match("%[(.-)%]")
    if n and n ~= "" then info.n = n end
  end
  if quality then info.q = quality end
end

local requested = {}
-- Ask the server for an item's data; ITEM_DATA_LOAD_RESULT redraws once it arrives
function ns.RequestItem(id)
  if not requested[id] then
    requested[id] = true
    C_Item.RequestLoadItemDataByID(id)
  end
end

function ns.ItemName(id)
  local info = ns.db.items[id]
  if info and info.n then return info.n, info.q end
  local name, _, quality = C_Item.GetItemInfo(id)
  if name then
    ns.db.items[id] = ns.db.items[id] or {}
    ns.db.items[id].n, ns.db.items[id].q = name, quality
    return name, quality
  end
  if not requested[id] then
    requested[id] = true
    C_Item.RequestLoadItemDataByID(id)
  end
  return "item:" .. id, info and info.q
end

function ns.ItemIcon(id)
  return C_Item.GetItemIconByID(id) or 134400
end

function ns.ItemLink(id)
  local _, link = C_Item.GetItemInfo(id)
  return link
end

---------------------------------------------------------------------------
-- Categories & homes
---------------------------------------------------------------------------
-- Classes that are split by subclass in the Homes tab (Trade Goods, Consumable, Gem, Reagent, Recipe).
local SPLIT_CLASSES = { [0] = true, [3] = true, [5] = true, [7] = true, [9] = true }

-- Which profession cares about which Trade Goods subclass (hints only).
ns.PROFESSION_HINT = {
  ["7:1"]  = "Engineering",
  ["7:2"]  = "Engineering",
  ["7:3"]  = "Engineering",
  ["7:4"]  = "Jewelcrafting",
  ["7:5"]  = "Tailoring · First Aid",
  ["7:6"]  = "Leatherworking",
  ["7:7"]  = "Mining · Blacksmithing · Engineering",
  ["7:8"]  = "Cooking",
  ["7:9"]  = "Herbalism · Alchemy",
  ["7:10"] = "Shared: Alchemy, BS, LW, Tailoring, Ench",
  ["7:11"] = "Mixed (dyes, vials, thread...)",
  ["7:12"] = "Enchanting",
  ["7:16"] = "Inscription",
  ["9"]    = "Send recipes to the crafter",
  ["0"]    = "Consumables",
  ["2"]    = "BoE gear: sell or disenchant",
  ["4"]    = "BoE gear: sell or disenchant",
}

---------------------------------------------------------------------------
-- Items BankDistro ignores completely: projectiles, fishing poles, profession tools
-- and gear with a profession bonus (enchant or built in, e.g. "+2 Herbalism").
---------------------------------------------------------------------------
local PROFESSION_TOOLS = {
  [2901] = true,  -- Mining Pick
  [7005] = true,  -- Skinning Knife
  [5956] = true,  -- Blacksmith Hammer
  [6219] = true,  -- Arclight Spanner
  [10498] = true, -- Gyromatic Micro-Adjustor
  [9149] = true,  -- Philosopher's Stone
  [6218] = true, [6339] = true, [11130] = true, [11145] = true, [16207] = true, -- Runed rods
}
-- Lower-case profession names to look for in tooltips. English names first; Professions.lua
-- adds the client's own (localized) names at login via ns.AddProfessionWord.
local PROFESSION_WORDS = { "alchemy", "blacksmithing", "enchanting", "engineering", "herbalism", "leatherworking",
  "mining", "skinning", "tailoring", "cooking", "first aid", "fishing", "lockpicking", "poisons" }
local wordSeen = {}
for _, w in ipairs(PROFESSION_WORDS) do wordSeen[w] = true end
function ns.AddProfessionWord(name)
  if type(name) ~= "string" or name == "" then return end
  local w = name:lower()
  if not wordSeen[w] then wordSeen[w] = true; PROFESSION_WORDS[#PROFESSION_WORDS + 1] = w end
end

-- Permanent glove enchants that raise a gathering skill (enchant IDs, same in every language)
local PROFESSION_ENCHANTS = { [844] = true, [845] = true, [846] = true, [865] = true, [906] = true, [909] = true }

-- "Requires %s" in the client's language: lines starting with it are requirements, not bonuses
local requiresPrefix
local function RequiresPrefix()
  if not requiresPrefix then
    local fmt = type(ITEM_REQ_SKILL) == "string" and ITEM_REQ_SKILL or "Requires %s"
    requiresPrefix = fmt:match("^(.-)%%") or "Requires"
  end
  return requiresPrefix
end

---------------------------------------------------------------------------
-- Item class / subclass: the game client first; ForeverDB's data for items the client can't
-- describe yet (WoW Forever keeps many items out of the client files until you see them).
---------------------------------------------------------------------------
local dbIndex, dbCats -- [itemID] = index into dbCats ({ class, subclass }); unpacked on first use

local function UnpackItemClasses()
  dbIndex, dbCats = {}, {}
  for key, packed in pairs(ns.ITEM_CLASS_DATA or {}) do
    local c, s = key:match("^(%d+):(%d+)$")
    dbCats[#dbCats + 1] = { tonumber(c), tonumber(s) }
    local k, id = #dbCats, 0
    for delta in packed:gmatch("[^,]+") do
      id = id + tonumber(delta, 36)
      dbIndex[id] = k
    end
  end
  ns.ITEM_CLASS_DATA = nil -- the strings aren't needed any more
end

-- ForeverDB's class for an item: the copy shipped with BankDistro, or ForeverDB itself when
-- another addon has already loaded it (never loaded just for this: it's large)
function ns.ForeverDBItemClass(id)
  if not dbIndex then UnpackItemClasses() end
  local k = dbIndex[id]
  if k then return dbCats[k][1], dbCats[k][2] end
  local live = _G.ForeverDB and _G.ForeverDB.item and _G.ForeverDB.item[id]
  if type(live) == "table" and type(live[5]) == "number" then return live[5], live[6] or 0 end
end

ns.classPending = {} -- items waiting for the server's data to learn their class
-- Returns classID, subclassID or nil. The client's files first, then ForeverDB's data, then the
-- item data the server sends (new Forever items are often in neither until then): asked for once,
-- ITEM_DATA_LOAD_RESULT redraws when it arrives.
function ns.ItemClass(id)
  local _, _, _, _, _, classID, subID = C_Item.GetItemInfoInstant(id)
  if classID then return classID, subID end
  classID, subID = ns.ForeverDBItemClass(id)
  if classID then return classID, subID end
  local name, _, _, _, _, _, _, _, _, _, _, infoClass, infoSub = C_Item.GetItemInfo(id)
  if name and type(infoClass) == "number" then return infoClass, infoSub end
  if not name then ns.classPending[id] = true; ns.RequestItem(id) end
end

-- Item IDs never change class, so the class check is cached per ID
local gearClass = {}
local function IsGearClassIgnored(id)
  if PROFESSION_TOOLS[id] then return true end
  local v = gearClass[id]
  if v == nil then
    local classID, subID = ns.ItemClass(id)
    if classID == nil then return false end   -- unknown yet: decide later
    v = classID == 6 or (classID == 2 and subID == 20)
    gearClass[id] = v
  end
  return v
end

-- Ignored by item ID alone: projectiles, fishing poles, profession tools
function ns.IsIgnoredID(id)
  return ns.db ~= nil and ns.db.ui.ignoreGear and IsGearClassIgnored(id)
end

local gearCache = {}
local function HasProfessionBonus(link)
  local cached = gearCache[link]
  if cached ~= nil then return cached end
  local enchant = tonumber(link:match("item:%d+:(%d+)"))
  local found = enchant ~= nil and PROFESSION_ENCHANTS[enchant] == true
  if not found then
    local data = C_TooltipInfo and C_TooltipInfo.GetHyperlink and C_TooltipInfo.GetHyperlink(link)
    local prefix = RequiresPrefix()
    for _, line in ipairs(data and data.lines or {}) do
      local text = line.leftText
      if type(text) == "string" and not (issecretvalue and issecretvalue(text)) and text:find("%d")
        and text:sub(1, #prefix) ~= prefix then
        local lower = text:lower()
        for _, w in ipairs(PROFESSION_WORDS) do
          if lower:find(w, 1, true) then found = true; break end
        end
      end
      if found then break end
    end
  end
  gearCache[link] = found
  return found
end

-- Ignored for this exact item (the link carries enchants)
function ns.IsIgnoredItem(id, link)
  if not ns.db.ui.ignoreGear then return false end
  if IsGearClassIgnored(id) then return true end
  if type(link) ~= "string" then return false end
  local _, _, _, equipLoc = C_Item.GetItemInfoInstant(id)
  if not equipLoc or equipLoc == "" or equipLoc == "INVTYPE_BAG" or equipLoc == "INVTYPE_QUIVER" then return false end
  return HasProfessionBonus(link)
end

-- Returns categoryKey, classKey, classID, subID (cached: an item's class never changes)
local catCache = {}
function ns.ItemCategory(id)
  local c = catCache[id]
  if c then return c[1], c[2], c[3], c[4] end
  local classID, subID = ns.ItemClass(id)
  if not classID then return nil end
  local classKey = tostring(classID)
  if SPLIT_CLASSES[classID] and subID then
    c = { classID .. ":" .. subID, classKey, classID, subID }
  else
    c = { classKey, classKey, classID, nil }
  end
  catCache[id] = c
  return c[1], c[2], c[3], c[4]
end

local function ClassName(c)
  return C_Item.GetItemClassInfo(c) or ("Class " .. c)
end

local function SubClassName(c, s)
  return C_Item.GetItemSubClassInfo(c, s) or ("Type " .. s)
end

-- Returns label, parentLabel, classID, subID
function ns.CategoryName(key)
  local c, s = key:match("^(%d+):?(%d*)$")
  c, s = tonumber(c), tonumber(s)
  if not c then return key end
  if s then return SubClassName(c, s), ClassName(c), c, s end
  return ClassName(c), nil, c, nil
end

local function ValidChar(key)
  return key and ns.db.chars[key] and key or nil
end

-- Left out of distribution: stays wherever it is (no plan, mail, deposit, misplaced flag or surplus),
-- but is still counted everywhere. Returns excluded, source ("item" | "cat").
function ns.IsExcluded(id)
  local r = ns.db.rules
  local v = r.skipItem[id]
  if v ~= nil then return v, "item" end
  local key, classKey = ns.ItemCategory(id)
  if key and (r.skipCat[key] or (classKey ~= key and r.skipCat[classKey])) then return true, "cat" end
  return false
end

-- Is the category itself (or its parent class) left out?
function ns.IsCategoryExcluded(key)
  local skip = ns.db.rules.skipCat
  if skip[key] then return true end
  local classKey = key:match("^(%d+):")
  return classKey ~= nil and skip[classKey] == true
end

function ns.SetCategoryExcluded(key, on)
  ns.db.rules.skipCat[key] = on and true or nil
  ns.Changed()
end

-- on = true/false, or nil to follow the category again
function ns.SetItemExcluded(id, on)
  ns.db.rules.skipItem[id] = on
  ns.Changed()
end

-- Leave one item out (on = true) or distribute it (false). Only stores a rule where the item differs from its category.
function ns.SetItemDistributed(id, distributed)
  local key = ns.ItemCategory(id)
  local catOff = key and ns.IsCategoryExcluded(key) or false
  local on = not distributed
  if on == catOff then ns.SetItemExcluded(id, nil) else ns.SetItemExcluded(id, on) end
end

-- Returns homeKey, source ("item" | "rule" | "cat"). Excluded items have no home.
-- Order: item exception, then the ordered rules (first match), then the category's home.
function ns.GetHome(id)
  if ns.IsExcluded(id) then return nil end
  local r = ns.db.rules
  local h = ValidChar(r.item[id])
  if h then return h, "item" end
  if ns.MatchRule and r.list[1] then
    h = ns.MatchRule(id)
    if h then return h, "rule" end
  end
  local key, classKey = ns.ItemCategory(id)
  if key then
    h = ValidChar(r.cat[key])
    if h then return h, "cat" end
    if classKey ~= key then
      h = ValidChar(r.cat[classKey])
      if h then return h, "cat" end
    end
  end
end

function ns.SetCategoryHome(key, charKey)
  ns.db.rules.cat[key] = charKey
  ns.Changed()
end

function ns.SetItemHome(id, charKey)
  ns.db.rules.item[id] = charKey
  ns.Changed()
end

---------------------------------------------------------------------------
-- Characters
---------------------------------------------------------------------------
function ns.CharKey(name, realm) return name .. "-" .. realm end

-- Forever: characters have "First Surname" and live in a ruleset (PvP, PvE, ...) instead of a realm.
local function UsesSurnames()
  return RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() == true
end
ns.UsesSurnames = UsesSurnames

local function SurnameSeparator()
  -- WoW Forever only: not in the API annotations
  ---@diagnostic disable-next-line: undefined-field
  local c = Constants and Constants.CharacterNameSeparatorConsts
  return c and c.CHARACTERNAME_SURNAME_SEPARATOR or " "
end

-- Same naming as Syndicator so both addons agree on character keys.
local function RulesetName()
  if not (C_GameRules and Enum.GameRule) then return "PvE" end
  local on = function(rule) return rule and C_GameRules.IsGameRuleActive(rule) end
  -- WoW Forever only: not in the API annotations
  ---@diagnostic disable-next-line: undefined-field
  local pvp, rp = on(Enum.GameRule.PvPRuleset), on(Enum.GameRule.RPRuleset)
  if pvp and rp then return "RPPvP" end
  if pvp then return "PvP" end
  if rp then return "RP" end
  if on(Enum.GameRule.HardcoreRuleset) then return "HC" end
  return "PvE"
end

-- Returns name, realmKey, realmDisplay for the logged-in character.
local function PlayerIdentity()
  if UsesSurnames() then
    local name, surname = UnitName("player")
    if surname and surname ~= "" then name = name .. SurnameSeparator() .. surname end
    local rs = RulesetName()
    return name, rs, rs
  end
  local name = UnitName("player")
  local realm = GetNormalizedRealmName() or (GetRealmName() or ""):gsub("%s", "")
  return name, realm, GetRealmName()
end

function ns.MailName(c)
  if UsesSurnames() or c.realm == ns.me.realm then return c.name end
  return c.name .. "-" .. c.realm
end

local function NormName(s)
  return (s:lower():gsub("[%s%-]+", " "):gsub("^ ", ""):gsub(" $", ""))
end

function ns.FindCharByMailName(s)
  if not s or s == "" then return nil end
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  if UsesSurnames() then
    -- "Anna Smith", "Anna-Smith" and "Anna Smith-PvP" all address the same character
    local target = NormName(s)
    for key, c in pairs(ns.db.chars) do
      if c.name and not c.isGuild and c.realm == ns.me.realm
        and (NormName(c.name) == target or NormName(c.name .. " " .. c.realm) == target) then
        return key
      end
    end
    return nil
  end
  local n, r = s:match("^([^%-]+)%-(.+)$")
  if not n then n, r = s, ns.me.realm end
  r = r:gsub("[%s%-']", ""):lower()
  n = n:lower()
  for key, c in pairs(ns.db.chars) do
    if c.name and not c.isGuild and c.name:lower() == n and (c.realm or ""):gsub("[%s%-']", ""):lower() == r then
      return key
    end
  end
end

function ns.DeleteChar(key)
  if key == ns.meKey then return end
  ns.db.chars[key] = nil
  ns.db.ui.hiddenChars[key] = nil
  for k, v in pairs(ns.db.rules.cat) do if v == key then ns.db.rules.cat[k] = nil end end
  for k, v in pairs(ns.db.rules.item) do if v == key then ns.db.rules.item[k] = nil end end
  local list = ns.db.rules.list
  for i = #list, 1, -1 do if list[i].to == key then table.remove(list, i) end end
  ns.db.rules.hold[key] = nil
  if ns.db.ui.goldChar == key then ns.db.ui.goldChar = nil end
  if ns.db.ui.sellChar == key then ns.db.ui.sellChar = nil end
  ns.Changed()
end

---------------------------------------------------------------------------
-- Hold amounts: keep N of an item on a character, send only the rest
---------------------------------------------------------------------------
function ns.HoldAmount(key, id)
  local h = ns.db.rules.hold[key]
  return h and h[id] or 0
end

function ns.SetHold(key, id, n)
  local all = ns.db.rules.hold
  if n and n > 0 then
    all[key] = all[key] or {}
    all[key][id] = math.floor(n)
  elseif all[key] then
    all[key][id] = nil
    if not next(all[key]) then all[key] = nil end
  end
  ns.Changed()
end

-- Of `bags` + `bank` movable copies on `key`, how many may leave: fromBags, fromBank.
-- The held amount stays, in the bags first ("keep 20 in my bags"), so the bank is emptied first.
function ns.Sendable(key, id, bags, bank)
  local hold = ns.HoldAmount(key, id)
  if hold <= 0 then return bags, bank end
  local send = math.max(0, bags + bank - hold)
  local fromBank = math.min(bank, send)
  return send - fromBank, fromBank
end

function ns.IsHidden(key)
  return ns.db.ui.hiddenChars[key] == true
end

function ns.SetHidden(key, hidden)
  ns.db.ui.hiddenChars[key] = hidden and true or nil
  ns.Changed()
end

-- All storage places: your characters (you first, then by name) followed by guild banks.
-- includeHidden: also list the ones the user switched off (Characters tab, "Shown characters" menu)
-- charsOnly: leave guild banks out (home pickers, bag advice...)
-- The returned list is shared (cached until the data changes): read it, don't modify it.
local function BuildSortedChars(sameFactionOnly, includeHidden, charsOnly)
  local list = {}
  for key, c in pairs(ns.db.chars) do
    if (not sameFactionOnly or c.faction == ns.me.faction) and (includeHidden or not ns.IsHidden(key))
      and not (charsOnly and c.isGuild) then
      list[#list + 1] = key
    end
  end
  local chars = ns.db.chars
  table.sort(list, function(a, b)
    local ga, gb = chars[a].isGuild or false, chars[b].isGuild or false
    if ga ~= gb then return gb end
    if a == ns.meKey then return true end
    if b == ns.meKey then return false end
    return a < b
  end)
  return list
end

function ns.SortedChars(sameFactionOnly, includeHidden, charsOnly)
  local key = "chars" .. (sameFactionOnly and "F" or "-") .. (includeHidden and "H" or "-") .. (charsOnly and "C" or "-")
  return ns.Memo(key, function() return BuildSortedChars(sameFactionOnly, includeHidden, charsOnly) end)
end

---------------------------------------------------------------------------
-- Scanning
---------------------------------------------------------------------------
-- Fills counts / bound from the given containers. Returns space, changed (counts differ from before).
-- Slot layouts for the bag viewer: { { bag = id, size = n, [slot] = ns.PackSlot(itemID, count) }, ... }
function ns.PackSlot(id, count) return id * 10000 + math.min(count or 1, 9999) end
function ns.UnpackSlot(v) local count = v % 10000; return (v - count) / 10000, count end

local previous = {}
local function ScanList(bagList, counts, bound, layout)
  wipe(previous)
  for id, n in pairs(counts) do previous[id] = n end
  wipe(counts); wipe(bound)
  local free, total = 0, 0
  for _, bag in ipairs(bagList) do
    local n = C_Container.GetContainerNumSlots(bag) or 0
    local f, family = C_Container.GetContainerNumFreeSlots(bag)
    if (family or 0) == 0 then
      free, total = free + (f or 0), total + n
    end
    local slots = layout and n > 0 and { bag = bag, size = n } or nil
    if slots then layout[#layout + 1] = slots end
    for slot = 1, n do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if slots and info and info.itemID then slots[slot] = ns.PackSlot(info.itemID, info.stackCount) end
      if info and info.itemID and not ns.IsIgnoredItem(info.itemID, info.hyperlink) then
        local id = info.itemID
        counts[id] = (counts[id] or 0) + (info.stackCount or 1)
        if info.isBound then bound[id] = true end
        ns.RememberItem(id, info.hyperlink, info.quality)
      end
    end
  end
  local changed = false
  for id, n in pairs(counts) do
    if previous[id] ~= n then changed = true; break end
    previous[id] = nil
  end
  if not changed and next(previous) ~= nil then changed = true end
  return { free = free, total = total }, changed
end

local function SpaceDiffers(a, b)
  return not a or not b or a.free ~= b.free or a.total ~= b.total
end

function ns.ScanBags()
  if ns.demo then return end
  local me = ns.me
  local layout = {}
  local space, changed = ScanList(ns.PLAYER_BAGS, me.bags, me.boundBags, layout)
  me.layout = me.layout or {}
  me.layout.bags = layout
  changed = changed or SpaceDiffers(space, me.bagSpace) or me.bagsSource ~= nil
  me.bagSpace = space
  if ns.ScanEquippedBags then ns.ScanEquippedBags() end
  me.bagsScanned = time()
  me.bagsSource = nil
  -- moving items around inside the bags changes nothing we show: skip the refresh
  if changed then ns.Changed() end
end

function ns.ScanBank()
  if ns.demo then return end
  if not ns.bankOpen then return end
  local me = ns.me
  local layout = {}
  local space, changed = ScanList(ns.BANK_BAGS, me.bank, me.boundBank, layout)
  me.layout = me.layout or {}
  me.layout.bank = layout
  if ns.ScanBankTabs then ns.ScanBankTabs() end
  if space.total > 0 then
    changed = changed or SpaceDiffers(space, me.bankSpace)
    me.bankSpace = space
  end
  changed = changed or me.bankSource ~= nil or not me.bankScanned
  me.bankScanned = time()
  me.bankSource = nil
  if changed then ns.Changed() end
end

function ns.ScanMail()
  if ns.demo then return end
  local me = ns.me
  local t = me.mail
  wipe(t)
  local num, total = GetInboxNumItems()
  local maxAtt = ATTACHMENTS_MAX_RECEIVE or 16
  local soonest
  local letters = {}
  local now = time()
  for i = 1, num do
    local _, _, sender, subject, money, cod, daysLeft, hasItem, _, wasReturned, _, canReply = GetInboxHeaderInfo(i)
    local letter
    if (hasItem or (money and money > 0)) and daysLeft then
      local exp = now + math.floor(daysLeft * 86400)
      if not soonest or exp < soonest then soonest = exp end
      letter = { from = sender, subject = subject, exp = exp, items = {}, money = money and money > 0 and money or nil,
        cod = cod and cod > 0 and cod or nil, returned = wasReturned or nil, canReply = canReply or nil }
      letters[#letters + 1] = letter
    end
    if hasItem then
      for a = 1, maxAtt do
        local _, itemID, _, count, quality = GetInboxItem(i, a)
        local link = itemID and GetInboxItemLink(i, a)
        if itemID then
          if letter then letter.items[itemID] = (letter.items[itemID] or 0) + (count or 1) end
          if not ns.IsIgnoredItem(itemID, link) then
            t[itemID] = (t[itemID] or 0) + (count or 1)
            ns.RememberItem(itemID, link, quality)
          end
        end
      end
    end
  end
  me.letters = letters
  me.mailScanned = now
  me.mailExpiry = soonest
  me.mailSource = nil
  me.mailPartial = (total and total > num) or nil
  ns.Changed()
end

-- Track mail sent to own characters (delivery is instant in Forever)
local pendingSend
if SendMail then
  hooksecurefunc("SendMail", function(recipient, subject)
    if ns.demo then return end
    local items = {}
    for i = 1, (ATTACHMENTS_MAX_SEND or 12) do
      local _, itemID, _, count = GetSendMailItem(i)
      if itemID then items[itemID] = (items[itemID] or 0) + (count or 1) end
    end
    local money = GetSendMailMoney and GetSendMailMoney() or 0
    local cod = GetSendMailCOD and GetSendMailCOD() or 0
    pendingSend = { to = recipient, subject = subject, items = items,
      money = money > 0 and money or nil, cod = cod > 0 and cod or nil }
  end)
end

local function CommitPendingSend()
  if not pendingSend then return end
  local s = pendingSend
  pendingSend = nil
  local key = ns.FindCharByMailName(s.to)
  if ns.LogMail then ns.LogMail("sent", s.to, key, s.subject, s.items, s.money, s.cod) end
  if key and key ~= ns.meKey then
    local c = ns.db.chars[key]
    c.mail = c.mail or {}
    for id, n in pairs(s.items) do c.mail[id] = (c.mail[id] or 0) + n end
    if next(s.items) or s.money then
      ns.AddLetter(c, ns.me.name, s.subject, s.items, s.money, s.cod, false)
    end
  end
  ns.Changed()
end

---------------------------------------------------------------------------
-- Optional: import characters BankDistro has not seen yet from Syndicator
---------------------------------------------------------------------------
local function FlattenSyndicator(src, counts, bound, nested, layout)
  wipe(counts); wipe(bound)
  if layout and nested then
    for i, bagItems in ipairs(src or {}) do
      local slots = { bag = i - 1, size = #bagItems }
      for s, item in ipairs(bagItems) do
        if item.itemID then slots[s] = ns.PackSlot(item.itemID, item.itemCount) end
      end
      if slots.size > 0 then layout[#layout + 1] = slots end
    end
  end
  local function add(item)
    if item and item.itemID and item.itemCount and not ns.IsIgnoredItem(item.itemID, item.itemLink) then
      counts[item.itemID] = (counts[item.itemID] or 0) + item.itemCount
      if item.isBound then bound[item.itemID] = true end
      if item.itemLink then ns.RememberItem(item.itemID, item.itemLink, item.quality) end
    end
  end
  for _, a in pairs(src or {}) do
    if nested then
      for _, item in pairs(a) do add(item) end
    else
      add(a)
    end
  end
end

local function ImportCharsFromSyndicator(force)
  local api = _G.Syndicator and _G.Syndicator.API
  if not (api and api.GetAllCharacters and api.GetByCharacterFullName) then return 0 end
  local ok, names = pcall(api.GetAllCharacters)
  if not ok or type(names) ~= "table" then return 0 end
  local imported = 0
  for _, full in ipairs(names) do
    local data = api.GetByCharacterFullName(full)
    local d = data and data.details
    if d and d.character and d.realmNormalized then
      local key = ns.CharKey(d.character, d.realmNormalized)
      if key ~= ns.meKey then
        local c = ns.db.chars[key]
        local isNew = not c
        if isNew then c = NewChar(); ns.db.chars[key] = c end
        c.name, c.realm = d.character, d.realmNormalized
        c.realmDisplay = c.realmDisplay or d.realm
        c.class = c.class or d.className
        c.faction = c.faction or d.faction
        c.money = c.money or data.money
        local touched = false
        if force or not c.bagsScanned then
          c.boundBags = c.boundBags or {}
          c.layout = c.layout or {}
          c.layout.bags = {}
          FlattenSyndicator(data.bags, c.bags, c.boundBags, true, c.layout.bags)
          if ns.ImportBagSlotsFromSyndicator then ns.ImportBagSlotsFromSyndicator(c, data) end
          c.bagsSource = "Syndicator"; touched = true
        end
        if force or not c.bankScanned then
          c.boundBank = c.boundBank or {}
          c.layout = c.layout or {}
          c.layout.bank = {}
          FlattenSyndicator(data.bank, c.bank, c.boundBank, true, c.layout.bank)
          c.bankSource = "Syndicator"; touched = true
        end
        if force or not c.mailScanned then
          FlattenSyndicator(data.mail, c.mail, {}, false)
          c.mailSource = "Syndicator"; touched = true
          c.mailExpiry = nil
          c.letters = nil -- per-letter details unknown; the earliest expiry below still counts
          for _, item in pairs(data.mail or {}) do
            local exp = type(item) == "table" and item.expirationTime
            if exp and (not c.mailExpiry or exp < c.mailExpiry) then c.mailExpiry = exp end
          end
        end
        if touched then imported = imported + 1 end
      end
    end
  end
  if imported > 0 then ns.Changed() end
  if ns.ImportGuildsFromSyndicator then imported = imported + ns.ImportGuildsFromSyndicator(force) end
  return imported
end

-- Syndicator is someone else's addon: if its saved data ever changes shape, report it once and carry on
function ns.ImportFromSyndicator(force)
  local ok, result = pcall(ImportCharsFromSyndicator, force)
  if ok then return result end
  ns.Print("Couldn't read Syndicator's data (" .. tostring(result) .. "). Your own recordings are unaffected.")
  return 0
end

---------------------------------------------------------------------------
-- Aggregation & plan
---------------------------------------------------------------------------
function ns.IsBound(c, id, bucket)
  if bucket == "bags" then return c.boundBags and c.boundBags[id] end
  if bucket == "bank" then return c.boundBank and c.boundBank[id] end
  return false
end

-- Returns { [itemID] = { id, total, bound, counts = { [charKey] = {bags, bank, mail, total} } } }
-- bound: how many of total are soulbound (they can't go on the auction house).
local function BuildAggregate(charFilter)
  local agg = {}
  for key, c in pairs(ns.db.chars) do
    if (charFilter and charFilter[key]) or (not charFilter and not ns.IsHidden(key)) then
      for _, b in ipairs(ns.BUCKETS) do
        for id, n in pairs(c[b] or {}) do
          if not ns.IsIgnoredID(id) then
            local it = agg[id]
            if not it then it = { id = id, total = 0, counts = {} }; agg[id] = it end
            local cc = it.counts[key]
            if not cc then cc = { bags = 0, bank = 0, mail = 0, total = 0 }; it.counts[key] = cc end
            cc[b] = cc[b] + n
            cc.total = cc.total + n
            it.total = it.total + n
            if ns.IsBound(c, id, b) then it.bound = (it.bound or 0) + n end
          end
        end
      end
    end
  end
  return agg
end

-- Without a filter the result is shared (cached until the data changes): read it, don't modify it.
function ns.Aggregate(charFilter)
  if charFilter then return BuildAggregate(charFilter) end
  return ns.Memo("aggregate", BuildAggregate)
end

-- Overridden by Value.lua: true when vendoring a stack is worth as much as mailing it.
function ns.SkipMail(id, count) return false end

function ns.SellChar()
  local k = ns.db.ui.sellChar
  return k and ns.db.chars[k] and k or nil
end

-- The auction character keeps its stock of limited items: it is not asked to send them home.
local function KeepsForSale(key, id)
  return key == ns.SellChar() and ns.db.rules.cap[id] ~= nil
end

local STALE = 7 * 86400
function ns.IsStale(c)
  if c.bankSource then return false end -- imported from Syndicator: age unknown
  return not c.bankScanned or (time() - c.bankScanned) > STALE
end

function ns.SetCap(id, n)
  ns.db.rules.cap[id] = (n and n >= 0) and n or nil
  ns.Changed()
end

-- Items sitting on a character that is not their home (and that character is a source).
function ns.IsMisplaced(it)
  local home = ns.GetHome(it.id)
  if not home then return false end
  for key, cc in pairs(it.counts) do
    local c = ns.db.chars[key]
    if key ~= home and c and not c.ignoreSource and not KeepsForSale(key, it.id) then
      local bags = (cc.bags > 0 and not ns.IsBound(c, it.id, "bags")) and cc.bags or 0
      local bank = (cc.bank > 0 and not ns.IsBound(c, it.id, "bank")) and cc.bank or 0
      bags, bank = ns.Sendable(key, it.id, bags, bank)
      if bags + bank > 0 then return true end
    end
  end
  return false
end

-- Items above their keep-limit, minus what the auction character already holds.
-- Returns { [sourceKey] = { [itemID] = { amount, bags, bank } } }
function ns.SurplusMoves(agg)
  local seller = ns.SellChar()
  local res = {}
  if not seller then return res end
  agg = agg or ns.Aggregate()
  for id, cap in pairs(ns.db.rules.cap) do
    local it = not ns.IsExcluded(id) and agg[id]
    if it then
      local sellerHas = it.counts[seller] and it.counts[seller].total or 0
      local surplus = it.total - cap - sellerHas
      if surplus > 0 then
        local src = ns.GetHome(id)
        if not src or src == seller then
          src = nil
          local best = 0
          for key, cc in pairs(it.counts) do
            local c = ns.db.chars[key]
            if key ~= seller and not c.ignoreSource and (cc.bags + cc.bank) > best then
              best, src = cc.bags + cc.bank, key
            end
          end
        end
        local cc = src and it.counts[src]
        if cc and ns.db.chars[src].faction == ns.db.chars[seller].faction then
          local amount = math.min(surplus, cc.bags + cc.bank)
          if amount > 0 then
            local fromBags = math.min(amount, cc.bags)
            res[src] = res[src] or {}
            res[src][id] = { amount = amount, bags = fromBags, bank = amount - fromBags }
          end
        end
      end
    end
  end
  return res
end

local function StackSize(id)
  return (C_Item.GetItemMaxStackSizeByID and C_Item.GetItemMaxStackSizeByID(id)) or 20
end

-- Returns array of groups: { from, to, cross, sell, items = { {id, bags, bank} }, spaceNeeded, spaceFree },
-- plus the number of item types left out because vendoring them is as good as mailing.
function ns.BuildPlan()
  local groups = {}
  local skipped = {}
  local function Group(from, to)
    local gk = from .. ">" .. to
    local g = groups[gk]
    if not g then
      g = { from = from, to = to, cross = ns.db.chars[to].faction ~= ns.db.chars[from].faction, items = {}, map = {} }
      groups[gk] = g
    end
    return g
  end
  local function Add(g, id, bucket, n)
    local e = g.map[id]
    if not e then e = { id = id, bags = 0, bank = 0 }; g.map[id] = e; g.items[#g.items + 1] = e end
    e[bucket] = e[bucket] + n
  end

  for key, c in pairs(ns.db.chars) do
    if not c.ignoreSource and not ns.IsHidden(key) then
      local seen = {}
      for _, bucket in ipairs({ "bags", "bank" }) do
        for id in pairs(c[bucket] or {}) do
          if not seen[id] and not KeepsForSale(key, id) and not ns.IsIgnoredID(id) then
            seen[id] = true
            local home = ns.GetHome(id)
            if home and home ~= key then
              local bags = not ns.IsBound(c, id, "bags") and c.bags and c.bags[id] or 0
              local bank = not ns.IsBound(c, id, "bank") and c.bank and c.bank[id] or 0
              bags, bank = ns.Sendable(key, id, bags, bank)
              if bags + bank > 0 then
                if ns.SkipMail(id, math.min(bags + bank, StackSize(id))) then
                  skipped[id] = true
                else
                  local g = Group(key, home)
                  if bags > 0 then Add(g, id, "bags", bags) end
                  if bank > 0 then Add(g, id, "bank", bank) end
                end
              end
            end
          end
        end
      end
    end
  end

  local seller = ns.SellChar()
  for src, items in pairs(ns.SurplusMoves()) do
    local g = Group(src, seller)
    g.sell = true
    for id, m in pairs(items) do
      if m.bags > 0 then Add(g, id, "bags", m.bags) end
      if m.bank > 0 then Add(g, id, "bank", m.bank) end
    end
  end

  -- Capacity: estimate incoming stacks per target vs. its recorded free slots
  local need = {}
  for _, g in pairs(groups) do
    if not g.cross then
      for _, e in ipairs(g.items) do
        need[g.to] = (need[g.to] or 0) + math.ceil((e.bags + e.bank) / StackSize(e.id))
      end
    end
  end
  for _, g in pairs(groups) do
    local t = ns.db.chars[g.to]
    if t.bagSpace or t.bankSpace then
      g.spaceNeeded = need[g.to] or 0
      g.spaceFree = (t.bagSpace and t.bagSpace.free or 0) + (t.bankSpace and t.bankSpace.free or 0)
    end
  end

  local nSkipped = 0
  for _ in pairs(skipped) do nSkipped = nSkipped + 1 end

  local list = {}
  for _, g in pairs(groups) do
    table.sort(g.items, function(a, b) return (ns.ItemName(a.id)) < (ns.ItemName(b.id)) end)
    list[#list + 1] = g
  end
  table.sort(list, function(a, b)
    if (a.from == ns.meKey) ~= (b.from == ns.meKey) then return a.from == ns.meKey end
    if a.from ~= b.from then return a.from < b.from end
    return a.to < b.to
  end)
  return list, nSkipped
end

---------------------------------------------------------------------------
-- Live slot queries on the current character (used by mail & bank helpers)
---------------------------------------------------------------------------
-- Bag stacks that belong to another same-faction character. Returns { [targetKey] = { {bag, slot, id, count}... } }
-- Also routes this character's surplus (above keep-limits) to the auction character.
function ns.OutgoingSlots(bagList, includeLocked)
  local out = {}
  if ns.me.ignoreSource then return out end
  local seller = ns.SellChar()
  local surplus = ns.SurplusMoves()[ns.meKey] or {}
  local remaining = {}
  for id, m in pairs(surplus) do remaining[id] = m.amount end
  local surplusStacks = {}

  -- held items: how much may still leave from these containers (false = no hold)
  local isBank = bagList == ns.BANK_BAGS
  local budget = {}
  local function Budget(id)
    local v = budget[id]
    if v == nil then
      v = false
      if ns.HoldAmount(ns.meKey, id) > 0 then
        local fromBags, fromBank = ns.Sendable(ns.meKey, id, ns.me.bags[id] or 0, ns.me.bank[id] or 0)
        v = isBank and fromBank or fromBags
      end
      budget[id] = v
    end
    return v
  end

  for _, bag in ipairs(bagList) do
    for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID and not info.isBound and (includeLocked or not info.isLocked)
        and not ns.IsIgnoredItem(info.itemID, info.hyperlink) then
        local id, count = info.itemID, info.stackCount or 1
        local home = ns.GetHome(id)
        local hc = home and ns.db.chars[home]
        if hc and home ~= ns.meKey and hc.faction == ns.me.faction and not KeepsForSale(ns.meKey, id) then
          local b = Budget(id)
          if not ns.SkipMail(id, count) and (b == false or count <= b) then
            if b then budget[id] = b - count end
            out[home] = out[home] or {}
            table.insert(out[home], { bag = bag, slot = slot, id = id, count = count })
          end
        elseif remaining[id] then
          surplusStacks[#surplusStacks + 1] = { bag = bag, slot = slot, id = id, count = count }
        end
      end
    end
  end

  -- whole stacks only, never more than the surplus: biggest stacks that still fit first
  table.sort(surplusStacks, function(a, b) return a.count > b.count end)
  for _, s in ipairs(surplusStacks) do
    if remaining[s.id] >= s.count then
      remaining[s.id] = remaining[s.id] - s.count
      out[seller] = out[seller] or {}
      table.insert(out[seller], s)
    end
  end
  return out
end

-- Bag stacks whose home is the current character.
-- Held items keep their amount in the bags.
function ns.HomeSlotsInBags()
  local list, budget = {}, {}
  for _, bag in ipairs(ns.PLAYER_BAGS) do
    for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID and not info.isLocked and ns.GetHome(info.itemID) == ns.meKey
        and not ns.IsIgnoredItem(info.itemID, info.hyperlink) then
        local id, count = info.itemID, info.stackCount or 1
        local b = budget[id]
        if b == nil then
          local hold = ns.HoldAmount(ns.meKey, id)
          b = hold > 0 and math.max(0, (ns.me.bags[id] or 0) - hold) or false
        end
        if b == false or count <= b then
          budget[id] = b and (b - count) or false
          list[#list + 1] = { bag = bag, slot = slot, id = id, count = count }
        else
          budget[id] = b
        end
      end
    end
  end
  return list
end

function ns.EmptySlots(bagList)
  local list = {}
  for _, bag in ipairs(bagList) do
    local _, family = C_Container.GetContainerNumFreeSlots(bag)
    if (family or 0) == 0 then -- only general-purpose bags
      for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
        if not C_Container.GetContainerItemID(bag, slot) then
          list[#list + 1] = { bag = bag, slot = slot }
        end
      end
    end
  end
  return list
end

-- Moves stacks into empty slots of the target containers. Returns moved, skipped.
function ns.MoveStacks(stacks, targetBags)
  if InCombatLockdown() then return 0, #stacks end
  local empties = ns.EmptySlots(targetBags)
  local moved = 0
  ClearCursor()
  for _, s in ipairs(stacks) do
    local dest = table.remove(empties, 1)
    if not dest then break end
    local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
    if info and info.itemID == s.id and not info.isLocked then
      C_Container.PickupContainerItem(s.bag, s.slot)
      C_Container.PickupContainerItem(dest.bag, dest.slot)
      ClearCursor()
      moved = moved + 1
    end
  end
  return moved, #stacks - moved
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ns.eventFrame = ev

local bagTimer
local function QueueBagScan()
  if bagTimer then return end
  bagTimer = C_Timer.NewTimer(0.3, function()
    bagTimer = nil
    ns.ScanBags()
    if ns.bankOpen then ns.ScanBank() end
  end)
end

local handlers = {}

-- A fresh database with all defaults (used by demo mode)
function ns.NewDB()
  local t = {}
  ApplyDefaults(t, DEFAULTS)
  return t
end

function handlers.ADDON_LOADED(name)
  if name ~= ADDON then return end
  local fresh = BankDistroDB == nil
  BankDistroDB = BankDistroDB or {}
  ApplyDefaults(BankDistroDB, DEFAULTS)
  if fresh then BankDistroDB.version = DB_VERSION end
  ns.db = BankDistroDB
  ev:UnregisterEvent("ADDON_LOADED") -- nothing else to wait for
end

function handlers.PLAYER_LOGIN()
  local name, realm, realmDisplay = PlayerIdentity()
  ns.meKey = ns.CharKey(name, realm)

  -- One-time clean-up of data saved by BankDistro 1.0.0, which only stored the first name on
  -- Forever (characters with the same first name collapsed into one entry). Runs once, only for
  -- data saved before the version number existed; new installs never run it.
  if (ns.db.version or 1) < 2 and UsesSurnames() then
    local sep, dropped = SurnameSeparator(), 0
    for key, c in pairs(ns.db.chars) do
      if key ~= ns.meKey and c.name and not c.name:find(sep, 1, true) then
        for k, v in pairs(ns.db.rules.cat) do if v == key then ns.db.rules.cat[k] = nil; dropped = dropped + 1 end end
        for k, v in pairs(ns.db.rules.item) do if v == key then ns.db.rules.item[k] = nil; dropped = dropped + 1 end end
        ns.db.chars[key] = nil
      end
    end
    if dropped > 0 then
      C_Timer.After(3, function() ns.Print(dropped .. " home(s) pointed at an old first-name-only character and were cleared. Please set them again in /bd homes.") end)
    end
  end
  ns.db.version = DB_VERSION

  local me = ns.db.chars[ns.meKey]
  if not me then me = NewChar(); ns.db.chars[ns.meKey] = me end
  ApplyDefaults(me, NewChar())
  ns.me = me
  me.name, me.realm, me.realmDisplay = name, realm, realmDisplay
  me.class = select(2, UnitClass("player"))
  me.faction = UnitFactionGroup("player")
  me.level = UnitLevel("player")
  me.money = GetMoney()
  me.lastSeen = time()

  ns.ImportFromSyndicator(false)
  ns.ScanBags()
  ns.Fire("READY")
end

handlers.BAG_UPDATE_DELAYED = QueueBagScan
handlers.PLAYERBANKSLOTS_CHANGED = QueueBagScan

function handlers.BANKFRAME_OPENED()
  ns.bankOpen = true
  C_Timer.After(0.1, ns.ScanBank)
  ns.Fire("BANK_OPEN")
end

function handlers.BANKFRAME_CLOSED()
  if ns.bankOpen then ns.ScanBank() end
  ns.bankOpen = false
  ns.Fire("BANK_CLOSE")
end

function handlers.PLAYER_MONEY()
  if ns.me then ns.me.money = GetMoney(); ns.Changed() end
end

function handlers.PLAYER_LEVEL_UP(level)
  if ns.me then ns.me.level = level end
end

function handlers.MAIL_SHOW()
  ns.mailOpen = true
  ns.Fire("MAIL_OPEN")
end

function handlers.MAIL_INBOX_UPDATE()
  if ns.mailOpen then ns.ScanMail() end
end

function handlers.MAIL_CLOSED()
  if ns.mailOpen then
    ns.mailOpen = false
    ns.Fire("MAIL_CLOSE")
  end
end

handlers.MAIL_SEND_SUCCESS = CommitPendingSend
function handlers.MAIL_FAILED() pendingSend = nil end

function handlers.ITEM_DATA_LOAD_RESULT(id, ok)
  if ok and requested[id] then
    requested[id] = nil
    ns.ItemName(id)
    -- An item that had no class until now: categories, homes and the plan change.
    if ns.classPending[id] then ns.classPending[id] = nil; ns.Changed() else ns.Redraw() end
  end
end

for evt in pairs(handlers) do ev:RegisterEvent(evt) end
-- In demo mode (screenshots) nothing is scanned and the mailbox / bank helpers stay closed.
local DEMO_PASS = { ADDON_LOADED = true, PLAYER_LOGIN = true, ITEM_DATA_LOAD_RESULT = true }
ev:SetScript("OnEvent", function(_, evt, ...)
  if ns.demo and not DEMO_PASS[evt] then return end
  handlers[evt](...)
end)

---------------------------------------------------------------------------
-- Slash commands & compartment
---------------------------------------------------------------------------
SLASH_BANKDISTRO1 = "/bd"
SLASH_BANKDISTRO2 = "/bankdistro"
SlashCmdList.BANKDISTRO = function(msg)
  msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local cmd, rest = msg:match("^(%S+)%s*(.*)$")
  if cmd == "find" or cmd == "search" then
    if rest == "" then ns.Print("Usage: /bd find <item name or ID>") else ns.PrintFind(rest) end
    return
  elseif cmd == "view" then
    -- /bd view [name] [bank]
    local where = "bags"
    if rest:match("%sbank$") or rest == "bank" then where = "bank"; rest = rest:gsub("%s*bank$", "") end
    local key = ns.FindCharByText(rest)
    if key then ns.OpenViewer(key, where) else ns.Print(("No character called \"%s\"."):format(rest)) end
    return
  end
  if msg == "plan" then ns.UI.Show("plan")
  elseif msg == "rules" then ns.UI.Show("homes"); ns.UI.ShowRules()
  elseif msg == "exclude" then ns.UI.Show("exclude")
  elseif msg == "mail" then ns.UI.Show("mail")
  elseif msg == "items" then ns.UI.Show("items")
  elseif msg == "recipes" then ns.UI.Show("recipes")
  elseif msg == "bags" then ns.UI.Show("bags")
  elseif msg == "homes" then ns.UI.Show("homes")
  elseif msg == "sell" then ns.UI.Show("sell")
  elseif msg == "chars" then ns.UI.Show("chars")
  elseif msg == "options" or msg == "config" then ns.OpenOptions()
  elseif msg == "demo" then ns.ToggleDemo()
  elseif msg == "export" then ns.ShowExport()
  elseif msg == "minimap" then
    ns.db.ui.minimap.hide = not ns.db.ui.minimap.hide
    ns.UpdateMinimapButton()
  elseif msg == "import" then
    ns.Print(("Imported %d character(s) / guild bank(s) from Syndicator."):format(ns.ImportFromSyndicator(true)))
  elseif msg == "help" then
    ns.Print("/bd - toggle panel · /bd items · /bd recipes · /bd homes · /bd rules · /bd exclude · /bd plan · /bd mail · /bd sell · /bd bags · /bd chars · /bd view [name] [bank] · /bd find <item> · /bd minimap (show/hide button) · /bd import (re-read Syndicator) · /bd options · /bd export (CSV) · /bd demo (made-up data for screenshots)")
  else
    ns.UI.Toggle()
  end
end

-- Key binding (Options > Keybindings > AddOns > BankDistro)
BINDING_HEADER_BANKDISTRO = "BankDistro"
BINDING_NAME_BANKDISTRO_TOGGLE = "Open / close BankDistro"
_G.BankDistro_Toggle = function()
  if ns.UI then ns.UI.Toggle() end
end

_G.BankDistro_OnAddonCompartmentClick = function(_, button)
  if button == "RightButton" then ns.OpenOptions() else ns.UI.Toggle() end
end

_G.BankDistro_OnAddonCompartmentEnter = function(_, frame)
  GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
  GameTooltip:SetText("BankDistro")
  GameTooltip:AddLine("Left-click: open the panel", 1, 1, 1)
  GameTooltip:AddLine("Right-click: options", 1, 1, 1)
  GameTooltip:Show()
end

_G.BankDistro_OnAddonCompartmentLeave = function()
  GameTooltip:Hide()
end
